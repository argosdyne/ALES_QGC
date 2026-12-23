/****************************************************************************
 * MAVLink 2 signing for alesQGC — see MAVLinkSigning.h
 ****************************************************************************/

#include "MAVLinkSigning.h"
#include "SecurityLog.h"
#include <QLoggingCategory>

#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QSet>
#include <QRandomGenerator>
#include <QSettings>
#include <QStandardPaths>
#include <QTextStream>

#include <cstring>
#include <iterator>

#include "SecureStore.h"

// Qt logging category (not the QGC registry) so the Simple UI test runner can build this file alone
Q_LOGGING_CATEGORY(MAVLinkSigningLog, "MAVLinkSigningLog")

#include <bitset>

namespace {
    const char*     kGroup      = "MAVLinkSigning";
    const char*     kKeyKey     = "key";        // the old single app key (migrated to a shared entry of "drones")
    const char*     kProtectKey = "protect";
    const char*     kDateKey    = "date";
    const char*     kDrones     = "drones";
    const char*     kBoardsKey  = "boards";
    const char*     kSharedKey  = "shared";
    const char*     kNewestKey  = "newest";     // per-drone key: "<drone link id>:<newest timestamp>" list
    const quint64   kNewStreamSlack = Q_UINT64_C(6000000);   // 60 s in 10 us units
    const qint64    kNewestSaveMs   = 30000;                 // save the newest timestamps at most every 30 s (and at exit)
    const qint64    kEpoch2015Ms = Q_INT64_C(1420070400000);    // 2015-01-01 00:00:00 UTC

    mavlink_signing_t           s_signing[MAVLINK_COMM_NUM_BUFFERS];
    mavlink_signing_streams_t   s_streams;
    MAVLinkSigning::State       s_state[MAVLINK_COMM_NUM_BUFFERS];
    bool                        s_inUse[MAVLINK_COMM_NUM_BUFFERS] = {};
    bool                        s_mismatchLogged[MAVLINK_COMM_NUM_BUFFERS] = {};
    // Protection is per sender (system id), not per link: only a system that has sent a packet signed with our key
    // loses its unsigned packets. A second, unpaired drone on the same UDP port and the link's own unsigned
    // helpers stay visible (code review round 5, cut V19: once the paired drone signed, everything unsigned on the
    // link vanished without a trace).
    std::bitset<256>            s_protectedSys[MAVLINK_COMM_NUM_BUFFERS];
    std::bitset<256>            s_dropLogged[MAVLINK_COMM_NUM_BUFFERS];
    std::bitset<256>            s_otherKeySys[MAVLINK_COMM_NUM_BUFFERS];    ///< systems seen signing with another key
    // The key each system signed with on any link (this session; 0 = none). Its autopilot must sign with that key on
    // every link: a new link starts "not protected", so unsigned packets as system 1 / component 1 on another UDP port
    // were taken and the vehicle adopted that link (code review 7 #7). One key per drone (code review 10 #26): a packet
    // in the system's name signed with any other key is not from it.
    int                         s_sysKey[256] = {};
    int                         s_sysPending[256] = {};    ///< pairing: the new key, also taken from that system
    std::bitset<256>            s_boardRefused;            ///< its board id is not the one its key was made for
    // the key a refused board signed with: still refused after its Vehicle is gone (else it was taken again, shown
    // Protected until its AUTOPILOT_VERSION, every ~15 s; code review of #22). Another drone with the id is not.
    int                         s_refusedKey[256] = {};
    std::bitset<256>            s_vehicleSys;              ///< systems with a Vehicle (vehicleAdded .. forgetSystem)
    int                         s_unsignedCount[MAVLINK_COMM_NUM_BUFFERS][256] = {};  ///< unsigned packets from each system's autopilot, per link
    int                         s_signedCount[256] = {};   ///< packets signed with one of our keys, per system
    // A system that signs with a key once refused for its board (s_refusedKey) is taken but not trusted until its
    // board is checked again: shown as a key mismatch, not signed for (review of the group 4 fixes: the genuine drone
    // with that key and id was dropped until the app restarted)
    std::bitset<256>            s_boardPending;
    const quint64               kOtherLinkSlack = Q_UINT64_C(500000);   // 5 s: a copy of the stream on another app link
    int                         s_chanKey[MAVLINK_COMM_NUM_BUFFERS] = {};  ///< key a channel signs its packets with
    bool                        s_newestDirty = false;     ///< a per-drone key's newest timestamp is not saved yet
    QElapsedTimer               s_newestSaved;
    QSet<quint64>               s_replayLogged;            ///< (key id << 32 | stream) already in the security log

    // The library's own receive checks are turned off (this callback accepts everything, so mavlink_helpers.h never
    // checks or drops a packet). MAVLinkSigning::packetReceived() decides instead: it checks the key (signature hash)
    // and replays per stream (_freshStream), but not the library's "new stream more than 1 minute older than our own
    // clock" rule: a drone without GPS time lets its signing clock fall behind and that rule would drop all its
    // telemetry. Replay protection of our commands is done by the drone, which checks our timestamps.
    bool acceptUnsignedCallback(const mavlink_status_t*, uint32_t)
    {
        return true;
    }

    // MAVLink 2 signature: SHA-256(key + header + payload + crc + link id + timestamp), first 6 bytes
    bool signatureMatches(const mavlink_message_t& msg, const uint8_t* key)
    {
        const uint8_t* p = reinterpret_cast<const uint8_t*>(&msg.magic);
        const uint8_t* psig = msg.signature;
        mavlink_sha256_ctx ctx;
        uint8_t signature[6];
        mavlink_sha256_init(&ctx);
        mavlink_sha256_update(&ctx, key, 32);
        mavlink_sha256_update(&ctx, p, MAVLINK_NUM_HEADER_BYTES);
        mavlink_sha256_update(&ctx, _MAV_PAYLOAD(&msg), msg.len);
        mavlink_sha256_update(&ctx, msg.ck, 2);
        mavlink_sha256_update(&ctx, psig, 1 + 6);
        mavlink_sha256_final_48(&ctx, signature);
        return std::memcmp(signature, psig + 7, 6) == 0;
    }

}

static bool configureChannel(uint8_t chan, const QByteArray& key);

MAVLinkSigning* MAVLinkSigning::instance()
{
    static MAVLinkSigning* s_instance = new MAVLinkSigning();
    return s_instance;
}

MAVLinkSigning::MAVLinkSigning(QObject* parent)
    : QObject(parent)
{
    std::memset(&s_streams, 0, sizeof(s_streams));
    for (int i = 0; i < MAVLINK_COMM_NUM_BUFFERS; i++) {
        s_state[i] = StateNoKey;
    }
    _loadKeys();
    if (QCoreApplication::instance()) {
        connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit, this, [this]() {
            if (s_newestDirty) {
                _saveNewest();
            }
        });
    }
    // Channel 0 (plain _pack() / _encode(), see clearChannel) and every other channel sign once a drone signs with
    // one of our keys (_useKeyOnChannel)
}

uint64_t MAVLinkSigning::timestampNow()
{
    const qint64 ms = QDateTime::currentMSecsSinceEpoch() - kEpoch2015Ms;
    return ms > 0 ? static_cast<uint64_t>(ms) * 100u : 0u;
}

QString MAVLinkSigning::fingerprintOf(const QByteArray& key)
{
    if (key.isEmpty()) {
        return QString();
    }
    const QString hex = QString::fromLatin1(QCryptographicHash::hash(key, QCryptographicHash::Sha256).toHex()).toUpper();
    return hex.left(4) + QChar(0x2026) + hex.right(4);
}

QString MAVLinkSigning::fingerprint() const
{
    return _keys.isEmpty() ? QString() : fingerprintOf(_keys.last().key);
}

QString MAVLinkSigning::boardHashOf(const QString& unitId)
{
    // the board id itself is not kept (settings files are shared for support): a short hash tells boards apart
    if (unitId.isEmpty()) {
        return QString();
    }
    return QString::fromLatin1(QCryptographicHash::hash(unitId.toLatin1(), QCryptographicHash::Sha256).toHex().left(16));
}

//-----------------------------------------------------------------------------
// Channels

// Signing state of a channel's mavlink_status_t (outgoing signing + incoming checks)
static bool configureChannel(uint8_t chan, const QByteArray& key)
{
    mavlink_status_t* status = mavlink_get_channel_status(chan);
    if (key.size() == 32) {
        mavlink_signing_t& sg = s_signing[chan];
        std::memset(&sg, 0, sizeof(sg));
        sg.flags = MAVLINK_SIGNING_FLAG_SIGN_OUTGOING;
        sg.link_id = chan;
        sg.timestamp = MAVLinkSigning::timestampNow();
        std::memcpy(sg.secret_key, key.constData(), 32);
        sg.accept_unsigned_callback = acceptUnsignedCallback;
        sg.last_status = MAVLINK_SIGNING_STATUS_NONE;
        status->signing = &sg;
        status->signing_streams = &s_streams;
        return true;
    }
    status->signing = nullptr;
    status->signing_streams = nullptr;
    return false;
}

void MAVLinkSigning::initChannel(uint8_t chan)
{
    if (chan >= MAVLINK_COMM_NUM_BUFFERS) {
        return;
    }
    MAVLinkSigning* self = instance();
    s_inUse[chan] = true;
    s_mismatchLogged[chan] = false;
    s_protectedSys[chan].reset();
    s_dropLogged[chan].reset();
    s_otherKeySys[chan].reset();
    // unsigned until a drone signs with one of our keys on this channel (its key is then used to sign)
    if (chan != MAVLINK_COMM_0 || !s_chanKey[MAVLINK_COMM_0]) {
        s_chanKey[chan] = 0;
        configureChannel(chan, QByteArray());
    }
    _setState(chan, self->hasKey() ? StateNotProtected : StateNoKey);
}

void MAVLinkSigning::clearChannel(uint8_t chan)
{
    if (chan >= MAVLINK_COMM_NUM_BUFFERS) {
        return;
    }
    s_inUse[chan] = false;
    s_protectedSys[chan].reset();
    s_dropLogged[chan].reset();
    s_otherKeySys[chan].reset();
    // Channel 0 keeps signing with the last drone's key: older code packs messages for the vehicle with the plain
    // mavlink_msg_*_pack() / _encode() (channel 0) and sends them on the vehicle link.
    if (chan == MAVLINK_COMM_0 && s_chanKey[MAVLINK_COMM_0]
            && configureChannel(chan, instance()->keyBytes(s_chanKey[MAVLINK_COMM_0]))) {
        _setState(chan, StateNoKey);
        return;
    }
    s_chanKey[chan] = 0;
    mavlink_status_t* status = mavlink_get_channel_status(chan);
    status->signing = nullptr;
    status->signing_streams = nullptr;
    std::memset(&s_signing[chan], 0, sizeof(mavlink_signing_t));
    _setState(chan, StateNoKey);
}

bool MAVLinkSigning::packetReceived(uint8_t chan, const mavlink_message_t& msg)
{
    if (chan >= MAVLINK_COMM_NUM_BUFFERS) {
        return true;
    }
    MAVLinkSigning* self = instance();
    const bool isSigned = (msg.incompat_flags & MAVLINK_IFLAG_SIGNED) != 0;

    if (!self->hasKey()) {
        // No key here, but the drone signs its packets: it was paired with another app / key and ignores our
        // unsigned commands, so show it as a key mismatch. Its telemetry is still shown.
        if (isSigned && s_inUse[chan]) {
            _markSystem(s_otherKeySys[chan], chan, msg.sysid);
        }
        if (isSigned && s_inUse[chan] && s_state[chan] != StateKeyMismatch) {
            _setState(chan, StateKeyMismatch);
            if (!s_mismatchLogged[chan]) {
                s_mismatchLogged[chan] = true;
                self->logEvent(QStringLiteral("link %1: the drone signs with a key this app does not have").arg(chan));
            }
        }
        return true;
    }

    // Our outgoing timestamps follow the wall clock (the library only adds 1 per packet)
    const uint64_t now = timestampNow();
    if (s_signing[chan].timestamp < now) {
        s_signing[chan].timestamp = now;
    }
    if (s_signing[MAVLINK_COMM_0].timestamp < now && mavlink_get_channel_status(MAVLINK_COMM_0)->signing) {
        s_signing[MAVLINK_COMM_0].timestamp = now;
    }

    if (isSigned) {
        // Which of our keys signed it. A system bound to a key (or pairing) is only taken with that key.
        const int bound = s_sysKey[msg.sysid];
        const int pending = s_sysPending[msg.sysid];
        int keyId = 0;
        if (bound || pending) {
            if (bound && signatureMatches(msg, reinterpret_cast<const uint8_t*>(self->keyBytes(bound).constData()))) {
                keyId = bound;
            } else if (pending && signatureMatches(msg, reinterpret_cast<const uint8_t*>(self->keyBytes(pending).constData()))) {
                keyId = pending;
            }
        } else {
            keyId = _matchingKey(msg);
        }
        if (keyId && s_boardRefused.test(msg.sysid)) {
            return false;   // our key, but not the drone it was made for (confirmBoard)
        }
        if (keyId && !_freshStream(chan, keyId, msg)) {
            // A replay (code review 10 #10): it neither binds, pairs nor protects. The link still signs with that key
            // if it signs with none yet: a drone whose clock came back behind the newest saved one (power lost right
            // after a clock jump) moves its clock up from our signed packets; unsigned, it would ignore us for ever.
            if (s_chanKey[chan] == 0 && (s_vehicleSys.none() || s_vehicleSys.test(msg.sysid))) {
                _useKeyOnChannel(chan, keyId);
            }
            return false;
        }
        if (keyId) {
            s_signedCount[msg.sysid]++;
            s_otherKeySys[chan].reset(msg.sysid);
            if (pending && keyId == pending) {
                self->finishPairing(msg.sysid, keyId);     // the drone answers with the new key: it took it
            } else if (!bound) {
                _bindSystem(msg.sysid, keyId);
            }
            // Only for the drone the app flies (a system with a Vehicle; any while there is none): a second paired drone
            // that is refused (one drone at a time) moved this channel and channel 0 to its key, and the flown
            // drone dropped our commands until its next packet (code review of #26).
            if (s_chanKey[chan] != keyId && (!pending || keyId == pending || s_chanKey[chan] == 0)
                    && (s_vehicleSys.none() || s_vehicleSys.test(msg.sysid))) {
                _useKeyOnChannel(chan, keyId);
            }
            // Refused once for its board: taken (the genuine drone has the same key and id) and signed for, so that its
            // AUTOPILOT_VERSION can be asked for, but shown as a key mismatch, never protected, until confirmBoard()
            // sees the right board again (a wrong board is refused again)
            const bool boardPending = (s_refusedKey[msg.sysid] == keyId);
            if (boardPending) {
                s_boardPending.set(msg.sysid);
            } else {
                _markSystem(s_protectedSys[chan], chan, msg.sysid);
            }
            // The drone refuses a new signed stream more than 60 s older than its own signing time. Our timestamps
            // must follow the drone's clock when it is ahead of this tablet, on this channel and on channel 0, which
            // signs the messages older code packs with mavlink_msg_*_encode() (GPS_RTCM_DATA, PLAY_AUDIO, life
            // jacket drop) and sends on this link (code review round 5, cut V21: with the drone link not on channel 0
            // and the tablet clock behind, RTK, megaphone and drop were ignored by the drone while flight commands
            // worked).
            uint64_t droneTs = 0;
            std::memcpy(&droneTs, msg.signature + 1, 6);
            if (s_signing[chan].timestamp < droneTs) {
                s_signing[chan].timestamp = droneTs;
            }
            if (chan != MAVLINK_COMM_0 && mavlink_get_channel_status(MAVLINK_COMM_0)->signing
                    && s_signing[MAVLINK_COMM_0].timestamp < s_signing[chan].timestamp) {
                s_signing[MAVLINK_COMM_0].timestamp = s_signing[chan].timestamp;
            }
            if (boardPending) {
                return true;
            }
            if (s_state[chan] != StateProtected) {
                _setState(chan, StateProtected);
                const double behind = (static_cast<double>(now) - static_cast<double>(droneTs)) / 1e5;
                self->logEvent(QStringLiteral("link %1 protected: signed packets from system %2, key %3 (drone signing time %4 s behind this tablet)")
                               .arg(chan).arg(msg.sysid).arg(self->keyFingerprint(keyId)).arg(behind, 0, 'f', 1));
            }
            return true;
        }
        // signed with a key that is not this system's. A system that signed with one of our keys on any link is
        // paired: its packets with another key are dropped on every link, also on one where it has not signed yet (a
        // new UDP port could otherwise carry a forged stream that becomes the primary link; code review 8 #2)
        if (!bound) {
            // (also while a pairing waits: a drone that keeps another app's key stays visible until the pairing ends)
            _markSystem(s_otherKeySys[chan], chan, msg.sysid);
            if (s_state[chan] == StateProtected) {
                // another drone on this link, paired with another app: shown, it ignores our commands anyway
                if (!s_dropLogged[chan].test(msg.sysid)) {
                    s_dropLogged[chan].set(msg.sysid);
                    self->logEvent(QStringLiteral("link %1: system %2 signs with another key").arg(chan).arg(msg.sysid));
                }
                return true;
            }
            if (s_state[chan] != StateKeyMismatch) {
                _setState(chan, StateKeyMismatch);
                if (!s_mismatchLogged[chan]) {
                    s_mismatchLogged[chan] = true;
                    self->logEvent(QStringLiteral("link %1: key mismatch (the drone signs with another key)").arg(chan));
                }
            }
            return true;    // not paired: show the telemetry, the drone ignores our commands anyway
        }
        // a paired system: a packet with another key (also another of our drones' keys) is not from it
        if (!s_mismatchLogged[chan]) {
            s_mismatchLogged[chan] = true;
            self->logEvent(QStringLiteral("link %1: packets with another key dropped (system %2)").arg(chan).arg(msg.sysid));
        }
        return false;
    }

    // unsigned
    return acceptUnsigned(chan, msg);
}

uint64_t MAVLinkSigning::channelTimestamp(uint8_t chan)
{
    return chan < MAVLINK_COMM_NUM_BUFFERS ? s_signing[chan].timestamp : 0;
}

MAVLinkSigning::State MAVLinkSigning::channelState(uint8_t chan)
{
    return chan < MAVLINK_COMM_NUM_BUFFERS ? s_state[chan] : StateNoKey;
}

// The state of one drone on a channel. The channel state is set by whichever system signed first: with two drones on
// one UDP port, a drone signing with another key was shown Protected because the other drone was paired (code review
// 7, cut V11-b).
MAVLinkSigning::State MAVLinkSigning::systemState(uint8_t chan, uint8_t sysid)
{
    if (chan >= MAVLINK_COMM_NUM_BUFFERS || !s_inUse[chan]) {
        return StateNoKey;
    }
    if (s_otherKeySys[chan].test(sysid) || s_boardRefused.test(sysid) || s_boardPending.test(sysid)) {
        return StateKeyMismatch;
    }
    if (!instance()->hasKey()) {
        return StateNoKey;
    }
    return s_protectedSys[chan].test(sysid) ? StateProtected : StateNotProtected;
}

/// A system's state on the channel changed: listeners read systemState() again
void MAVLinkSigning::_markSystem(std::bitset<256>& set, uint8_t chan, uint8_t sysid)
{
    if (!set.test(sysid)) {
        set.set(sysid);
        emit instance()->channelStateChanged(chan, s_state[chan]);
    }
}

bool MAVLinkSigning::acceptUnsigned(uint8_t chan, const mavlink_message_t& msg)
{
    if (chan < MAVLINK_COMM_NUM_BUFFERS && msg.compid == MAV_COMP_ID_AUTOPILOT1
            && msg.msgid != MAVLINK_MSG_ID_RADIO_STATUS && msg.msgid != 166) {
        s_unsignedCount[chan][msg.sysid]++;     // the drone sends unsigned: it has no key (LinkSecurity::removeKey)
    }
    if (s_boardRefused.test(msg.sysid)) {
        return false;   // our key on another board: nothing in its name is taken (confirmBoard)
    }
    if (chan >= MAVLINK_COMM_NUM_BUFFERS || !instance()->hasKey() || !s_sysKey[msg.sysid]) {
        return true;    // no key, or this system never signed with one of our keys: accept its unsigned packets
    }
    // Only the paired autopilot signs. Packets the drone relays for its other components (YellowScan 25, searchlight
    // 162, Vision LiDAR 111, camera 100) arrive unsigned and are kept; they never keep a link alive or make it primary
    // (VehicleLinkManager), and commands are answered by the autopilot component (code review 7 #7).
    // The core handlers read flight state by system id only, so the messages that carry it must come signed from the
    // autopilot (a forged HOME_POSITION, SYS_STATUS, mission or fence message from "component 25"; code review 8 #1).
    if (msg.compid != MAV_COMP_ID_AUTOPILOT1) {
        if (!flightStateMessage(msg.msgid)) {
            return true;
        }
        if (!s_dropLogged[chan].test(msg.sysid)) {
            s_dropLogged[chan].set(msg.sysid);
            instance()->logEvent(QStringLiteral("link %1: unsigned flight-state message %2 from component %3 of paired system %4 dropped")
                                 .arg(chan).arg(msg.msgid).arg(msg.compid).arg(msg.sysid));
        }
        return false;
    }
    // radios insert these unsigned
    if (msg.msgid == MAVLINK_MSG_ID_RADIO_STATUS || msg.msgid == 166 /* RADIO (ardupilotmega) */) {
        return true;
    }
    // the UDP bridge's Local / LTE PING (component 240, the drone's system id) is never signed and carries no command
    if (msg.msgid == MAVLINK_MSG_ID_PING && msg.compid == MAV_COMP_ID_UDP_BRIDGE) {
        return true;
    }
    if (!s_dropLogged[chan].test(msg.sysid)) {
        s_dropLogged[chan].set(msg.sysid);
        instance()->logEvent(QStringLiteral("link %1: unsigned packets from paired system %2 dropped (first: message %3, component %4)")
                             .arg(chan).arg(msg.sysid).arg(msg.msgid).arg(msg.compid));
    }
    return false;
}

/// Messages the vehicle and plan handlers take as the drone's own state whatever component sent them
bool MAVLinkSigning::flightStateMessage(uint32_t msgid)
{
    switch (msgid) {
    case MAVLINK_MSG_ID_SYS_STATUS:
    case MAVLINK_MSG_ID_GPS_RAW_INT:
    case MAVLINK_MSG_ID_ATTITUDE:
    case MAVLINK_MSG_ID_ATTITUDE_QUATERNION:
    case MAVLINK_MSG_ID_ALTITUDE:
    case MAVLINK_MSG_ID_RANGEFINDER:
    case MAVLINK_MSG_ID_GLOBAL_POSITION_INT:
    case MAVLINK_MSG_ID_MISSION_ITEM:
    case MAVLINK_MSG_ID_MISSION_REQUEST:
    case MAVLINK_MSG_ID_MISSION_CURRENT:
    case MAVLINK_MSG_ID_MISSION_COUNT:
    case MAVLINK_MSG_ID_MISSION_ITEM_REACHED:
    case MAVLINK_MSG_ID_MISSION_ACK:
    case MAVLINK_MSG_ID_MISSION_REQUEST_INT:
    case MAVLINK_MSG_ID_RC_CHANNELS:
    case MAVLINK_MSG_ID_NAV_CONTROLLER_OUTPUT:
    case MAVLINK_MSG_ID_MISSION_ITEM_INT:
    case MAVLINK_MSG_ID_VFR_HUD:
    case MAVLINK_MSG_ID_GPS2_RAW:
    case MAVLINK_MSG_ID_BATTERY_STATUS:
    case MAVLINK_MSG_ID_FENCE_STATUS:
    case MAVLINK_MSG_ID_EKF_STATUS_REPORT:
    case MAVLINK_MSG_ID_WIND:
    case MAVLINK_MSG_ID_ESTIMATOR_STATUS:
    case MAVLINK_MSG_ID_HIGH_LATENCY:
    case MAVLINK_MSG_ID_HIGH_LATENCY2:
    case MAVLINK_MSG_ID_VIBRATION:
    case MAVLINK_MSG_ID_HOME_POSITION:
    case MAVLINK_MSG_ID_EXTENDED_SYS_STATE:
        return true;
    default:
        return false;
    }
}

void MAVLinkSigning::forgetSystem(uint8_t sysid)
{
    // The binding was cleared only on a key change: another drone with the same id stayed hidden on every link until
    // the app restarted (code review 8 #15). The paired drone is known again from its first signed packet.
    s_sysPending[sysid] = 0;
    s_boardRefused.reset(sysid);
    s_boardPending.reset(sysid);
    s_vehicleSys.reset(sysid);
    // what each link learned about this id belonged to the drone that is gone: the next drone with it is shown as it
    // is (unpaired = not protected, another tablet's key = mismatch), like the first drone (code review 10 #22)
    for (int c = 0; c < MAVLINK_COMM_NUM_BUFFERS; c++) {
        s_protectedSys[c].reset(sysid);
        s_otherKeySys[c].reset(sysid);
        s_dropLogged[c].reset(sysid);
    }
    // the old shared key: another drone with this id may come next, with its own (lower) clock. A per-drone key keeps
    // its streams: the same drone's clock only grows, so its old packets stay replays.
    for (DroneKey& k : instance()->_keys) {
        if (!k.shared) {
            continue;
        }
        for (auto it = k.streams.begin(); it != k.streams.end(); ) {
            it = ((it.key() >> 16) == sysid) ? k.streams.erase(it) : std::next(it);
        }
        for (auto it = k.chanStreams.begin(); it != k.chanStreams.end(); ) {
            it = (((it.key() >> 16) & 0xff) == sysid) ? k.chanStreams.erase(it) : std::next(it);
        }
    }
    if (s_sysKey[sysid]) {
        s_sysKey[sysid] = 0;
        instance()->logEvent(QStringLiteral("system %1 disconnected: its id is not paired any more until it signs again").arg(sysid));
        emit instance()->systemKeyChanged(sysid);
    }
}

void MAVLinkSigning::vehicleAdded(uint8_t sysid)
{
    s_vehicleSys.set(sysid);
}

int MAVLinkSigning::unsignedCount(uint8_t chan, uint8_t sysid)
{
    return chan < MAVLINK_COMM_NUM_BUFFERS ? s_unsignedCount[chan][sysid] : 0;
}

int MAVLinkSigning::signedCount(uint8_t sysid)
{
    return s_signedCount[sysid];
}

int MAVLinkSigning::keyIdForSystem(uint8_t sysid)
{
    return s_sysKey[sysid];
}

/// The first key a signed packet matches (a system not bound yet), 0 = none of ours
int MAVLinkSigning::_matchingKey(const mavlink_message_t& msg)
{
    for (const DroneKey& k : instance()->_keys) {
        if (signatureMatches(msg, reinterpret_cast<const uint8_t*>(k.key.constData()))) {
            return k.id;
        }
    }
    return 0;
}

// Replay check (code review 10 #10). On each app link a stream's timestamps must grow. The drone may send one stream
// over two app links (the UDP bridge copies it to the local radio and to LTE): the slower copy then arrives with a
// timestamp already seen on the faster link and is not a replay. On another link a packet is therefore dropped only
// when it is more than 5 s older than the newest packet of its stream on any link (code review of #10).
bool MAVLinkSigning::_freshStream(uint8_t chan, int keyId, const mavlink_message_t& msg)
{
    MAVLinkSigning* self = instance();
    DroneKey* k = nullptr;
    for (DroneKey& d : self->_keys) {
        if (d.id == keyId) {
            k = &d;
            break;
        }
    }
    if (!k) {
        return true;
    }
    uint64_t ts = 0;
    std::memcpy(&ts, msg.signature + 1, 6);
    const int link = msg.signature[0];
    const quint32 stream = (static_cast<quint32>(msg.sysid) << 16) | (static_cast<quint32>(msg.compid) << 8) | static_cast<quint32>(link);
    const quint32 chanStream = stream | (static_cast<quint32>(chan) << 24);
    const char* why = nullptr;
    auto ci = k->chanStreams.constFind(chanStream);
    auto it = k->streams.constFind(stream);
    if (ci != k->chanStreams.constEnd()) {
        if (ts <= ci.value()) {
            why = "its stream had a newer packet on this link";
        } else if (it != k->streams.constEnd() && ts + kOtherLinkSlack < it.value()) {
            why = "more than 5 s older than its stream on another link";    // a recording played into a quiet link
        }
    } else if (it != k->streams.constEnd()) {
        if (ts + kOtherLinkSlack < it.value()) {
            why = "more than 5 s older than its stream on another link";
        }
    } else {
        const quint64 newest = k->shared ? 0 : k->newest.value(link);
        if (newest && ts + kNewStreamSlack < newest) {
            why = "more than 60 s older than this drone's newest packet";
        }
    }
    if (!why) {
        k->chanStreams.insert(chanStream, ts);
        if (it == k->streams.constEnd() || ts > it.value()) {
            k->streams.insert(stream, ts);
        }
    }
    if (why) {
        const quint64 tag = (static_cast<quint64>(keyId) << 32) | stream;
        if (!s_replayLogged.contains(tag)) {
            s_replayLogged.insert(tag);
            self->logEvent(QStringLiteral("replayed signed packets dropped (system %1, component %2, drone link %3, key %4): %5")
                           .arg(msg.sysid).arg(msg.compid).arg(link).arg(self->keyFingerprint(keyId), QString::fromLatin1(why)));
        }
        return false;
    }
    if (!k->shared && ts > k->newest.value(link)) {
        k->newest.insert(link, ts);
        s_newestDirty = true;
        if (!s_newestSaved.isValid() || s_newestSaved.elapsed() >= kNewestSaveMs) {
            self->_saveNewest();
        }
    }
    return true;
}

void MAVLinkSigning::_bindSystem(uint8_t sysid, int keyId)
{
    if (s_sysKey[sysid] != keyId) {
        s_sysKey[sysid] = keyId;
        emit instance()->systemKeyChanged(sysid);
    }
}

/// The channel (and channel 0, see clearChannel) signs its outgoing packets with this key
void MAVLinkSigning::_useKeyOnChannel(uint8_t chan, int keyId)
{
    const QByteArray key = instance()->keyBytes(keyId);
    if (key.size() != 32) {
        return;
    }
    const uint64_t ts = s_signing[chan].timestamp;
    s_chanKey[chan] = keyId;
    configureChannel(chan, key);
    if (s_signing[chan].timestamp < ts) {
        s_signing[chan].timestamp = ts;     // never go back in time on a stream the drone already saw
    }
    if (chan != MAVLINK_COMM_0 && s_chanKey[MAVLINK_COMM_0] != keyId) {
        const uint64_t ts0 = s_signing[MAVLINK_COMM_0].timestamp;
        s_chanKey[MAVLINK_COMM_0] = keyId;
        configureChannel(MAVLINK_COMM_0, key);
        if (s_signing[MAVLINK_COMM_0].timestamp < ts0) {
            s_signing[MAVLINK_COMM_0].timestamp = ts0;
        }
    }
}

bool MAVLinkSigning::confirmBoard(uint8_t sysid, const QString& boardHash)
{
    const int keyId = s_sysKey[sysid];
    if (!keyId || boardHash.isEmpty()) {
        return true;
    }
    for (DroneKey& k : _keys) {
        if (k.id != keyId) {
            continue;
        }
        if (k.boards.contains(boardHash)) {
            if (s_refusedKey[sysid] == keyId || s_boardPending.test(sysid)) {
                s_refusedKey[sysid] = 0;    // the drone that key was made for: trusted again
                s_boardPending.reset(sysid);
                logEvent(QStringLiteral("system %1: board matches key %2 again").arg(sysid).arg(fingerprintOf(k.key)));
                for (int c = 0; c < MAVLINK_COMM_NUM_BUFFERS; c++) {
                    if (s_inUse[c]) {
                        emit channelStateChanged(c, s_state[c]);
                    }
                }
            }
            return true;
        }
        if (k.shared || k.boards.isEmpty()) {
            k.boards.append(boardHash);
            _saveKeys();
            logEvent(QStringLiteral("key %1 is used by system %2 (board recorded)").arg(fingerprintOf(k.key)).arg(sysid));
            return true;
        }
        // a key made for one drone, signed by another board: a copied key, never this drone's
        const bool known = (s_refusedKey[sysid] == keyId);
        s_refusedKey[sysid] = keyId;
        s_boardPending.reset(sysid);
        if (!s_boardRefused.test(sysid)) {
            s_boardRefused.set(sysid);
            if (!known) logEvent(QStringLiteral("system %1 signs with key %2, but its board is not the drone that key was made for: refused")
                     .arg(sysid).arg(fingerprintOf(k.key)));
            for (int c = 0; c < MAVLINK_COMM_NUM_BUFFERS; c++) {
                if (s_inUse[c]) {
                    emit channelStateChanged(c, s_state[c]);
                }
            }
        }
        return false;
    }
    return true;
}

void MAVLinkSigning::_setState(uint8_t chan, State state)
{
    if (s_state[chan] != state) {
        s_state[chan] = state;
        emit instance()->channelStateChanged(chan, state);
    }
}

void MAVLinkSigning::_applyToAllChannels()
{
    for (int i = 0; i < MAVLINK_COMM_NUM_BUFFERS; i++) {
        if (s_inUse[i]) {
            initChannel(static_cast<uint8_t>(i));
        } else if (i == MAVLINK_COMM_0) {
            clearChannel(MAVLINK_COMM_0);       // keeps channel-0 signing while a key exists (see clearChannel)
        }
    }
}

//-----------------------------------------------------------------------------
// SETUP_SIGNING

/// AQGC: the bytes without any MAVLink 2 SETUP_SIGNING (256) frame. A buffer the walk cannot follow (not starting
/// at a frame, cut frame) is dropped whole when it might hold one, never written with the key in it.
QByteArray MAVLinkSigning::withoutSetupSigning(const QByteArray& bytes)
{
    QByteArray out;
    int i = 0;
    while (i < bytes.size()) {
        const uint8_t magic = static_cast<uint8_t>(bytes.at(i));
        int frameLen = 0;
        uint32_t msgid = 0;
        if (magic == MAVLINK_STX && i + 10 <= bytes.size()) {
            const uint8_t len = static_cast<uint8_t>(bytes.at(i + 1));
            const uint8_t incompat = static_cast<uint8_t>(bytes.at(i + 2));
            frameLen = 10 + len + 2 + ((incompat & MAVLINK_IFLAG_SIGNED) ? MAVLINK_SIGNATURE_BLOCK_LEN : 0);
            msgid = static_cast<uint8_t>(bytes.at(i + 7)) | (static_cast<uint32_t>(static_cast<uint8_t>(bytes.at(i + 8))) << 8)
                    | (static_cast<uint32_t>(static_cast<uint8_t>(bytes.at(i + 9))) << 16);
        } else if (magic == MAVLINK_STX_MAVLINK1 && i + 6 <= bytes.size()) {
            frameLen = 6 + static_cast<uint8_t>(bytes.at(i + 1)) + 2;
            msgid = static_cast<uint8_t>(bytes.at(i + 5));      // MAVLink 1 has no SETUP_SIGNING (id above 255)
        }
        if (frameLen == 0 || i + frameLen > bytes.size()) {
            // not a frame start or a cut frame: keep the rest only if it cannot hold a SETUP_SIGNING
            const QByteArray rest = bytes.mid(i);
            if (rest.size() < MAVLINK_MSG_ID_SETUP_SIGNING_LEN) {
                out.append(rest);
            }
            break;
        }
        if (msgid != MAVLINK_MSG_ID_SETUP_SIGNING) {
            out.append(bytes.mid(i, frameLen));
        }
        i += frameLen;
    }
    return out;
}


void MAVLinkSigning::packSetupSigning(uint8_t chan, uint8_t ownSysId, uint8_t ownCompId, uint8_t targetSys, uint8_t targetComp,
                                      const QByteArray& key, uint64_t timestamp, mavlink_message_t* msg)
{
    uint8_t keyBytes[32] = {};
    if (key.size() == 32) {
        std::memcpy(keyBytes, key.constData(), 32);
    }
    mavlink_msg_setup_signing_pack_chan(ownSysId, ownCompId, chan, msg, targetSys, targetComp, keyBytes, timestamp);
    std::memset(keyBytes, 0, sizeof(keyBytes));
}

//-----------------------------------------------------------------------------
// Key

QByteArray MAVLinkSigning::createKey()
{
    QByteArray key(32, Qt::Uninitialized);
    quint32 words[8];
    QRandomGenerator::system()->generate(std::begin(words), std::end(words));
    std::memcpy(key.data(), words, 32);
    std::memset(words, 0, sizeof(words));
    return key;
}

const MAVLinkSigning::DroneKey* MAVLinkSigning::_find(int keyId) const
{
    for (const DroneKey& k : _keys) {
        if (k.id == keyId) {
            return &k;
        }
    }
    return nullptr;
}

QByteArray MAVLinkSigning::keyBytes(int keyId) const
{
    const DroneKey* k = _find(keyId);
    return k ? k->key : QByteArray();
}

QString MAVLinkSigning::keyFingerprint(int keyId) const
{
    const DroneKey* k = _find(keyId);
    return k ? fingerprintOf(k->key) : QString();
}

QDateTime MAVLinkSigning::keyDate(int keyId) const
{
    const DroneKey* k = _find(keyId);
    return k ? k->date : QDateTime();
}

bool MAVLinkSigning::keyShared(int keyId) const
{
    const DroneKey* k = _find(keyId);
    return k && k->shared;
}

QList<int> MAVLinkSigning::keyIds() const
{
    QList<int> ids;
    for (const DroneKey& k : _keys) {
        ids.append(k.id);
    }
    return ids;
}

int MAVLinkSigning::keyBoardCount(int keyId) const
{
    const DroneKey* k = _find(keyId);
    return k ? k->boards.count() : 0;
}

int MAVLinkSigning::_addKey(const QByteArray& key, const QString& boardHash, bool shared)
{
    DroneKey k;
    k.id = _nextId++;
    k.key = key;
    k.date = QDateTime::currentDateTime();
    k.shared = shared;
    if (!boardHash.isEmpty()) {
        k.boards.append(boardHash);
    }
    _keys.append(k);
    return k.id;
}

/// Delete a key: every system bound to it is unbound, channels signing with it send unsigned again
void MAVLinkSigning::_deleteKey(int keyId)
{
    for (int i = 0; i < _keys.count(); i++) {
        if (_keys[i].id == keyId) {
            _keys[i].key.fill('\0');
            _keys.removeAt(i);
            break;
        }
    }
    for (int sysid = 0; sysid < 256; sysid++) {
        if (s_sysPending[sysid] == keyId) {
            s_sysPending[sysid] = 0;
        }
        if (s_refusedKey[sysid] == keyId) {
            s_refusedKey[sysid] = 0;
            s_boardPending.reset(static_cast<size_t>(sysid));
        }
        if (s_sysKey[sysid] == keyId) {
            s_sysKey[sysid] = 0;
            s_boardRefused.reset(static_cast<size_t>(sysid));
            for (int c = 0; c < MAVLINK_COMM_NUM_BUFFERS; c++) {
                s_protectedSys[c].reset(static_cast<size_t>(sysid));
            }
            emit systemKeyChanged(sysid);
        }
    }
    for (int c = 0; c < MAVLINK_COMM_NUM_BUFFERS; c++) {
        if (s_chanKey[c] == keyId) {
            s_chanKey[c] = 0;
            configureChannel(static_cast<uint8_t>(c), QByteArray());
        }
    }
}

int MAVLinkSigning::beginPairing(uint8_t chan, uint8_t sysid, const QByteArray& key, const QString& boardHash)
{
    if (key.size() != 32) {
        return 0;
    }
    const int keyId = _addKey(key, boardHash, false);
    _saveKeys();
    s_sysPending[sysid] = keyId;
    if (chan < MAVLINK_COMM_NUM_BUFFERS) {
        _useKeyOnChannel(chan, keyId);
    }
    logEvent(QStringLiteral("pairing system %1: new key %2 sent").arg(sysid).arg(fingerprintOf(key)));
    emit keyChanged();
    return keyId;
}

void MAVLinkSigning::finishPairing(uint8_t sysid, int keyId)
{
    if (!_find(keyId)) {
        return;
    }
    s_sysPending[sysid] = 0;
    const int oldId = s_sysKey[sysid];
    const DroneKey* nk = _find(keyId);
    const QStringList boards = nk ? nk->boards : QStringList();
    _bindSystem(sysid, keyId);
    if (oldId && oldId != keyId) {
        for (DroneKey& k : _keys) {
            if (k.id == oldId && k.shared) {
                for (const QString& b : boards) {
                    k.boards.removeAll(b);      // the shared key stays for the other drones that use it
                }
            }
        }
        const DroneKey* ok = _find(oldId);
        if (ok && !ok->shared) {
            logEvent(QStringLiteral("old key %1 of system %2 deleted").arg(fingerprintOf(ok->key)).arg(sysid));
            _deleteKey(oldId);
        }
    }
    // the drone's old key may also be a per-drone key of this board from an earlier pairing that was not bound now
    QList<int> stale;
    for (const DroneKey& k : _keys) {
        if (k.id != keyId && !k.shared) {
            for (const QString& b : boards) {
                if (k.boards.contains(b)) {
                    stale.append(k.id);
                    break;
                }
            }
        }
    }
    for (int id : stale) {
        _deleteKey(id);
    }
    _saveKeys();
    logEvent(QStringLiteral("system %1 paired, key %2").arg(sysid).arg(keyFingerprint(keyId)));
    emit keyChanged();
}

void MAVLinkSigning::cancelPairing(uint8_t chan, uint8_t sysid, int keyId)
{
    if (s_sysPending[sysid] == keyId) {
        s_sysPending[sysid] = 0;
    }
    logEvent(QStringLiteral("the drone did not take key %1: deleted").arg(keyFingerprint(keyId)));
    _deleteKey(keyId);
    // sign with the drone's old key again (or unsigned when it had none)
    if (chan < MAVLINK_COMM_NUM_BUFFERS && s_sysKey[sysid]) {
        _useKeyOnChannel(chan, s_sysKey[sysid]);
    }
    _saveKeys();
    emit keyChanged();
}

void MAVLinkSigning::abandonPairing(uint8_t sysid, int keyId)
{
    if (s_sysPending[sysid] == keyId) {
        s_sysPending[sysid] = 0;
    }
    logEvent(QStringLiteral("system %1 did not confirm its first key %2 in time: key kept, taken when the drone signs with it")
             .arg(sysid).arg(keyFingerprint(keyId)));
    emit keyChanged();
}

void MAVLinkSigning::removeSystemKey(uint8_t sysid)
{
    const int keyId = s_sysKey[sysid];
    const DroneKey* k = _find(keyId);
    if (!k) {
        return;
    }
    const QString fp = fingerprintOf(k->key);
    if (k->shared) {
        // the other drones keep the shared key: only this system is unbound
        _bindSystem(sysid, 0);
        for (int c = 0; c < MAVLINK_COMM_NUM_BUFFERS; c++) {
            s_protectedSys[c].reset(sysid);
            if (s_chanKey[c] == keyId && s_inUse[c]) {
                s_chanKey[c] = 0;
                configureChannel(static_cast<uint8_t>(c), QByteArray());
            }
        }
        logEvent(QStringLiteral("key %1 removed from system %2 (shared key kept for the other drones)").arg(fp).arg(sysid));
    } else {
        _deleteKey(keyId);
        logEvent(QStringLiteral("key %1 of system %2 removed").arg(fp).arg(sysid));
    }
    _saveKeys();
    _applyToAllChannels();
    emit keyChanged();
}

void MAVLinkSigning::setKey(const QByteArray& key)
{
    if (key.size() != 32) {
        return;
    }
    const bool change = hasKey();
    while (!_keys.isEmpty()) {
        _deleteKey(_keys.first().id);
    }
    _addKey(key, QString(), true);
    _saveKeys();
    _applyToAllChannels();
    logEvent(QStringLiteral("key %1, fingerprint %2").arg(change ? QStringLiteral("changed") : QStringLiteral("set"), fingerprint()));
    emit keyChanged();
}

void MAVLinkSigning::reloadKeys()
{
    if (s_newestDirty) {
        _saveNewest();      // as at app exit
    }
    while (!_keys.isEmpty()) {
        _deleteKey(_keys.first().id);     // the settings stay
    }
    _loadKeys();
}

void MAVLinkSigning::removeKey()
{
    if (!hasKey() && _unreadable.isEmpty()) {
        return;
    }
    const int n = _keys.count();
    while (!_keys.isEmpty()) {
        _deleteKey(_keys.first().id);
    }
    _unreadable.clear();    // Delete my data: also the keys this PC could not read
    QSettings settings;
    settings.remove(QString::fromLatin1(kGroup));
    _applyToAllChannels();
    logEvent(QStringLiteral("all keys removed (%1)").arg(n));
    emit keyChanged();
}

static QByteArray unprotectStored(const QByteArray& stored, const QString& protect)
{
    // "dpapi" (Windows) / "aks" (Android Keystore, bug #41571): only the platform that wrote it can read it
    if (protect != QStringLiteral("none") && protect == SecureStore::protectTag()) {
        return SecureStore::unprotect(stored);
    }
    if (protect == QStringLiteral("none")) {
        return stored;
    }
    return QByteArray();
}

void MAVLinkSigning::_loadKeys()
{
    _unreadable.clear();
    QSettings settings;
    settings.beginGroup(QString::fromLatin1(kGroup));
    bool migrated = false;
    bool reprotect = false;     // a key stored without OS protection where it is available now (Android Keystore)
    // the single app key of older versions: a shared key (every drone paired with it stays paired)
    const QByteArray old = QByteArray::fromBase64(settings.value(QString::fromLatin1(kKeyKey)).toByteArray());
    if (!old.isEmpty()) {
        const QByteArray key = unprotectStored(old, settings.value(QString::fromLatin1(kProtectKey)).toString());
        if (key.size() == 32) {
            const int id = _addKey(key, QString(), true);
            _keys.last().date = settings.value(QString::fromLatin1(kDateKey)).toDateTime();
            Q_UNUSED(id)
        } else {
            qCWarning(MAVLinkSigningLog) << "stored link key cannot be read (another user or PC?): links are not signed";
            logEvent(QStringLiteral("stored key cannot be read"));
            // kept as it was (as a shared drone entry), never deleted by the migration
            QVariantMap raw;
            raw.insert(QString::fromLatin1(kKeyKey), settings.value(QString::fromLatin1(kKeyKey)));
            raw.insert(QString::fromLatin1(kProtectKey), settings.value(QString::fromLatin1(kProtectKey)));
            raw.insert(QString::fromLatin1(kDateKey), settings.value(QString::fromLatin1(kDateKey)));
            raw.insert(QString::fromLatin1(kSharedKey), true);
            _unreadable.append(raw);
        }
        migrated = true;
    }
    const int n = settings.beginReadArray(QString::fromLatin1(kDrones));
    for (int i = 0; i < n; i++) {
        settings.setArrayIndex(i);
        const QByteArray key = unprotectStored(QByteArray::fromBase64(settings.value(QString::fromLatin1(kKeyKey)).toByteArray()),
                                               settings.value(QString::fromLatin1(kProtectKey)).toString());
        if (key.size() != 32) {
            qCWarning(MAVLinkSigningLog) << "a stored drone key cannot be read (another user or PC?)";
            logEvent(QStringLiteral("a stored drone key cannot be read"));
            // written back as it was by every save (a save rewrites the group): it may be readable again later
            QVariantMap raw;
            for (const QString& name : settings.childKeys()) {
                raw.insert(name, settings.value(name));
            }
            _unreadable.append(raw);
            continue;
        }
        if (settings.value(QString::fromLatin1(kProtectKey)).toString() == QStringLiteral("none") && SecureStore::osProtected()) {
            reprotect = true;
        }
        _addKey(key, QString(), settings.value(QString::fromLatin1(kSharedKey)).toBool());
        _keys.last().date = settings.value(QString::fromLatin1(kDateKey)).toDateTime();
        _keys.last().boards = settings.value(QString::fromLatin1(kBoardsKey)).toStringList();
        _keys.last().stored = i;
        for (const QString& entry : settings.value(QString::fromLatin1(kNewestKey)).toStringList()) {
            const int colon = entry.indexOf(QLatin1Char(':'));
            bool okLink = false, okTs = false;
            const int link = entry.left(colon).toInt(&okLink);
            const quint64 ts = entry.mid(colon + 1).toULongLong(&okTs);
            if (colon > 0 && okLink && okTs && link >= 0 && link < 256) {
                _keys.last().newest.insert(link, ts);
            }
        }
    }
    settings.endArray();
    settings.endGroup();
    if (migrated) {
        _saveKeys();
        logEvent(QStringLiteral("the app key of an older version is kept as a shared key"));
    } else if (reprotect) {
        _saveKeys();
        logEvent(QStringLiteral("link keys moved to the OS key store"));
    }
}

void MAVLinkSigning::_saveKeys()
{
    s_newestDirty = false;
    s_newestSaved.start();
    QSettings settings;
    settings.remove(QString::fromLatin1(kGroup));
    if (_keys.isEmpty() && _unreadable.isEmpty()) {
        return;
    }
    settings.beginGroup(QString::fromLatin1(kGroup));
    settings.beginWriteArray(QString::fromLatin1(kDrones), _keys.count() + _unreadable.count());
    for (int i = 0; i < _keys.count(); i++) {
        const DroneKey& k = _keys[i];
        QByteArray stored;
        QString protect;
        if (SecureStore::osProtected()) {
            stored = SecureStore::protect(k.key);
            protect = SecureStore::protectTag();
        }
        if (stored.isEmpty()) {
            // no OS key store (or it failed): the key is in the app-private settings (per-app storage)
            stored = k.key;
            protect = QStringLiteral("none");
            qCWarning(MAVLinkSigningLog) << "no OS key store: the link key is kept in the app-private settings";
        }
        settings.setArrayIndex(i);
        _keys[i].stored = i;
        settings.setValue(QString::fromLatin1(kKeyKey), stored.toBase64());
        settings.setValue(QString::fromLatin1(kProtectKey), protect);
        settings.setValue(QString::fromLatin1(kDateKey), k.date);
        settings.setValue(QString::fromLatin1(kBoardsKey), k.boards);
        settings.setValue(QString::fromLatin1(kSharedKey), k.shared);
        if (!k.newest.isEmpty()) {
            QStringList newest;
            for (auto it = k.newest.constBegin(); it != k.newest.constEnd(); ++it) {
                newest.append(QStringLiteral("%1:%2").arg(it.key()).arg(it.value()));
            }
            settings.setValue(QString::fromLatin1(kNewestKey), newest);
        }
    }
    for (int i = 0; i < _unreadable.count(); i++) {
        settings.setArrayIndex(_keys.count() + i);
        for (auto it = _unreadable[i].constBegin(); it != _unreadable[i].constEnd(); ++it) {
            settings.setValue(it.key(), it.value());
        }
    }
    settings.endArray();
    settings.endGroup();
}

/// The newest timestamps of the per-drone keys into their saved entries. _saveKeys() is not used for this: it
/// rewrites every key and leaves out one this PC could not read at start (it would then be lost every 30 s).
void MAVLinkSigning::_saveNewest()
{
    s_newestDirty = false;
    s_newestSaved.start();
    QSettings settings;
    for (const DroneKey& k : _keys) {
        if (k.stored < 0 || k.shared || k.newest.isEmpty()) {
            continue;
        }
        QStringList newest;
        for (auto it = k.newest.constBegin(); it != k.newest.constEnd(); ++it) {
            newest.append(QStringLiteral("%1:%2").arg(it.key()).arg(it.value()));
        }
        settings.setValue(QStringLiteral("%1/%2/%3/%4").arg(QString::fromLatin1(kGroup), QString::fromLatin1(kDrones))
                          .arg(k.stored + 1).arg(QString::fromLatin1(kNewestKey)), newest);
    }
}

//-----------------------------------------------------------------------------
// Security log

QString MAVLinkSigning::securityLogPath() const
{
    return SecurityLog::path();
}

void MAVLinkSigning::logEvent(const QString& text)
{
    SecurityLog::write(QStringLiteral("MAVLink signing"), text);
    qCDebug(MAVLinkSigningLog) << text;
}

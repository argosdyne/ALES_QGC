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
    const char*     kKeyKey     = "key";
    const char*     kProtectKey = "protect";
    const char*     kDateKey    = "date";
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
    // Systems that signed with our key on any link (this session, this key). Their autopilot must sign on every link:
    // a new link starts "not protected", so unsigned packets as system 1 / component 1 on another UDP port were taken
    // and the vehicle adopted that link (code review 7 #7). Cleared when the key changes.
    std::bitset<256>            s_pairedSys;

    // The library's own receive checks are turned off (this callback accepts everything, so mavlink_helpers.h never
    // checks or drops a packet). MAVLinkSigning::packetReceived() decides instead: it checks the key (signature hash)
    // but not the timestamps, because a drone without GPS time lets its signing clock fall behind and the library
    // would then drop all its telemetry ("old timestamp" for a new stream). Replay protection of commands is done by
    // the drone, which checks our timestamps.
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
    _loadKey();
    if (hasKey()) {
        configureChannel(MAVLINK_COMM_0, _key);  // see clearChannel: plain _pack() / _encode() use channel 0
    }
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
    return fingerprintOf(_key);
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
    _setState(chan, configureChannel(chan, self->_key) ? StateNotProtected : StateNoKey);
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
    // Channel 0 keeps signing while a key exists: older code packs messages for the vehicle with the plain
    // mavlink_msg_*_pack() / _encode() (channel 0) and sends them on the vehicle link.
    if (chan == MAVLINK_COMM_0 && configureChannel(chan, instance()->_key)) {
        _setState(chan, StateNoKey);
        return;
    }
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
        if (signatureMatches(msg, s_signing[chan].secret_key)) {
            s_otherKeySys[chan].reset(msg.sysid);
            _markSystem(s_protectedSys[chan], chan, msg.sysid);
            s_pairedSys.set(msg.sysid);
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
            if (s_state[chan] != StateProtected) {
                _setState(chan, StateProtected);
                uint64_t ts = 0;
                std::memcpy(&ts, msg.signature + 1, 6);
                const double behind = (static_cast<double>(now) - static_cast<double>(ts)) / 1e5;
                self->logEvent(QStringLiteral("link %1 protected: signed packets from system %2 (drone signing time %3 s behind this tablet)")
                               .arg(chan).arg(msg.sysid).arg(behind, 0, 'f', 1));
            }
            return true;
        }
        // signed with another key. A system that signed with our key on any link is paired: its packets with
        // another key are dropped on every link, also on one where it has not signed yet (a new UDP port could
        // otherwise carry a forged stream that becomes the primary link; code review 8 #2)
        if (!s_protectedSys[chan].test(msg.sysid) && !s_pairedSys.test(msg.sysid)) {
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
        // a paired system: a packet with another key is not from it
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
    if (s_otherKeySys[chan].test(sysid)) {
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
    if (chan >= MAVLINK_COMM_NUM_BUFFERS || !instance()->hasKey() || !s_pairedSys.test(msg.sysid)) {
        return true;    // no key, or this system never signed with our key: accept its unsigned packets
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
    // s_pairedSys was cleared only on a key change: another drone with the same id stayed hidden on every link until
    // the app restarted (code review 8 #15). The paired drone is known again from its first signed packet.
    if (s_pairedSys.test(sysid)) {
        s_pairedSys.reset(sysid);
        instance()->logEvent(QStringLiteral("system %1 disconnected: its id is not paired any more until it signs again").arg(sysid));
    }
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

void MAVLinkSigning::setKey(const QByteArray& key)
{
    if (key.size() != 32) {
        return;
    }
    const bool change = hasKey();
    _key = key;
    _keyDate = QDateTime::currentDateTime();
    _saveKey();
    s_pairedSys.reset();
    _applyToAllChannels();
    logEvent(QStringLiteral("key %1, fingerprint %2").arg(change ? QStringLiteral("changed") : QStringLiteral("set"), fingerprint()));
    emit keyChanged();
}

void MAVLinkSigning::removeKey()
{
    if (!hasKey()) {
        return;
    }
    const QString fp = fingerprint();
    _key.fill('\0');
    _key.clear();
    _keyDate = QDateTime();
    QSettings settings;
    settings.remove(QString::fromLatin1(kGroup));
    s_pairedSys.reset();
    _applyToAllChannels();
    logEvent(QStringLiteral("key removed, fingerprint %1").arg(fp));
    emit keyChanged();
}

void MAVLinkSigning::_loadKey()
{
    QSettings settings;
    settings.beginGroup(QString::fromLatin1(kGroup));
    const QByteArray stored = QByteArray::fromBase64(settings.value(QString::fromLatin1(kKeyKey)).toByteArray());
    const QString protect = settings.value(QString::fromLatin1(kProtectKey)).toString();
    _keyDate = settings.value(QString::fromLatin1(kDateKey)).toDateTime();
    settings.endGroup();
    if (stored.isEmpty()) {
        return;
    }
    QByteArray key;
    if (protect == QStringLiteral("dpapi") && SecureStore::osProtected()) {
        key = SecureStore::unprotect(stored);
    }
    if (protect == QStringLiteral("none")) {
        key = stored;
    }
    if (key.size() == 32) {
        _key = key;
    } else {
        qCWarning(MAVLinkSigningLog) << "stored link key cannot be read (another user or PC?): links are not signed";
        logEvent(QStringLiteral("stored key cannot be read"));
    }
}

void MAVLinkSigning::_saveKey()
{
    QByteArray stored;
    QString protect;
    if (SecureStore::osProtected()) {
        stored = SecureStore::protect(_key);
        protect = QStringLiteral("dpapi");
    }
    if (stored.isEmpty()) {
        // TODO(AQGC): Android Keystore. Until then the key is in the app-private settings (per-app storage, no keystore).
        stored = _key;
        protect = QStringLiteral("none");
        qCWarning(MAVLinkSigningLog) << "no OS key store: the link key is kept in the app-private settings";
    }
    QSettings settings;
    settings.beginGroup(QString::fromLatin1(kGroup));
    settings.setValue(QString::fromLatin1(kKeyKey), stored.toBase64());
    settings.setValue(QString::fromLatin1(kProtectKey), protect);
    settings.setValue(QString::fromLatin1(kDateKey), _keyDate);
    settings.endGroup();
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

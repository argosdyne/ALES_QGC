// Qt Quick Test runner for the Simple UI. Provides the `globals` context property the app sets in MainRootWindow.
#include <QtQuickTest>
#include <QQmlEngine>
#include <QtQml>
#include <QQmlContext>
#include <QQmlPropertyMap>
#include <QSettings>
#include <QTemporaryDir>

#include <cstring>
#include "MAVLinkSigning.h"
#include "JoystickHelpers.h"
#include "ParameterRetryRules.h"
#include "MAVLinkLossRules.h"

// QGCApplication.cc owns the channel status array in the app (MAVLINK_EXTERNAL_RX_STATUS)
mavlink_status_t m_mavlink_status[MAVLINK_COMM_NUM_BUFFERS];

// MAVLink signing (S66) test hooks for tst_signing.qml
class SigningTest : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    static QByteArray keyOf(int b) { return QByteArray(32, static_cast<char>(b)); }
    Q_INVOKABLE void    setKey      (int b)     { MAVLinkSigning::instance()->setKey(keyOf(b)); }
    Q_INVOKABLE void    removeKey   ()          { MAVLinkSigning::instance()->removeKey(); }
    Q_INVOKABLE bool    hasKey      ()          { return MAVLinkSigning::instance()->hasKey(); }
    Q_INVOKABLE QString fingerprint ()          { return MAVLinkSigning::instance()->fingerprint(); }
    Q_INVOKABLE QString fingerprintOf(int b)    { return MAVLinkSigning::fingerprintOf(keyOf(b)); }
    Q_INVOKABLE double  timestampNow()          { return static_cast<double>(MAVLinkSigning::timestampNow()); }
    Q_INVOKABLE void    initChannel (int c)     { MAVLinkSigning::initChannel(static_cast<uint8_t>(c)); }
    Q_INVOKABLE void    clearChannel(int c)     { MAVLinkSigning::clearChannel(static_cast<uint8_t>(c)); }
    Q_INVOKABLE void    forgetSystem(int s)     { MAVLinkSigning::forgetSystem(static_cast<uint8_t>(s)); }
    Q_INVOKABLE int     state       (int c)     { return MAVLinkSigning::channelState(static_cast<uint8_t>(c)); }
    Q_INVOKABLE double  channelTimestamp(int c) { return static_cast<double>(MAVLinkSigning::channelTimestamp(static_cast<uint8_t>(c))); }
    // one key per drone (code review 10 #26); board = any text (a board id hash in the app)
    Q_INVOKABLE int     keyCount    ()          { return MAVLinkSigning::instance()->keyCount(); }
    /// S66 key list (bug #41553): "fingerprint|shared|drones" per key, oldest first
    Q_INVOKABLE QStringList keyList ()
    {
        MAVLinkSigning* s = MAVLinkSigning::instance();
        QStringList list;
        for (int id : s->keyIds()) {
            list.append(QStringLiteral("%1|%2|%3").arg(s->keyFingerprint(id)).arg(s->keyShared(id) ? 1 : 0).arg(s->keyBoardCount(id)));
        }
        return list;
    }
    Q_INVOKABLE int     beginPairing(int c, int sysid, int b, const QString& board)
    { return MAVLinkSigning::instance()->beginPairing(static_cast<uint8_t>(c), static_cast<uint8_t>(sysid), keyOf(b), board); }
    Q_INVOKABLE void    cancelPairing(int c, int sysid, int keyId)
    { MAVLinkSigning::instance()->cancelPairing(static_cast<uint8_t>(c), static_cast<uint8_t>(sysid), keyId); }
    Q_INVOKABLE void    removeSystemKey(int sysid) { MAVLinkSigning::instance()->removeSystemKey(static_cast<uint8_t>(sysid)); }
    Q_INVOKABLE bool    confirmBoard(int sysid, const QString& board) { return MAVLinkSigning::instance()->confirmBoard(static_cast<uint8_t>(sysid), board); }
    /// fingerprint of the key a system is bound to ("" = none)
    Q_INVOKABLE QString systemKey   (int sysid) { return MAVLinkSigning::instance()->keyFingerprint(MAVLinkSigning::keyIdForSystem(static_cast<uint8_t>(sysid))); }
    Q_INVOKABLE int     systemState (int c, int sysid) { return MAVLinkSigning::systemState(static_cast<uint8_t>(c), static_cast<uint8_t>(sysid)); }
    /// the key a channel signs its outgoing packets with: keyOf(b) -> b, unsigned -> 0, another key -> -1
    Q_INVOKABLE int     channelSignsWith(int c)
    {
        const mavlink_status_t* st = mavlink_get_channel_status(static_cast<uint8_t>(c));
        if (!st->signing || !(st->signing->flags & MAVLINK_SIGNING_FLAG_SIGN_OUTGOING)) return 0;
        for (int b = 1; b < 256; b++) {
            if (std::memcmp(st->signing->secret_key, keyOf(b).constData(), 32) == 0) return b;
        }
        return -1;
    }
    /// bytes as a link sends them: "s" = SETUP_SIGNING (signed with key 7 when signed), "h" = HEARTBEAT, "x" = 3 junk
    /// bytes; returns what MAVLinkSigning::withoutSetupSigning keeps as a list of "s" / "h" / "?<n>"
    Q_INVOKABLE QString tlogKeeps(const QString& frames, bool sign = false)
    {
        const uint8_t packChan = MAVLINK_COMM_NUM_BUFFERS - 1;
        mavlink_status_t* st = mavlink_get_channel_status(packChan);
        std::memset(st, 0, sizeof(*st));
        mavlink_signing_t sg;
        std::memset(&sg, 0, sizeof(sg));
        if (sign) {
            sg.flags = MAVLINK_SIGNING_FLAG_SIGN_OUTGOING; sg.timestamp = 1;
            const QByteArray k = keyOf(7); std::memcpy(sg.secret_key, k.constData(), 32);
            st->signing = &sg;
        }
        QByteArray bytes;
        for (const QChar c : frames) {
            mavlink_message_t msg;
            if (c == QLatin1Char('x')) { bytes.append("\x01\x02\x03", 3); continue; }
            if (c == QLatin1Char('s')) {
                MAVLinkSigning::packSetupSigning(packChan, 255, 190, 1, 1, keyOf(9), 12345, &msg);
            } else {
                mavlink_msg_heartbeat_pack_chan(255, 190, packChan, &msg, MAV_TYPE_GCS, MAV_AUTOPILOT_INVALID, 0, 0, 0);
            }
            uint8_t buf[MAVLINK_MAX_PACKET_LEN];
            const uint16_t n = mavlink_msg_to_send_buffer(buf, &msg);
            bytes.append(reinterpret_cast<const char*>(buf), n);
        }
        st->signing = nullptr;
        const QByteArray kept = MAVLinkSigning::withoutSetupSigning(bytes);
        if (kept.contains(keyOf(9))) {
            return QStringLiteral("KEY");
        }
        QString out;
        int i = 0;
        while (i < kept.size()) {
            const uint8_t magic = static_cast<uint8_t>(kept.at(i));
            if (magic != MAVLINK_STX || i + 10 > kept.size()) { out += QStringLiteral("?%1").arg(kept.size() - i); break; }
            const int len = 12 + static_cast<uint8_t>(kept.at(i + 1)) + ((static_cast<uint8_t>(kept.at(i + 2)) & MAVLINK_IFLAG_SIGNED) ? 13 : 0);
            const uint32_t id = static_cast<uint8_t>(kept.at(i + 7)) | (static_cast<uint8_t>(kept.at(i + 8)) << 8);
            out += id == MAVLINK_MSG_ID_SETUP_SIGNING ? QStringLiteral("s") : QStringLiteral("h");
            i += len;
        }
        return out;
    }
    /// a packet from a drone (system sysId, default 1): msgId 0 = HEARTBEAT, 109 = RADIO_STATUS, 4 = PING (from
    /// component compId, default 240 = UDP bridge); signKey 0 = unsigned, else signed with keyOf(signKey);
    /// droneAgeSec = how far the drone signing clock is behind ours. Like a real drone, a stream's timestamps only grow
    /// (at least +1 per packet), so two packets in the same millisecond are not a replay (code review 10 #10).
    Q_INVOKABLE bool    feed(int chan, int msgId, int signKey, double droneAgeSec = 0, int sysId = 1, int compId = 240)
    {
        const int streamComp = (msgId == MAVLINK_MSG_ID_HEARTBEAT) ? 1 : (msgId == MAVLINK_MSG_ID_RADIO_STATUS ? 68 : compId);
        const quint32 stream = (static_cast<quint32>(sysId) << 8) | static_cast<quint32>(streamComp);
        quint64 ts = static_cast<quint64>(static_cast<double>(MAVLinkSigning::timestampNow()) - droneAgeSec * 1e5);
        if (_feedClock.contains(stream) && ts <= _feedClock.value(stream)) {
            ts = _feedClock.value(stream) + 1;
        }
        _feedClock.insert(stream, ts);
        return feedAt(chan, msgId, signKey, static_cast<double>(ts), sysId, compId, 0);
    }
    /// the same with the drone's signing timestamp (10 us units since 2015) and link id given: replays, old streams
    Q_INVOKABLE bool    feedAt(int chan, int msgId, int signKey, double timestamp, int sysId = 1, int compId = 240, int linkId = 0)
    {
        const uint8_t packChan = MAVLINK_COMM_NUM_BUFFERS - 1;     // a spare channel to pack the drone's packet
        mavlink_status_t* st = mavlink_get_channel_status(packChan);
        std::memset(st, 0, sizeof(*st));
        mavlink_signing_t sg;
        std::memset(&sg, 0, sizeof(sg));
        if (signKey) {
            sg.flags = MAVLINK_SIGNING_FLAG_SIGN_OUTGOING; sg.link_id = static_cast<uint8_t>(linkId);
            sg.timestamp = static_cast<uint64_t>(timestamp);
            const QByteArray k = keyOf(signKey); std::memcpy(sg.secret_key, k.constData(), 32);
            st->signing = &sg;
        }
        mavlink_message_t msg;
        if (msgId == MAVLINK_MSG_ID_RADIO_STATUS) {
            mavlink_msg_radio_status_pack_chan(static_cast<uint8_t>(sysId), 68, packChan, &msg, 200, 190, 100, 90, 10, 0, 0);
        } else if (msgId == MAVLINK_MSG_ID_HOME_POSITION) {
            const float q[4] = { 1, 0, 0, 0 };
            mavlink_msg_home_position_pack_chan(static_cast<uint8_t>(sysId), static_cast<uint8_t>(compId), packChan, &msg,
                                                375000000, 1270000000, 50000, 0, 0, 0, q, 0, 0, 0, 0);
        } else if (msgId == MAVLINK_MSG_ID_PING) {
            mavlink_msg_ping_pack_chan(static_cast<uint8_t>(sysId), static_cast<uint8_t>(compId), packChan, &msg, 0, 1, 0, 0);
        } else {
            mavlink_msg_heartbeat_pack_chan(static_cast<uint8_t>(sysId), 1, packChan, &msg, MAV_TYPE_QUADROTOR, MAV_AUTOPILOT_ARDUPILOTMEGA, 0, 0, MAV_STATE_STANDBY);
        }
        st->signing = nullptr;
        // as received: the parser fills msg.ck, packing does not
        msg.ck[0] = static_cast<uint8_t>(msg.checksum & 0xFF);
        msg.ck[1] = static_cast<uint8_t>(msg.checksum >> 8);
        return MAVLinkSigning::packetReceived(static_cast<uint8_t>(chan), msg);
    }
    Q_INVOKABLE void    resetFeedClock()        { _feedClock.clear(); }
    /// read the keys again from the settings, as at an app start (the stream table of this session is gone)
    Q_INVOKABLE void    reloadKeys  ()          { MAVLinkSigning::instance()->reloadKeys(); }
    Q_INVOKABLE void    vehicleAdded(int s)     { MAVLinkSigning::vehicleAdded(static_cast<uint8_t>(s)); }
    Q_INVOKABLE int     unsignedCount(int c, int s) { return MAVLinkSigning::unsignedCount(static_cast<uint8_t>(c), static_cast<uint8_t>(s)); }
    Q_INVOKABLE int     signedCount (int s)     { return MAVLinkSigning::signedCount(static_cast<uint8_t>(s)); }
    Q_INVOKABLE bool    hasStoredKeys()         { return MAVLinkSigning::instance()->hasStoredKeys(); }
    Q_INVOKABLE void    abandonPairing(int sysid, int keyId) { MAVLinkSigning::instance()->abandonPairing(static_cast<uint8_t>(sysid), keyId); }
    /// a saved drone key this PC cannot read (as when DPAPI fails): appended to the saved list
    Q_INVOKABLE void    addUnreadableStoredKey()
    {
        QSettings s;
        const int n = s.value(QStringLiteral("MAVLinkSigning/drones/size")).toInt();
        s.setValue(QStringLiteral("MAVLinkSigning/drones/%1/key").arg(n + 1), QStringLiteral("AAAA"));
        s.setValue(QStringLiteral("MAVLinkSigning/drones/%1/protect").arg(n + 1), QStringLiteral("lost"));
        s.setValue(QStringLiteral("MAVLinkSigning/drones/size"), n + 1);
    }
    Q_INVOKABLE int     storedDroneCount()      { return QSettings().value(QStringLiteral("MAVLinkSigning/drones/size")).toInt(); }
private:
    QHash<quint32, quint64> _feedClock;     ///< newest timestamp feed() used per drone stream (sysid, compid)
};

// Joystick rules (core src/Joystick/JoystickHelpers.h) for tst_joystick.qml
class JoystickTest : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE double adjustRange(int value, int min, int max, int center, int deadband, bool reversed, bool withDeadbands)
    {
        return static_cast<double>(JoystickHelpers::adjustRange(value, min, max, center, deadband, reversed, withDeadbands));
    }
    Q_INVOKABLE double adjustThrottleRange(int value, int min, int max, int center, int deadband, bool reversed, bool withDeadbands)
    {
        return static_cast<double>(JoystickHelpers::adjustThrottleRange(value, min, max, center, deadband, reversed, withDeadbands));
    }
    Q_INVOKABLE bool calibrationUnusable(int min, int max, int center, int deadband)
    {
        return JoystickHelpers::calibrationUnusable(min, max, center, deadband);
    }
    /// EasyGripper M button hold rule (round 5 #3)
    Q_INVOKABLE bool heldModeActionFires(int elapsedMs, int holdMs, const QString& modeAtPress, const QString& modeNow)
    {
        return JoystickHelpers::heldModeActionFires(elapsedMs, holdMs, modeAtPress, modeNow);
    }
    /// EasyGripper Picture / Record stored pair from older builds (adb tuning T1)
    Q_INVOKABLE bool photoRecordSwapped(const QString& pictureKeyAction, const QString& recordKeyAction)
    {
        return JoystickHelpers::photoRecordSwapped(pictureKeyAction, recordKeyAction,
                                                   QStringLiteral("Toggle Recording Video"), QStringLiteral("Trigger Camera"));
    }
    /// flight-mode button guard (tether lock, 2026-12-10)
    Q_INVOKABLE QString refusedFlightModeReason(const QVariantMap& blocked, const QString& mode, bool buttonDown)
    {
        return JoystickHelpers::refusedFlightModeReason(blocked, mode, buttonDown);
    }
    /// axis virtual button index (adb tuning T8)
    Q_INVOKABLE int axisVirtualButton(int buttonCount, int hatButtonCount, int startAxis, int axis, bool positive)
    {
        return JoystickHelpers::axisVirtualButton(buttonCount, hatButtonCount, startAxis, axis, positive);
    }
    /// hold-to-move gimbal direction per axis (user report 2026-12-22)
    Q_INVOKABLE int gimbalHeldAfter(int heldDir, int buttonDir, bool buttonDown)
    {
        return JoystickHelpers::gimbalHeldAfter(heldDir, buttonDir, buttonDown);
    }
};

// LinkConfiguration link type enum for S93 (SimpleManualLinks: LinkConfiguration.TypeSerial / TypeUdp / TypeTcp)
// Parameter read retries (core src/FactSystem/ParameterRetryRules.h) for tst_paramretry.qml
class ParamRetryTest : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE void reset()   { _retries = 0; }
    Q_INVOKABLE int  retries() { return _retries; }
    /// one answer-timeout round of the waiting read: 0 resend, 1 wait (link lost), 2 give up
    Q_INVOKABLE int  round(int maxRetries, bool linkLost, bool noRetries)
    {
        return static_cast<int>(ParameterRetryRules::readRound(_retries, maxRetries, linkLost, noRetries));
    }
    Q_INVOKABLE bool reportFailure(bool quietRead) { return ParameterRetryRules::reportReadFailure(quietRead); }
private:
    int _retries = 0;
};

// MAVLink loss count per stream (core src/comm/MAVLinkLossRules.h) for tst_linkloss.qml
class LinkLossTest : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE void   reset()                    { _s = MAVLinkLossRules::Stream(); }
    /// one packet with sequence number seq received at ms (the reading thread's last stall at stallMs, -1 = never):
    /// the packets counted lost before it
    Q_INVOKABLE double packet(int seq, double ms, double stallMs)
    {
        return static_cast<double>(MAVLinkLossRules::onPacket(_s, static_cast<uint8_t>(seq), static_cast<qint64>(ms), static_cast<qint64>(stallMs)));
    }
    Q_INVOKABLE double stallTime(double now, double lastTick, double lastStallEnd)
    {
        return static_cast<double>(MAVLinkLossRules::stallTime(static_cast<qint64>(now), static_cast<qint64>(lastTick), static_cast<qint64>(lastStallEnd)));
    }
private:
    MAVLinkLossRules::Stream _s;
};

class LinkConfigurationEnums : public QObject
{
    Q_OBJECT
public:
    enum LinkType { TypeSerial, TypeUdp, TypeTcp };
    Q_ENUM(LinkType)
};

class Setup : public QObject
{
    Q_OBJECT
public slots:
    void applicationAvailable()
    {
        // MAVLinkSigning keeps its keys in QSettings. Without an organisation name QSettings reads and writes nothing,
        // so "saved, then read again at the next start" could not be tested: the runner gets its own ini in a new
        // temporary folder for every run (code review 10 #10).
        static QTemporaryDir settingsDir;
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, settingsDir.path());
        QCoreApplication::setOrganizationName(QStringLiteral("AQGCSimpleTests"));
        QCoreApplication::setApplicationName(QStringLiteral("tst_simple"));
    }
    void qmlEngineAvailable(QQmlEngine* engine)
    {
        qmlRegisterUncreatableType<LinkConfigurationEnums>("QGroundControl", 1, 0, "LinkConfiguration", QStringLiteral("enums only"));
        auto* globals = new QQmlPropertyMap(engine);
        globals->insert(QStringLiteral("planMasterControllerFlyView"), QVariant());
        globals->insert(QStringLiteral("guidedControllerFlyView"), QVariant());    // tests set a double (S35 Go here)
        globals->insert(QStringLiteral("mockParams"), QVariant());    // FactPanelController mock: { NAME: QtObject { rawValue } }
        engine->rootContext()->setContextProperty(QStringLiteral("globals"), globals);
        engine->rootContext()->setContextProperty(QStringLiteral("signingTest"), new SigningTest(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("joystickTest"), new JoystickTest(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("paramRetryTest"), new ParamRetryTest(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("linkLossTest"), new LinkLossTest(engine));
    }
};

QUICK_TEST_MAIN_WITH_SETUP(simple, Setup)

#include "main.moc"

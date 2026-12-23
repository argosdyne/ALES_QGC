/****************************************************************************
 * MAVLink 2 signing for alesQGC (AQGC, 2026-11-17; CE RED 3.3(d) / EN 18031 "protected communication").
 * See custom/docs/TASK-security-mavlink-signing.md and Figma S66 / S22 / S27.
 *
 * - One key per drone (32 random bytes, code review 10 #26, user option (나) 2026-12-08): pairing a drone makes a key
 *   for that drone only, so pairing another drone (or the same one again) does not break the drones paired before.
 *   Each key keeps the board ids (hash of AUTOPILOT_VERSION uid2) of its drone. The single app key of older versions
 *   is kept as a "shared" key: every drone that signs with it stays paired until it is paired again (then it gets its
 *   own key). Only a fingerprint is shown (first 4 + last 4 hex of SHA-256(key)); a key is never shown, logged or
 *   exported.
 * - A drone is told apart by its key: a signed packet is checked against every key, the one that matches belongs to
 *   that system id from then on (until its Vehicle is gone). A drone whose board id is not the one its key was made
 *   for is refused (confirmBoard). A channel signs its outgoing packets with the key of the drone that signs on it;
 *   until one does, it sends unsigned (an unpaired drone ignores signatures anyway).
 * - Incoming, per channel: unsigned packets are accepted until the first packet signed with our key arrives
 *   (unpaired drone = Not protected). After that unsigned packets are dropped except RADIO_STATUS / RADIO, which
 *   radios insert, and so are packets signed with another key (Protected). Signed with another key before that =
 *   Key mismatch. Replays (code review 10 #10): a signed packet whose timestamp does not grow on its stream (key,
 *   system, component, drone link id) is dropped, also when it comes in on another app link. A new stream is taken at
 *   any age, not compared with this tablet's clock: a drone without GPS time lets its signing clock fall behind (SITL:
 *   minutes), and the library's 1-minute rule would drop all its telemetry. For a per-drone key the newest timestamp
 *   seen per drone link id is saved: after an app restart (or for a new stream) a packet more than 60 s older than it
 *   is a recording (the drone saves its own clock every 30 s and starts 60 s ahead of it). The old shared key cannot
 *   do that (several drones, different clocks): its streams start again when a Vehicle is gone. The drone checks our
 *   timestamps, which follow the wall clock.
 * - The key is stored with Windows DPAPI (current user) or the Android Keystore (Android 6+, bug #41571). Other
 *   platforms: app-private settings.
 * - Every key event goes to a security log next to the app data (key set / changed / removed / refused / mismatch).
 *
 * Company ArduCopter (Z01.07.00EASA) facts, checked on SITL 2026-11-17: an unsigned SETUP_SIGNING is accepted only
 * while the drone has no key (on any port) and then applies to all its links; with a key set, unsigned commands are
 * ignored on the TCP ports and SETUP_SIGNING itself (new key or all-zero key = remove) must be signed with the old key.
 ****************************************************************************/
#pragma once

#include <QObject>
#include <QByteArray>
#include <QDateTime>
#include <QString>
#include <QStringList>
#include <QList>
#include <QHash>
#include <QVariantMap>

#include <bitset>

#include "QGCMAVLink.h"

class MAVLinkSigning : public QObject
{
    Q_OBJECT
public:
    enum State {
        StateNoKey = 0,         ///< this app has no key: links are not protected (no warning shown)
        StateNotProtected,      ///< key present, but the drone on this channel sends unsigned packets (not paired)
        StateProtected,         ///< signed packets with our key received on this channel
        StateKeyMismatch,       ///< the drone signs with another key (or bad timestamps)
    };
    Q_ENUM(State)

    static MAVLinkSigning* instance();

    // Channel hooks (LinkManager / MAVLinkProtocol)
    static void initChannel     (uint8_t chan);                              ///< after mavlink_reset_channel_status
    static void clearChannel    (uint8_t chan);                              ///< when the channel is freed
    /// every decoded packet: false = drop it (protected link: unsigned, or signed with another key)
    static bool packetReceived  (uint8_t chan, const mavlink_message_t& msg);
    static State channelState   (uint8_t chan);
    static State systemState    (uint8_t chan, uint8_t sysid);              ///< one drone on the channel
    static void forgetSystem    (uint8_t sysid);                            ///< its Vehicle is gone: another drone may use the id
    static void vehicleAdded    (uint8_t sysid);                            ///< a Vehicle was made for it (forgetSystem ends it)
    static int  unsignedCount   (uint8_t chan, uint8_t sysid);              ///< unsigned packets its autopilot sent on a link (key removal check)
    static int  signedCount     (uint8_t sysid);                            ///< packets it sent signed with one of our keys, any link
    static uint64_t channelTimestamp(uint8_t chan);                          ///< next outgoing signing timestamp (tests)

    // Keys (one per drone)
    bool        hasKey          () const { return !_keys.isEmpty(); }     ///< any key in this app
    bool        hasStoredKeys   () const { return !_keys.isEmpty() || !_unreadable.isEmpty(); }   ///< also keys this PC cannot read (Delete my data)
    int         keyCount        () const { return _keys.count(); }
    QString     fingerprint     () const;                                    ///< the newest key's fingerprint (tests, logs)
    static QString fingerprintOf(const QByteArray& key);
    /// The key a system signs with (bound from its first signed packet, or at pairing); 0 = none
    static int  keyIdForSystem  (uint8_t sysid);
    QByteArray  keyBytes        (int keyId) const;                           ///< C++ only; never show or log
    QString     keyFingerprint  (int keyId) const;
    QDateTime   keyDate         (int keyId) const;
    bool        keyShared       (int keyId) const;                           ///< the old single app key
    QList<int>  keyIds          () const;                                    ///< every key, oldest first (S66 key list)
    int         keyBoardCount   (int keyId) const;                           ///< drones (boards) known to use it
    /// AUTOPILOT_VERSION of a drone that signs with a key: false = its board id is not the key's drone (the system is
    /// refused from now on). A shared key learns every board that signs with it. boardHash = boardHashOf(unit id).
    bool        confirmBoard    (uint8_t sysid, const QString& boardHash);
    static QString boardHashOf  (const QString& unitId);

    /// SETUP_SIGNING for the vehicle. With a current key the packet is signed on the channel (required to change or
    /// remove a key on ArduPilot); without one it goes out unsigned (pairing a new drone).
    static void packSetupSigning(uint8_t chan, uint8_t ownSysId, uint8_t ownCompId, uint8_t targetSys, uint8_t targetComp,
                                 const QByteArray& key, uint64_t timestamp, mavlink_message_t* msg);

    /// The bytes without any MAVLink 2 SETUP_SIGNING frame (it carries the key in clear): what may go into a .tlog
    static QByteArray withoutSetupSigning(const QByteArray& bytes);

    /// MAVLink signing time: 10 microseconds since 2015-01-01 00:00 UTC
    static uint64_t timestampNow();

    QByteArray  createKey       ();                                          ///< 32 random bytes (not stored)
    /// Pairing: store a new key for a drone (board) and expect it from sysid: packets signed with it are taken as that
    /// system's (also while the system is still bound to its old key). The channel signs with it from now on.
    int         beginPairing    (uint8_t chan, uint8_t sysid, const QByteArray& key, const QString& boardHash);
    /// The drone answered with the new key: it is bound; its old key is deleted (a shared key only forgets this board)
    void        finishPairing   (uint8_t sysid, int keyId);
    /// The drone did not take the new key: delete it; the channel signs with the old key again
    void        cancelPairing   (uint8_t chan, uint8_t sysid, int keyId);
    /// A first key the drone did not confirm in time: kept (not bound, not pending). The drone may have stored it
    /// (answer lost, cable pulled); its next signed packet binds it. Deleting it would lock the drone out for good.
    void        abandonPairing  (uint8_t sysid, int keyId);
    /// The drone's key was removed on the drone: delete it here (a shared key only forgets this board)
    void        removeSystemKey (uint8_t sysid);
    /// Replace every key with one shared key (unit tests, and the old single-key behaviour)
    void        setKey          (const QByteArray& key);
    void        removeKey       ();                                          ///< delete every key (S67 Delete my data)
    /// Read the keys again from the settings, as at an app start (unit tests): this session's bindings and streams go
    void        reloadKeys      ();

    void        logEvent        (const QString& text);                       ///< security log line (never the key)
    QString     securityLogPath () const;

    /// Test hooks (unit tests): accept-unsigned rule for a message id on a channel
    static bool acceptUnsigned  (uint8_t chan, const mavlink_message_t& msg);

signals:
    void keyChanged     ();
    void channelStateChanged(int chan, int state);
    void systemKeyChanged(int sysid);       ///< a system was bound to a key (or unbound)

public:
    /// Messages the vehicle and plan handlers take as the drone's own state: accepted only from the autopilot
    /// (Vehicle::isFromAutopilot) and, from a paired system, only signed
    static bool flightStateMessage(uint32_t msgid);

private:
    struct DroneKey {
        int         id = 0;
        QByteArray  key;
        QDateTime   date;
        QStringList boards;     ///< board id hashes of the drone(s) that use it
        bool        shared = false;
        QHash<quint32, quint64> streams;    ///< this session: newest timestamp per stream (sysid << 16 | compid << 8 | link id)
        QHash<quint32, quint64> chanStreams;    ///< the same per app channel (stream | channel << 24)
        QHash<int, quint64>     newest;     ///< per-drone key: newest timestamp per drone link id (saved)
        int                     stored = -1;    ///< its index in the saved "drones" array (-1 = not saved yet)
    };

    MAVLinkSigning(QObject* parent = nullptr);
    void _loadKeys      ();
    void _saveKeys      ();
    void _saveNewest    ();     ///< only the newest timestamps (no key rewritten)
    int  _addKey        (const QByteArray& key, const QString& boardHash, bool shared);
    void _deleteKey     (int keyId);
    const DroneKey* _find(int keyId) const;
    static int  _matchingKey(const mavlink_message_t& msg);
    /// false = a replay of a signed packet (its stream's timestamp did not grow, or older than the drone's newest)
    static bool _freshStream(uint8_t chan, int keyId, const mavlink_message_t& msg);
    static void _bindSystem (uint8_t sysid, int keyId);
    static void _useKeyOnChannel(uint8_t chan, int keyId);
    void _applyToAllChannels();
    static void _setState(uint8_t chan, State state);
    static void _markSystem(std::bitset<256>& set, uint8_t chan, uint8_t sysid);

    QList<DroneKey> _keys;
    QList<QVariantMap> _unreadable;     ///< saved drone keys this PC could not read: written back as they were
    int             _nextId = 1;
};

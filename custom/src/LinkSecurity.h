/****************************************************************************
 * AQGC — link security for the Simple UI (Figma S66 / S22 / S27, 2026-11-17): MAVLink 2 signing key pairing.
 * The signing itself is in src/comm/MAVLinkSigning (core, all modes). Exposed as corePlugin.linkSecurity.
 *
 * Pairing = send SETUP_SIGNING with a new random key to the active drone, then sign with it. One key per drone
 * (code review 10 #26): pairing or removing a key changes only that drone's key. Only over a USB cable
 * (SerialLink, the FC's own USB ids) or a link to this computer (localhost, SITL; debug build or Developer tools on), drone disarmed: over the radio the key would travel in
 * clear. With an existing key the SETUP_SIGNING is signed with it (ArduPilot needs that to change or remove a key).
 * Success = signed packets from the drone within 6 s. A refused key change goes back to the old key (or the drone
 * would ignore us); a first key not confirmed in time is kept (the drone may have stored it: its next signed packet
 * binds it) and shown as refused. Remove = SETUP_SIGNING with a zero key; this app deletes its key only once the
 * drone sends unsigned (else the drone would keep a key this app no longer has).
 ****************************************************************************/
#pragma once

#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QVariantList>

class Vehicle;
class Fact;

class LinkSecurity : public QObject
{
    Q_OBJECT
public:
    explicit LinkSecurity(QObject* parent = nullptr);

    /// any key in this app (one per paired drone)
    Q_PROPERTY(bool     hasKey          READ hasKey         NOTIFY keyChanged)
    /// the active drone signs with one of this app's keys; fingerprint / keyDate are that key's
    Q_PROPERTY(bool     droneHasKey     READ droneHasKey    NOTIFY keyChanged)
    Q_PROPERTY(QString  fingerprint     READ fingerprint    NOTIFY keyChanged)
    Q_PROPERTY(QString  keyDate         READ keyDate        NOTIFY keyChanged)
    /// S66 key list (bug #41553): every key in this app, newest first: { fingerprint, date, shared, drones, active }
    /// (active = the connected drone signs with it). Never the key itself.
    Q_PROPERTY(QVariantList keys        READ keys           NOTIFY keyChanged)
    /// MAVLinkSigning::State of the active drone's primary link (0 no key, 1 not protected, 2 protected,
    /// 3 key mismatch), -1 = no drone
    Q_PROPERTY(int      activeState     READ activeState    NOTIFY activeStateChanged)
    /// "" (can pair) | "novehicle" | "armed" | "usb" (not a USB cable / local link)
    Q_PROPERTY(QString  pairBlock       READ pairBlock      NOTIFY pairBlockChanged)
    Q_PROPERTY(bool     busy            READ busy           NOTIFY busyChanged)
    /// last pairing result: "" | "ok" | "refused" | "reverted" | "removed" | "forgotten"
    Q_PROPERTY(QString  result          READ result         NOTIFY resultChanged)
    Q_PROPERTY(QString  securityLogPath READ securityLogPath CONSTANT)

    Q_INVOKABLE void pair           ();     ///< set a new key on the active drone (or change its key)
    Q_INVOKABLE void removeKey      ();     ///< remove the active drone's key on the drone and here
    Q_INVOKABLE void forgetLocalKey ();     ///< S67 Delete my data: delete every key here only

    /// the Developer tools switch (CustomSettings simpleDeveloperTools): allows pairing over TCP to this PC (SITL) in a release build
    void setDeveloperToolsFact(Fact* fact);

    bool    hasKey      () const;
    bool    droneHasKey () const;
    QString fingerprint () const;
    QString keyDate     () const;
    QVariantList keys   () const;
    int     activeState () const;
    QString pairBlock   () const;
    bool    busy        () const { return _busy; }
    QString result      () const { return _result; }
    QString securityLogPath() const;

signals:
    void keyChanged         ();
    void activeStateChanged ();
    void pairBlockChanged   ();
    void busyChanged        ();
    void resultChanged      ();

private slots:
    void _activeVehicleChanged  (Vehicle* vehicle);
    void _channelStateChanged   (int chan, int state);
    void _pairTimeout           ();
    void _systemKeyChanged      (int sysid);
    void _removeTick            ();

private:
    int  _activeChannel () const;
    int  _droneKeyId    () const;
    QString _boardHash  (Vehicle* vehicle) const;
    void _confirmBoard  (Vehicle* vehicle);
    bool _localPairingAllowed() const;
    bool _sendSetupSigning(const QByteArray& key, uint64_t timestamp);
    void _setBusy       (bool busy);
    void _setResult     (const QString& result);

    QPointer<Vehicle>   _vehicle;
    QTimer              _timer;
    bool                _busy = false;
    QString             _result;
    int                 _pairChan = -1;
    int                 _pairSysId = 0;
    int                 _pairKeyId = 0;     // the new key while the drone has not answered with it
    bool                _hadKey = false;    // a key change (else a first key)
    QTimer              _removeTimer;       // removeKey: waits for unsigned packets from the drone
    int                 _removeSysId = 0;
    int                 _removeChan = -1;       // the link the zero key went out on
    int                 _removeUnsigned = 0;    // MAVLinkSigning::unsignedCount on that link since the last signed packet
    int                 _removeSigned = 0;      // MAVLinkSigning::signedCount at the last tick
    int                 _removeTicks = 0;
    QPointer<Fact>      _developerTools;
};

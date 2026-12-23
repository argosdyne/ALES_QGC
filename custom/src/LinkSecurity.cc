/****************************************************************************
 * AQGC — link security (MAVLink signing pairing), see LinkSecurity.h
 ****************************************************************************/

#include "LinkSecurity.h"
#include "MAVLinkSigning.h"
#include "QGCApplication.h"
#include "MultiVehicleManager.h"
#include "MAVLinkProtocol.h"
#include "Vehicle.h"
#include "VehicleLinkManager.h"
#include "LinkInterface.h"
#include "LinkConfiguration.h"
#include "TCPLink.h"
#include "Fact.h"
#ifndef NO_SERIAL_LINK
#include "SerialLink.h"
#include "QGCSerialPortInfo.h"
#endif

LinkSecurity::LinkSecurity(QObject* parent)
    : QObject(parent)
{
    _timer.setSingleShot(true);
    _timer.setInterval(6000);
    connect(&_timer, &QTimer::timeout, this, &LinkSecurity::_pairTimeout);
    _removeTimer.setInterval(500);
    connect(&_removeTimer, &QTimer::timeout, this, &LinkSecurity::_removeTick);

    MAVLinkSigning* signing = MAVLinkSigning::instance();
    connect(signing, &MAVLinkSigning::keyChanged, this, &LinkSecurity::keyChanged);
    connect(signing, &MAVLinkSigning::keyChanged, this, &LinkSecurity::activeStateChanged);
    connect(signing, &MAVLinkSigning::channelStateChanged, this, &LinkSecurity::_channelStateChanged);
    connect(signing, &MAVLinkSigning::systemKeyChanged, this, &LinkSecurity::_systemKeyChanged);

    MultiVehicleManager* mvm = qgcApp()->toolbox()->multiVehicleManager();
    connect(mvm, &MultiVehicleManager::activeVehicleChanged, this, &LinkSecurity::_activeVehicleChanged);
    // the key is used on every link: any armed drone blocks a key change, not only the active one (round 4, cut finding)
    auto watchArmed = [this](Vehicle* v) {
        if (v) {
            connect(v, &Vehicle::armedChanged, this, &LinkSecurity::pairBlockChanged, Qt::UniqueConnection);
            // one key per drone: a drone's board id must be the one its key was made for (code review 10 #26)
            connect(v, &Vehicle::vehicleUIDChanged, this, [this, v]() { _confirmBoard(v); });
            _confirmBoard(v);
        }
    };
    connect(mvm, &MultiVehicleManager::vehicleAdded, this, watchArmed);
    connect(mvm, &MultiVehicleManager::vehicleRemoved, this, &LinkSecurity::pairBlockChanged);
    QmlObjectListModel* vehicles = mvm->vehicles();
    for (int i = 0; i < vehicles->count(); i++) {
        watchArmed(qobject_cast<Vehicle*>(vehicles->get(i)));
    }
    _activeVehicleChanged(mvm->activeVehicle());
}

void LinkSecurity::_activeVehicleChanged(Vehicle* vehicle)
{
    if (_vehicle) {
        // armedChanged stays connected for every vehicle (constructor): only the link manager signals are per active vehicle
        disconnect(_vehicle->vehicleLinkManager(), nullptr, this, nullptr);
        disconnect(_vehicle, &Vehicle::vehicleUIDChanged, this, &LinkSecurity::pairBlockChanged);
    }
    _vehicle = vehicle;
    if (_vehicle) {
        connect(_vehicle->vehicleLinkManager(), &VehicleLinkManager::primaryLinkChanged, this, &LinkSecurity::pairBlockChanged);
        connect(_vehicle->vehicleLinkManager(), &VehicleLinkManager::primaryLinkChanged, this, &LinkSecurity::activeStateChanged);
        // the serial pairing rule needs the FC's USB ids from AUTOPILOT_VERSION (code review 10 #27)
        connect(_vehicle, &Vehicle::vehicleUIDChanged, this, &LinkSecurity::pairBlockChanged);
    }
    emit pairBlockChanged();
    emit activeStateChanged();
    emit keyChanged();      // fingerprint / date / droneHasKey are the active drone's
}

bool LinkSecurity::hasKey() const       { return MAVLinkSigning::instance()->hasKey(); }
QString LinkSecurity::securityLogPath() const { return MAVLinkSigning::instance()->securityLogPath(); }

/// The key the active drone signs with in this app (0 = none)
int LinkSecurity::_droneKeyId() const
{
    return _vehicle ? MAVLinkSigning::keyIdForSystem(static_cast<uint8_t>(_vehicle->id())) : 0;
}

bool LinkSecurity::droneHasKey() const    { return _droneKeyId() != 0; }
QString LinkSecurity::fingerprint() const { return MAVLinkSigning::instance()->keyFingerprint(_droneKeyId()); }

QString LinkSecurity::keyDate() const
{
    const QDateTime d = MAVLinkSigning::instance()->keyDate(_droneKeyId());
    return d.isValid() ? d.date().toString(Qt::ISODate) : QString();
}

QVariantList LinkSecurity::keys() const
{
    MAVLinkSigning* signing = MAVLinkSigning::instance();
    const int active = _droneKeyId();
    QVariantList list;
    for (int id : signing->keyIds()) {
        const QDateTime d = signing->keyDate(id);
        QVariantMap m;
        m["fingerprint"] = signing->keyFingerprint(id);
        m["date"]        = d.isValid() ? d.date().toString(Qt::ISODate) : QString();
        m["shared"]      = signing->keyShared(id);
        m["drones"]      = signing->keyBoardCount(id);
        m["active"]      = id == active;
        list.prepend(m);
    }
    return list;
}

QString LinkSecurity::_boardHash(Vehicle* vehicle) const
{
    return vehicle ? MAVLinkSigning::boardHashOf(vehicle->unitIdStr()) : QString();
}

void LinkSecurity::_confirmBoard(Vehicle* vehicle)
{
    if (vehicle) {
        MAVLinkSigning::instance()->confirmBoard(static_cast<uint8_t>(vehicle->id()), _boardHash(vehicle));
    }
}

void LinkSecurity::_systemKeyChanged(int sysid)
{
    // a drone was bound to one of our keys (first signed packet, or the end of a pairing): check its board
    QmlObjectListModel* vehicles = qgcApp()->toolbox()->multiVehicleManager()->vehicles();
    for (int i = 0; i < vehicles->count(); i++) {
        Vehicle* v = qobject_cast<Vehicle*>(vehicles->get(i));
        if (v && v->id() == sysid) {
            _confirmBoard(v);
        }
    }
    if (_vehicle && _vehicle->id() == sysid) {
        emit keyChanged();
        emit activeStateChanged();
        if (_busy && _pairKeyId && MAVLinkSigning::keyIdForSystem(static_cast<uint8_t>(sysid)) == _pairKeyId) {
            _timer.stop();
            _pairKeyId = 0;
            _setBusy(false);
            _setResult(QStringLiteral("ok"));
        }
    }
}

int LinkSecurity::_activeChannel() const
{
    if (!_vehicle) {
        return -1;
    }
    SharedLinkInterfacePtr link = _vehicle->vehicleLinkManager()->primaryLink().lock();
    return link ? static_cast<int>(link->mavlinkChannel()) : -1;
}

int LinkSecurity::activeState() const
{
    const int chan = _activeChannel();
    // this drone's own state, not the channel's: another drone on the same port may be paired (cut V11-b)
    return chan < 0 ? -1 : static_cast<int>(MAVLinkSigning::systemState(static_cast<uint8_t>(chan), static_cast<uint8_t>(_vehicle->id())));
}

QString LinkSecurity::pairBlock() const
{
    if (!_vehicle || _boardHash(_vehicle).isEmpty()) {
        return QStringLiteral("novehicle");     // a key is made for one board: wait for AUTOPILOT_VERSION
    }
    if (_vehicle->armed()) {
        return QStringLiteral("armed");
    }
    {
        QmlObjectListModel* vehicles = qgcApp()->toolbox()->multiVehicleManager()->vehicles();
        for (int i = 0; i < vehicles->count(); i++) {
            Vehicle* v = qobject_cast<Vehicle*>(vehicles->get(i));
            if (v && v->armed()) {
                return QStringLiteral("armed");     // another connected drone is armed: it uses the same key
            }
        }
    }
    SharedLinkInterfacePtr link = _vehicle->vehicleLinkManager()->primaryLink().lock();
    if (!link) {
        return QStringLiteral("novehicle");
    }
    SharedLinkConfigurationPtr config = link->linkConfiguration();
#ifndef NO_SERIAL_LINK
    // A serial link is allowed only when it is the flight controller's own USB port: the port's USB VID / PID equal
    // the board ids the FC reports in AUTOPILOT_VERSION. Any other serial port (a radio or a telemetry modem on USB /
    // UART) would send the key over the air (code review round 3 #14). QGC's "Pixhawk" class is not enough: it also
    // takes the generic STM32 CDC 0483:5740, which USB radios such as mLRS use (code review 10 #27). An FC that reports
    // no USB ids (no AUTOPILOT_VERSION yet, or a board without them) cannot be paired over a serial port.
    if (config && config->type() == LinkConfiguration::TypeSerial) {
        SerialConfiguration* serial = qobject_cast<SerialConfiguration*>(config.get());
        const QString portName = serial ? serial->portName() : QString();
        for (const QGCSerialPortInfo& info : QGCSerialPortInfo::availablePorts()) {
            if (portName.isEmpty() || (info.portName() != portName && info.systemLocation() != portName)) {
                continue;
            }
            if (info.hasVendorIdentifier() && info.hasProductIdentifier() && _vehicle->firmwareBoardVendorId() != 0
                    && info.vendorIdentifier() == _vehicle->firmwareBoardVendorId()
                    && info.productIdentifier() == _vehicle->firmwareBoardProductId()) {
                return QString();
            }
            // The company flight controllers' own USB ids (user 2026-12-11): an FC that reports no USB ids in
            // AUTOPILOT_VERSION. Only ids that no radio uses: ArduPilot's own (pid.codes 1209:5740 / 5741), never the
            // generic STM32 0483:5740. Add the company FC's ids here once device check T20 has read them.
            static const struct { quint16 vid; quint16 pid; } kCompanyFcUsb[] = {
                { 0x1209, 0x5740 },     // ArduPilot ChibiOS
                { 0x1209, 0x5741 },     // ArduPilot ChibiOS (composite / bootloader)
            };
            // only when the FC reports no USB ids: an FC that reports others is not this port (a ground-side ArduPilot
            // board relaying over a radio has the ArduPilot ids too; review of the group 4 fixes)
            if (_vehicle->firmwareBoardVendorId() == 0 && info.hasVendorIdentifier() && info.hasProductIdentifier()) {
                for (const auto& id : kCompanyFcUsb) {
                    if (info.vendorIdentifier() == id.vid && info.productIdentifier() == id.pid) {
                        return QString();
                    }
                }
            }
            break;
        }
        return QStringLiteral("usb");
    }
#endif
    // A link to this computer only (SITL): only in a debug build or with Developer tools on. In a release build a local
    // proxy (MAVProxy, a radio bridge) could forward the key over the air (code review 10 #27).
    if (config && config->type() == LinkConfiguration::TypeTcp && _localPairingAllowed()) {
        TCPConfiguration* tcp = qobject_cast<TCPConfiguration*>(config.get());
        if (tcp && (tcp->host() == QStringLiteral("127.0.0.1") || tcp->host() == QStringLiteral("localhost"))) {
            return QString();
        }
    }
    return QStringLiteral("usb");
}

void LinkSecurity::setDeveloperToolsFact(Fact* fact)
{
    if (_developerTools) {
        disconnect(_developerTools, nullptr, this, nullptr);
    }
    _developerTools = fact;
    if (_developerTools) {
        connect(_developerTools, &Fact::rawValueChanged, this, &LinkSecurity::pairBlockChanged);
    }
    emit pairBlockChanged();
}

bool LinkSecurity::_localPairingAllowed() const
{
#ifdef QT_DEBUG
    return true;
#else
    return _developerTools && _developerTools->rawValue().toBool();
#endif
}

bool LinkSecurity::_sendSetupSigning(const QByteArray& key, uint64_t timestamp)
{
    SharedLinkInterfacePtr link = _vehicle ? _vehicle->vehicleLinkManager()->primaryLink().lock() : SharedLinkInterfacePtr();
    if (!link) {
        return false;
    }
    MAVLinkProtocol* mavlink = qgcApp()->toolbox()->mavlinkProtocol();
    mavlink_message_t msg;
    MAVLinkSigning::packSetupSigning(link->mavlinkChannel(),
                                     static_cast<uint8_t>(mavlink->getSystemId()), static_cast<uint8_t>(mavlink->getComponentId()),
                                     static_cast<uint8_t>(_vehicle->id()), static_cast<uint8_t>(_vehicle->defaultComponentId()),
                                     key, timestamp, &msg);
    return _vehicle->sendMessageOnLinkThreadSafe(link.get(), msg);
}

void LinkSecurity::pair()
{
    if (_busy || !pairBlock().isEmpty()) {
        return;
    }
    MAVLinkSigning* signing = MAVLinkSigning::instance();
    const QByteArray newKey = signing->createKey();
    _pairChan = _activeChannel();
    _pairSysId = _vehicle->id();
    // Packed on the channel, so signed with the drone's current key if it has one (ArduPilot needs that to change a
    // key), before the channel signs with the new key
    if (!_sendSetupSigning(newKey, MAVLinkSigning::timestampNow())) {
        _setResult(QStringLiteral("refused"));
        return;
    }
    _hadKey = _droneKeyId() != 0;
    // a new key for this drone only: the drones paired before keep theirs (code review 10 #26). The old key of this
    // drone stays valid until the drone answers with the new one.
    _pairKeyId = signing->beginPairing(static_cast<uint8_t>(_pairChan), static_cast<uint8_t>(_pairSysId), newKey, _boardHash(_vehicle));
    _setResult(QString());
    _setBusy(true);
    _timer.start();
}

void LinkSecurity::_channelStateChanged(int chan, int /*state*/)
{
    if (chan == _activeChannel()) {
        emit activeStateChanged();
    }
}

void LinkSecurity::_pairTimeout()
{
    _setBusy(false);
    MAVLinkSigning* signing = MAVLinkSigning::instance();
    signing->logEvent(QStringLiteral("the drone did not accept the key (no signed packets in 6 s)"));
    if (_pairKeyId) {
        if (_hadKey) {
            // the drone checks a key change with its old key: it still has it. Delete the new one, sign with the old.
            signing->cancelPairing(static_cast<uint8_t>(_pairChan), static_cast<uint8_t>(_pairSysId), _pairKeyId);
        } else {
            // A first key: the drone may have stored it (answer lost, cable pulled). Deleting it would lock the drone
            // out for good (an unsigned SETUP_SIGNING is refused once it has a key; code review of #26): keep it.
            signing->abandonPairing(static_cast<uint8_t>(_pairSysId), _pairKeyId);
        }
        _pairKeyId = 0;
    }
    _setResult(_hadKey ? QStringLiteral("reverted") : QStringLiteral("refused"));
}

void LinkSecurity::removeKey()
{
    if (_busy || !pairBlock().isEmpty() || !droneHasKey()) {
        return;
    }
    // signed with the drone's key: ArduPilot ignores an unsigned SETUP_SIGNING once it has a key
    _removeSysId = _vehicle->id();
    _removeChan = _activeChannel();
    _removeUnsigned = MAVLinkSigning::unsignedCount(static_cast<uint8_t>(_removeChan), static_cast<uint8_t>(_removeSysId));
    _removeSigned = MAVLinkSigning::signedCount(static_cast<uint8_t>(_removeSysId));
    _removeTicks = 0;
    _sendSetupSigning(QByteArray(32, '\0'), 0);
    _setResult(QString());
    _setBusy(true);
    _removeTimer.start();
}

// The key is deleted here only once the drone sends unsigned packets: it took the zero key. A fixed delay deleted it
// even when the SETUP_SIGNING was lost, and the drone then kept a key this app no longer had (code review of #26,
// pre-existing). Sent again every second, up to 3 times; no unsigned packet in 4 s = not removed, key kept.
void LinkSecurity::_removeTick()
{
    MAVLinkSigning* signing = MAVLinkSigning::instance();
    _removeTicks++;
    // Unsigned packets count only on the link the zero key went out on (the USB cable), and only after the drone's
    // last signed packet: a drone that still signs keeps its key, whatever unsigned packets in its name arrive
    // elsewhere (they can be forged; review of the group 4 fixes).
    const int unsignedNow = MAVLinkSigning::unsignedCount(static_cast<uint8_t>(_removeChan), static_cast<uint8_t>(_removeSysId));
    const int signedNow = MAVLinkSigning::signedCount(static_cast<uint8_t>(_removeSysId));
    if (signedNow != _removeSigned) {
        _removeSigned = signedNow;
        _removeUnsigned = unsignedNow;
    } else if (unsignedNow - _removeUnsigned >= 2) {
        _removeTimer.stop();
        // only this drone's key: the other paired drones keep theirs (code review 10 #26)
        signing->removeSystemKey(static_cast<uint8_t>(_removeSysId));
        _setBusy(false);
        _setResult(QStringLiteral("removed"));
        return;
    }
    if (_removeTicks >= 8) {
        _removeTimer.stop();
        signing->logEvent(QStringLiteral("system %1 still signs after the key removal: key kept").arg(_removeSysId));
        _setBusy(false);
        _setResult(QStringLiteral("removefailed"));
        return;
    }
    if (_removeTicks % 2 == 0 && _vehicle && _vehicle->id() == _removeSysId) {
        _sendSetupSigning(QByteArray(32, '\0'), 0);
    }
}

void LinkSecurity::forgetLocalKey()
{
    if (!MAVLinkSigning::instance()->hasStoredKeys()) {     // also keys this PC cannot read
        return;
    }
    // Never while a drone is armed: without the key every later command goes out unsigned and the paired drone
    // ignores it (Return home, Land, Pause ...). removeKey() has the same armed lock (code review max, finding 4).
    QmlObjectListModel* vehicles = qgcApp()->toolbox()->multiVehicleManager()->vehicles();
    for (int i = 0; i < vehicles->count(); i++) {
        Vehicle* v = qobject_cast<Vehicle*>(vehicles->get(i));
        if (v && v->armed()) {
            MAVLinkSigning::instance()->logEvent(QStringLiteral("key not deleted: a drone is armed"));
            return;
        }
    }
    MAVLinkSigning::instance()->logEvent(QStringLiteral("key deleted here only (Delete my data); paired drones keep theirs"));
    MAVLinkSigning::instance()->removeKey();
    _setResult(QStringLiteral("forgotten"));
}

void LinkSecurity::_setBusy(bool busy)
{
    if (_busy != busy) {
        _busy = busy;
        emit busyChanged();
    }
}

void LinkSecurity::_setResult(const QString& result)
{
    if (_result != result) {
        _result = result;
        emit resultChanged();
    }
}

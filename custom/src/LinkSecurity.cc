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

    MAVLinkSigning* signing = MAVLinkSigning::instance();
    connect(signing, &MAVLinkSigning::keyChanged, this, &LinkSecurity::keyChanged);
    connect(signing, &MAVLinkSigning::keyChanged, this, &LinkSecurity::activeStateChanged);
    connect(signing, &MAVLinkSigning::channelStateChanged, this, &LinkSecurity::_channelStateChanged);

    MultiVehicleManager* mvm = qgcApp()->toolbox()->multiVehicleManager();
    connect(mvm, &MultiVehicleManager::activeVehicleChanged, this, &LinkSecurity::_activeVehicleChanged);
    // the key is used on every link: any armed drone blocks a key change, not only the active one (round 4, cut finding)
    auto watchArmed = [this](Vehicle* v) {
        if (v) {
            connect(v, &Vehicle::armedChanged, this, &LinkSecurity::pairBlockChanged, Qt::UniqueConnection);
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
}

bool LinkSecurity::hasKey() const       { return MAVLinkSigning::instance()->hasKey(); }
QString LinkSecurity::fingerprint() const { return MAVLinkSigning::instance()->fingerprint(); }
QString LinkSecurity::securityLogPath() const { return MAVLinkSigning::instance()->securityLogPath(); }

QString LinkSecurity::keyDate() const
{
    const QDateTime d = MAVLinkSigning::instance()->keyDate();
    return d.isValid() ? d.date().toString(Qt::ISODate) : QString();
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
    if (!_vehicle) {
        return QStringLiteral("novehicle");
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
    // a key change: keep the old key in memory until the drone confirms the new one
    _oldKey = signing->hasKey() ? signing->keyBytes() : QByteArray();
    _pairChan = _activeChannel();
    // Packed (and signed with the current key, if any) before the local key changes
    if (!_sendSetupSigning(newKey, MAVLinkSigning::timestampNow())) {
        _setResult(QStringLiteral("refused"));
        return;
    }
    signing->setKey(newKey);
    _setResult(QString());
    _setBusy(true);
    _timer.start();
}

void LinkSecurity::_channelStateChanged(int chan, int state)
{
    if (chan == _activeChannel()) {
        emit activeStateChanged();
    }
    if (_busy && chan == _pairChan && state == MAVLinkSigning::StateProtected) {
        _timer.stop();
        _setBusy(false);
        _oldKey.fill('\0');
        _oldKey.clear();
        _setResult(QStringLiteral("ok"));
    }
}

void LinkSecurity::_pairTimeout()
{
    _setBusy(false);
    MAVLinkSigning* signing = MAVLinkSigning::instance();
    signing->logEvent(QStringLiteral("the drone did not accept the key (no signed packets in 6 s)"));
    if (!_oldKey.isEmpty()) {
        // the drone still has the old key: without it we could not control the drone any more
        signing->setKey(_oldKey);
        _oldKey.fill('\0');
        _oldKey.clear();
        signing->logEvent(QStringLiteral("went back to the previous key"));
        _setResult(QStringLiteral("reverted"));
        return;
    }
    _setResult(QStringLiteral("refused"));
}

void LinkSecurity::removeKey()
{
    if (_busy || !pairBlock().isEmpty() || !hasKey()) {
        return;
    }
    // signed with the current key: ArduPilot ignores an unsigned SETUP_SIGNING once it has a key
    _sendSetupSigning(QByteArray(32, '\0'), 0);
    _setBusy(true);
    QTimer::singleShot(800, this, [this]() {
        MAVLinkSigning::instance()->removeKey();
        _setBusy(false);
        _setResult(QStringLiteral("removed"));
    });
}

void LinkSecurity::forgetLocalKey()
{
    if (!hasKey()) {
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

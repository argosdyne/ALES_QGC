#include "GimbalController.h"

#include "MAVLinkProtocol.h"
#include "Vehicle.h"
#include "QGCApplication.h"
#include "SettingsManager.h"
#include "ParameterManager.h"

#include <Eigen/Eigen>

QGC_LOGGING_CATEGORY(GimbalLog, "GimbalLog")

const char* GimbalController::_gimbalFactGroupNamePrefix =  "gimbal";
const char* Gimbal::_absoluteRollFactName =                 "gimbalRoll";
const char* Gimbal::_absolutePitchFactName =                "gimbalPitch";
const char* Gimbal::_bodyYawFactName =                      "gimbalYaw";
const char* Gimbal::_absoluteYawFactName =                  "gimbalAzimuth";
const char* Gimbal::_deviceIdFactName =                     "deviceId";
const char* Gimbal::_managerCompidFactName =                "managerCompid";

Gimbal::Gimbal()
    : FactGroup(100, ":/json/Vehicle/GimbalFact.json") // No need to set parent as this will be deleted by gimbalController destructor
{
    _initFacts();
}

Gimbal::Gimbal(const Gimbal& other)
    : FactGroup(100, ":/json/Vehicle/GimbalFact.json") // No need to set parent as this will be deleted by gimbalController destructor
{
    _initFacts();
    *this = other;
}

const Gimbal& Gimbal::operator=(const Gimbal& other)
{
    _requestInformationRetries = other._requestInformationRetries;
    _requestStatusRetries      = other._requestStatusRetries;
    _requestAttitudeRetries    = other._requestAttitudeRetries;
    _receivedInformation       = other._receivedInformation;
    _receivedStatus            = other._receivedStatus;
    _receivedAttitude          = other._receivedAttitude;
    _isComplete                = other._isComplete;
    _retracted                 = other._retracted;
    _neutral                   = other._neutral;
    _haveControl               = other._haveControl;
    _othersHaveControl         = other._othersHaveControl;
    _absoluteRollFact          = other._absoluteRollFact;
    _absolutePitchFact         = other._absolutePitchFact;
    _bodyYawFact               = other._bodyYawFact;
    _absoluteYawFact           = other._absoluteYawFact;
    _deviceIdFact              = other._deviceIdFact;
    _yawLock                   = other._yawLock;
    _haveControl               = other._haveControl;
    _othersHaveControl         = other._othersHaveControl;

    return *this;
}

// To be called EXCLUSIVELY in Gimbal constructors
void Gimbal::_initFacts()
{
    _absoluteRollFact =     Fact(0, _absoluteRollFactName,  FactMetaData::valueTypeFloat);
    _absolutePitchFact =    Fact(0, _absolutePitchFactName, FactMetaData::valueTypeFloat);
    _bodyYawFact =          Fact(0, _bodyYawFactName,       FactMetaData::valueTypeFloat);
    _absoluteYawFact =      Fact(0, _absoluteYawFactName,   FactMetaData::valueTypeFloat);
    _deviceIdFact =         Fact(0, _deviceIdFactName,      FactMetaData::valueTypeUint8);
    _managerCompidFact =    Fact(0, _managerCompidFactName, FactMetaData::valueTypeUint8);

    _addFact(&_absoluteRollFact,    _absoluteRollFactName);
    _addFact(&_absolutePitchFact,   _absolutePitchFactName);
    _addFact(&_bodyYawFact,         _bodyYawFactName);
    _addFact(&_absoluteYawFact,     _absoluteYawFactName);
    _addFact(&_deviceIdFact,        _deviceIdFactName);
    _addFact(&_managerCompidFact,   _managerCompidFactName);

    _absoluteRollFact.setRawValue   (0.0f);
    _absolutePitchFact.setRawValue  (0.0f);
    _bodyYawFact.setRawValue        (0.0f);
    _absoluteYawFact.setRawValue    (0.0f);
    _deviceIdFact.setRawValue       (0);
    _managerCompidFact.setRawValue  (0);
}

GimbalController::GimbalController(MAVLinkProtocol* mavlink, Vehicle* vehicle)
    : _mavlink(mavlink)
    , _vehicle(vehicle)
    , _activeGimbal(nullptr)
{
    QQmlEngine::setObjectOwnership(this, QQmlEngine::CppOwnership);
    connect(_vehicle, &Vehicle::mavlinkMessageReceived, this, &GimbalController::_mavlinkMessageReceived);
}

GimbalController::~GimbalController()
{
    // _gimbals only holds pointers to Gimbal values owned by _potentialGimbals (QMap),
    // so deleting them here would free memory the map still owns.
    _gimbals.clear();
}

void
GimbalController::setActiveGimbal(Gimbal* gimbal)
{
    if (!gimbal) {
        qCDebug(GimbalLog) << "Set active gimbal: attempted to set a nullptr, returning";
        return;
    }

    if (gimbal != _activeGimbal) {
        qCInfo(GimbalLog) << "[GimbalFlow]"
                          << "setActiveGimbal"
                          << "managerCompId" << gimbal->managerCompid()->rawValue().toUInt()
                          << "deviceId" << gimbal->deviceId()->rawValue().toUInt()
                          << "haveControl" << gimbal->gimbalHaveControl()
                          << "othersHaveControl" << gimbal->gimbalOthersHaveControl();
        qCDebug(GimbalLog) << "Set active gimbal: " << gimbal;
        _activeGimbal = gimbal;
        // Force the analog axis control to re-seed its target from the new gimbal's attitude
        _gimbalAxisControlActive = false;
        emit activeGimbalChanged();
    }
}

void
GimbalController::_mavlinkMessageReceived(const mavlink_message_t& message)
{
    if (message.compid == MAV_COMP_ID_GIMBAL ||
        message.msgid == MAVLINK_MSG_ID_GIMBAL_MANAGER_INFORMATION ||
        message.msgid == MAVLINK_MSG_ID_GIMBAL_MANAGER_STATUS ||
        message.msgid == MAVLINK_MSG_ID_GIMBAL_DEVICE_ATTITUDE_STATUS) {
        qCInfo(GimbalLog) << "[GimbalFlow]"
                          << "raw mavlink"
                          << "msgid" << message.msgid
                          << "compId" << message.compid
                          << "sysId" << message.sysid;
    }

    if (message.msgid == MAVLINK_MSG_ID_COMMAND_ACK) {
        mavlink_command_ack_t ack;
        mavlink_msg_command_ack_decode(&message, &ack);
        if (message.compid == MAV_COMP_ID_GIMBAL ||
            ack.command == MAV_CMD_DO_MOUNT_CONTROL ||
            ack.command == MAV_CMD_DO_GIMBAL_MANAGER_PITCHYAW ||
            ack.command == MAV_CMD_DO_GIMBAL_MANAGER_CONFIGURE ||
            ack.command == MAV_CMD_REQUEST_MESSAGE ||
            ack.command == MAV_CMD_SET_MESSAGE_INTERVAL) {
            qCInfo(GimbalLog) << "[GimbalFlow]"
                              << "raw command ack"
                              << "ackCompId" << message.compid
                              << "ackSysId" << message.sysid
                              << "command" << ack.command
                              << "result" << ack.result
                              << "targetSystem" << ack.target_system
                              << "targetComponent" << ack.target_component;
        }
    }

    // Don't proceed until parameters are ready, otherwise the gimbal controller handshake
    // could potentially not work due to the high traffic for parameters, mission download, etc
    if (!_vehicle->parameterManager()->parametersReady() ) {
        return;
    }
    switch (message.msgid) {
        case MAVLINK_MSG_ID_HEARTBEAT:
            _handleHeartbeat(message);
            break;
        case MAVLINK_MSG_ID_GIMBAL_MANAGER_INFORMATION:
            _handleGimbalManagerInformation(message);
            break;
        case MAVLINK_MSG_ID_GIMBAL_MANAGER_STATUS:
            _handleGimbalManagerStatus(message);
            break;
        case MAVLINK_MSG_ID_GIMBAL_DEVICE_ATTITUDE_STATUS:
            _handleGimbalDeviceAttitudeStatus(message);
            break;
    }
}

void
GimbalController::_handleHeartbeat(const mavlink_message_t& message)
{
    if (!_potentialGimbalManagers.contains(message.compid)) {
        qCInfo(GimbalLog) << "[GimbalFlow]"
                          << "new potential manager heartbeat"
                          << "compId" << message.compid;
        qCDebug(GimbalLog) << "new potential gimbal manager component: " << message.compid;
    }

    auto& gimbalManager = _potentialGimbalManagers[message.compid];

    // Note that we are working over potential gimbal managers here, instead of potential gimbals.
    // This is because we address the gimbal manager by compid, but a gimbal device might have an
    // id different than the message compid it comes from. For more information see https://mavlink.io/en/services/gimbal_v2.html
    if (!gimbalManager.receivedInformation && gimbalManager.requestGimbalManagerInformationRetries > 0) {
        qCInfo(GimbalLog) << "[GimbalFlow]"
                          << "request manager information from heartbeat"
                          << "compId" << message.compid
                          << "retriesRemainingBeforeSend" << gimbalManager.requestGimbalManagerInformationRetries;
        _requestGimbalInformation(message.compid);
        --gimbalManager.requestGimbalManagerInformationRetries;
    }
}

void
GimbalController::_handleGimbalManagerInformation(const mavlink_message_t& message)
{

    mavlink_gimbal_manager_information_t information;
    mavlink_msg_gimbal_manager_information_decode(&message, &information);

    if (information.gimbal_device_id == 0) {
        qCWarning(GimbalLog) << "_handleGimbalManagerInformation for invalid gimbal device: "
                             << information.gimbal_device_id << ", from component id: " << message.compid;
        return;
    }

    qCInfo(GimbalLog) << "[GimbalFlow]"
                      << "handle manager information"
                      << "managerCompId" << message.compid
                      << "deviceId" << information.gimbal_device_id;

    qCDebug(GimbalLog) << "_handleGimbalManagerInformation for gimbal device: " << information.gimbal_device_id << ", component id: " << message.compid;

    GimbalPairId pairId{message.compid, information.gimbal_device_id};
    auto& gimbal = _potentialGimbals[pairId];

    gimbal.setManagerCompid(message.compid);
    gimbal.setDeviceId(information.gimbal_device_id);

    if (!gimbal._receivedInformation) {
        qCDebug(GimbalLog) << "gimbal manager with compId: " << message.compid
            << " is responsible for gimbal device: " << information.gimbal_device_id;
    }

    gimbal._receivedInformation = true;
    // It is important to flag our potential gimbal manager as well, so we stop requesting gimbal_manger_information message
    auto& gimbalManager = _potentialGimbalManagers[message.compid];
    gimbalManager.receivedInformation = true;

    _checkComplete(gimbal, pairId);
}

void
GimbalController::_handleGimbalManagerStatus(const mavlink_message_t& message)
{
    mavlink_gimbal_manager_status_t status;
    mavlink_msg_gimbal_manager_status_decode(&message, &status);

    // qCDebug(GimbalLog) << "_handleGimbalManagerStatus for gimbal device: " << status.gimbal_device_id << ", component id: " << message.compid;

    if (status.gimbal_device_id == 0) {
        qCDebug(GimbalLog) << "gimbal manager with compId: " << message.compid
        << " reported status of gimbal device id: " << status.gimbal_device_id << " which is not a valid gimbal device id";
        return;
    }

    qCInfo(GimbalLog) << "[GimbalFlow]"
                      << "handle manager status"
                      << "managerCompId" << message.compid
                      << "deviceId" << status.gimbal_device_id
                      << "primarySysId" << status.primary_control_sysid
                      << "primaryCompId" << status.primary_control_compid
                      << "secondarySysId" << status.secondary_control_sysid
                      << "secondaryCompId" << status.secondary_control_compid;

    GimbalPairId pairId{message.compid, status.gimbal_device_id};
    auto& gimbal = _potentialGimbals[pairId];

    if (gimbal.deviceId()->rawValue().toUInt() == 0) {
        gimbal.setDeviceId(status.gimbal_device_id);
    } else if (gimbal.deviceId()->rawValue().toUInt() != status.gimbal_device_id) {
        qCWarning(GimbalLog) << "conflicting GIMBAL_MANAGER_STATUS.gimbal_device_id: " << status.gimbal_device_id;
    }

    if (gimbal.managerCompid()->rawValue().toUInt() == 0) {
        gimbal.setManagerCompid(message.compid);
    } else if (gimbal.managerCompid()->rawValue().toUInt() != message.compid) {
        qCWarning(GimbalLog) << "conflicting GIMBAL_MANAGER_STATUS compid: " << message.compid;
    }

    // Only log this message once
    if (!gimbal._receivedStatus) {
        qCDebug(GimbalLog) << "_handleGimbalManagerStatus: gimbal manager with compId " << message.compid
            << " is responsible for gimbal device " << status.gimbal_device_id;
    }

    gimbal._receivedStatus = true;

    const bool haveControl =
        (status.primary_control_sysid == _mavlink->getSystemId()) &&
        (status.primary_control_compid == _mavlink->getComponentId());

    const bool othersHaveControl = !haveControl &&
        (status.primary_control_sysid != 0 && status.primary_control_compid != 0);

    if (gimbal.gimbalHaveControl() != haveControl) {
        gimbal.setGimbalHaveControl(haveControl);
    }

    if (gimbal.gimbalOthersHaveControl() != othersHaveControl) {
        gimbal.setGimbalOthersHaveControl(othersHaveControl);
    }

    _checkComplete(gimbal, pairId);
}

void
GimbalController::_handleGimbalDeviceAttitudeStatus(const mavlink_message_t& message)
{
    mavlink_gimbal_device_attitude_status_t attitude_status;
    mavlink_msg_gimbal_device_attitude_status_decode(&message, &attitude_status);

    GimbalPairId pairId;

    // If gimbal_device_id is 0, we must take the compid of the message
    if (attitude_status.gimbal_device_id == 0) {
        pairId.deviceId = message.compid;

        // We do a reverse lookup here
        auto foundGimbal = std::find_if(_potentialGimbals.begin(), _potentialGimbals.end(),
                     [&](auto& gimbal) { return gimbal.deviceId()->rawValue().toUInt() == pairId.deviceId; });

        if (foundGimbal == _potentialGimbals.end()) {
            qCDebug(GimbalLog) << "_handleGimbalDeviceAttitudeStatus for unknown device id: "
                               << pairId.deviceId << " from component id: " << message.compid;
            return;
        }

        pairId.managerCompid = foundGimbal.key().managerCompid;

    // If the gimbal_device_id field is set to 1-6, we must use this device id instead
    } else if (attitude_status.gimbal_device_id <= 6) {
        pairId.deviceId = attitude_status.gimbal_device_id;
        pairId.managerCompid = message.compid;

    // Otherwise, this is invalid and we don't know how to deal with it.
    } else {
        qCDebug(GimbalLog) << "_handleGimbalDeviceAttitudeStatus for invalid device id: "
                           << attitude_status.gimbal_device_id << " from component id: " << message.compid;
        return;
    }

    qCInfo(GimbalLog) << "[GimbalFlow]"
                      << "handle device attitude"
                      << "messageCompId" << message.compid
                      << "managerCompId" << pairId.managerCompid
                      << "deviceId" << pairId.deviceId
                      << "flags" << attitude_status.flags;

    auto& gimbal = _potentialGimbals[pairId];

    const bool yaw_in_vehicle_frame = _yawInVehicleFrame(attitude_status.flags);

    gimbal.setRetracted((attitude_status.flags & GIMBAL_DEVICE_FLAGS_RETRACT) > 0);
    gimbal.setYawLock((attitude_status.flags & GIMBAL_DEVICE_FLAGS_YAW_LOCK) > 0);
    gimbal._neutral = (attitude_status.flags & GIMBAL_DEVICE_FLAGS_NEUTRAL) > 0;

    float roll, pitch, yaw;
    mavlink_quaternion_to_euler(attitude_status.q, &roll, &pitch, &yaw);

    gimbal.setAbsoluteRoll(qRadiansToDegrees(roll));
    gimbal.setAbsolutePitch(qRadiansToDegrees(pitch));

    if (yaw_in_vehicle_frame) {
        float bodyYaw = qRadiansToDegrees(yaw);
        float absoluteYaw = bodyYaw + _vehicle->heading()->rawValue().toFloat();
        if (absoluteYaw > 180.0f) {
            absoluteYaw -= 360.0f;
        }

        gimbal.setBodyYaw(bodyYaw);
        gimbal.setAbsoluteYaw(absoluteYaw);

    } else {
        float absoluteYaw = qRadiansToDegrees(yaw);
        float bodyYaw = absoluteYaw - _vehicle->heading()->rawValue().toFloat();
        if (bodyYaw < 180.0f) {
            bodyYaw += 360.0f;
        }

        gimbal.setBodyYaw(bodyYaw);
        gimbal.setAbsoluteYaw(absoluteYaw);
    }

    gimbal._receivedAttitude = true;

    _checkComplete(gimbal, pairId);
}

void
GimbalController::_requestGimbalInformation(uint8_t compid)
{
    qCInfo(GimbalLog) << "[GimbalFlow]"
                      << "request gimbal manager information"
                      << "compId" << compid;
    qCDebug(GimbalLog) << "_requestGimbalInformation(" << compid << ")";

    if(_vehicle) {
        _vehicle->sendMavCommand(compid,
                                 MAV_CMD_REQUEST_MESSAGE,
                                 false /* no error */,
                                 MAVLINK_MSG_ID_GIMBAL_MANAGER_INFORMATION);
    }
}

void
GimbalController::_checkComplete(Gimbal& gimbal, GimbalPairId pairId)
{
    if (gimbal._isComplete) {
        // Already complete, nothing to do.
        return;
    }

    if (!gimbal._receivedInformation && gimbal._requestInformationRetries > 0) {
        _requestGimbalInformation(pairId.managerCompid);
        --gimbal._requestInformationRetries;
    }
    // Limit to 1 second between set message interface requests
    static qint64 lastRequestStatusMessage = 0;
    qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (!gimbal._receivedStatus && gimbal._requestStatusRetries > 0 && now - lastRequestStatusMessage > 1000) {
        lastRequestStatusMessage = now;
        _vehicle->sendMavCommand(pairId.managerCompid,
                                 MAV_CMD_SET_MESSAGE_INTERVAL,
                                 false /* no error */,
                                 MAVLINK_MSG_ID_GIMBAL_MANAGER_STATUS,
                                 (gimbal._requestStatusRetries > 2) ? 0 : 5000000); // request default rate, if we don't succeed, last attempt is fixed 0.2 Hz instead
        --gimbal._requestStatusRetries;
        qCDebug(GimbalLog) << "attempt to set GIMBAL_MANAGER_STATUS message at"
                           << (gimbal._requestStatusRetries > 2 ? "default rate" : "0.2 Hz") << " interval for device: "
                           << gimbal.deviceId()->rawValue().toUInt() << "manager compID: " << pairId.managerCompid
                           << ", retries remaining: " << gimbal._requestStatusRetries;
    }

    if (!gimbal._receivedAttitude && gimbal._requestAttitudeRetries > 0 &&
        gimbal._receivedInformation && pairId.deviceId != 0) {
        // We request the attitude directly from the gimbal device component.
        // We can only do that once we have received the gimbal manager information
        // telling us which gimbal device it is responsible for.
        uint8_t gimbalDeviceCompid = pairId.deviceId;
        // If the device ID is 1-6, we need to request the message from the manager itself.
        if (gimbalDeviceCompid <= 6) {
            gimbalDeviceCompid = pairId.managerCompid;
        }
        _vehicle->sendMavCommand(gimbalDeviceCompid,
                                 MAV_CMD_SET_MESSAGE_INTERVAL,
                                 false /* no error */,
                                 MAVLINK_MSG_ID_GIMBAL_DEVICE_ATTITUDE_STATUS,
                                 0 /* request default rate */);

        --gimbal._requestAttitudeRetries;
        qCInfo(GimbalLog) << "[GimbalFlow]"
                          << "request device attitude status"
                          << "managerCompId" << pairId.managerCompid
                          << "deviceRequestCompId" << gimbalDeviceCompid
                          << "deviceId" << pairId.deviceId
                          << "retriesRemaining" << gimbal._requestAttitudeRetries;
    }

    if (!gimbal._receivedInformation || !gimbal._receivedStatus || !gimbal._receivedAttitude) {
        qCInfo(GimbalLog) << "[GimbalFlow]"
                          << "gimbal incomplete"
                          << "managerCompId" << pairId.managerCompid
                          << "deviceId" << pairId.deviceId
                          << "receivedInformation" << gimbal._receivedInformation
                          << "receivedStatus" << gimbal._receivedStatus
                          << "receivedAttitude" << gimbal._receivedAttitude
                          << "infoRetries" << gimbal._requestInformationRetries
                          << "statusRetries" << gimbal._requestStatusRetries
                          << "attitudeRetries" << gimbal._requestAttitudeRetries;
        // Not complete yet.
        return;
    }

    gimbal._isComplete = true;

    qCInfo(GimbalLog) << "[GimbalFlow]"
                      << "gimbal complete"
                      << "managerCompId" << pairId.managerCompid
                      << "deviceId" << pairId.deviceId
                      << "haveControl" << gimbal.gimbalHaveControl()
                      << "othersHaveControl" << gimbal.gimbalOthersHaveControl();

    // If there is no current active gimbal, set this one as active
    if (!_activeGimbal) {
        setActiveGimbal(&gimbal);
    }

    _gimbals.append(&gimbal);
    // This is needed for new Gimbals telemetry to be available for the user to show in flyview telemetry panel
    _vehicle->_addFactGroup(&gimbal, QStringLiteral("%1%2%3").arg(_gimbalFactGroupNamePrefix).arg(pairId.managerCompid).arg(pairId.deviceId));
}

bool GimbalController::_tryGetGimbalControl()
{
    if (!_activeGimbal) {
        qCInfo(GimbalLog) << "[GimbalFlow]"
                          << "tryGetControl failed"
                          << "reason" << "no active gimbal";
        qCDebug(GimbalLog) << "_tryGetGimbalControl: active gimbal is nullptr, returning";
        return false;
    }
    // This means other component is in control, show popup
    if (_activeGimbal->gimbalOthersHaveControl()) {
        qCInfo(GimbalLog) << "[GimbalFlow]"
                          << "tryGetControl blocked"
                          << "managerCompId" << _activeGimbal->managerCompid()->rawValue().toUInt()
                          << "deviceId" << _activeGimbal->deviceId()->rawValue().toUInt()
                          << "reason" << "others have control";
        qCDebug(GimbalLog) << "Others in control, showing popup for user to confirm control..";
        emit showAcquireGimbalControlPopup();
        return false;
    // This means nobody is in control, so we can adquire directly and attempt to control
    } else if (!_activeGimbal->gimbalHaveControl()) {
        qCInfo(GimbalLog) << "[GimbalFlow]"
                          << "tryGetControl acquiring"
                          << "managerCompId" << _activeGimbal->managerCompid()->rawValue().toUInt()
                          << "deviceId" << _activeGimbal->deviceId()->rawValue().toUInt();
        qCDebug(GimbalLog) << "Nobody in control, acquiring control ourselves..";
        acquireGimbalControl();
    }
    return true;
}

bool GimbalController::_yawInVehicleFrame(uint32_t flags)
{
    if ((flags & GIMBAL_DEVICE_FLAGS_YAW_IN_VEHICLE_FRAME) > 0) {
        return true;
    } else if ((flags & GIMBAL_DEVICE_FLAGS_YAW_IN_EARTH_FRAME) > 0) {
        return false;
    } else {
        // For backwards compatibility: if both new flags are 0, yaw lock defines the frame.
        return (flags & GIMBAL_DEVICE_FLAGS_YAW_LOCK) == 0;
    }
}

void GimbalController::gimbalPitchStep(int direction)
{
    qCInfo(GimbalLog) << "[GimbalFlow]"
                      << "gimbalPitchStep"
                      << "direction" << direction
                      << "hasActiveGimbal" << (_activeGimbal != nullptr);
    if (!_activeGimbal) {
        qCDebug(GimbalLog) << "gimbalStepPitch: active gimbal is nullptr, returning";
        return;
    }

    qCInfo(GimbalLog) << "[GimbalFlow]"
                      << "gimbalPitchStep target"
                      << "yawLock" << _activeGimbal->yawLock()
                      << "absolutePitch" << _activeGimbal->absolutePitch()->rawValue().toFloat()
                      << "absoluteYaw" << _activeGimbal->absoluteYaw()->rawValue().toFloat()
                      << "bodyYaw" << _activeGimbal->bodyYaw()->rawValue().toFloat();
    if (_activeGimbal->yawLock()) {
        sendPitchAbsoluteYaw(_activeGimbal->absolutePitch()->rawValue().toFloat() + direction, _activeGimbal->absoluteYaw()->rawValue().toFloat(), false);
    } else {
        sendPitchBodyYaw(_activeGimbal->absolutePitch()->rawValue().toFloat() + direction, _activeGimbal->bodyYaw()->rawValue().toFloat(), false);
    }
}

void GimbalController::gimbalYawStep(int direction)
{
    qCInfo(GimbalLog) << "[GimbalFlow]"
                      << "gimbalYawStep"
                      << "direction" << direction
                      << "hasActiveGimbal" << (_activeGimbal != nullptr);
    if (!_activeGimbal) {
        qCDebug(GimbalLog) << "gimbalStepPitch: active gimbal is nullptr, returning";
        return;
    }

    qCInfo(GimbalLog) << "[GimbalFlow]"
                      << "gimbalYawStep target"
                      << "yawLock" << _activeGimbal->yawLock()
                      << "absolutePitch" << _activeGimbal->absolutePitch()->rawValue().toFloat()
                      << "absoluteYaw" << _activeGimbal->absoluteYaw()->rawValue().toFloat()
                      << "bodyYaw" << _activeGimbal->bodyYaw()->rawValue().toFloat();
    if (_activeGimbal->yawLock()) {
        sendPitchAbsoluteYaw(_activeGimbal->absolutePitch()->rawValue().toFloat(), _activeGimbal->absoluteYaw()->rawValue().toFloat() + direction, false);
    } else {
        sendPitchBodyYaw(_activeGimbal->absolutePitch()->rawValue().toFloat(), _activeGimbal->bodyYaw()->rawValue().toFloat() + direction, false);
    }
}

void GimbalController::centerGimbal()
{
    qCInfo(GimbalLog) << "[GimbalFlow]"
                      << "gimbalController centerGimbal"
                      << "hasActiveGimbal" << (_activeGimbal != nullptr);
    if (!_activeGimbal) {
        qCDebug(GimbalLog) << "gimbalYawStep: active gimbal is nullptr, returning";
        return;
    }
    sendPitchBodyYaw(0.0, 0.0);
}

// Analog gimbal control from a joystick axis. Called repeatedly (at the joystick axis
// rate) while a stick is deflected. pitch/yaw are deflections in [-1..1]. We integrate an
// internal angle target at CameraSlideSpeed (deg/s) and send angle targets, mirroring the
// click-and-drag path - true MAVLink rate commands are unreliable on the AP side.
void GimbalController::gimbalAxisControl(float pitch, float yaw)
{
    if (!_activeGimbal) {
        _gimbalAxisControlActive = false;
        return;
    }

    // A (0,0) call means the stick returned to center: end the move so the next
    // deflection re-seeds the target from the gimbal's current attitude.
    if (pitch == 0.0f && yaw == 0.0f) {
        _gimbalAxisControlActive = false;
        return;
    }

    if (!_gimbalAxisControlActive) {
        _gimbalAxisPitchTarget = _activeGimbal->absolutePitch()->rawValue().toFloat();
        _gimbalAxisYawTarget   = _activeGimbal->yawLock()
                                     ? _activeGimbal->absoluteYaw()->rawValue().toFloat()
                                     : _activeGimbal->bodyYaw()->rawValue().toFloat();
        _gimbalAxisControlActive = true;
        _gimbalAxisElapsed.start();
    }

    // Time since the previous update, so the slew speed is CameraSlideSpeed (deg/s)
    // regardless of the joystick polling frequency.
    float dt = static_cast<float>(_gimbalAxisElapsed.restart()) / 1000.0f;
    if (dt <= 0.0f || dt > 0.5f) {
        dt = 0.04f; // sane fallback (~25 Hz) for the first tick or after a long pause
    }

    const float maxSpeed = qgcApp()->toolbox()->settingsManager()->gimbalControllerSettings()->CameraSlideSpeed()->rawValue().toFloat();

    _gimbalAxisPitchTarget += pitch * maxSpeed * dt;
    _gimbalAxisYawTarget   += yaw   * maxSpeed * dt;

    // Keep pitch within typical gimbal limits and yaw wrapped to [-180, 180].
    _gimbalAxisPitchTarget = qBound(-90.0f, _gimbalAxisPitchTarget, 90.0f);
    while (_gimbalAxisYawTarget > 180.0f)  { _gimbalAxisYawTarget -= 360.0f; }
    while (_gimbalAxisYawTarget < -180.0f) { _gimbalAxisYawTarget += 360.0f; }

    qCDebug(GimbalLog) << "[GimbalFlow]"
                       << "gimbalAxisControl"
                       << "pitch" << pitch << "yaw" << yaw
                       << "pitchTarget" << _gimbalAxisPitchTarget
                       << "yawTarget" << _gimbalAxisYawTarget
                       << "yawLock" << _activeGimbal->yawLock();

    if (_activeGimbal->yawLock()) {
        sendPitchAbsoluteYaw(_gimbalAxisPitchTarget, _gimbalAxisYawTarget, false);
    } else {
        sendPitchBodyYaw(_gimbalAxisPitchTarget, _gimbalAxisYawTarget, false);
    }
}

// Pan and tilt comes as +-(0-1)
void GimbalController::gimbalOnScreenControl(float panPct, float tiltPct, bool clickAndPoint, bool clickAndDrag, bool rateControl, bool retract, bool neutral, bool yawlock)
{
    qCInfo(GimbalLog) << "[GimbalFlow]"
                      << "gimbalOnScreenControl"
                      << "panPct" << panPct
                      << "tiltPct" << tiltPct
                      << "clickAndPoint" << clickAndPoint
                      << "clickAndDrag" << clickAndDrag
                      << "rateControl" << rateControl
                      << "hasActiveGimbal" << (_activeGimbal != nullptr);
    if (!_activeGimbal) {
        qCDebug(GimbalLog) << "gimbalOnScreenControl: active gimbal is nullptr, returning";
        return;
    }
    // click and point, based on FOV
    if (clickAndPoint) {
        float hFov = qgcApp()->toolbox()->settingsManager()->gimbalControllerSettings()->CameraHFov()->rawValue().toFloat();
        float vFov = qgcApp()->toolbox()->settingsManager()->gimbalControllerSettings()->CameraVFov()->rawValue().toFloat();

        float panIncDesired =  panPct  * hFov * 0.5f;
        float tiltIncDesired = tiltPct * vFov * 0.5f;

        float panDesired = panIncDesired + _activeGimbal->bodyYaw()->rawValue().toFloat();
        float tiltDesired = tiltIncDesired + _activeGimbal->absolutePitch()->rawValue().toFloat();

        if (_activeGimbal->yawLock()) {
            sendPitchAbsoluteYaw(tiltDesired, panDesired + _vehicle->heading()->rawValue().toFloat(), false);
        } else {
            sendPitchBodyYaw(tiltDesired, panDesired, false);
        }

    // click and drag, based on maximum speed
    } else if (clickAndDrag) {
        // Should send rate commands, but it seems for some reason it is not working on AP side.
        // Pitch works ok but yaw doesn't stop, it keeps like inertia, like if it was buffering the messages.
        // So we do a workaround with angle targets
        float maxSpeed = qgcApp()->toolbox()->settingsManager()->gimbalControllerSettings()->CameraSlideSpeed()->rawValue().toFloat();

        float panIncDesired  = panPct * maxSpeed  * 0.1f;
        float tiltIncDesired = tiltPct * maxSpeed * 0.1f;

        float panDesired = panIncDesired + _activeGimbal->bodyYaw()->rawValue().toFloat();
        float tiltDesired = tiltIncDesired + _activeGimbal->absolutePitch()->rawValue().toFloat();

        if (_activeGimbal->yawLock()) {
            sendPitchAbsoluteYaw(tiltDesired, panDesired + _vehicle->heading()->rawValue().toFloat(), false);
        } else {
            sendPitchBodyYaw(tiltDesired, panDesired, false);
        }
    }
}

void GimbalController::sendPitchBodyYaw(float pitch, float yaw, bool showError) {
    if (!_tryGetGimbalControl()) {
        return;
    }

    // qDebug() << "sendPitch: " << pitch << " BodyYaw: " << yaw;

    unsigned flags = GIMBAL_MANAGER_FLAGS_ROLL_LOCK
        | GIMBAL_MANAGER_FLAGS_PITCH_LOCK
        | GIMBAL_MANAGER_FLAGS_YAW_IN_VEHICLE_FRAME;

    _vehicle->sendMavCommand(
                _activeGimbal->managerCompid()->rawValue().toUInt(),
                MAV_CMD_DO_GIMBAL_MANAGER_PITCHYAW,
                showError,
                pitch,
                yaw,
                NAN,
                NAN,
                flags,
                0,
                _activeGimbal->deviceId()->rawValue().toUInt());
}

void GimbalController::sendPitchAbsoluteYaw(float pitch, float yaw, bool showError) {
    if (!_tryGetGimbalControl()) {
        return;
    }

    if (yaw > 180.0f) {
        yaw -= 360.0f;
    }

    if (yaw < -180.0f) {
        yaw += 360.0f;
    }

    // qDebug() << "sendPitch: " << pitch << " absoluteYaw: " << yaw;

    unsigned flags = GIMBAL_MANAGER_FLAGS_ROLL_LOCK
        | GIMBAL_MANAGER_FLAGS_PITCH_LOCK
        | GIMBAL_MANAGER_FLAGS_YAW_LOCK
        | GIMBAL_MANAGER_FLAGS_YAW_IN_EARTH_FRAME;

    _vehicle->sendMavCommand(
                _activeGimbal->managerCompid()->rawValue().toUInt(),
                MAV_CMD_DO_GIMBAL_MANAGER_PITCHYAW,
                showError,
                pitch,
                yaw,
                NAN,
                NAN,
                flags,
                0,
                _activeGimbal->deviceId()->rawValue().toUInt());
}

void GimbalController::toggleGimbalRetracted(bool set)
{
    if (!_tryGetGimbalControl()) {
        return;
    }

    uint32_t flags = 0;
    if (set) {
        flags |= GIMBAL_DEVICE_FLAGS_RETRACT;
    } else {
        flags &= ~GIMBAL_DEVICE_FLAGS_RETRACT;
    }

    sendPitchYawFlags(flags);
}

void GimbalController::toggleGimbalYawLock(bool set)
{
    if (!_tryGetGimbalControl()) {
        return;
    }

    // Roll and pitch are usually "locked", so with horizon and not with aircraft.
    uint32_t flags = GIMBAL_DEVICE_FLAGS_ROLL_LOCK | GIMBAL_DEVICE_FLAGS_PITCH_LOCK;
    if (set) {
        flags |= GIMBAL_DEVICE_FLAGS_YAW_LOCK;
    }

    sendPitchYawFlags(flags);
}

void GimbalController::sendPitchYawFlags(uint32_t flags)
{
    const bool yaw_in_vehicle_frame = _yawInVehicleFrame(flags);

    _vehicle->sendMavCommand(
                _activeGimbal->managerCompid()->rawValue().toUInt(),
                MAV_CMD_DO_GIMBAL_MANAGER_PITCHYAW,
                true,
                _activeGimbal->absolutePitch()->rawValue().toFloat(),
                yaw_in_vehicle_frame ? _activeGimbal->bodyYaw()->rawValue().toFloat() : _activeGimbal->absoluteYaw()->rawValue().toFloat(),
                NAN,
                NAN,
                flags,
                0,
                _activeGimbal->deviceId()->rawValue().toUInt());
}

void GimbalController::acquireGimbalControl()
{
    if (!_activeGimbal) {
        qCDebug(GimbalLog) << "acquireGimbalControl: active gimbal is nullptr, returning";
        return;
    }
    _vehicle->sendMavCommand(
        _activeGimbal->managerCompid()->rawValue().toUInt(),
        MAV_CMD_DO_GIMBAL_MANAGER_CONFIGURE,
        true,
        _mavlink->getSystemId(), // Set us in primary control.
        _mavlink->getComponentId(), // Set us in primary control
        -1.f, // Leave secondary unchanged
        -1.f, // Leave secondary unchanged
        NAN, // Reserved
        NAN, // Reserved
        _activeGimbal->deviceId()->rawValue().toUInt());
}

void GimbalController::releaseGimbalControl()
{
    if (!_activeGimbal) {
        qCDebug(GimbalLog) << "releaseGimbalControl: active gimbal is nullptr, returning";
        return;
    }
    _vehicle->sendMavCommand(
        _activeGimbal->managerCompid()->rawValue().toUInt(),
        MAV_CMD_DO_GIMBAL_MANAGER_CONFIGURE,
        true,
        -3.f, // Release primary control if we have control
        -3.f, // Release primary control if we have control
        -1.f, // Leave secondary control unchanged
        -1.f, // Leave secondary control unchanged
        NAN, // Reserved
        NAN, // Reserved
        _activeGimbal->deviceId()->rawValue().toUInt());
}

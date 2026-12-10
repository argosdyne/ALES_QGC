/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/


#include "APMSensorsComponentController.h"
#include "QGCMAVLink.h"
#include "UAS.h"
#include "QGCApplication.h"
#include "APMAutoPilotPlugin.h"
#include "ParameterManager.h"

#include <QVariant>
#include <QQmlProperty>

QGC_LOGGING_CATEGORY(APMSensorsComponentControllerLog, "APMSensorsComponentControllerLog")
QGC_LOGGING_CATEGORY(APMSensorsComponentControllerVerboseLog, "APMSensorsComponentControllerVerboseLog")

const char* APMSensorsComponentController::_compassCalFitnessParam = "COMPASS_CAL_FIT";

APMSensorsComponentController::APMSensorsComponentController(void)
    : _sensorsComponent(nullptr)
    , _statusLog(nullptr)
    , _progressBar(nullptr)
    , _nextButton(nullptr)
    , _cancelButton(nullptr)
    , _showOrientationCalArea(false)
    , _calTypeInProgress(CalTypeNone)
    , _orientationCalDownSideDone(false)
    , _orientationCalUpsideDownSideDone(false)
    , _orientationCalLeftSideDone(false)
    , _orientationCalRightSideDone(false)
    , _orientationCalNoseDownSideDone(false)
    , _orientationCalTailDownSideDone(false)
    , _orientationCalDownSideVisible(false)
    , _orientationCalUpsideDownSideVisible(false)
    , _orientationCalLeftSideVisible(false)
    , _orientationCalRightSideVisible(false)
    , _orientationCalNoseDownSideVisible(false)
    , _orientationCalTailDownSideVisible(false)
    , _orientationCalDownSideInProgress(false)
    , _orientationCalUpsideDownSideInProgress(false)
    , _orientationCalLeftSideInProgress(false)
    , _orientationCalRightSideInProgress(false)
    , _orientationCalNoseDownSideInProgress(false)
    , _orientationCalTailDownSideInProgress(false)
    , _orientationCalDownSideRotate(false)
    , _orientationCalUpsideDownSideRotate(false)
    , _orientationCalLeftSideRotate(false)
    , _orientationCalRightSideRotate(false)
    , _orientationCalNoseDownSideRotate(false)
    , _orientationCalTailDownSideRotate(false)
    , _waitingForCancel(false)
    , _restoreCompassCalFitness(false)
{
    _vehicleAlive = _vehicle;
    APMAutoPilotPlugin * apmPlugin = qobject_cast<APMAutoPilotPlugin*>(_vehicle->autopilotPlugin());

    // Find the sensors component
    foreach (const QVariant& varVehicleComponent, apmPlugin->vehicleComponents()) {
        _sensorsComponent = qobject_cast<APMSensorsComponent*>(varVehicleComponent.value<VehicleComponent*>());
        if (_sensorsComponent) {
            break;
        }
    }

    if (_sensorsComponent) {
        connect(_sensorsComponent, &VehicleComponent::setupCompleteChanged, this, &APMSensorsComponentController::setupNeededChanged);
    } else {
        qWarning() << "Sensors component is missing";
    }

    _answerTimer.setSingleShot(true);
    _answerTimer.setInterval(_answerTimeoutMsecs);
    connect(&_answerTimer, &QTimer::timeout, this, &APMSensorsComponentController::_answerTimeout);
    _motStopTimer.setInterval(_motStopIntervalMsecs);
    connect(&_motStopTimer, &QTimer::timeout, this, &APMSensorsComponentController::_compassMotStopTick);
}

/// A calibration was requested: it fails if the vehicle shows no sign of it in time
void APMSensorsComponentController::_startAnswerTimeout(void)
{
    _calStarted = false;
    _answerTimer.start();
}

/// The vehicle answered the start of the calibration (accepted it or sent its first step)
void APMSensorsComponentController::_vehicleAnswered(void)
{
    _calStarted = true;
    _answerTimer.stop();
}

void APMSensorsComponentController::_answerTimeout(void)
{
    if (_calTypeInProgress == CalTypeNone) {
        return;
    }
    qCDebug(APMSensorsComponentControllerLog) << "No answer from the vehicle, calibration type" << _calTypeInProgress;
    _appendStatusLog(tr("The vehicle did not answer. Try again, or restart the vehicle."));
    _stopCalibration(StopCalibrationFailed);
}

APMSensorsComponentController::~APMSensorsComponentController()
{
    // The Simple page can be destroyed after the Vehicle (MultiVehicleManager deletes it first): never write through a
    // deleted Vehicle; with a live one, end a calibration still running (code review 7 #12)
    if (_vehicleAlive) {
        abortCalibration();
        _restorePreviousCompassCalFitness();
    }
}

void APMSensorsComponentController::abortCalibration(void)
{
    // The answer timeout and the compass probe / start (bug #40946) belong to the calibration too: a timeout after
    // "Stop waiting" ended it again as failed, and a late probe answer started a compass calibration nobody waited for.
    // The probe runs before _calTypeInProgress is set, so it counts as running.
    _answerTimer.stop();
    _motStopTimer.stop();
    _motStopping = false;
    const bool magCalPending = _magCalProbePending || _magCalStartPending;
    _magCalProbePending = false;
    _magCalStartPending = false;
    if (!_vehicleAlive || (_calTypeInProgress == CalTypeNone && !magCalPending)) {
        return;
    }
    if (_calStarted) {
        _refreshParams(_calTypeInProgress);     // the drone may have written values before it was stopped
    }
    disconnect(qgcApp()->toolbox()->mavlinkProtocol(), &MAVLinkProtocol::messageReceived, this, &APMSensorsComponentController::_mavlinkMessageReceived);
    disconnect(_vehicle, &Vehicle::textMessageReceived, this, &APMSensorsComponentController::_handleUASTextMessage);
    disconnect(_vehicle, &Vehicle::mavCommandResult, this, &APMSensorsComponentController::_mavCommandResult);
    // accelerometer, level, barometer, gyro and CompassMot turned the link-loss check off; only _stopCalibration turned it
    // on again, so "Stop waiting" or leaving the page left it off for the rest of the session
    _vehicle->vehicleLinkManager()->setCommunicationLostEnabled(true);
    // ArduCopter leaves CompassMot (motors armed, throttle passed through, failsafes off) only on a COMMAND_ACK from the
    // GCS: a page closed in the middle (Back, the emergency-stop combo jumping to the fly screen) must end it too. No
    // retries are possible from here, so the ACK goes out three times (code review 8 #7).
    if (_calTypeInProgress == CalTypeCompassMot) {
        for (int i = 0; i < 3; i++) {
            _sendCalibrationAck();
        }
        qCWarning(APMSensorsComponentControllerLog) << "CompassMot ended from the app (page closed)";
    }
    // The six-position accelerometer calibration kept running in the drone (asking for positions) when the page was
    // closed in the middle (Back, the emergency-stop combo or the messages sheet jumping to the fly screen): ask it to
    // stop, as Cancel does (round 10 backlog #36). Nothing is saved: no parameters to read again.
    if (_calTypeInProgress == CalTypeAccel) {
        _vehicle->stopCalibration(false /* showError */);
        qCWarning(APMSensorsComponentControllerLog) << "Accelerometer calibration stopped from the app (page closed)";
    }
    if (_calTypeInProgress == CalTypeOnboardCompass || magCalPending) {
        if (!_vehicle->isMavCommandPending(_vehicle->defaultComponentId(), MAV_CMD_DO_CANCEL_MAG_CAL)) {
            _vehicle->sendMavCommand(_vehicle->defaultComponentId(), MAV_CMD_DO_CANCEL_MAG_CAL, false /* showError */);
        }
        _restorePreviousCompassCalFitness();
    }
    _calTypeInProgress = CalTypeNone;
    if (_waitingForCancel) {
        _waitingForCancel = false;
        emit waitingForCancelChanged();
    }
}

/// Appends the specified text to the status log area in the ui
void APMSensorsComponentController::_appendStatusLog(const QString& text)
{
    Q_ASSERT(_statusLog);
    
    QVariant returnedValue;
    QVariant varText = text;
    QMetaObject::invokeMethod(_statusLog,
                              "append",
                              Q_RETURN_ARG(QVariant, returnedValue),
                              Q_ARG(QVariant, varText));
}

void APMSensorsComponentController::_startLogCalibration(void)
{
    _hideAllCalAreas();
    
    connect(_vehicle, &Vehicle::textMessageReceived, this, &APMSensorsComponentController::_handleUASTextMessage);
    
    emit setAllCalButtonsEnabled(false);
    if (_calTypeInProgress == CalTypeAccel || _calTypeInProgress == CalTypeCompassMot) {
        _nextButton->setEnabled(true);
    }
    _cancelButton->setEnabled(_calTypeInProgress == CalTypeOnboardCompass);

    connect(qgcApp()->toolbox()->mavlinkProtocol(), &MAVLinkProtocol::messageReceived, this, &APMSensorsComponentController::_mavlinkMessageReceived);
}

void APMSensorsComponentController::_startVisualCalibration(void)
{
    emit setAllCalButtonsEnabled(false);
    _cancelButton->setEnabled(true);
    _nextButton->setEnabled(false);

    _resetInternalState();
    
    _progressBar->setProperty("value", 0);

    connect(qgcApp()->toolbox()->mavlinkProtocol(), &MAVLinkProtocol::messageReceived, this, &APMSensorsComponentController::_mavlinkMessageReceived);
}

void APMSensorsComponentController::_resetInternalState(void)
{
    _orientationCalDownSideDone = true;
    _orientationCalUpsideDownSideDone = true;
    _orientationCalLeftSideDone = true;
    _orientationCalRightSideDone = true;
    _orientationCalTailDownSideDone = true;
    _orientationCalNoseDownSideDone = true;
    _orientationCalDownSideInProgress = false;
    _orientationCalUpsideDownSideInProgress = false;
    _orientationCalLeftSideInProgress = false;
    _orientationCalRightSideInProgress = false;
    _orientationCalNoseDownSideInProgress = false;
    _orientationCalTailDownSideInProgress = false;
    _orientationCalDownSideRotate = false;
    _orientationCalUpsideDownSideRotate = false;
    _orientationCalLeftSideRotate = false;
    _orientationCalRightSideRotate = false;
    _orientationCalNoseDownSideRotate = false;
    _orientationCalTailDownSideRotate = false;

    emit orientationCalSidesRotateChanged();
    emit orientationCalSidesDoneChanged();
    emit orientationCalSidesInProgressChanged();
}

void APMSensorsComponentController::_stopCalibration(APMSensorsComponentController::StopCalibrationCode code)
{
    // ArduCopter leaves CompassMot (motors armed, throttle passed through, failsafes off) only on a COMMAND_ACK from
    // the GCS: every way out of it sends that ACK, also a failure or a timeout (code review 10 #33). A drone that
    // already ended ignores it.
    if (_calTypeInProgress == CalTypeCompassMot && _vehicleAlive) {
        for (int i = 0; i < 3; i++) {
            _sendCalibrationAck();
        }
    }
    _answerTimer.stop();
    _motStopTimer.stop();
    _motStopping = false;
    _motLastStatus.invalidate();
    // a compass command result still to come belongs to this calibration only
    _magCalProbePending = false;
    _magCalStartPending = false;
    disconnect(_vehicle, &Vehicle::mavCommandResult, this, &APMSensorsComponentController::_mavCommandResult);
    disconnect(qgcApp()->toolbox()->mavlinkProtocol(), &MAVLinkProtocol::messageReceived, this, &APMSensorsComponentController::_mavlinkMessageReceived);
    _vehicle->vehicleLinkManager()->setCommunicationLostEnabled(true);

    disconnect(_vehicle, &Vehicle::textMessageReceived, this, &APMSensorsComponentController::_handleUASTextMessage);
    
    emit setAllCalButtonsEnabled(true);
    _nextButton->setEnabled(false);
    _cancelButton->setEnabled(false);

    if (_calTypeInProgress == CalTypeOnboardCompass) {
        _restorePreviousCompassCalFitness();
    }

    if (code == StopCalibrationSuccess) {
        _resetInternalState();
        _progressBar->setProperty("value", 1);
        if (parameterExists(FactSystem::defaultComponentId, QStringLiteral("COMPASS_LEARN"))) {
            getParameterFact(FactSystem::defaultComponentId, QStringLiteral("COMPASS_LEARN"))->setRawValue(0);
        }
    } else {
        _progressBar->setProperty("value", 0);
    }
    
    _waitingForCancel = false;
    emit waitingForCancelChanged();

    _refreshParams(_calTypeInProgress);
    
    switch (code) {
    case StopCalibrationSuccess:
        _orientationCalAreaHelpText->setProperty("text", tr("Calibration complete"));
        emit resetStatusTextArea();
        emit calibrationComplete(_calTypeInProgress);
        break;

    case StopCalibrationSuccessShowLog:
        emit calibrationComplete(_calTypeInProgress);
        break;

    case StopCalibrationCancelled:
        emit resetStatusTextArea();
        _hideAllCalAreas();
        break;

    default:
        // Assume failed
        _hideAllCalAreas();
        qgcApp()->showAppMessage(tr("Calibration failed. Calibration log will be displayed."));
        break;
    }
    
    _calTypeInProgress = CalTypeNone;
}

void APMSensorsComponentController::_mavCommandResult(int vehicleId, int component, int command, int result, bool noReponseFromVehicle)
{
    Q_UNUSED(component);

    if (_vehicle->id() != vehicleId) {
        return;
    }

    if (command == MAV_CMD_DO_CANCEL_MAG_CAL) {
        // Only the probe sent by calibrateCompass() starts a calibration: the result of a user cancel is not a start
        if (!_magCalProbePending) {
            return;
        }
        _magCalProbePending = false;
        if (result != MAV_RESULT_ACCEPTED) {
            // No onboard compass calibration, or no answer: end it, it would otherwise stay "in progress"
            qCDebug(APMSensorsComponentControllerLog) << "Onboard compass calibration probe failed, result" << result << "no response" << noReponseFromVehicle;
            _appendStatusLog(noReponseFromVehicle ? tr("The vehicle did not answer. Try again, or restart the vehicle.")
                                                  : tr("The vehicle refused to start the calibration."));
            _stopCalibration(StopCalibrationFailed);
            return;
        }

        // Onboard mag cal is supported
        _calTypeInProgress = CalTypeOnboardCompass;
        _rgCompassCalProgress[0] = 0;
        _rgCompassCalProgress[1] = 0;
        _rgCompassCalProgress[2] = 0;
        _rgCompassCalComplete[0] = false;
        _rgCompassCalComplete[1] = false;
        _rgCompassCalComplete[2] = false;

        _startLogCalibration();
        uint8_t compassBits = 0;
        bool    compassFound = false;
        const char* devIdParams[3] = { "COMPASS_DEV_ID", "COMPASS_DEV_ID2", "COMPASS_DEV_ID3" };
        const char* useParams[3]   = { "COMPASS_USE",    "COMPASS_USE2",    "COMPASS_USE3" };
        for (int i = 0; i < 3; i++) {
            const bool present = getParameterFact(FactSystem::defaultComponentId, QString::fromLatin1(devIdParams[i]))->rawValue().toInt() > 0;
            compassFound |= present;
            if (present && getParameterFact(FactSystem::defaultComponentId, QString::fromLatin1(useParams[i]))->rawValue().toBool()) {
                compassBits |= 1 << i;
                qCDebug(APMSensorsComponentControllerLog) << "Performing onboard compass cal for compass" << i + 1;
            } else {
                _rgCompassCalComplete[i] = true;
                _rgCompassCalSucceeded[i] = true;
                _rgCompassCalFitness[i] = 0;
            }
        }

        if (compassBits == 0) {
            // A mask of 0 means "all compasses" to the vehicle: never send it. Every COMPASS_DEV_IDn = 0 means the
            // vehicle found no compass (it refuses the start); found but all COMPASS_USEn = 0 means none is in use.
            _appendStatusLog(compassFound ? tr("No compass is in use. Turn on a compass (COMPASS_USE) and try again.")
                                          : tr("No compass found. Check the compass connection and restart the vehicle."));
            _stopCalibration(StopCalibrationFailed);
            return;
        }

        // We bump up the fitness value so calibration will always succeed
        Fact* compassCalFitness = getParameterFact(FactSystem::defaultComponentId, _compassCalFitnessParam);
        _restoreCompassCalFitness = true;
        _previousCompassCalFitness = compassCalFitness->rawValue().toFloat();
        getParameterFact(FactSystem::defaultComponentId, _compassCalFitnessParam)->setRawValue(100.0);

        _appendStatusLog(tr("Rotate the vehicle randomly around all axes until the progress bar fills all the way to the right ."));
        _magCalStartPending = true;
        _vehicle->sendMavCommand(_vehicle->defaultComponentId(),
                                 MAV_CMD_DO_START_MAG_CAL,
                                 false,         // showError: a refusal ends the calibration with its own text
                                 compassBits,   // which compass(es) to calibrate
                                 0,             // no retry on failure
                                 1,             // save values after complete
                                 0,             // no delayed start
                                 0);            // no auto-reboot
    } else if (command == MAV_CMD_DO_START_MAG_CAL) {
        if (!_magCalStartPending) {
            return;
        }
        _magCalStartPending = false;
        disconnect(_vehicle, &Vehicle::mavCommandResult, this, &APMSensorsComponentController::_mavCommandResult);
        if (result == MAV_RESULT_ACCEPTED) {
            _vehicleAnswered();
        } else {
            qCDebug(APMSensorsComponentControllerLog) << "DO_START_MAG_CAL refused, result" << result << "no response" << noReponseFromVehicle;
            _appendStatusLog(noReponseFromVehicle ? tr("The vehicle did not answer. Try again, or restart the vehicle.")
                                                  : tr("The vehicle refused to start the calibration."));
            _stopCalibration(StopCalibrationFailed);     // also restores COMPASS_CAL_FIT
        }
    } else if (command == MAV_CMD_FIXED_MAG_CAL_YAW) {
        if (result == MAV_RESULT_ACCEPTED) {
            _calStarted = true;
            _refreshParams(CalTypeOnboardCompass);      // the north calibration runs without a calibration type
            _appendStatusLog(tr("Successfully completed"));
            _stopCalibration(StopCalibrationSuccessShowLog);
        } else {
            _appendStatusLog(tr("Failed"));
            _stopCalibration(StopCalibrationFailed);
        }
    }
}

void APMSensorsComponentController::calibrateCompass(void)
{
    // First we need to determine if the vehicle support onboard compass cal. There isn't an easy way to
    // do this. A hack is to send the mag cancel command and see if it is accepted.
    _calStarted = false;
    _magCalProbePending = true;
    _magCalStartPending = false;
    connect(_vehicle, &Vehicle::mavCommandResult, this, &APMSensorsComponentController::_mavCommandResult, Qt::UniqueConnection);
    _sendMagCalProbe();

    // Now we wait for the result to come back (sendMavCommand reports no answer as a failed result)
}

/// Sends the DO_CANCEL_MAG_CAL probe. The cancel of a previous calibration may still wait for its answer: the
/// probe would then be refused at once as a duplicate command (it looks like a refusal), so wait for it first.
void APMSensorsComponentController::_sendMagCalProbe(void)
{
    if (!_magCalProbePending) {
        return;
    }
    if (_vehicle->isMavCommandPending(_vehicle->defaultComponentId(), MAV_CMD_DO_CANCEL_MAG_CAL)) {
        QTimer::singleShot(500, this, &APMSensorsComponentController::_sendMagCalProbe);
        return;
    }
    _vehicle->sendMavCommand(_vehicle->defaultComponentId(), MAV_CMD_DO_CANCEL_MAG_CAL, false /* showError */);
}

void APMSensorsComponentController::calibrateCompassNorth(float lat, float lon, int mask)
{
    _calStarted = false;
    _startLogCalibration();
    connect(_vehicle, &Vehicle::mavCommandResult, this, &APMSensorsComponentController::_mavCommandResult, Qt::UniqueConnection);
    _vehicle->sendMavCommand(_vehicle->defaultComponentId(), MAV_CMD_FIXED_MAG_CAL_YAW, true /* showError */, 0 /* north*/, mask, lat, lon);
}

void APMSensorsComponentController::calibrateAccel(bool doSimpleAccelCal)
{

    _calTypeInProgress = CalTypeAccel;
    if (doSimpleAccelCal) {
        _startLogCalibration();
        _calTypeInProgress = CalTypeAccelFast;
        _startAnswerTimeout();
        _vehicle->startCalibration(Vehicle::CalibrationAPMAccelSimple);
        return;
    }
    _vehicle->vehicleLinkManager()->setCommunicationLostEnabled(false);
    _startVisualCalibration();      // Cancel stays on (Simple UI): see cancelCalibration()
    _orientationCalAreaHelpText->setProperty("text", tr("Hold still in the current orientation and press Next when ready"));

    // Reset all progress indication
    _orientationCalDownSideDone = false;
    _orientationCalUpsideDownSideDone = false;
    _orientationCalLeftSideDone = false;
    _orientationCalRightSideDone = false;
    _orientationCalTailDownSideDone = false;
    _orientationCalNoseDownSideDone = false;
    _orientationCalDownSideInProgress = false;
    _orientationCalUpsideDownSideInProgress = false;
    _orientationCalLeftSideInProgress = false;
    _orientationCalRightSideInProgress = false;
    _orientationCalNoseDownSideInProgress = false;
    _orientationCalTailDownSideInProgress = false;

    // Reset all visibility
    _orientationCalDownSideVisible = false;
    _orientationCalUpsideDownSideVisible = false;
    _orientationCalLeftSideVisible = false;
    _orientationCalRightSideVisible = false;
    _orientationCalTailDownSideVisible = false;
    _orientationCalNoseDownSideVisible = false;

    _calTypeInProgress = CalTypeAccel;
    _orientationCalDownSideVisible = true;
    _orientationCalUpsideDownSideVisible = true;
    _orientationCalLeftSideVisible = true;
    _orientationCalRightSideVisible = true;
    _orientationCalTailDownSideVisible = true;
    _orientationCalNoseDownSideVisible = true;

    emit orientationCalSidesDoneChanged();
    emit orientationCalSidesVisibleChanged();
    emit orientationCalSidesInProgressChanged();
    _updateAndEmitShowOrientationCalArea(true);

    _startAnswerTimeout();
    _vehicle->startCalibration(Vehicle::CalibrationAccel);
}

void APMSensorsComponentController::calibrateMotorInterference(void)
{
    _calTypeInProgress = CalTypeCompassMot;
    _compassMotThrottle = _compassMotCurrent = _compassMotInterference = -1;
    emit compassMotStatusChanged();
    _vehicle->vehicleLinkManager()->setCommunicationLostEnabled(false);
    _startLogCalibration();
    _appendStatusLog(tr("Raise the throttle slowly to between 50% ~ 75% (the props will spin!) for 5 ~ 10 seconds."));
    _appendStatusLog(tr("Quickly bring the throttle back down to zero"));
    _appendStatusLog(tr("Press the Next button to complete the calibration"));
    _startAnswerTimeout();
    _vehicle->startCalibration(Vehicle::CalibrationAPMCompassMot);
}

void APMSensorsComponentController::levelHorizon(void)
{
    _calTypeInProgress = CalTypeLevelHorizon;
    _vehicle->vehicleLinkManager()->setCommunicationLostEnabled(false);
    _startLogCalibration();
    _appendStatusLog(tr("Hold the vehicle in its level flight position."));
    _startAnswerTimeout();
    _vehicle->startCalibration(Vehicle::CalibrationLevel);
}

void APMSensorsComponentController::calibratePressure(void)
{
    _calTypeInProgress = CalTypePressure;
    _vehicle->vehicleLinkManager()->setCommunicationLostEnabled(false);
    _startLogCalibration();
    _appendStatusLog(tr("Requesting pressure calibration..."));
    _startAnswerTimeout();
    _vehicle->startCalibration(Vehicle::CalibrationAPMPressureAirspeed);
}

void APMSensorsComponentController::calibrateGyro(void)
{
    _calTypeInProgress = CalTypeGyro;
    _vehicle->vehicleLinkManager()->setCommunicationLostEnabled(false);
    _startLogCalibration();
    _appendStatusLog(tr("Requesting gyro calibration..."));
    _startAnswerTimeout();
    _vehicle->startCalibration(Vehicle::CalibrationGyro);
}

void APMSensorsComponentController::_handleUASTextMessage(int uasId, int compId, int severity, QString text)
{
    Q_UNUSED(severity);

    // calibration texts come from the autopilot only (code review 10 #9, class 18)
    if (uasId != _vehicle->id() || (_vehicle->defaultComponentId() != MAV_COMP_ID_ALL && compId != _vehicle->defaultComponentId())) {
        return;
    }

    QString originalMessageText = text;
    text = text.toLower();

    QStringList hidePrefixList = { QStringLiteral("prearm:"), QStringLiteral("ekf"), QStringLiteral("arm"), QStringLiteral("initialising") };
    for (const QString& hidePrefix: hidePrefixList) {
        if (text.startsWith(hidePrefix)) {
            return;
        }
    }

    _appendStatusLog(originalMessageText);
    qCDebug(APMSensorsComponentControllerLog) << originalMessageText << severity;
}

/// Reads again the values the calibration of this type writes. It used to read every COMPASS_* and INS_* value
/// (about 100) after any calibration end, also a refused one: the vehicle drops part of such a burst on a slow
/// link and every value read 5 times in vain opened its own "Parameter read failed" message.
void APMSensorsComponentController::_refreshParams(CalType_t calType)
{
    if (!_calStarted) {
        return;     // the vehicle never started it: nothing changed
    }
    _calStarted = false;

    QStringList prefixes;
    switch (calType) {
    case CalTypeOnboardCompass:
        prefixes << QStringLiteral("COMPASS_OFS") << QStringLiteral("COMPASS_DIA") << QStringLiteral("COMPASS_ODI")
                 << QStringLiteral("COMPASS_SCALE") << QStringLiteral("COMPASS_ORIENT");
        break;
    case CalTypeCompassMot:
        prefixes << QStringLiteral("COMPASS_MOT");
        break;
    case CalTypeAccel:
    case CalTypeAccelFast:
        prefixes << QStringLiteral("INS_ACCOFFS") << QStringLiteral("INS_ACC2OFFS") << QStringLiteral("INS_ACC3OFFS")
                 << QStringLiteral("INS_ACCSCAL") << QStringLiteral("INS_ACC2SCAL") << QStringLiteral("INS_ACC3SCAL")
                 << QStringLiteral("AHRS_TRIM");
        break;
    case CalTypeLevelHorizon:
        prefixes << QStringLiteral("AHRS_TRIM");
        break;
    case CalTypeGyro:
        prefixes << QStringLiteral("INS_GYROFFS") << QStringLiteral("INS_GYR2OFFS") << QStringLiteral("INS_GYR3OFFS");
        break;
    default:
        break;      // barometer: no stored value the app shows
    }
    for (const QString& prefix: prefixes) {
        _vehicle->parameterManager()->refreshParametersPrefix(FactSystem::defaultComponentId, prefix);
    }
}

void APMSensorsComponentController::_updateAndEmitShowOrientationCalArea(bool show)
{
    _showOrientationCalArea = show;
    emit showOrientationCalAreaChanged();
}

void APMSensorsComponentController::_hideAllCalAreas(void)
{
    _updateAndEmitShowOrientationCalArea(false);
}

void APMSensorsComponentController::cancelCalibration(void)
{
    _cancelButton->setEnabled(false);

    if (_calTypeInProgress == CalTypeOnboardCompass) {
        _vehicle->sendMavCommand(_vehicle->defaultComponentId(), MAV_CMD_DO_CANCEL_MAG_CAL, true /* showError */);
        _stopCalibration(StopCalibrationCancelled);
    } else if (_calTypeInProgress == CalTypeAccel) {
        // Simple UI: the six-position accelerometer calibration can be left at any step. ArduPilot has no sure cancel
        // for it over MAVLink: ask it to stop and end here at once (the screen tells to restart the drone if it still
        // asks for positions; a restart ends it and keeps the old calibration).
        _vehicle->stopCalibration(false /* showError */);
        _calStarted = false;            // nothing saved: no parameters to read again
        _stopCalibration(StopCalibrationCancelled);
    } else {
        _waitingForCancel = true;
        emit waitingForCancelChanged();
        // The firmware doesn't always allow us to cancel calibration. The best we can do is wait
        // for it to timeout.
        _vehicle->stopCalibration(true /* showError */);
    }

}

void APMSensorsComponentController::nextClicked(void)
{
    if (_calTypeInProgress == CalTypeCompassMot) {
        if (_motStopping) {
            return;
        }
        _motStopping = true;
        _motStopTries = 0;
        _appendStatusLog(tr("Stopping: waiting for the drone to end the measurement..."));
        _sendCalibrationAck();
        _motStopTimer.start();
        return;
    }
    _sendCalibrationAck();
}

/// The COMMAND_ACK ArduPilot waits for to go to the next accelerometer position or to end CompassMot
void APMSensorsComponentController::_sendCalibrationAck(void)
{
    WeakLinkInterfacePtr weakLink = _vehicle->vehicleLinkManager()->primaryLink();
    if (!weakLink.expired()) {
        mavlink_message_t       msg;
        SharedLinkInterfacePtr  sharedLink = weakLink.lock();

        mavlink_msg_command_ack_pack_chan(qgcApp()->toolbox()->mavlinkProtocol()->getSystemId(),
                                          qgcApp()->toolbox()->mavlinkProtocol()->getComponentId(),
                                          sharedLink->mavlinkChannel(),
                                          &msg,
                                          0,    // command
                                          1,    // result
                                          0,    // progress
                                          0,    // result_param2
                                          0,    // target_system
                                          0);   // target_component

        _vehicle->sendMessageOnLinkThreadSafe(sharedLink.get(), msg);
    }
}

/// CompassMot is ending: the drone's final PREFLIGHT_CALIBRATION answer ends it (_handleCommandAck). Without that
/// answer, a drone that stopped reporting COMPASSMOT_STATUS and is disarmed has ended too (the answer was lost);
/// otherwise the ACK is sent again, and after the last try the measurement ends as failed with a warning.
void APMSensorsComponentController::_compassMotStopTick(void)
{
    if (!_motStopping || _calTypeInProgress != CalTypeCompassMot) {
        _motStopTimer.stop();
        return;
    }
    // only a measurement that reported at least once can have ended this way
    const bool statusStopped = _motLastStatus.isValid() && _motLastStatus.elapsed() > 2 * _motStopIntervalMsecs;
    if (statusStopped && !_vehicle->armed()) {
        qCDebug(APMSensorsComponentControllerLog) << "CompassMot ended without its final answer: status stopped, disarmed";
        _stopCalibration(StopCalibrationSuccess);
        return;
    }
    if (++_motStopTries >= _motStopMaxTries) {
        qCWarning(APMSensorsComponentControllerLog) << "CompassMot: the drone did not confirm the end";
        _appendStatusLog(tr("The drone did not confirm the end of the measurement. Lower the throttle, disarm or restart the drone."));
        _stopCalibration(StopCalibrationFailed);
        return;
    }
    _sendCalibrationAck();
}

bool APMSensorsComponentController::compassSetupNeeded(void) const
{
    return _sensorsComponent->compassSetupNeeded();
}

bool APMSensorsComponentController::accelSetupNeeded(void) const
{
    return _sensorsComponent->accelSetupNeeded();
}

bool APMSensorsComponentController::usingUDPLink(void)
{
    WeakLinkInterfacePtr weakLink = _vehicle->vehicleLinkManager()->primaryLink();
    if (weakLink.expired()) {
        return false;
    } else {
        SharedLinkInterfacePtr sharedLink = weakLink.lock();
        return sharedLink->linkConfiguration()->type() == LinkConfiguration::TypeUdp;
    }
}

void APMSensorsComponentController::_handleCommandAck(mavlink_message_t& message)
{
    if (_calTypeInProgress == CalTypeLevelHorizon || _calTypeInProgress == CalTypeGyro || _calTypeInProgress == CalTypePressure || _calTypeInProgress == CalTypeAccelFast) {
        mavlink_command_ack_t commandAck;
        mavlink_msg_command_ack_decode(&message, &commandAck);

        if (commandAck.command == MAV_CMD_PREFLIGHT_CALIBRATION) {
            switch (commandAck.result) {
            case MAV_RESULT_IN_PROGRESS:
                _vehicleAnswered();
                _appendStatusLog(tr("In progress"));
                break;
            case MAV_RESULT_ACCEPTED:
                _vehicleAnswered();
                _appendStatusLog(tr("Successfully completed"));
                _stopCalibration(StopCalibrationSuccessShowLog);
                break;
            default:
                _appendStatusLog(tr("Failed"));
                _stopCalibration(StopCalibrationFailed);
                break;
            }
        }
    } else if (_calTypeInProgress == CalTypeAccel || _calTypeInProgress == CalTypeCompassMot) {
        // These run on after the start is accepted (positions / throttle). A refused start used to be ignored, so the
        // calibration waited for ever with Next and Cancel off.
        mavlink_command_ack_t commandAck;
        mavlink_msg_command_ack_decode(&message, &commandAck);

        if (commandAck.command == MAV_CMD_PREFLIGHT_CALIBRATION) {
            if (commandAck.result == MAV_RESULT_ACCEPTED || commandAck.result == MAV_RESULT_IN_PROGRESS) {
                if (!_calStarted) {
                    _vehicleAnswered();
                } else if (_calTypeInProgress == CalTypeCompassMot && _motStopping && commandAck.result == MAV_RESULT_ACCEPTED) {
                    _stopCalibration(StopCalibrationSuccess);     // the drone confirmed the end and saved COMPASS_MOT*
                }
            } else if (!_calStarted) {
                qCDebug(APMSensorsComponentControllerLog) << "Calibration start refused, type" << _calTypeInProgress << "result" << commandAck.result;
                _appendStatusLog(tr("The vehicle refused to start the calibration."));
                _stopCalibration(StopCalibrationFailed);
            } else if (_calTypeInProgress == CalTypeCompassMot
                       && (commandAck.result == MAV_RESULT_FAILED || commandAck.result == MAV_RESULT_DENIED
                           || commandAck.result == MAV_RESULT_UNSUPPORTED)) {
                // CompassMot answers only at its end: a failure there must not be left to Next, which means success.
                // Other results (TEMPORARILY_REJECTED, a late answer to another 241 such as the RC calibration's) do
                // not end it (code review 10 #33); _stopCalibration sends the end ACK in any case.
                qCDebug(APMSensorsComponentControllerLog) << "CompassMot failed, result" << commandAck.result;
                _appendStatusLog(tr("Failed"));
                _stopCalibration(StopCalibrationFailed);
            } else if (_calTypeInProgress == CalTypeCompassMot) {
                qCDebug(APMSensorsComponentControllerLog) << "CompassMot: answer ignored, result" << commandAck.result;
            }
        }
    }
}

void APMSensorsComponentController::_magCalStartAnswered(void)
{
    // The drone sends calibration messages only after it accepted DO_START_MAG_CAL: on a lossy link the ACK can be
    // lost while the calibration runs (and saves). The first message counts as the answer (PR #336 review).
    if (_magCalStartPending) {
        _magCalStartPending = false;
        disconnect(_vehicle, &Vehicle::mavCommandResult, this, &APMSensorsComponentController::_mavCommandResult);
        _vehicleAnswered();
    }
}

void APMSensorsComponentController::_handleMagCalProgress(mavlink_message_t& message)
{
    if (_calTypeInProgress == CalTypeOnboardCompass) {
        _magCalStartAnswered();
        mavlink_mag_cal_progress_t magCalProgress;
        mavlink_msg_mag_cal_progress_decode(&message, &magCalProgress);

        qCDebug(APMSensorsComponentControllerVerboseLog) << "_handleMagCalProgress id:mask:pct"
                                                         << magCalProgress.compass_id << magCalProgress.cal_mask << magCalProgress.completion_pct;

        // How many compasses are we calibrating?
        int compassCalCount = 0;
        for (int i=0; i<3; i++) {
            if (magCalProgress.cal_mask & (1 << i)) {
                compassCalCount++;
            }
        }

        if (magCalProgress.compass_id < 3 && compassCalCount != 0) {
            // Each compass gets a portion of the overall progress
            _rgCompassCalProgress[magCalProgress.compass_id] = magCalProgress.completion_pct / compassCalCount;
        }

        if (_progressBar) {
            _progressBar->setProperty("value", (float)(_rgCompassCalProgress[0] + _rgCompassCalProgress[1] + _rgCompassCalProgress[2]) / 100.0);
        }
    }
}

void APMSensorsComponentController::_handleMagCalReport(mavlink_message_t& message)
{
    if (_calTypeInProgress == CalTypeOnboardCompass) {
        _magCalStartAnswered();
        mavlink_mag_cal_report_t magCalReport;
        mavlink_msg_mag_cal_report_decode(&message, &magCalReport);

        qCDebug(APMSensorsComponentControllerVerboseLog) << "_handleMagCalReport id:mask:status:fitness"
                                                         << magCalReport.compass_id << magCalReport.cal_mask << magCalReport.cal_status << magCalReport.fitness;

        bool additionalCompassCompleted = false;
        if (magCalReport.compass_id < 3 && !_rgCompassCalComplete[magCalReport.compass_id]) {
            if (magCalReport.cal_status == MAG_CAL_SUCCESS) {
                _appendStatusLog(tr("Compass %1 calibration complete").arg(magCalReport.compass_id));
            } else {
                _appendStatusLog(tr("Compass %1 calibration below quality threshold").arg(magCalReport.compass_id));
            }
            _rgCompassCalComplete[magCalReport.compass_id] = true;
            _rgCompassCalSucceeded[magCalReport.compass_id] = magCalReport.cal_status == MAG_CAL_SUCCESS;
            _rgCompassCalFitness[magCalReport.compass_id] = magCalReport.fitness;
            additionalCompassCompleted = true;
        }

        if (_rgCompassCalComplete[0] && _rgCompassCalComplete[1] &&_rgCompassCalComplete[2]) {
            for (int i=0; i<3; i++) {
                qCDebug(APMSensorsComponentControllerLog) << QString("Onboard compass call report #%1: succeed:fitness %2:%3").arg(i).arg(_rgCompassCalSucceeded[i]).arg(_rgCompassCalFitness[i]);
            }
            emit compass1CalFitnessChanged(_rgCompassCalFitness[0]);
            emit compass2CalFitnessChanged(_rgCompassCalFitness[1]);
            emit compass3CalFitnessChanged(_rgCompassCalFitness[2]);
            emit compass1CalSucceededChanged(_rgCompassCalSucceeded[0]);
            emit compass2CalSucceededChanged(_rgCompassCalSucceeded[1]);
            emit compass3CalSucceededChanged(_rgCompassCalSucceeded[2]);
            if (_rgCompassCalSucceeded[0] && _rgCompassCalSucceeded[1] && _rgCompassCalSucceeded[2]) {
                _appendStatusLog(tr("All compasses calibrated successfully"));
                _appendStatusLog(tr("YOU MUST REBOOT YOUR VEHICLE NOW FOR NEW SETTINGS TO TAKE AFFECT"));
                _stopCalibration(StopCalibrationSuccessShowLog);
            } else {
                _appendStatusLog(tr("Compass calibration failed"));
                _appendStatusLog(tr("YOU MUST REBOOT YOUR VEHICLE NOW AND RETRY COMPASS CALIBRATION PRIOR TO FLIGHT"));
                _stopCalibration(StopCalibrationFailed);
            }
        } else if (additionalCompassCompleted) {
            _appendStatusLog(tr("Continue rotating..."));
        }

    }
}

void APMSensorsComponentController::_handleCommandLong(mavlink_message_t& message)
{
    bool                    updateImages = false;
    mavlink_command_long_t  commandLong;

    mavlink_msg_command_long_decode(&message, &commandLong);

    // only for a running accelerometer calibration: after a cancel the drone may keep asking for positions, which
    // must not count as the answer of the next calibration (PR #336 review)
    if (commandLong.command == MAV_CMD_ACCELCAL_VEHICLE_POS && _calTypeInProgress == CalTypeAccel) {
        _vehicleAnswered();
        switch (static_cast<ACCELCAL_VEHICLE_POS>(static_cast<int>(commandLong.param1))) {
        case ACCELCAL_VEHICLE_POS_LEVEL:
            if (!_orientationCalDownSideInProgress) {
                updateImages = true;
                _orientationCalDownSideInProgress = true;
                _nextButton->setEnabled(true);
            }
            break;
        case ACCELCAL_VEHICLE_POS_LEFT:
            if (!_orientationCalLeftSideInProgress) {
                updateImages = true;
                _orientationCalDownSideDone =       true;
                _orientationCalDownSideInProgress = false;
                _orientationCalLeftSideInProgress = true;
                _progressBar->setProperty("value", (qreal)(17 / 100.0));
            }
            break;
        case ACCELCAL_VEHICLE_POS_RIGHT:
            if (!_orientationCalRightSideInProgress) {
                updateImages = true;
                _orientationCalLeftSideDone =       true;
                _orientationCalLeftSideInProgress = false;
                _orientationCalRightSideInProgress = true;
                _progressBar->setProperty("value", (qreal)(34 / 100.0));
            }
            break;
        case ACCELCAL_VEHICLE_POS_NOSEDOWN:
            if (!_orientationCalNoseDownSideInProgress) {
                updateImages = true;
                _orientationCalRightSideDone =       true;
                _orientationCalRightSideInProgress = false;
                _orientationCalNoseDownSideInProgress = true;
                _progressBar->setProperty("value", (qreal)(51 / 100.0));
            }
            break;
        case ACCELCAL_VEHICLE_POS_NOSEUP:
            if (!_orientationCalTailDownSideInProgress) {
                updateImages = true;
                _orientationCalNoseDownSideDone =       true;
                _orientationCalNoseDownSideInProgress = false;
                _orientationCalTailDownSideInProgress = true;
                _progressBar->setProperty("value", (qreal)(68 / 100.0));
            }
            break;
        case ACCELCAL_VEHICLE_POS_BACK:
            if (!_orientationCalUpsideDownSideInProgress) {
                updateImages = true;
                _orientationCalTailDownSideDone =       true;
                _orientationCalTailDownSideInProgress = false;
                _orientationCalUpsideDownSideInProgress = true;
                _progressBar->setProperty("value", (qreal)(85 / 100.0));
            }
            break;
        case ACCELCAL_VEHICLE_POS_SUCCESS:
            _stopCalibration(StopCalibrationSuccess);
            break;
        case ACCELCAL_VEHICLE_POS_FAILED:
            _stopCalibration(StopCalibrationFailed);
            break;
        case ACCELCAL_VEHICLE_POS_ENUM_END:
            // Make compiler happy
            break;
        }

        if (updateImages) {
            emit orientationCalSidesDoneChanged();
            emit orientationCalSidesInProgressChanged();
            emit orientationCalSidesRotateChanged();
        }
    }
}

void APMSensorsComponentController::_mavlinkMessageReceived(LinkInterface* link, mavlink_message_t message)
{
    Q_UNUSED(link);

    // calibration answers come from the autopilot only (code review 10 #9, class 18): a camera's COMMAND_ACK or a
    // forged MAG_CAL_REPORT from another component ended or "passed" a calibration
    if (!_vehicle->isFromAutopilot(message)) {
        return;
    }

    switch (message.msgid) {
    case MAVLINK_MSG_ID_COMMAND_ACK:
        _handleCommandAck(message);
        break;
    case MAVLINK_MSG_ID_MAG_CAL_PROGRESS:
        _handleMagCalProgress(message);
        break;
    case MAVLINK_MSG_ID_MAG_CAL_REPORT:
        _handleMagCalReport(message);
        break;
    case MAVLINK_MSG_ID_COMMAND_LONG:
        _handleCommandLong(message);
        break;
    case MAVLINK_MSG_ID_COMPASSMOT_STATUS:
        if (_calTypeInProgress == CalTypeCompassMot) {
            _vehicleAnswered();
            _motLastStatus.start();
            mavlink_compassmot_status_t st;
            mavlink_msg_compassmot_status_decode(&message, &st);
            _compassMotThrottle     = st.throttle / 10.0;     // 0..1000 → %
            _compassMotCurrent      = st.current;
            _compassMotInterference = st.interference;
            emit compassMotStatusChanged();
        }
        break;
    }
}

void APMSensorsComponentController::_restorePreviousCompassCalFitness(void)
{
    if (_restoreCompassCalFitness) {
        _restoreCompassCalFitness = false;
        getParameterFact(FactSystem::defaultComponentId, _compassCalFitnessParam)->setRawValue(_previousCompassCalFitness);
    }
}

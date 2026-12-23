/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/


#include "Joystick.h"
#include "JoystickHelpers.h"
#include "QGC.h"
#include "AutoPilotPlugin.h"
#include "UAS.h"
#include "QGCApplication.h"
#include "VideoManager.h"
#include "QGCCameraControl.h"
#include "GimbalController.h"
#include "QGCToolbox.h"
#include "SettingsManager.h"
#include "AppSettings.h"
#include "ParameterManager.h"

#include <QDateTime>
#include <QSettings>
#include <QDateTime>
#include <QFile>
#include <QSaveFile>
#include <QSet>
#include <QDir>
#include <QFileInfo>
#include <QSoundEffect>
#include <QTimer>
#include <QUrl>
#include <QXmlStreamWriter>
#include <QXmlStreamReader>
#include <algorithm>
#include <cmath>
#include <limits>

// JoystickLog Category declaration moved to QGCLoggingCategory.cc to allow access in Vehicle
QGC_LOGGING_CATEGORY(JoystickValuesLog, "JoystickValuesLog")

const char* Joystick::_settingsGroup =                  "Joysticks";
const char* Joystick::_calibratedSettingsKey =          "Calibrated4"; // Increment number to force recalibration
const char* Joystick::_buttonActionNameKey =            "ButtonActionName%1";
const char* Joystick::_buttonActionRepeatKey =          "ButtonActionRepeat%1";
const char* Joystick::_throttleModeSettingsKey =        "ThrottleMode";
const char* Joystick::_negativeThrustSettingsKey =      "NegativeThrust";
const char* Joystick::_exponentialSettingsKey =         "Exponential";
const char* Joystick::_accumulatorSettingsKey =         "Accumulator";
const char* Joystick::_deadbandSettingsKey =            "Deadband";
const char* Joystick::_circleCorrectionSettingsKey =    "Circle_Correction";
const char* Joystick::_axisFrequencySettingsKey =       "AxisFrequency";
const char* Joystick::_buttonFrequencySettingsKey =     "ButtonFrequency";
const char* Joystick::_txModeSettingsKey =              nullptr;
const char* Joystick::_fixedWingTXModeSettingsKey =     "TXMode_FixedWing";
const char* Joystick::_multiRotorTXModeSettingsKey =    "TXMode_MultiRotor";
const char* Joystick::_roverTXModeSettingsKey =         "TXMode_Rover";
const char* Joystick::_vtolTXModeSettingsKey =          "TXMode_VTOL";
const char* Joystick::_submarineTXModeSettingsKey =     "TXMode_Submarine";

const char* Joystick::_buttonActionNone =               QT_TR_NOOP("No Action");
const char* Joystick::_buttonActionArm =                QT_TR_NOOP("Arm");
const char* Joystick::_buttonActionDisarm =             QT_TR_NOOP("Disarm");
const char* Joystick::_buttonActionToggleArm =          QT_TR_NOOP("Toggle Arm");
const char* Joystick::_buttonActionVTOLFixedWing =      QT_TR_NOOP("VTOL: Fixed Wing");
const char* Joystick::_buttonActionVTOLMultiRotor =     QT_TR_NOOP("VTOL: Multi-Rotor");
const char* Joystick::_buttonActionContinuousZoomIn =   QT_TR_NOOP("Continuous Zoom In");
const char* Joystick::_buttonActionContinuousZoomOut =  QT_TR_NOOP("Continuous Zoom Out");
const char* Joystick::_buttonActionStepZoomIn =         QT_TR_NOOP("Step Zoom In");
const char* Joystick::_buttonActionStepZoomOut =        QT_TR_NOOP("Step Zoom Out");
const char* Joystick::_buttonActionNextStream =         QT_TR_NOOP("Next Video Stream");
const char* Joystick::_buttonActionPreviousStream =     QT_TR_NOOP("Previous Video Stream");
const char* Joystick::_buttonActionNextCamera =         QT_TR_NOOP("Next Camera");
const char* Joystick::_buttonActionPreviousCamera =     QT_TR_NOOP("Previous Camera");
const char* Joystick::_buttonActionTriggerCamera =      QT_TR_NOOP("Trigger Camera");
const char* Joystick::_buttonActionStartVideoRecord =   QT_TR_NOOP("Start Recording Video");
const char* Joystick::_buttonActionStopVideoRecord =    QT_TR_NOOP("Stop Recording Video");
const char* Joystick::_buttonActionToggleVideoRecord =  QT_TR_NOOP("Toggle Recording Video");
const char* Joystick::_buttonActionThermalMode =        QT_TR_NOOP("Thermal Mode");
const char* Joystick::_buttonActionThermalZoom =        QT_TR_NOOP("Thermal Zoom");
const char* Joystick::_buttonActionGimbalDown =         QT_TR_NOOP("Gimbal Down");
const char* Joystick::_buttonActionGimbalUp =           QT_TR_NOOP("Gimbal Up");
const char* Joystick::_buttonActionGimbalLeft =         QT_TR_NOOP("Gimbal Left");
const char* Joystick::_buttonActionGimbalRight =        QT_TR_NOOP("Gimbal Right");
const char* Joystick::_buttonActionGimbalCenter =       QT_TR_NOOP("Gimbal Center");
const char* Joystick::_buttonActionGimbalCenterDown =   QT_TR_NOOP("Gimbal Center / Down (hold 3 s)");
const char* Joystick::_buttonActionPosHoldGuided =      QT_TR_NOOP("Position Hold / Guided");
const char* Joystick::_buttonActionGimbalYawLock =      QT_TR_NOOP("Gimbal Yaw Lock");
const char* Joystick::_buttonActionGimbalYawFollow =    QT_TR_NOOP("Gimbal Yaw Follow");
const char* Joystick::_buttonActionEmergencyStop =      QT_TR_NOOP("Emergency Stop");
const char* Joystick::_buttonActionGripperGrab =        QT_TR_NOOP("Gripper Close");
const char* Joystick::_buttonActionGripperRelease =     QT_TR_NOOP("Gripper Open");
const char* Joystick::_buttonActionLandingGearDeploy=   QT_TR_NOOP("Landing gear deploy");
const char* Joystick::_buttonActionLandingGearRetract=  QT_TR_NOOP("Landing gear retract");

const char* Joystick::_rgFunctionSettingsKey[Joystick::maxFunction] = {
    "RollAxis",
    "PitchAxis",
    "YawAxis",
    "ThrottleAxis",
    "GimbalPitchAxis",
    "GimbalYawAxis"
};

int Joystick::_transmitterMode = 2;

const float Joystick::_defaultAxisFrequencyHz   = 25.0f;
const float Joystick::_defaultButtonFrequencyHz = 5.0f;
const float Joystick::_minAxisFrequencyHz       = 0.25f;
const float Joystick::_maxAxisFrequencyHz       = 200.0f;
const float Joystick::_minButtonFrequencyHz     = 0.25f;
const float Joystick::_maxButtonFrequencyHz     = 50.0f;

AssignedButtonAction::AssignedButtonAction(QObject* parent, const QString name)
    : QObject(parent)
    , action(name)
{
}

AssignableButtonAction::AssignableButtonAction(QObject* parent, QString action_, bool canRepeat_)
    : QObject(parent)
    , _action(action_)
    , _repeat(canRepeat_)
{
}

Joystick::Joystick(const QString& name, int axisCount, int buttonCount, int hatCount, MultiVehicleManager* multiVehicleManager)
    : _name(name)
    , _axisCount(axisCount)
    , _buttonCount(buttonCount)
    , _hatCount(hatCount)
    , _hatButtonCount(4 * hatCount)
    , _axisVirtualButtonCount(qMax(0, _axisCount - _axisVirtualButtonStartAxis) * 2)
    , _totalButtonCount(_buttonCount + _hatButtonCount + _axisVirtualButtonCount)
    , _multiVehicleManager(multiVehicleManager)
{
    qRegisterMetaType<GRIPPER_ACTIONS>();

    _rgAxisValues   = new int[static_cast<size_t>(_axisCount)];
    _rgLastAxisValues = new int[static_cast<size_t>(_axisCount)];
    _rgAxisNeutralValues = new int[static_cast<size_t>(_axisCount)];
    _rgAxisNeutralInited = new bool[static_cast<size_t>(_axisCount)];
    _rgCalibration  = new Calibration_t[static_cast<size_t>(_axisCount)];
    _rgButtonValues = new uint8_t[static_cast<size_t>(_totalButtonCount)];
    _rgVirtualButtonReleaseMSecs = new qint64[static_cast<size_t>(_axisVirtualButtonCount)];
    for (int i = 0; i < _axisCount; i++) {
        _rgAxisValues[i] = 0;
        _rgLastAxisValues[i] = 0;
        _rgAxisNeutralValues[i] = 0;
        _rgAxisNeutralInited[i] = false;
    }
    for (int i = 0; i < _axisVirtualButtonCount; i++) {
        _rgVirtualButtonReleaseMSecs[i] = 0;
    }
    for (int i = 0; i < _totalButtonCount; i++) {
        _rgButtonValues[i] = BUTTON_UP;
        _buttonActionArray.append(nullptr);
    }
    for (int i = 0; i < Vehicle::cMaxRcChannels; i++) {
        _rcChannelPwm[i] = -1;
    }
    connect(this, &Joystick::_apmRtlButtonPressed, this, &Joystick::_handleApmRtlButton);
    _rtlRepeatSound = new QSoundEffect(this);
    _rtlRepeatSound->setSource(QUrl(QStringLiteral("qrc:/res/audio/beep-repeat")));
    _rtlRepeatSound->setLoopCount(QSoundEffect::Infinite);
    _rtlRepeatSound->setVolume(1.0);
    _rtlStopSound = new QSoundEffect(this);
    _rtlStopSound->setSource(QUrl(QStringLiteral("qrc:/res/audio/beep-stop")));
    _rtlStopSound->setLoopCount(1);
    _rtlStopSound->setVolume(1.0);
    // Clear a rejected RTL enter request so a later failsafe RTL does not start the beep.
    _apmRtlBeepPendingTimer = new QTimer(this);
    _apmRtlBeepPendingTimer->setSingleShot(true);
    connect(_apmRtlBeepPendingTimer, &QTimer::timeout, this, &Joystick::_clearApmRtlBeepPendingEnter);
    _buildActionList(_multiVehicleManager->activeVehicle());
    _updateTXModeSettingsKey(_multiVehicleManager->activeVehicle());
    _loadSettings();
    connect(_multiVehicleManager, &MultiVehicleManager::activeVehicleChanged, this, &Joystick::_activeVehicleChanged);
    connect(qgcApp()->toolbox()->multiVehicleManager()->vehicles(), &QmlObjectListModel::countChanged, this, &Joystick::_vehicleCountChanged);

    _customMavCommands = JoystickMavCommand::load("JoystickMavCommands.json");
}

void Joystick::stop()
{
    _exitThread = true;
    wait();
}

Joystick::~Joystick()
{
    if (!_exitThread) {
        qWarning() << "Joystick thread still running!";
    }
    delete[] _rgAxisValues;
    delete[] _rgLastAxisValues;
    delete[] _rgAxisNeutralValues;
    delete[] _rgAxisNeutralInited;
    delete[] _rgVirtualButtonReleaseMSecs;
    delete[] _rgCalibration;
    delete[] _rgButtonValues;
    _assignableButtonActions.clearAndDeleteContents();
    for (int button = 0; button < _totalButtonCount; button++) {
        if(_buttonActionArray[button]) {
            _buttonActionArray[button]->deleteLater();
        }
    }
}

void Joystick::_setDefaultCalibration(void) {
    QSettings settings;
    settings.beginGroup(_settingsGroup);
    settings.beginGroup(_name);
    _calibrated = settings.value(_calibratedSettingsKey, false).toBool();

    // Only set default calibrations if we do not have a calibration for this gamecontroller
    if(_calibrated) return;

    for(int axis = 0; axis < _axisCount; axis++) {
        Joystick::Calibration_t calibration;
        _rgCalibration[axis] = calibration;
    }

    _rgCalibration[1].reversed = true;
    _rgCalibration[3].reversed = true;

    // Default TX Mode 2 axis assignments for gamecontrollers
    _rgFunctionAxis[rollFunction]       = 2;
    _rgFunctionAxis[pitchFunction]      = 3;
    _rgFunctionAxis[yawFunction]        = 0;
    _rgFunctionAxis[throttleFunction]   = 1;

    _rgFunctionAxis[gimbalPitchFunction]= 4;
    _rgFunctionAxis[gimbalYawFunction]  = 5;

    _exponential        = 0;
    _accumulator        = false;
    _deadband           = false;
    _axisFrequencyHz    = _defaultAxisFrequencyHz;
    _buttonFrequencyHz  = _defaultButtonFrequencyHz;
    _throttleMode       = ThrottleModeDownZero;
    _calibrated         = true;
    _circleCorrection   = true;

    // These are auto-applied defaults (e.g. for recognized game controllers). Persist them
    // to QSettings but do NOT overwrite the user's persistent XML backup with them, otherwise
    // a restored configuration could be clobbered on the next startup.
    _suppressConfigBackup = true;
    _saveSettings();
    _suppressConfigBackup = false;
}

void Joystick::_updateTXModeSettingsKey(Vehicle* activeVehicle)
{
    if(activeVehicle) {
        if(activeVehicle->fixedWing()) {
            _txModeSettingsKey = _fixedWingTXModeSettingsKey;
        } else if(activeVehicle->multiRotor()) {
            _txModeSettingsKey = _multiRotorTXModeSettingsKey;
        } else if(activeVehicle->rover()) {
            _txModeSettingsKey = _roverTXModeSettingsKey;
        } else if(activeVehicle->vtol()) {
            _txModeSettingsKey = _vtolTXModeSettingsKey;
        } else if(activeVehicle->sub()) {
            _txModeSettingsKey = _submarineTXModeSettingsKey;
        } else {
            _txModeSettingsKey = nullptr;
            qWarning() << "No valid joystick TXmode settings key for selected vehicle";
            return;
        }
    } else {
        _txModeSettingsKey = nullptr;
    }
}

void Joystick::_activeVehicleChanged(Vehicle* activeVehicle)
{
    _updateTXModeSettingsKey(activeVehicle);
    if(activeVehicle) {
        QSettings settings;
        settings.beginGroup(_settingsGroup);
        int mode = settings.value(_txModeSettingsKey, activeVehicle->firmwarePlugin()->defaultJoystickTXMode()).toInt();
        setTXMode(mode);
    }
}
void Joystick::_flightModesChanged()
{
    _buildActionList(_activeVehicle);
}

void Joystick::_vehicleCountChanged(int count)
{
    if(count == 0)
    {
        // then the last vehicle has been deleted
        qCDebug(JoystickLog) << "Stopping joystick thread due to last active vehicle deletion";
        this->stopPolling();
    }
}

void Joystick::_loadSettings()
{
    QSettings settings;
    settings.beginGroup(_settingsGroup);

    // If this joystick has no stored settings on this install (e.g. fresh install or
    // after the app was reinstalled) but a backup XML exists in the persistent save
    // folder, restore it into QSettings before loading so the user does not lose
    // calibration and button assignments. The restore writes through the SAME QSettings
    // instance used below so the restored values are guaranteed to be visible.
    settings.beginGroup(_name);
    const bool hasStoredSettings = settings.contains(_calibratedSettingsKey);
    settings.endGroup();
    qCDebug(JoystickLog) << "_loadSettings" << _name << "hasStoredSettings" << hasStoredSettings;
    if (!hasStoredSettings) {
        _restoreSettingsFromFile(settings);
    }

    Vehicle* activeVehicle = _multiVehicleManager->activeVehicle();

    if(_txModeSettingsKey && activeVehicle)
        _transmitterMode = settings.value(_txModeSettingsKey, activeVehicle->firmwarePlugin()->defaultJoystickTXMode()).toInt();

    settings.beginGroup(_name);

    bool badSettings = false;
    bool convertOk;

    qCDebug(JoystickLog) << "_loadSettings " << _name;

    _calibrated         = settings.value(_calibratedSettingsKey,        false).toBool();
    _exponential        = settings.value(_exponentialSettingsKey,       0).toFloat();
    _accumulator        = settings.value(_accumulatorSettingsKey,       false).toBool();
    _deadband           = settings.value(_deadbandSettingsKey,          false).toBool();
    _axisFrequencyHz    = settings.value(_axisFrequencySettingsKey,     _defaultAxisFrequencyHz).toFloat();
    _buttonFrequencyHz  = settings.value(_buttonFrequencySettingsKey,   _defaultButtonFrequencyHz).toFloat();
    _circleCorrection   = settings.value(_circleCorrectionSettingsKey,  false).toBool();
    _negativeThrust     = settings.value(_negativeThrustSettingsKey,    false).toBool();


    _throttleMode   = static_cast<ThrottleMode_t>(settings.value(_throttleModeSettingsKey, ThrottleModeDownZero).toInt(&convertOk));
    badSettings |= !convertOk;

    qCDebug(JoystickLog) << "_loadSettings calibrated:txmode:throttlemode:exponential:deadband:badsettings" << _calibrated << _transmitterMode << _throttleMode << _exponential << _deadband << badSettings;

    QString minTpl      ("Axis%1Min");
    QString maxTpl      ("Axis%1Max");
    QString trimTpl     ("Axis%1Trim");
    QString revTpl      ("Axis%1Rev");
    QString deadbndTpl  ("Axis%1Deadbnd");

    for (int axis = 0; axis < _axisCount; axis++) {
        Calibration_t* calibration = &_rgCalibration[axis];

        calibration->center = settings.value(trimTpl.arg(axis), 0).toInt(&convertOk);
        badSettings |= !convertOk;

        calibration->min = settings.value(minTpl.arg(axis), -32768).toInt(&convertOk);
        badSettings |= !convertOk;

        calibration->max = settings.value(maxTpl.arg(axis), 32767).toInt(&convertOk);
        badSettings |= !convertOk;

        calibration->deadband = settings.value(deadbndTpl.arg(axis), 0).toInt(&convertOk);
        badSettings |= !convertOk;

        calibration->reversed = settings.value(revTpl.arg(axis), false).toBool();

        qCDebug(JoystickLog) << "_loadSettings axis:min:max:trim:reversed:deadband:badsettings" << axis << calibration->min << calibration->max << calibration->center << calibration->reversed << calibration->deadband << badSettings;
    }

    int workingAxis = 0;
    for (int function = 0; function < maxFunction; function++) {
        int functionAxis;
        functionAxis = settings.value(_rgFunctionSettingsKey[function], -1).toInt(&convertOk);
        badSettings |= !convertOk || (functionAxis >= _axisCount);
        if(functionAxis >= 0) {
            workingAxis++;
        }
        if(functionAxis < _axisCount) {
            _rgFunctionAxis[function] = functionAxis;
        }
        qCDebug(JoystickLog) << "_loadSettings function:axis:badsettings" << function << functionAxis << badSettings;
    }
    badSettings |= workingAxis < 4;

    // FunctionAxis mappings are always stored in TX mode 2
    // Remap to stored TX mode in settings
    _remapAxes(2, _transmitterMode, _rgFunctionAxis);

    for (int button = 0; button < _totalButtonCount; button++) {
        QString a = settings.value(QString(_buttonActionNameKey).arg(button), QString()).toString();
        if(!a.isEmpty() && a != _buttonActionNone) {
            if(_buttonActionArray[button]) {
                _buttonActionArray[button]->deleteLater();
            }
            AssignedButtonAction* ap = new AssignedButtonAction(this, a);
            ap->repeat = settings.value(QString(_buttonActionRepeatKey).arg(button), false).toBool();
            if (a == _buttonActionStartVideoRecord ||
                    a == _buttonActionStopVideoRecord ||
                    a == _buttonActionToggleVideoRecord) {
                ap->repeat = false;
            }
            _buttonActionArray[button] = ap;
            _buttonActionArray[button]->buttonTime.start();
            qCDebug(JoystickLog) << "_loadSettings button:action" << button << _buttonActionArray[button]->action << _buttonActionArray[button]->repeat;
        }
    }

    if (badSettings) {
        _calibrated = false;
        settings.setValue(_calibratedSettingsKey, false);
    }

}

void Joystick::_saveButtonSettings()
{
    QSettings settings;
    settings.beginGroup(_settingsGroup);
    settings.beginGroup(_name);
    for (int button = 0; button < _totalButtonCount; button++) {
        if(_buttonActionArray[button]) {
            settings.setValue(QString(_buttonActionNameKey).arg(button),        _buttonActionArray[button]->action);
            settings.setValue(QString(_buttonActionRepeatKey).arg(button),      _buttonActionArray[button]->repeat);
            qCDebug(JoystickLog) << "_saveButtonSettings button:action" << button <<  _buttonActionArray[button]->action << _buttonActionArray[button]->repeat;
        }
    }
}

bool Joystick::EasyGripperLayout::complete() const
{
    const QList<int> buttons = { buttonVideo, buttonPicture, buttonThermal, buttonHome, buttonMode,
                                 buttonZoomOut, buttonZoomIn, buttonGimbal };
    QSet<int> seen;
    for (int b : buttons) {
        if (b < 0 || seen.contains(b)) {
            return false;
        }
        seen.insert(b);
    }
    return axisPitchDial >= 0 && axisYawDial >= 0 && axisPitchDial != axisYawDial;
}

void Joystick::_applyEasyGripperDefaults(const EasyGripperLayout& layout)
{
    if (!layout.complete()) {
        return;
    }
    // Emergency-stop combo keys (also when the user changed the button actions), only on a positively identified
    // EasyGripper (code review round 3 #5): on another pad with the same key codes, Thermal + Zoom In held 5 s
    // would force-disarm the vehicle in flight. The combo stays independent of joystickEnabled / calibration:
    // the stop must not depend on the input mode.
    if (layout.identified) {
        _eStopComboButton[0] = layout.buttonThermal;
        _eStopComboButton[1] = layout.buttonZoomIn;
        qCInfo(JoystickLog) << "EasyGripper emergency stop combo: buttons" << _eStopComboButton[0] << _eStopComboButton[1];
    } else {
        qCInfo(JoystickLog) << "EasyGripper key layout on a device not identified as EasyGripper: no emergency stop combo";
    }

    QSettings settings;
    settings.beginGroup(_settingsGroup);
    settings.beginGroup(_name);

    // Buttons: only when nothing was ever assigned on this install (a stored "No Action" counts as assigned).
    const QString buttonNamePrefix = QString(_buttonActionNameKey).remove(QStringLiteral("%1"));
    bool buttonsStored = false;
    for (const QString& key : settings.childKeys()) {
        if (key.startsWith(buttonNamePrefix)) {
            buttonsStored = true;
            break;
        }
    }
    if (!buttonsStored) {
        const QList<QPair<int, QString>> defaults = {
            { layout.buttonVideo,   QString(_buttonActionToggleVideoRecord) },
            { layout.buttonPicture, QString(_buttonActionTriggerCamera) },
            { layout.buttonThermal, QString(_buttonActionThermalMode) },
            { layout.buttonHome,    QStringLiteral("RTL") },          // ArduCopter RTL: runs after a 2 s hold
            { layout.buttonMode,    QString(_buttonActionPosHoldGuided) },
            { layout.buttonZoomOut, QString(_buttonActionContinuousZoomOut) },
            { layout.buttonZoomIn,  QString(_buttonActionContinuousZoomIn) },
            { layout.buttonGimbal,  QString(_buttonActionGimbalCenterDown) },
        };
        for (const auto& d : defaults) {
            if (!_validButton(d.first)) {
                continue;
            }
            if (_buttonActionArray[d.first]) {
                _buttonActionArray[d.first]->deleteLater();
            }
            AssignedButtonAction* ap = new AssignedButtonAction(this, d.second);
            ap->repeat = false;
            ap->buttonTime.start();
            _buttonActionArray[d.first] = ap;
        }
        _saveButtonSettings();   // QSettings only: the user's XML backup is not overwritten by defaults
        qCInfo(JoystickLog) << "EasyGripper default buttons applied" << _name;
        emit buttonActionsChanged();
    }

    // Picture / Record (adb tuning T1, 2026-12-07): older builds stored the record action on the Picture key and the
    // photo action on the Record key. Swapped back once per install, and only if both still hold those old defaults.
    // Only on a positively identified EasyGripper (PR #338 review): a generic pad with the same key codes keeps its setup.
    static const QString photoRecordFixedKey = QStringLiteral("EasyGripperPhotoRecordFixed");
    if (layout.identified && !settings.value(photoRecordFixedKey, false).toBool()) {
        AssignedButtonAction* pictureKey = _validButton(layout.buttonPicture) ? _buttonActionArray[layout.buttonPicture] : nullptr;
        AssignedButtonAction* recordKey  = _validButton(layout.buttonVideo)   ? _buttonActionArray[layout.buttonVideo]   : nullptr;
        if (buttonsStored && pictureKey && recordKey
                && JoystickHelpers::photoRecordSwapped(pictureKey->action, recordKey->action,
                                                       QString(_buttonActionToggleVideoRecord), QString(_buttonActionTriggerCamera))) {
            std::swap(_buttonActionArray[layout.buttonPicture], _buttonActionArray[layout.buttonVideo]);
            _saveButtonSettings();
            qCInfo(JoystickLog) << "EasyGripper Picture / Record actions swapped back" << _name
                                << layout.buttonPicture << layout.buttonVideo;
            emit buttonActionsChanged();
        }
        settings.setValue(photoRecordFixedKey, true);
    }

    // Jog dials -> gimbal buttons (adb tuning T8, 2026-12-07): each dial also drives two axis virtual buttons
    // (negative / positive direction). Gimbal Up / Down / Right / Left on them is the path that moves the R3
    // (QGCCameraManager -> CodevCameraControl, moves while held, stops on release); the dial axes reach only
    // GimbalController / PayloadManager, which do not drive the R3. Filled once per install, and only on virtual
    // buttons with nothing stored, so a stored user choice (also an explicit "No Action") is kept.
    // PR #338 review: only on a positively identified EasyGripper (on a generic pad Z / RZ is often the right flight
    // stick), and again whenever no button action is stored (a reinstall restores the flag from the XML backup but
    // not the button actions).
    static const QString dialButtonsKey = QStringLiteral("EasyGripperDialButtonsApplied");
    if (layout.identified && (!buttonsStored || !settings.value(dialButtonsKey, false).toBool())) {
        auto virtualButton = [this](int axis, bool positive) {
            return JoystickHelpers::axisVirtualButton(_buttonCount, _hatButtonCount, _axisVirtualButtonStartAxis, axis, positive);
        };
        // Directions as tested on the device with the R3 (T8)
        const QList<QPair<int, QString>> dialDefaults = {
            { virtualButton(layout.axisPitchDial, false), QString(_buttonActionGimbalUp) },
            { virtualButton(layout.axisPitchDial, true),  QString(_buttonActionGimbalDown) },
            { virtualButton(layout.axisYawDial,   false), QString(_buttonActionGimbalRight) },
            { virtualButton(layout.axisYawDial,   true),  QString(_buttonActionGimbalLeft) },
        };
        bool changed = false;
        for (const auto& d : dialDefaults) {
            if (!_validButton(d.first)) {
                continue;
            }
            // "No Action" set by the user loads as an empty slot: decide from what is stored, not from the array
            if (settings.contains(QString(_buttonActionNameKey).arg(d.first))) {
                continue;
            }
            AssignedButtonAction* current = _buttonActionArray[d.first];
            if (current) {
                current->deleteLater();
            }
            AssignedButtonAction* ap = new AssignedButtonAction(this, d.second);
            ap->repeat = false;
            ap->buttonTime.start();
            _buttonActionArray[d.first] = ap;
            changed = true;
        }
        if (changed) {
            _saveButtonSettings();
            qCInfo(JoystickLog) << "EasyGripper dial gimbal buttons applied" << _name
                                << dialDefaults[0].first << dialDefaults[1].first << dialDefaults[2].first << dialDefaults[3].first;
            emit buttonActionsChanged();
        }
        settings.setValue(dialButtonsKey, true);
    }

    // Jog dials = gimbal pitch / yaw. Stick axes are left to the calibration (it maps them by moving the sticks).
    _easyGripperDialAxis[0] = layout.axisPitchDial;
    _easyGripperDialAxis[1] = layout.axisYawDial;
    if (_repairDialCalibration()) {
        // A calibration stored by an older build (dials at min = max = 0): write only the dial values here (QSettings;
        // _saveSettings would also write the button keys and the XML backup).
        for (int axis : { layout.axisPitchDial, layout.axisYawDial }) {
            if (_validAxis(axis)) {
                settings.setValue(QStringLiteral("Axis%1Min").arg(axis),  _rgCalibration[axis].min);
                settings.setValue(QStringLiteral("Axis%1Max").arg(axis),  _rgCalibration[axis].max);
                settings.setValue(QStringLiteral("Axis%1Trim").arg(axis), _rgCalibration[axis].center);
            }
        }
    }
    if (layout.identified) {
        // PR #338 review (user 2026-12-07 "buttons only"): on an EasyGripper the dials reach the gimbal only through the
        // virtual buttons above. A dial axis still mapped to a gimbal function (the axis default of older builds) would
        // drive a MAVLink / Gremsy gimbal a second time on every turn: remove that mapping.
        for (int function : { gimbalPitchFunction, gimbalYawFunction }) {
            const int axis = _rgFunctionAxis[function];
            if (axis >= 0 && (axis == layout.axisPitchDial || axis == layout.axisYawDial)) {
                _rgFunctionAxis[function] = -1;
                settings.setValue(_rgFunctionSettingsKey[function], -1);
                qCInfo(JoystickLog) << "EasyGripper dial axis gimbal mapping removed" << _name << function << axis;
            }
        }
    } else if (!_calibrated) {
        // A pad with the EasyGripper key codes that is not identified as one: the dial axes stay the gimbal axes
        _rgFunctionAxis[gimbalPitchFunction] = layout.axisPitchDial;
        _rgFunctionAxis[gimbalYawFunction]   = layout.axisYawDial;
        settings.setValue(_rgFunctionSettingsKey[gimbalPitchFunction], layout.axisPitchDial);
        settings.setValue(_rgFunctionSettingsKey[gimbalYawFunction],   layout.axisYawDial);
        qCInfo(JoystickLog) << "EasyGripper default gimbal dials applied" << _name << layout.axisPitchDial << layout.axisYawDial;
    }
}

void Joystick::_saveSettings()
{
    QSettings settings;
    settings.beginGroup(_settingsGroup);

    // Transmitter mode is static
    // Save the mode we are using
    if(_txModeSettingsKey)
        settings.setValue(_txModeSettingsKey,       _transmitterMode);

    settings.beginGroup(_name);
    settings.setValue(_calibratedSettingsKey,       _calibrated);
    settings.setValue(_exponentialSettingsKey,      _exponential);
    settings.setValue(_accumulatorSettingsKey,      _accumulator);
    settings.setValue(_deadbandSettingsKey,         _deadband);
    settings.setValue(_axisFrequencySettingsKey,    _axisFrequencyHz);
    settings.setValue(_buttonFrequencySettingsKey,  _buttonFrequencyHz);
    settings.setValue(_throttleModeSettingsKey,     _throttleMode);
    settings.setValue(_negativeThrustSettingsKey,   _negativeThrust);
    settings.setValue(_circleCorrectionSettingsKey, _circleCorrection);

    qCDebug(JoystickLog) << "_saveSettings calibrated:throttlemode:deadband:txmode" << _calibrated << _throttleMode << _deadband << _circleCorrection << _transmitterMode;

    QString minTpl      ("Axis%1Min");
    QString maxTpl      ("Axis%1Max");
    QString trimTpl     ("Axis%1Trim");
    QString revTpl      ("Axis%1Rev");
    QString deadbndTpl  ("Axis%1Deadbnd");

    for (int axis = 0; axis < _axisCount; axis++) {
        Calibration_t* calibration = &_rgCalibration[axis];
        settings.setValue(trimTpl.arg(axis), calibration->center);
        settings.setValue(minTpl.arg(axis), calibration->min);
        settings.setValue(maxTpl.arg(axis), calibration->max);
        settings.setValue(revTpl.arg(axis), calibration->reversed);
        settings.setValue(deadbndTpl.arg(axis), calibration->deadband);
        qCDebug(JoystickLog) << "_saveSettings name:axis:min:max:trim:reversed:deadband"
                             << _name
                             << axis
                             << calibration->min
                             << calibration->max
                             << calibration->center
                             << calibration->reversed
                             << calibration->deadband;
    }

    // Always save function Axis mappings in TX Mode 2
    // Write mode 2 mappings without changing mapping currently in use
    int temp[maxFunction];
    _remapAxes(_transmitterMode, 2, temp);
    for (int function = 0; function < maxFunction; function++) {
        settings.setValue(_rgFunctionSettingsKey[function], temp[function]);
        qCDebug(JoystickLog) << "_saveSettings name:function:axis" << _name << function << _rgFunctionSettingsKey[function];
    }
    _saveButtonSettings();

    // Mirror the full configuration to a persistent XML backup that survives app reinstall.
    settings.sync();
    _backupSettingsToFile();
}

QString Joystick::_configBackupFilePath() const
{
    SettingsManager* settingsManager = qgcApp()->toolbox()->settingsManager();
    if (!settingsManager || !settingsManager->appSettings()) {
        return QString();
    }
    // Use the same persistent folder the camera definition cache lives in. The user has
    // verified this folder survives app reinstall (it is not removed with the app data).
    const QString dir = settingsManager->appSettings()->parameterSavePath();
    if (dir.isEmpty()) {
        return QString();
    }

    QString safeName = _name;
    for (QChar& ch : safeName) {
        if (!ch.isLetterOrNumber() && ch != '_' && ch != '-' && ch != '.') {
            ch = QLatin1Char('_');
        }
    }
    return QDir(dir).filePath(QStringLiteral("Joystick_%1.xml").arg(safeName));
}

void Joystick::_backupSettingsToFile()
{
    if (_suppressConfigBackup) {
        return;     // Auto-applied defaults must not overwrite a real user backup.
    }

    const QString filePath = _configBackupFilePath();
    if (filePath.isEmpty()) {
        return;
    }

    QSettings settings;
    settings.beginGroup(_settingsGroup);
    const int txMode = _txModeSettingsKey ? settings.value(_txModeSettingsKey, _transmitterMode).toInt()
                                          : _transmitterMode;
    settings.beginGroup(_name);
    const QStringList keys = settings.allKeys();
    if (keys.isEmpty()) {
        return;     // Nothing configured yet; don't create an empty backup.
    }

    QDir().mkpath(QFileInfo(filePath).absolutePath());
    // Atomic write (Tuleap #26536): a full disk keeps the previous backup instead of leaving an empty file.
    QSaveFile file(filePath);
    if (!file.open(QIODevice::WriteOnly)) {
        qCWarning(JoystickLog) << "Joystick config backup: cannot write" << filePath << file.errorString();
        return;
    }

    QXmlStreamWriter xml(&file);
    xml.setAutoFormatting(true);
    xml.writeStartDocument();
    xml.writeStartElement(QStringLiteral("JoystickConfig"));
    xml.writeAttribute(QStringLiteral("name"),        _name);
    xml.writeAttribute(QStringLiteral("axisCount"),   QString::number(_axisCount));
    xml.writeAttribute(QStringLiteral("buttonCount"), QString::number(_buttonCount));
    xml.writeAttribute(QStringLiteral("txMode"),      QString::number(txMode));
    // Back up calibration only. Button assignments (ButtonActionName%1 / ButtonActionRepeat%1)
    // are intentionally NOT persisted, so a restore never carries over button mappings.
    const QString buttonNamePrefix   = QString(_buttonActionNameKey).remove(QStringLiteral("%1"));
    const QString buttonRepeatPrefix = QString(_buttonActionRepeatKey).remove(QStringLiteral("%1"));
    for (const QString& key : keys) {
        if (key.startsWith(buttonNamePrefix) || key.startsWith(buttonRepeatPrefix)) {
            continue;
        }
        xml.writeStartElement(QStringLiteral("s"));
        xml.writeAttribute(QStringLiteral("k"), key);
        xml.writeAttribute(QStringLiteral("v"), settings.value(key).toString());
        xml.writeEndElement();
    }
    xml.writeEndElement();
    xml.writeEndDocument();
    if (xml.hasError() || !file.commit()) {
        qCWarning(JoystickLog) << "Joystick config backup: not written" << filePath << file.errorString();
        return;
    }

    qCDebug(JoystickLog) << "Joystick config backed up to" << filePath;
}

// Restores a previously backed-up configuration into `settings`, which must be positioned
// at the top-level joystick settings group (_settingsGroup). Using the caller's QSettings
// instance guarantees the restored values are immediately visible to the subsequent load.
bool Joystick::_restoreSettingsFromFile(QSettings& settings)
{
    const QString filePath = _configBackupFilePath();
    if (filePath.isEmpty()) {
        qCWarning(JoystickLog) << "Joystick config restore: persistent save path not available";
        return false;
    }
    if (!QFile::exists(filePath)) {
        qCDebug(JoystickLog) << "Joystick config restore: no backup file at" << filePath;
        return false;
    }

    QFile file(filePath);
    if (!file.open(QIODevice::ReadOnly)) {
        qCWarning(JoystickLog) << "Joystick config restore: cannot read" << filePath << file.errorString();
        return false;
    }

    QMap<QString, QString> values;
    int  txMode      = -1;
    bool nameMatched = false;

    QXmlStreamReader xml(&file);
    while (!xml.atEnd() && !xml.hasError()) {
        if (xml.readNext() != QXmlStreamReader::StartElement) {
            continue;
        }
        if (xml.name() == QLatin1String("JoystickConfig")) {
            nameMatched = (xml.attributes().value(QStringLiteral("name")).toString() == _name);
            txMode      = xml.attributes().value(QStringLiteral("txMode")).toInt();
        } else if (xml.name() == QLatin1String("s")) {
            const QString k = xml.attributes().value(QStringLiteral("k")).toString();
            // Ignore button assignments that may exist in older backup files — calibration only.
            const bool isButtonAssignment =
                k.startsWith(QString(_buttonActionNameKey).remove(QStringLiteral("%1"))) ||
                k.startsWith(QString(_buttonActionRepeatKey).remove(QStringLiteral("%1")));
            if (!k.isEmpty() && !isButtonAssignment) {
                values.insert(k, xml.attributes().value(QStringLiteral("v")).toString());
            }
        }
    }
    file.close();

    if (!nameMatched || values.isEmpty()) {
        qCWarning(JoystickLog) << "Joystick config restore: backup not applicable" << filePath
                               << "nameMatched" << nameMatched << "keyCount" << values.count();
        return false;       // Backup is for a different joystick or is empty/corrupt.
    }

    // settings is positioned at _settingsGroup.
    if (_txModeSettingsKey && txMode > 0) {
        settings.setValue(_txModeSettingsKey, txMode);
    }
    settings.beginGroup(_name);
    for (auto it = values.constBegin(); it != values.constEnd(); ++it) {
        settings.setValue(it.key(), it.value());
    }
    settings.endGroup();
    settings.sync();

    qCDebug(JoystickLog) << "Joystick config restored from" << filePath << "keyCount" << values.count();
    return true;
}

// Relative mappings of axis functions between different TX modes
int Joystick::_mapFunctionMode(int mode, int function) {
    static const int mapping[][6] = {
                                     { yawFunction, pitchFunction, rollFunction, throttleFunction, gimbalPitchFunction, gimbalYawFunction },
                                     { yawFunction, throttleFunction, rollFunction, pitchFunction, gimbalPitchFunction, gimbalYawFunction },
                                     { rollFunction, pitchFunction, yawFunction, throttleFunction, gimbalPitchFunction, gimbalYawFunction },
                                     { rollFunction, throttleFunction, yawFunction, pitchFunction, gimbalPitchFunction, gimbalYawFunction }};
    return mapping[mode-1][function];
}

// Remap current axis functions from current TX mode to new TX mode
void Joystick::_remapAxes(int currentMode, int newMode, int (&newMapping)[maxFunction]) {
    int temp[maxFunction];
    for(int function = 0; function < maxFunction; function++) {
        temp[_mapFunctionMode(newMode, function)] = _rgFunctionAxis[_mapFunctionMode(currentMode, function)];
    }
    for(int function = 0; function < maxFunction; function++) {
        newMapping[function] = temp[function];
    }
}

void Joystick::setTXMode(int mode) {
    if(mode > 0 && mode <= 4) {
        _remapAxes(_transmitterMode, mode, _rgFunctionAxis);
        _transmitterMode = mode;
        _saveSettings();
    } else {
        qCWarning(JoystickLog) << "Invalid mode:" << mode;
    }
}

/// Adjust the raw axis value to the -1:1 range given calibration information
float Joystick::_adjustRange(int value, Calibration_t calibration, bool withDeadbands)
{
    return JoystickHelpers::adjustRange(value, calibration.min, calibration.max, calibration.center,
                                        calibration.deadband, calibration.reversed, withDeadbands);
}


void Joystick::run()
{
    //-- Joystick thread
    _open();
    //-- Reset timers
    _axisTime.start();
    for (int buttonIndex = 0; buttonIndex < _totalButtonCount; buttonIndex++) {
        if(_buttonActionArray[buttonIndex]) {
            _buttonActionArray[buttonIndex]->buttonTime.start();
        }
    }
    while (!_exitThread) {
        _update();
        {
            QMutexLocker vehicleLock(&_vehicleMutex);   // _activeVehicle stays valid for the whole pass (code review 7 #11)
            _handleButtons();
            if (axisCount() != 0) {
                _handleAxis();
            }
        }
        QGC::SLEEP::msleep(qMin(static_cast<int>(1000.0f / _maxAxisFrequencyHz), static_cast<int>(1000.0f / _maxButtonFrequencyHz)) / 2);
    }
    _close();
}

void Joystick::_handleButtons()
{
    int lastBbuttonValues[256];
    std::fill_n(lastBbuttonValues, 256, static_cast<int>(BUTTON_UP));
    //-- Update button states
    for (int buttonIndex = 0; buttonIndex < _buttonCount; buttonIndex++) {
        bool newButtonValue = _getButton(buttonIndex);
        if(buttonIndex < 256)
            lastBbuttonValues[buttonIndex] = _rgButtonValues[buttonIndex];
        if (newButtonValue && _rgButtonValues[buttonIndex] == BUTTON_UP) {
            _rgButtonValues[buttonIndex] = BUTTON_DOWN;
            emit rawButtonPressedChanged(buttonIndex, newButtonValue);
        } else if (!newButtonValue && _rgButtonValues[buttonIndex] != BUTTON_UP) {
            _rgButtonValues[buttonIndex] = BUTTON_UP;
            emit rawButtonPressedChanged(buttonIndex, newButtonValue);
        }
    }
    //-- Update hat - append hat buttons to the end of the normal button list
    int numHatButtons = 4;
    for (int hatIndex = 0; hatIndex < _hatCount; hatIndex++) {
        for (int hatButtonIndex = 0; hatButtonIndex<numHatButtons; hatButtonIndex++) {
            // Create new index value that includes the normal button list
            int rgButtonValueIndex = hatIndex*numHatButtons + hatButtonIndex + _buttonCount;
            // Get hat value from joystick
            bool newButtonValue = _getHat(hatIndex, hatButtonIndex);
            if(rgButtonValueIndex < 256)
                lastBbuttonValues[rgButtonValueIndex] = _rgButtonValues[rgButtonValueIndex];
            if (newButtonValue && _rgButtonValues[rgButtonValueIndex] == BUTTON_UP) {
                _rgButtonValues[rgButtonValueIndex] = BUTTON_DOWN;
                emit rawButtonPressedChanged(rgButtonValueIndex, newButtonValue);
            } else if (!newButtonValue && _rgButtonValues[rgButtonValueIndex] != BUTTON_UP) {
                _rgButtonValues[rgButtonValueIndex] = BUTTON_UP;
                emit rawButtonPressedChanged(rgButtonValueIndex, newButtonValue);
            }
        }
    }
    //-- Update virtual axis-buttons (for dial/extra axes): each axis contributes 2 virtual buttons.
    //   virtualIndex+0: axis negative direction
    //   virtualIndex+1: axis positive direction
    const int axisVirtualStartIndex = _buttonCount + _hatButtonCount;
    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    for (int axisIndex = _axisVirtualButtonStartAxis; axisIndex < _axisCount; axisIndex++) {
        const int rgAxisButtonBaseIndex = axisVirtualStartIndex + (axisIndex - _axisVirtualButtonStartAxis) * 2;
        if (rgAxisButtonBaseIndex + 1 >= _totalButtonCount) {
            break;
        }
        const int virtualAxisOffset = (axisIndex - _axisVirtualButtonStartAxis) * 2;
        if (virtualAxisOffset + 1 >= _axisVirtualButtonCount) {
            break;
        }

        // Use calibrated/normalized value with deadband for stable triggering.
        const float axisValue = _adjustRange(_rgAxisValues[axisIndex], _rgCalibration[axisIndex], _deadband);
        const int axisRawValue = _rgAxisValues[axisIndex];
        const int axisDeltaRaw = axisRawValue - _rgLastAxisValues[axisIndex];
        _rgLastAxisValues[axisIndex] = axisRawValue;
        if (!_rgAxisNeutralInited[axisIndex]) {
            // First sample is usually at rest; use it as initial neutral guess.
            _rgAxisNeutralValues[axisIndex] = axisRawValue;
            _rgAxisNeutralInited[axisIndex] = true;
        }

        const int axisMinRaw = _rgCalibration[axisIndex].min;
        const int axisMaxRaw = _rgCalibration[axisIndex].max;
        const int axisCenterRaw = _rgCalibration[axisIndex].center;
        int axisRangeRaw = axisMaxRaw - axisMinRaw;
        if (axisRangeRaw <= 0) {
            axisRangeRaw = 65535;
        }
        const float axisDeltaNorm = static_cast<float>(axisDeltaRaw) / static_cast<float>(axisRangeRaw);
        const bool axisNearCenter = std::fabs(axisValue) < _axisVirtualButtonOnThreshold;
        const float centerRatio = static_cast<float>(axisCenterRaw - axisMinRaw) / static_cast<float>(axisRangeRaw);
        const bool dialLikeByCalibration = (centerRatio <= 0.2f || centerRatio >= 0.8f);
        // Unsigned-like axis fallback: runtime neutral far from zero while calibration center is near zero.
        const bool inferredUnsignedDial = (std::abs(axisCenterRaw) < static_cast<int>(axisRangeRaw * 0.05f))
                                          && (_rgAxisNeutralValues[axisIndex] > static_cast<int>(axisRangeRaw * 0.02f));
        const bool dialLikeAxis = dialLikeByCalibration || inferredUnsignedDial;
        const float motionThreshold = dialLikeAxis ? (_axisVirtualMotionOnThreshold * 1.2f) : _axisVirtualMotionOnThreshold;
        // For dial buttons with firmware-fixed center, keep neutral fixed during runtime.
        // Unsigned-like axes still use first-sample neutral initialized above.
        const int neutralRaw = dialLikeAxis ? (inferredUnsignedDial ? _rgAxisNeutralValues[axisIndex] : axisCenterRaw) : axisCenterRaw;
        int centeredRaw = axisRawValue - neutralRaw;
        int sideRangeRaw = qMax(axisMaxRaw - neutralRaw, neutralRaw - axisMinRaw);
        if (sideRangeRaw <= 0) {
            sideRangeRaw = axisRangeRaw / 2;
        }
        if (sideRangeRaw <= 0) {
            sideRangeRaw = 32767;
        }
        float centeredNorm = std::max(-1.0f, std::min(1.0f,
                                                      static_cast<float>(axisRawValue - neutralRaw) / static_cast<float>(sideRangeRaw)));
        if (dialLikeAxis) {
            // Suppress jitter around center to avoid false direction toggles.
            const bool nearCenter = std::fabs(centeredNorm) <= (_axisVirtualDialOffThreshold * 0.8f);
            const bool lowMotion = std::fabs(axisDeltaNorm) <= (motionThreshold * 0.6f);
            if (nearCenter && lowMotion) {
                centeredNorm = 0.0f;
            }
        }

        // Negative direction button
        bool negButtonDown = false;
        const int rgAxisButtonPosIndex = rgAxisButtonBaseIndex + 1;
        bool posButtonDown = false;
        if (dialLikeAxis) {
            // Dial-like axis: position-based hysteresis state machine.
            // 1) immediate response when crossing ON threshold
            // 2) stays active while held
            // 3) releases when returning to center zone
            const float dialOn  = _axisVirtualDialOnThreshold * 0.85f;
            const float dialOff = _axisVirtualDialOffThreshold;
            // Raw-count guard to reject center jitter seen on some dials.
            const int rawOnThreshold  = qMax(8, static_cast<int>(axisRangeRaw * 0.004f));
            const int rawOffThreshold = qMax(8,  rawOnThreshold / 2);
            const bool negWasDown = _rgButtonValues[rgAxisButtonBaseIndex] != BUTTON_UP;
            const bool posWasDown = _rgButtonValues[rgAxisButtonPosIndex] != BUTTON_UP;
            // Treat a center RANGE as neutral (not a single value).
            // Use hysteresis so neutral does not chatter around the boundary.
            const int neutralBandRaw = qMax(rawOffThreshold, static_cast<int>(axisRangeRaw * 0.020f));
            const int neutralBandReleaseRaw = qMax(neutralBandRaw + 4, static_cast<int>(axisRangeRaw * 0.035f));
            const int activeNeutralBandRaw = (negWasDown || posWasDown) ? neutralBandReleaseRaw : neutralBandRaw;
            const bool inNeutral = (std::abs(centeredRaw) <= activeNeutralBandRaw) || (std::fabs(centeredNorm) <= dialOff);
            const int rawHoldThreshold = qMax(rawOffThreshold, neutralBandRaw);
            const bool negOnCond = (centeredRaw <= -rawOnThreshold) && (centeredNorm <= -dialOn);
            const bool posOnCond = (centeredRaw >=  rawOnThreshold) && (centeredNorm >=  dialOn);
            const bool negHoldCond = (centeredRaw <= -rawHoldThreshold) && (centeredNorm <= -dialOff);
            const bool posHoldCond = (centeredRaw >=  rawHoldThreshold) && (centeredNorm >=  dialOff);

            if (inNeutral) {
                // Requirement #3: no signal while stick/dial is released near center.
                negButtonDown = false;
                posButtonDown = false;
            } else if (negWasDown) {
                // Requirement #4: do not flip directly to opposite side without neutral.
                negButtonDown = negHoldCond;
                posButtonDown = false;
            } else if (posWasDown) {
                // Requirement #4: symmetric lockout for opposite direction.
                negButtonDown = false;
                posButtonDown = posHoldCond;
            } else {
                negButtonDown = negOnCond;
                posButtonDown = posOnCond;
            }
        } else if (axisNearCenter && axisDeltaNorm <= -motionThreshold) {
            // Relative-like behavior around center: trigger by movement direction.
            negButtonDown = true;
        } else if (_rgButtonValues[rgAxisButtonBaseIndex] == BUTTON_UP) {
            negButtonDown = axisValue <= -_axisVirtualButtonOnThreshold;
        } else {
            negButtonDown = axisValue <= -_axisVirtualButtonOffThreshold;
        }
        if (rgAxisButtonBaseIndex < 256) {
            lastBbuttonValues[rgAxisButtonBaseIndex] = _rgButtonValues[rgAxisButtonBaseIndex];
        }
        if (!dialLikeAxis) {
            if (negButtonDown) {
                _rgVirtualButtonReleaseMSecs[virtualAxisOffset] = nowMs + _axisVirtualButtonHoldMs;
            }
            if (!negButtonDown && nowMs < _rgVirtualButtonReleaseMSecs[virtualAxisOffset]) {
                negButtonDown = true;
            }
        }
        if (negButtonDown && _rgButtonValues[rgAxisButtonBaseIndex] == BUTTON_UP) {
            _rgButtonValues[rgAxisButtonBaseIndex] = BUTTON_DOWN;
            emit rawButtonPressedChanged(rgAxisButtonBaseIndex, true);
        } else if (!negButtonDown && _rgButtonValues[rgAxisButtonBaseIndex] != BUTTON_UP) {
            _rgButtonValues[rgAxisButtonBaseIndex] = BUTTON_UP;
            emit rawButtonPressedChanged(rgAxisButtonBaseIndex, false);
        }

        // Positive direction button
        if (!dialLikeAxis) {
            // Dial-like axis: position-based hysteresis state machine.
            if (axisNearCenter && axisDeltaNorm >= motionThreshold) {
                // Relative-like behavior around center: trigger by movement direction.
                posButtonDown = true;
            } else if (_rgButtonValues[rgAxisButtonPosIndex] == BUTTON_UP) {
                posButtonDown = axisValue >= _axisVirtualButtonOnThreshold;
            } else {
                posButtonDown = axisValue >= _axisVirtualButtonOffThreshold;
            }
        }
        if (rgAxisButtonPosIndex < 256) {
            lastBbuttonValues[rgAxisButtonPosIndex] = _rgButtonValues[rgAxisButtonPosIndex];
        }

        if (!dialLikeAxis) {
            if (posButtonDown) {
                _rgVirtualButtonReleaseMSecs[virtualAxisOffset + 1] = nowMs + _axisVirtualButtonHoldMs;
            }
            if (!posButtonDown && nowMs < _rgVirtualButtonReleaseMSecs[virtualAxisOffset + 1]) {
                posButtonDown = true;
            }
        }
        if (posButtonDown && _rgButtonValues[rgAxisButtonPosIndex] == BUTTON_UP) {
            _rgButtonValues[rgAxisButtonPosIndex] = BUTTON_DOWN;
            emit rawButtonPressedChanged(rgAxisButtonPosIndex, true);
        } else if (!posButtonDown && _rgButtonValues[rgAxisButtonPosIndex] != BUTTON_UP) {
            _rgButtonValues[rgAxisButtonPosIndex] = BUTTON_UP;
            emit rawButtonPressedChanged(rgAxisButtonPosIndex, false);
        }
    }
    //-- EasyGripper emergency-stop combo (before the keys' own actions, so it can hold them back)
    _handleEmergencyStopCombo();
    //-- Process button press/release
    for (int buttonIndex = 0; buttonIndex < _totalButtonCount; buttonIndex++) {
        if(_rgButtonValues[buttonIndex] == BUTTON_DOWN || _rgButtonValues[buttonIndex] == BUTTON_REPEAT) {
            if (_eStopSuppressed.contains(buttonIndex)) {
                // part of the emergency-stop combo: its own action is skipped until the key is released
                _rgButtonValues[buttonIndex] = BUTTON_REPEAT;
                continue;
            }
            if(_buttonActionArray[buttonIndex]) {
                QString buttonAction = _buttonActionArray[buttonIndex]->action;
                if(buttonAction.isEmpty() || buttonAction == _buttonActionNone)
                    continue;
                // Gimbal centre / down (EasyGripper C3, user 2026-12-04): held for _gimbalDownHoldMs = straight down
                // (once per press); released earlier = centre (button-up branch below).
                if (buttonAction == _buttonActionGimbalCenterDown) {
                    AssignedButtonAction* held = _buttonActionArray[buttonIndex];
                    if (_rgButtonValues[buttonIndex] == BUTTON_DOWN) {
                        held->buttonTime.start();
                        held->holdDone = false;
                    } else if (!held->holdDone && held->buttonTime.elapsed() >= _gimbalDownHoldMs) {
                        held->holdDone = true;
                        if (_activeVehicle && _activeVehicle->joystickEnabled()) {
                            qCDebug(JoystickLog) << "Held gimbal down triggered" << buttonIndex;
                            emit pointGimbalDown();
                        }
                    }
                    _rgButtonValues[buttonIndex] = BUTTON_REPEAT;
                    continue;
                }
                // Position Hold / Guided (EasyGripper M, user 2026-12-04): acts only after the button has been held for
                // _apmRtlHoldMs in every flight mode, like H; a short press does nothing, and the hold does nothing if
                // the mode changed meanwhile (e.g. a failsafe return started). User 2026-12-06 (code review round 5 #3):
                // one rule for all modes, so a mission's own return / landing leg (mode Auto) is covered too.
                if (buttonAction == _buttonActionPosHoldGuided) {
                    AssignedButtonAction* held = _buttonActionArray[buttonIndex];
                    if (_rgButtonValues[buttonIndex] == BUTTON_DOWN) {
                        held->buttonTime.start();
                        held->holdStartMode = _activeVehicle ? _activeVehicle->flightMode() : QString();
                        held->holdDone = false;
                    } else if (!held->holdDone && held->buttonTime.elapsed() >= _apmRtlHoldMs) {
                        held->holdDone = true;
                        const QString modeNow = _activeVehicle ? _activeVehicle->flightMode() : QString();
                        if (JoystickHelpers::heldModeActionFires(held->buttonTime.elapsed(), _apmRtlHoldMs,
                                                                 held->holdStartMode, modeNow)) {
                            qCDebug(JoystickLog) << "Held action triggered" << buttonIndex << buttonAction;
                            _executeButtonAction(buttonAction, true);
                        } else {
                            qCDebug(JoystickLog) << "Held Position Hold ignored: mode changed during the hold" << buttonIndex;
                        }
                    }
                    _rgButtonValues[buttonIndex] = BUTTON_REPEAT;
                    continue;
                }
                // APM RTL (EasyGripper H, user 2026-12-03): runs only once the button has been held for
                // _apmRtlHoldMs, both to enter RTL and to leave it again; a short press does nothing.
                if (_isApmRtlAction(buttonAction)) {
                    AssignedButtonAction* held = _buttonActionArray[buttonIndex];
                    if (_rgButtonValues[buttonIndex] == BUTTON_DOWN) {
                        held->buttonTime.start();
                        held->holdDone = false;
                        held->holdStartedInRtl = _apmInRtl();
                        held->holdStartMode = _activeVehicle ? _activeVehicle->flightMode() : QString();
                    } else if (!held->holdDone && held->buttonTime.elapsed() >= _apmRtlHoldMs) {
                        held->holdDone = true;
                        // The hold means what it meant at the press: if the mode changed meanwhile at all (e.g. a
                        // battery or fence failsafe started RTL, or a critical-battery LAND replaced Loiter), do
                        // nothing, so a failsafe return or landing is never replaced by the hold (code review
                        // 2026-12-04: only "in RTL" was compared, so Loiter -> LAND during the hold still sent RTL).
                        const QString modeNow = _activeVehicle ? _activeVehicle->flightMode() : QString();
                        if (_apmInRtl() != held->holdStartedInRtl || modeNow != held->holdStartMode) {
                            qCDebug(JoystickLog) << "Held RTL ignored: mode changed during the hold" << buttonIndex;
                            _rgButtonValues[buttonIndex] = BUTTON_REPEAT;
                            continue;
                        }
                        // A multi-button RTL needs every one of its buttons held; it runs once for the set.
                        QList<int> rgButtons = { buttonIndex };
                        bool allHeld = true;
                        for (int multiIndex = 0; multiIndex < _totalButtonCount; multiIndex++) {
                            if (multiIndex != buttonIndex && _buttonActionArray[multiIndex]
                                    && _buttonActionArray[multiIndex]->action == buttonAction) {
                                if (_rgButtonValues[multiIndex] == BUTTON_REPEAT
                                        && _buttonActionArray[multiIndex]->buttonTime.elapsed() >= _apmRtlHoldMs) {
                                    rgButtons.append(multiIndex);
                                } else {
                                    allHeld = false;
                                    break;
                                }
                            }
                        }
                        if (allHeld) {
                            for (int b : rgButtons) {
                                _buttonActionArray[b]->holdDone = true;
                            }
                            qCDebug(JoystickLog) << "Held action triggered" << rgButtons << buttonAction;
                            _executeButtonAction(buttonAction, true);
                        } else {
                            held->holdDone = false;
                        }
                    }
                    _rgButtonValues[buttonIndex] = BUTTON_REPEAT;
                    continue;
                }
                // A combo key with a press action (e.g. Thermal) acts on release, so starting the combo does not
                // toggle it first (button-up branch below).
                if (_eStopDeferredPress(buttonIndex, buttonAction)) {
                    _rgButtonValues[buttonIndex] = BUTTON_REPEAT;
                    continue;
                }
                const bool videoRecordAction =
                        buttonAction == _buttonActionStartVideoRecord ||
                        buttonAction == _buttonActionStopVideoRecord ||
                        buttonAction == _buttonActionToggleVideoRecord;
                if(!_buttonActionArray[buttonIndex]->repeat || videoRecordAction) {
                    //-- This button just went down
                    if(_rgButtonValues[buttonIndex] == BUTTON_DOWN) {
                        // Check for a multi-button action
                        QList<int> rgButtons = { buttonIndex };
                        bool executeButtonAction = true;
                        for (int multiIndex = 0; multiIndex < _totalButtonCount; multiIndex++) {
                            if (multiIndex != buttonIndex) {
                                if (_buttonActionArray[multiIndex] && _buttonActionArray[multiIndex]->action == buttonAction) {
                                    // We found a multi-button action
                                    if (_rgButtonValues[multiIndex] == BUTTON_DOWN || _rgButtonValues[multiIndex] == BUTTON_REPEAT) {
                                        // So far so good
                                        rgButtons.append(multiIndex);
                                        continue;
                                    } else {
                                        // We are missing a press we need
                                        executeButtonAction = false;
                                        break;
                                    }
                                }
                            }
                        }
                        if (executeButtonAction) {
                            qCDebug(JoystickLog) << "Action triggered" << rgButtons << buttonAction;
                            _executeButtonAction(buttonAction, true);
                        }
                    }
                } else {
                    //-- Process repeat buttons
                    int buttonDelay = static_cast<int>(1000.0f / _buttonFrequencyHz);
                    if(_buttonActionArray[buttonIndex]->buttonTime.elapsed() > buttonDelay) {
                        _buttonActionArray[buttonIndex]->buttonTime.start();
                        qCDebug(JoystickLog) << "Repeat button triggered" << buttonIndex << buttonAction;
                        _executeButtonAction(buttonAction, true);
                    }
                }
            }
            //-- Flag it as processed
            _rgButtonValues[buttonIndex] = BUTTON_REPEAT;
        } else if(_rgButtonValues[buttonIndex] == BUTTON_UP) {
            //-- Button up transition
            if(buttonIndex < 256) {
                if(lastBbuttonValues[buttonIndex] == BUTTON_DOWN || lastBbuttonValues[buttonIndex] == BUTTON_REPEAT) {
                    if (_eStopSuppressed.remove(buttonIndex)) {
                        continue;   // released after being part of the emergency-stop combo: no action
                    }
                    if(_buttonActionArray[buttonIndex]) {
                        QString buttonAction = _buttonActionArray[buttonIndex]->action;
                        if(buttonAction.isEmpty() || buttonAction == _buttonActionNone)
                            continue;
                        if (buttonAction == _buttonActionGimbalCenterDown) {
                            // A short press centres the gimbal; a press that already pointed it down does nothing more.
                            if (!_buttonActionArray[buttonIndex]->holdDone) {
                                qCDebug(JoystickLog) << "Short gimbal button: centre" << buttonIndex;
                                _executeButtonAction(_buttonActionGimbalCenter, true);
                            }
                            continue;
                        }
                        if (_eStopDeferredPress(buttonIndex, buttonAction)) {
                            qCDebug(JoystickLog) << "Combo key released: action" << buttonIndex << buttonAction;
                            _executeButtonAction(buttonAction, true);
                        }
                        qCDebug(JoystickLog) << "Button up" << buttonIndex << buttonAction;
                        _executeButtonAction(buttonAction, false);
                    }
                }
            }
        }
    }
}

bool Joystick::_isEStopComboButton(int buttonIndex) const
{
    return buttonIndex >= 0 && (buttonIndex == _eStopComboButton[0] || buttonIndex == _eStopComboButton[1]);
}

bool Joystick::_eStopDeferredPress(int buttonIndex, const QString& action) const
{
    if (!_isEStopComboButton(buttonIndex) || !_buttonActionArray[buttonIndex] || _buttonActionArray[buttonIndex]->repeat) {
        return false;
    }
    // Press / release actions (zoom, gimbal slew) and the hold actions keep their own timing; the combo stops them.
    return action != _buttonActionContinuousZoomIn && action != _buttonActionContinuousZoomOut
            && action != _buttonActionGimbalUp && action != _buttonActionGimbalDown
            && action != _buttonActionGimbalLeft && action != _buttonActionGimbalRight
            && action != _buttonActionGimbalCenterDown && action != _buttonActionPosHoldGuided
            && !_isApmRtlAction(action);
}

void Joystick::_handleEmergencyStopCombo()
{
    const int a = _eStopComboButton[0];
    const int b = _eStopComboButton[1];
    if (a < 0 || b < 0 || a >= _totalButtonCount || b >= _totalButtonCount) {
        return;
    }
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const bool aDown = _rgButtonValues[a] != BUTTON_UP;
    const bool bDown = _rgButtonValues[b] != BUTTON_UP;
    // press time from our own previous state (a key with "No action" stays BUTTON_DOWN while held)
    if (aDown && !_eStopComboPrevDown[0]) _eStopComboDownMs[0] = now;
    if (bDown && !_eStopComboPrevDown[1]) _eStopComboDownMs[1] = now;
    _eStopComboPrevDown[0] = aDown;
    _eStopComboPrevDown[1] = bDown;

    if (!(aDown && bDown)) {
        if (_eStopComboActive && !_eStopComboDone) {
            qCInfo(JoystickLog) << "Emergency stop combo released before the stop";
            emit emergencyStopComboProgress(-1);
        }
        _eStopComboActive = false;
        if (!aDown && !bDown) {
            _eStopComboDone = false;
            _eStopComboRefused = false;
        }
        return;
    }
    if (_eStopComboDone || _eStopComboRefused) {
        return;
    }
    if (!_eStopComboActive) {
        if (qAbs(_eStopComboDownMs[0] - _eStopComboDownMs[1]) > _eStopComboPressWindowMs) {
            _eStopComboRefused = true;      // e.g. zooming for a while, then Thermal: two normal presses
            return;
        }
        _eStopComboActive = true;
        _eStopComboTime.start();
        _eStopComboLastLeft = -1;
        // Hold back both keys; stop what the first one already started (continuous zoom, gimbal slew).
        for (int key : { a, b }) {
            if (_rgButtonValues[key] == BUTTON_REPEAT && _buttonActionArray[key] && !_eStopDeferredPress(key, _buttonActionArray[key]->action)) {
                _executeButtonAction(_buttonActionArray[key]->action, false);
            }
            _eStopSuppressed.insert(key);
        }
        qCInfo(JoystickLog) << "Emergency stop combo started";
    }
    const qint64 elapsed = _eStopComboTime.elapsed();
    if (elapsed >= _eStopComboHoldMs) {
        _eStopComboDone = true;
        _eStopComboActive = false;
        // Sent whether or not the joystick flies the vehicle: the stop must never be blocked by the input mode.
        if (_activeVehicle) {
            qCWarning(JoystickLog) << "Emergency stop combo: force disarm";
            QMetaObject::invokeMethod(_activeVehicle, "emergencyStop", Qt::QueuedConnection);
        }
        emit emergencyStopComboProgress(0);
        return;
    }
    const int left = static_cast<int>((_eStopComboHoldMs - elapsed + 999) / 1000);
    if (left != _eStopComboLastLeft) {
        _eStopComboLastLeft = left;
        emit emergencyStopComboProgress(left);
    }
}

void Joystick::_handleAxis()
{
    //-- Get frequency
    int axisDelay = static_cast<int>(1000.0f / _axisFrequencyHz);
    //-- Check elapsed time since last run
    if(_axisTime.elapsed() > axisDelay) {
        _axisTime.start();
        //-- Update axis
        for (int axisIndex = 0; axisIndex < _axisCount; axisIndex++) {
            int newAxisValue = _getAxis(axisIndex);
            // Calibration code requires signal to be emitted even if value hasn't changed
            _rgAxisValues[axisIndex] = newAxisValue;
            emit rawAxisValueChanged(axisIndex, newAxisValue);
        }
        float gimbalPitch = 0.0f;
        float gimbalYaw   = 0.0f;
        if (!_calibrationMode && _calibrated) {
            // Analog USB joystick gimbal control is camera-specific and does not require
            // vehicle joystick/manual-control to be enabled.
            const int gimbalPitchAxis = _rgFunctionAxis[gimbalPitchFunction];
            if (gimbalPitchAxis >= 0 && gimbalPitchAxis < _axisCount) {
                gimbalPitch = _adjustRange(_rgAxisValues[gimbalPitchAxis], _rgCalibration[gimbalPitchAxis], _deadband);
            }

            const int gimbalYawAxis = _rgFunctionAxis[gimbalYawFunction];
            if (gimbalYawAxis >= 0 && gimbalYawAxis < _axisCount) {
                gimbalYaw = _adjustRange(_rgAxisValues[gimbalYawAxis], _rgCalibration[gimbalYawAxis], _deadband);
            }

            if (fabsf(gimbalPitch) > 0.01f || fabsf(gimbalYaw) > 0.01f) {
                qCDebug(GimbalLog) << "[GimbalFlow]"
                                   << "joystick axis gimbal input"
                                   << "name" << name()
                                   << "gimbalPitch" << gimbalPitch
                                   << "gimbalYaw" << gimbalYaw;
                // Emit for whoever handles the gimbal axis (self-contained PayloadController /
                // camera manager). Do NOT route to the aircraft RC override: for a NextVision /
                // Gremsy payload the gimbal is a separate device, not the vehicle's own mount.
                emit gimbalAxisControl(gimbalPitch, gimbalYaw);
                _gimbalAxisActive = true;
            } else if (_gimbalAxisActive) {
                emit gimbalAxisControl(0.0f, 0.0f);
                _gimbalAxisActive = false;
            }
        }

        if (_activeVehicle && _activeVehicle->joystickEnabled() && !_calibrationMode && _calibrated) {
            int     axis = _rgFunctionAxis[rollFunction];
            float   roll = _adjustRange(_rgAxisValues[axis],    _rgCalibration[axis], _deadband);

            axis = _rgFunctionAxis[pitchFunction];
            float   pitch = _adjustRange(_rgAxisValues[axis],   _rgCalibration[axis], _deadband);

            axis = _rgFunctionAxis[yawFunction];
            float   yaw = _adjustRange(_rgAxisValues[axis],     _rgCalibration[axis],_deadband);

            axis = _rgFunctionAxis[throttleFunction];
            const Calibration_t& tc = _rgCalibration[axis];     // centre at an end stop: see adjustThrottleRange (round 8 C3)
            float   throttle = JoystickHelpers::adjustThrottleRange(_rgAxisValues[axis], tc.min, tc.max, tc.center, tc.deadband,
                                                                    tc.reversed, _throttleMode==ThrottleModeDownZero?false:_deadband);

            if (_accumulator) {
                static float throttle_accu = 0.f;
                throttle_accu += throttle * (40 / 1000.f); //for throttle to change from min to max it will take 1000ms (40ms is a loop time)
                throttle_accu = std::max(static_cast<float>(-1.f), std::min(throttle_accu, static_cast<float>(1.f)));
                throttle = throttle_accu;
            }

            if (_circleCorrection) {
                float roll_limited      = std::max(static_cast<float>(-M_PI_4), std::min(roll,      static_cast<float>(M_PI_4)));
                float pitch_limited     = std::max(static_cast<float>(-M_PI_4), std::min(pitch,     static_cast<float>(M_PI_4)));
                float yaw_limited       = std::max(static_cast<float>(-M_PI_4), std::min(yaw,       static_cast<float>(M_PI_4)));
                float throttle_limited  = std::max(static_cast<float>(-M_PI_4), std::min(throttle,  static_cast<float>(M_PI_4)));

                // Map from unit circle to linear range and limit
                roll =      std::max(-1.0f, std::min(tanf(asinf(roll_limited)),     1.0f));
                pitch =     std::max(-1.0f, std::min(tanf(asinf(pitch_limited)),    1.0f));
                yaw =       std::max(-1.0f, std::min(tanf(asinf(yaw_limited)),      1.0f));
                throttle =  std::max(-1.0f, std::min(tanf(asinf(throttle_limited)), 1.0f));
            }

            if ( _exponential < -0.01f) {
                // Exponential (0% to -50% range like most RC radios)
                // _exponential is set by a slider in joystickConfigAdvanced.qml
                // Calculate new RPY with exponential applied
                roll =  -_exponential*powf(roll, 3) + (1+_exponential)*roll;
                pitch = -_exponential*powf(pitch,3) + (1+_exponential)*pitch;
                yaw =   -_exponential*powf(yaw,  3) + (1+_exponential)*yaw;
            }

            // Adjust throttle to 0:1 range
            if (_throttleMode == ThrottleModeCenterZero && _activeVehicle->supportsThrottleModeCenterZero()) {
                if (!_activeVehicle->supportsNegativeThrust() || !_negativeThrust) {
                    throttle = std::max(0.0f, throttle);
                }
            } else {
                throttle = (throttle + 1.0f) / 2.0f;
            }
            qCDebug(JoystickValuesLog) << "name:roll:pitch:yaw:throttle:gimbalPitch:gimbalYaw" << name() << roll << -pitch << yaw << throttle << gimbalPitch << gimbalYaw;
            // NOTE: The buttonPressedBits going to MANUAL_CONTROL are currently used by ArduSub (and it only handles 16 bits)
            // Set up button bitmap
            quint64 buttonPressedBits = 0;  // Buttons pressed for manualControl signal
            const int maxButtonBits = qMin(_totalButtonCount, 64);
            for (int buttonIndex = 0; buttonIndex < maxButtonBits; buttonIndex++) {
                const AssignedButtonAction* assignedAction = _buttonActionArray.value(buttonIndex, nullptr);
                const bool videoRecordButton = assignedAction &&
                        (assignedAction->action == _buttonActionStartVideoRecord ||
                         assignedAction->action == _buttonActionStopVideoRecord ||
                         assignedAction->action == _buttonActionToggleVideoRecord);
                if (videoRecordButton) {
                    // This action is handled through Vehicle::toggleVideoCapture(). Do not
                    // also expose the physical key through MANUAL_CONTROL.buttons, since
                    // the FC can map that raw bit back to RC13 and cancel the held override.
                    continue;
                }
                quint64 buttonBit = static_cast<quint64>(1LL << buttonIndex);
                if (_rgButtonValues[buttonIndex] != BUTTON_UP) {
                    // Mark the button as pressed as long as its pressed
                    buttonPressedBits |= buttonBit;
                }
            }
            emit axisValues(roll, pitch, yaw, throttle);

            uint16_t shortButtons = static_cast<uint16_t>(buttonPressedBits & 0xFFFF);
            _activeVehicle->sendJoystickDataThreadSafe(roll, pitch, yaw, throttle, shortButtons);
        }
    }
}

void Joystick::startPolling(Vehicle* vehicle)
{
    if (vehicle) {
        QMutexLocker vehicleLock(&_vehicleMutex);       // the poll thread is not inside a pass with the old vehicle
        qWarning() << "[GremsyLynx]" << "joystick startPolling"
                   << "name" << name()
                   << "vehicle" << vehicle->id()
                   << "joystickEnabled" << vehicle->joystickEnabled()
                   << "calibrated" << _calibrated;
        // If a vehicle is connected, disconnect it
        if (_activeVehicle) {
            disconnect(this, &Joystick::setArmed,           _activeVehicle, &Vehicle::setArmedShowError);
            disconnect(this, &Joystick::setVtolInFwdFlight, _activeVehicle, &Vehicle::setVtolInFwdFlight);
            disconnect(this, &Joystick::setFlightMode,      _activeVehicle, &Vehicle::setFlightMode);
            disconnect(this, &Joystick::gimbalYawLock,      _activeVehicle->gimbalController(), &GimbalController::gimbalYawLock);
            disconnect(this, &Joystick::centerGimbal,       _activeVehicle->gimbalController(), &GimbalController::centerGimbal);
            disconnect(this, &Joystick::gimbalPitchStep,    _activeVehicle->gimbalController(), &GimbalController::gimbalPitchStep);
            disconnect(this, &Joystick::gimbalYawStep,      _activeVehicle->gimbalController(), &GimbalController::gimbalYawStep);
            disconnect(this, &Joystick::gimbalAxisControl,   _activeVehicle->gimbalController(), &GimbalController::gimbalAxisControl);
            disconnect(this, &Joystick::emergencyStop,      _activeVehicle, &Vehicle::motorEmergencyStop);
            disconnect(this, &Joystick::gripperAction,      _activeVehicle, &Vehicle::setGripperAction);
            disconnect(this, &Joystick::landingGearDeploy,  _activeVehicle, &Vehicle::landingGearDeploy);
            disconnect(this, &Joystick::landingGearRetract, _activeVehicle, &Vehicle::landingGearRetract);
            disconnect(_activeVehicle, &Vehicle::flightModesChanged, this, &Joystick::_flightModesChanged);
            disconnect(_activeVehicle, &Vehicle::flightModeChanged, this, &Joystick::_apmRtlBeepFlightModeChanged);
            disconnect(_activeVehicle, &Vehicle::armedChanged, this, &Joystick::_apmRtlBeepArmedChanged);
            disconnect(_activeVehicle, &Vehicle::rcChannelsChanged, this, &Joystick::_rcChannelsChanged);
            _apmRtlBeepPendingExit = false;
            _clearApmRtlBeepPendingEnter();
            _silenceApmRtlBeep();
        }
        // Always set up the new vehicle
        _activeVehicle = vehicle;
        _rcChannelCount = 0;
        for (int i = 0; i < Vehicle::cMaxRcChannels; i++) {
            _rcChannelPwm[i] = -1;
        }
        // If joystick is not calibrated, disable it
        if ( axisCount() != 0 && !_calibrated ) {
            vehicle->setJoystickEnabled(false);
        }
        // Update qml in case of joystick transition
        emit calibratedChanged(_calibrated);
        // Build action list
        _buildActionList(vehicle);
        // Only connect the new vehicle if it wants joystick data
        if (vehicle->joystickEnabled()) {
            _pollingStartedForCalibration = false;
            connect(this, &Joystick::setArmed,           _activeVehicle, &Vehicle::setArmedShowError);
            connect(this, &Joystick::setVtolInFwdFlight, _activeVehicle, &Vehicle::setVtolInFwdFlight);
            connect(this, &Joystick::setFlightMode,      _activeVehicle, &Vehicle::setFlightMode);
            connect(this, &Joystick::gimbalYawLock,      _activeVehicle->gimbalController(), &GimbalController::gimbalYawLock);
            connect(this, &Joystick::centerGimbal,       _activeVehicle->gimbalController(), &GimbalController::centerGimbal);
            connect(this, &Joystick::gimbalPitchStep,    _activeVehicle->gimbalController(), &GimbalController::gimbalPitchStep);
            connect(this, &Joystick::gimbalYawStep,      _activeVehicle->gimbalController(), &GimbalController::gimbalYawStep);
            connect(this, &Joystick::gimbalAxisControl,   _activeVehicle->gimbalController(), &GimbalController::gimbalAxisControl);
            connect(this, &Joystick::emergencyStop,      _activeVehicle, &Vehicle::motorEmergencyStop);
            connect(this, &Joystick::gripperAction,      _activeVehicle, &Vehicle::setGripperAction);
            connect(this, &Joystick::landingGearDeploy,  _activeVehicle, &Vehicle::landingGearDeploy);
            connect(this, &Joystick::landingGearRetract, _activeVehicle, &Vehicle::landingGearRetract);
            connect(_activeVehicle, &Vehicle::flightModesChanged, this, &Joystick::_flightModesChanged);
            connect(_activeVehicle, &Vehicle::flightModeChanged, this, &Joystick::_apmRtlBeepFlightModeChanged);
            connect(_activeVehicle, &Vehicle::armedChanged, this, &Joystick::_apmRtlBeepArmedChanged);
            connect(_activeVehicle, &Vehicle::rcChannelsChanged, this, &Joystick::_rcChannelsChanged);
        }
    }
    if (!isRunning()) {
        _exitThread = false;
        start();
    }
}

void Joystick::stopPolling(void)
{
    if (isRunning()) {
        if (_activeVehicle && _activeVehicle->joystickEnabled()) {
            disconnect(this, &Joystick::setArmed,           _activeVehicle, &Vehicle::setArmedShowError);
            disconnect(this, &Joystick::setVtolInFwdFlight, _activeVehicle, &Vehicle::setVtolInFwdFlight);
            disconnect(this, &Joystick::setFlightMode,      _activeVehicle, &Vehicle::setFlightMode);
            disconnect(this, &Joystick::gimbalYawLock,      _activeVehicle->gimbalController(), &GimbalController::gimbalYawLock);
            disconnect(this, &Joystick::centerGimbal,       _activeVehicle->gimbalController(), &GimbalController::centerGimbal);
            disconnect(this, &Joystick::gimbalPitchStep,    _activeVehicle->gimbalController(), &GimbalController::gimbalPitchStep);
            disconnect(this, &Joystick::gimbalYawStep,      _activeVehicle->gimbalController(), &GimbalController::gimbalYawStep);
            disconnect(this, &Joystick::gimbalAxisControl,   _activeVehicle->gimbalController(), &GimbalController::gimbalAxisControl);
            disconnect(this, &Joystick::emergencyStop,      _activeVehicle, &Vehicle::motorEmergencyStop);
            disconnect(this, &Joystick::gripperAction,      _activeVehicle, &Vehicle::setGripperAction);
            disconnect(this, &Joystick::landingGearDeploy,  _activeVehicle, &Vehicle::landingGearDeploy);
            disconnect(this, &Joystick::landingGearRetract, _activeVehicle, &Vehicle::landingGearRetract);
            disconnect(_activeVehicle, &Vehicle::flightModesChanged, this, &Joystick::_flightModesChanged);
            disconnect(_activeVehicle, &Vehicle::flightModeChanged, this, &Joystick::_apmRtlBeepFlightModeChanged);
            disconnect(_activeVehicle, &Vehicle::armedChanged, this, &Joystick::_apmRtlBeepArmedChanged);
            disconnect(_activeVehicle, &Vehicle::rcChannelsChanged, this, &Joystick::_rcChannelsChanged);
        }
        _apmRtlBeepPendingExit = false;
        _clearApmRtlBeepPendingEnter();
        _silenceApmRtlBeep();
        _exitThread = true;
    }
    // wait for a running button / axis pass: the caller deletes the vehicle next (MultiVehicleManager phase 2)
    QMutexLocker vehicleLock(&_vehicleMutex);
    _activeVehicle = nullptr;
}

void Joystick::setCalibration(int axis, Calibration_t& calibration)
{
    if (!_validAxis(axis)) {
        return;
    }
    _calibrated = true;
    _rgCalibration[axis] = calibration;
    _repairDialCalibration();
    _saveSettings();
    emit calibratedChanged(_calibrated);
}

bool Joystick::_repairDialCalibration()
{
    // EasyGripper jog dials (gimbal pitch / yaw) are mapped by key code, not by the stick calibration, which stores
    // min = max = trim = 0 for every axis it did not move. A dial axis without a usable range gets the full raw range.
    bool changed = false;
    for (int axis : { _easyGripperDialAxis[0], _easyGripperDialAxis[1] }) {
        if (!_validAxis(axis)) {
            continue;
        }
        const Calibration_t& c = _rgCalibration[axis];
        if (JoystickHelpers::calibrationUnusable(c.min, c.max, c.center, c.deadband)) {
            const bool reversed = c.reversed;
            _rgCalibration[axis] = Calibration_t();
            _rgCalibration[axis].reversed = reversed;
            qCInfo(JoystickLog) << "EasyGripper dial axis" << axis << "had no calibration range: full range set";
            changed = true;
        }
    }
    return changed;
}

Joystick::Calibration_t Joystick::getCalibration(int axis)
{
    if (!_validAxis(axis)) {
        return Calibration_t();
    }
    return _rgCalibration[axis];
}

void Joystick::setFunctionAxis(AxisFunction_t function, int axis)
{
    if (!_validAxis(axis)) {
        return;
    }
    _calibrated = true;
    _rgFunctionAxis[function] = axis;
    _saveSettings();
    emit calibratedChanged(_calibrated);
}

int Joystick::getFunctionAxis(AxisFunction_t function)
{
    if (static_cast<int>(function) < 0 || function >= maxFunction) {
        qCWarning(JoystickLog) << "Invalid function" << function;
    }
    return _rgFunctionAxis[function];
}

void Joystick::setButtonRepeat(int button, bool repeat)
{
    if (!_validButton(button) || !_buttonActionArray[button]) {
        return;
    }
    _buttonActionArray[button]->repeat = repeat;
    _buttonActionArray[button]->buttonTime.start();
    //-- Save to settings
    QSettings settings;
    settings.beginGroup(_settingsGroup);
    settings.beginGroup(_name);
    settings.setValue(QString(_buttonActionRepeatKey).arg(button), _buttonActionArray[button]->repeat);
}

bool Joystick::getButtonRepeat(int button)
{
    if (!_validButton(button) || !_buttonActionArray[button]) {
        return false;
    }
    return _buttonActionArray[button]->repeat;
}

void Joystick::setButtonAction(int button, const QString& action)
{
    if (!_validButton(button)) {
        return;
    }
    qCWarning(JoystickLog) << "setButtonAction:" << button << action;
    QSettings settings;
    settings.beginGroup(_settingsGroup);
    settings.beginGroup(_name);
    if(action.isEmpty() || action == _buttonActionNone) {
        if(_buttonActionArray[button]) {
            _buttonActionArray[button]->deleteLater();
            _buttonActionArray[button] = nullptr;
        }
        // AQGC: stored as "No Action", not removed. With no button key left, the EasyGripper defaults counted the
        // buttons as never assigned and brought back e.g. RTL on H at the next start (code review round 4, cut finding).
        // _loadSettings ignores "No Action".
        settings.setValue(QString(_buttonActionNameKey).arg(button), QString(_buttonActionNone));
        settings.remove(QString(_buttonActionRepeatKey).arg(button));
    } else {
        if(!_buttonActionArray[button]) {
            _buttonActionArray[button] = new AssignedButtonAction(this, action);
        } else {
            _buttonActionArray[button]->action = action;
            //-- Make sure repeat is off if this action doesn't support repeats
            int idx = _findAssignableButtonAction(action);
            if(idx >= 0) {
                AssignableButtonAction* p = qobject_cast<AssignableButtonAction*>(_assignableButtonActions[idx]);
                if(!p->canRepeat()) {
                    _buttonActionArray[button]->repeat = false;
                }
            }
        }
        //-- Save to settings
        settings.setValue(QString(_buttonActionNameKey).arg(button),   _buttonActionArray[button]->action);
        settings.setValue(QString(_buttonActionRepeatKey).arg(button), _buttonActionArray[button]->repeat);
    }
    settings.sync();
    // Mirror to persistent XML backup (button assignments are saved here directly).
    _backupSettingsToFile();
    emit buttonActionsChanged();
}

QString Joystick::getButtonAction(int button)
{
    if (_validButton(button)) {
        if(_buttonActionArray[button]) {
            return _buttonActionArray[button]->action;
        }
    }
    return QString(_buttonActionNone);
}

QStringList Joystick::buttonActions()
{
    QStringList list;
    for (int button = 0; button < _totalButtonCount; button++) {
        list << getButtonAction(button);
    }
    return list;
}

int Joystick::throttleMode()
{
    return _throttleMode;
}

void Joystick::setThrottleMode(int mode)
{
    if (mode < 0 || mode >= ThrottleModeMax) {
        qCWarning(JoystickLog) << "Invalid throttle mode" << mode;
        return;
    }
    _throttleMode = static_cast<ThrottleMode_t>(mode);
    if (_throttleMode == ThrottleModeDownZero) {
        setAccumulator(false);
    }
    _saveSettings();
    emit throttleModeChanged(_throttleMode);
}

bool Joystick::negativeThrust() const
{
    return _negativeThrust;
}

void Joystick::setNegativeThrust(bool allowNegative)
{
    if (_negativeThrust == allowNegative) {
        return;
    }
    _negativeThrust = allowNegative;
    _saveSettings();
    emit negativeThrustChanged(_negativeThrust);
}

float Joystick::exponential() const
{
    return _exponential;
}

void Joystick::setExponential(float expo)
{
    _exponential = expo;
    _saveSettings();
    emit exponentialChanged(_exponential);
}

bool Joystick::accumulator() const
{
    return _accumulator;
}

void Joystick::setAccumulator(bool accu)
{
    _accumulator = accu;
    _saveSettings();
    emit accumulatorChanged(_accumulator);
}

bool Joystick::deadband() const
{
    return _deadband;
}

void Joystick::setDeadband(bool deadband)
{
    _deadband = deadband;
    _saveSettings();
}

bool Joystick::circleCorrection() const
{
    return _circleCorrection;
}

void Joystick::setCircleCorrection(bool circleCorrection)
{
    _circleCorrection = circleCorrection;
    _saveSettings();
    emit circleCorrectionChanged(_circleCorrection);
}

void Joystick::setAxisFrequency(float val)
{
    //-- Arbitrary limits
    val = qMax(_minAxisFrequencyHz, val);
    val = qMin(_maxAxisFrequencyHz, val);
    _axisFrequencyHz = val;
    _saveSettings();
    emit axisFrequencyHzChanged();
}

void Joystick::setButtonFrequency(float val)
{
    //-- Arbitrary limits
    val = qMax(_minButtonFrequencyHz, val);
    val = qMin(_maxButtonFrequencyHz, val);
    _buttonFrequencyHz = val;
    _saveSettings();
    emit buttonFrequencyHzChanged();
}

void Joystick::setCalibrationMode(bool calibrating)
{
    _calibrationMode = calibrating;
    if (calibrating && !isRunning()) {
        _pollingStartedForCalibration = true;
        startPolling(_multiVehicleManager->activeVehicle());
    }
    else if (_pollingStartedForCalibration) {
        stopPolling();
    }
}


void Joystick::_rcChannelsChanged(int channelCount, int pwmValues[Vehicle::cMaxRcChannels])
{
    int count = channelCount;
    if (count < 0) {
        count = 0;
    } else if (count > Vehicle::cMaxRcChannels) {
        count = Vehicle::cMaxRcChannels;
    }
    _rcChannelCount = count;
    for (int i = 0; i < Vehicle::cMaxRcChannels; i++) {
        _rcChannelPwm[i] = i < _rcChannelCount ? pwmValues[i] : -1;
    }
}

bool Joystick::_exitApmRtlToFlightModeSwitch()
{
    if (!_activeVehicle || !_activeVehicle->apmFirmware() || !_activeVehicle->firmwarePlugin()) {
        return false;
    }
    const QString rtlMode = _activeVehicle->firmwarePlugin()->rtlFlightMode();
    if (_activeVehicle->flightMode() != rtlMode) {
        return false;
    }

    ParameterManager* params = _activeVehicle->parameterManager();
    if (!params) {
        return false;
    }
    const int componentId = FactSystem::defaultComponentId;
    const bool rover = _activeVehicle->rover();
    const QString channelParam = rover ? QStringLiteral("MODE_CH") : QStringLiteral("FLTMODE_CH");
    const QString modePrefix = rover ? QStringLiteral("MODE") : QStringLiteral("FLTMODE");

    // Copter default flight-mode channel is 5. 0 disables the switch and APM stays in RTL.
    int channelNumber = 5;
    if (params->parameterExists(componentId, channelParam)) {
        channelNumber = params->getParameter(componentId, channelParam)->rawValue().toInt();
    }
    if (channelNumber <= 0) {
        qCWarning(JoystickLog) << "APM RTL exit stays in RTL because" << channelParam << "is disabled";
        return false;
    }

    // No receiver sample, or an unused channel, sits at the radio center. 1500 is FLTMODE4.
    int pwm = 1500;
    const int channelIndex = channelNumber - 1;
    if (channelIndex >= 0 && channelIndex < _rcChannelCount && channelIndex < Vehicle::cMaxRcChannels) {
        const int received = _rcChannelPwm[channelIndex];
        if (received > 800 && received < 2200) {
            pwm = received;
        }
    }

    int slot = 6;
    if (pwm < 1231) {
        slot = 1;
    } else if (pwm < 1361) {
        slot = 2;
    } else if (pwm < 1491) {
        slot = 3;
    } else if (pwm < 1621) {
        slot = 4;
    } else if (pwm < 1750) {
        slot = 5;
    }

    const QString modeParam = QStringLiteral("%1%2").arg(modePrefix).arg(slot);
    if (!params->parameterExists(componentId, modeParam)) {
        qCWarning(JoystickLog) << "APM RTL exit mode parameter missing" << modeParam;
        return false;
    }
    const int modeNumber = params->getParameter(componentId, modeParam)->rawValue().toInt();
    const QString modeName = _activeVehicle->firmwarePlugin()->flightMode(MAV_MODE_FLAG_CUSTOM_MODE_ENABLED, static_cast<uint32_t>(modeNumber));
    if (modeName.isEmpty() || modeName == QLatin1String("Unknown")) {
        qCWarning(JoystickLog) << "APM RTL exit mode is unknown" << modeParam << modeNumber;
        return false;
    }
    if (modeName == rtlMode) {
        qCWarning(JoystickLog) << "APM RTL exit stays in RTL because" << modeParam << "is also RTL";
        return false;
    }
    // the flight-mode buttons' guard covers this path too (review 2026-12-10 (16)): a blocked mode stays in RTL
    const QString refused = JoystickHelpers::refusedFlightModeReason(blockedFlightModes(), modeName, true);
    if (!refused.isEmpty()) {
        qCDebug(JoystickLog) << "APM RTL exit refused:" << modeName << refused;
        _emitFlightModeRefused(modeName, refused);
        return false;
    }
    qCDebug(JoystickLog) << "APM joystick RTL exit to" << modeName << modeParam << "pwm" << pwm;
    // Flag before emit so a same-thread flightModeChanged still sees the joystick exit request.
    _apmRtlBeepPendingExit = true;
    emit setFlightMode(modeName);
    return true;
}

// once per second per mode at most (a held repeat button calls this at the button rate). Called on the joystick
// thread (buttons) and the main thread (H-button RTL exit): the times are kept under the mutex (review (17)).
void Joystick::_emitFlightModeRefused(const QString& mode, const QString& reason)
{
    {
        QMutexLocker lock(&_blockedModesMutex);
        QElapsedTimer& last = _lastModeRefusal[mode];
        if (last.isValid() && last.elapsed() < 1000) return;
        last.start();
    }
    QMetaObject::invokeMethod(this, [this, mode, reason]() { emit flightModeRefused(mode, reason); }, Qt::QueuedConnection);
}

void Joystick::setBlockedFlightModes(const QVariantMap& modes)
{
    {
        QMutexLocker lock(&_blockedModesMutex);
        if (_blockedFlightModes == modes) return;
        _blockedFlightModes = modes;
    }
    emit blockedFlightModesChanged();
}

bool Joystick::_isApmRtlAction(const QString& action) const
{
    return _activeVehicle && _activeVehicle->apmFirmware() && _activeVehicle->firmwarePlugin()
            && action == _activeVehicle->firmwarePlugin()->rtlFlightMode()
            && _activeVehicle->flightModes().contains(action);
}

bool Joystick::_apmInRtl() const
{
    return _activeVehicle && _activeVehicle->firmwarePlugin()
            && _activeVehicle->flightMode() == _activeVehicle->firmwarePlugin()->rtlFlightMode();
}

void Joystick::_handleApmRtlButton()
{
    if (!_activeVehicle || !_activeVehicle->apmFirmware() || !_activeVehicle->firmwarePlugin()) {
        return;
    }
    const QString rtlMode = _activeVehicle->firmwarePlugin()->rtlFlightMode();
    // 22876: a press while RTL is already active leaves for the flight-mode switch slot,
    // whether this button, the GCS, or a failsafe started that RTL.
    if (_activeVehicle->flightMode() == rtlMode) {
        _clearApmRtlBeepPendingEnter();
        // pendingExit is set only when _exitApmRtlToFlightModeSwitch emits a mode change.
        _exitApmRtlToFlightModeSwitch();
        return;
    }
    _apmRtlBeepPendingExit = false;
    // Repeat beep waits for RTL while armed. Do not start on the press itself.
    _apmRtlBeepPendingEnter = true;
    if (_apmRtlBeepPendingTimer) {
        _apmRtlBeepPendingTimer->start(5000);
    }
    emit setFlightMode(rtlMode);
}

void Joystick::_startApmRtlRepeatBeep()
{
    // Disarmed: no repeat beep and no stop beep.
    if (!_rtlRepeatSound || !_activeVehicle || !_activeVehicle->armed()) {
        return;
    }
    if (_rtlStopSound) {
        _rtlStopSound->stop();
    }
    _apmRtlRepeatBeepOn = true;
    _rtlRepeatSound->setLoopCount(QSoundEffect::Infinite);
    if (!_rtlRepeatSound->isPlaying()) {
        _rtlRepeatSound->play();
    }
    qCDebug(JoystickLog) << "APM joystick RTL repeat beep started";
}

void Joystick::_playApmRtlStopBeep()
{
    _apmRtlRepeatBeepOn = false;
    if (_rtlRepeatSound) {
        _rtlRepeatSound->stop();
    }
    // Disarmed: no repeat beep and no stop beep.
    if (!_activeVehicle || !_activeVehicle->armed()) {
        return;
    }
    if (_rtlStopSound) {
        _rtlStopSound->setLoopCount(1);
        _rtlStopSound->play();
    }
    qCDebug(JoystickLog) << "APM joystick RTL stop beep";
}

void Joystick::_silenceApmRtlBeep()
{
    _apmRtlRepeatBeepOn = false;
    if (_rtlRepeatSound) {
        _rtlRepeatSound->stop();
    }
}

void Joystick::_clearApmRtlBeepPendingEnter()
{
    _apmRtlBeepPendingEnter = false;
    if (_apmRtlBeepPendingTimer) {
        _apmRtlBeepPendingTimer->stop();
    }
}

void Joystick::_apmRtlBeepFlightModeChanged(const QString& flightMode)
{
    if (!_activeVehicle || !_activeVehicle->firmwarePlugin()) {
        return;
    }
    const QString rtlMode = _activeVehicle->firmwarePlugin()->rtlFlightMode();
    if (flightMode == rtlMode) {
        // Entered RTL. Beep only for a joystick enter request while armed.
        _apmRtlBeepPendingExit = false;
        if (!_apmRtlBeepPendingEnter) {
            return;
        }
        if (_activeVehicle->armed()) {
            _clearApmRtlBeepPendingEnter();
            _startApmRtlRepeatBeep();
        } else {
            // Disarmed RTL stays silent. A later arm while still in RTL starts the beep.
            if (_apmRtlBeepPendingTimer) {
                _apmRtlBeepPendingTimer->stop();
            }
        }
        return;
    }

    // Left RTL.
    _clearApmRtlBeepPendingEnter();
    if (_apmRtlBeepPendingExit) {
        _apmRtlBeepPendingExit = false;
        _playApmRtlStopBeep();
    } else if (_apmRtlRepeatBeepOn) {
        _silenceApmRtlBeep();
    }
}

void Joystick::_apmRtlBeepArmedChanged(bool armed)
{
    if (!armed) {
        if (_apmRtlRepeatBeepOn) {
            _silenceApmRtlBeep();
        }
        return;
    }
    // Armed while a joystick RTL enter is still pending and the vehicle is already in RTL.
    if (_apmRtlBeepPendingEnter
            && _activeVehicle
            && _activeVehicle->firmwarePlugin()
            && _activeVehicle->flightMode() == _activeVehicle->firmwarePlugin()->rtlFlightMode()) {
        _clearApmRtlBeepPendingEnter();
        _startApmRtlRepeatBeep();
    }
}

void Joystick::_executeButtonAction(const QString& action, bool buttonDown)
{
    if (!_activeVehicle || !_activeVehicle->joystickEnabled() || action == _buttonActionNone) {
        return;
    }
    if (action == _buttonActionArm) {
        if (buttonDown) emit setArmed(true);
    } else if (action == _buttonActionDisarm) {
        if (buttonDown) emit setArmed(false);
    } else if (action == _buttonActionToggleArm) {
        if (buttonDown) emit setArmed(!_activeVehicle->armed());
    } else if (action == _buttonActionVTOLFixedWing) {
        if (buttonDown) emit setVtolInFwdFlight(true);
    } else if (action == _buttonActionVTOLMultiRotor) {
        if (buttonDown) emit setVtolInFwdFlight(false);
    } else if (action == _buttonActionPosHoldGuided) {
        // EasyGripper M (user 2026-12-04): manual = Position Hold, auto = Guided. Position Hold -> Guided, any other
        // mode -> Position Hold. ArduCopter only; nothing happens when the vehicle lacks the target mode.
        if (buttonDown && _activeVehicle->apmFirmware()) {
            static const QString posHold = QStringLiteral("Position Hold");
            static const QString guided  = QStringLiteral("Guided");
            const QString target = _activeVehicle->flightMode() == posHold ? guided : posHold;
            if (_activeVehicle->flightModes().contains(target)) {
                emit setFlightMode(target);
            } else {
                qCDebug(JoystickLog) << "Position Hold / Guided: vehicle has no mode" << target;
            }
        }
    } else if (_activeVehicle->flightModes().contains(action)) {
        const QString refused = JoystickHelpers::refusedFlightModeReason(blockedFlightModes(), action, buttonDown);
        if (!refused.isEmpty()) {
            qCDebug(JoystickLog) << "Flight mode button refused:" << action << refused;
            _emitFlightModeRefused(action, refused);
        } else if (buttonDown) {
            // A second APM RTL press leaves RTL for the flight-mode switch slot.
            // Button release is ignored so a momentary joystick button stays in RTL.
            // PX4 and every other flight-mode button keep sending that mode.
            const bool apmRtl = _activeVehicle->apmFirmware()
                    && _activeVehicle->firmwarePlugin()
                    && action == _activeVehicle->firmwarePlugin()->rtlFlightMode();
            if (apmRtl) {
                emit _apmRtlButtonPressed();
            } else {
                emit setFlightMode(action);
            }
        }
    } else if(action == _buttonActionContinuousZoomIn || action == _buttonActionContinuousZoomOut) {
        if (buttonDown) {
            emit startContinuousZoom(action == _buttonActionContinuousZoomIn ? 1 : -1);
        } else {
            emit stopContinuousZoom();
        }
    } else if(action == _buttonActionStepZoomIn || action == _buttonActionStepZoomOut) {
        if (buttonDown) emit stepZoom(action == _buttonActionStepZoomIn ? 1 : -1);
    } else if(action == _buttonActionNextStream || action == _buttonActionPreviousStream) {
        if (buttonDown) emit stepStream(action == _buttonActionNextStream ? 1 : -1);
    } else if(action == _buttonActionNextCamera || action == _buttonActionPreviousCamera) {
        if (buttonDown) emit stepCamera(action == _buttonActionNextCamera ? 1 : -1);
    } else if(action == _buttonActionTriggerCamera) {
        if (buttonDown) emit triggerCamera();
    } else if(action == _buttonActionStartVideoRecord) {
        if (buttonDown) {
            QMetaObject::invokeMethod(_activeVehicle, "toggleVideoCapture", Qt::QueuedConnection);
        }
    } else if(action == _buttonActionStopVideoRecord) {
        if (buttonDown) {
            QMetaObject::invokeMethod(_activeVehicle, "stopVideoCapture", Qt::QueuedConnection);
        }
    } else if(action == _buttonActionToggleVideoRecord) {
        if (buttonDown) {
            QMetaObject::invokeMethod(_activeVehicle, "toggleVideoCapture", Qt::QueuedConnection);
        }
    } else if(action == _buttonActionThermalMode) {
        if (buttonDown) emit thermalMode();
    } else if(action == _buttonActionThermalZoom) {
        if (buttonDown) emit thermalZoom();
    } else if(action == _buttonActionGimbalUp || action == _buttonActionGimbalDown) {
        // Hold-to-move: press starts the slew, release (direction 0) stops it, but only the release of the direction
        // that is held: up -> down without letting go kept stopping (JoystickHelpers::gimbalHeldAfter)
        const int dir = action == _buttonActionGimbalUp ? 1 : -1;
        const int held = JoystickHelpers::gimbalHeldAfter(_gimbalPitchHeld, dir, buttonDown);
        if (buttonDown || held != _gimbalPitchHeld) {
            _gimbalPitchHeld = held;
            emit gimbalPitchStep(held);
        }
    } else if(action == _buttonActionGimbalLeft || action == _buttonActionGimbalRight) {
        const int dir = action == _buttonActionGimbalRight ? 1 : -1;
        const int held = JoystickHelpers::gimbalHeldAfter(_gimbalYawHeld, dir, buttonDown);
        if (buttonDown || held != _gimbalYawHeld) {
            _gimbalYawHeld = held;
            emit gimbalYawStep(held);
        }
    } else if(action == _buttonActionGimbalCenter) {
        if (buttonDown) emit centerGimbal();
    } else if(action == _buttonActionGimbalYawLock) {
        if (buttonDown) emit gimbalYawLock(true);
    } else if(action == _buttonActionGimbalYawFollow) {
        if (buttonDown) emit gimbalYawLock(false);
    } else if(action == _buttonActionEmergencyStop) {
        if (buttonDown) emit emergencyStop();
    } else if(action == _buttonActionGripperGrab) {
        if(buttonDown) {
            emit gripperAction(GRIPPER_ACTION_GRAB);
        }
    } else if(action == _buttonActionGripperRelease) {
        if(buttonDown) {
            emit gripperAction(GRIPPER_ACTION_RELEASE);
        }
    } else if(action == _buttonActionLandingGearDeploy) {
        if (buttonDown) emit landingGearDeploy();
    } else if(action == _buttonActionLandingGearRetract) {
        if (buttonDown) emit landingGearRetract();
    } else {
        if (buttonDown && _activeVehicle) {
            for (const auto& item : _customMavCommands) {
                if (action == item.name()) {
                    // sent from the main thread like every other command: packing (signing timestamp) and the pending
                    // command list are not thread safe (code review 7 #11)
                    JoystickMavCommand command = item;
                    QMetaObject::invokeMethod(this, [this, command]() mutable {
                        if (_activeVehicle) {
                            command.send(_activeVehicle);
                        }
                    }, Qt::QueuedConnection);
                    return;
                }
            }
        }
    }
}

bool Joystick::_validAxis(int axis) const
{
    if(axis >= 0 && axis < _axisCount) {
        return true;
    }
    //qCWarning(JoystickLog) << "Invalid axis index" << axis;
    return false;
}

bool Joystick::_validButton(int button) const
{
    if(button >= 0 && button < _totalButtonCount)
        return true;
    qCWarning(JoystickLog) << "Invalid button index" << button;
    return false;
}

int Joystick::_findAssignableButtonAction(const QString& action)
{
    for(int i = 0; i < _assignableButtonActions.count(); i++) {
        AssignableButtonAction* p = qobject_cast<AssignableButtonAction*>(_assignableButtonActions[i]);
        if(p->action() == action)
            return i;
    }
    return -1;
}

void Joystick::_buildActionList(Vehicle* activeVehicle)
{
    if(_assignableButtonActions.count())
        _assignableButtonActions.clearAndDeleteContents();
    _availableActionTitles.clear();
    //-- Available Actions
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionNone));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionArm));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionDisarm));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionToggleArm));
    if (activeVehicle) {
        QStringList list = activeVehicle->flightModes();
        foreach(auto mode, list) {
            _assignableButtonActions.append(new AssignableButtonAction(this, mode));
        }
        if (activeVehicle->apmFirmware() && list.contains(QStringLiteral("Position Hold")) && list.contains(QStringLiteral("Guided"))) {
            _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionPosHoldGuided));
        }
    }
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionVTOLFixedWing));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionVTOLMultiRotor));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionContinuousZoomIn));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionContinuousZoomOut));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionStepZoomIn,  true));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionStepZoomOut, true));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionNextStream));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionPreviousStream));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionNextCamera));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionPreviousCamera));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionTriggerCamera));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionStartVideoRecord));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionStopVideoRecord));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionToggleVideoRecord));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionThermalMode));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionThermalZoom, true));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionGimbalDown,    true));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionGimbalUp,      true));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionGimbalLeft,    true));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionGimbalRight,   true));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionGimbalCenter));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionGimbalCenterDown));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionGimbalYawLock));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionGimbalYawFollow));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionEmergencyStop));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionGripperGrab));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionGripperRelease));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionLandingGearDeploy));
    _assignableButtonActions.append(new AssignableButtonAction(this, _buttonActionLandingGearRetract));

    for (auto& item : _customMavCommands) {
        _assignableButtonActions.append(new AssignableButtonAction(this, item.name()));
    }

    for(int i = 0; i < _assignableButtonActions.count(); i++) {
        AssignableButtonAction* p = qobject_cast<AssignableButtonAction*>(_assignableButtonActions[i]);
        _availableActionTitles << p->action();
    }
    emit assignableActionsChanged();
}

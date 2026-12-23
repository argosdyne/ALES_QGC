/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

/// @file
/// @brief  Joystick Controller

#pragma once

#include <QObject>
#include <QThread>
#include <QSet>
#include <QHash>
#include <QElapsedTimer>
#include <QMutex>
#include <atomic>

#include "QGCLoggingCategory.h"
#include "Vehicle.h"
#include "MultiVehicleManager.h"
#include "JoystickMavCommand.h"

class QSettings;
class QSoundEffect;
class QTimer;

// JoystickLog Category declaration moved to QGCLoggingCategory.cc to allow access in Vehicle
Q_DECLARE_LOGGING_CATEGORY(JoystickValuesLog)
Q_DECLARE_METATYPE(GRIPPER_ACTIONS)

/// Action assigned to button
class AssignedButtonAction : public QObject {
    Q_OBJECT
public:
    AssignedButtonAction(QObject* parent, const QString name);
    QString action;
    QElapsedTimer buttonTime;
    bool    repeat = false;
    bool    holdDone = false;   ///< hold actions (APM RTL, gimbal down): the hold action already ran for this press
    bool    holdStartedInRtl = false;   ///< APM RTL hold: the vehicle was in RTL when the button went down
    QString holdStartMode;              ///< APM RTL hold: the flight mode when the button went down
};

/// Assignable Button Action
class AssignableButtonAction : public QObject {
    Q_OBJECT
public:
    AssignableButtonAction(QObject* parent, QString action_, bool canRepeat_ = false);
    Q_PROPERTY(QString  action      READ action     CONSTANT)
    Q_PROPERTY(bool     canRepeat   READ canRepeat  CONSTANT)
    QString action      () { return _action; }
    bool    canRepeat   () const{ return _repeat; }
private:
    QString _action;
    bool    _repeat = false;
};

/// Joystick Controller
class Joystick : public QThread
{
    Q_OBJECT
public:
    Joystick(const QString& name, int axisCount, int buttonCount, int hatCount, MultiVehicleManager* multiVehicleManager);

    virtual ~Joystick();

    typedef struct Calibration_t {
        int     min;
        int     max;
        int     center;
        int     deadband;
        bool    reversed;
        Calibration_t()
            : min(-32767)
            , max(32767)
            , center(0)
            , deadband(0)
            , reversed(false) {}
    } Calibration_t;

    typedef enum {
        rollFunction,
        pitchFunction,
        yawFunction,
        throttleFunction,
        gimbalPitchFunction,
        gimbalYawFunction,
        maxFunction
    } AxisFunction_t;

    typedef enum {
        ThrottleModeCenterZero,
        ThrottleModeDownZero,
        ThrottleModeMax
    } ThrottleMode_t;

    Q_PROPERTY(QString  name                    READ name                   CONSTANT)
    Q_PROPERTY(bool     calibrated              MEMBER _calibrated          NOTIFY calibratedChanged)
    Q_PROPERTY(int      totalButtonCount        READ totalButtonCount       CONSTANT)
    Q_PROPERTY(int      axisCount               READ axisCount              CONSTANT)
    Q_PROPERTY(bool     requiresCalibration     READ requiresCalibration    CONSTANT)

    //-- Actions assigned to buttons
    Q_PROPERTY(QStringList buttonActions        READ buttonActions          NOTIFY buttonActionsChanged)

    //-- Actions that can be assigned to buttons
    Q_PROPERTY(QmlObjectListModel* assignableActions    READ assignableActions          NOTIFY      assignableActionsChanged)
    Q_PROPERTY(QStringList assignableActionTitles       READ assignableActionTitles     NOTIFY      assignableActionsChanged)
    Q_PROPERTY(QString  disabledActionName              READ disabledActionName         CONSTANT)

    Q_PROPERTY(int      throttleMode            READ throttleMode           WRITE setThrottleMode       NOTIFY throttleModeChanged)
    Q_PROPERTY(float    axisFrequencyHz         READ axisFrequencyHz        WRITE setAxisFrequency      NOTIFY axisFrequencyHzChanged)
    Q_PROPERTY(float    minAxisFrequencyHz      MEMBER _minAxisFrequencyHz                              CONSTANT)
    Q_PROPERTY(float    maxAxisFrequencyHz      MEMBER _minAxisFrequencyHz                              CONSTANT)
    Q_PROPERTY(float    buttonFrequencyHz       READ buttonFrequencyHz      WRITE setButtonFrequency    NOTIFY buttonFrequencyHzChanged)
    Q_PROPERTY(float    minButtonFrequencyHz    MEMBER _minButtonFrequencyHz                            CONSTANT)
    Q_PROPERTY(float    maxButtonFrequencyHz    MEMBER _maxButtonFrequencyHz                            CONSTANT)
    Q_PROPERTY(bool     negativeThrust          READ negativeThrust         WRITE setNegativeThrust     NOTIFY negativeThrustChanged)
    Q_PROPERTY(float    exponential             READ exponential            WRITE setExponential        NOTIFY exponentialChanged)
    Q_PROPERTY(bool     accumulator             READ accumulator            WRITE setAccumulator        NOTIFY accumulatorChanged)
    Q_PROPERTY(bool     circleCorrection        READ circleCorrection       WRITE setCircleCorrection   NOTIFY circleCorrectionChanged)
    /// Flight modes a button must not request now: mode name -> reason shown to the pilot. Empty (default) = no
    /// change. Set by the Simple UI (tether mission / climb lock); read on the joystick thread.
    Q_PROPERTY(QVariantMap blockedFlightModes   READ blockedFlightModes     WRITE setBlockedFlightModes NOTIFY blockedFlightModesChanged)

    Q_INVOKABLE void    setButtonRepeat     (int button, bool repeat);
    Q_INVOKABLE bool    getButtonRepeat     (int button);
    Q_INVOKABLE void    setButtonAction     (int button, const QString& action);
    Q_INVOKABLE QString getButtonAction     (int button);

    // Property accessors

    QString     name                () { return _name; }
    QVariantMap blockedFlightModes  () const { QMutexLocker lock(&_blockedModesMutex); return _blockedFlightModes; }
    void        setBlockedFlightModes(const QVariantMap& modes);
    bool        calibrated          () const { return _calibrated; }
    int         totalButtonCount    () const{ return _totalButtonCount; }
    int         axisCount           () const{ return _axisCount; }
    QStringList buttonActions       ();

    QmlObjectListModel* assignableActions   () { return &_assignableButtonActions; }
    QStringList assignableActionTitles      () { return _availableActionTitles; }
    QString     disabledActionName          () { return _buttonActionNone; }

    /// Start the polling thread which will in turn emit joystick signals
    void startPolling(Vehicle* vehicle);
    void stopPolling(void);

    void setCalibration(int axis, Calibration_t& calibration);
    Calibration_t getCalibration(int axis);

    void setFunctionAxis(AxisFunction_t function, int axis);
    int getFunctionAxis(AxisFunction_t function);

    void stop();

    /*
    // Joystick index used by sdl library
    // Settable because sdl library remaps indices after certain events
    virtual int index(void) = 0;
    virtual void setIndex(int index) = 0;
*/
    virtual bool requiresCalibration(void) { return true; }

    int   throttleMode      ();
    void  setThrottleMode   (int mode);

    bool  negativeThrust    () const;
    void  setNegativeThrust (bool allowNegative);

    float exponential       () const;
    void  setExponential    (float expo);

    bool  accumulator       () const;
    void  setAccumulator    (bool accu);

    bool  deadband          () const;
    void  setDeadband       (bool accu);

    bool  circleCorrection  () const;
    void  setCircleCorrection(bool circleCorrection);

    void  setTXMode         (int mode);
    int   getTXMode         () { return _transmitterMode; }

    /// Set the current calibration mode
    void  setCalibrationMode (bool calibrating);

    /// Get joystick message rate (in Hz)
    float axisFrequencyHz     () const{ return _axisFrequencyHz; }
    /// Set joystick message rate (in Hz)
    void  setAxisFrequency  (float val);

    /// Get joystick button repeat rate (in Hz)
    float buttonFrequencyHz   () const{ return _buttonFrequencyHz; }
    /// Set joystick button repeat rate (in Hz)
    void  setButtonFrequency(float val);

signals:
    // The raw signals are only meant for use by calibration
    void rawAxisValueChanged        (int index, int value);
    void rawButtonPressedChanged    (int index, int pressed);
    void calibratedChanged          (bool calibrated);
    void buttonActionsChanged       ();
    void assignableActionsChanged   ();
    void throttleModeChanged        (int mode);
    void negativeThrustChanged      (bool allowNegative);
    void exponentialChanged         (float exponential);
    void accumulatorChanged         (bool accumulator);
    void enabledChanged             (bool enabled);
    void circleCorrectionChanged    (bool circleCorrection);
    void axisValues                 (float roll, float pitch, float yaw, float throttle);

    void axisFrequencyHzChanged     ();
    void buttonFrequencyHzChanged   ();
    // Emitted on the joystick thread. The slot runs on the joystick object's thread.
    void _apmRtlButtonPressed       ();
    void startContinuousZoom        (int direction);
    void stopContinuousZoom         ();
    void stepZoom                   (int direction);
    void stepCamera                 (int direction);
    void stepStream                 (int direction);
    void triggerCamera              ();
    void startVideoRecord           ();
    void stopVideoRecord            ();
    void toggleVideoRecord          ();
    void thermalMode                ();
    void thermalZoom                ();
    void gimbalPitchStep            (int direction);
    void gimbalYawStep              (int direction);
    void gimbalAxisControl          (float pitch, float yaw);
    void centerGimbal               ();
    void pointGimbalDown            ();   ///< gimbal straight down (pitch -90, body yaw 0)
    void gimbalYawLock              (bool lock);
    void setArmed                   (bool arm);
    void setVtolInFwdFlight         (bool set);
    void setFlightMode              (const QString& flightMode);
    void emergencyStop              ();
    /// EasyGripper emergency-stop combo (Thermal + Zoom In held together, user 2026-12-04). Emitted on the joystick
    /// thread: secondsLeft 5..1 while both are held, 0 = force disarm sent, -1 = released before the stop.
    void emergencyStopComboProgress (int secondsLeft);
    /// A button asked for a mode in blockedFlightModes: nothing was sent. Emitted on the joystick object's thread.
    void flightModeRefused          (const QString& flightMode, const QString& reason);
    void blockedFlightModesChanged  ();
    void gripperAction              (GRIPPER_ACTIONS gripperAction);
    void landingGearDeploy          ();
    void landingGearRetract         ();

protected:
    void    _setDefaultCalibration  ();
    void    _saveSettings           ();
    void    _saveButtonSettings     ();
    void    _loadSettings           ();
    void    _backupSettingsToFile   ();
    bool    _restoreSettingsFromFile(QSettings& settings);
    QString _configBackupFilePath   () const;
    float   _adjustRange            (int value, Calibration_t calibration, bool withDeadbands);
    void    _executeButtonAction    (const QString& action, bool buttonDown);
    int     _findAssignableButtonAction(const QString& action);
    bool    _validAxis              (int axis) const;
    bool    _validButton            (int button) const;

    /// EasyGripper smart controller (Android): button and axis indexes of its controls, -1 = not found.
    struct EasyGripperLayout {
        int buttonVideo = -1, buttonPicture = -1, buttonThermal = -1, buttonHome = -1, buttonMode = -1;
        int buttonZoomOut = -1, buttonZoomIn = -1, buttonGimbal = -1;
        int axisLeftX = -1, axisLeftY = -1, axisRightX = -1, axisRightY = -1, axisPitchDial = -1, axisYawDial = -1;
        bool identified = false;   ///< built-in controls or EasyGripper system image: the emergency-stop combo is armed
        bool complete() const;
    };
    /// Applies the EasyGripper button and axis defaults (EasyGripper_keymap, user 2026-12-03 / 2026-12-04) to a
    /// joystick that has no button actions or calibration stored yet. A stored or restored setup is never changed.
    void    _applyEasyGripperDefaults(const EasyGripperLayout& layout);
    /// Gives an EasyGripper dial axis without a usable calibration range the full raw range. Returns true if changed.
    bool    _repairDialCalibration  ();
    void    _handleAxis             ();
    void    _handleButtons          ();
    void    _handleEmergencyStopCombo();
    bool    _isEStopComboButton     (int buttonIndex) const;
    bool    _eStopDeferredPress     (int buttonIndex, const QString& action) const;
    void    _buildActionList        (Vehicle* activeVehicle);

private:
    virtual bool _open      ()          = 0;
    virtual void _close     ()          = 0;
    virtual bool _update    ()          = 0;

    virtual bool _getButton (int i)      = 0;
    virtual int  _getAxis   (int i)      = 0;
    virtual bool _getHat    (int hat,int i) = 0;

    void _updateTXModeSettingsKey(Vehicle* activeVehicle);
    int _mapFunctionMode(int mode, int function);
    void _remapAxes(int currentMode, int newMode, int (&newMapping)[maxFunction]);

    // Override from QThread
    virtual void run();

protected:

    enum {
        BUTTON_UP,
        BUTTON_DOWN,
        BUTTON_REPEAT
    };

    static const float  _defaultAxisFrequencyHz;
    static const float  _defaultButtonFrequencyHz;

    uint8_t*_rgButtonValues         = nullptr;

    std::atomic<bool> _exitThread{false};    ///< true: signal thread to exit
    bool    _calibrationMode        = false;
    int*    _rgAxisValues           = nullptr;
    int*    _rgLastAxisValues       = nullptr;
    int*    _rgAxisNeutralValues    = nullptr;
    bool*   _rgAxisNeutralInited    = nullptr;
    qint64* _rgVirtualButtonReleaseMSecs = nullptr;
    Calibration_t* _rgCalibration   = nullptr;
    ThrottleMode_t _throttleMode    = ThrottleModeDownZero;
    bool    _negativeThrust         = false;
    float   _exponential            = 0;
    bool    _accumulator            = false;
    bool    _deadband               = false;
    bool    _circleCorrection       = true;
    float   _axisFrequencyHz        = _defaultAxisFrequencyHz;
    float   _buttonFrequencyHz      = _defaultButtonFrequencyHz;
    Vehicle* _activeVehicle         = nullptr;
    // Held by the poll thread for one button / axis pass and by the main thread while it changes _activeVehicle, so the
    // thread never uses a vehicle that stopPolling() / startPolling() already let go of (it is deleted right after;
    // code review 7 #11). Recursive: a direct signal connection must not lock the thread out of its own pass.
    QMutex   _vehicleMutex          { QMutex::Recursive };
    int     _rcChannelCount         = 0;
    int     _rcChannelPwm[Vehicle::cMaxRcChannels];
    QSoundEffect* _rtlRepeatSound   = nullptr;
    QSoundEffect* _rtlStopSound     = nullptr;
    QTimer* _apmRtlBeepPendingTimer = nullptr;
    bool    _apmRtlRepeatBeepOn     = false;
    // Joystick asked for RTL; start repeat only after the vehicle is in RTL and armed.
    bool    _apmRtlBeepPendingEnter = false;
    // Joystick asked to leave RTL; play stop beep only after the mode actually leaves RTL.
    bool    _apmRtlBeepPendingExit  = false;

    bool    _pollingStartedForCalibration = false;
    bool    _gimbalAxisActive       = false;    ///< true while an analog gimbal axis is being deflected

    QString _name;
    bool    _calibrated;
    bool    _suppressConfigBackup = false;   // Don't overwrite the persistent XML backup with auto-applied defaults
    int     _axisCount;
    int     _buttonCount;
    int     _hatCount;
    int     _hatButtonCount;
    int     _axisVirtualButtonCount;
    int     _totalButtonCount;

    static int          _transmitterMode;
    int                 _rgFunctionAxis[maxFunction] = {};
    QElapsedTimer       _axisTime;

    QmlObjectListModel              _assignableButtonActions;
    QList<AssignedButtonAction*>    _buttonActionArray;
    QStringList                     _availableActionTitles;
    MultiVehicleManager*            _multiVehicleManager = nullptr;

    QList<JoystickMavCommand> _customMavCommands;

    static const float  _minAxisFrequencyHz;
    static const float  _maxAxisFrequencyHz;
    static const float  _minButtonFrequencyHz;
    static const float  _maxButtonFrequencyHz;

private:
    mutable QMutex  _blockedModesMutex;
    QVariantMap     _blockedFlightModes;
    QHash<QString, QElapsedTimer> _lastModeRefusal;   ///< per mode; under _blockedModesMutex (two threads)
    void            _emitFlightModeRefused(const QString& mode, const QString& reason);
    int _gimbalPitchHeld = 0;   ///< hold-to-move gimbal direction per axis (JoystickHelpers::gimbalHeldAfter)
    int _gimbalYawHeld   = 0;
    static constexpr int   _axisVirtualButtonStartAxis = 0;   ///< All axes can be mapped as virtual buttons (dials included)
    static constexpr float _axisVirtualButtonOnThreshold = 0.65f;
    static constexpr float _axisVirtualButtonOffThreshold = 0.45f;   ///< Hysteresis to avoid chatter
    static constexpr float _axisVirtualDialOnThreshold = 0.12f;      ///< Position threshold for dial-like axes (centered norm)
    static constexpr float _axisVirtualDialOffThreshold = 0.06f;     ///< Release threshold for dial-like axes
    // Lower threshold so short dial movement (without full-range travel) is still detected.
    static constexpr float _axisVirtualMotionOnThreshold = 0.006f;   ///< Additional delta-based trigger for dial-like axes
    static constexpr int   _axisVirtualButtonHoldMs = 120;   ///< Keep dial-derived button down long enough for UI/action reliability
    // APM RTL button (e.g. EasyGripper H): enters or leaves RTL only after it is held this long; a short press does nothing
    static constexpr int   _apmRtlHoldMs = 2000;
    // Gimbal centre / down button (EasyGripper C3, user 2026-12-04): a press shorter than this centres the gimbal on
    // release, holding it this long points the gimbal straight down
    static constexpr int   _gimbalDownHoldMs = 3000;
    // EasyGripper emergency stop (user 2026-12-04, "Motor Start · Stop · Emergency Stop" sheet): Thermal (||) and Zoom In
    // (C2), pressed within _eStopComboPressWindowMs of each other and held together for _eStopComboHoldMs, send the
    // force disarm (Vehicle::emergencyStop, 21196), like the AVIATOR RC7 + RC15 combo of Argos_Stable4.4. The combo
    // is bound to the two physical keys, whatever actions they have.
    static constexpr int   _eStopComboHoldMs = 5000;
    static constexpr int   _eStopComboPressWindowMs = 2000;
    int     _easyGripperDialAxis[2] = { -1, -1 };   ///< EasyGripper pitch / yaw dial axes (set from the layout)
    int     _eStopComboButton[2]    = { -1, -1 };   ///< set once from the EasyGripper layout, before the thread starts
    qint64  _eStopComboDownMs[2]    = { 0, 0 };     ///< when each combo key went down (joystick thread only)
    bool    _eStopComboPrevDown[2]  = { false, false };
    bool    _eStopComboActive       = false;        ///< both held, counting down
    bool    _eStopComboDone         = false;        ///< stop sent for this hold (reset when both are released)
    bool    _eStopComboRefused      = false;        ///< pressed too far apart: no combo until both are released
    int     _eStopComboLastLeft     = -1;
    QElapsedTimer _eStopComboTime;
    QSet<int> _eStopSuppressed;                     ///< combo keys whose own action is skipped until they are released

    static const char*  _rgFunctionSettingsKey[maxFunction];

    static const char* _settingsGroup;
    static const char* _calibratedSettingsKey;
    static const char* _buttonActionNameKey;
    static const char* _buttonActionRepeatKey;
    static const char* _throttleModeSettingsKey;
    static const char* _negativeThrustSettingsKey;
    static const char* _exponentialSettingsKey;
    static const char* _accumulatorSettingsKey;
    static const char* _deadbandSettingsKey;
    static const char* _circleCorrectionSettingsKey;
    static const char* _axisFrequencySettingsKey;
    static const char* _buttonFrequencySettingsKey;
    static const char* _txModeSettingsKey;
    static const char* _fixedWingTXModeSettingsKey;
    static const char* _multiRotorTXModeSettingsKey;
    static const char* _roverTXModeSettingsKey;
    static const char* _vtolTXModeSettingsKey;
    static const char* _submarineTXModeSettingsKey;

    static const char* _buttonActionNone;
    static const char* _buttonActionArm;
    static const char* _buttonActionDisarm;
    static const char* _buttonActionToggleArm;
    static const char* _buttonActionVTOLFixedWing;
    static const char* _buttonActionVTOLMultiRotor;
    static const char* _buttonActionStepZoomIn;
    static const char* _buttonActionStepZoomOut;
    static const char* _buttonActionContinuousZoomIn;
    static const char* _buttonActionContinuousZoomOut;
    static const char* _buttonActionNextStream;
    static const char* _buttonActionPreviousStream;
    static const char* _buttonActionNextCamera;
    static const char* _buttonActionPreviousCamera;
    static const char* _buttonActionTriggerCamera;
    static const char* _buttonActionStartVideoRecord;
    static const char* _buttonActionStopVideoRecord;
    static const char* _buttonActionToggleVideoRecord;
    static const char* _buttonActionThermalMode;
    static const char* _buttonActionThermalZoom;
    static const char* _buttonActionGimbalDown;
    static const char* _buttonActionGimbalUp;
    static const char* _buttonActionGimbalLeft;
    static const char* _buttonActionGimbalRight;
    static const char* _buttonActionGimbalCenter;
    static const char* _buttonActionGimbalCenterDown;
    static const char* _buttonActionPosHoldGuided;
    static const char* _buttonActionGimbalYawLock;
    static const char* _buttonActionGimbalYawFollow;
    static const char* _buttonActionEmergencyStop;
    static const char* _buttonActionGripperGrab;
    static const char* _buttonActionGripperRelease;
    static const char* _buttonActionLandingGearDeploy;
    static const char* _buttonActionLandingGearRetract;

private slots:
    void _activeVehicleChanged(Vehicle* activeVehicle);
    void _vehicleCountChanged(int count);
    void _flightModesChanged();
    void _rcChannelsChanged(int channelCount, int pwmValues[Vehicle::cMaxRcChannels]);
    // APM joystick RTL is a second press, not a switch release. Leave RTL for the
    // flight-mode switch slot (FLTMODE_CH / MODE_CH PWM -> FLTMODEn / MODEn).
    void _handleApmRtlButton();
    // true only when a non-RTL flight-mode change was emitted.
    bool _exitApmRtlToFlightModeSwitch();
    bool _isApmRtlAction(const QString& action) const;
    bool _apmInRtl() const;
    void _startApmRtlRepeatBeep();
    void _playApmRtlStopBeep();
    void _silenceApmRtlBeep();
    void _clearApmRtlBeepPendingEnter();
    void _apmRtlBeepFlightModeChanged(const QString& flightMode);
    void _apmRtlBeepArmedChanged(bool armed);
};

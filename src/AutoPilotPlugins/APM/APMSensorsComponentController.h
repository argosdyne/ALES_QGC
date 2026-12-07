/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#pragma once

#include <QObject>
#include <QTimer>
#include <QPointer>
#include <QElapsedTimer>

#include "UASInterface.h"
#include "FactPanelController.h"
#include "QGCLoggingCategory.h"
#include "APMSensorsComponent.h"

Q_DECLARE_LOGGING_CATEGORY(APMSensorsComponentControllerLog)
Q_DECLARE_LOGGING_CATEGORY(APMSensorsComponentControllerVerboseLog)

/// Sensors Component MVC Controller for SensorsComponent.qml.
class APMSensorsComponentController : public FactPanelController
{
    Q_OBJECT
    
public:
    APMSensorsComponentController(void);
    ~APMSensorsComponentController();

    Q_PROPERTY(QQuickItem* statusLog                        MEMBER _statusLog)
    Q_PROPERTY(QQuickItem* progressBar                      MEMBER _progressBar)
    
    Q_PROPERTY(QQuickItem* nextButton                       MEMBER _nextButton)
    Q_PROPERTY(QQuickItem* cancelButton                     MEMBER _cancelButton)
    Q_PROPERTY(QQuickItem* orientationCalAreaHelpText       MEMBER _orientationCalAreaHelpText)

    Q_PROPERTY(bool compassSetupNeeded                      READ compassSetupNeeded                         NOTIFY setupNeededChanged)
    Q_PROPERTY(bool accelSetupNeeded                        READ accelSetupNeeded                           NOTIFY setupNeededChanged)

    Q_PROPERTY(bool showOrientationCalArea                  MEMBER _showOrientationCalArea                  NOTIFY showOrientationCalAreaChanged)
    
    Q_PROPERTY(bool orientationCalDownSideDone              MEMBER _orientationCalDownSideDone              NOTIFY orientationCalSidesDoneChanged)
    Q_PROPERTY(bool orientationCalUpsideDownSideDone        MEMBER _orientationCalUpsideDownSideDone        NOTIFY orientationCalSidesDoneChanged)
    Q_PROPERTY(bool orientationCalLeftSideDone              MEMBER _orientationCalLeftSideDone              NOTIFY orientationCalSidesDoneChanged)
    Q_PROPERTY(bool orientationCalRightSideDone             MEMBER _orientationCalRightSideDone             NOTIFY orientationCalSidesDoneChanged)
    Q_PROPERTY(bool orientationCalNoseDownSideDone          MEMBER _orientationCalNoseDownSideDone          NOTIFY orientationCalSidesDoneChanged)
    Q_PROPERTY(bool orientationCalTailDownSideDone          MEMBER _orientationCalTailDownSideDone          NOTIFY orientationCalSidesDoneChanged)
    
    Q_PROPERTY(bool orientationCalDownSideVisible           MEMBER _orientationCalDownSideVisible           NOTIFY orientationCalSidesVisibleChanged)
    Q_PROPERTY(bool orientationCalUpsideDownSideVisible     MEMBER _orientationCalUpsideDownSideVisible     NOTIFY orientationCalSidesVisibleChanged)
    Q_PROPERTY(bool orientationCalLeftSideVisible           MEMBER _orientationCalLeftSideVisible           NOTIFY orientationCalSidesVisibleChanged)
    Q_PROPERTY(bool orientationCalRightSideVisible          MEMBER _orientationCalRightSideVisible          NOTIFY orientationCalSidesVisibleChanged)
    Q_PROPERTY(bool orientationCalNoseDownSideVisible       MEMBER _orientationCalNoseDownSideVisible       NOTIFY orientationCalSidesVisibleChanged)
    Q_PROPERTY(bool orientationCalTailDownSideVisible       MEMBER _orientationCalTailDownSideVisible       NOTIFY orientationCalSidesVisibleChanged)
    
    Q_PROPERTY(bool orientationCalDownSideInProgress        MEMBER _orientationCalDownSideInProgress        NOTIFY orientationCalSidesInProgressChanged)
    Q_PROPERTY(bool orientationCalUpsideDownSideInProgress  MEMBER _orientationCalUpsideDownSideInProgress  NOTIFY orientationCalSidesInProgressChanged)
    Q_PROPERTY(bool orientationCalLeftSideInProgress        MEMBER _orientationCalLeftSideInProgress        NOTIFY orientationCalSidesInProgressChanged)
    Q_PROPERTY(bool orientationCalRightSideInProgress       MEMBER _orientationCalRightSideInProgress       NOTIFY orientationCalSidesInProgressChanged)
    Q_PROPERTY(bool orientationCalNoseDownSideInProgress    MEMBER _orientationCalNoseDownSideInProgress    NOTIFY orientationCalSidesInProgressChanged)
    Q_PROPERTY(bool orientationCalTailDownSideInProgress    MEMBER _orientationCalTailDownSideInProgress    NOTIFY orientationCalSidesInProgressChanged)
    
    Q_PROPERTY(bool orientationCalDownSideRotate            MEMBER _orientationCalDownSideRotate            NOTIFY orientationCalSidesRotateChanged)
    Q_PROPERTY(bool orientationCalUpsideDownSideRotate      MEMBER _orientationCalUpsideDownSideRotate      NOTIFY orientationCalSidesRotateChanged)
    Q_PROPERTY(bool orientationCalLeftSideRotate            MEMBER _orientationCalLeftSideRotate            NOTIFY orientationCalSidesRotateChanged)
    Q_PROPERTY(bool orientationCalRightSideRotate           MEMBER _orientationCalRightSideRotate           NOTIFY orientationCalSidesRotateChanged)
    Q_PROPERTY(bool orientationCalNoseDownSideRotate        MEMBER _orientationCalNoseDownSideRotate        NOTIFY orientationCalSidesRotateChanged)
    Q_PROPERTY(bool orientationCalTailDownSideRotate        MEMBER _orientationCalTailDownSideRotate        NOTIFY orientationCalSidesRotateChanged)
    
    Q_PROPERTY(bool waitingForCancel                        MEMBER _waitingForCancel                        NOTIFY waitingForCancelChanged)

    // CompassMot live values (COMPASSMOT_STATUS; ArduPilot reports compass 1 only). -1 = nothing received yet.
    Q_PROPERTY(double compassMotThrottle                    MEMBER _compassMotThrottle                      NOTIFY compassMotStatusChanged)
    Q_PROPERTY(double compassMotCurrent                     MEMBER _compassMotCurrent                       NOTIFY compassMotStatusChanged)
    Q_PROPERTY(double compassMotInterference                MEMBER _compassMotInterference                  NOTIFY compassMotStatusChanged)

    Q_PROPERTY(bool compass1CalSucceeded                    READ compass1CalSucceeded                       NOTIFY compass1CalSucceededChanged)
    Q_PROPERTY(bool compass2CalSucceeded                    READ compass2CalSucceeded                       NOTIFY compass2CalSucceededChanged)
    Q_PROPERTY(bool compass3CalSucceeded                    READ compass3CalSucceeded                       NOTIFY compass3CalSucceededChanged)

    Q_PROPERTY(double compass1CalFitness                    READ compass1CalFitness                         NOTIFY compass1CalFitnessChanged)
    Q_PROPERTY(double compass2CalFitness                    READ compass2CalFitness                         NOTIFY compass2CalFitnessChanged)
    Q_PROPERTY(double compass3CalFitness                    READ compass3CalFitness                         NOTIFY compass3CalFitnessChanged)

    Q_INVOKABLE void calibrateCompass           (void);
    Q_INVOKABLE void calibrateAccel             (bool doSimpleAccelCal);
    Q_INVOKABLE void calibrateCompassNorth      (float lat, float lon, int mask);
    Q_INVOKABLE void calibrateGyro              (void);
    Q_INVOKABLE void calibrateMotorInterference (void);
    Q_INVOKABLE void levelHorizon               (void);
    Q_INVOKABLE void calibratePressure          (void);
    Q_INVOKABLE void cancelCalibration          (void);
    /// Simple UI S59: the page gives up or closes while a calibration runs. Ends it on the app side (link-loss check
    /// back on, compass fitness restored) without touching the page items; the drone may still finish on its own.
    Q_INVOKABLE void abortCalibration           (void);
    Q_INVOKABLE void nextClicked                (void);
    Q_INVOKABLE bool usingUDPLink               (void);

    bool compassSetupNeeded (void) const;
    bool accelSetupNeeded   (void) const;

    typedef enum {
        CalTypeAccel,
        CalTypeGyro,
        CalTypeOnboardCompass,
        CalTypeLevelHorizon,
        CalTypeCompassMot,
        CalTypePressure,
        CalTypeAccelFast,
        CalTypeNone
    } CalType_t;
    Q_ENUM(CalType_t)

    bool compass1CalSucceeded(void) const { return _rgCompassCalSucceeded[0]; }
    bool compass2CalSucceeded(void) const { return _rgCompassCalSucceeded[1]; }
    bool compass3CalSucceeded(void) const { return _rgCompassCalSucceeded[2]; }

    double compass1CalFitness(void) const { return _rgCompassCalFitness[0]; }
    double compass2CalFitness(void) const { return _rgCompassCalFitness[1]; }
    double compass3CalFitness(void) const { return _rgCompassCalFitness[2]; }

signals:
    void showGyroCalAreaChanged                 (void);
    void showOrientationCalAreaChanged          (void);
    void orientationCalSidesDoneChanged         (void);
    void orientationCalSidesVisibleChanged      (void);
    void orientationCalSidesInProgressChanged   (void);
    void orientationCalSidesRotateChanged       (void);
    void resetStatusTextArea                    (void);
    void waitingForCancelChanged                (void);
    void compassMotStatusChanged                (void);
    void setupNeededChanged                     (void);
    void calibrationComplete                    (CalType_t calType);
    void compass1CalSucceededChanged            (bool compass1CalSucceeded);
    void compass2CalSucceededChanged            (bool compass2CalSucceeded);
    void compass3CalSucceededChanged            (bool compass3CalSucceeded);
    void compass1CalFitnessChanged              (double compass1CalFitness);
    void compass2CalFitnessChanged              (double compass2CalFitness);
    void compass3CalFitnessChanged              (double compass3CalFitness);
    void setAllCalButtonsEnabled                (bool enabled);

private slots:
    void _handleUASTextMessage  (int uasId, int compId, int severity, QString text);
    void _mavlinkMessageReceived(LinkInterface* link, mavlink_message_t message);
    void _mavCommandResult      (int vehicleId, int component, int command, int result, bool noReponseFromVehicle);

private:
    void _startLogCalibration               (void);
    void _startVisualCalibration            (void);
    void _appendStatusLog                   (const QString& text);
    void _refreshParams                     (CalType_t calType);
    void _startAnswerTimeout                (void);
    void _vehicleAnswered                   (void);
    void _answerTimeout                     (void);
    void _sendMagCalProbe                   (void);
    void _magCalStartAnswered               (void);
    void _sendCalibrationAck                (void);
    void _compassMotStopTick                (void);
    void _hideAllCalAreas                   (void);
    void _resetInternalState                (void);
    void _handleCommandAck                  (mavlink_message_t& message);
    void _handleMagCalProgress              (mavlink_message_t& message);
    void _handleMagCalReport                (mavlink_message_t& message);
    void _handleCommandLong                 (mavlink_message_t& message);
    void _restorePreviousCompassCalFitness  (void);

    enum StopCalibrationCode {
        StopCalibrationSuccess,
        StopCalibrationSuccessShowLog,
        StopCalibrationFailed,
        StopCalibrationCancelled
    };
    void _stopCalibration(StopCalibrationCode code);
    
    void _updateAndEmitShowOrientationCalArea(bool show);

    APMSensorsComponent*    _sensorsComponent;
    QPointer<Vehicle>       _vehicleAlive;      ///< null once the Vehicle is deleted (the page may go after it)

    QQuickItem* _statusLog;
    QQuickItem* _progressBar;
    QQuickItem* _nextButton;
    QQuickItem* _cancelButton;
    QQuickItem* _orientationCalAreaHelpText;
    
    bool _showOrientationCalArea;
    
    CalType_t _calTypeInProgress;

    uint8_t _rgCompassCalProgress[3];
    bool    _rgCompassCalComplete[3];
    bool    _rgCompassCalSucceeded[3];
    float   _rgCompassCalFitness[3];

    bool _orientationCalDownSideDone;
    bool _orientationCalUpsideDownSideDone;
    bool _orientationCalLeftSideDone;
    bool _orientationCalRightSideDone;
    bool _orientationCalNoseDownSideDone;
    bool _orientationCalTailDownSideDone;
    
    bool _orientationCalDownSideVisible;
    bool _orientationCalUpsideDownSideVisible;
    bool _orientationCalLeftSideVisible;
    bool _orientationCalRightSideVisible;
    bool _orientationCalNoseDownSideVisible;
    bool _orientationCalTailDownSideVisible;
    
    bool _orientationCalDownSideInProgress;
    bool _orientationCalUpsideDownSideInProgress;
    bool _orientationCalLeftSideInProgress;
    bool _orientationCalRightSideInProgress;
    bool _orientationCalNoseDownSideInProgress;
    bool _orientationCalTailDownSideInProgress;
    
    bool _orientationCalDownSideRotate;
    bool _orientationCalUpsideDownSideRotate;
    bool _orientationCalLeftSideRotate;
    bool _orientationCalRightSideRotate;
    bool _orientationCalNoseDownSideRotate;
    bool _orientationCalTailDownSideRotate;
    
    bool _waitingForCancel;

    double _compassMotThrottle      = -1;   ///< percent
    double _compassMotCurrent       = -1;   ///< A
    double _compassMotInterference  = -1;   ///< percent

    bool _restoreCompassCalFitness;
    float _previousCompassCalFitness;

    // A calibration the vehicle refuses or never answers must end (it used to stay "in progress" for ever)
    QTimer  _answerTimer;                       ///< no first answer from the vehicle in time = failed
    bool    _magCalProbePending     = false;    ///< DO_CANCEL_MAG_CAL sent to find onboard compass calibration
    bool    _magCalStartPending     = false;    ///< DO_START_MAG_CAL sent, waiting for its result
    bool    _calStarted             = false;    ///< the vehicle accepted / answered: parameters may have changed
    // ArduPilot runs gyro, level, barometer and the gyro part of an accel start synchronously and answers only at
    // the end; its gyro calibration may take up to 30 s on a vehicle that is not still.
    static const int _answerTimeoutMsecs = 40000;

    // CompassMot "Stop and save": the drone keeps the motors running in CompassMot until it gets our COMMAND_ACK; a lost
    // ACK left it there while the page said "saved" (code review 7, pre-existing V16-b). The ACK is sent again until
    // the drone confirms the end.
    QTimer          _motStopTimer;
    int             _motStopTries           = 0;
    bool            _motStopping            = false;
    QElapsedTimer   _motLastStatus;                 ///< last COMPASSMOT_STATUS
    static const int _motStopIntervalMsecs  = 500;
    static const int _motStopMaxTries       = 12;   ///< 6 s
    static const char* _compassCalFitnessParam;
    
    static const int _supportedFirmwareCalVersion = 2;
};

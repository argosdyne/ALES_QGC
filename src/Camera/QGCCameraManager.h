/*!
 * @file
 *   @brief Camera Controller
 *   @author Gus Grubba <gus@auterion.com>
 *
 */

/// @file
/// @brief  MAVLink Camera API. Camera Manager.
/// @author Gus Grubba <gus@auterion.com>

#pragma once

#include "QGCApplication.h"
#include <QLoggingCategory>
#include "QmlObjectListModel.h"
#include "QGCCameraControl.h"

#include <QObject>
#include <QTimer>

Q_DECLARE_LOGGING_CATEGORY(CameraManagerLog)

class Joystick;
class CodevCameraControl;
class QNetworkAccessManager;
class QTcpServer;
class QTcpSocket;

//-----------------------------------------------------------------------------
/// Camera Manager
class QGCCameraManager : public QObject
{
    Q_OBJECT
public:
    QGCCameraManager(Vehicle* vehicle);
    virtual ~QGCCameraManager();

    Q_PROPERTY(QmlObjectListModel*  cameras                 READ cameras                                        NOTIFY camerasChanged)
    Q_PROPERTY(QStringList          cameraLabels            READ cameraLabels                                   NOTIFY cameraLabelsChanged)
    Q_PROPERTY(QGCCameraControl*    currentCameraInstance   READ currentCameraInstance                          NOTIFY currentCameraChanged)
    Q_PROPERTY(int                  currentCamera           READ currentCamera      WRITE  setCurrentCamera     NOTIFY currentCameraChanged)

    //-- Return a list of cameras provided by this vehicle
    virtual QmlObjectListModel* cameras             () { return &_cameras; }
    //-- Camera names to show the user (for selection)
    virtual QStringList         cameraLabels        () { return _cameraLabels; }
    //-- Current selected camera
    virtual int                 currentCamera       () { return _currentCamera; }
    virtual QGCCameraControl*   currentCameraInstance();
    //-- Set current camera
    virtual void                setCurrentCamera    (int sel);
    //-- Current stream
    virtual QGCVideoStreamInfo* currentStreamInstance();
    //-- Current thermal stream
    virtual QGCVideoStreamInfo* thermalStreamInstance();

signals:
    void    camerasChanged          ();
    void    cameraLabelsChanged     ();
    void    currentCameraChanged    ();
    void    streamChanged           ();

public slots:
    void    handleAviatorRCChannelValues(const quint16* channels, int count);
    void    filterAviatorRcChannels(quint16* channels, int count);

protected slots:
    virtual void    _vehicleReady           (bool ready);
    virtual void    _mavlinkMessageReceived (const mavlink_message_t& message, LinkInterface* link);
    virtual void    _newCameraDefinitionHttpConnection();
    virtual void    _handleCameraDefinitionHttpRequest();
    virtual void    _activeJoystickChanged  (Joystick* joystick);
    virtual void    _stepZoom               (int direction);
    virtual void    _startZoom              (int direction);
    virtual void    _stopZoom               ();
    virtual void    _stepCamera             (int direction);
    virtual void    _stepStream             (int direction);
    virtual void    _cameraTimeout          ();
    virtual void    _triggerCamera          ();
    virtual void    _startVideoRecording    ();
    virtual void    _stopVideoRecording     ();
    virtual void    _toggleVideoRecording   ();
    virtual void    _thermalMode            ();
    virtual void    _thermalZoom            ();
    virtual void    _joystickGimbalPitchStep(int direction);
    virtual void    _joystickGimbalYawStep  (int direction);
    virtual void    _joystickCenterGimbal   ();
    virtual void    _joystickPointGimbalDown();
    virtual void    _gimbalHoldTimerTick    ();


protected:
    CodevCameraControl* _codevCameraInstance();
    virtual QGCCameraControl* _findCamera   (int id);
    virtual void    _requestCameraInfo      (int compID, int tryCount, LinkInterface* link);
    virtual void    _handleHeartbeat        (const mavlink_message_t& message, LinkInterface* link);
    virtual void    _handleCameraInfo       (const mavlink_message_t& message, LinkInterface* link);
    virtual void    _handleStorageInfo      (const mavlink_message_t& message);
    virtual void    _handleCameraSettings   (const mavlink_message_t& message, LinkInterface* link);
    virtual void    _handleParamAck         (const mavlink_message_t& message);
    virtual void    _handleParamValue       (const mavlink_message_t& message);
    virtual void    _handleCaptureStatus    (const mavlink_message_t& message);
    virtual void    _handleVideoStreamInfo  (const mavlink_message_t& message);
    virtual void    _handleVideoStreamStatus(const mavlink_message_t& message);
    virtual void    _handleBatteryStatus    (const mavlink_message_t& message);
    virtual void    _handleTrackingImageStatus(const mavlink_message_t& message);
    virtual void    _handleTrackingGeoStatus(const mavlink_message_t& message);
    virtual void    _handleRCChannels       (const mavlink_message_t& message);
    virtual void    _handleCommandAck       (const mavlink_message_t& message);
    virtual void    _handleImageCaptured    (const mavlink_message_t& message);
    virtual void    _addCameraControlToLists(QGCCameraControl* cameraControl);
    virtual void    _removeCameraControlFromLists(QGCCameraControl* cameraControl);
    virtual QGCCameraControl* _createCameraControlFromSettingsFallback(int compID, LinkInterface* link);
    virtual bool    _injectSynthesizedCameraInformation(int compID, LinkInterface* link, const char* reason);
    virtual bool    _ensureCameraDefinitionHttpServer();
    virtual QString _cameraDefinitionLocalUrl(int compID) const;
    virtual QString _cameraDefinitionUpstreamUrl(int compID) const;
    virtual void    _replyCameraDefinitionHttp(QTcpSocket* socket, int statusCode, const QByteArray& body, const QByteArray& contentType) const;

protected:

    class CameraStruct : public QObject {
    public:
        CameraStruct(QObject* parent, uint8_t compID_);
        QElapsedTimer lastHeartbeat;
        bool    infoReceived = false;
        bool    cameraCreated = false;
        bool    fallbackCreated = false;
        bool    gaveUp       = false;
        int     tryCount     = 0;
        uint8_t compID       = 0;
        // Vendor/model as reported over MAVLink. The camera control's
        // vendor()/modelName() may be overwritten by the definition XML
        // (Nurlmch R3 -> Codev_R3_023.xml), so they cannot identify the camera.
        bool    reportedInfoValid = false;  // separate flag: vendor may be empty
        QString reportedVendor;
        QString reportedModel;

        void setReported(const QString& vendor, const QString& model) {
            reportedInfoValid = true;
            reportedVendor    = vendor;
            reportedModel     = model;
        }
        bool isSameReported(const QString& vendor, const QString& model) const {
            return !fallbackCreated && reportedInfoValid &&
                   reportedVendor.compare(vendor, Qt::CaseInsensitive) == 0 &&
                   reportedModel.compare(model, Qt::CaseInsensitive) == 0;
        }
    };

    Vehicle*            _vehicle            = nullptr;
    Joystick*           _activeJoystick     = nullptr;
    bool                _vehicleReadyState  = false;
    int                 _currentTask        = 0;
    QmlObjectListModel  _cameras;
    QStringList         _cameraLabels;
    int                 _currentCamera      = 0;
    QElapsedTimer       _lastZoomChange;
    QElapsedTimer       _lastCameraChange;
    QTimer              _cameraTimer;
    // Emulates hold-to-move for the GimbalController fallback path (no native hold model):
    // keep stepping while a direction is held, stop on release.
    QTimer              _gimbalHoldTimer;
    int                 _gimbalHoldPitchDir = 0;
    int                 _gimbalHoldYawDir   = 0;
    QMap<QString, CameraStruct*> _cameraInfoRequest;
    QTcpServer*         _cameraDefinitionHttpServer = nullptr;
    QNetworkAccessManager* _cameraDefinitionNetworkManager = nullptr;
    quint16             _cameraDefinitionHttpPort = 0;
};

/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#ifndef RallyPointController_H
#define RallyPointController_H

#include "PlanElementController.h"
#include "RallyPointManager.h"
#include "Vehicle.h"
#include "MultiVehicleManager.h"
#include "QGCLoggingCategory.h"
#include "QmlObjectListModel.h"

Q_DECLARE_LOGGING_CATEGORY(RallyPointControllerLog)

class GeoFenceManager;

class RallyPointController : public PlanElementController
{
    Q_OBJECT
    
public:
    RallyPointController(PlanMasterController* masterController, QObject* parent = nullptr);
    ~RallyPointController();
    
    Q_PROPERTY(QmlObjectListModel*  points                  READ points                                             CONSTANT)
    Q_PROPERTY(QString              editorQml               READ editorQml                                          CONSTANT)
    Q_PROPERTY(QObject*             currentRallyPoint       READ currentRallyPoint      WRITE setCurrentRallyPoint  NOTIFY currentRallyPointChanged)
    /// AQGC: the last rally upload / clear to the vehicle failed: the app's copy is not confirmed (PlanManager)
    Q_PROPERTY(bool                 copyNotConfirmed        READ copyNotConfirmed                                   NOTIFY copyNotConfirmedChanged)

    Q_INVOKABLE void addPoint       (QGeoCoordinate point);
    /// AQGC Simple UI: the last rally read from the drone ended without an error (a failed read loads no points)
    Q_INVOKABLE bool lastLoadSucceeded(void) const;
    /// AQGC Simple UI: number of drone reads that ended (PlanManager::readSerial)
    Q_INVOKABLE int lastLoadSerial(void) const;
    bool copyNotConfirmed(void) const;
    /// AQGC: S121 "Read again": read the vehicle's list for the Fly view only (PlanManager::loadFromVehicleFlyViewOnly)
    Q_INVOKABLE void readVehicleCopy(void);
    Q_INVOKABLE void removePoint    (QObject* rallyPoint);

    void start                      (bool flyView) final;
    bool supported                  (void) const final;
    void save                       (QJsonObject& json) final;
    bool load                       (const QJsonObject& json, QString& errorString) final;
    void loadFromVehicle            (void) final;
    void sendToVehicle              (void) final;
    void removeAll                  (void) final;
    void removeAllFromVehicle       (void) final;
    bool syncInProgress             (void) const final;
    bool dirty                      (void) const final { return _dirty; }
    void setDirty                   (bool dirty) final;
    bool containsItems              (void) const final;
    bool showPlanFromManagerVehicle (void) final;

    QmlObjectListModel* points                  (void) { return &_points; }
    QString             editorQml               (void) const;
    QObject*            currentRallyPoint       (void) const { return _currentRallyPoint; }

    void setCurrentRallyPoint   (QObject* rallyPoint);
    bool isEmpty                (void) const;

signals:
    void currentRallyPointChanged(QObject* rallyPoint);
    void copyNotConfirmedChanged(bool notConfirmed);
    void loadComplete(void);

private slots:
    void _managerLoadComplete       (void);
    void _managerSendComplete       (bool error);
    void _managerRemoveAllComplete  (bool error);
    void _setFirstPointCurrent      (void);
    void _updateContainsItems       (void);
    void _managerVehicleChanged     (Vehicle* managerVehicle);
    void _connectPoints             (void);
    void _pointChanged              (void);

private:
    Vehicle*            _managerVehicle =       nullptr;
    RallyPointManager*  _rallyPointManager =    nullptr;
    bool                _dirty =                false;
    bool                _ownSend =              false;  ///< this controller's sendToVehicle is running
    QmlObjectListModel  _points;
    QObject*            _currentRallyPoint =    nullptr;
    bool                _itemsRequested =       false;

    static const int    _jsonCurrentVersion = 2;
    static const char*  _jsonFileTypeValue;
    static const char*  _jsonPointsKey;
};

#endif

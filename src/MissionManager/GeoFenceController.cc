/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/


/// @file
///     @author Don Gagne <don@thegagnes.com>

#include "GeoFenceController.h"
#include "Vehicle.h"
#include "FirmwarePlugin.h"
#include "MAVLinkProtocol.h"
#include "QGCApplication.h"
#include "ParameterManager.h"
#include "JsonHelper.h"
#include "QGCQGeoCoordinate.h"
#include "AppSettings.h"
#include "PlanMasterController.h"
#include "SettingsManager.h"
#include "AppSettings.h"

#include <QJsonDocument>
#include <QJsonArray>
#include <QSettings>

QGC_LOGGING_CATEGORY(GeoFenceControllerLog, "GeoFenceControllerLog")

QMap<QString, FactMetaData*> GeoFenceController::_metaDataMap;

const char* GeoFenceController::_jsonFileTypeValue =        "GeoFence";
const char* GeoFenceController::_jsonBreachReturnKey =      "breachReturn";
const char* GeoFenceController::_jsonPolygonsKey =          "polygons";
const char* GeoFenceController::_jsonCirclesKey =           "circles";

const char* GeoFenceController::_breachReturnAltitudeFactName = "Altitude";

const char* GeoFenceController::_px4ParamCircularFence =    "GF_MAX_HOR_DIST";
const char* GeoFenceController::_apmParamCircularFenceRadius =    "FENCE_RADIUS";
const char* GeoFenceController::_apmParamCircularFenceEnabled =    "FENCE_ENABLE";
const char* GeoFenceController::_apmParamCircularFenceType =    "FENCE_TYPE";
const char* GeoFenceController::_px4ParamVerticalFence =    "GF_MAX_VER_DIST";
const char* GeoFenceController::_apmParamFenceAltMax =      "FENCE_ALT_MAX";
const char* GeoFenceController::_apmParamFenceAltMin =      "FENCE_ALT_MIN";
const char* GeoFenceController::_apmParamFenceMargin =      "FENCE_MARGIN";

GeoFenceController::GeoFenceController(PlanMasterController* masterController, QObject* parent)
    : PlanElementController         (masterController, parent)
    , _managerVehicle               (masterController->managerVehicle())
    , _geoFenceManager              (masterController->managerVehicle()->geoFenceManager())
    , _breachReturnAltitudeFact     (0, _breachReturnAltitudeFactName, FactMetaData::valueTypeDouble)
    , _breachReturnDefaultAltitude  (qgcApp()->toolbox()->settingsManager()->appSettings()->defaultMissionItemAltitude()->rawValue().toDouble())
{
    _loadCvSettings();

    if (_metaDataMap.isEmpty()) {
        _metaDataMap = FactMetaData::createMapFromJsonFile(QStringLiteral(":/json/BreachReturn.FactMetaData.json"), nullptr /* metaDataParent */);
    }

    _breachReturnAltitudeFact.setMetaData(_metaDataMap[_breachReturnAltitudeFactName]);
    _breachReturnAltitudeFact.setRawValue(_breachReturnDefaultAltitude);

    connect(&_polygons, &QmlObjectListModel::countChanged, this, &GeoFenceController::_updateContainsItems);
    connect(&_circles,  &QmlObjectListModel::countChanged, this, &GeoFenceController::_updateContainsItems);

    connect(this,                       &GeoFenceController::breachReturnPointChanged,  this, &GeoFenceController::_setDirty);
    connect(&_breachReturnAltitudeFact, &Fact::rawValueChanged,                         this, &GeoFenceController::_setDirty);
    connect(&_polygons,                 &QmlObjectListModel::dirtyChanged,              this, &GeoFenceController::_setDirty);
    connect(&_circles,                  &QmlObjectListModel::dirtyChanged,              this, &GeoFenceController::_setDirty);
}

void GeoFenceController::_loadCvSettings(void)
{
    QSettings settings;
    settings.beginGroup(QStringLiteral("ContingencyVolume"));
    _cvMaxSpeed = settings.value(QStringLiteral("maxSpeed"), _cvMaxSpeed).toDouble();
    _cvLatency = settings.value(QStringLiteral("latency"), _cvLatency).toDouble();
    _cvManeuverTime = settings.value(QStringLiteral("maneuverTime"), _cvManeuverTime).toDouble();
    _cvWindSpeed = settings.value(QStringLiteral("windSpeed"), _cvWindSpeed).toDouble();
    _cvPositionError = settings.value(QStringLiteral("positionError"), _cvPositionError).toDouble();
    settings.endGroup();
}

void GeoFenceController::_saveCvSettings(void)
{
    QSettings settings;
    settings.beginGroup(QStringLiteral("ContingencyVolume"));
    settings.setValue(QStringLiteral("maxSpeed"), _cvMaxSpeed);
    settings.setValue(QStringLiteral("latency"), _cvLatency);
    settings.setValue(QStringLiteral("maneuverTime"), _cvManeuverTime);
    settings.setValue(QStringLiteral("windSpeed"), _cvWindSpeed);
    settings.setValue(QStringLiteral("positionError"), _cvPositionError);
    settings.endGroup();
}

void GeoFenceController::setCvMaxSpeed(double value)
{
    if (qFuzzyCompare(_cvMaxSpeed, value)) {
        return;
    }
    _cvMaxSpeed = qMax(0.0, value);
    _saveCvSettings();
    emit cvParamsChanged();
}

void GeoFenceController::setCvLatency(double value)
{
    if (qFuzzyCompare(_cvLatency, value)) {
        return;
    }
    _cvLatency = qMax(0.0, value);
    _saveCvSettings();
    emit cvParamsChanged();
}

void GeoFenceController::setCvManeuverTime(double value)
{
    if (qFuzzyCompare(_cvManeuverTime, value)) {
        return;
    }
    _cvManeuverTime = qMax(0.0, value);
    _saveCvSettings();
    emit cvParamsChanged();
}

void GeoFenceController::setCvWindSpeed(double value)
{
    if (qFuzzyCompare(_cvWindSpeed, value)) {
        return;
    }
    _cvWindSpeed = qMax(0.0, value);
    _saveCvSettings();
    emit cvParamsChanged();
}

void GeoFenceController::setCvPositionError(double value)
{
    if (qFuzzyCompare(_cvPositionError, value)) {
        return;
    }
    _cvPositionError = qMax(0.0, value);
    _saveCvSettings();
    emit cvParamsChanged();
}

GeoFenceController::~GeoFenceController()
{

}

void GeoFenceController::start(bool flyView)
{
    qCDebug(GeoFenceControllerLog) << "start flyView" << flyView;

    _managerVehicleChanged(_masterController->managerVehicle());
    connect(_masterController, &PlanMasterController::managerVehicleChanged, this, &GeoFenceController::_managerVehicleChanged);

    PlanElementController::start(flyView);
    _init();
}

void GeoFenceController::_init(void)
{

}

void GeoFenceController::setBreachReturnPoint(const QGeoCoordinate& breachReturnPoint)
{
    if (_breachReturnPoint != breachReturnPoint) {
        _breachReturnPoint = breachReturnPoint;
        setDirty(true);
        emit breachReturnPointChanged(breachReturnPoint);
    }
}

void GeoFenceController::_managerVehicleChanged(Vehicle* managerVehicle)
{
    _ownSend = false;   // a send to the vehicle before never reports here
    if (_managerVehicle) {
        _geoFenceManager->disconnect(this);
        _managerVehicle->disconnect(this);
        _managerVehicle->parameterManager()->disconnect(this);
        _managerVehicle = nullptr;
        _geoFenceManager = nullptr;
    }

    _managerVehicle = managerVehicle;
    if (!_managerVehicle) {
        qWarning() << "GeoFenceController::managerVehicleChanged managerVehicle=nullptr";
        return;
    }

    _geoFenceManager = _managerVehicle->geoFenceManager();
    _fenceLoaded = false;
    emit fenceLoadedChanged(false);
    connect(_geoFenceManager, &GeoFenceManager::loadComplete,                   this, &GeoFenceController::_managerLoadComplete);
    connect(_geoFenceManager, &GeoFenceManager::sendComplete,                   this, &GeoFenceController::_managerSendComplete);
    connect(_geoFenceManager, &GeoFenceManager::removeAllComplete,              this, &GeoFenceController::_managerRemoveAllComplete);
    connect(_geoFenceManager, &GeoFenceManager::inProgressChanged,              this, &GeoFenceController::syncInProgressChanged);
    connect(_geoFenceManager, &GeoFenceManager::copyNotConfirmedChanged,        this, &GeoFenceController::copyNotConfirmedChanged);
    emit copyNotConfirmedChanged(copyNotConfirmed());

    //-- GeoFenceController::supported() tests both the capability bit AND the protocol version.
    connect(_managerVehicle,  &Vehicle::capabilityBitsChanged,                  this, &GeoFenceController::supportedChanged);
    connect(_managerVehicle,  &Vehicle::requestProtocolVersion,                 this, &GeoFenceController::supportedChanged);

    connect(_managerVehicle->parameterManager(), &ParameterManager::parametersReadyChanged, this, &GeoFenceController::_parametersReady);
    connect(_managerVehicle->parameterManager(), &ParameterManager::missingParametersChanged, this, [this](bool){ _updateFenceParamsMissing(); });
    _parametersReady();

    emit supportedChanged(supported());
}

bool GeoFenceController::load(const QJsonObject& json, QString& errorString)
{
    removeAll();

    errorString.clear();

    if (!json.contains(JsonHelper::jsonVersionKey) ||
            (json.contains(JsonHelper::jsonVersionKey) && json[JsonHelper::jsonVersionKey].toInt() == 1)) {
        // We just ignore old version 1 or prior data
        return true;
    }

    QList<JsonHelper::KeyValidateInfo> keyInfoList = {
        { JsonHelper::jsonVersionKey,   QJsonValue::Double, true },
        { _jsonCirclesKey,              QJsonValue::Array,  true },
        { _jsonPolygonsKey,             QJsonValue::Array,  true },
        { _jsonBreachReturnKey,         QJsonValue::Array,  false },
    };
    if (!JsonHelper::validateKeys(json, keyInfoList, errorString)) {
        return false;
    }

    if (json[JsonHelper::jsonVersionKey].toInt() != _jsonCurrentVersion) {
        errorString = tr("GeoFence supports version %1").arg(_jsonCurrentVersion);
        return false;
    }

    QJsonArray jsonPolygonArray = json[_jsonPolygonsKey].toArray();
    for (const QJsonValue jsonPolygonValue: jsonPolygonArray) {
        if (jsonPolygonValue.type() != QJsonValue::Object) {
            errorString = tr("GeoFence polygon not stored as object");
            return false;
        }

        QGCFencePolygon* fencePolygon = new QGCFencePolygon(false /* inclusion */, this /* parent */);
        if (!fencePolygon->loadFromJson(jsonPolygonValue.toObject(), true /* required */, errorString)) {
            return false;
        }
        _polygons.append(fencePolygon);
    }

    QJsonArray jsonCircleArray = json[_jsonCirclesKey].toArray();
    for (const QJsonValue jsonCircleValue: jsonCircleArray) {
        if (jsonCircleValue.type() != QJsonValue::Object) {
            errorString = tr("GeoFence circle not stored as object");
            return false;
        }

        QGCFenceCircle* fenceCircle = new QGCFenceCircle(this /* parent */);
        if (!fenceCircle->loadFromJson(jsonCircleValue.toObject(), errorString)) {
            return false;
        }
        _circles.append(fenceCircle);
    }

    if (json.contains(_jsonBreachReturnKey)) {
        if (!JsonHelper::loadGeoCoordinate(json[_jsonBreachReturnKey], true /* altitudeRequred */, _breachReturnPoint, errorString)) {
            return false;
        }
        _breachReturnAltitudeFact.setRawValue(_breachReturnPoint.altitude());
    } else {
        _breachReturnPoint = QGeoCoordinate();
        _breachReturnAltitudeFact.setRawValue(_breachReturnDefaultAltitude);
    }
    emit breachReturnPointChanged(_breachReturnPoint);

    setDirty(false);

    return true;
}

void GeoFenceController::save(QJsonObject& json)
{
    json[JsonHelper::jsonVersionKey] = _jsonCurrentVersion;

    QJsonArray jsonPolygonArray;
    for (int i=0; i<_polygons.count(); i++) {
        QJsonObject jsonPolygon;
        QGCFencePolygon* fencePolygon = _polygons.value<QGCFencePolygon*>(i);
        fencePolygon->saveToJson(jsonPolygon);
        jsonPolygonArray.append(jsonPolygon);
    }
    json[_jsonPolygonsKey] = jsonPolygonArray;

    QJsonArray jsonCircleArray;
    for (int i=0; i<_circles.count(); i++) {
        QJsonObject jsonCircle;
        QGCFenceCircle* fenceCircle = _circles.value<QGCFenceCircle*>(i);
        fenceCircle->saveToJson(jsonCircle);
        jsonCircleArray.append(jsonCircle);
    }
    json[_jsonCirclesKey] = jsonCircleArray;

    if (_breachReturnPoint.isValid()) {
        QJsonValue jsonCoordinate;

        _breachReturnPoint.setAltitude(_breachReturnAltitudeFact.rawValue().toDouble());
        JsonHelper::saveGeoCoordinate(_breachReturnPoint, true /* writeAltitude */, jsonCoordinate);
        json[_jsonBreachReturnKey] = jsonCoordinate;
    }
}

void GeoFenceController::removeAll(void)
{    
    setBreachReturnPoint(QGeoCoordinate());
    _polygons.clearAndDeleteContents();
    _circles.clearAndDeleteContents();
}

void GeoFenceController::removeAllFromVehicle(void)
{
    if (_masterController->offline()) {
        qCWarning(GeoFenceControllerLog) << "GeoFenceController::removeAllFromVehicle called while offline";
    } else if (syncInProgress()) {
        qCWarning(GeoFenceControllerLog) << "GeoFenceController::removeAllFromVehicle called while syncInProgress";
    } else {
        _geoFenceManager->removeAll();
    }
}

void GeoFenceController::loadFromVehicle(void)
{
    if (_masterController->offline()) {
        qCWarning(GeoFenceControllerLog) << "GeoFenceController::loadFromVehicle called while offline";
    } else if (syncInProgress()) {
        qCWarning(GeoFenceControllerLog) << "GeoFenceController::loadFromVehicle called while syncInProgress";
    } else {
        _itemsRequested = true;
        _geoFenceManager->loadFromVehicle();
    }
}

void GeoFenceController::sendToVehicle(void)
{
    if (_masterController->offline()) {
        qCWarning(GeoFenceControllerLog) << "GeoFenceController::sendToVehicle called while offline";
    } else if (syncInProgress()) {
        qCWarning(GeoFenceControllerLog) << "GeoFenceController::sendToVehicle called while syncInProgress";
    } else {
        qCDebug(GeoFenceControllerLog) << "GeoFenceController::sendToVehicle";
        // Before the send, as RallyPointController does: a fence the manager refuses at once can end the whole plan
        // send in this call, and the dirty flag a failed send sets again must not be cleared after it.
        setDirty(false);
        _ownSend = true;
        _geoFenceManager->sendToVehicle(_breachReturnPoint, _polygons, _circles);
    }
}

bool GeoFenceController::syncInProgress(void) const
{
    return _geoFenceManager->inProgress();
}

bool GeoFenceController::dirty(void) const
{
    return _dirty;
}


void GeoFenceController::setDirty(bool dirty)
{
    if (dirty != _dirty) {
        _dirty = dirty;
        if (!dirty) {
            for (int i=0; i<_polygons.count(); i++) {
                QGCFencePolygon* polygon = _polygons.value<QGCFencePolygon*>(i);
                polygon->setDirty(false);
            }
            for (int i=0; i<_circles.count(); i++) {
                QGCFenceCircle* circle = _circles.value<QGCFenceCircle*>(i);
                circle->setDirty(false);
            }
        }
        emit dirtyChanged(dirty);
    }
}

void GeoFenceController::_polygonDirtyChanged(bool dirty)
{
    if (dirty) {
        setDirty(true);
    }
}

void GeoFenceController::_setDirty(void)
{
    setDirty(true);
}

void GeoFenceController::_setFenceFromManager(const QList<QGCFencePolygon>& polygons,
                                              const QList<QGCFenceCircle>&  circles)
{
    _polygons.clearAndDeleteContents();
    _circles.clearAndDeleteContents();

    for (int i=0; i<polygons.count(); i++) {
        _polygons.append(new QGCFencePolygon(polygons[i], this));
    }

    for (int i=0; i<circles.count(); i++) {
        _circles.append(new QGCFenceCircle(circles[i], this));
    }

    setDirty(false);
}

void GeoFenceController::_setReturnPointFromManager(QGeoCoordinate breachReturnPoint)
{
    _breachReturnPoint = breachReturnPoint;
    emit breachReturnPointChanged(_breachReturnPoint);
    if (_breachReturnPoint.isValid()) {
        _breachReturnAltitudeFact.setRawValue(_breachReturnPoint.altitude());
    } else {
        _breachReturnAltitudeFact.setRawValue(_breachReturnDefaultAltitude);
    }
}

void GeoFenceController::_managerLoadComplete(void)
{
    if (!_fenceLoaded) {
        _fenceLoaded = true;
        emit fenceLoadedChanged(true);
    }

    // Fly view always reloads on _loadComplete
    // Plan view only reloads if:
    //  - Load was specifically requested
    //  - There is no current Plan (AQGC: not on a Fly-view-only read, S121 "Read again": an empty Plan view list may be
    //    a file's or the pilot's deletion)
    if (_flyView || _itemsRequested || (isEmpty() && !_geoFenceManager->flyViewOnlyRead())) {
        _setReturnPointFromManager(_geoFenceManager->breachReturnPoint());
        _setFenceFromManager(_geoFenceManager->polygons(), _geoFenceManager->circles());
        setDirty(false);
        emit loadComplete();
    }
    _itemsRequested = false;
}

void GeoFenceController::_managerSendComplete(bool error)
{
    // This controller's own send that failed (refused, also at once by the manager): its fence is not on the vehicle,
    // so it is dirty again. The manager is shared: another controller's result changes nothing here.
    if (_ownSend) {
        _ownSend = false;
        if (error) {
            setDirty(true);
        }
    }
    emit fenceSendComplete(error);
    // Fly view always reloads on manager sendComplete
    // AQGC (change review 2026-12-13): after a failed send too: the manager keeps the last confirmed copy, and the Fly
    // view (map, Go here way check) must show it, not the list that was refused (S32 edits the Fly view list)
    if (_flyView) {
        showPlanFromManagerVehicle();
    }
}

void GeoFenceController::_managerRemoveAllComplete(bool error)
{
    if (!error) {
        // Remove all from vehicle so we always update
        showPlanFromManagerVehicle();
    }
}

bool GeoFenceController::containsItems(void) const
{
    return _polygons.count() > 0 || _circles.count() > 0;
}

QString GeoFenceController::goToTargetBlockReason(const QGeoCoordinate& coordinate) const
{
    if (!coordinate.isValid() || !_managerVehicle) {
        return QString();
    }

    return _managerVehicle->isCoordinateOutsideFence(coordinate)
        ? tr("Target is outside the allowed area.")
        : QString();
}

void GeoFenceController::_updateContainsItems(void)
{
    emit containsItemsChanged(containsItems());
}

bool GeoFenceController::showPlanFromManagerVehicle(void)
{
    qCDebug(GeoFenceControllerLog) << "showPlanFromManagerVehicle _flyView" << _flyView;
    if (_masterController->offline()) {
        qCWarning(GeoFenceControllerLog) << "GeoFenceController::showPlanFromManagerVehicle called while offline";
        return true;    // stops further propagation of showPlanFromManagerVehicle due to error
    } else {
        _itemsRequested = true;
        if (!_managerVehicle->initialPlanRequestComplete()) {
            // The vehicle hasn't completed initial load, we can just wait for loadComplete to be signalled automatically
            qCDebug(GeoFenceControllerLog) << "showPlanFromManagerVehicle: !initialPlanRequestComplete, wait for signal";
            return true;
        } else if (syncInProgress()) {
            // If the sync is already in progress, _loadComplete will be called automatically when it is done. So no need to do anything.
            qCDebug(GeoFenceControllerLog) << "showPlanFromManagerVehicle: syncInProgress wait for signal";
            return true;
        } else {
            // Fake a _loadComplete with the current items
            qCDebug(GeoFenceControllerLog) << "showPlanFromManagerVehicle: sync complete simulate signal";
            _itemsRequested = true;
            _managerLoadComplete();
            return false;
        }
    }
}

void GeoFenceController::addInclusionPolygon(QGeoCoordinate topLeft, QGeoCoordinate bottomRight)
{
    QGeoCoordinate topRight(topLeft.latitude(), bottomRight.longitude());
    QGeoCoordinate bottomLeft(bottomRight.latitude(), topLeft.longitude());

    double halfWidthMeters = topLeft.distanceTo(topRight) / 2.0;
    double halfHeightMeters = topLeft.distanceTo(bottomLeft) / 2.0;

    QGeoCoordinate centerLeftEdge = topLeft.atDistanceAndAzimuth(halfHeightMeters, 180);
    QGeoCoordinate centerTopEdge = topLeft.atDistanceAndAzimuth(halfWidthMeters, 90);
    QGeoCoordinate center(centerLeftEdge.latitude(), centerTopEdge.longitude());

    // Initial polygon is inset to take 3/4s of viewport with max width/height of 3000 meters
    halfWidthMeters =   qMin(halfWidthMeters * 0.75, 1500.0);
    halfHeightMeters =  qMin(halfHeightMeters * 0.75, 1500.0);

    // Initial polygon has max width and height of 3000 meters
    topLeft =           center.atDistanceAndAzimuth(halfWidthMeters, -90).atDistanceAndAzimuth(halfHeightMeters, 0);
    topRight =          center.atDistanceAndAzimuth(halfWidthMeters, 90).atDistanceAndAzimuth(halfHeightMeters, 0);
    bottomLeft =        center.atDistanceAndAzimuth(halfWidthMeters, -90).atDistanceAndAzimuth(halfHeightMeters, 180);
    bottomRight =       center.atDistanceAndAzimuth(halfWidthMeters, 90).atDistanceAndAzimuth(halfHeightMeters, 180);

    QGCFencePolygon* polygon = new QGCFencePolygon(true /* inclusion */, this);
    polygon->appendVertex(topLeft);
    polygon->appendVertex(topRight);
    polygon->appendVertex(bottomRight);
    polygon->appendVertex(bottomLeft);
    _polygons.append(polygon);

    clearAllInteractive();
    polygon->setInteractive(true);

    MultiVehicleManager* manager = qgcApp()->toolbox()->multiVehicleManager();
    Vehicle* activeVehicle = manager ? manager->activeVehicle() : nullptr;
    if (activeVehicle && activeVehicle->firmwareType() != MAV_AUTOPILOT_ARDUPILOTMEGA) {
        ParameterManager* parameterManager = activeVehicle->parameterManager();
        if (parameterManager && parameterManager->parameterExists(-1, "GF_ALT_INSIDE")) {
            Fact* inclusion = parameterManager->getParameter(-1, "GF_ALT_INSIDE");
            inclusion->setRawValue(true);
        }
    }
}

void GeoFenceController::addInclusionCircle(QGeoCoordinate topLeft, QGeoCoordinate bottomRight)
{
    QGeoCoordinate topRight(topLeft.latitude(), bottomRight.longitude());
    QGeoCoordinate bottomLeft(bottomRight.latitude(), topLeft.longitude());

    // Initial radius is inset to take 3/4s of viewport and max of 1500 meters
    double halfWidthMeters = topLeft.distanceTo(topRight) / 2.0;
    double halfHeightMeters = topLeft.distanceTo(bottomLeft) / 2.0;
    double radius = qMin(qMin(halfWidthMeters, halfHeightMeters) * 0.75, 1500.0);

    QGeoCoordinate centerLeftEdge = topLeft.atDistanceAndAzimuth(halfHeightMeters, 180);
    QGeoCoordinate centerTopEdge = topLeft.atDistanceAndAzimuth(halfWidthMeters, 90);
    QGeoCoordinate center(centerLeftEdge.latitude(), centerTopEdge.longitude());

    QGCFenceCircle* circle = new QGCFenceCircle(center, radius, true /* inclusion */, this);
    _circles.append(circle);

    clearAllInteractive();
    circle->setInteractive(true);

    MultiVehicleManager* manager = qgcApp()->toolbox()->multiVehicleManager();
    Vehicle* activeVehicle = manager ? manager->activeVehicle() : nullptr;
    if (activeVehicle && activeVehicle->firmwareType() != MAV_AUTOPILOT_ARDUPILOTMEGA) {
        ParameterManager* parameterManager = activeVehicle->parameterManager();
        if (parameterManager && parameterManager->parameterExists(-1, "GF_ALT_INSIDE")) {
            Fact* inclusion = parameterManager->getParameter(-1, "GF_ALT_INSIDE");
            inclusion->setRawValue(true);
        }
    }
}

void GeoFenceController::deletePolygon(int index)
{
    if (index < 0 || index > _polygons.count() - 1) {
        return;
    }

    QGCFencePolygon* polygon = qobject_cast<QGCFencePolygon*>(_polygons.removeAt(index));
    polygon->deleteLater();
}

void GeoFenceController::deleteCircle(int index)
{
    if (index < 0 || index > _circles.count() - 1) {
        return;
    }

    QGCFenceCircle* circle = qobject_cast<QGCFenceCircle*>(_circles.removeAt(index));
    circle->deleteLater();
}

void GeoFenceController::clearAllInteractive(void)
{
    for (int i=0; i<_polygons.count(); i++) {
        _polygons.value<QGCFencePolygon*>(i)->setInteractive(false);
    }
    for (int i=0; i<_circles.count(); i++) {
        _circles.value<QGCFenceCircle*>(i)->setInteractive(false);
    }
}

bool GeoFenceController::supported(void) const
{
    return (_managerVehicle->capabilityBits() & MAV_PROTOCOL_CAPABILITY_MISSION_FENCE) && (_managerVehicle->maxProtoVersion() >= 200);
}

/* Returns the radius of the "paramCircularFence"
 * which is called the "Geofence Failsafe" in PX4 and the "Circular Geofence" on Ardupilot
 * this code should ideally live in the firmware plugin since it is specific to apm and px4 firmwares */
double GeoFenceController::paramCircularFence(void)
{
    if(!_managerVehicle) {
        return 0;
    }

    if(_managerVehicle->isOfflineEditingVehicle()){
        Fact* radiusFact = cageRadius();
        return radiusFact ? radiusFact->rawValue().toDouble() : 0;
    }

    if(_managerVehicle->px4Firmware() && _px4ParamCircularFenceFact){
        return _px4ParamCircularFenceFact->rawValue().toDouble();
    }

    if(_managerVehicle->apmFirmware() && _apmParamCircularFenceRadiusFact){
        return _apmParamCircularFenceRadiusFact->rawValue().toDouble();
    }

    if(!_managerVehicle->parameterManager()){
        return 0;
    }

    if(_managerVehicle->px4Firmware()){
        if(!_managerVehicle->parameterManager()->parameterExists(FactSystem::defaultComponentId, _px4ParamCircularFence)){
            return 0;
        }

        return _managerVehicle->parameterManager()->getParameter(FactSystem::defaultComponentId, _px4ParamCircularFence)->rawValue().toDouble();
    }

    if(_managerVehicle->apmFirmware())
    {
        if (!_managerVehicle->parameterManager()->parameterExists(FactSystem::defaultComponentId, _apmParamCircularFenceRadius) ||
            !_managerVehicle->parameterManager()->parameterExists(FactSystem::defaultComponentId, _apmParamCircularFenceEnabled) ||
            !_managerVehicle->parameterManager()->parameterExists(FactSystem::defaultComponentId, _apmParamCircularFenceType)){
            return 0;
        }

        bool apm_fence_enabled = _managerVehicle->parameterManager()->getParameter(FactSystem::defaultComponentId, _apmParamCircularFenceEnabled)->rawValue().toBool();
        bool apm_fence_type_circle = (1 << 1) & _managerVehicle->parameterManager()->getParameter(FactSystem::defaultComponentId, _apmParamCircularFenceType)->rawValue().toUInt();

        if(!apm_fence_enabled || !apm_fence_type_circle)
            return 0;

        return _managerVehicle->parameterManager()->getParameter(FactSystem::defaultComponentId, _apmParamCircularFenceRadius)->rawValue().toDouble();
    }

    return 0;
}

bool GeoFenceController::paramCircularFenceActive(void) const
{
    if (!_managerVehicle) {
        return false;
    }

    if (_managerVehicle->isOfflineEditingVehicle()) {
        Fact* radiusFact = const_cast<GeoFenceController*>(this)->cageRadius();
        return radiusFact && (radiusFact->rawValue().toDouble() > 0.0);
    }

    if (_managerVehicle->px4Firmware()) {
        if (_px4ParamCircularFenceFact) {
            return _px4ParamCircularFenceFact->rawValue().toDouble() > 0.0;
        }

        if (!_managerVehicle->parameterManager() ||
            !_managerVehicle->parameterManager()->parameterExists(FactSystem::defaultComponentId, _px4ParamCircularFence)) {
            return false;
        }

        return _managerVehicle->parameterManager()->getParameter(FactSystem::defaultComponentId, _px4ParamCircularFence)->rawValue().toDouble() > 0.0;
    }

    if (_managerVehicle->apmFirmware()) {
        if (_apmParamCircularFenceEnabledFact && _apmParamCircularFenceTypeFact && _apmParamCircularFenceRadiusFact) {
            const bool enabled = _apmParamCircularFenceEnabledFact->rawValue().toInt() != 0;
            const bool circleTypeEnabled = (_apmParamCircularFenceTypeFact->rawValue().toUInt() & (1 << 1)) != 0;
            const bool hasRadius = _apmParamCircularFenceRadiusFact->rawValue().toDouble() > 0.0;
            return enabled && circleTypeEnabled && hasRadius;
        }

        if (!_managerVehicle->parameterManager() ||
            !_managerVehicle->parameterManager()->parameterExists(FactSystem::defaultComponentId, _apmParamCircularFenceRadius) ||
            !_managerVehicle->parameterManager()->parameterExists(FactSystem::defaultComponentId, _apmParamCircularFenceEnabled) ||
            !_managerVehicle->parameterManager()->parameterExists(FactSystem::defaultComponentId, _apmParamCircularFenceType)) {
            return false;
        }

        const bool enabled =
            _managerVehicle->parameterManager()->getParameter(FactSystem::defaultComponentId, _apmParamCircularFenceEnabled)->rawValue().toInt() != 0;
        const bool circleTypeEnabled =
            (_managerVehicle->parameterManager()->getParameter(FactSystem::defaultComponentId, _apmParamCircularFenceType)->rawValue().toUInt() & (1 << 1)) != 0;
        const bool hasRadius =
            _managerVehicle->parameterManager()->getParameter(FactSystem::defaultComponentId, _apmParamCircularFenceRadius)->rawValue().toDouble() > 0.0;
        return enabled && circleTypeEnabled && hasRadius;
    }

    return false;
}

Fact* GeoFenceController::cageRadius(void)
{
    if (!_managerVehicle) {
        return nullptr;
    }

    if (_managerVehicle->px4Firmware()) {
        return _px4ParamCircularFenceFact;
    }

    if (_managerVehicle->apmFirmware()) {
        return _apmParamCircularFenceRadiusFact;
    }

    return nullptr;
}

Fact* GeoFenceController::cageMaxAltitude(void)
{
    if (!_managerVehicle) {
        return nullptr;
    }

    if (_managerVehicle->px4Firmware()) {
        return _px4ParamVerticalFenceFact;
    }

    if (_managerVehicle->apmFirmware()) {
        return _apmParamFenceAltMaxFact;
    }

    return nullptr;
}

Fact* GeoFenceController::cageMinAltitude(void)
{
    if (!_managerVehicle) {
        return nullptr;
    }

    if (_managerVehicle->apmFirmware()) {
        return _apmParamFenceAltMinFact;
    }

    return nullptr;
}

Fact* GeoFenceController::fenceMargin(void)
{
    if (!_managerVehicle) {
        return nullptr;
    }

    if (_managerVehicle->apmFirmware()) {
        return _apmParamFenceMarginFact;
    }

    return nullptr;
}

QString GeoFenceController::geoFenceSelfTestReport(void) const
{
    if (!_geoFenceManager || !_geoFenceManager->supported()) {
        return tr("GeoFence is not supported by this vehicle.");
    }

    QStringList issues;

    const int polygonCount = _polygons.count();
    const int circleCount = _circles.count();
    const double circularFence = const_cast<GeoFenceController*>(this)->paramCircularFence();

    if (polygonCount == 0 && circleCount == 0 && circularFence <= 0.0) {
        issues << tr("No GeoFence items configured.");
    }

    for (int i = 0; i < polygonCount; i++) {
        QGCFencePolygon* polygon = const_cast<QmlObjectListModel&>(_polygons).value<QGCFencePolygon*>(i);
        if (!polygon || !polygon->isValid()) {
            issues << tr("Polygon %1 is invalid or has too few points.").arg(i + 1);
        }
    }

    for (int i = 0; i < circleCount; i++) {
        QGCFenceCircle* circle = const_cast<QmlObjectListModel&>(_circles).value<QGCFenceCircle*>(i);
        if (!circle || !circle->center().isValid()) {
            issues << tr("Circle %1 has an invalid center.").arg(i + 1);
            continue;
        }
        if (!circle->radius() || circle->radius()->rawValue().toDouble() <= 0.0) {
            issues << tr("Circle %1 has an invalid radius.").arg(i + 1);
        }
    }

    Fact* marginFact = const_cast<GeoFenceController*>(this)->fenceMargin();
    if (marginFact && marginFact->rawValue().toDouble() <= 0.0) {
        issues << tr("Fence margin is zero; buffer warnings will be disabled.");
    }

    if (issues.isEmpty()) {
        return tr("GeoFence self-test passed. Polygons: %1, Circles: %2, Circular fence: %3 m.")
            .arg(polygonCount)
            .arg(circleCount)
            .arg(QString::number(circularFence, 'f', 1));
    }

    return tr("GeoFence self-test issues:\n- %1").arg(issues.join(QStringLiteral("\n- ")));
}

void GeoFenceController::_parametersReady(void)
{
    /* When parameters are ready we setup notifications of param changes
     * so that if a param changes we can emit paramCircularFenceChanged
     * and trigger an update to the UI */

    // First disconnect from any existing facts
    if (_px4ParamCircularFenceFact) {
        _px4ParamCircularFenceFact->disconnect(this);
        _px4ParamCircularFenceFact = nullptr;
    }
    if (_apmParamCircularFenceRadiusFact) {
        _apmParamCircularFenceRadiusFact->disconnect(this);
        _apmParamCircularFenceRadiusFact = nullptr;
    }
    if (_apmParamCircularFenceEnabledFact) {
        _apmParamCircularFenceEnabledFact->disconnect(this);
        _apmParamCircularFenceEnabledFact = nullptr;
    }
    if (_apmParamCircularFenceTypeFact) {
        _apmParamCircularFenceTypeFact->disconnect(this);
        _apmParamCircularFenceTypeFact = nullptr;
    }
    if (_px4ParamVerticalFenceFact) {
        _px4ParamVerticalFenceFact->disconnect(this);
        _px4ParamVerticalFenceFact = nullptr;
    }
    if (_apmParamFenceAltMaxFact) {
        _apmParamFenceAltMaxFact->disconnect(this);
        _apmParamFenceAltMaxFact = nullptr;
    }
    if (_apmParamFenceAltMinFact) {
        _apmParamFenceAltMinFact->disconnect(this);
        _apmParamFenceAltMinFact = nullptr;
    }
    if (_apmParamFenceMarginFact) {
        _apmParamFenceMarginFact->disconnect(this);
        _apmParamFenceMarginFact = nullptr;
    }

    _cageSupported = false;

    // then connect to needed paremters
    // While checking they exist to avoid errors
    ParameterManager* _paramManager = _managerVehicle ? _managerVehicle->parameterManager() : nullptr;

    if(!_paramManager){
        emit cageSupportChanged(_cageSupported);
        emit cageParamsChanged();
        emit paramCircularFenceChanged();
        return;
    }

    bool offlineVehicle = _managerVehicle->isOfflineEditingVehicle();
    bool hasAnyCageParam = false;

    if(_managerVehicle->px4Firmware()){
        if(_paramManager->parameterExists(FactSystem::defaultComponentId, _px4ParamCircularFence)){
            _px4ParamCircularFenceFact = _paramManager->getParameter(FactSystem::defaultComponentId, _px4ParamCircularFence);
            connect(_px4ParamCircularFenceFact, &Fact::rawValueChanged, this, &GeoFenceController::paramCircularFenceChanged);
            connect(_px4ParamCircularFenceFact, &Fact::rawValueChanged, this, &GeoFenceController::cageParamsChanged);
            hasAnyCageParam = true;
        }

        if (_paramManager->parameterExists(FactSystem::defaultComponentId, _px4ParamVerticalFence)) {
            _px4ParamVerticalFenceFact = _paramManager->getParameter(FactSystem::defaultComponentId, _px4ParamVerticalFence);
            connect(_px4ParamVerticalFenceFact, &Fact::rawValueChanged, this, &GeoFenceController::cageParamsChanged);
            hasAnyCageParam = true;
        }
    }
    else if(_managerVehicle->apmFirmware())
    {
        if (!_paramManager->parameterExists(FactSystem::defaultComponentId, _apmParamCircularFenceRadius) ||
            !_paramManager->parameterExists(FactSystem::defaultComponentId, _apmParamCircularFenceEnabled) ||
            !_paramManager->parameterExists(FactSystem::defaultComponentId, _apmParamCircularFenceType)){
            // Continue so we can still expose altitude only cages if available
        } else {
            _apmParamCircularFenceRadiusFact = _paramManager->getParameter(FactSystem::defaultComponentId, _apmParamCircularFenceRadius);
            _apmParamCircularFenceEnabledFact = _paramManager->getParameter(FactSystem::defaultComponentId, _apmParamCircularFenceEnabled);
            _apmParamCircularFenceTypeFact = _paramManager->getParameter(FactSystem::defaultComponentId, _apmParamCircularFenceType);
            connect(_apmParamCircularFenceRadiusFact, &Fact::rawValueChanged, this, &GeoFenceController::paramCircularFenceChanged);
            connect(_apmParamCircularFenceEnabledFact, &Fact::rawValueChanged, this, &GeoFenceController::paramCircularFenceChanged);
            connect(_apmParamCircularFenceTypeFact, &Fact::rawValueChanged, this, &GeoFenceController::paramCircularFenceChanged);
            connect(_apmParamCircularFenceRadiusFact, &Fact::rawValueChanged, this, &GeoFenceController::cageParamsChanged);
            hasAnyCageParam = true;
        }

        if (_paramManager->parameterExists(FactSystem::defaultComponentId, _apmParamFenceAltMax)) {
            _apmParamFenceAltMaxFact = _paramManager->getParameter(FactSystem::defaultComponentId, _apmParamFenceAltMax);
            connect(_apmParamFenceAltMaxFact, &Fact::rawValueChanged, this, &GeoFenceController::cageParamsChanged);
            hasAnyCageParam = true;
        }
        if (_paramManager->parameterExists(FactSystem::defaultComponentId, _apmParamFenceAltMin)) {
            _apmParamFenceAltMinFact = _paramManager->getParameter(FactSystem::defaultComponentId, _apmParamFenceAltMin);
            connect(_apmParamFenceAltMinFact, &Fact::rawValueChanged, this, &GeoFenceController::cageParamsChanged);
            hasAnyCageParam = true;
        }
        if (_paramManager->parameterExists(FactSystem::defaultComponentId, _apmParamFenceMargin)) {
            _apmParamFenceMarginFact = _paramManager->getParameter(FactSystem::defaultComponentId, _apmParamFenceMargin);
            connect(_apmParamFenceMarginFact, &Fact::rawValueChanged, this, &GeoFenceController::fenceMarginChanged);
        }
    }

    if (_apmParamCircularFenceEnabledFact) {
        connect(_apmParamCircularFenceEnabledFact, &Fact::rawValueChanged, this, &GeoFenceController::_updateFenceActiveState);
    }
    if (_apmParamCircularFenceTypeFact) {
        connect(_apmParamCircularFenceTypeFact, &Fact::rawValueChanged, this, &GeoFenceController::_updateFenceActiveState);
    }

    _cageSupported = (offlineVehicle || supported()) && (offlineVehicle || hasAnyCageParam);

    emit cageSupportChanged(_cageSupported);
    emit cageParamsChanged();
    emit paramCircularFenceChanged();
    emit fenceMarginChanged();
    _updateFenceActiveState();
    _updateFenceParamsMissing();
}

void GeoFenceController::_updateFenceActiveState(void)
{
    bool active = false;

    if (_managerVehicle && _managerVehicle->parameterManager() && _managerVehicle->parameterManager()->parametersReady()) {
        if (_apmParamCircularFenceEnabledFact) {
            active = _apmParamCircularFenceEnabledFact->rawValue().toInt() != 0;
        } else {
            active = supported();
        }

        if (_apmParamCircularFenceTypeFact && _apmParamCircularFenceTypeFact->rawValue().toUInt() == 0) {
            active = false;
        }
    }

    if (_fenceActive == active) {
        return;
    }
    _fenceActive = active;
    emit fenceActiveChanged(active);
}

void GeoFenceController::_updateFenceParamsMissing(void)
{
    bool missing = false;
    if (_managerVehicle && _managerVehicle->parameterManager()) {
        missing = _managerVehicle->parameterManager()->missingParameters();
        if (_managerVehicle->apmFirmware() &&
            !_managerVehicle->parameterManager()->parameterExists(FactSystem::defaultComponentId, _apmParamCircularFenceEnabled)) {
            missing = true;
        }
    }

    if (_fenceParamsMissing == missing) {
        return;
    }
    _fenceParamsMissing = missing;
    emit fenceParamsMissingChanged(missing);
}

bool GeoFenceController::isEmpty(void) const
{
    return _polygons.count() == 0 && _circles.count() == 0 && !_breachReturnPoint.isValid();

}

bool GeoFenceController::lastLoadSucceeded(void) const
{
    return _geoFenceManager && _geoFenceManager->lastReadSucceeded();
}

void GeoFenceController::readVehicleCopy(void)
{
    if (_geoFenceManager) {
        _geoFenceManager->loadFromVehicleFlyViewOnly();
    }
}

bool GeoFenceController::copyNotConfirmed(void) const
{
    return _geoFenceManager && _geoFenceManager->copyNotConfirmed();
}

int GeoFenceController::lastLoadSerial(void) const
{
    return _geoFenceManager ? _geoFenceManager->readSerial() : 0;
}

#ifndef FLIGHTZONEMANAGER_H
#define FLIGHTZONEMANAGER_H

#include <QObject>
#include "GeoFenceManager.h"
//#include "Vehicle.h"
#include <QSet>
#include <QPointer>
#include <QGeoRectangle>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QJsonDocument>
#include "SettingsManager.h"
#include "QGroundControlQmlGlobal.h"
//#include "MultiVehicleManager.h"
#include "PositionManager.h"
#include "ADSBVehicle.h"
#include <QRectF>

#include <CGAL/Polyhedron_3.h>
#include <CGAL/AABB_face_graph_triangle_primitive.h>
#include <CGAL/Simple_cartesian.h>
#include <CGAL/AABB_tree.h>
#include <vector>
#include <CGAL/AABB_traits_3.h>
#include <QVariantList>

class GeoFenceManager;

typedef CGAL::Simple_cartesian<double> Kernel;
typedef CGAL::Polyhedron_3<Kernel> Polyhedron;
typedef CGAL::AABB_face_graph_triangle_primitive<Polyhedron> Primitive;
typedef CGAL::AABB_traits_3<Kernel, Primitive> AABB_traits;
typedef CGAL::AABB_tree<AABB_traits> AABB_tree;
typedef Kernel::Point_3 Point_3;

class NoFlyZone {
public:
    QGeoCoordinate coordinate;
    double altitudeFloor; //bottom of no fly zone
    double altitudeCeiling; // top of no fly zone

    NoFlyZone(const QGeoCoordinate& coord, double floor, double ceiling)
        : coordinate(coord), altitudeFloor(floor), altitudeCeiling(ceiling) {}

    bool operator==(const NoFlyZone& other) const {
        return coordinate == other.coordinate &&
               altitudeFloor == other.altitudeFloor &&
               altitudeCeiling == other.altitudeCeiling;
    }
};

// AQGC Simple UI: name / class of each polyhedron used by the distance check (parallel to the polyhedron list).
// noEntry = My zone "do not enter"; amsl = the height band is above mean sea level (ED-318 AMSL / WGS84),
// otherwise above the take-off point; warn = the zone's own warning distance (0 = app setting).
struct AqgcZoneMeta { QString name; int cls = 0; double warn = 0; bool noEntry = false; bool amsl = false; };

class FlightZoneManager : public QObject
{
    Q_OBJECT

public:
    FlightZoneManager();

    Q_PROPERTY(QmlObjectListModel*  polygons                READ polygons                                           CONSTANT)
    Q_PROPERTY(QmlObjectListModel*  circles                 READ circles                                            CONSTANT)
    // AQGC Simple UI: result of the last distance check (S15 banner). zoneLevel: 0 clear, 1 near (within the
    // alarm distance), 2 inside; zoneDistance in metres (level 1); zoneStatusClass as QGCFencePolygon::zoneClass
    Q_PROPERTY(int     zoneLevel        READ zoneLevel          NOTIFY zoneStatusChanged)
    Q_PROPERTY(double  zoneDistance     READ zoneDistance       NOTIFY zoneStatusChanged)
    Q_PROPERTY(QString zoneStatusName   READ zoneStatusName     NOTIFY zoneStatusChanged)
    Q_PROPERTY(int     zoneStatusClass  READ zoneStatusClass    NOTIFY zoneStatusChanged)
    Q_PROPERTY(bool    zoneStatusNoEntry READ zoneStatusNoEntry NOTIFY zoneStatusChanged)
    /// Last problem reading the zone data (file or online), empty when the last load worked
    Q_PROPERTY(QString zoneError        READ zoneError          NOTIFY zoneErrorChanged)
    /// Online zones are the source and can be asked for (a key, an allowed server): a flying drone outside the
    /// downloaded area has no zone data (Simple UI banner, code review 10 high re-run H4)
    Q_PROPERTY(bool    onlineZonesExpected READ onlineZonesExpected NOTIFY onlineZonesExpectedChanged)
    /// My zones as last loaded (same list as myZones(), without reading the file)
    Q_PROPERTY(QVariantList myZoneList  READ myZoneList         NOTIFY myZonesChanged)
    /// The My zones file exists but could not be read (or no save folder): myZoneList is the last list that loaded,
    /// and the fence is not changed or sent (code review 10 #12)
    Q_PROPERTY(bool    myZonesReadError READ myZonesReadError   NOTIFY myZonesChanged)
    /// Changes whenever the area with loaded official zone data changes (bind it to re-check officialDataCovers())
    Q_PROPERTY(int     officialDataRevision READ officialDataRevision NOTIFY officialDataChanged)
    bool    zoneStatusNoEntry() const { return _zoneStatusNoEntry; }
    QString zoneError       () const { return _zoneError; }
    QVariantList myZoneList () const { return _myZoneCache; }
    bool    myZonesReadError() const { return _myZonesReadError; }
    int     officialDataRevision() const { return _officialDataRevision; }
    /// True when official zone data is loaded for every point (QGeoCoordinate list): a zone file that loaded, or the
    /// area of the last online download that worked. False = unknown there (no data, failed download, zoomed out).
    Q_INVOKABLE bool officialDataCovers(const QVariantList& path) const;
    int     zoneLevel       () const { return _zoneLevel; }
    double  zoneDistance    () const { return _zoneDistance; }
    QString zoneStatusName  () const { return _zoneStatusName; }
    int     zoneStatusClass () const { return _zoneStatusClass; }
    Q_PROPERTY(bool reduceVerticesEnabled READ reduceVerticesEnabled WRITE setReduceVerticesEnabled NOTIFY reduceVerticesEnabledChanged)
    Q_PROPERTY(bool useOverlapDuplicateCheck READ useOverlapDuplicateCheck WRITE setUseOverlapDuplicateCheck NOTIFY useOverlapDuplicateCheckChanged)


    void start();
    Q_INVOKABLE void updatePolygonVisibility();

    // AQGC Simple UI (Settings › Map & flight zones, S46)
    /// Reads the zone data again (file or online, flyViewSettings.dataType)
    Q_INVOKABLE void reload();
    /// Checks a GeoJSON zone file (ED-318 or Altitude Angel style), copies it to <GeoZone>/Official, uses it and
    /// reloads. Returns an empty string or the reason it was not imported (the current data is then unchanged).
    Q_INVOKABLE QString importZoneFile(const QString& path);
    /// Deletes an imported zone file (only from <GeoZone>/Official) and clears the zones from the map
    Q_INVOKABLE void deleteZoneData();
    /// Modification time of the zone file in use (invalid if none)
    Q_INVOKABLE QDateTime zoneFileTime() const;
    /// Most restrictive zone that contains the point (2D): { zoneClass, zoneName, noEntry } (zoneClass 0 = none)
    Q_INVOKABLE QVariantMap zoneAt(const QGeoCoordinate& coordinate);
    /// Most restrictive zone touched by the polyline (list of QGeoCoordinate, 2D): same map as zoneAt
    Q_INVOKABLE QVariantMap zoneOnPath(const QVariantList& path);
    /// My zones (S32): list of { name, noEntry, warnDistance, floor, ceiling, path: [QGeoCoordinate] }
    Q_INVOKABLE QVariantList myZones();
    /// Read the My zones file again (screens that rely on it call this when they open: the file can change or break
    /// while the app runs, and myZonesReadError is only updated by a read)
    Q_INVOKABLE void refreshMyZones() { _reloadMyZones(); }
    /// S32: keep an unreadable My zones file aside and put back the list of this session (else the last good copy),
    /// plus every "do not enter" zone this app put into the drone's fence that the list lacks. Returns the number of
    /// zones taken back from the drone's fence, -1 when nothing could be done.
    Q_INVOKABLE int repairMyZonesFile();
    /// Saves My zones (same list) and reloads the map / warnings. Refused (false) while myZonesReadError: repair first.
    Q_INVOKABLE bool saveMyZones(const QVariantList& zones);
    /// Puts the "do not enter" My zones into a GeoFenceController as exclusion polygons (replacing the exclusion
    /// polygons it has; inclusion polygons and circles stay). The caller sends it to the drone. Returns the count,
    /// or -3 when the My zones file could not be read (the fence is unchanged and must not be sent).
    Q_INVOKABLE int applyMyZonesToFence(QObject* geoFenceController);
    /// applyMyZonesToFence() and send the fence to the drone (the fence only, not the mission). Returns -2 busy,
    /// -3 My zones not confirmed, -4 the drone's fence was not read (read it again first)
    Q_INVOKABLE int uploadMyZonesFence(QObject* geoFenceController);

    //Check zoom value
    void checkCurrentZoomValue();

    QString getFilePath();
    void processJsonFile(const QString& filePath);
    Q_INVOKABLE void deletePolygon(int index);

    QmlObjectListModel* polygons                (void) { return &_polygons; }
    QmlObjectListModel* circles                 (void) { return &_circles; }

    void removeAll();
    // Test


    //void processJsonFile(QJsonDocument jsonDoc);
    void processJsonFile(const QJsonDocument& jsonDoc);
    void fetchGeoJsonDataForRegion(double n, double e, double s, double w);

    void getOnlineGeoJsonData();
    void calculateCornerCoordinates(double centerLat, double centerLon, double zoomLevel, double width, double height);

    void checkDistanceDroneAndGeoAwareness();

    void checkDroneAndGeoZone();

    void updateGeoAwareness();

    // runs in a worker thread: every drone value is read by the caller on the main thread (code review round 6 #12)
    void checkDroneAndGeoZoneSafe(const QList<Polyhedron>& zoneList, const QList<AqgcZoneMeta>& meta,
                                  double lat, double lon, double alt, double amsl, double alarmDistance);

    void checkDroneAndGeoZoneSafe(double lat, double lon, double alt, double alarmDistance);

    void buildAABBTreeForAllZones();

    bool containsPolyhedron(const QList<Polyhedron>& list, const Polyhedron& poly);
    bool isSamePolyhedron(const Polyhedron& a, const Polyhedron& b);


    Point_3 approximatePolyhedronCenter(const Polyhedron& poly);

    void generateNoFlyZones(QList<std::tuple<QList<QGeoCoordinate>, double, double>> parsedPolygons, QList<AqgcZoneMeta> metas = {});

    void autoDeleteUSBFile();

    void parseGeometryAndSave(
        const QJsonObject& geometry,
        QGCFencePolygon* polygon,
        QList<NoFlyZone>& noFlyZone,
        double altitudeFloor,
        double altitudeCeiling,
        const QString& validFrom,
        const QString& validTo);

    void analyzeMemoryUsage();
    void logGeoMemoryUsage(const QString& label = QStringLiteral("GeoMem table"));
    bool reduceVerticesEnabled() const { return _reduceVerticesEnabled; }
    void setReduceVerticesEnabled(bool en) { if (_reduceVerticesEnabled == en) return; _reduceVerticesEnabled = en; emit reduceVerticesEnabledChanged(); }
    bool useOverlapDuplicateCheck() const { return _useOverlapDuplicateCheck; }
    void setUseOverlapDuplicateCheck(bool v) { if (_useOverlapDuplicateCheck == v) return; _useOverlapDuplicateCheck = v; emit useOverlapDuplicateCheckChanged(); }
signals:
    void zoneStatusChanged();
    void zoneErrorChanged();
    void onlineZonesExpectedChanged();
    void officialDataChanged();
    void myZonesChanged();
    void reduceVerticesEnabledChanged();
    void useOverlapDuplicateCheckChanged();



private slots:
    //Test
    void onReplyFinished(QNetworkReply *reply);


public slots:


private:
    //Vehicle*            _managerVehicle; //=               nullptr;
    ADSBVehicle* adsbVehicle;
    GeoFenceManager*    _geoFenceManager =              nullptr;
    bool                _dirty =                        false;
    QmlObjectListModel  _polygons;
    QmlObjectListModel  _circles;

    QSet<int> _removedPolygonIndices;
    QSet<int> _addedPolygonIndices;


    //Timer

    QTimer _timer;

    QTimer _zoomTimer;

    QTimer* _debounceTimer = nullptr;
    double _lastZoom = 0;
    QGeoCoordinate _lastMapCoord;
    void _processZoomCheck();
    bool _reduceVerticesEnabled {false};
    bool _useOverlapDuplicateCheck {false};

    QTimer _distanceTimer;

    QTimer _updateTimer;

    //Test
    QNetworkAccessManager *manager;
    SettingsManager*    _settingsManager = nullptr;
    QGCToolbox*         _toolbox = nullptr;

    QGroundControlQmlGlobal* qGroundControlQmlGlobal;

    QMetaObject::Connection connection;
    //TEst
    double zoomLevel;

    //MultiVehicleManager* multiVehicleManager;
    QGCPositionManager* qgcpositionManager;
    bool _oneTime = false;
    int  _onlineRequestSeq = 0;     ///< only the newest online reply replaces the zones (code review 7 #9)
    // A reply is applied when it is newer than the last one applied, not only when it is the newest sent: the zoom
    // timer asked again every second, so a server slower than ~1 s never got a reply in (code review 8 #8)
    int  _onlineAppliedSeq = 0;
    QPointer<QNetworkReply> _onlineReply;   ///< newest request still running, with its area
    QGeoRectangle           _onlineReplyArea;
    void _cancelOnlineRequest();            ///< a file is used now: no running online reply may replace its zones (code review 8 #11)
    bool _isGroundHazard = false;

    // AQGC Simple UI zone status
    void    _setZoneStatus(int level, double distance, const QString& name, int zoneClass, bool noEntry);
    void    _loadMyZones();
    void    _reloadMyZones();           ///< replace only the My zones (map, polyhedra), keep the official data
    void    _removeOfficialZones();     ///< remove the official data, keep the My zones
    int     _officialPolygonCount();
    void    _setZoneError(const QString& error);
    void    _setOfficialCoverage(bool all, bool areaValid, const QGeoRectangle& area = QGeoRectangle());
    bool    _officialAll = false;       ///< a zone file is loaded: its data counts everywhere
    bool    _officialAreaValid = false; ///< online: _officialArea holds the area of the last download that worked
    QGeoRectangle _officialArea;
    int     _officialDataRevision = 0;
    bool    _zoneStatusNoEntry = false;
    int     _spokenRank = 99;           ///< strongest warning spoken since the drone was clear
    QString _zoneError;
    bool    onlineZonesExpected() const { return _onlineZonesExpected; }
    bool    _onlineZonesExpected = false;
    void    _updateOnlineZonesExpected();
    // Online download retries (code review 10 high re-run H13): 10 s, doubled after each failure up to 5 min, or the
    // server's Retry-After; nothing is asked before _retryNotBeforeMs. A success or reload() starts again at 10 s.
    qint64  _retryDelayMs = 10000;
    qint64  _retryNotBeforeMs = 0;
    // The area of the last zone reply that was zone data (also with skipped zones), set when the reply is in: the
    // "ask again" checks use it, not the coverage (a reply with a skipped zone has no coverage and was asked for again
    // every second; review of the H4 fix)
    bool          _downloadedAreaValid = false;
    QGeoRectangle _downloadedArea;
    // A refusal that asking again does not change (401 / 403 key refused, 3xx redirect): nothing is asked with the same
    // key and server address until reload() or a change of them (review of the H13 fix)
    QString _refusedFor;
    QString _onlineSignature();
    bool    _requestOnlineArea();       ///< ask for the area (map + drone) unless a request runs or a retry waits
    QVariantList _myZoneCache;
    bool    _myZonesReadError = false;
    bool    _myZoneCacheLoaded = false;     // _myZoneCache came from a read of the file in this app session
    QString _myZonesFolder;             ///< save folder the loaded My zones came from
    QString _myZonesCopyTo;             ///< save folder the My zones could not be copied to (they stay unknown there)
    QMetaObject::Connection _myZonesSendConn;   ///< waits for the drone to confirm the fence of applyMyZonesToFence
    bool    _writeMyZones(const QVariantList& zones);   ///< write the file (no confirmed-list checks) and reload
    QVariantList _readMyZones(bool* ok) const;
    void    _onSavePathChanged();
    int     _zoneLevel = 0;
    double  _zoneDistance = 0;
    QString _zoneStatusName;
    int     _zoneStatusClass = 0;
};

class FlightValidTime {
public:
    qint64 polygonid;
    QDateTime validFrom;
    QDateTime validTo;
    bool isCreated = false;

    FlightValidTime(qint64 _polygonid, QDateTime _validFrom, QDateTime _validTo, bool _isCreated) :polygonid(_polygonid), validFrom(_validFrom), validTo(_validTo), isCreated(_isCreated) {}


};

class GeoJsonNameList {
public:
    QString name;

    GeoJsonNameList(QString _name) : name(_name) {}
    bool operator==(const GeoJsonNameList& other) const {
        return this->name == other.name;
    }
};




#endif // FLIGHTZONEMANAGER_H

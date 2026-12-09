#include "FlightZoneManager.h"
#include <QJsonDocument>
#include <QJsonArray>
#include <QObject>
#include <QFile>
#include <QCoreApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QList>
#include <QDateTime>
#include <QNetworkAccessManager>
#include <QNetworkRequest>
#include <QNetworkReply>
#include <QUrl>
#include <QSet>
#include <QRectF>
#include <QStandardPaths>
#include <QTextStream>
#include <QFile>
#include <QPolygonF>
#include <climits>
#include <memory>
#include <QVariantMap>
#include <QSettings>
#include "SettingsManager.h"
#include <QJsonParseError>
#include <QFileInfo>
#include <QSaveFile>

#include "JsonHelper.h"
#include "FlyViewSettings.h"
#include "QGCApplication.h"
#include "GeoFenceController.h"
#include "PlanMasterController.h"
#include <QLineF>
#include "QGCFenceCircle.h"
#include "QGCFencePolygon.h"
#include "QGCCorePlugin.h"
#include "AudioOutput.h"
#include "QGroundControlQmlGlobal.h"
#include "Vehicle.h"
#include "MultiVehicleManager.h"
#include "QGCMapEngine.h"
#include "QmlObjectListModel.h"
#include <QQuickWindow>
#include <QScreen>

#include <CGAL/Simple_cartesian.h>
#include <CGAL/Polyhedron_3.h>
#include <CGAL/AABB_tree.h>
#include <CGAL/AABB_traits_3.h>
#include <CGAL/AABB_face_graph_triangle_primitive.h>
#include <iostream>

// AQGC Simple UI: zone name / class / details for the Simple map legend, zone details and warnings.
// ED-318 / ED-269: properties.restriction (PROHIBITED, REQ_AUTHORISATION, CONDITIONAL, NO_RESTRICTION) and name.
// Altitude Angel: properties.category / detailedCategory / name. Unknown = information (3).
static int aqgcZoneClass(const QJsonObject& props)
{
    const QString r = props.value("restriction").toString().toUpper();
    if (r.contains("PROHIBIT")) return 1;
    if (r.contains("AUTHORI") || r.contains("CONDITIONAL")) return 2;
    if (r.contains("NO_RESTRICTION")) return 3;
    const QString c = (props.value("category").toString() + " " + props.value("detailedCategory").toString()
                       + " " + props.value("type").toString()).toLower();
    if (c.contains("prohibit") || c.contains("no-fly") || c.contains("nofly") || c.contains("forbidden")) return 1;
    if (c.contains("restrict") || c.contains("controlled") || c.contains("airport") || c.contains("aerodrome")
            || c.contains("danger") || c.contains("military") || c.contains("ctr") || c.contains("atz")) return 2;
    return 3;
}
static void aqgcSetZoneInfo(QObject* shape, const QJsonObject& props, const QString& id)
{
    if (!shape) return;
    QString name = props.value("name").toString();
    if (name.isEmpty()) name = props.value("Name").toString();
    if (name.isEmpty()) name = props.value("title").toString();
    if (name.isEmpty()) name = id;
    QStringList detail;
    const QString authority = props.value("zoneAuthority").isArray()
            ? props.value("zoneAuthority").toArray().at(0).toObject().value("name").toString()
            : props.value("authority").toString();
    if (!authority.isEmpty()) detail << authority;
    const QString reason = props.value("reason").isArray()
            ? props.value("reason").toArray().at(0).toString() : props.value("reason").toString();
    if (!reason.isEmpty()) detail << reason;
    const QString category = props.value("detailedCategory").toString().isEmpty()
            ? props.value("category").toString() : props.value("detailedCategory").toString();
    if (!category.isEmpty()) detail << category;
    shape->setProperty("zoneName",   name);
    shape->setProperty("zoneClass",  aqgcZoneClass(props));
    shape->setProperty("zoneDetail", detail.join(QStringLiteral(" · ")));
}
#include <fstream>
#include <cmath>
#include <QDir>

#include "CustomQmlInterface.h"
#include "AppSettings.h"

//new Add Function
#include <CGAL/Polyhedron_incremental_builder_3.h>
#include <CGAL/Side_of_triangle_mesh.h>
#include <vector>

#include <CGAL/Delaunay_triangulation_3.h>
#include <QtConcurrent>
#include <QMutex>
#include <QThread>

#include <QReadWriteLock>
#include <CGAL/Triangle_3.h>


QGC_LOGGING_CATEGORY(FlightZoneManagerLog, "FlightZoneManagerLog")


typedef CGAL::Simple_cartesian<double> Kernel;
typedef Kernel::Point_3 Point_3;
typedef CGAL::Polyhedron_3<Kernel> Polyhedron;
typedef CGAL::AABB_face_graph_triangle_primitive<Polyhedron> Primitive;
typedef CGAL::AABB_traits_3<Kernel, Primitive> AABB_traits;
typedef CGAL::AABB_tree<AABB_traits> AABB_tree;

typedef CGAL::Side_of_triangle_mesh<Polyhedron, Kernel> Point_inside;

typedef CGAL::Delaunay_triangulation_3<Kernel> Delaunay;

typedef Kernel::Triangle_3 Triangle_3;

// 지구 둘레 (미터)
double EarthCircumference = 40075017.0;
QGeoCoordinate geoCoordinate;
QList<FlightValidTime> validTimeList;
QList<GeoJsonNameList> geoJsonNameList;


QList<Polyhedron> _noFlyZoneList;
// AQGC Simple UI: name and class of each entry in _noFlyZoneList (same order; empty / 0 when unknown)
QList<AqgcZoneMeta> _noFlyZoneMeta;
//QList<AABB_tree> _AABBZoneList;

QReadWriteLock _zoneLock; // 클래스 멤버로 선언

// AQGC: the active drone's position for code that runs in a worker thread (zone parsing). A Vehicle may only be read
// on the main thread (it can be deleted there at any time): the main thread keeps this copy (code review round 6 #12).
static QMutex         s_droneSnapLock;
static QGeoCoordinate s_droneSnap;
static void _snapDrone()        // main thread only
{
    QGeoCoordinate pos;
    MultiVehicleManager* manager = qgcApp()->toolbox()->multiVehicleManager();
    Vehicle* vehicle = manager ? manager->activeVehicle() : nullptr;
    if (vehicle) {
        pos = QGeoCoordinate(vehicle->latitude(), vehicle->longitude());
    }
    QMutexLocker locker(&s_droneSnapLock);
    s_droneSnap = pos;
}
static QGeoCoordinate _droneSnap()
{
    QMutexLocker locker(&s_droneSnapLock);
    return s_droneSnap;
}

struct GeoZone {
    Polyhedron polyhedron;
    std::shared_ptr<AABB_tree> tree; // 캐시된 트리
};

QList<GeoZone> _geoZoneList;  // _noFlyZoneList 대체

std::vector<Triangle_3> _zoneTriangles;
std::vector<std::shared_ptr<AABB_tree>> _zoneAABBTree;

//모든 그룹
QList<QList<NoFlyZone>> allNoFlyZones;

// Forward declarations for geometry helpers
static QRectF boundingRectFor(const QList<QGeoCoordinate>& verts);
static double rectArea(const QRectF& r);
static double rectIntersectionArea(const QRectF& a, const QRectF& b);

static void buildZoneTrees(const QList<Polyhedron>& src, std::vector<std::shared_ptr<AABB_tree>>& dst)
{
    dst.clear();
    dst.reserve(src.size());
    for (const auto& poly : src) {
        if (poly.empty()) {
            continue;
        }
        auto range = faces(poly);
        auto tree = std::make_shared<AABB_tree>(range.begin(), range.end(), poly);
        tree->accelerate_distance_queries();
        dst.push_back(tree);
    }
}

// static QString resolveLogsDir(SettingsManager* settings)
// {
//     QString logsDir = settings && settings->appSettings() ? settings->appSettings()->logSavePath() : QString();
//     if (logsDir.isEmpty()) {
//         logsDir = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation) + "/Ales QGC Daily/Logs";
//     }
//     return logsDir;
// }

// --- Douglas–Peucker simplify helpers ---
// Return true if candidate polygon lies entirely inside any polygon in existing
static bool isZoneDuplicate(const QList<QGeoCoordinate>& candidate, const QList<QList<QGeoCoordinate>>& existing)
{
    if (candidate.size() < 3) {
        return false;
    }
    QPolygonF candPoly;
    candPoly.reserve(candidate.size());
    for (const auto& c : candidate) {
        candPoly << QPointF(c.longitude(), c.latitude());
    }
    const QRectF candRect = candPoly.boundingRect();

    for (const auto& verts : existing) {
        if (verts.size() < 3) {
            continue;
        }
        QPolygonF otherPoly;
        otherPoly.reserve(verts.size());
        for (const auto& c : verts) {
            otherPoly << QPointF(c.longitude(), c.latitude());
        }
        if (!otherPoly.boundingRect().contains(candRect)) {
            continue;
        }
        bool allInside = true;
        for (const QPointF& p : candPoly) {
            if (!otherPoly.containsPoint(p, Qt::OddEvenFill)) {
                allInside = false;
                break;
            }
        }
        if (allInside) {
            return true;
        }
    }
    return false;
}

// Rough overlap check: if bounding boxes overlap >80% of the smaller one, treat as mostly duplicate
static bool isZoneMostlyDuplicate(const QList<QGeoCoordinate>& candidate, const QList<QList<QGeoCoordinate>>& existing)
{
    if (candidate.size() < 3) {
        return false;
    }
    const QRectF candRect = boundingRectFor(candidate);
    const double candArea = rectArea(candRect);
    if (candArea <= 0.0) {
        return false;
    }

    for (const auto& verts : existing) {
        if (verts.size() < 3) {
            continue;
        }
        const QRectF otherRect = boundingRectFor(verts);
        const double otherArea = rectArea(otherRect);
        if (otherArea <= 0.0) {
            continue;
        }
        const double inter = rectIntersectionArea(candRect, otherRect);
        const double overlap = inter / std::min(candArea, otherArea);
        if (overlap > 0.8) {
            return true;
        }
    }
    return false;
}

// Douglas–Peucker simplification; toleranceMeters is max allowed deviation
static QList<QGeoCoordinate> decimateVertices(const QList<QGeoCoordinate>& in, int maxPoints, double toleranceMeters = 5.0)
{
    if (maxPoints <= 0 || in.size() <= maxPoints) {
        return in;
    }

    // If toleranceMeters <= 0, fall back to uniform sampling
    if (toleranceMeters <= 0.0) {
        QList<QGeoCoordinate> out;
        out.reserve(maxPoints);
        const double step = static_cast<double>(in.size() - 1) / static_cast<double>(maxPoints - 1);
        for (int i = 0; i < maxPoints; ++i) {
            int idx = static_cast<int>(std::round(i * step));
            if (idx >= in.size()) {
                idx = in.size() - 1;
            }
            out.append(in.at(idx));
        }
        return out;
    }

    // DP implementation using local ENU projection around first point
    const double lat0 = qDegreesToRadians(in.first().latitude());
    auto toXY = [lat0](const QGeoCoordinate& c) {
        const double x = qDegreesToRadians(c.longitude()) * cos(lat0) * 6371000.0;
        const double y = qDegreesToRadians(c.latitude()) * 6371000.0;
        return QPointF(x, y);
    };

    const int n = in.size();
    QVector<QPointF> pts;
    pts.reserve(n);
    for (const auto& c : in) {
        pts.append(toXY(c));
    }

    QVector<bool> keep(n, false);
    keep[0] = keep[n - 1] = true;

    struct Seg { int s; int e; };
    QVector<Seg> stack;
    stack.append({0, n - 1});

    auto perpDist = [&](const QPointF& p, const QPointF& a, const QPointF& b) -> double {
        const QPointF ab = b - a;
        const double abLen2 = QPointF::dotProduct(ab, ab);
        double t = 0.0;
        if (abLen2 > 0.0) {
            t = QPointF::dotProduct(p - a, ab) / abLen2;
            t = std::clamp(t, 0.0, 1.0);
        }
        const QPointF proj = a + ab * t;
        const QPointF diff = p - proj;
        return std::sqrt(QPointF::dotProduct(diff, diff));
    };

    while (!stack.isEmpty()) {
        Seg seg = stack.back();
        stack.pop_back();
        double maxD = 0.0;
        int idx = -1;
        for (int i = seg.s + 1; i < seg.e; ++i) {
            double d = perpDist(pts[i], pts[seg.s], pts[seg.e]);
            if (d > maxD) {
                maxD = d;
                idx = i;
            }
        }
        if (idx >= 0 && maxD > toleranceMeters) {
            keep[idx] = true;
            stack.append({seg.s, idx});
            stack.append({idx, seg.e});
        }
    }

    QList<QGeoCoordinate> simplified;
    simplified.reserve(n);
    for (int i = 0; i < n; ++i) {
        if (keep[i]) {
            simplified.append(in[i]);
        }
    }

    // If still too many points, fallback to uniform sampling
    if (simplified.size() > maxPoints) {
        QList<QGeoCoordinate> out;
        out.reserve(maxPoints);
        const double step = static_cast<double>(simplified.size() - 1) / static_cast<double>(maxPoints - 1);
        for (int i = 0; i < maxPoints; ++i) {
            int idx = static_cast<int>(std::round(i * step));
            if (idx >= simplified.size()) idx = simplified.size() - 1;
            out.append(simplified.at(idx));
        }
        return out;
    }
    return simplified;
}

static QRectF boundingRectFor(const QList<QGeoCoordinate>& verts)
{
    if (verts.isEmpty()) {
        return QRectF();
    }
    double minLon = verts.first().longitude();
    double maxLon = minLon;
    double minLat = verts.first().latitude();
    double maxLat = minLat;

    for (const auto& v : verts) {
        minLon = std::min(minLon, v.longitude());
        maxLon = std::max(maxLon, v.longitude());
        minLat = std::min(minLat, v.latitude());
        maxLat = std::max(maxLat, v.latitude());
    }
    return QRectF(QPointF(minLon, minLat), QPointF(maxLon, maxLat));
}

static double rectArea(const QRectF& r)
{
    return std::abs(r.width() * r.height());
}

static double rectIntersectionArea(const QRectF& a, const QRectF& b)
{
    QRectF inter = a.intersected(b);
    if (inter.isNull()) {
        return 0.0;
    }
    return rectArea(inter);
}

FlightZoneManager::FlightZoneManager() : manager(new QNetworkAccessManager(this))
{
    qInfo(FlightZoneManagerLog) << "FlightZoneManager Start";
    // 0 = USB, 1 = Online

    _toolbox = qgcApp()->toolbox();
    _settingsManager = _toolbox->settingsManager();

    //24시간 지나면 파일 자동삭제하는 부분
    autoDeleteUSBFile();

    // connect(&_timer, &QTimer::timeout, this, &FlightZoneManager::updatePolygonVisibility);
    // _timer.start(1000);

    connect(manager, &QNetworkAccessManager::finished, this, &FlightZoneManager::onReplyFinished);
    //Start Read GeoJson data from internet

    //Check Zoom Value
    connect(&_zoomTimer, &QTimer::timeout, this, &FlightZoneManager::checkCurrentZoomValue);
    _zoomTimer.start(1000);

    geoCoordinate = qGroundControlQmlGlobal->flightMapPosition();

    qInfo(FlightZoneManagerLog) << "init flightmapPos = " << qGroundControlQmlGlobal->flightMapPosition().latitude() << "," << qGroundControlQmlGlobal->flightMapPosition().longitude();
    qInfo(FlightZoneManagerLog) << "init geoCoord = " << geoCoordinate.latitude() << "," << geoCoordinate.longitude();


    connect(&_distanceTimer, &QTimer::timeout, this, [this]() {
        MultiVehicleManager* manager = qgcApp()->toolbox()->multiVehicleManager();
        if (!manager || !manager->activeVehicle()) return;

        double droneLat = manager->activeVehicle()->latitude();
        double droneLon = manager->activeVehicle()->longitude();
        double droneAlt = manager->activeVehicle()->altitudeRelative()->rawValue().toDouble();
        double droneAmsl = manager->activeVehicle()->altitudeAMSL()->rawValue().toDouble();
        _snapDrone();

        double alarmDistance = _settingsManager->flyViewSettings()->alarmDistance()->rawValue().toDouble();

        QList<Polyhedron> noFlyZones;
        QList<AqgcZoneMeta> zoneMeta;
        {
            QReadLocker locker(&_zoneLock);     // both lists from the same reload (AQGC: index-based name / class)
            noFlyZones = _noFlyZoneList;
            zoneMeta = _noFlyZoneMeta;        // Polyhedron 리스트 복사
        }

        // 백그라운드에서 거리 계산
        QtConcurrent::run([=]() {
            try {
                checkDroneAndGeoZoneSafe(noFlyZones, zoneMeta, droneLat, droneLon, droneAlt, droneAmsl, alarmDistance);
            }catch (const std::exception& e) {
                qWarning() << "Exception in checkDroneAndGeoZoneSafe QtConcurrent::run:" << e.what();
            } catch (...) {
                qWarning() << "Unknown exception in checkDroneAndGeoZoneSafe QtConcurrent::run";
            }
        });
    });


    // My zones live in the save folder: follow a folder change (S90) at once (code review 10 #12)
    // queued: the folders of a new save path are made by another slot of the same change, after this one would run
    // (code review 10 high-2, nit)
    connect(_settingsManager->appSettings(), &AppSettings::savePathsChanged, this, &FlightZoneManager::_onSavePathChanged, Qt::QueuedConnection);

    MultiVehicleManager* manager = qgcApp()->toolbox()->multiVehicleManager();
    connect(manager, &MultiVehicleManager::activeVehicleChanged, this, [this]() {
        Vehicle* vehicle = qgcApp()->toolbox()->multiVehicleManager()->activeVehicle();
        if (!vehicle)
            return;

        if (!_distanceTimer.isActive()) {
            qInfo(FlightZoneManagerLog) << "Starting _distanceTimer after Vehicle connected.";
            _distanceTimer.start(1000);
        }
    });

    //시작시 한번 호출

    QTimer::singleShot(10000, this, [=]() { // 테스트용으로 10초 딜레이
        start();
    });
    //    start();

    // Cap map tile memory cache to reduce RAM
    getQGCMapEngine()->setMaxMemCache(64); // MB

    setReduceVerticesEnabled(false);
}

void FlightZoneManager::autoDeleteUSBFile()
{
    qInfo() << "AutoDelete USB File";

    QString rootPath = _settingsManager->appSettings()->geoZoneSavePath();
    QDir rootDir(rootPath);

    if (!rootDir.exists()) {
        qWarning() << "폴더가 존재하지 않습니다:" << rootPath;
        return;
    }

    // 검사 대상 폴더 목록 (화이트리스트)
    const QSet<QString> targetDirs = {
        "Custom"
    };

    QDateTime currentTime = QDateTime::currentDateTime();

    QFileInfoList subDirs = rootDir.entryInfoList(
        QDir::Dirs | QDir::NoDotAndDotDot
        );

    for (const QFileInfo& dirInfo : subDirs) {

        const QString dirName = dirInfo.fileName();

        // 대상 폴더가 아니면 스킵
        if (!targetDirs.contains(dirName)) {
            qInfo() << "스킵됨 (대상 아님):" << dirName;
            continue;
        }

        QDir subDir(dirInfo.absoluteFilePath());
        qInfo() << "검사 중 폴더:" << subDir.absolutePath();

        QFileInfoList files = subDir.entryInfoList(QDir::Files | QDir::NoSymLinks);

        for (const QFileInfo& fileInfo : files) {
            qint64 diffSecs = fileInfo.lastModified().secsTo(currentTime);

            if (diffSecs >= 86400) {
                if (QFile::remove(fileInfo.absoluteFilePath())) {
                    qInfo() << "삭제됨:" << fileInfo.fileName();
                } else {
                    qWarning() << "삭제 실패:" << fileInfo.fileName();
                }
            }
        }
    }
}


// AQGC (code review 7 #8): zone data may hold circles (a Point with a radius, or an ED-318 "Circle"); the readers know
// only polygons and skipped them without a word, while the data was still taken as complete. Circles become 36-point
// polygons here, MultiPolygons are split when the reader needs single polygons, and what still cannot be read is
// counted so the app does not claim it knows every zone.
static double aqgcNumber(const QJsonValue& v)
{
    return v.isString() ? v.toString().toDouble() : v.toDouble();
}
static QJsonArray aqgcNormalizeZoneFeatures(const QJsonArray& in, bool splitMulti, int* skipped)
{
    QJsonArray out;
    int bad = 0;
    for (const QJsonValue& v : in) {
        if (!v.isObject()) {
            continue;
        }
        QJsonObject feature = v.toObject();
        QJsonObject geometry = feature.value("geometry").toObject();
        const QJsonObject properties = feature.value("properties").toObject();
        const QString type = geometry.value("type").toString();
        if (type == QLatin1String("Polygon")) {
            out.append(feature);
            continue;
        }
        if (type == QLatin1String("MultiPolygon")) {
            if (!splitMulti) {
                out.append(feature);
                continue;
            }
            const QJsonArray polys = geometry.value("coordinates").toArray();
            for (int i = 0; i < polys.size(); i++) {
                QJsonObject g = geometry;           // keeps "layer" (the zone's height band)
                g["type"] = QStringLiteral("Polygon");
                g["coordinates"] = polys.at(i);
                QJsonObject f = feature;
                f["geometry"] = g;
                if (polys.size() > 1 && feature.contains("id")) {
                    f["id"] = feature.value("id").toString() + QStringLiteral("#%1").arg(i);
                }
                out.append(f);
            }
            continue;
        }
        if (type == QLatin1String("Point") || type == QLatin1String("Circle")) {
            QJsonArray c = geometry.value(type == QLatin1String("Circle") && geometry.contains("center") ? "center" : "coordinates").toArray();
            double radius = 0;
            for (const QJsonObject& o : { geometry, properties, geometry.value("extent").toObject(), properties.value("extent").toObject() }) {
                if (radius <= 0 && o.contains("radius")) {
                    radius = aqgcNumber(o.value("radius"));
                }
            }
            if (c.size() >= 2 && radius > 0) {
                const QGeoCoordinate center(aqgcNumber(c.at(1)), aqgcNumber(c.at(0)));
                QJsonArray ring;
                for (int a = 0; a <= 360; a += 10) {
                    const QGeoCoordinate p = center.atDistanceAndAzimuth(radius, a % 360);
                    ring.append(QJsonArray{p.longitude(), p.latitude()});
                }
                QJsonObject f = feature;
                QJsonObject g = geometry;           // keeps "layer" (the zone's height band)
                g["type"] = QStringLiteral("Polygon");
                QJsonArray rings;                   // not QJsonArray{ring}: that is a copy of ring
                rings.append(ring);
                g["coordinates"] = rings;
                g.remove("center");
                g.remove("radius");
                g.remove("extent");
                f["geometry"] = g;
                out.append(f);
                continue;
            }
        }
        bad++;
    }
    if (skipped) {
        *skipped = bad;
    }
    qCDebug(FlightZoneManagerLog) << "zone data:" << in.size() << "features," << out.size() << "areas," << bad << "not readable";
    return out;
}

void FlightZoneManager::onReplyFinished(QNetworkReply *reply) {
    // An older request answered after a newer one was applied: its area is not the current one (code review 7 #9).
    // A reply newer than the last applied one is used even if the timer has sent another since (code review 8 #8);
    // nothing online is applied once a file is the zone source (code review 8 #11).
    if (reply->property("aqgcSeq").isValid()) {
        const int seq = reply->property("aqgcSeq").toInt();
        if (seq <= _onlineAppliedSeq || _settingsManager->flyViewSettings()->dataType()->rawValueString() == QStringLiteral("0")) {
            reply->deleteLater();
            return;
        }
        _onlineAppliedSeq = seq;
    }
    const bool online = reply->property("aqgcSeq").isValid();
    const int  http = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    // Only a FeatureCollection with a "features" array is zone data. A 2xx error object, [] or another shape read as
    // "no zones here": the loaded zones were removed and the area counted as checked (code review 10 #25).
    QJsonDocument jsonDoc;
    bool zoneData = false;
    if (reply->error() == QNetworkReply::NoError) {
        jsonDoc = QJsonDocument::fromJson(reply->readAll());
        // "type" may be left out by a server; when it is there it must be FeatureCollection
        const QJsonValue type = jsonDoc.object().value("type");
        zoneData = (!online || http == 200) && jsonDoc.isObject()
                   && (type.isUndefined() || type.toString() == QStringLiteral("FeatureCollection"))
                   && jsonDoc.object().value("features").isArray();
    }
    if (zoneData && online) {
        _retryDelayMs = 10000;              // the server answers again: next failure waits 10 s (H13)
        _retryNotBeforeMs = 0;
        _refusedFor.clear();
        _downloadedAreaValid = true;        // asked again only when the drone / map leaves this area
        _downloadedArea = QGeoRectangle(QGeoCoordinate(reply->property("aqgcN").toDouble(), reply->property("aqgcW").toDouble()),
                                        QGeoCoordinate(reply->property("aqgcS").toDouble(), reply->property("aqgcE").toDouble()));
    }
    if (zoneData) {
        int skipped = 0;
        {
            // the online reader handles single polygons only (code review 7 #8)
            QJsonObject root = jsonDoc.object();
            root["features"] = aqgcNormalizeZoneFeatures(root.value("features").toArray(), true, &skipped);
            jsonDoc = QJsonDocument(root);
        }

        {
            _setZoneError(skipped > 0 ? tr("%n zone(s) in the data could not be read. Check the zones on the map yourself.", "", skipped) : QString());
            // The new area replaces the zones only now that it is here: start() no longer clears them first, so a
            // moved map or a failed download never leaves a flying drone without its zones (code review 7 #9)
            removeAll();
            _loadMyZones();
            const QGeoRectangle area(QGeoCoordinate(reply->property("aqgcN").toDouble(), reply->property("aqgcW").toDouble()),
                                     QGeoCoordinate(reply->property("aqgcS").toDouble(), reply->property("aqgcE").toDouble()));
            _snapDrone();       // the worker below reads the drone position from this copy
            QtConcurrent::run([=]() {
                try {
                }
                catch(const std::exception& e) {
                    qWarning() << "Exception in onReplyFinished QtConcurrent::run:" << e.what();
                } catch (...) {
                    qWarning() << "Unknown exception onReplyFinished in QtConcurrent::run";
                }
                processJsonFile(jsonDoc);
                // the data of this area is in now: checks may count on it there (not when zones were skipped)
                QMetaObject::invokeMethod(this, [this, area, skipped]() { _setOfficialCoverage(false, skipped == 0 && area.isValid(), area); }, Qt::QueuedConnection);
            });
        }
    } else {
        // AQGC Simple UI shows this in Settings > Map & flight zones (the classic message box is not used there).
        // The zones loaded before stay (they may be of another area: the coverage says where data is known).
        _setOfficialCoverage(false, false);
        const bool redirect = online && http >= 300 && http < 400;
        if (redirect) {
            // the request is never sent on to another address (it carries the key): not "unreadable data" (H13)
            _setZoneError(tr("The zone server sent the request to another address (HTTP %1). The app does not follow it: check the zone server address.").arg(http));
        } else if (reply->error() == QNetworkReply::NoError) {
            _setZoneError(tr("The zone server sent data that cannot be read."));
        } else {
            _setZoneError(http == 401 || http == 403 ? tr("The zone server refused the API key.")
                                                     : tr("Zones cannot be downloaded: %1").arg(reply->errorString()));
        }
        QString msg = tr("Cannot access GeoZone data.<br>Please check local files or internet connection.");
        CustomQmlInterface::instance()->geoAwarenessMessage(msg);
        // try the area again: the map-move check (2 km) would not ask for it again, so a drone flying on kept the
        // old area's zones with no retry (code review 10 #29). Not if a newer request was sent meanwhile, nor after
        // a switch to a zone file.
        // A busy server (429 / 5xx) or a lost connection is asked again later and later (10 s doubled up to 5 min,
        // or its Retry-After), not every 10 s (code review 10 high re-run H13). A refused key or a redirect is not
        // asked again until the key or the address changes, or Reload (the 1 s map / drone checks too).
        if (online && (http == 401 || http == 403 || redirect)) {
            _refusedFor = _onlineSignature();
        }
        if (online && http != 401 && http != 403 && !redirect) {
            const int seq = reply->property("aqgcSeq").toInt();
            qint64 delay = _retryDelayMs;
            bool retryAfterOk = false;
            const qint64 retryAfterS = reply->rawHeader("Retry-After").trimmed().toLongLong(&retryAfterOk);
            if (retryAfterOk && retryAfterS > 0) {
                delay = qBound<qint64>(10, retryAfterS, 600) * 1000;     // bound first: a huge header overflowed

            }
            _retryDelayMs = qMin<qint64>(_retryDelayMs * 2, 300000);
            _retryNotBeforeMs = QDateTime::currentMSecsSinceEpoch() + delay;
            qCInfo(FlightZoneManagerLog) << "Zone download failed (HTTP" << http << "): next try in" << delay / 1000 << "s";
            QTimer::singleShot(static_cast<int>(delay), this, [this, seq]() {
                if (seq == _onlineRequestSeq && _settingsManager->flyViewSettings()->dataType()->rawValueString() != QStringLiteral("0")) {
                    qCInfo(FlightZoneManagerLog) << "Zone download failed: trying again";
                    _retryNotBeforeMs = 0;
                    // not start(): it clears the error, and the in-flight "no zone data" banner went away for the
                    // whole retry (code review 10 high #4). Coverage is already unknown here.
                    getOnlineGeoJsonData();
                }
            });
        }
    }
    reply->deleteLater();
}



// Helper 함수: 위경고도와 고도를 Cartesian 좌표로 변환
Point_3 latLonAltToCartesian(double lat, double lon, double alt) {
    constexpr double earthRadius = 6371000.0; // 평균 지구 반지름 (미터)
    double radLat = lat * M_PI / 180.0;
    double radLon = lon * M_PI / 180.0;
    double x = (earthRadius + alt) * cos(radLat) * cos(radLon);
    double y = (earthRadius + alt) * cos(radLat) * sin(radLon);
    double z = (earthRadius + alt) * sin(radLat);
    return Point_3(x, y, z);
}

// Polyhedron 내부 확인 및 로그 출력
bool checkPointInsidePolyhedron(const Polyhedron& polyhedron, const Point_3& point) {

    bool ret = false;
    try {

        Point_inside inside(polyhedron);
        if (inside(point) == CGAL::ON_BOUNDED_SIDE) {
            ret = true;
            //qInfo() << "The point is inside the polyhedron.";
        } else {
            ret = false;
            //qInfo() << "The point is outside the polyhedron.";
        }
        return ret;
    }
    catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return ret;
    }
}

void createPolyhedron(const std::vector<Point_3>& vertices, Polyhedron& polyhedron) {
    // a prism needs 3 corners (6 vertices): a My zone with 3 corners (S32 minimum, stored without a closing point)
    // was refused below 8 and then gave no in-flight warning (code review round 5, cut V08)
    if (vertices.size() < 6 || vertices.size() % 2 != 0) {
        throw std::runtime_error("Vertices must be even and at least 6 to form a closed polyhedron.");
    }

    CGAL::Polyhedron_incremental_builder_3<Polyhedron::HalfedgeDS> builder(polyhedron.hds(), true);
    builder.begin_surface(vertices.size(), vertices.size());

    std::vector<size_t> v_indices;

    // 정점 추가
    for (size_t i = 0; i < vertices.size(); ++i) {
        builder.add_vertex(vertices[i]);
        v_indices.push_back(i);
    }

    size_t half_size = vertices.size() / 2;

    // ?? 윗면 (삼각형으로 구성)
    for (size_t i = 1; i < half_size - 1; ++i) {
        builder.begin_facet();
        builder.add_vertex_to_facet(v_indices[0]);
        builder.add_vertex_to_facet(v_indices[i + 1]);
        builder.add_vertex_to_facet(v_indices[i]);
        builder.end_facet();
    }

    // ?? 아랫면 (삼각형으로 구성)
    for (size_t i = 1; i < half_size - 1; ++i) {
        builder.begin_facet();
        builder.add_vertex_to_facet(v_indices[half_size]);
        builder.add_vertex_to_facet(v_indices[half_size + i]);
        builder.add_vertex_to_facet(v_indices[half_size + i + 1]);
        builder.end_facet();
    }

    // ?? 측면 (각 변을 두 개의 삼각형으로 구성)
    for (size_t i = 0; i < half_size; ++i) {
        size_t next = (i + 1) % half_size;

        // // 삼각형 1
        builder.begin_facet();
        builder.add_vertex_to_facet(v_indices[i]);
        builder.add_vertex_to_facet(v_indices[next]);
        builder.add_vertex_to_facet(v_indices[next + half_size]);
        builder.end_facet();

        // 삼각형 2
        builder.begin_facet();
        builder.add_vertex_to_facet(v_indices[i]);
        builder.add_vertex_to_facet(v_indices[next + half_size]);
        builder.add_vertex_to_facet(v_indices[i + half_size]);
        builder.end_facet();


    }

    builder.end_surface();

    if (!polyhedron.is_valid() || !polyhedron.is_closed()) {
        qInfo() << "Error: Invalid or non-closed polyhedron.";
        throw std::runtime_error("Error: Invalid or non-closed polyhedron.");
    }
}

static Polyhedron createPolyhedronFromZone(const QList<NoFlyZone>& zone)
{
    Polyhedron poly;
    if (zone.size() < 3) {
        return poly;
    }

    std::vector<Point_3> baseVertices;
    std::vector<Point_3> topVertices;
    baseVertices.reserve(zone.size());
    topVertices.reserve(zone.size());

    for (const NoFlyZone& z : zone) {
        double floor = z.altitudeFloor;
        double ceiling = z.altitudeCeiling;
        if (floor == 0 && ceiling == 0) {
            ceiling = 100000;
        }
        baseVertices.push_back(latLonAltToCartesian(z.coordinate.latitude(), z.coordinate.longitude(), floor));
        topVertices.push_back(latLonAltToCartesian(z.coordinate.latitude(), z.coordinate.longitude(), ceiling));
    }

    if (baseVertices.size() < 3 || topVertices.size() < 3) {
        return poly;
    }

    std::vector<Point_3> vertices;
    vertices.reserve(baseVertices.size() + topVertices.size());
    vertices.insert(vertices.end(), baseVertices.begin(), baseVertices.end());
    vertices.insert(vertices.end(), topVertices.begin(), topVertices.end());

    try {
        createPolyhedron(vertices, poly);
    } catch (...) {
        poly.clear();
    }
    return poly;
}



void FlightZoneManager::generateNoFlyZones(QList<std::tuple<QList<QGeoCoordinate>, double, double>> parsedPolygons, QList<AqgcZoneMeta> metas)
{
    try {
        if (parsedPolygons.count() > 0) {
            int metaIdx = -1;
            for (const auto& polyData : parsedPolygons) {
                ++metaIdx;
                const QList<QGeoCoordinate>& coords = std::get<0>(polyData);

                std::vector<Point_3> vertices;
                std::vector<Point_3> baseVertices;
                std::vector<Point_3> topVertices;
                Polyhedron P; // 거리측정
                Polyhedron polyhedron; // 내부 측정

                double floor = std::get<1>(polyData);
                double ceiling = std::get<2>(polyData);
                if (floor == 0 && ceiling == 0) {
                    floor = 0;
                    ceiling = 100000;
                }

                for (const QGeoCoordinate& coord : coords) {

                    if (!coord.isValid()) continue;

                    double lat = coord.latitude();
                    double lon = coord.longitude();

                    if (!coord.isValid() || std::isnan(lat) || std::isnan(lon)) {
                        qWarning() << "Invalid coordinate skipped:" << coord;
                        continue;
                    }

                    baseVertices.push_back(latLonAltToCartesian(lat, lon, floor));
                    topVertices.push_back(latLonAltToCartesian(lat, lon, ceiling));

                }

                if(baseVertices.size() > 0 && topVertices.size() > 0) {
                    // 거리 측정
                    // Create bottom face (base polygon)

                    if (baseVertices.size() < 3 || topVertices.size() < 3) {
                        qWarning() << "Not enough vertices to form polyhedron.";
                        continue;
                    }


                    for (size_t i = 0; i < baseVertices.size() - 2; ++i) {
                        P.make_triangle(baseVertices[0], baseVertices[i + 1], baseVertices[i + 2]);
                    }

                    // Create top face (top polygon)
                    for (size_t i = 0; i < topVertices.size() - 2; ++i) {
                        P.make_triangle(topVertices[0], topVertices[i + 1], topVertices[i + 2]);
                    }

                    // Create side faces (connect base and top vertices)
                    for (size_t i = 0; i < baseVertices.size(); ++i) {
                        size_t next = (i + 1) % baseVertices.size(); // Wrap around to the first vertex
                        P.make_triangle(baseVertices[i], baseVertices[next], topVertices[i]); // Side triangle 1
                        P.make_triangle(baseVertices[next], topVertices[next], topVertices[i]); // Side triangle 2
                    }

                    // AABB_tree tree(faces(P).first, faces(P).second, P);
                    // tree.accelerate_distance_queries();

                    // auto tree = QSharedPointer<AABB_tree>::create(faces(P).first, faces(P).second, P);
                    // tree->accelerate_distance_queries();

                    // ? 밑면을 먼저 추가
                    vertices.insert(vertices.end(), baseVertices.begin(), baseVertices.end());

                    // ? 윗면을 나중에 추가
                    vertices.insert(vertices.end(), topVertices.begin(), topVertices.end());

                    createPolyhedron(vertices, polyhedron);

                    if (polyhedron.empty()) {
                        qWarning() << "빈 폴리곤입니다.";
                        return;
                    }

                    QWriteLocker locker(&_zoneLock);
                    if (!containsPolyhedron(_noFlyZoneList, polyhedron)) {
                        _noFlyZoneList.append(polyhedron);
                        _noFlyZoneMeta.append(metaIdx < metas.size() ? metas[metaIdx] : AqgcZoneMeta());
                    }
                }
            }
        }
    } catch (const std::exception& e) {
        qWarning() << "generateNoFlyZones 내부 예외:" << e.what();
    } catch (...) {
        qWarning() << "generateNoFlyZones 내부 알 수 없는 예외";
    }
}

bool FlightZoneManager::containsPolyhedron(const QList<Polyhedron>& list, const Polyhedron& poly) {
    for (const auto& p : list) {
        if (isSamePolyhedron(p, poly))
            return true;
    }
    return false;
}

bool FlightZoneManager::isSamePolyhedron(const Polyhedron& a, const Polyhedron& b) {
    if (a.size_of_vertices() != b.size_of_vertices()) return false;

    // 아주 간단하게 각 vertex 좌표가 일치하는지 비교 (순서 무시)
    std::set<Point_3> verticesA, verticesB;

    for (auto v = a.vertices_begin(); v != a.vertices_end(); ++v)
        verticesA.insert(v->point());

    for (auto v = b.vertices_begin(); v != b.vertices_end(); ++v)
        verticesB.insert(v->point());

    return verticesA == verticesB;
}

std::vector<AABB_tree> _noFlyZoneTrees;
typedef Polyhedron::Facet_const_iterator Face_iterator;
void FlightZoneManager::buildAABBTreeForAllZones()
{
    _zoneAABBTree.clear();

    for (const Polyhedron& poly : _noFlyZoneList) {
        if (poly.empty()) {
            qWarning() << "Empty polyhedron found, skipping.";
            continue;
        }

        // 여기서 Facet_const_iterator 타입 명확히 지정
        // Polyhedron::Facet_const_iterator faces_begin = poly.facets_begin();
        // Polyhedron::Facet_const_iterator faces_end = poly.facets_end();

        auto faces_begin = poly.faces_begin();
        auto faces_end = poly.faces_end();

        if (faces_begin == faces_end) {
            qWarning() << "Polyhedron has no faces, skipping.";
            continue;
        }

        // AABB_tree 생성
        //AABB_tree tree(faces_begin, faces_end, poly);
        //Tree tree(faces_begin, faces_end, poly);

        auto range = faces(poly);
        auto tree = std::make_shared<AABB_tree>(range.begin(), range.end(), poly);
        tree->accelerate_distance_queries();

        int faceCount = std::distance(poly.faces_begin(), poly.faces_end());
        qDebug() << "poly face count:" << faceCount;

        if (tree->size() == 0) {
            qWarning() << "AABB tree contains no primitives, skipping.";
            continue;
        }


        _zoneAABBTree.push_back(tree);
    }
}



Point_3 FlightZoneManager::approximatePolyhedronCenter(const Polyhedron& poly) {
    CGAL::Bbox_3 bbox = CGAL::bbox_3(poly.points_begin(), poly.points_end());
    double cx = (bbox.xmin() + bbox.xmax()) / 2.0;
    double cy = (bbox.ymin() + bbox.ymax()) / 2.0;
    double cz = (bbox.zmin() + bbox.zmax()) / 2.0;
    return Point_3(cx, cy, cz);
}



void FlightZoneManager::checkDroneAndGeoZoneSafe(const QList<Polyhedron>& zoneList, const QList<AqgcZoneMeta>& meta,
                                                 double lat, double lon, double alt, double amsl,
                                                 double alarmDistance)
{
    // worker thread: only the values the main thread read (the Vehicle may be deleted meanwhile, round 6 #12)
    QtConcurrent::run([=]() {
        try {
            {
                {
                    double droneLat = lat;  // Drone's latitude
                    double droneLon = lon;  // Drone's longitude
                    double droneAlt = alt;  // Drone's altitude

                    if (std::isnan(droneLat) || std::isnan(droneLon) || std::isnan(droneAlt)) {
                        //qWarning() << "Received NaN for vehicle position. Using default values.";
                        droneLat = 0.0; // Default values to handle the NaN case
                        droneLon = 0.0;
                        droneAlt = 0.0;
                    }

                    // 등록한 드론의 위치를 가져와야함

                    // Convert drone's position to Cartesian coordinates
                    const Point_3 dronePointRel = latLonAltToCartesian(droneLat, droneLon, droneAlt);

                    // AQGC Simple UI: one structured result per check (zoneStatus signal)
                    // AMSL bands (ED-318 AMSL / WGS84) are compared with the drone's altitude above sea level
                    double droneAmsl = amsl;
                    if (std::isnan(droneAmsl)) droneAmsl = droneAlt;
                    const Point_3 dronePointAmsl = latLonAltToCartesian(droneLat, droneLon, droneAmsl);
                    auto rankOf = [&meta](int idx) {
                        if (idx < 0 || idx >= meta.size()) return 3;
                        const AqgcZoneMeta& m = meta[idx];
                        return (m.cls == 1 || m.noEntry) ? 0 : m.cls == 2 ? 1 : m.cls == 4 ? 2 : 3;
                    };
                    int insideIdx = -1, nearIdx = -1;
                    double nearDist = std::numeric_limits<double>::max();
                    int zoneIdx = -1;

                    for (const Polyhedron& poly : zoneList) {
                        ++zoneIdx;
                        const double zoneAlarm = zoneIdx < meta.size() && meta[zoneIdx].warn > 0 ? meta[zoneIdx].warn : alarmDistance;
                        const Point_3& dronePoint = zoneIdx < meta.size() && meta[zoneIdx].amsl ? dronePointAmsl : dronePointRel;

                        bool inside = checkPointInsidePolyhedron(poly, dronePoint);
                        if (inside) {
                            if (insideIdx < 0 || rankOf(zoneIdx) < rankOf(insideIdx)) {
                                insideIdx = zoneIdx;
                            }
                            QMetaObject::invokeMethod(CustomQmlInterface::instance(), [=]() {
                                CustomQmlInterface::instance()->geoAwarenessMessage("Drone is inside GeoZone!");
                            }, Qt::QueuedConnection);
                            continue; // 이미 알림 줬으면 거리 체크는 스킵 가능
                        }

                        // Quick skip by the distance to the zone's bounding box: never more than the real distance.
                        // The nearest vertex was used before, which skipped a large zone whose side (face) was close
                        // while all its corners were far away: no approach warning (code review round 3 #10).
                        double lo[3] = { std::numeric_limits<double>::max(), std::numeric_limits<double>::max(), std::numeric_limits<double>::max() };
                        double hi[3] = { -std::numeric_limits<double>::max(), -std::numeric_limits<double>::max(), -std::numeric_limits<double>::max() };
                        for (auto v = poly.vertices_begin(); v != poly.vertices_end(); ++v) {
                            const double c[3] = { CGAL::to_double(v->point().x()), CGAL::to_double(v->point().y()), CGAL::to_double(v->point().z()) };
                            for (int k = 0; k < 3; ++k) { lo[k] = std::min(lo[k], c[k]); hi[k] = std::max(hi[k], c[k]); }
                        }
                        const double p[3] = { CGAL::to_double(dronePoint.x()), CGAL::to_double(dronePoint.y()), CGAL::to_double(dronePoint.z()) };
                        double boxSquaredDist = 0.0;
                        for (int k = 0; k < 3; ++k) {
                            const double d = p[k] < lo[k] ? lo[k] - p[k] : p[k] > hi[k] ? p[k] - hi[k] : 0.0;
                            boxSquaredDist += d * d;
                        }
                        if (std::sqrt(boxSquaredDist) > std::max(alarmDistance, zoneAlarm) + 200) {
                            continue;
                        }

                        //qInfo() << "minDist == " << minDist;

                        // 4. 진짜로 가까운 경우에만 AABB_tree 생성
                        AABB_tree tree(faces(poly).first, faces(poly).second, poly);
                        tree.accelerate_distance_queries();

                        double exactDist = std::sqrt(tree.squared_distance(dronePoint));

                        // the most restrictive zone within its warning distance, then the closest one
                        if (exactDist <= zoneAlarm && (nearIdx < 0 || rankOf(zoneIdx) < rankOf(nearIdx)
                                                       || (rankOf(zoneIdx) == rankOf(nearIdx) && exactDist < nearDist))) {
                            nearDist = exactDist;
                            nearIdx = zoneIdx;
                        }
                        if (exactDist <= alarmDistance) {
                            QString msg = QString("The distance between the aircraft and GeoZone is close. Distance : %1M").arg(exactDist);
                            QMetaObject::invokeMethod(CustomQmlInterface::instance(), [msg]() {
                                CustomQmlInterface::instance()->geoAwarenessMessage(msg);
                            }, Qt::QueuedConnection);
                        }
                    }
                    {
                        const int idx = insideIdx >= 0 ? insideIdx : nearIdx;
                        const int level = insideIdx >= 0 ? 2 : nearIdx >= 0 ? 1 : 0;
                        const QString name = idx >= 0 && idx < meta.size() ? meta[idx].name : QString();
                        const int cls = idx >= 0 && idx < meta.size() ? meta[idx].cls : 0;
                        const bool noEntry = idx >= 0 && idx < meta.size() && meta[idx].noEntry;
                        const double dist = level == 1 ? nearDist : 0.0;
                        QMetaObject::invokeMethod(this, [this, level, dist, name, cls, noEntry]() {
                            _setZoneStatus(level, dist, name, cls, noEntry);
                        }, Qt::QueuedConnection);
                    }
                }
            }
        }catch (const std::exception& e) {
            qWarning() << "Exception in checkDroneAndGeoZoneSafe Method QtConcurrent::run:" << e.what();
        } catch (...) {
            qWarning() << "Unknown exception in checkDroneAndGeoZoneSafe Method QtConcurrent::run";
        }
    });
}

void FlightZoneManager::checkDroneAndGeoZone() {
    try {
        double alarmDistance = _settingsManager->flyViewSettings()->alarmDistance()->rawValue().toDouble();
        MultiVehicleManager* manager = qgcApp()->toolbox()->multiVehicleManager();
        if(manager){
            if(manager->activeVehicle()){
                if(_noFlyZoneList.count() > 0) {
                    _zoneLock.lockForRead();
                    for (const Polyhedron& p : _noFlyZoneList) {

                        //const Polyhedron& p = zone.polyhedron;

                        // Drone's position (lat/lon/alt) for example
                        double droneLat = 0.0;  // Drone's latitude
                        double droneLon = 0.0; // Drone's longitude
                        double droneAlt = 0.0;  // Drone's altitude

                        droneLat = manager->activeVehicle()->latitude();
                        droneLon = manager->activeVehicle()->longitude();

                        droneAlt = manager->activeVehicle()->altitudeRelative()->rawValue().toDouble();

                        if (std::isnan(droneLat) || std::isnan(droneLon) || std::isnan(droneAlt)) {
                            //qWarning() << "Received NaN for vehicle position. Using default values.";
                            droneLat = 0.0; // Default values to handle the NaN case
                            droneLon = 0.0;
                            droneAlt = 0.0;
                        }

                        // 등록한 드론의 위치를 가져와야함

                        AABB_tree tree(faces(p).first, faces(p).second, p);
                        tree.accelerate_distance_queries();

                        // Convert drone's position to Cartesian coordinates
                        Point_3 dronePosition = latLonAltToCartesian(droneLat, droneLon, droneAlt);

                        // Query the distance between the drone's position and the polyhedron
                        double distance = std::sqrt(tree.squared_distance(dronePosition)); // distance in meters
                        if (std::isnan(dronePosition.x()) || std::isnan(dronePosition.y()) || std::isnan(dronePosition.z())) {
                            qWarning() << "Invalid dronePosition coordinates";
                            continue;
                        }

                        bool inside = checkPointInsidePolyhedron(p, dronePosition);

                        if(inside == true) // Drone is Inside polyhedron
                        {
                            QString msg  = "Drone is inside GeoZone!";
                            //CustomQmlInterface::instance()->geoAwarenessMessage(msg);

                            QMetaObject::invokeMethod(CustomQmlInterface::instance(), [msg]() {
                                CustomQmlInterface::instance()->geoAwarenessMessage(msg);
                            }, Qt::QueuedConnection);
                        }
                        else // Drone is out side polyhedron
                        {
                            if(distance <= alarmDistance) // 지정한 거리값 안에 들어오면 알람을 띄워야됨
                            {
                                //qInfo() << "Inside Index = " << i;
                                QString msg = tr("The distance between the aircraft and GeoZone is close. Distance : %1M").arg(distance);
                                //CustomQmlInterface::instance()->geoAwarenessMessage(msg);

                                QMetaObject::invokeMethod(CustomQmlInterface::instance(), [msg]() {
                                    CustomQmlInterface::instance()->geoAwarenessMessage(msg);
                                }, Qt::QueuedConnection);
                            }
                        }
                    }
                    _zoneLock.unlock();
                }
            }
        }
    }
    catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return;
    }
}

void FlightZoneManager::checkDistanceDroneAndGeoAwareness(){

    try {
        double alarmDistance = _settingsManager->flyViewSettings()->alarmDistance()->rawValue().toDouble();

        QList<Polyhedron> zoneList;
        std::vector<std::shared_ptr<AABB_tree>> zoneTrees;
        {
            QReadLocker locker(&_zoneLock);
            zoneList = _noFlyZoneList;
            zoneTrees = _zoneAABBTree;
        }

        if (zoneTrees.size() < static_cast<size_t>(zoneList.size())) {
            QWriteLocker w(&_zoneLock);
            buildZoneTrees(_noFlyZoneList, _zoneAABBTree);
            zoneTrees = _zoneAABBTree;
        }

        MultiVehicleManager* manager = qgcApp()->toolbox()->multiVehicleManager();
        if (!manager || !manager->activeVehicle()) {
            return;
        }

        // Reload if drone moved >3km to keep 3km view window
        // QGeoCoordinate droneCoord(manager->activeVehicle()->latitude(),
        //                           manager->activeVehicle()->longitude());
        // if (.isValid() && droneCoord.isValid()) {
        //     if (.distanceTo(droneCoord) > 10000) {
        //          = droneCoord;
        //         removeAll();
        //         geoCoordinate = droneCoord;
        //         start();
        //         return;
        //     }
        // } else if (droneCoord.isValid()) {
        //      = droneCoord;
        // }

        Point_3 dronePosition = latLonAltToCartesian(manager->activeVehicle()->latitude(),
                                                     manager->activeVehicle()->longitude(),
                                                     manager->activeVehicle()->altitudeRelative()->rawValue().toDouble());

        for (int idx = 0; idx < zoneList.size(); ++idx) {
            const Polyhedron& poly = zoneList.at(idx);
            if (poly.empty() || idx >= static_cast<int>(zoneTrees.size())) {
                continue;
            }

            const std::shared_ptr<AABB_tree>& tree = zoneTrees.at(idx);
            if (!tree || tree->size() == 0) {
                continue;
            }

            const double distance = std::sqrt(tree->squared_distance(dronePosition));
            const auto inside = CGAL::Side_of_triangle_mesh<Polyhedron, Kernel>(poly);

            if (inside(dronePosition) == CGAL::ON_BOUNDED_SIDE) {
                QString msg  = "Drone is inside GeoZone!";
                QMetaObject::invokeMethod(CustomQmlInterface::instance(), [msg]() {
                    CustomQmlInterface::instance()->geoAwarenessMessage(msg);
                }, Qt::QueuedConnection);
            } else if (distance <= alarmDistance) {
                QString msg = tr("The distance between the aircraft and GeoZone is close. Distance : %1M").arg(distance);
                QMetaObject::invokeMethod(CustomQmlInterface::instance(), [msg]() {
                    CustomQmlInterface::instance()->geoAwarenessMessage(msg);
                }, Qt::QueuedConnection);
            }
        }


    }
    catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return;
    }
}


void FlightZoneManager::fetchGeoJsonDataForRegion(double n, double e, double s, double w)
{
    QString onlineUrl = _settingsManager->flyViewSettings()->onlinePath()->rawValueString();
    QString onlineLicenseKey = _settingsManager->flyViewSettings()->altitudeAngelKey();
    if (onlineLicenseKey.isEmpty()) {
        // no key entered on S46 and none built in (CI builds carry none since code review 9 #15): do not ask the server
        _setZoneError(QString());
        return;
    }
    QString authorizationHeader = "X-AA-ApiKey " + onlineLicenseKey;
    QUrl fullUrl(onlineUrl);
    // the key goes only to Altitude Angel over HTTPS (code review 9 #15): another zone URL gets nothing
    if (!FlyViewSettings::altitudeAngelUrlAllowed(fullUrl)) {
        _setZoneError(tr("The API key is sent only to Altitude Angel over HTTPS: check the zone server address."));
        return;
    }

    QUrlQuery query;
    query.addQueryItem("n", QString::number(n)); // 북쪽 위도
    query.addQueryItem("e", QString::number(e)); // 동쪽 경도
    query.addQueryItem("s", QString::number(s)); // 남쪽 위도
    query.addQueryItem("w", QString::number(w)); // 서쪽 경도
    fullUrl.setQuery(query);

    QNetworkRequest request(fullUrl);
    // a redirect would carry the key header to another address: never follow one
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);

    // Add headers
    request.setRawHeader("Authorization", authorizationHeader.toUtf8());
    request.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");

    // The same area is already being downloaded: wait for it (the zoom timer calls this every second; code review 8 #8)
    const QGeoRectangle area(QGeoCoordinate(n, w), QGeoCoordinate(s, e));
    if (_onlineReply && _onlineReply->isRunning() && _onlineReplyArea == area) {
        return;
    }

    // Send GET request; the reply keeps its area (several requests can be in flight while the map moves)
    QNetworkReply* reply = manager->get(request);
    _onlineReply = reply;
    _onlineReplyArea = area;
    reply->setProperty("aqgcSeq", ++_onlineRequestSeq);
    reply->setProperty("aqgcN", n);
    reply->setProperty("aqgcE", e);
    reply->setProperty("aqgcS", s);
    reply->setProperty("aqgcW", w);
}

QString getExternalStoragePath() {
    // Get the directory for storing external files.
    return QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
}
QString FlightZoneManager::getFilePath() {

    QString savePath = _settingsManager->flyViewSettings()->filePath()->rawValueString();
    //qInfo() << "FlightZoneManger savePath : " << savePath;

#ifdef Q_OS_ANDROID
    // Android에서 파일 경로
    //QString filePath = getExternalStoragePath() + "/map.geojson";
    //QString filePath = "content://com.android.providers.downloads.documents/document/msf%3A87334";
    QString filePath = savePath;
    return filePath;
#else
    // Windows에서 사용자 Documents 폴더 경로
    //QString documentsPath = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation) + "/map.geojson";
    QString documentsPath = savePath;
    return documentsPath ;
#endif
}

void FlightZoneManager::deletePolygon(int index)
{
    //qInfo() << "deletepolygon index" << index;
    if (index < 0 || index > _polygons.count() - 1) {
        return;
    }

    QGCFencePolygon* polygon = qobject_cast<QGCFencePolygon*>(_polygons.removeAt(index));
    if (polygon) {
        polygon->deleteLater(); // 메모리 해제
    }
}

void FlightZoneManager::removeAll(void)
{
    _polygons.clearAndDeleteContents();
    _circles.clearAndDeleteContents();
    geoJsonNameList.clear();
    validTimeList.clear();
    
    QWriteLocker locker(&_zoneLock);
    _noFlyZoneList.clear();
    _noFlyZoneMeta.clear();
    _zoneAABBTree.clear();
    _zoneTriangles.clear();

}

void FlightZoneManager::updateGeoAwareness(){
    QString dataType = _settingsManager->flyViewSettings()->dataType()->rawValueString();
    // Only for online
    if(dataType == "1"){
        if(_polygons.count() > 0) {
            qInfo(FlightZoneManagerLog) << "updateGeoAwareness";
            start();                    // replaced when the reply is in (code review 7 #9)
        }
    }
}
void FlightZoneManager::_updateOnlineZonesExpected()
{
    FlyViewSettings* fvs = _settingsManager->flyViewSettings();
    const bool expected = fvs->dataType()->rawValueString() != QStringLiteral("0")
                          && !fvs->altitudeAngelKey().isEmpty()
                          && FlyViewSettings::altitudeAngelUrlAllowed(QUrl(fvs->onlinePath()->rawValueString()));
    if (expected != _onlineZonesExpected) {
        _onlineZonesExpected = expected;
        emit onlineZonesExpectedChanged();
    }
}

QString FlightZoneManager::_onlineSignature()
{
    FlyViewSettings* fvs = _settingsManager->flyViewSettings();
    return fvs->altitudeAngelKey() + QStringLiteral("|") + fvs->onlinePath()->rawValueString();
}

bool FlightZoneManager::_requestOnlineArea()
{
    if (!_refusedFor.isEmpty()) {
        if (_refusedFor == _onlineSignature()) {
            return false;               // the same key / address was refused: asking again changes nothing
        }
        _refusedFor.clear();
    }
    if (QDateTime::currentMSecsSinceEpoch() < _retryNotBeforeMs) {
        return false;                   // a failed download waits for its retry (H13)
    }
    if (_onlineReply && _onlineReply->isRunning()) {
        return false;
    }
    getOnlineGeoJsonData();
    return true;
}

void FlightZoneManager::checkCurrentZoomValue() {
    _updateOnlineZonesExpected();
    // A flying drone needs the zones where it is, not where the map looks (code review 10 high re-run H4): when it
    // comes within 300 m of the edge of the downloaded area, or is outside it, the area around it is asked for
    // (the request box always holds the drone ±1 km), whatever the map zoom.
    if (_onlineZonesExpected) {
        MultiVehicleManager* dmvm = qgcApp()->toolbox()->multiVehicleManager();
        Vehicle* dv = dmvm ? dmvm->activeVehicle() : nullptr;
        const QGeoCoordinate d = dv && dv->armed() ? dv->coordinate() : QGeoCoordinate();
        if (d.isValid() && !(qFuzzyIsNull(d.latitude()) && qFuzzyIsNull(d.longitude()))) {
            bool inside = _downloadedAreaValid;
            for (int az = 0; inside && az < 360; az += 90) {
                inside = _downloadedArea.contains(d.atDistanceAndAzimuth(300, az));
            }
            if (!inside) {
                _requestOnlineArea();
            }
        }
    }

    double zoom = qGroundControlQmlGlobal->flightMapZoom();

    //qInfo() << "current Zoom value = " << zoom;

    //내가 있는 지도의 가운데 좌표
    QGeoCoordinate mapCoord = qGroundControlQmlGlobal->flightMapPosition();
    QString dataType = _settingsManager->flyViewSettings()->dataType()->rawValueString();
    //  가운데 좌표, zoom값

    //qInfo() << "lat : " << mapCoord.latitude() << "lon : " << mapCoord.longitude();
    //0 = USB, 1 = Online

    if(dataType == "0")
    {
        if(_polygons.count() == 0) { // 이미 생성되어 있음

            //왜 여러번 실행되는지 확인필요
            //qInfo()<< "init polygons";
            geoCoordinate = qGroundControlQmlGlobal->flightMapPosition();
            //start();
        }
    }
    else {
        if(zoom >= 14)  { // 테스트용으로 8 원래는 13
            //qInfo(FlightZoneManagerLog) << "FlightMap zoom Over 12: " << qGroundControlQmlGlobal->flightMapZoom();
            if(_officialPolygonCount() == 0) { // 이미 생성되어 있음 (AQGC: My zones do not count)

                //왜 여러번 실행되는지 확인필요

                // if (_oneTime) {
                //     // 단, isGroundHazard가 false면 한번 더 실행 가능
                //     if (!_isGroundHazard) {
                //         qInfo() << "init polygons (isGroundHazard override)";
                //         geoCoordinate = mapCoord;
                //         start();

                //         // 한 번 실행했으므로 다시 true로 설정
                //         _oneTime = true;
                //     }
                //     return;
                // }

                _oneTime = true;
                //qInfo()<< "init polygons";
                geoCoordinate = mapCoord;
                // not start() every second while an area has no zones: it cleared the zone error (the in-flight
                // "No flight zone data here" banner went away) and asked again with no back-off (H4, H13). The
                // area of the map is asked for once; a failure is tried again by the retry timer.
                if (!_downloadedAreaValid || !_downloadedArea.contains(mapCoord)) {
                    _requestOnlineArea();
                }
            }
            // 여기서 화면 이동시 조건도 추가 필요함

            double distanceMeters = qGroundControlQmlGlobal->flightMapPosition().distanceTo(geoCoordinate);
            if(distanceMeters > 2000) // 2Km 이상 이동 시
            {
                if(_officialPolygonCount() > 0){                // 위치 새로고침 후 생성
                    // not start(): it made the coverage unknown and cleared the zone error until the reply, so a
                    // panned map in flight hid the zones' state (H4). The old zones and their area stay until the
                    // reply replaces them; while a request runs or a retry waits, this is tried again next second.
                    if (_requestOnlineArea()) {
                        geoCoordinate = qGroundControlQmlGlobal->flightMapPosition();
                    }
                }
            }

            // if(qGroundControlQmlGlobal->flightMapPosition() != geoCoordinate) // 위치가 바뀌면
            // {
            //     if(_polygons.count() > 0){                // 위치 새로고침 후 생성
            //         //removeAll();
            //         QGeoCoordinate flightmapPos = qGroundControlQmlGlobal->flightMapPosition();
            //         QGeoCoordinate geoCoord = geoCoordinate;
            //         // qInfo() << "flightmapPos = " << flightmapPos.latitude() << "," << flightmapPos.longitude();
            //         // qInfo() << "geoCoord = " << geoCoordinate.latitude() << "," << geoCoordinate.longitude();
            //         //드론의 로딩이 다 끝나면 불러와야할듯함
            //         geoCoordinate = qGroundControlQmlGlobal->flightMapPosition();
            //         start();
            //     }
            // }
        }
        else if(zoom < 11){
            //qInfo(FlightZoneManagerLog) << "FlightMap zoom less 10: " << qGroundControlQmlGlobal->flightMapZoom();
            // 생성된거 전부 삭제
            // AQGC: keep the My zones (they still block and warn). A flying drone keeps the official zones too: they are
            // its in-flight check, not only map drawing (H4)
            MultiVehicleManager* zmvm = qgcApp()->toolbox()->multiVehicleManager();
            Vehicle* zv = zmvm ? zmvm->activeVehicle() : nullptr;
            if (_officialPolygonCount() > 0 && !(zv && zv->armed())) {
                _removeOfficialZones();
            }

            _oneTime = false;
            _isGroundHazard = false;
        }
    }

// 이거는 qgc를 킨 위치인듯함
#if false
    if(qgcpositionManager) {
        qInfo() << "qgcpositionManager is not null";
        QGeoCoordinate gcsPosition = qgcApp()->toolbox()->qgcPositionManager()->gcsPosition();

        qInfo() << "gcsPosition = " << gcsPosition.latitude() << "," << gcsPosition.longitude() << "," << gcsPosition.altitude();
    }
    else {
        qInfo() << "qgcpositionManager is null";
    }
#endif
}

// 화면 이동 시

void FlightZoneManager::updatePolygonVisibility() {

    // validTimeList valid_from과 valid_to는 이 리스트에 저장되어 있음

    // 읽어온 파일과 현재 시간과 비교
    // 만약 validto를 넘으면 넘은 polygon을 삭제
    // 만약 validfrom 시간에 들어오면 그 들어온 polygon을 생성

    // 현재 시간
    QDateTime currentTime = QDateTime::currentDateTime();

    QString dataType = _settingsManager->flyViewSettings()->dataType()->rawValueString();

    //USB일때만 동작하도록.
    if(dataType == "0"){
        for(int i = 0; i < validTimeList.size(); ++i){
            auto& timeData = validTimeList[i];

            QDateTime validFrom = timeData.validFrom;
            QDateTime validTo = timeData.validTo;
            //qInfo() << timeData.polygonid;
            //qInfo() << "currentTime : " << currentTime <<"validFrom : " << validFrom << "validTo : " << validTo;

            // 유효기간을 넘었으면 Polygon 삭제
            // 아직 보여주는 시간이 안되었어도 Polygon 삭제
            if(currentTime > validTo) {
                qInfo(FlightZoneManagerLog) << "Delete Index : " << i;
                deletePolygon(i);
                validTimeList.removeAt(i);
                
                --i;
                timeData.isCreated = false;
                qInfo(FlightZoneManagerLog) << "After Delete Polygon count: " << _polygons.count();
                continue;
            }

            //현재 시간이 validFrom에 해당하면 생성
            if (!timeData.isCreated && currentTime >= validFrom && currentTime <= validTo) {
                qInfo(FlightZoneManagerLog) << "Create Polygon for ID: " << timeData.polygonid;
                qInfo(FlightZoneManagerLog) << "시간 지남 index : " << i ;
                //Delete All
                removeAll();
                // AddNew
                processJsonFile(getFilePath());

                timeData.isCreated = true; // 생성 완료 상태 설정
            }
        }
    }
}

QJsonValue findJsonValue(const QJsonValue& value, const QString& key) {
    // 현재 값이 객체인 경우
    if (value.isObject()) {
        QJsonObject obj = value.toObject();

        // 현재 레벨에 키가 있는지 확인
        if (obj.contains(key)) {
            return obj.value(key);
        }

        // 없으면 모든 하위 객체를 재귀 검색
        for (const QString& k : obj.keys()) {
            QJsonValue found = findJsonValue(obj.value(k), key);
            if (!found.isNull() && !found.isUndefined()) {
                return found;
            }
        }
    }
    // 현재 값이 배열인 경우
    else if (value.isArray()) {
        QJsonArray arr = value.toArray();
        for (const QJsonValue& item : arr) {
            QJsonValue found = findJsonValue(item, key);
            if (!found.isNull() && !found.isUndefined()) {
                return found;
            }
        }
    }

    return QJsonValue(); // 못 찾음
}

QVariantList convertToVariantList(const QList<QPointF>& points) {
    QVariantList list;
    for (const QPointF& p : points) {
        list << QVariant::fromValue(QPointF(p.x(), p.y())); // QML에서 Qt.point(x, y)로 받음
    }
    return list;
}

QPointF computeCentroid(const QList<QPointF>& points) {
    if (points.isEmpty())
        return QPointF();

    double sumLat = 0;
    double sumLon = 0;

    for (const QPointF& pt : points) {
        sumLat += pt.y(); // QPointF(x=lon, y=lat)
        sumLon += pt.x();
    }

    return QPointF(sumLon / points.size(), sumLat / points.size());
}

void FlightZoneManager::parseGeometryAndSave(
    const QJsonObject& geometry,
    QGCFencePolygon* polygon,
    QList<NoFlyZone>& noFlyZone,
    double altitudeFloor,
    double altitudeCeiling,
    const QString& validFrom,
    const QString& validTo)
{
    QString type = geometry.value("type").toString();
    QJsonValue coordValue = geometry.value("coordinates");

    if (!coordValue.isArray()) {
        qWarning() << "Invalid geometry: coordinates is not array";
        return;
    }

    QJsonArray coordinates = coordValue.toArray();


    // -----------------------------
    // 1) Polygon 처리
    // -----------------------------
    if (type == "Polygon") {
        for (const QJsonValue& ringValue : coordinates) {
            if (!ringValue.isArray()) continue;
            QJsonArray ring = ringValue.toArray();

            for (const QJsonValue& pointValue : ring) {
                if (!pointValue.isArray()) continue;
                QJsonArray point = pointValue.toArray();
                if (point.size() < 2) continue;

                double lon = point[0].toDouble();
                double lat = point[1].toDouble();

                QGeoCoordinate coord(lat, lon);

                if (!validFrom.isEmpty() && !validTo.isEmpty()) {
                    polygon->appendVertex(coord);
                    noFlyZone.append(NoFlyZone(coord, altitudeFloor, altitudeCeiling));
                }
            }
        }
        return;
    }

// -----------------------------
// 2) MultiPolygon 처리
// -----------------------------

#if false
    if (type == "MultiPolygon") {
        //int polyIndex = 0;

        MultiVehicleManager* manager = qgcApp()->toolbox()->multiVehicleManager();

        if(manager) {
            qInfo() << "Manager lat = " << manager->activeVehicle()->latitude() << " lng = " << manager->activeVehicle()->longitude();
        }
        QGCFencePolygon* subPolygon;
        QVariantList polygonList;
        for (const QJsonValue& polyValue : coordinates) {
            if (!polyValue.isArray()) continue;
            QJsonArray polygonArray = polyValue.toArray();   // polygon 하나

            // **각 polygon마다 새로운 QGCFencePolygon 생성**
            subPolygon = new QGCFencePolygon(false, polygon->parent());
            //subPolygon->setInclusion(polygon->inclusion());
            subPolygon->setcolorInclusion("red");
            subPolygon->setstrokeOpacity(0.7);

            for (const QJsonValue& ringValue : polygonArray) {
                if (!ringValue.isArray()) continue;
                QJsonArray ring = ringValue.toArray();

                for (const QJsonValue& pointValue : ring) {
                    if (!pointValue.isArray()) continue;
                    QJsonArray point = pointValue.toArray();
                    if (point.size() < 2) continue;

                    double lon = point[0].toDouble();
                    double lat = point[1].toDouble();

                    QGeoCoordinate coord(lat, lon);

                    if (!validFrom.isEmpty() && !validTo.isEmpty()) {
                        subPolygon->appendVertex(coord);
                        noFlyZone.append(NoFlyZone(coord, altitudeFloor, altitudeCeiling));

                    }
                }
            }

            // if(allNoFlyZones.count() > 200)
            //     continue;

            
            // **FlightZoneManager의 _polygons 리스트에 추가**
            if (!_polygons.contains(subPolygon))
                _polygons.append(subPolygon);
        }
        return;
    }
#endif
#if true
    if (type == "MultiPolygon") {

        // 드론 위치 가져오기 (copy kept by the main thread: this also runs in a worker thread, round 6 #12)
        const QGeoCoordinate dronePos = _droneSnap();

        double maxDistanceMeters = 10000;   // 10 km

        for (const QJsonValue& polyValue : coordinates) {
            if (!polyValue.isArray()) continue;
            QJsonArray polygonArray = polyValue.toArray();

            bool isInside10km = false;
            QList<QGeoCoordinate> tempVertices;

            // ----- 먼저 거리 체크용으로 vertex만 읽기 -----
            for (const QJsonValue& ringValue : polygonArray) {
                if (!ringValue.isArray()) continue;
                QJsonArray ring = ringValue.toArray();

                for (const QJsonValue& pointValue : ring) {
                    if (!pointValue.isArray()) continue;
                    QJsonArray point = pointValue.toArray();
                    if (point.size() < 2) continue;

                    double lon = point[0].toDouble();
                    double lat = point[1].toDouble();

                    QGeoCoordinate coord(lat, lon);
                    tempVertices.append(coord);

                    if (dronePos.isValid()) {
                        double dist = dronePos.distanceTo(coord);
                        if (dist <= maxDistanceMeters)
                            isInside10km = true;
                    }
                }
            }

            // ----- 10km 밖이면 polygon 아예 생성하지 않음 -----
            if (!isInside10km)
                continue;

            // ----- 여기서부터 실제 객체 생성 (10km 안일 때만) -----
            QGCFencePolygon* subPolygon = new QGCFencePolygon(false, polygon->parent());
            subPolygon->setcolorInclusion("red");
            subPolygon->setstrokeOpacity(0.7);

            //QVector<NoFlyZone> noFlyZone;

            for (const QGeoCoordinate& v : tempVertices) {
                subPolygon->appendVertex(v);
                noFlyZone.append(NoFlyZone(v, altitudeFloor, altitudeCeiling));
            }

            

            if (!_polygons.contains(subPolygon))
                _polygons.append(subPolygon);
        }


        return;
    }


#endif

    qWarning() << "Unsupported geometry type:" << type;
}

// ------------------------------------------------------------------------------------ Read From File

#if true
void FlightZoneManager::processJsonFile(const QString& filePath) {
    if (QThread::currentThread() == thread()) {
        _snapDrone();
    }

    // AQGC Simple UI (bug #41533, user 2026-12-09 option a): the setting's default name ("map.geojson") is not a file the
    // user chose. While no such file exists there is simply no zone file: not an error, so no "No flight zone data here"
    // banner in flight and no red error in S46. A file the user imported (own path) that is gone still is an error.
    const QString defaultPath = _settingsManager->flyViewSettings()->filePath()->rawDefaultValue().toString();
    if (filePath == defaultPath && !QFileInfo::exists(filePath)) {
        _setZoneError(QString());
        return;
    }
    QFile file(filePath);
    if (!file.open(QIODevice::ReadOnly)) {
        _setZoneError(tr("The zone file cannot be opened: %1").arg(QFileInfo(filePath).fileName()));
        QString msg = tr("Cannot access GeoZone data.<br>Please check local files or internet connection.");
        CustomQmlInterface::instance()->geoAwarenessMessage(msg);
        return;
    }

    const QByteArray data = file.readAll();
    file.close();

    QJsonDocument doc = QJsonDocument::fromJson(data);
    if (!doc.isObject()) {
        _setZoneError(tr("The zone file is not valid GeoJSON: %1").arg(QFileInfo(filePath).fileName()));
        qWarning() << "Invalid JSON format";
        QString msg = tr("Cannot access GeoZone data.<br>Please check local files or internet connection.");
        CustomQmlInterface::instance()->geoAwarenessMessage(msg);
        return;
    }

    int skipped = 0;
    const QJsonArray features = aqgcNormalizeZoneFeatures(findJsonValue(doc.isObject() ? QJsonValue(doc.object()) : QJsonValue(doc.array()), "features").toArray(), false, &skipped);
    if (features.isEmpty()) {
        qWarning() << "No features found in GeoZone file";
        if (skipped > 0) {
            _setZoneError(tr("%n zone(s) in the data could not be read. Check the zones on the map yourself.", "", skipped));
        }
        return;
    }

    // a zone that could not be read: the data is not complete, so no check claims "no restricted zone" (code review 7 #8)
    _setZoneError(skipped > 0 ? tr("%n zone(s) in the data could not be read. Check the zones on the map yourself.", "", skipped) : QString());
    // Clear existing polygons to start fresh and show batches incrementally
    removeAll();

    // Prepare fresh containers to avoid unbounded growth between runs
    QList<QList<NoFlyZone>> newNoFlyZones;
    QList<AqgcZoneMeta> newZoneMeta;            // AQGC Simple UI
    QSet<QString> seenIds;
    QList<QList<QGeoCoordinate>> keptVertices;
    QStringList keptSignatures;     // class and height band of each kept zone (same index as keptVertices)
    QList<QGCFencePolygon*> batchPolys;

    validTimeList.clear();
    
    const QDateTime currentTime = QDateTime::currentDateTime();
    const int kMaxZones = INT_MAX; // no cap on number of features
    const double simplifyToleranceMeters = 0.0; // simplify disabled to keep shape integrity
    // Only decimate when reduction is enabled; otherwise keep full resolution
    const int kMaxVerticesPerZone = _reduceVerticesEnabled ? 180 : 300;
    int duplicateZones = 0; // unused now
    int skippedEmpty = 0;
    int skippedFar = 0;
    const int logInterval = 50;
    const int batchSize = 100;
    auto flushBatch = [&]() {
        if (batchPolys.isEmpty()) {
            return;
        }
        // Append batch to model and let UI update between batches
        for (auto* p : batchPolys) {
            _polygons.append(p);
        }
        batchPolys.clear();
        QCoreApplication::processEvents(QEventLoop::AllEvents, 10);
    };

    int processed = 0;
    for (int featureIndex = 0; featureIndex < features.size(); ++featureIndex) {
        const QJsonValue feature = features.at(featureIndex);
        if (!feature.isObject()) {
            continue;
        }

        const QJsonObject featureObj = feature.toObject();
        const QJsonObject geometry = featureObj.value("geometry").toObject();
        const QJsonObject properties = featureObj.value("properties").toObject();
        const QString type = geometry.value("type").toString();
        const QString id = featureObj.value("id").toString();

        if (type != "Polygon" && type != "MultiPolygon") {
            continue;
        }
        if (!id.isEmpty() && seenIds.contains(id)) {
            continue;
        }

        const QJsonArray coordinates = geometry.value("coordinates").toArray();
        if (coordinates.isEmpty()) {
            ++skippedEmpty;
            continue;
        }

        const QJsonObject layer = geometry.value("layer").toObject();

        double altitudeFloor = 0.0;
        double altitudeCeiling = 99999.0;

        const QString lowerRef = layer.value("lowerReference").toString().toUpper();
        const QString upperRef = layer.value("upperReference").toString().toUpper();
        const bool bandAmsl = lowerRef == "AMSL" || lowerRef == "WGS84" || upperRef == "AMSL" || upperRef == "WGS84";
        if (!layer.isEmpty()) {     // was "layer.isEmpty()": the ED-318 height band was never read
            const double unit = layer.value("uom").toString().toLower() == "ft" ? 0.3048 : 1.0;
            if (layer.contains("lower") && layer.value("lower").isDouble()) {
                altitudeFloor = layer.value("lower").toDouble() * unit;
            }

            if (layer.contains("upper") && layer.value("upper").isDouble()) {
                altitudeCeiling = layer.value("upper").toDouble() * unit;
            }
        }

        // const double altitudeFloor = layer.value("lower").toDouble();
        // const double altitudeCeiling = layer.value("upper").toDouble();        

        auto makePolygon = [&](const QList<QGeoCoordinate>& vertices) {
            if (vertices.size() < 3) {
                return static_cast<QGCFencePolygon*>(nullptr);
            }

            auto* poly = new QGCFencePolygon(false /* inclusion */, this);
            poly->setcolorInclusion("red");
            poly->setstrokeOpacity(0.7);
            for (const auto& v : vertices) {
                poly->appendVertex(v);
            }
            if (!id.isEmpty()) {
                poly->setObjectName(id);
            }
            poly->setAltitudeMin(altitudeFloor);
            poly->setAltitudeMax(altitudeCeiling);
            aqgcSetZoneInfo(poly, properties, id);
            if (bandAmsl) {
                poly->setProperty("zoneDetail", (poly->property("zoneDetail").toString() + QStringLiteral(" · ") + tr("heights above sea level")).trimmed());
                poly->setAltitudeFrame(MAV_FRAME_GLOBAL);
            }
            return poly;
        };

        auto makeNoFlyList = [&](const QList<QGeoCoordinate>& vertices) {
            QList<NoFlyZone> out;
            out.reserve(vertices.size());
            for (const auto& v : vertices) {
                out.append(NoFlyZone(v, altitudeFloor, altitudeCeiling));
            }
            return out;
        };

        auto addResult = [&](QGCFencePolygon* poly, QList<NoFlyZone>&& zones) {
            if (!poly || zones.isEmpty()) {
                if (poly) {
                    delete poly;
                }
                return false;
            }
            newNoFlyZones.append(zones);
            newZoneMeta.append({poly->property("zoneName").toString(), poly->property("zoneClass").toInt(), 0, false, bandAmsl});
            ++processed;
            if (!id.isEmpty()) {
                seenIds.insert(id);
            }
            batchPolys.append(poly);
            if (batchPolys.size() >= batchSize) {
                flushBatch();
            }
            return true;
        };

        auto simplifyAndAdd = [&](QList<QGeoCoordinate>& verts) {
        if (verts.isEmpty()) {
            ++skippedFar;
            return;
        }
        if (kMaxVerticesPerZone < INT_MAX) {
            verts = decimateVertices(verts, kMaxVerticesPerZone, simplifyToleranceMeters);
        }
        // A zone is a duplicate only of a kept zone with the same class and height band: a prohibited zone inside a
        // larger zone of another class (e.g. a P zone inside a CTR) must stay (code review 2026-12-04)
        QGCFencePolygon* poly = makePolygon(verts);
        const QString signature = QStringLiteral("%1|%2|%3|%4").arg(poly ? poly->property("zoneClass").toInt() : -1)
                                      .arg(altitudeFloor).arg(altitudeCeiling).arg(bandAmsl ? 1 : 0);
        QList<QList<QGeoCoordinate>> sameKind;
        for (int k = 0; k < keptVertices.size(); ++k) {
            if (keptSignatures.at(k) == signature) {
                sameKind.append(keptVertices.at(k));
            }
        }
        if ((_useOverlapDuplicateCheck && isZoneMostlyDuplicate(verts, sameKind)) || isZoneDuplicate(verts, sameKind)) {
            delete poly;
            ++duplicateZones;
            return;
        }
        auto nfz = makeNoFlyList(verts);
        if (addResult(poly, std::move(nfz))) {
            keptVertices.append(verts);
            keptSignatures.append(signature);
        }
    };

        if (type == "Polygon") {
            QList<QGeoCoordinate> verts;
            for (const QJsonValue& ringValue : coordinates) {
                if (!ringValue.isArray()) continue;
                const QJsonArray ring = ringValue.toArray();
                for (const QJsonValue& pointValue : ring) {
                    if (!pointValue.isArray()) continue;
                    const QJsonArray point = pointValue.toArray();
                    if (point.size() < 2) continue;
                    verts.append(QGeoCoordinate(point[1].toDouble(), point[0].toDouble()));
                }
            }
            simplifyAndAdd(verts);
        } else if (type == "MultiPolygon") {
            for (const QJsonValue& polyValue : coordinates) {
                if (!polyValue.isArray()) continue;
                const QJsonArray polygonArray = polyValue.toArray();

                QList<QGeoCoordinate> verts;
                for (const QJsonValue& ringValue : polygonArray) {
                    if (!ringValue.isArray()) continue;
                    const QJsonArray ring = ringValue.toArray();
                    for (const QJsonValue& pointValue : ring) {
                        if (!pointValue.isArray()) continue;
                        const QJsonArray point = pointValue.toArray();
                        if (point.size() < 2) continue;
                        verts.append(QGeoCoordinate(point[1].toDouble(), point[0].toDouble()));
                    }
                }

                simplifyAndAdd(verts);
                if (processed >= kMaxZones) {
                    break;
                }
            }
        }

        if ((featureIndex + 1) % logInterval == 0) {
            const QString progress = QStringLiteral("GeoParse progress feat=%1/%2 added=%3 dup=%4 empty=%5 far=%6")
                    .arg(featureIndex + 1)
                    .arg(features.size())
                    .arg(processed)
                    .arg(duplicateZones)
                    .arg(skippedEmpty)
                    .arg(skippedFar);
            qInfo(FlightZoneManagerLog) << progress;
            //writeGeoLogLine(progress, _settingsManager);
            
        } else if (featureIndex + 1 == features.size()) {
            // Ensure last batch is logged even if not on interval
            
        }
    }

    // release stored vertices used for duplicate detection
    keptVertices.clear();
    keptSignatures.clear();

    // flush any remaining batch to UI
    flushBatch();

    // Build polyhedra once and free temporary lists
    QList<Polyhedron> newPolyList;
    QList<AqgcZoneMeta> newPolyMeta;
    for (int zi = 0; zi < newNoFlyZones.size(); ++zi) {
        Polyhedron poly = createPolyhedronFromZone(newNoFlyZones[zi]);
        if (!poly.empty()) {
            newPolyList.append(std::move(poly));
            newPolyMeta.append(zi < newZoneMeta.size() ? newZoneMeta[zi] : AqgcZoneMeta());
        }
    }

    {
        QWriteLocker locker(&_zoneLock);
        _noFlyZoneList = newPolyList;
        _noFlyZoneMeta = newPolyMeta;
        buildZoneTrees(_noFlyZoneList, _zoneAABBTree);
    }

    newNoFlyZones.clear();

    logGeoMemoryUsage(QStringLiteral("GeoMem done"));
}


void FlightZoneManager::analyzeMemoryUsage()
{
    qDebug() << "=== Memory Analysis ===";
    qDebug() << "allNoFlyZones cleared/unused";
}

#endif

void FlightZoneManager::logGeoMemoryUsage(const QString& label)
{
    int polyCount = 0;
    int polyOver150 = 0;
    qint64 polyVertices = 0;
    const qint64 bytesPerCoord = static_cast<qint64>(sizeof(QGeoCoordinate));

    for (int i = 0; i < _polygons.count(); ++i) {
        QGCFencePolygon* poly = qobject_cast<QGCFencePolygon*>(_polygons.get(i));
        if (!poly) {
            continue;
        }
        const int v = poly->count();
        polyVertices += v;
        if (v > 150) {
            ++polyOver150;
        }
        ++polyCount;
    }

    int phOver150 = 0;
    qint64 phVertices = 0;
    const qint64 bytesPerPoint3 = static_cast<qint64>(sizeof(Point_3));
    
    for (const auto& ph : _noFlyZoneList) {
        const int v = static_cast<int>(ph.size_of_vertices());
        phVertices += v;
        if (v > 150) {
            ++phOver150;
        }
    }

    const double polyMB = (polyVertices * bytesPerCoord) / (1024.0 * 1024.0);
    const double phMB   = (phVertices * bytesPerPoint3) / (1024.0 * 1024.0);

    qInfo(FlightZoneManagerLog) << label
                                << "| polygons" << polyCount
                                << "verts" << polyVertices
                                << "approxMB" << QString::number(polyMB, 'f', 2)
                                << "over150" << polyOver150
                                << "| polyhedra" << _noFlyZoneList.size()
                                << "verts" << phVertices
                                << "approxMB" << QString::number(phMB, 'f', 2)
                                << "over150" << phOver150;
}

// Build QVariant meshes for QSG renderer
// static bool polygonIntersectsViewport(const QGCFencePolygon* poly, const QRectF& viewportLonLat)
// {
//     if (!poly || viewportLonLat.isNull() || viewportLonLat.width() <= 0 || viewportLonLat.height() <= 0) {
//         return true; // no viewport filtering
//     }
//     double minLon = 180.0, maxLon = -180.0, minLat = 90.0, maxLat = -90.0;
//     for (int v = 0; v < poly->count(); ++v) {
//         QGeoCoordinate c = poly->vertexCoordinate(v);
//         minLon = std::min(minLon, c.longitude());
//         maxLon = std::max(maxLon, c.longitude());
//         minLat = std::min(minLat, c.latitude());
//         maxLat = std::max(maxLat, c.latitude());
//     }
//     QRectF polyRect(minLon, maxLat, maxLon - minLon, maxLat - minLat);
//     return viewportLonLat.intersects(polyRect);
// }


// ------------------------------------------------------------------------------------ Read From Online
void FlightZoneManager::processJsonFile(const QJsonDocument& jsonDoc)
{
    QList<std::tuple<QList<QGeoCoordinate>, QString, QString, QString>> parsedPolygons; // 마지막 QString: id
    QHash<QString, QJsonObject> zonePropsById;                  // AQGC Simple UI: zone name / class
    QHash<QString, QPair<double, double>> zoneBandById;         // floor / ceiling (m)
    QList<std::tuple<QGeoCoordinate, double, QString, QString, QString>> parsedCircles; // 마지막 QString: id

    QList<std::tuple<QList<QGeoCoordinate>, double, double>> parsedNoFlyZone;
    QList<AqgcZoneMeta> parsedNoFlyMeta;                        // AQGC Simple UI: name / class per zone

    const QJsonArray features = jsonDoc["features"].toArray();
    for (const QJsonValue& featureVal : features) {
        const QJsonObject feature = featureVal.toObject();
        const QJsonObject geometry = feature["geometry"].toObject();
        const QString type = geometry["type"].toString();
        const QString id = feature["id"].toString();

        QJsonObject properties = feature.value("properties").toObject();
        QString strokeColor = properties.value("strokeColor").toString();
        QString strokeOpacity = properties.value("strokeOpacity").toString();
        QString category = properties.value("category").toString();

        QJsonObject altitudeCeiling = properties.value("altitudeCeiling").toObject();
        double ceilingMeters = altitudeCeiling.value("meters").toDouble();
        QJsonObject altitudeFloor = properties.value("altitudeFloor").toObject();
        double floorMeters = altitudeFloor.value("meters").toDouble();

        if (type == "Polygon") {
            // Load limit (f6468b33a): large "airspace" features and zones reaching above 500 m are skipped only when
            // they are information zones. A prohibited or authorisation zone is always kept, whatever its category
            // or ceiling, so it is drawn, warned about and blocks take-off / plan sending (code review max finding
            // 12). A zone that starts above 500 m cannot be reached (height limit 120 m) and is skipped.
            if (floorMeters > 500) continue;
            if ((category == "airspace" || ceilingMeters > 500) && aqgcZoneClass(properties) == 3) continue;
            //if(parsedPolygons.count() > 30) continue;

            QJsonArray coordinates = geometry["coordinates"].toArray();
            QList<QGeoCoordinate> polygon;
            for (const QJsonValue& ringVal : coordinates) {
                QJsonArray ring = ringVal.toArray();
                for (const QJsonValue& coordVal : ring) {
                    QJsonArray coordPair = coordVal.toArray();
                    double lon = coordPair[0].toDouble();
                    double lat = coordPair[1].toDouble();
                    polygon.append(QGeoCoordinate(lat, lon));
                }
            }

            // 중복 체크
            bool isDuplicate = false;
            for (const auto& existing : parsedPolygons) {
                const QList<QGeoCoordinate>& existingCoords = std::get<0>(existing);
                const QString& existingColor = std::get<1>(existing);
                const QString& existingOpacity = std::get<2>(existing);
                const QString& existingId = std::get<3>(existing);

                if (id == existingId) {
                    isDuplicate = true;
                    break;
                }

                if (existingCoords.size() != polygon.size() || existingColor != strokeColor || existingOpacity != strokeOpacity)
                    continue;

                bool same = true;
                for (int i = 0; i < polygon.size(); ++i) {
                    if (polygon[i] != existingCoords[i]) {
                        same = false;
                        break;
                    }
                }

                if (same) {
                    isDuplicate = true;
                    break;
                }
            }

            if (!isDuplicate) {
                // qInfo() << "Polygons altitudeFloor === " << floorMeters;
                // qInfo() << "Polygons altitudeCeiliing === " << ceilingMeters;
                parsedPolygons.append(std::make_tuple(polygon, strokeColor, strokeOpacity, id));
                zonePropsById.insert(id, properties);
                zoneBandById.insert(id, qMakePair(floorMeters, ceilingMeters));

                // Add CreatePolyhedron
                parsedNoFlyZone.append(std::make_tuple(polygon, floorMeters, ceilingMeters));
                {
                    AqgcZoneMeta zm;
                    QObject probe;
                    aqgcSetZoneInfo(&probe, properties, id);
                    zm.name = probe.property("zoneName").toString();
                    zm.cls  = probe.property("zoneClass").toInt();
                    parsedNoFlyMeta.append(zm);
                }

            }
        }

#if false
        else if (type == "Point") {
            QJsonArray coordPair = geometry["coordinates"].toArray();
            if (coordPair.size() < 2) continue;

            double lon = coordPair[0].toDouble();
            double lat = coordPair[1].toDouble();
            QGeoCoordinate center(lat, lon);

            double radiusMeters = 0.0;
            if (properties.contains("radius")) {
                radiusMeters = properties.value("radius").toString().toDouble();
            } else if (geometry.contains("radius")) {
                radiusMeters = geometry.value("radius").toString().toDouble();
            }

            // 중복 체크
            bool isDuplicate = false;
            for (const auto& existing : parsedCircles) {
                const QGeoCoordinate& existingCenter = std::get<0>(existing);
                double existingRadius = std::get<1>(existing);
                const QString& existingColor = std::get<2>(existing);
                const QString& existingOpacity = std::get<3>(existing);
                const QString& existingId = std::get<4>(existing);

                if (id == existingId) {
                    isDuplicate = true;
                    break;
                }

                if (existingCenter == center &&
                    qFuzzyCompare(existingRadius + 1, radiusMeters + 1) &&
                    existingColor == strokeColor &&
                    existingOpacity == strokeOpacity)
                {
                    isDuplicate = true;
                    break;
                }
            }

            if (!isDuplicate) {
                //qInfo() << "circle AltitudeCeiling === " << ceilingMeters;
                parsedCircles.append(std::make_tuple(center, radiusMeters, strokeColor, strokeOpacity, id));
            }
        }
#endif
    }

    QtConcurrent::run([=]() {
        try {
            generateNoFlyZones(parsedNoFlyZone, parsedNoFlyMeta);
        } catch (const std::exception& e) {
            qWarning() << "generateNoFlyZones Exception:" << e.what();
        } catch (...) {
            qWarning() << "generateNoFlyZones Unknown Exception";
        }
    });


    QMetaObject::invokeMethod(this, [=]() {
        for (const auto& polyData : parsedPolygons) {
            const QList<QGeoCoordinate>& coords = std::get<0>(polyData);
            const QString& strokeColor = std::get<1>(polyData);
            const QString& strokeOpacity = std::get<2>(polyData);
            const QString& id = std::get<3>(polyData);

            // _polygons 중복 확인 (id 기준)
            bool alreadyDrawn = false;
            for (int i = 0; i < _polygons.count(); ++i) {
                QGCFencePolygon* existing = qobject_cast<QGCFencePolygon*>(_polygons.get(i));
                if (!existing || existing->count() != coords.size())
                    continue;

                if (existing->objectName() == id) {
                    alreadyDrawn = true;
                    break;
                }

                bool same = true;
                for (int j = 0; j < coords.size(); ++j) {
                    if (existing->vertexCoordinate(j) != coords[j]) {
                        same = false;
                        break;
                    }
                }

                if (same) {
                    alreadyDrawn = true;
                    break;
                }
            }

            if (!alreadyDrawn) {
                QGCFencePolygon* polygon = new QGCFencePolygon(false, this);
                polygon->setObjectName(id);
                for (const QGeoCoordinate& coord : coords)
                    polygon->appendVertex(coord);
                polygon->setcolorInclusion(strokeColor);
                polygon->setstrokeOpacity(strokeOpacity.toDouble() / 2);
                aqgcSetZoneInfo(polygon, zonePropsById.value(id), id);
                if (zoneBandById.contains(id)) {
                    polygon->setAltitudeMin(zoneBandById.value(id).first);
                    polygon->setAltitudeMax(zoneBandById.value(id).second);
                }
                _polygons.append(polygon);
                qInfo() << "_polygons count == " << _polygons.count();
            }
        }
#if false
        for (const auto& tuple : parsedCircles) {
            const QGeoCoordinate& center = std::get<0>(tuple);
            double radius = std::get<1>(tuple);
            const QString& strokeColor = std::get<2>(tuple);
            const QString& strokeOpacity = std::get<3>(tuple);
            const QString& id = std::get<4>(tuple);

            bool alreadyDrawn = false;
            for (int i = 0; i < _circles.count(); ++i) {
                QGCFenceCircle* existing = qobject_cast<QGCFenceCircle*>(_circles.get(i));
                if (!existing)
                    continue;

                if (existing->objectName() == id) {
                    alreadyDrawn = true;
                    break;
                }

                if (qFuzzyCompare(static_cast<double>(existing->radius()->rawValue().toDouble()), static_cast<double>(radius)))
                {
                    alreadyDrawn = true;
                    break;
                }
            }

            if (!alreadyDrawn) {
                QGCFenceCircle* circle = new QGCFenceCircle(center, radius, false, this);
                circle->setObjectName(id);
                circle->setCenter(center);
                circle->setcolorInclusion(strokeColor);
                circle->setstrokeOpacity(strokeOpacity.toDouble() / 2);
                _circles.append(circle);
            }
        }
#endif
    }, Qt::QueuedConnection);

    logGeoMemoryUsage();
}


void FlightZoneManager::start(void){

    //Index 번호를 가져오는 듯함 0 = USB, 1 = Online
    QString dataType = _settingsManager->flyViewSettings()->dataType()->rawValueString();

    _setZoneError(QString());
    _setOfficialCoverage(false, false);     // unknown until the new data is in (code review 2026-12-04)
    _downloadedAreaValid = false;
    if (dataType != "0") {
        // Online: the zones shown now stay until a reply replaces them (onReplyFinished), also when the request fails
        // (code review 7 #9). The user's own zones are there from the first start on.
        if (_polygons.count() == 0) {
            _loadMyZones();
        }
        getOnlineGeoJsonData();
        return;
    }
    // AQGC Simple UI: always start from an empty set, then add the official data and the user's own zones (S32)
    _cancelOnlineRequest();
    removeAll();
    if(dataType == "0") // USB
    {
        if (!_settingsManager->flyViewSettings()->filePath()->rawValueString().isEmpty()) {
            processJsonFile(getFilePath());
            _setOfficialCoverage(_zoneError.isEmpty() && _officialPolygonCount() > 0, false);
        }
    }
    else // Online
    {
        getOnlineGeoJsonData();
    }
    _loadMyZones();
}

// Calculate -----------------------------------------------------------------------------------------------------------------------------------------------

// 줌 레벨 기반 1픽셀당 거리 계산
double calculateMetersPerPixel(double zoomLevel) {
    return EarthCircumference / (256 * std::pow(2, zoomLevel));
}

void FlightZoneManager::calculateCornerCoordinates(double centerLat, double centerLon, double zoomLevel,double width, double height) {

    // 1픽셀당 거리 계산
    double metersPerPixel = calculateMetersPerPixel(zoomLevel);

    // 위도와 경도 범위 계산
    // latitude spans the screen height, longitude its width (they were swapped: on a landscape screen zones at the
    // left / right edges were not fetched, code review round 3 #10)
    double latitudeDelta = (height * metersPerPixel) / 111000.0; // 위도 범위
    double longitudeDelta = (width * metersPerPixel) / (111000.0 * std::cos(centerLat * M_PI / 180.0)); // 경도 범위

    // 꼭짓점 좌표 계산
    double topRightLat = centerLat + (latitudeDelta / 2);
    double topRightLon = centerLon + (longitudeDelta / 2);

    double bottomLeftLat = centerLat - (latitudeDelta / 2);
    double bottomLeftLon = centerLon - (longitudeDelta / 2);

    // 중심 ~ 꼭짓점 거리 측정
    QGeoCoordinate center(centerLat, centerLon);
    QGeoCoordinate topRight(topRightLat, topRightLon);
    double distanceToCorner = center.distanceTo(topRight);  // 미터 단위
    const double maxRadiusMeters = 20000.0;

    if (distanceToCorner > maxRadiusMeters) {
        qWarning() << "요청 범위가 너무 큽니다. 자동 축소 중...";

        // 축소 비율 계산
        double scale = maxRadiusMeters / distanceToCorner;

        // width/height 재계산 후 재귀 호출
        double scaledWidth = width * scale;
        double scaledHeight = height * scale;

        // 재귀 호출로 축소된 범위로 재시도
        calculateCornerCoordinates(centerLat, centerLon, zoomLevel, scaledWidth, scaledHeight);
        return;
    }

    // The box always holds the flying drone (1 km around it) too, not only the map the pilot looks at: the zones the
    // in-flight check needs must not drop out when the map is moved away (code review 7 #9). A drone too far from the
    // map for one request gets the box around itself.
    MultiVehicleManager* mvm = qgcApp()->toolbox()->multiVehicleManager();
    Vehicle* vehicle = mvm ? mvm->activeVehicle() : nullptr;
    const QGeoCoordinate drone = vehicle ? vehicle->coordinate() : QGeoCoordinate();
    if (drone.isValid() && !(qFuzzyIsNull(drone.latitude()) && qFuzzyIsNull(drone.longitude()))) {
        const double dLat = 1000.0 / 111000.0;
        const double dLon = 1000.0 / (111000.0 * std::max(0.01, std::cos(drone.latitude() * M_PI / 180.0)));
        double n = std::max(topRightLat, drone.latitude() + dLat);
        double e = std::max(topRightLon, drone.longitude() + dLon);
        double s = std::min(bottomLeftLat, drone.latitude() - dLat);
        double w = std::min(bottomLeftLon, drone.longitude() - dLon);
        if (QGeoCoordinate((n + s) / 2, (e + w) / 2).distanceTo(QGeoCoordinate(n, e)) > maxRadiusMeters) {
            // at least ±1 km around the drone: a zoomed-in map gave a box smaller than the 300 m re-request margin,
            // asked for again after every reply (review of the H4 fix)
            const double hLat = std::max(latitudeDelta / 2, dLat), hLon = std::max(longitudeDelta / 2, dLon);
            n = drone.latitude() + hLat;  s = drone.latitude() - hLat;
            e = drone.longitude() + hLon; w = drone.longitude() - hLon;
        }
        topRightLat = n; topRightLon = e; bottomLeftLat = s; bottomLeftLon = w;
    }

    //Draw Line
    fetchGeoJsonDataForRegion(topRightLat, topRightLon, bottomLeftLat, bottomLeftLon);
}

void FlightZoneManager::getOnlineGeoJsonData() {

    //지도의 현재위치에 따른 지도의 꼭짓점 좌표를 가져온다

    //현재 지도 좌표
    QGeoCoordinate mapCoord = qGroundControlQmlGlobal->flightMapPosition();

    //현재 줌값
    double zoom = qGroundControlQmlGlobal->flightMapZoom();

    //계산식

    QQuickWindow* rootWindow = qgcApp()->mainRootWindow();
    double rootWindowWidth = rootWindow->width();
    double rootWindowHeight = rootWindow->height();

    calculateCornerCoordinates(mapCoord.latitude(), mapCoord.longitude(), zoom, rootWindowWidth, rootWindowHeight);
}

// ---------------------------------------------------------------------------------------------- AQGC Simple UI (S46)

static QString aqgcOfficialZoneDir()
{
    return qgcApp()->toolbox()->settingsManager()->appSettings()->geoZoneSavePath() + QStringLiteral("/Official");
}

void FlightZoneManager::_cancelOnlineRequest()
{
    _onlineAppliedSeq = _onlineRequestSeq;      // every reply sent so far is now too old to be applied
    if (_onlineReply) {
        _onlineReply->abort();                  // finished() → onReplyFinished drops it (seq not newer)
    }
}

void FlightZoneManager::reload()
{
    _retryDelayMs = 10000;              // the user asks again: no back-off wait (H13)
    _retryNotBeforeMs = 0;
    _refusedFor.clear();
    start();        // a file is read again from an empty set; online zones are replaced when the reply is in
}

QString FlightZoneManager::importZoneFile(const QString& path)
{
    const QString src = path.startsWith(QStringLiteral("file:")) ? QUrl(path).toLocalFile() : path;
    QFile file(src);
    if (!file.open(QIODevice::ReadOnly)) {
        return tr("The file cannot be opened.");
    }
    const QByteArray data = file.readAll();
    file.close();

    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(data, &err);
    if (doc.isNull() || !doc.isObject()) {
        return tr("This is not a GeoJSON file (%1).").arg(err.errorString());
    }
    // circle zones count too: they are read as polygons (code review 7 #8)
    const int areas = aqgcNormalizeZoneFeatures(doc.object().value("features").toArray(), false, nullptr).size();
    if (areas == 0) {
        return tr("The file has no zone areas (GeoJSON Polygon or MultiPolygon features).");
    }

    QDir().mkpath(aqgcOfficialZoneDir());
    const QString dst = aqgcOfficialZoneDir() + QStringLiteral("/") + QFileInfo(src).fileName();
    if (QFileInfo(src).absoluteFilePath() != QFileInfo(dst).absoluteFilePath()) {
        QFile::remove(dst);
        if (!QFile::copy(src, dst)) {
            return tr("The file cannot be copied to the app folder.");
        }
    }
    {
        QFile stamp(dst);                   // "updated" date = import date (setFileTime needs an open file)
        if (stamp.open(QIODevice::ReadWrite)) {
            stamp.setFileTime(QDateTime::currentDateTime(), QFileDevice::FileModificationTime);
            stamp.close();
        }
    }

    // remove the previous imported file if it was another one in the same folder
    const QString previous = _settingsManager->flyViewSettings()->filePath()->rawValueString();
    if (!previous.isEmpty() && QFileInfo(previous).absolutePath() == QFileInfo(dst).absolutePath()
            && QFileInfo(previous).absoluteFilePath() != QFileInfo(dst).absoluteFilePath()) {
        QFile::remove(previous);
    }
    _settingsManager->flyViewSettings()->filePath()->setRawValue(dst);
    _settingsManager->flyViewSettings()->dataType()->setRawValue(0);
    reload();
    return QString();
}

void FlightZoneManager::deleteZoneData()
{
    const QString current = _settingsManager->flyViewSettings()->filePath()->rawValueString();
    if (!current.isEmpty() && QFileInfo(current).absolutePath() == QFileInfo(aqgcOfficialZoneDir() + "/x").absolutePath()) {
        QFile::remove(current);
    }
    _settingsManager->flyViewSettings()->filePath()->setRawValue(QString());
    reload();                               // empty official data, My zones loaded again
}

QDateTime FlightZoneManager::zoneFileTime() const
{
    const QString current = _settingsManager->flyViewSettings()->filePath()->rawValueString();
    const QFileInfo fi(current);
    return fi.exists() ? fi.lastModified() : QDateTime();
}

void FlightZoneManager::_setZoneStatus(int level, double distance, const QString& name, int zoneClass, bool noEntry)
{
    const bool changed = level != _zoneLevel || name != _zoneStatusName || zoneClass != _zoneStatusClass || noEntry != _zoneStatusNoEntry;
    _zoneLevel = level;
    _zoneDistance = distance;
    _zoneStatusName = name;
    _zoneStatusClass = zoneClass;
    _zoneStatusNoEntry = noEntry;
    emit zoneStatusChanged();
    if (changed) {
        qInfo() << "Flight zone status: level" << level << "distance" << distance << "zone" << name << "class" << zoneClass << "noEntry" << noEntry;
    }
    // Simple UI: speak in flight when the warning gets stronger (inside > near, then prohibited > other)
    const bool prohibited = zoneClass == 1 || noEntry;
    const int rank = level == 0 ? 99 : (level == 2 ? 0 : 10) + (prohibited ? 0 : 1);
    if (level == 0) {
        _spokenRank = 99;
        return;
    }
    Vehicle* vehicle = qgcApp()->toolbox()->multiVehicleManager()->activeVehicle();
    if (rank < _spokenRank && vehicle && vehicle->flying() && !qgcApp()->toolbox()->corePlugin()->showAdvancedUI()) {
        _spokenRank = rank;
        qgcApp()->toolbox()->audioOutput()->say(level == 2
            ? (prohibited ? tr("Inside a prohibited zone") : tr("Inside a flight zone"))
            : (prohibited ? tr("Prohibited zone ahead") : tr("Flight zone ahead")));
    }
}

// ---------------------------------------------------------------------------------------------- AQGC Simple UI checks
// 2D checks for S02 (drone position) and S39 (mission path). Order: prohibited / no-entry my zone, authorisation,
// warn-only my zone, information. noEntry marks a "do not enter" zone (red like prohibited).

static int aqgcCheckRank(int cls, bool noEntry) { return (cls == 1 || noEntry) ? 0 : cls == 2 ? 1 : cls == 4 ? 2 : 3; }

static QPolygonF aqgcPolygonF(const QGCFencePolygon* p)
{
    QPolygonF poly;
    for (const QGeoCoordinate& c : p->coordinateList()) {
        poly << QPointF(c.longitude(), c.latitude());
    }
    return poly;
}

static bool aqgcSegmentTouchesPolygon(const QPolygonF& poly, const QPointF& a, const QPointF& b)
{
    if (poly.size() < 3) return false;
    if (poly.containsPoint(a, Qt::OddEvenFill) || poly.containsPoint(b, Qt::OddEvenFill)) return true;
    const QLineF seg(a, b);
    for (int i = 0; i < poly.size(); ++i) {
        const QLineF edge(poly[i], poly[(i + 1) % poly.size()]);
        QPointF ip;
        if (seg.intersects(edge, &ip) == QLineF::BoundedIntersection) return true;
    }
    return false;
}

static double aqgcSegmentDistanceToPoint(const QGeoCoordinate& a, const QGeoCoordinate& b, const QGeoCoordinate& p)
{
    // local flat approximation (fine for zone sized distances)
    const double k = std::cos(p.latitude() * M_PI / 180.0);
    const QPointF A((a.longitude() - p.longitude()) * k * 111320.0, (a.latitude() - p.latitude()) * 111320.0);
    const QPointF B((b.longitude() - p.longitude()) * k * 111320.0, (b.latitude() - p.latitude()) * 111320.0);
    const QPointF d = B - A;
    const double len2 = d.x() * d.x() + d.y() * d.y();
    double t = len2 > 0 ? -(A.x() * d.x() + A.y() * d.y()) / len2 : 0;
    t = std::max(0.0, std::min(1.0, t));
    const QPointF q = A + t * d;
    return std::sqrt(q.x() * q.x() + q.y() * q.y());
}

static QVariantMap aqgcZoneResult(QObject* z)
{
    QVariantMap m;
    m["zoneClass"] = z ? z->property("zoneClass").toInt() : 0;
    m["zoneName"]  = z ? z->property("zoneName").toString() : QString();
    m["noEntry"]   = z ? z->property("zoneNoEntry").toBool() : false;
    m["zoneKey"]   = QString::number(reinterpret_cast<quintptr>(z));     // identity: names may be empty or shared
    return m;
}

QVariantMap FlightZoneManager::zoneAt(const QGeoCoordinate& coordinate)
{
    QObject* best = nullptr;
    int bestRank = 99;
    if (coordinate.isValid()) {
        const QPointF pt(coordinate.longitude(), coordinate.latitude());
        for (int i = 0; i < _polygons.count(); ++i) {
            auto* p = qobject_cast<QGCFencePolygon*>(_polygons.get(i));
            if (!p || !aqgcPolygonF(p).containsPoint(pt, Qt::OddEvenFill)) continue;
            const int r = aqgcCheckRank(p->property("zoneClass").toInt(), p->property("zoneNoEntry").toBool());
            if (r < bestRank) { bestRank = r; best = p; }
        }
        for (int i = 0; i < _circles.count(); ++i) {
            auto* ci = qobject_cast<QGCFenceCircle*>(_circles.get(i));
            if (!ci || ci->center().distanceTo(coordinate) > ci->radius()->rawValue().toDouble()) continue;
            const int r = aqgcCheckRank(ci->property("zoneClass").toInt(), ci->property("zoneNoEntry").toBool());
            if (r < bestRank) { bestRank = r; best = ci; }
        }
    }
    return aqgcZoneResult(best);
}

QVariantMap FlightZoneManager::zoneOnPath(const QVariantList& path)
{
    QList<QGeoCoordinate> pts;
    for (const QVariant& v : path) {
        const QGeoCoordinate c = v.value<QGeoCoordinate>();
        if (c.isValid()) pts << c;
    }
    QObject* best = nullptr;
    int bestRank = 99;
    for (int i = 0; i < _polygons.count(); ++i) {
        auto* p = qobject_cast<QGCFencePolygon*>(_polygons.get(i));
        if (!p) continue;
        const int r = aqgcCheckRank(p->property("zoneClass").toInt(), p->property("zoneNoEntry").toBool());
        if (r >= bestRank) continue;
        const QPolygonF poly = aqgcPolygonF(p);
        bool hit = false;
        for (int j = 0; j < pts.size() && !hit; ++j) {
            const QPointF a(pts[j].longitude(), pts[j].latitude());
            const QPointF b = j + 1 < pts.size() ? QPointF(pts[j + 1].longitude(), pts[j + 1].latitude()) : a;
            hit = aqgcSegmentTouchesPolygon(poly, a, b);
        }
        if (hit) { bestRank = r; best = p; }
    }
    for (int i = 0; i < _circles.count(); ++i) {
        auto* ci = qobject_cast<QGCFenceCircle*>(_circles.get(i));
        if (!ci) continue;
        const int r = aqgcCheckRank(ci->property("zoneClass").toInt(), ci->property("zoneNoEntry").toBool());
        if (r >= bestRank) continue;
        const double rad = ci->radius()->rawValue().toDouble();
        for (int j = 0; j < pts.size(); ++j) {
            const QGeoCoordinate& a = pts[j];
            const QGeoCoordinate& b = j + 1 < pts.size() ? pts[j + 1] : pts[j];
            if (aqgcSegmentDistanceToPoint(a, b, ci->center()) <= rad) { bestRank = r; best = ci; break; }
        }
    }
    return aqgcZoneResult(best);
}

// ---------------------------------------------------------------------------------------------- AQGC Simple UI: My zones (S32)
// Stored as GeoJSON in <GeoZone>/MyZones/my-zones.geojson (not the Custom folder, which is deleted after 24 h).
// properties: name, aqgcAction ("noEntry" | "warn"), warnDistance (m); geometry.layer lower / upper (m above home: the
// drone's fence and the in-flight check compare them with the height above home; code review 10 #17, files written
// before said "AGL" for the same numbers).

// outlines of the exclusion polygons this app put into the drone's fence from My zones
static const char* kAqgcMyZonesFenceKey = "SimpleMyZonesFence/outlines";
// the same zones in full (name, height band, outline): S32 Repair takes them back from here (code review 10 high-3 #1)
static const char* kAqgcMyZonesFenceZonesKey = "SimpleMyZonesFence/zones";
static bool aqgcMyZonesOnDrone()
{
    return !QSettings().value(kAqgcMyZonesFenceKey).toStringList().isEmpty();
}

static QString aqgcMyZonesFile()
{
    return qgcApp()->toolbox()->settingsManager()->appSettings()->geoZoneSavePath() + QStringLiteral("/MyZones/my-zones.geojson");
}

// outlines of My-zone polygons the pilot removed or changed in S32 (from a confirmed list) since the last fence send:
// they are not "missing" from the list; the next send takes them out of the drone's fence (code review 10 high re-run)
static const char* kAqgcMyZonesRemovedKey = "SimpleMyZonesFence/removed";

static bool _fenceOutlineNear(const QList<QGeoCoordinate>& path, const QString& key);

static bool aqgcListHasNoEntryOutline(const QVariantList& list, const QString& key)
{
    for (const QVariant& zv : list) {
        const QVariantMap z = zv.toMap();
        if (!z.value("noEntry").toBool()) continue;
        QList<QGeoCoordinate> path;
        for (const QVariant& pv : z.value("path").toList()) path << pv.value<QGeoCoordinate>();
        if (_fenceOutlineNear(path, key)) return true;
    }
    return false;
}

// The rule of the My zones integrity class (code review 10 high re-run H1-H3): every "do not enter" polygon this app put
// into the drone's fence must be in the list, unless the pilot removed it in S32. A polygon that is missing (file
// deleted, save folder changed to one with another file, copy to a new folder failed, part of the file unreadable)
// means the list is not the drone's: it is unknown, and nothing may send the fence, or the next send would take the
// polygon out of the drone's fence.
static QStringList aqgcDroneOutlinesMissing(const QVariantList& list)
{
    QSettings settings;
    const QStringList removed = settings.value(kAqgcMyZonesRemovedKey).toStringList();
    QStringList missing;
    for (const QString& key : settings.value(kAqgcMyZonesFenceKey).toStringList()) {
        if (removed.contains(key) || aqgcListHasNoEntryOutline(list, key)) continue;
        missing << key;
    }
    return missing;
}

static QString _fenceOutlineKey(const QList<QGeoCoordinate>& path);

static QString aqgcZoneKey(const QVariantMap& z)
{
    QList<QGeoCoordinate> path;
    for (const QVariant& pv : z.value("path").toList()) path << pv.value<QGeoCoordinate>();
    return _fenceOutlineKey(path) + (z.value("noEntry").toBool() ? QStringLiteral("|n") : QStringLiteral("|w"));
}

// zones of every list, each outline once (the first list wins): an unconfirmed list keeps every zone known from any
// source on the map and in the checks (code review 10 high re-run 2)
static QVariantList aqgcMergeZones(const QList<QVariantList>& lists)
{
    QVariantList out;
    QSet<QString> seen;
    for (const QVariantList& l : lists) {
        for (const QVariant& zv : l) {
            const QString k = aqgcZoneKey(zv.toMap());
            if (seen.contains(k)) continue;
            seen.insert(k);
            out << zv;
        }
    }
    return out;
}

// the "do not enter" zones of the drone's fence that the list lacks, rebuilt from what this app sent (name and height
// band from SimpleMyZonesFence/zones; an older app kept only the outline: all heights). Outlines that cannot be read
// back (fewer than 3 corners) are not zones and are dropped from the outlines key.
static QVariantList aqgcZonesFromDroneOutlines(const QVariantList& list)
{
    QSettings settings;
    const QJsonArray sent = QJsonDocument::fromJson(settings.value(kAqgcMyZonesFenceZonesKey).toString().toUtf8()).array();
    QVariantList out;
    QStringList bad;
    int recovered = 0;
    for (const QString& key : aqgcDroneOutlinesMissing(list)) {
        QVariantList path;
        QList<QGeoCoordinate> coords;
        for (const QString& part : key.split(QLatin1Char(';'), Qt::SkipEmptyParts)) {
            const QStringList ll = part.split(QLatin1Char(','));
            if (ll.size() != 2) continue;
            const QGeoCoordinate c(ll.at(0).toDouble(), ll.at(1).toDouble());
            if (!c.isValid()) continue;
            coords << c;
            path << QVariant::fromValue(c);
        }
        if (path.size() < 3) { bad << key; continue; }
        QString name;
        double floor = 0, ceiling = 10000;
        for (const QJsonValue& v : sent) {
            const QJsonObject o = v.toObject();
            QList<QGeoCoordinate> sp;
            for (const QJsonValue& pt : o.value("path").toArray()) sp << QGeoCoordinate(pt.toArray().at(0).toDouble(), pt.toArray().at(1).toDouble());
            if (sp.size() == coords.size() && _fenceOutlineNear(sp, key)) {
                name = o.value("name").toString(); floor = o.value("floor").toDouble(); ceiling = o.value("ceiling").toDouble();
                break;
            }
        }
        ++recovered;
        QVariantMap z;
        z["name"]         = name.isEmpty() ? FlightZoneManager::tr("Recovered zone %1").arg(recovered) : name;
        z["noEntry"]      = true;
        z["warnDistance"] = 30.0;
        z["floor"]        = floor;
        z["ceiling"]      = ceiling;
        z["path"]         = path;
        z["recovered"]    = true;
        out << z;
    }
    if (!bad.isEmpty()) {
        QStringList outlines = settings.value(kAqgcMyZonesFenceKey).toStringList();
        for (const QString& b : bad) outlines.removeAll(b);
        settings.setValue(kAqgcMyZonesFenceKey, outlines);
    }
    return out;
}

QVariantList FlightZoneManager::myZones()
{
    bool ok = false;
    return _readMyZones(&ok);
}

// ok = false when there is no save folder, or the file exists but cannot be opened, is not a feature collection or
// has a zone that cannot be read.
// No file = ok with no zones. An unreadable file used to read as "no My zones": the fence sent with the next plan
// lost every "do not enter" polygon (code review 10 #12).
QVariantList FlightZoneManager::_readMyZones(bool* ok) const
{
    QVariantList out;
    *ok = false;
    if (qgcApp()->toolbox()->settingsManager()->appSettings()->geoZoneSavePath().isEmpty()) return out;
    QFile f(aqgcMyZonesFile());
    if (!f.exists()) { *ok = true; return out; }
    if (!f.open(QIODevice::ReadOnly)) return out;
    QJsonParseError perr;
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll(), &perr);
    if (perr.error != QJsonParseError::NoError || !doc.isObject() || !doc.object().value("features").isArray()) return out;
    *ok = true;
    const QJsonArray features = doc.object().value("features").toArray();
    for (const QJsonValue& fv : features) {
        const QJsonObject feat = fv.toObject();
        const QJsonObject props = feat.value("properties").toObject();
        const QJsonObject geom = feat.value("geometry").toObject();
        const QJsonArray ring = geom.value("coordinates").toArray().at(0).toArray();
        QVariantList path;
        QList<QGeoCoordinate> distinct;
        bool badPoint = false;
        for (int i = 0; i < ring.size(); ++i) {
            const QJsonArray pt = ring.at(i).toArray();
            if (i == ring.size() - 1 && ring.size() > 3 && pt == ring.at(0).toArray()) break;   // closing point
            if (pt.size() < 2 || !pt.at(0).isDouble() || !pt.at(1).isDouble()) { badPoint = true; break; }
            const QGeoCoordinate c(pt.at(1).toDouble(), pt.at(0).toDouble());
            if (!c.isValid()) { badPoint = true; break; }
            if (!distinct.contains(c)) distinct << c;
            path << QVariant::fromValue(c);
        }
        // fewer than 3 different corners (a cut ring keeps its closing point) or a point that is not a coordinate
        if (badPoint || distinct.size() < 3) {
            // a zone that cannot be read is not "one zone less": the file reads as unreadable, or the next fence send
            // would take that zone's polygon out of the drone's fence (code review 10 high re-run H5)
            qCWarning(FlightZoneManagerLog) << "My zones file: a zone cannot be read" << props.value("name").toString();
            *ok = false;
            continue;
        }
        const QJsonObject layer = geom.value("layer").toObject();
        QVariantMap z;
        z["name"]        = props.value("name").toString();
        z["noEntry"]     = props.value("aqgcAction").toString() == QStringLiteral("noEntry");
        z["warnDistance"]= props.value("warnDistance").toDouble(30);
        z["floor"]       = layer.value("lower").toDouble(0);
        z["ceiling"]     = layer.value("upper").toDouble(120);
        z["path"]        = path;
        out << z;
    }
    return out;
}

bool FlightZoneManager::saveMyZones(const QVariantList& zones)
{
    // My zones not confirmed (file missing or unreadable, or the drone's fence has My-zone polygons the list lacks):
    // S32 edits are not saved, Repair first (code review 10 high re-run H1). Saving the shown list then made it the
    // confirmed one and the next send deleted the old polygons from the drone's fence.
    if (_myZonesReadError) {
        qCWarning(FlightZoneManagerLog) << "My zones not saved: the zones are not confirmed, repair first";
        return false;
    }
    // a save from the confirmed list: polygons on the drone that the pilot deleted or changed are meant to go
    const QString folder = qgcApp()->toolbox()->settingsManager()->appSettings()->geoZoneSavePath();
    QSettings settings;
    const QStringList removedBefore = settings.value(kAqgcMyZonesRemovedKey).toStringList();
    if (_myZoneCacheLoaded && _myZonesFolder == folder && _myZonesCopyTo.isEmpty()) {
        QStringList removed = removedBefore;
        // only zones of the confirmed list the pilot saw: an outline the list never had is not a removal
        for (const QString& key : aqgcDroneOutlinesMissing(zones)) {
            if (!removed.contains(key) && aqgcListHasNoEntryOutline(_myZoneCache, key)) removed << key;
        }
        settings.setValue(kAqgcMyZonesRemovedKey, removed);   // before the write: its reload checks against it
    }
    if (!_writeMyZones(zones)) {
        settings.setValue(kAqgcMyZonesRemovedKey, removedBefore);  // not saved: nothing was removed
        return false;
    }
    return true;
}

bool FlightZoneManager::_writeMyZones(const QVariantList& zones)
{
    if (qgcApp()->toolbox()->settingsManager()->appSettings()->geoZoneSavePath().isEmpty()) return false;   // no save folder
    // a zone the reader would not accept (fewer than 3 different corners) is not written: the file would read as
    // broken and block every send (code review 10 high re-run 2)
    for (const QVariant& zv : zones) {
        QList<QGeoCoordinate> distinct;
        for (const QVariant& pv : zv.toMap().value("path").toList()) {
            const QGeoCoordinate c = pv.value<QGeoCoordinate>();
            if (c.isValid() && !distinct.contains(c)) distinct << c;
        }
        if (distinct.size() < 3) {
            qCWarning(FlightZoneManagerLog) << "My zones not saved: a zone has fewer than 3 different corners";
            return false;
        }
    }
    // a file that is there but cannot be read is not overwritten with the list in memory (it may hold zones that
    // list never had): the pilot repairs or removes it first (code review 10 high, nit)
    bool readable = false;
    _readMyZones(&readable);
    if (!readable) {
        qCWarning(FlightZoneManagerLog) << "My zones not saved: the file there cannot be read" << aqgcMyZonesFile();
        return false;
    }
    QJsonArray features;
    int n = 0;
    for (const QVariant& zv : zones) {
        const QVariantMap z = zv.toMap();
        const QVariantList path = z.value("path").toList();
        if (path.size() < 3) continue;
        QJsonArray ring;
        for (const QVariant& pv : path) {
            const QGeoCoordinate c = pv.value<QGeoCoordinate>();
            ring.append(QJsonArray{c.longitude(), c.latitude()});
        }
        ring.append(ring.at(0));
        QJsonObject props{{"name", z.value("name").toString()},
                          {"aqgcAction", z.value("noEntry").toBool() ? "noEntry" : "warn"},
                          {"warnDistance", z.value("warnDistance").toDouble()}};
        QJsonObject layer{{"lower", z.value("floor").toDouble()}, {"upper", z.value("ceiling").toDouble()},
                          {"uom", "m"}, {"lowerReference", "HOME"}, {"upperReference", "HOME"}};
        QJsonArray rings;               // GeoJSON Polygon: array of rings (QJsonArray{ring} would copy the ring itself)
        rings.append(ring);
        QJsonObject geom{{"type", "Polygon"}, {"coordinates", rings}, {"layer", layer}};
        features.append(QJsonObject{{"type", "Feature"}, {"id", QStringLiteral("MYZONE-%1").arg(++n)},
                                    {"properties", props}, {"geometry", geom}});
    }
    QDir().mkpath(QFileInfo(aqgcMyZonesFile()).absolutePath());
    // the last good file is kept as .bak (repairMyZonesFile), and the new one replaces it only when it is written in
    // full: a power loss while saving left a cut file that blocked every plan send (code review 10 high-2 #4)
    if (QFile::exists(aqgcMyZonesFile())) {
        QFile::remove(aqgcMyZonesFile() + QStringLiteral(".bak"));
        QFile::copy(aqgcMyZonesFile(), aqgcMyZonesFile() + QStringLiteral(".bak"));
    }
    QSaveFile f(aqgcMyZonesFile());
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(QJsonDocument(QJsonObject{{"type", "FeatureCollection"}, {"features", features}}).toJson());
    if (!f.commit()) return false;
    _myZonesCopyTo.clear();                 // the zones are in this folder now
    _reloadMyZones();                       // the official data stays as it is
    return true;
}

void FlightZoneManager::_loadMyZones()
{
    bool ok = false;
    const QVariantList read = _readMyZones(&ok);
    // No save folder (removed card, deleted folder) with no My zones known: nothing can be missing, so plans are not
    // blocked for a pilot who never made one (code review 10 high #6). Known zones that cannot be confirmed still block.
    const bool noFolder = qgcApp()->toolbox()->settingsManager()->appSettings()->geoZoneSavePath().isEmpty();
    if (!ok && noFolder && _myZoneCache.isEmpty() && !aqgcMyZonesOnDrone()) {
        ok = true;
    }
    // My-zone polygons are on the drone but not in the list read (file deleted, folder changed to one with another
    // file or none): the list is not the drone's, so the zones are unknown (code review 10 high-2 #3, high re-run H3)
    if (ok && !aqgcDroneOutlinesMissing(read).isEmpty()) {
        qCWarning(FlightZoneManagerLog) << "My zones: the drone's fence has My-zone polygons the list lacks";
        ok = false;
    }
    // the zones could not be copied to the new save folder: its empty folder is not "no zones" (high re-run H2)
    if (!_myZonesCopyTo.isEmpty()) {
        const QString folder = qgcApp()->toolbox()->settingsManager()->appSettings()->geoZoneSavePath();
        if (folder == _myZonesCopyTo && !QFile::exists(aqgcMyZonesFile())) {
            ok = false;
        } else {
            _myZonesCopyTo.clear();
        }
    }
    _myZonesReadError = !ok;
    if (ok) {
        _myZoneCache = read;
        _myZoneCacheLoaded = true;
        _myZonesFolder = qgcApp()->toolbox()->settingsManager()->appSettings()->geoZoneSavePath();
    } else {
        // not confirmed: fence sends stay blocked, but every zone known from any source stays on the map and in the
        // take-off / Go here / in-flight checks: the last list, the zones the file still gives, and the "do not enter"
        // zones of the drone's fence (code review 10 high re-run 2: after an app start one bad zone left no My zone)
        _myZoneCache = aqgcMergeZones({_myZoneCache, read});
        _myZoneCache = aqgcMergeZones({_myZoneCache, aqgcZonesFromDroneOutlines(_myZoneCache)});
        qCWarning(FlightZoneManagerLog) << "My zones not confirmed, keeping every known zone:" << aqgcMyZonesFile() << _myZoneCache.size();
    }
    const QVariantList zones = _myZoneCache;   // an unreadable file keeps the zones on the map and in the warnings
    emit myZonesChanged();
    QList<Polyhedron> polys;
    QList<AqgcZoneMeta> metas;
    for (const QVariant& zv : zones) {
        const QVariantMap z = zv.toMap();
        const QVariantList path = z.value("path").toList();
        auto* poly = new QGCFencePolygon(false, this);
        QList<NoFlyZone> nfz;
        for (const QVariant& pv : path) {
            const QGeoCoordinate c = pv.value<QGeoCoordinate>();
            poly->appendVertex(c);
            nfz.append(NoFlyZone(c, z.value("floor").toDouble(), z.value("ceiling").toDouble()));
        }
        poly->setAltitudeMin(z.value("floor").toDouble());
        poly->setAltitudeMax(z.value("ceiling").toDouble());
        poly->setProperty("zoneName", z.value("name").toString());
        poly->setProperty("zoneClass", 4);
        poly->setProperty("zoneNoEntry", z.value("noEntry").toBool());
        poly->setProperty("zoneDetail", z.value("noEntry").toBool() ? tr("Do not enter") : tr("Warn only"));
        poly->setcolorInclusion(z.value("noEntry").toBool() ? QColor("#c9353d") : QColor("#f5a524"));
        poly->setstrokeOpacity(0.5);
        _polygons.append(poly);
        Polyhedron ph = createPolyhedronFromZone(nfz);
        if (!ph.empty()) {
            polys.append(std::move(ph));
            metas.append({z.value("name").toString(), 4, z.value("warnDistance").toDouble(), z.value("noEntry").toBool(), false});
        } else {
            qCWarning(FlightZoneManagerLog) << "My zone without an in-flight warning shape:" << z.value("name").toString() << path.size();
        }
    }
    if (!polys.isEmpty()) {
        QWriteLocker locker(&_zoneLock);
        _noFlyZoneList.append(polys);
        _noFlyZoneMeta.append(metas);
        buildZoneTrees(_noFlyZoneList, _zoneAABBTree);
    }
}

// A fence polygon's outline as text (7 decimals, the MAVLink fence precision): finds the polygons this app added for
// My zones again after the fence came back from the drone or from a .plan file (no other mark survives that).
static QString _fenceOutlineKey(const QList<QGeoCoordinate>& path)
{
    QStringList parts;
    for (const QGeoCoordinate& c : path) {
        parts << QString::number(c.latitude(), 'f', 7) + QLatin1Char(',') + QString::number(c.longitude(), 'f', 7);
    }
    return parts.join(QLatin1Char(';'));
}

// True when a fence polygon has the outline of a saved key within one MAVLink step: the drone stores each vertex as
// an int32 truncated from lat/lon * 1e7, the key is rounded to 7 decimals, so an exact text match almost never
// holds after the fence was read back from the drone (code review 2026-12-04).
static bool _fenceOutlineNear(const QList<QGeoCoordinate>& path, const QString& key)
{
    const QStringList parts = key.split(QLatin1Char(';'), Qt::SkipEmptyParts);
    if (parts.size() != path.size() || path.isEmpty()) {
        return false;
    }
    constexpr double kTol = 2.5e-7;     // rounding (0.5e-7) + truncation (1e-7), about 3 cm
    for (int i = 0; i < parts.size(); ++i) {
        const QStringList ll = parts.at(i).split(QLatin1Char(','));
        if (ll.size() != 2) {
            return false;
        }
        bool okLat = false, okLon = false;
        const double lat = ll.at(0).toDouble(&okLat);
        const double lon = ll.at(1).toDouble(&okLon);
        if (!okLat || !okLon || qAbs(lat - path.at(i).latitude()) > kTol || qAbs(lon - path.at(i).longitude()) > kTol) {
            return false;
        }
    }
    return true;
}

int FlightZoneManager::applyMyZonesToFence(QObject* geoFenceController)
{
    auto* fence = qobject_cast<GeoFenceController*>(geoFenceController);
    if (!fence) return -1;
    // Replace only the exclusion polygons that came from My zones (code review max finding 11): the ones added
    // before (outlines kept in the settings) and any that matches a My zone now. Exclusion polygons drawn in the
    // S80 Fence tab or loaded from a .plan stay.
    const char* kAddedKey = kAqgcMyZonesFenceKey;
    QSettings settings;
    QStringList ours = settings.value(kAddedKey).toStringList();
    const QStringList oldOutlines = ours;
    const QJsonArray oldZones = QJsonDocument::fromJson(settings.value(kAqgcMyZonesFenceZonesKey).toString().toUtf8()).array();
    QList<QVariantMap> noEntry;
    // read the file again (it may have changed or become unreadable since): an unreadable file keeps the loaded list
    // and blocks the send instead of sending a fence without the My-zone polygons (code review 10 #12)
    _reloadMyZones();
    if (_myZonesReadError) {
        return -3;                          // unknown My zones: leave the fence as it is, the caller does not send
    }
    for (const QVariant& zv : _myZoneCache) {
        const QVariantMap z = zv.toMap();
        QList<QGeoCoordinate> path;
        for (const QVariant& pv : z.value("path").toList()) path << pv.value<QGeoCoordinate>();
        ours << _fenceOutlineKey(path);
        if (z.value("noEntry").toBool()) noEntry << z;
    }
    QmlObjectListModel* polys = fence->polygons();
    for (int i = polys->count() - 1; i >= 0; --i) {
        auto* p = qobject_cast<QGCFencePolygon*>(polys->get(i));
        if (!p || p->inclusion()) {
            continue;
        }
        bool mine = p->property("aqgcMyZone").toBool();
        const QList<QGeoCoordinate> outline = p->coordinateList();
        for (int k = 0; !mine && k < ours.size(); ++k) {
            mine = _fenceOutlineNear(outline, ours.at(k));
        }
        if (mine) {
            fence->deletePolygon(i);
        }
    }
    int n = 0;
    QStringList added;
    QJsonArray addedZones;
    for (const QVariantMap& z : noEntry) {
        QJsonArray ring;
        for (const QVariant& pv : z.value("path").toList()) {
            const QGeoCoordinate c = pv.value<QGeoCoordinate>();
            ring.append(QJsonArray{c.latitude(), c.longitude()});
        }
        addedZones.append(QJsonObject{{"name", z.value("name").toString()}, {"floor", z.value("floor").toDouble()},
                                      {"ceiling", z.value("ceiling").toDouble()}, {"path", ring}});
        auto* p = new QGCFencePolygon(false /* exclusion */, fence);
        p->setProperty("aqgcMyZone", true);
        for (const QVariant& pv : z.value("path").toList()) {
            p->appendVertex(pv.value<QGeoCoordinate>());
        }
        added << _fenceOutlineKey(p->coordinateList());
        // keep the zone's height band: ARGOSDYNE firmware supports 3D exclusion polygons (relative to home)
        p->setAltitudeFrame(MAV_FRAME_GLOBAL_RELATIVE_ALT);
        p->setAltitudeMin(z.value("floor").toDouble());
        p->setAltitudeMax(z.value("ceiling").toDouble());
        p->setAltitudeBandEnabled(true);
        polys->append(p);
        ++n;
    }
    // Until the drone confirms this fence it may still have the old polygons (a failed or partial send): the keys hold
    // the old and the new ones, and the pilot's removals stay, so the next send still finds every My-zone polygon
    // (code review 10 high-4 deferred item, high re-run 2). Only a confirmed send makes the new set the drone's.
    QStringList both = oldOutlines;
    for (const QString& k : added) if (!both.contains(k)) both << k;
    QJsonArray bothZones = addedZones;
    for (const QJsonValue& v : oldZones) bothZones.append(v);
    settings.setValue(kAddedKey, both);
    settings.setValue(kAqgcMyZonesFenceZonesKey, QString::fromUtf8(QJsonDocument(bothZones).toJson(QJsonDocument::Compact)));
    disconnect(_myZonesSendConn);
    _myZonesSendConn = connect(fence, &GeoFenceController::fenceSendComplete, this, [this, fence, added, addedZones](bool error) {
        disconnect(_myZonesSendConn);
        if (error) {
            qCWarning(FlightZoneManagerLog) << "My zones: fence send failed, the drone may still have the old polygons";
            return;
        }
        // the fence that was sent must hold every polygon added here (not a later send of another fence)
        QmlObjectListModel* sent = fence->polygons();
        for (const QString& k : added) {
            bool found = false;
            for (int i = 0; !found && i < sent->count(); ++i) {
                auto* p = qobject_cast<QGCFencePolygon*>(sent->get(i));
                found = p && !p->inclusion() && _fenceOutlineNear(p->coordinateList(), k);
            }
            if (!found) return;
        }
        QSettings s;
        s.setValue(kAqgcMyZonesFenceKey, added);
        s.setValue(kAqgcMyZonesFenceZonesKey, QString::fromUtf8(QJsonDocument(addedZones).toJson(QJsonDocument::Compact)));
        s.remove(kAqgcMyZonesRemovedKey);   // the removed zones are out of the drone's fence now
        qCInfo(FlightZoneManagerLog) << "My zones: the drone confirmed the fence," << added.size() << "My-zone polygons";
    });
    return n;
}

int FlightZoneManager::uploadMyZonesFence(QObject* geoFenceController)
{
    auto* fence = qobject_cast<GeoFenceController*>(geoFenceController);
    if (!fence || fence->syncInProgress()) {
        return -2;                          // busy (e.g. still loading the fence after connecting): try again
    }
    // not before the connect sequence has read the drone's mission, fence and rally points: until then the fence
    // controller is empty (the write would replace the whole fence) and a write would drop the pending read, which
    // stalls the connect sequence (code review round 5 #9)
    // (initialConnectComplete, not initialPlanRequestComplete: PlanMasterController forces that one true when the
    // drone becomes active, before the parameters and the mission are read)
    PlanMasterController* pmc = fence->masterController();
    Vehicle* veh = pmc ? pmc->managerVehicle() : nullptr;
    if (!veh || pmc->offline() || !veh->isInitialConnectComplete()) {
        return -2;
    }
    // the drone's fence was not read: the controller may be empty, and the send would replace the drone's inclusion
    // polygons and circles with only the My zones (code review 10 high re-run H6; S39 checks the same)
    if (!fence->lastLoadSucceeded()) {
        return -4;
    }
    const int n = applyMyZonesToFence(geoFenceController);
    if (n >= 0) {
        qobject_cast<GeoFenceController*>(geoFenceController)->sendToVehicle();
    }
    return n;
}

int FlightZoneManager::_officialPolygonCount()
{
    int n = 0;
    for (int i = 0; i < _polygons.count(); ++i) {
        QObject* p = _polygons.get(i);
        if (p && p->property("zoneClass").toInt() != 4) n++;
    }
    return n + _circles.count();
}

static void aqgcRemoveZones(QmlObjectListModel& polys, QList<Polyhedron>& list, QList<AqgcZoneMeta>& meta, bool myZones)
{
    for (int i = polys.count() - 1; i >= 0; --i) {
        QObject* p = polys.get(i);
        if (p && (p->property("zoneClass").toInt() == 4) == myZones) {
            polys.removeAt(i)->deleteLater();
        }
    }
    for (int i = qMin(list.size(), meta.size()) - 1; i >= 0; --i) {
        if ((meta[i].cls == 4) == myZones) {
            list.removeAt(i);
            meta.removeAt(i);
        }
    }
}

// The save folder changed (S90): a new folder without My zones gets the loaded ones (the zones move with the folder,
// they are not lost); a folder that has its own file is read.
void FlightZoneManager::_onSavePathChanged()
{
    const QString folder = _settingsManager->appSettings()->geoZoneSavePath();
    if (folder == _myZonesFolder && _myZonesCopyTo.isEmpty()) {
        return;
    }
    // a copy still pending for another folder is tried again here: its zones are the confirmed list (code review 10
    // high re-run 2: folder B failed, then folder C was read as empty and the zones were gone)
    const bool copyPending = !_myZonesCopyTo.isEmpty();
    _myZonesCopyTo.clear();
    if (!folder.isEmpty() && folder != _myZonesFolder && !QFile::exists(aqgcMyZonesFile()) && (!_myZonesReadError || copyPending) && !_myZoneCache.isEmpty()) {
        qCInfo(FlightZoneManagerLog) << "Save folder changed: copying My zones to" << aqgcMyZonesFile();
        if (_writeMyZones(_myZoneCache)) {  // also reloads
            return;
        }
        // not copied: keep the list and block fence sends until it is copied (S32 Repair writes it again) or the
        // folder changes; every later read of the empty folder keeps this (code review 10 high re-run H2)
        _myZonesCopyTo = folder;
        _myZonesReadError = true;
        emit myZonesChanged();
        return;
    }
    _reloadMyZones();
}

// S32 "Repair the My zones file" (code review 10 high-2 #4, high-3 #1): the unreadable file is kept as
// my-zones.broken-<time>.geojson. The list put back is the one read in this session (newer than the .bak, which is the
// file before the last save), else the readable .bak. Every "do not enter" zone this app put into the drone's fence
// that the list lacks is added back, so a send after the repair never takes a My-zone polygon out of the fence.
// A readable file that only lacks such zones (the file of another save folder) keeps its own zones (high re-run H3).
int FlightZoneManager::repairMyZonesFile()
{
    if (qgcApp()->toolbox()->settingsManager()->appSettings()->geoZoneSavePath().isEmpty()) return -1;
    const QString file = aqgcMyZonesFile();
    bool readable = false;
    const QVariantList read = _readMyZones(&readable);
    if (readable && QFile::exists(file)) {
        _reloadMyZones();
        if (!_myZonesReadError) return 0;
        // a readable file that lacks My-zone polygons of the drone's fence (e.g. the file of another save folder):
        // its zones stay, the missing ones are added below (code review 10 high re-run H3)
    }
    QString aside;
    if (!readable && QFile::exists(file)) {
        aside = file.left(file.length() - 8) + QStringLiteral(".broken-%1.geojson").arg(QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmmss")));
        if (!QFile::rename(file, aside)) return -1;
        qCWarning(FlightZoneManagerLog) << "My zones file could not be read, kept as" << aside;
    }
    // every zone known: the zones the file still gives (also from a partly broken file: code review 10 high re-run 2),
    // the last list (with the zones kept while not confirmed), else the readable .bak
    QList<QVariantList> lists{read, _myZoneCache};
    if (!_myZoneCacheLoaded) {
        const QString bak = file + QStringLiteral(".bak");
        if (QFile::exists(bak) && !QFile::exists(file) && QFile::copy(bak, file)) {
            bool bakOk = false;
            const QVariantList b = _readMyZones(&bakOk);
            QFile::remove(file);
            if (bakOk) lists << b;
        }
    }
    QVariantList list = aqgcMergeZones(lists);
    // plus every "do not enter" zone of the drone's fence the list lacks (not those the pilot removed in S32 since the
    // last send: they are meant to go)
    list += aqgcZonesFromDroneOutlines(list);
    int recovered = 0;
    for (const QVariant& zv : list) if (zv.toMap().value("recovered").toBool()) ++recovered;
    if (!_writeMyZones(list)) {
        if (!aside.isEmpty() && !QFile::exists(file)) QFile::rename(aside, file);   // nothing changed
        return -1;
    }
    return _myZonesReadError ? -1 : recovered;
}

void FlightZoneManager::_reloadMyZones()
{
    {
        QWriteLocker locker(&_zoneLock);
        aqgcRemoveZones(_polygons, _noFlyZoneList, _noFlyZoneMeta, true);
        buildZoneTrees(_noFlyZoneList, _zoneAABBTree);
    }
    _loadMyZones();
}

void FlightZoneManager::_removeOfficialZones()
{
    _setOfficialCoverage(false, false);
    _downloadedAreaValid = false;           // the zones are gone: the area must be asked for again
    QWriteLocker locker(&_zoneLock);
    aqgcRemoveZones(_polygons, _noFlyZoneList, _noFlyZoneMeta, false);
    _circles.clearAndDeleteContents();
    buildZoneTrees(_noFlyZoneList, _zoneAABBTree);
}

void FlightZoneManager::_setOfficialCoverage(bool all, bool areaValid, const QGeoRectangle& area)
{
    _officialAll = all;
    _officialAreaValid = areaValid;
    _officialArea = area;
    ++_officialDataRevision;
    emit officialDataChanged();
}

bool FlightZoneManager::officialDataCovers(const QVariantList& path) const
{
    if (_officialAll) {
        return true;
    }
    if (!_officialAreaValid) {
        return false;
    }
    for (const QVariant& v : path) {
        const QGeoCoordinate c = v.value<QGeoCoordinate>();
        if (!c.isValid() || !_officialArea.contains(c)) {
            return false;
        }
    }
    return true;
}

void FlightZoneManager::_setZoneError(const QString& error)
{
    if (error != _zoneError) {
        _zoneError = error;
        emit zoneErrorChanged();
    }
}


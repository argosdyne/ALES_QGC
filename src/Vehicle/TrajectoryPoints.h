/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#pragma once

#include "QmlObjectListModel.h"

#include <QGeoCoordinate>
#include <QElapsedTimer>

class Vehicle;

class TrajectoryPoints : public QObject
{
    Q_OBJECT

public:
    TrajectoryPoints(Vehicle* vehicle, QObject* parent = nullptr);

    Q_INVOKABLE QVariantList list(void) const { return _points; }

    void start  (void);
    void stop   (void);

public slots:
    void clear  (void);

signals:
    void pointAdded     (QGeoCoordinate coordinate);
    void updateLastPoint(QGeoCoordinate coordinate);
    void pointsCleared  (void);

private slots:
    void _vehicleCoordinateChanged(QGeoCoordinate coordinate);

private:
    Vehicle*        _vehicle;
    QVariantList    _points;
    QGeoCoordinate  _lastPoint;
    double          _lastAzimuth;
    // AQGC (Tuleap #7769): a position that would need more than _maxSpeed from the last point is held back; it is taken
    // (without adding distance) only when the next ones agree with it, e.g. after a real GPS re-fix far away.
    QElapsedTimer   _lastPointTimer;
    QGeoCoordinate  _jumpCandidate;
    QElapsedTimer   _jumpCandidateTimer;
    int             _jumpConfirmations = 0;
    static constexpr double _maxSpeed = 120.0;              ///< m/s, far above any multirotor
    static constexpr double _jumpMinDistance = 100.0;       ///< m, smaller steps are never treated as jumps
    static constexpr int    _jumpConfirmationsNeeded = 3;

    static constexpr double _distanceTolerance = 2.0;
    static constexpr double _azimuthTolerance = 1.5;
};

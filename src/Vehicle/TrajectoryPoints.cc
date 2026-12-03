/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include "TrajectoryPoints.h"
#include "Vehicle.h"

TrajectoryPoints::TrajectoryPoints(Vehicle* vehicle, QObject* parent)
    : QObject       (parent)
    , _vehicle      (vehicle)
    , _lastAzimuth  (qQNaN())
{
}

void TrajectoryPoints::_vehicleCoordinateChanged(QGeoCoordinate coordinate)
{
    // The goal of this algorithm is to limit the number of trajectory points whic represent the vehicle path.
    // Fewer points means higher performance of map display.

    if (_lastPoint.isValid()) {
        double distance = _lastPoint.distanceTo(coordinate);
        // AQGC (Tuleap #7769: 24,292,889 m flown and a red line to a place the drone never went): ignore jumps that no
        // multirotor can fly; accept a new place only when several positions in a row agree with it.
        const double seconds = _lastPointTimer.isValid() ? qMax(0.2, _lastPointTimer.elapsed() / 1000.0) : 1.0;
        if (distance > _jumpMinDistance && distance > _maxSpeed * seconds) {
            const double candidateSeconds = _jumpCandidateTimer.isValid() ? qMax(0.2, _jumpCandidateTimer.elapsed() / 1000.0) : 1.0;
            if (_jumpCandidate.isValid() && _jumpCandidate.distanceTo(coordinate) <= qMax(_jumpMinDistance, _maxSpeed * candidateSeconds)) {
                _jumpConfirmations++;
            } else {
                _jumpConfirmations = 1;
            }
            _jumpCandidate = coordinate;
            _jumpCandidateTimer.start();
            if (_jumpConfirmations < _jumpConfirmationsNeeded) {
                return;
            }
            // the drone really is there now: continue the track from here, no distance for the jump
            _jumpCandidate = QGeoCoordinate();
            _jumpConfirmations = 0;
            _lastAzimuth = qQNaN();
            _lastPoint = coordinate;
            _lastPointTimer.start();
            _points.append(QVariant::fromValue(coordinate));
            emit pointAdded(coordinate);
            return;
        }
        _jumpCandidate = QGeoCoordinate();
        _jumpConfirmations = 0;
        _lastPointTimer.start();        // time since the last accepted position
        if (distance > _distanceTolerance) {
            //-- Update flight distance
            _vehicle->updateFlightDistance(distance);
            // Vehicle has moved far enough from previous point for an update
            double newAzimuth = _lastPoint.azimuthTo(coordinate);
            if (qIsNaN(_lastAzimuth) || qAbs(newAzimuth - _lastAzimuth) > _azimuthTolerance) {
                // The new position IS NOT colinear with the last segment. Append the new position to the list.
                _lastAzimuth = _lastPoint.azimuthTo(coordinate);
                _lastPoint = coordinate;
                _points.append(QVariant::fromValue(coordinate));
                emit pointAdded(coordinate);
            } else {
                // The new position IS colinear with the last segment. Don't add a new point, just update
                // the last point to be the new position.
                _lastPoint = coordinate;
                _points[_points.count() - 1] = QVariant::fromValue(coordinate);
                emit updateLastPoint(coordinate);
            }
        }
    } else {
        // Add the very first trajectory point to the list
        _lastPoint = coordinate;
        _lastPointTimer.start();
        _points.append(QVariant::fromValue(coordinate));
        emit pointAdded(coordinate);
    }
}

void TrajectoryPoints::start(void)
{
    clear();
    connect(_vehicle, &Vehicle::coordinateChanged, this, &TrajectoryPoints::_vehicleCoordinateChanged);
}

void TrajectoryPoints::stop(void)
{
    disconnect(_vehicle, &Vehicle::coordinateChanged, this, &TrajectoryPoints::_vehicleCoordinateChanged);
}

void TrajectoryPoints::clear(void)
{
    _points.clear();
    _lastPoint = QGeoCoordinate();
    _lastPointTimer.invalidate();
    _jumpCandidate = QGeoCoordinate();
    _jumpConfirmations = 0;
    _lastAzimuth = qQNaN();
    emit pointsCleared();
}

/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                      2.12
import QtQuick.Controls             2.4
import QtLocation                   5.3
import QtPositioning                5.3
import QtQuick.Dialogs              1.2
import QtQuick.Layouts              1.11
import MAVLink                      1.0

import QGroundControl               1.0
import QGroundControl.Controllers   1.0
import QGroundControl.FactSystem    1.0
import QGroundControl.Controls      1.0
import QGroundControl.FlightDisplay 1.0
import QGroundControl.FlightMap     1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Vehicle       1.0

FlightMap {
    id:                         _root
    readonly property var tetherStation: QGroundControl.corePlugin.elistairStationManager
    // The ST-12 RTL contract assumes Home is the physical station location.
    MapPolyline {
        visible: _root.tetherStation && _root.tetherStation.hasMonitoring && _activeVehicle && _activeVehicle.homePosition.isValid && _activeVehicle.coordinate.isValid
        line.width: 3
        line.color: _root.tetherStation.noPower ? "#e1544e" : _root.tetherStation.linkLost ? "#68717b" : "#d68714"
        path: visible ? [_activeVehicle.homePosition, _activeVehicle.coordinate] : []
    }
    allowGCSLocationCenter:     true
    allowVehicleLocationCenter: !_keepVehicleCentered
    planView:                   false
    zoomLevel:                  QGroundControl.flightMapZoom
    center:                     QGroundControl.flightMapPosition

    property Item pipState: _pipState
    PipState {
        id:         _pipState
        pipOverlay: _pipOverlay
        isDark:     pipMode ? true : isSatelliteMap
        canWindow:  false
    }

    property var    rightPanelWidth
    property var    planMasterController
    property bool   pipMode:                    false   // true: map is shown in a small pip mode
    // A draft is deliberately separate from the existing, commanded GoTo marker.
    property bool   gotoSelectionEnabled:       false
    property bool   gotoTargetEditorVisible:    false
    property bool   gotoEditorHiddenForConfirmation: false
    property bool   gotoDirectConfirmationRequested: false
    property bool   gotoCoordinatesEntry:       false
    property bool   mapTapMenuVisible:          false
    property var    mapTapCoordinate:           QtPositioning.coordinate()
    property bool   gotoProgressActive:         false
    property string gotoRejectionMessage:       ""
    property string gotoRejectionGuidance:      ""
    // Every failed GoTo check, [{ code, reason, guidance }]. gotoRejectionMessage
    // and gotoRejectionGuidance hold the first, so one reason reads as before.
    property var    gotoRejectionBlocks:        []
    // Target altitude to put back in a reopened Go to coordinates window (NaN = use
    // the current altitude). Consumed by the window when it loads.
    property real   gotoDraftAltitudeMeters:    NaN
    property string _gotoRejectionKey:          ""
    // A dismissed banner must not discard the selected blocked target.
    property bool   gotoBlockActive:            false
    // The marker is being dragged over a blocked position during the slide
    // confirmation: drawn as blocked until it is dropped somewhere valid.
    property bool   gotoDraftDragBlocked:       false
    readonly property bool gotoConfirmationPending: !!(globals.guidedControllerFlyView &&
        globals.guidedControllerFlyView.confirmDialog && globals.guidedControllerFlyView.confirmDialog.visible &&
        globals.guidedControllerFlyView.confirmDialog.actionData &&
        globals.guidedControllerFlyView.confirmDialog.actionData.map === _root)
    property var    gotoDraftCoordinate:        QtPositioning.coordinate()
    property var    gotoProgressCoordinate:     QtPositioning.coordinate()
    // Snapshot the vehicle position when this GoTo starts. The progress panel
    // uses it for the completed Trip distance, not the vehicle's live position.
    property var    gotoProgressStartCoordinate: QtPositioning.coordinate()
    // Telemetry-derived points collected only while this GoTo is active. This
    // keeps the red line scoped to GoTo instead of showing the whole armed-flight track.
    property var    gotoFlownTrack:              []
    property int    gotoProgressAltitudeMode:   QGroundControl.AltitudeModeRelative
    property bool   gotoArrivalConfirmed:       false
    // Trip timing lives here, not in the progress panel, so it survives the panel being
    // reloaded (camera view, new draft target). Date.now() milliseconds; 0 = not set.
    property double gotoTripStartedAt:          0
    property double gotoArrivedAt:              0
    // This is currently the GCS arrival threshold. Keep the map visual and
    // progress check tied to one value until firmware-specific criteria land.
    readonly property real gotoArrivalRadiusMeters: 2
    // One display precision for every GoTo coordinate (editor, confirmation, progress panel).
    readonly property int  gotoCoordinateDecimals: 6
    property bool   gotoProgressPaused:         false
    // G-04: state of the last GoTo command sent: "" (none), "pending" (waiting for
    // the vehicle's ACK), "accepted" or "failed" (critical message, resend choice).
    property string gotoCommandState:           ""
    property string gotoCommandFailure:         ""
    // A result that arrives while the command is being sent (a duplicate command
    // or an early failure is answered at once), kept until the GoTo starts.
    property bool   _gotoCommandSending:        false
    property var    _gotoCommandEarlyResult:    null
    // The GoTo command failed while the link was lost: "Communication lost" is
    // already shown, so the failure is reported once, when the link is back.
    property bool   _gotoCommandFailureDeferred: false
    property string gotoProgressTermination:    ""
    // GoTo ended by a flight mode change (toolbar, RC, failsafe) or an RTL/Land
    // command before arrival: the panel shows a CANCELLED result for 5 s, or
    // until the operator closes it.
    property bool   gotoCancelled:              false
    property string gotoCancelSource:           ""      // "toolbar", "command", or "" (RC, failsafe, other)
    property string gotoCancelMode:             ""
    property real   gotoCancelFlownMeters:      NaN
    property real   gotoCancelSeconds:          NaN
    property real   gotoCancelRemainingMeters:  NaN
    property string _gotoToolbarMode:           ""
    property double _gotoToolbarModeAt:         0
    readonly property bool gotoTerminationModeConfirmed: {
        if (!gotoProgressActive || !_activeVehicle || !gotoProgressTermination.length) {
            return false
        }
        if (gotoProgressTermination === "rtl") {
            return _activeVehicle.flightMode === _activeVehicle.rtlFlightMode ||
                   _activeVehicle.flightMode === _activeVehicle.smartRTLFlightMode
        }
        if (gotoProgressTermination === "land") {
            return _activeVehicle.flightMode === _activeVehicle.landFlightMode
        }
        return gotoProgressTermination === "takeControl" &&
               _activeVehicle.flightMode === _activeVehicle.takeControlFlightMode
    }
    readonly property bool gotoAvailable:       globals.guidedControllerFlyView ? globals.guidedControllerFlyView.showGotoLocation : false
    property bool gotoBatteryLow: false
    readonly property bool gotoGpsFixValid:     _activeVehicle && _activeVehicle.gps && Number(_activeVehicle.gps.lock.rawValue) >= 3

    function updateGotoBatteryState() {
        var blocked = false
        for (var i = 0; i < gotoBatteryStates.count; i++) {
            var entry = gotoBatteryStates.itemAt(i)
            if (entry && entry.low) {
                blocked = true
                break
            }
        }
        gotoBatteryLow = blocked
    }

    Repeater {
        id: gotoBatteryStates
        model: _root._activeVehicle ? _root._activeVehicle.batteries : null
        onItemAdded: Qt.callLater(_root.updateGotoBatteryState)
        onItemRemoved: Qt.callLater(_root.updateGotoBatteryState)
        delegate: Item {
            visible: false
            property var battery: object
            readonly property int chargeState: battery ? Number(battery.chargeState.rawValue) : MAVLink.MAV_BATTERY_CHARGE_STATE_UNDEFINED
            readonly property bool low: chargeState === MAVLink.MAV_BATTERY_CHARGE_STATE_LOW ||
                                        chargeState === MAVLink.MAV_BATTERY_CHARGE_STATE_CRITICAL ||
                                        chargeState === MAVLink.MAV_BATTERY_CHARGE_STATE_EMERGENCY ||
                                        chargeState === MAVLink.MAV_BATTERY_CHARGE_STATE_FAILED
            onLowChanged: Qt.callLater(_root.updateGotoBatteryState)
        }
    }
    readonly property real gotoDraftDistance:   gotoSelectionEnabled && gotoDraftCoordinate.isValid && _activeVehicleCoordinate.isValid ?
                                                _activeVehicleCoordinate.distanceTo(gotoDraftCoordinate) : NaN
    readonly property var gotoRemainingRouteTarget: gotoSelectionEnabled ? gotoDraftCoordinate : gotoProgressCoordinate
    // The Go to coordinates window is open (not a blocked target): the map shows
    // no GoTo target or route, neither the one being typed nor a running one.
    readonly property bool gotoCoordinatesWindowOpen: gotoSelectionEnabled && gotoCoordinatesEntry && !gotoBlockActive
    readonly property bool gotoRemainingRouteVisible: _activeVehicleCoordinate.isValid && gotoRemainingRouteTarget.isValid &&
                                                      !gotoCoordinatesWindowOpen &&
                                                      (gotoSelectionEnabled ||
                                                       (gotoProgressActive && !gotoArrivalConfirmed && !gotoCancelled))
    readonly property real gotoRemainingRouteDistance: gotoRemainingRouteVisible ?
                                                        _activeVehicleCoordinate.distanceTo(gotoRemainingRouteTarget) : NaN
    readonly property int gotoRemainingDashCount: isFinite(gotoRemainingRouteDistance) && gotoRemainingRouteDistance > 0 ?
                                                Math.min(48, Math.max(1, Math.ceil(gotoRemainingRouteDistance / 35))) : 0
    // Choosing a new target while a GoTo runs: the current target and its route
    // stay on the map, faded, next to the new target's route.
    readonly property bool gotoRetargeting: gotoSelectionEnabled && gotoProgressActive && !gotoCancelled &&
                                            (gotoBlockActive || !gotoCoordinatesEntry) &&
                                            gotoProgressCoordinate.isValid && gotoDraftCoordinate.isValid
    readonly property real gotoCurrentRouteDistance: gotoRetargeting && _activeVehicleCoordinate.isValid ?
                                                     _activeVehicleCoordinate.distanceTo(gotoProgressCoordinate) : NaN
    readonly property int gotoCurrentDashCount: isFinite(gotoCurrentRouteDistance) && gotoCurrentRouteDistance > 0 ?
                                                Math.min(48, Math.max(1, Math.ceil(gotoCurrentRouteDistance / 35))) : 0
    readonly property bool gotoArrivalCircleVisible: gotoProgressActive && gotoArrivalConfirmed && !gotoCoordinatesWindowOpen &&
                                                     gotoProgressCoordinate.isValid && gotoArrivalRadiusMeters > 0

    function gotoDraftDistanceText() {
        if (!isFinite(gotoDraftDistance)) {
            return "--"
        }
        return Number(QGroundControl.unitsConversion.metersToAppSettingsHorizontalDistanceUnits(gotoDraftDistance)).toFixed(0) +
                " " + QGroundControl.unitsConversion.appSettingsHorizontalDistanceUnitsString
    }

    function gotoRemainingRouteDistanceText() {
        if (!isFinite(gotoRemainingRouteDistance)) {
            return "--"
        }
        return Number(QGroundControl.unitsConversion.metersToAppSettingsHorizontalDistanceUnits(gotoRemainingRouteDistance)).toFixed(0) +
                " " + QGroundControl.unitsConversion.appSettingsHorizontalDistanceUnitsString
    }

    // ---- GoTo ETA ----
    // One model for the confirmation step and the progress panel, so both show the same
    // ETA when the GoTo starts. Speeds come from the vehicle's own parameters when it has
    // them; the mission planning speeds in Application Settings are only the fallback.
    Repeater {
        id: gotoSpeedParams
        // FactPanelController binds to the active vehicle when it is created, so a new
        // model per vehicle recreates it.
        model: _activeVehicle && _activeVehicle.parameterManager.parametersReady ? [_activeVehicle] : []
        delegate: Item {
            visible: false
            FactPanelController { id: paramController }

            function _value(name, scale) {
                var fact = paramController.parameterExists(-1, name) ? paramController.getParameterFact(-1, name, false) : null
                return fact ? Number(fact.rawValue) * scale : NaN
            }

            // ArduPilot uses cm/s and cm/s/s (jerk in m/s/s/s), PX4 uses m/s, m/s/s and m/s/s/s.
            readonly property var limits: paramController.parameterExists(-1, "WPNAV_SPEED") ? {
                    horizontal: _value("WPNAV_SPEED", 0.01),
                    up:         _value("WPNAV_SPEED_UP", 0.01),
                    down:       _value("WPNAV_SPEED_DN", 0.01),
                    accel:      _value("WPNAV_ACCEL", 0.01),
                    jerk:       _value("WPNAV_JERK", 1)
                } : paramController.parameterExists(-1, "MPC_XY_CRUISE") ? {
                    horizontal: _value("MPC_XY_CRUISE", 1),
                    up:         _value("MPC_Z_V_AUTO_UP", 1),
                    down:       _value("MPC_Z_V_AUTO_DN", 1),
                    accel:      _value("MPC_ACC_HOR", 1),
                    jerk:       _value("MPC_JERK_AUTO", 1)
                } : null
        }
    }

    function gotoSpeedLimits() {
        var item = gotoSpeedParams.count > 0 ? gotoSpeedParams.itemAt(0) : null
        var params = item ? item.limits : null
        var appSettings = QGroundControl.settingsManager.appSettings
        function pick(value, fallback) {
            return isFinite(value) && value > 0 ? value : fallback
        }
        return {
            horizontal: pick(params ? params.horizontal : NaN, Number(appSettings.offlineEditingHoverSpeed.rawValue)),
            up:         pick(params ? params.up : NaN, Number(appSettings.offlineEditingAscentSpeed.rawValue)),
            down:       pick(params ? params.down : NaN, Number(appSettings.offlineEditingDescentSpeed.rawValue)),
            accel:      pick(params ? params.accel : NaN, NaN),
            jerk:       pick(params ? params.jerk : NaN, NaN)
        }
    }

    // Time to change speed by deltaSpeed. With a jerk limit the acceleration ramps up and
    // down (S-curve), as ArduPilot and PX4 do, which is slower than a constant acceleration.
    function _gotoSpeedChangeSeconds(deltaSpeed, accel, jerk) {
        if (!(deltaSpeed > 0)) {
            return 0
        }
        if (!(jerk > 0)) {
            return deltaSpeed / accel
        }
        // Below a*a/j the jerk limit stops the acceleration from reaching accel.
        return deltaSpeed >= accel * accel / jerk ? deltaSpeed / accel + accel / jerk : 2 * Math.sqrt(deltaSpeed / jerk)
    }

    // Distance flown while accelerating from startSpeed to peakSpeed and then stopping.
    // A symmetric speed change covers its average speed times its duration.
    function _gotoAccelDecelMeters(startSpeed, peakSpeed, accel, jerk) {
        return (startSpeed + peakSpeed) / 2 * _gotoSpeedChangeSeconds(peakSpeed - startSpeed, accel, jerk) +
               peakSpeed / 2 * _gotoSpeedChangeSeconds(peakSpeed, accel, jerk)
    }

    // Time to fly a straight line that starts at startSpeed, cruises at cruiseSpeed and
    // stops at the end. When the line is too short to reach cruiseSpeed, the peak speed
    // is found by bisection.
    function _gotoTravelSeconds(distance, startSpeed, cruiseSpeed, accel, jerk) {
        if (!(distance > 0)) {
            return 0
        }
        if (!(cruiseSpeed > 0)) {
            return NaN
        }
        var v0 = Math.max(0, Math.min(isFinite(startSpeed) ? startSpeed : 0, cruiseSpeed))
        if (!(accel > 0)) {
            return distance / cruiseSpeed
        }
        if (_gotoAccelDecelMeters(v0, v0, accel, jerk) >= distance) {
            // Already too fast to do more than brake.
            return 2 * distance / Math.max(v0, 0.01)
        }
        var peakSpeed = cruiseSpeed
        var cruiseMeters = distance - _gotoAccelDecelMeters(v0, cruiseSpeed, accel, jerk)
        if (cruiseMeters < 0) {
            var low = v0
            var high = cruiseSpeed
            for (var i = 0; i < 30; i++) {
                peakSpeed = (low + high) / 2
                if (_gotoAccelDecelMeters(v0, peakSpeed, accel, jerk) > distance) {
                    high = peakSpeed
                } else {
                    low = peakSpeed
                }
            }
            peakSpeed = low
            cruiseMeters = 0
        }
        return _gotoSpeedChangeSeconds(peakSpeed - v0, accel, jerk) +
               _gotoSpeedChangeSeconds(peakSpeed, accel, jerk) +
               cruiseMeters / peakSpeed
    }

    // verticalMeters > 0 climbs. The vehicle climbs or descends while it flies, so the
    // slower of the two axes sets the ETA.
    function gotoEtaSeconds(horizontalMeters, verticalMeters, currentGroundSpeed) {
        if (!isFinite(horizontalMeters)) {
            return NaN
        }
        var limits = gotoSpeedLimits()
        var horizontal = _gotoTravelSeconds(horizontalMeters, currentGroundSpeed, limits.horizontal, limits.accel, limits.jerk)
        var vertical = isFinite(verticalMeters) && verticalMeters !== 0 ?
                    Math.abs(verticalMeters) / (verticalMeters > 0 ? limits.up : limits.down) : 0
        return Math.max(horizontal, vertical)
    }

    function gotoEtaText(seconds) {
        if (!isFinite(seconds) || seconds < 0) {
            return "--:--"
        }
        var rounded = Math.round(seconds)
        return Math.floor(rounded / 60) + ":" + (rounded % 60 < 10 ? "0" : "") + (rounded % 60)
    }

    // Target altitude minus the current altitude, both in the given altitude reference.
    function gotoVerticalMeters(targetAltitudeMeters, altitudeMode) {
        if (!_activeVehicle) {
            return NaN
        }
        var current = Number((altitudeMode === QGroundControl.AltitudeModeAbsolute ?
                                  _activeVehicle.altitudeAMSL : _activeVehicle.altitudeRelative).rawValue)
        return Number(targetAltitudeMeters) - current
    }

    function gotoConfirmationSummary(distanceMeters, verticalMeters) {
        if (!isFinite(distanceMeters)) {
            return qsTr("Go to location: -- · ETA --")
        }

        var units = QGroundControl.unitsConversion
        var groundSpeed = _activeVehicle ? Number(_activeVehicle.groundSpeed.rawValue) : 0
        var eta = gotoEtaText(gotoEtaSeconds(distanceMeters, verticalMeters, groundSpeed))
        var distanceText = Number(units.metersToAppSettingsHorizontalDistanceUnits(distanceMeters)).toFixed(0) +
                " " + units.appSettingsHorizontalDistanceUnitsString
        return qsTr("Go to location: %1 · ETA %2").arg(distanceText).arg(eta)
    }

    function gotoRemainingDashPath(index) {
        if (!gotoRemainingRouteVisible) {
            return []
        }
        return _gotoDashPath(gotoRemainingRouteTarget, gotoRemainingRouteDistance, gotoRemainingDashCount, index)
    }

    function gotoCurrentDashPath(index) {
        if (!gotoRetargeting) {
            return []
        }
        return _gotoDashPath(gotoProgressCoordinate, gotoCurrentRouteDistance, gotoCurrentDashCount, index)
    }

    // One dash of a dashed line from the vehicle to target.
    function _gotoDashPath(target, distance, count, index) {
        if (count === 0 || !isFinite(distance) || !_activeVehicleCoordinate.isValid) {
            return []
        }
        var segmentLength = distance / count
        var startDistance = index * segmentLength
        var endDistance = Math.min(distance, startDistance + segmentLength * 0.58)
        var bearing = _activeVehicleCoordinate.azimuthTo(target)
        return [
            _activeVehicleCoordinate.atDistanceAndAzimuth(startDistance, bearing),
            _activeVehicleCoordinate.atDistanceAndAzimuth(endDistance, bearing)
        ]
    }

    function _goToTrackCoordinate(coordinate) {
        return QtPositioning.coordinate(coordinate.latitude, coordinate.longitude, coordinate.altitude)
    }

    function _appendGoToTrackPoint(coordinate) {
        if (!gotoProgressActive || gotoCancelled || !coordinate || !coordinate.isValid) {
            return
        }
        var track = gotoFlownTrack.slice(0)
        var point = _goToTrackCoordinate(coordinate)
        if (!track.length || track[track.length - 1].distanceTo(point) > 0.01) {
            track.push(point)
            gotoFlownTrack = track
        }
    }

    function _updateGoToTrackPoint(coordinate) {
        if (!gotoProgressActive || gotoCancelled || !coordinate || !coordinate.isValid) {
            return
        }
        var track = gotoFlownTrack.slice(0)
        var point = _goToTrackCoordinate(coordinate)
        // Keep the start point fixed. The next point is continuously updated
        // until the trajectory sampler detects a change of direction.
        if (track.length < 2) {
            track.push(point)
        } else {
            track[track.length - 1] = point
        }
        gotoFlownTrack = track
    }

    function beginGotoLocationConfirmation(coordinate) {
        var vehicle = _activeVehicle
        if (!gotoAvailable || pipMode || gotoProgressTermination.length || !vehicle || !coordinate || !coordinate.isValid) {
            return
        }

        var altitudeMode = Number(QGroundControl.settingsManager.flyViewSettings.gotoAltitudeReference.rawValue)
        var targetAltitudeMeters = Number((altitudeMode === QGroundControl.AltitudeModeAbsolute ?
                                               vehicle.altitudeAMSL : vehicle.altitudeRelative).rawValue)
        var validation = validateGotoTarget(coordinate, targetAltitudeMeters, altitudeMode)
        // The default target altitude is the current altitude, kept within the GoTo
        // altitude limits: a drone flying below the minimum (or above the maximum)
        // still gets the slide confirmation and sets the altitude with the slider.
        if (isFinite(targetAltitudeMeters) && isFinite(validation.minimumAltitudeMeters) &&
                isFinite(validation.maximumAltitudeMeters)) {
            var limitedAltitudeMeters = Math.max(validation.minimumAltitudeMeters,
                                                 Math.min(validation.maximumAltitudeMeters, targetAltitudeMeters))
            if (limitedAltitudeMeters !== targetAltitudeMeters) {
                targetAltitudeMeters = limitedAltitudeMeters
                validation = validateGotoTarget(coordinate, targetAltitudeMeters, altitudeMode)
            }
        }
        if (!validation.ok) {
            showGotoBlockedTarget(coordinate, validation.blocks)
            return
        }

        clearGotoRejection()
        gotoSelectionEnabled = true
        gotoTargetEditorVisible = false
        gotoEditorHiddenForConfirmation = false
        gotoDirectConfirmationRequested = true
        gotoCoordinatesEntry = false
        setGotoDraftCoordinate(coordinate, false)

        var units = QGroundControl.unitsConversion
        globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionGoto, {
            coordinate: QtPositioning.coordinate(coordinate.latitude, coordinate.longitude, validation.targetAMSL),
            vehicle: vehicle,
            map: _root,
            altitudeMode: altitudeMode,
            altitudeText: Number(units.metersToAppSettingsVerticalDistanceUnits(targetAltitudeMeters)).toFixed(1) + " " +
                          units.appSettingsVerticalDistanceUnitsString,
            targetAltitudeMeters: targetAltitudeMeters,
            minimumTargetAltitudeMeters: validation.minimumAltitudeMeters,
            maximumTargetAltitudeMeters: validation.maximumAltitudeMeters,
            homeAltitudeAMSL: validation.homeAltitudeAMSL,
            gotoSummary: gotoConfirmationSummary(validation.distanceMeters, gotoVerticalMeters(targetAltitudeMeters, altitudeMode))
        })
    }

    function beginGotoSelection(coordinate) {
        if (!gotoAvailable || pipMode || gotoProgressTermination.length) {
            return
        }
        gotoSelectionEnabled = true
        gotoTargetEditorVisible = true
        gotoEditorHiddenForConfirmation = false
        gotoDirectConfirmationRequested = false
        gotoCoordinatesEntry = true
        gotoDraftAltitudeMeters = NaN
        setGotoDraftCoordinate(coordinate, false)
    }

    // The final check at slide time failed for a target entered in the Go to
    // coordinates window: reopen that window with the same latitude, longitude
    // and altitude, where the reasons are shown in red and Go stays disabled,
    // instead of turning it into a blocked map target. No command was sent.
    // The attempt is recorded in Vehicle Messages, as G-03 asks.
    function reopenGotoCoordinates(coordinate, targetAltitudeMeters, blocks) {
        clearGotoRejection()
        gotoSelectionEnabled = true
        gotoEditorHiddenForConfirmation = false
        gotoDirectConfirmationRequested = false
        gotoCoordinatesEntry = true
        gotoDraftCoordinate = QtPositioning.coordinate(coordinate.latitude, coordinate.longitude)
        gotoDraftAltitudeMeters = targetAltitudeMeters
        gotoTargetEditorVisible = true
        if (blocks && blocks.length && _activeVehicle) {
            var reasons = []
            for (var i = 0; i < blocks.length; i++) {
                reasons.push(blocks[i].reason)
            }
            _activeVehicle.postGroundControlWarning(qsTr("GoTo blocked: %1").arg(reasons.join("; ")))
        }
    }

    function gotoBlockGuidance(message) {
        if (message === qsTr("Battery level is too low.")) {
            return qsTr("Land and recharge or replace the battery before using GoTo.")
        }
        if (message === qsTr("Target is outside the allowed area.")) {
            return qsTr("Choose a target inside the allowed area and try again.")
        }
        if (message === qsTr("Altitude is out of range.") || message.indexOf(qsTr("Altitude must be between")) === 0) {
            return qsTr("Enter an altitude within the allowed range.")
        }
        if (message === qsTr("Max travel distance exceeded.") || message.indexOf(qsTr("Target exceeds the maximum GoTo distance")) === 0) {
            return qsTr("Choose a closer target and try again.")
        }
        if (message === qsTr("The drone is not connected.")) {
            return qsTr("Restore the telemetry link and try again.")
        }
        if (message === qsTr("Available after take-off.")) {
            return qsTr("Take off and hover before using GoTo.")
        }
        if (message === qsTr("Position quality is low.")) {
            return qsTr("Wait for a valid GPS 3D fix and try again.")
        }
        if (message === qsTr("GoTo is not available.")) {
            return qsTr("Switch to a supported hover mode and try again.")
        }
        return qsTr("Choose another target and try again.")
    }

    // What to do about one failed check, looked up by its code (Tuleap bug #36984).
    function gotoBlockGuidanceForCode(code) {
        switch (code) {
        case "battery":            return qsTr("Land and recharge or replace the battery before using GoTo.")
        case "geofence":           return qsTr("Choose a target inside the allowed area and try again.")
        case "altitude-range":
        case "target-altitude":    return qsTr("Enter an altitude within the allowed range.")
        case "distance":           return qsTr("Choose a closer target and try again.")
        case "link":               return qsTr("Restore the telemetry link and try again.")
        case "link-lost":          return qsTr("The vehicle follows its failsafe setting.")
        case "command-failed":     return qsTr("Use Resend in the GoTo panel, or Cancel.")
        case "flight-state":       return qsTr("Take off and hover before using GoTo.")
        case "gps":                return qsTr("Wait for a valid GPS 3D fix and try again.")
        case "goto-unavailable":   return qsTr("Switch to a supported hover mode and try again.")
        case "current-position":
        case "current-altitude":
        case "altitude-reference": return qsTr("Wait for position and altitude telemetry, then try again.")
        }
        return qsTr("Choose another target and try again.")
    }

    // Notices about a GoTo already sent (not a blocked target): shown without
    // "GoTo rejected" and recorded as "GoTo: ...".
    function gotoNoticeCode(code) {
        return code === "link-lost" || code === "command-failed"
    }

    function gotoBlock(code, reason) {
        return { code: code, reason: reason, guidance: gotoBlockGuidanceForCode(code) }
    }

    // One reason, given as text (kept for single-message callers).
    function showGotoRejection(message, guidance) {
        showGotoRejectionBlocks([ { code: "", reason: message,
                                    guidance: guidance === undefined || !guidance.length ? gotoBlockGuidance(message) : guidance } ])
    }

    // Shows every failed check in the GoTo banner, each with what to do, and
    // records them as one Vehicle Messages entry. The same set of failed
    // checks is not recorded again while the block stays active.
    function showGotoRejectionBlocks(blocks) {
        if (!blocks || !blocks.length) {
            return
        }
        var keys = []
        var reasons = []
        for (var i = 0; i < blocks.length; i++) {
            keys.push(blocks[i].code.length ? blocks[i].code : blocks[i].reason)
            reasons.push(blocks[i].reason)
        }
        var key = keys.sort().join("|")
        var wasSameBlock = gotoBlockActive && _gotoRejectionKey === key
        gotoRejectionBlocks = blocks
        _gotoRejectionKey = key
        gotoRejectionMessage = blocks[0].reason
        gotoRejectionGuidance = blocks[0].guidance
        gotoBlockActive = true
        // A little more reading time for each extra reason.
        gotoRejectionTimer.interval = 5000 + 2500 * (blocks.length - 1)
        gotoRejectionTimer.restart()
        if (!wasSameBlock && _activeVehicle) {
            // A link lost during a GoTo is a notice, not a blocked GoTo.
            _activeVehicle.postGroundControlWarning(blocks.length === 1 && gotoNoticeCode(blocks[0].code) ?
                                                        "GoTo: " + blocks[0].reason + " " + blocks[0].guidance :
                                                        qsTr("GoTo blocked: %1").arg(reasons.join("; ")))
        }
    }

    function clearGotoRejection() {
        dismissGotoRejection()
        gotoBlockActive = false
        _gotoRejectionKey = ""
    }

    function dismissGotoRejection() {
        gotoRejectionMessage = ""
        gotoRejectionGuidance = ""
        gotoRejectionBlocks = []
        gotoRejectionTimer.stop()
    }

    function showGotoBlockedTarget(coordinate, blocks) {
        gotoSelectionEnabled = true
        gotoTargetEditorVisible = false
        gotoEditorHiddenForConfirmation = false
        gotoDirectConfirmationRequested = false
        gotoCoordinatesEntry = false
        gotoDraftCoordinate = QtPositioning.coordinate(coordinate.latitude, coordinate.longitude)
        showGotoRejectionBlocks(blocks)
    }

    Timer {
        id: gotoRejectionTimer
        interval: 5000
        repeat: false
        onTriggered: _root.dismissGotoRejection()
    }

    onGotoAvailableChanged: {
        if (!gotoAvailable) {
            var linkLost = !!_activeVehicle && _activeVehicle.vehicleLinkManager.communicationLost
            // Taken before cancelling: was a GoTo target being chosen or confirmed
            // (map draft, Go to coordinates window or slide confirmation)?
            var wasSelecting = gotoSelectionEnabled
            // Was a GoTo command sent and still followed (not handed to RTL/Land/pilot)?
            var wasRunning = gotoProgressActive && !gotoProgressTermination.length
            cancelGotoSelection()
            // A lost data link disables GoTo input, but the in-progress panel must
            // retain its target and last known values until telemetry returns.
            if (!linkLost) {
                clearGotoProgress()
            }
            // G-03: the window or confirmation just closed by itself; say why.
            // After cancelGotoSelection, which clears the banner. Same "link" code
            // as a map tap, so a following tap is not recorded twice.
            if (linkLost && wasRunning) {
                // The link went down after the GoTo was sent (also right after the
                // slide): say so, and that the flight controller's failsafe applies.
                showGotoRejectionBlocks([ gotoBlock("link-lost", qsTr("Communication lost.")) ])
            } else if (linkLost && wasSelecting) {
                showGotoRejectionBlocks([ gotoBlock("link", qsTr("The drone is not connected.")) ])
            }
        } else {
            if (gotoBlockActive && !gotoSelectionEnabled) {
                // The link is back: drop the "not connected" message, so a later
                // link loss is shown and recorded again.
                clearGotoRejection()
            }
            if (_gotoCommandFailureDeferred) {
                // Wait for the flight mode from the restored link: if the
                // failsafe took over (RTL/Land), the GoTo ends and there is
                // nothing to resend.
                gotoCommandFailureNoticeTimer.restart()
            }
        }
    }

    function showDeferredGotoCommandFailure() {
        if (!_gotoCommandFailureDeferred) {
            return
        }
        _gotoCommandFailureDeferred = false
        if (gotoProgressActive && !gotoCancelled && gotoCommandState === "failed" && !gotoProgressTermination.length &&
                _activeVehicle && !_activeVehicle.vehicleLinkManager.communicationLost) {
            showGotoRejectionBlocks([ gotoBlock("command-failed", gotoCommandFailure) ])
        }
    }

    Timer {
        id: gotoCommandFailureNoticeTimer
        interval: 1500
        repeat: false
        onTriggered: _root.showDeferredGotoCommandFailure()
    }

    function updateGotoConfirmationTarget(coordinate) {
        var controller = globals.guidedControllerFlyView
        var dialog = controller ? controller.confirmDialog : null
        var actionData = dialog ? dialog.actionData : null
        if (!dialog || !actionData || actionData.map !== _root || !_activeVehicle || !_activeVehicle.coordinate.isValid) {
            return
        }

        var distanceMeters = _activeVehicle.coordinate.distanceTo(coordinate)
        if (!isFinite(distanceMeters)) {
            return
        }

        actionData.coordinate = QtPositioning.coordinate(coordinate.latitude, coordinate.longitude, actionData.coordinate.altitude)
        actionData.gotoSummary = gotoConfirmationSummary(distanceMeters,
                                                         gotoVerticalMeters(actionData.targetAltitudeMeters, actionData.altitudeMode))
        // GuidedActionConfirm stores its display text separately from actionData.
        dialog.message = actionData.gotoSummary
    }

    // This is the single source of GoTo execution validation. It deliberately
    // re-reads vehicle telemetry and Fly View settings on every call so the
    // value checked before dispatch is never stale from the editor/slider.
    //
    // Preconditions (no link, not flying, GoTo unavailable) give one reason and
    // stop: without them the rest of the telemetry is stale or meaningless.
    // Every other check always runs and each failure is listed in result.blocks
    // [{ code, reason, guidance }], in safety order (Tuleap bug #36984). Target
    // position checks are skipped only when the target or vehicle position is
    // missing. result.code/reason/guidance are the first block, so callers that
    // need one reason (the Go to coordinates fields) work as before.
    function validateGotoTarget(coordinate, targetAltitudeMeters, altitudeMode) {
        var result = {
            ok: false,
            code: "",
            reason: "",
            guidance: "",
            blocks: [],
            distanceMeters: NaN,
            targetAMSL: NaN,
            homeAltitudeAMSL: NaN,
            minimumAltitudeMeters: NaN,
            maximumAltitudeMeters: NaN
        }
        function block(code, reason) {
            result.blocks.push(gotoBlock(code, reason))
        }
        function finish() {
            if (result.blocks.length) {
                result.code = result.blocks[0].code
                result.reason = result.blocks[0].reason
                result.guidance = result.blocks[0].guidance
            } else {
                result.ok = true
            }
            return result
        }

        updateGotoBatteryState()
        // Preconditions: one reason.
        if (!_activeVehicle || _activeVehicle.vehicleLinkManager.communicationLost) {
            block("link", qsTr("The drone is not connected."))
            return finish()
        }
        if (!_activeVehicle.armed || !_activeVehicle.flying) {
            block("flight-state", qsTr("Available after take-off."))
            return finish()
        }
        if (!gotoAvailable) {
            block("goto-unavailable", qsTr("GoTo is not available."))
            return finish()
        }

        // Vehicle state.
        if (gotoBatteryLow) {
            block("battery", qsTr("Battery level is too low."))
        }
        if (!gotoGpsFixValid) {
            block("gps", qsTr("Position quality is low."))
        }
        var targetValid = !!coordinate && coordinate.isValid
        if (!targetValid) {
            block("coordinate", qsTr("Target coordinates are invalid."))
        }
        var vehiclePositionValid = _activeVehicle.coordinate.isValid
        if (!vehiclePositionValid) {
            block("current-position", qsTr("Current position is unavailable."))
        }

        // Target altitude (independent of the target position).
        if (altitudeMode !== QGroundControl.AltitudeModeRelative && altitudeMode !== QGroundControl.AltitudeModeAbsolute) {
            block("altitude-reference", qsTr("Current altitude is unavailable."))
        } else if (!isFinite(targetAltitudeMeters)) {
            block("target-altitude", qsTr("Enter a valid target altitude."))
        } else {
            result.homeAltitudeAMSL = Number(_activeVehicle.altitudeAMSL.rawValue) - Number(_activeVehicle.altitudeRelative.rawValue)
            if (isFinite(result.homeAltitudeAMSL)) {
                result.targetAMSL = altitudeMode === QGroundControl.AltitudeModeAbsolute ?
                            targetAltitudeMeters : targetAltitudeMeters + result.homeAltitudeAMSL
                result.minimumAltitudeMeters = Number(QGroundControl.settingsManager.flyViewSettings.guidedMinimumAltitude.rawValue) +
                            (altitudeMode === QGroundControl.AltitudeModeAbsolute ? result.homeAltitudeAMSL : 0)
                result.maximumAltitudeMeters = Number(QGroundControl.settingsManager.flyViewSettings.guidedMaximumAltitude.rawValue) +
                            (altitudeMode === QGroundControl.AltitudeModeAbsolute ? result.homeAltitudeAMSL : 0)
            }
            if (!isFinite(result.targetAMSL) || !isFinite(result.minimumAltitudeMeters) || !isFinite(result.maximumAltitudeMeters)) {
                block("current-altitude", qsTr("Current altitude is unavailable."))
            } else if (targetAltitudeMeters < result.minimumAltitudeMeters || targetAltitudeMeters > result.maximumAltitudeMeters) {
                block("altitude-range", qsTr("Altitude is out of range."))
            }
        }

        // Target position: needs both a valid target and vehicle position.
        if (targetValid && vehiclePositionValid) {
            result.distanceMeters = _activeVehicle.coordinate.distanceTo(coordinate)
            if (!isFinite(result.distanceMeters)) {
                block("current-position", qsTr("Current position is unavailable."))
            } else if (result.distanceMeters > Number(QGroundControl.settingsManager.flyViewSettings.maxGoToLocationDistance.rawValue)) {
                block("distance", qsTr("Max travel distance exceeded."))
            }

            var geoFenceController = planMasterController ? planMasterController.geoFenceController : null
            if (geoFenceController && geoFenceController.fenceLoaded &&
                    geoFenceController.goToTargetBlockReason(coordinate).length) {
                // Own words: the C++ reason has no translation in this context.
                block("geofence", qsTr("Target is outside the allowed area."))
            }
        }

        return finish()
    }

    function gotoConfirmationTargetBlocks(coordinate) {
        var controller = globals.guidedControllerFlyView
        var actionData = controller && controller.confirmDialog ? controller.confirmDialog.actionData : null
        if (!actionData || actionData.map !== _root) {
            return [ gotoBlock("current-position", qsTr("Current position is unavailable.")) ]
        }
        return validateGotoTarget(coordinate, Number(actionData.targetAltitudeMeters), Number(actionData.altitudeMode)).blocks
    }

    function gotoPreExecutionBlocks(coordinate, targetAltitudeMeters, altitudeMode) {
        return validateGotoTarget(coordinate, Number(targetAltitudeMeters), Number(altitudeMode)).blocks
    }

    // The target can remain selected while the operator changes GeoFence
    // settings. Re-check it when the fence becomes active or its definition
    // is reloaded; the command must never remain eligible against the old
    // fence definition.
    function revalidateGotoTargetForGeoFence() {
        if (!gotoSelectionEnabled || gotoProgressActive || !gotoDraftCoordinate.isValid) {
            return
        }

        var geoFenceController = planMasterController ? planMasterController.geoFenceController : null
        if (!geoFenceController || !geoFenceController.fenceLoaded) {
            return
        }

        if (geoFenceController.goToTargetBlockReason(gotoDraftCoordinate).length) {
            // A pending slide confirmation was generated using the prior
            // fence. Close only that GoTo confirmation and retain its target
            // so the operator can see and correct the blocked location.
            if (gotoConfirmationPending) {
                gotoDirectConfirmationRequested = false
                gotoEditorHiddenForConfirmation = false
                globals.guidedControllerFlyView.confirmDialog.confirmCancelled()
            }
            showGotoBlockedTarget(gotoDraftCoordinate, [ gotoBlock("geofence", qsTr("Target is outside the allowed area.")) ])
        }
    }

    // A map tap while the slide confirmation is open always moves the target there.
    // A valid position updates the confirmation; a blocked one (out of range, outside
    // the GeoFence...) closes it and shows the blocked target with its reasons, so the
    // next tap can pick another point.
    function moveGotoConfirmationTarget(coordinate) {
        if (!gotoConfirmationPending || !coordinate || !coordinate.isValid) {
            return
        }
        gotoDraftDragBlocked = false
        var blocks = gotoConfirmationTargetBlocks(coordinate)
        if (!blocks.length) {
            setGotoDraftCoordinate(coordinate, false, true)
            return
        }
        // Close only the confirmation; keep the selection so the blocked target stays.
        gotoDirectConfirmationRequested = false
        gotoEditorHiddenForConfirmation = false
        globals.guidedControllerFlyView.confirmDialog.confirmCancelled()
        showGotoBlockedTarget(coordinate, blocks)
    }

    Timer {
        id: gotoGeoFenceRevalidationTimer
        interval: 0
        repeat: false
        onTriggered: _root.revalidateGotoTargetForGeoFence()
    }

    Connections {
        target: _geoFenceController
        function onFenceActiveChanged() { gotoGeoFenceRevalidationTimer.restart() }
        function onFenceLoadedChanged() { gotoGeoFenceRevalidationTimer.restart() }
        function onLoadComplete() { gotoGeoFenceRevalidationTimer.restart() }
        function onParamCircularFenceChanged() { gotoGeoFenceRevalidationTimer.restart() }
    }

    function setGotoDraftCoordinate(coordinate, panToTarget, updatePendingConfirmation) {
        if (!gotoAvailable || !gotoSelectionEnabled || (gotoConfirmationPending && !updatePendingConfirmation) || !coordinate.isValid) {
            return
        }
        var draftBlocked = false
        if (gotoConfirmationPending) {
            // The marker follows a drag anywhere. Over a blocked position it is drawn
            // as blocked and the confirmation keeps its last valid target; the drop
            // (or a tap) decides in moveGotoConfirmationTarget().
            draftBlocked = gotoConfirmationTargetBlocks(coordinate).length > 0
            gotoDraftDragBlocked = draftBlocked
            if (!draftBlocked && gotoBlockActive) {
                clearGotoRejection()
            }
        }
        if (!gotoDraftCoordinate.isValid || gotoDraftCoordinate.latitude !== coordinate.latitude || gotoDraftCoordinate.longitude !== coordinate.longitude) {
            gotoDraftCoordinate = QtPositioning.coordinate(coordinate.latitude, coordinate.longitude)
            if (gotoConfirmationPending && !draftBlocked) {
                updateGotoConfirmationTarget(gotoDraftCoordinate)
            }
        }
        _disableVehicleTracking = true
        if (panToTarget) {
            center = gotoDraftCoordinate
        }
    }

    function cancelGotoSelection() {
        if (gotoConfirmationPending && globals.guidedControllerFlyView.confirmDialog.visible) {
            globals.guidedControllerFlyView.confirmDialog.confirmCancelled()
        }
        gotoSelectionEnabled = false
        gotoTargetEditorVisible = false
        gotoEditorHiddenForConfirmation = false
        gotoDirectConfirmationRequested = false
        gotoCoordinatesEntry = false
        gotoDraftCoordinate = QtPositioning.coordinate()
        gotoDraftAltitudeMeters = NaN
        gotoDraftDragBlocked = false
        clearGotoRejection()
    }

    function hideGotoTargetEditorForConfirmation() {
        if (gotoSelectionEnabled) {
            gotoTargetEditorVisible = false
            gotoEditorHiddenForConfirmation = true
            // The coordinate form is no longer modal once the operator has
            // chosen Go; show the normal target/route confirmation preview.
            gotoCoordinatesEntry = false
        }
    }

    onGotoConfirmationPendingChanged: {
        // A drag-over-blocked state belongs to the confirmation that just opened or closed.
        gotoDraftDragBlocked = false
        // Closing the slide confirmation (X) returns to the map screen, whether it was
        // opened from a map tap or from the Go to coordinates window. A confirmed action
        // is unaffected: it uses actionData, not the draft. A GeoFence revalidation
        // clears both flags first so its blocked target stays visible.
        if (!gotoConfirmationPending && gotoSelectionEnabled &&
                (gotoDirectConfirmationRequested || gotoEditorHiddenForConfirmation)) {
            cancelGotoSelection()
        }
    }

    function clearGotoProgress() {
        gotoLocationItem.hide()
        gotoProgressActive = false
        gotoProgressPaused = false
        gotoProgressCoordinate = QtPositioning.coordinate()
        gotoProgressStartCoordinate = QtPositioning.coordinate()
        gotoFlownTrack = []
        gotoTripStartedAt = 0
        gotoArrivedAt = 0
        gotoArrivalConfirmed = false
        gotoProgressTermination = ""
        gotoCancelled = false
        gotoCancelSource = ""
        gotoCancelMode = ""
        gotoCancelCloseTimer.stop()
        gotoCommandState = ""
        gotoCommandFailure = ""
        gotoCommandTimer.stop()
        _gotoCommandFailureDeferred = false
        gotoCommandFailureNoticeTimer.stop()
        if (globals.guidedControllerFlyView) {
            globals.guidedControllerFlyView.clearGotoProgressMap(_root)
        }
    }

    // G-04: sends the GoTo command. A result given at once (duplicate command,
    // early failure) is kept for beginGotoCommand.
    function sendGotoCommand(coordinate) {
        if (!_activeVehicle) {
            return false
        }
        _gotoCommandEarlyResult = null
        _gotoCommandSending = true
        var sent = _activeVehicle.guidedModeGotoLocation(coordinate, true)
        _gotoCommandSending = false
        return sent
    }

    // After a GoTo command is sent: wait for the vehicle's ACK. Only the
    // ArduPilot plugin reports it; for others the command counts as accepted.
    function beginGotoCommand() {
        gotoCommandFailure = ""
        _gotoCommandFailureDeferred = false
        gotoCommandFailureNoticeTimer.stop()
        if (_activeVehicle && _activeVehicle.apmFirmware) {
            gotoCommandState = "pending"
            gotoCommandTimer.restart()
            var early = _gotoCommandEarlyResult
            _gotoCommandEarlyResult = null
            if (early) {
                finishGotoCommand(early.accepted, early.ackResult, early.failureCode)
            }
        } else {
            gotoCommandState = "accepted"
        }
    }

    // failureCode is Vehicle::MavCmdResultFailureCode_t: 1 = no response,
    // 2 = the previous GoTo command is still waiting for its response.
    function finishGotoCommand(accepted, ackResult, failureCode) {
        if (!gotoProgressActive || gotoCancelled || gotoCommandState !== "pending") {
            return
        }
        gotoCommandTimer.stop()
        if (accepted) {
            gotoCommandState = "accepted"
            return
        }
        gotoCommandState = "failed"
        gotoCommandFailure = failureCode === 1 ? qsTr("GoTo command was not received.") :
                             failureCode === 2 ? qsTr("The previous GoTo command is still waiting for a response.") :
                                                 qsTr("GoTo command was rejected by the vehicle.")
        if (_activeVehicle && _activeVehicle.vehicleLinkManager.communicationLost) {
            // "Communication lost" is already on screen; one message is enough.
            _gotoCommandFailureDeferred = true
            return
        }
        showGotoRejectionBlocks([ gotoBlock("command-failed", gotoCommandFailure) ])
    }

    // Resend choice (G-04): the same target and altitude, after the same checks
    // as at slide time. Never sent automatically, and never once the GoTo is
    // ending (RTL/Land from a failsafe or the operator, pilot takeover): a
    // resend would take the vehicle out of that mode.
    function resendGotoCommand() {
        if (!gotoProgressActive || gotoCancelled || gotoCommandState !== "failed" || gotoProgressTermination.length ||
                !_activeVehicle || !gotoProgressCoordinate.isValid) {
            return
        }
        var target = gotoProgressCoordinate
        var homeAltitudeAMSL = Number(_activeVehicle.altitudeAMSL.rawValue) - Number(_activeVehicle.altitudeRelative.rawValue)
        var targetAltitudeMeters = gotoProgressAltitudeMode === QGroundControl.AltitudeModeAbsolute ?
                    target.altitude : target.altitude - homeAltitudeAMSL
        var blocks = gotoPreExecutionBlocks(target, targetAltitudeMeters, gotoProgressAltitudeMode)
        if (blocks.length) {
            showGotoRejectionBlocks(blocks)
            return
        }
        if (sendGotoCommand(target)) {
            clearGotoRejection()
            gotoProgressPaused = false
            beginGotoCommand()
        }
    }

    // Cancel choice: drop this GoTo; the vehicle keeps its current mode.
    function cancelGotoCommand() {
        // The vehicle may have taken the command without its ACK reaching us (lost ACK,
        // previous command still pending, or a rejected retarget while the old GoTo
        // still runs). If it is in the GoTo mode, stop it before clearing the panel.
        if (_activeVehicle && _activeVehicle.pauseVehicleSupported &&
                !_activeVehicle.vehicleLinkManager.communicationLost &&
                _activeVehicle.flightMode === _activeVehicle.gotoFlightMode) {
            _activeVehicle.pauseVehicle()
        }
        clearGotoRejection()
        clearGotoProgress()
    }

    Timer {
        id: gotoCommandTimer
        // Longer than the command ACK timeout (5 s), in case no result comes back.
        interval: 15000
        repeat: false
        onTriggered: _root.finishGotoCommand(false, 4 /* MAV_RESULT_FAILED */, 1 /* no response */)
    }

    // The toolbar flight mode menu calls this just before it changes the mode,
    // so a cancelled GoTo can say the change came from the toolbar.
    function noteToolbarFlightMode(mode) {
        _gotoToolbarMode = mode
        _gotoToolbarModeAt = Date.now()
    }

    function _gotoFlownMeters() {
        var total = 0
        for (var i = 1; i < gotoFlownTrack.length; i++) {
            total += gotoFlownTrack[i - 1].distanceTo(gotoFlownTrack[i])
        }
        return total
    }

    // GoTo ended before arrival by a flight mode change or an RTL/Land command:
    // freeze the result and show it as CANCELLED. After arrival nothing was
    // cancelled, so the panel just closes as before.
    function showGotoCancelled(source) {
        if (!gotoProgressActive || gotoCancelled) {
            return
        }
        if (gotoArrivalConfirmed) {
            clearGotoProgress()
            return
        }
        var mode = _activeVehicle ? _activeVehicle.flightMode : ""
        if (!source.length && mode === _gotoToolbarMode && Date.now() - _gotoToolbarModeAt < 5000) {
            source = "toolbar"
        }
        _gotoToolbarMode = ""
        gotoCancelSource = source
        gotoCancelMode = mode
        gotoCancelFlownMeters = _gotoFlownMeters()
        gotoCancelSeconds = gotoTripStartedAt > 0 ? Math.max(0, (Date.now() - gotoTripStartedAt) / 1000) : NaN
        gotoCancelRemainingMeters = _activeVehicle && _activeVehicle.coordinate.isValid && gotoProgressCoordinate.isValid ?
                    _activeVehicle.coordinate.distanceTo(gotoProgressCoordinate) : NaN
        gotoProgressPaused = false
        gotoCommandTimer.stop()
        _gotoCommandFailureDeferred = false
        gotoCommandFailureNoticeTimer.stop()
        gotoLocationItem.hide()
        gotoCancelled = true
        gotoCancelCloseTimer.restart()
    }

    function closeGotoCancelled() {
        if (gotoCancelled) {
            clearGotoProgress()
        }
    }

    Timer {
        id: gotoCancelCloseTimer
        interval: 5000
        repeat: false
        onTriggered: _root.closeGotoCancelled()
    }

    function beginGotoTermination(termination) {
        if (gotoProgressActive && !gotoProgressTermination.length) {
            gotoProgressTermination = termination
        }
    }

    function pauseGotoProgress() {
        if (gotoProgressActive) {
            gotoProgressPaused = true
        }
    }

    function resumeGotoProgress() {
        if (gotoProgressActive) {
            gotoProgressPaused = false
            beginGotoCommand()
        }
    }

    // arrivedAt: when the vehicle reached the target and stopped, before the hover check
    // that confirms it, so the confirmation delay is not counted as flight time.
    function confirmGotoArrival(arrivedAt) {
        if (!gotoProgressActive || gotoArrivalConfirmed) {
            return
        }
        gotoArrivedAt = arrivedAt > 0 ? arrivedAt : Date.now()
        gotoArrivalConfirmed = true
        gotoLocationItem.setArrived()
        QGroundControl.speak(qsTr("GoTo arrived at target, hovering"))
    }

    function completeGotoSelection(coordinate, altitudeMode) {
        clearGotoRejection()
        gotoLocationItem.show(coordinate)
        gotoProgressStartCoordinate = _activeVehicle && _activeVehicle.coordinate.isValid ?
                    QtPositioning.coordinate(_activeVehicle.coordinate.latitude, _activeVehicle.coordinate.longitude) :
                    QtPositioning.coordinate()
        gotoFlownTrack = gotoProgressStartCoordinate.isValid ? [gotoProgressStartCoordinate] : []
        gotoProgressCoordinate = coordinate
        gotoProgressAltitudeMode = altitudeMode
        gotoTripStartedAt = Date.now()
        gotoArrivedAt = 0
        gotoArrivalConfirmed = false
        gotoProgressPaused = false
        gotoProgressTermination = ""
        gotoCancelled = false
        gotoCancelCloseTimer.stop()
        gotoProgressActive = true
        beginGotoCommand()
        if (globals.guidedControllerFlyView) {
            globals.guidedControllerFlyView.setGotoProgressMap(_root)
        }
        cancelGotoSelection()
    }

    on_ActiveVehicleChanged: {
        cancelGotoSelection()
        clearGotoProgress()
    }
    onPipModeChanged: {
        _adjustMapZoomForPipMode()
        // Changing the main PiP item is a presentation change only. Keep the
        // draft, confirmation, and in-progress GoTo state so it is restored
        // when the operator returns from the camera view to the map.
    }

    // An RTL/Land command from the GoTo flow: once the vehicle is in that mode,
    // show the CANCELLED result.
    onGotoTerminationModeConfirmedChanged: {
        if (gotoTerminationModeConfirmed) {
            showGotoCancelled("command")
        }
    }

    Connections {
        target: _activeVehicle
        function onGotoCommandResult(accepted, ackResult, failureCode) {
            if (_root._gotoCommandSending) {
                _root._gotoCommandEarlyResult = { accepted: accepted, ackResult: ackResult, failureCode: failureCode }
                return
            }
            _root.finishGotoCommand(accepted, ackResult, failureCode)
        }
        function onFlightModeChanged() {
            if (!gotoProgressActive || gotoCancelled || gotoProgressTermination.length || !_activeVehicle) {
                return
            }
            // Any mode other than GoTo (Guided) or its pause, selected outside the
            // GoTo flow (toolbar, RC switch, failsafe RTL/Land, pilot takeover),
            // ends this GoTo: show the CANCELLED result.
            if (_activeVehicle.flightMode !== _activeVehicle.gotoFlightMode &&
                    _activeVehicle.flightMode !== _activeVehicle.pauseFlightMode) {
                showGotoCancelled("")
            }
        }
    }
    property var    toolInsets                          // Insets for the center viewport area

    property var    _activeVehicle:             QGroundControl.multiVehicleManager.activeVehicle
    property var    _planMasterController:      planMasterController
    property var    _geoFenceController:        planMasterController.geoFenceController
    property var    _geoCageController:         planMasterController.geoCageController
    property var    _rallyPointController:      planMasterController.rallyPointController
    property var    _activeVehicleCoordinate:   _activeVehicle ? _activeVehicle.coordinate : QtPositioning.coordinate()
    property real   _toolButtonTopMargin:       parent.height - mainWindow.height + (ScreenTools.defaultFontPixelHeight / 2)
    property real   _toolsMargin:               ScreenTools.defaultFontPixelWidth * 0.75
    property var    _flyViewSettings:           QGroundControl.settingsManager.flyViewSettings
    property bool   _keepMapCenteredOnVehicle:  _flyViewSettings.keepMapCenteredOnVehicle.rawValue

    property bool   _disableVehicleTracking:    false
    property bool   _keepVehicleCentered:       pipMode ? true : false
    property bool   _saveZoomLevelSetting:      true

    function _adjustMapZoomForPipMode() {
        _saveZoomLevelSetting = false
        if (pipMode) {
            if (QGroundControl.flightMapZoom > 3) {
                zoomLevel = QGroundControl.flightMapZoom - 3
            }
        } else {
            zoomLevel = QGroundControl.flightMapZoom
        }
        _saveZoomLevelSetting = true
    }

    onVisibleChanged: {
        if (visible) {
            // Synchronize center position with Plan View
            center = QGroundControl.flightMapPosition
        }
    }

    onZoomLevelChanged: {
        if (_saveZoomLevelSetting) {
            QGroundControl.flightMapZoom = zoomLevel
        }
    }
    onCenterChanged: {
        QGroundControl.flightMapPosition = center
    }

    // We track whether the user has panned or not to correctly handle automatic map positioning
    Connections {
        target: gesture

        function onPanStarted() {       _disableVehicleTracking = true }
        function onFlickStarted() {     _disableVehicleTracking = true }
        function onPanFinished() {      panRecenterTimer.restart() }
        function onFlickFinished() {    panRecenterTimer.restart() }
    }

    function pointInRect(point, rect) {
        return point.x > rect.x &&
                point.x < rect.x + rect.width &&
                point.y > rect.y &&
                point.y < rect.y + rect.height;
    }

    property real _animatedLatitudeStart
    property real _animatedLatitudeStop
    property real _animatedLongitudeStart
    property real _animatedLongitudeStop
    property real animatedLatitude
    property real animatedLongitude

    onAnimatedLatitudeChanged: _root.center = QtPositioning.coordinate(animatedLatitude, animatedLongitude)
    onAnimatedLongitudeChanged: _root.center = QtPositioning.coordinate(animatedLatitude, animatedLongitude)

    NumberAnimation on animatedLatitude { id: animateLat; from: _animatedLatitudeStart; to: _animatedLatitudeStop; duration: 1000 }
    NumberAnimation on animatedLongitude { id: animateLong; from: _animatedLongitudeStart; to: _animatedLongitudeStop; duration: 1000 }

    function animatedMapRecenter(fromCoord, toCoord) {
        _animatedLatitudeStart = fromCoord.latitude
        _animatedLongitudeStart = fromCoord.longitude
        _animatedLatitudeStop = toCoord.latitude
        _animatedLongitudeStop = toCoord.longitude
        animateLat.start()
        animateLong.start()
    }

    // returns the rectangle formed by the four center insets
    // used for checking if vehicle is under ui, and as a target for recentering the view
    function _insetCenterRect() {
        return Qt.rect(toolInsets.leftEdgeCenterInset,
                       toolInsets.topEdgeCenterInset,
                       _root.width - toolInsets.leftEdgeCenterInset - toolInsets.rightEdgeCenterInset,
                       _root.height - toolInsets.topEdgeCenterInset - toolInsets.bottomEdgeCenterInset)
    }

    // returns the four rectangles formed by the 8 corner insets
    // used for detecting if the vehicle has flown under the instrument panel, virtual joystick etc
    function _insetCornerRects() {
        var rects = {
        "topleft":      Qt.rect(0,0,
                               toolInsets.leftEdgeTopInset,
                               toolInsets.topEdgeLeftInset),
        "topright":     Qt.rect(_root.width-toolInsets.rightEdgeTopInset,0,
                               toolInsets.rightEdgeTopInset,
                               toolInsets.topEdgeRightInset),
        "bottomleft":   Qt.rect(0,_root.height-toolInsets.bottomEdgeLeftInset,
                               toolInsets.leftEdgeBottomInset,
                               toolInsets.bottomEdgeLeftInset),
        "bottomright":  Qt.rect(_root.width-toolInsets.rightEdgeBottomInset,_root.height-toolInsets.bottomEdgeRightInset,
                               toolInsets.rightEdgeBottomInset,
                               toolInsets.bottomEdgeRightInset)}
        return rects
    }

    function recenterNeeded() {
        var vehiclePoint = _root.fromCoordinate(_activeVehicleCoordinate, false /* clipToViewport */)
        var centerRect = _insetCenterRect()
        //return !pointInRect(vehiclePoint,insetRect)

        // If we are outside the center inset rectangle, recenter
        if(!pointInRect(vehiclePoint, centerRect)){
            return true
        }

        // if we are inside the center inset rectangle
        // then additionally check if we are underneath one of the corner inset rectangles
        var cornerRects = _insetCornerRects()
        if(pointInRect(vehiclePoint, cornerRects["topleft"])){
            return true
        } else if(pointInRect(vehiclePoint, cornerRects["topright"])){
            return true
        } else if(pointInRect(vehiclePoint, cornerRects["bottomleft"])){
            return true
        } else if(pointInRect(vehiclePoint, cornerRects["bottomright"])){
            return true
        }

        // if we are inside the center inset rectangle, and not under any corner elements
        return false
    }

    function updateMapToVehiclePosition() {
        if (animateLat.running || animateLong.running) {
            return
        }
        // We let FlightMap handle first vehicle position
        if (!_keepMapCenteredOnVehicle && firstVehiclePositionReceived && _activeVehicleCoordinate.isValid && !_disableVehicleTracking) {
            if (_keepVehicleCentered) {
                _root.center = _activeVehicleCoordinate
            } else {                
                // if (firstVehiclePositionReceived && recenterNeeded()) {
                // Move the map such that the vehicle is centered within the inset area
                //     var vehiclePoint = _root.fromCoordinate(_activeVehicleCoordinate, false /* clipToViewport */)
                //     var centerInsetRect = _insetCenterRect()
                //     var centerInsetPoint = Qt.point(centerInsetRect.x + centerInsetRect.width / 2, centerInsetRect.y + centerInsetRect.height / 2)
                //     var centerOffset = Qt.point((_root.width / 2) - centerInsetPoint.x, (_root.height / 2) - centerInsetPoint.y)
                //     var vehicleOffsetPoint = Qt.point(vehiclePoint.x + centerOffset.x, vehiclePoint.y + centerOffset.y)
                //     var vehicleOffsetCoord = _root.toCoordinate(vehicleOffsetPoint, false /* clipToViewport */)
                //     animatedMapRecenter(_root.center, vehicleOffsetCoord)
                // }
            }
        }
    }

    on_ActiveVehicleCoordinateChanged: {
        if (_keepMapCenteredOnVehicle && _activeVehicleCoordinate.isValid && !_disableVehicleTracking) {
            _root.center = _activeVehicleCoordinate
        }
    }

    Timer {
        id:         panRecenterTimer
        interval:   10000
        running:    false
        onTriggered: {
            _disableVehicleTracking = false
            updateMapToVehiclePosition()
        }
    }

    Timer {
        interval:       500
        running:        true
        repeat:         true
        onTriggered:    updateMapToVehiclePosition()
    }

    QGCMapPalette { id: mapPal; lightColors: isSatelliteMap }

    Connections {
        target:                 _missionController
        ignoreUnknownSignals:   true
        function onNewItemsFromVehicle() {
            var visualItems = _missionController.visualItems
            if (visualItems && visualItems.count !== 1) {
                mapFitFunctions.fitMapViewportToMissionItems()
                firstVehiclePositionReceived = true
            }
        }
    }

    MapFitFunctions {
        id:                         mapFitFunctions // The name for this id cannot be changed without breaking references outside of this code. Beware!
        map:                        _root
        usePlannedHomePosition:     false
        planMasterController:       _planMasterController
    }

    ObstacleDistanceOverlayMap {
        id: obstacleDistance
        showText: !pipMode
    }

    // Add trajectory lines to the map
    MapPolyline {
        id:         trajectoryPolyline
        line.width: 3
        line.color: "red"
        z:          QGroundControl.zOrderTrajectoryLines
        // During GoTo the dedicated overlay below is used, so the pre-GoTo
        // armed-flight history does not look like part of this command.
        visible:    !pipMode && !_root.gotoProgressActive

        Connections {
            target:                 QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                trajectoryPolyline.path = _activeVehicle ? _activeVehicle.trajectoryPoints.list() : []
            }
        }

        Connections {
            target:                 _activeVehicle ? _activeVehicle.trajectoryPoints : null
            onPointAdded:           trajectoryPolyline.addCoordinate(coordinate)
            onUpdateLastPoint:      trajectoryPolyline.replaceCoordinate(trajectoryPolyline.pathLength() - 1, coordinate)
            onPointsCleared:        trajectoryPolyline.path = []
        }
    }

    // Reuse Vehicle.trajectoryPoints: its sampler already removes redundant
    // telemetry points, so this GoTo-only track remains light on the map.
    Connections {
        target: _activeVehicle ? _activeVehicle.trajectoryPoints : null
        function onPointAdded(coordinate) {
            _root._appendGoToTrackPoint(coordinate)
        }
        function onUpdateLastPoint(coordinate) {
            _root._updateGoToTrackPoint(coordinate)
        }
    }

    // Add the vehicles to the map
    MapItemView { 
        model: QGroundControl.multiVehicleManager.vehicles
        z: QGroundControl.zOrderVehicles
        delegate: VehicleMapItem {
            vehicle:        object
            coordinate:     object.coordinate
            map:            _root
            size:           pipMode ? ScreenTools.defaultFontPixelHeight : ScreenTools.defaultFontPixelHeight * 3
            z:              QGroundControl.zOrderVehicles
            showLinkLostState:  true
            showLastKnownLabel: !pipMode
        }
    }
    // Add distance sensor view
    MapItemView{
        model: QGroundControl.multiVehicleManager.vehicles
        delegate: ProximityRadarMapView {
            vehicle:        object
            coordinate:     object.coordinate
            map:            _root
            z:              QGroundControl.zOrderVehicles
        }
    }
    // Add ADSB vehicles to the map
    MapItemView {
        model: QGroundControl.adsbVehicleManager.adsbVehicles
        delegate: VehicleMapItem {
            coordinate:     object.coordinate
            altitude:       object.altitude
            callsign:       object.callsign
            heading:        object.heading
            alert:          object.alert
            map:            _root
            size:           pipMode ? ScreenTools.defaultFontPixelHeight : ScreenTools.defaultFontPixelHeight * 2.5
            z:              QGroundControl.zOrderVehicles
        }
    }

    // Add the items associated with each vehicles flight plan to the map
    Repeater {
        model: QGroundControl.multiVehicleManager.vehicles

        PlanMapItems {
            map:                    _root
            largeMapView:           !pipMode
            planMasterController:   masterController
            vehicle:                _vehicle

            property var _vehicle: object

            PlanMasterController {
                id: masterController
                Component.onCompleted: startStaticActiveVehicle(object)
            }
        }
    }

    MapItemView {
        model: pipMode ? undefined : _missionController.directionArrows

        delegate: MapLineArrow {
            fromCoord:      object ? object.coordinate1 : undefined
            toCoord:        object ? object.coordinate2 : undefined
            arrowPosition:  2
            z:              QGroundControl.zOrderWaypointLines
        }
    }

    // Allow custom builds to add map items
    CustomMapItems {
        map:            _root
        largeMapView:   !pipMode
    }

    GeoFenceMapVisuals {
        map:                    _root
        myGeoFenceController:   _geoFenceController
        interactive:            false
        planView:               false
        show3DView:             globals.geoFenceShow3D
        breachStyle:            globals.geoFenceBreachStyle
        fenceOpacity:           globals.geoFenceFenceOpacity
        boundaryColor:          globals.geoFenceBoundaryColor
        fillTopFace:            globals.geoFenceFillTopFace
        fillSideFaces:          globals.geoFenceFillSideFaces
        showMinMaxAltitude:     globals.geoFenceShowMinMaxAltitude
        hideOccludedEdges:      globals.geoFenceHideOccludedEdges
        showOccludedEdgesDashed: globals.geoFenceShowOccludedEdgesDashed
        circleSegments:         globals.geoFenceCircleSegments
        extrudeScale:           globals.geoFenceExtrudeScale
        minExtrudeScale:        globals.geoFenceMinExtrudeScale
        maxExtrudeScale:        globals.geoFenceMaxExtrudeScale
        showOperationalLayer:   globals.geoFenceShowOperational
        showBufferLayer:        globals.geoFenceShowBuffer
        showContingencyLayer:   globals.geoFenceShowContingency
        homePosition:           _activeVehicle && _activeVehicle.homePosition.isValid ? _activeVehicle.homePosition :  QtPositioning.coordinate()
    }

    GeoCageMapVisuals {
        map:                    _root
        myGeoCageController:    _geoCageController
        interactive:            false
        visible:                globals.geoFenceShowContingency
        useFenceGeometry:       true
        homePosition:           _activeVehicle && _activeVehicle.homePosition.isValid ? _activeVehicle.homePosition :  QtPositioning.coordinate()
    }

    // Rally points on map
    MapItemView {
        model: _rallyPointController.points

        delegate: MapQuickItem {
            id:             itemIndicator
            anchorPoint.x:  sourceItem.anchorPointX
            anchorPoint.y:  sourceItem.anchorPointY
            coordinate:     object.coordinate
            z:              QGroundControl.zOrderMapItems

            sourceItem: MissionItemIndexLabel {
                id:         itemIndexLabel
                label:      qsTr("R", "rally point map item label")
            }
        }
    }

    // Camera trigger points
    MapItemView {
        model: _activeVehicle ? _activeVehicle.cameraTriggerPoints : 0

        delegate: CameraTriggerIndicator {
            coordinate:     object.coordinate
            z:              QGroundControl.zOrderTopMost
        }
    }

    // YS-08 ⑨ LiDAR recorded track: one red line per Start / Stop segment (LiDARTrackRecorder)
    MapItemView {
        model: mainWindow.lidarTrack ? mainWindow.lidarTrack.segments : []
        delegate: MapPolyline {
            visible:    !pipMode
            z:          QGroundControl.zOrderTrajectoryLines
            line.width: 5
            line.color: "red"
            path:       modelData
        }
    }

    MapPolyline {
        id:         lidarLiveTrack
        visible:    !pipMode && !!mainWindow.lidarTrack && mainWindow.lidarTrack.running
        z:          QGroundControl.zOrderTrajectoryLines
        line.width: 5
        line.color: "red"
        Component.onCompleted: path = mainWindow.lidarTrack ? mainWindow.lidarTrack.currentSegment : []

        Connections {
            target:             mainWindow.lidarTrack
            onSegmentStarted:   lidarLiveTrack.path = []
            onPointAdded:       lidarLiveTrack.addCoordinate(coordinate)
        }
    }

    // Actual track travelled after the GoTo was confirmed.
    MapPolyline {
        visible: _root.gotoProgressActive && _root.gotoFlownTrack.length > 1 && !_root.gotoCoordinatesWindowOpen
        z: QGroundControl.zOrderTrajectoryLines
        line.width: 3
        line.color: "#e64b4b"
        path: visible ? _root.gotoFlownTrack : []
    }

    // Route to the current target while a new one is being chosen: faded.
    MapItemView {
        model: _root.gotoCurrentDashCount
        delegate: MapPolyline {
            visible: _root.gotoRetargeting
            z: QGroundControl.zOrderTrajectoryLines
            opacity: 0.4
            line.width: 2
            line.color: "white"
            path: _root.gotoCurrentDashPath(index)
        }
    }

    // QtLocation 5.15 MapPolyline has no dash-style property. Draw short
    // alternating segments to produce a portable dashed remaining route.
    MapItemView {
        model: _root.gotoRemainingDashCount
        delegate: MapPolyline {
            visible: _root.gotoRemainingRouteVisible
            z: QGroundControl.zOrderTrajectoryLines
            // A new target chosen during a GoTo stands out from the faded current route.
            line.width: _root.gotoRetargeting ? 3 : 2
            // Red only for a blocked target being chosen, not for a running GoTo
            // whose banner is a link-loss notice.
            line.color: (_root.gotoBlockActive || _root.gotoDraftDragBlocked) && _root.gotoSelectionEnabled ? "#e64b4b" : "white"
            path: _root.gotoRemainingDashPath(index)
        }
    }

    // G-07: draw the supplied arrival indicator in screen pixels relative to
    // VehicleMapItem's icon size, so it remains visible at every map zoom.
    // The actual arrival threshold stays in meters.
    MapQuickItem {
        id: gotoArrivalCircle
        visible: _root.gotoArrivalCircleVisible
        coordinate: _root.gotoProgressCoordinate
        z: QGroundControl.zOrderMapItems - 1
        anchorPoint.x: sourceItem.width / 2
        anchorPoint.y: sourceItem.height / 2

        sourceItem: Image {
            // VehicleMapItem uses three default-font heights. Make the ring
            // visibly surround that icon while retaining the same UI scale.
            width: ScreenTools.defaultFontPixelHeight * 5
            height: width
            source: "qrc:/custom/img/arrived_circle.png"
            sourceSize.width: width
            fillMode: Image.PreserveAspectFit
            mipmap: true
        }
    }

    MapQuickItem {
        id: gotoDraftDistanceLabel
        visible: _root.gotoRemainingRouteVisible && isFinite(_root.gotoRemainingRouteDistance)
        z: QGroundControl.zOrderMapItems + 1
        coordinate: visible ? _activeVehicleCoordinate.atDistanceAndAzimuth(
                                _root.gotoRemainingRouteDistance / 2,
                                _activeVehicleCoordinate.azimuthTo(_root.gotoRemainingRouteTarget)) : QtPositioning.coordinate()
        anchorPoint.x: sourceItem.width / 2
        anchorPoint.y: sourceItem.height / 2
        sourceItem: Rectangle {
            width: distanceLabel.implicitWidth + ScreenTools.defaultFontPixelWidth
            height: distanceLabel.implicitHeight + ScreenTools.defaultFontPixelHeight / 3
            color: QGroundControl.globalPalette.windowShadeDark
            radius: ScreenTools.defaultFontPixelWidth / 3
            QGCLabel {
                id: distanceLabel
                anchors.centerIn: parent
                text: _root.gotoRemainingRouteDistanceText()
                color: QGroundControl.globalPalette.primaryButtonText
                font.bold: true
                font.pointSize: ScreenTools.smallFontPointSize
            }
        }
    }

    MapQuickItem {
        id: gotoDraftMarker
        coordinate: _root.gotoDraftCoordinate
        visible: _root.gotoSelectionEnabled && (_root.gotoBlockActive || !_root.gotoCoordinatesEntry) && _root.gotoDraftCoordinate.isValid
        z: QGroundControl.zOrderMapItems
        anchorPoint.x: sourceItem.anchorPointX
        anchorPoint.y: sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            checked: true
            index: -1
            label: _root.gotoBlockActive || _root.gotoDraftDragBlocked ? qsTr("Blocked") :
                   _root.gotoRetargeting ? qsTr("New target") : qsTr("Go here", "Go to location waypoint")
        }
    }

    MissionItemIndicatorDrag {
        mapControl: _root
        itemIndicator: gotoDraftMarker
        itemCoordinate: _root.gotoDraftCoordinate
        visible: gotoDraftMarker.visible
        onItemCoordinateChanged: {
            if (itemCoordinate.isValid) {
                _root.setGotoDraftCoordinate(itemCoordinate, false, true)
            }
        }
        onDragStop: {
            if (_root.gotoConfirmationPending && itemCoordinate.isValid) {
                // Dropped during the slide confirmation: same as a tap there.
                _root.moveGotoConfirmationTarget(itemCoordinate)
            } else if (_root.gotoBlockActive && !_root.gotoCoordinatesEntry && itemCoordinate.isValid) {
                _root.beginGotoLocationConfirmation(itemCoordinate)
            }
            itemCoordinate = Qt.binding(function() { return _root.gotoDraftCoordinate })
        }
    }

    // GoTo Location visuals
    MapQuickItem {
        id:             gotoLocationItem
        // Set by show()/hide(); hidden as well while the Go to coordinates window is open.
        property bool shown: false
        visible:        shown && !_root.gotoCoordinatesWindowOpen
        // Faded while a new target is being chosen.
        opacity:        _root.gotoRetargeting ? 0.5 : 1.0
        z:              QGroundControl.zOrderMapItems
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      _root.gotoRetargeting ? qsTr("Current target") :
                        gotoLocationItem.arrived ? qsTr("Arrived") : qsTr("Go here", "Go to location waypoint")
        }

        property bool arrived: false
        Connections {
            target: QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                if (!activeVehicle) {
                    gotoLocationItem.shown = false
                }
            }
        }

        function show(coord) {
            gotoLocationItem.coordinate = coord
            gotoLocationItem.arrived = false
            gotoLocationItem.shown = true
        }

        function setArrived() {
            gotoLocationItem.arrived = true
        }

        function hide() {
            gotoLocationItem.shown = false
        }

        function actionConfirmed() {
            // Keep the target visible until GoTo is explicitly replaced or terminated.
        }

        function actionCancelled() {
            hide()
        }
    }

    // Orbit editing visuals
    QGCMapCircleVisuals {
        id:             orbitMapCircle
        mapControl:     parent
        mapCircle:      _mapCircle
        visible:        false

        property alias center:              _mapCircle.center
        property alias clockwiseRotation:   _mapCircle.clockwiseRotation
        readonly property real defaultRadius: 30

        Connections {
            target: QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                if (!activeVehicle) {
                    orbitMapCircle.visible = false
                }
            }
        }

        function show(coord) {
            _mapCircle.radius.rawValue = defaultRadius
            orbitMapCircle.center = coord
            orbitMapCircle.visible = true
        }

        function hide() {
            orbitMapCircle.visible = false
        }

        function actionConfirmed() {
            // Live orbit status is handled by telemetry so we hide here and telemetry will show again.
            hide()
        }

        function actionCancelled() {
            hide()
        }

        function radius() {
            return _mapCircle.radius.rawValue
        }

        Component.onCompleted: globals.guidedControllerFlyView.orbitMapCircle = orbitMapCircle

        QGCMapCircle {
            id:                 _mapCircle
            interactive:        true
            radius.rawValue:    30
            showRotation:       true
            clockwiseRotation:  true
        }
    }

    // ROI Location visuals
    MapQuickItem {
        id:             roiLocationItem
        visible:        _activeVehicle && _activeVehicle.isROIEnabled
        z:              QGroundControl.zOrderMapItems
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY

        Connections {
            target: _activeVehicle
            onRoiCoordChanged: {
                roiLocationItem.show(centerCoord)
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                var roiEditMenu = popupMenuComponent.createObject(_root, { coord: roiLocationItem.coordinate, contentItemComponent: roiEditMenuComponent })
                var clickPoint = mapToItem(_root, mouse.x, mouse.y)
                roiEditMenu.setPosition(clickPoint.x, clickPoint.y)
                roiEditMenu.open()
            }
        }

        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("ROI here", "Make this a Region Of Interest")
        }

        //-- Visibilty controlled by actual state
        function show(coord) {
            roiLocationItem.coordinate = coord
        }
    }

    // Orbit telemetry visuals
    QGCMapCircleVisuals {
        id:             orbitTelemetryCircle
        mapControl:     parent
        mapCircle:      _activeVehicle ? _activeVehicle.orbitMapCircle : null
        visible:        _activeVehicle ? _activeVehicle.orbitActive : false
    }

    MapQuickItem {
        id:             orbitCenterIndicator
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        coordinate:     _activeVehicle ? _activeVehicle.orbitMapCircle.center : QtPositioning.coordinate()
        visible:        orbitTelemetryCircle.visible

        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("Orbit", "Orbit waypoint")
        }
    }

    // G-01 map-tap affordance. It remains visible only while the map menu is
    // open, so it cannot be mistaken for a confirmed GoTo target.
    MapQuickItem {
        id:             mapTapCrosshair
        coordinate:     _root.mapTapCoordinate
        visible:        _root.mapTapMenuVisible && _root.gotoAvailable && coordinate.isValid
        z:              QGroundControl.zOrderMapItems + 2
        anchorPoint.x:  sourceItem.width / 2
        anchorPoint.y:  sourceItem.height / 2

        sourceItem: Item {
            width:  ScreenTools.defaultFontPixelWidth * 9
            height: width

            Image {
                anchors.fill: parent
                source: "qrc:/custom/img/cross1.png"
                sourceSize.width: width
                fillMode: Image.PreserveAspectFit
                mipmap: true
            }

            Image {
                // Preserve the supplied 47:72 size ratio and centre it on
                // cross1 to create the hollow crosshair centre.
                anchors.centerIn: parent
                width: parent.width * 47 / 72
                height: width
                source: "qrc:/custom/img/cross2.png"
                sourceSize.width: width
                fillMode: Image.PreserveAspectFit
                mipmap: true
            }
        }
    }

    Item {
        id: mapTapArea
        anchors.fill: parent

        // Bug #44894: this was a MouseArea over the whole map. A MouseArea takes the
        // first finger away from the map (synthesized mouse grab), so after a tap with
        // two fingers the map gestures kept a finger as pressed: later one-finger drags
        // did not pan and opened the map tap menu instead, until another two-finger
        // gesture. TapHandler only watches the touch (passive grab), so the map gets
        // every touch point. A tap with more than one finger is not a map tap either:
        // it is ignored, so no modal menu opens while a finger is still down.
        property bool multiTouchSeen: false

        function updateMultiTouch() {
            if (mapTapPoint1.active && mapTapPoint2.active) {
                multiTouchSeen = true
            }
        }

        // Sibling PointHandlers track different touch points (passive).
        PointHandler {
            id:                 mapTapPoint1
            acceptedDevices:    PointerDevice.TouchScreen
            onActiveChanged:    mapTapArea.updateMultiTouch()
        }
        PointHandler {
            id:                 mapTapPoint2
            acceptedDevices:    PointerDevice.TouchScreen
            onActiveChanged:    mapTapArea.updateMultiTouch()
        }

        TapHandler {
            // The MouseArea clicked however long the press was: keep that.
            longPressThreshold: 3600
            onPressedChanged: {
                if (pressed) {
                    mapTapArea.multiTouchSeen = mapTapPoint1.active && mapTapPoint2.active
                }
            }
            onTapped: {
                if (mapTapArea.multiTouchSeen) {
                    mapTapArea.multiTouchSeen = false
                    return
                }
                // A handler still sees a press that an item above the map (a button,
                // a map marker) has taken. That is not a map tap: the old MouseArea
                // never got it. Only the map itself (pan gestures) may hold the press.
                var grabber = eventPoint.exclusiveGrabber
                if (grabber && grabber !== _root) {
                    return
                }
                mapTapArea.mapTapped(eventPoint.position.x, eventPoint.position.y)
            }
        }

        function mapTapped(tapX, tapY) {
            if (_root.gotoSelectionEnabled) {
                var targetCoordinate = _root.toCoordinate(Qt.point(tapX, tapY), false)
                if (_root.gotoConfirmationPending) {
                    // GT-04: during the slide confirmation a tap always moves the target;
                    // a blocked position is shown as blocked.
                    _root.moveGotoConfirmationTarget(targetCoordinate)
                } else if (_root.gotoBlockActive && !_root.gotoCoordinatesEntry) {
                    _root.beginGotoLocationConfirmation(targetCoordinate)
                } else {
                    _root.setGotoDraftCoordinate(targetCoordinate, false)
                }
                return
            }
            // G-03: with the link lost in flight the GoTo menu items are hidden, so
            // a map tap would show nothing about GoTo. Say why instead. Repeated taps
            // record it in Vehicle Messages only once (same reason).
            if (_activeVehicle && _activeVehicle.vehicleLinkManager.communicationLost && _activeVehicle.flying) {
                _root.showGotoRejectionBlocks([ _root.gotoBlock("link", qsTr("The drone is not connected.")) ])
                return
            }
            if (!globals.guidedControllerFlyView.guidedUIVisible &&
                (globals.guidedControllerFlyView.showGotoLocation || globals.guidedControllerFlyView.showOrbit || globals.guidedControllerFlyView.showROI || globals.guidedControllerFlyView.showSetHome || globals.guidedControllerFlyView.showSetEstimatorOrigin)) {
                orbitMapCircle.hide()
                var clickCoord = _root.toCoordinate(Qt.point(tapX, tapY), false /* clipToViewPort */)
                _root.mapTapCoordinate = clickCoord
                var mapClickMenu = mapTapPopupComponent.createObject(_root, { coord: clickCoord, contentItemComponent: mapClickMenuComponent })
                mapClickMenu.setPosition(tapX, tapY)
                mapClickMenu.open()
            }
        }
    }
    
    Component {
        id: popupMenuComponent

        Popup {
            id: mapClickMenu
            modal: true

            property var coord
            property var contentItemComponent

            function setPosition(mouseX, mouseY) {
                var newX = mouseX
                var newY = mouseY

                if (newX + mapClickMenu.width > _root.width) {
                    newX = _root.width - mapClickMenu.width
                }
                if (newY + mapClickMenu.height > _root.height) {
                    newY = _root.height - mapClickMenu.height
                }

                x = newX
                y = newY
            }

            background: Rectangle {
                radius: ScreenTools.defaultFontPixelHeight * 0.5
                color: qgcPal.window
                border.color: qgcPal.text
            }

            contentItem: Loader {
                sourceComponent: contentItemComponent

                property var mapClickCoord: mapClickMenu.coord
                property var popup:         mapClickMenu
            }
        }
    }

    // G-01 owns its presentation behaviour. Keeping it separate prevents
    // map-tap visuals and positioning from affecting ROI edit popups.
    Component {
        id: mapTapPopupComponent

        Popup {
            id: mapTapMenu
            modal: true
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

            property var coord
            property var contentItemComponent

            onOpened: _root.mapTapMenuVisible = true
            onClosed: {
                _root.mapTapMenuVisible = false
                _root.mapTapCoordinate = QtPositioning.coordinate()
            }

            Overlay.modal: Rectangle {
                color: "#80000000"
            }

            function setPosition(mouseX, mouseY) {
                var crosshairHalf = ScreenTools.defaultFontPixelWidth * 4.5
                var newX = mouseX + crosshairHalf
                var newY = mouseY - crosshairHalf / 2

                if (newX + mapTapMenu.width > _root.width) {
                    newX = mouseX - crosshairHalf - mapTapMenu.width
                }

                x = Math.max(0, Math.min(newX, _root.width - mapTapMenu.width))
                y = Math.max(0, Math.min(newY, _root.height - mapTapMenu.height))
            }

            background: Rectangle {
                radius: ScreenTools.defaultFontPixelWidth / 2
                color: qgcPal.window
                border.color: qgcPal.text
                border.width: 1
            }

            contentItem: Loader {
                sourceComponent: contentItemComponent

                property var mapClickCoord: mapTapMenu.coord
                property var popup:         mapTapMenu
            }
        }
    }

    Component {
        id: mapClickMenuComponent

        ColumnLayout {
            id: mainLayout
            width: ScreenTools.defaultFontPixelWidth * 24
            spacing: ScreenTools.defaultFontPixelWidth / 2

            Rectangle {
                Layout.fillWidth:   true
                Layout.preferredHeight: ScreenTools.implicitComboBoxHeight
                visible:            _root.gotoAvailable
                color:              gotoLocationTapArea.pressed ? qgcPal.buttonHighlight : qgcPal.primaryButton
                QGCLabel {
                    anchors.centerIn: parent
                    text: qsTr("Go to location")
                    color: qgcPal.primaryButtonText
                }
                MouseArea {
                    id: gotoLocationTapArea
                    anchors.fill: parent
                    onClicked: {
                        popup.close()
                        _root.beginGotoLocationConfirmation(mapClickCoord)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: ScreenTools.implicitComboBoxHeight
                visible: _root.gotoAvailable
                color: coordinatesTapArea.pressed ? qgcPal.windowShadeDark : qgcPal.button
                QGCLabel {
                    anchors.centerIn: parent
                    text: qsTr("Go to coordinates…")
                    color: qgcPal.buttonText
                }
                MouseArea {
                    id: coordinatesTapArea
                    anchors.fill: parent
                    onClicked: {
                        popup.close()
                        _root.beginGotoSelection(mapClickCoord)
                    }
                }
            }

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Orbit at location")
                visible:            globals.guidedControllerFlyView.showOrbit
                onClicked: {
                    if (popup.opened) {
                        popup.close()
                    }
                    orbitMapCircle.show(mapClickCoord)
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionOrbit, mapClickCoord, orbitMapCircle)
                }
            }

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("ROI at location")
                visible:            globals.guidedControllerFlyView.showROI
                onClicked: {
                    if (popup.opened) {
                        popup.close()
                    }
                    globals.guidedControllerFlyView.executeAction(globals.guidedControllerFlyView.actionROI, mapClickCoord, 0, false)
                }
            }

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Set home here")
                visible:            globals.guidedControllerFlyView.showSetHome
                onClicked: {
                    if (popup.opened) {
                        popup.close()
                    }
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionSetHome, mapClickCoord)
                }
            }
        }
    }

    Component {
        id: roiEditPositionDialogComponent

        EditPositionDialog {
            title:                  qsTr("Edit ROI Position")
            coordinate:             roiLocationItem.coordinate
            onCoordinateChanged: {
                roiLocationItem.coordinate = coordinate
                _activeVehicle.guidedModeROI(coordinate)
            }
        }
    }

    Component {
        id: roiEditMenuComponent

        ColumnLayout {
            id: mainLayout
            spacing: ScreenTools.defaultFontPixelWidth / 2

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Cancel ROI")
                onClicked: {
                    _activeVehicle.stopGuidedModeROI()
                    popup.close()
                }
            }

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Edit Position")
                onClicked: {         
                    roiEditPositionDialogComponent.createObject(mainWindow, { showSetPositionFromVehicle: false }).open()
                    popup.close()
                }
            }
        }
    }

    MapScale {
        id:                 mapScale
        anchors.margins:    _toolsMargin
        anchors.left:       parent.left
        anchors.top:        parent.top
        mapControl:         _root
        buttonsOnLeft:      true
        visible:            !ScreenTools.isTinyScreen && QGroundControl.corePlugin.options.flyView.showMapScale && mapControl.pipState.state === mapControl.pipState.windowState

        property real centerInset: visible ? parent.height - y : 0
    }

}

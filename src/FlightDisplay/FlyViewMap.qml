/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                      2.11
import QtQuick.Controls             2.4
import QtLocation                   5.3
import QtPositioning                5.3
import QtQuick.Dialogs              1.2
import QtQuick.Layouts              1.11

import QGroundControl               1.0
import QGroundControl.Controllers   1.0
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
    property bool   gotoCoordinatesEntryBeforeConfirmation: false
    property bool   mapTapMenuVisible:          false
    property var    mapTapCoordinate:           QtPositioning.coordinate()
    property bool   gotoProgressActive:         false
    property string gotoRejectionMessage:       ""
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
    // This is currently the GCS arrival threshold. Keep the map visual and
    // progress check tied to one value until firmware-specific criteria land.
    readonly property real gotoArrivalRadiusMeters: 2
    property bool   gotoProgressPaused:         false
    property string gotoProgressTermination:    ""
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
    readonly property real gotoDraftDistance:   gotoSelectionEnabled && gotoDraftCoordinate.isValid && _activeVehicleCoordinate.isValid ?
                                                _activeVehicleCoordinate.distanceTo(gotoDraftCoordinate) : NaN
    readonly property var gotoRemainingRouteTarget: gotoSelectionEnabled ? gotoDraftCoordinate : gotoProgressCoordinate
    readonly property bool gotoRemainingRouteVisible: _activeVehicleCoordinate.isValid && gotoRemainingRouteTarget.isValid &&
                                                      ((gotoSelectionEnabled && !gotoCoordinatesEntry) ||
                                                       (gotoProgressActive && !gotoArrivalConfirmed))
    readonly property real gotoRemainingRouteDistance: gotoRemainingRouteVisible ?
                                                        _activeVehicleCoordinate.distanceTo(gotoRemainingRouteTarget) : NaN
    readonly property int gotoRemainingDashCount: isFinite(gotoRemainingRouteDistance) && gotoRemainingRouteDistance > 0 ?
                                                Math.min(48, Math.max(1, Math.ceil(gotoRemainingRouteDistance / 35))) : 0
    readonly property bool gotoArrivalCircleVisible: gotoProgressActive && gotoArrivalConfirmed &&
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

    function gotoConfirmationSummary(distanceMeters) {
        if (!isFinite(distanceMeters)) {
            return qsTr("Go to location: -- · ETA --")
        }

        var units = QGroundControl.unitsConversion
        var planningSpeed = Number(QGroundControl.settingsManager.appSettings.offlineEditingHoverSpeed.rawValue)
        var etaSeconds = planningSpeed > 0 ? distanceMeters / planningSpeed : NaN
        var roundedEtaSeconds = Math.round(etaSeconds)
        var eta = !isFinite(roundedEtaSeconds) ? "--" : Math.floor(roundedEtaSeconds / 60) + ":" +
                (roundedEtaSeconds % 60 < 10 ? "0" : "") + (roundedEtaSeconds % 60)
        var distanceText = Number(units.metersToAppSettingsHorizontalDistanceUnits(distanceMeters)).toFixed(0) +
                " " + units.appSettingsHorizontalDistanceUnitsString
        return qsTr("Go to location: %1 · ETA %2").arg(distanceText).arg(eta)
    }

    function gotoRemainingDashPath(index) {
        if (!gotoRemainingRouteVisible || gotoRemainingDashCount === 0) {
            return []
        }
        var segmentLength = gotoRemainingRouteDistance / gotoRemainingDashCount
        var startDistance = index * segmentLength
        var endDistance = Math.min(gotoRemainingRouteDistance, startDistance + segmentLength * 0.58)
        var bearing = _activeVehicleCoordinate.azimuthTo(gotoRemainingRouteTarget)
        return [
            _activeVehicleCoordinate.atDistanceAndAzimuth(startDistance, bearing),
            _activeVehicleCoordinate.atDistanceAndAzimuth(endDistance, bearing)
        ]
    }

    function _goToTrackCoordinate(coordinate) {
        return QtPositioning.coordinate(coordinate.latitude, coordinate.longitude, coordinate.altitude)
    }

    function _appendGoToTrackPoint(coordinate) {
        if (!gotoProgressActive || !coordinate || !coordinate.isValid) {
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
        if (!gotoProgressActive || !coordinate || !coordinate.isValid) {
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
        var homeAltitudeAMSL = Number(vehicle.altitudeAMSL.rawValue) - Number(vehicle.altitudeRelative.rawValue)
        var targetAMSL = altitudeMode === QGroundControl.AltitudeModeAbsolute ? targetAltitudeMeters : targetAltitudeMeters + homeAltitudeAMSL
        var flySettings = QGroundControl.settingsManager.flyViewSettings
        var minimumAltitudeMeters = Number(flySettings.guidedMinimumAltitude.rawValue) +
                (altitudeMode === QGroundControl.AltitudeModeAbsolute ? homeAltitudeAMSL : 0)
        var maximumAltitudeMeters = Number(flySettings.guidedMaximumAltitude.rawValue) +
                (altitudeMode === QGroundControl.AltitudeModeAbsolute ? homeAltitudeAMSL : 0)
        var distanceMeters = vehicle.coordinate.isValid ? vehicle.coordinate.distanceTo(coordinate) : NaN

        if (!isFinite(targetAltitudeMeters) || !isFinite(homeAltitudeAMSL) || !isFinite(targetAMSL)) {
            showGotoRejection(qsTr("Current altitude is unavailable."))
            return
        }
        if (!isFinite(distanceMeters)) {
            showGotoRejection(qsTr("Current position is unavailable."))
            return
        }
        if (targetAltitudeMeters < minimumAltitudeMeters || targetAltitudeMeters > maximumAltitudeMeters) {
            showGotoRejection(qsTr("Altitude is out of range."))
            return
        }
        if (distanceMeters > Number(flySettings.maxGoToLocationDistance.rawValue)) {
            showGotoRejection(qsTr("Max travel distance exceeded."))
            return
        }

        var geoFenceController = planMasterController ? planMasterController.geoFenceController : null
        if (geoFenceController && geoFenceController.fenceLoaded) {
            var geoFenceReason = geoFenceController.goToTargetBlockReason(coordinate)
            if (geoFenceReason.length) {
                showGotoRejection(geoFenceReason)
                return
            }
        }

        gotoSelectionEnabled = true
        gotoTargetEditorVisible = false
        gotoEditorHiddenForConfirmation = false
        gotoDirectConfirmationRequested = true
        gotoCoordinatesEntry = false
        gotoCoordinatesEntryBeforeConfirmation = false
        setGotoDraftCoordinate(coordinate, false)

        var units = QGroundControl.unitsConversion
        globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionGoto, {
            coordinate: QtPositioning.coordinate(coordinate.latitude, coordinate.longitude, targetAMSL),
            vehicle: vehicle,
            map: _root,
            altitudeMode: altitudeMode,
            altitudeText: Number(units.metersToAppSettingsVerticalDistanceUnits(targetAltitudeMeters)).toFixed(1) + " " +
                          units.appSettingsVerticalDistanceUnitsString,
            targetAltitudeMeters: targetAltitudeMeters,
            minimumTargetAltitudeMeters: minimumAltitudeMeters,
            maximumTargetAltitudeMeters: maximumAltitudeMeters,
            homeAltitudeAMSL: homeAltitudeAMSL,
            gotoSummary: gotoConfirmationSummary(distanceMeters)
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
        gotoCoordinatesEntryBeforeConfirmation = false
        setGotoDraftCoordinate(coordinate, false)
    }

    function showGotoRejection(message) {
        gotoRejectionMessage = message
        gotoRejectionTimer.restart()
    }

    Timer {
        id: gotoRejectionTimer
        interval: 5000
        repeat: false
        onTriggered: _root.gotoRejectionMessage = ""
    }

    onGotoAvailableChanged: {
        if (!gotoAvailable) {
            cancelGotoSelection()
            // A lost data link disables GoTo input, but the in-progress panel must
            // retain its target and last known values until telemetry returns.
            if (!(_activeVehicle && _activeVehicle.vehicleLinkManager.communicationLost)) {
                clearGotoProgress()
            }
        }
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
        actionData.gotoSummary = gotoConfirmationSummary(distanceMeters)
        // GuidedActionConfirm stores its display text separately from actionData.
        dialog.message = actionData.gotoSummary
    }

    function gotoConfirmationTargetBlockReason(coordinate) {
        if (!_activeVehicle || !_activeVehicle.coordinate.isValid) {
            return qsTr("Current position is unavailable.")
        }

        var distanceMeters = _activeVehicle.coordinate.distanceTo(coordinate)
        if (!isFinite(distanceMeters)) {
            return qsTr("Current position is unavailable.")
        }
        if (distanceMeters > Number(QGroundControl.settingsManager.flyViewSettings.maxGoToLocationDistance.rawValue)) {
            return qsTr("Max travel distance exceeded.")
        }

        var geoFenceController = planMasterController ? planMasterController.geoFenceController : null
        if (geoFenceController && geoFenceController.fenceLoaded) {
            return geoFenceController.goToTargetBlockReason(coordinate)
        }
        return ""
    }

    function setGotoDraftCoordinate(coordinate, panToTarget, updatePendingConfirmation) {
        if (!gotoAvailable || !gotoSelectionEnabled || (gotoConfirmationPending && !updatePendingConfirmation) || !coordinate.isValid) {
            return
        }
        if (gotoConfirmationPending) {
            var blockReason = gotoConfirmationTargetBlockReason(coordinate)
            if (blockReason.length) {
                showGotoRejection(blockReason)
                return
            }
        }
        if (!gotoDraftCoordinate.isValid || gotoDraftCoordinate.latitude !== coordinate.latitude || gotoDraftCoordinate.longitude !== coordinate.longitude) {
            gotoDraftCoordinate = QtPositioning.coordinate(coordinate.latitude, coordinate.longitude)
            if (gotoConfirmationPending) {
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
        gotoCoordinatesEntryBeforeConfirmation = false
        gotoDraftCoordinate = QtPositioning.coordinate()
    }

    function hideGotoTargetEditorForConfirmation() {
        if (gotoSelectionEnabled) {
            gotoTargetEditorVisible = false
            gotoEditorHiddenForConfirmation = true
            gotoCoordinatesEntryBeforeConfirmation = gotoCoordinatesEntry
            // The coordinate form is no longer modal once the operator has
            // chosen Go; show the normal target/route confirmation preview.
            gotoCoordinatesEntry = false
        }
    }

    onGotoConfirmationPendingChanged: {
        if (!gotoConfirmationPending && gotoDirectConfirmationRequested && gotoSelectionEnabled) {
            cancelGotoSelection()
            return
        }
        // Re-open the editor after cancelling the slide confirmation. A confirmed
        // action clears the draft in completeGotoSelection instead.
        if (!gotoConfirmationPending && gotoEditorHiddenForConfirmation && gotoSelectionEnabled) {
            gotoTargetEditorVisible = true
            gotoEditorHiddenForConfirmation = false
            gotoCoordinatesEntry = gotoCoordinatesEntryBeforeConfirmation
        }
    }

    function clearGotoProgress() {
        gotoLocationItem.hide()
        gotoProgressActive = false
        gotoProgressPaused = false
        gotoProgressCoordinate = QtPositioning.coordinate()
        gotoProgressStartCoordinate = QtPositioning.coordinate()
        gotoFlownTrack = []
        gotoArrivalConfirmed = false
        gotoProgressTermination = ""
        gotoTerminationTimer.stop()
        if (globals.guidedControllerFlyView) {
            globals.guidedControllerFlyView.clearGotoProgressMap(_root)
        }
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
        }
    }

    function confirmGotoArrival() {
        if (!gotoProgressActive || gotoArrivalConfirmed) {
            return
        }
        gotoArrivalConfirmed = true
        gotoLocationItem.setArrived()
        QGroundControl.speak(qsTr("GoTo arrived at target, hovering"))
    }

    function completeGotoSelection(coordinate, altitudeMode) {
        gotoLocationItem.show(coordinate)
        gotoProgressStartCoordinate = _activeVehicle && _activeVehicle.coordinate.isValid ?
                    QtPositioning.coordinate(_activeVehicle.coordinate.latitude, _activeVehicle.coordinate.longitude) :
                    QtPositioning.coordinate()
        gotoFlownTrack = gotoProgressStartCoordinate.isValid ? [gotoProgressStartCoordinate] : []
        gotoProgressCoordinate = coordinate
        gotoProgressAltitudeMode = altitudeMode
        gotoArrivalConfirmed = false
        gotoProgressPaused = false
        gotoProgressTermination = ""
        gotoProgressActive = true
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

    onGotoTerminationModeConfirmedChanged: {
        if (gotoTerminationModeConfirmed) {
            gotoTerminationTimer.restart()
        }
    }

    Timer {
        id: gotoTerminationTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (gotoTerminationModeConfirmed) {
                gotoLocationItem.hide()
                clearGotoProgress()
            }
        }
    }

    Connections {
        target: _activeVehicle
        function onFlightModeChanged() {
            if (!gotoProgressActive || gotoProgressTermination.length || !_activeVehicle) {
                return
            }
            if (_activeVehicle.flightMode === _activeVehicle.rtlFlightMode ||
                    _activeVehicle.flightMode === _activeVehicle.smartRTLFlightMode) {
                beginGotoTermination("rtl")
            } else if (_activeVehicle.flightMode === _activeVehicle.landFlightMode) {
                beginGotoTermination("land")
            } else if (_activeVehicle.flightMode === _activeVehicle.takeControlFlightMode) {
                beginGotoTermination("takeControl")
            } else if (_activeVehicle.flightMode !== _activeVehicle.gotoFlightMode &&
                       _activeVehicle.flightMode !== _activeVehicle.pauseFlightMode) {
                // A mode selected outside the GoTo flow supersedes this target.
                clearGotoProgress()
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
        visible: _root.gotoProgressActive && _root.gotoFlownTrack.length > 1
        z: QGroundControl.zOrderTrajectoryLines
        line.width: 3
        line.color: "#e64b4b"
        path: visible ? _root.gotoFlownTrack : []
    }

    // QtLocation 5.15 MapPolyline has no dash-style property. Draw short
    // alternating segments to produce a portable dashed remaining route.
    MapItemView {
        model: _root.gotoRemainingDashCount
        delegate: MapPolyline {
            visible: _root.gotoRemainingRouteVisible
            z: QGroundControl.zOrderTrajectoryLines
            line.width: 2
            line.color: "white"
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
        visible: _root.gotoSelectionEnabled && !_root.gotoCoordinatesEntry && _root.gotoDraftCoordinate.isValid
        z: QGroundControl.zOrderMapItems
        anchorPoint.x: sourceItem.anchorPointX
        anchorPoint.y: sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            checked: true
            index: -1
            label: qsTr("Go here", "Go to location waypoint")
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
        onDragStop: itemCoordinate = Qt.binding(function() { return _root.gotoDraftCoordinate })
    }

    // GoTo Location visuals
    MapQuickItem {
        id:             gotoLocationItem
        visible:        false
        z:              QGroundControl.zOrderMapItems
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      gotoLocationItem.arrived ? qsTr("Arrived") : qsTr("Go here", "Go to location waypoint")
        }

        property bool arrived: false
        Connections {
            target: QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                if (!activeVehicle) {
                    gotoLocationItem.visible = false
                }
            }
        }

        function show(coord) {
            gotoLocationItem.coordinate = coord
            gotoLocationItem.arrived = false
            gotoLocationItem.visible = true
        }

        function setArrived() {
            gotoLocationItem.arrived = true
        }

        function hide() {
            gotoLocationItem.visible = false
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
        visible:        _root.mapTapMenuVisible && coordinate.isValid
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

    MouseArea {
        anchors.fill: parent
        
        onClicked: {
            if (_root.gotoSelectionEnabled) {
                _root.setGotoDraftCoordinate(_root.toCoordinate(Qt.point(mouse.x, mouse.y), false), false)
                return
            }
            if (!globals.guidedControllerFlyView.guidedUIVisible && 
                (globals.guidedControllerFlyView.showGotoLocation || globals.guidedControllerFlyView.showOrbit || globals.guidedControllerFlyView.showROI || globals.guidedControllerFlyView.showSetHome || globals.guidedControllerFlyView.showSetEstimatorOrigin)) {
                orbitMapCircle.hide()
                var clickCoord = _root.toCoordinate(Qt.point(mouse.x, mouse.y), false /* clipToViewPort */)
                _root.mapTapCoordinate = clickCoord
                var mapClickMenu = mapTapPopupComponent.createObject(_root, { coord: clickCoord, contentItemComponent: mapClickMenuComponent })
                mapClickMenu.setPosition(mouse.x, mouse.y)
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

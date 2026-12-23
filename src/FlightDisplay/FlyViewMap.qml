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
    readonly property bool _simpleMap: typeof mainWindow !== "undefined" && mainWindow.simpleUI
    // AQGC Simple UI v1.2 (Design System §8): the satellite / hybrid map is darkened 28 % so the overlays stay
    // readable outdoors. Drawn over the tiles and under the map items (z 0.5 < trajectory 48 / items 50). Simple mode only.
    Rectangle {
        anchors.fill:   parent
        z:              0.5
        color:          "black"
        opacity:        0.28
        visible:        typeof mainWindow !== "undefined" && mainWindow.simpleUI
                        && /satellite|hybrid/i.test(String(QGroundControl.settingsManager.flightMapSettings.mapType.rawValue))
    }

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
                                                      (gotoSelectionEnabled || (gotoProgressActive && !gotoArrivalConfirmed))
    readonly property real gotoRemainingRouteDistance: gotoRemainingRouteVisible ?
                                                        _activeVehicleCoordinate.distanceTo(gotoRemainingRouteTarget) : NaN
    readonly property int gotoRemainingDashCount: isFinite(gotoRemainingRouteDistance) && gotoRemainingRouteDistance > 0 ?
                                                Math.min(48, Math.max(1, Math.ceil(gotoRemainingRouteDistance / 35))) : 0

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

    function beginGotoSelection(coordinate) {
        if (!gotoAvailable || pipMode || gotoProgressTermination.length) {
            return
        }
        gotoSelectionEnabled = true
        gotoTargetEditorVisible = true
        gotoEditorHiddenForConfirmation = false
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

    function setGotoDraftCoordinate(coordinate, panToTarget) {
        if (!gotoAvailable || !gotoSelectionEnabled || gotoConfirmationPending || !coordinate.isValid) {
            return
        }
        if (!gotoDraftCoordinate.isValid || gotoDraftCoordinate.latitude !== coordinate.latitude || gotoDraftCoordinate.longitude !== coordinate.longitude) {
            gotoDraftCoordinate = QtPositioning.coordinate(coordinate.latitude, coordinate.longitude)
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
        gotoDraftCoordinate = QtPositioning.coordinate()
    }

    function hideGotoTargetEditorForConfirmation() {
        if (gotoSelectionEnabled) {
            gotoTargetEditorVisible = false
            gotoEditorHiddenForConfirmation = true
        }
    }

    onGotoConfirmationPendingChanged: {
        // Re-open the editor after cancelling the slide confirmation. A confirmed
        // action clears the draft in completeGotoSelection instead.
        if (!gotoConfirmationPending && gotoEditorHiddenForConfirmation && gotoSelectionEnabled) {
            gotoTargetEditorVisible = true
            gotoEditorHiddenForConfirmation = false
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
    property bool   simpleShowTrail:            true    // AQGC Simple UI: S30 Layers › Flight trail
    signal simpleMapClicked(var coordinate)             // AQGC Simple UI: map tap (S15 zone details)
    signal simpleWaypointClicked(int seq, var vehicle)  // AQGC Simple UI: tap on a mission item (S122)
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
        visible:    !pipMode && !_root.gotoProgressActive && _root.simpleShowTrail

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
        z: _simpleMap ? QGroundControl.zOrderMapItems + 2 : QGroundControl.zOrderVehicles
        delegate: VehicleMapItem {
            vehicle:        object
            coordinate:     object.coordinate
            map:            _root
            // Simple UI: the arrow drawn ~94 px wide at 1920 x 1080 (was ~130 px; user asked for a little larger than the Figma ~75 px)
            size:           pipMode ? ScreenTools.defaultFontPixelHeight : ScreenTools.defaultFontPixelHeight * (typeof mainWindow !== "undefined" && mainWindow.simpleUI ? 2.1 : 3)
            // Simple UI v1.2: the own drone stays above the home square and mission points (Figma S04 / S36)
            z:              _simpleMap ? QGroundControl.zOrderMapItems + 2 : QGroundControl.zOrderVehicles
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
        // Simple UI: the drone's fence in the "Prohibited" zone red of the map legend (user 2026-12-23: an uploaded
        // "do not enter" My zone showed in the classic orange, the legend colour of "Authorisation required")
        boundaryColor:          _simpleMap ? "#c9353d" : globals.geoFenceBoundaryColor
        _interiorColorExclusion: _simpleMap ? "#c9353d" : "orange"
        // The FENCE_MARGIN band around it in the same red (the classic orange read as a second, orange zone)
        marginColor:            _simpleMap ? Qt.rgba(0.79, 0.21, 0.24, 0.9) : Qt.rgba(1.0, 0.55, 0.0, 0.9)
        bufferFillColor:        _simpleMap ? Qt.rgba(0.79, 0.21, 0.24, 0.15) : Qt.rgba(1.0, 0.45, 0.0, 0.25)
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
            // Simple UI v1.2 (Figma S36): orange dashes from the drone to the target
            line.width: _simpleMap ? 3 : 2
            line.color: _simpleMap ? "#ff7a1a" : "white"
            path: _root.gotoRemainingDashPath(index)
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
        visible: _root.gotoSelectionEnabled && _root.gotoDraftCoordinate.isValid
        z: QGroundControl.zOrderMapItems
        anchorPoint.x: sourceItem.anchorPointX
        anchorPoint.y: sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            checked: true
            index: -1
            simplePin: _simpleMap
            label: qsTr("Go here", "Go to location waypoint")
        }
    }

    MissionItemIndicatorDrag {
        mapControl: _root
        itemIndicator: gotoDraftMarker
        itemCoordinate: _root.gotoDraftCoordinate
        visible: gotoDraftMarker.visible && !_root.gotoConfirmationPending
        onItemCoordinateChanged: {
            if (itemCoordinate.isValid) {
                _root.setGotoDraftCoordinate(itemCoordinate, false)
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
            simplePin:  _simpleMap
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

    MouseArea {
        anchors.fill: parent
        
        onClicked: {
            if (_root.gotoSelectionEnabled) {
                _root.setGotoDraftCoordinate(_root.toCoordinate(Qt.point(mouse.x, mouse.y), false), false)
                return
            }
            // Simple UI has no map tap menu yet (Figma S35, v2); a tap shows flight zone details (S15).
            if (mainWindow.simpleUI) {
                _root.simpleMapClicked(_root.toCoordinate(Qt.point(mouse.x, mouse.y), false))
                return
            }
            if (!globals.guidedControllerFlyView.guidedUIVisible && 
                (globals.guidedControllerFlyView.showGotoLocation || globals.guidedControllerFlyView.showOrbit || globals.guidedControllerFlyView.showROI || globals.guidedControllerFlyView.showSetHome || globals.guidedControllerFlyView.showSetEstimatorOrigin)) {
                orbitMapCircle.hide()
                var clickCoord = _root.toCoordinate(Qt.point(mouse.x, mouse.y), false /* clipToViewPort */)
                var mapClickMenu = popupMenuComponent.createObject(_root, { coord: clickCoord, contentItemComponent: mapClickMenuComponent })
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

            // Created with createObject() on every tap: free it when it closes.
            onClosed: destroy()

            property var coord
            property var contentItemComponent

            function setPosition(mouseX, mouseY) {
                var newX = mouseX
                var newY = mouseY

                // Filtering coordinates
                if (newX + mapClickMenu.width > _root.width) {
                    newX = _root.width - mapClickMenu.width
                }
                if (newY + mapClickMenu.height > _root.height) {
                    newY = _root.height - mapClickMenu.height
                }

                // Set coordiantes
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

    Component {
        id: mapClickMenuComponent

        ColumnLayout {
            id: mainLayout
            spacing: ScreenTools.defaultFontPixelWidth / 2

            QGCButton {
                Layout.fillWidth:   true
                text:               qsTr("Go to location")
                visible:            _root.gotoAvailable
                onClicked: {
                    if (popup.opened) {
                        popup.close()
                    }
                    _root.beginGotoSelection(mapClickCoord)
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

/****************************************************************************
 * AQGC Simple UI — S36 Go here in progress: card with remaining distance · height · obstacle detection
 * + Change target · Stop (stopped: Continue · Cancel). State comes from the classic FlyViewMap GoTo
 * (gotoProgressActive / Paused / Termination / ArrivalConfirmed), so the classic rules stay in one place.
 * Arrival (classic G-07): within 2 m, in the GoTo mode and slower than 0.3 m/s for 2 s.
 * Obstacles (classic G-05/G-06): nearest OBSTACLE_DISTANCE reading 3 m or less; stopped = slower than 0.3 m/s.
 ****************************************************************************/
import QtQuick 2.12
import QtPositioning 5.12
import QGroundControl 1.0
import "."

Rectangle {
    id: card
    property var map:     null
    property var vehicle: null
    property bool lost:   false             // link lost: Stop / Continue / Cancel would change the card, not the drone (round 8 #5)
    signal changeTargetRequested()
    signal arrived()
    signal refused()

    // the progress counts only once the drone answered the Go here (Vehicle.gotoLocationResult: 1 accepted, 0 refused,
    // -1 no answer). A refusal (target above the altitude fence) closes the card with a red toast (round 5 #12).
    // Round 6 #2: the answer can come before the card is active (the core's mode change runs a nested event loop, and
    // the fallback path answers at once), so every answer is kept with its time and used when the card turns active;
    // no answer is "unknown", never a refusal (the drone may fly there): the card stays with an orange line.
    // Only ArduPilot answers (PX4 never does): other drones do not wait.
    readonly property bool _expects: !!vehicle && !!vehicle.apmFirmware
    property int  answer: -2                  // -2 waiting, 1 accepted, -1 no answer
    readonly property bool answered: !_expects || answer !== -2
    readonly property bool unknown:  _expects && answer === -1
    property int  _last: -2
    property real _lastAt: 0
    function _apply(r) {
        // a refusal clears the map's Go here: not inside the change of `active` itself (binding loop)
        if (r === 0) { answer = -2; Qt.callLater(_refuseNow); return }
        answer = r
    }
    function _refuseNow() { if (map) map.clearGotoProgress(); refused() }
    function _expectAnswer() {
        var early = _last !== -2 && Date.now() - _lastAt < 3000         // answered while the card was not active yet
        var r = _last
        _forgetAnswer()                                                   // an answer is used once
        if (early) _apply(r)
        else answer = -2
    }
    function _forgetAnswer() { _last = -2; _lastAt = 0 }                  // before a new command from this card
    onActiveChanged: if (active) _expectAnswer()
    onTargetChanged: if (active) _expectAnswer()
    // the core gives up after 5 s and reports -1; nothing at all after 15 s = unknown too
    property int answerTimeoutMs: 15000
    Timer {
        interval: card.answerTimeoutMs
        running: card.active && card._expects && card.answer === -2
        onTriggered: if (card.active && card.answer === -2) card.answer = -1
    }
    Connections {
        target: card.vehicle
        ignoreUnknownSignals: true
        function onGotoLocationResult(result) {
            // kept for 3 s: before activation it is used then; while active an accepted / unknown answer is kept too,
            // because Change target sets the new target only after the command went out (a later answer for the new
            // target still overrides it). A refusal handled while active is not kept.
            if (card.active) {
                card._apply(result)
                if (result === 0) { card._forgetAnswer(); return }
            }
            card._last = result; card._lastAt = Date.now()
        }
    }

    readonly property var  _units:   QGroundControl.unitsConversion
    readonly property var  _guided:  globals.guidedControllerFlyView
    readonly property bool active:   !!map && map.gotoProgressActive && map.gotoProgressTermination === "" && !map.gotoArrivalConfirmed
    readonly property bool paused:   active && map.gotoProgressPaused
    readonly property var  target:   map ? map.gotoProgressCoordinate : QtPositioning.coordinate()
    readonly property real remaining: vehicle && vehicle.coordinate.isValid && target && target.isValid ? vehicle.coordinate.distanceTo(target) : NaN
    readonly property real speed:    vehicle ? Number(vehicle.groundSpeed.rawValue) : NaN
    readonly property bool obstacleOn: !!vehicle && !!vehicle.objectAvoidance && vehicle.objectAvoidance.available && vehicle.objectAvoidance.enabled

    // nearest obstacle in metres (NaN = none / no sensor), as in the classic GoTo progress panel
    readonly property real obstacleM: {
        if (!vehicle || !vehicle.objectAvoidance || !vehicle.objectAvoidance.available) return NaN
        var minimum = Number.POSITIVE_INFINITY
        var maximum = Number(vehicle.objectAvoidance.maxDistance)
        var d = vehicle.objectAvoidance.distances
        for (var i = 0; i < d.length; i++) {
            var v = Number(d[i])
            if (isFinite(v) && v >= 0 && v < maximum) minimum = Math.min(minimum, v / 100.0)
        }
        return minimum === Number.POSITIVE_INFINITY ? NaN : minimum
    }
    readonly property bool obstacle:        active && !paused && isFinite(obstacleM) && obstacleM <= 3
    readonly property bool obstacleStopped: obstacle && (!isFinite(speed) || speed <= 0.3)
    readonly property bool obstacleAvoiding: obstacle && !obstacleStopped && obstacleOn

    readonly property bool _hoverCandidate: active && answered && !paused && isFinite(remaining) && remaining <= 2 &&
                                            !!vehicle && vehicle.flightMode === vehicle.gotoFlightMode && isFinite(speed) && speed <= 0.3
    Timer {
        interval: 2000
        running: card._hoverCandidate
        onTriggered: if (card._hoverCandidate) { card.map.confirmGotoArrival(); card.arrived() }
    }

    function hDist(m) { return isFinite(m) ? Math.round(_units.metersToAppSettingsHorizontalDistanceUnits(m)) + " " + _units.appSettingsHorizontalDistanceUnitsString : "—" }
    function vDist(m) { return isFinite(m) ? Math.round(_units.metersToAppSettingsVerticalDistanceUnits(m)) + " " + _units.appSettingsVerticalDistanceUnitsString : "—" }

    function stop()     { if (_guided) _guided.executeAction(_guided.actionPause, null, 0, false) }
    // tether lock: Continue / Go around are refused with this text (user 2026-12-09, review (13))
    property string blockedText: ""
    signal blocked(string reason)
    function resume()   { if (blockedText !== "") { blocked(blockedText); return }
                          _forgetAnswer(); _expectAnswer(); if (_guided) _guided.executeAction(_guided.actionContinueGoTo, { map: map, vehicle: vehicle, coordinate: target }, 0, false) }
    // obstacle "Go around": send the same target again; the drone's own avoidance (BendyRuler / Dijkstra) finds the way
    function goAround() {
        if (blockedText !== "") { blocked(blockedText); return }
        if (!_guided || !target.isValid) return
        _forgetAnswer(); _expectAnswer()
        _guided.executeAction(_guided.actionGoto, { coordinate: target, vehicle: vehicle, map: map,
                                                     altitudeMode: map.gotoProgressAltitudeMode }, 0, false)
    }

    visible: active
    width:  SimpleTheme.px(800)
    height: SimpleTheme.px(104)
    radius: SimpleTheme.px(16)
    color:  SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.95)
    border.width: SimpleTheme.px(1); border.color: SimpleTheme.line
    MouseArea { anchors.fill: parent }

    SIcon {
        id: ic
        x: SimpleTheme.px(24); anchors.verticalCenter: parent.verticalCenter
        name: card.paused ? "pause" : "pin"; size: 40; color: card.paused ? SimpleTheme.textSecondary : SimpleTheme.warn
    }
    Column {
        anchors.left: ic.right; anchors.leftMargin: SimpleTheme.px(18)
        anchors.right: btns.left; anchors.rightMargin: SimpleTheme.px(16)
        anchors.verticalCenter: parent.verticalCenter
        SText {
            width: parent.width; size: 28; bold: true
            text: !card.answered ? qsTr("Waiting for the drone…")
                  : (card.paused ? qsTr("Stopped") : qsTr("Going to point")) + " · " + qsTr("%1 left").arg(card.hDist(card.remaining))
        }
        SText {
            width: parent.width; size: 21; color: card.unknown ? SimpleTheme.warn : SimpleTheme.textSecondary
            text: card.unknown ? qsTr("No answer from the drone · watch where it flies") : card.vDist(card.vehicle ? Number(card.vehicle.altitudeRelative.rawValue) : NaN) + " · "
                  + (card.obstacleOn ? qsTr("obstacle detection on") : qsTr("no obstacle detection"))
        }
    }
    Row {
        id: btns
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(14)
        anchors.verticalCenter: parent.verticalCenter
        spacing: SimpleTheme.px(12)
        SButton {
            designHeight: 76; textSize: 26
            kind: card.paused ? "primary" : "secondary"
            enabled_: !card.lost
            text: card.paused ? qsTr("Continue") : qsTr("Change target")
            onClicked: card.paused ? card.resume() : card.changeTargetRequested()
        }
        SButton {
            designHeight: 76; textSize: 26
            enabled_: !card.lost
            text: card.paused ? qsTr("Cancel") : qsTr("Stop")
            onClicked: card.paused ? card.map.clearGotoProgress() : card.stop()
        }
    }
}

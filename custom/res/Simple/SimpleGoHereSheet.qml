/****************************************************************************
 * AQGC Simple UI — S35 → Go here confirm sheet (same pattern as S03): height · obstacle detection · time + slide
 * Sends the classic GoTo (GuidedActionsController.actionGoto, MAV_CMD_DO_REPOSITION) with the same data as the
 * classic GoTo editor, so progress, arrival and termination use the classic FlyViewMap GoTo state (S36).
 ****************************************************************************/
import QtQuick 2.12
import QtPositioning 5.12
import QGroundControl 1.0
import "."

SPanel {
    id: sheet
    property var  vehicle:    null
    property var  map:        null
    property var  coordinate: QtPositioning.coordinate()
    property real heightM:    NaN       // target height above home (m)
    // the S35 checks (zone, geofence, distance, flying, link), run again when the slide completes: the drone or the
    // fence may have changed since the menu was opened (Tuleap bug #36993). Returns { text, red }; "" = allowed.
    property var  recheck:    null
    signal sent(bool ok)
    signal refused(string reason)

    readonly property var  _units:  QGroundControl.unitsConversion
    readonly property var  _fly:    QGroundControl.settingsManager.flyViewSettings
    readonly property var  _app:    QGroundControl.settingsManager.appSettings
    readonly property real _minM:   Number(_fly.guidedMinimumAltitude.rawValue)
    // the drone's altitude fence lowers the maximum (SimpleVehicleState.fenceCeilingM; NaN = none; code review round 5 #12)
    property real fenceCeilingM: NaN
    readonly property real _appMaxM: Number(_fly.guidedMaximumAltitude.rawValue)
    // tether: no climb while the station does not answer or the cable is at its limit (text = why; "" = free;
    // review 2026-12-09 (12)): the maximum is the current height
    property string climbBlockedText: ""
    readonly property real _climbCapM: isFinite(_nowM) ? Math.max(_minM, _nowM) : _minM
    readonly property real _baseMaxM: isFinite(fenceCeilingM) ? Math.min(_appMaxM, fenceCeilingM) : _appMaxM
    readonly property real _maxM:   climbBlockedText !== "" ? Math.min(_baseMaxM, _climbCapM) : _baseMaxM
    readonly property bool _byFence: isFinite(fenceCeilingM) && fenceCeilingM < _appMaxM
    readonly property real _nowM:   vehicle ? Number(vehicle.altitudeRelative.rawValue) : NaN
    readonly property real _homeAMSL: vehicle ? Number(vehicle.altitudeAMSL.rawValue) - Number(vehicle.altitudeRelative.rawValue) : NaN
    readonly property real distance: vehicle && vehicle.coordinate.isValid && coordinate.isValid ? vehicle.coordinate.distanceTo(coordinate) : NaN
    readonly property bool obstacleOn: !!vehicle && !!vehicle.objectAvoidance && vehicle.objectAvoidance.available && vehicle.objectAvoidance.enabled
    // planning speeds, as in the classic GoTo editor (an estimate)
    readonly property real etaSec: {
        var h = Number(_app.offlineEditingHoverSpeed.rawValue)
        var dz = heightM - _nowM
        var v = Number((dz >= 0 ? _app.offlineEditingAscentSpeed : _app.offlineEditingDescentSpeed).rawValue)
        return isFinite(distance) && isFinite(dz) && h > 0 && v > 0 ? distance / h + Math.abs(dz) / v : NaN
    }
    readonly property bool _ok: isFinite(heightM) && isFinite(_homeAMSL) && coordinate.isValid

    function _toDisp(m) { return Number(_units.metersToAppSettingsVerticalDistanceUnits(m)) }
    function _toM(d)    { return Number(_units.appSettingsVerticalDistanceUnitsToMeters(d)) }
    readonly property string _vu: _units.appSettingsVerticalDistanceUnitsString
    function _hDist(m) { return Math.round(_units.metersToAppSettingsHorizontalDistanceUnits(m)) + " " + _units.appSettingsHorizontalDistanceUnitsString }
    function _time(s) {
        if (!isFinite(s)) return "—"
        s = Math.round(s)
        return s < 60 ? qsTr("%1 s").arg(s) : qsTr("%1 min %2 s").arg(Math.floor(s / 60)).arg(s % 60)
    }

    width:  SimpleTheme.px(980)
    height: col.implicitHeight + SimpleTheme.px(136)
    title:  qsTr("Go here")
    titleIcon: "pin"
    // start at the current height (rounded); called when the sheet opens
    function _init() {
        slider.reset()
        heightM = isFinite(_nowM) ? Math.max(_minM, Math.min(_maxM, Math.round(_nowM))) : _minM
    }
    onVisibleChanged: if (visible) _init()
    Component.onCompleted: _init()
    // a lower limit while the sheet is open (fence changed) lowers the chosen height too (round 5 #12 SITL check)
    on_MaxMChanged: if (heightM > _maxM) heightM = _toM(Math.floor(_toDisp(_maxM)))

    function send() {
        if (typeof recheck === "function") {
            var block = recheck()
            if (block && block.text !== "") {
                var n = block.reasons ? block.reasons.length : 0
                refused(n > 1 ? qsTr("%1 (and %2 more)").arg(block.text).arg(n - 1) : block.text)
                return
            }
        }
        // checked again at the slide: the lock may have come on after the height was chosen
        if (climbBlockedText !== "" && heightM > _climbCapM + 0.5) { refused(climbBlockedText); return }
        var g = globals.guidedControllerFlyView
        if (!g || !_ok || !map) { sent(false); return }
        var h = Math.max(_minM, Math.min(_maxM, heightM))
        var target = QtPositioning.coordinate(coordinate.latitude, coordinate.longitude, h + _homeAMSL)
        g.executeAction(g.actionGoto, {
            coordinate:   target,
            vehicle:      vehicle,
            map:          map,
            altitudeMode: Number(_fly.gotoAltitudeReference.rawValue)
        }, 0, false)
        // the map starts its GoTo progress only when the drone took the command
        sent(map.gotoProgressActive)
    }

    Column {
        id: col
        anchors.left: parent.left; anchors.right: parent.right
        spacing: SimpleTheme.px(20)
        Row {
            spacing: SimpleTheme.px(24)
            SStepper {
                id: stepper
                value: Math.round(sheet._toDisp(sheet.heightM)); step: 1; unit: sheet._vu
                from: Math.ceil(sheet._toDisp(sheet._minM)); to: Math.floor(sheet._toDisp(sheet._maxM))
                onEdited: sheet.heightM = sheet._toM(value)
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: SimpleTheme.px(4)
                SText { text: qsTr("Height above home"); size: 24; medium: true }
                SText {
                    size: 22; color: SimpleTheme.textSecondary
                    text: qsTr("Now %1 · allowed %2 – %3").arg(Math.round(sheet._toDisp(sheet._nowM)) + " " + sheet._vu)
                          .arg(Math.ceil(sheet._toDisp(sheet._minM))).arg(Math.floor(sheet._toDisp(sheet._maxM)) + " " + sheet._vu)
                }
                SText {
                    visible: sheet._byFence && sheet.climbBlockedText === ""; size: 22; color: SimpleTheme.textSecondary
                    text: qsTr("The drone's altitude fence limits the height to %1.").arg(Math.floor(sheet._toDisp(sheet._maxM)) + " " + sheet._vu)
                }
                SText { visible: sheet.climbBlockedText !== ""; size: 22; color: SimpleTheme.warn; text: sheet.climbBlockedText }
            }
        }
        SText {
            width: parent.width; wrapMode: Text.WordWrap; size: 26
            text: qsTr("The drone flies straight to the pin (%1, about %2) and holds position there.")
                  .arg(isFinite(sheet.distance) ? sheet._hDist(sheet.distance) : "—").arg(sheet._time(sheet.etaSec))
        }
        Row {
            spacing: SimpleTheme.px(10)
            SIcon { name: sheet.obstacleOn ? "check" : "warn"; size: 28; color: sheet.obstacleOn ? SimpleTheme.ok : SimpleTheme.warn; anchors.verticalCenter: parent.verticalCenter }
            SText {
                size: 22; color: sheet.obstacleOn ? SimpleTheme.textSecondary : SimpleTheme.warn
                text: sheet.obstacleOn ? qsTr("Obstacle detection on — the drone stops in front of obstacles.")
                                       : qsTr("This drone cannot detect obstacles. Check that the way is clear.")
            }
        }
        // terrain (decision 2026-11-16): the height is above home, the app has no ground height along the way
        Row {
            width: parent.width
            spacing: SimpleTheme.px(10)
            SIcon { id: terrainIcon; name: "warn"; size: 28; color: SimpleTheme.warn }
            SText {
                width: parent.width - terrainIcon.width - parent.spacing
                wrapMode: Text.WordWrap
                size: 22; color: SimpleTheme.warn
                text: qsTr("Height is above the home point, not above the ground. Check for hills and buildings on the way.")
            }
        }
        SSlideConfirm {
            id: slider
            width: parent.width
            text: qsTr("Slide to go")
            onConfirmed: sheet.send()
        }
    }
}

/****************************************************************************
 * AQGC Simple UI — S25/S26/S27/S14 chip details: values in plain words, raw value in one grey line
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import "."

SPanel {
    id: panel
    property string kind: ""
    property var vs
    width:  SimpleTheme.px(640)
    height: col.implicitHeight + SimpleTheme.px(150)
    title:  kind === "battery" ? qsTr("Battery") : kind === "gps" ? qsTr("GPS") : kind === "link" ? qsTr("Radio link") : kind === "fence" ? qsTr("Geofence") : qsTr("Remote ID")
    titleIcon: kind === "battery" ? "battery" : kind === "gps" ? "gps" : kind === "link" ? "signal" : kind === "fence" ? "fence" : "rid"

    readonly property var _b: vs.battery
    readonly property var _sec: QGroundControl.corePlugin.linkSecurity
    function _protText() { var st = _sec ? _sec.activeState : -1
        return st === 2 ? qsTr("Signed (MAVLink)") : st === 3 ? qsTr("Key mismatch") : st < 0 ? "—" : qsTr("Not protected") }
    function _protColor() { var st = _sec ? _sec.activeState : -1
        return st === 2 ? SimpleTheme.ok : st === 3 ? SimpleTheme.textDanger : st < 0 ? SimpleTheme.textPrimary : SimpleTheme.warn }
    readonly property var _rows: {
        if (kind === "battery") return [
            [qsTr("Remaining"), isNaN(vs.batteryPct) ? "—" : Math.round(vs.batteryPct) + " %"],
            [qsTr("Flight time left"), vs.batteryLeftText !== "" ? vs.batteryLeftText : "—"],
            [qsTr("Voltage"), _b && isFinite(Number(_b.voltage.rawValue)) ? Number(_b.voltage.rawValue).toFixed(1) + " V" : "—"],   // "23.0 V" (bug #41569)
            [qsTr("Warning / return home"), qsTr("30 % / 20 %")]]
        if (kind === "gps") return [
            [qsTr("Quality"), vs.gpsQuality],
            [qsTr("Satellites"), vs.present ? vs.gpsCount : "—"],
            [qsTr("Accuracy (approx.)"), isNaN(vs.gpsHdop) ? "—" : "± " + (vs.gpsHdop * 2.5).toFixed(1) + " m"],
            [qsTr("HDOP (raw)"), isNaN(vs.gpsHdop) ? "—" : vs.gpsHdop.toFixed(2)]]
        if (kind === "link") return [
            [qsTr("Signal"), vs.linkText],
            [qsTr("RSSI"), vs.rssi >= 0 ? vs.rssi + " %" : qsTr("not reported")],
            // S123: the loss the link warning uses
            [qsTr("Packet loss (last 5 s)"), vs.linkLossPct >= 0 ? Math.round(vs.linkLossPct) + " %" : "—",
             vs.linkLossPct >= 25 ? SimpleTheme.textDanger : vs.linkLossPct >= 10 ? SimpleTheme.warn : SimpleTheme.textPrimary],
            // "—" while the tablet has no position (the fact shows "--.--", bug #41569)
            [qsTr("Distance to drone"), vs.present && isFinite(Number(vs.vehicle.distanceToGCS.value)) ? Number(vs.vehicle.distanceToGCS.value).toFixed(0) + " " + vs.vehicle.distanceToGCS.units : "—"],
            // S27: MAVLink 2 signing state of this link (S66)
            [qsTr("Link protection"), _protText(), _protColor()],
            [qsTr("If the link is lost"), qsTr("Drone follows its failsafe (Settings › Safety)")]]
        if (kind === "fence") return _fenceRows()
        return [
            [qsTr("Status"), !vs.ridAvailable ? qsTr("Not enabled") : vs.ridGood ? qsTr("Broadcasting") : qsTr("Check")],
            [qsTr("Message"), vs.rid && vs.rid.armStatusError ? vs.rid.armStatusError : "—"],
            [qsTr("Operator ID"), vs.rid ? (vs.rid.operatorIDGood ? qsTr("OK") : qsTr("Missing or invalid")) : "—"]]
    }

    // S121: the fence the drone uses now (Settings › Safety changes it)
    function _num(n) { var f = vs.fenceParam(n); return f ? Number(f.rawValue) : NaN }
    function _fenceActionText(a) {
        return a === 0 ? qsTr("Only report it") : a === 1 ? qsTr("Return home, else land") : a === 2 ? qsTr("Land")
             : a === 3 ? qsTr("Smart return, else return home or land") : a === 4 ? qsTr("Brake, else land")
             : a === 5 ? qsTr("Smart return, else land") : isNaN(a) ? "—" : String(a) }
    function _fenceRows() {
        var type = _num("FENCE_TYPE"), unit = " m"
        var st = !vs.present ? "—" : vs.fenceBreach ? qsTr("Breach") : vs.fenceMissing ? qsTr("No fence settings on the drone") : vs.fenceOn ? qsTr("On (drone)") : qsTr("Off")
        var stc = !vs.present ? SimpleTheme.textPrimary : vs.fenceBreach ? SimpleTheme.textDanger : (vs.fenceMissing || !vs.fenceOn) ? SimpleTheme.warn : SimpleTheme.ok
        var r = [[qsTr("Status"), st, stc]]
        if (vs.fenceNotConfirmed)
            r.push([qsTr("On the drone"), qsTr("Not confirmed: the last send failed"), SimpleTheme.warn])
        if (!isNaN(type)) {
            r.push([qsTr("Max altitude"), (type & 1) ? Math.round(_num("FENCE_ALT_MAX")) + unit : qsTr("Off")])
            r.push([qsTr("Max distance"), (type & 2) ? Math.round(_num("FENCE_RADIUS")) + unit : qsTr("Off")])
            r.push([qsTr("Areas (polygons)"), (type & 4) ? qsTr("On") : qsTr("Off")])
            r.push([qsTr("If the fence is reached"), _fenceActionText(_num("FENCE_ACTION"))])
        }
        r.push([qsTr("Breaches this connection"), vs.present ? qsTr("%n time(s)", "", vs.vehicle.fcFenceBreachCount) : "—"])
        return r
    }

    Column {
        id: col
        width: parent.width
        spacing: SimpleTheme.px(14)
        Repeater {
            model: panel._rows
            Item {
                // a long value (e.g. "If the link is lost") wraps beside its label instead of "…" (bug #41536)
                width: col.width; height: Math.max(SimpleTheme.px(44), cdVal.height)
                SText { id: cdKey; text: modelData[0]; size: 24; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                SText { id: cdVal; text: modelData[1]; size: 26; bold: true; color: modelData[2] !== undefined ? modelData[2] : SimpleTheme.textPrimary; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, col.width - cdKey.implicitWidth - SimpleTheme.px(24)); wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignRight }
            }
        }
        // round 10 item 45: the last fence / rally send failed: read what the drone holds (fence and rally points)
        SText { visible: panel.kind === "fence" && vs.fenceNotConfirmed; width: col.width; wrapMode: Text.WordWrap; size: 22
                color: SimpleTheme.textSecondary
                text: qsTr("The map and Go here use the app's last copy of the fence and rally points. The drone may hold the old ones, the new ones or (rally points) a mix.") }
        SButton {
            visible: panel.kind === "fence" && vs.fenceNotConfirmed
            designHeight: 72; textSize: 24; text: qsTr("Read again from the drone")
            readonly property var _p: globals.planMasterControllerFlyView
            enabled_: vs.connected && !!_p && !_p.geoFenceController.syncInProgress && !_p.rallyPointController.syncInProgress
            // one part per tap (fence first): the drone takes one plan transfer at a time
            onClicked: {
                // a read for the Fly view only: an empty Plan editor list (a file's or a deletion) does not take it
                if (_p.geoFenceController.copyNotConfirmed) _p.geoFenceController.readVehicleCopy()
                else if (_p.rallyPointController.copyNotConfirmed) _p.rallyPointController.readVehicleCopy()
            }
        }
    }
}

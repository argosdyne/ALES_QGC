/****************************************************************************
 * AQGC Simple UI — telemetry HUD (Figma v1.2 S04: 725 x 114, 4 tiles: icon + label, value 44 + unit)
 * S31 (bug #41545): a long press opens the editor (SimpleTelemetryEditor); each of the 4 slots shows one of the
 * options below. The choice is kept per product profile (UX note S31); defaults = S10 "telemetry 4 values".
 ****************************************************************************/
import QtQuick 2.12
import Qt.labs.settings 1.0
import "."

Rectangle {
    id: tb
    property var vehicle: null
    property bool stale: false      // QA F4: link lost -> the values are the last ones received, not live
    property bool altitudeTappable: false   // S38: tap ALTITUDE to change the altitude in flight
    signal altitudeClicked()
    signal customizeRequested()             // S31: long press
    property string profileKey: "0"         // product profile (SimpleProductProfile) the choice is kept for

    // the unit follows the setting at once (SimpleTheme.live: raw SI value converted here, not the Fact's cooked value
    // fixed at start; user report 2026-12-22)
    function _fact(f, digits, horizontal) {
        if (!vehicle || !f) return { v: "—", u: "" }
        var lv = SimpleTheme.live(f, horizontal)
        var t = isNaN(lv.n) ? "—" : lv.n.toFixed(digits)
        if (/^-0(\.0+)?$/.test(t)) t = t.substring(1)      // no "-0.0 m" on the ground (bug #41569)
        return { v: t, u: lv.u }
    }
    // mm:ss under an hour, h:mm:ss from an hour (Figma "14:05", bug #41569)
    function _flightTime() {
        var ft = vehicle ? String(vehicle.getFact("flightTime").valueString) : "00:00:00"
        return /^00:\d\d:\d\d$/.test(ft) ? ft.substring(3) : ft
    }
    // S11 tether profile: CABLE OUT and TENSION (SAFE-T alarm state; the station reports no tension value) instead of
    // DISTANCE and SPEED
    property var tether: null
    // station values only while it answers (hasMonitoring stays true through noReply / link lost); a known alarm is
    // always shown (review 2026-12-09 (11), as the S11 card)
    readonly property bool _tetherLive: !!tether && tether.hasMonitoring && tether.connected
    // ---------------------------------------------------------------- S31 options and slots
    // option keys in the order of the editor (Figma S31); cable / tension only while a tether station answers
    readonly property var optionKeys: tether ? ["alt", "home", "speed", "vspeed", "time", "batt", "heading", "nextwp", "wind", "amsl", "photos", "cable", "tension"]
                                             : ["alt", "home", "speed", "vspeed", "time", "batt", "heading", "nextwp", "wind", "amsl", "photos"]
    function defaultKeys() { return tether ? ["alt", "cable", "tension", "time"] : ["alt", "home", "speed", "time"] }
    Settings { id: store; category: "SimpleTelemetry"; property string slots: "{}" }     // { "<profile>[-tether]": [4 keys] }
    readonly property string _storeKey: profileKey + (tether ? "-tether" : "")
    function _storedJson() { return store.slots }
    function _stored() {
        try { var o = JSON.parse(store.slots); var k = o[_storeKey]; if (k && k.length === 4) return k } catch (e) {}
        return null
    }
    // always a binding on the stored text: the profile key is set while the bar is created, before Settings has read
    // the stored value, and an assignment there replaced the choice with the defaults at every start
    readonly property var keys: { store.slots; return _stored() || defaultKeys() }
    function saveKeys(k) {
        var o = {}
        try { o = JSON.parse(store.slots) } catch (e) {}
        var same = true, d = defaultKeys()
        for (var i = 0; i < 4; i++) if (k[i] !== d[i]) same = false
        if (same) delete o[_storeKey]; else o[_storeKey] = k.slice(0)
        store.slots = JSON.stringify(o)
    }
    function optionName(key) {
        switch (key) {
        case "alt":     return qsTr("Altitude")
        case "home":    return qsTr("Distance to home")
        case "speed":   return qsTr("Speed")
        case "vspeed":  return qsTr("Vertical speed")
        case "time":    return qsTr("Flight time")
        case "batt":    return qsTr("Battery time left")
        case "heading": return qsTr("Heading")
        case "nextwp":  return qsTr("Distance to next point")
        case "wind":    return qsTr("Wind (estimated)")
        case "amsl":    return qsTr("Altitude above sea level")
        case "photos":  return qsTr("Photos taken")
        case "cable":   return qsTr("Cable out (tether)")
        case "tension": return qsTr("Tension (tether)")
        }
        return key
    }
    function _num(x, d) { var n = Number(x); if (!isFinite(n)) return "—"; var t = n.toFixed(d); return /^-0(\.0+)?$/.test(t) ? t.substring(1) : t }
    function itemFor(key) {
        var v = vehicle
        switch (key) {
        case "alt":     return { icon: "takeoff", label: qsTr("ALTITUDE"),    val: _fact(v ? v.altitudeRelative : null, 1) }
        case "home":    return { icon: "home",    label: qsTr("DISTANCE"),    val: _fact(v ? v.distanceToHome : null, 0, true) }
        case "speed":   return { icon: "speed",   label: qsTr("SPEED"),       val: _fact(v ? v.groundSpeed : null, 1) }
        case "time":    return { icon: "clock",   label: qsTr("FLIGHT TIME"), val: { v: _flightTime(), u: "" } }
        case "vspeed": {
            var cl = v ? SimpleTheme.live(v.climbRate) : { n: NaN, u: "" }
            var c = cl.n
            return { icon: "speed", label: qsTr("V.SPEED"), val: { v: isFinite(c) ? (c > 0.05 ? "+" : "") + _num(c, 1) : "—", u: cl.u } }
        }
        case "batt": {
            var b = v && v.batteries.count > 0 ? v.batteries.get(0) : null
            var s = b && b.timeRemaining ? Number(b.timeRemaining.rawValue) : NaN
            return { icon: "battery", label: qsTr("BATTERY TIME"), val: { v: isFinite(s) && s > 0 ? String(Math.floor(s / 60)) : "—", u: isFinite(s) && s > 0 ? qsTr("min") : "" } }
        }
        case "heading": return { icon: "locate", label: qsTr("HEADING"), val: { v: v ? _num(v.heading.rawValue, 0) : "—", u: v && isFinite(Number(v.heading.rawValue)) ? "°" : "" } }
        case "nextwp": {
            var w = v ? Number(v.distanceToNextWP.rawValue) : NaN
            return { icon: "pin", label: qsTr("TO NEXT WP"), val: { v: isFinite(w) && w > 0 ? String(Math.round(SimpleTheme.toH(w))) : "—", u: isFinite(w) && w > 0 ? SimpleTheme.hUnit() : "" } }
        }
        case "wind":    return { icon: "speed",   label: qsTr("WIND"),         val: _fact(v && v.wind ? v.wind.speed : null, 1) }
        case "amsl":    return { icon: "takeoff", label: qsTr("ALT. (MSL)"),   val: _fact(v ? v.altitudeAMSL : null, 1) }
        case "photos": {
            var n = !v ? NaN : v.missionImageCount >= 0 ? v.missionImageCount : v.cameraTriggerPoints ? v.cameraTriggerPoints.count : NaN
            return { icon: "camera", label: qsTr("PHOTOS"), val: { v: isFinite(n) ? String(n) : "—", u: "" } }
        }
        case "cable":   return { icon: "tether",  label: qsTr("CABLE OUT"),   val: { v: _tetherLive ? SimpleTheme.toH(tether.cableLength).toFixed(0) : "—", u: _tetherLive ? SimpleTheme.hUnit() : "" } }
        case "tension": return { icon: "tether",  label: qsTr("TENSION"),     val: { v: !!tether && tether.hasMonitoring && tether.alarmActive ? qsTr("Alarm") : !_tetherLive ? "—" : qsTr("Normal"), u: "" } }
        }
        return { icon: "info", label: "", val: { v: "—", u: "" } }
    }
    // a stored option that is not available now (cable without a station) shows "—" with its label
    readonly property var _items: [itemFor(keys[0]), itemFor(keys[1]), itemFor(keys[2]), itemFor(keys[3])]

    width:  SimpleTheme.px(725)
    height: SimpleTheme.px(114)
    radius: SimpleTheme.px(12)
    color:  SimpleTheme.surfaceGlass
    border.width: stale ? SimpleTheme.px(2) : 1
    border.color: stale ? SimpleTheme.danger : SimpleTheme.lineSoft
    // keep taps and long presses off the map: a tap on DISTANCE / SPEED / FLIGHT TIME opened the S35 Go here menu at
    // the point under the bar (Tuleap bug #41517)
    MouseArea { anchors.fill: parent; onPressAndHold: tb.customizeRequested(); onCanceled: {} }   // nothing to undo: the hold only opens the editor
    Rectangle {
        visible: tb.stale
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(16)
        anchors.top: parent.top; anchors.topMargin: -height / 2
        width: staleText.implicitWidth + SimpleTheme.px(24); height: SimpleTheme.px(32); radius: height / 2
        color: SimpleTheme.surfaceGlass
        border.width: SimpleTheme.px(2); border.color: SimpleTheme.danger
        SText { id: staleText; anchors.centerIn: parent; size: 18; medium: true; text: qsTr("Last received values") }
    }

    Row {
        anchors.fill: parent
        anchors.margins: SimpleTheme.px(8)
        Repeater {
            model: tb._items
            Item {
                width: (tb.width - SimpleTheme.px(16)) / 4
                height: parent.height
                MouseArea { anchors.fill: parent; enabled: tb.keys[index] === "alt" && tb.altitudeTappable; onClicked: tb.altitudeClicked()
                            onPressAndHold: tb.customizeRequested(); onCanceled: {} }
                Rectangle { visible: index > 0; width: 1; height: SimpleTheme.px(64); anchors.verticalCenter: parent.verticalCenter; color: SimpleTheme.line }
                Row {
                    x: SimpleTheme.px(18); y: SimpleTheme.px(14)
                    spacing: SimpleTheme.px(8)
                    SIcon { name: modelData.icon; size: 22; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                    SText { text: modelData.label; size: 18; color: SimpleTheme.textSecondary; width: Math.min(implicitWidth, SimpleTheme.px(110)); fitMin: 0.8 }
                    SIcon { visible: tb.keys[index] === "alt" && tb.altitudeTappable; name: "chevron"; size: 18; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                }
                Row {
                    x: SimpleTheme.px(18); anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(10)
                    spacing: SimpleTheme.px(6)
                    SText { id: v; text: modelData.val.v; size: 44; bold: true; color: tb.stale ? SimpleTheme.textTertiary : SimpleTheme.textPrimary
                            width: Math.min(implicitWidth, SimpleTheme.px(150)); fitMin: 0.6 }
                    SText { text: modelData.val.u; size: 18; medium: true; color: SimpleTheme.textTertiary; anchors.baseline: v.baseline }
                }
            }
        }
    }
}

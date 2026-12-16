/****************************************************************************
 * AQGC Simple UI — telemetry HUD (Figma v1.2 S04: 725 x 114, 4 tiles: icon + label, value 44 + unit)
 ****************************************************************************/
import QtQuick 2.12
import "."

Rectangle {
    id: tb
    property var vehicle: null
    property bool stale: false      // QA F4: link lost -> the values are the last ones received, not live
    property bool altitudeTappable: false   // S38: tap ALTITUDE to change the altitude in flight
    signal altitudeClicked()

    function _fact(f, digits) {
        if (!vehicle || !f) return { v: "—", u: "" }
        var raw = Number(f.value)
        var t = isNaN(raw) ? "—" : raw.toFixed(digits)
        if (/^-0(\.0+)?$/.test(t)) t = t.substring(1)      // no "-0.0 m" on the ground (bug #41569)
        return { v: t, u: f.units }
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
    readonly property var _items: tether ? [
        { icon: "takeoff", label: qsTr("ALTITUDE"),    val: _fact(vehicle ? vehicle.altitudeRelative : null, 1) },
        { icon: "tether",  label: qsTr("CABLE OUT"),   val: { v: _tetherLive ? Number(tether.cableLength).toFixed(0) : "—", u: "m" } },
        { icon: "tether",  label: qsTr("TENSION"),     val: { v: tether.hasMonitoring && tether.alarmActive ? qsTr("Alarm") : !_tetherLive ? "—" : qsTr("Normal"), u: "" } },
        { icon: "clock",   label: qsTr("FLIGHT TIME"), val: { v: _flightTime(), u: "" } }
    ] : [
        { icon: "takeoff", label: qsTr("ALTITUDE"),    val: _fact(vehicle ? vehicle.altitudeRelative : null, 1) },
        { icon: "home",    label: qsTr("DISTANCE"),    val: _fact(vehicle ? vehicle.distanceToHome : null, 0) },
        { icon: "speed",   label: qsTr("SPEED"),       val: _fact(vehicle ? vehicle.groundSpeed : null, 1) },
        { icon: "clock",   label: qsTr("FLIGHT TIME"), val: { v: _flightTime(), u: "" } }
    ]

    width:  SimpleTheme.px(725)
    height: SimpleTheme.px(114)
    radius: SimpleTheme.px(12)
    color:  SimpleTheme.surfaceGlass
    border.width: stale ? SimpleTheme.px(2) : 1
    border.color: stale ? SimpleTheme.danger : SimpleTheme.lineSoft
    // keep taps and long presses off the map: a tap on DISTANCE / SPEED / FLIGHT TIME opened the S35 Go here menu at
    // the point under the bar (Tuleap bug #41517)
    MouseArea { anchors.fill: parent }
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
                MouseArea { anchors.fill: parent; enabled: index === 0 && tb.altitudeTappable; onClicked: tb.altitudeClicked() }
                Rectangle { visible: index > 0; width: 1; height: SimpleTheme.px(64); anchors.verticalCenter: parent.verticalCenter; color: SimpleTheme.line }
                Row {
                    x: SimpleTheme.px(18); y: SimpleTheme.px(14)
                    spacing: SimpleTheme.px(8)
                    SIcon { name: modelData.icon; size: 22; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
                    SText { text: modelData.label; size: 18; color: SimpleTheme.textSecondary; width: Math.min(implicitWidth, SimpleTheme.px(110)); fitMin: 0.8 }
                    SIcon { visible: index === 0 && tb.altitudeTappable; name: "chevron"; size: 18; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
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

/****************************************************************************
 * AQGC Simple UI — S71 Vehicle setup › Radio (Figma 127:39657, 2026-11-17).
 * Live channel bars (RCChannelMonitorController): name from RCMAP_*, the mode channel and RCx_OPTION, PWM value,
 * centre line at 1500. Calibrate sticks = S81 sheet (SimpleRadioCal.qml), reverse a channel = S82 sheet (RCn_REVERSED,
 * throttle can only be turned back to normal). The company controller is calibrated at the factory: only after a
 * repair or with a new controller.
 ****************************************************************************/
import QtQuick 2.12
import QtQuick.Controls 2.12
import QGroundControl 1.0
import QGroundControl.FactSystem 1.0
import QGroundControl.Controllers 1.0
import "."

Flickable {
    id: rd
    contentHeight: col.height
    clip: true
    FactPanelController { id: fpc }
    function p(n) { return fpc.parameterExists(-1, n) ? fpc.getParameterFact(-1, n, false) : null }
    property var values: []
    RCChannelMonitorController {
        id: rc
        onChannelRCValueChanged: { var v = rd.values.slice(); v[channel] = rcValue; rd.values = v }
    }
    readonly property int count: Math.max(8, Math.min(16, rc.channelCount))
    function nameOf(ch) {
        var n = ch + 1
        var map = [["RCMAP_ROLL", qsTr("Roll")], ["RCMAP_PITCH", qsTr("Pitch")], ["RCMAP_THROTTLE", qsTr("Throttle")], ["RCMAP_YAW", qsTr("Yaw")]]
        for (var i = 0; i < map.length; i++) { var f = p(map[i][0]); if (f && Number(f.rawValue) === n) return map[i][1] + " · " + qsTr("ch %1").arg(n) }
        var m = p("FLTMODE_CH"); if (m && Number(m.rawValue) === n) return qsTr("Mode switch · ch %1").arg(n)
        var o = p("RC" + n + "_OPTION"); if (o && Number(o.rawValue) !== 0) return qsTr("Ch %1 · %2").arg(n).arg(o.enumOrValueString)
        return qsTr("Ch %1").arg(n)
    }

    Column {
        id: col
        width: rd.width
        spacing: SimpleTheme.px(12)
        SText { text: qsTr("Radio"); size: 40; bold: true }
        SText { width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
                text: qsTr("Move each stick and switch to check it. The company controller is calibrated at the factory: calibrate only after a repair or with a new controller.") }
        Rectangle {
            width: col.width; height: bars.height + SimpleTheme.px(32); radius: SimpleTheme.px(16)
            color: SimpleTheme.surfaceRaised
            Column {
                id: bars
                x: SimpleTheme.px(24); y: SimpleTheme.px(16); width: parent.width - SimpleTheme.px(48)
                spacing: SimpleTheme.px(10)
                SText { visible: rc.channelCount === 0; text: qsTr("No controller signal yet. Turn on the controller."); size: 24; color: SimpleTheme.textSecondary }
                Repeater {
                    model: rd.count
                    Item {
                        width: bars.width; height: SimpleTheme.px(44)
                        readonly property int v: rd.values[index] !== undefined ? rd.values[index] : 0
                        SText { width: SimpleTheme.px(330); anchors.verticalCenter: parent.verticalCenter; text: rd.nameOf(index); size: 22; elide: Text.ElideRight }
                        Item {
                            id: bar
                            x: SimpleTheme.px(340); width: parent.width - SimpleTheme.px(450); height: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
                            Rectangle { anchors.fill: parent; radius: height / 2; color: SimpleTheme.surfaceControl }
                            Rectangle { visible: parent.parent.v > 0; height: parent.height; radius: height / 2; color: SimpleTheme.brandGreen
                                        width: parent.width * Math.max(0, Math.min(1, (parent.parent.v - 800) / 1400)) }
                            Rectangle { x: parent.width * (700 / 1400); width: SimpleTheme.px(3); height: SimpleTheme.px(28); y: -SimpleTheme.px(6); color: SimpleTheme.textSecondary }
                        }
                        SText { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: v > 0 ? v : "—"; size: 24; bold: true }
                    }
                }
            }
        }
        Row {
            spacing: SimpleTheme.px(12)
            SButton { objectName: "radioCalibrate"; kind: "primary"; text: qsTr("Calibrate sticks"); onClicked: calSheet.open() }
            SButton { objectName: "radioReverse"; text: qsTr("Reverse a channel…"); onClicked: revSheet.open() }
        }
    }

    readonly property var _veh: QGroundControl.multiVehicleManager.activeVehicle
    readonly property int throttleCh: { var f = p("RCMAP_THROTTLE"); return f ? Number(f.rawValue) - 1 : 2 }

    //================================================================== S81 Calibrate sticks
    SimpleRadioCal {
        id: calSheet
        page: rd
        values: rd.values
        count: rd.count
        armed: !!rd._veh && rd._veh.armed
        vehicle: rd._veh
        rcLink: typeof vs !== "undefined" && vs ? vs.rcCal : null
        throttleCh: rd.throttleCh
    }

    //================================================================== S82 Reverse a channel
    // Each stick row shows the channel as the drone reads it: RCn_REVERSED applied, and ArduPilot pitch shown inverted
    // (forward = low PWM is normal there; classic RadioComponentController did the same). So a bar must move right
    // for roll right, pitch forward, throttle up and yaw right, and reversing flips it at once. Roll, pitch and yaw
    // ask once before a change; the company reference value is shown (code review round 5, cut V13).
    function roleOf(ch) {
        var n = ch + 1, r = [["RCMAP_ROLL", "roll"], ["RCMAP_PITCH", "pitch"], ["RCMAP_THROTTLE", "throttle"], ["RCMAP_YAW", "yaw"]]
        for (var i = 0; i < r.length; i++) { var f = p(r[i][0]); if (f && Number(f.rawValue) === n) return r[i][1] }
        return ""
    }
    function shownValue(ch, reversed) {
        var v = rd.values[ch]
        if (!(v > 0)) return 0
        var flip = reversed !== (roleOf(ch) === "pitch" && !!rd._veh && rd._veh.apmFirmware)
        return flip ? 3000 - v : v
    }
    function rightText(role) {
        return role === "roll" ? qsTr("Right = stick right") : role === "pitch" ? qsTr("Right = stick forward")
             : role === "throttle" ? qsTr("Right = stick up") : role === "yaw" ? qsTr("Right = stick right") : ""
    }
    property int confirmCh: -1          // stick channel waiting for "Reverse" / "Normal" to be confirmed
    SSheet {
        id: revSheet
        objectName: "revSheet"
        title: qsTr("Reverse a channel")
        subtitle: qsTr("Move each stick: its bar must move right for right, forward and up. Reverse a channel only when it moves left.")
        designWidth: 900
        closeOnOutside: true
        onVisibleChanged: rd.confirmCh = -1
        Repeater {
            model: rd.count
            Column {
                id: revRow
                width: revSheet.innerWidth
                spacing: SimpleTheme.px(8)
                readonly property var fact: rd.p("RC" + (index + 1) + "_REVERSED")
                readonly property bool on: !!fact && Number(fact.rawValue) === 1
                readonly property bool thr: index === rd.throttleCh
                readonly property string role: rd.roleOf(index)
                readonly property var ref: SimpleReference.loaded && !!rd._veh && rd._veh.apmFirmware && rd._veh.multiRotor
                                           ? SimpleReference.refValue("RC" + (index + 1) + "_REVERSED") : undefined
                readonly property bool refDiffers: ref !== undefined && Number(ref) !== (on ? 1 : 0)
                readonly property int shown: rd.shownValue(index, on)
                visible: !!fact && (rd.values[index] > 0 || on)     // only channels with a signal (or already reversed)
                Item {
                    width: parent.width; height: SimpleTheme.px(72)
                    SText { anchors.verticalCenter: parent.verticalCenter; text: rd.nameOf(index); size: 28; medium: true }
                    Row {
                        anchors.right: tg.left; anchors.rightMargin: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
                        spacing: SimpleTheme.px(8)
                        SStatusChip { visible: revRow.ref !== undefined; level: revRow.refDiffers ? "warn" : "ok"
                                      text: Number(revRow.ref) === 1 ? qsTr("Company: Reversed") : qsTr("Company: Normal") }
                        SStatusChip { visible: revRow.on; text: qsTr("Reversed"); level: "info" }
                    }
                    SToggle {
                        id: tg
                        objectName: "rev_" + (index + 1)
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        checked: revRow.on
                        opacity: enabled ? 1 : 0.4
                        enabled: !(revRow.thr && !revRow.on) && !(rd._veh && rd._veh.armed)
                        onToggled: {
                            if (revRow.role === "roll" || revRow.role === "pitch" || revRow.role === "yaw") rd.confirmCh = index
                            else revRow.fact.rawValue = checked ? 1 : 0
                        }
                    }
                }
                // live bar as the drone reads it (sticks only)
                Item {
                    visible: revRow.role !== ""
                    width: parent.width; height: SimpleTheme.px(40)
                    Item {
                        id: rbar
                        width: parent.width - SimpleTheme.px(300); height: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
                        Rectangle { anchors.fill: parent; radius: height / 2; color: SimpleTheme.surfaceControl }
                        Rectangle { visible: revRow.shown > 0; height: parent.height; radius: height / 2; color: SimpleTheme.brandGreen
                                    width: parent.width * Math.max(0, Math.min(1, (revRow.shown - 800) / 1400)) }
                        Rectangle { x: parent.width / 2; width: SimpleTheme.px(3); height: SimpleTheme.px(28); y: -SimpleTheme.px(6); color: SimpleTheme.textSecondary }
                    }
                    SText { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            text: rd.rightText(revRow.role); size: 22; color: SimpleTheme.textSecondary }
                }
                // inline confirm for roll / pitch / yaw
                Rectangle {
                    visible: rd.confirmCh === index
                    width: parent.width; height: cfCol.height + SimpleTheme.px(32)
                    radius: SimpleTheme.px(16); color: SimpleTheme.tint(SimpleTheme.warn)
                    border.width: SimpleTheme.px(2); border.color: SimpleTheme.warn
                    Column {
                        id: cfCol
                        x: SimpleTheme.px(18); y: SimpleTheme.px(16); width: parent.width - SimpleTheme.px(36)
                        spacing: SimpleTheme.px(12)
                        SText { width: parent.width; wrapMode: Text.WordWrap; size: 24
                                text: (revRow.on ? qsTr("Set %1 back to normal? The drone then turns the other way for this stick. Check the bar before you fly.")
                                                 : qsTr("Reverse %1? The drone then turns the other way for this stick. Check the bar before you fly.")).arg(rd.nameOf(index)) }
                        Row {
                            spacing: SimpleTheme.px(12)
                            SButton { designHeight: 72; textSize: 24; text: qsTr("Cancel"); onClicked: rd.confirmCh = -1 }
                            SButton { objectName: "revConfirm_" + (index + 1); designHeight: 72; textSize: 24; kind: "primary"
                                      text: revRow.on ? qsTr("Normal") : qsTr("Reverse")
                                      enabled_: !(rd._veh && rd._veh.armed)
                                      onClicked: { revRow.fact.rawValue = revRow.on ? 0 : 1; rd.confirmCh = -1 } }
                        }
                    }
                }
            }
        }
        SNotice { level: "warn"; text: qsTr("Do not reverse throttle on the drone side. Fix it on the controller.") }
        SButton { width: revSheet.innerWidth; designHeight: 72; textSize: 26; kind: "primary"; text: qsTr("Done"); onClicked: revSheet.close() }
    }
}

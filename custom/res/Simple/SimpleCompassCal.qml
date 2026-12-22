/****************************************************************************
 * AQGC Simple UI — S20 compass calibration (Figma v1.2 386:59729, bug #41523)
 * Opened from the pre-flight compass Fix (fly screen) and from Vehicle setup › Sensors › Compass. The guide (three
 * steps) is shown first; Start runs the ArduPilot onboard compass calibration (APMSensorsComponentController, its own
 * instance: it listens to the drone only while a calibration runs); the ring shows the drone's progress.
 * 1280 wide modal: steps left (560), ring right (380), info note and buttons at the bottom.
 ****************************************************************************/
import QtQuick 2.12
import QtQuick.Controls 2.4
import QGroundControl 1.0
import QGroundControl.FactSystem 1.0
import QGroundControl.Controllers 1.0
import "."

SSheet {
    id: cc
    designWidth: 1280
    title: qsTr("Calibrate compass")
    subtitle: qsTr("About 1 minute. Do this outdoors, away from cars, metal and power lines.")
    closable: false                      // Figma: Cancel button, no ✕
    locked: phase === "running"          // only Cancel / Stop waiting end a running calibration
    property bool showNote: true         // the "other calibrations" note (not on the Vehicle setup page itself)

    readonly property var  _veh:   QGroundControl.multiVehicleManager.activeVehicle
    readonly property bool _armed: !!_veh && _veh.armed
    readonly property bool _paramsReady: !!_veh && _veh.parameterManager.parametersReady

    // intro | running | ok | failed | cancelled | noanswer
    property string phase: "intro"
    property real   progressValue: 0
    property bool   stalled: false
    property bool   _cancelAsked: false
    property bool   _okSeen: false
    signal finished(bool ok)             // a calibration ended (ok = success)

    onOpened: { phase = "intro"; progressValue = 0; stalled = false }
    onClosed: { if (phase === "running" && ctlLoader.fpc) ctlLoader.fpc.abortCalibration(); phase = "intro" }

    function start() {
        if (!ctlLoader.fpc || _armed) return
        _cancelAsked = false; _okSeen = false; stalled = false; progressValue = 0; ccStatusLog.clear()
        phase = "running"
        ctlLoader.fpc.calibrateCompass()
    }
    function _ended() {
        if (phase !== "running") return
        var ok = _okSeen || progressValue >= 1
        phase = ok ? "ok" : (_cancelAsked ? "cancelled" : "failed")
        if (ok) progressValue = 1
        finished(ok)
    }
    function giveUp() {
        var c = ctlLoader.fpc
        if (c) { if (ccCancelBtn.enabled) { _cancelAsked = true; c.cancelCalibration() } c.abortCalibration() }
        phase = "noanswer"
        finished(false)
    }

    // the controller drives these items (classic contract): progress value, log lines, button enables
    Item {
        id: ccProgress
        visible: false
        property real value: 0
        onValueChanged: { cc.progressValue = value; cc.stalled = false; if (quietTimer.running) quietTimer.restart() }
    }
    Item {
        id: ccStatusLog
        visible: false
        property string lastLine: ""
        function append(text) { lastLine = String(text); cc.stalled = false; if (quietTimer.running) quietTimer.restart(); return true }
        function clear() { lastLine = "" }
    }
    Item { id: ccNextBtn; visible: false; enabled: false }
    Item { id: ccCancelBtn; visible: false; enabled: false }
    Item { id: ccHelpText; visible: false; property string text: "" }
    Timer { id: quietTimer; interval: 45000; running: cc.phase === "running"; onTriggered: cc.stalled = true }

    // rebuilt for another active drone (round 5 cut V18); only while the sheet is open
    SFactLoader {
        id: ctlLoader
        vehicle: cc._veh
        when: cc.visible
        sourceComponent: Component {
            APMSensorsComponentController {
                statusLog:                  ccStatusLog
                progressBar:                ccProgress
                nextButton:                 ccNextBtn
                cancelButton:               ccCancelBtn
                orientationCalAreaHelpText: ccHelpText
                onResetStatusTextArea: ccStatusLog.clear()
                // every stop re-enables the buttons first, then sets the progress: read it a moment later
                onSetAllCalButtonsEnabled: if (enabled && cc.phase === "running") Qt.callLater(cc._ended)
                onCalibrationComplete: cc._okSeen = true
                Component.onDestruction: if (cc.phase === "running") abortCalibration()
            }
        }
    }

    // ---------------------------------------------------------------- body: steps left, ring right
    Item {
        width: cc.innerWidth
        height: SimpleTheme.px(450)

        Column {
            id: stepsCol
            width: SimpleTheme.px(560)
            spacing: SimpleTheme.px(18)
            Repeater {
                model: [
                    { t: qsTr("Move away from metal"), d: qsTr("Hold the drone at least 2 m from cars and buildings") },
                    { t: qsTr("Rotate the drone slowly"), d: qsTr("Turn it in every direction — nose down, on its side, upside down — until the ring is full") },
                    { t: qsTr("Restart the drone"), d: qsTr("Power off and on when the app says Done") }
                ]
                Rectangle {
                    // step state: 0 = intro (step 1 now), running (step 2 now), ok (step 3 now)
                    readonly property int nowStep: cc.phase === "intro" ? 0 : cc.phase === "ok" ? 2 : 1
                    readonly property bool isNow: index === nowStep
                    readonly property bool isDone: index < nowStep
                    width: stepsCol.width
                    height: Math.max(SimpleTheme.px(96), stepText.height + SimpleTheme.px(36))
                    radius: SimpleTheme.px(12)
                    color: isNow ? SimpleTheme.accentTint : SimpleTheme.surfaceControl
                    border.width: isNow ? SimpleTheme.px(2) : 0
                    border.color: SimpleTheme.brandGreen
                    Rectangle {
                        id: badge
                        width: SimpleTheme.px(48); height: width; radius: width / 2
                        anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(18); anchors.verticalCenter: parent.verticalCenter
                        color: parent.isNow || parent.isDone ? SimpleTheme.brandGreen : SimpleTheme.line
                        SIcon { anchors.centerIn: parent; visible: parent.parent.isDone; name: "check"; size: 28; color: SimpleTheme.textOnAccent }
                        SText { anchors.centerIn: parent; visible: !parent.parent.isDone; text: index + 1; size: 22; bold: true
                                color: parent.parent.isNow ? SimpleTheme.textOnAccent : SimpleTheme.textPrimary }
                    }
                    Column {
                        id: stepText
                        anchors.left: badge.right; anchors.leftMargin: SimpleTheme.px(18)
                        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20)
                        anchors.verticalCenter: parent.verticalCenter
                        SText { width: parent.width; text: modelData.t; size: 28; medium: true; wrapMode: Text.WordWrap }
                        SText { width: parent.width; text: modelData.d; size: 22; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap }
                    }
                }
            }
        }

        // progress ring (Figma: 380 across, 30 px stroke, drone icon and percent inside, status line under it)
        Item {
            id: ringBox
            anchors.left: stepsCol.right; anchors.right: parent.right; anchors.top: parent.top
            height: parent.height
            Canvas {
                id: ring
                width: SimpleTheme.px(380); height: width
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property real value: Math.max(0, Math.min(1, cc.progressValue))
                readonly property color arcColor: cc.phase === "failed" || cc.phase === "noanswer" ? SimpleTheme.danger
                                                 : cc.phase === "cancelled" ? SimpleTheme.textTertiary : SimpleTheme.brandGreen
                onValueChanged: requestPaint()
                onArcColorChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    var c = getContext("2d"), w = SimpleTheme.px(30), r = width / 2 - w / 2
                    c.reset()
                    c.lineWidth = w
                    c.strokeStyle = SimpleTheme.surfaceControl
                    c.beginPath(); c.arc(width / 2, height / 2, r, 0, 2 * Math.PI); c.stroke()
                    if (value > 0) {
                        c.strokeStyle = arcColor
                        c.beginPath(); c.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * value); c.stroke()
                    }
                }
                Column {
                    anchors.centerIn: parent
                    spacing: SimpleTheme.px(8)
                    SIcon { anchors.horizontalCenter: parent.horizontalCenter; name: cc.phase === "ok" ? "check" : "drone"; size: 96
                            color: cc.phase === "ok" ? SimpleTheme.ok : SimpleTheme.textPrimary }
                    SText { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(ring.value * 100) + " %"; size: 44; bold: true
                            visible: cc.phase !== "intro" }
                }
            }
            SText {
                anchors.top: ring.bottom; anchors.topMargin: SimpleTheme.px(18)
                anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: SimpleTheme.px(24)
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; size: 24
                color: cc.phase === "ok" ? SimpleTheme.ok : cc.phase === "intro" || cc.phase === "running" ? SimpleTheme.textPrimary : SimpleTheme.warn
                text: cc.phase === "intro" ? (cc._armed ? qsTr("Turn the motors off first.")
                                            : !cc._paramsReady ? qsTr("Waiting for the drone…") : qsTr("Press Start when you are ready."))
                    : cc.phase === "running" ? (cc.stalled ? qsTr("No answer from the drone for 45 s.") : qsTr("Keep rotating…"))
                    : cc.phase === "ok" ? qsTr("Calibration done. Restart the drone to use it.")
                    : cc.phase === "cancelled" ? qsTr("Calibration cancelled. Nothing was changed.")
                    : cc.phase === "noanswer" ? qsTr("The drone did not answer. Restart the drone before you calibrate again.")
                    : qsTr("Calibration failed. Try again away from metal and wind.")
            }
        }
    }

    // ---------------------------------------------------------------- note and buttons
    Item {
        width: cc.innerWidth
        height: SimpleTheme.px(80)
        Row {
            visible: cc.showNote
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            anchors.right: btnRow.left; anchors.rightMargin: SimpleTheme.px(24)
            spacing: SimpleTheme.px(12)
            SIcon { name: "info"; size: 28; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
            SText { width: parent.width - SimpleTheme.px(40); anchors.verticalCenter: parent.verticalCenter; size: 22; color: SimpleTheme.textSecondary
                    wrapMode: Text.WordWrap; text: qsTr("Other calibrations (accelerometer, radio, ESC) are in Advanced › Vehicle setup.") }
        }
        Row {
            id: btnRow
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            spacing: SimpleTheme.px(16)
            SButton { visible: cc.phase === "running" && cc.stalled; designHeight: 80; text: qsTr("Stop waiting"); objectName: "compassGiveUp"; onClicked: cc.giveUp() }
            SButton { visible: cc.phase === "intro" || cc.phase === "running"; designHeight: 80; kind: "secondary"; text: qsTr("Cancel"); objectName: "compassCancel"
                      enabled_: cc.phase === "intro" || ccCancelBtn.enabled
                      onClicked: { if (cc.phase === "running") { cc._cancelAsked = true; if (ctlLoader.fpc) ctlLoader.fpc.cancelCalibration() } else cc.close() } }
            SButton { visible: cc.phase === "intro"; designHeight: 80; kind: "primary"; text: qsTr("Start"); objectName: "compassStart"
                      enabled_: !cc._armed && !!ctlLoader.fpc; onClicked: cc.start() }
            SButton { visible: cc.phase === "failed" || cc.phase === "cancelled"; designHeight: 80; kind: "primary"; text: qsTr("Try again"); objectName: "compassRetry"
                      enabled_: !cc._armed && !!ctlLoader.fpc; onClicked: cc.start() }
            // the calibration writes its values first: restart only once they are on the drone, never while armed
            SButton { visible: cc.phase === "ok"; designHeight: 80; kind: "primary"
                      readonly property bool saving: !!cc._veh && cc._veh.parameterManager.pendingWrites
                      text: saving ? qsTr("Saving on the drone…") : qsTr("Restart the drone")
                      enabled_: !!cc._veh && !cc._armed && !saving
                      onClicked: { if (saving || !cc._veh || cc._armed) return; cc._veh.rebootVehicle(); cc.close() } }
            SButton { visible: cc.phase !== "intro" && cc.phase !== "running"; designHeight: 80; text: qsTr("Close"); objectName: "compassClose"; onClicked: cc.close() }
        }
    }
}

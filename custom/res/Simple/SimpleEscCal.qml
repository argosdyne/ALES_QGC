/****************************************************************************
 * AQGC Simple UI — S83 Vehicle setup › Power › ESC calibration (Figma 158:42905, 2026-11-18).
 * ArduPilot ESC_CALIBRATION = 3 ("calibrate at next start"), then the user cycles the battery:
 *   0 propellers removed (check) → Start writes ESC_CALIBRATION = 3
 *   1 unplug battery and USB: goes on by itself when the drone link is gone
 *   2 plug the battery in: tone, one beep per cell, one long beep → "I heard the long beep"
 *   3 unplug and start normally: when the drone is back, ESC_CALIBRATION = 0 means done (else it is set back to 0)
 * The sheet lives in the Vehicle setup root (not in the Power page): the page is unloaded while the drone is away.
 * Cancel sets ESC_CALIBRATION back to 0 while the drone is connected; SimpleRoot checks it again at the next connection.
 * Round 4 #7: phase 1 also ends on a link gap (a UDP link keeps the same Vehicle: it is not removed). After a gap on
 * the same Vehicle the cached value is the app's own write, so phase 3 asks the drone for the value first; every app
 * write marks the Vehicle (simpleRoot.escCalWrittenVehicle) so the SimpleRoot guard does not trust the cache either.
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import QGroundControl.FactSystem 1.0
import QGroundControl.Controllers 1.0
import "."

SSheet {
    id: esc
    title: qsTr("ESC calibration")
    subtitle: qsTr("Only after replacing ESCs. Takes about 2 minutes.")
    steps: 3
    designWidth: 1000

    readonly property var  _veh: QGroundControl.multiVehicleManager.activeVehicle
    readonly property bool _ready: !!_veh && _veh.parameterManager.parametersReady
    property int  phase: 0            // 0..3 as above, 4 = done, 5 = did not run
    property bool propsOff: false
    readonly property var fact: factLoader.item ? factLoader.item.fact : null

    step: phase <= 0 ? 0 : phase <= 2 ? 1 : 2
    onAboutToShow: { phase = 0; propsOff = false; _startConfirmed = false; _startLost = false; _awaitBoot = false; _awaitResend = false }
    // the drone sent ESC_CALIBRATION = 3 back after Start: only then can a 0 after the restart mean "done"
    // (a lost write also reads 0; code review 8 #13)
    property bool _startConfirmed: false
    // Cancel / close in phases 1-3: set it back to 0 when possible, but keep it pending (SimpleRoot escCalGuard): only a
    // value the drone reports after a new connection clears it (code review 2026-12-04). Warn that the next start may calibrate.
    onClosed: {
        if (phase >= 1 && phase <= 3) {
            if (fact && esc._veh && !esc._veh.vehicleLinkManager.communicationLost && Number(fact.rawValue) !== 0) {
                simpleRoot.escCalWrittenVehicle = esc._veh
                fact.rawValue = 0
            }
            simpleRoot.showToast(qsTr("ESC calibration may still be on: keep the propellers off at the next start."), { urgent: true })
        }
        if (phase === 4) simpleRoot.escCalMarkPending(false)
        phase = 0
    }
    readonly property bool _running: visible && phase >= 1 && phase <= 3
    on_RunningChanged: simpleRoot.escCalSheetRunning = _running
    Component.onDestruction: simpleRoot.escCalSheetRunning = false

    SFactLoader {
        id: factLoader
        vehicle: esc._veh           // not tied to visible: onClosed still needs the fact; rebuilt for another drone (round 5 cut V18)
        sourceComponent: Item {
            FactPanelController { id: fpc }
            readonly property var fact: fpc.parameterExists(-1, "ESC_CALIBRATION") ? fpc.getParameterFact(-1, "ESC_CALIBRATION", false) : null
            function refresh() { fpc.refreshParameter(-1, "ESC_CALIBRATION") }
        }
    }
    readonly property bool _linkLost: !!_veh && _veh.vehicleLinkManager.communicationLost
    property bool _awaitRead: false     // phase 3: asked the drone for the value, waiting for its answer
    // Reviews 2026-12-11 (29)-(31): a Start write (3) still waiting when the link goes is cancelled at once, so its retries
    // can neither reach a restarted drone (it would store 3 again: calibration at the next start, phase 3 reads 3) nor end
    // in "Parameter write failed" while the drone is unplugged. When the link is back, the drone's boot clock tells a
    // restart from a radio gap: no restart = the drone never got the Start, so it is asked for the value and sent again.
    property bool   _startLost: false   // a waiting Start was cancelled at a link loss
    property int    _restartsAtLoss: -1 // Vehicle.onboardRestartCount when the link went (-1: no boot clock then, unknown)
    property bool   _awaitBoot: false   // link back: waiting for the drone's boot clock
    property bool   _awaitResend: false // no restart: waiting for the value before sending the Start again
    function _dropStaleStart() {
        if (esc._veh && esc._veh.parameterManager.parameterWritePending(-1, "ESC_CALIBRATION")) {
            esc._veh.parameterManager.cancelPendingWrite(-1, "ESC_CALIBRATION")
            return true
        }
        return false
    }
    Connections {
        target: esc
        function on_VehChanged() {
            if (!esc._veh && esc.phase === 1) esc.phase = 2
            esc._startLost = false; esc._awaitBoot = false; esc._awaitResend = false
        }
        function on_LinkLostChanged() {
            if (esc._linkLost) {
                // a second loss while the Start is still lost (resend not yet confirmed) keeps the first loss's clocks (review (32) #2)
                if (esc.phase >= 1 && esc.phase <= 3 && esc._dropStaleStart() && !esc._startLost) {
                    esc._startLost = true
                    esc._restartsAtLoss = esc._veh.onboardBootTimeMs > 0 ? esc._veh.onboardRestartCount : -1
                }
                esc._awaitBoot = false; esc._awaitResend = false
                if (esc.phase === 1) esc.phase = 2        // UDP: the Vehicle stays, the link goes quiet
            } else {
                if (esc._startLost) esc._awaitBoot = true
                if (esc._ready && esc.phase === 3) Qt.callLater(esc.checkDone)
            }
        }
        function on_ReadyChanged() {
            if (esc._ready && esc.phase === 3) Qt.callLater(esc.checkDone)
        }
    }
    Connections {
        target: esc._awaitBoot ? esc._veh : null
        function onOnboardBootTimeMsChanged(bootMs) {
            esc._awaitBoot = false
            // Not restarted only if the drone's boot clock ran on for the whole gap (reviews (32) #1, (33)): the core counts a
            // restart when the clock is behind the last one plus the time passed, measured on a monotonic clock.
            // (The first ATTITUDE after the gap has just updated the count: Vehicle emits the count before the boot clock.)
            const notRestarted = esc._restartsAtLoss >= 0 && esc._veh.onboardRestartCount === esc._restartsAtLoss
            if (!notRestarted || esc._startConfirmed || esc.phase !== 2) esc._startLost = false
            if (notRestarted && !esc._startConfirmed && esc.phase === 2 && esc.fact) {
                // the drone did not restart: back to "unplug", ask for its value, send the Start again if it is not 3
                esc.phase = 1
                esc._awaitResend = true
                factLoader.item.refresh()
            }
        }
    }
    Connections {
        target: esc.fact
        function onVehicleUpdated(value) {
            if (esc.phase >= 1 && esc.phase <= 2 && Number(value) === 3) { esc._startConfirmed = true; esc._startLost = false }
            if (esc._awaitResend) {
                esc._awaitResend = false
                if (esc.phase === 1 && Number(value) !== 3) { simpleRoot.escCalWrittenVehicle = esc._veh; esc.fact.rawValue = 3 }
                return
            }
            if (!esc._awaitRead || esc.phase !== 3) return
            esc._awaitRead = false
            esc._decide(Number(value))
        }
    }
    function checkDone() {
        if (!fact || _linkLost) return
        if (_veh === simpleRoot.escCalWrittenVehicle) {
            // same Vehicle as the Start write: its cached 3 is ours, ask the drone (answer → onVehicleUpdated)
            _awaitRead = true
            _dropStaleStart()               // a Start write still waiting is not the drone's value
            factLoader.item.refresh()
            return
        }
        _decide(Number(fact.rawValue))      // a new connection: the value was just downloaded from the drone
    }
    function _decide(v) {
        if (v === 0) phase = _startConfirmed ? 4 : 5
        else { simpleRoot.escCalWrittenVehicle = _veh; fact.rawValue = 0; phase = 5 }
    }

    Repeater {
        model: [
            { n: 1, t: qsTr("Propellers removed"),         s: esc.propsOff ? qsTr("Confirmed") : qsTr("Tap to confirm. All propellers must be off.") },
            { n: 2, t: qsTr("Unplug the battery and USB"), s: qsTr("The drone turns off. Wait 5 seconds.") },
            { n: 3, t: qsTr("Plug the battery in again"),  s: qsTr("You hear a tone, then one beep per cell, then one long beep.") },
            { n: 4, t: qsTr("Unplug and start normally"),  s: qsTr("The app shows “ESC calibration done” after the restart.") }
        ]
        Rectangle {
            readonly property bool cur: esc.phase === index || (index === 0 && esc.phase === 0)
            readonly property bool done: esc.phase > index || (index === 0 && esc.propsOff)
            width: esc.innerWidth; height: Math.max(SimpleTheme.px(80), txt.height + SimpleTheme.px(32)); radius: SimpleTheme.px(16)
            color: cur ? SimpleTheme.surfaceControl : "transparent"
            Rectangle {
                id: num
                x: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter
                width: SimpleTheme.px(48); height: width; radius: width / 2
                color: parent.done ? SimpleTheme.brandGreen : parent.cur ? SimpleTheme.ok : SimpleTheme.surfaceControl
                SIcon { anchors.centerIn: parent; visible: parent.parent.done; name: "check"; color: SimpleTheme.textOnAccent; size: 30 }
                SText { anchors.centerIn: parent; visible: !parent.parent.done; text: modelData.n; size: 24; bold: true
                        color: parent.parent.cur ? SimpleTheme.bgBase : SimpleTheme.textPrimary }
            }
            Column {
                id: txt
                anchors.left: num.right; anchors.leftMargin: SimpleTheme.px(20); anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20)
                anchors.verticalCenter: parent.verticalCenter
                SText { text: modelData.t; size: 28; medium: true }
                SText { width: parent.width; text: modelData.s; size: 22; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap }
            }
            MouseArea { anchors.fill: parent; enabled: index === 0 && esc.phase === 0; onClicked: esc.propsOff = !esc.propsOff; objectName: "escPropsOff" }
        }
    }
    SNotice { visible: esc.phase === 4; level: "info"; text: qsTr("ESC calibration done.") }
    SNotice { visible: esc.phase === 5; level: "warn"; text: qsTr("The drone did not calibrate the ESCs. The setting is back to off. Try again and keep the battery in until the long beep.") }
    SNotice { visible: esc.phase === 0 && !esc.fact && esc._ready; level: "warn"; text: qsTr("This drone has no ESC calibration setting.") }
    SNotice { visible: esc.phase >= 1 && esc.phase <= 3; level: "danger"; text: qsTr("Keep hands away from the motors while the battery is plugged in.") }
    Row {
        spacing: SimpleTheme.px(12)
        SButton { objectName: "escCancel"; width: (esc.innerWidth - parent.spacing) / 2; designHeight: 72; textSize: 26
                  text: esc.phase >= 4 ? qsTr("Close") : qsTr("Cancel"); onClicked: esc.close() }
        SButton {
            objectName: "escNext"
            width: (esc.innerWidth - parent.spacing) / 2; designHeight: 72; textSize: 26
            kind: esc.phase === 1 || esc.phase === 3 ? "secondary" : "primary"
            enabled_: esc.phase === 0 ? (esc.propsOff && !!esc.fact && !(esc._veh && esc._veh.armed)) : (esc.phase === 2 || esc.phase >= 4)
            text: esc.phase === 0 ? qsTr("Start") : esc.phase === 1 ? (esc._startConfirmed ? qsTr("Waiting for the drone…") : qsTr("Saving on the drone…")) : esc.phase === 2 ? qsTr("I heard the long beep")
                : esc.phase === 3 ? qsTr("Waiting for the drone…") : qsTr("Done")
            onClicked: {
                // phase first: the sheet must count as running before the pending mark, or the SimpleRoot guard starts
                // and sets the 3 back to 0 at once (SITL 2026-12-05)
                if (esc.phase === 0) { esc.phase = 1; simpleRoot.escCalMarkPending(true); simpleRoot.escCalWrittenVehicle = esc._veh; esc.fact.rawValue = 3 }
                else if (esc.phase === 2) { esc.phase = 3; if (esc._ready) Qt.callLater(esc.checkDone) }
                else esc.close()
            }
        }
    }
}

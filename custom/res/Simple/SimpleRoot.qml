/****************************************************************************
 * AQGC Simple UI — root. Loaded by MainRootWindow when Advanced mode is off.
 * Pages: fly (overlay on FlyView) · plan (overlay on PlanView) · settings (full screen)
 * Figma: AQGC-simpler (01 Screens, 02 Flows)
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import QGroundControl.Payload 1.0
import QGroundControl.FactSystem 1.0
import QGroundControl.Controllers 1.0
import Qt.labs.settings 1.0
import "."
import "SimpleToastQueue.js" as ToastQueue

Item {
    id: simpleRoot

    property string page: "fly"
    readonly property var _custom: QGroundControl.corePlugin.settings

    Binding { target: SimpleTheme; property: "scale";     value: Math.min(simpleRoot.width / 1920, simpleRoot.height / 1080) }
    Binding { target: SimpleTheme; property: "textScale"; value: simpleRoot._custom.simpleLargeText.rawValue ? 1.2 : 1.0 }

    SimpleVehicleState { id: vs; vehicle: QGroundControl.multiVehicleManager.activeVehicle }

    // Tuleap #9225: a drone that starts in Stabilize goes to Position Hold on the ground once it has a 3D fix
    // (SimpleAutoPosHold: decided at the first known mode of the connection, code review round 6 #8)
    SimpleAutoPosHold {
        vs: vs
        onSwitched: {
            simpleRoot.showToast(qsTr("Flight mode changed to Position hold (the drone started in Stabilize)."))
        }
    }

    // S83 ESC calibration guard (code review 2026-12-04): ESC_CALIBRATION = 3 makes the next boot with the battery drive
    // every ESC to full throttle. The sheet marks it pending at Start; it is cleared only when a drone that has just
    // connected reports 0 (a PARAM_SET 0 to a drone that is off, or a sheet closed while the drone was away, is not enough).
    // While pending, every new connection reads the value and sets it back to 0. Not while the S83 sheet runs it.
    // Round 4 #7: the cached value of a Vehicle the app wrote to is the app's own write, not what the drone has (a Cancel
    // while the drone was going away, or a link that came back on the same Vehicle without a new parameter download):
    // for that Vehicle the value is asked again, and only a value the drone reports (PARAM_VALUE: a read or the answer to
    // the write) clears the mark.
    Settings { id: escCalGuard; category: "SimpleEscCal"; property bool pending: false }
    property bool escCalSheetRunning: false
    property var  escCalWrittenVehicle: null        // Vehicle whose cached ESC_CALIBRATION is an unconfirmed app write
    function escCalMarkPending(on) { escCalGuard.pending = on; if (!on) escCalWrittenVehicle = null }
    SFactLoader {       // rebuilt for another drone: FactPanelController keeps the drone it was made with (round 5 cut V18)
        vehicle: vs.connected ? vs.vehicle : null
        when: escCalGuard.pending && !simpleRoot.escCalSheetRunning
        sourceComponent: Component {
            Item {
                FactPanelController { id: escFpc }
                readonly property var fact: escFpc.parameterExists(-1, "ESC_CALIBRATION") ? escFpc.getParameterFact(-1, "ESC_CALIBRATION", false) : null
                Component.onCompleted: Qt.callLater(check)
                Connections {
                    target: fact
                    // a value from the drone (read answer or write answer): 0 = off for sure
                    function onVehicleUpdated(value) {
                        if (simpleRoot.escCalSheetRunning) return
                        if (Number(value) === 0) { simpleRoot.escCalMarkPending(false); return }
                        turnOff()
                    }
                }
                function turnOff() {
                    simpleRoot.escCalWrittenVehicle = vs.vehicle
                    fact.rawValue = 0       // stays pending until the drone answers with 0
                    simpleRoot.showToast(qsTr("ESC calibration was still on in the drone: turned off."), { urgent: true })
                }
                function check() {
                    if (simpleRoot.escCalSheetRunning) return      // the S83 sheet owns the value while it runs
                    if (!fact) { simpleRoot.escCalMarkPending(false); return }
                    if (vs.vehicle === simpleRoot.escCalWrittenVehicle) {
                        escFpc.refreshParameter(-1, "ESC_CALIBRATION")      // the answer arrives as vehicleUpdated
                        return
                    }
                    if (Number(fact.rawValue) === 0) { simpleRoot.escCalMarkPending(false); return }   // read at this connection
                    turnOff()
                }
            }
        }
    }
    // S76 "Undo changes in this flight" baseline (code review round 4 #12): taken at the arm event here, not in the
    // Tuning page (the page is created again each time it opens, also in flight, and then took the already changed
    // values as the baseline). Kept per Vehicle; a link that comes back on the same Vehicle keeps it.
    readonly property var tuningNames: ["ATC_RAT_RLL_P", "ATC_RAT_PIT_P", "ATC_RAT_YAW_P", "PSC_POSZ_P", "AUTOTUNE_AGGR", "AUTOTUNE_AXES"]
    property var tuningAtArm: ({ vehicle: null, values: ({}) })
    SFactLoader {       // rebuilt for another drone (round 5 cut V18: arming B ran take() on the deleted drone A)
        vehicle: vs.connected ? vs.vehicle : null
        sourceComponent: Component {
            Item {
                FactPanelController { id: tuneFpc }
                function take() {
                    var s = {}
                    for (var i = 0; i < simpleRoot.tuningNames.length; i++) {
                        var n = simpleRoot.tuningNames[i]
                        if (tuneFpc.parameterExists(-1, n)) s[n] = Number(tuneFpc.getParameterFact(-1, n, false).rawValue)
                    }
                    simpleRoot.tuningAtArm = { vehicle: vs.vehicle, values: s }
                }
                Connections {
                    target: vs.vehicle
                    function onArmedChanged(armed) { if (armed) take() }
                }
                // connected while already flying: the values now are the best baseline there is (once per Vehicle)
                Component.onCompleted: if (vs.vehicle.armed && simpleRoot.tuningAtArm.vehicle !== vs.vehicle) take()
            }
        }
    }
    // Enpulse band change (S22): air unit band, ground unit band, restart air, restart ground, 0.8 s apart. Runs here,
    // not in the Settings page, so leaving the page cannot cut it half-way (code review round 4, cut finding).
    property var  _bandAr: null
    property bool _bandTo24: false
    property int  _bandStep: 0
    readonly property bool enpulseBandChanging: bandSeq.running
    function enpulseBandChange(ar, to24) {
        if (!ar || bandSeq.running) return
        _bandAr = ar; _bandTo24 = to24; _bandStep = 0
        if (to24) ar.enableRemote24G(); else ar.enableRemote58G()
        bandSeq.start()
    }
    Timer {
        id: bandSeq; interval: 800; repeat: true
        onTriggered: {
            var ar = simpleRoot._bandAr
            if (!ar) { stop(); return }
            simpleRoot._bandStep++
            if (simpleRoot._bandStep === 1)      { if (simpleRoot._bandTo24) ar.enable24G(); else ar.enable58G() }
            else if (simpleRoot._bandStep === 2) ar.restartRemoteDevice()
            else                                 { ar.restartDevice(); stop(); simpleRoot._bandAr = null }
        }
    }
    // One toast line for every short notice. Texts take turns (SimpleToastQueue.js): a new one waits until the shown one
    // has been up 3 s, so nothing is replaced before it can be read (review 2026-12-12 of backlog #36).
    // showToast(text, { urgent, key }): urgent = a refused flight command or a propeller warning, shown ahead of the
    // others (an ordinary text on screen gives way at once and gets the next turn), never dropped (review 2026-12-13 #1);
    // key = an FC warning text, reported to SimpleVehicleState only after a full turn on screen (review 2026-12-13 #2;
    // 2nd run #1: one replaced by an urgent text after 50 ms was not read).
    property var  _toastQueue: []
    property real _toastSince: 0
    property var  _toastShown: null                       // the queue item on screen
    function showToast(t, opts) {
        var it = ToastQueue.item({ t: t, urgent: !!opts && !!opts.urgent, key: opts && opts.key ? opts.key : "" })
        if (!restartToast.visible) { _showToastNow(it); return }
        if (ToastQueue.preempts(!!_toastShown && _toastShown.urgent, it) && it.t !== restartToast.text) {
            if (_toastShown && restartToast.text !== _rebootText && Date.now() - _toastSince < ToastQueue.minMs)
                _toastQueue = ToastQueue.requeue(_toastQueue, _toastShown)
            _toastQueue = _toastQueue.filter(function (o) { return o.t !== it.t })
            _showToastNow(it)
            return
        }
        _toastQueue = ToastQueue.add(_toastQueue, restartToast.text, it)
        if (_toastQueue.length > 0) { toastTurnTimer.interval = ToastQueue.waitMs(_toastSince, Date.now()); toastTurnTimer.restart() }
    }
    // the shown text leaves the line: an FC warning that had its full turn counts as read (turnEnded = a turn timer
    // ended it; only the urgent replacement in showToast measures the time)
    function _toastLeaves(turnEnded) {
        if (_toastShown && _toastShown.key !== "" && restartToast.visible && ToastQueue.readAtLeave(turnEnded, _toastSince, Date.now()))
            vs.fcToastShown(_toastShown.key)
    }
    function _showToastNow(x, turnEnded) {
        var it = ToastQueue.item(x)
        _toastLeaves(!!turnEnded)
        // the drone-restarted notice is replaced: show it again when the line is free (MainRootWindow banner rule)
        if (restartToast.visible && _rebootShown && restartToast.text === _rebootText && it.t !== _rebootText) { _rebootShown = false; _rebootPending = true }
        restartToast.text = it.t
        restartToast.visible = true
        _toastShown = it
        _toastSince = Date.now()
        restartToastTimer.interval = ToastQueue.fullMs
        restartToastTimer.restart()
        if (_toastQueue.length > 0) { toastTurnTimer.interval = ToastQueue.minMs; toastTurnTimer.restart() }
    }
    // called by the two turn timers only
    function _nextToast() {
        if (_toastQueue.length === 0) { _toastLeaves(true); restartToast.visible = false; _toastShown = null; return }
        var t = _toastQueue[0]
        _toastQueue = _toastQueue.slice(1)
        _showToastNow(t, true)
    }

    //------------------------------------------------------------------ Navigation
    function showFly() {
        page = "fly"
        mainWindow.showFlyView()
    }
    function showPlan() {
        // Plan editing is locked while flying (state rules C) — the classic plan stays available in Advanced
        page = "plan"
        planWizard.start()
        mainWindow.showPlanView()
    }
    function showSaved() {          // S24 saved missions
        showPlan()
        planWizard.step = "saved"
    }
    function showSettings(category) {
        page = "settings"
        settingsPage.category = category ? category : "general"
    }
    // Advanced › Analyze tools (S61–S63)
    function showAnalyze() { page = "analyze" }
    function showParameters() { page = "params" }      // S60
    function showVehicleSetup(category) { page = "setup"; vehicleSetupCategory = category ? category : "summary" }   // S58
    property string vehicleSetupCategory: "summary"
    function openMenu() { menu.open() }
    function closeMenu() { menu.close() }
    readonly property bool menuOpen: menu.opened

    // A changed value needs a restart (MainRootWindow._showRebootNotice ← core Fact). Replaces the classic message
    // box (Figma S60 / S101 notes, 2026-11-19). vehicle: drone restart (name = parameter) / app restart (name = setting).
    // Returns true = handled (also when the screen shows its own restart notice).
    function showRestartNotice(vehicle, name) {
        if (SimpleTheme.quietRestart || SimpleTheme.ownRestartHints > 0) return true
        // the drone-restarted notice is showing: show it again after this one
        showToast(vehicle ? qsTr("%1 saved. Restart the drone to use the new value.").arg(name)
                          : qsTr("“%1” changes after the app restarts.").arg(name))
        return true
    }

    // Link state messages from the core (link error, failed connect, primary link switched; QGCApplication::showLinkMessage):
    // a toast instead of the classic message box. The top-bar chip and the link-lost banner already show the state.
    // MainRootWindow critical message popup closed with "Additional errors received": show the message list (the
    // classic message indicator it opened is gone; code review 8, cut T3). Returns true = handled.
    // Round 10 backlog #36: it replaced an open fly sheet (RTL / Land slide, tether power-off, emergency stop) and left a
    // running calibration (the page is destroyed with it). While one of those is open the list waits; a short note says
    // that messages are waiting. It opens only on the fly screen, once nothing holds it back there: the app never
    // changes the page for it (review 2026-12-10: leaving the page, or a calibration ending, jumped to the fly screen
    // and closed the calibration result).
    property bool radioCalRunning:  false      // S81 stick calibration sheet open (SimpleRadioCal)
    property bool motorTestRunning: false      // S74 motor test spinning or "test all" running (SimpleSetupMotors)
    readonly property bool _calBusy: (!!setupLoader.item && setupLoader.item.calRunning) || escCalSheetRunning
                                     || radioCalRunning || motorTestRunning
    readonly property bool _flySheetBusy: flyOverlay.sheet !== "" && flyOverlay.sheet !== "chip" && flyOverlay.sheet !== "messages"
    readonly property bool _messagesBlocked: _calBusy || (page === "fly" && _flySheetBusy)
    property bool _messagesPending: false
    readonly property bool _canOpenPending: _messagesPending && page === "fly" && !_calBusy && !_flySheetBusy
    on_CanOpenPendingChanged: if (_canOpenPending) Qt.callLater(_openPendingMessages)
    function _openPendingMessages() {
        if (!_canOpenPending) return
        _messagesPending = false
        var v = QGroundControl.multiVehicleManager.activeVehicle
        if (!v) return
        v.resetAllMessages()
        flyOverlay.openSheet("messages")
    }
    function showMessages() {
        var v = QGroundControl.multiVehicleManager.activeVehicle
        if (!v) { _messagesPending = false; return false }
        if (_messagesBlocked) {
            if (!_messagesPending) showToast(qsTr("More drone messages: they open on the fly screen when you are done here."))
            _messagesPending = true
            return true
        }
        showFly()
        v.resetAllMessages()
        flyOverlay.openSheet("messages")
        return true
    }
    function showLinkMessage(text) {
        flyOverlay.toast(text, "info")
        return true
    }

    // LiDAR critical / auto Start-Stop messages from the YellowScan watchers (MainRootWindow.showLiDARCriticalMessage):
    // red banner on the fly screen, queued (Figma S102). Returns true = handled.
    function showLidarCritical(message) {
        flyOverlay.pushLidarCritical(message)
        return true
    }

    // Advanced mode: no PIN (user 2026-11-16), kept over restarts (CustomPlugin.advancedMode). Figma S44 / 02 Flows E
    // (2026-11-17): Advanced mode keeps the Simple screens and adds the Advanced panel in the menu.
    // purpose: advanced (open the S44 panel) | setup | parameters | analyze | settings — all are Simple screens now
    // (step 8, 2026-11-18: the S44 "Classic alesQGC screens" item is removed; the classic code stays in the app).
    function requestAdvanced(purpose) {
        QGroundControl.corePlugin.advancedMode = true
        if (purpose === "advanced")        { menu.open(); menu.advancedOpen = true }
        else if (purpose === "setup")      showVehicleSetup()
        else if (purpose === "parameters") showParameters()
        else if (purpose === "analyze")    showAnalyze()
        else if (purpose === "settings")   showSettings("flyscreen")
    }

    // Drone restarted / mission cleared (bug #28564): the banner lives on the fly screen; on other pages a toast points
    // there, so the notice is not missed while planning or in Settings (code review 2026-11-21)
    // Shown once when the notice first appears (the monitor also signals "Clearing Mission" etc.); if another toast
    // is showing (e.g. "Restart the drone to use the new value") it follows when that one hides.
    readonly property string _rebootText: qsTr("The drone restarted — check the mission on the fly screen")
    property bool _rebootShown: false
    property bool _rebootPending: false
    // leaving the fly screen while the drone-restarted banner is still up shows the notice again
    onPageChanged: { if (page === "fly") _rebootShown = false; else _rebootToast() }
    function _rebootToast() {
        _rebootPending = false
        var on = vs.present && !!vs.vehicle.missionResetMonitor && vs.vehicle.missionResetMonitor.rebootBannerVisible
        if (!on || _rebootShown || page === "fly") return
        if (restartToast.visible) { _rebootPending = true; return }
        _rebootShown = true
        _showToastNow(_rebootText)
    }
    Connections {
        target: vs.present && vs.vehicle.missionResetMonitor ? vs.vehicle.missionResetMonitor : null
        ignoreUnknownSignals: true
        function onRebootStateChanged() {
            if (!vs.vehicle.missionResetMonitor.rebootBannerVisible) { simpleRoot._rebootShown = false; simpleRoot._rebootPending = false; return }
            simpleRoot._rebootToast()
        }
    }
    Connections {
        target: vs
        function onVehicleChanged() { simpleRoot._rebootShown = false; simpleRoot._rebootPending = false }
    }

    // One drone at a time (user 2026-12-08; several drones = argosALES): the core ignores a second drone's heartbeat
    // and reports it once per system id (CustomOptions::multiVehicleEnabled false). Warning toast, nothing connects.
    Connections {
        target: QGroundControl.multiVehicleManager
        ignoreUnknownSignals: true
        function onVehicleRefused(vehicleId) {
            flyOverlay.toast(qsTr("Another drone (ID %1) not connected: one drone at a time").arg(vehicleId), "warn")
        }
    }

    // Modal popups lie above every page (Overlay.overlay): SSheets of Settings / Vehicle setup and the core message
    // dialogs (showAppMessage) are closed when an alert brings the pilot to the fly screen (round 10 backlog item 5)
    function _closeAlertCovers() {
        try { SimpleAlerts.closeSheets() } catch (e) { console.warn("closeSheets", e) }
        try {
            if (typeof mainWindow !== "undefined" && mainWindow && typeof mainWindow.closeMessageDialogs === "function") mainWindow.closeMessageDialogs()
        } catch (e2) { console.warn("closeMessageDialogs", e2) }
    }

    // Round 10 backlog #36 (user option A): an FC WARNING as a toast (it was only counted on the bell)
    Connections {
        target: vs
        function onFcWarningToast(text) { simpleRoot.showToast(qsTr("Drone: %1 · details in Messages").arg(text), { key: text }) }
    }
    // Same class: a refused tether action (power off, no-power Land / To station, drone association) gave its reason only
    // to the classic message list; the Simple sheets and banners showed nothing
    Connections {
        target: QGroundControl.corePlugin.elistairStationManager
        ignoreUnknownSignals: true
        function onActionRefused(reason) { simpleRoot.showToast(reason, { urgent: true }) }
    }

    // Layer rule 1: critical alerts bring the user back to the fly screen
    Connections {
        target: vs
        function onCriticalChanged() {
            if (!vs.critical) return
            QGroundControl.videoManager.fullScreen = false     // never hide an alert behind full-screen video
            simpleRoot.closeMenu()                             // nor behind the menu (code review round 5 #2)
            if (simpleRoot.page === "plan") planWizard.interrupted = true
            if (simpleRoot.page !== "fly") simpleRoot.showFly()
            // nor behind a modal sheet of another page (round 10 #5); after showFly: closing them can never keep the
            // pilot off the fly screen (review 2026-12-12 high #1)
            simpleRoot._closeAlertCovers()
        }
    }

    // S119: the EasyGripper emergency-stop combo force-disarms whatever page is shown, and both keys' own actions are held
    // back: its countdown ("release to cancel") must be in front of the pilot, so leave full-screen video, close the
    // menu and go back to the fly screen at the first second (code review 7 #3)
    Connections {
        target: typeof joystickManager !== "undefined" ? joystickManager.activeJoystick : null
        ignoreUnknownSignals: true
        function onEmergencyStopComboProgress(secondsLeft) {
            if (secondsLeft <= 0) return
            QGroundControl.videoManager.fullScreen = false
            simpleRoot.closeMenu()
            if (simpleRoot.page === "plan") planWizard.interrupted = true
            if (simpleRoot.page !== "fly") simpleRoot.showFly()
            simpleRoot._closeAlertCovers()                     // the S119 countdown lies under modal sheets (round 10 #5); after showFly (review 2026-12-12 high #1)
        }
    }

    // Tuleap #26536 (Figma S114 note): the settings file was missing, empty or unreadable and came back from its backup
    Timer {
        interval: 3000; running: !!QGroundControl.corePlugin.privacyData && QGroundControl.corePlugin.privacyData.settingsRestored
        onTriggered: {
            simpleRoot.showToast(qsTr("App settings were restored from the backup."))
        }
    }

    Component.onCompleted: {
        // The classic pre-flight checklist popup is gone with the classic fly widgets (2026-11-18); S02 is the
        // checklist. A checklist switched on earlier would block take-off in GuidedActionsController: turn it off.
        var app = QGroundControl.settingsManager.appSettings
        if (app.useChecklist.rawValue) app.useChecklist.rawValue = false
        if (app.enforceChecklist.rawValue) app.enforceChecklist.rawValue = false
        // Settings › Payloads › gimbal speed is an app setting; the payload controllers keep it only in memory
        var gs = Number(_custom.simpleGimbalSpeed.rawValue)
        if (PayloadManager.gremsy)     PayloadManager.gremsy.speedDegPerSec = [35, 70, 105][gs]
        if (PayloadManager.nextvision) PayloadManager.nextvision.speedOffset = [200, 400, 500][gs]
        if (_custom.simpleStartScreen.rawValue === 1) showPlan()
        else showFly()
        // Developer aid (debug builds only): start an ArduCopter mock vehicle with --simple-mock
        if (Qt.application.arguments.indexOf("--simple-mock") !== -1 && typeof QGroundControl.startAPMArduCopterMockLink === "function") {
            QGroundControl.startAPMArduCopterMockLink(false)
        }
    }

    //------------------------------------------------------------------ Pages
    SimpleFlyOverlay {
        id: flyOverlay
        anchors.fill: parent
        visible: simpleRoot.page === "fly" && !QGroundControl.videoManager.fullScreen   // S18: double-tap video = full screen
        vs: vs
    }
    SimplePlanWizard {
        id: planWizard
        anchors.fill: parent
        visible: simpleRoot.page === "plan"
        vs: vs
    }
    SimpleSettings {
        id: settingsPage
        anchors.fill: parent
        visible: simpleRoot.page === "settings"
        vs: vs
    }
    // Advanced mode pages: created only while open (their controllers talk to the drone)
    Loader {
        anchors.fill: parent
        active: simpleRoot.page === "analyze"
        sourceComponent: Component { SimpleAnalyze { } }
    }
    Loader {
        id: setupLoader
        anchors.fill: parent
        active: simpleRoot.page === "setup"
        sourceComponent: Component { SimpleVehicleSetup { category: simpleRoot.vehicleSetupCategory } }
    }
    Loader {
        anchors.fill: parent
        active: simpleRoot.page === "params"
        sourceComponent: Component { SimpleParameters { } }
    }

    //------------------------------------------------------------------ Global layers
    SimpleMenuDrawer {
        id: menu
        anchors.fill: parent
        vs: vs
    }

    // Restart toast (S36 toast style, on every page; Figma S60 / S101 notes, 2026-11-20). Fly screen (v1.2): top centre
    // under the status strip, stacked under the fly S36 toast when that one is up; full-screen video: near the bottom
    // edge; other pages: under the header, where no page has buttons or editing hints. It takes no taps (closes on its timer).
    Rectangle {
        id: restartToast
        property string text: ""
        visible: false
        anchors.horizontalCenter: parent.horizontalCenter
        y: flyOverlay.visible ? flyOverlay.nextToastY
         : simpleRoot.page === "fly" ? parent.height - height - SimpleTheme.px(24)
         : SimpleTheme.px(104 + 16)
        width: Math.min(restartToastText.implicitWidth + SimpleTheme.px(48), parent.width - SimpleTheme.px(80))
        height: SimpleTheme.px(56); radius: SimpleTheme.px(8)
        color: SimpleTheme.surfaceGlass
        border.width: 1; border.color: SimpleTheme.lineSoft
        SText { id: restartToastText; anchors.centerIn: parent; width: Math.min(implicitWidth, restartToast.width - SimpleTheme.px(48))
                elide: Text.ElideRight; text: restartToast.text; size: 22; medium: true
                textFormat: Text.PlainText }        // drone texts (FC warnings) are shown as they are, never as rich text
        Timer { id: restartToastTimer; interval: 6000; onTriggered: simpleRoot._nextToast() }
        Timer { id: toastTurnTimer; onTriggered: if (simpleRoot._toastQueue.length > 0) simpleRoot._nextToast() }
        onVisibleChanged: if (!visible && simpleRoot._rebootPending) simpleRoot._rebootToast()
    }

    // S57 first-start welcome (language & units) — shown once, replaces the classic first-run prompts
    Loader {
        anchors.fill: parent
        active: !QGroundControl.corePlugin.settings.simpleWelcomeShown.rawValue
        sourceComponent: Component { SimpleWelcome { } }
    }
}

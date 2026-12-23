/****************************************************************************
 * AQGC Simple UI — fly screen overlay (Figma S01–S05, S10 basic, S18 rail, S25–S29, S33–S38)
 * Sits on top of the classic FlyView (map, video PiP); the classic widgets are hidden in Simple mode.
 ****************************************************************************/
import QtQuick 2.12
import QtQuick.Shapes 1.12
import QtPositioning 5.12
import QGroundControl 1.0
import "."
import "SimpleLidarQueue.js" as LidarQueue
import "SimpleMissionInfo.js" as MissionInfo
import "SimpleFlyRules.js" as FlyRules

Item {
    id: fly
    property var vs
    readonly property bool toastShown: toastBox.visible     // S36 toast is up (SimpleRoot stacks the restart toast under it)
    readonly property real nextToastY: toastBox.visible ? toastBox.y + toastBox.height + SimpleTheme.px(12) : toastBox.y
    readonly property var  _veh:    vs.vehicle
    readonly property var  _guided: globals.guidedControllerFlyView
    // The mission on the map is the one on the drone (core vehicleMissionConfirmed: false after a failed re-read, while
    // the old route stays on the map; code review round 4 #1). Start mission needs it, as the classic Start Mission does.
    readonly property bool _missionConfirmed: !!_guided && !!_guided._vehicleMissionConfirmed
                                              && !_guided._missionSyncInProgress && !_guided._missionStartBlocked
    // Resume (mission) only for a paused mission: not after a paused return / landing (the return latch), not for a
    // stopped Go here, and only where the classic showContinueMission allows it (mission confirmed, not on its last
    // item, no Go here in progress). Code review max finding 2: Resume flew the mission out again from a paused
    // failsafe return.
    // not while the link is lost: the retried command could still arrive late and pull the drone out of a failsafe
    // return (code review 8 #5)
    // no Resume while missions are off on the tether: a tether Brake looks like a pause (review 2026-12-10 (16))
    readonly property bool _canResume: vs.pausedInMission && vs.hasMission && !vs._returnLatch && !goCard.paused && !vs.tetherMissionBlock
                                       && !!_guided && _guided.showContinueMission && !vs.lost && _droneModeKnown
    readonly property real _W:      width
    readonly property real _H:      height

    // which sheet/panel is open: "" | preflight | takeoff | rtl | land | mode | chip | messages
    //                            | gohere | coords | sethome | altitude (S35, S38)
    property string sheet:      ""
    property string chipKind:   ""

    // S35 map tap menu (not a dimmed sheet: the map stays usable, a new tap moves the pin)
    property var  tapCoord:     QtPositioning.coordinate()
    property var  tapZones:     []
    readonly property var _map: typeof flightView !== "undefined" ? flightView.simpleMap : null
    function closeTapMenu() { tapCoord = QtPositioning.coordinate(); tapZones = [] }
    function openTapMenu(coord) { tapCoord = coord; tapZones = mapControls.zonesShownAt(coord) }
    Connections {
        target: fly._map
        function onSimpleMapClicked(coordinate) {
            if (!vs.present || fly.videoMain || fly.sheet !== "") return
            if (fly.payloadsOpen || fly.cameraOpen) { fly.payloadsOpen = false; fly.cameraOpen = false; return }   // a map tap first closes the panel
            mapControls.tappedZones = []
            fly.openTapMenu(coordinate)
        }
        // S122: a tap on a numbered mission item (classic "Set waypoint"); only while a mission flies or is paused
        function onSimpleWaypointClicked(seq, vehicle) {
            if (vehicle !== fly._veh || fly.videoMain || fly.sheet !== "") return
            fly.openWaypointSheet(seq)
        }
    }
    readonly property bool _canSetWaypoint: vs.state === "flying" && (vs.missionActive || fly._canResume) && !vs.lost && fly._droneModeKnown
    property int waypointSeq: -1
    // a map waypoint (own position, on the flight line): not an ROI or a command without position
    function _isWaypointSeq(seq) {
        var vi = globals.planMasterControllerFlyView ? globals.planMasterControllerFlyView.missionController.visualItems : null
        for (var i = 0; vi && i < vi.count; i++) {
            var it = vi.get(i)
            if (it && it.sequenceNumber === seq) return it.specifiesCoordinate && !it.isStandaloneCoordinate
        }
        return false
    }
    function openWaypointSheet(seq) {
        if (!fly._isWaypointSeq(seq)) return
        if (!fly._canSetWaypoint) {
            fly.toast(fly._droneLinkLost && vs.flying ? qsTr("Link lost")
                      : fly._waitingDroneState ? qsTr("Waiting for the drone's state after the link came back")
                      : vs.flying ? qsTr("Choose a waypoint while the mission flies or is paused")
                                : qsTr("A mission starts with its take-off: use Start mission"))
            return
        }
        if (fly._tetherMissionRefused()) return
        closeTapMenu()
        waypointSeq = seq
        waypointCoord = fly._waypointCoordOf(seq)
        openSheet("waypoint")
        Qt.callLater(fly._showWaypointBelowSheet)
    }
    // the map follows the drone and keeps it near the middle, where the sheet is: pan once so the chosen waypoint shows
    // between the sheet and the telemetry bar (Figma S122; the drone and the waypoint were under the sheet, bug #41528)
    function _showWaypointBelowSheet() {
        if (fly.sheet !== "waypoint" || fly.videoMain || !fly._map || !waypointCoord.isValid) return
        var p = fly._map.fromCoordinate(waypointCoord, false)
        var top = waypointSheet.y + waypointSheet.height + SimpleTheme.px(24)
        var bottom = telemetryBar.y - SimpleTheme.px(24)
        if (!(bottom > top) || (p.y >= top && p.y <= bottom && p.x >= SimpleTheme.px(160) && p.x <= rail.x - SimpleTheme.px(40))) return
        var tx = Math.max(SimpleTheme.px(240), Math.min(rail.x - SimpleTheme.px(120), p.x))
        var ty = (top + bottom) / 2
        // the map would snap back to the drone at the next position update: pause the tracking while the sheet is open
        if (fly._map._disableVehicleTracking !== undefined) {
            fly._map._disableVehicleTracking = true
            fly._waypointPausedTracking = true
        }
        fly._map.center = fly._map.toCoordinate(Qt.point(fly._map.width / 2 + (p.x - tx), fly._map.height / 2 + (p.y - ty)), false)
    }
    property bool _waypointPausedTracking: false
    // a pan restarts the map's 10 s recenter timer, which turns tracking back on: keep it off until the sheet closes
    Connections {
        target: fly._waypointPausedTracking ? fly._map : null
        ignoreUnknownSignals: true
        function on_DisableVehicleTrackingChanged() {
            if (fly._waypointPausedTracking && fly.sheet === "waypoint" && !fly._map._disableVehicleTracking)
                fly._map._disableVehicleTracking = true
        }
    }
    onSheetChanged: {
        if (sheet !== "waypoint" && _waypointPausedTracking) {
            _waypointPausedTracking = false
            if (_map) _map._disableVehicleTracking = false
        }
    }
    // S122: the chosen waypoint is ringed on the map while the sheet is open (Figma S122; bug #41528). A copy, not the
    // item's live coordinate
    property var waypointCoord: QtPositioning.coordinate()
    function _waypointCoordOf(seq) {
        var vi = globals.planMasterControllerFlyView ? globals.planMasterControllerFlyView.missionController.visualItems : null
        for (var i = 0; vi && i < vi.count; i++) {
            var it = vi.get(i)
            if (it && it.sequenceNumber === seq && it.coordinate && it.coordinate.isValid)
                return QtPositioning.coordinate(it.coordinate.latitude, it.coordinate.longitude)
        }
        return QtPositioning.coordinate()
    }
    onVideoMainChanged: if (videoMain) { closeTapMenu(); payloadsOpen = false }

    // short message at the bottom centre (S36: arrived, Go here not sent, choose a new target)
    function setHomeText(result, heightAboveHome, ceiling) {
        if (result === 1)  return qsTr("Home point set")
        if (result === 0)  return qsTr("The drone refused the home point")
        if (result === -1) return qsTr("No answer from the drone · the home point may not have changed")
        if (result === -2) return qsTr("Home point not set: no ground height for this point")
        var t = MissionInfo.overLimitTexts(SimpleTheme.toV(heightAboveHome), SimpleTheme.toV(ceiling))
        var unit = " " + SimpleTheme.vUnit()
        return qsTr("Home point not set: the drone would be %1 above it, over its altitude fence (%2)").arg(t[0] + unit).arg(t[1] + unit)
    }
    // tether profile: every climb (Height +, S38, Go here) is off while the station does not answer or the cable is at
    // its limit (user 2026-12-09, review 2026-12-09 (12)); "" = climbing allowed
    readonly property string _climbBlockText: vs && vs.tethered ? tetherCard.heightUpReason : ""
    readonly property string _tetherLockKind: vs && vs.tethered ? tetherCard.heightUpBlockKind : ""
    // no Go here at all while the lock is on (user 2026-12-09, review (13)): a Go here in progress stops (holds
    // position) when the lock comes on; Continue / Go around are refused on the card
    readonly property string _goHereBlockText: _tetherLockKind === "silent" ? qsTr("Go here is off: the tether station does not answer.")
                                             : _tetherLockKind === "cable" ? qsTr("Go here is off: the tether cable is near its limit.") : ""
    // the cable lock stops it at once; a silent station only after 3 s, as the banner (1-2 s gaps are normal; user
    // 2026-12-10, review (14)); a new Go here / Continue stays refused at once
    readonly property bool _goHereStopNow: _tetherLockKind === "cable" || (_tetherLockKind === "silent" && _stationSilentLong)
    // the drone's mode after a link loss: the core clears "lost" on the first packet, before a heartbeat updates the mode,
    // and a stop sent on a mode from before the outage could replace a failsafe return the drone chose meanwhile
    // (reviews 2026-12-10 (18)-(21)). Rule: the link has been back 1.5 s AND a HEARTBEAT arrived after those 1.5 s
    // (Vehicle.heartbeatSerial counts after the mode update), so heartbeats that waited in a radio queue and arrive
    // together at reconnect do not count. Known limit: HEARTBEAT has no timestamp, so a radio backlog longer than 1.5 s
    // still cannot be told apart. Also for Resume / set waypoint (paused = a mode from the heartbeat).
    readonly property bool _droneLinkLost: !!vs && vs.lost
    readonly property var  _hbVehicle: vs ? vs.vehicle : null
    readonly property int  _hbSerial: _hbVehicle ? _hbVehicle.heartbeatSerial : 0
    property int  _hbSerialAtSettle: -1             // -1 = no outage on this vehicle; else the serial when the link had
                                                    // been back 1.5 s (a heartbeat after it is needed)
    property bool _linkSettled: true
    on_DroneLinkLostChanged: { _linkSettled = false; _hbSerialAtSettle = 0x7fffffff; if (!_droneLinkLost) linkSettleTimer.restart() }
    Timer {
        id: linkSettleTimer; interval: 1500
        onTriggered: if (!fly._droneLinkLost) { fly._hbSerialAtSettle = fly._hbSerial; fly._linkSettled = true }
    }
    on_HbVehicleChanged: { linkSettleTimer.stop(); _hbSerialAtSettle = -1; _linkSettled = true }   // (review (22))
    readonly property bool _droneModeKnown: !_droneLinkLost && (_hbSerialAtSettle < 0 || (_linkSettled && _hbSerial > _hbSerialAtSettle))
    // flying, link back, mode not known yet: Resume / set waypoint say so instead of a wrong reason (review (20));
    // not while the link is still lost (review (21))
    readonly property bool _waitingDroneState: !!vs && vs.flying && !_droneLinkLost && !_droneModeKnown
    readonly property bool _goHereStopApply: _goHereStopNow && _droneModeKnown
    on_GoHereStopApplyChanged: if (_goHereStopApply && goCard.active && !goCard.paused) { goCard.stop(); toast(_goHereBlockText, "danger") }
    // stops the drone where it is: Brake on ArduPilot (no stick input needed; Position Hold sinks with the throttle
    // stick down, user 2026-12-10). Sent once as the mode sheet does: Brake is not in vehicle.flightModes but the APM
    // plugin knows it; pauseVehicle() would retry inside a blocking loop and pop up "Waiting on previous response"
    // (SITL 2026-12-10). Other firmware: pauseVehicle().
    readonly property bool _tetherHoldRetries: !!vs && !!vs.vehicle && vs.vehicle.apmFirmware && vs.vehicle.multiRotor
    function _tetherHold() {
        var v = vs ? vs.vehicle : null
        if (!v || !(_missionStopNow || _followStopNow)) return     // checked again just before sending
        if (_tetherHoldRetries) {
            // a Brake still waiting for its answer is not sent again (it would only fail as a duplicate with the
            // classic "Waiting on previous response" box; review (17))
            if (!v.flightModeCommandPending()) v.flightMode = "Brake"
        } else {
            v.pauseVehicle()        // no Brake on Plane / Rover (review (17)); sent once, no retry (review (18))
        }
    }
    // a Follow already running when the lock comes on (or switched on by RC / gamepad under the lock) ends the same
    // way as a Go here: at once for the cable lock, after 3 s for a silent station (user 2026-12-10, review (15) I5)
    // not while the link is lost: the mode is the last one known, and a late Brake could replace a failsafe return the
    // drone chose meanwhile (review (17), as _canResume)
    readonly property bool _followStopNow: _goHereStopNow && _droneModeKnown && !!vs && !!vs.vehicle && vs.armed && vs.vehicle.flightMode === "Follow"
    function _followStopText() {
        return _tetherLockKind === "silent" ? qsTr("Follow stopped: the tether station does not answer. The drone holds its position.")
             : _tetherLockKind === "cable"  ? qsTr("Follow stopped: the tether cable is near its limit. The drone holds its position.") : ""
    }
    on_FollowStopNowChanged: if (_followStopNow) { _tetherHold(); if (_followStopText() !== "") _announceStop(_followStopText()) }
    // the reason can change while the stop stays on (silent station -> cable limit, review (20))
    // decided after the bindings settle (_followStopNow depends on the kind too; review (21)); no toast without a lock
    on_TetherLockKindChanged: Qt.callLater(function() { if (fly._followStopNow && fly._followStopText() !== "") fly._announceStop(fly._followStopText()) })
    // one toast per entry into the mode and reason: a link that drops and comes back while the drone stays in it does
    // not repeat it (review (18)); another reason (silent station -> cable limit) is shown (review (19)); a real mode
    // change clears it
    property string _announcedStop: ""
    readonly property string _droneMode: vs && vs.vehicle ? vs.vehicle.flightMode : ""
    // cleared only for another mode: a stop handler may have run before this binding updated (review (20))
    on_DroneModeChanged: if (_announcedStop.split("|")[0] !== _droneMode) _announcedStop = ""
    function _announceStop(text) {
        var key = (vs && vs.vehicle ? vs.vehicle.flightMode : "") + "|" + text
        if (_announcedStop === key) return
        _announcedStop = key
        toast(text, "danger")
    }
    // no mission on the tether (SimpleVehicleState.tetherMissionBlock): a tethered drone that gets into a mission mode in
    // flight anyway (RC switch, another GCS, a gamepad without the guard below) is stopped at once (user 2026-12-10).
    // Not AutoRTL: the drone enters it by itself for a failsafe return, and return home stays allowed (review (16), user);
    // the app's own AutoRTL paths (S79, gamepad, H-button exit) are refused before sending; an AutoRTL chosen on the RC
    // flight-mode switch or by another GCS is allowed (user 2026-12-10, review (17); company FLTMODEs have no AutoRTL).
    function _isMissionModeName(n) { return n === "Auto" || (!!vs && !!vs.vehicle && n === vs.vehicle.missionFlightMode) }
    readonly property bool _missionStopNow: !!vs && !!vs.vehicle && vs.flying && _droneModeKnown && !!vs.tetherMissionBlock && _isMissionModeName(vs.vehicle.flightMode)
    on_MissionStopNowChanged: if (_missionStopNow) { _tetherHold(); _announceStop(vs.tetherMissionBlock) }
    // a refused or lost Brake is sent again while the drone stays in the mission / Follow (review (16)); ArduPilot
    // multirotors only (Brake once, pending-checked); other firmware gets one pauseVehicle() (review (18))
    Timer { interval: 1500; repeat: true; running: (fly._missionStopNow || fly._followStopNow) && fly._tetherHoldRetries; onTriggered: fly._tetherHold() }
    // gamepad buttons are refused before anything is sent (core Joystick.blockedFlightModes; user 2026-12-10)
    readonly property var _joystick: typeof joystickManager !== "undefined" ? joystickManager.activeJoystick : null
    readonly property var _joystickBlockedModes: {
        var m = {}
        if (vs && vs.tetherMissionBlock) {
            m["Auto"] = vs.tetherMissionBlock; m["AutoRTL"] = vs.tetherMissionBlock
            if (vs.vehicle && vs.vehicle.missionFlightMode) m[vs.vehicle.missionFlightMode] = vs.tetherMissionBlock
        }
        if (_climbBlockText) m["Follow"] = _climbBlockText
        return m
    }
    // (no restoreMode: not in QtQuick 2.12, the whole overlay then fails to load)
    Binding { target: fly._joystick; property: "blockedFlightModes"; value: fly._joystickBlockedModes }
    // the "station not answering" banner only after 3 s of silence (a 1-2 s gap on a lossy link must not flash it);
    // the climb lock itself is at once
    readonly property bool _stationSilent: !!vs && vs.tethered && vs.flying && !tetherCard.stationAnswering
    property bool _stationSilentLong: false
    on_StationSilentChanged: if (!_stationSilent) _stationSilentLong = false
    Timer { interval: 3000; running: fly._stationSilent && !fly._stationSilentLong; onTriggered: fly._stationSilentLong = true }
    // user 2026-12-09: no mission start / resume / fly-from-waypoint on the tether (SimpleVehicleState.tetherMissionBlock);
    // true = refused, the reason is shown
    function _tetherMissionRefused() {
        var why = vs ? vs.tetherMissionBlock : ""
        if (!why) return false
        toast(why, "danger")
        return true
    }
    function toast(text, level) {
        toastBox.text = text
        toastBox.level = level === undefined ? "info" : level
        toastBox.visible = true
        toastTimer.restart()
    }

    // closing the tether power-off sheet without the slide cancels the station's pending request
    function closeSheet() {
        if (sheet === "tetheroff" && _guided) _guided.cancelTetherPowerOff()
        sheet = ""
    }
    // The menu drawer lies above the fly overlay: close it first, or the sheet's hold / slide goes to the drawer's dim
    // and the knob sits under the menu panel (code review round 5 #2)
    // Nothing that sends to the drone opens while the link is lost, and no Return home over a landing (SimpleFlyRules;
    // round 10 backlog items 3 / 4: banners and rail buttons could open such sheets)
    function openSheet(name) {
        if (_sheetRefused(name)) return
        if (typeof simpleRoot !== "undefined" && simpleRoot && simpleRoot.menuOpen) simpleRoot.closeMenu()
        sheet = name
    }
    function _ruleState() {
        return { lost: !!vs && vs.lost, critical: !!vs && vs.critical, landing: !!vs && vs.landing, state: vs ? vs.state : "",
                 readyToTakeOff: !!vs && vs.readyToTakeOff,
                 showChangeAlt: !!_guided && _guided.showChangeAlt, showGotoLocation: !!_guided && _guided.showGotoLocation }
    }
    // true = refused (the reason is shown); used when a sheet opens and again when it is confirmed
    function _sheetRefused(name) {
        var why = FlyRules.refusal(name, _ruleState())
        if (why === "") return false
        toast(why === "lost" ? qsTr("Link lost") : qsTr("The drone is landing: Return home not sent"), "warn")
        return true
    }

    // S10 Payloads panel (not a dimmed sheet, like the S35 menu)
    property bool payloadsOpen: false
    property bool cameraOpen: false      // S43 camera settings (same place as the Payloads panel; never both)

    // Tether station confirmations (S16 power off in flight, S50 no-power Land / Return to station).
    // The classic confirm dialog lives in the hidden classic widget layer, so Simple shows its own slide sheets.
    readonly property var _st: QGroundControl.corePlugin.elistairStationManager
    property bool tetherRtl: false
    property var  tetherIncident: 0
    Connections {
        target: fly._st
        function onPowerOffConfirmationRequested() { fly.openSheet("tetheroff") }
        function onNoPowerActionRequested(rtl, incident) { fly.tetherRtl = rtl; fly.tetherIncident = incident; fly.openSheet("tethernp") }
        // refusals (Land / To station / power off / confirm drone) went only to the classic system messages
        function onActionRefused(reason) { fly.toast(reason, "danger") }
    }

    // S51: LiDAR start refused (shown for 10 s)
    property string lidarRefusal: ""
    // YellowScan phase 2 watchers (MainRootWindow; #318 / #319): Figma S102 alerts, S103 no response
    readonly property var _lidarAcq:    typeof mainWindow !== "undefined" ? mainWindow.lidarAcquisition : null
    readonly property var _lidarAlerts: typeof mainWindow !== "undefined" ? mainWindow.lidarAlerts : null
    // S102 critical LiDAR messages, shown one at a time. At most 5 are kept (the oldest are dropped: a long flight with a
    // faulty LiDAR piled up "15 more"), and "Dismiss all" clears them (Tuleap bug #28588)
    readonly property int _lidarQueueMax: 5
    property var lidarCriticalQueue: []
    property int lidarCriticalDropped: 0
    // texts already dropped: a repeat is not queued and counted again; a Start rejected is never dropped
    // (SimpleLidarQueue.js, Tuleap bug #28595)
    property var _lidarDroppedTexts: LidarQueue.empty().droppedTexts
    function _isLidarStartRejected(message) {
        return String(message).indexOf(qsTranslate("LiDARAcquisition", "LiDAR: Start rejected")) === 0
    }
    function _setLidarQueue(st) { _lidarDroppedTexts = st.droppedTexts; lidarCriticalDropped = st.dropped; lidarCriticalQueue = st.queue }
    function _lidarQueueState() { return { queue: lidarCriticalQueue, dropped: lidarCriticalDropped, droppedTexts: _lidarDroppedTexts } }
    function pushLidarCritical(message) { _setLidarQueue(LidarQueue.push(_lidarQueueState(), message, _lidarQueueMax, _isLidarStartRejected)) }
    function popLidarCritical()         { _setLidarQueue(LidarQueue.pop(_lidarQueueState())) }
    function clearLidarCritical()       { _setLidarQueue(LidarQueue.empty()) }
    Timer { id: lidarRefusalTimer; interval: 10000; onTriggered: fly.lidarRefusal = "" }

    // Layer rule 1: a critical alert, a lost link (nothing can be sent) or a state change closes the sheets it makes
    // wrong (rules: SimpleFlyRules.js)
    function _closeConfirmSheet() {
        if (FlyRules.closes(fly.sheet, fly._ruleState())) fly.closeSheet()
    }
    Connections {
        target: vs
        function onCriticalChanged() { fly._closeConfirmSheet() }
        function onLostChanged()     { fly._closeConfirmSheet() }
        function onStateChanged()    { fly._closeConfirmSheet() }
        function onLandingChanged()  { fly._closeConfirmSheet() }     // RTL -> landing keeps the state "returning"
        function onReadyToTakeOffChanged() { fly._closeConfirmSheet() }
        function onPresentChanged()  { if (!vs.present) fly.closeTapMenu() }
    }
    Connections {
        target: fly._guided
        ignoreUnknownSignals: true
        function onShowChangeAltChanged()    { fly._closeConfirmSheet() }
        function onShowGotoLocationChanged() { fly._closeConfirmSheet() }
    }

    // Full-screen video hides this overlay with its banners (round 10 backlog item 6): a warning / danger banner that
    // appears ends full screen, and full screen is refused while a danger banner is shown (SimpleFlyRules)
    function _banners() {
        var out = []
        for (var i = 0; i < bannerCol.children.length; i++) {
            var c = bannerCol.children[i]
            if (c && typeof c.appeared === "function") out.push(c)
        }
        return out
    }
    readonly property bool _dangerBannerShown: FlyRules.fullScreenRefused(_banners())
    function _watchBanner(b) { b.appeared.connect(function() { fly._bannerAppeared(b.level) }) }
    function _bannerAppeared(level) {
        if (FlyRules.bannerEndsFullScreen(level) && QGroundControl.videoManager.fullScreen) QGroundControl.videoManager.fullScreen = false
    }
    Component.onCompleted: { var list = _banners(); for (var i = 0; i < list.length; i++) _watchBanner(list[i]) }
    Connections {
        target: QGroundControl.videoManager
        function onFullScreenChanged() {
            if (QGroundControl.videoManager.fullScreen && fly._dangerBannerShown) {
                QGroundControl.videoManager.fullScreen = false
                fly.toast(qsTr("Full screen is off while a danger alert is shown"), "warn")
            }
        }
    }

    function _act(code, data, value, option) {
        if (_guided) _guided.executeAction(code, data === undefined ? null : data, value === undefined ? 0 : value, option === undefined ? false : option)
    }

    //------------------------------------------------------------------ Top bar
    SimpleTopBar {
        id: topBar
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        vs: fly.vs
        canGoBack:          fly.canGoBack
        payloadCount:       payloadPanel.count
        payloadsOpen:       fly.payloadsOpen
        modeOpen:           fly.sheet === "mode"
        onMenuClicked:      simpleRoot.openMenu()
        onBackClicked:      fly.goBack()
        onPayloadsClicked:  { fly.closeTapMenu(); fly.cameraOpen = false; fly.payloadsOpen = !fly.payloadsOpen }
        onStatusClicked:    if (vs.state === "ground" || vs.state === "disconnected") fly.openSheet("preflight")
        onModeClicked:      if (vs.connected) fly.openSheet("mode")
        onChipClicked:      { fly.chipKind = which; fly.openSheet("chip") }
        onMessagesClicked:  if (vs.present) { _veh.resetAllMessages(); fly.openSheet("messages") }
    }

    // v1.2 Back in the status strip: closes what is open over the fly screen, newest first; the video as main view
    // goes back to the map
    readonly property bool canGoBack: payloadsOpen || cameraOpen || (rail.visible && rail.expanded) || tapCoord.isValid
                                      || mapControls.layersOpen || mapControls.tappedZones.length > 0 || videoMain
    function goBack() {
        if (tapCoord.isValid)                       closeTapMenu()
        else if (mapControls.tappedZones.length > 0) mapControls.tappedZones = []
        else if (mapControls.layersOpen)            mapControls.layersOpen = false
        else if (payloadsOpen)                      payloadsOpen = false
        else if (cameraOpen)                        cameraOpen = false
        else if (rail.visible && rail.expanded)    rail.expanded = false     // hidden while S25 / S29 are open
        else if (videoMain && typeof flightView !== "undefined") flightView.simpleShowMap()
    }

    //------------------------------------------------------------------ v1.2 navigation rail + flight actions (state rules)
    SimpleNavRail {
        id: navRail
        anchors.left: parent.left; anchors.top: topBar.bottom; anchors.bottom: parent.bottom
        menuOpen: simpleRoot.menuOpen
        onMenuClicked: simpleRoot.menuOpen ? simpleRoot.closeMenu() : simpleRoot.openMenu()

        // S118 (user 2026-12-04): Simple mode emergency stop while the motors run, top of the flight actions; opens a
        // hold-3-s sheet. Advanced mode has it in More (S78), so no rail button there (rail space).
        SRailButton {
            visible: vs.present && !!_veh && _veh.armed && !QGroundControl.corePlugin.advancedMode
            objectName: "emergencyStopAction"
            kind: "danger"
            enabled_: !vs.lost
            text: qsTr("E-stop"); icon: "power"     // short rail label (100 px wide)
            onClicked: fly.openSheet("estop")
        }
        // ground: one green button "Take off" (arms the motors); green only when ready (S02 safety logic)
        SRailButton {
            visible: vs.present && (vs.state === "ground" || vs.lostOnGround)
            objectName: "takeoffAction"
            kind: vs.readyToTakeOff ? "run" : "action"
            text: qsTr("Take off"); icon: "takeoff"
            onClicked: fly.openSheet(vs.readyToTakeOff ? "takeoff" : "preflight")
        }
        SRailButton {
            visible: vs.present && (vs.state === "ground" || vs.lostOnGround) && vs.hasMission && fly._missionConfirmed
            kind: "action"
            text: qsTr("Start mission"); icon: "play"
            onClicked: if (!fly._tetherMissionRefused()) fly.openSheet(vs.readyToTakeOff ? "mission" : "preflight")
        }
        // S34 (bug #41549): paused = Resume first, for a paused mission and for a paused Go here (the card's Continue)
        SRailButton {
            visible: fly._canResume || (goCard.paused && vs.state === "flying")
            objectName: "resumeAction"
            kind: "run"
            enabled_: !vs.lost
            text: qsTr("Resume"); icon: "play"
            onClicked: goCard.paused ? goCard.resume()
                                     : (!fly._tetherMissionRefused() && fly._act(fly._guided.actionContinueMission))
        }
        // S109 (bug #41549): while returning / landing the first button shows that state (filled green, no action);
        // Land now and Pause follow
        SRailButton {
            visible: vs.state === "returning"
            objectName: "returningState"
            kind: "run"
            text: vs.returning ? qsTr("Returning") : qsTr("Landing"); icon: vs.returning ? "home" : "land"
        }
        SRailButton {
            visible: (vs.state === "flying" && !vs.tethered) || vs.lostInFlight
            kind: fly._canResume || goCard.paused ? "action" : "run"     // one filled green button per screen
            enabled_: !vs.lost
            text: qsTr("Return home"); icon: "home"
            onClicked: fly.openSheet("rtl")
        }
        SRailButton {
            visible: vs.state === "flying" || vs.state === "returning" || vs.lostInFlight
            kind: "action"
            enabled_: !vs.lost && !vs.landing
            text: vs.state === "returning" ? qsTr("Land now") : qsTr("Land"); icon: "land"
            onClicked: fly.openSheet("land")
        }
        SRailButton {
            visible: (vs.state === "flying" && !vs.paused && !vs.tethered) || vs.state === "returning" || vs.lostInFlight
            kind: "action"
            enabled_: !vs.lost && _veh && _veh.pauseVehicleSupported && vs.gpsLock >= 3   // QA F6
            text: qsTr("Pause"); icon: "pause"
            onClicked: fly._act(fly._guided.actionPause)
        }
        // S78 Advanced mode: More actions (arm on the ground, emergency stop, speed, set home, raw messages)
        SRailButton {
            visible: vs.present && QGroundControl.corePlugin.advancedMode
            objectName: "moreActions"
            kind: "action"
            current: fly.sheet === "more"           // the open sheet's button is marked (bug #41540)
            text: qsTr("More"); icon: "menu"
            onClicked: fly.sheet === "more" ? fly.closeSheet() : fly.openSheet("more")
        }
    }

    // S11 tether height (Figma S11: right side under the camera panel, 112 px wide)
    Column {
        id: tetherHeightBox
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(16)
        y: rail.y + rail.height + SimpleTheme.px(24)
        // S11 tether: height - / + in 5 m steps (classic change altitude); + is off near the cable limit
        Column {
            id: tetherHeight
            visible: vs.tethered && vs.state === "flying"
            readonly property bool _can: !!fly._guided && fly._guided.showChangeAlt
            readonly property real _alt: fly._veh ? Number(fly._veh.altitudeRelative.rawValue) : NaN
            readonly property real _min: Number(QGroundControl.settingsManager.flyViewSettings.guidedMinimumAltitude.rawValue)
            readonly property real _max: vs.maxAltM          // app maximum or the drone's altitude fence (round 5 #12)
            // off at the cable limit (last known cable) and while the station does not answer (user 2026-12-09)
            readonly property bool _upBlocked: tetherCard.heightUpBlocked
            spacing: SimpleTheme.px(8)
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: SimpleTheme.px(128); height: hcol.height + SimpleTheme.px(24); radius: width / 2
                color: SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.92)
                Column {
                    id: hcol
                    anchors.horizontalCenter: parent.horizontalCenter; y: SimpleTheme.px(12)
                    spacing: SimpleTheme.px(6)
                    SRoundIconButton { designWidth: 104; designHeight: 104; radius: width / 2; icon: "plus"
                        enabled_: tetherHeight._can && !tetherHeight._upBlocked && tetherHeight._alt + 5 <= tetherHeight._max
                        onClicked: fly._act(fly._guided.actionChangeAlt, null, 5) }
                    SText { anchors.horizontalCenter: parent.horizontalCenter; size: 28; bold: true
                            text: isFinite(tetherHeight._alt) ? Math.round(tetherHeight._alt) + " m" : "—" }
                    SRoundIconButton { designWidth: 104; designHeight: 104; radius: width / 2; icon: "minus"
                        enabled_: tetherHeight._can && tetherHeight._alt - 5 >= tetherHeight._min
                        onClicked: fly._act(fly._guided.actionChangeAlt, null, -5) }
                }
            }
            SText { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Height"); size: 24; medium: true }
        }
    }

    //------------------------------------------------------------------ v1.2 camera panel (right, S04 / S04-1)
    SimpleCameraRail {
        id: rail
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(16)
        y: topBar.height + SimpleTheme.px(16)
        maxHeight: parent.height - y - SimpleTheme.px(16)
        settingsHelper: camSheet
        vehicle: fly._veh
        // the battery / link details (S25) and messages (S29) open in the camera panel's place: its edges showed
        // around them (bug #41539)
        visible: vs.present && fly.sheet !== "chip" && fly.sheet !== "messages" && fly.sheet !== "telemetry"
        blocked: fly.waitingVideo
        settingsOpen: fly.cameraOpen
        onSettingsClicked: { fly.closeTapMenu(); fly.payloadsOpen = false; fly.cameraOpen = !fly.cameraOpen }
    }

    // S04-1: the video PiP moves left of the camera panel only when the expanded panel reaches down to it; a short
    // panel leaves the PiP at right / bottom 16 (bug #41544: it moved and left an empty strip on the right)
    Binding {
        target: typeof flightView !== "undefined" ? flightView : null
        property: "simplePipRightInset"
        value: rail.visible && rail.expanded && fly.visible && rail.y + rail.height > fly._pipTop - SimpleTheme.px(16)
               ? fly.width - rail.x : 0
    }

    // S10: the Payloads button is in the status strip (v1.2); the panel opens left of the camera panel
    SimplePayloadPanel {
        id: payloadPanel
        visible: fly.payloadsOpen && vs.present
        anchors.right: rail.left; anchors.rightMargin: SimpleTheme.px(16) + fly.sideToolsWidth
        y: topBar.height + SimpleTheme.px(16)
        maxHeight: SimpleTheme.px(796) - y          // above the video PiP (top at 812)
        vs: fly.vs
        onCloseRequested: fly.payloadsOpen = false
        onLidarRefused: { fly.lidarRefusal = reason; lidarRefusalTimer.restart() }
    }
    SimpleCameraSheet {
        id: camSheet
        visible: fly.cameraOpen && vs.present
        anchors.right: rail.left; anchors.rightMargin: SimpleTheme.px(16) + fly.sideToolsWidth
        y: topBar.height + SimpleTheme.px(16)
        maxHeight: SimpleTheme.px(796) - y
        vehicle: fly._veh
        onCloseRequested: fly.cameraOpen = false
    }

    //------------------------------------------------------------------ S78 Advanced: six more values, right of the telemetry bar
    Rectangle {
        id: advValues
        visible: QGroundControl.corePlugin.advancedMode && vs.present && !fly.videoMain
        x: telemetryBar.x + telemetryBar.width + SimpleTheme.px(16)
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(16)
        width: SimpleTheme.px(408); height: SimpleTheme.px(148)
        radius: SimpleTheme.px(12); color: SimpleTheme.surfaceGlass
        border.width: 1; border.color: SimpleTheme.lineSoft
        MouseArea { anchors.fill: parent }      // taps stay off the map (bug #41517)
        readonly property var v: fly._veh
        readonly property var b: v && v.batteries.count > 0 ? v.batteries.get(0) : null
        // a value the drone does not report shows "—", never "NaN V" (checklist class 15)
        function num(x, d, unit) { var n = Number(x); if (!isFinite(n)) return "—"; var t = n.toFixed(d); return (/^-0(\.0+)?$/.test(t) ? t.substring(1) : t) + unit }   // no "-0.0" (bug #41569)
        readonly property var items: !v ? [] : [
            { k: qsTr("V.SPEED"),     t: (function() { var c = SimpleTheme.live(v.climbRate); return isFinite(c.n) ? (c.n >= 0 ? "+" : "") + num(c.n, 1, " " + c.u) : "—" })() },
            { k: qsTr("HEADING"),     t: num(v.heading.rawValue, 0, "°") },
            { k: qsTr("SATS · HDOP"), t: v.gps.count.valueString + " · " + num(v.gps.hdop.rawValue, 1, "") },
            { k: qsTr("BATTERY"),     t: b ? num(b.voltage.rawValue, 1, " V") : "—" },
            { k: qsTr("CURRENT"),     t: b ? num(b.current.rawValue, 1, " A") : "—" },
            { k: qsTr("TO NEXT WP"),  t: isFinite(Number(v.distanceToNextWP.rawValue)) && Number(v.distanceToNextWP.rawValue) > 0 ? SimpleTheme.hText(Number(v.distanceToNextWP.rawValue)) : "—" }
        ]
        Grid {
            anchors.centerIn: parent
            columns: 3; columnSpacing: SimpleTheme.px(14); rowSpacing: SimpleTheme.px(8)
            Repeater {
                model: advValues.items
                Column {
                    width: SimpleTheme.px(122)
                    SText { text: modelData.k; size: 18; medium: true; color: SimpleTheme.textSecondary }
                    SText { text: modelData.t; size: 26; bold: true }
                }
            }
        }
    }

    //------------------------------------------------------------------ Telemetry HUD (v1.2: x = 136, bottom 16)
    STelemetryBar {
        id: telemetryBar
        x: SimpleTheme.px(SimpleTheme.telemetryX)
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(16)
        vehicle: fly._veh
        visible: vs.present && fly.sheet !== "telemetry"
        stale: vs.lost
        tether: vs.tethered ? fly._st : null     // S11: CABLE OUT and TENSION instead of DISTANCE and SPEED
        // S38: tap ALTITUDE in flight (not during a mission, return or landing: classic showChangeAlt)
        // not during a Go here: the altitude change stops the drone while the card still runs, and Stop / Continue then
        // send the old target with its old height (code review 8 #4); cancel the Go here first
        altitudeTappable: vs.state === "flying" && !!fly._guided && fly._guided.showChangeAlt && !goCard.active
        onAltitudeClicked: { fly.closeTapMenu(); fly.openSheet("altitude") }
        // S31: long press = choose the 4 values, kept per product profile (bug #41545)
        profileKey: String(QGroundControl.corePlugin.settings.simpleProductProfile.rawValue)
        onCustomizeRequested: { fly.closeTapMenu(); fly.openSheet("telemetry") }
    }

    //------------------------------------------------------------------ Video main (S18) and waiting for video (S49)
    // Video is the main view after a tap on the PiP (FlyView). Map overlays are hidden then; camera info is shown.
    // video main: zoom column and gimbal angles sit left of the rail; panels opened from the rail go left of them
    // (the S43 camera sheet covered the zoom buttons, Tuleap bug #27681)
    readonly property real sideToolsWidth: zoomBox.visible ? zoomBox.width + SimpleTheme.px(16) : 0
    readonly property bool videoMain:   typeof flightView !== "undefined" && !flightView._mainWindowIsMap
    // top of the video PiP (FlyView: 448 x 252 at right / bottom 16): right-side panels stay above it (bug #41539)
    readonly property real _pipTop: height - SimpleTheme.px(16 + 252)
    readonly property var  _camMgr:     _veh ? _veh.cameraManager : null
    readonly property var  _cam:        _camMgr && _camMgr.cameras.count > 0 ? _camMgr.cameras.get(_camMgr.currentCamera) : null
    readonly property bool _decoding:   QGroundControl.videoManager.decoding
    readonly property bool waitingVideo: videoMain && !_decoding
    property bool noVideoLong: false            // no picture for more than 30 s
    onWaitingVideoChanged: { noVideoLong = false; if (waitingVideo) noVideoTimer.restart(); else noVideoTimer.stop() }
    Timer { id: noVideoTimer; interval: 30000; onTriggered: fly.noVideoLong = true }

    // REC indicator, top centre
    Rectangle {
        visible: fly.videoMain && !!fly._cam && fly._cam.videoStatus === 1
        anchors.horizontalCenter: parent.horizontalCenter
        y: topBar.height + SimpleTheme.px(24)
        height: SimpleTheme.px(52); radius: SimpleTheme.px(12)
        width: recRow.width + SimpleTheme.px(36)
        color: SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.92)
        MouseArea { anchors.fill: parent }      // taps stay off the video (bug #41517)
        Row {
            id: recRow; anchors.centerIn: parent; spacing: SimpleTheme.px(12)
            Rectangle { width: SimpleTheme.px(16); height: width; radius: width / 2; color: SimpleTheme.danger; anchors.verticalCenter: parent.verticalCenter }
            SText { text: qsTr("REC %1").arg(fly._cam ? fly._cam.recordTimeStr : ""); size: 26; bold: true; anchors.verticalCenter: parent.verticalCenter }
            SText { visible: !!fly._cam && fly._cam.storageFreeStr !== ""; text: qsTr("%1 left").arg(fly._cam ? fly._cam.storageFreeStr : "")
                    size: 22; color: SimpleTheme.textSecondary; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    // Zoom (only for zoom cameras): hold + / − to zoom, tap the factor to step 1× → 2× → 5× → 10×
    Rectangle {
        id: zoomBox
        visible: fly.videoMain && !!fly._cam && fly._cam.hasZoom
        anchors.right: rail.left; anchors.rightMargin: SimpleTheme.px(16)
        y: rail.y + SimpleTheme.px(64)
        width: SimpleTheme.px(120); height: zoomCol.height + SimpleTheme.px(28)
        radius: width / 2
        color: SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.92)
        border.width: SimpleTheme.px(2); border.color: SimpleTheme.line
        Column {
            id: zoomCol; anchors.horizontalCenter: parent.horizontalCenter; y: SimpleTheme.px(14); spacing: SimpleTheme.px(10)
            SRoundIconButton { designWidth: 88; designHeight: 88; radius: width / 2; icon: "plus"
                MouseArea { anchors.fill: parent; onPressed: fly._cam.startZoom(1); onReleased: fly._cam.stopZoom(); onCanceled: fly._cam.stopZoom() } }
            SText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: fly._cam ? Number(fly._cam.zoomLevel).toFixed(1) + "×" : ""; size: 26; bold: true
                MouseArea {
                    anchors.fill: parent; anchors.margins: -SimpleTheme.px(16)
                    onClicked: {
                        var steps = [1, 2, 5, 10], z = Number(fly._cam.zoomLevel), next = 1
                        for (var i = 0; i < steps.length; i++) if (steps[i] > z + 0.05) { next = steps[i]; break }
                        fly._cam.zoomLevel = next
                    }
                }
            }
            SRoundIconButton { designWidth: 88; designHeight: 88; radius: width / 2; icon: "minus"
                MouseArea { anchors.fill: parent; onPressed: fly._cam.startZoom(-1); onReleased: fly._cam.stopZoom(); onCanceled: fly._cam.stopZoom() } }
            SText { anchors.horizontalCenter: parent.horizontalCenter; text: qsTr("Zoom"); size: 20; color: SimpleTheme.textSecondary }
        }
    }

    // Heading, attitude and gimbal angles on one card right of the telemetry bar (Figma v1.2 S18 / S49, bug #41567):
    // direction sense when only the video (or the waiting screen) is visible
    Rectangle {
        id: dialCard
        objectName: "dialCard"
        visible: fly.videoMain && vs.present
        x: telemetryBar.x + telemetryBar.width + SimpleTheme.px(16)
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(17)
        width: dialRow.width + SimpleTheme.px(24); height: dialRow.height + SimpleTheme.px(24)
        radius: SimpleTheme.px(16)
        color: SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.92)
        border.width: 1; border.color: SimpleTheme.lineSoft
        MouseArea { anchors.fill: parent }      // taps stay off the video (bug #41517)
        Row {
            id: dialRow
            anchors.centerIn: parent
            spacing: SimpleTheme.px(16)
            SCompass  { heading: fly._veh ? Number(fly._veh.heading.rawValue) : NaN }
            SAttitude { designSize: 200; roll: fly._veh ? Number(fly._veh.roll.rawValue) : NaN; pitch: fly._veh ? Number(fly._veh.pitch.rawValue) : NaN }
            Column {
                objectName: "gimbalAngles"
                visible: !!fly._veh && fly._veh.gimbalData
                anchors.verticalCenter: parent.verticalCenter
                spacing: SimpleTheme.px(4)
                SText { size: 24; bold: true; color: SimpleTheme.textSecondary; text: fly._veh ? qsTr("Pitch %1°").arg(Math.round(fly._veh.gimbalPitch)) : "" }
                SText { size: 24; bold: true; color: SimpleTheme.textSecondary; text: fly._veh ? qsTr("Yaw %1°").arg(Math.round(fly._veh.gimbalYaw)) : "" }
            }
        }
    }

    // S30: map controls left of the PiP, Layers panel, scale bar (hidden while the video is the main view)
    SimpleMapControls {
        id: mapControls
        anchors.fill: parent
        tapMenuEnabled: vs.present
        stackBottom: bannerCol.height > 0 ? bannerCol.y + bannerCol.height : 0     // the zone legend folds under the alert stack (task 44648)
        rightLimit: rail.visible ? rail.x - SimpleTheme.px(16) : parent.width - SimpleTheme.px(16)
        // Figma v1.2 S25 / S26 / S27 / S29: with a status detail or the messages open, the map buttons are hidden like the
        // camera panel (they showed below the panel; user 2026-12-09)
        visible: !fly.videoMain && !fly.payloadsOpen && !fly.cameraOpen && fly.sheet !== "chip" && fly.sheet !== "messages" && fly.sheet !== "telemetry"
                 && typeof flightView !== "undefined"
        map: typeof flightView !== "undefined" ? flightView.simpleMap : null
        vehicle: fly._veh
    }

    // S36: Go here in progress — above the telemetry bar, left of the map controls
    SimpleGoHereCard {
        id: goCard
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(1920 - 1456 + 16)    // left of the video PiP
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(16 + 114 + 16)
        visible: active && vs.present && !fly.videoMain
        map: fly._map
        vehicle: fly._veh
        lost: vs.lost
        blockedText: fly._goHereBlockText
        onBlocked: fly.toast(reason, "danger")
        onChangeTargetRequested: fly.toast(qsTr("Tap the map to choose a new point"))
        onRefused: fly.toast(qsTr("The drone did not accept Go here. It keeps doing what it was doing."), "danger")
        // chime + voice as well (Tuleap bug #36983); silent when Settings › General › Voice alerts is off
        onArrived: {
            fly.toast(qsTr("Arrived — holding position"), "ok"); arrivedClear.restart()
            if (QGroundControl.corePlugin.simpleArrivalAlert) QGroundControl.corePlugin.simpleArrivalAlert(qsTr("Arrived"))
        }
    }
    // Tuleap #25426 (Figma S78 note): the joystick Emergency key gave only a voice message
    Connections {
        target: fly._veh
        ignoreUnknownSignals: true
        // round 10 backlog #0: every emergency stop path reports what the drone did (S118 shows it in the sheet)
        function onEmergencyStopStateChanged(state) {
            if (state === 2) {
                if (fly.sheet === "estop") fly.closeSheet()
                fly.toast(vs.estopText(2), "info")
            } else if (state !== 0 && !(estopSheet.visible && estopSheet.attempted)) {
                fly.toast(vs.estopText(state), "danger")
            }
        }
        // S35 / S78 set home: the drone's answer, or why the core did not send it (code review round 6 #7)
        function onSetHomeResult(result, heightAboveHome, ceiling) { fly.toast(fly.setHomeText(result, heightAboveHome, ceiling), result === 1 ? "ok" : result === -1 ? "warn" : "danger") }
        function onArmedChanged(armed) { if (!armed && fly.sheet === "estop") fly.closeSheet() }
    }
    // S119 EasyGripper emergency-stop combo (Thermal + Zoom In held 5 s, core Joystick): countdown while held
    property int estopComboLeft: -1
    Connections {
        target: typeof joystickManager !== "undefined" ? joystickManager.activeJoystick : null
        ignoreUnknownSignals: true
        function onFlightModeRefused(flightMode, reason) { fly.toast(reason, "danger") }
        function onEmergencyStopComboProgress(secondsLeft) {
            if (secondsLeft > 0) {
                fly.estopComboLeft = secondsLeft
            } else {
                fly.estopComboLeft = -1
                // 0 = sent: the drone's answer comes as Vehicle.emergencyStopState (round 10 backlog #0)
                if (secondsLeft !== 0) fly.toast(qsTr("Emergency stop cancelled"), "info")
            }
        }
    }

    // keep the "Arrived" pin a few seconds, then clear the Go here target from the map
    Timer { id: arrivedClear; interval: 5000; onTriggered: if (fly._map && fly._map.gotoArrivalConfirmed) fly._map.clearGotoProgress() }

    // S11 tether card (left of the camera rail; hidden while the Payloads panel or camera settings are open)
    SimpleTetherCard {
        id: tetherCard
        visible: vs.tethered && vs.present && !fly.payloadsOpen && !fly.cameraOpen
        anchors.right: rail.left; anchors.rightMargin: SimpleTheme.px(16)
        y: topBar.height + SimpleTheme.px(16)
        vs: fly.vs
    }
    // S11 cable reach on the map: dashed circle around the home point (station) with the cable out as radius
    Item {
        id: cableCircle
        anchors.fill: parent
        readonly property var  _home: fly._veh ? fly._veh.homePosition : QtPositioning.coordinate()
        readonly property real _r: fly._st && fly._st.hasMonitoring && fly._st.connected ? Number(fly._st.cableLength) : 0   // no stale reach
        visible: vs.tethered && vs.state !== "ground" && !fly.videoMain && !!fly._map && _home.isValid && _r > 1
        readonly property var _geo: {
            if (!visible) return { x: 0, y: 0, r: 0 }
            var dep = fly._map.center.latitude + fly._map.center.longitude + fly._map.zoomLevel + fly._map.bearing + fly._map.width
            var c = fly._map.fromCoordinate(_home, false)
            var e = fly._map.fromCoordinate(_home.atDistanceAndAzimuth(_r, 90), false)
            return { x: c.x, y: c.y, r: Math.sqrt((e.x - c.x) * (e.x - c.x) + (e.y - c.y) * (e.y - c.y)) }
        }
        Shape {
            anchors.fill: parent
            ShapePath {
                strokeColor: SimpleTheme.info; strokeWidth: SimpleTheme.px(3); fillColor: "transparent"
                strokeStyle: ShapePath.DashLine; dashPattern: [4, 3]
                startX: cableCircle._geo.x + cableCircle._geo.r; startY: cableCircle._geo.y
                PathAngleArc { centerX: cableCircle._geo.x; centerY: cableCircle._geo.y
                               radiusX: cableCircle._geo.r; radiusY: cableCircle._geo.r; startAngle: 0; sweepAngle: 360 }
            }
        }
        SText {
            x: cableCircle._geo.x + cableCircle._geo.r * 0.71 + SimpleTheme.px(8)
            y: cableCircle._geo.y + cableCircle._geo.r * 0.71
            text: qsTr("Cable %1 m").arg(Math.round(cableCircle._r)); size: 24; medium: true
            style: Text.Outline; styleColor: SimpleTheme.bgBase
        }
    }

    // S35: map tap menu
    SimpleMapTapMenu {
        id: tapMenu
        anchors.fill: parent
        visible: fly.tapCoord.isValid && vs.present && !fly.videoMain && fly.sheet === ""
        map: fly._map
        vs: fly.vs
        coordinate: fly.tapCoord
        zones: fly.tapZones
        tetherLockKind: fly._tetherLockKind
        bottomLimit: height - SimpleTheme.px(16 + 114 + 16)
        onCloseRequested: fly.closeTapMenu()
        onGoHereRequested: fly.openSheet("gohere")
        onSetHomeRequested: fly.openSheet("sethome")
        onCoordinatesRequested: fly.openSheet("coords")
        onZoneDetailsRequested: { mapControls.showZonesAt(coordinate); fly.closeTapMenu() }
    }

    // S49: waiting for video / no video (flight controls stay as they are)
    Column {
        id: waitPanel
        visible: fly.waitingVideo
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -SimpleTheme.px(40)
        width: SimpleTheme.px(760)
        spacing: SimpleTheme.px(16)
        property bool help: false
        readonly property bool _camOk: !!fly._cam
        readonly property bool _streaming: QGroundControl.videoManager.streaming
        Canvas {
            id: spinner
            visible: !fly.noVideoLong
            anchors.horizontalCenter: parent.horizontalCenter
            width: SimpleTheme.px(96); height: width
            onPaint: { var g = getContext("2d"); g.reset(); g.lineWidth = SimpleTheme.px(8); g.strokeStyle = SimpleTheme.brandGreen; g.lineCap = "round"
                       g.beginPath(); g.arc(width / 2, height / 2, width / 2 - g.lineWidth, 0, Math.PI * 1.5); g.stroke() }
            RotationAnimation on rotation { running: spinner.visible && waitPanel.visible; from: 0; to: 360; duration: 1100; loops: Animation.Infinite }
        }
        SIcon { visible: fly.noVideoLong; anchors.horizontalCenter: parent.horizontalCenter; name: "video"; size: 72; color: SimpleTheme.textSecondary }
        SText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: fly.noVideoLong ? qsTr("No video — flight is not affected") : qsTr("Waiting for video…"); size: 36; bold: true
        }
        SText {
            width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
            text: fly.noVideoLong ? qsTr("The drone keeps flying normally. Check the camera and the video link, or use the map.")
                                  : qsTr("The camera is starting. This usually takes about 10 seconds.")
        }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: SimpleTheme.px(6)
            Row {
                spacing: SimpleTheme.px(10)
                SIcon { name: waitPanel._camOk ? "check" : "warn"; size: 28; color: waitPanel._camOk ? SimpleTheme.ok : SimpleTheme.warn; anchors.verticalCenter: parent.verticalCenter }
                SText { text: waitPanel._camOk ? qsTr("Camera %1 connected").arg(fly._cam.modelName) : qsTr("Camera not reported by the drone")
                        size: 24; color: waitPanel._camOk ? SimpleTheme.textPrimary : SimpleTheme.warn }
            }
            Row {
                spacing: SimpleTheme.px(10)
                SIcon { name: waitPanel._streaming ? "check" : "warn"; size: 28; color: waitPanel._streaming ? SimpleTheme.ok : SimpleTheme.warn; anchors.verticalCenter: parent.verticalCenter }
                SText { text: waitPanel._streaming ? qsTr("Video link connected · waiting for the first picture") : qsTr("Video link: searching")
                        size: 24; color: waitPanel._streaming ? SimpleTheme.textPrimary : SimpleTheme.warn }
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: SimpleTheme.px(16)
            SButton { kind: fly.noVideoLong ? "primary" : "secondary"; icon: "map"; text: qsTr("Show map instead"); onClicked: flightView.simpleShowMap() }
            SButton { icon: "help"; text: qsTr("Video help"); onClicked: waitPanel.help = !waitPanel.help }
        }
        SText {
            visible: waitPanel.help
            width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
            text: qsTr("1. Camera: powered on and its cable plugged in.  2. Video link: the radio is connected (Settings › Connection).  3. Video address: Settings › Payloads › Camera & gimbal. Error details are in the messages (bell).")
        }
    }

    //------------------------------------------------------------------ Alert stack (Figma v1.2 §8-A, Tuleap task 44648)
    // Top left, right of the navigation rail: the mission strip, then at most two alert rows (danger → warn → info, oldest
    // first within a level), then a "+N alerts" chip for the rest (it opens the messages panel, whose "Active alerts"
    // section lists them). Info rows leave the stack after 8 s (SBanner.expired). The drone stays visible: with "Keep
    // drone in view" the map keeps it at the screen centre, outside the stack (rule 8).
    // The rows are laid out here (not a Column): a Column keeps the declaration order, the stack orders by level.
    Item {
        id: bannerCol
        // the stack stays between the navigation rail and whatever is on the right: the map buttons, the camera panel
        // or an open panel (Payloads, camera settings) (Tuleap bug #28587, bug #41538)
        readonly property real _panelLeft: Math.min(payloadPanel.visible ? payloadPanel.x : parent.width,
                                                    camSheet.visible ? camSheet.x : parent.width,
                                                    rail.visible ? rail.x : parent.width,
                                                    mapControls.visible ? mapControls.controlsLeft : parent.width)
        readonly property real _left: SimpleTheme.px(112 + 24)    // right of the navigation rail
        readonly property real _right: _panelLeft - SimpleTheme.px(16)
        // rows are at most 760 wide (rule §8-A); narrower when a panel leaves less room (at least 320)
        readonly property real bannerWidth: Math.max(SimpleTheme.px(320), Math.min(SimpleTheme.px(760), _right - _left))
        x: _left
        y: topBar.height + SimpleTheme.px(16)
        width: bannerWidth
        readonly property real spacing: SimpleTheme.px(8)
        readonly property int maxRows: 2
        // the alerts not placed in the stack (hidden by priority or expired info): { level, title, detail }
        property var offStack: []
        property int hiddenCount: 0

        function layout() {
            var all = fly._banners()
            var pick = FlyRules.stackPick(all, maxRows)
            var placed = pick.placed
            var off = []
            for (var i = 0; i < all.length; i++) {
                var b = all[i]
                var inStack = placed.indexOf(b) >= 0
                if (b.inStack !== inStack) b.inStack = inStack
                if (b.show && !inStack) off.push({ level: b.level, title: b.title, detail: b.detail, expired: b.expired })
            }
            off.sort(function(a, b) { return FlyRules.alertRank(a.level) - FlyRules.alertRank(b.level) })
            var y = 0
            var seq = [missionResult, missionCard].concat(placed)
            for (i = 0; i < seq.length; i++) {
                if (!seq[i].visible) continue
                seq[i].y = y
                y += seq[i].height + spacing
            }
            hiddenCount = pick.hidden.length
            var titles = []
            for (i = 0; i < pick.hidden.length; i++) titles.push(pick.hidden[i].title)
            moreChip.titles = titles
            moreChip.y = y
            if (moreChip.visible) y += moreChip.height + spacing
            height = y > 0 ? y - spacing : 0
            offStack = off
        }
        function _watch(c) {
            var f = function() { Qt.callLater(bannerCol.layout) }
            c.heightChanged.connect(f)
            c.visibleChanged.connect(f)
            if (typeof c.appeared === "function") {
                c.showChanged.connect(f); c.levelChanged.connect(f); c.expiredChanged.connect(f); c.titleChanged.connect(f)
                c.detailChanged.connect(f); c.hasControlsChanged.connect(f)
            }
        }
        Component.onCompleted: {
            for (var i = 0; i < children.length; i++) if (children[i] !== moreChip) _watch(children[i])
            moreChip.heightChanged.connect(function() { Qt.callLater(bannerCol.layout) })
            Qt.callLater(layout)
        }

        // "+N alerts" (the rows that do not fit): opens the messages panel
        SAlertMoreChip {
            id: moreChip
            objectName: "alertMoreChip"
            count: bannerCol.hiddenCount
            onClicked: if (vs.present) { if (fly._veh) fly._veh.resetAllMessages(); fly.openSheet("messages") }
        }
        // S91 / S92 mission result after landing (replaces the classic "Flight Plan complete" popup)
        // keeps its own size (up to 1000), not the 760 of the alert rows
        SimpleMissionResult { id: missionResult; vs: fly.vs; width: Math.min(SimpleTheme.px(1000), Math.max(SimpleTheme.px(320), bannerCol._right - bannerCol._left))
                              onToast: fly.toast(text); onToastLevel: fly.toast(text, level) }
        // S19 mission strip: pausing is the rail Pause (the strip's Pause button is gone, task 44648 option A)
        SimpleMissionCard {
            id: missionCard
            vs: fly.vs
            onSkipRequested: fly.openWaypointSheet(seq)
        }
        SBanner {
            // in flight only (02 Flows D): on the ground the red status chip is enough and nothing is flying a failsafe
            show: vs.lostInFlight
            level: "danger"; icon: "signal"
            title: qsTr("Signal lost — failsafe active (usually Return home)")
            detail: qsTr("Move closer or raise the controller antenna. Controls return when the signal is back.")
        }
        // S123 / S123b: C2 link weak (in flight only; on the ground the status strip item is enough)
        SBanner {
            objectName: "linkQualityBanner"
            show: (vs.linkWeak || vs.linkVeryWeak) && (vs.armed || vs.flying)
            level: vs.linkVeryWeak ? "danger" : "warn"; icon: "signal"
            // the cause: packet loss when it is part of it (from 6 %), else the controller signal (RC RSSI)
            readonly property string _loss: vs.linkLossPct >= 6 ? qsTr("Packet loss in the last 5 s: %1 %.").arg(Math.round(vs.linkLossPct))
                                          : vs.rssi >= 0 ? qsTr("Controller signal: %1 %.").arg(vs.rssi) : ""
            title: vs.linkVeryWeak ? qsTr("Radio link very weak — may be lost soon") : qsTr("Radio link weak — reduce the distance to the drone")
            detail: [_loss, vs.linkVeryWeak ? qsTr("Bring the drone closer or return home. If the signal is lost, the drone follows its failsafe.")
                                            : qsTr("Point the controller antenna at the drone and do not fly further away.")]
                    .filter(function(t) { return t !== "" }).join(" ")
            actionText: vs.linkVeryWeak && vs.flying && !vs.returning && !vs.landing ? qsTr("Return home") : ""
            onAction: fly.openSheet("rtl")
        }
        // Drone restarted / mission kept or cleared on reboot (ArduPilot MIS_OPTIONS, APMMissionResetMonitor #294).
        // Replaces the classic MissionResetBanner dialog in the Simple UI (Tuleap bug #28564).
        SBanner {
            readonly property var  _m: fly._veh && fly._veh.missionResetMonitor ? fly._veh.missionResetMonitor : null
            readonly property bool _reboot: !!_m && _m.rebootBannerVisible
            show: !!_m && (_m.rebootBannerVisible || _m.bannerVisible)
            key: _reboot ? "reboot" : "mission"
            level: _reboot || (!!_m && _m.bannerIsWarning) ? "warn" : "info"; icon: "warn"
            title: _reboot ? qsTr("The drone restarted — check the mission") : qsTr("Mission on the drone")
            // the title already says the drone restarted: the detail is the mission sentence (kept / cleared), so it is
            // not cut off in a narrow banner (2 lines). Own words: the core texts are not translated (like #28581).
            // showMissionActions = mission kept on restart (MIS_OPTIONS clear bit off).
            detail: !_m ? "" : _m.bannerVisible
                    ? (_m.showMissionActions ? qsTr("The drone keeps its mission after a restart. Check it before starting.")
                                             : qsTr("The drone clears its mission at a restart. Send the mission again before flying."))
                    : (_reboot ? qsTr("Check the mission on the drone again.") : "")
            // The drone's mission is on this screen's map (the classic "Review Mission" is not needed). Vehicle setup ›
            // Mission exists in Advanced mode only and is locked while armed, so "Mission settings" only then.
            readonly property bool _settings: !!_m && _m.showMissionActions && !vs.armed && QGroundControl.corePlugin.advancedMode
            actions: _settings ? [qsTr("Mission settings"), qsTr("OK")] : [qsTr("OK")]
            mainIndex: actions.length - 1
            onActionAt: {
                // decide before dismissing: dismissBanner() turns showMissionActions (and _settings) off at once
                var openSettings = _settings && index === 0
                _m.dismissBanner()
                _m.dismissRebootBanner()
                if (openSettings) simpleRoot.showVehicleSetup("mission")
            }
        }
        // S50 tether power lost (classic SAFE-T no-power rules: failsafe 0 recommend land, 1 warn only, 2 auto land)
        // The active drone changed (or was not known) since the incident: the pilot first confirms that the drone on
        // screen is the one on the tether (classic ElistairStationPanel "Confirm tethered vehicle"; sends nothing).
        SBanner {
            readonly property bool _ask: fly._st && fly._st.noPowerPrompt && !fly._st.noPowerVehicleNeedsConfirmation
            readonly property bool _confirm: !!fly._st && fly._st.noPowerPrompt && fly._st.noPowerVehicleNeedsConfirmation
                                             && !!fly._veh && !fly._veh.vehicleLinkManager.communicationLost
            // only while the drone is up (armed or flying): on the ground S02 / the tether chip already block take-off
            show: !!fly._st && fly._st.noPower && (vs.armed || vs.flying)
            level: "danger"; icon: "tether"
            title: !!fly._st && fly._st.noPowerFailsafe === 2 ? qsTr("Tether power lost — landing on battery")
                                                             : qsTr("Tether power lost — on battery")
            detail: !fly._st ? "" : fly._st.noPowerVehicleNeedsConfirmation
                    ? (_confirm ? qsTr("Is drone %1 the one on this tether? Check it, then confirm. Confirming sends nothing to the drone.").arg(fly._veh.id)
                                : qsTr("The drone on the tether is not connected. Land it with its own controls."))
                  : fly._st.noPowerActionSent ? qsTr("Command sent to the drone. Watch it and keep the area below clear.")
                  : fly._st.noPowerAutoLandFailed ? qsTr("The automatic landing was not sent. Choose Land or To station now.")
                  : fly._st.noPowerFailsafe === 2 ? qsTr("The drone lands by itself. Keep the area below clear.")
                  : fly._st.noPowerFailsafe === 1 ? qsTr("Check the generator and the ground unit. Land if power does not return.")
                  : qsTr("Landing is recommended. Keep the area below clear.")
            actions: _ask ? [qsTr("Land"), qsTr("To station"), qsTr("Continue")]
                   : _confirm ? [qsTr("Yes, this drone"), qsTr("Continue")] : []
            onActionAt: {
                if (_confirm) {
                    if (index === 0) fly._st.associateNoPowerVehicle(fly._st.noPowerIncident, fly._veh)
                    else fly._st.dismissNoPower()
                    return
                }
                if (index === 0) fly._st.requestNoPowerAction(false)
                else if (index === 1) fly._st.requestNoPowerAction(true)
                else fly._st.dismissNoPower()
            }
        }
        // S103 LiDAR not responding (5 s without a status reply; 2 s = "Status delayed" on the card). Only once the
        // LiDAR has answered in this connection: a LiDAR that is not fitted today shows "No response" on its card only.
        SBanner {
            readonly property var _a: fly._lidarAlerts
            show: !!_a && _a.noResponse && _a.lastStatusTime !== ""
            level: "danger"; icon: "lidar"
            title: qsTr("LiDAR not responding — no status for %1 s").arg(_a ? _a.noResponseMs / 1000 : 5)
            detail: !_a || _a.lastKnownState === "" ? qsTr("Acquisition state unknown. Check the LiDAR power and cable.")
                  : qsTr("Acquisition state unknown (last known: %1). Check the LiDAR power and cable.")
                    .arg(_a.lastKnownState === qsTranslate("LiDARAlerts", "REC") ? qsTr("recording") : qsTr("not recording"))
        }
        // S102 LiDAR critical / auto Start-Stop messages, one at a time (queued); hold to stop while recording
        SBanner {
            show: fly.lidarCriticalQueue.length > 0
            level: "danger"; icon: "lidar"
            readonly property string _msg: fly.lidarCriticalQueue.length > 0 ? fly.lidarCriticalQueue[0] : ""
            title: (fly.lidarCriticalQueue.length > 1 ? qsTr("LiDAR critical (%1 more) — %2").arg(fly.lidarCriticalQueue.length - 1).arg(_msg)
                                                      : qsTr("LiDAR critical — %1").arg(_msg))
                   + (fly.lidarCriticalDropped > 0 ? " " + qsTr("(%1 older not shown)").arg(fly.lidarCriticalDropped) : "")
            detail: fly.lidarCriticalQueue.length > 0 ? fly.lidarCriticalQueue[0] : ""
            holdText: !!fly._lidarAcq && fly._lidarAcq.recording ? qsTr("Hold to stop LiDAR") : ""
            actionText: fly.lidarCriticalQueue.length > 1 ? "" : qsTr("OK")
            actions: fly.lidarCriticalQueue.length > 1 ? [qsTr("Dismiss all"), qsTr("OK")] : []
            mainIndex: actions.length - 1
            onHeld: fly._lidarAcq.stop()
            onAction: fly.popLidarCritical()
            onActionAt: { if (index === 0) fly.clearLidarCritical(); else fly.popLidarCritical() }
        }
        // S102 LiDAR warnings (10 s, recording continues)
        SBanner {
            readonly property var _a: fly._lidarAlerts
            show: !!_a && !_a.noResponse && _a.bannerText !== ""
            level: "warn"; icon: "lidar"
            title: qsTr("LiDAR warning")
            detail: _a ? _a.bannerText : ""
            actionText: qsTr("OK")
            onAction: _a.dismissBanner()
        }
        // S51 LiDAR start refused
        SBanner {
            show: fly.lidarRefusal !== ""
            level: "warn"; icon: "lidar"
            title: qsTr("LiDAR can't start recording — %1").arg(fly.lidarRefusal)
            detail: fly.lidarRefusal
            actionText: qsTr("OK")
            onAction: fly.lidarRefusal = ""
        }
        // S11 tether alarms in flight: SAFE-T alarm (tension / station) and cable near the station's length alarm
        SBanner {
            show: vs.tethered && vs.flying && !!fly._st && fly._st.hasMonitoring && fly._st.alarmActive && !fly._st.noPower   // not an alarm left from the last session
            level: "danger"; icon: "tether"
            title: qsTr("Tether alarm — %1").arg(fly._st ? fly._st.alarmSummary : "")
            detail: qsTr("Check the cable and the station. Land if the alarm stays.")
            actionText: qsTr("Land")
            onAction: fly.openSheet("land")
        }
        SBanner {
            show: vs.tethered && vs.flying && isFinite(tetherCard.cableRatio) && tetherCard.cableRatio >= 0.9
            level: "warn"; icon: "tether"
            // while the station is silent the length is the last one received: say so (review 2026-12-09 (12))
            title: tetherCard.stationAnswering
                   ? qsTr("Cable near its limit (%1 of %2 m)").arg(fly._st ? Math.round(fly._st.cableLength) : 0).arg(Math.round(tetherCard.lengthAlarm))
                   : qsTr("Cable near its limit (last %1 of %2 m)").arg(fly._st ? Math.round(fly._st.cableLength) : 0).arg(Math.round(tetherCard.lengthAlarm))
            detail: qsTr("Height + is off. Lower the drone or come closer to the station.")
        }
        // Height + is also off while the station does not answer (user 2026-12-09): say why
        SBanner {
            show: vs.tethered && vs.flying && !tetherCard.stationAnswering && fly._stationSilentLong
            level: "warn"; icon: "tether"
            title: qsTr("Tether station not answering")
            detail: qsTr("Height + is off until the station answers. Lower the drone or land if it does not come back.")
        }
        // S36 obstacle during Go here (classic G-05 stopped / G-06 going around)
        SBanner {
            show: goCard.obstacleStopped && vs.state === "flying"
            level: "warn"; icon: "warn"
            title: qsTr("Obstacle %1 ahead — drone stopped · choose what to do").arg(goCard.hDist(goCard.obstacleM))
            detail: qsTr("Choose what to do. The drone keeps holding until you choose.")
            readonly property var _codes: goCard.obstacleOn ? ["around", "rtl", "hold"] : ["rtl", "hold"]
            actions: goCard.obstacleOn ? [qsTr("Go around"), qsTr("Return home"), qsTr("Hold here")] : [qsTr("Return home"), qsTr("Hold here")]
            onActionAt: {
                var c = _codes[index]
                if (c === "around") goCard.goAround()
                else if (c === "rtl") fly.openSheet("rtl")
                else goCard.stop()
            }
        }
        SBanner {
            show: goCard.obstacleAvoiding && vs.state === "flying"
            level: "info"; icon: "warn"
            title: qsTr("Obstacle %1 ahead — going around it").arg(goCard.hDist(goCard.obstacleM))
            detail: qsTr("The drone finds its own way to the point. Stop on the card holds it in place.")
        }
        // Flight zones (Figma S15): near = orange, inside = red; voice from FlightZoneManager. Only while the drone flies.
        SBanner {
            readonly property var  _z: typeof mainWindow !== "undefined" ? mainWindow.flightZoneManager : null
            readonly property int  _lvl: _z && vs.present && vs.state !== "ground" ? _z.zoneLevel : 0
            readonly property string _kind: !_z ? "" : _z.zoneStatusClass === 1 ? qsTr("Prohibited zone")
                                            : _z.zoneStatusNoEntry ? qsTr("No-entry zone")
                                            : _z.zoneStatusClass === 2 ? qsTr("Authorisation zone")
                                            : _z.zoneStatusClass === 4 ? qsTr("My zone") : qsTr("Flight zone")
            readonly property string _dist: _z ? Math.round(SimpleTheme.toH(_z.zoneDistance))
                                                 + " " + SimpleTheme.hUnit() : ""
            show: _lvl > 0
            key: _kind + "|" + (_z ? _z.zoneStatusName : "")
            level: _lvl === 2 ? "danger" : "warn"; icon: "warn"
            title: _lvl === 2 ? qsTr("Inside: %1").arg(_kind) : qsTr("%1 %2 ahead — turn back or stop").arg(_kind).arg(_dist)
            detail: (_z && _z.zoneStatusName !== "" ? _z.zoneStatusName + " · " : "")
                    + (_lvl === 2 ? qsTr("Leave the zone: return home or fly back out.") : qsTr("Turn back or stop."))
            // nothing can be sent while the link is lost (round 8 #5); not while landing or already returning: a battery
            // failsafe landing must not be turned into a return by a tap (code review 8, cut F4b)
            actionText: _lvl === 2 && !vs.lost && !vs.landing && !vs.returning ? qsTr("Return home") : ""
            onAction: fly.openSheet("rtl")
        }
        // Zone data missing where the drone flies after a failed download (code review 10 #29, Figma S15 note): the
        // app tries again (10 s, then longer); until then zones of this area are neither drawn nor checked.
        // Code review 10 high re-run H4: also with no error, when online zones are used and the drone is outside the
        // downloaded area (the app asks for the drone's area; the banner stays until it is in)
        SBanner {
            readonly property var _z: typeof mainWindow !== "undefined" ? mainWindow.flightZoneManager : null
            show: !!_z && vs.present && vs.state !== "ground" && !vs.zoneDataAirborne
            key: _z ? _z.zoneError : ""
                     && (_z.zoneError !== "" || _z.onlineZonesExpected)
            level: "warn"; icon: "warn"
            title: qsTr("No flight zone data here")
            // the zone error says why (download failed, unreadable file, zones skipped): not always a download
            detail: (_z && _z.zoneError !== "" ? _z.zoneError + " " : qsTr("Zones for this area are being downloaded.") + " ")
                    + qsTr("Zones here are not shown or checked — keep clear of them yourself.")
        }
        // Battery warning (decision 2026-11-15): flying at 30 % or less shows a banner, not only the orange chip.
        // At 20 % or less while the drone is not yet returning, it turns red. Returning has its own banner below.
        SBanner {
            // paused included: a hovering drone still drains the battery (payload test 2026-11-20 #57)
            show: vs.state === "flying" && !isNaN(vs.batteryPct) && vs.batteryPct <= 30
            readonly property real _red: vs.tethered ? 15 : 20
            level: vs.batteryPct <= _red ? "danger" : "warn"; icon: "battery"
            title: vs.tethered ? (vs.batteryPct <= _red ? qsTr("Backup battery very low (%1 %) — land now").arg(Math.round(vs.batteryPct))
                                                        : qsTr("Backup battery low (%1 %)").arg(Math.round(vs.batteryPct)))
                 : vs.batteryPct <= _red ? qsTr("Battery very low (%1 %) — return home now").arg(Math.round(vs.batteryPct))
                                         : qsTr("Battery low (%1 %) — plan to return home").arg(Math.round(vs.batteryPct))
            // minutes as on the top bar (bug #41569)
            detail: vs.tethered ? qsTr("Check the ground power. The backup battery keeps the drone up only for a short time.")
                  : vs.batteryLowDetail()
            actionText: vs.tethered ? qsTr("Land") : qsTr("Return home")
            onAction: fly.openSheet(vs.tethered ? "land" : "rtl")
        }
        // Device storage (Tuleap #26536 / #26657, Figma S114): < 500 MB free (cleared at 1 GB); < 200 MB the flight log
        // is not started. Camera recording goes to the camera's own card and is not affected.
        SBanner {
            readonly property var _pd: QGroundControl.corePlugin.privacyData
            show: !!_pd && _pd.storageLow
            key: _pd && _pd.storageCritical ? "critical" : "low"
            level: "warn"; icon: "warn"
            title: qsTr("Controller storage almost full · %1 MB left").arg(_pd ? Math.max(0, _pd.storageFreeMB) : 0)
            detail: _pd && _pd.storageCritical ? qsTr("The flight log is paused. Delete photos or videos on the controller.")
                                               : qsTr("Delete photos or videos on the controller.")
        }
        SBanner {
            show: vs.state === "returning"
            key: (vs.landing ? "landing|" : "returning|") + vs.recentReason
            level: "warn"; icon: vs.landing ? "land" : "home"
            // the cause in the title (Figma v1.2 S109 / S05, task 44648 §4); the detail keeps what Pause / Land do
            title: vs.landing ? (vs.recentReason !== "" ? qsTr("Landing — cause: %1").arg(vs.recentReason) : qsTr("Landing"))
                 : !isNaN(vs.batteryPct) && vs.batteryPct <= 20 ? qsTr("Battery low (%1 %) — returning home automatically").arg(Math.round(vs.batteryPct))
                 : vs.recentReason !== "" ? qsTr("Returning home — cause: %1").arg(vs.recentReason) : qsTr("Returning home")
            detail: [vs.recentReason !== "" ? qsTr("Drone: %1").arg(vs.recentReason) : "",          // QA F5: why it returns / lands
                     vs.gpsLock < 3 ? (vs.landing ? "" : qsTr("Land lands here."))                         // QA F6: no pause without GPS
                     : vs.landing ? qsTr("Pause stops the drone in place.") : qsTr("Pause stops the drone in place. Land lands here.")]
                    .filter(function(t) { return t !== "" }).join(" · ")
        }
        // Figma v1.2 S34: dark banner, orange border and pause icon, one line, green "Resume mission" (the run button)
        SBanner {
            show: vs.paused
            level: "warn"; icon: "pause"; tinted: false; runAction: true
            title: qsTr("Paused — holding position")
            detail: fly._canResume ? ""
                  : goCard.paused ? qsTr("Go here stopped. Continue or Cancel on the card below.")
                  : fly._droneLinkLost ? qsTr("Link lost")
                  : fly._waitingDroneState ? qsTr("Waiting for the drone's state after the link came back")
                  : qsTr("Use Return home or Land, or change the flight mode.")
            actionText: fly._canResume ? qsTr("Resume mission") : ""
            onAction: if (!fly._tetherMissionRefused()) fly._act(fly._guided.actionContinueMission)
        }
    }

    //------------------------------------------------------------------ S01 connecting card
    SimpleConnectCard {
        anchors.centerIn: parent
        visible: !vs.present
    }

    //------------------------------------------------------------------ Dim + sheets
    Rectangle {
        anchors.fill: parent
        anchors.topMargin: topBar.height
        visible: fly.sheet !== ""
        color: SimpleTheme.dim
        MouseArea { anchors.fill: parent; onClicked: fly.closeSheet() }   // tap outside = close top layer
    }
    // S31 (bug #41545): above the dim (a tap inside must not close it); the bar, camera panel and map buttons are hidden
    // while it is open (Figma v1.2 S31), the slots show the live values
    SimpleTelemetryEditor {
        visible: fly.sheet === "telemetry"
        bar: telemetryBar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(100)
        onDone: fly.closeSheet()
    }

    SimplePreflightSheet {
        visible: fly.sheet === "preflight"
        // v1.2 S02: next to the camera panel, under the status strip
        x: (rail.visible ? rail.x : parent.width) - width - SimpleTheme.px(16)
        y: topBar.height + SimpleTheme.px(16)
        // Figma v1.2 S02: the whole list is shown and covers the video PiP's place, so every check row stays visible
        // (PR #349 review: capped above the PiP the "Flight zones" row was cut). Only the screen bottom limits it.
        maxHeight: fly.height - SimpleTheme.px(16) - y
        vs: fly.vs
        onCloseRequested: fly.closeSheet()
        onTakeoffRequested: fly.openSheet("takeoff")
        onCompassCalRequested: { fly.closeSheet(); compassCal.open() }
    }
    // S20 compass calibration (centred modal over the fly screen, bug #41523)
    SimpleCompassCal { id: compassCal }
    SimpleTakeoffSheet {
        visible: fly.sheet === "takeoff"
        fenceCeilingM: fly.vs.fenceCeilingM
        minTakeoffM: fly.vs.minTakeoffM
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(40)
        onCloseRequested: fly.closeSheet()
        onConfirmed: {
            if (!fly.vs.readyToTakeOff) { fly.openSheet("preflight"); return }      // checked again at the slide
            if (_minAboveMax) return                                                 // PILOT_TKOFF_ALT above the maximum
            fly._act(fly._guided.actionTakeoff, null, safeAltitude); fly.closeSheet()
        }
    }
    SimpleConfirmSheet {
        visible: fly.sheet === "rtl" || fly.sheet === "land" || fly.sheet === "mission"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(40)
        icon:   fly.sheet === "rtl" ? "home" : fly.sheet === "land" ? "land" : "play"
        title:  fly.sheet === "rtl" ? qsTr("Return home") : fly.sheet === "land" ? qsTr("Land here") : qsTr("Start mission")
        detail: fly.sheet === "rtl" ? qsTr("The drone climbs to the return-home altitude, flies back to the home point and lands.")
              : fly.sheet === "land" ? qsTr("The drone descends and lands straight below its current position.")
              : qsTr("The drone takes off and flies the mission on the map. It returns home when the mission ends.")
        note:   fly.sheet === "land" ? qsTr("You can stop it any time with Pause.") : qsTr("You can stop it any time with Pause. Return-home altitude: Settings › Safety")
        // S33 UX note: what the drone will do — climb height, distance, time (bug #41548); hidden while unknown
        stats:  fly.sheet !== "rtl" || !isFinite(fly.vs.rtlSeconds) ? ""
              : qsTr("Return altitude %1 · Distance %2 · About %3 min").arg(SimpleTheme.vText(fly.vs.rtlAltM))
                    .arg(SimpleTheme.hText(fly.vs.homeDistM)).arg(Math.max(1, Math.ceil(fly.vs.rtlSeconds / 60)))
        slideText: fly.sheet === "rtl" ? qsTr("Slide to return home") : fly.sheet === "land" ? qsTr("Slide to land") : qsTr("Slide to start")
        onCloseRequested: fly.closeSheet()
        onConfirmed: {
            if (fly._sheetRefused(fly.sheet)) { fly.closeSheet(); return }     // lost / landing since it opened
            if (fly.sheet === "rtl") {
                fly._act(fly._guided.actionRTL, null, 0, false)    // allowed during the tether lock (user 2026-12-10)
            }
            else if (fly.sheet === "mission") {
                if (!fly.vs.readyToTakeOff) { fly.openSheet("preflight"); return }  // checked again at the slide
                if (fly._tetherMissionRefused()) { fly.closeSheet(); return }
                if (!fly._missionConfirmed) {
                    fly.closeSheet()
                    fly.toast(qsTr("Mission not started: the mission on the drone could not be confirmed. Check the plan and send it again."), "danger")
                    return
                }
                fly._act(fly._guided.actionStartMission)
            }
            else fly._act(fly._guided.actionLand)
            fly.closeSheet()
        }
    }
    SimpleModeSheet {
        visible: fly.sheet === "mode"
        // v1.2 S28: under the flight mode button, right of the navigation rail
        x: SimpleTheme.px(176)
        y: topBar.height + SimpleTheme.px(16)
        vehicle: fly._veh
        autoBlockedText: fly.vs ? fly.vs.tetherMissionBlock : ""
        climbBlockedText: fly._climbBlockText
        linkLost: !!fly.vs && fly.vs.lost
        onBlocked: fly.toast(reason, "danger")
        onCloseRequested: fly.closeSheet()
        onRtlRequested:   fly.openSheet("rtl")       // S79: same slide-to-confirm as Simple
        onLandRequested:  fly.openSheet("land")
        onModeRefused:    fly.toast(qsTr("This drone does not have the %1 flight mode.").arg(title), "danger")
    }
    // S118 Emergency stop (Simple mode): hold 3 s = force disarm (GuidedActionsController actionEmergencyStop, 21196).
    // S120 (round 6 #9): a drone with the parachute on gets "Deploy parachute" first; the sheet is then "Emergency".
    SPanel {
        id: estopSheet
        visible: fly.sheet === "estop"
        readonly property bool chute: chuteCard.on
        // round 10 backlog #0: held here; the sheet stays open and shows the drone's answer until the motors stop
        property bool attempted: false
        readonly property bool waiting: attempted && vs.estopState === 1
        onVisibleChanged: attempted = false
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(68)
        width: SimpleTheme.px(980); height: estopCol.height + SimpleTheme.px(136)
        border.width: SimpleTheme.px(2); border.color: SimpleTheme.danger
        title: chute ? qsTr("Emergency") : qsTr("Emergency stop"); titleIcon: "power"
        titleColor: SimpleTheme.textDanger; titleIconColor: SimpleTheme.textDanger
        onCloseRequested: fly.closeSheet()
        Column {
            id: estopCol
            width: parent.width
            spacing: SimpleTheme.px(16)
            SParachuteCard {
                id: chuteCard
                width: parent.width; height: implicitHeight
                vehicle: fly._veh
                canDeploy: !!fly._veh && fly._veh.armed && vs.flying && !vs.lost
                onDeployed: { fly.closeSheet(); fly.toast(qsTr("Parachute command sent — watch the drone"), "danger") }
            }
            // emergency stop: plain in S118, a red card under the parachute in S120
            Rectangle {
                width: parent.width; height: stopCol.height + (estopSheet.chute ? SimpleTheme.px(44) : 0)
                radius: SimpleTheme.px(16)
                color: estopSheet.chute ? SimpleTheme.tint(SimpleTheme.danger) : "transparent"
                border.width: estopSheet.chute ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.danger
                Column {
                    id: stopCol
                    readonly property real pad: estopSheet.chute ? SimpleTheme.px(28) : 0
                    x: pad; y: estopSheet.chute ? SimpleTheme.px(22) : 0; width: parent.width - 2 * pad
                    spacing: SimpleTheme.px(16)
                    SText { visible: estopSheet.chute; text: qsTr("Emergency stop"); size: 30; medium: true; color: SimpleTheme.textDanger }
                    SText { width: parent.width; wrapMode: Text.WordWrap; size: 24
                            text: qsTr("The motors stop at once — in flight the drone falls. Use it only to prevent a collision or injury.") }
                    Row {
                        spacing: SimpleTheme.px(12)
                        SIcon { name: "info"; size: 28; color: SimpleTheme.textSecondary }
                        SText { width: stopCol.width - SimpleTheme.px(40); wrapMode: Text.WordWrap; size: 20; color: SimpleTheme.textSecondary
                                text: qsTr("Controller: holding Thermal (‖) and Zoom In (+) together for 5 s does the same.") }
                    }
                    SText { objectName: "emergencyStopStatus"
                            visible: estopSheet.attempted && (vs.estopState === 1 || vs.estopState === 3 || vs.estopState === 4)
                            width: parent.width; wrapMode: Text.WordWrap; size: 24; medium: true
                            color: vs.estopState === 1 ? SimpleTheme.warn : SimpleTheme.textDanger
                            text: vs.estopText(vs.estopState) }
                    SHoldButton {
                        objectName: "emergencyStopHold"
                        width: parent.width; designHeight: 88; holdMs: 3000
                        text: estopSheet.attempted ? qsTr("Hold 3 s to try again") : qsTr("Hold 3 s to stop the motors")
                        enabled_: !!fly._veh && fly._veh.armed && !vs.lost && !estopSheet.waiting
                        onActivated: { estopSheet.attempted = true; fly._act(fly._guided.actionEmergencyStop) }
                    }
                }
            }
        }
    }
    // S122 fly from a waypoint: ring on the chosen waypoint (Figma S122; bug #41528)
    Item {
        id: wpRing
        anchors.fill: parent
        visible: fly.sheet === "waypoint" && !fly.videoMain && !!fly._map && fly.waypointCoord.isValid
        readonly property point _p: {
            if (!visible) return Qt.point(-1000, -1000)
            var dep = fly._map.center.latitude + fly._map.center.longitude + fly._map.zoomLevel + fly._map.bearing + fly._map.width + fly._map.height
            return fly._map.fromCoordinate(fly.waypointCoord, false)
        }
        Rectangle {
            width: SimpleTheme.px(64); height: width; radius: width / 2
            x: wpRing._p.x - width / 2; y: wpRing._p.y - height / 2
            color: "transparent"
            border.width: SimpleTheme.px(5); border.color: SimpleTheme.brandGreen
        }
    }
    // the sheet sits under the mission card (Figma S122), not over the middle of the map where the waypoints are
    SimpleWaypointSheet {
        id: waypointSheet
        visible: fly.sheet === "waypoint"
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(topBar.height + SimpleTheme.px(16), Math.min(bannerCol.y + bannerCol.height + SimpleTheme.px(16), parent.height - height - SimpleTheme.px(16)))
        seq: fly.waypointSeq
        current: globals.planMasterControllerFlyView ? globals.planMasterControllerFlyView.missionController.currentMissionIndex : -1
        items: globals.planMasterControllerFlyView ? globals.planMasterControllerFlyView.missionController.visualItems : null
        inMission: vs.missionActive
        onCloseRequested: fly.closeSheet()
        onConfirmed: {
            fly.closeSheet()
            // checked again: the mission may have ended or paused into a return while the sheet was open
            if (!fly._canSetWaypoint) { fly.toast(fly._droneLinkLost ? qsTr("Link lost") : fly._waitingDroneState ? qsTr("Waiting for the drone's state after the link came back") : qsTr("Not sent: the mission is no longer flying or paused"), "warn"); return }
            if (fly._tetherMissionRefused()) return
            fly._act(fly._guided.actionSetWaypoint, seq)
        }
    }
    // S78 Advanced: More actions
    SimpleMoreSheet {
        id: moreSheet
        visible: fly.sheet === "more"
        // Figma S78: next to the flight buttons, above the HUD; under the mission card / banners, so the card stays
        // readable (it was centred over the card, bug #41540)
        x: SimpleTheme.px(184)                      // Figma v1.2 S78: panel at x 184, 36 above the HUD
        anchors.bottom: telemetryBar.top; anchors.bottomMargin: SimpleTheme.px(36)
        // never smaller than what keeps the Emergency stop row and the parachute card under it in view (moreSheet.minHeight,
        // from their real place; PR #349 review): with many banners in flight it covers the lower banners instead
        // (Advanced mode has the emergency stop only here)
        maxHeight: Math.max(Math.min(moreSheet.minHeight, telemetryBar.y - SimpleTheme.px(36) - topBar.height - SimpleTheme.px(16)),
                            telemetryBar.y - SimpleTheme.px(36)
                            - (bannerCol.height > 0 ? bannerCol.y + bannerCol.height + SimpleTheme.px(16) : topBar.height + SimpleTheme.px(16)))
        vs: fly.vs
        guided: fly._guided
        homeCheck: tapMenu.homeBlockAt
        onCloseRequested: fly.closeSheet()
        onParachuteDeployed: { fly.closeSheet(); fly.toast(qsTr("Parachute command sent — watch the drone"), "danger") }
    }
    SimpleChipDetail {
        visible: fly.sheet === "chip"
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(16)     // in the camera panel's place (hidden)
        y: topBar.height + SimpleTheme.px(16)
        kind: fly.chipKind
        vs: fly.vs
        onCloseRequested: fly.closeSheet()
    }
    SimpleMessages {
        visible: fly.sheet === "messages"
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(16)     // in the camera panel's place (hidden)
        y: topBar.height + SimpleTheme.px(16)
        height: Math.min(SimpleTheme.px(780), fly._pipTop - SimpleTheme.px(16) - y)   // above the video PiP (bug #41539)
        vehicle: fly._veh
        activeAlerts: bannerCol.offStack
        onCloseRequested: fly.closeSheet()
    }

    //------------------------------------------------------------------ S35 / S38 sheets
    SimpleGoHereSheet {
        visible: fly.sheet === "gohere"
        fenceCeilingM: fly.vs.fenceCeilingM
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(40)
        vehicle: fly._veh
        map: fly._map
        coordinate: fly.tapCoord
        recheck: tapMenu.goHereBlockNow
        onCloseRequested: fly.closeSheet()
        onSent: {
            fly.closeSheet()
            if (ok) fly.closeTapMenu()
            else fly.toast(qsTr("The drone did not take Go here. Try again."), "danger")
        }
        // not sent: the menu shows the reason in red again
        onRefused: { fly.closeSheet(); fly.toast(reason, "danger") }
    }
    SimpleConfirmSheet {
        visible: fly.sheet === "sethome"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(40)
        icon: "home"
        title: qsTr("Set as home point")
        detail: qsTr("Return home and failsafe returns will fly to this point instead of the take-off point.")
        note: fly.tapCoord.isValid ? fly.tapCoord.latitude.toFixed(6) + ", " + fly.tapCoord.longitude.toFixed(6) : ""
        slideText: qsTr("Slide to set home here")
        onCloseRequested: fly.closeSheet()
        onConfirmed: {
            // the same checks as the menu row, again at the slide (the drone moved meanwhile; code review 2026-12-04)
            var block = tapMenu.homeBlockNow()
            if (block.length > 0) { fly.closeSheet(); fly.toast(block[0].text, "danger"); return }
            fly._act(fly._guided.actionSetHome, fly.tapCoord)
            fly.closeSheet()
            fly.closeTapMenu()
            fly.toast(qsTr("Setting the home point…"), "info")
        }
    }
    SimpleCoordSheet {
        visible: fly.sheet === "coords"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(40)
        start: fly.tapCoord
        onCloseRequested: fly.closeSheet()
        onAccepted: {
            fly.closeSheet()
            if (fly._map) fly._map.center = coordinate
            fly.openTapMenu(coordinate)
        }
    }
    // S16 tether power off in flight / S50 no-power action: slide to confirm (classic SAFE-T confirmations)
    SimpleConfirmSheet {
        visible: fly.sheet === "tetheroff"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(40)
        icon: "power"
        title: qsTr("Turn tether power off?")
        detail: fly._guided && fly.sheet === "tetheroff" ? fly._guided.tetherPowerOffMessage() : ""
        note: qsTr("The drone may fall if its battery is too low.")
        slideText: qsTr("Slide to turn power off")
        onCloseRequested: fly.closeSheet()
        onConfirmed: {
            fly._act(fly._guided.actionTetherPowerOff, fly._st.powerOffRequestId)
            fly.sheet = ""
        }
    }
    SimpleConfirmSheet {
        visible: fly.sheet === "tethernp"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(40)
        icon: fly.tetherRtl ? "home" : "land"
        title: fly.tetherRtl ? qsTr("Return to the tether station") : qsTr("Land now")
        detail: fly.tetherRtl ? qsTr("Tether power is lost. The drone flies back to the station on its onboard battery and lands.")
                              : qsTr("Tether power is lost. The drone lands at its current position on its onboard battery.")
        note: qsTr("Keep the area below clear.")
        slideText: fly.tetherRtl ? qsTr("Slide to return") : qsTr("Slide to land")
        onCloseRequested: fly.closeSheet()
        onConfirmed: {
            fly._act(fly.tetherRtl ? fly._guided.actionTetherRTL : fly._guided.actionTetherLand, fly.tetherIncident)
            fly.closeSheet()
        }
    }
    SimpleAltitudeSheet {
        visible: fly.sheet === "altitude"
        fenceCeilingM: fly.vs.fenceCeilingM
        climbBlockedText: fly._climbBlockText
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(40)
        vehicle: fly._veh
        onCloseRequested: fly.closeSheet()
        onConfirmed: {
            // check again at the slide: the sheet may have been open when a mission / return started (round 3 #11)
            // tether climb lock checked again at the slide (review 2026-12-09 (12)): lowering stays possible
            if (changeM > 0.5 && fly._climbBlockText !== "") fly.toast(fly._climbBlockText, "danger")
            else if (vs.state === "flying" && fly._guided && fly._guided.showChangeAlt) fly._act(fly._guided.actionChangeAlt, null, changeM)
            else fly.toast(qsTr("Altitude not changed: not available now."), "danger")
            fly.closeSheet()
        }
    }

    // S119 countdown (bottom centre above the telemetry values, over sheets)
    Rectangle {
        visible: fly.estopComboLeft > 0
        z: 100
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(160)
        width: comboRow.implicitWidth + SimpleTheme.px(64); height: comboRow.implicitHeight + SimpleTheme.px(40)
        radius: SimpleTheme.px(16)
        color: SimpleTheme.surfaceGlass
        border.width: SimpleTheme.px(2); border.color: SimpleTheme.danger
        MouseArea { anchors.fill: parent }      // taps stay off the map (bug #41517)
        Row {
            id: comboRow
            anchors.centerIn: parent
            spacing: SimpleTheme.px(20)
            SIcon { name: "power"; size: 44; color: SimpleTheme.textDanger; anchors.verticalCenter: parent.verticalCenter }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: SimpleTheme.px(4)
                SText { text: qsTr("Emergency stop in %1 s").arg(fly.estopComboLeft); size: 32; bold: true; color: SimpleTheme.textDanger }
                SText { text: qsTr("Controller Thermal + Zoom In held · release to cancel"); size: 22 }
            }
        }
    }

    //------------------------------------------------------------------ Toast (v1.2: top centre under the status strip, dark panel,
    // only the icon in the status colour)
    Rectangle {
        id: toastBox
        property string text:  ""
        property string level: "info"   // info | ok | warn | danger
        visible: false
        anchors.horizontalCenter: parent.horizontalCenter
        // under the banners when one is up (they share the top centre)
        y: bannerCol.height > 0 ? bannerCol.y + bannerCol.height + SimpleTheme.px(12) : topBar.height + SimpleTheme.px(16)
        width: Math.min(toastRow.implicitWidth + SimpleTheme.px(48), parent.width - SimpleTheme.px(560)); height: SimpleTheme.px(56); radius: SimpleTheme.px(8)
        color: SimpleTheme.surfaceGlass
        border.width: level === "danger" ? SimpleTheme.px(2) : 1
        border.color: level === "danger" ? SimpleTheme.danger : SimpleTheme.lineSoft
        Row {
            id: toastRow
            anchors.centerIn: parent
            spacing: SimpleTheme.px(12)
            SIcon { name: toastBox.level === "ok" ? "check" : toastBox.level === "danger" || toastBox.level === "warn" ? "warn" : "info"; size: 28
                    color: toastBox.level === "ok" ? SimpleTheme.ok : toastBox.level === "danger" ? SimpleTheme.danger
                         : toastBox.level === "warn" ? SimpleTheme.warn : SimpleTheme.info
                    anchors.verticalCenter: parent.verticalCenter }
            SText { id: toastText; width: Math.min(implicitWidth, toastBox.parent.width - SimpleTheme.px(660)); elide: Text.ElideRight
                    text: toastBox.text; size: 22; medium: true; anchors.verticalCenter: parent.verticalCenter }
        }
        Timer { id: toastTimer; interval: 4000; onTriggered: toastBox.visible = false }
        MouseArea { anchors.fill: parent; onClicked: toastBox.visible = false }
    }
}

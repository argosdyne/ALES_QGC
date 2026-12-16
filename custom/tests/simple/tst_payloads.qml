// S10 Payloads panel: which cards appear, LiDAR refusal reason (S51), hold-to-run button
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    QtObject {
        id: veh
        property bool px4Firmware: false
        property bool hasGripper: false
        property QtObject audioControl: QtObject {
            property int played: -1
            property int stops: 0
            function _playAudio(i) { played = i }
            function _stopAudio() { stops++ }
        }
        property int gripper: -1
        function sendGripperAction(a) { gripper = a }
    }
    QtObject { id: vsd; property var vehicle: veh; property bool flying: true; property bool armed: true; property bool paramsReady: true }
    QtObject {
        id: station
        property bool enabled: false
        property bool noPower: false; property bool linkLost: false; property bool connected: true; property bool hasMonitoring: true
        property bool noReply: false; property bool powerOn: true; property bool powerOffPending: false
        property bool frameVersionDetected: true; property bool torqueRemote: false; property bool torqueSetpointAvailable: false
        property int torquePercent: 0; property real appliedTorquePercent: 0
        property real powerWatts: 1200; property real cableLength: 40.5; property real spoolTemperature: 31
        property bool alarmActive: false; property string alarmSummary: ""
        property string activeFrameVersion: "Extended V1"
        property int lastTorque: -1
        signal controlChanged()
        signal telemetryChanged()
        function setTorquePercent(v) { lastTorque = v }
        function setTorqueRemote(on) { torqueRemote = on; controlChanged() }
        function setPowerOn(on) {}
        property int reads: 0
        property bool settingsBusy: false
        function readSettings() { reads++ }
        property var stationSettings: null
    }
    QtObject {
        id: lidar
        property int lidarState: 4
        property real recordingSeconds: 0
        property bool insNotLocked: true
        property var preChecks: [ { name: "INS/GNSS", state: 1, detail: "not locked" }, { name: "Scanner", state: 0, detail: "" } ]
        property int starts: 0
        function startAcquisition() { starts++ }
        function stopAcquisition() {}
    }
    QtObject {
        id: mission
        property int slStatus: 0
        property int drops: 0
        function getSearchlight() {}
        function setSearchlight(v) { slStatus = v }
        function deployLifeVest() { drops++ }
    }
    QtObject { id: pmc; property var missionController: mission }

TestCase {
    id: tc
    name: "SimplePayloads"
    when: windowShown

    Component { id: panelComp; SimplePayloadPanel { visible: false } }
    Component { id: cardComp;  SimpleTetherCard { visible: false } }
    QtObject  { id: cardVs; property var tetherStation: station; property real batteryPct: 80; property string batteryTime: ""
                property real batteryMinutes: NaN; property string batteryLeftText: ""
                property bool tethered: true; property bool armed: false; property bool flying: false
                property real tetherLengthAlarm: NaN }
    Component { id: barComp;   STelemetryBar { visible: false; tether: station } }
    Component { id: holdComp;  SHoldButton { width: 300; holdMs: 300; text: "Hold" } }
    SignalSpy { id: spy }

    function init() {
        globals.planMasterControllerFlyView = pmc
        QGroundControl.corePlugin.elistairStationManager = station
        QGroundControl.corePlugin.ysManager = lidar
        station.enabled = false
        veh.hasGripper = false; veh.px4Firmware = false
        QGroundControl.settingsManager.flyViewSettings.enableAudioController.rawValue = false
        QGroundControl.corePlugin.settings.lifeJacketEnable.rawValue = false
        QGroundControl.corePlugin.settings.ysEnable.rawValue = false
    }
    function cleanup() {
        globals.planMasterControllerFlyView = undefined
        QGroundControl.corePlugin.elistairStationManager = null
        QGroundControl.corePlugin.ysManager = null
        resetStation()      // a failed test must not leave the station changed for the next one
        spy.clear()
    }

    function test_no_payloads() {
        var p = createTemporaryObject(panelComp, root, { vs: vsd })
        compare(p.count, 0)
        compare(p.kinds.length, 0)
    }
    function test_each_switch_adds_its_card() {
        var p = createTemporaryObject(panelComp, root, { vs: vsd })
        station.enabled = true;                                                     compare(p.kinds, ["tether"])
        QGroundControl.corePlugin.settings.ysEnable.rawValue = true;               compare(p.kinds, ["tether", "lidar"])
        QGroundControl.settingsManager.flyViewSettings.enableAudioController.rawValue = true
        compare(p.kinds, ["tether", "lidar", "megaphone"])
        QGroundControl.corePlugin.settings.lifeJacketEnable.rawValue = true
        compare(p.kinds, ["tether", "lidar", "megaphone", "searchlight", "lifejacket"])
        veh.hasGripper = true
        compare(p.kinds, ["tether", "lidar", "megaphone", "searchlight", "winch", "lifejacket"])
        compare(p.count, 6)
    }
    function test_birdcom_not_on_px4() {
        QGroundControl.corePlugin.settings.lifeJacketEnable.rawValue = true
        veh.px4Firmware = true
        var p = createTemporaryObject(panelComp, root, { vs: vsd })
        compare(p.kinds.indexOf("searchlight"), -1)
        compare(p.kinds.indexOf("lifejacket"), -1)
    }
    function test_no_vehicle_no_vehicle_cards() {
        QGroundControl.corePlugin.settings.lifeJacketEnable.rawValue = true
        QGroundControl.settingsManager.flyViewSettings.enableAudioController.rawValue = true
        veh.hasGripper = true
        var p = createTemporaryObject(panelComp, root, { vs: null })
        compare(p.count, 0)
    }
    function findTether(item) {
        if (item && item.selectTorqueLevel !== undefined) return item
        var kids = item ? item.children : []
        for (var i = 0; i < kids.length; i++) { var r = findTether(kids[i]); if (r) return r }
        return null
    }
    function resetStation() {
        station.torqueRemote = false; station.torqueSetpointAvailable = false; station.torquePercent = 0
        station.appliedTorquePercent = 0; station.activeFrameVersion = "Extended V1"; station.lastTorque = -1
        station.hasMonitoring = true; station.connected = true; station.frameVersionDetected = true
        station.powerOn = true; station.powerWatts = 1200; station.noPower = false; station.linkLost = false
        station.noReply = false; station.alarmActive = false; station.stationSettings = null; station.cableLength = 40.5
        cardVs.armed = false; cardVs.flying = false; cardVs.tetherLengthAlarm = NaN
    }
    // #317: torque in 0–10 steps; the shown step is a reference (set value, else applied value on Extended V1)
    function test_tether_torque_steps_follow_set_value() {
        resetStation(); station.enabled = true
        station.torqueRemote = true; station.torqueSetpointAvailable = true; station.torquePercent = 30; station.appliedTorquePercent = 30
        var p = createTemporaryObject(panelComp, root, { vs: vsd })
        var t = findTether(p); verify(t !== null)
        compare(t.torqueLevelKnown, true); compare(t.torqueLevel, 3); compare(t.torqueReferenceIsApplied, true)
        t.selectTorqueLevel(4)
        compare(station.lastTorque, 40); compare(t.torqueLevel, 4); compare(t.torqueReferenceIsApplied, false)
        t.selectTorqueLevel(12)                      // clamped to 10 steps
        compare(station.lastTorque, 100)
        resetStation(); station.enabled = false
    }
    function test_tether_torque_off_shows_applied_value() {
        resetStation(); station.enabled = true
        var p = createTemporaryObject(panelComp, root, { vs: vsd })
        var t = findTether(p); verify(t !== null)
        station.appliedTorquePercent = 50; station.telemetryChanged()
        compare(t.torqueLevel, 5); compare(t.torqueReferenceIsApplied, true)
        t.selectTorqueLevel(6)                       // automatic torque off: no command
        compare(station.lastTorque, -1)
        resetStation(); station.enabled = false
    }
    function test_tether_torque_unknown_and_locked() {
        resetStation(); station.enabled = true
        station.activeFrameVersion = "Standard"; station.torqueRemote = true    // no setpoint, no applied value
        var p = createTemporaryObject(panelComp, root, { vs: vsd })
        var t = findTether(p); verify(t !== null)
        compare(t.torqueLevelKnown, false)
        station.hasMonitoring = false                // link not ready: locked, no command
        compare(t.ctrl, false)
        t.selectTorqueLevel(1); compare(station.lastTorque, -1)
        compare(t.torqueLevelKnown, false)
        resetStation(); station.enabled = false
    }
    function test_tether_status() {
        station.enabled = true
        var p = createTemporaryObject(panelComp, root, { vs: vsd })
        compare(p.tetherStatus().l, "ok")
        station.powerOn = false;  compare(p.tetherStatus().l, "warn")
        station.linkLost = true;  compare(p.tetherStatus().l, "danger")
        station.noPower = true;   compare(p.tetherStatus().t, "No power")
        station.noPower = false; station.linkLost = false; station.powerOn = true
    }
    // S11 card, ground power row (high re-run H10): watts are known only with station monitoring
    function test_tether_card_ground_power_without_monitoring() {
        resetStation(); station.powerOn = true; station.noPower = false; station.linkLost = false
        var c = createTemporaryObject(cardComp, root, { vs: cardVs })
        station.hasMonitoring = false; station.powerWatts = 0
        compare(c.rows[2].v, "No reply", "no watts without monitoring: not \"0 W delivered\", not a plain \"On\"")
        compare(c.rows[2].c, "warn", "not confirmed by the station: caution like the take-off check (\"No station\")")
        // station stopped answering: noReply and connected false after 1 s; hasMonitoring stays true until a
        // disconnect / stop (also after link lost)
        station.hasMonitoring = true; station.connected = false; station.noReply = true
        compare(c.rows[2].v, "No reply"); compare(c.rows[2].c, "warn")
        compare(c.statusLevel, "warn", "chip: caution, not a green Normal (review 2026-12-09 (10))")
        compare(c.rows[0].v, "—", "cable: no stale value shown as current")
        compare(c.rows[1].v, "—"); compare(c.rows[1].c, "", "tension: no stale green Normal")
        compare(c.rows[4].v, "—"); compare(c.rows[5].v, "—")
        station.connected = true; station.noReply = false
        compare(c.rows[1].v, "Normal"); compare(c.rows[1].c, "ok")
        compare(c.rows[2].v, "On · 0 W delivered")
        compare(c.rows[2].c, "danger")
        compare(c.statusLevel, "danger", "the card chip follows the 0 W row (panel / take-off rule)")
        station.powerWatts = 1200
        compare(c.rows[2].v, "On"); compare(c.statusLevel, "ok")
        resetStation()
    }
    // bug #41569 / PR #372 review: backup battery row = percent, plus the drone's time left only when reported
    function test_tether_card_backup_battery() {
        resetStation()
        var c = createTemporaryObject(cardComp, root, { vs: cardVs })
        compare(c.rows[3].v, "80 %", "no time reported: percent only, no \"undefined\"")
        cardVs.batteryLeftText = "≈ 7 min"
        compare(c.rows[3].v, "80 % · ≈ 7 min")
        cardVs.batteryLeftText = ""
    }
    // review 2026-12-09 (11): the cable lock keeps the last known cable, Height + is locked while the station does not
    // answer, a known alarm is never hidden, "Not connected" vs "No reply" as the Payloads panel
    function test_tether_card_station_not_answering() {
        resetStation(); station.stationSettings = { lengthAlarm: 100 }
        var c = createTemporaryObject(cardComp, root, { vs: cardVs })
        station.cableLength = 92
        compare(c.stationAnswering, true); verify(Math.abs(c.cableRatio - 0.92) < 1e-9); compare(c.heightUpBlocked, true)
        station.cableLength = 50
        compare(c.heightUpBlocked, false)
        // stops answering in flight
        station.connected = false; station.noReply = true
        compare(c.stationAnswering, false)
        compare(c.heightUpBlocked, true, "Height + locked while the station does not answer (user 2026-12-09)")
        verify(Math.abs(c.cableRatio - 0.5) < 1e-9, "the cable lock and banner keep the last known cable")
        station.cableLength = 92
        verify(c.cableRatio >= 0.9, "the cable banner still shows at the limit")
        compare(c.rows[0].v, "—", "the card shows no stale cable as current")
        compare(c.rows[2].v, "No reply"); compare(c.chipText, "No reply")
        // a known alarm is never hidden behind "No reply"
        station.alarmActive = true
        compare(c.rows[1].v, "Alarm"); compare(c.rows[1].c, "danger")
        compare(c.statusLevel, "danger"); compare(c.chipText, "Check")
        station.alarmActive = false
        // not answering yet (frame check) / never connected: "Not connected", as the Payloads panel
        station.noReply = false
        compare(c.rows[2].v, "Not connected")
        station.hasMonitoring = false
        compare(c.rows[2].v, "Not connected"); compare(c.chipText, "No data")
        resetStation()
    }
    // review 2026-12-09 (12): why climbs are off (for S38 / Go here), settings read again after a reconnect, an old
    // alarm without monitoring is not a current danger
    function test_tether_card_climb_reason_reask_old_alarm() {
        resetStation(); station.stationSettings = null
        station.powerWatts = 100        // the station allows reads up to 200 W (on the ground, motors off)
        var r0 = station.reads
        var c = createTemporaryObject(cardComp, root, { vs: cardVs })
        compare(station.reads, r0 + 1, "asked once when connected without a length alarm")
        compare(c.heightUpReason, "")
        station.stationSettings = { lengthAlarm: 100 }; station.cableLength = 95
        compare(c.heightUpReason, "Climbing is off: the tether cable is near its limit.")
        station.connected = false; station.noReply = true
        compare(c.heightUpReason, "Climbing is off: the tether station does not answer.")
        // reconnect: the manager cleared its settings -> asked again (the cable lock needs the length alarm)
        station.stationSettings = null; station.noReply = false; station.connected = true
        compare(station.reads, r0 + 2, "asked again after a reconnect")
        // a reconnect that still has the settings does not ask
        station.stationSettings = { lengthAlarm: 100 }
        station.connected = false; station.connected = true
        compare(station.reads, r0 + 2)
        // armed / flying: the station refuses reads, so the card does not ask (no endless refusals, review (13))
        station.stationSettings = null; cardVs.armed = true
        station.connected = false; station.connected = true
        compare(station.reads, r0 + 2, "no read while armed")
        cardVs.armed = false
        // alarm left from the last session, no monitoring yet: not shown as a current danger
        station.hasMonitoring = false; station.connected = false; station.alarmActive = true
        verify(c.statusLevel !== "danger"); compare(c.chipText, "No data")
        resetStation()
    }
    // review 2026-12-09 (13): the remembered length alarm keeps the cable lock; unknown = caution on the card;
    // lock kind for the tap menu (Go here off)
    function test_tether_card_remembered_and_unknown_limit() {
        resetStation(); station.stationSettings = null; station.cableLength = 95
        var c = createTemporaryObject(cardComp, root, { vs: cardVs })
        verify(isNaN(c.lengthAlarm))
        compare(c.rows[0].v, "95 m / limit unknown"); compare(c.rows[0].c, "warn")
        compare(c.heightUpBlockKind, "")
        cardVs.tetherLengthAlarm = 100                  // read on the ground earlier, kept by SimpleVehicleState
        compare(c.lengthAlarm, 100); compare(c.heightUpBlockKind, "cable"); compare(c.heightUpBlocked, true)
        station.connected = false; station.noReply = true
        compare(c.heightUpBlockKind, "silent")
        resetStation()
    }
    // review 2026-12-10 (15) I1 / I2: once the station answered, its 0 = unknown (not the kept value of this address),
    // and an answer of 0 ends the reads (no read every 10 s)
    function test_tether_card_live_zero_is_unknown() {
        resetStation(); station.stationSettings = null; station.powerWatts = 100; station.cableLength = 95
        cardVs.tetherLengthAlarm = 100                  // kept from an earlier read at this address
        var c = createTemporaryObject(cardComp, root, { vs: cardVs })
        compare(c.lengthAlarm, 100); compare(c.heightUpBlockKind, "cable")
        station.stationSettings = { lengthAlarm: 0 }    // the station has no alarm set now
        verify(isNaN(c.lengthAlarm), "live 0 = unknown, not the kept 100")
        compare(c.rows[0].v, "95 m / limit unknown"); compare(c.rows[0].c, "warn")
        compare(c.heightUpBlockKind, "")
        var r0 = station.reads
        station.connected = false; station.connected = true
        c._ask()
        compare(station.reads, r0, "answered: no more reads")
        resetStation()
    }
    // review 2026-12-10 (14) #1: a kept value never stops the card asking the station (another station at the same
    // address, or a changed alarm); the live value wins. 0 = unknown. No reads the station refuses (no power, link lost).
    function test_tether_card_live_alarm_wins_over_kept() {
        resetStation(); station.stationSettings = null; station.powerWatts = 100; station.cableLength = 75
        cardVs.tetherLengthAlarm = 150
        var r0 = station.reads
        var c = createTemporaryObject(cardComp, root, { vs: cardVs })
        compare(station.reads, r0 + 1, "asks although a value is kept")
        compare(c.lengthAlarm, 150)
        station.stationSettings = { lengthAlarm: 80 }
        compare(c.lengthAlarm, 80, "live value wins"); compare(c.heightUpBlockKind, "cable")
        station.stationSettings = { lengthAlarm: 0 }; cardVs.tetherLengthAlarm = NaN
        verify(isNaN(c.lengthAlarm), "0 = unknown"); compare(c.rows[0].c, "warn")
        station.stationSettings = null
        var r1 = station.reads
        station.noPower = true; station.connected = false; station.connected = true
        compare(station.reads, r1, "no read while the station has no power")
        station.noPower = false; station.linkLost = true; station.connected = false; station.connected = true
        compare(station.reads, r1, "no read while the link is lost")
        resetStation()
    }
    // the telemetry bar shows no stale station values as current (review 2026-12-09 (11), pre_existing)
    function test_telemetry_bar_tether_values_need_answer() {
        resetStation()
        var b = createTemporaryObject(barComp, root)
        compare(b._items[1].val.v, "41"); compare(b._items[2].val.v, "Normal")
        station.connected = false; station.noReply = true
        compare(b._items[1].val.v, "—"); compare(b._items[2].val.v, "—")
        station.alarmActive = true
        compare(b._items[2].val.v, "Alarm", "a known alarm is never hidden")
        resetStation()
    }
    function test_lidar_refusal_reason_names_failing_check() {
        QGroundControl.corePlugin.settings.ysEnable.rawValue = true
        var p = createTemporaryObject(panelComp, root, { vs: vsd })
        compare(p.lidarNotReadyReason(), "INS/GNSS — not locked")
        lidar.preChecks = []
        compare(p.lidarNotReadyReason(), "INS not locked — fly the init path first")
        lidar.preChecks = [ { name: "INS/GNSS", state: 1, detail: "not locked" }, { name: "Scanner", state: 0, detail: "" } ]
    }
    function test_lidar_status_recording_time() {
        QGroundControl.corePlugin.settings.ysEnable.rawValue = true
        var p = createTemporaryObject(panelComp, root, { vs: vsd })
        lidar.lidarState = 7; lidar.recordingSeconds = 125
        compare(p.lidarStatus().t, "Recording 02:05")
        lidar.lidarState = 4
    }

    // ---- hold-to-run
    function test_hold_fires_after_time() {
        var b = createTemporaryObject(holdComp, root)
        spy.target = b; spy.signalName = "activated"
        mousePress(b, 10, 10)
        wait(150)
        compare(spy.count, 0, "not yet")
        tryCompare(spy, "count", 1, 1000)
        mouseRelease(b, 10, 10)
        compare(b.progress, 0)
    }
    function test_hold_released_early_does_nothing() {
        var b = createTemporaryObject(holdComp, root)
        spy.target = b; spy.signalName = "activated"
        mousePress(b, 10, 10); wait(120); mouseRelease(b, 10, 10)
        wait(400)
        compare(spy.count, 0)
        compare(b.progress, 0)
    }
    function test_hold_disabled() {
        var b = createTemporaryObject(holdComp, root, { enabled_: false })
        spy.target = b; spy.signalName = "activated"
        mousePress(b, 10, 10); wait(500); mouseRelease(b, 10, 10)
        compare(spy.count, 0)
    }
}
}

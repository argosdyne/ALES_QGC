// SimpleVehicleState (02 Flows › C): state rules with a vehicle double
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

TestCase {
    id: tc
    name: "SimpleVehicleState"

    Component {
        id: factComp
        QtObject { property var rawValue: 0; property string valueString: "" }
    }
    Component {
        id: vehicleComp
        QtObject {
            id: v
            property QtObject vehicleLinkManager: QtObject { property bool communicationLost: false }
            property QtObject parameterManager:   QtObject { property bool parametersReady: true }
            property bool   armed:  false
            property bool   flying: false
            property bool   landing: false
            property string flightMode: "Loiter"
            readonly property string rtlFlightMode:      "RTL"
            readonly property string smartRTLFlightMode: "Smart RTL"
            readonly property string landFlightMode:     "Land"
            readonly property string missionFlightMode:  "Auto"
            readonly property string pauseFlightMode:    "Brake"
            property real   pct: 80
            property real   tleft: NaN      // BATTERY_STATUS time_remaining (s); NaN = not reported
            property QtObject batteries: QtObject {
                property int count: 1
                property QtObject b0: QtObject {
                    property QtObject percentRemaining: QtObject { property var rawValue: v.pct }
                    property QtObject timeRemaining:    QtObject { property var rawValue: v.tleft }
                }
                function get(i) { return b0 }
            }
            property QtObject gps: QtObject {
                property QtObject count: QtObject { property var rawValue: 12 }
                property QtObject lock:  QtObject { property var rawValue: 3 }
                property QtObject hdop:  QtObject { property var rawValue: 0.8 }
            }
            property int    rcRSSI: 255
            property var    remoteIDManager: QtObject { property bool armStatusGood: true; property bool commsGood: true }
            property QtObject homePosition: QtObject { property bool isValid: true }
            property bool   readyToFlyAvailable: false
            property bool   readyToFly: true
            property int    sensorsUnhealthyBits: 0
            signal textMessageReceived(int uasid, int componentid, int severity, string text, string description)
            signal geoFenceAlertTierChanged(int tier)
            signal fcFenceBreachCountChanged()
            property int    defaultComponentId: 1
            property bool   apmFirmware: true
            property bool   fcFenceBreach: true
            function fenceStatusBreached() { return fcFenceBreach }
            property int    sensorsPresentBits: 0
            property bool   linkQualityWarning: false
            property bool   linkQualityCritical: false
            property real   linkLossRecentPercent: -1
            property int    sensorsEnabledBits: 0
            property bool   geoFenceActive: false
            property bool   geoFenceParamsMissing: false
            property bool   geoFenceBreached: false
            property QtObject altitudeRelative: QtObject { property var rawValue: 40 }
            property QtObject distanceToHome:   QtObject { property var rawValue: 300 }
        }
    }
    Component { id: stateComp; SimpleVehicleState { } }

    property var s: null
    property var v: null
    function init() {
        v = createTemporaryObject(vehicleComp, tc)
        s = createTemporaryObject(stateComp, tc, { vehicle: v })
        globals.planMasterControllerFlyView = null
    }
    // a failed compare must not leave Advanced mode on for the next tests (recentReason adds the FC text there)
    function cleanup() { QGroundControl.corePlugin.advancedMode = false }

    // ---- basic state table
    function test_no_vehicle() {
        s.vehicle = null
        compare(s.state, "disconnected"); verify(!s.present); verify(!s.critical)
        compare(s.batteryLevel, "off"); compare(s.gpsLevel, "off"); compare(s.linkLevel, "off")
        verify(!s.readyToTakeOff); verify(!s.hasMission)
    }
    // round 10 backlog #0: the emergency stop state of any path and its text; "stopped" is never said for "sent"
    function test_emergency_stop_state() {
        compare(s.estopState, 0, "a vehicle without the property (older double): none")
        var t = s.estopText(1)
        verify(t.indexOf("waiting") >= 0 && t.indexOf("stopped") < 0, t)
        compare(s.estopText(2), "Motors stopped")
        verify(s.estopText(3).indexOf("may still run") >= 0)
        verify(s.estopText(4).indexOf("No answer") >= 0 && s.estopText(4).indexOf("may still run") >= 0)
        compare(s.estopText(0), "")
        s.vehicle = null
        compare(s.estopState, 0)
    }
    function test_ground() { compare(s.state, "ground"); verify(s.readyToTakeOff) }
    function test_flying() { v.armed = true; v.flying = true; compare(s.state, "flying"); verify(!s.readyToTakeOff) }
    function test_mission() { v.armed = true; v.flying = true; v.flightMode = "Auto"; verify(s.missionActive); compare(s.state, "flying") }
    function test_paused() { v.armed = true; v.flying = true; v.flightMode = "Brake"; verify(s.paused); compare(s.state, "flying") }
    function test_returning_rtl_and_smartrtl() {
        v.armed = true; v.flying = true; v.flightMode = "RTL"; compare(s.state, "returning")
        v.flightMode = "Smart RTL"; compare(s.state, "returning")
    }
    function test_landing() {
        v.armed = true; v.flying = true; v.flightMode = "Land"; compare(s.state, "returning"); verify(s.landing)
        v.flightMode = "Loiter"; v.landing = true; verify(s.landing)
    }
    function test_rtl_mode_while_disarmed_is_ground() { v.flightMode = "RTL"; compare(s.state, "ground") }
    function test_lost_overrides_everything() {
        v.armed = true; v.flying = true; v.flightMode = "RTL"
        v.vehicleLinkManager.communicationLost = true
        compare(s.state, "lost"); verify(s.critical); compare(s.linkLevel, "danger")
        verify(!s.connected); verify(!s.paramsReady); verify(!s.readyToTakeOff)
    }
    function test_critical_low_battery_return() {
        v.armed = true; v.flying = true; v.flightMode = "RTL"; v.pct = 20
        verify(s.critical)
        v.pct = 21; verify(!s.critical)
        v.flightMode = "Loiter"; v.pct = 5; verify(!s.critical, "low battery without return is a warning, not a forced switch")
    }
    function test_has_mission() {
        globals.planMasterControllerFlyView = { missionController: { visualItems: { count: 1 } } }
        s.vehicle = null; s.vehicle = v
        verify(!s.hasMission, "only the planned-home item")
        globals.planMasterControllerFlyView = { missionController: { visualItems: { count: 3 } } }
        s.vehicle = null; s.vehicle = v
        verify(s.hasMission)
    }

    // ---- boundaries
    // bug #41569 / PR #372 review: minutes as the drone reports them; under a minute "< 1 min", never "≈ 0 min"
    function test_battery_time_left() {
        compare(s.batteryLeftText, "", "not reported: no text")
        v.tleft = 0;    compare(s.batteryLeftText, "", "0 = not reported")
        v.tleft = 45;   compare(s.batteryMinutes, 0); compare(s.batteryLeftText, "< 1 min")
        v.tleft = 60;   compare(s.batteryLeftText, "≈ 1 min")
        v.tleft = 1290; compare(s.batteryMinutes, 21); compare(s.batteryLeftText, "≈ 21 min")
    }
    // S02 battery row and low battery banner detail use the same minutes (PR #372 review)
    function test_battery_check_and_banner_text() {
        v.pct = 80
        compare(s.batteryCheckText(), "80 %", "no time reported: level only")
        compare(s.batteryLowDetail(), "Bring the drone back while there is enough battery.")
        v.tleft = 40
        compare(s.batteryCheckText(), "80 % · less than 1 min of flight left")
        compare(s.batteryLowDetail(), "Less than 1 min of flight left.")
        v.tleft = 750
        compare(s.batteryCheckText(), "80 % · enough for about 12 min")
        compare(s.batteryLowDetail(), "About 12 min of flight left.")
        v.pct = 30
        compare(s.batteryCheckText(), "30 % — at least 30 % needed to take off", "the limit wins when it blocks")
        v.pct = NaN
        verify(s.batteryCheckText().indexOf("does not report") >= 0)
    }
    function test_battery_boundaries_data() {
        return [ { tag: "100", p: 100, lvl: "ok" }, { tag: "30.01", p: 30.01, lvl: "ok" },
                 { tag: "30", p: 30, lvl: "warn" }, { tag: "20.01", p: 20.01, lvl: "warn" },
                 { tag: "20", p: 20, lvl: "danger" }, { tag: "0", p: 0, lvl: "danger" },
                 { tag: "NaN", p: NaN, lvl: "off" }, { tag: "150 (bad FC value)", p: 150, lvl: "ok" },
                 { tag: "-1 (unknown from FC)", p: -1, lvl: "danger" } ]
    }
    function test_battery_boundaries(d) { v.pct = d.p; compare(s.batteryLevel, d.lvl) }
    function test_takeoff_battery_gate_data() {
        return [ { tag: "31", p: 31, ok: true }, { tag: "30", p: 30, ok: false }, { tag: "NaN", p: NaN, ok: true } ]
    }
    function test_takeoff_battery_gate(d) { v.pct = d.p; compare(s.readyToTakeOff, d.ok) }
    // top bar "%1 items to fix" counts the red S02 rows (SITL test 2026-11-20: GPS off showed "1 item" with 2 red rows)
    function test_takeoff_blockers_count() {
        compare(s.takeoffBlockers, 0)
        v.gps.lock.rawValue = 0;     compare(s.takeoffBlockers, 1); verify(!s.readyToTakeOff)
        v.sensorsUnhealthyBits = 1;  compare(s.takeoffBlockers, 2)
        v.pct = 20;                  compare(s.takeoffBlockers, 3)
        v.gps.lock.rawValue = 3; v.sensorsUnhealthyBits = 0; v.pct = 80
        compare(s.takeoffBlockers, 0); verify(s.readyToTakeOff)
    }
    function test_battery_unknown_minus_one() {
        // ArduPilot reports battery_remaining = -1 when unknown. QGC turns that into NaN, but if -1 ever reaches here:
        v.pct = -1
        verify(!s.readyToTakeOff, "-1 % blocks take-off (safe side)")
    }
    function test_gps_boundaries_data() {
        return [ { tag: "lock2", lock: 2, n: 12, h: 0.8, q: "No fix", lvl: "danger" },
                 { tag: "lock3 good", lock: 3, n: 8, h: 2.0, q: "Good", lvl: "ok" },
                 { tag: "7 sats", lock: 3, n: 7, h: 0.8, q: "Weak", lvl: "warn" },
                 { tag: "hdop 2.01", lock: 3, n: 12, h: 2.01, q: "Weak", lvl: "warn" },
                 { tag: "rtk", lock: 6, n: 4, h: 9, q: "RTK", lvl: "ok" },
                 { tag: "hdop NaN", lock: 3, n: 12, h: NaN, q: "Good", lvl: "ok" } ]
    }
    function test_gps_boundaries(d) {
        v.gps.lock.rawValue = d.lock; v.gps.count.rawValue = d.n; v.gps.hdop.rawValue = d.h
        compare(s.gpsQuality, d.q); compare(s.gpsLevel, d.lvl)
        compare(s.readyToTakeOff, d.lock >= 3)
    }
    function test_rssi_boundaries_data() {
        return [ { tag: "0 = no signal", r: 0, t: "Weak", lvl: "warn" }, { tag: "1", r: 1, t: "Weak", lvl: "warn" },
                 { tag: "29", r: 29, t: "Weak", lvl: "warn" }, { tag: "30", r: 30, t: "Fair", lvl: "ok" },
                 { tag: "59", r: 59, t: "Fair", lvl: "ok" }, { tag: "60", r: 60, t: "Strong", lvl: "ok" },
                 { tag: "100", r: 100, t: "Strong", lvl: "ok" }, { tag: "255 = invalid", r: 255, t: "Connected", lvl: "ok" },
                 { tag: "-5", r: -5, t: "Connected", lvl: "ok" } ]
    }
    function test_rssi_boundaries(d) { v.rcRSSI = d.r; compare(s.linkText, d.t); compare(s.linkLevel, d.lvl) }
    function test_sensors() {
        v.sensorsUnhealthyBits = 4; verify(!s.sensorsOk); verify(!s.readyToTakeOff)
        v.readyToFlyAvailable = true; v.readyToFly = true; verify(s.sensorsOk, "readyToFly wins when available")
        v.readyToFly = false; verify(!s.sensorsOk)
    }
    function test_remote_id() {
        compare(s.ridLevel, "off", "Remote ID disabled in settings")
        QGroundControl.settingsManager.remoteIDSettings.enable.rawValue = true
        compare(s.ridLevel, "ok"); verify(s.readyToTakeOff, "broadcasting: take-off allowed")
        v.remoteIDManager.commsGood = false; compare(s.ridLevel, "danger"); verify(!s.readyToTakeOff, "Remote ID on but not broadcasting blocks take-off")
        v.remoteIDManager.commsGood = true
        QGroundControl.settingsManager.remoteIDSettings.enable.rawValue = false
    }
    // ---- S11/S16 tether profile: ground power gates take-off; chip text and level
    Component {
        id: stationComp
        QtObject {
            property bool enabled: true; property bool connected: true; property bool hasMonitoring: true
            property bool powerOn: true; property bool noPower: false; property bool linkLost: false; property real powerWatts: 900
            property string stationAddress: "192.0.2.1"; property int stationPort: 1; property var stationSettings: null
        }
    }
    function test_tether_profile() {
        var st = createTemporaryObject(stationComp, tc)
        QGroundControl.corePlugin.elistairStationManager = st
        verify(!s.tethered, "profile not Tether: classic rules")
        QGroundControl.corePlugin.settings.simpleProductProfile.rawValue = 2
        verify(s.tethered); verify(s.tetherPowerOk); compare(s.tetherText, "Power OK"); compare(s.tetherLevel, "ok")
        verify(s.readyToTakeOff, "power on: take-off allowed")
        st.powerOn = false
        compare(s.tetherText, "Power off"); compare(s.tetherLevel, "warn"); verify(!s.readyToTakeOff, "power off blocks take-off (S16)")
        // code review 10 #24: power commanded on, but the station delivers nothing (interlock, e-stop): no take-off
        st.powerOn = true; st.powerWatts = 0
        compare(s.tetherText, "No power delivered"); compare(s.tetherLevel, "danger"); verify(!s.tetherPowerOk); verify(!s.readyToTakeOff)
        st.powerWatts = 900
        verify(s.readyToTakeOff)
        st.noPower = true
        compare(s.tetherText, "No power"); compare(s.tetherLevel, "danger"); verify(!s.readyToTakeOff)
        st.noPower = false; st.linkLost = true; st.connected = false
        compare(s.tetherText, "Station lost"); verify(!s.readyToTakeOff)
        st.linkLost = false; st.connected = true; st.enabled = false
        verify(!s.tethered, "station switched off: classic rules"); verify(s.readyToTakeOff)
        QGroundControl.corePlugin.settings.simpleProductProfile.rawValue = 0
        QGroundControl.corePlugin.elistairStationManager = null
    }
    // user 2026-12-09: no mission start / resume / continue / fly-from-waypoint while the drone is on the tether
    // (ground power delivered) or the station does not answer (attachment unknown)
    function test_tether_mission_block() {
        var st = createTemporaryObject(stationComp, tc)
        QGroundControl.corePlugin.elistairStationManager = st
        compare(s.tetherMissionBlock, "", "not the Tether profile: no block")
        QGroundControl.corePlugin.settings.simpleProductProfile.rawValue = 2
        compare(s.tetherMissionBlock, "Missions are off while the drone is on the tether (ground power delivered).")
        st.powerWatts = 0
        compare(s.tetherMissionBlock, "", "station answers, no power goes up the cable: not attached")
        st.powerOn = false
        compare(s.tetherMissionBlock, "")
        st.connected = false
        compare(s.tetherMissionBlock, "Missions are off: the tether station does not answer.", "unknown = off")
        st.connected = true; st.hasMonitoring = false
        compare(s.tetherMissionBlock, "Missions are off: the tether station does not answer.")
        // review 2026-12-09 (13), user: always off while a tethered drone flies (0 W = ground power lost, still on the cable)
        st.connected = true; st.hasMonitoring = true; st.powerWatts = 0
        v.armed = true; v.flying = true
        compare(s.tetherMissionBlock, "Missions are off while a tethered drone flies.")
        v.flying = false; v.armed = false
        compare(s.tetherMissionBlock, "")
        st.hasMonitoring = true; st.enabled = false
        compare(s.tetherMissionBlock, "", "station switched off: classic rules")
        QGroundControl.corePlugin.settings.simpleProductProfile.rawValue = 0
        QGroundControl.corePlugin.elistairStationManager = null
    }
    // review 2026-12-09 (13), user: the station's length alarm is kept per station (it cannot be read in flight)
    function test_tether_length_alarm_remembered() {
        var st = createTemporaryObject(stationComp, tc)
        st.stationAddress = "192.0.2." + (Date.now() % 250); st.stationPort = 5000 + (Date.now() % 1000)
        QGroundControl.corePlugin.elistairStationManager = st
        verify(isNaN(s.tetherLengthAlarm), "never read: unknown")
        st.stationSettings = { lengthAlarm: 120 }
        compare(s.tetherLengthAlarm, 120)
        st.stationSettings = null                       // reconnect / app restart: the manager cleared its settings
        compare(s.tetherLengthAlarm, 120, "the last value read for this station")
        st.stationPort = st.stationPort + 1             // another station: not its value
        verify(isNaN(s.tetherLengthAlarm))
        st.stationSettings = { lengthAlarm: 0 }         // 0 is no value: not kept
        verify(isNaN(s.tetherLengthAlarm))
        st.stationSettings = null; st.stationPort = st.stationPort - 1   // back to the first station (the manager clears its settings): kept 120
        compare(s.tetherLengthAlarm, 120)
        st.stationSettings = { lengthAlarm: 0 }         // it answers 0 now (review (15) I1): unknown, and the kept value is dropped
        verify(isNaN(s.tetherLengthAlarm), "live 0 = unknown")
        st.stationSettings = null
        verify(isNaN(s.tetherLengthAlarm), "the old 120 is not used again")
        QGroundControl.corePlugin.elistairStationManager = null
        s._tetherMem.lengthAlarms = "{}"                // keep the test settings file clean (review (14) nit)
    }
    function test_no_battery() {
        v.tleft = 600       // a time is set, so the empty text must come from the missing battery
        v.batteries.count = 0
        compare(s.batteryLevel, "off"); compare(s.batteryLeftText, ""); verify(s.readyToTakeOff)
    }

    // ---- random: invariants over random vehicle states
    // ---- reason for return / landing / mission stop (payload test 2026-11-21 #32/#33, code review 2026-11-21)
    function test_cause_plain_words_and_rank() {
        compare(s.recentReason, "")
        v.textMessageReceived(1, 1, 6, "Mission: 3 WP", "")               // info: ignored
        v.textMessageReceived(1, 1, 4, "PreArm: GPS 1: Bad fix", "")      // pre-arm: ignored
        compare(s.recentReason, "")
        v.textMessageReceived(1, 1, 2, "EKF Failsafe", "")
        compare(s.recentCause, "GPS or position lost")
        v.textMessageReceived(1, 1, 4, "Something unrelated", "")         // unknown: kept at the lowest rank
        compare(s.recentCause, "GPS or position lost")
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")            // lower rank: kept, not shown
        compare(s.recentCause, "GPS or position lost")
        v.textMessageReceived(1, 1, 2, "Crash: Disarming", "")            // higher rank: shown
        compare(s.recentCause, "Crash detected")
        verify(s.recentReason.indexOf("Crash detected") === 0)
    }
    // round 10 backlog #36 (user option A 2026-12-12): an FC WARNING shows a toast on the screen (it was only in the bell
    // list); ERROR and worse have the core popup, NOTICE stays in the bell; PreArm, other components, the app's own C2
    // texts and a repeat of the same text within 30 s show nothing
    SignalSpy { id: toastSpy; signalName: "fcWarningToast" }
    function test_fc_warning_toast() {
        toastSpy.target = s; toastSpy.clear()
        v.textMessageReceived(1, 1, 4, "GPS Glitch", "")
        compare(toastSpy.count, 1, "FC WARNING: toast")
        compare(toastSpy.signalArguments[0][0], "GPS Glitch")
        s.fcToastShown("GPS Glitch")                                     // SimpleRoot put it on screen
        v.textMessageReceived(1, 1, 4, "GPS Glitch", "")
        compare(toastSpy.count, 1, "same text again within 30 s: no new toast")
        v.textMessageReceived(1, 1, 5, "Notice only", "")                 // NOTICE: bell only
        v.textMessageReceived(1, 1, 3, "Error has its popup", "")         // ERROR: core popup
        v.textMessageReceived(1, 1, 4, "PreArm: GPS 1: Bad fix", "")      // S02 shows pre-arm checks
        v.textMessageReceived(1, 25, 4, "LiDAR warning", "")              // not the autopilot
        v.textMessageReceived(1, 1, 4, qsTranslate("Vehicle", "C2 link quality degraded"), "")   // S123 banner
        compare(toastSpy.count, 1, "nothing else")
        v.textMessageReceived(1, 1, 4, "Vibe &amp; EKF &lt;high&gt;", "") // the core HTML-escapes the text
        compare(toastSpy.count, 2)
        compare(toastSpy.signalArguments[1][0], "Vibe & EKF <high>")
        v.textMessageReceived(1, 1, 4, "GPS Glitch cleared", "")          // a "cleared" line is news too
        compare(toastSpy.count, 3)
    }
    // review 2026-12-13 #2: a warning dropped from a long toast queue was marked shown when it was handed over, so its
    // repeat within 30 s was held back although the pilot never saw it. Only a text really shown counts.
    function test_fc_warning_not_shown_comes_again() {
        toastSpy.target = s; toastSpy.clear()
        v.textMessageReceived(1, 1, 4, "EKF variance", "")
        compare(toastSpy.count, 1)
        v.textMessageReceived(1, 1, 4, "EKF variance", "")              // dropped from the queue: never shown
        compare(toastSpy.count, 2, "not on screen yet: asked again")
        s.fcToastShown("EKF variance")
        v.textMessageReceived(1, 1, 4, "EKF variance", "")
        compare(toastSpy.count, 2, "shown: repeats within 30 s stay in the bell")
    }
    function test_cause_only_from_the_autopilot() {
        v.textMessageReceived(1, 25, 4, "GPS not fixed", "")              // YellowScan LiDAR (component 25)
        v.textMessageReceived(1, 236, 2, "Battery low", "")               // Remote ID module
        compare(s.recentCause, "")
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")
        compare(s.recentCause, "Battery low")
    }
    function test_cause_benign_and_cleared() {
        var benign = ["EKF primary changed:1", "SmartRTL deactivated", "Battery 1 OK", "EKF3 IMU0 is using GPS"]
        for (var i = 0; i < benign.length; i++) v.textMessageReceived(1, 1, 4, benign[i], "")
        compare(s.recentCause, "")
        v.textMessageReceived(1, 1, 4, "Bad compass health", "")          // "OK" only as a word; compass is its own cause
        compare(s.recentCause, "Compass problem")
        s._clearCause()
        v.textMessageReceived(1, 1, 4, "GPS Glitch", "")
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")            // kept below the GPS cause
        compare(s.recentCause, "GPS or position lost")
        v.textMessageReceived(1, 1, 4, "GPS Glitch cleared", "")          // GPS reported gone: the battery shows
        compare(s.recentCause, "Battery low")
        compare(s.recentWarning, "Battery 1 is low")
    }
    function test_cause_unknown_warning_keeps_text() {
        v.textMessageReceived(1, 1, 2, "Dead Reckoning failsafe", "")
        compare(s.recentCause, "Warning — see the messages (bell)")
        compare(s.recentWarning, "Dead Reckoning failsafe")
        v.textMessageReceived(1, 1, 2, "Lost manual control", "")
        compare(s.recentCause, "Controller signal lost")
    }
    function test_cause_expiry_hold_and_arm() {
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")
        verify(s._warnTimer.running)
        v.flightMode = "RTL"                                              // returning: never expires
        verify(s._holdCauses)
        s._causes["battery"].t = Date.now() - 600000
        s._expireCauses()
        compare(s.recentCause, "Battery low")
        verify(Date.now() - s._causes["battery"].h < 5000)                // hold time refreshed, arrival time kept
        verify(Date.now() - s._causes["battery"].t > 500000)
        v.flying = false; v.armed = false; v.flightMode = "Loiter"        // landed: 60 s from the last hold
        verify(!s._holdCauses)
        compare(s.recentCause, "Battery low")                             // the S92 card still reads it at disarm
        s._causes["battery"].t = Date.now() - 61000; s._causes["battery"].h = Date.now() - 61000
        s._expireCauses()
        compare(s.recentCause, ""); verify(!s._warnTimer.running)
        v.textMessageReceived(1, 1, 2, "EKF Failsafe", "")
        v.armed = true                                                    // next flight starts clean
        compare(s.recentCause, ""); compare(s.recentReason, "")
    }
    // code review round 3: kinds of the same rank are kept apart; the app's own geofence / C2 texts are skipped;
    // a "cleared" line counts at any severity; another drone starts clean
    function test_cause_kinds_app_messages_and_vehicle_change() {
        v.textMessageReceived(1, 1, 2, "EKF Failsafe", "")
        v.textMessageReceived(1, 1, 2, "GPS Glitch", "")
        v.textMessageReceived(1, 1, 6, "GPS Glitch cleared", "")          // info severity still clears the GPS kind
        compare(s.recentCause, "GPS or position lost")                     // the EKF failsafe stays
        compare(s.recentWarning, "EKF Failsafe")
        s._clearCause()
        v.geoFenceAlertTierChanged(1)                                     // app geofence margin alert (Vehicle.cc)
        v.textMessageReceived(1, 1, 4, "Approaching geofence margin", "")
        compare(s.recentCause, "")
        v.geoFenceAlertTierChanged(3)                                     // breach (from FENCE_STATUS): the fence cause
        v.textMessageReceived(1, 1, 3, "지오펜스 위반: boundary", "")       // translated text, no regex needed
        compare(s.recentCause, "Geofence reached")
        v.geoFenceAlertTierChanged(0)                                     // "Exited breach area": not a cause, keeps it
        v.textMessageReceived(1, 1, 6, "Exited breach area", "")
        compare(s.recentCause, "Geofence reached")
        s._clearCause()
        v.textMessageReceived(1, 1, 4, qsTranslate("Vehicle", "C2 link quality degraded"), "")
        compare(s.recentCause, "")
        v.textMessageReceived(1, 1, 4, "Fence breach", "")                // the FC's own fence line counts
        compare(s.recentCause, "Geofence reached")
        s.vehicle = createTemporaryObject(vehicleComp, tc)                 // another active drone
        compare(s.recentCause, "")
    }
    // code review round 4: real ArduCopter strings
    function test_cause_real_arducopter_strings() {
        v.textMessageReceived(1, 1, 2, "GPS Glitch or Compass error", "")
        compare(s.recentCause, "GPS or position lost")
        v.textMessageReceived(1, 1, 2, "Glitch cleared", "")
        compare(s.recentCause, "")
        v.textMessageReceived(1, 1, 2, "EKF Failsafe: changed to Land Mode", "")
        compare(s.recentCause, "GPS or position lost")
        compare(s.recentWarning, "EKF Failsafe: changed to Land Mode")
        v.textMessageReceived(1, 1, 4, "EKF primary changed:1", "")
        compare(s.recentWarning, "EKF Failsafe: changed to Land Mode")
    }
    // round 4: equal-rank causes keep their arrival order across a hold
    function test_cause_tie_after_hold() {
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 2, "EKF variance", "")
        s._causes["ekf"].t = Date.now() - 5000
        v.textMessageReceived(1, 1, 2, "GPS Glitch or Compass error", "")
        v.flightMode = "RTL"
        s._expireCauses()
        v.flying = false; v.armed = false; v.flightMode = "Loiter"
        s._refreshCause()
        compare(s.recentWarning, "GPS Glitch or Compass error")        // the newest of rank 8
    }
    // round 6: the vehicle's own autopilot component id; "clear" only as a whole word
    function test_cause_component_id_and_clear_word() {
        v.defaultComponentId = 2
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")
        compare(s.recentCause, "")
        v.textMessageReceived(1, 2, 4, "Battery 1 is low", "")
        compare(s.recentCause, "Battery low")
        v.textMessageReceived(1, 2, 4, "Terrain clearance low", "")       // "clearance" is not "cleared"
        compare(s._causes["terrain"] !== undefined, true)
        compare(s._causes["battery"] !== undefined, true)
    }
    // round 7: "RC" only as a word; "OK" only in "Battery n OK"; an unrecognised warning is not held
    function test_cause_round7() {
        v.textMessageReceived(1, 1, 4, "Arc fault on ESC", "")
        compare(s.recentCause, "Warning — see the messages (bell)")
        v.textMessageReceived(1, 1, 4, "RC3 failsafe", "")
        compare(s.recentCause, "Controller signal lost")
        s._clearCause()
        v.textMessageReceived(1, 1, 4, "Battery 1 OK", "")
        compare(s.recentCause, "")
        v.textMessageReceived(1, 1, 4, "GPS 1: ok, glitch", "")
        compare(s.recentCause, "GPS or position lost")
        s._clearCause()
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 4, "Something unrelated", "")
        s._causes["other"].t = Date.now() - 61000
        v.flightMode = "RTL"                                              // held: but not the "other" warning
        compare(s.recentCause, "")
    }
    // round 8: only causes from shortly before the return are held; FC text unescaped; "position" tighter
    function test_cause_round8() {
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 4, "Vibration compensation ON", "")
        s._causes["vibration"].t = Date.now() - 40000                     // 40 s before the return
        v.flightMode = "RTL"
        compare(s.recentCause, "")                                        // dropped when the return began
        v.textMessageReceived(1, 1, 4, "Batt voltage &lt; 10.5V", "")
        compare(s.recentWarning, "Batt voltage < 10.5V")
        s._clearCause()
        v.textMessageReceived(1, 1, 4, "Mode change to Loiter failed: requires position", "")
        compare(s.recentCause, "Warning — see the messages (bell)")
    }
    // round 9: a cause from before the hold window cannot outrank the real one during the return
    function test_cause_round9() {
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 4, "Bad compass health", "")
        s._causes["compass"].t = Date.now() - 30000
        v.textMessageReceived(1, 1, 2, "Battery 1 is low", "")
        v.flightMode = "RTL"
        compare(s.recentCause, "Battery low")
    }
    // round 10: an unrecognised failsafe at the return is held; a cause held in an earlier return is not re-held
    function test_cause_round10() {
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 2, "Dead Reckoning failsafe", "")
        v.flightMode = "RTL"
        compare(s.recentCause, "Warning — see the messages (bell)")
        compare(s.recentWarning, "Dead Reckoning failsafe")
        v.flightMode = "Loiter"                                           // pilot takes over, flies on
        s._causes["other"].t = Date.now() - 30000; s._causes["other"].h = Date.now() - 30000
        v.flightMode = "RTL"                                              // manual return 30 s later
        compare(s.recentCause, "")
    }
    // round 11: a paused return is the same return; an app-only geofence breach is not a cause
    function test_cause_round11() {
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 2, "Battery 1 is low", "")
        v.flightMode = "RTL"
        s._causes["battery"].t = Date.now() - 60000
        v.flightMode = "Brake"                                            // pilot pauses the return
        v.flightMode = "RTL"                                              // and returns again
        compare(s.recentCause, "Battery low")
        v.flightMode = "Loiter"
        s._clearCause()
        v.fcFenceBreach = false
        v.geoFenceAlertTierChanged(3)
        v.textMessageReceived(1, 1, 3, "GeoFence breach: boundary", "")
        compare(s.recentCause, "")
    }
    // ---- Resume only after a pause that interrupted the mission (tablet check 2026-12-23: take off, Pause, Resume
    // started the drone's stored mission)
    function test_pausedInMission_only_after_mission() {
        v.armed = true; v.flying = true
        v.flightMode = "Guided"                                           // take-off from the app, no mission
        v.flightMode = "Brake"
        verify(s.paused)
        verify(!s.pausedInMission, "a pause after a take-off is not a paused mission")
        v.flightMode = "Auto"                                             // mission
        v.flightMode = "Brake"
        verify(s.pausedInMission, "a pause during the mission")
        v.flightMode = "Guided"                                           // Go here from the pause: the mission is left
        v.flightMode = "Brake"
        verify(!s.pausedInMission, "a pause after Go here is not a paused mission")
        v.flightMode = "Auto"
        v.flightMode = "RTL"                                              // return from the mission, then Pause
        v.flightMode = "Brake"
        verify(!s.pausedInMission, "a pause during a return is not a paused mission")
        v.flightMode = "Auto"
        v.flightMode = "Brake"
        v.armed = false; v.flying = false                                 // landed: nothing kept for the next flight
        v.armed = true; v.flying = true
        v.flightMode = "Guided"; v.flightMode = "Brake"
        verify(!s.pausedInMission, "a new flight starts without the latch")
        v.armed = false; v.flying = false; v.flightMode = "Loiter"
    }
    // ---- Tuleap bug #28594: return reason in edge cases (code review round 12)
    // 1. RTL -> Brake keeps the return latch, so a long pause and a new return keep the cause
    function test_bug28594_pause_keeps_latch() {
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")
        v.flightMode = "RTL"
        verify(s._returnLatch); verify(s._holdCauses)
        v.flightMode = "Brake"
        verify(s._returnLatch, "Pause during a return keeps the latch")
        verify(s._holdCauses, "the hold goes on while paused")
        s._holdSince = Date.now() - 20000                                 // paused for 20 s
        s._causes["battery"].h = Date.now() - 20000
        s._expireCauses()                                                 // timer tick while paused: still held
        compare(s.recentCause, "Battery low")
        v.flightMode = "RTL"
        compare(s.recentCause, "Battery low")
        v.flightMode = "Loiter"                                           // the pilot flies on: latch and hold end
        verify(!s._returnLatch); verify(!s._holdCauses)
        v.flightMode = "Brake"
        verify(!s._holdCauses, "a pause outside a return is not a hold")
    }
    // 2. a "... cleared" line does not remove the cause that started the return; later causes still clear
    function test_bug28594_cleared_keeps_start_cause() {
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 2, "Radio Failsafe", "")
        v.flightMode = "RTL"
        v.textMessageReceived(1, 1, 6, "Radio Failsafe Cleared", "")
        compare(s.recentCause, "Controller signal lost")
        s._holdSince = Date.now() - 10000                                 // 10 s into the return
        v.textMessageReceived(1, 1, 4, "GPS Glitch", "")                  // not a start cause
        verify(!s._isStartCause(s._causes["gps"]))
        compare(s.recentCause, "Controller signal lost")
        v.textMessageReceived(1, 1, 6, "GPS Glitch cleared", "")
        verify(s._causes["gps"] === undefined, "a later cause is still cleared")
        v.flying = false; v.armed = false; v.flightMode = "Loiter"         // landed: S92 reads the start cause
        compare(s.recentCause, "Controller signal lost")
    }
    // 3. an event-only FC fence breach (breach_count up, breach_status 0) is the fence cause
    function test_bug28594_fence_event_only() {
        v.fcFenceBreach = false
        v.fcFenceBreachCountChanged()
        compare(s.recentCause, "Geofence reached")
        compare(s.recentWarning, "")
        QGroundControl.corePlugin.advancedMode = true
        compare(s.recentReason, "Geofence reached", "no empty brackets in Advanced mode")
        v.geoFenceAlertTierChanged(3)                                     // the app's breach text follows
        v.textMessageReceived(1, 1, 3, "GeoFence breach: boundary", "")
        compare(s.recentWarning, "GeoFence breach: boundary")
        compare(s.recentReason, "Geofence reached (GeoFence breach: boundary)")
        QGroundControl.corePlugin.advancedMode = false
        s._clearCause()
        s._fcFenceBreachAt = Date.now() - 10000                           // an old event does not make an app breach the FC's
        v.geoFenceAlertTierChanged(3)
        v.textMessageReceived(1, 1, 3, "GeoFence breach: boundary", "")
        compare(s.recentCause, "")
    }
    // 3b. a fence event during a return fills in the text of the start cause, nothing else
    function test_bug28594_fence_event_in_return() {
        v.armed = true; v.flying = true; v.fcFenceBreach = false
        v.fcFenceBreachCountChanged()
        v.flightMode = "RTL"
        verify(s._isStartCause(s._causes["fence"]))
        v.geoFenceAlertTierChanged(3)
        v.textMessageReceived(1, 1, 3, "GeoFence breach: boundary", "")
        compare(s.recentWarning, "GeoFence breach: boundary")
    }
    // 4. a higher warning during the return does not replace the starting cause (also after disarm)
    function test_bug28594_higher_rank_does_not_replace() {
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")
        v.flightMode = "RTL"
        s._holdSince = Date.now() - 5000; s._causes["battery"].t = Date.now() - 6000
        v.textMessageReceived(1, 1, 2, "EKF Failsafe", "")                // 5 s into the return
        compare(s.recentCause, "Battery low")
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")            // a repeat keeps the start time
        verify(s._causes["battery"].t < Date.now() - 5000)
        v.flightMode = "Land"
        compare(s.recentCause, "Battery low")
        v.flying = false; v.armed = false; v.flightMode = "Loiter"
        compare(s.recentCause, "Battery low", "the S92 card shows the cause that started the return")
        v.armed = true
        compare(s.recentCause, "")
    }
    // 4b. no cause at the start: a warning during the return is shown; when the pilot flies on, rank rules again
    function test_bug28594_no_start_cause_and_fly_on() {
        v.armed = true; v.flying = true
        v.flightMode = "RTL"                                              // manual return
        s._holdSince = Date.now() - 5000
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")
        compare(s.recentCause, "Battery low")
        s._clearCause()
        v.flightMode = "Loiter"
        s._holdEndedAt = Date.now() - 6000
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")
        v.flightMode = "RTL"
        verify(s._isStartCause(s._causes["battery"]))
        v.flightMode = "Loiter"                                           // flies on: the mark stops counting after 5 s
        s._holdEndedAt = Date.now() - 6000
        verify(!s._isStartCause(s._causes["battery"]))
        v.textMessageReceived(1, 1, 2, "EKF Failsafe", "")
        compare(s.recentCause, "GPS or position lost")
    }
    // 5. another active drone resets latch, hold times and the app alert tier
    function test_bug28594_vehicle_change_resets() {
        v.armed = true; v.flying = true; v.flightMode = "RTL"
        v.geoFenceAlertTierChanged(3)
        verify(s._returnLatch); verify(s._holdSince > 0); compare(s._appTier, 3)
        var v2 = createTemporaryObject(vehicleComp, tc)
        s.vehicle = v2
        verify(!s._returnLatch); compare(s._holdSince, 0); compare(s._appTier, -1)
        compare(s.recentCause, "")
        v2.textMessageReceived(1, 1, 4, "Battery 1 is low", "")          // a stale app tier would skip this FC line
        compare(s.recentCause, "Battery low")
        s._clearCause()
        v2.armed = true; v2.flying = true; v2.flightMode = "Brake"
        verify(!s._holdCauses)
        v2.flightMode = "RTL"                                             // the new drone's return (within 5 s) gets its own start
        verify(s._holdSince > 0)
    }
    // code review (important): a new return 3 s after the pilot ended a GPS return is named by its own cause
    function test_new_return_after_takeover() {
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 2, "GPS Glitch", "")
        v.flightMode = "RTL"                                              // GPS failsafe return
        compare(s.recentCause, "GPS or position lost")
        verify(s._isStartCause(s._causes["gps"]))
        s._holdSince = Date.now() - 60000; s._causes["gps"].t = Date.now() - 61000
        v.flightMode = "Loiter"                                           // pilot takes over
        s._holdEndedAt = Date.now() - 3000                                // ... 3 s ago
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")
        v.flightMode = "RTL"                                              // battery failsafe return
        compare(s.recentCause, "Battery low")
        verify(!s._isStartCause(s._causes["gps"]))
        v.flying = false; v.armed = false; v.flightMode = "Loiter"         // S92 card at disarm
        compare(s.recentCause, "Battery low")
    }
    // a hold that comes back within 1 s (mode-switch binding order) is the same return
    function test_hold_blip_is_same_return() {
        v.armed = true; v.flying = true
        v.textMessageReceived(1, 1, 4, "Battery 1 is low", "")
        v.flightMode = "RTL"
        var since = s._holdSince
        s._holdSince = since - 30000; s._causes["battery"].t = since - 31000; since = s._holdSince
        v.flightMode = "Loiter"; v.flightMode = "RTL"                     // ends and comes back at once
        compare(s._holdSince, since)
        verify(s._isStartCause(s._causes["battery"]))
        v.textMessageReceived(1, 1, 2, "EKF Failsafe", "")
        compare(s.recentCause, "Battery low")
    }
    // code review nit: switching to another drone that is already returning starts its own hold window
    function test_vehicle_switch_while_returning() {
        v.armed = true; v.flying = true; v.flightMode = "RTL"
        verify(s._holdCauses)
        var v2 = createTemporaryObject(vehicleComp, tc)
        v2.armed = true; v2.flying = true; v2.flightMode = "RTL"
        s.vehicle = v2
        tryVerify(function() { return s._holdSince > 0 }, 1000, "hold window started for the new drone")
        v2.textMessageReceived(1, 1, 2, "Battery 1 is low", "")
        verify(s._isStartCause(s._causes["battery"]))
    }
    // random: mode sequences never leave a latch while disarmed, and a hold always has a start time
    function test_bug28594_random_modes() {
        var modes = ["Loiter", "RTL", "Smart RTL", "Land", "Brake", "Auto"]
        var texts = ["Battery 1 is low", "EKF Failsafe", "Radio Failsafe", "Radio Failsafe Cleared", "GPS Glitch cleared", "Crash: Disarming"]
        for (var i = 0; i < 3000; i++) {
            v.armed = Math.random() < 0.8
            v.flying = v.armed && Math.random() < 0.9
            v.flightMode = modes[Math.floor(Math.random() * modes.length)]
            if (Math.random() < 0.3) v.textMessageReceived(1, 1, Math.floor(Math.random() * 7), texts[i % texts.length], "")
            if (!v.armed) verify(!s._returnLatch)
            if (s._holdCauses) verify(s._holdSince > 0)
            if (s.recentCause !== "") verify(s._causeRank > 0)
        }
    }
    function test_random_states() {
        var modes = ["Loiter", "RTL", "Smart RTL", "Land", "Auto", "Brake", "Stabilize", ""]
        var allowed = ["disconnected", "lost", "returning", "flying", "ground"]
        for (var i = 0; i < 5000; i++) {
            v.vehicleLinkManager.communicationLost = Math.random() < 0.15
            v.armed = Math.random() < 0.6
            v.flying = v.armed && Math.random() < 0.7
            v.landing = Math.random() < 0.1
            v.flightMode = modes[Math.floor(Math.random() * modes.length)]
            v.pct = Math.random() < 0.05 ? NaN : Math.random() * 110 - 5
            v.gps.lock.rawValue = Math.floor(Math.random() * 7)
            v.gps.count.rawValue = Math.floor(Math.random() * 20)
            v.gps.hdop.rawValue = Math.random() * 5
            v.rcRSSI = Math.floor(Math.random() * 300) - 20
            verify(allowed.indexOf(s.state) >= 0, "state " + s.state)
            if (s.critical) verify(s.lost || s.returning, "critical only when lost or returning")
            if (s.readyToTakeOff) verify(s.connected && !s.armed && s.gpsLock >= 3)
            if (s.state === "lost") compare(s.linkLevel, "danger")
            if (s.missionActive || s.paused) verify(s.flying)
            verify(["off", "ok", "warn", "danger"].indexOf(s.batteryLevel) >= 0)
            verify(["Connected", "Strong", "Fair", "Weak", "Lost"].indexOf(s.linkText) >= 0, s.linkText)
        }
    }
    // ---- stress: vehicle object swapped many times (connect / disconnect)
    function test_stress_reconnect() {
        for (var i = 0; i < 2000; i++) {
            s.vehicle = (i % 2) ? null : v
            compare(s.state, (i % 2) ? "disconnected" : "ground")
        }
    }

    // ---- round 5 #12: height limit = min(app maximum, FENCE_ALT_MAX - FENCE_MARGIN) while the altitude fence is on
    function _setFence(enable, type, altMax, margin) {
        var p = {}
        p.FENCE_ENABLE  = createTemporaryObject(factComp, tc, { rawValue: enable })
        p.FENCE_TYPE    = createTemporaryObject(factComp, tc, { rawValue: type })
        p.FENCE_ALT_MAX = createTemporaryObject(factComp, tc, { rawValue: altMax })
        p.FENCE_MARGIN  = createTemporaryObject(factComp, tc, { rawValue: margin })
        globals.mockParams = p
        s.vehicle = null
        s.vehicle = v
    }
    function test_fence_ceiling() {
        _setFence(1, 7, 100, 2)
        tryCompare(s, "fenceCeilingM", 98)
        compare(s.maxAltM, Math.min(98, s.appMaxAltM))
        compare(s.maxAltByFence, 98 < s.appMaxAltM)
        globals.mockParams = null
    }
    function test_fence_ceiling_off() {
        _setFence(1, 6, 100, 2)          // no altitude bit
        verify(isNaN(s.fenceCeilingM))
        compare(s.maxAltM, s.appMaxAltM)
        verify(!s.maxAltByFence)
        _setFence(0, 7, 100, 2)          // fence off
        verify(isNaN(s.fenceCeilingM))
        _setFence(1, 7, 200, -5)         // negative margin counts as 0; above the app maximum the app limit stays
        tryCompare(s, "fenceCeilingM", 200)
        compare(s.maxAltM, s.appMaxAltM)
        verify(!s.maxAltByFence)
        globals.mockParams = null
    }
    function test_fence_ceiling_no_params() {
        globals.mockParams = null
        s.vehicle = null
        s.vehicle = v
        verify(isNaN(s.fenceCeilingM))
        compare(s.maxAltM, s.appMaxAltM)
    }

    // ---- bug #41548: S33 return-home preview (ArduCopter RTL: climb, fly home, wait, land; display only)
    function _setRtl(rtlAlt, rtlSpeed, extra) {
        var p = {}
        var vals = { RTL_ALT: rtlAlt, RTL_SPEED: rtlSpeed, WPNAV_SPEED: 1000, WPNAV_ACCEL: 250, WPNAV_SPEED_UP: 250,
                     WPNAV_SPEED_DN: 150, LAND_SPEED: 50, LAND_SPEED_HIGH: 0, LAND_ALT_LOW: 1000, RTL_LOIT_TIME: 5000,
                     RTL_ALT_FINAL: 0 }
        for (var k in extra) vals[k] = extra[k]
        for (var n in vals) p[n] = createTemporaryObject(factComp, tc, { rawValue: vals[n] })
        globals.mockParams = p
        s.vehicle = null
        s.vehicle = v
    }
    function test_rtl_preview() {
        _setRtl(5000, 500, {})             // 50 m, 5 m/s; drone at 40 m, 300 m from home
        tryCompare(s, "rtlAltM", 50)
        compare(s.homeDistM, 300)
        // 10 m up at 2.5 + 300 m at 5 (+ 5/2.5 s for speeding up and slowing down) + 5 s wait
        // + 40 m down at 1.5 + 10 m at 0.5 = 4 + 62 + 5 + 26.67 + 20
        compare(Math.round(s.rtlSeconds), 118)
        _setRtl(3000, 0, {})               // already above RTL_ALT: keeps 40 m; RTL_SPEED 0 = WPNAV_SPEED 10 m/s
        tryCompare(s, "rtlAltM", 40)
        compare(Math.round(s.rtlSeconds), Math.round(300 / 10 + 10 / 2.5 + 5 + 30 / 1.5 + 10 / 0.5))
        _setRtl(0, 500, {})                // RTL_ALT 0 = return at the current height
        tryCompare(s, "rtlAltM", 40)
        // short distance: never reaches full speed (2 * sqrt(d / a)); final altitude set: no landing
        v.distanceToHome.rawValue = 10
        _setRtl(4000, 500, { RTL_ALT_FINAL: 1000, RTL_LOIT_TIME: 0 })
        tryCompare(s, "rtlAltM", 40)
        compare(s.rtlSeconds, 2 * Math.sqrt(10 / 2.5) + 30 / 1.5)
        // LAND_SPEED_HIGH and LAND_ALT_LOW follow the drone (SITL Z01.08: LAND_ALT_LOW 1368, LAND_SPEED 54)
        _setRtl(4000, 500, { LAND_SPEED_HIGH: 300, LAND_ALT_LOW: 1368, LAND_SPEED: 54 })
        tryCompare(s, "rtlAltM", 40)
        compare(s.rtlSeconds, 2 * Math.sqrt(10 / 2.5) + 5 + (40 - 13.68) / 3 + 13.68 / 0.54)
        v.distanceToHome.rawValue = 300
        globals.mockParams = null
    }
    // ArduCopter compute_return_target: cone near home, RTL_CLIMB_MIN, altitude fence; rally points hide the preview
    function test_rtl_preview_target_alt() {
        v.altitudeRelative.rawValue = 5
        v.distanceToHome.rawValue = 4
        _setRtl(5000, 500, {})                                   // cone: 4 m x 3 = 12 m, not 50 m
        tryCompare(s, "rtlAltM", 12)
        _setRtl(5000, 500, { RTL_CONE_SLOPE: 0 })                // no cone (below 0.5)
        tryCompare(s, "rtlAltM", 50)
        _setRtl(1000, 500, { RTL_CLIMB_MIN: 1000, RTL_CONE_SLOPE: 0 })  // at least 5 + 10 m
        tryCompare(s, "rtlAltM", 15)
        v.distanceToHome.rawValue = 300
        _setRtl(5000, 500, { FENCE_ENABLE: 1, FENCE_TYPE: 1, FENCE_ALT_MAX: 30, FENCE_MARGIN: 2 })   // fence top 28 m
        tryCompare(s, "rtlAltM", 28)
        v.altitudeRelative.rawValue = 40                         // never below the current height
        _setRtl(5000, 500, { FENCE_ENABLE: 1, FENCE_TYPE: 1, FENCE_ALT_MAX: 30, FENCE_MARGIN: 2 })
        tryCompare(s, "rtlAltM", 40)
        _setRtl(5000, 500, {})
        verify(s.rtlToHome); verify(isFinite(s.rtlSeconds))
        _setRtl(5000, 500, { RALLY_TOTAL: 2 })                   // returns to a rally point: no preview
        verify(!s.rtlToHome); verify(isNaN(s.rtlSeconds))
        globals.mockParams = null
    }
    function test_rtl_preview_unknown() {
        globals.mockParams = null
        s.vehicle = null
        s.vehicle = v
        verify(isNaN(s.rtlAltM)); verify(isNaN(s.rtlSeconds))
        _setRtl(5000, 500, {})
        v.homePosition.isValid = false     // no home: no distance, no time
        verify(isNaN(s.homeDistM)); verify(isNaN(s.rtlSeconds))
        v.homePosition.isValid = true
        globals.mockParams = null
    }

    // ---- bug #41562: company firmware version from the FC banner (S58 / S68 / About)
    function test_company_fw_version() {
        compare(s.fwVersion, "")
        v.textMessageReceived(1, 1, 6, "AQ3F Z01.03.00A (43f79452)", "")
        compare(s.fwVersion, "Z01.03.00A")
        compare(s.fwText, "Z01.03.00A")
        v.textMessageReceived(1, 1, 6, "AQ3F Z01.08.00EASA (4c9b3258)", "")   // first one is kept
        compare(s.fwVersion, "Z01.03.00A")
        s.vehicle = null; s.vehicle = v                                       // another connection: read again
        compare(s.fwVersion, "")
        v.textMessageReceived(1, 100, 6, "CAM Z01.08.00 (4c9b3258)", "")      // not the flight controller
        compare(s.fwVersion, "")
        v.textMessageReceived(1, 1, 6, "ArduCopter V4.5.1 (4c9b3258)", "")    // stock ArduPilot: no company version
        compare(s.fwVersion, "")
        v.textMessageReceived(1, 1, 6, "Frame: QUAD/PLUS", "")
        compare(s.fwVersion, "")
        s._scanFwText("[13:50:19.530] Info: AQ3F Z01.08.00EASA (4c9b3258)<br/>[13:50:19.531] Info: Frame: QUAD")
        compare(s.fwVersion, "Z01.08.00EASA")                                 // parser: a banner inside other text
    }

    // ---- the drone model from the same banner (user report 2026-12-22: an AQUILA-2 showed AQUILA-3F)
    function test_company_model_from_banner() {
        s.vehicle = null; s.vehicle = v
        compare(s.productName, "")
        v.textMessageReceived(1, 1, 6, "AQ2 Z01.03.00A (43f79452)", "")
        compare(s.fwModel, "AQ2")
        compare(s.productName, "AQUILA-2")
        s.vehicle = null; s.vehicle = v
        compare(s.productName, "", "another connection: read again")
        v.textMessageReceived(1, 1, 6, "AQ3F Z01.08.00EASA (4c9b3258)", "")
        compare(s.productName, "AQUILA-3F")
        s.vehicle = null; s.vehicle = v
        v.textMessageReceived(1, 1, 6, "XY9 Z01.08.00 (4c9b3258)", "")
        compare(s.productName, "XY9", "an unknown code is shown as it is")
        s.vehicle = null; s.vehicle = v
        v.textMessageReceived(1, 1, 6, "AQ Z01.08.00 (4c9b3258)", "")
        compare(s.productName, "AQUILA", "SITL / board without an AQUILA name")
    }

    // ---- S121 geofence state (classic FENCE ON / OFF / PARAMS MISSING)
    // S123: the C2 link state from the core decides the link item (lost stays first)
    function test_link_quality() {
        v.rcRSSI = 255
        compare(s.linkLevel, "ok")
        v.linkQualityWarning = true; v.linkLossRecentPercent = 12
        compare(s.linkText, "Weak"); compare(s.linkLevel, "warn"); verify(s.linkWeak); compare(Math.round(s.linkLossPct), 12)
        v.linkQualityWarning = false; v.linkQualityCritical = true
        compare(s.linkText, "Very weak"); compare(s.linkLevel, "danger"); verify(s.linkVeryWeak)
        v.linkQualityCritical = false; v.linkLossRecentPercent = -1
        compare(s.linkLevel, "ok"); compare(s.linkLossPct, -1)
    }
    function test_fence_from_sys_status() {
        v.fcFenceBreach = false
        v.geoFenceActive = false                          // FENCE_ENABLE 0 ...
        v.sensorsPresentBits = 1048576; v.sensorsEnabledBits = 1048576   // ... but the drone reports the fence on (RC switch)
        verify(s.fenceOn); compare(s.fenceLevel, "ok"); compare(s.fenceText, "On")
        v.sensorsEnabledBits = 0
        verify(!s.fenceOn); compare(s.fenceLevel, "warn"); compare(s.fenceText, "Off")
    }
    // round 10 item 45: a failed fence / rally send leaves the drone's lists not confirmed: the fence chip says Check
    function test_fence_copy_not_confirmed() {
        v.fcFenceBreach = false; v.geoFenceParamsMissing = false; v.geoFenceActive = true
        v.sensorsPresentBits = 0; v.sensorsEnabledBits = 0
        globals.planMasterControllerFlyView = { missionController: { visualItems: { count: 1 } },
                                                geoFenceController: { copyNotConfirmed: false }, rallyPointController: { copyNotConfirmed: false } }
        compare(s.fenceLevel, "ok"); verify(!s.fenceNotConfirmed)
        globals.planMasterControllerFlyView = { missionController: { visualItems: { count: 1 } },
                                                geoFenceController: { copyNotConfirmed: false }, rallyPointController: { copyNotConfirmed: true } }
        verify(s.fenceNotConfirmed); compare(s.fenceLevel, "warn"); compare(s.fenceText, "Check")
        v.fcFenceBreach = true; v.fcFenceBreachCountChanged()
        compare(s.fenceLevel, "danger")
        v.fcFenceBreach = false; v.fcFenceBreachCountChanged()
        globals.planMasterControllerFlyView = null
        verify(!s.fenceNotConfirmed)
    }
    function test_fence_param_fallback_missing_breach() {
        v.fcFenceBreach = false
        v.geoFenceActive = true
        verify(s.fenceOn); compare(s.fenceLevel, "ok")
        v.geoFenceParamsMissing = true
        compare(s.fenceLevel, "warn"); compare(s.fenceText, "Check")
        v.fcFenceBreach = true; v.fcFenceBreachCountChanged()
        compare(s.fenceLevel, "danger"); compare(s.fenceText, "Breach")
        s.vehicle = null
        compare(s.fenceLevel, "off"); compare(s.fenceText, "—")
    }
}

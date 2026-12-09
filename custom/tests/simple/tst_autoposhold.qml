// Tuleap #9225: Stabilize at the start of a connection -> Position Hold on the ground at a 3D fix, once; a mode the
// pilot picks is kept (code review round 6 #8: the latch was set only by the switch itself)
// Code review 10 high re-run H7: after a reboot the decision waits for a new HEARTBEAT (mode) and a new GPS_RAW_INT (fix);
// the switch counts only when a heartbeat shows Position Hold (a refused switch is tried again, at most 3 times).
import QtQuick 2.12
import QtTest 1.12
import "../../res/Simple"

Item {
    id: root
    Component {
        id: vehComp
        QtObject {
            // flightMode = the mode the app asks for; hbMode = the mode the drone's HEARTBEAT reports (vs.mode)
            property string flightMode: "Stabilize"
            property string hbMode: ""
            Component.onCompleted: hbMode = flightMode
            property bool refuse: false                 // the drone refuses mode changes
            property int heartbeatSerial: 0
            property QtObject gps: QtObject { property int rawIntSerial: 0 }
            property int requests: 0                    // refused requests
            property bool _sync: false
            onFlightModeChanged: {
                if (_sync) return
                if (!refuse) { hbMode = flightMode; heartbeatSerial++ }
                else if (flightMode !== hbMode) { requests++; Qt.callLater(function() { flightMode = hbMode }) }
            }
            // a heartbeat from the drone (the real Vehicle.flightMode reads the heartbeat's mode)
            function hb(m) { if (m !== undefined) { hbMode = m; _sync = true; flightMode = m; _sync = false } heartbeatSerial++ }
            property bool apmFirmware: true
            property var flightModes: ["Stabilize", "Position Hold", "Loiter"]
            property QtObject missionResetMonitor: QtObject {
                property string rebootDetectedTime: ""
                signal rebootStateChanged()
            }
            function reboot(t) { missionResetMonitor.rebootDetectedTime = t; missionResetMonitor.rebootStateChanged() }
        }
    }
    Component {
        id: vsComp
        QtObject {
            property var vehicle: null
            readonly property bool present: !!vehicle
            property bool connected: true
            property bool armed: false
            property int gpsLock: 0
            readonly property string mode: present ? vehicle.hbMode : ""
        }
    }
    Component { id: aphComp; SimpleAutoPosHold { } }

TestCase {
    id: tc
    name: "SimpleAutoPosHold"
    when: windowShown

    property var v: null
    property var vsd: null
    property var aph: null
    property int switches: 0
    function make(startMode) {
        switches = 0
        v = createTemporaryObject(vehComp, tc, { flightMode: startMode })
        vsd = createTemporaryObject(vsComp, tc, { vehicle: v })
        aph = createTemporaryObject(aphComp, tc, { vs: vsd })
        aph.switched.connect(function() { tc.switches++ })
    }
    function gpsMsg(lock) { vsd.gpsLock = lock; v.gps.rawIntSerial++ }    // a GPS_RAW_INT from the drone

    function test_started_in_stabilize_switches_at_fix() {
        make("Stabilize")
        wait(0); compare(v.flightMode, "Stabilize", "not before the fix")
        vsd.gpsLock = 3
        tryCompare(v, "flightMode", "Position Hold")
        compare(switches, 1)
        v.flightMode = "Stabilize"                     // the pilot picks Stabilize again: kept
        wait(50); compare(v.flightMode, "Stabilize")
    }
    // code review 10 #19: the Vehicle stays after a battery swap / reboot; the drone starts again in Stabilize
    function test_reboot_starts_again() {
        make("Stabilize")
        vsd.gpsLock = 3
        tryCompare(v, "flightMode", "Position Hold")
        v.reboot("2026-12-08T18:00:00")
        v.hb("Stabilize")                              // battery swap: the drone boots in Stabilize
        gpsMsg(0)
        wait(50); compare(v.flightMode, "Stabilize", "not before the fix")
        gpsMsg(3)
        tryCompare(v, "flightMode", "Position Hold")
        compare(switches, 2)
    }
    // H7: at the reboot the app still holds the drone's old mode (Position Hold) and its old fix: the decision must wait
    // for the first heartbeat after the reboot (Stabilize) and a new fix
    function test_reboot_waits_for_new_heartbeat() {
        make("Stabilize")
        vsd.gpsLock = 3
        tryCompare(v, "hbMode", "Position Hold")
        v.reboot("2026-12-09T10:00:00")              // old values still shown: Position Hold, fix 3
        wait(50)
        v.hb("Stabilize")                              // first heartbeat after the reboot
        gpsMsg(0)                                      // GPS not ready yet after the reboot
        wait(50); compare(v.hbMode, "Stabilize", "not before a new fix")
        gpsMsg(3)
        tryCompare(v, "hbMode", "Position Hold")
        compare(switches, 2)
    }
    // H7: the old fix (3) must not switch a rebooted drone that has no fix yet
    function test_reboot_ignores_old_fix() {
        make("Loiter")
        vsd.gpsLock = 3
        v.flightMode = "Stabilize"                     // the pilot's choice: kept
        wait(50); compare(switches, 0)
        v.reboot("2026-12-09T10:00:00")
        v.hb("Stabilize")                              // rebooted drone starts in Stabilize; no GPS message yet
        wait(100)
        compare(v.hbMode, "Stabilize", "old fix not used")
        compare(switches, 0)
        gpsMsg(3)
        tryCompare(v, "hbMode", "Position Hold")
        compare(switches, 1)
    }
    // H7: the switch counts only when the drone reports Position Hold; a refused switch is tried again (max 3)
    function test_refused_switch_not_reported() {
        make("Stabilize")
        v.refuse = true
        vsd.gpsLock = 3
        wait(50)
        compare(v.requests, 1)
        compare(switches, 0, "no toast before the drone confirms")
        v.refuse = false
        for (var i = 0; i < 6; i++) { v.hb(); wait(5) }                // still Stabilize after 5 heartbeats: try again
        tryCompare(v, "hbMode", "Position Hold")
        compare(switches, 1)
    }
    function test_refused_three_times_gives_up() {
        make("Stabilize")
        v.refuse = true
        vsd.gpsLock = 3
        for (var i = 0; i < 30; i++) { v.hb("Stabilize"); wait(5) }
        compare(v.requests, 3, "three tries")
        compare(switches, 0)
        compare(v.hbMode, "Stabilize")
    }
    function test_reboot_into_another_mode_stays() {
        make("Loiter")
        vsd.gpsLock = 3
        v.reboot("2026-12-08T18:00:00")
        v.flightMode = "Stabilize"                     // first mode after the reboot was Loiter, then the pilot chose
        wait(50); compare(v.flightMode, "Stabilize")
    }
    function test_started_in_another_mode_never_switches() {
        make("Loiter")
        vsd.gpsLock = 3
        v.flightMode = "Stabilize"                     // the pilot picks Stabilize on the ground later
        wait(50)
        compare(v.flightMode, "Stabilize")
        compare(switches, 0)
    }
    function test_pilot_choice_before_the_fix_is_kept() {
        make("Stabilize")
        v.flightMode = "Loiter"; v.flightMode = "Stabilize"
        vsd.gpsLock = 3
        wait(50)
        compare(v.flightMode, "Stabilize")
        compare(switches, 0)
    }
    function test_armed_before_the_fix_is_kept() {
        make("Stabilize")
        vsd.armed = true; vsd.armed = false
        vsd.gpsLock = 3
        wait(50)
        compare(v.flightMode, "Stabilize")
    }
    function test_new_connection_decides_again() {
        make("Loiter")
        var v2 = createTemporaryObject(vehComp, tc, { flightMode: "Stabilize" })
        vsd.vehicle = v2
        vsd.gpsLock = 3
        tryCompare(v2, "flightMode", "Position Hold")
    }
    function test_not_arducopter_or_no_poshold() {
        make("Stabilize")
        var v2 = createTemporaryObject(vehComp, tc, { flightMode: "Stabilize", flightModes: ["Stabilize", "Loiter"] })
        vsd.vehicle = v2
        vsd.gpsLock = 3
        wait(50)
        compare(v2.flightMode, "Stabilize", "no Position Hold mode")
    }
}
}

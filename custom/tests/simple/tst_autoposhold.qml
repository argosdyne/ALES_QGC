// Tuleap #9225: Stabilize at the start of a connection -> Position Hold on the ground at a 3D fix, once; a mode the
// pilot picks is kept (code review round 6 #8: the latch was set only by the switch itself)
import QtQuick 2.12
import QtTest 1.12
import "../../res/Simple"

Item {
    id: root
    Component {
        id: vehComp
        QtObject {
            property string flightMode: "Stabilize"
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
            readonly property string mode: present ? vehicle.flightMode : ""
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
        vsd.gpsLock = 0
        v.flightMode = "Stabilize"                     // battery swap: the drone boots in Stabilize
        v.reboot("2026-12-08T18:00:00")
        wait(50); compare(v.flightMode, "Stabilize", "not before the fix")
        vsd.gpsLock = 3
        tryCompare(v, "flightMode", "Position Hold")
        compare(switches, 2)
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

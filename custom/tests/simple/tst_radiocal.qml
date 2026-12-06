// S81 stick calibration: the drone refuses arming while the sheet is open (code review round 5 #6)
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    Component {
        id: vehComp
        QtObject {
            property int defaultComponentId: 1
            property var calls: []
            function sendCommand(comp, cmd, showError, p1, p2, p3, p4, p5, p6, p7) {
                var c = calls.slice(); c.push({ comp: comp, cmd: cmd, p4: p4, others: p1 + p2 + p3 + p5 + p6 + p7 }); calls = c
            }
        }
    }
    Component { id: calComp; SimpleRadioCal { } }

TestCase {
    id: tc
    name: "SimpleRadioCal"
    when: windowShown

    function openSheet(cal) { cal.open(); tryCompare(cal, "opened", true) }

    function test_open_and_cancel() {
        var v = createTemporaryObject(vehComp, tc)
        var cal = createTemporaryObject(calComp, root, { vehicle: v, values: [1500, 1500, 1100, 1500] })
        openSheet(cal)
        compare(v.calls.length, 1)
        compare(v.calls[0].cmd, 241); compare(v.calls[0].p4, 1); compare(v.calls[0].others, 0)
        findChild(cal.contentItem, "radioCalCancel").clicked()
        tryCompare(cal, "visible", false)
        compare(v.calls.length, 2)
        compare(v.calls[1].cmd, 241); compare(v.calls[1].p4, 0); compare(v.calls[1].others, 0)
    }
    function test_closed_once_sends_one_end() {
        var v = createTemporaryObject(vehComp, tc)
        var cal = createTemporaryObject(calComp, root, { vehicle: v })
        openSheet(cal)
        cal.close(); tryCompare(cal, "visible", false)
        cal.destroy(); wait(0)
        compare(v.calls.length, 2, "no second end after the close")
    }
    function test_destroyed_while_open() {
        var v = createTemporaryObject(vehComp, tc)
        var cal = calComp.createObject(root, { vehicle: v })
        openSheet(cal)
        cal.destroy(); wait(0)
        compare(v.calls.length, 2)
        compare(v.calls[1].p4, 0)
    }
    function test_vehicle_switch_ends_on_the_old_drone() {
        var a = createTemporaryObject(vehComp, tc), b = createTemporaryObject(vehComp, tc)
        var cal = createTemporaryObject(calComp, root, { vehicle: a })
        openSheet(cal)
        cal.vehicle = b
        tryCompare(cal, "visible", false)
        compare(a.calls.length, 2); compare(a.calls[1].p4, 0)
        compare(b.calls.length, 0, "nothing to the new drone")
    }
    function test_no_vehicle() {
        var cal = createTemporaryObject(calComp, root, { vehicle: null })
        openSheet(cal)
        cal.close(); tryCompare(cal, "visible", false)   // no error without a drone
    }
}
}

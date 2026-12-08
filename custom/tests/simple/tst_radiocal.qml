// S81 stick calibration: the drone refuses arming while the sheet is open, and only after it answered
// (code review round 5 #6, round 6 #1: one 241 without retry, answer not read, duplicates dropped)
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    // vehicle double: records 241 commands; the test answers with mavCommandResult like Vehicle does
    Component {
        id: vehComp
        QtObject {
            property int defaultComponentId: 1
            property var calls: []
            property int n: 0
            signal mavCommandResult(int vehicleId, int targetComponent, int command, int ackResult, int failureCode)
            function sendCommand(comp, cmd, showError, p1, p2, p3, p4, p5, p6, p7) {
                var c = calls.slice(); c.push({ cmd: cmd, p4: p4, others: p1 + p2 + p3 + p5 + p6 + p7 }); calls = c; n = c.length
            }
            function answer()   { mavCommandResult(1, 1, 241, 3, 0) }   // UNSUPPORTED, applied (ArduPilot)
            function noAnswer() { mavCommandResult(1, 1, 241, 4, 1) }
            function dup()      { mavCommandResult(1, 1, 241, 4, 2) }
            function last()     { return calls[calls.length - 1] }
        }
    }
    Component { id: linkComp; SimpleRcCal { } }
    Component { id: calComp;  SimpleRadioCal { } }
    // radio page double: RCn_MIN / MAX / TRIM and RCMAP_* facts (sticks on 1-4, throttle 3)
    Component {
        id: pageComp
        QtObject {
            property var facts: ({})
            function nameOf(ch) { return "Ch " + (ch + 1) }
            function p(n) {
                if (!facts[n]) {
                    var init = n === "RCMAP_ROLL" ? 1 : n === "RCMAP_PITCH" ? 2 : n === "RCMAP_THROTTLE" ? 3 : n === "RCMAP_YAW" ? 4
                             : /_TRIM$/.test(n) ? 1500 : /_MIN$/.test(n) ? 1100 : 1900
                    var f = Qt.createQmlObject("import QtQuick 2.12; QtObject { property var rawValue }", root)
                    f.rawValue = init; facts[n] = f
                }
                return facts[n]
            }
        }
    }

TestCase {
    id: tc
    name: "SimpleRadioCal"
    when: windowShown

    // ---- SimpleRcCal: answer read, retries, newest wish wins
    function test_start_confirmed_by_any_answer() {
        var v = createTemporaryObject(vehComp, tc), l = createTemporaryObject(linkComp, tc, { vehicle: v })
        l.start()
        compare(v.calls.length, 1); compare(v.last().cmd, 241); compare(v.last().p4, 1); compare(v.last().others, 0)
        verify(!l.active, "not before the answer")
        v.answer()
        verify(l.active)
        l.end()
        compare(v.last().p4, 0)
        verify(!l.active)
        v.answer()
        verify(l.confirmed); compare(l.target, null)
    }
    function test_no_answer_is_retried_then_failed() {
        var v = createTemporaryObject(vehComp, tc), l = createTemporaryObject(linkComp, tc, { vehicle: v })
        l.start()
        for (var i = 1; i < l.maxTries; i++) {
            v.noAnswer()
            tryCompare(v, "n", i + 1, 3000)
            compare(v.last().p4, 1)
        }
        v.noAnswer()
        verify(l.failed); verify(!l.active)
        wait(1300); compare(v.calls.length, l.maxTries, "no more tries")
    }
    function test_duplicate_is_sent_again() {
        var v = createTemporaryObject(vehComp, tc), l = createTemporaryObject(linkComp, tc, { vehicle: v })
        l.start()
        v.dup()                                    // another 241 was waiting: ours did not go out
        tryCompare(v, "n", 2, 3000)
        v.answer()
        verify(l.active)
    }
    function test_reopen_while_end_waits() {
        var v = createTemporaryObject(vehComp, tc), l = createTemporaryObject(linkComp, tc, { vehicle: v })
        l.start(); v.answer()
        l.end()                                    // end in flight
        l.start()                                  // reopened at once: nothing sent until the end is answered
        compare(v.calls.length, 2)
        v.answer()                                 // answer for the end: the start goes out now
        compare(v.calls.length, 3); compare(v.last().p4, 1)
        verify(!l.active)
        v.answer()
        verify(l.active)
    }
    function test_lost_end_is_retried() {
        var v = createTemporaryObject(vehComp, tc), l = createTemporaryObject(linkComp, tc, { vehicle: v })
        l.start(); v.answer(); l.end()
        v.noAnswer()
        tryCompare(v, "n", 3, 3000)
        compare(v.last().p4, 0)
        v.answer()
        compare(l.target, null)
    }
    function test_vehicle_switch_ends_on_the_old_drone() {
        var a = createTemporaryObject(vehComp, tc), b = createTemporaryObject(vehComp, tc)
        var l = createTemporaryObject(linkComp, tc, { vehicle: a })
        l.start(); a.answer()
        l.vehicle = b
        compare(a.last().p4, 0, "end to the old drone")
        compare(b.calls.length, 0, "nothing to the new drone")
        a.answer()
        compare(l.target, null)
    }

    // ---- the sheet
    function openSheet(cal) { cal.open(); tryCompare(cal, "opened", true) }
    function test_sheet_waits_for_the_answer() {
        var v = createTemporaryObject(vehComp, tc), l = createTemporaryObject(linkComp, tc, { vehicle: v })
        var cal = createTemporaryObject(calComp, root, { vehicle: v, rcLink: l, values: [1500, 1500, 1100, 1500] })
        openSheet(cal)
        var next = findChild(cal.contentItem, "radioCalNext")
        verify(!next.enabled_, "Next waits for the drone")
        verify(String(findChild(cal.contentItem, "radioCalArmNote").text).indexOf("Telling") >= 0)
        v.answer()
        verify(next.enabled_)
        verify(String(findChild(cal.contentItem, "radioCalArmNote").text).indexOf("refuses") >= 0)
        findChild(cal.contentItem, "radioCalCancel").clicked()
        tryCompare(cal, "visible", false)
        compare(v.last().p4, 0)
    }
    function test_sheet_no_answer_warns() {
        var v = createTemporaryObject(vehComp, tc), l = createTemporaryObject(linkComp, tc, { vehicle: v })
        var cal = createTemporaryObject(calComp, root, { vehicle: v, rcLink: l, values: [1500] })
        openSheet(cal)
        for (var i = 0; i < l.maxTries; i++) { v.noAnswer(); if (i < l.maxTries - 1) tryCompare(v, "n", i + 2, 3000) }
        verify(findChild(cal.contentItem, "radioCalNoAnswer").visible)
        verify(!findChild(cal.contentItem, "radioCalNext").enabled_)
    }
    function test_sheet_destroyed_while_open() {
        var v = createTemporaryObject(vehComp, tc), l = createTemporaryObject(linkComp, tc, { vehicle: v })
        var cal = calComp.createObject(root, { vehicle: v, rcLink: l })
        openSheet(cal); v.answer()
        cal.destroy(); wait(0)
        compare(v.last().p4, 0)
        v.noAnswer()                               // the end is retried after the sheet is gone
        tryCompare(v, "n", 3, 3000)
        compare(v.last().p4, 0)
    }
    // code review 10 #39: trims only for the four sticks, from step 1, with a centre check; a knob or switch keeps its
    // trim (moved inside its new range when needed)
    function runCal(cal, v, centre, sweepLo, sweepHi) {
        openSheet(cal); v.answer()
        cal.values = centre
        cal.next()
        cal.values = sweepLo
        cal.values = sweepHi
        cal.next()
    }
    function test_trims_only_for_sticks() {
        var v = createTemporaryObject(vehComp, tc), l = createTemporaryObject(linkComp, tc, { vehicle: v })
        var pg = createTemporaryObject(pageComp, tc)
        var cal = createTemporaryObject(calComp, root, { vehicle: v, rcLink: l, page: pg, count: 6, throttleCh: 2 })
        runCal(cal, v, [1510, 1490, 1000, 1505, 1950, 1000],
                       [1000, 1000, 1000, 1000, 1000, 1000],
                       [2000, 2000, 2000, 2000, 2000, 2000])
        cal.save()
        compare(pg.p("RC1_TRIM").rawValue, 1510)
        compare(pg.p("RC2_TRIM").rawValue, 1490)
        compare(pg.p("RC3_TRIM").rawValue, 1000, "throttle trim = its minimum")
        compare(pg.p("RC4_TRIM").rawValue, 1505)
        compare(pg.p("RC5_TRIM").rawValue, 1500, "a knob at its end in step 1 keeps its trim")
        compare(pg.p("RC5_MIN").rawValue, 1000); compare(pg.p("RC5_MAX").rawValue, 2000)
        compare(pg.p("RC6_TRIM").rawValue, 1500)
    }
    function test_old_trim_outside_new_range_is_centred() {
        var v = createTemporaryObject(vehComp, tc), l = createTemporaryObject(linkComp, tc, { vehicle: v })
        var pg = createTemporaryObject(pageComp, tc)
        pg.p("RC5_TRIM").rawValue = 900
        var cal = createTemporaryObject(calComp, root, { vehicle: v, rcLink: l, page: pg, count: 5, throttleCh: 2 })
        runCal(cal, v, [1500, 1500, 1000, 1500, 1200], [1000, 1000, 1000, 1000, 1200], [2000, 2000, 2000, 2000, 1800])
        cal.save()
        compare(pg.p("RC5_TRIM").rawValue, 1500)
    }
    function test_stick_off_centre_is_refused() {
        var v = createTemporaryObject(vehComp, tc), l = createTemporaryObject(linkComp, tc, { vehicle: v })
        var pg = createTemporaryObject(pageComp, tc)
        var cal = createTemporaryObject(calComp, root, { vehicle: v, rcLink: l, page: pg, count: 4, throttleCh: 2 })
        runCal(cal, v, [1800, 1500, 1000, 1500], [1000, 1000, 1000, 1000], [2000, 2000, 2000, 2000])
        cal.save()
        compare(pg.p("RC1_TRIM").rawValue, 1500, "nothing written")
        compare(pg.p("RC1_MIN").rawValue, 1100)
        verify(cal.visible, "the sheet stays open")
        verify(String(cal.saved).indexOf("Ch 1") >= 0)
    }
    function test_sheet_without_link_cannot_start() {
        var cal = createTemporaryObject(calComp, root, { vehicle: null, values: [1500] })
        openSheet(cal)
        verify(!findChild(cal.contentItem, "radioCalNext").enabled_)
        cal.close(); tryCompare(cal, "visible", false)
    }
}
}

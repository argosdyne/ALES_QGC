// Joystick rules (core src/Joystick/JoystickHelpers.h), code review round 3 #6 / #12:
// axis range with a zero-length calibration, dial calibration check, and the EasyGripper M button hold rule (2 s in
// every mode, code review round 5 #3). Uses the joystickTest hooks of the test runner (main.cpp).
import QtQuick 2.12
import QtTest 1.12

TestCase {
    name: "Joystick"

    // ---- #12: axis range ----
    function test_fullRange() {
        // default calibration -32767 .. 32767, centre 0
        compare(joystickTest.adjustRange(0, -32767, 32767, 0, 0, false, false), 0)
        fuzzyCompare(joystickTest.adjustRange(32767, -32767, 32767, 0, 0, false, false), 1, 1e-6)
        fuzzyCompare(joystickTest.adjustRange(-32767, -32767, 32767, 0, 0, false, false), -1, 1e-6)
        fuzzyCompare(joystickTest.adjustRange(16383, -32767, 32767, 0, 0, false, false), 0.5, 1e-3)
        fuzzyCompare(joystickTest.adjustRange(16383, -32767, 32767, 0, 0, true, false), -0.5, 1e-3)
    }
    function test_deadband() {
        compare(joystickTest.adjustRange(500, -32767, 32767, 0, 1000, false, true), 0)
        compare(joystickTest.adjustRange(-500, -32767, 32767, 0, 1000, false, true), 0)
        fuzzyCompare(joystickTest.adjustRange(32767, -32767, 32767, 0, 1000, false, true), 1, 1e-6)
    }
    function test_zeroCalibrationReadsZero() {
        // what the stick calibration stored for the EasyGripper dials: min = max = trim = 0
        var values = [-32767, -100, 0, 1, 100, 32767]
        for (var i = 0; i < values.length; i++) {
            var v = joystickTest.adjustRange(values[i], 0, 0, 0, 0, false, false)
            verify(!isNaN(v), "NaN for " + values[i])
            compare(v, 0, "value " + values[i])
            compare(joystickTest.adjustRange(values[i], 0, 0, 0, 0, false, true), 0, "deadband " + values[i])
        }
    }
    function test_oneSideMissing() {
        // max = centre: the upper side reads 0, the lower side still works
        compare(joystickTest.adjustRange(20000, -32767, 0, 0, 0, false, false), 0)
        fuzzyCompare(joystickTest.adjustRange(-32767, -32767, 0, 0, 0, false, false), -1, 1e-6)
        // deadband as large as the side
        compare(joystickTest.adjustRange(20000, -32767, 1000, 0, 1000, false, true), 0)
    }
    // code review 8, cut C3: a throttle calibrated with its centre at the bottom reads 0 % at the bottom, not 50 %
    function test_throttleCentreAtEndStop() {
        fuzzyCompare(joystickTest.adjustThrottleRange(-32767, -32767, 32767, -32767, 0, false, false), -1, 1e-4)
        fuzzyCompare(joystickTest.adjustThrottleRange(32767, -32767, 32767, -32767, 0, false, false), 1, 1e-4)
        fuzzyCompare(joystickTest.adjustThrottleRange(0, -32767, 32767, -32767, 0, false, false), 0, 1e-3)
        fuzzyCompare(joystickTest.adjustThrottleRange(-32767, -32767, 32767, 32767, 0, false, false), -1, 1e-4)
        // a normal centre is kept
        fuzzyCompare(joystickTest.adjustThrottleRange(16000, -32767, 32767, 0, 0, false, false), 16000 / 32767, 1e-4)
        // nothing calibrated: still 0
        compare(joystickTest.adjustThrottleRange(100, 0, 0, 0, 0, false, false), 0)
    }
    function test_calibrationUnusable() {
        verify(joystickTest.calibrationUnusable(0, 0, 0, 0))
        verify(joystickTest.calibrationUnusable(-32767, 0, 0, 0))
        verify(joystickTest.calibrationUnusable(-32767, 500, 0, 500))
        verify(!joystickTest.calibrationUnusable(-32767, 32767, 0, 0))
        verify(!joystickTest.calibrationUnusable(-20000, 25000, 1000, 200))
    }

    // ---- round 5 #3 (user 2026-12-06): M needs the 2 s hold in every mode, also Auto (a mission's own RTL leg) ----
    function test_mHoldEveryMode() {
        var modes = ["Position Hold", "Guided", "Loiter", "Auto", "Altitude Hold", "Stabilize", "Brake", "Slow",
                     "RTL", "Smart RTL", "AutoRTL", "Land", ""]
        for (var i = 0; i < modes.length; i++) {
            verify(!joystickTest.heldModeActionFires(0, 2000, modes[i], modes[i]), "press " + modes[i])
            verify(!joystickTest.heldModeActionFires(1999, 2000, modes[i], modes[i]), "short " + modes[i])
            verify(joystickTest.heldModeActionFires(2000, 2000, modes[i], modes[i]), "held " + modes[i])
        }
    }
    function test_mHoldModeChanged() {
        // a failsafe return or landing that started during the hold is never replaced
        verify(!joystickTest.heldModeActionFires(2500, 2000, "Auto", "RTL"))
        verify(!joystickTest.heldModeActionFires(2500, 2000, "Position Hold", "Land"))
        verify(!joystickTest.heldModeActionFires(2500, 2000, "RTL", "Land"))
    }

    // ---- EasyGripper Picture / Record (adb tuning T1, 2026-12-07) ----
    function test_photoRecordSwapped() {
        // the pair older builds stored: Picture key = record, Record key = photo
        verify(joystickTest.photoRecordSwapped("Toggle Recording Video", "Trigger Camera"))
        // already right, or changed by the user: kept
        verify(!joystickTest.photoRecordSwapped("Trigger Camera", "Toggle Recording Video"))
        verify(!joystickTest.photoRecordSwapped("Toggle Recording Video", "No Action"))
        verify(!joystickTest.photoRecordSwapped("No Action", "Trigger Camera"))
        verify(!joystickTest.photoRecordSwapped("Toggle Recording Video", "Toggle Recording Video"))
    }

    // ---- EasyGripper dial virtual buttons (adb tuning T8, 2026-12-07) ----
    function test_dialVirtualButtons() {
        // the device: 15 buttons, no hat, yaw dial = axis 0, pitch dial = axis 3 -> log 15 / 16 and 21 / 22
        // (screen 16 / 17 and 22 / 23)
        compare(joystickTest.axisVirtualButton(15, 0, 0, 0, false), 15)
        compare(joystickTest.axisVirtualButton(15, 0, 0, 0, true), 16)
        compare(joystickTest.axisVirtualButton(15, 0, 0, 3, false), 21)
        compare(joystickTest.axisVirtualButton(15, 0, 0, 3, true), 22)
        // hat buttons come before the axis buttons
        compare(joystickTest.axisVirtualButton(15, 4, 0, 0, false), 19)
    }
    // user report 2026-12-22: gimbal dial / stick moved from one side to the other without letting go. Both virtual
    // buttons change in one poll, in index order (negative side first): the new press may come before the old release.
    function test_gimbalHeldAfter() {
        // replay a poll the way Joystick::_handleButtons does: emit only on a press or a change
        function poll(held, events) {
            var sent = []
            for (var i = 0; i < events.length; i++) {
                var n = joystickTest.gimbalHeldAfter(held, events[i][0], events[i][1])
                if (events[i][1] || n !== held) { held = n; sent.push(n) }
            }
            return { held: held, sent: sent }
        }
        // down held (-1), then up: press of up (+1, lower index) first, release of down after
        var r = poll(-1, [[1, true], [-1, false]])
        compare(r.held, 1, "keeps moving up"); compare(r.sent, [1])
        // up held, then down: release of up first, press of down after (order was already fine)
        r = poll(1, [[1, false], [-1, true]])
        compare(r.held, -1); compare(r.sent, [0, -1])
        // plain press and release
        r = poll(0, [[1, true]]); compare(r.held, 1)
        r = poll(1, [[1, false]]); compare(r.held, 0); compare(r.sent, [0])
        // release of a direction that is not held sends nothing
        r = poll(0, [[-1, false]]); compare(r.sent, [])
    }
    // tether lock (user 2026-12-10): a gamepad mode button in the blocked list sends nothing and gives the reason
    function test_refusedFlightModeReason() {
        var blocked = { "Auto": "Missions are off", "AutoRTL": "Missions are off", "Follow": "Climbing is off" }
        compare(joystickTest.refusedFlightModeReason(blocked, "Auto", true), "Missions are off")
        compare(joystickTest.refusedFlightModeReason(blocked, "Follow", true), "Climbing is off")
        compare(joystickTest.refusedFlightModeReason(blocked, "RTL", true), "", "return home stays allowed")
        compare(joystickTest.refusedFlightModeReason(blocked, "Auto", false), "", "release: nothing to refuse")
        compare(joystickTest.refusedFlightModeReason({}, "Auto", true), "", "empty list (classic): never refused")
    }
}

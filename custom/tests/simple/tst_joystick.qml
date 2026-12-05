// Joystick rules (core src/Joystick/JoystickHelpers.h), code review round 3 #6 / #12:
// axis range with a zero-length calibration, dial calibration check, modes where the EasyGripper M button needs the
// 2 s hold. Uses the joystickTest hooks of the test runner (main.cpp).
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
    function test_calibrationUnusable() {
        verify(joystickTest.calibrationUnusable(0, 0, 0, 0))
        verify(joystickTest.calibrationUnusable(-32767, 0, 0, 0))
        verify(joystickTest.calibrationUnusable(-32767, 500, 0, 500))
        verify(!joystickTest.calibrationUnusable(-32767, 32767, 0, 0))
        verify(!joystickTest.calibrationUnusable(-20000, 25000, 1000, 200))
    }

    // ---- #6: M needs the hold in returns and landing ----
    function test_returnOrLandingModes() {
        var hold = ["RTL", "Smart RTL", "AutoRTL", "Land"]
        for (var i = 0; i < hold.length; i++)
            verify(joystickTest.returnOrLandingApm(hold[i]), hold[i])
        var now = ["Position Hold", "Guided", "Loiter", "Auto", "Altitude Hold", "Stabilize", "Brake", "Slow", ""]
        for (var j = 0; j < now.length; j++)
            verify(!joystickTest.returnOrLandingApm(now[j]), now[j])
    }
    function test_pluginWithoutNames() {
        // empty Smart RTL / Land names must not match an empty or unknown mode
        verify(!joystickTest.returnOrLandingNoNames(""))
        verify(joystickTest.returnOrLandingNoNames("RTL"))
        verify(!joystickTest.returnOrLandingNoNames("Land"))
    }
}

// S82 reverse a channel: bars as the drone reads them (reversal and ArduPilot pitch applied), confirm before a stick
// channel changes, company reference chip (code review round 5, cut V13)
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080
    QtObject {
        id: veh
        property bool apmFirmware: true
        property bool multiRotor: true
        property bool armed: false
        property QtObject parameterManager: QtObject { property bool parametersReady: true }
    }
    QtObject { id: pRoll;  property var rawValue: 1 }
    QtObject { id: pPitch; property var rawValue: 2 }
    QtObject { id: pThr;   property var rawValue: 3 }
    QtObject { id: pYaw;   property var rawValue: 4 }
    QtObject { id: r1; property var rawValue: 0 }
    QtObject { id: r2; property var rawValue: 0 }
    QtObject { id: r3; property var rawValue: 0 }
    QtObject { id: r4; property var rawValue: 0 }

TestCase {
    name: "SimpleRadioReverse"
    when: windowShown
    Component { id: comp; SimpleSetupRadio { width: 1400; height: 900 } }

    function init() {
        r1.rawValue = 0; r2.rawValue = 0; r3.rawValue = 0; r4.rawValue = 0; veh.armed = false
        globals.mockParams = { RCMAP_ROLL: pRoll, RCMAP_PITCH: pPitch, RCMAP_THROTTLE: pThr, RCMAP_YAW: pYaw,
                               RC1_REVERSED: r1, RC2_REVERSED: r2, RC3_REVERSED: r3, RC4_REVERSED: r4 }
        QGroundControl.multiVehicleManager.activeVehicle = veh
    }
    function _in(rd, name) {
        var sh = findChild(rd, "revSheet")
        verify(sh)
        sh.open()
        return findChild(sh.contentItem, name)
    }
    function cleanup() { globals.mockParams = undefined; QGroundControl.multiVehicleManager.activeVehicle = null }

    function test_shownDirection() {
        var rd = createTemporaryObject(comp, root)
        rd.values = [1900, 1100, 1900, 1900]
        compare(rd.roleOf(1), "pitch")
        compare(rd.shownValue(0, false), 1900)      // roll right = right
        compare(rd.shownValue(1, false), 1900)      // ArduPilot pitch forward (low PWM) = right
        compare(rd.shownValue(1, true), 1100)       // reversed pitch flips the bar
        compare(rd.shownValue(0, true), 1100)
        veh.apmFirmware = false
        compare(rd.shownValue(1, false), 1100)      // no pitch inversion outside ArduPilot
        veh.apmFirmware = true
    }
    function test_stickChangeNeedsConfirm() {
        var rd = createTemporaryObject(comp, root)
        rd.values = [1500, 1500, 1500, 1500]
        var tg = _in(rd, "rev_2")
        verify(tg)
        tg.toggled(true)
        compare(r2.rawValue, 0)                     // nothing written yet
        compare(rd.confirmCh, 1)
        var ok = _in(rd, "revConfirm_2")
        verify(ok)
        ok.clicked()
        compare(r2.rawValue, 1)
        compare(rd.confirmCh, -1)
    }
    function test_throttleOnlyBackToNormal() {
        var rd = createTemporaryObject(comp, root)
        rd.values = [1500, 1500, 1500, 1500]
        var tg = _in(rd, "rev_3")
        compare(tg.enabled, false)
        r3.rawValue = 1
        compare(tg.enabled, true)
        tg.toggled(false)
        compare(r3.rawValue, 0)                     // no confirm for throttle back to normal
    }
    function test_lockedWhileArmed() {
        var rd = createTemporaryObject(comp, root)
        rd.values = [1500, 1500, 1500, 1500]
        veh.armed = true
        compare(_in(rd, "rev_1").enabled, false)
    }
}
}

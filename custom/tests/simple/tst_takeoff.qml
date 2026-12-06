// S03 take-off sheet: shown / sent height follows the drone's minimum take-off height (PILOT_TKOFF_ALT) and the
// maximum (code review round 5, cut V10)
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

TestCase {
    id: tc
    name: "SimpleTakeoff"
    when: windowShown

    Component { id: sheetComp; SimpleTakeoffSheet { } }

    function _max() { return Number(QGroundControl.settingsManager.flyViewSettings.guidedMaximumAltitude.rawValue) }

    function test_noMinimum() {
        var s = createTemporaryObject(sheetComp, root, { altitude: 5 })
        compare(s.safeAltitude, 5)
        compare(s._minAboveMax, false)
    }
    function test_minimumRaisesHeight() {
        // PILOT_TKOFF_ALT 0 on ArduCopter = 10 m: a 5 m choice is sent and shown as 10 m
        var s = createTemporaryObject(sheetComp, root, { altitude: 5, minTakeoffM: 10 })
        compare(s.safeAltitude, 10)
        compare(s._minNote, true)
        s.altitude = 20
        compare(s.safeAltitude, 20)
    }
    function test_companyMinimum() {
        // company reference PILOT_TKOFF_ALT 250 = 2.5 m: no note, 5 m stays 5 m
        var s = createTemporaryObject(sheetComp, root, { altitude: 5, minTakeoffM: 2.5 })
        compare(s.safeAltitude, 5)
        compare(s._minNote, false)
    }
    function test_minimumAboveMaximumBlocks() {
        var s = createTemporaryObject(sheetComp, root, { altitude: 10, fenceCeilingM: 8, minTakeoffM: 10 })
        verify(s._max <= 8)
        compare(s._minAboveMax, true)
        compare(s._minNote, false)
    }
    function test_maximumStillCaps() {
        var s = createTemporaryObject(sheetComp, root, { altitude: 5000, minTakeoffM: 10 })
        compare(s.safeAltitude, _max())
    }
}
}

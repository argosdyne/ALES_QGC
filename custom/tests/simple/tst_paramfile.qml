// S87 Load from file: a file from another drone or frame never sends another model's tuning, motor, battery,
// failsafe or fence values by default (code review 10 #20: every company drone is system id 1)
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    Component {
        id: itemComp
        QtObject { property string name; property bool load: true; property bool noVehicleValue: false
                   property string vehicleValue: "1"; property string fileValue: "2"; property string units: "" }
    }
    Component {
        id: editorComp
        QtObject {
            property bool diffOtherVehicle: false
            property int  diffUnitState: 1
            property var  names: []
            property var  _items: []
            property QtObject diffList: QtObject {
                property int count: 0
                function get(i) { return editorObj._items[i] }
                property var editorObj: null
            }
            function buildDiffFromFile(path) {
                var a = []
                for (var i = 0; i < names.length; i++) a.push(itemComp.createObject(root, { name: names[i] }))
                _items = a; diffList.editorObj = this; diffList.count = a.length
                return true
            }
            function clearDiff() { _items = []; diffList.count = 0 }
        }
    }
    Component { id: fileComp; SimpleParamFile { } }

    TestCase {
        id: tc
        name: "SimpleParamFile"
        when: windowShown

        function loadOf(ed, n) { for (var i = 0; i < ed._items.length; i++) if (ed._items[i].name === n) return ed._items[i].load; return undefined }
        function make(unitState, names) {
            var ed = createTemporaryObject(editorComp, tc, { diffUnitState: unitState, names: names })
            var pf = createTemporaryObject(fileComp, root, { editor: ed })
            pf.choose("x.params")
            return { ed: ed, pf: pf }
        }

        function test_other_unit_same_frame() {
            var t = make(1, ["ATC_RAT_RLL_P", "MOT_SPIN_MIN", "BATT_FS_LOW_ACT", "FS_THR_ENABLE", "FENCE_ALT_MAX",
                             "PSC_POSZ_P", "SERVO9_FUNCTION", "COMPASS_OFS_X", "WPNAV_SPEED", "FENCE_TOTAL"])
            verify(!loadOf(t.ed, "ATC_RAT_RLL_P")); verify(!loadOf(t.ed, "MOT_SPIN_MIN")); verify(!loadOf(t.ed, "BATT_FS_LOW_ACT"))
            verify(!loadOf(t.ed, "FS_THR_ENABLE")); verify(!loadOf(t.ed, "FENCE_ALT_MAX")); verify(!loadOf(t.ed, "PSC_POSZ_P"))
            verify(!loadOf(t.ed, "SERVO9_FUNCTION")); verify(!loadOf(t.ed, "COMPASS_OFS_X")); verify(!loadOf(t.ed, "FENCE_TOTAL"))
            verify(loadOf(t.ed, "WPNAV_SPEED"), "other values stay ticked")
            verify(t.pf.pick)
        }
        function test_unknown_unit_same_rule() {
            var t = make(2, ["ATC_RAT_RLL_P", "WPNAV_SPEED"])
            verify(!loadOf(t.ed, "ATC_RAT_RLL_P")); verify(loadOf(t.ed, "WPNAV_SPEED"))
        }
        function test_other_frame_is_another_drone() {
            var t = make(1, ["FRAME_CLASS", "WPNAV_SPEED"])
            verify(t.pf.otherKind)
            verify(!loadOf(t.ed, "FRAME_CLASS")); verify(!loadOf(t.ed, "WPNAV_SPEED"))
        }
        function test_same_unit_all_ticked() {
            var t = make(0, ["ATC_RAT_RLL_P", "WPNAV_SPEED", "COMPASS_OFS_X"])
            verify(loadOf(t.ed, "ATC_RAT_RLL_P")); verify(loadOf(t.ed, "COMPASS_OFS_X"))
            verify(!t.pf.otherKind)
        }
    }
}

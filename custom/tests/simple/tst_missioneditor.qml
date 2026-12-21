// S80 mission editor (bug #41558): row icons / names / details, undo of add, delete and command change, Save signal
import QtQuick 2.12
import QtTest 1.12
import QtPositioning 5.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    Component {
        id: factComp
        QtObject { property string name; property var rawValue: 0; property var value: rawValue; property var enumStrings: []; property var bitmaskStrings: []
                   property string units: ""; property int decimalPlaces: 0; property real increment: 1; property string valueString: String(rawValue)
                   function validate(v, c) { return "" } }
    }
    Component {
        id: itemComp
        QtObject {
            property bool isSimpleItem: true
            property int  command: 16
            property bool specifiesCoordinate: command !== 20 && command !== 178
            property bool specifiesAltitudeOnly: false
            property bool isStandaloneCoordinate: false
            property int  sequenceNumber: 0
            property string commandName: "cmd" + command
            property var  coordinate: QtPositioning.coordinate(37.5, 127.0, 0)
            property var  exitCoordinate: coordinate
            property var  altitude: factComp.createObject(this, { name: "Altitude", rawValue: 50 })
            property var  p1: factComp.createObject(this, { name: "Hold", rawValue: 0 })
            property var  p2: factComp.createObject(this, { name: "Speed", rawValue: 0 })
            property var  textFieldFacts: ({ count: 2, get: function(i) { return i === 0 ? p1 : p2 } })
            property var  comboboxFacts: ({ count: 0, get: function(i) { return null } })
            function missionParam(i) { return i === 1 ? p1.rawValue : i === 2 ? p2.rawValue : 0 }
            function setMapCenterHintForCommandChange(c) { }
        }
    }
    QtObject {
        id: mc
        property var list: []
        property var currentPlanViewItem: null
        property real missionDistance: 1400
        property real missionTime: 300
        property int  batteriesRequired: 1
        signal newItemsFromVehicle()
        readonly property var visualItems: ({ get count() { return mc.list.length }, get: function(i) { return mc.list[i] } })
        function _renumber() { for (var i = 0; i < list.length; i++) list[i].sequenceNumber = i }
        function insertSimpleMissionItem(c, at, makeCurrent) {
            var it = itemComp.createObject(mc, { coordinate: c })
            var l = list.slice(0); l.splice(at, 0, it); list = l; _renumber()
            if (makeCurrent) currentPlanViewItem = it
            visualItemsChanged()
            return it
        }
        function removeVisualItem(i) { var l = list.slice(0); l.splice(i, 1); list = l; _renumber(); currentPlanViewItem = null; visualItemsChanged() }
        function setCurrentPlanViewSeqNum(n, force) { currentPlanViewItem = list[n] }
    }
    QtObject {
        id: planMock
        property var missionController: mc
        property var geoFenceController: null
        property var rallyPointController: null
        property var managerVehicle: null
        property string currentPlanFile: ""
    }

    TestCase {
        name: "SimpleMissionEditor"
        when: windowShown

        Component { id: edComp; SimpleMissionEditor { anchors.fill: parent } }
        property var ed: null

        function init() {
            var home = itemComp.createObject(mc, { isSimpleItem: false })
            mc.list = [home]
            mc.insertSimpleMissionItem(QtPositioning.coordinate(37.5, 127.0), 1, false); mc.list[1].command = 22; mc.list[1].altitude.rawValue = 30
            mc.insertSimpleMissionItem(QtPositioning.coordinate(37.501, 127.0), 2, false)
            mc.insertSimpleMissionItem(QtPositioning.coordinate(37.502, 127.0), 3, false); mc.list[3].p1.rawValue = 5; mc.list[3].altitude.rawValue = 60
            mc.insertSimpleMissionItem(QtPositioning.coordinate(37.502, 127.0), 4, false); mc.list[4].command = 20
            mc.currentPlanViewItem = null
            ed = createTemporaryObject(edComp, root, { plan: planMock })
        }

        function test_rows() {
            compare(ed.items.length, 4)
            compare(ed.cmdIcon(mc.list[1]), "takeoff")
            compare(ed.cmdIcon(mc.list[2]), "pin")
            compare(ed.cmdIcon(mc.list[4]), "home")
            compare(ed.rowName(mc.list[2]), "Waypoint 1")
            compare(ed.rowName(mc.list[3]), "Waypoint 2")
            compare(ed.rowDetail(mc.list[2]), SimpleTheme.vText(50))
            compare(ed.rowDetail(mc.list[1]), SimpleTheme.vText(30), "take-off shows its height")
            compare(ed.rowDetail(mc.list[3]), SimpleTheme.vText(60) + " · 5 s hold")
            compare(ed.cmdIcon({ isSimpleItem: false, corridorPolyline: {}, turnRadius: 1 }), "lidar")
            compare(ed.cmdIcon({ isSimpleItem: false, gridAngle: {} }), "grid")
        }

        function test_profile() {
            var p = ed.profile
            verify(p.pts.length >= 4)
            compare(p.maxAlt, 60)
            compare(p.pts[p.pts.length - 1].a, 0, "return home ends at home height")
        }

        function test_undoAdd() {
            compare(ed.undoStack.length, 0)
            mc.currentPlanViewItem = mc.list[3]
            ed.insertAfterCurrent()
            compare(mc.list.length, 6)
            compare(ed.undoStack.length, 1)
            ed.undo()
            compare(mc.list.length, 5)
            compare(ed.undoStack.length, 0)
        }

        function test_undoDelete() {
            mc.currentPlanViewItem = mc.list[3]          // waypoint 60 m, hold 5 s
            ed.deleteCurrent()
            compare(mc.list.length, 4)
            ed.undo()
            compare(mc.list.length, 5)
            compare(mc.list[3].command, 16)
            compare(mc.list[3].altitude.rawValue, 60)
            compare(mc.list[3].p1.rawValue, 5)
        }

        function test_undoCommand() {
            var it = mc.list[2]
            it.p1.rawValue = 7
            ed.setCommandByUser(it, 178)
            compare(it.command, 178)
            it.p1.rawValue = 0
            ed.undo()
            compare(it.command, 16)
            compare(it.p1.rawValue, 7)
        }

        function test_deleteDropsStepsOfThatItem() {
            mc.currentPlanViewItem = mc.list[2]
            ed.insertAfterCurrent()                     // step points at the new item
            var added = mc.currentPlanViewItem
            mc.currentPlanViewItem = added
            ed.deleteCurrent()
            compare(ed.undoStack.length, 1, "only the delete step is left")
            compare(ed.undoStack[0].type, "delete")
        }

        function test_saveSignal() {
            var n = 0
            ed.saveRequested.connect(function() { n++ })
            var b = findChild(ed, "editorSave")
            verify(b)
            mouseClick(b)
            compare(n, 1)
        }
    }
}

// S93 manual connections: every link change is locked while a drone's motors run, Disconnect asks once on the ground
// (code review round 6 #3: Disconnect in flight deleted the vehicle at once, without a link-lost alert)
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    Component { id: linkComp; QtObject { property int disc: 0; function disconnect() { disc++ } } }
    Component { id: cfgComp; QtObject { property string name: ""; property int linkType: 1; property bool dynamic: false
                                        property bool autoConnect: false; property var link: null; property int localPort: 14560
                                        property var hostList: [] } }
    ListModel { id: cfgModel }
    QtObject {
        id: lm
        property alias linkConfigurations: cfgModel
        property var linkTypeStrings: ["Serial", "UDP", "TCP"]
        property var serialPorts: []
        property var serialPortStrings: []
        property var serialBaudRates: ["57600"]
        property int connected: 0
        property int opened: 0
        function createConnectedLink(c) { connected++ }
        function startConfigurationEditing(c) { opened++; return c }
        function createConfiguration(t, n) { opened++; return cfgComp.createObject(root, { linkType: t, name: n }) }
        function cancelConfigurationEditing(c) {}
    }
    QtObject {
        id: vehicles
        property var list: []
        readonly property int count: list.length
        function get(i) { return list[i] }
    }
    QtObject { id: drone; property bool armed: false }
    Component { id: mlComp; SimpleManualLinks { } }

TestCase {
    id: tc
    name: "SimpleManualLinks"
    when: windowShown

    property var ml: null
    property var onLink: null
    property var offCfg: null
    function init() {
        drone.armed = false
        vehicles.list = [drone]
        QGroundControl.multiVehicleManager.vehicles = vehicles
        QGroundControl.linkManager = lm
        lm.connected = 0; lm.opened = 0
        cfgModel.clear()
        onLink = linkComp.createObject(root)
        cfgModel.append({ object: cfgComp.createObject(root, { name: "Radio", link: onLink }) })
        offCfg = cfgComp.createObject(root, { name: "SITL", linkType: 2 })
        cfgModel.append({ object: offCfg })
        ml = createTemporaryObject(mlComp, root, { width: 1400 })
        verify(ml)
    }
    // the page is destroyed after cleanup(): keep the link manager double set (no other test reads it)
    function cleanup() { QGroundControl.multiVehicleManager.vehicles = null }

    // the visible child with this objectName (every row has every button, only some are visible)
    function shown(item, name) {
        for (var i = 0; i < item.children.length; i++) {
            var c = item.children[i]
            if (c.objectName === name && c.visible) return c
            var r = shown(c, name)
            if (r) return r
        }
        return null
    }

    function test_disconnect_asks_once_on_the_ground() {
        var d = shown(ml, "linkDisconnect")
        verify(d && d.enabled_)
        d.clicked()
        compare(onLink.disc, 0, "nothing on the first tap")
        verify(!shown(ml, "linkDisconnect"), "replaced by the question")
        shown(ml, "linkDisconnectConfirm").clicked()
        compare(onLink.disc, 1)
    }
    function test_everything_locked_while_armed() {
        drone.armed = true
        verify(shown(ml, "manualLinksLocked"))
        var d = shown(ml, "linkDisconnect")
        verify(!d.enabled_)
        d.clicked()
        verify(!shown(ml, "linkDisconnectConfirm"), "no question while armed")
        compare(onLink.disc, 0)
        var c = shown(ml, "linkConnect")
        verify(!c.enabled_)
        c.clicked()
        compare(lm.connected, 0, "no new link while armed")
    }
    function test_arming_while_asking_cancels() {
        shown(ml, "linkDisconnect").clicked()
        verify(shown(ml, "linkDisconnectConfirm"))
        drone.armed = true
        verify(!shown(ml, "linkDisconnectConfirm"))
        compare(ml.confirmFor, null)
        drone.armed = false
        verify(shown(ml, "linkDisconnect"), "asked again from the start")
        compare(onLink.disc, 0)
    }
    function test_other_vehicle_armed_counts() {
        var other = Qt.createQmlObject('import QtQuick 2.12; QtObject { property bool armed: true }', root)
        vehicles.list = [drone, other]
        verify(ml.armed)
        verify(!shown(ml, "linkDisconnect").enabled_)
        other.destroy()
    }
    function test_connect_on_the_ground() {
        shown(ml, "linkConnect").clicked()
        compare(lm.connected, 1)
    }
}
}

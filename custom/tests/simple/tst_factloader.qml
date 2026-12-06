// SFactLoader: the FactPanelController is made again for another active drone (code review round 5, cut V18: with
// two drones the active one changed from A to B, the old controller kept the deleted A and arming B crashed)
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    QtObject { id: vehA; property QtObject parameterManager: QtObject { property bool parametersReady: true } }
    QtObject { id: vehB; property QtObject parameterManager: QtObject { property bool parametersReady: true } }

TestCase {
    name: "SimpleFactLoader"
    when: windowShown
    Component { id: comp; SFactLoader { } }

    function cleanup() { QGroundControl.multiVehicleManager.activeVehicle = null }

    function test_rebuiltForAnotherDrone() {
        QGroundControl.multiVehicleManager.activeVehicle = vehA
        var l = createTemporaryObject(comp, root, { vehicle: vehA })
        verify(l.item)
        compare(l.item.vehicle, vehA)
        compare(l.fpc, l.item)
        var first = l.item
        // A restarted / disconnected: the app makes B active (parameters of B already ready)
        QGroundControl.multiVehicleManager.activeVehicle = vehB
        l.vehicle = vehB
        verify(l.item)
        verify(l.item !== first)
        compare(l.item.vehicle, vehB)
        compare(l.fpc, l.item)
    }
    function test_notBeforeParameters() {
        vehB.parameterManager.parametersReady = false
        QGroundControl.multiVehicleManager.activeVehicle = vehB
        var l = createTemporaryObject(comp, root, { vehicle: vehB })
        compare(l.item, null)
        vehB.parameterManager.parametersReady = true
        verify(l.item)
        compare(l.item.vehicle, vehB)
    }
    function test_whenOff() {
        QGroundControl.multiVehicleManager.activeVehicle = vehA
        var l = createTemporaryObject(comp, root, { vehicle: vehA, when: false })
        compare(l.item, null)
        l.when = true
        verify(l.item)
    }
    function test_foreignControllerHidden() {
        // a controller made while another drone was active does not count as this drone's
        QGroundControl.multiVehicleManager.activeVehicle = vehB
        var l = createTemporaryObject(comp, root, { vehicle: vehA })
        verify(l.item)
        compare(l.fpc, null)
    }
}
}

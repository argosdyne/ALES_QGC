import QtQuick 2.12
import QGroundControl.FactSystem 1.0

// A FactPanelController (or a component holding one) that always belongs to the given drone.
// FactPanelController takes the active Vehicle once, when it is created. With two drones connected the active drone
// can change straight from A to B (restart or disconnect A) while "parameters ready" stays true, so a Loader that only
// follows parametersReady kept A's controller, and A is deleted right after the switch (code review round 5, cut V18).
// This Loader is created again whenever `vehicle` changes. `fpc` is the controller only while it belongs to `vehicle`.
Loader {
    id: fl
    property var  vehicle: null         // the drone to follow (normally vs.vehicle = the active drone)
    property bool when:    true         // extra condition (e.g. a feature switch)
    readonly property bool _on: when && !!vehicle && vehicle.parameterManager.parametersReady
    readonly property var  fpc: item && item.vehicle !== undefined ? (item.vehicle === vehicle ? item : null) : item

    visible: false
    active:  _on
    sourceComponent: Component { FactPanelController { } }
    onVehicleChanged: {
        active = false
        active = Qt.binding(function() { return fl._on })
    }
}

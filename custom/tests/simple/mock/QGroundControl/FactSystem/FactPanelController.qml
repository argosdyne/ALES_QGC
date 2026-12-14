import QtQuick 2.12
import QGroundControl 1.0
// Test mock: pages load a FactPanelController only with a drone. Without globals.mockParams it has no parameters (as
// before); a test sets globals.mockParams = { NAME: QtObject { property var rawValue } } to give it some.
// Like the real one it keeps the active drone of the moment it is created (`vehicle`, never updated).
QtObject {
    property var vehicle: null
    Component.onCompleted: vehicle = QGroundControl.multiVehicleManager.activeVehicle
    function _params() { return typeof globals !== "undefined" && globals.mockParams ? globals.mockParams : null }
    function parameterExists(component, name) { var p = _params(); return !!p && p[name] !== undefined && p[name] !== null }
    function getParameterFact(component, name, report) { var p = _params(); return p && p[name] !== undefined ? p[name] : null }
    // a test that wants to see re-reads puts a recorder in mockParams: { __refresh: QtObject { property var names: [] } }
    function refreshParameter(component, name) { var p = _params(); if (p && p.__refresh) p.__refresh.names.push(name) }
}

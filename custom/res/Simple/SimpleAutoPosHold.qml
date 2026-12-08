/****************************************************************************
 * AQGC Simple UI — Tuleap #9225 (user decision 2026-11-29, Figma S02 note): an ArduPilot drone that STARTS in
 * Stabilize is switched to Position Hold on the ground (disarmed) as soon as it has a 3D GPS fix. Once per vehicle
 * connection, and a mode the pilot picks is kept (also Stabilize).
 * Code review round 6 #8: the decision is taken at the first known mode of the connection. A drone that started in
 * another mode, or whose mode the pilot changed (or that armed) before the fix, is never switched — before, the latch
 * was set only by the switch itself, so a later Stabilize on the ground was switched to Position Hold.
 * Code review 10 #19: a comm-lost Vehicle is kept, so after a battery swap or a reboot the same Vehicle comes back. A
 * reboot (APMMissionResetMonitor: time_boot_ms went back) starts the decision again, as a new connection.
 ****************************************************************************/
import QtQuick 2.12

QtObject {
    id: aph
    property var vs: null                       // SimpleVehicleState
    signal switched()                           // the app changed the mode (the page shows a toast)

    property var _doneFor: null                 // vehicle whose start mode is handled: switched, or nothing to do
    property var _pendingFor: null              // vehicle that started in Stabilize and waits for a 3D fix
    readonly property var _veh: vs && vs.present ? vs.vehicle : null
    readonly property bool want: !!_veh && vs.connected && !vs.armed && vs.mode === "Stabilize" && vs.gpsLock >= 3
                                 && _pendingFor === _veh && _doneFor !== _veh
                                 && !!_veh.flightModes && _veh.flightModes.indexOf("Position Hold") >= 0

    function track() {
        var v = _veh
        if (!v || !vs.connected || _doneFor === v) return
        var m = vs.mode
        if (m === undefined || m === "" || m === "Unknown") return     // mode not known yet
        if (_pendingFor !== v) {                                        // first known mode of this connection
            if (m === "Stabilize" && !vs.armed && v.apmFirmware) _pendingFor = v
            else { _doneFor = v; _pendingFor = null }
            return
        }
        if (m !== "Stabilize" || vs.armed) { _doneFor = v; _pendingFor = null }   // the pilot chose, or it armed
    }
    function _switch() {
        if (!want) return
        _doneFor = _veh; _pendingFor = null
        _veh.flightMode = "Position Hold"
        switched()
    }
    onWantChanged: if (want) Qt.callLater(_switch)
    property string _rebootSeen: ""
    function _rebooted() {
        var m = _veh ? _veh.missionResetMonitor : null
        var t = m && m.rebootDetectedTime ? String(m.rebootDetectedTime) : ""
        if (t === "" || t === _rebootSeen) return
        _rebootSeen = t
        if (_doneFor === _veh || _pendingFor === _veh) { _doneFor = null; _pendingFor = null }
        track()
    }
    on_VehChanged: { var m = _veh ? _veh.missionResetMonitor : null; _rebootSeen = m && m.rebootDetectedTime ? String(m.rebootDetectedTime) : ""; track() }
    property Connections _r: Connections {
        target: aph._veh ? aph._veh.missionResetMonitor : null
        ignoreUnknownSignals: true
        function onRebootStateChanged() { aph._rebooted() }
    }
    property Connections _c: Connections {
        target: aph.vs
        ignoreUnknownSignals: true
        function onModeChanged()      { aph.track() }
        function onArmedChanged()     { aph.track() }
        function onConnectedChanged() { aph.track() }
    }
    Component.onCompleted: track()
}

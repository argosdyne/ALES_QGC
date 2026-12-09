/****************************************************************************
 * AQGC Simple UI — Tuleap #9225 (user decision 2026-11-29, Figma S02 note): an ArduPilot drone that STARTS in
 * Stabilize is switched to Position Hold on the ground (disarmed) as soon as it has a 3D GPS fix. Once per vehicle
 * connection, and a mode the pilot picks is kept (also Stabilize).
 * Code review round 6 #8: the decision is taken at the first known mode of the connection. A drone that started in
 * another mode, or whose mode the pilot changed (or that armed) before the fix, is never switched — before, the latch
 * was set only by the switch itself, so a later Stabilize on the ground was switched to Position Hold.
 * Code review 10 #19: a comm-lost Vehicle is kept, so after a battery swap or a reboot the same Vehicle comes back. A
 * reboot (APMMissionResetMonitor: time_boot_ms went back) starts the decision again, as a new connection.
 * Code review 10 high re-run H7: at the reboot the app still holds the drone's old mode and old GPS fix. The new decision
 * waits for the first autopilot HEARTBEAT after the reboot (Vehicle.heartbeatSerial) and uses a fix only from a
 * GPS_RAW_INT received after it (gps.rawIntSerial). The switch counts (toast, latch) only when a heartbeat reports
 * Position Hold; a refused switch (still Stabilize after 5 heartbeats) is tried again, at most 3 times.
 ****************************************************************************/
import QtQuick 2.12

QtObject {
    id: aph
    property var vs: null                       // SimpleVehicleState
    signal switched()                           // the drone confirmed the app's switch (the page shows a toast)

    readonly property int maxTries:     3
    readonly property int confirmBeats: 5       // heartbeats to wait for Position Hold after a request

    property var _doneFor: null                 // vehicle whose start mode is handled: switched, or nothing to do
    property var _pendingFor: null              // vehicle that started in Stabilize and waits for a 3D fix
    property int _tries: 0                      // switch requests sent to _pendingFor
    property int _sentBeat: -1                  // heartbeatSerial when the last request was sent (-1 = none waiting)
    property int _hbMark: -1                    // after a reboot: heartbeatSerial at the reboot (-1 = not waiting)
    property int _gpsMark: -1                   // after a reboot: gps.rawIntSerial at the reboot (-1 = not waiting)
    readonly property var _veh: vs && vs.present ? vs.vehicle : null
    readonly property int _beat: _veh ? Number(_veh.heartbeatSerial) || 0 : 0
    readonly property int _gpsSerial: _veh && _veh.gps ? Number(_veh.gps.rawIntSerial) || 0 : 0
    readonly property bool _modeFresh: _hbMark < 0 || _beat > _hbMark
    readonly property bool _fixFresh: _gpsMark < 0 || _gpsSerial > _gpsMark
    readonly property bool _waitingAnswer: _sentBeat >= 0 && _beat - _sentBeat < confirmBeats
    readonly property bool want: !!_veh && vs.connected && !vs.armed && vs.mode === "Stabilize" && vs.gpsLock >= 3
                                 && _modeFresh && _fixFresh
                                 && _pendingFor === _veh && _doneFor !== _veh
                                 && !_waitingAnswer && _tries < maxTries
                                 && !!_veh.flightModes && _veh.flightModes.indexOf("Position Hold") >= 0

    // track() runs from change handlers, where the bindings above may not be updated yet: read the counters directly
    function _beatNow() { return _veh ? Number(_veh.heartbeatSerial) || 0 : 0 }
    function _finish(v) { _doneFor = v; _pendingFor = null; _sentBeat = -1 }
    function track() {
        var v = _veh
        if (!v || !vs.connected || _doneFor === v) return
        var beat = _beatNow()
        if (_hbMark >= 0 && beat <= _hbMark) return                     // still the mode from before the reboot
        var m = vs.mode
        if (m === undefined || m === "" || m === "Unknown") return     // mode not known yet
        if (_pendingFor !== v) {                                        // first known mode of this connection
            _tries = 0; _sentBeat = -1
            if (m === "Stabilize" && !vs.armed && v.apmFirmware) _pendingFor = v
            else _finish(v)
            return
        }
        if (m === "Position Hold" && _tries > 0 && !vs.armed) {         // the drone took the app's switch
            _finish(v)
            switched()
            return
        }
        if (m !== "Stabilize" || vs.armed) { _finish(v); return }       // the pilot chose, or it armed
        if (_tries >= maxTries && beat - _sentBeat >= confirmBeats) _finish(v)           // refused every time: leave it to the pilot
    }
    function _switch() {
        if (!want) return
        _tries++
        _sentBeat = _beatNow()
        _veh.flightMode = "Position Hold"
    }
    onWantChanged: if (want) Qt.callLater(_switch)
    property string _rebootSeen: ""
    function _rebooted() {
        var m = _veh ? _veh.missionResetMonitor : null
        var t = m && m.rebootDetectedTime ? String(m.rebootDetectedTime) : ""
        if (t === "" || t === _rebootSeen) return
        _rebootSeen = t
        if (_doneFor === _veh || _pendingFor === _veh) { _doneFor = null; _pendingFor = null }
        _tries = 0; _sentBeat = -1
        _hbMark = _beatNow()                                            // old mode and fix until new messages arrive
        _gpsMark = _veh && _veh.gps ? Number(_veh.gps.rawIntSerial) || 0 : 0
        track()
    }
    on_VehChanged: {
        var m = _veh ? _veh.missionResetMonitor : null
        _rebootSeen = m && m.rebootDetectedTime ? String(m.rebootDetectedTime) : ""
        _hbMark = -1; _gpsMark = -1; _tries = 0; _sentBeat = -1
        track()
    }
    on_BeatChanged: track()                     // same mode after a reboot, or a refused switch: no modeChanged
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

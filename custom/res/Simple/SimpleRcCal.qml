/****************************************************************************
 * AQGC Simple UI — tells the drone that the RC sticks are being calibrated (S81), and makes sure it heard it.
 * MAV_CMD_PREFLIGHT_CALIBRATION (241) param4 = 1: ArduPilot refuses every arming ("RC calibrating"), also the stick
 * gesture S81 step 2 asks for; all params 0 ends it. The command is sent once by the core (no retry) and a second 241
 * is dropped while one waits for its answer (5 s), so this object reads the answer (Vehicle.mavCommandResult), sends
 * again when there was none, and sends the newest wish when the answer was for an older one (code review round 6 #1).
 * Any answer counts: ArduPilot answers UNSUPPORTED but applies the flag (SITL Z01.08).
 * It lives in SimpleVehicleState (whole session), so the end is still retried after the S81 sheet is gone, and it
 * goes to the drone that was told, not to a newer active vehicle.
 ****************************************************************************/
import QtQuick 2.12

QtObject {
    id: rc
    property var  vehicle: null          // the active vehicle
    property var  target: null           // the drone that is told (null = nothing pending)
    property bool want: false            // what the drone should be in: true = RC calibration
    property bool confirmed: true        // the drone answered for `want`
    property bool failed: false          // no answer after all tries
    property int  tries: 0
    readonly property int maxTries: 4
    readonly property bool active: !!target && want && confirmed   // the drone refuses arming now
    property var  _inflight: undefined   // the wish of the 241 that waits for its answer (undefined = none)

    function start() {
        if (!vehicle) return
        if (target && target !== vehicle) {
            // another drone is still told (its end not answered yet): one more end to it, then follow the new drone
            target.sendCommand(target.defaultComponentId, 241, false, 0, 0, 0, 0, 0, 0, 0)
            _inflight = undefined
        }
        target = vehicle
        _set(true)
    }
    function end() {
        if (!target || (!want && confirmed)) return
        _set(false)
    }
    function _set(on) {
        want = on; confirmed = false; failed = false; tries = 0
        _retry.stop()
        _send()
    }
    function _send() {
        if (!target || _inflight !== undefined) return              // the answer of the one in flight comes first
        tries++
        _inflight = want
        target.sendCommand(target.defaultComponentId, 241, false, 0, 0, 0, want ? 1 : 0, 0, 0, 0)
    }
    function _answer(command, failureCode) {
        if (command !== 241 || _inflight === undefined) return
        var sent = _inflight
        _inflight = undefined
        if (failureCode === 2) { _retry.start(); return }            // duplicate: ours was not sent (another 241 waits)
        if (failureCode === 1) {                                     // no answer
            if (tries < maxTries) _retry.start()
            else { failed = true; if (!want) target = null }
            return
        }
        if (sent === want) {
            confirmed = true
            if (!want) target = null
        } else {
            tries = 0
            _send()                                                  // the wish changed while waiting
        }
    }
    property Timer _retry: Timer { interval: 1000; onTriggered: rc._send() }
    property Connections _acks: Connections {
        target: rc.target
        ignoreUnknownSignals: true
        function onMavCommandResult(vehicleId, component, command, ackResult, failureCode) { rc._answer(command, failureCode) }
    }
    // the told drone was removed (link closed): nothing more can be sent to it
    onTargetChanged: if (!target) { _inflight = undefined; _retry.stop(); if (want) { want = false; confirmed = true } }
    onVehicleChanged: if (target && vehicle !== target && want) end()
}

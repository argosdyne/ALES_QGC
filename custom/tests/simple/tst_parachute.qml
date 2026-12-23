// S120 parachute card (code review round 6 #9): when it shows, the minimum height text, the 3 s hold, refusal when
// the flight state does not allow it
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    QtObject {
        id: veh
        property bool parachuteAvailable: false
        property bool parachuteEnabled:   false
        property int  deploys: 0
        // SFactLoader (CHUTE_ALT_MIN) needs the parameters ready, as on a real drone with parachuteAvailable
        property QtObject parameterManager: QtObject {
            property bool parametersReady: true; property bool pendingWrites: false
            property var  writing: []                               // names with a write waiting
            function parameterWritePending(compId, name) { return writing.indexOf(name) >= 0 }
            property var  quietRec: null                            // records refreshParameterQuiet names
            function refreshParameterQuiet(compId, name) { if (quietRec) quietRec.names.push(name) }
        }
        function deployParachute() { deploys++ }
    }
    QtObject { id: minAlt; property var rawValue: 10; property string valueString: "10.0"; property string units: "m" }

    Component { id: cardComp; SParachuteCard { width: 900; vehicle: veh } }
    SignalSpy { id: spy; signalName: "deployed" }
    Component { id: recComp; QtObject { property var names: [] } }

TestCase {
    name: "SParachuteCard"
    when: windowShown

    function init() {
        veh.parachuteAvailable = false; veh.parachuteEnabled = false; veh.deploys = 0; veh.parameterManager.pendingWrites = false; veh.parameterManager.writing = []; veh.parameterManager.quietRec = null
        globals.mockParams = undefined
        spy.clear()
    }
    function cleanup() { globals.mockParams = undefined }

    function _find(item, name) {
        if (item.objectName === name) return item
        for (var i = 0; i < item.children.length; i++) { var r = _find(item.children[i], name); if (r) return r }
        return null
    }
    function _texts(item, out) {
        if (item.text !== undefined && typeof item.text === "string" && item.visible) out.push(item.text)
        for (var i = 0; i < item.children.length; i++) _texts(item.children[i], out)
        return out
    }
    function _hold(b, ms) { mousePress(b, 10, 10); wait(ms); mouseRelease(b, 10, 10) }

    function test_hidden_without_parameter() {
        var c = createTemporaryObject(cardComp, root)
        verify(!c.visible)
        compare(c.implicitHeight, 0)
    }
    function test_off_line_when_disabled() {
        veh.parachuteAvailable = true
        var c = createTemporaryObject(cardComp, root)
        verify(c.visible)
        verify(!c.on)
        verify(c.implicitHeight > 0)
        verify(_texts(c, []).join("|").indexOf("CHUTE_ENABLED 0") >= 0)
        verify(!_find(c, "parachuteHold").visible, "no deploy button while off")
    }
    // round 10 backlog #29: an RC switch (RCx_OPTION 21) turns the parachute on in the drone's memory only, so the
    // cached CHUTE_ENABLED stays 0. The card reads it again from the drone while it is shown, and the deploy control
    // appears as soon as the drone says it is on.
    function test_rereads_enable_while_shown() {
        veh.parachuteAvailable = true
        // the card's reads are quiet (SITL check 2026-12-12, user (가)): a failed read during a link loss must not
        // pop "Parameter read failed" over the fly screen. FactPanelController.refreshParameter (loud) is not used.
        var rec = recComp.createObject(root)
        var loud = recComp.createObject(root)
        veh.parameterManager.quietRec = rec
        globals.mockParams = { __refresh: loud }
        var c = createTemporaryObject(cardComp, root)
        tryVerify(function() { return rec.names.indexOf("CHUTE_ENABLED") >= 0 }, 2000, "quiet read again when shown")
        var n = rec.names.length
        wait(3500)
        compare(rec.names.length, n, "not every 2 s: the shared 3 s parameter timeout must run out between reads (review 2026-12-10)")
        tryVerify(function() { return rec.names.length > n }, 3000, "read again while shown")
        // a parameter write waits for its answer: reads go on every 5 s (review 2026-12-10 (24): skipping them held
        // the deploy control back up to ~18 s while one write retried; the 3 s timeout still runs out between reads)
        veh.parameterManager.pendingWrites = true
        wait(50); n = rec.names.length
        tryVerify(function() { return rec.names.length > n }, 6000, "reads go on while a write waits")
        // the write ends: one read at once (not up to 5 s later)
        wait(1000); n = rec.names.length
        veh.parameterManager.pendingWrites = false
        tryVerify(function() { return rec.names.length > n }, 500, "read at once when the write ends")
        // CHUTE_ENABLED itself is being written: no read (its answer would end that write as confirmed, review 2026-12-11 #3)
        veh.parameterManager.writing = ["CHUTE_ENABLED"]; veh.parameterManager.pendingWrites = true
        wait(50); n = rec.names.length
        wait(5500)
        compare(rec.names.length, n, "no read while CHUTE_ENABLED waits for its write")
        veh.parameterManager.writing = []; veh.parameterManager.pendingWrites = false
        tryVerify(function() { return rec.names.length > n }, 500, "read at once when it is confirmed")
        veh.parachuteEnabled = true                                  // the drone's answer: on (switch)
        verify(_find(c, "parachuteHold").visible, "deploy control once the drone says on")
        c.visible = false                                            // hidden (sheet closed): no more reads
        wait(50); n = rec.names.length
        wait(3500)
        compare(rec.names.length, n, "no reads while hidden")
        compare(loud.names.length, 0, "no loud read (it would show a popup when it fails)")
        veh.parameterManager.quietRec = null
        rec.destroy(); loud.destroy()
    }
    function test_card_shows_min_height() {
        veh.parachuteAvailable = true; veh.parachuteEnabled = true
        globals.mockParams = { CHUTE_ALT_MIN: minAlt }
        var c = createTemporaryObject(cardComp, root)
        verify(c.on)
        var t = _texts(c, []).join("|")
        verify(t.indexOf("at least 10 m high") >= 0, t)
        // the height follows the unit setting of now (user report 2026-12-22), not the Fact cooked at start
        QGroundControl.settingsManager.unitsSettings.verticalDistanceUnits.rawValue = 0
        t = _texts(c, []).join("|")
        QGroundControl.settingsManager.unitsSettings.verticalDistanceUnits.rawValue = 1
        verify(t.indexOf("at least 33 ft high") >= 0, t)
    }
    function test_card_without_min_height_parameter() {
        veh.parachuteAvailable = true; veh.parachuteEnabled = true
        var c = createTemporaryObject(cardComp, root)
        var t = _texts(c, []).join("|")
        verify(t.indexOf("It opens only in flight.") >= 0, t)
        verify(t.indexOf("at least") < 0)
    }
    function test_hold_deploys_only_when_allowed() {
        veh.parachuteAvailable = true; veh.parachuteEnabled = true
        var c = createTemporaryObject(cardComp, root, { canDeploy: false })
        spy.target = c
        var b = _find(c, "parachuteHold")
        _hold(b, 3300)
        compare(veh.deploys, 0, "not flying: refused")
        c.canDeploy = true
        _hold(b, 1000)
        compare(veh.deploys, 0, "released early")
        mousePress(b, 10, 10)
        tryCompare(veh, "deploys", 1, 4000)
        mouseRelease(b, 10, 10)
        compare(spy.count, 1)
    }
}
}

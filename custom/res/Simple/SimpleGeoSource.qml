/****************************************************************************
 * AQGC Simple UI — where the plan's fence and rally points come from (S39)
 *
 * Code review 10 high-2 #1 #2, high-3 #2 #3: the source is said, not guessed from droneGeo or from a loadComplete.
 *   geoSource "file"  a .plan file put its own fence / rally points into the plan (Send replaces the drone's)
 *   otherwise they are the drone's only after a read this object saw end with the data taken into the plan:
 *   fenceRead / rallyRead  ""  not read yet for this drone (connect read or a read again still running)
 *                          "ok"
 *                          "failed"  the read failed, or it ended without replacing the plan's (Plan view keeps a
 *                                    plan that is not empty unless the read was asked for)
 * A loadComplete without a read (PlanMasterController sends one when a drone becomes active, with the stale result
 * of no read) does not count: the core read serial (lastLoadSerial) must have moved.
 ****************************************************************************/
import QtQuick 2.12

Item {
    id: gs
    visible: false

    property var plan: null                 // PlanMasterController

    property string geoSource: ""           // "" | "file"
    property string fenceRead: ""
    property string rallyRead: ""
    property bool   rereadBusy: false       // a read again was asked while the plan synced: it starts when that ends
    signal sourceReset()                    // the plan's fence / rally points are no longer a file's: counts noted are old

    property bool _rereadWanted: false
    property int  _fSeen: 0
    property int  _rSeen: 0
    property bool _fGot: false
    property bool _rGot: false

    readonly property var  _f: plan ? plan.geoFenceController : null
    readonly property var  _r: plan ? plan.rallyPointController : null
    readonly property bool _fSup: !!_f && _f.supported
    readonly property bool _rSup: !!_r && _r.supported

    readonly property string geoState: !plan || plan.offline ? "offline"
                                     : geoSource === "file" ? "file"
                                     : (_fSup && fenceRead === "failed") || (_rSup && rallyRead === "failed") ? "failed"
                                     : (_fSup && fenceRead !== "ok") || (_rSup && rallyRead !== "ok") ? "reading" : "drone"
    // a fence / rally transaction (read or write) is running: a file opened now would be replaced by a read that ends
    // after it (code review 10 high-3 #3)
    readonly property bool syncing: !!plan && !plan.offline && ((!!_f && _f.syncInProgress) || (!!_r && _r.syncInProgress))

    // read the drone's fence and rally points into the plan (New plan, S39 "read again"); busy: done when the sync ends
    function reread() {
        var v = plan ? plan.managerVehicle : null
        if (!plan || plan.offline) { _rereadWanted = false; rereadBusy = false; return false }
        if (!v || !v.initialConnectComplete || plan.syncInProgress || syncing) {
            _rereadWanted = true; rereadBusy = true; return false
        }
        _rereadWanted = false; rereadBusy = false
        geoSource = ""
        sourceReset()
        if (_fSup) { fenceRead = ""; _f.loadFromVehicle(); if (!_f.syncInProgress) fenceRead = "failed" }
        if (_rSup) { rallyRead = ""; _r.loadFromVehicle(); if (!_r.syncInProgress) rallyRead = "failed" }
        return true
    }
    // the drone confirmed the whole plan (mission, fence, rally points): it now has the plan's
    function markSent() { geoSource = ""; fenceRead = "ok"; rallyRead = "ok" }

    function _result(ctrl, seen, got) {
        var s = ctrl.lastLoadSerial()
        if (s === seen) return { seen: seen, res: "" }      // no read ended (a write, or a loadComplete without a read)
        return { seen: s, res: got && ctrl.lastLoadSucceeded() ? "ok" : "failed" }
    }
    function _checkFence() {
        if (!_f || _f.syncInProgress) return
        var c = _result(_f, _fSeen, _fGot); _fSeen = c.seen
        if (c.res !== "" && geoSource !== "file") fenceRead = c.res
    }
    function _checkRally() {
        if (!_r || _r.syncInProgress) return
        var c = _result(_r, _rSeen, _rGot); _rSeen = c.seen
        if (c.res !== "" && geoSource !== "file") rallyRead = c.res
    }
    Connections {
        target: gs._f
        ignoreUnknownSignals: true
        function onSyncInProgressChanged() { if (gs._f.syncInProgress) gs._fGot = false; else Qt.callLater(gs._checkFence) }
        function onLoadComplete() { gs._fGot = true; Qt.callLater(gs._checkFence) }
    }
    Connections {
        target: gs._r
        ignoreUnknownSignals: true
        function onSyncInProgressChanged() { if (gs._r.syncInProgress) gs._rGot = false; else Qt.callLater(gs._checkRally) }
        function onLoadComplete() { gs._rGot = true; Qt.callLater(gs._checkRally) }
    }
    // another drone or a reconnect: nothing read from it yet (its read counter starts again); a file stays a file
    Connections {
        target: gs.plan
        ignoreUnknownSignals: true
        function onManagerVehicleChanged() {
            gs._fSeen = gs._f ? gs._f.lastLoadSerial() : 0
            gs._rSeen = gs._r ? gs._r.lastLoadSerial() : 0
            gs._fGot = false; gs._rGot = false
            gs.rereadBusy = false; gs._rereadWanted = false
            if (gs.geoSource !== "file") { gs.fenceRead = ""; gs.rallyRead = ""; gs.sourceReset() }
        }
        function onSyncInProgressChanged() { if (gs.plan && !gs.plan.syncInProgress && gs._rereadWanted) Qt.callLater(gs.reread) }
    }
    Connections {
        target: gs.plan ? gs.plan.managerVehicle : null
        ignoreUnknownSignals: true
        function onInitialConnectComplete() { if (gs._rereadWanted) Qt.callLater(gs.reread) }
    }
    // made while a drone is already connected (its connect read already ended): read its fence / rally points now
    Component.onCompleted: if (plan && !plan.offline) Qt.callLater(reread)
}

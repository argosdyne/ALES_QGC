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
 *                          "unsent"  this plan's upload of that part failed: the drone's are not known (a read again
 *                                    or a send that goes through ends it; Send stays allowed, it puts the plan's)
 * Code review 10 high re-run H12: fence / rally points edited after the read (S80 Fence / Rally tabs, the S39 My
 * zones before a send) are not the drone's any more: geoState "edited" (fenceEdited / rallyEdited) until a read again,
 * this plan's own send of that part (sendPlanComplete; fenceSendComplete is not used: it comes from any controller of
 * the drone's fence manager, e.g. the S32 upload of the Fly view's fence) or another source. The core sets every
 * controller dirty again after a refused send (Simple mode): that is not an edit (review of the H12 fix).
 * A read this plan did not ask for (S32 "Read again" uses the Fly view controller on the same fence manager) and did
 * not take (no loadComplete) leaves the plan's lists as they were: it changes nothing once the state is known (it made
 * S39 red until a read again; code review 10 high re-run 2). The connect read is still "failed" when not taken.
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
    property bool   fenceEdited: false      // the plan's fence was changed after the drone's was read (H12)
    property bool   rallyEdited: false      // the plan's rally points were changed after the read (H12)
    signal sourceReset()                    // the plan's fence / rally points are no longer a file's: counts noted are old

    property bool _rereadWanted: false
    property int  _fSeen: 0
    property int  _rSeen: 0
    property bool _fGot: false
    property bool _rGot: false
    property bool _fAsked: false            // reread() asked the fence / rally read now ending
    property bool _rAsked: false

    readonly property var  _f: plan ? plan.geoFenceController : null
    readonly property var  _r: plan ? plan.rallyPointController : null
    readonly property bool _fSup: !!_f && _f.supported
    readonly property bool _rSup: !!_r && _r.supported

    readonly property string geoState: !plan || plan.offline ? "offline"
                                     : geoSource === "file" ? "file"
                                     : (_fSup && fenceRead === "failed") || (_rSup && rallyRead === "failed") ? "failed"
                                     // a fence / rally upload that failed: the drone may hold a part, none or the old ones
                                     : (_fSup && fenceRead === "unsent") || (_rSup && rallyRead === "unsent") ? "unsent"
                                     : (_fSup && fenceRead === "") || (_rSup && rallyRead === "") ? "reading"
                                     : (_fSup && fenceEdited) || (_rSup && rallyEdited) ? "edited" : "drone"
    // The plan's rally points are the drone's own (read, not edited, not a file, not an upload that failed): S39 shows
    // one above the height limit as a caution, not a block (user 2026-12-08 option A). Decided for the rally part
    // alone: a fence-only failure keeps them the drone's (review 2026-12-09 (2) #1).
    readonly property bool rallyFromDrone: !!plan && !plan.offline && geoSource !== "file" && _rSup
                                           && rallyRead === "ok" && !rallyEdited
    // the part whose read failed (geoState "failed"): S39 names it; a tap reads only it again (review 2026-12-09 (4))
    readonly property string failedPart: {
        var f = _fSup && fenceRead === "failed", r = _rSup && rallyRead === "failed"
        return f && r ? "both" : f ? "fence" : r ? "rally" : ""
    }
    // a fence / rally transaction (read or write) is running: a file opened now would be replaced by a read that ends
    // after it (code review 10 high-3 #3)
    readonly property bool syncing: !!plan && !plan.offline && ((!!_f && _f.syncInProgress) || (!!_r && _r.syncInProgress))

    // read the drone's fence and rally points into the plan (New plan, S39 "read again"); busy: done when the sync ends.
    // missingOnly: read only the parts not read yet or whose read failed, and keep an edited / unsent part. A fence read
    // that failed made New plan read both again and drop an S80 rally point edit without asking (review 2026-12-09 (3),
    // pre-existing). Decided when the read starts (a read that waits for a sync sees the states it leaves).
    property bool _rereadMissingOnly: false
    // S39 started a send of this plan to this drone: only its sendPlanComplete counts. The core restarted the chain
    // of a send cut by a drone change for the next mission upload (a Fly view Resume) and said sendPlanComplete for it
    // (review 2026-12-09 (4), pre-existing; the core now ends the chain on a drone change too)
    property bool _ownSend: false
    function noteSend() { _ownSend = true }
    // The core says sendPlanComplete in the call that ends the send's last sync, and the next step of the chain starts
    // in the call that ends the step before: a sync end still open after that call is a send that stopped without a
    // result (e.g. the link went away). Decided here, not by S39, which stops waiting when it is reopened (review
    // 2026-12-09 (5) nit): the drone's lists are not known, and no later sendPlanComplete is this send's.
    function _checkOwnSendEnded() {
        if (_ownSend && plan && !plan.syncInProgress) markUnsent()
    }
    function reread(missingOnly) {
        var only = missingOnly === true
        if (_rereadWanted) only = only && _rereadMissingOnly     // a waiting full read stays full
        var v = plan ? plan.managerVehicle : null
        if (!plan || plan.offline) { _rereadWanted = false; rereadBusy = false; return false }
        if (!v || !v.initialConnectComplete || plan.syncInProgress || syncing) {
            _rereadWanted = true; _rereadMissingOnly = only; rereadBusy = true; return false
        }
        _rereadWanted = false; rereadBusy = false
        var doF = _fSup, doR = _rSup
        if (only && geoSource !== "file") {
            doF = doF && (fenceRead === "" || fenceRead === "failed")
            doR = doR && (rallyRead === "" || rallyRead === "failed")
            if (!doF && !doR) return false
        }
        geoSource = ""
        sourceReset()
        if (doF) { fenceEdited = false; fenceRead = ""; _fAsked = true; _f.loadFromVehicle(); if (!_f.syncInProgress) { fenceRead = "failed"; _fAsked = false } }
        if (doR) { rallyEdited = false; rallyRead = ""; _rAsked = true; _r.loadFromVehicle(); if (!_r.syncInProgress) { rallyRead = "failed"; _rAsked = false } }
        return true
    }
    // The plan's syncInProgressChanged queued this before the controllers' checks of the read that just ended: take
    // that read's result first, or a missing-only read read the part again that had just come in (review 2026-12-09
    // (4) nit). The core says loadComplete in the same call that ends the sync, so the result is there.
    function _rereadLater() {
        if (!_rereadWanted) return
        _checkFence(); _checkRally()
        reread(_rereadMissingOnly)
    }
    // the drone confirmed the whole plan (mission, fence, rally points): it now has the plan's
    // S39 gave up waiting for the send's result ("not confirmed"): the drone may hold none, a part or the old ones
    // (review 2026-12-09 (2), pre-existing)
    // A drone that went offline (or another drone) says nothing about this plan: ignored (review 2026-12-09 (3) nit;
    // S39 also stops waiting when the plan's drone changes)
    function markUnsent() {
        _ownSend = false
        if (geoSource === "file" || !plan || plan.offline) return
        if (_fSup) fenceRead = "unsent"
        if (_rSup) rallyRead = "unsent"
    }
    function markSent() { geoSource = ""; fenceRead = "ok"; rallyRead = "ok"; fenceEdited = false; rallyEdited = false }
    // an edit = the controller turned dirty outside a read or send (a read fills the lists while it syncs and ends
    // with dirty false); checked after the change settles
    function _checkEdit() {
        if (geoSource === "file" || (plan && plan.syncInProgress)) return
        if (_f && _f.dirty && !_f.syncInProgress && fenceRead === "ok") fenceEdited = true
        if (_r && _r.dirty && !_r.syncInProgress && rallyRead === "ok") rallyEdited = true
    }

    function _result(ctrl, seen, got, asked, state) {
        var s = ctrl.lastLoadSerial()
        if (s === seen) return { seen: seen, res: "" }      // no read ended (a write, or a loadComplete without a read)
        if (!got && !asked && state !== "") return { seen: s, res: "" }    // another controller's read: plan unchanged
        return { seen: s, res: got && ctrl.lastLoadSucceeded() ? "ok" : "failed" }
    }
    function _checkFence() {
        if (!_f || _f.syncInProgress) return
        var c = _result(_f, _fSeen, _fGot, _fAsked, fenceRead); _fSeen = c.seen
        if (c.res !== "") _fAsked = false
        if (c.res !== "" && geoSource !== "file") fenceRead = c.res
    }
    function _checkRally() {
        if (!_r || _r.syncInProgress) return
        var c = _result(_r, _rSeen, _rGot, _rAsked, rallyRead); _rSeen = c.seen
        if (c.res !== "") _rAsked = false
        if (c.res !== "" && geoSource !== "file") rallyRead = c.res
    }
    Connections {
        target: gs._f
        ignoreUnknownSignals: true
        function onSyncInProgressChanged() { if (gs._f.syncInProgress) gs._fGot = false; else Qt.callLater(gs._checkFence) }
        function onLoadComplete() { gs._fGot = true; Qt.callLater(gs._checkFence) }
        function onDirtyChanged() { Qt.callLater(gs._checkEdit) }
    }
    Connections {
        target: gs._r
        ignoreUnknownSignals: true
        function onSyncInProgressChanged() { if (gs._r.syncInProgress) gs._rGot = false; else Qt.callLater(gs._checkRally) }
        function onLoadComplete() { gs._rGot = true; Qt.callLater(gs._checkRally) }
        function onDirtyChanged() { Qt.callLater(gs._checkEdit) }
    }
    // another drone or a reconnect: nothing read from it yet (its read counter starts again); a file stays a file
    Connections {
        target: gs.plan
        ignoreUnknownSignals: true
        function onManagerVehicleChanged() {
            gs._fSeen = gs._f ? gs._f.lastLoadSerial() : 0
            gs._rSeen = gs._r ? gs._r.lastLoadSerial() : 0
            gs._fGot = false; gs._rGot = false
            gs._fAsked = false; gs._rAsked = false
            gs.rereadBusy = false; gs._rereadWanted = false
            gs.fenceEdited = false; gs.rallyEdited = false
            gs._ownSend = false
            if (gs.geoSource !== "file") { gs.fenceRead = ""; gs.rallyRead = ""; gs.sourceReset() }
        }
        function onSyncInProgressChanged() {
            if (gs.plan && !gs.plan.syncInProgress && gs._ownSend) Qt.callLater(gs._checkOwnSendEnded)
            if (gs.plan && !gs.plan.syncInProgress && gs._rereadWanted) Qt.callLater(gs._rereadLater)
        }
        // this plan's send ended: a part that went through is on the drone now. The core set the controllers dirty just
        // before this signal when anything failed (the _checkEdit queued for it is skipped)
        function onSendPlanComplete(missionError, fenceError, rallyError) {
            if (!gs._ownSend) return
            gs._ownSend = false
            // the check queued by the core's dirty change runs first; the flag never outlives it (no dirty change =
            // nothing queued, and the next real edit must count)
            if (!fenceError) gs.fenceEdited = false
            if (!rallyError) gs.rallyEdited = false
            // a part that did not go through: what the drone holds now is not known (review, pre-existing). A part
            // not sent because the drone refused the mission (the chain ends there, item 49) left the drone's list as
            // it was: its state stays. A part skipped for a busy manager stays "not known": another controller's
            // transfer (e.g. a My zones upload) is changing that list on the drone (review of item 49)
            var fSkip = missionError && gs.plan.lastSendFenceSkipped(), rSkip = missionError && gs.plan.lastSendRallySkipped()
            if (gs.geoSource !== "file") {
                if (fenceError && !fSkip && gs._fSup) gs.fenceRead = "unsent"
                if (rallyError && !rSkip && gs._rSup) gs.rallyRead = "unsent"
                // a part that went through now is the drone's again (review 2026-12-09 (2))
                if (!fenceError && gs.fenceRead === "unsent") gs.fenceRead = "ok"
                if (!rallyError && gs.rallyRead === "unsent") gs.rallyRead = "ok"
            }
            // The core set every controller dirty again for a refused send (Simple mode, keeps the mission on a
            // re-read). That is no edit, and a controller left dirty never reports the next edit (dirtyChanged only
            // on a change: review of the H12 fix). Clear it for the parts that hold no edit; the mission keeps the
            // plan dirty. Done here, before the _checkEdit queued for the core's change runs.
            if (missionError || fenceError || rallyError) {
                if (gs._f && !gs.fenceEdited) gs._f.dirty = false
                if (gs._r && !gs.rallyEdited) gs._r.dirty = false
            }
        }
    }
    Connections {
        target: gs.plan ? gs.plan.managerVehicle : null
        ignoreUnknownSignals: true
        function onInitialConnectComplete() { if (gs._rereadWanted) Qt.callLater(gs._rereadLater) }
    }
    // made while a drone is already connected (its connect read already ended): read its fence / rally points now
    Component.onCompleted: if (plan && !plan.offline) Qt.callLater(reread)
}

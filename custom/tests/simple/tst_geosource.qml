// S39 fence / rally source (SimpleGeoSource): reads that really ended, not a loadComplete without a read; a vehicle
// change or a busy read again never leaves a stuck state (code review 10 high-3 #2 #3)
import QtQuick 2.12
import QtTest 1.12
import "../../res/Simple"

Item {
    id: root

    GeoCtrlMock { id: fence }
    GeoCtrlMock { id: rally }
    QtObject {
        id: vehicle
        property bool initialConnectComplete: true
    }
    QtObject {
        id: plan
        property bool offline: false
        property bool syncInProgress: fence.syncInProgress || rally.syncInProgress
        property var  managerVehicle: vehicle
        property var  geoFenceController: fence
        property var  rallyPointController: rally
        property bool fenceSkipped: false   // the part was not sent at all (refused mission, busy manager)
        property bool rallySkipped: false
        function lastSendFenceSkipped() { return fenceSkipped }
        function lastSendRallySkipped() { return rallySkipped }
        signal sendPlanComplete(bool missionError, bool fenceError, bool rallyError)
        // core (Simple mode): a refused send sets every controller dirty again, then says the plan was not sent
        function failSend() { gs.noteSend(); fence.dirty = true; rally.dirty = true; sendPlanComplete(true, false, false) }
    }

    SimpleGeoSource { id: gs; plan: plan }

    TestCase {
        name: "GeoSource"
        when: windowShown

        function init() {
            plan.offline = false
            fence.syncInProgress = false; rally.syncInProgress = false
            fence.requested = false; rally.requested = false
            fence.isEmpty = true; rally.isEmpty = true
            fence.dirty = false; rally.dirty = false
            gs.geoSource = ""
            plan.fenceSkipped = false; plan.rallySkipped = false
            plan.managerVehicleChanged()
            wait(0)
        }
        // S39 started this send (SimpleGeoSource takes only the result of a send S39 started)
        function ownSend(m, f, r) { gs.noteSend(); plan.sendPlanComplete(m, f, r) }
        function connectRead(fOk, rOk) {
            fence.syncInProgress = true; rally.syncInProgress = true
            fence.finishRead(fOk); rally.finishRead(rOk)
            wait(0)
        }

        function test_connectReadOk() {
            compare(gs.geoState, "reading")
            connectRead(true, true)
            compare(gs.geoState, "drone")
        }
        // review: the loadComplete sent when a drone becomes active (no read, stale false) made it "failed"
        function test_loadCompleteWithoutRead() {
            fence.ok = false; rally.ok = false
            fence.loadComplete(); rally.loadComplete()
            wait(0)
            compare(gs.geoState, "reading")
            connectRead(true, true)
            compare(gs.geoState, "drone")
        }
        // review: a read again cut by a reconnect stayed "failed" / "reading" for ever
        function test_rereadCutByReconnect() {
            connectRead(true, true)
            gs.geoSource = "file"
            verify(gs.reread())
            compare(gs.geoState, "reading")
            plan.managerVehicleChanged()                // the old drone's managers never answer
            fence.ok = false; fence.loadComplete()      // stale loadComplete of the new drone
            wait(0)
            compare(gs.geoState, "reading")
            connectRead(true, true)
            compare(gs.geoState, "drone")
        }
        function test_failedThenOk() {
            connectRead(false, true)
            compare(gs.geoState, "failed")
            verify(gs.reread())
            fence.finishRead(true); rally.finishRead(true)
            wait(0)
            compare(gs.geoState, "drone")
        }
        // Plan view keeps a plan that is not empty unless the read was asked for: not the drone's
        function test_readNotTakenIsFailed() {
            fence.isEmpty = false; rally.isEmpty = false
            connectRead(true, true)
            compare(gs.geoState, "failed")
            verify(gs.reread())
            fence.finishRead(true); rally.finishRead(true)
            wait(0)
            compare(gs.geoState, "drone")
        }
        function test_writeChangesNothing() {
            connectRead(true, true)
            fence.write(); rally.write()
            wait(0)
            compare(gs.geoState, "drone")
        }
        // S39 "read again" while the plan syncs: busy, then done when the sync ends
        function test_busyRereadRetries() {
            connectRead(false, false)
            fence.syncInProgress = true
            verify(!gs.reread())
            verify(gs.rereadBusy)
            verify(gs.syncing)
            fence.syncInProgress = false
            wait(0); wait(0)
            verify(!gs.rereadBusy)
            verify(fence.requested && rally.requested)
            fence.finishRead(true); rally.finishRead(true)
            wait(0)
            compare(gs.geoState, "drone")
        }
        function test_fileStaysFile() {
            connectRead(true, true)
            gs.geoSource = "file"
            connectRead(false, false)
            compare(gs.geoState, "file")
            plan.managerVehicleChanged()
            compare(gs.geoState, "file")
        }
        function test_unsupportedRally() {
            rally.supported = false
            connectRead(true, false)
            compare(gs.geoState, "drone")
            rally.supported = true
        }
        // code review 10 high re-run H12: fence / rally points edited after the read (S80 Fence / Rally tabs) are not
        // the drone's any more: S39 must say Send replaces them, and an edited rally point is the pilot's
        function test_editedAfterRead() {
            connectRead(true, true)
            compare(gs.geoState, "drone")
            fence.dirty = true
            wait(0); wait(0)
            compare(gs.geoState, "edited")
            verify(gs.fenceEdited); verify(!gs.rallyEdited)
            verify(gs.reread())
            fence.finishRead(true); rally.finishRead(true)
            wait(0); wait(0)
            compare(gs.geoState, "drone")
        }
        function test_rallyEdited() {
            connectRead(true, true)
            rally.dirty = true
            wait(0); wait(0)
            compare(gs.geoState, "edited")
            verify(gs.rallyEdited)
            gs.markSent()
            compare(gs.geoState, "drone")
        }
        function test_readFillingIsNotAnEdit() {
            connectRead(true, true)
            verify(gs.reread())                             // loadFromVehicle: dirty while the lists fill
            wait(0); wait(0)
            fence.finishRead(true); rally.finishRead(true)
            wait(0); wait(0)
            compare(gs.geoState, "drone")
        }
        // review of the H12 fix: fenceSendComplete comes from any controller on the drone's fence manager (S32 sends the
        // Fly view's fence): it must not clear this plan's edit; only this plan's own send does
        function test_otherFenceSendKeepsEdit() {
            connectRead(true, true)
            fence.dirty = true
            wait(0); wait(0)
            fence.fenceSendComplete(false)
            compare(gs.geoState, "edited")
            ownSend(true, false, false)       // this plan's fence and rally went through, the mission did not
            compare(gs.geoState, "drone")
        }
        // review of the H12 fix: a refused send sets the controllers dirty again (core): that is no pilot edit
        function test_failedSendIsNotAnEdit() {
            connectRead(true, true)
            plan.failSend()
            wait(0); wait(0)
            compare(gs.geoState, "drone")
            verify(!gs.rallyEdited)
            fence.dirty = false; rally.dirty = false
        }
        // review of the H12 fix (2): the core leaves the controllers dirty after a refused send, so a later edit did
        // not change dirty and was never seen ("stay as they are" while Send replaced them)
        function test_editAfterRefusedSendIsSeen() {
            connectRead(true, true)
            plan.failSend()
            wait(0); wait(0)
            compare(gs.geoState, "drone")
            rally.dirty = true                          // S80 adds a rally point (core: setDirty(true))
            wait(0); wait(0)
            compare(gs.geoState, "edited")
            verify(gs.rallyEdited)
        }
        // pre-existing (same review): a fence / rally upload that failed leaves the drone's unknown, not "the drone's"
        function test_fenceSendErrorIsUnsent() {
            connectRead(true, true)
            ownSend(false, true, false)
            wait(0)
            compare(gs.geoState, "unsent")
            verify(gs.reread())
            connectRead(true, true)
            compare(gs.geoState, "drone")
        }
        // review 2026-12-09 (2) #1: a fence-only failure does not make the drone's rally points the plan's (option A:
        // a rally point read from the drone above the limit is a caution, not a block)
        function test_fenceErrorKeepsDronesRally() {
            connectRead(true, true)
            verify(gs.rallyFromDrone)
            ownSend(false, true, false)
            wait(0)
            compare(gs.geoState, "unsent")
            verify(gs.rallyFromDrone)
            ownSend(false, false, true)
            wait(0)
            verify(!gs.rallyFromDrone)
        }
        function test_rallyFromDroneOnlyAfterRead() {
            verify(!gs.rallyFromDrone)                  // not read yet
            connectRead(true, false)
            verify(!gs.rallyFromDrone)                  // rally read failed
            gs.geoSource = "file"
            verify(!gs.rallyFromDrone)
        }
        // review 2026-12-09 (2) pre-existing #3: a send that ended without a result leaves both unknown
        function test_unconfirmedSendIsUnsent() {
            connectRead(true, true)
            gs.markUnsent()
            compare(gs.geoState, "unsent")
            verify(!gs.rallyFromDrone)
        }
        // review 2026-12-09 (2) nit: a part that goes through on a later send is the drone's again
        function test_laterSendClearsUnsentPart() {
            connectRead(true, true)
            ownSend(false, true, true)
            wait(0)
            compare(gs.geoState, "unsent")
            ownSend(true, false, false)   // fence and rally through, the mission refused
            wait(0)
            compare(gs.geoState, "drone")
        }
        // round 10 item 49: a refused mission stops the chain; the fence and rally points are not sent (skipped), so the
        // drone keeps its own lists: their state stays "the drone's", not "not known"
        function test_refusedMissionKeepsDronesLists() {
            connectRead(true, true)
            plan.fenceSkipped = true; plan.rallySkipped = true
            ownSend(true, true, true)
            wait(0); wait(0)
            compare(gs.fenceRead, "ok")
            compare(gs.rallyRead, "ok")
            verify(gs.rallyFromDrone)
            fence.dirty = false; rally.dirty = false
        }
        // review of item 49: a part skipped for a busy manager (mission sent) is another transfer's: not known
        function test_busySkipIsUnsent() {
            connectRead(true, true)
            plan.fenceSkipped = true
            ownSend(false, true, false)
            wait(0); wait(0)
            compare(gs.fenceRead, "unsent")
            compare(gs.rallyRead, "ok")
        }
        function test_rallySendErrorIsUnsent() {
            connectRead(true, true)
            ownSend(false, false, true)
            wait(0)
            compare(gs.geoState, "unsent")
            plan.managerVehicleChanged()
            wait(0)
            compare(gs.geoState, "reading")
        }
        // S32 "Read again" reads the drone's fence through the Fly view controller: the shared manager ends a read this
        // plan did not ask for and does not take (no loadComplete). The plan still holds what was read before: S39 must
        // not turn red (code review 10 high re-run 2, open nit)
        function otherRead(ctrl, success) {
            ctrl.syncInProgress = true
            ctrl.ok = success; ctrl.serial++
            ctrl.syncInProgress = false                     // no loadComplete: not asked by this plan, plan not empty
            wait(0); wait(0)
        }
        function test_otherControllerReadKeepsState() {
            connectRead(true, true)
            fence.isEmpty = false
            otherRead(fence, true)
            compare(gs.geoState, "drone")
            otherRead(fence, false)                         // a failed read elsewhere does not change the plan's
            compare(gs.geoState, "drone")
        }
        function test_connectReadNotTakenIsFailed() {       // the connect read is still "failed" when the plan kept its own
            fence.isEmpty = false; rally.isEmpty = false
            fence.syncInProgress = true; rally.syncInProgress = true
            fence.finishRead(true); rally.finishRead(true)
            wait(0); wait(0)
            compare(gs.geoState, "failed")
        }
        // review 2026-12-09 (3) pre-existing: only the fence read failed and the pilot edited a rally point (S80); New plan
        // read both again and dropped the rally edit without asking. Only the parts not read are read again.
        function test_rereadMissingKeepsEdit() {
            connectRead(false, true)
            rally.dirty = true
            wait(0); wait(0)
            verify(gs.rallyEdited)
            compare(gs.geoState, "failed")
            verify(gs.reread(true))
            verify(fence.requested)
            verify(!rally.requested)
            verify(gs.rallyEdited)
            fence.finishRead(true)
            wait(0); wait(0)
            compare(gs.geoState, "edited")
            verify(gs.rallyEdited)
            rally.dirty = false
        }
        // the same while the plan syncs: the read waits, and still reads only the part that is missing
        function test_rereadMissingWaitsForSync() {
            connectRead(false, true)
            rally.dirty = true
            wait(0); wait(0)
            fence.syncInProgress = true
            verify(!gs.reread(true))
            verify(gs.rereadBusy)
            fence.syncInProgress = false
            wait(0); wait(0)
            verify(fence.requested)
            verify(!rally.requested)
            verify(gs.rallyEdited)
            fence.finishRead(true)
            wait(0); wait(0)
            compare(gs.geoState, "edited")
            rally.dirty = false
        }
        // review 2026-12-09 (4) nit: a read again that waited for the connect read ran before that read's result was
        // taken and read the part again that had just come in
        function test_rereadMissingAfterConnectRead() {
            fence.syncInProgress = true; rally.syncInProgress = true
            verify(!gs.reread(true))
            verify(gs.rereadBusy)
            fence.finishRead(true); rally.finishRead(true)
            wait(0); wait(0); wait(0)
            verify(!fence.requested); verify(!rally.requested)
            verify(!gs.rereadBusy)
            compare(gs.geoState, "drone")
        }
        // S39 names the part whose read failed (review 2026-12-09 (4) nit)
        function test_failedPart() {
            connectRead(false, true)
            compare(gs.failedPart, "fence")
            verify(gs.reread())
            fence.finishRead(true); rally.finishRead(false)
            wait(0); wait(0)
            compare(gs.failedPart, "rally")
            verify(gs.reread())
            fence.finishRead(false); rally.finishRead(false)
            wait(0); wait(0)
            compare(gs.failedPart, "both")
            verify(gs.reread())
            fence.finishRead(true); rally.finishRead(true)
            wait(0); wait(0)
            compare(gs.failedPart, "")
        }
        // nothing is missing: nothing is read
        function test_rereadMissingNothingToRead() {
            connectRead(true, true)
            verify(!gs.reread(true))
            verify(!gs.rereadBusy)
            verify(!fence.requested && !rally.requested)
            compare(gs.geoState, "drone")
        }
        // a full read again (S39 second tap) still drops the edits
        function test_rereadAllDropsEdit() {
            connectRead(false, true)
            rally.dirty = true
            wait(0); wait(0)
            verify(gs.reread())
            verify(fence.requested && rally.requested)
            verify(!gs.rallyEdited)
            fence.finishRead(true); rally.finishRead(true)
            wait(0); wait(0)
            compare(gs.geoState, "drone")
        }
        // review 2026-12-09 (3) nit: a send result given up on after the drone went offline says nothing about the
        // fence / rally points the plan holds now
        function test_markUnsentOfflineIgnored() {
            connectRead(true, true)
            plan.offline = true
            gs.markUnsent()
            plan.offline = false
            compare(gs.geoState, "drone")
        }
        // review 2026-12-09 (4) pre-existing: the core restarted an old send's chain for another upload (a Fly view
        // Resume after the drone came back) and said sendPlanComplete: this plan did not send, its edits stay
        function test_sendNotStartedIgnored() {
            connectRead(true, true)
            rally.dirty = true
            wait(0); wait(0)
            compare(gs.geoState, "edited")
            plan.sendPlanComplete(false, false, false)
            wait(0)
            compare(gs.geoState, "edited")
            rally.dirty = false
        }
        function test_sendOfOldDroneIgnored() {
            connectRead(true, true)
            gs.noteSend()
            plan.managerVehicleChanged()
            connectRead(true, true)
            plan.sendPlanComplete(false, true, true)        // the old send's result, after the drone came back
            wait(0)
            compare(gs.geoState, "drone")
        }
        // review 2026-12-09 (5) nit: S39 reopened during a send stops waiting; a chain that ended without a result left
        // _ownSend set, and a later stale sendPlanComplete was taken as this plan's. The sync end decides it now.
        function test_ownSendEndsWithSync() {
            connectRead(true, true)
            rally.dirty = true
            wait(0); wait(0)
            gs.noteSend()
            fence.syncInProgress = true                     // this plan's send runs (its fence step)
            fence.syncInProgress = false                    // ... and stops without a sendPlanComplete
            wait(0); wait(0)
            compare(gs.geoState, "unsent")                  // the drone's lists are not known
            plan.sendPlanComplete(false, false, false)      // a stale result later
            wait(0)
            compare(gs.geoState, "unsent")
            rally.dirty = false
        }
        // the result comes in the call that ends the sync: no "unsent"
        function test_ownSendResultWithSync() {
            connectRead(true, true)
            gs.noteSend()
            fence.syncInProgress = true
            fence.syncInProgress = false
            plan.sendPlanComplete(false, false, false)
            wait(0); wait(0)
            compare(gs.geoState, "drone")
        }
        function test_markSent() {
            connectRead(false, false)
            gs.markSent()
            compare(gs.geoState, "drone")
        }
    }
}

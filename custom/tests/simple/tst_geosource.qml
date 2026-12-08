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
            gs.geoSource = ""
            plan.managerVehicleChanged()
            wait(0)
        }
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
        function test_markSent() {
            connectRead(false, false)
            gs.markSent()
            compare(gs.geoState, "drone")
        }
    }
}

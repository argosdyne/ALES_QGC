// S92 mission not finished: Continue from waypoint N checks the live resume state at the tap (code review round 5 #13)
import QtQuick 2.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    QtObject {
        id: vsd
        property bool present: true
        property bool connected: true
        property bool armed: false
        property bool flying: false
        property string tetherMissionBlock: ""
        property QtObject vehicle: QtObject {
            property string flightMode: "Loiter"
            readonly property string missionFlightMode: "Auto"
            property QtObject altitudeRelative: QtObject { property var rawValue: 0 }
            property int missionImageCount: -1
        }
    }
    QtObject {
        id: guided
        property bool showResumeMission: true
        property int  _resumeMissionIndex: 5
        property bool _missionSyncInProgress: false
        readonly property int actionResumeMission: 42
        property int  sent: 0
        function executeAction(action, a, b) { if (action === actionResumeMission) sent++ }
    }

    // mission controller double for Remove (code review 10 #35)
    QtObject {
        id: mcd
        property bool syncInProgress: false
        property int  removeCalls: 0
        signal removeAllFromVehicleFinished(bool error)
        signal resumeMissionReady()
        signal resumeMissionUploadFail()
        function removeAllFromVehicle() { removeCalls++ }
    }
    QtObject { id: pland; property QtObject missionController: mcd }

TestCase {
    id: tc
    name: "SimpleMissionResult"
    when: windowShown

    Component { id: cardComp; SimpleMissionResult { } }

    property var card: null
    function init() {
        guided.showResumeMission = true; guided._resumeMissionIndex = 5; guided._missionSyncInProgress = false
        guided.sent = 0; vsd.connected = true; vsd.tetherMissionBlock = ""
        card = createTemporaryObject(cardComp, root, { vs: vsd, guided: guided, plan: null })
        // the state the card takes 1.5 s after the disarm (decide timer): S92, resumable at waypoint 5
        card.canResume = true; card.finished = false; card.resumeIndex = 5; card.shown = true
    }
    function button() { return findChild(card, "missionDone") }
    function note() { return String(findChild(card, "missionNote").text) }

    function test_continue_when_still_resumable() {
        verify(card.resumeNow)
        verify(button().enabled_)
        button().clicked()
        compare(guided.sent, 1)
        verify(card.resuming)
    }
    // user 2026-12-09: no Continue while the drone is on the tether or the station does not answer
    function test_continue_off_on_tether() {
        vsd.tetherMissionBlock = "Missions are off while the drone is on the tether (ground power delivered)."
        verify(!button().enabled_, "Continue is off")
        button().clicked()
        compare(guided.sent, 0, "even a click that gets through sends nothing")
        verify(note().indexOf("on the tether") >= 0, note())
        vsd.tetherMissionBlock = ""
        verify(button().enabled_)
    }
    function test_mission_cleared_after_battery_swap() {
        guided.showResumeMission = false           // the drone's mission was cleared and re-read (0-1 items)
        verify(!card.resumeNow)
        verify(!button().enabled_, "Continue is off")
        button().clicked()                         // even a click that gets through sends nothing
        compare(guided.sent, 0)
        verify(note().indexOf("mission changed") >= 0, note())
    }
    function test_resume_point_moved() {
        guided._resumeMissionIndex = 3             // a re-read moved the resume point: the card would say 5, send 3
        verify(!card.resumeNow)
        verify(!button().enabled_)
        button().clicked()
        compare(guided.sent, 0)
    }
    function test_reading_and_link_lost() {
        guided._missionSyncInProgress = true; guided.showResumeMission = false
        verify(note().indexOf("Reading") >= 0, note())
        verify(!button().enabled_)
        guided._missionSyncInProgress = false; guided.showResumeMission = true
        verify(button().enabled_, "back after the read")
        vsd.connected = false
        verify(!button().enabled_, "not without a link")
    }
    function test_finished_card_closes() {
        card.canResume = false; card.finished = true
        verify(button().enabled_)
        button().clicked()
        verify(!card.shown)
        compare(guided.sent, 0)
    }

    // code review 10 #35: "removed" only after the drone confirms; refused / busy are said
    SignalSpy { id: toastSpy; signalName: "toast" }
    SignalSpy { id: levelSpy; signalName: "toastLevel" }
    function _removeCard() {
        mcd.syncInProgress = false; mcd.removeCalls = 0
        var c = createTemporaryObject(cardComp, root, { vs: vsd, guided: guided, plan: pland })
        c.canResume = false; c.finished = true; c.shown = true
        toastSpy.target = c; levelSpy.target = c; toastSpy.clear(); levelSpy.clear()
        return c
    }
    function test_remove_waits_for_the_drone() {
        var c = _removeCard()
        findChild(c, "missionRemove").clicked()
        compare(mcd.removeCalls, 1)
        verify(c.shown, "still open until the drone answers")
        compare(toastSpy.count, 0, "no 'removed' before the answer")
        verify(!findChild(c, "missionRemove").enabled_, "no second delete while waiting")
        mcd.removeAllFromVehicleFinished(false)
        verify(!c.shown)
        compare(toastSpy.count, 1)
    }
    function test_remove_refused() {
        var c = _removeCard()
        findChild(c, "missionRemove").clicked()
        mcd.removeAllFromVehicleFinished(true)
        verify(c.shown, "the card stays: the mission is still on the drone")
        compare(toastSpy.count, 0)
        compare(levelSpy.count, 1)
        compare(levelSpy.signalArguments[0][1], "danger")
        verify(findChild(c, "missionRemove").enabled_, "can try again")
    }
    function test_remove_while_syncing_is_said() {
        var c = _removeCard()
        mcd.syncInProgress = true
        findChild(c, "missionRemove").clicked()
        compare(mcd.removeCalls, 0, "the core would drop it")
        compare(levelSpy.count, 1)
        compare(toastSpy.count, 0)
        verify(c.shown)
    }
}
}

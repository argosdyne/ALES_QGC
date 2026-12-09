// S36 Go here card: the drone's answer decides (code review round 5 #12, round 6 #2: an answer before the card is
// active was dropped, no answer was shown as a refusal)
import QtQuick 2.12
import QtPositioning 5.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    QtObject {
        id: mapd
        property bool gotoProgressActive: false
        property string gotoProgressTermination: ""
        property bool gotoArrivalConfirmed: false
        property bool gotoProgressPaused: false
        property var  gotoProgressCoordinate: QtPositioning.coordinate(37.567, 126.978)
        property int  gotoProgressAltitudeMode: 0
        property int  cleared: 0
        function clearGotoProgress() { cleared++; gotoProgressActive = false }
        function confirmGotoArrival() { gotoArrivalConfirmed = true }
    }
    QtObject {
        id: veh
        property bool apmFirmware: true
        signal gotoLocationResult(int result)
        property var coordinate: QtPositioning.coordinate(37.566, 126.978)
        property QtObject groundSpeed: QtObject { property var rawValue: 5 }
        property QtObject altitudeRelative: QtObject { property var rawValue: 30 }
        property string flightMode: "Guided"
        property string gotoFlightMode: "Guided"
        property QtObject objectAvoidance: QtObject { property bool available: false; property bool enabled: false
                                                       property var distances: []; property real maxDistance: 0 }
    }

TestCase {
    id: tc
    name: "SimpleGoHereCard"
    when: windowShown

    Component { id: cardComp; SimpleGoHereCard { } }
    Component { id: spyComp; SignalSpy { } }
    property var card: null
    property var refused: null
    function init() {
        mapd.gotoProgressActive = false; mapd.cleared = 0; veh.apmFirmware = true
        card = createTemporaryObject(cardComp, root, { map: mapd, vehicle: veh, answerTimeoutMs: 300 })
        refused = createTemporaryObject(spyComp, tc, { target: card, signalName: "refused" })
    }

    // user 2026-12-09 (review (13)): Continue and Go around are refused while the tether lock is on
    function test_continue_and_go_around_refused_when_locked() {
        var bl = createTemporaryObject(spyComp, tc, { target: card, signalName: "blocked" })
        card.blockedText = "Go here is off: the tether station does not answer."
        card.resume();   compare(bl.count, 1); compare(bl.signalArguments[0][0], card.blockedText)
        card.goAround(); compare(bl.count, 2)
        card.blockedText = ""
        card.resume();   compare(bl.count, 2)
    }
    function test_answer_before_active_is_used() {
        veh.gotoLocationResult(1)                  // ACK handled inside executeAction (nested event loop)
        mapd.gotoProgressActive = true             // completeGotoSelection afterwards
        verify(card.answered); verify(!card.unknown)
        compare(refused.count, 0)
        wait(500); compare(refused.count, 0); verify(!card.unknown, "no timeout after the answer")
    }
    function test_refusal_before_active() {
        veh.gotoLocationResult(0)
        mapd.gotoProgressActive = true
        tryCompare(refused, "count", 1)
        compare(mapd.cleared, 1)
    }
    function test_answer_while_active() {
        mapd.gotoProgressActive = true
        verify(!card.answered)
        veh.gotoLocationResult(1)
        verify(card.answered)
    }
    function test_refusal_while_active_is_not_kept() {
        mapd.gotoProgressActive = true
        veh.gotoLocationResult(0)
        tryCompare(refused, "count", 1)
        mapd.gotoProgressActive = true             // the next Go here at once: waits for its own answer
        verify(!card.answered)
        compare(refused.count, 1)
    }
    function test_no_answer_is_unknown_not_refused() {
        mapd.gotoProgressActive = true
        veh.gotoLocationResult(-1)                 // lost / duplicate
        verify(card.unknown); verify(card.answered, "arrival still detected")
        compare(refused.count, 0); compare(mapd.cleared, 0)
        verify(card.active)
    }
    function test_nothing_at_all_turns_unknown() {
        mapd.gotoProgressActive = true
        tryCompare(card, "unknown", true, 2000)
        compare(refused.count, 0); compare(mapd.cleared, 0)
    }
    function test_stale_answer_is_ignored() {
        veh.gotoLocationResult(0)
        card._lastAt = Date.now() - 5000           // an old answer from another Go here
        mapd.gotoProgressActive = true
        compare(refused.count, 0)
        verify(!card.answered)
    }
    function test_px4_does_not_wait() {
        veh.apmFirmware = false
        mapd.gotoProgressActive = true
        verify(card.answered); verify(!card.unknown)
        wait(500); verify(!card.unknown)
    }
}
}

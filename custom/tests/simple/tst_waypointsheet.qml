// S122 fly from a waypoint sheet and S19 mission progress card
import QtQuick 2.12
import QtTest 1.12
import QtPositioning 5.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    // map items: home 0, take-off 1, WP 2 with its photo command 3 (one visual item 2-3), WP 4, gripper release 5
    // (a command without position), WP 6, RTL 7
    QtObject {
        id: vis
        property var list: [
            { sequenceNumber: 0, lastSequenceNumber: 0, specifiesCoordinate: true,  isStandaloneCoordinate: false },
            { sequenceNumber: 1, lastSequenceNumber: 1, specifiesCoordinate: true,  isStandaloneCoordinate: false },
            { sequenceNumber: 2, lastSequenceNumber: 3, specifiesCoordinate: true,  isStandaloneCoordinate: false },
            { sequenceNumber: 4, lastSequenceNumber: 4, specifiesCoordinate: true,  isStandaloneCoordinate: false },
            { sequenceNumber: 5, lastSequenceNumber: 5, specifiesCoordinate: false, isStandaloneCoordinate: false },
            { sequenceNumber: 6, lastSequenceNumber: 6, specifiesCoordinate: true,  isStandaloneCoordinate: false },
            { sequenceNumber: 7, lastSequenceNumber: 7, specifiesCoordinate: false, isStandaloneCoordinate: false }]
        readonly property int count: list.length
        function get(i) { return list[i] }
    }
    QtObject {
        id: mc
        property var visualItems: vis
        property int currentMissionIndex: 3
        property int missionItemCount: 11          // home + 10 items
        property real missionTime: 600             // 10 min
    }
    QtObject {
        id: planD
        property string currentPlanFile: "C:/missions/Field A.plan"
        property QtObject missionController: mc
    }
    QtObject { id: nav; property real rawValue: NaN }
    QtObject { id: vehD; property QtObject distanceToNextWP: nav }
    QtObject { id: vsd; property bool missionActive: true; property var vehicle: vehD }
    // a simple map: WP A (seq 2) → WP B (seq 3), 100 m apart, for the leg share
    QtObject {
        id: legVis
        property var list: [
            { sequenceNumber: 0, isSimpleItem: true, specifiesCoordinate: true, isStandaloneCoordinate: false, coordinate: QtPositioning.coordinate(37.0, 127.0) },
            { sequenceNumber: 1, isSimpleItem: true, specifiesCoordinate: true, isStandaloneCoordinate: false, coordinate: QtPositioning.coordinate(37.0, 127.0) },
            { sequenceNumber: 2, isSimpleItem: true, specifiesCoordinate: true, isStandaloneCoordinate: false, coordinate: QtPositioning.coordinate(37.0, 127.0) },
            { sequenceNumber: 3, isSimpleItem: true, specifiesCoordinate: true, isStandaloneCoordinate: false, coordinate: QtPositioning.coordinate(37.0, 127.0).atDistanceAndAzimuth(100, 90) },
            { sequenceNumber: 4, isSimpleItem: true, specifiesCoordinate: false, isStandaloneCoordinate: false }]
        readonly property int count: list.length
        function get(i) { return list[i] }
    }
    QtObject { id: legMc; property var visualItems: legVis; property int currentMissionIndex: 3; property int missionItemCount: 5; property real missionTime: 400 }
    QtObject { id: legPlan; property string currentPlanFile: ""; property QtObject missionController: legMc }

TestCase {
    id: tc
    name: "SimpleWaypointSheet"
    when: windowShown

    Component { id: sheetComp; SimpleWaypointSheet { } }
    Component { id: cardComp; SimpleMissionCard { } }

    function text(s) { return String(findChild(s, "wpText").text) }

    function test_ahead_lists_skipped() {
        // flying to WP 2 (current 2): going on at WP 6 skips the map waypoints 2 and 4, not raw items 2 – 5
        var s = createTemporaryObject(sheetComp, root, { seq: 6, current: 2, inMission: true, items: vis })
        var t = text(s)
        verify(t.indexOf("waypoint 6") >= 0, t)
        verify(t.indexOf("2 – 4") >= 0, t)
        verify(findChild(s, "wpSlide").enabled)
        var spy = createTemporaryObject(sigSpy, root, { target: s, signalName: "confirmed" })
        findChild(s, "wpSlide").confirmed()
        compare(spy.count, 1)
        compare(spy.signalArguments[0][0], 6)
    }
    function test_next_one_skips_only_the_current_waypoint() {
        // current 3 = the photo command inside WP 2: WP 2 is the one skipped
        var s = createTemporaryObject(sheetComp, root, { seq: 4, current: 3, inMission: true, items: vis })
        verify(text(s).indexOf("Waypoint 2 is skipped") >= 0, text(s))
    }
    function test_same_is_disabled() {
        var s = createTemporaryObject(sheetComp, root, { seq: 3, current: 3, inMission: true })
        verify(text(s).indexOf("already") >= 0, text(s))
        verify(!findChild(s, "wpSlide").enabled)
    }
    function test_behind_and_paused() {
        var s = createTemporaryObject(sheetComp, root, { seq: 2, current: 5, inMission: true })
        verify(text(s).indexOf("back to waypoint 2") >= 0, text(s))
        s.inMission = false; s.seq = 5
        verify(text(s).indexOf("Resume mission continues from waypoint 5") >= 0, text(s))
        verify(findChild(s, "wpSlide").enabled, "paused at the same item: Resume from it is allowed")
    }

    function test_card_progress_and_skip() {
        mc.currentMissionIndex = 3
        var c = createTemporaryObject(cardComp, root, { vs: vsd, plan: planD })
        verify(c.visible)
        compare(c.total, 10)
        compare(String(findChild(c, "missionCardTitle").text), "Field A · Waypoint 3/10")
        compare(Math.round(c.fraction * 100), 20)
        compare(c.minutesLeft, 8)
        compare(c.height, SimpleTheme.px(64), "one-line strip (task 44648)")
        verify(!findChild(c, "missionCardSkip").visible, "Skip is in the strip's menu")
        verify(findChild(c, "missionCardMinutes").visible)
        mouseClick(c)
        verify(c.menuOpen)
        verify(findChild(c, "missionCardSkip").visible)
        var spy = createTemporaryObject(sigSpy, root, { target: c, signalName: "skipRequested" })
        mc.currentMissionIndex = 2                 // flying to WP 2: Skip goes to WP 4, never to its photo command 3
        findChild(c, "missionCardSkip").clicked()
        compare(spy.signalArguments[0][0], 4)
        mc.currentMissionIndex = 4                 // next is the gripper command 5 (no position): Skip goes to WP 6
        findChild(c, "missionCardSkip").clicked()
        compare(spy.signalArguments[1][0], 6)
        mc.currentMissionIndex = 6
        verify(!findChild(c, "missionCardSkip").enabled_, "no Skip at the last item")
        vsd.missionActive = false
        verify(!c.visible)
        vsd.missionActive = true
    }

    // user 2026-12-22: the % follows the drone along the leg, not only at each waypoint
    function test_card_progress_along_the_leg() {
        var c = createTemporaryObject(cardComp, root, { vs: vsd, plan: legPlan })
        compare(c.total, 4)
        nav.rawValue = NaN
        compare(Math.round(c.fraction * 100), 50, "no distance reported: items done only (2 of 4)")
        nav.rawValue = 100
        compare(Math.round(c.fraction * 100), 50, "at the start of the 100 m leg")
        nav.rawValue = 40
        compare(Math.round(c.legShare * 100), 60)
        compare(Math.round(c.fraction * 100), 65, "(2 + 0.6) / 4")
        nav.rawValue = 0
        compare(Math.round(c.fraction * 100), 75)
        legMc.currentMissionIndex = 4                // a command without a position: share 0
        compare(c.legShare, 0)
        legMc.currentMissionIndex = 3
        nav.rawValue = NaN
    }

    Component { id: sigSpy; SignalSpy { } }
}
}

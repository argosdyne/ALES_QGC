// S35 / S38: map tap menu rules (Go here allowed or why not), coordinates check, change-altitude sheet
import QtQuick 2.12
import QtPositioning 5.12
import QtTest 1.12
import QGroundControl 1.0
import "../../res/Simple"

Item {
    id: root
    width: 1920; height: 1080

    // vehicle double: what the sheets and the menu read
    QtObject {
        id: veh
        property var  coordinate: QtPositioning.coordinate(37.5665, 126.9780)
        property QtObject altitudeRelative: QtObject { property var rawValue: 47 }
        property var homePosition: QtPositioning.coordinate()
        property QtObject altitudeAMSL:     QtObject { property var rawValue: 85 }
        property QtObject groundSpeed:      QtObject { property var rawValue: 0 }
        property QtObject objectAvoidance:  QtObject { property bool available: false; property bool enabled: false
                                                        property var distances: []; property real maxDistance: 0 }
        property string flightMode: "Guided"
        property string gotoFlightMode: "Guided"
        // the menu reads the circle fence through a FactPanelController once parameters are ready (2dab808cf)
        property bool apmFirmware: false
        property QtObject parameterManager: QtObject { property bool parametersReady: false }
    }
    // vehicle-state double (SimpleVehicleState fields the menu uses)
    QtObject {
        id: vsd
        property var  vehicle: veh
        property bool present: true
        property bool lost: false
        property bool connected: present && !lost
        property bool flying: true
        property bool tethered: false
        property real tetherLengthAlarm: NaN
        // Go here only in the plain flying state, not while returning / landing (code review max finding 7)
        property string state: flying ? "flying" : "ground"
    }
    QtObject {
        id: guided
        property bool showGotoLocation: true
        property bool showSetHome: true
    }

TestCase {
    id: tc
    name: "SimpleGoHere"
    when: windowShown

    Component { id: menuComp;  SimpleMapTapMenu { width: 1920; height: 1080 } }
    Component { id: altComp;   SimpleAltitudeSheet { } }
    Component { id: coordComp; SimpleCoordSheet { } }
    Component { id: goComp;    SimpleGoHereSheet { } }
    SignalSpy { id: spy }

    function init() {
        globals.guidedControllerFlyView = guided
        vsd.present = true; vsd.lost = false; vsd.flying = true
        guided.showGotoLocation = true; guided.showSetHome = true
        veh.altitudeRelative.rawValue = 47
        vsd.tethered = false; vsd.tetherLengthAlarm = NaN; veh.homePosition = QtPositioning.coordinate()
    }
    function cleanup() { globals.guidedControllerFlyView = undefined; globals.planMasterControllerFlyView = undefined; spy.clear(); _feet(false) }

    function menuAt(dNorthM) {
        return createTemporaryObject(menuComp, root, { vs: vsd, coordinate: veh.coordinate.atDistanceAndAzimuth(dNorthM, 0) })
    }

    // ---- S35 rules
    function test_menu_go_here_allowed_in_flight() {
        var m = menuAt(300)
        compare(m.goHereBlock.text, "")
        verify(Math.abs(m.distance - 300) < 1)
        verify(m.canSetHome)
    }
    function test_menu_ground_disabled_not_red() {
        vsd.flying = false
        var m = menuAt(300)
        compare(m.goHereBlock.text, "Available after take-off")
        compare(m.goHereBlock.red, false)
        verify(m.canSetHome, "set home stays on the ground")
    }
    function test_menu_link_lost() {
        vsd.lost = true
        var m = menuAt(300)
        compare(m.goHereBlock.text, "Not available while the signal is lost")
        verify(!m.canSetHome)
    }
    function test_menu_no_vehicle() {
        vsd.present = false
        compare(menuAt(300).goHereBlock.text, "No drone connected")
    }
    function test_menu_guided_bar_says_no() {
        guided.showGotoLocation = false
        compare(menuAt(300).goHereBlock.text, "Not available now")
    }
    function test_menu_max_distance_boundary() {
        // maxGoToLocationDistance = 1000 m (mock): 999 m ok, 1001 m refused in red
        compare(menuAt(999).goHereBlock.text, "")
        var far = menuAt(1001)
        verify(far.goHereBlock.text.indexOf("Too far") === 0, far.goHereBlock.text)
        compare(far.goHereBlock.red, true)
    }
    // Tuleap bugs #36984 / #36986: every safety refusal is listed, each with what to do
    QtObject {
        id: fenceBlocks
        property QtObject geoFenceController: QtObject {
            property bool fenceLoaded: true
            function goToTargetBlockReason(c) { return "outside" }
        }
    }
    // round 10 item 48 (class 29): the straight way through an exclusion circle of the drone's fence, the target outside it
    QtObject {
        id: fenceWay
        property QtObject geoFenceController: QtObject {
            property bool fenceLoaded: true
            function goToTargetBlockReason(c) { return "" }
            property var polygons: ({ count: 0, get: function(i) { return null } })
            property var circles: ({ count: 1, get: function(i) { return { inclusion: false, radius: { rawValue: 30 },
                                     center: QtPositioning.coordinate(37.5665, 126.9780).atDistanceAndAzimuth(150, 0) } } })
        }
    }
    // review of item 48: an exclusion area with a height band is left to the drone (not refused here)
    QtObject {
        id: fenceWayBanded
        property QtObject geoFenceController: QtObject {
            property bool fenceLoaded: true
            function goToTargetBlockReason(c) { return "" }
            property var polygons: ({ count: 0, get: function(i) { return null } })
            property var circles: ({ count: 1, get: function(i) { return { inclusion: false, altitudeBandEnabled: true, radius: { rawValue: 30 },
                                     center: QtPositioning.coordinate(37.5665, 126.9780).atDistanceAndAzimuth(150, 0) } } })
        }
    }
    function test_go_here_banded_area_not_refused() {
        globals.planMasterControllerFlyView = fenceWayBanded
        compare(menuAt(300).goHereBlock.text, "")
        globals.planMasterControllerFlyView = undefined
    }
    function test_go_here_way_through_excluded_area() {
        globals.planMasterControllerFlyView = fenceWay
        var north = menuAt(300)
        compare(north.goHereBlock.text, "The way leaves the geofence or crosses an excluded area")
        compare(north.homeBlockAt(north.coordinate).length, 1)
        compare(menuAt(-300).goHereBlock.text, "", "the other way is clear")
        globals.planMasterControllerFlyView = undefined
    }
    // round 6 #7: S78 "Set home here" runs the same home checks at the drone's position (homeBlockAt)
    function test_home_checks_at_any_point() {
        var m = menuAt(300)
        compare(m.homeBlockAt(veh.coordinate).length, 0, "the drone's own position is fine without a fence")
        compare(m.homeBlockAt(QtPositioning.coordinate()).length, 0, "no position: nothing to check")
        var far = m.homeBlockAt(veh.coordinate.atDistanceAndAzimuth(1001, 90))
        compare(far.length, 1); verify(far[0].text.indexOf("Too far") === 0, far[0].text)
        globals.planMasterControllerFlyView = fenceBlocks
        var here = m.homeBlockAt(veh.coordinate)
        compare(here.length, 1, "outside the fence at the drone's position")
        compare(here[0].text, "Outside the geofence or in an excluded area")
        compare(m.homeBlockNow().length, m.homeBlock.length, "the menu row uses the same checks")
    }
    function test_menu_lists_every_refusal_with_action() {
        globals.planMasterControllerFlyView = fenceBlocks
        var m = menuAt(1001)                              // outside the fence and too far
        compare(m.goHereBlock.red, true)
        compare(m.goHereBlock.reasons.length, 2)
        compare(m.goHereBlock.text, "Outside the geofence or in an excluded area")
        verify(m.goHereBlock.reasons[1].text.indexOf("Too far") === 0, m.goHereBlock.reasons[1].text)
        for (var i = 0; i < 2; i++) verify(m.goHereBlock.reasons[i].action !== "", "action for reason " + i)
        var shown = 0
        var walk = function(n) { if (n.objectName === "goReason" && n.visible) shown++; for (var k = 0; k < n.children.length; k++) walk(n.children[k]) }
        walk(m)
        compare(shown, 2, "both reasons drawn")
        // the sheet's recheck names the first reason and how many more
        var sh = createTemporaryObject(goComp, root, { vehicle: veh, coordinate: m.coordinate, recheck: m.goHereBlockNow })
        var refused = createTemporaryObject(spyComp, tc, { target: sh, signalName: "refused" })
        sh.send()
        compare(refused.count, 1)
        compare(refused.signalArguments[0][0], "Outside the geofence or in an excluded area (and 1 more)")
        globals.planMasterControllerFlyView = undefined
        var one = menuAt(1001)
        compare(one.goHereBlock.reasons.length, 1)
        compare(one.goHereBlock.reasons[0].action, "Choose a closer point. The limit is in Settings › Fly screen (Advanced mode).")
    }
    function test_menu_grey_states_have_no_reason_list() {
        vsd.flying = false
        var m = menuAt(1001)
        compare(m.goHereBlock.red, false)
        compare(m.goHereBlock.reasons.length, 0)
    }
    function test_menu_invalid_coordinate() {
        var m = createTemporaryObject(menuComp, root, { vs: vsd, coordinate: QtPositioning.coordinate() })
        compare(m.goHereBlock.text, "Drone position unknown")
        verify(!m.canSetHome)
    }
    function test_menu_buttons_emit() {
        var m = menuAt(300)
        spy.target = m; spy.signalName = "goHereRequested"
        m.goHereRequested(m.coordinate)
        compare(spy.count, 1)
    }

    // ---- coordinates sheet
    // Tuleap bug #36993: the menu checks run again when the slide completes (state may change after the menu opened)
    function test_go_here_rechecked_at_send() {
        var m = menuAt(300)
        compare(m.goHereBlock.text, "")
        var sh = createTemporaryObject(goComp, root, { vehicle: veh, coordinate: m.coordinate, recheck: m.goHereBlockNow })
        var refused = createTemporaryObject(spyComp, tc, { target: sh, signalName: "refused" })
        var sent = createTemporaryObject(spyComp, tc, { target: sh, signalName: "sent" })
        sh.send()                                         // still allowed: no refusal (no map here, so "not sent")
        compare(refused.count, 0); compare(sent.count, 1)
        var start = veh.coordinate
        veh.coordinate = m.coordinate.atDistanceAndAzimuth(1100, 180)   // the drone moved: now 1100 m from the target
        sh.send()
        compare(refused.count, 1)
        verify(String(refused.signalArguments[0][0]).indexOf("Too far") === 0, refused.signalArguments[0][0])
        compare(sent.count, 1, "nothing sent")
        veh.coordinate = start
        vsd.lost = true                                   // link lost while the sheet was open
        sh.send()
        compare(refused.count, 2)
        compare(refused.signalArguments[1][0], "Not available while the signal is lost")
    }
    function test_go_here_without_recheck_unchanged() {
        var sh = createTemporaryObject(goComp, root, { vehicle: veh, coordinate: veh.coordinate.atDistanceAndAzimuth(300, 0) })
        var refused = createTemporaryObject(spyComp, tc, { target: sh, signalName: "refused" })
        sh.send()
        compare(refused.count, 0)
    }
    Component { id: spyComp; SignalSpy { } }
    function test_coord_validation() {
        var s = createTemporaryObject(coordComp, root)
        verify(s._latOk === false && s._lonOk === false, "empty is not valid")
        compare(s._num("37,5665"), 37.5665, "comma decimal accepted")
        verify(isNaN(s._num("abc")))
        verify(isNaN(s._num("")))
    }

    // ---- S38 change altitude
    function test_alt_step_snaps_to_grid() {
        var s = createTemporaryObject(altComp, root, { vehicle: veh })
        s.visible = false; s.visible = true             // onVisibleChanged: target = now (47)
        compare(s.targetD, 47)
        s._step(1);  compare(s.targetD, 50)
        s._step(1);  compare(s.targetD, 55)
        s._step(-1); compare(s.targetD, 50)
        s._set(47); s._step(-1); compare(s.targetD, 45)
    }
    function test_alt_limits() {
        var s = createTemporaryObject(altComp, root, { vehicle: veh })
        for (var i = 0; i < 100; i++) s._step(1)
        compare(s.targetD, 120, "max = guidedMaximumAltitude")
        for (i = 0; i < 100; i++) s._step(-1)
        compare(s.targetD, 2, "min = guidedMinimumAltitude")
        s._set(-50);  compare(s.targetD, 2)
        s._set(9999); compare(s.targetD, 120)
    }
    function test_alt_change_sign_and_signal() {
        var s = createTemporaryObject(altComp, root, { vehicle: veh })
        s._set(65)
        compare(s.changeD, 18)
        spy.target = s; spy.signalName = "confirmed"
        s.confirmed(s.targetM - s._nowM)
        compare(spy.signalArguments[0][0], 18)
        s._set(30)
        compare(s.changeD, -17)
    }
    function test_alt_random_stays_in_range() {
        var s = createTemporaryObject(altComp, root, { vehicle: veh })
        for (var i = 0; i < 500; i++) {
            if (Math.random() < 0.5) s._step(Math.random() < 0.5 ? 1 : -1)
            else s._set(Math.round(Math.random() * 400 - 100))
            verify(s.targetD >= 2 && s.targetD <= 120, "target " + s.targetD)
        }
    }

    // ---- review 2026-12-09 (12): tether climb lock (station silent / cable at its limit) caps S38 and Go here at now
    function test_alt_climb_blocked() {
        var s = createTemporaryObject(altComp, root, { vehicle: veh, climbBlockedText: "Climbing is off" })
        s.visible = false; s.visible = true
        compare(s._maxD, 47, "no higher than now (47 m)")
        s._step(1); compare(s.targetD, 47)
        s._set(65); compare(s.targetD, 47)
        s._step(-1); compare(s.targetD, 45, "lowering stays possible")
        s.climbBlockedText = ""
        compare(s._maxD, 120)
    }
    // user 2026-12-09 (review (13)): no Go here at all while the tether lock is on (station silent / cable at its limit)
    function test_gohere_off_while_tether_locked() {
        var m = createTemporaryObject(menuComp, root, { vs: vsd, coordinate: veh.coordinate.atDistanceAndAzimuth(50, 90) })
        m.tetherLockKind = "silent"
        verify(m.goHereBlock.red)
        compare(m.goHereBlock.text, "Go here is off: the tether station does not answer.")
        m.tetherLockKind = "cable"
        compare(m.goHereBlock.text, "Go here is off: the tether cable is near its limit.")
        var sh = createTemporaryObject(goComp, root, { vehicle: veh, coordinate: m.coordinate, recheck: m.goHereBlockNow })
        var sp = createTemporaryObject(spyComp, root, { target: sh, signalName: "refused" })
        sh.send()
        compare(sp.count, 1, "refused again at the slide")
        m.tetherLockKind = ""
    }
    // the climb cap is taken when the lock comes on, not from every altitude update (review (13) nit), and is the
    // current height even below the minimum
    function test_alt_climb_cap_snapshot() {
        var s = createTemporaryObject(altComp, root, { vehicle: veh })
        s.visible = false; s.visible = true
        s.climbBlockedText = "Climbing is off"
        compare(s._maxD, 47)
        veh.altitudeRelative.rawValue = 46.6
        compare(s._maxD, 47, "altitude noise does not lower the cap")
        veh.altitudeRelative.rawValue = 30                    // the drone was lowered: the cap follows down (review (14))
        compare(s._maxD, 30)
        veh.altitudeRelative.rawValue = 1; s.climbBlockedText = ""; s.climbBlockedText = "Climbing is off"
        verify(s.targetD <= 1, "below the minimum: no climb to the minimum (" + s.targetD + ")")
        veh.altitudeRelative.rawValue = 47
        vsd.tethered = false; vsd.tetherLengthAlarm = NaN; veh.homePosition = QtPositioning.coordinate()
    }
    // review (14) nit: the tether reach uses the same 90 % as the cable lock that would stop the Go here on the way
    function test_gohere_tether_reach_90_percent() {
        veh.homePosition = veh.coordinate
        vsd.tethered = true; vsd.tetherLengthAlarm = 100
        var m = createTemporaryObject(menuComp, root, { vs: vsd, coordinate: veh.coordinate.atDistanceAndAzimuth(80, 90) })
        verify(m.goHereBlock.red, "needs ~93 m of 100: stopped at 90 m, refused (" + m.goHereBlock.text + ")")
        m.coordinate = veh.coordinate.atDistanceAndAzimuth(60, 90)
        verify(!m.goHereBlock.red, m.goHereBlock.text)
        vsd.tethered = false; vsd.tetherLengthAlarm = NaN; veh.homePosition = QtPositioning.coordinate()
    }

    // ---- round 5 #12: the drone's altitude fence lowers the maximum (FENCE_ALT_MAX - FENCE_MARGIN)
    function test_alt_fence_ceiling() {
        var s = createTemporaryObject(altComp, root, { vehicle: veh, fenceCeilingM: 98 })
        verify(s._byFence)
        compare(s._maxD, 98)
        for (var i = 0; i < 100; i++) s._step(1)
        compare(s.targetD, 98, "max = fence ceiling, not 120")
        s._set(9999); compare(s.targetD, 98)
        var none = createTemporaryObject(altComp, root, { vehicle: veh, fenceCeilingM: 150 })
        verify(!none._byFence, "a ceiling above the app maximum changes nothing")
        compare(none._maxD, 120)
        var off = createTemporaryObject(altComp, root, { vehicle: veh })
        verify(!off._byFence); compare(off._maxD, 120)
        s._set(95); s.fenceCeilingM = 30          // lowered while open: the chosen height follows
        compare(s.targetD, 30)
    }
    // Round 10 backlog (units): the unit system changed at run time (Settings › General) while the sheets already
    // existed. Unit text, steps and presets stayed metric while the conversion used feet: the "120 m" preset sent 36.6 m.
    // Everything now follows the unit setting together, and a height chosen before the change keeps its metres.
    function _feet(on) { QGroundControl.settingsManager.unitsSettings.verticalDistanceUnits.rawValue = on ? 0 : 1 }
    function test_alt_unit_change_at_run_time() {
        var s = createTemporaryObject(altComp, root, { vehicle: veh })
        s._set(100)
        compare(s.targetM, 100)
        _feet(true)
        compare(s._vu, "ft")
        compare(s.targetM, 100, "the chosen height keeps its metres")
        compare(s.targetD, 328)
        compare(s._stepD, 15)
        s._set(300)                                   // a feet preset
        fuzzyCompare(s.targetM, 91.44, 0.01)
        s._step(1)
        fuzzyCompare(s.targetM, 315 * 0.3048, 0.01)
        s._set(9999)
        verify(s.targetM <= 120, "max is still 120 m in feet")
        _feet(false)
        compare(s._vu, "m")
    }
    function test_go_here_unit_change_at_run_time() {
        veh.altitudeRelative.rawValue = 47
        var sh = createTemporaryObject(goComp, root, { vehicle: veh, coordinate: veh.coordinate.atDistanceAndAzimuth(300, 0) })
        sh._init()
        var m = sh.heightM
        _feet(true)
        compare(sh._vu, "ft")
        compare(sh.heightM, m, "the height keeps its metres")
        sh.heightM = sh._toM(200)
        fuzzyCompare(sh.heightM, 60.96, 0.01)
        _feet(false)
    }
    function test_go_here_fence_ceiling() {
        veh.altitudeRelative.rawValue = 110
        var sh = createTemporaryObject(goComp, root, { vehicle: veh, coordinate: veh.coordinate.atDistanceAndAzimuth(300, 0), fenceCeilingM: 98 })
        verify(sh._byFence)
        compare(sh._maxM, 98)
        sh._init()
        compare(sh.heightM, 98, "the start height is kept under the fence ceiling")
        sh.fenceCeilingM = 30                     // the fence was lowered while the sheet is open
        compare(sh.heightM, 30)
    }
}
}

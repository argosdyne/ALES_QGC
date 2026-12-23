// S24: mission kind, numbers, text, route and height (SimpleMissionInfo.js) with mission-controller doubles
import QtQuick 2.12
import QtTest 1.12
import QtPositioning 5.12
import "../../res/Simple/SimpleMissionInfo.js" as MissionInfo

TestCase {
    name: "SimpleMissionInfo"

    readonly property var words: ({ area: "Area mapping", waypoint: "Waypoint flight", corridor: "Corridor mapping",
                                    structure: "Structure scan", lidar: "LiDAR survey", mission: "Mission", photos: "%1 photos",
                                    points: "%1 points", items: "%1 items", minutes: "%1 min",
                                    fmtArea: function(m2) { return (m2 / 10000).toFixed(1) + " ha" },
                                    fmtDist: function(m) { return (m / 1000).toFixed(1) + " km" } })

    // items: plain objects; visualItems.get(i) / .count like QmlObjectListModel
    function mission(items, time, dist) {
        return { visualItems: { count: items.length, get: function(i) { return items[i] } },
                 missionTime: time === undefined ? 0 : time, missionDistance: dist === undefined ? 0 : dist }
    }
    readonly property var settingsItem: ({ isSimpleItem: false })
    function coord(lat, lon) { return { latitude: lat, longitude: lon, isValid: true } }
    function simple(cmd, alt, c) {
        return { isSimpleItem: true, command: cmd, specifiesCoordinate: !!c, coordinate: c ? c : { isValid: false },
                 specifiesAltitude: alt !== undefined, altitude: { rawValue: alt === undefined ? 0 : alt } }
    }
    function survey(transects, h) {
        return { isSimpleItem: false, surveyAreaPolygon: { path: [], count: 4 }, gridAngle: { rawValue: 0 }, coveredArea: 42000, cameraShots: 312,
                 visualTransectPoints: transects || [], cameraCalc: { distanceToSurface: { rawValue: h === undefined ? 80 : h } } }
    }

    function test_waypoint() {
        var m = mission([settingsItem, simple(22, 10), simple(16, 50), simple(16, 60), simple(20)], 300)
        compare(MissionInfo.kindOf(m), "waypoint")
        compare(MissionInfo.text(MissionInfo.info(m), words), "Waypoint flight · 2 points · 5 min")
    }
    function test_area() {
        var m = mission([settingsItem, simple(22), survey(), simple(21)], 840)
        compare(MissionInfo.kindOf(m), "area")
        compare(MissionInfo.text(MissionInfo.info(m), words), "Area mapping · 4.2 ha · 14 min · 312 photos")
    }
    // review finding: a mixed mission must never open in an editor that only checks part of it
    function test_mixed_is_other() {
        compare(MissionInfo.kindOf(mission([settingsItem, simple(22), survey(), simple(16, 300), simple(21)])), "other")
        compare(MissionInfo.kindOf(mission([settingsItem, simple(22), simple(16), simple(82), simple(20)])), "other", "spline waypoint")
        compare(MissionInfo.kindOf(mission([settingsItem, simple(22), simple(16), simple(19), simple(20)])), "other", "loiter")
        compare(MissionInfo.kindOf(mission([settingsItem, survey(), survey()])), "other", "two surveys")
        compare(MissionInfo.kindOf(mission([settingsItem, simple(22), { isSimpleItem: false }, simple(20)])), "other", "unknown complex")
    }
    function test_corridor_and_structure() {
        compare(MissionInfo.kindOf(mission([settingsItem, simple(22), { isSimpleItem: false, corridorPolyline: { path: [] }, surveyAreaPolygon: { path: [] } }, simple(20)])),
                "corridor", "a corridor also has surveyAreaPolygon")
        compare(MissionInfo.kindOf(mission([settingsItem, simple(22), { isSimpleItem: false, corridorPolyline: { path: [] } }, simple(20)])), "corridor")
        compare(MissionInfo.kindOf(mission([settingsItem, { isSimpleItem: false, structureHeight: { rawValue: 30 } }])), "structure")
        var pt = function(m) { return { m: m, distanceTo: function(o) { return Math.abs(o.m - this.m) } } }
        compare(MissionInfo.text(MissionInfo.info(mission([settingsItem, { isSimpleItem: false, corridorPolyline: { path: [pt(0), pt(1500), pt(2100)] } }], 0, 9e6)), words),
                "Corridor mapping · 2.1 km", "line length, not the mission distance")
    }
    // S42: the YellowScan "Init Path" item has a corridor line too, but is not a corridor mapping
    function test_init_path_is_not_corridor() {
        compare(MissionInfo.kindOf(mission([settingsItem, simple(22), { isSimpleItem: false, corridorPolyline: { path: [] }, turnRadius: { rawValue: 30 } }, simple(20)])), "other")
    }
    // S42: a YellowScan survey with init paths before and after is a LiDAR survey (no photo count)
    function test_lidar() {
        var ys = survey(); ys.cameraCalc.isYSLidar = true
        // like the C++ items: every transect item also has surveyAreaPolygon and coveredArea
        var ip = function() { return { isSimpleItem: false, corridorPolyline: { path: [] }, turnRadius: { rawValue: 10 },
                                       surveyAreaPolygon: { path: [] }, coveredArea: 0, cameraShots: 5 } }
        var m = mission([settingsItem, simple(22), ip(), ys, ip(), simple(21)], 600)
        compare(MissionInfo.kindOf(m), "lidar")
        compare(MissionInfo.text(MissionInfo.info(m), words), "LiDAR survey · 4.2 ha · 10 min")
        // the file keeps no YellowScan mark (classic: camera "Manual"): without init paths it is an area mapping
        compare(MissionInfo.kindOf(mission([settingsItem, simple(22), ys, simple(21)])), "area", "without init paths")
        compare(MissionInfo.kindOf(mission([settingsItem, simple(22), ip(), simple(16), simple(21)])), "other", "init path with waypoints")
        compare(MissionInfo.kindOf(mission([settingsItem, simple(22), ip(), simple(21)])), "other", "init path alone")
        compare(MissionInfo.iconFor("lidar"), "lidar")
    }
    // S41: the structure's entrance height counts, the distance to the structure does not
    function test_structure_height() {
        var st = { isSimpleItem: false, structureHeight: { rawValue: 45 }, topFlightAlt: 44, entranceAlt: { rawValue: 50 },
                   cameraCalc: { distanceToSurface: { rawValue: 90 } } }
        compare(MissionInfo.maxHeight(mission([settingsItem, st])), 50)
    }
    function test_empty() {
        compare(MissionInfo.kindOf(mission([settingsItem])), "other")
        compare(MissionInfo.kindOf(null), "other")
        compare(MissionInfo.text(null, words), "")
    }
    // the S39 check sees every point and the highest one, also in a mixed mission
    function test_route_and_height_cover_everything() {
        var t = [coord(1, 1), coord(1, 2)]
        var m = mission([settingsItem, simple(22, 10, coord(0.5, 0.5)), survey(t, 80), simple(16, 300, coord(5, 5)), simple(21, 0, coord(0.5, 0.6))])
        var r = MissionInfo.route(m)
        compare(r.length, 5, "take-off, 2 transect points, waypoint, land")
        compare(r[3].latitude, 5)
        compare(MissionInfo.maxHeight(m), 300)
        compare(MissionInfo.maxHeight(mission([settingsItem, survey([], 95)])), 95)
        compare(MissionInfo.maxHeight(mission([settingsItem, { isSimpleItem: false, topFlightAlt: 110 }])), 110)
    }
    // round 5 #8: an item that flies to a position must have one (not NaN, not 0 N 0 E); the editor gives a new or
    // changed item the nearest flown position before it
    function test_positions() {
        var nan = { latitude: NaN, longitude: NaN, isValid: false }
        verify(!MissionInfo.goodCoord(coord(0, 0)), "0,0")
        verify(!MissionInfo.goodCoord(nan), "NaN")
        verify(!MissionInfo.goodCoord(null), "null")
        verify(MissionInfo.goodCoord(coord(37.5, 127.0)))
        var rtl = simple(20, undefined, null); rtl.coordinate = coord(0, 0)          // a command without a position keeps 0,0
        compare(MissionInfo.badPositionIndex(mission([settingsItem, simple(22, 10, coord(37.5, 127)), rtl])), -1, "return home needs none")
        var land = simple(21, 0, coord(0, 0))
        compare(MissionInfo.badPositionIndex(mission([settingsItem, simple(22, 10, coord(37.5, 127)), land])), -1, "land at 0,0 = land here (round 6 #11)")
        var landNan = simple(21, 0, coord(1, 1)); landNan.coordinate = nan
        compare(MissionInfo.badPositionIndex(mission([settingsItem, simple(22, 10, coord(37.5, 127)), landNan])), 2, "land NaN")
        compare(MissionInfo.badPositionIndex(mission([settingsItem, simple(22, 10, coord(37.5, 127)), simple(16, 50, coord(0, 0))])), 2, "waypoint at 0,0")
        compare(MissionInfo.badPositionIndex(mission([settingsItem, simple(82, 50, coord(0, 0))])), 1, "spline at 0,0")
        compare(MissionInfo.badPositionIndex(mission([settingsItem, simple(17, 50, coord(0, 0)), simple(19, 50, coord(0, 0)), simple(31, 50, coord(0, 0))])), -1, "loiter here")
        var home0 = { isSimpleItem: true, command: 179, specifiesCoordinate: false, isStandaloneCoordinate: true, coordinate: coord(0, 0) }
        compare(MissionInfo.badPositionIndex(mission([settingsItem, home0])), -1, "set home = current position")
        var wp = simple(16, 50, coord(1, 1)); wp.coordinate = nan
        compare(MissionInfo.badPositionIndex(mission([settingsItem, wp])), 1, "waypoint NaN")
        var roi = { isSimpleItem: true, command: 201, specifiesCoordinate: false, isStandaloneCoordinate: true, coordinate: coord(0, 0) }
        compare(MissionInfo.badPositionIndex(mission([settingsItem, roi])), -1, "ROI at 0,0 = stop the ROI (round 6 #11)")
        var roiNan = { isSimpleItem: true, command: 201, specifiesCoordinate: false, isStandaloneCoordinate: true, coordinate: nan }
        compare(MissionInfo.badPositionIndex(mission([settingsItem, roiNan])), 1, "ROI NaN")
        verify(MissionInfo.route(mission([settingsItem, land])).length === 0, "0,0 never in the zone route")
        // position for a new or changed item
        var home = { isSimpleItem: false, exitCoordinate: coord(37.4, 126.9) }
        var tk = simple(22, 10, coord(37.5, 127))
        var sv = survey([coord(1, 1)]); sv.exitCoordinate = coord(37.6, 127.1)
        var m = mission([home, tk, sv, rtl])
        compare(MissionInfo.positionBefore(m, 3, rtl).latitude, 37.6, "after a pattern: its exit")
        compare(MissionInfo.positionBefore(m, 4, null).latitude, 37.6, "after a return home: the last flown position")
        compare(MissionInfo.positionBefore(m, 2, null).latitude, 37.5, "after the take-off")
        compare(MissionInfo.positionBefore(m, 1, null).latitude, 37.4, "first item: planned home")
        compare(MissionInfo.positionBefore(m, 1, tk).latitude, 37.5, "own position kept")
        var noHome = { isSimpleItem: false, exitCoordinate: coord(0, 0) }
        compare(MissionInfo.positionBefore(mission([noHome, rtl]), 1, rtl), null, "nothing known: the caller uses the map centre")
    }
    // round 5 #14: the zone check sees the structure-scan orbit (flightPolygon, scan distance out), closed
    function test_structure_route_is_the_orbit() {
        var wall = { path: [coord(37.5, 127.0), coord(37.5, 127.001), coord(37.501, 127.001), coord(37.501, 127.0)] }
        var orbit = { path: [coord(37.4998, 126.9998), coord(37.4998, 127.0012), coord(37.5012, 127.0012), coord(37.5012, 126.9998)] }
        var r = MissionInfo.route(mission([settingsItem, { isSimpleItem: false, structureHeight: { rawValue: 30 }, structurePolygon: wall, flightPolygon: orbit }]))
        compare(r.length, 5, "4 corners + back to the first")
        compare(r[1].longitude, 127.0012, "orbit, not the wall")
        compare(r[4].latitude, r[0].latitude); compare(r[4].longitude, r[0].longitude)
        // no orbit yet (fewer than 3 corners): the outline
        var r2 = MissionInfo.route(mission([settingsItem, { isSimpleItem: false, structureHeight: { rawValue: 30 }, structurePolygon: wall, flightPolygon: { path: [] } }]))
        compare(r2.length, 5); compare(r2[1].longitude, 127.001)
        // a corridor line stays open
        var r3 = MissionInfo.route(mission([settingsItem, { isSimpleItem: false, corridorPolyline: { path: [coord(37.5, 127), coord(37.51, 127), coord(37.51, 127.01)] } }]))
        compare(r3.length, 3)
    }
    // round 5 #11: S39 Distance = farthest flown point (incl. far turnarounds and rally points) from home
    function test_max_distance_from_home() {
        // flat metres: x = longitude, y = latitude
        function pc(x, y) { return { latitude: y, longitude: x, isValid: true,
                                     distanceTo: function(o) { return Math.sqrt(Math.pow(o.longitude - x, 2) + Math.pow(o.latitude - y, 2)) } } }
        var home = pc(1, 1)
        // KML field 175-325 m from home, its entry corner near home: the far turnaround counts
        var transects = [pc(1, 176), pc(301, 176), pc(301, 326), pc(1, 326)]
        compare(Math.round(MissionInfo.maxDistanceFrom(home, [transects])), Math.round(Math.sqrt(300 * 300 + 325 * 325)))
        compare(MissionInfo.maxDistanceFrom(home, [[pc(1, 101)], [pc(1, 401)]]), 400, "a rally point farther than the route")
        compare(MissionInfo.maxDistanceFrom(home, [[pc(0, 0), pc(1, 51)]]), 50, "0,0 left out")
        verify(isNaN(MissionInfo.maxDistanceFrom(null, [transects])), "no home")
        verify(isNaN(MissionInfo.maxDistanceFrom(pc(0, 0), [transects])), "home at 0,0 is no home")
        compare(MissionInfo.maxDistanceFrom(home, []), 0)
    }
    // S39 route (code review 8 #6): an ROI target is not a flown point, a loiter is flown around its radius
    function test_route_roi_and_loiter() {
        var wp1 = simple(16, 30, coord(37.5, 127)), wp2 = simple(16, 30, coord(37.5, 127.01))
        var roi = simple(201, 0, coord(37.51, 127.005)); roi.isStandaloneCoordinate = true; roi.specifiesCoordinate = false
        var r = MissionInfo.route(mission([settingsItem, wp1, roi, wp2]))
        compare(r.length, 2, "ROI left out: WP1 -> WP2")
        var centre = QtPositioning.coordinate(37.5, 127.02)
        var loiter = simple(18, 30, centre); loiter.loiterRadius = -50
        var r2 = MissionInfo.route(mission([settingsItem, wp1, loiter]))
        compare(r2.length, 1 + 1 + 9 + 1, "WP1, centre, 9 orbit points (closed), centre")
        var far = 0
        for (var i = 2; i < r2.length - 1; i++) far = Math.max(far, centre.distanceTo(r2[i]))
        verify(Math.abs(far - 50) < 1, "orbit points 50 m from the centre (negative radius = turn the other way)")
        loiter.loiterRadius = NaN
        compare(MissionInfo.route(mission([settingsItem, loiter])).length, 1, "no radius: centre only")
    }
    // S39 rally legs (code review 7 cut V5-b): every joint is home-R or last-R, never home-last or R1-R2
    function test_rally_legs() {
        function pc(x, y) { return { latitude: y, longitude: x, isValid: true, distanceTo: function() { return 0 } } }
        var home = pc(1, 1), last = pc(5, 5), r1 = pc(9, 1), r2 = pc(1, 9)
        var p = MissionInfo.rallyLegs(home, last, [r1, r2])
        compare(p.length, 9)
        for (var i = 1; i < p.length; i++) {
            var a = p[i - 1], b = p[i]
            var rally = (a === r1 || a === r2) ? a : b, other = rally === a ? b : a
            verify((rally === r1 || rally === r2) && (other === home || other === last), "leg " + i + " is home/last to a rally point")
        }
        verify(p.indexOf(last) >= 0, "the way from the route's last point is checked")
        compare(MissionInfo.rallyLegs(null, last, [r1]).length, 3, "no home: R-last-R only")
        compare(MissionInfo.rallyLegs(home, null, [r1]).length, 3, "no route: home-R-home")
        compare(MissionInfo.rallyLegs(home, last, []).length, 0)
        compare(MissionInfo.rallyLegs(home, last, [pc(0, 0), null]).length, 0, "bad rally points left out")
    }
    // ---- abnormal: damaged or unexpected items (a broken .plan, a plan from another QGC)
    function test_abnormal_items() {
        var odd = [null, undefined, {}, { isSimpleItem: true }, { isSimpleItem: true, command: "16" },
                   { isSimpleItem: false, corridorPolyline: null }, { isSimpleItem: false, gridAngle: null, cameraCalc: null },
                   { isSimpleItem: true, command: 16, specifiesCoordinate: true, coordinate: null },
                   { isSimpleItem: true, command: 16, specifiesAltitude: true, altitude: null },
                   { isSimpleItem: false, corridorPolyline: { path: null }, turnRadius: {} }]
        for (var i = 0; i < odd.length; i++) {
            var m = mission([settingsItem, odd[i]])
            var k = MissionInfo.kindOf(m)
            verify(["area", "waypoint", "corridor", "structure", "lidar", "other"].indexOf(k) >= 0, "kind " + k + " for item " + i)
            MissionInfo.text(MissionInfo.info(m), words)
            MissionInfo.route(m)
            verify(isFinite(MissionInfo.maxHeight(m)) || isNaN(MissionInfo.maxHeight(m)) === false, "height for item " + i)
        }
    }
    // ---- random: any mix of items gives a known kind, and the editor kinds keep their rules
    function randomItem() {
        var r = Math.random()
        if (r < 0.45) return simple([22, 20, 21, 16, 16, 16, 19, 82, 183][Math.floor(Math.random() * 9)], Math.random() * 200, coord(Math.random(), Math.random()))
        if (r < 0.60) return survey([coord(1, 1)], Math.random() * 150)
        if (r < 0.72) return { isSimpleItem: false, corridorPolyline: { path: [] }, surveyAreaPolygon: { path: [] } }
        if (r < 0.84) return { isSimpleItem: false, structureHeight: { rawValue: 30 }, topFlightAlt: Math.random() * 100 }
        if (r < 0.96) return { isSimpleItem: false, corridorPolyline: { path: [] }, turnRadius: { rawValue: 10 }, surveyAreaPolygon: { path: [] } }
        return null
    }
    function test_random_missions() {
        for (var run = 0; run < 3000; run++) {
            var items = [settingsItem], n = Math.floor(Math.random() * 8)
            for (var i = 0; i < n; i++) items.push(randomItem())
            var m = mission(items, Math.random() * 3000, Math.random() * 9000)
            var k = MissionInfo.kindOf(m)
            var complex = 0, ip = 0, wp = 0, other = 0
            for (var j = 1; j < items.length; j++) {
                var it = items[j]; if (!it) continue
                if (it.isSimpleItem) { if (it.command === 16) wp++; else if ([22, 20, 21].indexOf(it.command) < 0) other++ }
                else if (it.turnRadius !== undefined) ip++
                else complex++
            }
            if (k === "waypoint") verify(complex === 0 && ip === 0 && other === 0 && wp > 0, "waypoint rule, run " + run)
            if (k === "area" || k === "corridor" || k === "structure") verify(complex === 1 && ip === 0 && wp === 0 && other === 0, k + " rule, run " + run)
            if (k === "lidar") verify(complex === 1 && ip > 0 && wp === 0 && other === 0, "lidar rule, run " + run)
            var t = MissionInfo.text(MissionInfo.info(m), words)
            verify(typeof t === "string" && t.length > 0, "summary text, run " + run)
            verify(MissionInfo.maxHeight(m) >= 0, "height, run " + run)
        }
    }
    // ---- stress: a heavy user's long mission (several thousand items) stays quick
    function test_stress_big_mission() {
        var items = [settingsItem]
        for (var i = 0; i < 5000; i++) items.push(simple(16, i % 120, coord(37 + i * 1e-5, 127)))
        var m = mission(items, 99999, 99999)
        var t0 = Date.now()
        for (var r = 0; r < 20; r++) { MissionInfo.kindOf(m); MissionInfo.info(m); MissionInfo.route(m); MissionInfo.maxHeight(m) }
        var ms = Date.now() - t0
        compare(MissionInfo.kindOf(m), "waypoint"); compare(MissionInfo.route(m).length, 5000); compare(MissionInfo.maxHeight(m), 119)
        verify(ms < 5000, "20 rounds over 5000 items took " + ms + " ms")
    }
    function test_icons() {
        compare(MissionInfo.iconFor("area"), "grid")
        compare(MissionInfo.iconFor("waypoint"), "pin")
        compare(MissionInfo.iconFor("nonsense"), "folder")
    }
    // S39 ground clearance and the S23 profile ground (round 6 #15)
    function gpt(lat, lon) {
        return { latitude: lat, longitude: lon, isValid: true,
                 distanceTo: function(o) { return Math.hypot(o.latitude - this.latitude, o.longitude - this.longitude) * 111000 } }
    }
    function wp(c, ter, coll) {
        var it = simple(16, 30, c); it.terrainAltitude = ter; it.terrainCollision = !!coll; it.isStandaloneCoordinate = false
        return it
    }
    function seg(a, b, heights, coll) {
        return { coordinate1: a, coordinate2: b, amslTerrainHeights: heights, terrainCollision: !!coll, distanceBetween: 10, finalDistanceBetween: 4 }
    }
    function withSegs(items, segs) {
        var m = mission(items); m.simpleFlightPathSegments = { count: segs.length, get: function(i) { return segs[i] } }; return m
    }
    function test_ground_check() {
        var a = gpt(37.5, 127), b = gpt(37.5003, 127), c = gpt(37.5006, 127)
        var r = MissionInfo.groundCheck(withSegs([settingsItem, wp(a, 40), wp(b, 42)], [seg(a, b, [40, 45, 42])]))
        verify(!r.collision && !r.missing, "all known, all clear")
        r = MissionInfo.groundCheck(withSegs([settingsItem, wp(a, 40), wp(b, 42)], [seg(a, b, [40, 80, 42], true)]))
        verify(r.collision, "a ridge between two points (leg collision)")
        r = MissionInfo.groundCheck(withSegs([settingsItem, wp(a, 40, true), wp(b, 42)], [seg(a, b, [40, 42])]))
        verify(r.collision, "a point below the ground")
        r = MissionInfo.groundCheck(withSegs([settingsItem, wp(a, NaN), wp(b, 42)], [seg(a, b, [40, 42])]))
        verify(!r.collision && !r.missing, "a point without its own ground height, the leg has samples: not missing (2026-12-08)")
        r = MissionInfo.groundCheck(withSegs([settingsItem, wp(c, NaN)], []))
        verify(r.missing, "a point without ground height that no sampled leg touches is still missing (PR #345 review)")
        r = MissionInfo.groundCheck(withSegs([settingsItem, wp(a, 40), wp(b, 42), wp(c, NaN)], [seg(a, b, [40, 42])]))
        verify(r.missing, "a point off the sampled legs keeps missing")
        r = MissionInfo.groundCheck(withSegs([settingsItem, wp(a, 40), wp(b, 42)], [seg(a, b, [])]))
        verify(r.missing, "a leg without samples (no data or still loading)")
        var cx = { isSimpleItem: false, specifiesCoordinate: true, isStandaloneCoordinate: false, coordinate: c, terrainCollision: true }
        verify(MissionInfo.groundCheck(withSegs([settingsItem, cx], [])).collision, "a survey / structure item that collides")
        // code review 8, cut RT-4: the legs inside a survey are checked too
        var sv = { isSimpleItem: false, specifiesCoordinate: true, isStandaloneCoordinate: false, coordinate: a, terrainCollision: false,
                   flightPathSegments: { count: 2, get: function(i) { return [seg(a, b, [40, 41]), seg(b, c, [])][i] } } }
        r = MissionInfo.groundCheck(withSegs([settingsItem, sv], []))
        verify(r.missing && !r.collision, "a survey leg without ground heights")
        sv.flightPathSegments = { count: 1, get: function(i) { return seg(a, b, [40, 90, 41], true) } }
        verify(MissionInfo.groundCheck(withSegs([settingsItem, sv], [])).collision, "a survey leg into a ridge")
        var roi = wp(c, NaN, true); roi.isStandaloneCoordinate = true
        var here = wp(gpt(0, 0), NaN, true)
        r = MissionInfo.groundCheck(withSegs([settingsItem, wp(a, 40), roi, here], [seg(a, gpt(0, 0), [], true)]))
        verify(!r.collision && !r.missing, "ROI and 0 N 0 E (here) are not flown to")
        r = MissionInfo.groundCheck(mission([settingsItem, wp(a, 40)]))
        verify(!r.collision && !r.missing, "no leg list (offline double)")
        verify(!MissionInfo.groundCheck(null).collision)
    }
    function test_leg_ground_samples() {
        var a = gpt(37.5, 127), b = gpt(37.5003, 127), x = gpt(37.6, 127)
        var m = withSegs([settingsItem], [seg(x, b, [1, 2]), seg(a, b, [40, 45, NaN, 42])])
        var g = MissionInfo.legGround(m, a, b)
        compare(g.length, 3, "the matching leg; NaN samples left out")
        compare(g[0].d, 0); compare(g[1].d, 10); compare(g[1].h, 45)
        compare(g[2].d, 24, "last step is finalDistanceBetween"); compare(g[2].h, 42)
        compare(MissionInfo.legGround(m, b, a).length, 0, "direction matters")
        compare(MissionInfo.legGround(withSegs([settingsItem], [seg(a, b, [])]), a, b).length, 0)
        compare(MissionInfo.legGround(null, a, b).length, 0)
    }
    // set home over the altitude fence (round 6 #7, SITL 2026-12-07: "18 m over its fence (18 m)")
    function test_over_limit_texts_always_read_over() {
        compare(MissionInfo.overLimitTexts(20.05, 19), ["20", "19"])
        compare(MissionInfo.overLimitTexts(18.05, 17.5), ["18.1", "17.5"])
        compare(MissionInfo.overLimitTexts(17.52, 17.48), ["18", "17"])
        compare(MissionInfo.overLimitTexts(17.44, 17.41), ["17.5", "17.4"])
        compare(MissionInfo.overLimitTexts(17.5, 17.5), ["17.5", "17.4"])
        for (var i = 0; i < 500; i++) {
            var lim = Math.random() * 200, val = lim + 0.001 + Math.random() * 3
            var t = MissionInfo.overLimitTexts(val, lim)
            verify(Number(t[0]) > Number(t[1]), val + " over " + lim + " → " + t)
        }
    }

    // code review 10 #16: a DO_JUMP (177) adds the way back to its target and the stretch flown again; jumpInfo counts the
    // repeats for the battery row (forever = repeat -1)
    function jumpItem(targetSeq, reps, seq) {
        var j = simple(177)
        j.sequenceNumber = seq; j.lastSequenceNumber = seq
        j.missionParam = function(n) { return n === 1 ? targetSeq : n === 2 ? reps : NaN }
        return j
    }
    function seqd(it, s) { it.sequenceNumber = s; it.lastSequenceNumber = s; return it }
    function test_route_with_jump() {
        var pt = function(m) { return { latitude: 37 + m / 1e5, longitude: 127, isValid: true, m: m,
                                         distanceTo: function(o) { return Math.abs(o.m - this.m) } } }
        var a = pt(0), b = pt(100), c = pt(300), d = pt(1000)
        var items = [settingsItem, seqd(simple(22, 10, a), 1), seqd(simple(16, 50, b), 2), seqd(simple(16, 50, c), 3),
                     jumpItem(2, 3, 4), seqd(simple(16, 50, d), 5)]
        var r = MissionInfo.route(mission(items))
        compare(r.length, 6, "a, b, c, back to b, c again, d")
        compare(r[3].m, 100, "the jump goes back to its target")
        compare(r[4].m, 300)
        compare(r[5].m, 1000, "then on after the jump")
        var ji = MissionInfo.jumpInfo(mission(items))
        compare(ji.jumps, 1)
        compare(ji.extraM, 3 * (200 + 200), "loop b -> c -> b, three repeats")
        verify(!ji.forever)
        items[4] = jumpItem(2, -1, 4)
        verify(MissionInfo.jumpInfo(mission(items)).forever, "repeat -1 = until stopped")
        items[4] = jumpItem(2, 0, 4)
        compare(MissionInfo.jumpInfo(mission(items)).jumps, 0, "repeat 0 does not jump")
        compare(MissionInfo.route(mission(items)).length, 4, "no legs for repeat 0")
        // a jump forward or to an unknown item adds nothing
        items[4] = jumpItem(9, 2, 4)
        compare(MissionInfo.route(mission(items)).length, 4)
        compare(MissionInfo.jumpInfo(mission(items)).jumps, 0)
    }
    // code review 10 #18: DO_MOUNT_CONTROL (205) becomes DO_GIMBAL_MANAGER_PITCHYAW (1000) with its pitch and yaw
    // Like SimpleMissionItem: a command change resets params 1-7 to the command's defaults; friendly facts carry the
    // translated JSON labels ("Pitch", "Yaw" for 1000), raw edit lists Param1 … Param7 in order (review high #1: the
    // first mock used "Param1:" names that no real item has)
    function mountItem(p) {
        var it = simple(205)
        it.params = p.slice()
        it.rawEdit = false
        it.missionParam = function(n) { return this.params[n - 1] }
        var self = it
        function fact(i, name) { return { name: name, get rawValue() { return self.params[i] }, set rawValue(v) { self.params[i] = v } } }
        Object.defineProperty(it, "command", { get: function() { return this._cmd },
                                               set: function(c) { this._cmd = c; this.params = [0, 0, 0, 0, 0, 0, 0] } })
        it._cmd = 205
        Object.defineProperty(it, "textFieldFacts", { get: function() {
            var f = self.rawEdit ? [0, 1, 2, 3, 4, 5, 6].map(function(i) { return fact(i, "매개변수" + (i + 1)) })
                                 : self._cmd === 1000 ? [fact(0, "피치"), fact(1, "요")] : [fact(0, "Pitch"), fact(2, "Yaw")]
            return { count: f.length, get: function(i) { return f[i] } } } })
        return it
    }
    function test_convert_mount_control() {
        var mc = mountItem([-45, 0, 30, 0, 0, 0, 2])
        var other = simple(16, 50, coord(37, 127))
        compare(MissionInfo.convertMountControl(mission([settingsItem, mc, other])), 1)
        compare(mc.command, 1000)
        compare(mc.params[0], -45, "pitch")
        compare(mc.params[1], 30, "yaw")
        verify(!mc.rawEdit, "the editor mode is restored")
        var raw = mountItem([-90, 0, 0, 0, 0, 0, 2]); raw.rawEdit = true
        MissionInfo.convertMountControl(mission([settingsItem, raw]))
        compare(raw.params[0], -90); verify(raw.rawEdit, "raw edit stays on")
        compare(other.command, 16)
        compare(MissionInfo.gimbalCommandFor({ apmFirmware: true, multiRotor: true, isOfflineEditingVehicle: false, firmwareMajorVersion: 4,
                                               versionCompare: function() { return 1 } }), 1000)
        compare(MissionInfo.gimbalCommandFor({ apmFirmware: false, multiRotor: true }), 205)
        compare(MissionInfo.gimbalCommandFor(null), 205)
    }

    // S39 wind row (bug #41557): no data = grey info, 8 m/s caution (blur when mapping), 12 m/s strong, gust counts
    function test_windCheck() {
        compare(MissionInfo.windCheck("refused", NaN, NaN, false).lvl, -1)
        compare(MissionInfo.windCheck("refused", NaN, NaN, false).k, "refused")
        compare(MissionInfo.windCheck("", NaN, NaN, false).k, "loading")
        compare(MissionInfo.windCheck("limit", NaN, NaN, true).k, "limit")
        compare(MissionInfo.windCheck("ok", NaN, NaN, true).k, "error")
        compare(MissionInfo.windCheck("ok", 3, NaN, true).lvl, 0)
        compare(MissionInfo.windCheck("ok", 3, 9, true).k, "blur")
        compare(MissionInfo.windCheck("ok", 3, 9, true).m, 9)
        compare(MissionInfo.windCheck("ok", 3, 9, false).k, "gusty")
        compare(MissionInfo.windCheck("ok", 8, NaN, false).lvl, 1)
        compare(MissionInfo.windCheck("ok", 7.9, 7.5, false).lvl, 0)
        compare(MissionInfo.windCheck("ok", 5, 12, true).k, "strong")
        compare(MissionInfo.windCheck("ok", 13, 2, false).m, 13)
        // no gusts (MET Norway in Korea): the wind speed alone is judged, g false
        compare(MissionInfo.windCheck("ok", 9, NaN, true).k, "blur")
        compare(MissionInfo.windCheck("ok", 9, NaN, true).g, false)
        compare(MissionInfo.windCheck("ok", 3, 9, true).g, true)
    }

    // S39 result of a send with a failed part (review 2026-12-09 (7)): a step the app skipped (manager busy) is "not
    // sent", but a part the drone refused keeps its own text; one flag for the whole send hid a refused fence
    function test_fenceTypeAfterSend() {
            // user report 2026-12-22: no fence areas sent -> the polygon bit (4) is cleared, circle / altitude kept
            compare(MissionInfo.fenceTypeAfterSend(7, 0, false), 3)
            compare(MissionInfo.fenceTypeAfterSend(4, 0, false), 0)
            compare(MissionInfo.fenceTypeAfterSend(3, 0, false), -1, "bit already off")
            compare(MissionInfo.fenceTypeAfterSend(7, 2, false), -1, "areas sent: polygon fence stays")
            compare(MissionInfo.fenceTypeAfterSend(7, 0, true), -1, "fence refused / skipped: drone keeps its old areas")
            compare(MissionInfo.fenceTypeAfterSend(7, -1, false), -1, "unknown area count")
            compare(MissionInfo.fenceTypeAfterSend(NaN, 0, false), -1, "no FENCE_TYPE parameter")
            // code review high of PR #394: areas sent after an empty plan -> polygon bit back on while the fence is on
            compare(MissionInfo.fenceTypeAfterSend(3, 1, false, true), 7, "areas, fence on: polygon fence back on")
            compare(MissionInfo.fenceTypeAfterSend(0, 2, false, true), 4, "areas, fence on, type 0")
            compare(MissionInfo.fenceTypeAfterSend(3, 1, false, false), -1, "areas, fence off: left as it is")
            compare(MissionInfo.fenceTypeAfterSend(3, 1, true, true), -1, "areas refused: left as it is")
            compare(MissionInfo.fenceTypeAfterSend(7, 1, false, true), -1, "bit already on")
        }
        function test_send_part_failed() {
        compare(MissionInfo.sendPartFailed(false, false, false, false), "")
        compare(MissionInfo.sendPartFailed(true, false, false, false), "fence")
        compare(MissionInfo.sendPartFailed(false, true, false, false), "rally")
        compare(MissionInfo.sendPartFailed(true, false, true, false), "skipped")
        compare(MissionInfo.sendPartFailed(false, true, false, true), "skipped")
        compare(MissionInfo.sendPartFailed(true, true, true, true), "skipped")
        compare(MissionInfo.sendPartFailed(true, true, false, true), "fence")     // fence refused, rally skipped
        compare(MissionInfo.sendPartFailed(true, true, true, false), "skipped")   // fence skipped: not sent first
    }

    // round 10 item 48: every leg against the plan's own fence (ArduPilot: inside every inclusion area, outside every
    // exclusion area; polygons and circles)
    function sq(lat, lon, d) {      // a square polygon around lat / lon, half side d degrees
        return [coord(lat - d, lon - d), coord(lat - d, lon + d), coord(lat + d, lon + d), coord(lat + d, lon - d)]
    }
    function test_fenceInsideInclusionPolygon() {
        var path = [coord(37.5660, 126.9780), coord(37.5665, 126.9785), coord(37.5660, 126.9780)]
        compare(MissionInfo.fenceBreach(path, [{ inclusion: true, path: sq(37.5662, 126.9782, 0.001) }], []), null)
    }
    function test_fenceLegLeavesInclusionPolygon() {
        var path = [coord(37.5660, 126.9780), coord(37.5700, 126.9780)]
        var b = MissionInfo.fenceBreach(path, [{ inclusion: true, path: sq(37.5662, 126.9782, 0.001) }], [])
        verify(b !== null); compare(b.leg, 0); compare(b.inclusion, true)
    }
    // both ends inside a U-shaped inclusion polygon, the leg crosses the gap: a breach (not only the points)
    function test_fenceLegCrossesConcaveGap() {
        var u = [coord(37.560, 126.970), coord(37.560, 126.980), coord(37.570, 126.980), coord(37.570, 126.978),
                 coord(37.562, 126.978), coord(37.562, 126.972), coord(37.570, 126.972), coord(37.570, 126.970)]
        var path = [coord(37.568, 126.971), coord(37.568, 126.979)]
        var b = MissionInfo.fenceBreach(path, [{ inclusion: true, path: u }], [])
        verify(b !== null); compare(b.leg, 0)
    }
    function test_fenceLegCrossesExclusionPolygon() {
        var path = [coord(37.5650, 126.9780), coord(37.5680, 126.9780)]      // both ends outside, the leg goes through
        var b = MissionInfo.fenceBreach(path, [{ inclusion: false, path: sq(37.5665, 126.9780, 0.0003) }], [])
        verify(b !== null); compare(b.inclusion, false)
    }
    function test_fenceExclusionCircleNearLeg() {
        var c = { inclusion: false, center: coord(37.5665, 126.9780), radius: { rawValue: 20 } }
        var path = [coord(37.5650, 126.9779), coord(37.5680, 126.9779)]      // passes ~9 m from the centre
        verify(MissionInfo.fenceBreach(path, [], [c]) !== null)
        var far = [coord(37.5650, 126.9790), coord(37.5680, 126.9790)]       // ~88 m away
        compare(MissionInfo.fenceBreach(far, [], [c]), null)
    }
    function test_fenceInclusionCircle() {
        var c = { inclusion: true, center: coord(37.5665, 126.9780), radius: { rawValue: 100 } }
        compare(MissionInfo.fenceBreach([coord(37.5665, 126.9780), coord(37.5670, 126.9780)], [], [c]), null)
        verify(MissionInfo.fenceBreach([coord(37.5665, 126.9780), coord(37.5680, 126.9780)], [], [c]) !== null)  // 167 m
    }
    // two inclusion areas: the drone must stay inside both (ArduPilot), not inside either
    function test_fenceTwoInclusionAreas() {
        var a = { inclusion: true, path: sq(37.5660, 126.9780, 0.001) }, b = { inclusion: true, path: sq(37.5680, 126.9780, 0.001) }
        verify(MissionInfo.fenceBreach([coord(37.5660, 126.9780)], [a, b], []) !== null)
    }
    function test_fenceNoShapesNoPath() {
        compare(MissionInfo.fenceBreach([coord(37.5660, 126.9780)], [], []), null)
        compare(MissionInfo.fenceBreach([], [{ inclusion: true, path: sq(37.5662, 126.9782, 0.001) }], []), null)
    }

    // review of item 48: an area with a height band is judged only as a caution (uncertain), and inclusion areas
    // follow the MAVLink group rule (inside every area of at least one group)
    function test_fenceBandedExclusionIsUncertain() {
        var path = [coord(37.5650, 126.9780), coord(37.5680, 126.9780)]
        var b = MissionInfo.fenceBreach(path, [{ inclusion: false, altitudeBandEnabled: true, path: sq(37.5665, 126.9780, 0.0003) }], [])
        verify(b !== null); verify(b.uncertain)
        var c = MissionInfo.fenceBreach(path, [{ inclusion: false, path: sq(37.5665, 126.9780, 0.0003) }], [])
        verify(c !== null); verify(!c.uncertain)
    }
    // second review of item 48: ArduPilot ignores the MAVLink inclusion group: inside every inclusion area
    function test_fenceInclusionGroupsIgnored() {
        var a = { inclusion: true, inclusionGroup: 0, path: sq(37.5660, 126.9780, 0.001) }
        var b = { inclusion: true, inclusionGroup: 1, path: sq(37.5662, 126.9782, 0.001) }       // overlapping areas
        verify(MissionInfo.fenceBreach([coord(37.5651, 126.9771)], [a, b], []) !== null, "inside group 0 only: a breach")
        compare(MissionInfo.fenceBreach([coord(37.5661, 126.9781)], [a, b], []), null, "inside both")
    }
    function test_fenceBandedInclusionOnlyIsUncertain() {
        var a = { inclusion: true, altitudeBandEnabled: true, path: sq(37.5660, 126.9780, 0.001) }
        var r = MissionInfo.fenceBreach([coord(37.5700, 126.9780)], [a], [])
        verify(r !== null); verify(r.uncertain)
    }
}

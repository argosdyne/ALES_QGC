// AQGC Simple UI — kind, numbers and one-line summary of a mission (S24 saved missions, plan save / open), from a
// MissionController. Kinds:
//   area      one survey + only take-off / land / return items (what Plan › Area mapping makes)
//   waypoint  only take-off, waypoints (NAV_WAYPOINT 16) and land / return (what Plan › Waypoint flight makes)
//   corridor  one corridor scan + only take-off / land / return;  structure  likewise with a structure scan
//   lidar     one survey + YellowScan Init Path items before / after it (S42). The file cannot say more: the classic
//             YellowScan choice saves the survey camera as "Manual" and keeps "YellowScan" only in a global setting
//             (CameraCalc isYSLidar), so a LiDAR survey saved without init paths opens as area mapping
//   other     anything else (mixed or special items): it is opened in the S39 check only, never in an editor
.pragma library

var _frame = [22, 20, 21]          // NAV_TAKEOFF, NAV_RETURN_TO_LAUNCH, NAV_LAND

function kindOf(mission) {
    if (!mission) return "other"
    var items = mission.visualItems
    var complexKind = "", complexCount = 0, wp = 0, initPaths = 0
    for (var i = 1; i < items.count; i++) {          // 0 = mission settings item
        var it = items.get(i)
        if (!it) continue
        if (it.isSimpleItem) {
            if (it.command === 16) wp++
            else if (_frame.indexOf(it.command) < 0) return "other"
        } else if (it.corridorPolyline !== undefined && it.turnRadius !== undefined) {
            initPaths++                                 // YellowScan "Init Path"
        } else {
            complexCount++
            // every transect item (survey, corridor, init path) has surveyAreaPolygon: only a survey has gridAngle
            complexKind = it.gridAngle !== undefined ? "area"
                        : it.corridorPolyline !== undefined ? "corridor"
                        : it.structureHeight !== undefined ? "structure" : "unknown"
        }
    }
    if (initPaths > 0) return complexCount === 1 && complexKind === "area" && wp === 0 ? "lidar" : "other"
    if (complexCount === 0) return wp > 0 ? "waypoint" : "other"
    if (complexCount === 1 && wp === 0 && complexKind !== "unknown") return complexKind
    return "other"
}

// numbers only (cached by the saved-missions page; text is made when shown, in the current language and units)
function info(mission) {
    var kind = kindOf(mission)
    var r = { kind: kind, areaM2: NaN, photos: 0, points: 0, distM: mission ? mission.missionDistance : NaN,
              timeSec: mission ? mission.missionTime : NaN, items: 0 }
    if (!mission) return r
    var items = mission.visualItems
    r.items = Math.max(0, items.count - 1)
    for (var i = 1; i < items.count; i++) {
        var it = items.get(i)
        if (!it) continue
        if (it.isSimpleItem && it.command === 16) r.points++
        // corridor: the line length (missionDistance of a file preview counts from a home position it does not have)
        if (kind === "corridor" && it.corridorPolyline && it.corridorPolyline.path) {
            var p = it.corridorPolyline.path, d = 0
            for (var k = 1; k < p.length; k++) d += p[k - 1].distanceTo(p[k])
            r.distM = d
        }
        if (it.gridAngle !== undefined) { r.areaM2 = it.coveredArea; r.photos = kind === "lidar" ? 0 : it.cameraShots }
        else if (kind === "lidar") continue             // LiDAR: no photos (the camera trigger is the scanner's)
        else if (it.cameraShots !== undefined && it.cameraShots > 0 && it.turnRadius === undefined) r.photos += it.cameraShots   // an Init Path takes no photos
    }
    return r
}

// T: from the caller (QML): words area, waypoint, corridor, structure, lidar, mission, photos "%1 photos", points "%1 points",
// items "%1 items", minutes "%1 min", and functions fmtArea(m2), fmtDist(m)
function text(r, T) {
    if (!r) return ""
    var parts = []
    if (r.kind === "area" || r.kind === "lidar") {
        parts.push(r.kind === "lidar" ? T.lidar : T.area)
        if (isFinite(r.areaM2)) parts.push(T.fmtArea(r.areaM2))
    } else if (r.kind === "waypoint") {
        parts.push(T.waypoint); parts.push(T.points.replace("%1", r.points))
    } else if (r.kind === "corridor") {
        parts.push(T.corridor); if (isFinite(r.distM)) parts.push(T.fmtDist(r.distM))
    } else if (r.kind === "structure") {
        parts.push(T.structure)
    } else {
        parts.push(T.mission); parts.push(T.items.replace("%1", r.items))
    }
    if (isFinite(r.timeSec) && r.timeSec > 0) parts.push(T.minutes.replace("%1", Math.max(1, Math.round(r.timeSec / 60))))
    if (r.photos > 0) parts.push(T.photos.replace("%1", r.photos))
    return parts.join(" · ")
}

// visual index of the item a DO_JUMP (177) goes to (param1 = mission sequence number), or -1
function jumpTargetIndex(items, jumpItem) {
    if (!jumpItem || typeof jumpItem.missionParam !== "function") return -1
    var seq = Math.round(Number(jumpItem.missionParam(1)))
    if (!isFinite(seq)) return -1
    for (var j = 1; j < items.count; j++) {
        var t = items.get(j)
        if (t && seq >= t.sequenceNumber && seq <= t.lastSequenceNumber) return j
    }
    return -1
}

// every coordinate the drone flies to or around (S39 check route, map preview): survey transects, the corridor line,
// the structure-scan orbit (closed) and all simple items with a position. A DO_JUMP adds the way back to its target
// and the stretch flown again (once: the zone and distance checks need each leg once; code review 10 #16).
function route(mission) {
    var pts = []
    if (!mission) return pts
    var items = mission.visualItems
    var start = []                      // where each visual item's points begin in pts
    for (var i = 1; i < items.count; i++) {
        var it = items.get(i)
        start[i] = pts.length
        if (!it) continue
        if (it.isSimpleItem && it.command === 177) {
            var j = jumpTargetIndex(items, it)
            // repeat 0 = ArduPilot does not jump
            if (j > 0 && j < i && start[j] !== undefined && start[j] < pts.length && Math.round(Number(it.missionParam(2))) !== 0) {
                var again = pts.slice(start[j])
                for (var q = 0; q < again.length; q++) pts.push(again[q])
            }
            continue
        }
        var t = it.visualTransectPoints
        if (t && t.length > 0) { for (var k = 0; k < t.length; k++) pts.push(t[k]); continue }
        // a structure scan flies its outline pushed out by the scan distance (flightPolygon), not the building
        // outline, all the way round: closed ring (code review round 5 #14)
        var line = it.corridorPolyline !== undefined ? it.corridorPolyline : null
        var poly = line ? null : it.flightPolygon !== undefined && it.flightPolygon && it.flightPolygon.path && it.flightPolygon.path.length > 0 ? it.flightPolygon
                 : it.structurePolygon !== undefined ? it.structurePolygon : it.surveyAreaPolygon !== undefined ? it.surveyAreaPolygon : null
        var shape = line ? line : poly
        if (shape && shape.path && shape.path.length > 0) {
            for (var j = 0; j < shape.path.length; j++) pts.push(shape.path[j])
            if (poly && shape.path.length > 2) pts.push(shape.path[0])
            continue
        }
        // a standalone coordinate (ROI target) is not flown to: WP1 -> ROI -> WP2 would check legs the drone does not
        // fly (code review 8 #6)
        if (it.isStandaloneCoordinate) continue
        if (needsPosition(it) && goodCoord(it.coordinate)) {
            pts.push(it.coordinate)
            // a loiter (circle) is flown around its centre at its radius: an octagon on the circle, entered and left at
            // its north point, so the zone and distance checks see the orbit, not only the centre (code review 8 #6)
            var r = Math.abs(Number(it.loiterRadius))
            if (isFinite(r) && r > 0 && typeof it.coordinate.atDistanceAndAzimuth === "function") {
                for (var a = 0; a <= 360; a += 45) pts.push(it.coordinate.atDistanceAndAzimuth(r, a % 360))
                pts.push(it.coordinate)
            }
        }
    }
    return pts
}

// DO_JUMP loops of a mission for the S39 battery row (the core estimate flies every item once): count of jumps,
// extra metres flown by the repeats, forever = a jump with repeat -1 (ArduPilot repeats it until something stops it)
function jumpInfo(mission) {
    var r = { jumps: 0, extraM: 0, forever: false }
    if (!mission) return r
    var items = mission.visualItems
    // the length of one loop: from the target's first point to the jump and back to the target
    for (var i = 1; i < items.count; i++) {
        var it = items.get(i)
        if (!it || !it.isSimpleItem || it.command !== 177) continue
        var j = jumpTargetIndex(items, it)
        if (j < 0 || j >= i) continue
        var reps = Math.round(Number(it.missionParam(2)))
        if (reps === 0 || !isFinite(reps)) continue          // repeat 0: ArduPilot does not jump
        r.jumps++
        if (reps < 0) { r.forever = true; continue }
        var loop = []
        for (var k = j; k < i; k++) {
            var t = items.get(k)
            if (!t) continue
            if (t.isSimpleItem) { if (needsPosition(t) && goodCoord(t.coordinate) && !t.isStandaloneCoordinate) loop.push(t.coordinate) }
            else if (t.visualTransectPoints && t.visualTransectPoints.length > 0) loop = loop.concat(t.visualTransectPoints)
            else if (goodCoord(t.coordinate)) loop.push(t.coordinate)
        }
        var d = 0
        for (var m = 1; m < loop.length; m++) d += loop[m - 1].distanceTo(loop[m])
        if (loop.length > 1) d += loop[loop.length - 1].distanceTo(loop[0])
        r.extraM += d * Math.max(0, reps)
    }
    return r
}

// Gimbal angle command for a drone: DO_MOUNT_CONTROL (205) turns an ArduCopter to its yaw when the mount has no yaw
// axis (#17595, code review 8 RT-5); DO_GIMBAL_MANAGER_PITCHYAW (1000) only moves the mount. Same rule as the core
// CameraSection: ArduPilot multirotors from 4.3 (version not known yet = company ArduCopter 4.5), others keep 205.
function gimbalCommandFor(v) {
    if (!v || !v.apmFirmware || !v.multiRotor) return 205
    if (v.isOfflineEditingVehicle || v.firmwareMajorVersion < 0) return 1000
    return v.versionCompare(4, 3, 0) >= 0 ? 1000 : 205
}
// Turns every DO_MOUNT_CONTROL (205) of a mission into DO_GIMBAL_MANAGER_PITCHYAW (1000) with the same pitch and yaw:
// a 205 from a plan file or the drone was shown as "Gimbal angle" but sent as 205 (code review 10 #18). Returns the
// number of items changed.
function convertMountControl(mission) {
    var n = 0
    if (!mission) return n
    var items = mission.visualItems
    for (var i = 1; items && i < items.count; i++) {
        var it = items.get(i)
        if (!it || !it.isSimpleItem || it.command !== 205 || typeof it.missionParam !== "function") continue
        // ArduCopter flies a mission 205 as angles whatever its mount mode (param7), so every 205 converts
        var pitch = Number(it.missionParam(1)), yaw = Number(it.missionParam(3))
        it.command = 1000                   // resets the parameters to the command's defaults
        // Friendly facts are named by the translated JSON labels and list only some params: raw edit lists
        // Param1 … Param7 in this order, so the values go in by position (code review 10 high #1)
        var wasRaw = it.rawEdit
        it.rawEdit = true
        var f = it.textFieldFacts
        if (f && f.count >= 2) {
            f.get(0).rawValue = isFinite(pitch) ? pitch : 0
            f.get(1).rawValue = isFinite(yaw) ? yaw : 0
        }
        it.rawEdit = wasRaw
        n++
    }
    return n
}

// a usable position: valid and not 0 N 0 E (a command without a position keeps lat / lon 0, and the Android build
// would upload 0,0, which ArduCopter flies as "here"; code review round 5 #8)
function goodCoord(c) {
    return !!c && c.isValid && isFinite(c.latitude) && isFinite(c.longitude)
           && !(Math.abs(c.latitude) < 1e-7 && Math.abs(c.longitude) < 1e-7)
}
function needsPosition(it) {
    return !!it && it.isSimpleItem && (it.specifiesCoordinate || it.isStandaloneCoordinate)
}
// a position that is not a number at all (NaN, invalid): never sent
function noCoord(c) {
    return !c || !c.isValid || !isFinite(c.latitude) || !isFinite(c.longitude)
}
// commands where 0 N 0 E can only be a mistake: ArduCopter reads lat / lon 0 as "where the drone is now", which is
// wanted for land / loiter / take-off here, DO_SET_HOME (current position) and an ROI at 0,0 (= stop the ROI), but a
// waypoint or spline waypoint "here" means a point the planner lost (code review round 6 #11)
var PLACE_ONLY_COMMANDS = [16, 82]
// index of the first item that needs a position and has none (S39 blocks the send), or -1
function badPositionIndex(mission) {
    if (!mission) return -1
    var items = mission.visualItems
    for (var i = 1; items && i < items.count; i++) {
        var it = items.get(i)
        if (!needsPosition(it)) continue
        if (noCoord(it.coordinate)) return i
        if (!goodCoord(it.coordinate) && PLACE_ONLY_COMMANDS.indexOf(it.command) >= 0) return i
    }
    return -1
}
// where an item at index i should be when it gets a position: its own position, else the nearest flown position
// before it (a pattern's exit, the planned home of the settings item at 0), else null (caller uses the map centre)
function positionBefore(mission, i, ownItem) {
    if (ownItem && needsPosition(ownItem) && goodCoord(ownItem.coordinate)) return ownItem.coordinate
    if (!mission) return null
    var items = mission.visualItems
    for (var k = Math.min(i, items.count) - 1; k >= 0; k--) {
        var t = items.get(k)
        if (!t) continue
        if (t.isSimpleItem) { if (needsPosition(t) && goodCoord(t.coordinate)) return t.coordinate }
        else if (goodCoord(t.exitCoordinate)) return t.exitCoordinate
    }
    return null
}

// farthest distance from home to any of the point lists (route, rally points): S39 Distance row (code review round 5
// #11; core missionMaxTelemetry measures from the planned home and a pattern's inner points from its own exit)
function maxDistanceFrom(home, lists) {
    if (!goodCoord(home)) return NaN
    var m = 0
    for (var l = 0; lists && l < lists.length; l++) {
        var pts = lists[l]
        for (var i = 0; pts && i < pts.length; i++) {
            var p = pts[i]
            if (goodCoord(p)) m = Math.max(m, home.distanceTo(p))
        }
    }
    return m
}

// S39 rally legs as one line for the zone check: a return flies from home or from the route's last point to the nearest
// rally point (code review round 4 #5, code review 7 cut V5-b). Every joint of the line is such a leg (or one back):
// home, R1, last, R1, home, R2, last, R2, home. No home / no last point: those legs are left out.
function rallyLegs(home, last, rallies) {
    var path = []
    var h = goodCoord(home) ? home : null, e = goodCoord(last) ? last : null
    for (var i = 0; rallies && i < rallies.length; i++) {
        var r = rallies[i]
        if (!goodCoord(r)) continue
        if (h) path.push(h)
        path.push(r)
        if (e) { path.push(e); path.push(r) }
    }
    if (h && path.length > 0) path.push(h)
    return path
}

// highest planned height above home over all items (simple altitudes, survey / corridor distance to surface, structure top)
function maxHeight(mission) {
    var m = 0
    if (!mission) return m
    var items = mission.visualItems
    for (var i = 1; i < items.count; i++) {
        var it = items.get(i)
        if (!it) continue
        if (it.isSimpleItem && it.specifiesAltitude && it.altitude) m = Math.max(m, Number(it.altitude.rawValue))
        // survey / corridor: distance to the ground = height; structure scan: it is the distance to the structure
        if (it.cameraCalc && it.cameraCalc.distanceToSurface && it.structureHeight === undefined)
            m = Math.max(m, Number(it.cameraCalc.distanceToSurface.rawValue))
        if (it.topFlightAlt !== undefined) m = Math.max(m, Number(it.topFlightAlt))
        if (it.entranceAlt !== undefined && it.entranceAlt) m = Math.max(m, Number(it.entranceAlt.rawValue))
    }
    return m
}

// ground clearance on the map elevation (S39, code review round 6 #15). collision: a point or a leg between two points
// goes below the ground (core terrainCollision of the items, complex items included, and of the legs); missing: the
// ground height is not known for part of the route (no elevation data, or still loading). Points without a usable
// position (0 N 0 E = "here", ROI) are left out: the drone does not fly to them.
function groundCheck(mission) {
    var r = { collision: false, missing: false }
    if (!mission || !mission.visualItems) return r
    var items = mission.visualItems
    for (var i = 1; i < items.count; i++) {
        var it = items.get(i)
        if (!it || !it.specifiesCoordinate || it.isStandaloneCoordinate || !goodCoord(it.coordinate)) continue
        if (it.terrainCollision) r.collision = true
    }
    // the legs between items, then the legs inside each survey / corridor / structure item: a scan above home is
    // "ready" without its ground heights (TransectStyleComplexItem), so missing heights there were not seen (code
    // review 8, cut RT-4)
    var sampled = []                                     // ends of the legs whose ground heights are known
    var lists = [mission.simpleFlightPathSegments]
    for (var j = 1; j < items.count; j++) {
        var ci = items.get(j)
        if (ci && !ci.isSimpleItem && ci.flightPathSegments) lists.push(ci.flightPathSegments)
    }
    for (var l = 0; l < lists.length; l++) {
        var segs = lists[l]
        for (var k = 0; segs && k < segs.count; k++) {
            var s = segs.get(k)
            if (!s || !goodCoord(s.coordinate1) || !goodCoord(s.coordinate2)) continue
            if (s.terrainCollision) r.collision = true
            var h = s.amslTerrainHeights
            if (!h || h.length === 0) r.missing = true
            else sampled.push(s.coordinate1, s.coordinate2)
        }
    }
    // An item asks for its own ground height only when its coordinate changes (VisualMissionItem), so an item placed
    // without that signal (e.g. the take-off at the launch point) keeps NaN: a leg with ground samples that starts or
    // ends at it covers it (user 2026-12-08). An item no sampled leg touches (no take-off / RTL legs) with an unknown
    // ground height is still "missing" (PR #345 review).
    for (var m = 1; m < items.count; m++) {
        var p = items.get(m)
        if (!p || !p.isSimpleItem || !p.specifiesCoordinate || p.isStandaloneCoordinate || !goodCoord(p.coordinate)) continue
        if (isFinite(p.terrainAltitude)) continue
        var covered = false
        for (var q = 0; q < sampled.length && !covered; q++) covered = sampled[q].distanceTo(p.coordinate) < 1
        if (!covered) r.missing = true
    }
    return r
}

// ground heights along the leg from a to b (S23 profile): [{ d: metres from a, h: metres AMSL }] from the core leg
// that joins them (samples every distanceBetween, the last step finalDistanceBetween, as FlightPathSegment), or []
// when the leg or its heights are not known
function legGround(mission, a, b) {
    var segs = mission ? mission.simpleFlightPathSegments : null
    for (var k = 0; segs && k < segs.count; k++) {
        var s = segs.get(k)
        if (!s || !goodCoord(s.coordinate1) || !goodCoord(s.coordinate2)) continue
        if (s.coordinate1.distanceTo(a) > 0.5 || s.coordinate2.distanceTo(b) > 0.5) continue
        var h = s.amslTerrainHeights || [], out = [], x = 0
        for (var i = 0; i < h.length; i++) {
            if (isFinite(h[i])) out.push({ d: x, h: Number(h[i]) })
            x += (i === h.length - 2) ? s.finalDistanceBetween : s.distanceBetween
        }
        return out
    }
    return []
}

// a value over a limit, as two number texts that read "over": whole numbers when they differ after rounding, else one
// decimal, the value rounded up and the limit down (18.05 over 17.5 → "18.1" / "17.5", never "18" / "18")
function overLimitTexts(value, limit) {
    if (Math.round(value) > Math.round(limit)) return [String(Math.round(value)), String(Math.round(limit))]
    var up = Math.ceil(value * 10) / 10, down = Math.floor(limit * 10) / 10
    if (up <= down) down = up - 0.1
    return [up.toFixed(1), down.toFixed(1)]
}

function iconFor(kind) {
    return kind === "lidar" ? "lidar" : kind === "area" ? "grid" : kind === "waypoint" ? "pin" : kind === "corridor" ? "corridor" : kind === "structure" ? "structure" : "folder"
}

// S39: which part of a plan send failed, from sendPlanComplete and PlanMasterController.lastSendFenceSkipped() /
// lastSendRallySkipped(): "" all sent, "fence" / "rally" refused by the drone, "skipped" a step the app could not start
// (its manager was busy) so that part was not sent. The fence goes first: a skipped fence says "not sent" (send
// again shows a rally refusal, if any); a refused fence keeps its own text even if the rally step was skipped (one
// flag for the whole send hid it; review 2026-12-09 (7)).
function sendPartFailed(fenceError, rallyError, fenceSkipped, rallySkipped) {
    if (fenceError) return fenceSkipped ? "skipped" : "fence"
    if (rallyError) return rallySkipped ? "skipped" : "rally"
    return ""
}

// User report 2026-12-22: a plan sent without polygon / circle fence items left the polygon fence on (FENCE_TYPE bit 4,
// value 4; company reference FENCE_TYPE 7) with nothing in it, and the drone refused to start the mission. After the
// drone accepted such a fence (no areas, the “do not enter” My zones included), the polygon bit is cleared; the
// circle (FENCE_RADIUS) and altitude fences and FENCE_ENABLE stay as they are (user decision 2026-12-23, option a).
// Returns the new FENCE_TYPE, or -1 for no change (areas sent, the fence part refused or skipped, bit already off).
// FENCE_TYPE to write after the drone accepted a plan's fence, or -1 = leave it. No areas: the polygon bit (4) is
// cleared (user report 2026-12-22). Areas while the fence is (or can be turned) on: the bit is set again, or a plan
// sent after an empty one would load areas the drone does not enforce (code review high of PR #394; the same rule
// as the S32 My zones upload).
function fenceTypeAfterSend(fenceType, areaCount, fenceFailed, fenceOn) {
    var t = Number(fenceType)
    if (fenceFailed || !isFinite(t) || !(areaCount >= 0)) return -1
    if (areaCount === 0) return (t & 4) !== 0 ? (t & ~4) : -1
    return fenceOn === true && (t & 4) === 0 ? (t | 4) : -1
}

// Round 10 item 48: the first leg of `path` (coordinates, flown in order) that breaks the plan's own fence, or null.
// Exclusion areas: the leg must stay out of each. Inclusion areas: the leg must be inside EVERY one (ArduPilot,
// AC_PolyFence: the company firmware ignores the MAVLink inclusion group, param2; review of item 48). An area with a height band
// (altitudeBandEnabled) applies only within its heights, which a leg's height here does not tell reliably: such an
// area gives an "uncertain" result (a caution), never a hard one (review of item 48).
// polys: [{ inclusion, altitudeBandEnabled, path: [coord] }],
// circles: [{ inclusion, altitudeBandEnabled, center: coord, radius: { rawValue } }].
// Result: { leg: index of the leg (its first point; a one-point path = 0), inclusion: the broken area's kind,
// uncertain: only banded areas are broken }. Flat local metres around the path's first point (areas of a few km).
function fenceBreach(path, polys, circles) {
    if (!path || path.length === 0) return null
    var lat0 = path[0].latitude, k = Math.cos(lat0 * Math.PI / 180) * 111320
    function xy(c) { return { x: (c.longitude - path[0].longitude) * k, y: (c.latitude - lat0) * 110540 } }
    function cross(o, a, b) { return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
    function segsCross(a, b, c, d) {
        var d1 = cross(c, d, a), d2 = cross(c, d, b), d3 = cross(a, b, c), d4 = cross(a, b, d)
        return ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) && ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))
    }
    function inside(p, poly) {
        var r = false
        for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
            var a = poly[i], b = poly[j]
            if ((a.y > p.y) !== (b.y > p.y) && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) r = !r
        }
        return r
    }
    function crossesEdge(a, b, poly) {
        for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) if (segsCross(a, b, poly[j], poly[i])) return true
        return false
    }
    function segDist(p, a, b) {
        var dx = b.x - a.x, dy = b.y - a.y, l = dx * dx + dy * dy
        var t = l > 0 ? Math.max(0, Math.min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l)) : 0
        var ex = a.x + t * dx - p.x, ey = a.y + t * dy - p.y
        return Math.sqrt(ex * ex + ey * ey)
    }
    function hypot(a, b) { return Math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)) }
    // areas: { inclusion, banded, polygon points or circle }; hits(): the leg is not wholly inside (inclusion) / touches it (exclusion)
    var A = [], i, j
    for (i = 0; polys && i < polys.length; i++) {
        var pp = polys[i].path, pts = []
        for (j = 0; pp && j < pp.length; j++) pts.push(xy(pp[j]))
        if (pts.length < 3) continue
        A.push({ inclusion: !!polys[i].inclusion, banded: !!polys[i].altitudeBandEnabled, pts: pts, poly: true })
    }
    for (i = 0; circles && i < circles.length; i++) {
        var c = circles[i], r = c.radius ? Number(c.radius.rawValue) : NaN
        if (!c.center || !isFinite(r) || r <= 0) continue
        A.push({ inclusion: !!c.inclusion, banded: !!c.altitudeBandEnabled, c: xy(c.center), r: r })
    }
    if (A.length === 0) return null
    function hits(z, a, b) {
        if (z.poly) return z.inclusion ? (!inside(a, z.pts) || !inside(b, z.pts) || crossesEdge(a, b, z.pts))
                                       : (inside(a, z.pts) || inside(b, z.pts) || crossesEdge(a, b, z.pts))
        return z.inclusion ? (hypot(a, z.c) > z.r || hypot(b, z.c) > z.r) : segDist(z.c, a, b) < z.r
    }
    var P = []
    for (i = 0; i < path.length; i++) P.push(xy(path[i]))
    var soft = null
    for (var s = 0; s < Math.max(1, P.length - 1); s++) {
        var a = P[s], b = P.length > 1 ? P[s + 1] : a
        for (i = 0; i < A.length; i++) {
            var z = A[i]
            if (!hits(z, a, b)) continue
            if (!z.banded) return { leg: s, inclusion: z.inclusion, uncertain: false }
            if (!soft) soft = { leg: s, inclusion: z.inclusion, uncertain: true }
        }
    }
    return soft
}

// S39 wind row (Figma S39, bug #41557). status / speed / gust from SimpleWeather (MET Norway forecast for the next
// 2 hours, m/s, NaN = not known; gusts are not given everywhere); mapping = the plan takes photos or scans along
// lines. The higher of gust and speed is judged: 8 m/s or more is a caution (photos may blur; Figma S39 shows 9 m/s),
// 12 m/s or more a strong-wind caution. Never a block: it is a forecast, not the drone's own wind limit.
// lvl -1 = no wind data (grey info row). g = the judged value is a gust.
// { lvl: -1 | 0 | 1, k: "loading" | "refused" | "limit" | "error" | "ok" | "blur" | "gusty" | "strong", m: m/s judged, g: bool }
function windCheck(status, speed, gust, mapping) {
    if (status !== "ok" || !isFinite(speed) || speed < 0)
        return { lvl: -1, k: status === "" || status === undefined ? "loading" : status === "ok" ? "error" : status, m: NaN, g: false }
    var g = isFinite(gust) && gust >= speed
    var m = g ? gust : speed
    if (m >= 12) return { lvl: 1, k: "strong", m: m, g: g }
    if (m >= 8)  return { lvl: 1, k: mapping ? "blur" : "gusty", m: m, g: g }
    return { lvl: 0, k: "ok", m: m, g: g }
}

/****************************************************************************
 * AQGC Simple UI — S39 check before sending (red = blocked, orange = caution)
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import QGroundControl.FactSystem 1.0
import CustomQmlInterface 1.0
import "."
import "SimpleMissionInfo.js" as MissionInfo

SPanel {
    id: chk
    property var  vs
    property var  plan
    property var  survey
    property var  route: null           // S23: waypoint coordinates (instead of the survey transects)
    property real routeHeight: NaN      // S23: highest waypoint (instead of the survey height)
    property real maxAlt: 120
    property var  droneGeo: null        // the drone's fence areas / rally points before a .plan file replaced them (round 8 #3)
    signal planSent()                   // mission, fence and rally points all confirmed by the drone
    signal rereadRequested(bool missingOnly)    // read the drone's fence and rally points again (missingOnly: the parts not read)
    property string geoState: ""        // SimplePlanWizard.geoState: drone | edited | unsent | file | reading | failed | offline
    property bool   rallyFromDrone: false   // SimpleGeoSource.rallyFromDrone: the plan's rally points are the drone's own
    property string geoFailedPart: ""   // SimpleGeoSource.failedPart: "fence" | "rally" | "both" | "" (geoState "failed")
    signal sendUnconfirmed()            // the send gave up waiting for a result: fence / rally state not known
    signal sendStarted()                // this panel started a send of the plan (its sendPlanComplete is this send's)
    property bool   rereadBusy: false   // a read again asked while the plan syncs: it starts when the sync ends
    readonly property var  _planGeo: ({ areas: plan && plan.geoFenceController ? plan.geoFenceController.polygons.count + plan.geoFenceController.circles.count : 0,
                                        rally: plan && plan.rallyPointController ? plan.rallyPointController.points.count : 0 })
    readonly property bool _geoReplaced: !!droneGeo && vs.connected && (droneGeo.areas !== _planGeo.areas || droneGeo.rally !== _planGeo.rally)
    closable: false
    title: qsTr("Check before sending")

    readonly property var  _mission:    plan ? plan.missionController : null
    readonly property real _alt:        isFinite(routeHeight) ? routeHeight : survey && survey.cameraCalc ? survey.cameraCalc.distanceToSurface.rawValue : 0
    // Flight zones on the route (decision 2026-11-15): prohibited / "do not enter" = blocked, others = caution
    readonly property var  _zm:         typeof mainWindow !== "undefined" ? mainWindow.flightZoneManager : null
    // Home for the legs to and from the route and for the distance: with a drone only the drone's own home (before its
    // first fix the plan's home is a point the app made up next to the first tap: code review 8 #12); without a drone
    // the planned home (code review 7, cut V5-b). No home = the rows are orange.
    readonly property var  _home: vs.present ? (vs.vehicle.homePosition.isValid ? vs.vehicle.homePosition : null)
                                : _mission && MissionInfo.goodCoord(_mission.plannedHomePosition) ? _mission.plannedHomePosition : null
    readonly property var  _zonePath: {
        var path = []
        var home = _home
        if (home) path.push(home)
        var t = route ? route : survey ? survey.visualTransectPoints : []
        for (var i = 0; i < t.length; i++) path.push(t[i])
        if (home && path.length > 1) path.push(home)       // the way back home at the end (RTL)
        return path
    }
    readonly property var  _zone: {
        if (!_zm || !visible) return { zoneClass: 0, zoneName: "", noEntry: false }
        _zm.polygons.count; _zm.circles.count       // re-check when the zone data changes
        return _zm.zoneOnPath(_zonePath)
    }
    // Rally points go to the drone with the plan and a return home flies to the nearest one: each point and the way
    // from home to it are checked like the route (code review round 4 #5). The mission ends with a return from its
    // last point, which also flies to the nearest rally point: the way from the last point is checked too (code review
    // 7, cut V5-b). Every joint of the line is a leg the drone may fly: home, R, last, R, home, R2, last, R2, home ...
    readonly property var  _rallyPath: {
        var pts = plan && plan.rallyPointController ? plan.rallyPointController.points : null
        if (!pts || pts.count === 0) return []
        var t = route ? route : survey ? survey.visualTransectPoints : []
        var rallies = []
        for (var i = 0; i < pts.count; i++) { var p = pts.get(i); if (p && p.coordinate && p.coordinate.isValid) rallies.push(p.coordinate) }
        return MissionInfo.rallyLegs(_home, t.length > 0 ? t[t.length - 1] : null, rallies)
    }
    // S39 Distance: the farthest flown point (every route point incl. survey turnarounds and the structure orbit, every
    // rally point) from the drone's home, the planned home only without a drone (code review round 5 #11)
    readonly property var  _distHome: _home
    readonly property var  _rallyPoints: {
        var r = [], pts = plan && plan.rallyPointController ? plan.rallyPointController.points : null
        for (var i = 0; pts && i < pts.count; i++) { var p = pts.get(i); if (p && p.coordinate) r.push(p.coordinate) }
        return r
    }
    readonly property real _maxDist: {
        var t = route ? route : survey ? survey.visualTransectPoints : []
        var d = MissionInfo.maxDistanceFrom(_distHome, [t, _rallyPoints])
        return isFinite(d) ? d : 0
    }
    readonly property var  _rallyZone: {
        if (!_zm || !visible || _rallyPath.length === 0) return { zoneClass: 0, zoneName: "", noEntry: false }
        _zm.polygons.count; _zm.circles.count
        return _zm.zoneOnPath(_rallyPath)
    }
    function _lvlOf(z) { return (z.zoneClass === 1 || z.noEntry) ? 2 : (z.zoneClass === 2 || z.zoneClass === 4) ? 1 : 0 }
    readonly property bool _rallyBlocked: _lvlOf(_rallyZone) === 2 && _lvlOf(_zone) < 2
    // official data loaded for the whole route (a My zone alone is not zone data: code review 2026-12-04)
    readonly property bool _zoneDataOk: !!_zm && visible && (_zm.officialDataRevision, _zm.officialDataCovers(_zonePath.concat(_rallyPath)))
    readonly property int  _zoneLvl:    !_zm ? 1 : Math.max(_lvlOf(_zone), _lvlOf(_rallyZone)) > 0 ? Math.max(_lvlOf(_zone), _lvlOf(_rallyZone))
                                        : _zone.zoneClass === 3 ? 0 : (_zoneDataOk && !!_home ? 0 : 1)
    // Battery (bug #40947): QGC has consumption data for no firmware (batteriesRequired stays -1), so a company drone
    // (ArduPilot multirotor, as the top bar name) uses the product flight time; the reserve is the same as the core
    // estimate (Low battery announce %, default 30). Time = the plan's mission time estimate.
    readonly property real _flightMin:  _mission ? _mission.missionTime / 60 : 0
    readonly property real _usableMin:  SimpleReference.usableMin(_mission)
    readonly property int  _batteries:  SimpleReference.batteries(_mission)
    readonly property bool _byProduct:  !(_mission && _mission.batteriesRequired > 0) && _batteries > 0
    // the connect sequence reads the drone's mission, fence and rally points first: a send before that would drop the
    // pending read and stall the sequence (code review round 5 #9, same class as My zones)
    readonly property bool _planRead: vs.present && !!vs.vehicle && vs.vehicle.initialConnectComplete
    property bool _sent: false
    property bool _sendFailed: false        // the drone refused the mission (e.g. a command it does not support)
    property bool _missionOk: false
    // the fence ("do not enter" My zones) and the rally points follow the mission: "Sent" only when the core reports
    // every step ended without an error (code review round 5 #10; the end of syncInProgress is not success)
    property bool _sending: false
    property string _partFailed: ""         // "fence", "rally", "skipped" (not started: busy), "notstarted" or "unconfirmed"

    // FactPanelController binds to the active vehicle when it is created, so create it only once
    // the vehicle's parameters are ready (and again for a new vehicle).
    Loader { id: fpcLoader; visible: false; active: vs.paramsReady; sourceComponent: Component { FactPanelController { } } }
    // created again for another active drone (FactPanelController keeps the vehicle it was created with)
    Connections {
        target: vs
        function onVehicleChanged() { fpcLoader.active = false; fpcLoader.active = Qt.binding(function() { return vs.paramsReady }) }
    }
    readonly property string _fenceName: vs.present && vs.vehicle.apmFirmware ? "FENCE_RADIUS" : "GF_MAX_HOR_DIST"
    readonly property var _fenceRad: fpcLoader.item && fpcLoader.item.parameterExists(-1, _fenceName)
                                     ? fpcLoader.item.getParameterFact(-1, _fenceName, false) : null
    readonly property real _distLimit: _fenceRad && _fenceRad.rawValue > 0 ? _fenceRad.rawValue : 500
    // The distance limit blocks sending only when the drone's geofence is on: the FC enforces it then, and Go here uses
    // the same rule. With the fence off it is a caution (Tuleap bug #28586: the check blocked at 300 m while
    // Go here allowed 364 m). PX4 has no fence on/off parameter here: treated as on.
    readonly property var  _fenceEn:  vs.present && vs.vehicle.apmFirmware && fpcLoader.item && fpcLoader.item.parameterExists(-1, "FENCE_ENABLE")
                                      ? fpcLoader.item.getParameterFact(-1, "FENCE_ENABLE", false) : null
    // FENCE_TYPE value 2 (bit 1) = circle (FENCE_RADIUS): with only the polygon / altitude fence on, the radius is not enforced
    readonly property var    _camMgr:  vs.connected && vs.vehicle ? vs.vehicle.cameraManager : null
    readonly property var    _cam:     _camMgr && _camMgr.cameras.count > 0 ? _camMgr.cameras.get(_camMgr.currentCamera) : null
    readonly property string _camName: _cam ? String(_cam.modelName || "").trim() : ""
    // Figma S39 wind (bug #41557): MET Norway forecast at the start of the route (else home), asked each time S39 opens
    readonly property var    _windAt: route && route.length > 0 ? route[0]
                                    : survey && survey.visualTransectPoints && survey.visualTransectPoints.length > 0 ? survey.visualTransectPoints[0]
                                    : _home
    // no place yet = "not checked" (never the last mission's wind); asked again when the route or home arrives later
    // (code review of PR #395)
    function _askWind() {
        var c = _windAt
        if (c && isFinite(c.latitude) && isFinite(c.longitude)) SimpleWeather.request(c.latitude, c.longitude)
        else SimpleWeather.request(NaN, NaN)
    }
    on_WindAtChanged: if (visible) _askWind()
    readonly property var    _wind: MissionInfo.windCheck(SimpleWeather.status, SimpleWeather.windSpeed, SimpleWeather.windGust, !!survey)
    function _windSpeedText(mps) { return isFinite(mps) ? SimpleTheme.toS(mps).toFixed(0) + " " + SimpleTheme.sUnit() : "—" }
    property int _fenceAreasAtSend: -1      // fence areas in the plan when Send was pressed (My zones included)
    readonly property var  _fenceType: _fenceEn && fpcLoader.item.parameterExists(-1, "FENCE_TYPE")
                                       ? fpcLoader.item.getParameterFact(-1, "FENCE_TYPE", false) : null
    // FENCE_ENABLE is only the ground-time state: the fence also counts as on when it can be turned on in flight
    // (FENCE_AUTOENABLE, an RC switch RCn_OPTION = 11, or a DO_FENCE_ENABLE item in this mission) (code review 2026-11-21)
    function _fenceCanTurnOn() {
        var f = fpcLoader.item
        if (!f) return false
        if (f.parameterExists(-1, "FENCE_AUTOENABLE") && Number(f.getParameterFact(-1, "FENCE_AUTOENABLE", false).rawValue) !== 0) return true
        for (var n = 1; n <= 16; n++) {
            var o = "RC" + n + "_OPTION"
            if (f.parameterExists(-1, o) && Number(f.getParameterFact(-1, o, false).rawValue) === 11) return true
        }
        var items = _mission ? _mission.visualItems : null
        if (items) for (var i = 0; i < items.count; i++) {
            var it = items.get(i)
            if (!it || it.command !== 207) continue                  // MAV_CMD_DO_FENCE_ENABLE
            // param1: 1 = enable, 0 = disable, 2 = disable floor only; unknown (raw edit) counts as enable
            // raw edit: comboboxFacts are command / frame, not param1, so count it as enable
            if (it.rawEdit) return true
            var p1 = it.comboboxFacts && it.comboboxFacts.count > 0 ? it.comboboxFacts.get(0) : null
            if (!p1 || Number(p1.rawValue) === 1) return true
        }
        return false
    }
    readonly property bool _fenceOn:  !_fenceEn || ((Number(_fenceEn.rawValue) !== 0 || _fenceCanTurnOn())
                                                    && (!_fenceType || (Number(_fenceType.rawValue) & 2) !== 0))

    // Round 10 item 48: the route (with the ways from and back home) and the ways to the rally points against this
    // plan's own fence (what Send puts on the drone, or the drone's own when it stays): ArduPilot keeps the drone inside
    // every inclusion area and outside every exclusion area (polygons and circles = FENCE_TYPE bit 4)
    readonly property var  _fenceShapes: {
        var g = plan && plan.geoFenceController, P = [], C = [], i
        if (!g) return { polys: P, circles: C }
        for (i = 0; i < g.polygons.count; i++) { var q = g.polygons.get(i); if (q) P.push({ inclusion: q.inclusion, altitudeBandEnabled: q.altitudeBandEnabled, path: q.path }) }
        for (i = 0; i < g.circles.count; i++) { var c = g.circles.get(i); if (c) C.push({ inclusion: c.inclusion, altitudeBandEnabled: c.altitudeBandEnabled, center: c.center, radius: c.radius }) }
        return { polys: P, circles: C }
    }
    // "route" / "rally" = a leg certainly breaks the fence; "heights" = only an area with a height band is touched (its
    // heights are not checked here: a caution, review of item 48); null = clear
    readonly property var  _fenceBreach: {
        if (!visible) return null
        var r = MissionInfo.fenceBreach(_zonePath, _fenceShapes.polys, _fenceShapes.circles)
        var q = MissionInfo.fenceBreach(_rallyPath, _fenceShapes.polys, _fenceShapes.circles)
        return r && !r.uncertain ? "route" : q && !q.uncertain ? "rally" : r || q ? "heights" : null
    }
    readonly property bool _polyFenceOn: !_fenceEn || ((Number(_fenceEn.rawValue) !== 0 || _fenceCanTurnOn())
                                                       && (!_fenceType || (Number(_fenceType.rawValue) & 4) !== 0))

    // Sending replaces the mission, fence and rally points on the drone: never while it flies a mission (the classic
    // PlanView sendToVehiclePreCheck rule; code review max finding 6)
    // the My zones file cannot be read: the fence would go out without the "do not enter" polygons (code review 10 #12)
    readonly property bool _myZonesUnread: !!_zm && _zm.myZonesReadError
    readonly property bool _missionActive: vs.present && vs.vehicle.armed && vs.vehicle.flightMode === vs.vehicle.missionFlightMode
    // The Simple screens show heights above home: a plan with another height reference (an AMSL or terrain plan file) is
    // refused, its heights would go out as something else than the pilot sees (code review 2026-12-04)
    readonly property bool _altNotHome: {
        if (!_mission) return false
        var m = _mission.globalAltitudeMode
        if (m !== QGroundControl.AltitudeModeRelative && m !== QGroundControl.AltitudeModeMixed) return true
        // every item, whatever the global mode: a survey / corridor / structure scan keeps its own height reference
        // in cameraCalc.distanceMode (AMSL / terrain), also inside a "relative" plan (code review round 3 #1)
        var items = _mission.visualItems
        for (var i = 0; items && i < items.count; i++) {
            var it = items.get(i)
            if (!it) continue
            if (it.isSimpleItem) {
                // every item that flies to a height, in any global mode, take-off included: a relative plan file can
                // still hold an AMSL or terrain item (code review 10 #15)
                if ((it.specifiesCoordinate || it.isTakeoffItem) && it.specifiesAltitude && it.altitudeMode !== undefined
                        && it.altitudeMode !== QGroundControl.AltitudeModeRelative) return true
            } else if (it.cameraCalc && it.cameraCalc.distanceMode !== undefined
                       && it.cameraCalc.distanceMode !== QGroundControl.AltitudeModeRelative) {
                return true
            }
        }
        return false
    }
    // A plan made for another firmware (ArduPilot / PX4) or vehicle class than the connected drone (core
    // sendToVehiclePreCheck 2; the classic Plan view asked first, the Simple check blocks it: Figma S39d, round 4 #9).
    // Re-read when the drone or the plan changes (the core check is a function, not a property).
    readonly property bool _typeMismatch: {
        vs.connected; vs.present ? vs.vehicle : null
        if (!_mission) return false
        _mission.visualItems; _mission.missionItemCount
        return vs.connected && _mission.sendToVehiclePreCheck() === 2
    }
    // ground clearance on the map elevation (Figma S39 "Ground clearance", code review round 6 #15): red when a point
    // or a leg goes below the ground, orange when ground heights are missing for part of the route
    readonly property var _ground: MissionInfo.groundCheck(_mission)
    // Structure scan: the take-off height and the way in / out (entranceAlt) are straight legs; under the top of the
    // structure they fly through it (code review 7 #2). Returns the lowest of them when it is under the top, else -1.
    readonly property real _structTop: {
        if (!_mission || !_mission.visualItems) return -1
        var top = -1, low = Infinity
        for (var i = 0; i < _mission.visualItems.count; i++) {
            var it = _mission.visualItems.get(i)
            if (!it) continue
            if (it.structureHeight !== undefined && it.entranceAlt) {
                top = Math.max(top, Number(it.structureHeight.rawValue))
                low = Math.min(low, Number(it.entranceAlt.rawValue))
            } else if (it.isTakeoffItem && it.altitude) {
                low = Math.min(low, Number(it.altitude.rawValue))
            }
        }
        return top >= 0 && low < top ? top : -1
    }
    // Rally points: a return climbs to the point's height (above home). It was never compared with the limit, and no
    // screen showed it (code review 10 #13). { n: point number (1 …), m: height } of the highest one over the limit.
    readonly property var _rallyHigh: {
        var pts = plan && plan.rallyPointController ? plan.rallyPointController.points : null
        var r = { n: 0, m: 0 }
        for (var i = 0; pts && i < pts.count; i++) {
            var p = pts.get(i)
            if (p && p.coordinate && p.coordinate.isValid && p.coordinate.altitude > maxAlt && p.coordinate.altitude > r.m) r = { n: i + 1, m: p.coordinate.altitude }
        }
        return r
    }
    // DO_JUMP loops: the core battery estimate flies every item once (code review 10 #16)
    // Rally points read from the drone (no file opened since, drone online) were not set in this plan: a Simple pilot
    // cannot change them, and Send gives them back unchanged, so they are a caution, not a block (code review 10 high #2)
    // An edited rally point (S80 Rally tab) is the pilot's: above the limit it blocks like a file's (H12)
    readonly property bool _rallyFromDrone: !!vs && vs.connected && rallyFromDrone
    // missionParam() has no change signal: computed again each time S39 opens (edits happen while it is hidden;
    // code review 10 high #5)
    property int _openCount: 0
    readonly property var _jumps: { _openCount; _mission ? _mission.visualItems.count : 0; return MissionInfo.jumpInfo(_mission) }
    // level: 0 ok, 1 caution, 2 blocked
    readonly property var _checks: [
        { lvl: _alt > maxAlt || _altNotHome || _structTop >= 0 || (_rallyHigh.n > 0 && !_rallyFromDrone) ? 2 : _rallyHigh.n > 0 ? 1 : 0, t: qsTr("Height"),
          d: _altNotHome ? qsTr("Heights in this plan are not above home (set in the plan file). Make the plan again in the app.")
           : _rallyHigh.n > 0 && !_rallyFromDrone ? qsTr("Rally point %1 of this plan is at %2, above the limit %3. Lower it in the plan file or in Advanced mode (mission editor › Rally).").arg(_rallyHigh.n).arg(SimpleTheme.vText(_rallyHigh.m)).arg(SimpleTheme.vText(maxAlt))
           : _structTop >= 0 ? qsTr("Take-off or the way in and out is below the top of the structure (%1). Change Top height to raise them.").arg(SimpleTheme.vText(_structTop))
           : _alt <= maxAlt && _rallyHigh.n > 0 ? qsTr("The drone's rally point %1 is at %2, above the limit %3: a return there climbs to it. Check it in Advanced mode (mission editor › Rally).").arg(_rallyHigh.n).arg(SimpleTheme.vText(_rallyHigh.m)).arg(SimpleTheme.vText(maxAlt))
           : qsTr("%1 (limit %2)").arg(SimpleTheme.vText(_alt)).arg(SimpleTheme.vText(maxAlt)) },
        { lvl: !_home ? 1 : _maxDist > _distLimit ? (_fenceOn ? 2 : 1) : 0, t: qsTr("Distance"),
          d: !_home ? qsTr("Home is not known yet: the distance is not checked — wait for the drone's GPS")
           : _maxDist <= _distLimit ? qsTr("Farthest point %1 (limit %2)").arg(SimpleTheme.hText(_maxDist)).arg(SimpleTheme.hText(_distLimit))
           : _fenceOn ? qsTr("Over the limit: %1 (limit %2). Make the area smaller or raise Maximum distance in Settings › Safety.").arg(SimpleTheme.hText(_maxDist)).arg(SimpleTheme.hText(_distLimit))
           : _fenceEn && (Number(_fenceEn.rawValue) !== 0 || _fenceCanTurnOn())
             ? qsTr("Not enforced (no distance limit in the drone's fence): %1, limit %2").arg(SimpleTheme.hText(_maxDist)).arg(SimpleTheme.hText(_distLimit))
             : qsTr("Not enforced (geofence off): %1, limit %2").arg(SimpleTheme.hText(_maxDist)).arg(SimpleTheme.hText(_distLimit)) },
        { lvl: _ground.collision ? 2 : _ground.missing ? 1 : 0, t: qsTr("Ground clearance"),
          d: _ground.collision ? qsTr("Part of the route goes below the ground. Raise the heights or move the points.")
           : _ground.missing ? qsTr("Ground height not known for part of the route — check hills and buildings yourself")
           : qsTr("No point or leg below the ground (map elevation · buildings and trees not included)") },
        { lvl: _batteries !== 1 || _jumps.jumps > 0 ? 1 : 0, t: qsTr("Battery"),
          d: _jumps.forever ? qsTr("The mission repeats a part until it is stopped (jump without end): the drone flies until the battery returns it")
           : _jumps.jumps > 0 ? qsTr("Repeated parts add %1 not in the estimate — check the flight time yourself").arg(SimpleTheme.longText(_jumps.extraM))
           : _byProduct ? (_batteries > 1
                ? qsTr("About %1 min of flight: more than one battery (%2 about %3 min usable without payload). Split the mission.").arg(Math.ceil(_flightMin)).arg(SimpleReference.product).arg(Math.floor(_usableMin))
                : qsTr("About %1 min of flight: fits one battery (%2 about %3 min usable without payload; a payload shortens it)").arg(Math.ceil(_flightMin)).arg(SimpleReference.product).arg(Math.floor(_usableMin)))
           : _batteries > 1 ? qsTr("Needs %1 batteries — the drone returns to swap").arg(_batteries) : _batteries === 1 ? qsTr("Fits one battery") : qsTr("Not estimated for this drone") },
        { lvl: _zoneLvl, t: qsTr("Flight zones"),
          d: !_zm ? qsTr("Check the zones on the map yourself")
           : _rallyBlocked ? qsTr("A rally point or the way to it is in a no-fly zone (%1). Move the rally point.").arg(_rallyZone.zoneName)
           : _zoneLvl === 2 ? qsTr("The route enters a no-fly zone (%1). Move the area.").arg(_zone.zoneName)
           : _zone.zoneClass === 0 && _lvlOf(_rallyZone) === 1 ? qsTr("A rally point touches %1. Check that you may fly there.").arg(_rallyZone.zoneName)
           : _zone.zoneClass === 0 ? (!_home ? qsTr("Home is not known yet: the way to and from the route is not checked — check the zones yourself")
                                    : _zoneDataOk ? qsTr("No restricted zone on the route") : qsTr("No zone data for the whole route — check the zones yourself"))
           : _zone.zoneClass === 3 ? qsTr("Information zone on the route (%1)").arg(_zone.zoneName)
           : qsTr("The route touches %1. Check that you may fly there.").arg(_zone.zoneName) },
        { lvl: _myZonesUnread || (vs.connected && (geoState === "failed" || geoState === "reading")) ? 2
             : _fenceBreach && _fenceBreach !== "heights" && _polyFenceOn ? 2
             : _fenceBreach || _geoReplaced || (vs.connected && ((geoState === "file" && !droneGeo) || geoState === "edited" || geoState === "unsent")) ? 1 : 0,
          // "edited" / "unsent": a read again gives back the drone's own; it drops the plan's, so the first tap asks
          // (review of the H12 fix)
          t: qsTr("Fence and rally points"), act: !_myZonesUnread && vs.connected && (geoState === "failed" || geoState === "reading" || geoState === "edited" || geoState === "unsent") ? "reread" : "",
          d: _myZonesUnread ? qsTr("My zones cannot be confirmed (file missing or unreadable, or it lacks “do not enter” zones that are in the drone's fence), so the fence cannot be sent. Repair them on the My zones page, or check the folder in Settings › Data & logs.")
           : vs.connected && rereadBusy && (geoState === "failed" || geoState === "reading") ? qsTr("Busy: the drone is still sending its plan. Reading its fence and rally points starts when it is done.")
           : vs.connected && geoState === "reading" ? qsTr("Reading the drone's fence and rally points… Tap the row to read them again.")
           : vs.connected && _rereadAsk && (geoState === "edited" || geoState === "unsent") ? qsTr("Tap again to drop this plan's fence and rally points and read the drone's. Your changes are lost.")
           : vs.connected && geoState === "unsent" ? qsTr("The last send of the fence or rally points did not finish: what the drone holds now is not known. Send puts this plan's (%1 areas, %2 rally points); tap the row to read the drone's instead.").arg(_planGeo.areas).arg(_planGeo.rally)
           // a tap reads again only the part that failed; the other stays as it is (review 2026-12-09 (4))
           : vs.connected && geoState === "failed" && geoFailedPart === "fence" ? qsTr("The drone's fence could not be read: Send would replace it with an empty fence. Tap the row to read the fence again; this plan's rally points stay as they are.")
           : vs.connected && geoState === "failed" && geoFailedPart === "rally" ? qsTr("The drone's rally points could not be read: Send would replace them with an empty list. Tap the row to read them again; this plan's fence stays as it is.")
           : vs.connected && geoState === "failed" ? qsTr("The drone's fence and rally points could not be read: Send would replace them with an empty list. Tap the row to read them again.")
           : _fenceBreach === "route" && _polyFenceOn ? qsTr("The route or the way to or from home leaves the geofence (outside an allowed area or into a no-entry area): the drone would stop there and run the fence action. Change the route or the fence.")
           : _fenceBreach === "rally" && _polyFenceOn ? qsTr("A rally point or the way to it leaves the geofence: a return home would stop there. Move the rally point or change the fence.")
           : _fenceBreach === "heights" && _polyFenceOn ? qsTr("The route or a rally point passes a geofence area with a height band: check that the heights flown there are allowed.")
           : _fenceBreach ? qsTr("The route or a rally point leaves the geofence areas, but the drone's polygon fence is off (not enforced). Check the route.")
           : _geoReplaced ? qsTr("Send replaces the drone's fence (%1 areas) and rally points (%2) with this plan's (%3 areas, %4 rally points). My zones are added back.")
                            .arg(droneGeo.areas).arg(droneGeo.rally).arg(_planGeo.areas).arg(_planGeo.rally)
           : vs.connected && geoState === "file" && !droneGeo ? qsTr("Send replaces the drone's fence and rally points with this plan's (%1 areas, %2 rally points). My zones are added back.").arg(_planGeo.areas).arg(_planGeo.rally)
                          // S80 Fence / Rally tab edits after the read (H12)
                          : vs.connected && geoState === "edited" ? qsTr("Send replaces the drone's fence and rally points with the edited ones (%1 areas, %2 rally points). My zones are added back.").arg(_planGeo.areas).arg(_planGeo.rally)
                          : vs.connected && geoState === "drone" ? qsTr("The drone's fence and rally points stay as they are")
                          : qsTr("%1 fence areas and %2 rally points go to the drone with the mission").arg(_planGeo.areas).arg(_planGeo.rally) },
        { lvl: _wind.lvl, t: qsTr("Wind"),
          d: _wind.k === "loading" ? qsTr("Getting the wind forecast for the mission area…")
           : _wind.k === "refused" ? qsTr("Not checked: the weather service refused the request — check the wind yourself")
           : _wind.k === "limit" ? qsTr("Not checked: the weather service is busy — check the wind yourself")
           : _wind.k === "error" ? qsTr("Not checked: no weather data (no internet?) — check the wind yourself")
           : _wind.k === "strong" ? (_wind.g ? qsTr("Strong wind forecast: gusts %1 — the drone may drift and return slowly")
                                             : qsTr("Strong wind forecast: %1 — the drone may drift and return slowly")).arg(_windSpeedText(_wind.m))
           : _wind.k === "blur" ? (_wind.g ? qsTr("Gusts %1 forecast — photos may blur") : qsTr("Wind %1 forecast — photos may blur")).arg(_windSpeedText(_wind.m))
           : _wind.k === "gusty" ? (_wind.g ? qsTr("Gusts %1 forecast — fly with care") : qsTr("Wind %1 forecast — fly with care")).arg(_windSpeedText(_wind.m))
           // MET Norway data is CC BY 4.0: the source is named on the row
           : isFinite(SimpleWeather.windGust) ? qsTr("Next 2 h: %1, gusts %2 (MET Norway)").arg(_windSpeedText(SimpleWeather.windSpeed)).arg(_windSpeedText(SimpleWeather.windGust))
           : qsTr("Next 2 h: %1 (MET Norway)").arg(_windSpeedText(SimpleWeather.windSpeed)) },
        { lvl: vs.connected && _planRead && !_missionActive && !_typeMismatch ? 0 : 2, t: qsTr("Drone"),
          d: !vs.connected ? qsTr("Not connected — the mission stays on this tablet")
           : !_planRead ? qsTr("Reading the drone's mission and fence… Send when it is done.")
           : _missionActive ? qsTr("Flying a mission — pause it or land before you send a new one")
           : _typeMismatch ? qsTr("This plan is for another drone type. Make the plan again in the app for this drone.")
           // Figma S39 (bug #41557): the MAVLink camera the drone reports; none = plain "Connected" (a servo-triggered
           // camera reports nothing, so no warning)
           : _camName !== "" ? qsTr("Connected · camera %1 detected").arg(_camName)
           : qsTr("Connected") }
    ]
    // 0 ready, 1 terrain heights still loading, 2 an item is incomplete (e.g. a survey area without enough points),
    // 3 an item that flies to a position has none (NaN or 0 N 0 E, code review round 5 #8):
    // such a plan would go out with missing or wrong heights (code review round 3 #9). Per item, as only the items
    // notify readyForSaveStateChanged; the send button also asks the core once more.
    readonly property int _badPosition: MissionInfo.badPositionIndex(_mission)
    readonly property int _badSeq: { var it = _badPosition > 0 ? _mission.visualItems.get(_badPosition) : null; return it ? it.sequenceNumber : 0 }
    readonly property int _notReady: {
        if (!_mission) return 0
        if (_badPosition > 0) return 3
        var r = 0, items = _mission.visualItems
        for (var i = 0; items && i < items.count; i++) {
            var it = items.get(i)
            if (!it || it.readyForSaveState === undefined) continue
            if (it.readyForSaveState === 2) return 2
            if (it.readyForSaveState === 1) r = 1
        }
        return r
    }
    readonly property bool _blocked: { if (_notReady) return true; for (var i = 0; i < _checks.length; i++) if (_checks[i].lvl === 2) return true; return false }

    // a read again drops edited / unsent fence and rally points: the first tap asks (review of the H12 fix)
    property bool _rereadAsk: false
    onGeoStateChanged: _rereadAsk = false
    // "failed" / "reading": only the parts not read are read, an edited one stays (no question; review 2026-12-09 (3))
    function _rereadTap() {
        if (geoState === "failed" || geoState === "reading") { _rereadAsk = false; rereadRequested(true); return }
        if (!_rereadAsk && (geoState === "edited" || geoState === "unsent")) { _rereadAsk = true; return }
        _rereadAsk = false
        rereadRequested(false)
    }
    // opens at the first row ("Height"): the list kept the scroll of the last visit, so the top rows were hidden (bug #41519)
    onVisibleChanged: if (visible) { checkFlick.contentY = 0; _rereadAsk = false; _openCount++; _askWind(); if (_zm) _zm.refreshMyZones(); _sent = false; _sendFailed = false; _missionOk = false; _sending = false; _partFailed = "" }
    Connections {
        target: chk.plan
        function onSendPlanComplete(missionError, fenceError, rallyError) {
            if (!chk._sending) return
            chk._sending = false; noResult.stop()
            if (missionError) { chk._sendFailed = true; return }
            // a step the app could not start (its manager busy, e.g. an S32 My zones upload) was not refused by the
            // drone (review 2026-12-09 (6)); told per step (review 2026-12-09 (7))
            chk._partFailed = MissionInfo.sendPartFailed(fenceError, rallyError,
                                                         chk.plan.lastSendFenceSkipped(), chk.plan.lastSendRallySkipped())
            chk._sent = chk._partFailed === ""
            // an empty fence was accepted: no polygon fence left on with nothing in it (user report 2026-12-22);
            // areas accepted while the fence is on: the polygon fence back on (code review high of PR #394)
            var nt = MissionInfo.fenceTypeAfterSend(chk._fenceType ? chk._fenceType.rawValue : NaN, chk._fenceAreasAtSend,
                                                    !!fenceError || chk.plan.lastSendFenceSkipped(),
                                                    !!chk._fenceEn && (Number(chk._fenceEn.rawValue) !== 0 || chk._fenceCanTurnOn()))
            if (nt >= 0) chk._fenceType.rawValue = nt
            if (chk._sent) chk.planSent()
        }
        // the chain stopped without a result (e.g. the link went away): never "Sent"
        function onSyncInProgressChanged() { if (chk._sending && chk.plan && !chk.plan.syncInProgress) noResult.restart() }
        // another drone (or a reconnect): the send's result is about the drone before; the plan's fence / rally state
        // starts again for this one (review 2026-12-09 (3) nit)
        function onManagerVehicleChanged() {
            if (!chk._sending) return
            chk._sending = false; noResult.stop()
            if (!chk._sendFailed) chk._partFailed = "unconfirmed"
        }
    }
    Connections {
        target: chk.plan ? chk.plan.missionController : null
        function onSendToVehicleFinished(error) { chk._missionOk = !error; chk._sendFailed = error }
    }
    Timer {
        id: noResult; interval: 3000
        // the fence and rally points are sent after a refused mission too (core PlanMasterController): without the
        // plan's result their state is not known either way (review 2026-12-09 (3) nit)
        onTriggered: if (chk._sending && !(chk.plan && chk.plan.syncInProgress)) {
            chk._sending = false
            if (!chk._sendFailed) chk._partFailed = "unconfirmed"
            chk.sendUnconfirmed()
        }
    }

    // the rows grow with their text and scroll above the send area: two-line texts ran out of the 92 px rows and the
    // last row lay under the send button (seen with the code review 10 texts)
    Flickable {
        id: checkFlick
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.bottom: sendCol.top; anchors.bottomMargin: SimpleTheme.px(12)
        contentHeight: checkCol.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
    Column {
        id: checkCol
        width: parent.width
        spacing: SimpleTheme.px(10)
        Repeater {
            model: chk._checks
            Rectangle {
                width: parent.width; height: Math.max(SimpleTheme.px(92), rowText.implicitHeight + SimpleTheme.px(24)); radius: SimpleTheme.px(16)
                MouseArea { anchors.fill: parent; enabled: modelData.act === "reread"; onClicked: chk._rereadTap() }
                color: modelData.lvl <= 0 ? SimpleTheme.surfaceRaised : modelData.lvl === 1 ? SimpleTheme.tint(SimpleTheme.warn) : SimpleTheme.tint(SimpleTheme.danger)
                border.width: modelData.lvl <= 0 ? 0 : SimpleTheme.px(2)
                border.color: modelData.lvl === 1 ? SimpleTheme.warn : SimpleTheme.danger
                SIcon {
                    id: ic
                    anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
                    // lvl -1: no data (grey info, e.g. wind without a weather key)
                    name: modelData.lvl === 0 ? "check" : modelData.lvl < 0 ? "info" : "warn"; size: 36
                    color: modelData.lvl === 0 ? SimpleTheme.ok : modelData.lvl < 0 ? SimpleTheme.textTertiary : modelData.lvl === 1 ? SimpleTheme.warn : SimpleTheme.textDanger
                }
                Column {
                    id: rowText
                    anchors.left: ic.right; anchors.leftMargin: SimpleTheme.px(14); anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(12)
                    anchors.verticalCenter: parent.verticalCenter
                    SText { width: parent.width; text: modelData.t; size: 26; medium: true }
                    SText { width: parent.width; text: modelData.d; size: 22; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap; maximumLineCount: 4 }
                }
            }
        }
    }
    }

    Column {
        id: sendCol
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        spacing: SimpleTheme.px(10)
        SText {
            visible: chk.plan && chk.plan.syncInProgress
            text: qsTr("Sending to drone… %1 %").arg(chk.plan && chk._mission ? Math.round(chk._mission.progressPct * 100) : 0)
            size: 24; medium: true; color: SimpleTheme.textSecondary
        }
        Rectangle {
            visible: chk.plan && chk.plan.syncInProgress
            width: parent.width; height: SimpleTheme.px(14); radius: height / 2; color: SimpleTheme.surfaceControl
            Rectangle { width: parent.width * (chk._mission ? chk._mission.progressPct : 0); height: parent.height; radius: height / 2; color: SimpleTheme.brandGreen }
        }
        SText { visible: chk._sendFailed; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger
                text: qsTr("The drone did not confirm the mission, so its geofence and rally points were not sent (the drone keeps its own). Its mission is unknown: Start mission stays off until a send succeeds. Check the message and send again.") }
        SText { visible: chk._partFailed !== "" && !chk._sent; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger
                text: chk._partFailed === "fence" ? qsTr("The mission was sent, but the drone did not accept the geofence (with the “do not enter” zones). Send again.")
                    : chk._partFailed === "rally" ? qsTr("The mission and geofence were sent, but the drone did not accept the rally points. Send again.")
                    : chk._partFailed === "skipped" ? qsTr("The mission was sent, but the app was busy with the drone's fence or rally points, so they were not sent. Send again.")
                    : chk._partFailed === "notstarted" ? qsTr("The send did not start: no link to the drone that takes a plan. Check the link and send again.")
                    : qsTr("The drone did not confirm the plan. Check the link and send again.") }
        SText { visible: chk._blocked && !chk._sent; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger
                text: chk._notReady === 1 ? qsTr("Loading ground heights for the route… Wait a moment, then send.")
                    : chk._notReady === 2 ? qsTr("An item of the mission is not complete (e.g. an area with too few points). Finish it, then send.")
                    : chk._notReady === 3 ? qsTr("Item %1 has no position. Move it on the map, then send.").arg(chk._badSeq)
                    : qsTr("Fix the red items before sending.") }
        SButton {
            width: parent.width
            kind: "primary"
            visible: !chk._sent
            enabled_: !chk._blocked && chk.plan && !chk.plan.syncInProgress && !chk._sending
            text: qsTr("Send to drone")
            onClicked: {
                if (!enabled_) return
                // backstop: the core check the classic Plan view uses (3 = SendToVehiclePreCheckStateActiveMission)
                // and 2 = plan for another firmware / vehicle class (round 4 #9)
                if (chk._mission && chk._mission.sendToVehiclePreCheck() >= 2) return
                if (chk.plan.readyForSaveState() !== 0) return   // terrain still loading / incomplete item (#9)
                if (MissionInfo.badPositionIndex(chk._mission) > 0) return   // an item without a position (round 5 #8)
                // the drone fence is sent with the plan: keep the "do not enter" My zones in it (decision 2026-11-15)
                // -3: the My zones file cannot be read; the fence is unchanged and not sent (code review 10 #12)
                // My zones are put into the fence again (the same areas): the fence turns dirty. If the send does not
                // start below, that is no pilot edit: a fence that was clean is clean again (review 2026-12-09 (5))
                var fence = chk.plan.geoFenceController
                var fenceWasDirty = !!fence && fence.dirty
                if (chk._zm && chk._zm.applyMyZonesToFence(fence) === -3) return
                // a DO_MOUNT_CONTROL (205) from a file or the drone turns a drone without a mount yaw axis to its yaw
                // (#17595): send it as DO_GIMBAL_MANAGER_PITCHYAW where the drone takes it (code review 10 #18)
                if (MissionInfo.gimbalCommandFor(chk.plan.managerVehicle) === 1000) MissionInfo.convertMountControl(chk._mission)
                chk._fenceAreasAtSend = fence ? fence.polygons.count + fence.circles.count : -1   // My zones included
                chk._sendFailed = false; chk._missionOk = false; chk._partFailed = ""; chk._sending = true
                chk.plan.sendToVehicle()
                // The core starts the mission upload in this call, or returns without one (high latency or no link,
                // offline, already syncing): then nothing ends the wait and Send stayed off (review 2026-12-09 (4),
                // pre-existing). Nothing went out: the fence / rally state is unchanged.
                if (!chk.plan.syncInProgress) {
                    chk._sending = false; chk._partFailed = "notstarted"
                    if (fence && !fenceWasDirty) fence.dirty = false     // before SimpleGeoSource checks for an edit
                    return
                }
                chk.sendStarted()
            }
        }
        SButton {
            width: parent.width
            kind: "outline"   // Figma S117: the run (Send) is done; going back is not a second run button (bug #41564)
            visible: chk._sent
            icon: "map"
            text: qsTr("Sent — go to Fly")
            onClicked: simpleRoot.showFly()
        }
    }
}

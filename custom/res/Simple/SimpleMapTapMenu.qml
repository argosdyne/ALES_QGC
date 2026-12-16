/****************************************************************************
 * AQGC Simple UI — S35 map tap menu: pin at the tapped point + Go here · Set as home point · Enter coordinates
 * Rules (02 Flows, classic GoTo G-01/G-03):
 * - Go here only while flying with a live link; on the ground it is disabled ("Available after take-off").
 * - A target inside a prohibited / "do not enter" zone, or a way that crosses one, is refused in red (no Go here).
 *   The classic GoTo checks also apply: geofence (GeoFenceController.goToTargetBlockReason) and the maximum
 *   GoTo distance (Fly view settings).
 * - Set as home point is offered when the classic guided bar offers it (showSetHome). Return home and every failsafe
 *   return fly there and land, so it is refused in red like Go here: inside or across a prohibited / "do not enter"
 *   zone, outside the geofence, beyond the Go here distance, or (in flight) with the drone outside the circle fence
 *   around the new home (code review 2026-12-04). The same checks run for S78 "Set home here" (homeBlockAt); the
 *   altitude fence (FENCE_ALT_MAX is above home) needs the ground height of the new home, so the core checks it
 *   (Vehicle.setHomeResult -3) and the fly overlay shows every result (code review round 6 #7).
 * - Flight zones under the tap (Layers › Flight zones on) are listed at the top; "Details" opens the S15 card.
 * The menu follows the pin when the map moves (drone tracking keeps re-centring the map).
 ****************************************************************************/
import QtQuick 2.12
import QtPositioning 5.12
import QGroundControl 1.0
import QGroundControl.FactSystem 1.0
import QGroundControl.Controllers 1.0
import "."
import "SimpleMissionInfo.js" as MissionInfo

Item {
    id: tm
    property var  map:        null      // FlyViewMap
    property var  vs:         null
    property var  coordinate: QtPositioning.coordinate()
    property var  zones:      []        // S15 zones under the tap (SimpleMapControls.zonesAt), most restrictive first
    property real bottomLimit: height   // keep the card above the telemetry bar
    signal goHereRequested(var coordinate)
    signal setHomeRequested(var coordinate)
    signal coordinatesRequested()
    signal zoneDetailsRequested(var coordinate)
    signal closeRequested()

    readonly property var  _veh:    vs ? vs.vehicle : null
    readonly property var  _guided: globals.guidedControllerFlyView
    readonly property var  _units:  QGroundControl.unitsConversion
    readonly property var  _fly:    QGroundControl.settingsManager.flyViewSettings
    readonly property var  _zm:     typeof mainWindow !== "undefined" ? mainWindow.flightZoneManager : null
    readonly property var  _fence:  globals.planMasterControllerFlyView ? globals.planMasterControllerFlyView.geoFenceController : null
    readonly property bool _valid:  coordinate && coordinate.isValid
    readonly property bool _vehPos: !!_veh && _veh.coordinate.isValid

    // pin position on screen; re-evaluated when the map pans, zooms or turns
    readonly property point _pt: {
        if (!map || !_valid) return Qt.point(-1000, -1000)
        var dep = map.center.latitude + map.center.longitude + map.zoomLevel + map.bearing + map.width + map.height
        return map.fromCoordinate(coordinate, false)
    }

    function hDist(m) {
        return Math.round(SimpleTheme.toH(m)) + " " + SimpleTheme.hUnit()
    }
    function vDist(m) {
        return Math.round(SimpleTheme.toV(m)) + " " + SimpleTheme.vUnit()
    }

    readonly property real distance: _vehPos && _valid ? _veh.coordinate.distanceTo(coordinate) : NaN
    readonly property real bearing:  _vehPos && _valid ? _veh.coordinate.azimuthTo(coordinate) : NaN

    // Why Go here cannot be used (text "" = it can). Grey states (no drone, signal lost, on the ground, ...) give one reason.
    // red = refused for safety: every failed check is listed with what to do (Tuleap bugs #36984, #36986), as
    // reasons [{ text, action }]; text = the first reason. The Go here sheet runs the same checks again when the slide
    // completes (Tuleap bug #36993).
    // tether lock (SimpleTetherCard.heightUpBlockKind): "silent" / "cable" = no Go here at all (user 2026-12-09, review (13))
    property string tetherLockKind: ""
    readonly property var goHereBlock: goHereBlockNow()
    function goHereBlockNow() {
        if (!vs || !vs.present)             return { text: qsTr("No drone connected"), red: false, reasons: [] }
        if (vs.lost)                        return { text: qsTr("Not available while the signal is lost"), red: false, reasons: [] }
        if (!vs.flying)                     return { text: qsTr("Available after take-off"), red: false, reasons: [] }
        // not while returning or landing (also a failsafe return): Go here switches to Guided and cancels it
        // (code review max finding 7)
        if (vs.state !== "flying")          return { text: qsTr("Not available now"), red: false, reasons: [] }
        if (!_guided || !_guided.showGotoLocation) return { text: qsTr("Not available now"), red: false, reasons: [] }
        if (!_valid || !_vehPos)            return { text: qsTr("Drone position unknown"), red: false, reasons: [] }
        var r = []
        if (tetherLockKind !== "")
            r.push({ text: tetherLockKind === "silent" ? qsTr("Go here is off: the tether station does not answer.")
                                                       : qsTr("Go here is off: the tether cable is near its limit."),
                     action: qsTr("Lower the drone or land until it clears.") })
        if (_zm) {
            var here = _zm.zoneAt(coordinate)
            var hereBlocks = !!here && (here.zoneClass === 1 || here.noEntry)
            if (hereBlocks)
                r.push({ text: qsTr("Inside %1 — the drone may not fly there").arg(here.zoneName !== "" ? here.zoneName : qsTr("a prohibited zone")),
                         action: qsTr("Choose a point outside the zone.") })
            var way = _zm.zoneOnPath([_veh.coordinate, coordinate])
            // the zone the point is in is also "on the way": list it once
            if (way && (way.zoneClass === 1 || way.noEntry) && !(hereBlocks && way.zoneKey === here.zoneKey))
                r.push({ text: qsTr("The way crosses %1").arg(way.zoneName !== "" ? way.zoneName : qsTr("a prohibited zone")),
                         action: qsTr("Choose a point the drone can reach in a straight line without crossing the zone.") })
        }
        // the core text is not translated in the Simple UI (Tuleap bug #28581): own words
        if (_fence && _fence.fenceLoaded && _fence.goToTargetBlockReason(coordinate) !== "")
            r.push({ text: qsTr("Outside the geofence or in an excluded area"), action: qsTr("Choose a point inside the drone's fence.") })
        else if (_fenceWayBlocked(_veh.coordinate, coordinate))
            r.push({ text: qsTr("The way leaves the geofence or crosses an excluded area"),
                     action: qsTr("Choose a point the drone can reach in a straight line inside the fence.") })
        var maxD = Number(_fly.maxGoToLocationDistance.rawValue)
        if (maxD > 0 && distance > maxD)
            r.push({ text: qsTr("Too far — Go here reaches up to %1").arg(hDist(maxD)),
                     action: qsTr("Choose a closer point. The limit is in Settings › Fly screen (Advanced mode).") })
        // a tethered drone is held by its cable from the station at the take-off point: the cable to the target (at the
        // present height) must stay within the station's cable length alarm; unknown length = no Go here (code review 8 #10)
        if (vs.tethered) {
            var cable = vs.tetherLengthAlarm > 0 ? Number(vs.tetherLengthAlarm) : NaN      // live or kept (review (13))
            var home = _veh.homePosition
            var h = Math.max(0, Number(_veh.altitudeRelative.rawValue))
            var need = home && home.isValid && isFinite(h) ? Math.sqrt(Math.pow(home.distanceTo(coordinate), 2) + h * h) : NaN
            if (!isFinite(cable) || cable <= 0 || !isFinite(need))
                r.push({ text: qsTr("Cable length not known"), action: qsTr("Go here needs the station's cable length alarm (Settings › Payloads › Tether).") })
            else if (need > 0.9 * cable)      // the cable lock stops a Go here at 90 % (review (14))
                r.push({ text: qsTr("Beyond the tether — needs %1 of cable, the alarm is at %2").arg(hDist(need)).arg(hDist(cable)),
                         action: qsTr("Choose a point closer to the station.") })
        }
        return r.length > 0 ? { text: r[0].text, red: true, reasons: r } : { text: "", red: false, reasons: [] }
    }
    readonly property bool canSetHome: !!vs && vs.connected && !!_guided && _guided.showSetHome && _valid

    // ArduPilot circle fence radius (0 = none to respect): the circle is around home, so it moves with the new home
    on_VehChanged: { fenceFpc.active = false; fenceFpc.active = Qt.binding(function() { return !!tm._veh && tm._veh.parameterManager.parametersReady }) }
    Loader { id: fenceFpc; visible: false; active: !!tm._veh && tm._veh.parameterManager.parametersReady
             sourceComponent: Component { FactPanelController { } } }
    function _param(n) { var f = fenceFpc.item; return f && f.parameterExists(-1, n) ? f.getParameterFact(-1, n, false) : null }
    function _fenceRadius() {
        if (!_veh || !_veh.apmFirmware) return 0
        var en = _param("FENCE_ENABLE"), rad = _param("FENCE_RADIUS"), typ = _param("FENCE_TYPE")
        var circle = !typ || (Number(typ.rawValue) & 2) !== 0
        var on = !en || Number(en.rawValue) !== 0 || (!!vs && vs.fenceMayBeOn)     // RC switch / turned on in flight (cut V19-a)
        return on && circle && rad && Number(rad.rawValue) > 0 ? Number(rad.rawValue) : 0
    }
    // Round 10 item 48 (class 29): the straight way from the drone against the drone's fence areas (polygons and
    // circles, FENCE_TYPE bit 4): the target check alone let a way through an exclusion area or out of a concave
    // inclusion area. A drone already outside (fence action in charge) is judged by the target only.
    function _fenceWayBlocked(from, to) {
        if (!_fence || !_fence.fenceLoaded || !from || !to || !from.isValid || !to.isValid) return false
        if (_veh && _veh.apmFirmware) {
            var en = _param("FENCE_ENABLE"), typ = _param("FENCE_TYPE")
            var on = !en || Number(en.rawValue) !== 0 || (!!vs && vs.fenceMayBeOn)
            if (!on || (typ && (Number(typ.rawValue) & 4) === 0)) return false
        }
        var P = [], C = [], i
        for (i = 0; i < _fence.polygons.count; i++) { var q = _fence.polygons.get(i); if (q) P.push({ inclusion: q.inclusion, altitudeBandEnabled: q.altitudeBandEnabled, path: q.path }) }
        for (i = 0; i < _fence.circles.count; i++) { var k = _fence.circles.get(i); if (k) C.push({ inclusion: k.inclusion, altitudeBandEnabled: k.altitudeBandEnabled, center: k.center, radius: k.radius }) }
        // only a certain breach refuses: an area with a height band is left to the drone's own fence (review of item 48)
        var here = MissionInfo.fenceBreach([from], P, C)
        if (here && !here.uncertain) return false
        var way = MissionInfo.fenceBreach([from, to], P, C)
        return !!way && !way.uncertain
    }
    // Why the home point cannot be set here ([] = it can): every failed check with what to do, as for Go here
    readonly property var homeBlock: homeBlockAt(coordinate)
    function homeBlockNow() { return homeBlockAt(coordinate) }
    function homeBlockAt(c) {
        var r = []
        if (!c || !c.isValid) return r
        var dist = _vehPos ? _veh.coordinate.distanceTo(c) : NaN
        if (_zm) {
            var here = _zm.zoneAt(c)
            if (here && (here.zoneClass === 1 || here.noEntry))
                r.push({ text: qsTr("Inside %1 — Return home would land there").arg(here.zoneName !== "" ? here.zoneName : qsTr("a prohibited zone")),
                         action: qsTr("Choose a point outside the zone.") })
            if (_vehPos && vs.flying) {
                var way = _zm.zoneOnPath([_veh.coordinate, c])
                if (way && (way.zoneClass === 1 || way.noEntry) && !(here && way.zoneKey === here.zoneKey))
                    r.push({ text: qsTr("The way home crosses %1").arg(way.zoneName !== "" ? way.zoneName : qsTr("a prohibited zone")),
                             action: qsTr("Choose a point the drone can reach in a straight line without crossing the zone.") })
            }
        }
        if (_fence && _fence.fenceLoaded && _fence.goToTargetBlockReason(c) !== "")
            r.push({ text: qsTr("Outside the geofence or in an excluded area"), action: qsTr("Choose a point inside the drone's fence.") })
        else if (_vehPos && vs.flying && _fenceWayBlocked(_veh.coordinate, c))
            r.push({ text: qsTr("The way home leaves the geofence or crosses an excluded area"),
                     action: qsTr("Choose a point the drone can reach in a straight line inside the fence.") })
        var rad = _fenceRadius()
        if (rad > 0 && _vehPos && vs.flying && dist > rad)
            r.push({ text: qsTr("The drone would be outside the fence around the new home (%1)").arg(hDist(rad)),
                     action: qsTr("Choose a point closer to the drone. The fence would start Return home at once.") })
        var maxD = Number(_fly.maxGoToLocationDistance.rawValue)
        if (maxD > 0 && dist > maxD)
            r.push({ text: qsTr("Too far — up to %1 from the drone").arg(hDist(maxD)),
                     action: qsTr("Choose a closer point.") })
        return r
    }

    //---------------------------------------------------------------- pin
    SIcon {
        id: pin
        name: "pin"; size: 64; color: SimpleTheme.warn
        x: tm._pt.x - width / 2
        y: tm._pt.y - height
    }

    //---------------------------------------------------------------- card
    Rectangle {
        id: card
        readonly property real _gap: SimpleTheme.px(28)
        width: SimpleTheme.px(460)
        height: col.height + SimpleTheme.px(32)
        // right of the pin, or left of it when there is no room; inside the free map area
        // (v1.2: right of the navigation rail, left of the map control column at x 1544 and the camera panel)
        x: {
            var right = tm._pt.x + _gap
            var left  = tm._pt.x - _gap - width
            var maxX  = SimpleTheme.px(1528) - width
            return right <= maxX ? right : Math.max(SimpleTheme.px(SimpleTheme.telemetryX), Math.min(left, maxX))
        }
        y: Math.max(SimpleTheme.px(SimpleTheme.topBarHeight + 16), Math.min(tm._pt.y - SimpleTheme.px(60), tm.bottomLimit - height))
        radius: SimpleTheme.px(16)
        color: SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.97)
        border.width: SimpleTheme.px(1); border.color: SimpleTheme.line
        MouseArea { anchors.fill: parent }      // keep taps off the map

        Column {
            id: col
            x: SimpleTheme.px(16); y: SimpleTheme.px(16)
            width: parent.width - SimpleTheme.px(32)
            spacing: SimpleTheme.px(10)

            Item {
                width: parent.width; height: SimpleTheme.px(44)
                SText {
                    anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(4)
                    anchors.right: closeIcon.left; anchors.verticalCenter: parent.verticalCenter
                    size: 24; color: SimpleTheme.textSecondary; elide: Text.ElideRight
                    text: isFinite(tm.distance) ? qsTr("%1 away · %2°").arg(tm.hDist(tm.distance)).arg(Math.round((tm.bearing + 360) % 360))
                                                : (tm._valid ? tm.coordinate.latitude.toFixed(6) + ", " + tm.coordinate.longitude.toFixed(6) : "")
                }
                SIcon {
                    id: closeIcon
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    name: "close"; size: 36; color: SimpleTheme.textSecondary
                    MouseArea { anchors.fill: parent; anchors.margins: -SimpleTheme.px(16); onClicked: tm.closeRequested() }
                }
            }

            // flight zones under the tap
            Rectangle {
                visible: tm.zones.length > 0
                readonly property var zone: tm.zones.length > 0 ? tm.zones[0] : null
                readonly property color _c: !zone ? SimpleTheme.info : zone.zoneClass === 1 ? SimpleTheme.danger : zone.zoneClass === 2 ? SimpleTheme.warn
                                          : zone.zoneClass === 4 ? SimpleTheme.surfaceControl : SimpleTheme.info
                width: parent.width; height: SimpleTheme.px(72); radius: SimpleTheme.px(12)
                color: SimpleTheme.withAlpha(_c, 0.25)
                border.width: SimpleTheme.px(2); border.color: _c
                SIcon { id: zIcon; x: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter; name: "warn"; size: 32 }
                SText {
                    anchors.left: zIcon.right; anchors.leftMargin: SimpleTheme.px(12)
                    anchors.right: zMore.left; anchors.rightMargin: SimpleTheme.px(8)
                    anchors.verticalCenter: parent.verticalCenter
                    size: 22; medium: true; elide: Text.ElideRight
                    text: !parent.zone ? "" : (parent.zone.zoneClass === 1 ? qsTr("Prohibited") : parent.zone.zoneClass === 2 ? qsTr("Authorisation required")
                                          : parent.zone.zoneClass === 4 ? qsTr("My zone") : qsTr("Information"))
                                          + (parent.zone.zoneName !== "" ? " · " + parent.zone.zoneName : "")
                }
                SText {
                    id: zMore
                    anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Details"); size: 22; color: SimpleTheme.textLink
                }
                MouseArea { anchors.fill: parent; onClicked: tm.zoneDetailsRequested(tm.coordinate) }
            }

            // Go here (green) — or the reason it is not possible
            Rectangle {
                id: goRow
                readonly property bool _ok: tm.goHereBlock.text === ""
                width: parent.width; height: Math.max(SimpleTheme.px(104), goCol.height + SimpleTheme.px(36)); radius: SimpleTheme.px(16)
                // outlined green (Figma S35, bug #41564): the filled green stays for the slide in the Go here sheet
                color: _ok ? SimpleTheme.withAlpha(SimpleTheme.brandGreen, goMa.pressed ? 0.25 : 0.12)
                           : tm.goHereBlock.red ? SimpleTheme.tint(SimpleTheme.danger) : SimpleTheme.surfaceRaised
                border.width: _ok || tm.goHereBlock.red ? SimpleTheme.px(2) : 0
                border.color: _ok ? SimpleTheme.brandGreen : SimpleTheme.danger
                SIcon { id: goIcon; x: SimpleTheme.px(22); y: tm.goHereBlock.red ? SimpleTheme.px(22) : (parent.height - height) / 2
                        name: tm.goHereBlock.red ? "warn" : "pin"; size: 36
                        color: goRow._ok ? SimpleTheme.brandGreen : tm.goHereBlock.red ? SimpleTheme.danger : SimpleTheme.textPrimary
                        opacity: goRow._ok || tm.goHereBlock.red ? 1 : 0.45 }
                Column {
                    id: goCol
                    anchors.left: goIcon.right; anchors.leftMargin: SimpleTheme.px(18)
                    anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(14)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: SimpleTheme.px(4)
                    SText { text: qsTr("Go here"); size: 28; bold: true; opacity: goRow._ok || tm.goHereBlock.red ? 1 : 0.45
                            color: SimpleTheme.textPrimary }
                    SText {
                        visible: !tm.goHereBlock.red
                        width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 2
                        size: 21
                        color: SimpleTheme.textSecondary
                        text: goRow._ok ? qsTr("Fly to this point at %1").arg(tm.vDist(Number(tm._veh.altitudeRelative.rawValue))) : tm.goHereBlock.text
                    }
                    // every refusal with what to do (Figma "S35 state · Go here refused")
                    Repeater {
                        model: tm.goHereBlock.red ? tm.goHereBlock.reasons : []
                        Column {
                            objectName: "goReason"
                            width: goCol.width
                            SText { width: parent.width; wrapMode: Text.WordWrap; size: 21; color: SimpleTheme.textDanger; text: "• " + modelData.text }
                            SText { width: parent.width; wrapMode: Text.WordWrap; size: 20; color: SimpleTheme.textSecondary; text: "→ " + modelData.action }
                        }
                    }
                }
                MouseArea { id: goMa; anchors.fill: parent; enabled: goRow._ok; onClicked: tm.goHereRequested(tm.coordinate) }
            }

            Rectangle {
                id: homeRow
                visible: tm.canSetHome
                readonly property bool _red: tm.homeBlock.length > 0
                width: parent.width; height: Math.max(SimpleTheme.px(104), homeCol.height + SimpleTheme.px(36)); radius: SimpleTheme.px(16)
                color: _red ? SimpleTheme.tint(SimpleTheme.danger) : homeMa.pressed ? SimpleTheme.surfaceControl : SimpleTheme.surfaceRaised
                border.width: _red ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.danger
                SIcon { id: homeIcon; x: SimpleTheme.px(22); y: homeRow._red ? SimpleTheme.px(22) : (parent.height - height) / 2
                        name: homeRow._red ? "warn" : "home"; size: 36; color: homeRow._red ? SimpleTheme.danger : SimpleTheme.textPrimary }
                Column {
                    id: homeCol
                    anchors.left: homeIcon.right; anchors.leftMargin: SimpleTheme.px(18)
                    anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(14); anchors.verticalCenter: parent.verticalCenter
                    spacing: SimpleTheme.px(4)
                    SText { text: qsTr("Set as home point"); size: 28; bold: true }
                    SText { visible: !homeRow._red; text: qsTr("Return home will come here"); size: 21; color: SimpleTheme.textSecondary }
                    Repeater {
                        model: tm.homeBlock
                        Column {
                            objectName: "homeReason"
                            width: homeCol.width
                            SText { width: parent.width; wrapMode: Text.WordWrap; size: 21; color: SimpleTheme.textDanger; text: "• " + modelData.text }
                            SText { width: parent.width; wrapMode: Text.WordWrap; size: 20; color: SimpleTheme.textSecondary; text: "→ " + modelData.action }
                        }
                    }
                }
                MouseArea { id: homeMa; anchors.fill: parent; enabled: !homeRow._red; onClicked: tm.setHomeRequested(tm.coordinate) }
            }

            Rectangle {
                width: parent.width; height: SimpleTheme.px(104); radius: SimpleTheme.px(16)
                color: coordMa.pressed ? SimpleTheme.surfaceControl : SimpleTheme.surfaceRaised
                SIcon { id: coordIcon; x: SimpleTheme.px(22); anchors.verticalCenter: parent.verticalCenter; name: "globe"; size: 36 }
                Column {
                    anchors.left: coordIcon.right; anchors.leftMargin: SimpleTheme.px(18)
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    SText { text: qsTr("Enter coordinates…"); size: 28; bold: true }
                    SText { text: qsTr("Type latitude / longitude"); size: 21; color: SimpleTheme.textSecondary }
                }
                MouseArea { id: coordMa; anchors.fill: parent; onClicked: tm.coordinatesRequested() }
            }
        }
    }
}

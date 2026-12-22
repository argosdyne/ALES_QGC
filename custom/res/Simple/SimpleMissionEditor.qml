/****************************************************************************
 * AQGC Simple UI — S80 Plan › Mission editor (Advanced mode, Figma 129:41964, 2026-11-17).
 * Same PlanView map as the Simple wizard; the right panel lists the items and edits the selected one.
 * Tabs: Mission (all items, command from the list the company firmware accepts — DO_SET_ROI only, not
 * ROI_LOCATION / ROI_NONE / ROI_WPNEXT_OFFSET, CLAUDE.md 2026-11-16), Fence (polygons and circles, edited on the map by
 * the classic fence visuals), Rally points (tap the map to add). Item parameters come from the classic item
 * (textFieldFacts / comboboxFacts), so they match the firmware's command definitions. Heights are above home.
 * Complex items (survey, corridor, structure, LiDAR) are made with the Simple wizards and shown here as one row.
 ****************************************************************************/
import QtQuick 2.12
import QtPositioning 5.12
import QGroundControl 1.0
import "."
import "SimpleMissionInfo.js" as MissionInfo

Item {
    id: me
    property var  plan:     null
    property var  map:      null
    property real topInset: 0
    property real maxAlt:   120             // rally heights are limited like the mission's (code review 10 #13)
    signal nextRequested()
    signal saveRequested()                  // S80 rail "Save" (the wizard's save sheet, bug #41558)

    readonly property var _mission: plan ? plan.missionController : null
    readonly property var _fence:   plan ? plan.geoFenceController : null
    readonly property var _rally:   plan ? plan.rallyPointController : null
    property string tab: "mission"          // mission | fence | rally
    property bool   addMode: true
    property int    rev: 0
    property string rallyRefused: ""        // last refused rally tap (shown in red in the Rally tab)

    onTabChanged: if (typeof planView !== "undefined" && planView.simpleSetEditingLayer) planView.simpleSetEditingLayer(tab)
    onVisibleChanged: if (visible && typeof planView !== "undefined" && planView.simpleSetEditingLayer) planView.simpleSetEditingLayer(tab)

    // Gimbal angle command (205 or 1000): MissionInfo.gimbalCommandFor; S39 turns any 205 left into 1000 before sending
    readonly property int _gimbalCmd: MissionInfo.gimbalCommandFor(plan ? plan.managerVehicle : null)
    // commands the company firmware accepts (MAV_CMD numbers), plain names
    readonly property var commands: [
        { c: 16,   t: qsTr("Waypoint") },        { c: 22,  t: qsTr("Take off") },        { c: 21,  t: qsTr("Land") },
        { c: 20,   t: qsTr("Return home") },     { c: 19,  t: qsTr("Hover for a time") }, { c: 18,  t: qsTr("Circle (turns)") },
        { c: 17,   t: qsTr("Hover until next command") }, { c: 93, t: qsTr("Wait") },     { c: 178, t: qsTr("Change speed") },
        { c: 201,  t: qsTr("Point camera at (ROI)") }, { c: 177, t: qsTr("Jump to item") },  { c: 2000, t: qsTr("Take photo") },
        { c: 206,  t: qsTr("Photos every distance") }, { c: 2500, t: qsTr("Start video") }, { c: 2501, t: qsTr("Stop video") },
        { c: _gimbalCmd, t: qsTr("Gimbal angle") },    { c: 211, t: qsTr("Gripper") },         { c: 183, t: qsTr("Set servo") }
    ]
    function cmdName(item) {
        if (!item) return ""
        if (!item.isSimpleItem) return item.commandName
        for (var i = 0; i < commands.length; i++) if (commands[i].c === item.command) return commands[i].t
        if (item.command === 205 || item.command === 1000) return qsTr("Gimbal angle")     // a plan from a file / older app
        return item.commandName
    }
    // ---------------- S80 rows (Figma v1.2, bug #41558): icon, "Waypoint n", detail on the right
    function cmdIcon(item) {
        if (!item) return "info"
        // same kinds as SimpleMissionInfo.kindOf (an Init Path is a corridor line with a turn radius)
        if (!item.isSimpleItem) return MissionInfo.iconFor(item.corridorPolyline !== undefined && item.turnRadius !== undefined ? "lidar"
                                                         : item.gridAngle !== undefined ? "area" : item.corridorPolyline !== undefined ? "corridor"
                                                         : item.structureHeight !== undefined ? "structure" : "area")
        switch (item.command) {
        case 22: case 84: return "takeoff"
        case 21: return "land"
        case 20: return "home"
        case 178: return "speed"
        case 17: case 18: case 19: case 93: return "clock"
        case 201: return "locate"
        case 177: return "undo"
        case 2000: case 206: return "camera"
        case 2500: case 2501: return "video"
        case 205: case 1000: return "gimbal"
        case 211: return "hook"
        case 183: return "sliders"
        }
        return "pin"
    }
    function _isWaypoint(it) { return !!it && it.isSimpleItem && it.command === 16 }
    // "Waypoint 3": waypoints are numbered on their own, as on the map
    function rowName(item) {
        if (!_isWaypoint(item)) return cmdName(item)
        var n = 0
        for (var i = 0; i < items.length; i++) { if (_isWaypoint(items[i])) n++; if (items[i] === item) break }
        return qsTr("Waypoint %1").arg(n)
    }
    function _p(item, i) { var v = Number(item.missionParam(i)); return isFinite(v) ? v : 0 }
    function _sec(v) { return qsTr("%1 s").arg(Math.round(v * 10) / 10) }
    function rowDetail(item) {
        if (!item || !item.isSimpleItem) return ""
        var alt = item.specifiesCoordinate && item.altitude ? SimpleTheme.vText(Number(item.altitude.rawValue)) : ""
        switch (item.command) {
        case 16: { var hold = _p(item, 1); return hold > 0 ? qsTr("%1 · %2 hold").arg(alt).arg(_sec(hold)) : alt }
        case 22: case 84: return item.altitude ? SimpleTheme.vText(Number(item.altitude.rawValue)) : ""   // take-off height
        case 19: case 93: return _sec(_p(item, 1))
        case 18: return qsTr("%1 turns").arg(_p(item, 1))
        case 178: { var uc = QGroundControl.unitsConversion
                    return _p(item, 2) > 0 ? uc.metersSecondToAppSettingsSpeedUnits(_p(item, 2)).toFixed(1) + " " + uc.appSettingsSpeedUnitsString : "" }
        case 206: return _p(item, 1) > 0 ? SimpleTheme.hText(_p(item, 1)) : qsTr("Off")
        case 177: return qsTr("→ item %1").arg(Math.round(_p(item, 1)))
        }
        return alt
    }

    // ---------------- Undo (bug #41558): adding, deleting a point or command and changing a command, last 20 steps.
    // Values typed in the editor and moves on the map are not undone (they are kept as typed / dragged).
    property var undoStack: []
    function _push(e) { var u = undoStack.slice(0); u.push(e); if (u.length > 20) u.shift(); undoStack = u }
    function _factValues(item) {
        var out = {}
        if (!item || !item.isSimpleItem) return out
        var lists = [item.textFieldFacts, item.comboboxFacts]
        for (var l = 0; l < lists.length; l++) for (var i = 0; lists[l] && i < lists[l].count; i++) { var f = lists[l].get(i); out[f.name] = f.rawValue }
        if (item.altitude) out["\u0001alt"] = item.altitude.rawValue
        return out
    }
    function _restoreFacts(item, vals) {
        if (!item || !item.isSimpleItem || !vals) return
        var lists = [item.textFieldFacts, item.comboboxFacts]
        for (var l = 0; l < lists.length; l++) for (var i = 0; lists[l] && i < lists[l].count; i++) { var f = lists[l].get(i); if (vals[f.name] !== undefined) f.rawValue = vals[f.name] }
        if (item.altitude && vals["\u0001alt"] !== undefined) item.altitude.rawValue = vals["\u0001alt"]
    }
    function undo() {
        if (undoStack.length === 0 || !_mission) return
        var u = undoStack.slice(0), e = u.pop()
        undoStack = u
        var vi = _mission.visualItems
        if (e.type === "add") {
            var i = indexOfItem(e.item)
            if (i > 0) _mission.removeVisualItem(i)
        } else if (e.type === "delete") {
            var at = Math.min(Math.max(1, e.at), vi.count)
            var c = e.coord && MissionInfo.goodCoord(e.coord) ? e.coord : positionFor(at, null)
            if (!c) return
            _mission.insertSimpleMissionItem(c, at, true)
            var it = vi.get(at)
            if (it && it.isSimpleItem) { if (it.command !== e.command) setCommand(it, e.command); _restoreFacts(it, e.values) }
        } else if (e.type === "command") {
            if (indexOfItem(e.item) > 0) { setCommand(e.item, e.command); _restoreFacts(e.item, e.values); select(e.item) }
        }
        rev++
    }
    Connections {       // another plan (open, import, read from the drone) clears the steps
        target: me.plan
        ignoreUnknownSignals: true
        function onCurrentPlanFileChanged() { me.undoStack = [] }
    }
    Connections { target: me._mission; ignoreUnknownSignals: true; function onNewItemsFromVehicle() { me.undoStack = [] } }
    // a new item list (removeAll() for a new plan with a drone connected keeps the plan file; any load) clears the steps
    // too: a "delete" step of the old plan would put its waypoint into the new one (PR #391 review)
    property var _undoList: null
    readonly property var _curList: _mission ? _mission.visualItems : null
    on_CurListChanged: { if (_curList !== _undoList) { _undoList = _curList; undoStack = [] } }

    // mission items (index 0 = the mission settings / home item, not listed)
    readonly property var items: {
        rev
        var out = []
        if (!_mission) return out
        var vi = _mission.visualItems, n = vi.count
        for (var i = 1; i < n; i++) out.push(vi.get(i))
        return out
    }
    readonly property var current: _mission ? _mission.currentPlanViewItem : null
    readonly property real _listMin: SimpleTheme.px(5 * 54 + 16)      // five whole list rows (bug #41526)
    function indexOfItem(it) { var vi = _mission.visualItems; for (var i = 0; i < vi.count; i++) if (vi.get(i) === it) return i; return -1 }
    function select(it) { if (it) _mission.setCurrentPlanViewSeqNum(it.sequenceNumber, true) }
    Connections { target: me._mission; function onVisualItemsChanged() { me.rev++ } }

    // where a new item goes: after the selected item, never before the take-off, before a final Return home / Land
    function insertIndex() {
        var vi = _mission.visualItems, n = vi.count
        var takeoff = 0
        for (var i = 1; i < n; i++) { var t = vi.get(i); if (t && t.isSimpleItem && (t.command === 22 || t.command === 84)) { takeoff = i; break } }
        var cur = current ? indexOfItem(current) : -1
        var at = Math.max(cur + 1, takeoff + 1, 1)
        var last = vi.get(n - 1)
        if (last && last.isSimpleItem && (last.command === 20 || last.command === 21) && at >= n) at = n - 1
        return Math.min(at, n)
    }
    // map tap (forwarded by the wizard)
    function mapClicked(coord) {
        if (tab === "mission" && addMode && _mission) {
            var at = insertIndex()
            _mission.insertSimpleMissionItem(coord, at, true)
            _push({ type: "add", item: _mission.visualItems.get(at) })
            rev++
        } else if (tab === "rally" && _rally) {
            // a return home flies to the nearest rally point: never inside a no-fly or "do not enter" zone (round 4 #5)
            var zm = typeof mainWindow !== "undefined" ? mainWindow.flightZoneManager : null
            var z = zm ? zm.zoneAt(coord) : null
            if (z && (z.zoneClass === 1 || z.noEntry)) {
                rallyRefused = qsTr("Rally point not added: inside a no-fly zone (%1).").arg(z.zoneName)
                return
            }
            rallyRefused = ""
            _rally.addPoint(coord)
        }
    }
    // a real position for an item at index i (code review round 5 #8): its own position, else the nearest flown
    // position before it, else the map centre; copied, never a live reference to another item's coordinate
    function positionFor(i, ownItem) {
        var c = MissionInfo.positionBefore(_mission, i, ownItem)
        if (!c && typeof planView !== "undefined") c = planView.mapCenter()
        return c && MissionInfo.goodCoord(c) ? QtPositioning.coordinate(c.latitude, c.longitude) : null
    }
    function insertAfterCurrent() {
        var at = insertIndex()
        // after a Return home / Wait (lat / lon 0) the new point goes to the last flown position, never to 0 N 0 E
        var cur = current && !current.isSimpleItem && MissionInfo.goodCoord(current.exitCoordinate) ? current.exitCoordinate : null
        var c = cur ? QtPositioning.coordinate(cur.latitude, cur.longitude) : positionFor(at, null)
        if (!c) return
        _mission.insertSimpleMissionItem(c, at, true)
        _push({ type: "add", item: _mission.visualItems.get(at) })
        rev++
    }
    // a command with a position gets one when it replaces a command without (the core takes the hint only then)
    function setCommandByUser(item, cmd) {
        if (!item || item.command === cmd) return
        _push({ type: "command", item: item, command: item.command, values: _factValues(item) })
        setCommand(item, cmd)
    }
    function setCommand(item, cmd) {
        if (!item) return
        if (item.setMapCenterHintForCommandChange) {
            var c = positionFor(indexOfItem(item), item)
            if (c) item.setMapCenterHintForCommandChange(c)
        }
        item.command = cmd
        rev++
    }
    function deleteCurrent() {
        var i = indexOfItem(current)
        if (i <= 0) return
        var it = current
        // a pattern (survey, corridor, ...) is not kept for undo: it is made again with its wizard
        if (it.isSimpleItem) {
            var c = it.specifiesCoordinate && MissionInfo.goodCoord(it.coordinate) ? QtPositioning.coordinate(it.coordinate.latitude, it.coordinate.longitude, it.coordinate.altitude) : null
            _push({ type: "delete", at: i, command: it.command, coord: c, values: _factValues(it) })
        }
        // steps that point at the removed item cannot be undone any more
        undoStack = undoStack.filter(function(e) { return e.item !== it })
        _mission.removeVisualItem(i); rev++
    }
    function mapRect() {
        if (!map) return null
        return { tl: map.toCoordinate(Qt.point(map.width * 0.35, map.height * 0.3), false), br: map.toCoordinate(Qt.point(map.width * 0.6, map.height * 0.6), false) }
    }

    // ---------------- left tools (Figma v1.2 S80: add point, undo, save on one card; bug #41558)
    Rectangle {
        x: SimpleTheme.px(24); y: me.topInset + SimpleTheme.px(36)
        width: tools.width + SimpleTheme.px(16); height: tools.height + SimpleTheme.px(24)
        radius: SimpleTheme.px(16); color: SimpleTheme.surfaceGlass
        MouseArea { anchors.fill: parent }          // taps between the buttons stay off the map
        Column {
            id: tools
            x: SimpleTheme.px(8); y: SimpleTheme.px(12)
            spacing: SimpleTheme.px(4)
            SActionButton {
                visible: me.tab !== "fence"
                text: me.tab === "rally" ? qsTr("Tap map to add") : me.addMode ? qsTr("Adding points") : qsTr("Add point"); icon: "plus"
                fill: me.addMode || me.tab === "rally" ? SimpleTheme.brandGreen : SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.92)
                onClicked: if (me.tab === "mission") me.addMode = !me.addMode
            }
            SActionButton {
                objectName: "editorUndo"
                visible: me.tab === "mission"
                text: qsTr("Undo"); icon: "undo"
                enabled_: me.undoStack.length > 0
                onClicked: me.undo()
            }
            SActionButton {
                objectName: "editorSave"
                text: qsTr("Save"); icon: "folder"
                onClicked: me.saveRequested()
            }
        }
    }

    // ---------------- altitude profile (Figma v1.2 S80): height above home along the route, selected item marked.
    // The ground line of the design is not drawn: the app has no terrain heights (S35 shows none either).
    readonly property var profile: {
        rev
        var out = { pts: [], dist: 0, maxAlt: 0, sel: -1 }
        if (!_mission) return out
        var vi = _mission.visualItems
        var prev = null, d = 0
        var home = vi.count > 0 ? vi.get(0).coordinate : null
        if (home && MissionInfo.goodCoord(home)) { prev = home; out.pts.push({ d: 0, a: 0 }) }
        for (var i = 1; i < vi.count; i++) {
            var it = vi.get(i)
            if (!it) continue
            var c = null, a = NaN, c2 = null
            if (it.isSimpleItem) {
                if (it.command === 20) { c = home; a = 0 }                                   // return home
                else if (it.command === 21) { c = prev; a = 0 }                              // land here
                else if (it.command === 22 || it.command === 84) { c = prev; a = it.altitude ? Number(it.altitude.rawValue) : NaN }
                else if (it.specifiesCoordinate && !it.isStandaloneCoordinate && MissionInfo.goodCoord(it.coordinate)) {
                    c = it.coordinate; a = it.altitude ? Number(it.altitude.rawValue) : NaN
                }
            } else if (MissionInfo.goodCoord(it.coordinate)) {
                c = it.coordinate; a = Number(it.coordinate.altitude)
                if (MissionInfo.goodCoord(it.exitCoordinate)) c2 = it.exitCoordinate
            }
            if (!c || !isFinite(a)) continue
            if (prev) d += prev.distanceTo(c)
            prev = c
            out.pts.push({ d: d, a: a })
            if (it === current) out.sel = out.pts.length - 1
            if (c2) { d += c.distanceTo(c2); prev = c2; out.pts.push({ d: d, a: Number(c2.altitude) }) }
            out.maxAlt = Math.max(out.maxAlt, a)
        }
        out.dist = d
        return out
    }
    Rectangle {
        id: profileCard
        objectName: "editorProfile"
        visible: me.tab === "mission" && me.profile.pts.length > 1
        x: SimpleTheme.px(150)
        width: panel.x - x - SimpleTheme.px(24)
        height: SimpleTheme.px(180)
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(24)
        radius: SimpleTheme.px(16); color: SimpleTheme.surfaceGlass
        MouseArea { anchors.fill: parent }
        readonly property int _batt: SimpleReference.batteries(me._mission)
        Row {
            x: SimpleTheme.px(20); y: SimpleTheme.px(14)
            spacing: SimpleTheme.px(14)
            SText { text: qsTr("Altitude profile"); size: 24; bold: true }
            SText {
                size: 22; color: SimpleTheme.textSecondary; anchors.baseline: parent.children[0].baseline
                text: {
                    var m = me._mission, parts = [qsTr("Route %1").arg(SimpleTheme.longText(m ? m.missionDistance : NaN))]
                    if (m && m.missionTime > 0) parts.push(qsTr("about %1 min").arg(Math.max(1, Math.round(m.missionTime / 60))))
                    if (profileCard._batt === 1) parts.push(qsTr("1 battery"))
                    else if (profileCard._batt > 1) parts.push(qsTr("%1 batteries").arg(profileCard._batt))
                    return parts.join(" · ")
                }
            }
        }
        SText { anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20); y: SimpleTheme.px(18); size: 20; color: SimpleTheme.textTertiary
                text: qsTr("max %1 above home").arg(SimpleTheme.vText(me.profile.maxAlt)) }
        Canvas {
            id: profCanvas
            x: SimpleTheme.px(20); y: SimpleTheme.px(60)
            width: parent.width - SimpleTheme.px(40); height: parent.height - y - SimpleTheme.px(16)
            readonly property var prof: me.profile
            onProfChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                var p = prof.pts
                if (p.length < 2) return
                var maxD = Math.max(1, prof.dist), maxA = Math.max(1, prof.maxAlt) * 1.15
                function px(pt) { return { x: pt.d / maxD * width, y: height - Math.max(0, pt.a) / maxA * height } }
                ctx.strokeStyle = SimpleTheme.withAlpha(SimpleTheme.textTertiary, 0.6)     // home height
                ctx.lineWidth = SimpleTheme.px(2)
                ctx.beginPath(); ctx.moveTo(0, height - 1); ctx.lineTo(width, height - 1); ctx.stroke()
                ctx.strokeStyle = SimpleTheme.warn                                                 // route (map line colour)
                ctx.lineWidth = SimpleTheme.px(3)
                ctx.beginPath()
                for (var i = 0; i < p.length; i++) { var q = px(p[i]); if (i === 0) ctx.moveTo(q.x, q.y); else ctx.lineTo(q.x, q.y) }
                ctx.stroke()
                if (prof.sel >= 0) {
                    var s = px(p[prof.sel])
                    ctx.fillStyle = SimpleTheme.info
                    ctx.beginPath(); ctx.arc(s.x, s.y, SimpleTheme.px(8), 0, 2 * Math.PI); ctx.fill()
                }
            }
        }
    }

    // ---------------- right panel
    SPanel {
        id: panel
        closable: false
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(24)
        y: me.topInset + SimpleTheme.px(24)
        width: SimpleTheme.px(640)
        height: parent.height - y - SimpleTheme.px(24)

        Column {
            id: pcol
            x: SimpleTheme.px(20); y: SimpleTheme.px(20); width: parent.width - SimpleTheme.px(40)
            spacing: SimpleTheme.px(12)
            SSegmented {
                designWidth: 570
                model: [qsTr("Mission (%1)").arg(me.items.length), qsTr("Fence"), qsTr("Rally points")]
                currentIndex: me.tab === "fence" ? 1 : me.tab === "rally" ? 2 : 0
                onActivated: me.tab = index === 1 ? "fence" : index === 2 ? "rally" : "mission"
            }

            // ======== Mission
            Rectangle {
                visible: me.tab === "mission"
                width: pcol.width; height: Math.max(me._listMin, panel.height - SimpleTheme.px(290) - (editor.visible ? editor.height : 0))
                radius: SimpleTheme.px(16); color: SimpleTheme.surfaceRaised
                ListView {
                    id: list
                    anchors.fill: parent; anchors.margins: SimpleTheme.px(8)
                    clip: true
                    model: me.items
                    // the selected row is scrolled into view whole (bug #41526)
                    function _showCurrent() { var i = me.items.indexOf(me.current); if (i >= 0) positionViewAtIndex(i, ListView.Contain) }
                    onHeightChanged: Qt.callLater(_showCurrent)
                    Connections { target: me; function onCurrentChanged() { Qt.callLater(list._showCurrent) } }
                    delegate: Rectangle {
                        width: ListView.view.width; height: SimpleTheme.px(54); radius: SimpleTheme.px(8)
                        color: modelData === me.current ? SimpleTheme.accentTint : "transparent"
                        border.width: modelData === me.current ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.brandGreen
                        // the drone's item number (sequence number): a pattern takes many numbers, so it differs from the
                        // row count after one, and "Jump to item" uses this number (code review round 4 #6)
                        SText { x: SimpleTheme.px(12); anchors.verticalCenter: parent.verticalCenter; width: SimpleTheme.px(76); size: 22; color: SimpleTheme.textSecondary
                                fitMin: 0.7
                                text: modelData.isSimpleItem || modelData.lastSequenceNumber === undefined || modelData.lastSequenceNumber <= modelData.sequenceNumber
                                      ? modelData.sequenceNumber : modelData.sequenceNumber + "–" + modelData.lastSequenceNumber }
                        SIcon { x: SimpleTheme.px(92); anchors.verticalCenter: parent.verticalCenter; name: me.cmdIcon(modelData); size: 30 }
                        SText { x: SimpleTheme.px(136); anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight
                                width: parent.width - x - detailText.implicitWidth - SimpleTheme.px(28)
                                text: me.rowName(modelData); size: 24; medium: modelData === me.current }
                        SText { id: detailText; anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(14); anchors.verticalCenter: parent.verticalCenter; size: 22; color: SimpleTheme.textSecondary
                                text: (me.rev, me.rowDetail(modelData)) }
                        MouseArea { anchors.fill: parent; onClicked: me.select(modelData) }
                    }
                }
            }
            // editor of the selected item
            Rectangle {
                id: editor
                visible: me.tab === "mission" && !!me.current && me.indexOfItem(me.current) > 0
                // the list keeps at least five rows (it showed 4.5 with the selected row cut, bug #41526); the editor scrolls
                width: pcol.width; height: visible ? Math.max(SimpleTheme.px(160), Math.min(edCol.height + SimpleTheme.px(32), panel.height - SimpleTheme.px(290) - me._listMin)) : 0
                radius: SimpleTheme.px(16); color: SimpleTheme.surfaceRaised
                readonly property var it: me.current
                Flickable {
                  anchors.fill: parent
                  clip: true
                  contentHeight: edCol.height + SimpleTheme.px(32)
                  Column {
                    id: edCol
                    x: SimpleTheme.px(20); y: SimpleTheme.px(16); width: editor.width - SimpleTheme.px(40)
                    spacing: SimpleTheme.px(10)
                    Item {
                        width: parent.width; height: SimpleTheme.px(64)
                        SText { anchors.verticalCenter: parent.verticalCenter; size: 26; bold: true
                                text: editor.it ? qsTr("Item %1 · %2").arg(editor.it.sequenceNumber).arg(me.rowName(editor.it)) : "" }
                        Row {
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            spacing: SimpleTheme.px(8)
                            SRoundIconButton { icon: "plus"; onClicked: me.insertAfterCurrent() }
                            SRoundIconButton { icon: "trash"; onClicked: me.deleteCurrent() }
                        }
                    }
                    // command
                    Item {
                        visible: !!editor.it && editor.it.isSimpleItem
                        width: parent.width; height: SimpleTheme.px(80)
                        SText { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Command"); size: 22; color: SimpleTheme.textSecondary }
                        SComboBox {
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            designWidth: 380
                            model: me.commands.map(function(c) { return c.t })
                            currentIndex: { if (!editor.it) return -1; var c = editor.it.command === 205 ? me._gimbalCmd : editor.it.command; for (var i = 0; i < me.commands.length; i++) if (me.commands[i].c === c) return i; return -1 }
                            displayText: editor.it ? me.cmdName(editor.it) : ""
                            onActivated: me.setCommandByUser(editor.it, me.commands[index].c)
                        }
                    }
                    // altitude (above home)
                    Item {
                        visible: !!editor.it && editor.it.isSimpleItem && (editor.it.specifiesCoordinate || editor.it.specifiesAltitudeOnly) && !!editor.it.altitude
                        width: parent.width; height: altF.height + SimpleTheme.px(8)
                        Column { anchors.verticalCenter: parent.verticalCenter
                                 SText { text: qsTr("Altitude"); size: 22; color: SimpleTheme.textSecondary }
                                 SText { text: qsTr("above home"); size: 18; color: SimpleTheme.textTertiary } }
                        SFactField { id: altF; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; designWidth: 380
                                     fact: editor.it && editor.it.isSimpleItem ? editor.it.altitude : null; step: 5; decimals: 0 }
                    }
                    // command parameters (from the item's command definition)
                    Repeater {
                        model: editor.it && editor.it.isSimpleItem ? editor.it.comboboxFacts : null
                        Item {
                            width: edCol.width; height: Math.max(SimpleTheme.px(80), cf.height + SimpleTheme.px(8))
                            SText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - cf.width - SimpleTheme.px(10); text: object.name; size: 22; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap }
                            SFactField { id: cf; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; designWidth: 380; fact: object }
                        }
                    }
                    Repeater {
                        model: editor.it && editor.it.isSimpleItem ? editor.it.textFieldFacts : null
                        Item {
                            width: edCol.width; height: Math.max(SimpleTheme.px(80), tf.height + SimpleTheme.px(8))
                            SText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - tf.width - SimpleTheme.px(10); text: object.name; size: 22; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap }
                            SFactField { id: tf; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; designWidth: 380; fact: object }
                        }
                    }
                    SText { visible: !!editor.it && editor.it.isSimpleItem && editor.it.command === 177; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                            text: qsTr("Item number = the number on the left of the list (the drone's numbering; a pattern uses several numbers).") }
                    SText { visible: !!editor.it && !editor.it.isSimpleItem; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                            text: qsTr("A pattern made with the mission wizards. Change its area or settings there; here it can be deleted.") }
                  }
                }
            }

            // ======== Fence
            Column {
                visible: me.tab === "fence"
                width: pcol.width
                spacing: SimpleTheme.px(10)
                SText { width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                        text: qsTr("Inclusion: the drone stays inside. Exclusion: the drone stays out. Drag the corners on the map. My zones (Map & flight zones) are added when the mission is sent.") }
                Row {
                    spacing: SimpleTheme.px(10)
                    SButton { designHeight: 64; textSize: 22; icon: "plus"; text: qsTr("Polygon")
                              onClicked: { var r = me.mapRect(); if (r) me._fence.addInclusionPolygon(r.tl, r.br) } }
                    SButton { designHeight: 64; textSize: 22; icon: "plus"; text: qsTr("Circle")
                              onClicked: { var r = me.mapRect(); if (r) me._fence.addInclusionCircle(r.tl, r.br) } }
                }
                Repeater {
                    model: me._fence ? me._fence.polygons : null
                    Rectangle {
                        width: pcol.width; height: SimpleTheme.px(80); radius: SimpleTheme.px(12); color: SimpleTheme.surfaceRaised
                        SText { x: SimpleTheme.px(18); anchors.verticalCenter: parent.verticalCenter; size: 22; width: pcol.width - SimpleTheme.px(360); elide: Text.ElideRight
                                text: object ? qsTr("Polygon %1 · %2 corners").arg(index + 1).arg(object.count) : "" }
                        Row {
                            anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(12); anchors.verticalCenter: parent.verticalCenter
                            spacing: SimpleTheme.px(8)
                            SSegmented { designWidth: 250; model: [qsTr("Inclusion"), qsTr("Exclusion")]; currentIndex: object.inclusion ? 0 : 1
                                         onActivated: object.inclusion = index === 0 }
                            SRoundIconButton { icon: "trash"; onClicked: me._fence.deletePolygon(index) }
                        }
                    }
                }
                Repeater {
                    model: me._fence ? me._fence.circles : null
                    Rectangle {
                        width: pcol.width; height: SimpleTheme.px(80); radius: SimpleTheme.px(12); color: SimpleTheme.surfaceRaised
                        SText { x: SimpleTheme.px(18); anchors.verticalCenter: parent.verticalCenter; size: 22; width: pcol.width - SimpleTheme.px(360); elide: Text.ElideRight
                                // the circle list is replaced on a plan load / read: a row may run once more without its object
                                text: object ? qsTr("Circle %1 · %2").arg(index + 1).arg(SimpleTheme.hText(Number(object.radius.rawValue))) : "" }
                        Row {
                            anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(12); anchors.verticalCenter: parent.verticalCenter
                            spacing: SimpleTheme.px(8)
                            SSegmented { designWidth: 250; model: [qsTr("Inclusion"), qsTr("Exclusion")]; currentIndex: object.inclusion ? 0 : 1
                                         onActivated: object.inclusion = index === 0 }
                            SRoundIconButton { icon: "trash"; onClicked: me._fence.deleteCircle(index) }
                        }
                    }
                }
                SText { visible: me._fence && me._fence.polygons.count === 0 && me._fence.circles.count === 0; size: 22; color: SimpleTheme.textTertiary
                        text: qsTr("No fence in this mission.") }
            }

            // ======== Rally points
            Column {
                visible: me.tab === "rally"
                width: pcol.width
                spacing: SimpleTheme.px(10)
                SText { width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                        text: qsTr("Safe places to return to instead of home. Tap the map to add one; drag it on the map to move it.") }
                Repeater {
                    model: me._rally ? me._rally.points : null
                    Rectangle {
                        // a point dragged into a no-fly / "do not enter" zone is marked red (S39 blocks the send, round 4 #5)
                        readonly property bool _bad: {
                            var zm = typeof mainWindow !== "undefined" ? mainWindow.flightZoneManager : null
                            if (!zm || !object || !object.coordinate.isValid) return false
                            var z = zm.zoneAt(object.coordinate)
                            return z.zoneClass === 1 || !!z.noEntry
                        }
                        // height above home the drone climbs to on a return to this point (code review 10 #13: no screen
                        // showed or limited it; a file could bring a rally point at 200 m)
                        readonly property real _altM: object && object.coordinate.isValid ? object.coordinate.altitude : NaN
                        readonly property bool _high: isFinite(_altM) && _altM > me.maxAlt
                        width: pcol.width; height: SimpleTheme.px(150); radius: SimpleTheme.px(12)
                        color: _bad || _high ? SimpleTheme.tint(SimpleTheme.danger) : SimpleTheme.surfaceRaised
                        border.width: _bad || _high ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.danger
                        SText { anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(18); y: SimpleTheme.px(16); size: 22
                                anchors.right: delRally.left; anchors.rightMargin: SimpleTheme.px(12); elide: Text.ElideRight
                                text: parent._bad ? qsTr("Point %1 · in a no-fly zone").arg(index + 1)
                                                  : !object ? "" : qsTr("Point %1 · %2, %3").arg(index + 1).arg(object.coordinate.latitude.toFixed(5)).arg(object.coordinate.longitude.toFixed(5)) }
                        SRoundIconButton { id: delRally; anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(12); y: SimpleTheme.px(6)
                                           icon: "trash"; onClicked: me._rally.removePoint(object) }
                        SText { anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(18); anchors.verticalCenter: rallyAlt.verticalCenter; size: 22
                                color: parent._high ? SimpleTheme.textDanger : SimpleTheme.textSecondary
                                text: parent._high ? qsTr("Height · above the limit %1").arg(SimpleTheme.vText(me.maxAlt)) : qsTr("Height") }
                        SStepper {
                            id: rallyAlt
                            anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(12); anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(8)
                            readonly property var _rp: object
                            // the real height, not rounded: 4.6 m must not look like the 5 m minimum (high re-run H11)
                            value: isFinite(parent._altM) ? SimpleTheme.toV(parent._altM) : 0
                            step: SimpleTheme.vStep(5); snapToStep: true
                            from: Math.ceil(SimpleTheme.toV(5)); to: Math.max(from, Math.floor(SimpleTheme.toV(me.maxAlt)))
                            unit: SimpleTheme.vUnit()
                            onEdited: {
                                if (!_rp) return
                                var c = _rp.coordinate      // copy: the property is a live reference
                                _rp.coordinate = QtPositioning.coordinate(c.latitude, c.longitude, Math.min(me.maxAlt, SimpleTheme.fromV(value)))
                            }
                        }
                    }
                }
                SText { visible: me._rally && me._rally.points.count === 0; size: 22; color: SimpleTheme.textTertiary; text: qsTr("No rally points.") }
                SText { visible: me.rallyRefused !== ""; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger
                        text: me.rallyRefused }
            }
        }
        SButton {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: SimpleTheme.px(20)
            kind: "primary"; text: qsTr("Check & send"); objectName: "editorNext"
            onClicked: me.nextRequested()
        }
    }
}

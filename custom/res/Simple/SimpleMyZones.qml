/****************************************************************************
 * AQGC Simple UI — S32 My flight zones (Settings › Map & flight zones › My zones)
 *
 * Decision 2026-11-15: each zone is "Do not enter" (blocks take-off / plan sending in the app checks and goes to the
 * drone as an ArduPilot exclusion fence) or "Warn only" (app warning). Zones are stored by FlightZoneManager
 * (<GeoZone>/MyZones/my-zones.geojson) and shown on every map with the official zones. Editing is locked while the
 * motors run (Figma G-01b rule).
 ****************************************************************************/
import QtQuick 2.12
import QtQuick.Controls 2.4
import QtLocation 5.3
import QtPositioning 5.3
import QGroundControl 1.0
import QGroundControl.FlightMap 1.0
import QGroundControl.FactSystem 1.0
import "."

Rectangle {
    id: mz
    color: SimpleTheme.bgBase
    property var vs: null
    signal closeRequested()

    readonly property var  _mgr:    mainWindow.flightZoneManager
    readonly property bool _locked: !!vs && !!vs.vehicle && vs.vehicle.armed
    // My zones not confirmed (file missing or unreadable, or the drone's fence has My-zone polygons the list lacks):
    // no edits until Repair, a save would make the shown list the confirmed one (code review 10 high re-run H1)
    readonly property bool _unconfirmed: _mgr.myZonesReadError
    property var    zones:   []          // FlightZoneManager.myZoneList (as last loaded)
    property int    editIndex: -2        // -2 list, -1 new zone, >= 0 editing zones[editIndex]
    readonly property bool editing: editIndex > -2

    // zone being edited
    property var    corners: []
    property string zName:   ""
    property bool   zNoEntry: true
    property real   zFloor:  0
    property real   zCeiling: 120
    property real   zWarn:   30

    MouseArea { anchors.fill: parent }   // keep taps off the pages below
    Component.onCompleted: { _mgr.refreshMyZones(); zones = _mgr.myZoneList }

    // ---- drone fence (5b): "do not enter" zones go to the ArduPilot fence as exclusion polygons
    readonly property int  _noEntryCount: { var n = 0; for (var i = 0; i < zones.length; i++) if (zones[i].noEntry) n++; return n }
    // and only after the connect sequence has read the drone's mission, fence and rally points: before that the fence
    // here is empty and the upload would replace the drone's whole fence (code review round 5 #9)
    readonly property bool _planRead: !!vs && !!vs.vehicle && vs.vehicle.initialConnectComplete
    readonly property bool _canUpload: !!vs && vs.connected && !vs.armed && vs.paramsReady && _planRead
    readonly property var  _plan:  globals.planMasterControllerFlyView
    readonly property var  _fence: _plan ? _plan.geoFenceController : null
    property bool confirmUpload: false
    property string uploadState: ""      // "" | "sending" | "done" | "busy" | "failed" | "readError" | "fenceUnread" | "reading" | "readOk"
    // FactPanelController binds to the vehicle when created: only once the parameters are ready
    SFactLoader { id: fpc; vehicle: mz.vs && mz.vs.connected ? mz.vs.vehicle : null }      // rebuilt for another drone (round 5 cut V18)
    function _fact(name) { return fpc.item && fpc.item.parameterExists(-1, name) ? fpc.item.getParameterFact(-1, name, false) : null }
    readonly property var  _fEnable: _fact("FENCE_ENABLE")
    readonly property var  _fType:   _fact("FENCE_TYPE")
    readonly property var  _fAction: _fact("FENCE_ACTION")
    readonly property bool _polygonOn: !!_fEnable && !!_fType && _fEnable.rawValue > 0 && (_fType.rawValue & 4) !== 0
    // FENCE_ENABLE is only the ground state: an RC "Fence Enable" switch (RCn_OPTION 11) or FENCE_AUTOENABLE turns the
    // fence on in flight. Such a drone keeps its fence types and its switch; the upload only adds the polygon type
    // (code review round 5, cut V17; user 2026-12-07: "add polygon, keep switch"). Same rule as S39 _fenceCanTurnOn.
    function _fenceSwitched() {
        var f = fpc.item
        if (!f) return false
        if (f.parameterExists(-1, "FENCE_AUTOENABLE") && Number(f.getParameterFact(-1, "FENCE_AUTOENABLE", false).rawValue) !== 0) return true
        for (var n = 1; n <= 16; n++) {
            var o = "RC" + n + "_OPTION"
            if (f.parameterExists(-1, o) && Number(f.getParameterFact(-1, o, false).rawValue) === 11) return true
        }
        return false
    }
    readonly property bool _bySwitch: !!_fEnable && Number(_fEnable.rawValue) === 0 && _fenceSwitched()
    readonly property bool _polygonSwitched: _bySwitch && !!_fType && (_fType.rawValue & 4) !== 0
    function actionText(a) {
        return a === 0 ? qsTr("only reports the breach") : a === 2 ? qsTr("lands") : a === 4 ? qsTr("brakes, or lands")
             : (a === 3 || a === 5) ? qsTr("returns on its own path, or lands") : qsTr("returns home, or lands")
    }
    function upload() {
        confirmUpload = false
        // nothing changes on the drone unless the fence can be sent now (e.g. not while it is still being loaded)
        if (!_canUpload || !_fence || _fence.syncInProgress) { uploadState = "busy"; return }
        // the file of My zones cannot be read: nothing is changed on the drone (code review 10 #12)
        // read again now: the flag is from when the page opened, and the parameters below change the drone at once
        // (code review 10 high-2, nit)
        _mgr.refreshMyZones()
        if (_mgr.myZonesReadError) { uploadState = "readError"; return }
        // the drone's fence was not read: nothing changes on the drone, not even its fence parameters below
        // (code review 10 high re-run 2: FENCE_ENABLE / FENCE_TYPE were written before the upload was refused)
        if (!_fence.lastLoadSucceeded()) { uploadState = "fenceUnread"; return }
        // fence off before: turn on the polygon fence only (FENCE_TYPE 7 would also turn on the circle and the
        // altitude fence); fence already on: add the polygon to what is there
        if (_bySwitch) {
            if (_fType && (_fType.rawValue & 4) === 0) _fType.rawValue = _fType.rawValue | 4
        } else if (_fEnable && _fEnable.rawValue === 0) {
            if (_fType) _fType.rawValue = 4
            _fEnable.rawValue = 1
        } else if (_fType && (_fType.rawValue & 4) === 0) {
            _fType.rawValue = _fType.rawValue | 4
        }
        var r = _mgr.uploadMyZonesFence(_fence)
        uploadState = r >= 0 ? "sending" : r === -3 ? "readError" : r === -4 ? "fenceUnread" : "busy"
        if (uploadState === "sending") uploadTimeout.restart()
    }
    Timer { id: uploadTimeout; interval: 20000; onTriggered: if (mz.uploadState === "sending") mz.uploadState = "failed" }
    // "Uploaded" only when the drone accepted the fence (code review round 5 #10: the end of syncInProgress is not success)
    Connections {
        target: mz._fence
        function onFenceSendComplete(error) { if (mz.uploadState === "sending") { uploadTimeout.stop(); mz.uploadState = error ? "failed" : "done" } }
        // "Read the drone's fence again": say how the read ended
        function onSyncInProgressChanged() { if (mz.uploadState === "reading" && !mz._fence.syncInProgress) mz.uploadState = mz._fence.lastLoadSucceeded() ? "readOk" : "fenceUnread" }
    }
    function readFenceAgain() {
        uploadState = "reading"
        _fence.loadFromVehicle()
        if (!_fence.syncInProgress) uploadState = "fenceUnread"      // not started (busy): still not read
    }
    // the list shown follows the manager (a reload can confirm or change it while the page is open); not while a zone
    // is edited. Save / delete start from the manager's list, never from a list shown earlier (code review 10 high
    // re-run 2: a stale list marked zones of the drone's fence as removed by the pilot)
    Connections {
        target: mz._mgr
        function onMyZonesChanged() { if (!mz.editing) mz.zones = mz._mgr.myZoneList }
    }
    property var _editOrig: null         // the zone being edited, as it was when the edit started
    function _samePath(a, b) {
        if (!a || !b || a.length !== b.length) return false
        for (var i = 0; i < a.length; i++)
            if (Math.abs(a[i].latitude - b[i].latitude) > 1e-9 || Math.abs(a[i].longitude - b[i].longitude) > 1e-9) return false
        return true
    }
    function _indexOf(list, z) {
        for (var i = 0; i < list.length; i++)
            if (list[i].name === z.name && list[i].noEntry === z.noEntry && _samePath(list[i].path, z.path)) return i
        return -1
    }
    // corners that differ (three taps without moving the map give three equal corners: not a zone)
    function _distinct(c) {
        var n = 0
        for (var i = 0; i < c.length; i++) {
            var dup = false
            for (var j = 0; j < i && !dup; j++) dup = c[j].latitude === c[i].latitude && c[j].longitude === c[i].longitude
            if (!dup) n++
        }
        return n
    }

    function startEdit(i) {
        editIndex = i
        var z = i >= 0 ? zones[i] : null
        _editOrig = z
        corners  = z ? z.path.slice() : []
        zName    = z ? z.name : qsTr("My zone %1").arg(zones.length + 1)
        zNoEntry = z ? z.noEntry : true
        zFloor   = z ? z.floor : 0
        zCeiling = z ? z.ceiling : 120
        zWarn    = z ? z.warnDistance : 30
        if (z && z.path.length > 0) map.center = z.path[0]
    }
    function save() {
        var list = _mgr.myZoneList.slice()
        var z = { name: nameField.currentText.trim() !== "" ? nameField.currentText.trim() : zName,
                  noEntry: zNoEntry, floor: zFloor, ceiling: zCeiling, warnDistance: zWarn, path: corners }
        var at = _editOrig ? _indexOf(list, _editOrig) : -1
        if (at >= 0) list[at] = z; else list.push(z)
        saveFailed = !_mgr.saveMyZones(list)
        if (!saveFailed) { zones = _mgr.myZoneList; editIndex = -2 }
    }
    function remove(i) {
        var list = _mgr.myZoneList.slice()
        var at = _indexOf(list, zones[i])
        if (at < 0) { zones = _mgr.myZoneList; return }     // the list changed: show it again, nothing removed
        list.splice(at, 1)
        saveFailed = !_mgr.saveMyZones(list)
        if (!saveFailed) zones = _mgr.myZoneList
    }
    // not saved: no save folder, or the file there cannot be read (it is not overwritten with the list shown;
    // code review 10 high, nit)
    property bool saveFailed: false
    property int  repairResult: -2      // S32 Repair: -2 not run, -1 failed, else zones taken back from the drone's fence
    onEditIndexChanged: { saveFailed = false; if (editIndex === -2) { _editOrig = null; zones = _mgr.myZoneList } }
    // a corner is a copy: map.center (and any QGeoCoordinate property) read in QML is a live reference that follows
    // the map, so every corner added with "Add corner" moved to the new centre (code review round 6 #5)
    function _copy(c) { return QtPositioning.coordinate(c.latitude, c.longitude) }
    function addCorner(c) { if (!c || !c.isValid) return; var a = corners.slice(); a.push(_copy(c)); corners = a }
    function moveCorner(i, c) { if (!c || !c.isValid) return; var a = corners.slice(); a[i] = _copy(c); corners = a }
    // area in hectares (flat approximation, fine for zone sizes)
    function areaHa(path) {
        if (path.length < 3) return 0
        var lat0 = path[0].latitude, k = Math.cos(lat0 * Math.PI / 180) * 111320, s = 0
        for (var i = 0; i < path.length; i++) {
            var a = path[i], b = path[(i + 1) % path.length]
            s += (a.longitude * k) * (b.latitude * 111320) - (b.longitude * k) * (a.latitude * 111320)
        }
        return Math.abs(s) / 2 / 10000
    }

    FlightMap {
        id: map
        anchors.fill: parent
        mapName: "SimpleMyZones"
        allowGCSLocationCenter: true
        allowVehicleLocationCenter: true
        Component.onCompleted: {
            if (QGroundControl.flightMapPosition && QGroundControl.flightMapPosition.isValid) center = QGroundControl.flightMapPosition
            zoomLevel = Math.max(QGroundControl.flightMapZoom, 15)
        }
        MouseArea {
            anchors.fill: parent
            enabled: mz.editing && !mz._locked
            onClicked: mz.addCorner(map.toCoordinate(Qt.point(mouse.x, mouse.y), false))
        }
        // the zone being drawn
        MapPolygon {
            visible: mz.editing && mz.corners.length >= 3
            path: mz.corners
            color: SimpleTheme.withAlpha(mz.zNoEntry ? SimpleTheme.danger : SimpleTheme.warn, 0.3)
            border.width: SimpleTheme.px(3); border.color: SimpleTheme.textPrimary
        }
        MapPolyline {
            visible: mz.editing && mz.corners.length === 2
            path: mz.corners
            line.width: SimpleTheme.px(3); line.color: SimpleTheme.textPrimary
        }
        MapItemView {
            model: mz.editing ? mz.corners.length : 0
            delegate: MapQuickItem {
                coordinate: index < mz.corners.length ? mz.corners[index] : QtPositioning.coordinate()
                anchorPoint.x: handle.width / 2; anchorPoint.y: handle.height / 2
                z: 1000
                sourceItem: Rectangle {
                    id: handle
                    width: SimpleTheme.px(40); height: width; radius: width / 2
                    color: SimpleTheme.textPrimary; border.width: SimpleTheme.px(5); border.color: SimpleTheme.danger
                    MouseArea {      // drag a corner
                        anchors.fill: parent; anchors.margins: -SimpleTheme.px(12)
                        enabled: !mz._locked
                        preventStealing: true
                        onPositionChanged: {
                            var p = mapToItem(map, mouse.x, mouse.y)
                            mz.moveCorner(index, map.toCoordinate(Qt.point(p.x, p.y), false))
                        }
                    }
                }
            }
        }
        MapQuickItem {
            visible: mz.editing && mz.corners.length >= 3
            coordinate: {
                var la = 0, lo = 0, n = mz.corners.length
                for (var i = 0; i < n; i++) { la += mz.corners[i].latitude; lo += mz.corners[i].longitude }
                return n > 0 ? QtPositioning.coordinate(la / n, lo / n) : QtPositioning.coordinate()
            }
            anchorPoint.x: areaLabel.width / 2; anchorPoint.y: areaLabel.height / 2
            sourceItem: Rectangle {
                id: areaLabel
                width: areaText.implicitWidth + SimpleTheme.px(24); height: SimpleTheme.px(40); radius: SimpleTheme.px(8)
                color: SimpleTheme.withAlpha(SimpleTheme.bgBase, 0.8)
                SText { id: areaText; anchors.centerIn: parent; size: 22
                        text: (nameField.currentText !== "" ? nameField.currentText : mz.zName) + " · " + mz.areaHa(mz.corners).toFixed(1) + " ha" }
            }
        }
    }

    // ---------------------------------------------------------------- header
    Rectangle {
        id: header
        width: parent.width; height: SimpleTheme.px(104)
        color: SimpleTheme.surfaceGlass
        MouseArea { anchors.fill: parent }
        Row {
            anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
            spacing: SimpleTheme.px(20)
            SButton { designHeight: 80; icon: "back"; text: qsTr("Settings"); textSize: 26
                      onClicked: if (mz.editing) mz.editIndex = -2; else mz.closeRequested() }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                SText { text: mz.editIndex === -1 ? qsTr("New flight zone") : mz.editing ? qsTr("Edit flight zone") : qsTr("My flight zones"); size: 34; bold: true }
                SText { text: qsTr("Map & flight zones › My zones"); size: 22; color: SimpleTheme.textSecondary }
            }
        }
    }

    // ---------------------------------------------------------------- drawing tools (left)
    Rectangle {
        visible: mz.editing
        x: SimpleTheme.px(24); y: header.height + SimpleTheme.px(24)
        width: SimpleTheme.px(144); height: tools.height + SimpleTheme.px(32)
        radius: SimpleTheme.px(16); color: SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.92)
        Column {
            id: tools
            anchors.horizontalCenter: parent.horizontalCenter; y: SimpleTheme.px(16)
            spacing: SimpleTheme.px(16)
            Repeater {
                model: [["plus", qsTr("Add corner"), 0], ["undo", qsTr("Undo"), 1], ["trash", qsTr("Clear"), 2]]
                Column {
                    spacing: SimpleTheme.px(6)
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: SimpleTheme.px(80); height: width; radius: width / 2
                        color: modelData[2] === 0 ? SimpleTheme.accentTint : SimpleTheme.surfaceControl     // v1.2 selected tool
                        border.width: modelData[2] === 0 ? SimpleTheme.px(2) : 0; border.color: SimpleTheme.brandGreen
                        opacity: mz._locked || (modelData[2] > 0 && mz.corners.length === 0) ? 0.4 : 1
                        SIcon { anchors.centerIn: parent; name: modelData[0]; size: 40 }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !mz._locked
                            onClicked: {
                                if (modelData[2] === 0) mz.addCorner(QtPositioning.coordinate(map.center.latitude, map.center.longitude))
                                else if (modelData[2] === 1) { var a = mz.corners.slice(); a.pop(); mz.corners = a }
                                else mz.corners = []
                            }
                        }
                    }
                    SText { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[1]; size: 22 }
                }
            }
        }
    }
    // hint (bottom left)
    Rectangle {
        visible: mz.editing
        x: SimpleTheme.px(24); anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(24)
        width: hint.implicitWidth + SimpleTheme.px(80); height: SimpleTheme.px(56); radius: SimpleTheme.px(12)
        color: SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.92)
        SIcon { x: SimpleTheme.px(18); anchors.verticalCenter: parent.verticalCenter; name: "info"; size: 28; color: SimpleTheme.textSecondary }
        SText { id: hint; x: SimpleTheme.px(58); anchors.verticalCenter: parent.verticalCenter; size: 22; color: SimpleTheme.textSecondary
                text: mz._locked ? qsTr("Locked while the motors are running.")
                                 : qsTr("Tap the map to add corners, drag a corner to move it. Official zones cannot be edited.") }
    }

    // ---------------------------------------------------------------- right panel
    Rectangle {
        id: panel
        anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(24)
        anchors.top: header.bottom; anchors.topMargin: SimpleTheme.px(24)
        anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(24)
        width: SimpleTheme.px(600)
        radius: SimpleTheme.px(16)
        color: SimpleTheme.withAlpha(SimpleTheme.surfaceGlass, 0.98)
        border.width: SimpleTheme.px(1); border.color: SimpleTheme.line
        MouseArea { anchors.fill: parent }

        // ---- list of my zones (scrolls: 5 or more zones pushed the fence buttons off the panel, bug #36953)
        Flickable {
            id: listFlick
            visible: !mz.editing
            anchors.fill: parent; anchors.margins: SimpleTheme.px(28)
            contentHeight: listCol.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollIndicator.vertical: ScrollIndicator { }
            Column {
                id: listCol
                width: listFlick.width
                spacing: SimpleTheme.px(14)
                SText { text: qsTr("%1 zones you drew").arg(mz.zones.length); size: 30; bold: true }
                SText { visible: mz.zones.length === 0; width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
                        text: qsTr("Draw a zone the drone must not enter (for example a building or a crowd area) or a zone to be warned about.") }
                Repeater {
                    model: mz.zones
                    Rectangle {
                        width: parent.width; height: SimpleTheme.px(104); radius: SimpleTheme.px(16)
                        color: SimpleTheme.surfaceRaised
                        property bool confirmDel: false
                        Rectangle { x: SimpleTheme.px(18); anchors.verticalCenter: parent.verticalCenter; width: SimpleTheme.px(14); height: SimpleTheme.px(56); radius: SimpleTheme.px(4)
                                    color: modelData.noEntry ? SimpleTheme.danger : SimpleTheme.warn }
                        Column {
                            x: SimpleTheme.px(48); anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - SimpleTheme.px(48) - btns.width - SimpleTheme.px(24)
                            SText { text: modelData.name; size: 26; medium: true; width: parent.width; elide: Text.ElideRight }
                            SText { size: 22; color: SimpleTheme.textSecondary; width: parent.width; elide: Text.ElideRight
                                    text: (modelData.noEntry ? qsTr("Do not enter") : qsTr("Warn only")) + " · " + qsTr("%1–%2 m above home").arg(Math.round(modelData.floor)).arg(Math.round(modelData.ceiling)) }
                        }
                        Row {
                            id: btns
                            anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
                            spacing: SimpleTheme.px(10)
                            SButton { visible: !parent.parent.confirmDel; designHeight: 72; textSize: 24; text: qsTr("Edit"); enabled_: !mz._locked && !mz._unconfirmed; onClicked: mz.startEdit(index) }
                            SButton { visible: !parent.parent.confirmDel; designHeight: 72; textSize: 24; kind: "danger"; icon: "trash"; text: ""; enabled_: !mz._locked && !mz._unconfirmed; onClicked: parent.parent.confirmDel = true }
                            SButton { visible: parent.parent.confirmDel; designHeight: 72; textSize: 24; text: qsTr("Keep"); onClicked: parent.parent.confirmDel = false }
                            SButton { visible: parent.parent.confirmDel; designHeight: 72; textSize: 24; kind: "danger"; text: qsTr("Delete"); enabled_: !mz._locked && !mz._unconfirmed; onClicked: mz.remove(index) }
                        }
                    }
                }
                SButton { kind: "primary"; icon: "plus"; text: qsTr("New zone"); enabled_: !mz._locked && !mz._unconfirmed; onClicked: mz.startEdit(-1) }

                // ---- drone fence
                Rectangle { width: parent.width; height: SimpleTheme.px(1); color: SimpleTheme.line }
                SText { text: qsTr("DRONE FENCE"); size: 24; medium: true; color: SimpleTheme.textTertiary }
                SText {
                    width: parent.width; wrapMode: Text.WordWrap; size: 24
                    color: mz._canUpload ? SimpleTheme.textPrimary : SimpleTheme.textSecondary
                    text: !mz.vs || !mz.vs.connected ? qsTr("Connect the drone to upload the 'do not enter' zones to its fence.")
                        : mz.vs.armed ? qsTr("The fence can be uploaded only on the ground with the motors off.")
                        : !mz._planRead ? qsTr("Reading the drone's mission and fence… The upload is possible when it is done.")
                        : !mz._fEnable ? qsTr("This drone has no fence parameters.")
                        : mz._polygonOn ? qsTr("Polygon fence on. At a zone edge the drone %1.").arg(mz.actionText(mz._fAction ? mz._fAction.rawValue : 1))
                        : mz._polygonSwitched ? qsTr("Polygon fence set. It works only while the drone's fence switch (or auto-enable) has the fence on. At a zone edge the drone %1.").arg(mz.actionText(mz._fAction ? mz._fAction.rawValue : 1))
                        : mz._bySwitch ? qsTr("The drone's fence is turned on by its fence switch (or auto-enable); the polygon fence is not set.")
                        : qsTr("The drone's polygon fence is off.")
                }
                SText {
                    visible: mz.saveFailed && mz.editIndex === -2
                    width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textDanger
                    text: qsTr("Not saved: the save folder is missing or its My zones file cannot be read. Check the folder in Settings › Data & logs.")
                }
                // a cut or broken file blocks every send: repaired here, not only with a file manager (code review 10
                // high-2 #4)
                SText {
                    visible: mz._mgr.myZonesReadError
                    width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textDanger
                    text: qsTr("My zones cannot be confirmed: the file is missing or cannot be read, or it lacks “do not enter” zones this app put into the drone's fence. Plans and the fence cannot be sent, and zones cannot be changed. Repair keeps the zones that can be read and puts back every “do not enter” zone of the drone's fence (a broken file is kept next to it).")
                }
                SButton {
                    visible: mz._mgr.myZonesReadError
                    kind: "danger"; text: qsTr("Repair My zones file")
                    onClicked: { mz.repairResult = mz._mgr.repairMyZonesFile(); mz.zones = mz._mgr.myZoneList }
                }
                SText {
                    visible: mz.repairResult === -1 && mz._mgr.myZonesReadError
                    width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger
                    text: qsTr("Not repaired: the save folder is missing or cannot be written. Check it in Settings › Data & logs.")
                }
                // what Repair put back: zones taken from the drone's fence have only what was sent (code review 10 high-3 #1)
                SText {
                    visible: mz.repairResult >= 0 && !mz._mgr.myZonesReadError
                    width: parent.width; wrapMode: Text.WordWrap; size: 22
                    color: mz.repairResult > 0 ? SimpleTheme.warn : SimpleTheme.ok
                    text: mz.repairResult > 0 ? qsTr("Repaired. %1 zone(s) taken back from the drone's fence: check their names and heights.").arg(mz.repairResult)
                                              : qsTr("Repaired.")
                }
                SText {
                    visible: mz.uploadState !== ""
                    width: parent.width; wrapMode: Text.WordWrap; size: 24
                    color: mz.uploadState === "done" || mz.uploadState === "readOk" ? SimpleTheme.ok
                         : mz.uploadState === "sending" || mz.uploadState === "reading" ? SimpleTheme.textSecondary : SimpleTheme.textDanger
                    text: mz.uploadState === "done" ? qsTr("Uploaded to the drone.")
                        : mz.uploadState === "sending" ? qsTr("Uploading…")
                        : mz.uploadState === "reading" ? qsTr("Reading the drone's fence…")
                        : mz.uploadState === "readOk" ? qsTr("The drone's fence was read. You can upload now.")
                        : mz.uploadState === "busy" ? qsTr("The drone is still sending its mission or fence. Try again in a moment.")
                        : mz.uploadState === "readError" ? qsTr("My zones cannot be confirmed. Nothing was sent. Repair them above.")
                        : mz.uploadState === "fenceUnread" ? qsTr("The drone's fence could not be read, so the upload could replace it. Nothing was sent. Read it again, then upload.")
                        : qsTr("The drone did not confirm the fence. Check the connection and try again.")
                }
                // inline confirm (Figma rule: confirm changes to the drone)
                Rectangle {
                    visible: mz.confirmUpload
                    width: parent.width; height: confirmCol.height + SimpleTheme.px(32)
                    radius: SimpleTheme.px(16); color: SimpleTheme.tint(SimpleTheme.warn)
                    border.width: SimpleTheme.px(2); border.color: SimpleTheme.warn
                    Column {
                        id: confirmCol
                        x: SimpleTheme.px(18); y: SimpleTheme.px(16); width: parent.width - SimpleTheme.px(36)
                        spacing: SimpleTheme.px(12)
                        SText { width: parent.width; wrapMode: Text.WordWrap; size: 24
                                text: (mz._bySwitch
                                       ? qsTr("Upload %1 'do not enter' zones to the drone? Its fence is turned on by the fence switch (or auto-enable): the polygon type is added to its fence types (circle and altitude stay) and the switch keeps control. The zones are kept out only while the fence is on.")
                                       : mz._fEnable && mz._fEnable.rawValue === 0
                                       ? qsTr("Upload %1 'do not enter' zones to the drone? The drone's fence is off: only the polygon fence is turned on (FENCE_ENABLE = 1, FENCE_TYPE = polygon).")
                                       : qsTr("Upload %1 'do not enter' zones to the drone? They replace the zones uploaded from My zones before; other exclusion areas (mission editor, plan files) and the circle, altitude and inclusion fences stay as they are.")).arg(mz._noEntryCount) }
                        Row {
                            spacing: SimpleTheme.px(12)
                            SButton { designHeight: 72; textSize: 24; text: qsTr("Cancel"); onClicked: mz.confirmUpload = false }
                            SButton { designHeight: 72; textSize: 24; kind: "primary"; text: qsTr("Upload"); onClicked: mz.upload() }
                        }
                    }
                }
                SButton {
                    visible: mz.uploadState === "fenceUnread"
                    text: qsTr("Read the drone's fence again")
                    enabled_: mz._canUpload && !!mz._fence && !mz._fence.syncInProgress
                    onClicked: mz.readFenceAgain()
                }
                SButton {
                    visible: !mz.confirmUpload
                    icon: "download"; text: qsTr("Upload to drone (%1 zones)").arg(mz._noEntryCount)
                    enabled_: mz._canUpload && !mz._unconfirmed && !!mz._fEnable && mz.uploadState !== "sending"
                    onClicked: mz.confirmUpload = true
                }
            }
        }

        // ---- zone settings (S32; scrolls on short screens)
        Flickable {
            id: editFlick
            visible: mz.editing
            anchors.fill: parent; anchors.margins: SimpleTheme.px(28)
            contentHeight: editCol.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollIndicator.vertical: ScrollIndicator { }
            Column {
                id: editCol
                width: editFlick.width
                spacing: SimpleTheme.px(18)
                STextField { id: nameField; designWidth: 544; label: qsTr("Name"); text: mz.zName }
                SText { text: qsTr("What happens near this zone"); size: 24; color: SimpleTheme.textSecondary }
                SSegmented {
                    designWidth: 544
                    model: [qsTr("Do not enter"), qsTr("Warn only")]
                    dangerIndex: 0
                    currentIndex: mz.zNoEntry ? 0 : 1
                    onActivated: { mz.zNoEntry = index === 0; currentIndex = Qt.binding(function() { return mz.zNoEntry ? 0 : 1 }) }
                }
                Repeater {
                    // heights above home, the reference the drone's fence and the in-flight check use (code review 10 #17:
                    // the file said "above ground" while both compared them with the height above home)
                    model: [[qsTr("From height above home"), 0], [qsTr("Up to height above home"), 1], [qsTr("Warn when closer than"), 2]]
                    Item {
                        width: parent.width; height: SimpleTheme.px(80)
                        SText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - st.width - SimpleTheme.px(12); wrapMode: Text.WordWrap
                                text: modelData[0]; size: 24 }
                        SStepper {
                            id: st
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            unit: "m"; step: modelData[1] === 2 ? 5 : 10
                            from: modelData[1] === 1 ? mz.zFloor + 10 : modelData[1] === 2 ? 5 : 0
                            to: modelData[1] === 0 ? mz.zCeiling - 10 : modelData[1] === 1 ? 500 : 200
                            value: modelData[1] === 0 ? mz.zFloor : modelData[1] === 1 ? mz.zCeiling : mz.zWarn
                            onEdited: { if (modelData[1] === 0) mz.zFloor = value; else if (modelData[1] === 1) mz.zCeiling = value; else mz.zWarn = value }
                        }
                    }
                }
                SText {
                    width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textTertiary
                    text: qsTr("Heights are above home (where the drone took off), not above the ground under the zone: on a hill or in a valley, allow for the difference.")
                }
                SText {
                    width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textTertiary
                    text: mz.zNoEntry ? qsTr("'Do not enter' blocks take-off and plan sending inside the zone, and goes to the drone's fence when it is uploaded — the drone stops at the edge.")
                                      : qsTr("'Warn only' shows an orange warning and speaks when the drone comes closer than the warning distance.")
                }
                Row {
                    spacing: SimpleTheme.px(16)
                    SButton { text: qsTr("Cancel"); onClicked: mz.editIndex = -2 }
                    SButton { kind: "primary"; text: qsTr("Save zone"); enabled_: !mz._locked && !mz._unconfirmed && mz._distinct(mz.corners) >= 3; onClicked: mz.save() }
                }
                SText { visible: mz._distinct(mz.corners) < 3; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                        text: qsTr("Add at least 3 different corners.") }
                SText { visible: mz.saveFailed || mz._unconfirmed; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger
                        text: mz._unconfirmed ? qsTr("Not saved: My zones cannot be confirmed. Cancel, then repair them on the list.")
                                              : qsTr("Not saved: the save folder is missing or its My zones file cannot be read. Check the folder in Settings › Data & logs.") }
            }
        }
    }
}

/****************************************************************************
 * AQGC Simple UI — S60 Parameters (Advanced mode, Figma 112:39099, 2026-11-17). Frame like Settings (S09).
 * Classic ParameterEditorController (FactPanelController: created only after the parameters are ready).
 * Left: All parameters · Differs from reference · parameter groups with counts. Right: search, Save to file, More
 * (Refresh, Restart drone, Reset all to defaults, Load from file = S87), orange warning, table (orange dot = differs
 * from the company reference, SimpleReference) and the edit panel (number with −/+, list, bitmask, text; Save,
 * Reset to reference). Reference decision 2026-11-18: AQUILA-3F file for every drone, per-unit values not compared.
 * Every change is sent to the drone at once (as in the classic editor).
 ****************************************************************************/
import QtQuick 2.12
import QtQuick.Controls 2.4
import QGroundControl 1.0
import QGroundControl.FactSystem 1.0
import QGroundControl.Controllers 1.0
import "."

Rectangle {
    id: pp
    color: SimpleTheme.bgBase
    MouseArea { anchors.fill: parent }

    readonly property var  _veh:   QGroundControl.multiVehicleManager.activeVehicle
    readonly property bool _ready: !!_veh && _veh.parameterManager.parametersReady

    // Header
    Rectangle {
        id: header
        width: parent.width; height: SimpleTheme.px(104)
        color: SimpleTheme.surfaceGlass
        Row {
            anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(16); anchors.verticalCenter: parent.verticalCenter
            spacing: SimpleTheme.px(20)
            SButton { designHeight: 80; icon: "back"; text: qsTr("Back"); textSize: 26; onClicked: simpleRoot.showFly() }
            SText { text: qsTr("Parameters"); size: 34; bold: true; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    SText {
        visible: !pp._ready
        anchors.centerIn: parent
        text: !pp._veh ? qsTr("Connect the drone to see its parameters.") : qsTr("Reading the parameters from the drone…")
        size: 30; color: SimpleTheme.textSecondary
    }

    Loader {
        id: editorLoader
        anchors.top: header.bottom; anchors.bottom: parent.bottom
        width: parent.width
        active: pp._ready
        sourceComponent: editorComp
        // ParameterEditorController is a FactPanelController: made again for another active drone (round 5 cut V18)
        Connections {
            target: pp
            function on_VehChanged() {
                editorLoader.active = false
                editorLoader.active = Qt.binding(function() { return pp._ready })
            }
        }
    }

    Component {
        id: editorComp
        Item {
            id: ed
            ParameterEditorController { id: ctl }
            SimpleParamFile {                      // S87
                id: paramFile
                editor: ctl
                armed: !!pp._veh && pp._veh.armed
                onSaved: ed.note = qsTr("Saved: %1").arg(path)
            }

            // left list: "all" | "changed" | group index (groups of the same name in Standard / Advanced are merged)
            property string mode: "all"
            property var    groupFacts: []      // facts of the selected merged group
            property var    fact: null          // selected parameter
            property string editText: ""
            property string editError: ""
            property string note: ""            // result line (saved file, restart needed …)
            property bool   moreOpen: false
            property string confirm: ""         // "" | "resetall" | "inflight"
            property var    pending: null       // in flight: { fact, value, raw, set, clr, bit, on } waiting for the pilot's confirm
            // A choice is only picked on the page and sent with Save, like a typed number (bug #41521: a list option
            // was written at its first tap, so a wrong tap changed the drone). pick = the list value picked;
            // pickSet / pickClr = bitmask options turned on / off (applied to the drone's value at Save).
            property var    pick: undefined
            property int    pickSet: 0
            property int    pickClr: 0
            function _clearPick() { pick = undefined; pickSet = 0; pickClr = 0 }
            function _bitsValue(f) { return (Number(f.value) | pickSet) & ~pickClr }
            readonly property bool choiceChanged: !!fact && (fact.bitmaskStrings.length > 0 ? (pickSet | pickClr) !== 0 && _bitsValue(fact) !== Number(fact.value)
                                                              : fact.enumStrings.length > 0 && pick !== undefined && Number(pick) !== Number(fact.value))
            // a confirm is open: the other inputs wait for Send / Cancel, so a second tap cannot replace the value the
            // pilot is reading (code review 10 high re-run H9)
            readonly property bool awaiting: confirm === "inflight" && !!pending
            property int    rev: 0              // recount after changes

            readonly property var plainNames: ({
                "AHRS": qsTr("Attitude estimate"), "ARMING": qsTr("Arming checks"), "ATC": qsTr("Attitude control"),
                "BATT": qsTr("Battery"), "BRD": qsTr("Board"), "COMPASS": qsTr("Compass"), "EK3": qsTr("Position estimate (EKF3)"),
                "FENCE": qsTr("Geofence"), "FLTMODE": qsTr("Flight modes"), "FS": qsTr("Failsafe"), "GPS": qsTr("GPS"),
                "INS": qsTr("Inertial sensors"), "LAND": qsTr("Landing"), "LOG": qsTr("Logging"), "MNT1": qsTr("Gimbal mount"),
                "MOT": qsTr("Motors"), "PILOT": qsTr("Pilot input"), "PSC": qsTr("Position control"), "RC": qsTr("Radio channels"),
                "RTL": qsTr("Return home"), "SERIAL": qsTr("Serial ports"), "SERVO": qsTr("Servo outputs"), "TERRAIN": qsTr("Terrain"),
                "WPNAV": qsTr("Waypoints") })
            // groups by name over all categories: { name, lists: [QmlObjectListModel], count }
            // (QmlObjectListModel.get() at the last index returned the parent object here: check the type)
            readonly property var groups: {
                var byName = {}, out = []
                for (var c = 0; c < ctl.categories.count; c++) {
                    var cat = ctl.categories.get(c)
                    for (var g = 0; g < cat.groups.count; g++) {
                        var grp = cat.groups.get(g)
                        if (!grp || !grp.facts) continue
                        if (!byName[grp.name]) { byName[grp.name] = { name: grp.name, lists: [], count: 0 }; out.push(byName[grp.name]) }
                        byName[grp.name].lists.push(grp.facts)
                        byName[grp.name].count += grp.facts.count
                    }
                }
                out.sort(function(a, b) { return a.name.localeCompare(b.name) })
                return out
            }
            readonly property int total: { var n = 0; for (var i = 0; i < groups.length; i++) n += groups[i].count; return n }
            // facts that differ from the company reference (SimpleReference; per-unit values are not compared)
            readonly property var refDiffs: {
                rev
                var out = []
                if (!SimpleReference.loaded) return out
                for (var i = 0; i < groups.length; i++) {
                    for (var l = 0; l < groups[i].lists.length; l++) {
                        var f = groups[i].lists[l]
                        for (var j = 0; j < f.count; j++) {
                            var o = f.get(j)
                            if (o && o.name !== undefined && SimpleReference.differs(o)) out.push(o)
                        }
                    }
                }
                out.sort(function(a, b) { return a.name.localeCompare(b.name) })
                return out
            }
            readonly property int changed: refDiffs.length

            function show(m) {
                mode = String(m)
                search.reset()
                groupFacts = []
                if (mode === "all")          { ctl.showModifiedOnly = false; ctl.searchText = "." }
                else if (mode === "changed") { ctl.showModifiedOnly = false; ctl.searchText = "."; groupFacts = refDiffs.slice() }
                else {
                    var g = groups[Number(mode)], arr = []
                    for (var l = 0; l < g.lists.length; l++) for (var j = 0; j < g.lists[l].count; j++) { var o = g.lists[l].get(j); if (o && o.name !== undefined) arr.push(o) }
                    arr.sort(function(a, b) { return a.name.localeCompare(b.name) })
                    groupFacts = arr
                }
            }
            function select(f) {
                if (f !== fact && confirm === "inflight") { confirm = ""; pending = null }   // a confirm names one value only
                fact = f
                _clearPick()
                editError = ""
                editText = f ? (f.enumStrings.length > 0 || f.bitmaskStrings.length > 0 ? "" : f.valueString) : ""
                Qt.callLater(function() { valField.reset() })      // also when the text is the same as before typing
            }
            // a value missing from the parameter's list is added by the core as "Unknown: <raw>" (Fact::enumIndex), which
            // did not fit the value column: show the number itself (bug #41534)
            function unknownChoice(s) { var pre = qsTranslate("Fact", "Unknown: %1").arg(""); return s.indexOf(pre) === 0 ? s.substring(pre.length) : "" }
            function valueText(f) {
                var s = f.enumOrValueString, u = unknownChoice(s)
                if (u !== "") return f.valueString + (f.units !== "" ? " " + f.units : "")    // the edit panel says "not in the list"
                return s + (f.units !== "" && f.enumStrings.length === 0 ? " " + f.units : "")
            }
            function stepOf(f) { return f.increment > 0 && isFinite(f.increment) ? f.increment : Math.pow(10, -Math.max(0, f.decimalPlaces)) }
            // value = what the pilot typed (display units); raw = true for a value from the reference file, which
            // is in the parameter's own (raw) units: COMPASS_DEC rad shown in deg, FENCE_RADIUS m shown in ft
            // (code review max finding 9: the raw number was written as a display value)
            // Armed: a change is sent only after a confirm that names the value (user 2026-12-08: in-flight changes are
            // allowed, e.g. speeds, but never on a single tap; code review 10 #21)
            function apply(value, raw) {
                if (!fact || awaiting) return
                if (!raw) {
                    var err = fact.validate(String(value), false)
                    if (err !== "") { editError = err; return }
                }
                if (pp._veh && pp._veh.armed) {
                    pending = { fact: fact, value: value, raw: !!raw, set: 0, clr: 0, bit: 0, on: false }
                    confirm = "inflight"
                    return
                }
                _send(fact, value, raw)
            }
            // bitmask Save: the options picked on / off are applied to the value the drone has at Send (another option
            // changed meanwhile is not undone; review of the H9 fix). One option: the confirm names it.
            function applyBits() {
                if (!fact || awaiting || !choiceChanged) return
                var set = pickSet, clr = pickClr, chg = set | clr
                if (pp._veh && pp._veh.armed) {
                    var one = (chg & (chg - 1)) === 0
                    pending = { fact: fact, value: _bitsValue(fact), raw: false, set: set, clr: clr, bit: one ? chg : 0, on: one && (set & chg) !== 0 }
                    confirm = "inflight"
                    return
                }
                _send(fact, _bitsValue(fact), false)
            }
            function toggleBit(bit) {
                if (!fact || awaiting) return
                var on = (_bitsValue(fact) & bit) !== 0
                if (on) { if (pickSet & bit) pickSet &= ~bit; else pickClr |= bit }
                else    { if (pickClr & bit) pickClr &= ~bit; else pickSet |= bit }
            }
            // The confirm names both values the way the page shows them (code review 10 high re-run H8): display units,
            // a raw value (reset to reference) converted like SimpleReference.text, a choice by its name.
            function _withUnits(f, shown) { return f.units !== "" ? shown + " " + f.units : shown }
            // a list value by its name; a value that is not one of the choices by its number (SimpleReference.enumIndexOf)
            function _enumIndexOf(f, v) { return SimpleReference.enumIndexOf(f, v) }
            function _currentText(f) {
                if (f.enumStrings.length > 0 && f.bitmaskStrings.length === 0) {
                    var i = _enumIndexOf(f, f.rawValue)
                    if (i >= 0) return f.enumStrings[i]
                }
                return _withUnits(f, f.valueString)
            }
            function _pendingText() {
                var p = pending
                if (!p || !p.fact) return ""
                var f = p.fact
                // bitmask: the number Send writes, from the drone's value now (PR #350 review: a value fixed at Save
                // could differ from the one written when the drone's value changed while the confirm was open)
                if (p.set || p.clr) return String((Number(f.value) | p.set) & ~p.clr)
                if (f.enumStrings.length > 0 && f.bitmaskStrings.length === 0) {
                    var i = _enumIndexOf(f, p.value)
                    if (i >= 0) return f.enumStrings[i]
                    return String(p.value)
                }
                if (p.raw) {
                    var r = Number(p.value)
                    if (f.units === "") return String(r)
                    // same conversion as the S60 row (SimpleReference.cooked); not known (current value 0: 0 rad = 0 deg):
                    // the raw number with the parameter name, without a display unit
                    var c = SimpleReference.cooked(f, r)
                    if (isNaN(c)) return String(r) + " (" + f.name + ")"
                    return _withUnits(f, String(Number(c.toFixed(Math.max(0, f.decimalPlaces)))))
                }
                return _withUnits(f, String(p.value))
            }
            // bitmask: the option that changes, by its name (H9; the whole number said nothing)
            function _pendingBitName() {
                var p = pending
                if (!p || !p.fact || !p.bit) return ""
                var i = -1
                for (var k = 0; k < p.fact.bitmaskValues.length; k++) if (Number(p.fact.bitmaskValues[k]) === p.bit) i = k
                return i >= 0 ? p.fact.bitmaskStrings[i] : String(p.bit)
            }
            function sendPending() {
                var p = pending; pending = null; confirm = ""
                if (!p || !p.fact || p.fact !== fact) return
                if (p.set || p.clr) _send(p.fact, (Number(p.fact.value) | p.set) & ~p.clr, false)
                else _send(p.fact, p.value, p.raw)
            }
            function _send(f, value, raw) {
                SimpleTheme.quietRestart = true        // the note below says it (no restart toast)
                if (raw) f.rawValue = value
                else f.value = value
                SimpleTheme.quietRestart = false
                editError = ""
                _clearPick()
                note = f.vehicleRebootRequired ? qsTr("%1 saved. Restart the drone to use the new value.").arg(f.name) : qsTr("%1 saved on the drone.").arg(f.name)
                rev++
            }
            Component.onCompleted: show(changed > 0 ? "changed" : "all")
            onRefDiffsChanged: if (mode === "changed") groupFacts = refDiffs.slice()
            Connections { target: ctl; function onParametersChanged() { ed.rev++ } }

            // ---------------- categories
            Rectangle {
                id: cats
                anchors.top: parent.top; anchors.bottom: parent.bottom
                width: SimpleTheme.px(520)
                color: SimpleTheme.surfaceGlass
                ListView {
                    anchors.fill: parent; anchors.margins: SimpleTheme.px(20)
                    clip: true
                    spacing: SimpleTheme.px(4)
                    model: [{ key: "all", t: qsTr("All parameters"), n: ed.total }]
                           .concat(SimpleReference.loaded ? [{ key: "changed", t: qsTr("Differs from reference"), n: ed.changed }] : [])
                           .concat(ed.groups.map(function(g, i) { return { key: String(i), t: ed.plainNames[g.name] ? g.name + " · " + ed.plainNames[g.name] : g.name, n: g.count } }))
                    delegate: Rectangle {
                        width: ListView.view.width; height: SimpleTheme.px(76); radius: SimpleTheme.px(16)
                        readonly property bool _cur: ed.mode === modelData.key && search.currentText === ""   // v1.2: current place = tint + green text
                        color: _cur ? SimpleTheme.accentTint : "transparent"
                        SText { anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter
                                anchors.right: cnt.left; anchors.rightMargin: SimpleTheme.px(10); elide: Text.ElideRight
                                text: modelData.t; size: 26; medium: modelData.key === "all" || modelData.key === "changed"
                                color: parent._cur ? SimpleTheme.brandGreen : SimpleTheme.textPrimary }
                        SText { id: cnt; anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(20); anchors.verticalCenter: parent.verticalCenter
                                text: modelData.n; size: 22; color: SimpleTheme.textSecondary }
                        MouseArea { anchors.fill: parent; onClicked: ed.show(modelData.key) }
                    }
                }
            }

            // ---------------- content
            Item {
                anchors.left: cats.right; anchors.leftMargin: SimpleTheme.px(40)
                anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(24)
                anchors.top: parent.top; anchors.topMargin: SimpleTheme.px(24); anchors.bottom: parent.bottom; anchors.bottomMargin: SimpleTheme.px(24)

                // toolbar
                Item {
                    id: toolbar
                    width: parent.width; height: SimpleTheme.px(80)
                    STextField {
                        id: search
                        objectName: "paramSearch"
                        anchors.left: parent.left; anchors.right: toolBtns.left; anchors.rightMargin: SimpleTheme.px(16)
                        designWidth: 600
                        placeholder: qsTr("Search name or description")
                        onCurrentTextChanged: {
                            if (currentText !== "") { ctl.showModifiedOnly = false; ctl.searchText = currentText }
                            else ed.show(ed.mode)
                        }
                    }
                    Row {
                        id: toolBtns
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: SimpleTheme.px(12)
                        SButton {
                            designHeight: 80; textSize: 26; icon: "download"; text: qsTr("Save to file"); objectName: "paramSave"
                            onClicked: paramFile.openSave()
                        }
                        SButton { designHeight: 80; textSize: 26; icon: "sliders"; text: qsTr("More"); objectName: "paramMore"; onClicked: ed.moreOpen = !ed.moreOpen }
                    }
                }
                // More menu
                SPanel {
                    visible: ed.moreOpen
                    closable: false
                    z: 10
                    anchors.right: parent.right; anchors.top: toolbar.bottom; anchors.topMargin: SimpleTheme.px(8)
                    // the SPanel body already has 24 px above and below: the old extra 16 px offset cut off the last button (bug #41534)
                    width: SimpleTheme.px(460); height: moreCol.height + SimpleTheme.px(48)
                    Column {
                        id: moreCol
                        width: parent.width
                        spacing: SimpleTheme.px(8)
                        SButton { width: parent.width; designHeight: 76; textSize: 24; fitMin: 0.8; text: qsTr("Read again from the drone")
                                  onClicked: { ed.moreOpen = false; ctl.refresh() } }
                        // not while values are still being written: a reboot cuts off the writer's retries (code review 10 #32)
                        SButton { width: parent.width; designHeight: 76; textSize: 24; fitMin: 0.8
                                  readonly property bool saving: !!pp._veh && pp._veh.parameterManager.pendingWrites
                                  text: saving ? qsTr("Saving on the drone…") : qsTr("Restart the drone")
                                  enabled_: !!pp._veh && !pp._veh.armed && !saving
                                  onClicked: { if (saving || !pp._veh || pp._veh.armed) return; ed.moreOpen = false; pp._veh.rebootVehicle(); ed.note = qsTr("Restart sent to the drone.") } }
                        SButton { width: parent.width; designHeight: 76; textSize: 24; fitMin: 0.8; kind: "danger"; text: qsTr("Reset all to defaults…")
                                  enabled_: !!pp._veh && !pp._veh.armed; onClicked: { ed.moreOpen = false; ed.confirm = "resetall" } }
                        SButton { width: parent.width; designHeight: 76; textSize: 24; fitMin: 0.8; text: qsTr("Load from file…"); objectName: "paramLoad"
                                  onClicked: { ed.moreOpen = false; paramFile.openLoad() } }
                    }
                }
                // warning / confirmation
                Rectangle {
                    id: warn
                    anchors.top: toolbar.bottom; anchors.topMargin: SimpleTheme.px(14)
                    width: parent.width; height: warnRow.height + SimpleTheme.px(24); radius: SimpleTheme.px(12)
                    color: SimpleTheme.withAlpha(ed.confirm !== "" ? SimpleTheme.danger : SimpleTheme.warn, 0.18)
                    border.width: SimpleTheme.px(2); border.color: ed.confirm !== "" ? SimpleTheme.danger : SimpleTheme.warn
                    Row {
                        id: warnRow
                        anchors.left: parent.left; anchors.leftMargin: SimpleTheme.px(18); anchors.verticalCenter: parent.verticalCenter
                        spacing: SimpleTheme.px(14)
                        SIcon { name: "warn"; size: 32; anchors.verticalCenter: parent.verticalCenter }
                        SText { anchors.verticalCenter: parent.verticalCenter; size: 24
                                width: ed.confirm !== "" ? warn.width - SimpleTheme.px(560) : warn.width - SimpleTheme.px(80); wrapMode: Text.WordWrap
                                text: ed.confirm === "inflight" && ed.pending && ed.pending.bit
                                          ? (ed.pending.on
                                             ? qsTr("In flight: turn on “%1” in %2 now? The drone uses it at once.")
                                             : qsTr("In flight: turn off “%1” in %2 now? The drone uses it at once."))
                                            .arg(ed._pendingBitName()).arg(ed.pending.fact.name)
                                    : ed.confirm === "inflight" && ed.pending ? qsTr("In flight: set %1 from %2 to %3 now? The drone uses it at once.")
                                                                                 .arg(ed.pending.fact.name).arg(ed._currentText(ed.pending.fact)).arg(ed._pendingText())
                                    : ed.confirm !== "" ? qsTr("Reset every parameter to its default? Calibrations and setup are lost; the drone needs a restart.")
                                    : pp._veh && pp._veh.armed ? qsTr("Motors are running: a wrong value can make the drone unsafe now. Every change asks you to confirm.")
                                    : qsTr("A wrong value can make the drone unsafe. Save sends a change to the drone at once.") }
                        SButton { visible: ed.confirm === "resetall"; designHeight: 64; textSize: 22; kind: "danger"; text: qsTr("Reset all")
                                  enabled_: !!pp._veh && !pp._veh.armed     // armed after the confirm opened (code review 10 #56)
                                  onClicked: { if (!pp._veh || pp._veh.armed) return; ed.confirm = ""; ctl.resetAllToDefaults(); ed.note = qsTr("All parameters reset. Restart the drone.") } }
                        SButton { visible: ed.confirm === "inflight"; designHeight: 64; textSize: 22; kind: "danger"; text: qsTr("Send now"); objectName: "paramSendInFlight"
                                  onClicked: ed.sendPending() }
                        SButton { visible: ed.confirm !== ""; designHeight: 64; textSize: 22; text: qsTr("Cancel"); onClicked: { ed.confirm = ""; ed.pending = null } }
                    }
                }
                SText {
                    id: noteText
                    visible: ed.note !== ""
                    anchors.top: warn.bottom; anchors.topMargin: SimpleTheme.px(8)
                    width: parent.width; elide: Text.ElideMiddle; size: 22; color: SimpleTheme.ok; text: ed.note
                }

                // table
                Rectangle {
                    id: table
                    anchors.top: noteText.visible ? noteText.bottom : warn.bottom; anchors.topMargin: SimpleTheme.px(14)
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left; anchors.right: panel.left; anchors.rightMargin: SimpleTheme.px(16)
                    radius: SimpleTheme.px(16); color: SimpleTheme.surfaceRaised
                    readonly property real cName: width * 0.38
                    readonly property real cVal:  width * 0.22
                    Row {
                        id: th
                        x: SimpleTheme.px(24); y: SimpleTheme.px(14); height: SimpleTheme.px(44)
                        SText { width: table.cName; text: qsTr("Name"); size: 22; color: SimpleTheme.textSecondary }
                        SText { width: table.cVal;  text: qsTr("Value"); size: 22; color: SimpleTheme.textSecondary }
                        SText { text: qsTr("Description"); size: 22; color: SimpleTheme.textSecondary }
                    }
                    ListView {
                        id: list
                        anchors.top: th.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                        anchors.bottomMargin: SimpleTheme.px(8)
                        clip: true
                        // a merged group shows its own list; all / changed / search use the controller's list
                        model: (ed.groupFacts.length > 0 || ed.mode === "changed") && search.currentText === "" ? ed.groupFacts : ctl.parameters
                        delegate: Rectangle {
                            width: ListView.view.width; height: SimpleTheme.px(76)
                            readonly property var object: typeof modelData !== "undefined" && modelData && modelData.name !== undefined ? modelData : model.object
                            color: ed.fact === object ? SimpleTheme.surfaceControl : "transparent"
                            readonly property bool _changed: { ed.rev; return SimpleReference.differs(object) }
                            Rectangle { visible: parent._changed; x: SimpleTheme.px(10); anchors.verticalCenter: parent.verticalCenter
                                        width: SimpleTheme.px(10); height: width; radius: width / 2; color: SimpleTheme.warn }
                            Row {
                                x: SimpleTheme.px(24); anchors.verticalCenter: parent.verticalCenter
                                SText { width: table.cName; text: object.name; size: 24; medium: true; elide: Text.ElideRight }
                                SText { width: table.cVal - SimpleTheme.px(14); size: 24; bold: true; elide: Text.ElideRight; fitMin: 0.8
                                        text: { ed.rev; return ed.valueText(object) } }
                                Item { width: SimpleTheme.px(14); height: 1 }
                                SText { width: table.width - table.cName - table.cVal - SimpleTheme.px(40); size: 22; color: SimpleTheme.textSecondary
                                        text: object.shortDescription; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                            }
                            MouseArea { anchors.fill: parent; onClicked: ed.select(object) }
                        }
                        SText { visible: list.count === 0; anchors.centerIn: parent; size: 24; color: SimpleTheme.textSecondary
                                text: ed.mode === "changed" && search.currentText === "" ? qsTr("Every compared value matches the %1 reference.").arg(SimpleReference.product) : qsTr("No parameters found.") }
                    }
                }

                // edit panel
                Rectangle {
                    id: panel
                    anchors.top: table.top; anchors.right: parent.right
                    width: SimpleTheme.px(460)
                    height: Math.min(parent.height - y, pCol.height + SimpleTheme.px(48))
                    radius: SimpleTheme.px(16); color: SimpleTheme.surfaceRaised
                    Flickable {
                        anchors.fill: parent; anchors.margins: SimpleTheme.px(24)
                        clip: true; contentHeight: pCol.height
                        Column {
                            id: pCol
                            width: parent.width
                            spacing: SimpleTheme.px(14)
                            SText { visible: !ed.fact; width: parent.width; wrapMode: Text.WordWrap; size: 24; color: SimpleTheme.textSecondary
                                    text: qsTr("Choose a parameter to see and change it.") }
                            SText { visible: !!ed.fact; width: parent.width; text: ed.fact ? ed.fact.name : ""; size: 30; bold: true; elide: Text.ElideRight }
                            SText { visible: !!ed.fact; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textSecondary
                                    text: ed.fact ? (ed.fact.longDescription !== "" ? ed.fact.longDescription : ed.fact.shortDescription) : "" }

                            // number / text
                            Row {
                                visible: !!ed.fact && ed.fact.enumStrings.length === 0 && ed.fact.bitmaskStrings.length === 0
                                spacing: SimpleTheme.px(10)
                                readonly property bool _num: !!ed.fact && !ed.fact.typeIsString
                                SRoundIconButton { visible: parent._num; icon: "minus"; anchors.verticalCenter: parent.verticalCenter
                                                   onClicked: ed.editText = String(Number((Number(valField.currentText) - ed.stepOf(ed.fact)).toFixed(Math.max(0, ed.fact.decimalPlaces)))) }
                                STextField {
                                    id: valField
                                    objectName: "paramValue"
                                    designWidth: parent._num ? 220 : 380
                                    decimal: parent._num
                                    text: ed.editText
                                    error: ed.editError !== ""
                                }
                                SRoundIconButton { visible: parent._num; icon: "plus"; anchors.verticalCenter: parent.verticalCenter
                                                   onClicked: ed.editText = String(Number((Number(valField.currentText) + ed.stepOf(ed.fact)).toFixed(Math.max(0, ed.fact.decimalPlaces)))) }
                                SText { visible: !!ed.fact && ed.fact.units !== ""; anchors.verticalCenter: parent.verticalCenter; text: ed.fact ? ed.fact.units : ""; size: 22; color: SimpleTheme.textSecondary }
                            }
                            // list of choices
                            Column {
                                visible: !!ed.fact && ed.fact.enumStrings.length > 0 && ed.fact.bitmaskStrings.length === 0
                                width: parent.width
                                spacing: SimpleTheme.px(6)
                                Repeater {
                                    model: ed.fact && ed.fact.bitmaskStrings.length === 0 ? ed.fact.enumStrings : []
                                    SButton { width: pCol.width; designHeight: 64; textSize: 22
                                              kind: !ed.fact ? "secondary"
                                                    : ed.pick !== undefined ? (Number(ed.fact.enumValues[index]) === Number(ed.pick) ? "selected" : "secondary")
                                                    : ed.fact.enumIndex === index ? "selected" : "secondary"
                                              enabled_: !ed.awaiting
                                              text: ed.unknownChoice(modelData) !== "" ? qsTr("%1 (not in the list)").arg(ed.unknownChoice(modelData)) : modelData
                                              onClicked: ed.pick = ed.fact.enumValues[index] }
                                }
                            }
                            // bitmask
                            Column {
                                visible: !!ed.fact && ed.fact.bitmaskStrings.length > 0
                                width: parent.width
                                spacing: SimpleTheme.px(6)
                                Repeater {
                                    model: ed.fact ? ed.fact.bitmaskStrings : []
                                    Item {
                                        width: pCol.width; height: SimpleTheme.px(56)
                                        opacity: ed.awaiting ? 0.4 : 1
                                        readonly property int bit: ed.fact ? Number(ed.fact.bitmaskValues[index]) : 0
                                        readonly property bool on: ed.fact ? (ed._bitsValue(ed.fact) & bit) !== 0 : false
                                        Rectangle { id: bbox; width: SimpleTheme.px(36); height: width; radius: SimpleTheme.px(8); anchors.verticalCenter: parent.verticalCenter
                                                    color: parent.on ? SimpleTheme.brandGreen : "transparent"; border.width: SimpleTheme.px(3)
                                                    border.color: parent.on ? SimpleTheme.brandGreen : SimpleTheme.textSecondary
                                                    SIcon { anchors.centerIn: parent; name: "check"; color: SimpleTheme.textOnAccent; size: 26; visible: parent.parent.on } }
                                        SText { anchors.left: bbox.right; anchors.leftMargin: SimpleTheme.px(14); anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter; text: modelData; size: 22; elide: Text.ElideRight }
                                        MouseArea { anchors.fill: parent; enabled: !ed.awaiting; onClicked: ed.toggleBit(parent.bit) }
                                    }
                                }
                            }
                            SText { visible: ed.editError !== ""; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.textDanger; text: ed.editError }
                            // a picked choice is not on the drone yet (PR #350 review)
                            SText { visible: ed.choiceChanged; width: parent.width; wrapMode: Text.WordWrap; size: 22; color: SimpleTheme.warn
                                    objectName: "paramNotSaved"
                                    text: qsTr("Not saved yet. Tap Save to send it to the drone; choosing another parameter drops it.") }
                            SText {
                                visible: !!ed.fact
                                width: parent.width; wrapMode: Text.WordWrap; size: 20; color: SimpleTheme.textSecondary
                                text: !ed.fact ? "" : [
                                    (!ed.fact.minIsDefaultForType || !ed.fact.maxIsDefaultForType) ? qsTr("Range %1 – %2 %3").arg(ed.fact.minString).arg(ed.fact.maxString).arg(ed.fact.units) : "",
                                    SimpleReference.text(ed.fact) !== "" ? qsTr("reference %1 (%2)").arg(SimpleReference.text(ed.fact)).arg(SimpleReference.product) : "",
                                    ed.fact.enumStrings.length === 0 && ed.fact.bitmaskStrings.length === 0 && !ed.fact.typeIsString ? qsTr("step %1").arg(ed.stepOf(ed.fact)) : "",
                                    ed.fact.vehicleRebootRequired ? qsTr("needs a drone restart") : ""
                                ].filter(function(s) { return s !== "" }).join(" · ")
                            }
                            SButton {
                                visible: !!ed.fact && ed.fact.enumStrings.length === 0 && ed.fact.bitmaskStrings.length === 0
                                width: parent.width; kind: "primary"; text: qsTr("Save"); objectName: "paramSave"
                                enabled_: !ed.awaiting && !!ed.fact && valField.currentText !== "" && valField.currentText !== ed.fact.valueString
                                onClicked: ed.apply(valField.currentText)
                            }
                            SButton {      // list / bitmask: nothing is sent before Save (bug #41521)
                                visible: !!ed.fact && (ed.fact.enumStrings.length > 0 || ed.fact.bitmaskStrings.length > 0)
                                width: parent.width; kind: "primary"; text: qsTr("Save"); objectName: "paramSaveChoice"
                                enabled_: !ed.awaiting && ed.choiceChanged
                                onClicked: ed.fact.bitmaskStrings.length > 0 ? ed.applyBits() : ed.apply(ed.pick)
                            }
                            SButton {
                                visible: !!ed.fact && SimpleReference.refValue(ed.fact.name) !== undefined
                                width: parent.width; text: qsTr("Reset to reference"); objectName: "paramResetRef"
                                enabled_: { ed.rev; return !ed.awaiting && !!ed.fact && SimpleReference.differs(ed.fact) }
                                onClicked: { ed.apply(SimpleReference.refValue(ed.fact.name), true); ed.select(ed.fact) }
                            }
                        }
                    }
                }
            }
        }
    }
}

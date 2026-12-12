/****************************************************************************
 * AQGC Simple UI — S28 flight mode: Position hold / Altitude hold / Slow (Simple). Slow = ArduCopter mode 30 (Figma
 * v1.2 S28b 631:7632, user 2026-12-03) until the firmware has the SLOW_ON switch (S28 / S104 / S105, plan A).
 * Advanced mode (Figma S79 129:40949, 2026-11-17): every mode the drone offers, grouped by use, plain name + ArduPilot
 * name; modes without GPS hold (Stabilize, Acro, Sport, Drift) are orange and ask first; Return home / Land go to the
 * same slide-to-confirm sheets as in Simple.
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import "."

SPanel {
    id: sheet
    property var vehicle: null
    signal rtlRequested()
    signal landRequested()
    signal modeRefused(string title)
    readonly property bool _adv: QGroundControl.corePlugin.advancedMode
    title: _adv ? qsTr("Flight mode · all modes") : qsTr("Flight mode")
    width:  SimpleTheme.px(_adv ? 980 : 660)
    height: _adv ? Math.min(SimpleTheme.px(900), advFlick.contentHeight + SimpleTheme.px(130))
                 : simpleCol.implicitHeight + SimpleTheme.px(118)
    property string confirmMode: ""

    // ArduPilot names first, PX4 names second
    readonly property var _choices: [
        { names: ["Loiter", "Position"],      title: qsTr("Position hold"), detail: qsTr("Holds position and height when you let go of the sticks"), icon: "gps", rec: true },
        { names: ["Altitude Hold", "AltHold", "Altitude"], title: qsTr("Altitude hold"), detail: qsTr("Holds height only — the drone drifts with the wind"), icon: "drone" },
        // EU C2 low-speed mode the pilot can choose. Mode 30 limits the speed only while in it: return home, missions
        // and Go here fly at their normal speed (the text says so). Hidden when the drone answers "No such mode 30".
        { names: ["Slow"], title: qsTr("Low speed · max 3 m/s"), detail: qsTr("Only in this mode. Return home, missions and Go here fly at normal speed."), icon: "speed" }
    ]
    function _available(names) {
        if (!vehicle) return ""
        for (var i = 0; i < names.length; i++) if (vehicle.flightModes.indexOf(names[i]) !== -1 && !_refused[names[i]]) return names[i]
        return ""
    }

    // Tuleap bug #8378: the mode list comes from the firmware plugin, not from the drone, so it can offer a mode the
    // drone's firmware does not have (Slow = 30 only on newer company firmware: "No such mode 30"). A mode the drone
    // answers with "No such mode" (within 5 s of the request) is hidden for this drone and the pilot is told.
    property var    _refused: ({})               // mode name -> true
    property string _asked: ""
    property string _askedTitle: ""
    property real   _askedAt: 0
    // Mission (Auto) and AutoRTL fly mission items: refused with this text when not "" (tether, user 2026-12-09)
    property string autoBlockedText: ""
    // tether climb lock: Follow is refused (it climbs and moves away with its target); return home stays allowed as
    // the escape path (user 2026-12-10, review (14))
    property string climbBlockedText: ""
    // nothing is sent while the link is lost (round 10 backlog item 4; the fly screen also closes this sheet then)
    property bool   linkLost: false
    signal blocked(string reason)
    function _isMissionMode(n) { return n === "Auto" || n === "AutoRTL" || n === "Mission" || (!!vehicle && n === vehicle.missionFlightMode) }
    function _isClimbLocked(n) { return n === "Follow" }
    function _setMode(n, t) {
        if (linkLost) { blocked(qsTr("Link lost")); return }
        if (_isMissionMode(n) && autoBlockedText !== "") { blocked(autoBlockedText); return }
        if (_isClimbLocked(n) && climbBlockedText !== "") { blocked(climbBlockedText); return }
        _asked = n; _askedTitle = t; _askedAt = Date.now()
        vehicle.flightMode = n
    }
    // ArduCopter mode numbers by the names the APM plugin reports (ArduCopterFirmwarePlugin): the "No such mode N"
    // line must name the requested mode, not e.g. a mode an RC switch asked for (code review)
    readonly property var _copterModeNumbers: ({
        "Stabilize": 0, "Acro": 1, "Altitude Hold": 2, "Auto": 3, "Guided": 4, "Loiter": 5, "RTL": 6, "Circle": 7,
        "Land": 9, "Drift": 11, "Sport": 13, "Flip": 14, "Autotune": 15, "Position Hold": 16, "Brake": 17, "Throw": 18,
        "Avoid ADSB": 19, "Guided No GPS": 20, "Smart RTL": 21, "Flow Hold": 22, "Follow": 23, "ZigZag": 24,
        "SystemID": 25, "AutoRotate": 26, "AutoRTL": 27, "Turtle": 28, "Slow": 30 })
    function _onDroneText(text) {
        if (_asked === "" || Date.now() - _askedAt > 5000) return
        var m = /no such mode\s*(\d+)?/i.exec(text)
        if (!m) return
        var asked = _copterModeNumbers[_asked]
        if (m[1] !== undefined && asked !== undefined && Number(m[1]) !== asked) return
        var r = {}
        for (var k in _refused) r[k] = true
        r[_asked] = true
        _refused = r
        modeRefused(_askedTitle)
        _asked = ""
    }
    onVehicleChanged: { _refused = ({}); _asked = "" }
    // the drone took the requested mode: a later "No such mode" is not about it
    Connections {
        target: sheet.vehicle
        ignoreUnknownSignals: true
        function onFlightModeChanged() {
            Qt.callLater(function() { if (sheet._asked !== "" && sheet.vehicle && sheet.vehicle.flightMode === sheet._asked) sheet._asked = "" })
        }
    }
    Connections {
        target: sheet.vehicle
        ignoreUnknownSignals: true
        function onTextMessageReceived(uasid, componentid, severity, text, description) { sheet._onDroneText(text) }
    }

    // Advanced: groups of ArduCopter modes (names as the firmware plugin reports them)
    readonly property var _groups: [
        { t: qsTr("HOLDS POSITION (GPS)"), modes: [
            { n: "Loiter", t: qsTr("Position hold"), d: qsTr("Holds its place when you let go") },
            { n: "Position Hold", t: qsTr("Position hold (pilot)"), d: qsTr("Like position hold, with direct stick feel") },
            { n: "Brake", t: qsTr("Brake"), d: qsTr("Stops at once and holds") } ] },
        { t: qsTr("HEIGHT ONLY — DRIFTS WITH WIND"), modes: [
            { n: "Altitude Hold", t: qsTr("Altitude hold"), d: qsTr("Holds height, not position") },
            { n: "Stabilize", t: qsTr("Stabilize"), d: qsTr("No height or position hold"), warn: true } ] },
        { t: qsTr("EXPERT"), modes: [
            { n: "Acro", t: qsTr("Acro"), d: qsTr("Rate control, no self-levelling"), warn: true },
            { n: "Sport", t: qsTr("Sport"), d: qsTr("Rate control with height hold"), warn: true },
            { n: "Drift", t: qsTr("Drift"), d: qsTr("Car-like turns, no position hold"), warn: true } ] },
        { t: qsTr("AUTOMATIC"), modes: [
            { n: "Auto", t: qsTr("Mission"), d: qsTr("Flies the mission on the drone") },
            { n: "Guided", t: qsTr("Guided"), d: qsTr("Goes where the app sends it") },
            { n: "Follow", t: qsTr("Follow"), d: qsTr("Follows this device") },
            { n: "Circle", t: qsTr("Circle"), d: qsTr("Circles around a point") },
            { n: "ZigZag", t: qsTr("ZigZag"), d: qsTr("Flies back and forth between two points") } ] },
        { t: qsTr("RETURN AND LAND"), modes: [
            { n: "RTL", t: qsTr("Return home"), d: qsTr("Climbs, flies home, lands"), rtl: true },
            { n: "Smart RTL", t: qsTr("Smart return"), d: qsTr("Flies back the way it came") },
            { n: "AutoRTL", t: qsTr("Return after mission"), d: qsTr("Goes to the mission's landing") },
            { n: "Land", t: qsTr("Land"), d: qsTr("Lands where it is"), land: true } ] }
    ]
    // modes the drone offers that are not in a group (shown last)
    // Slow (mode 30) stays in OTHER until the firmware has SLOW_ON (Figma S79 note 2026-11-28, user option 1): EU C2
    // needs a low-speed mode the pilot can choose. With SLOW_ON (plan A, S104 / S105 switch) the row goes. Older
    // company firmware without mode 30 answers "No such mode 30": the row is then hidden for that drone (bug #8378).
    readonly property var _hidden: ({})
    readonly property var _others: {
        if (!vehicle) return []
        var known = {}
        for (var h in _hidden) known[h] = true
        for (var g = 0; g < _groups.length; g++) for (var m = 0; m < _groups[g].modes.length; m++) known[_groups[g].modes[m].n] = true
        var out = []
        for (var i = 0; i < vehicle.flightModes.length; i++) if (!known[vehicle.flightModes[i]]) out.push({ n: vehicle.flightModes[i], t: vehicle.flightModes[i], d: "" })
        return out
    }
    function _pick(m) {
        if (m.rtl) { sheet.closeRequested(); sheet.rtlRequested(); return }
        if (m.land) { sheet.closeRequested(); sheet.landRequested(); return }
        if (m.warn && confirmMode !== m.n) { confirmMode = m.n; return }
        confirmMode = ""
        _setMode(m.n, m.t)
        sheet.closeRequested()
    }
    onVisibleChanged: confirmMode = ""

    // ------------------------------------------------ Simple: three modes (S28 / S28b)
    Column {
        id: simpleCol
        visible: !sheet._adv
        width: parent.width
        spacing: SimpleTheme.px(14)
        Repeater {
            model: sheet._adv ? [] : sheet._choices
            Rectangle {
                readonly property string modeName: sheet._available(modelData.names)
                readonly property bool cur: !!sheet.vehicle && sheet.vehicle.flightMode === modeName
                visible: modeName !== ""
                width: parent.width; height: Math.max(SimpleTheme.px(99), textCol.implicitHeight + SimpleTheme.px(36)); radius: SimpleTheme.px(12)
                color: cur ? SimpleTheme.accentTint : SimpleTheme.surfaceRaised
                border.width: cur ? SimpleTheme.px(2) : 0
                border.color: SimpleTheme.brandGreen
                SIcon {
                    x: SimpleTheme.px(22); anchors.verticalCenter: parent.verticalCenter
                    name: modelData.icon; size: 40
                    color: parent.cur ? SimpleTheme.brandGreen : SimpleTheme.textPrimary
                }
                Column {
                    id: textCol
                    x: SimpleTheme.px(86); anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - SimpleTheme.px(86 + 80)
                    spacing: SimpleTheme.px(4)
                    Row {
                        spacing: SimpleTheme.px(10)
                        SText { text: modelData.title; size: 28; bold: true }
                        Rectangle {
                            visible: !!modelData.rec
                            anchors.verticalCenter: parent.verticalCenter
                            width: recText.implicitWidth + SimpleTheme.px(20); height: SimpleTheme.px(28); radius: height / 2
                            color: SimpleTheme.tint(SimpleTheme.ok)
                            SText { id: recText; anchors.centerIn: parent; text: qsTr("Recommended"); size: 18; bold: true; color: SimpleTheme.ok }
                        }
                    }
                    SText { width: parent.width; text: modelData.detail; size: 20; color: SimpleTheme.textSecondary; wrapMode: Text.WordWrap }
                }
                SIcon {
                    visible: parent.cur
                    anchors.right: parent.right; anchors.rightMargin: SimpleTheme.px(24); anchors.verticalCenter: parent.verticalCenter
                    name: "check"; size: 32; color: SimpleTheme.brandGreen
                }
                MouseArea { anchors.fill: parent; onClicked: { sheet._setMode(parent.modeName, modelData.title); sheet.closeRequested() } }
            }
        }
        Row {
            spacing: SimpleTheme.px(10)
            SIcon { name: "lock"; size: 24; color: SimpleTheme.textTertiary }
            SText { width: simpleCol.width - SimpleTheme.px(34); wrapMode: Text.WordWrap; size: 20; color: SimpleTheme.textTertiary
                    text: qsTr("Low speed appears only when the drone has it. Other flight modes are available in Advanced mode.") }
        }
    }

    // ------------------------------------------------ Advanced: all modes (S79)
    Flickable {
        id: advFlick
        visible: sheet._adv
        anchors.fill: parent
        clip: true
        contentHeight: advCol.height
        Column {
            id: advCol
            width: advFlick.width
            spacing: SimpleTheme.px(10)
            Repeater {
                model: sheet._adv ? sheet._groups.concat(sheet._others.length ? [{ t: qsTr("OTHER"), modes: sheet._others }] : []) : []
                Column {
                    readonly property var avail: modelData.modes.filter(function(m) { return sheet.vehicle && sheet.vehicle.flightModes.indexOf(m.n) !== -1 && !sheet._refused[m.n] })
                    visible: avail.length > 0
                    width: advCol.width
                    spacing: SimpleTheme.px(8)
                    SText { text: modelData.t; size: 20; medium: true; color: SimpleTheme.textSecondary }
                    Flow {
                        width: parent.width
                        spacing: SimpleTheme.px(10)
                        Repeater {
                            model: parent.parent.avail
                            Rectangle {
                                readonly property bool cur: sheet.vehicle && sheet.vehicle.flightMode === modelData.n
                                readonly property bool asking: sheet.confirmMode === modelData.n
                                width: (advCol.width - SimpleTheme.px(20)) / 3; height: SimpleTheme.px(122); radius: SimpleTheme.px(16)
                                color: asking ? SimpleTheme.tint(SimpleTheme.warn) : cur ? SimpleTheme.accentTint : SimpleTheme.surfaceRaised
                                border.width: cur || asking ? SimpleTheme.px(2) : 0; border.color: asking ? SimpleTheme.warn : SimpleTheme.brandGreen
                                Column {
                                    x: SimpleTheme.px(18); y: SimpleTheme.px(12); width: parent.width - SimpleTheme.px(36)
                                    Row {
                                        spacing: SimpleTheme.px(8)
                                        SIcon { visible: !!modelData.warn; name: "warn"; size: 26; color: SimpleTheme.warn; anchors.verticalCenter: parent.verticalCenter }
                                        SText { text: modelData.t; size: 26; bold: true }
                                    }
                                    SText { text: modelData.n; size: 18; color: SimpleTheme.textTertiary }
                                    SText { width: parent.width; size: 20; color: asking ? SimpleTheme.warn : SimpleTheme.textSecondary; elide: Text.ElideRight
                                            text: asking ? qsTr("No GPS hold. Tap again to change.") : modelData.d }
                                }
                                MouseArea { anchors.fill: parent; onClicked: sheet._pick(modelData) }
                            }
                        }
                    }
                }
            }
        }
    }
}

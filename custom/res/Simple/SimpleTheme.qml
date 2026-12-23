/****************************************************************************
 * AQGC Simple UI — design tokens (Figma "AQGC-simpler", collection "AQGC Simple")
 * Layout values are in design pixels of a 1920x1080 screen; use px() / fs().
 ****************************************************************************/
pragma Singleton
import QtQuick 2.12
import QGroundControl 1.0

QtObject {
    // Set by SimpleRoot from the window size (1920x1080 = 1.0)
    property real scale:        1.0
    // Settings > General > Text size (Large = 1.2)
    property real textScale:    1.0

    // Restart toast (SimpleRoot.showRestartNotice, Figma S60 / S101 notes 2026-11-19) is not shown when the screen
    // shows its own restart notice: ownRestartHints = pages open that do it for every value they change (count),
    // quietRestart = set around one change whose screen shows the note itself (the core reports it synchronously).
    property int  ownRestartHints: 0
    property bool quietRestart:    false

    function px(v)  { return Math.round(v * scale) }
    function fs(v)  { return Math.max(1, Math.round(v * scale * textScale)) }

    // Colors — v1.2 (Figma variable collection "v1.1 Color", mode "A · Block"; v1.2 Design System §2).
    // The old token names are kept; the Figma variable each one follows is in the comment.
    readonly property color bgBase:         "#0a0a0a"   // surface/app
    readonly property color surfaceGlass:   "#161616"   // surface/panel
    readonly property color surfaceRaised:  "#222222"   // surface/raised
    readonly property color surfaceControl: "#2e2e2e"   // surface/elevated (close buttons, secondary buttons)
    readonly property color line:           "#3a3a3a"   // border/strong
    readonly property color lineSoft:       "#262626"   // border/default
    readonly property color textPrimary:    "#ffffff"   // text/primary
    readonly property color textSecondary:  "#b3b3b3"   // text/secondary
    readonly property color textTertiary:   "#8a8a8a"   // text/muted
    readonly property color textOnAccent:   "#0a0a0a"   // text/onAccent: text and icons on a filled green (or orange) button
    readonly property color brandGreen:     "#2fcb7f"   // accent/primary
    readonly property color brandGreenDark: "#25a366"   // accent/primary, pressed
    readonly property color ok:             "#2fcb7f"   // status/ok
    readonly property color warn:           "#ff7a1a"   // status/warning
    readonly property color danger:         "#e5484d"   // status/critical
    readonly property color info:           "#5b8cff"   // status/info
    readonly property color textLink:       "#7ab0ff"
    readonly property color textDanger:     "#ff7a80"   // status/criticalText
    readonly property color recording:      "#e81c24"   // status/recording
    readonly property color mapHome:        "#a688ff"   // map/home: home point only, no other element is purple
    // v1.2 rules (Design System §8): current place (rail, category list) = accentTint fill + green text, no border;
    // selected choice (segment, option) = accentTint fill + 2 px green border + white text;
    // run button = filled green + textOnAccent. Alerts = dark panel + tint + 2 px status border, white text.
    readonly property color accentTint:     Qt.rgba(0.184, 0.796, 0.498, 0.16)  // accent/tint
    // tint/ok · tint/warning = 16 %, tint/critical · tint/info = 20 %
    function tint(c) { return withAlpha(c, Qt.colorEqual(c, danger) || Qt.colorEqual(c, info) ? 0.20 : 0.16) }
    readonly property color dim:            Qt.rgba(0, 0, 0, 0.40)            // behind a sheet or the open menu
    readonly property real  mapDim:         0.28                              // satellite map darkened 28 %

    // Fonts: Roboto, bundled in fonts/ and registered in QGCApplication::setLanguage().
    // Hangul falls back to Noto Sans KR, kana / kanji to Noto Sans JP (QFont substitution, set once for every
    // language); Latin and digits stay Roboto.
    // Some platforms register Roboto Medium as its own family "Roboto Medium".
    readonly property string fontFamily:        "Roboto"
    readonly property string fontFamilyMedium:  Qt.fontFamilies().indexOf("Roboto Medium") >= 0 ? "Roboto Medium" : "Roboto"

    // Layout rules (design px) — see Figma 00 Overview §8
    readonly property int topBarHeight:     96      // v1.2 status strip
    readonly property int railWidth:        112     // v1.2 navigation rail (left, under the status strip)
    readonly property int telemetryX:       136     // v1.2 HUD: rail + 24; left = flight, right = camera (decision 2026-11-13)
    readonly property int panelBottomMax:   910
    readonly property int touchMin:         96

    function withAlpha(c, a) { var q = Qt.lighter(c, 1.0); return Qt.rgba(q.r, q.g, q.b, a) }

    // Units on the plan screens (Tuleap bug #22586: heights and distances were always shown in metres). Values stay in
    // metres; these convert for display and back from a stepper. The unit system is set in Settings › General (it
    // applies after a restart, like every QGC unit).
    // Round 10 backlog (units): the core unit strings (QmlUnitsConversion ...UnitsString) are CONSTANT, so a binding keeps
    // the unit of the moment it was made, while the core conversions read the setting at every call. Changed at run
    // time (Settings › General), S38 / S36 showed "m" steps and presets but converted feet: the "120 m" preset sent
    // 36.6 m. Unit, text and conversion here all follow the unit setting itself (1 = metres, 0 = feet), so bindings that
    // call these functions update together; values stay in metres.
    readonly property var _uc: QGroundControl.unitsConversion
    readonly property var _us: QGroundControl.settingsManager ? QGroundControl.settingsManager.unitsSettings : null
    readonly property bool vMetric: !_us || Number(_us.verticalDistanceUnits.rawValue) === 1
    readonly property bool hMetric: !_us || Number(_us.horizontalDistanceUnits.rawValue) === 1
    readonly property real _ft: 0.3048
    function vUnit()   { return vMetric ? "m" : "ft" }
    function hUnit()   { return hMetric ? "m" : "ft" }
    function toV(m)    { return vMetric ? Number(m) : Number(m) / _ft }
    function fromV(d)  { return vMetric ? Number(d) : Number(d) * _ft }
    function toH(m)    { return hMetric ? Number(m) : Number(m) / _ft }
    function fromH(d)  { return hMetric ? Number(d) : Number(d) * _ft }
    // Speed and live vehicle values (user report 2026-12-22: m <-> ft changed only after a restart on the fly screen).
    // A Fact's cooked value and units are fixed when the Fact is made (at start), so the fly screen converts the raw SI
    // value itself with the unit setting of now. speedUnits: 0 ft/s, 1 m/s, 2 mph, 3 km/h, 4 kn.
    readonly property int speedIdx: _us && _us.speedUnits ? Number(_us.speedUnits.rawValue) : 1
    function sUnit()   { return ["ft/s", "m/s", "mph", "km/h", "kn"][speedIdx] || "m/s" }
    function toS(mps)  { var k = [1 / _ft, 1, 2.236936, 3.6, 1.943844][speedIdx]; return Number(mps) * (k === undefined ? 1 : k) }
    // { n: number in the unit of now, u: unit } from a distance or speed Fact (height = vertical setting, horizontal =
    // true for distances); other units as the Fact cooks them. Fact has no rawUnits property in QML: the cooked unit
    // (fixed at start) tells the kind, and rawValue is always metres / metres per second for these.
    function live(f, horizontal) {
        if (!f) return { n: NaN, u: "" }
        var cu = String(f.units || "")
        var r = Number(f.rawValue)
        if (cu === "m" || cu === "ft") return horizontal ? { n: toH(r), u: hUnit() } : { n: toV(r), u: vUnit() }
        if (["m/s", "ft/s", "mph", "km/h", "kn"].indexOf(cu) >= 0) return { n: toS(r), u: sUnit() }
        return { n: Number(f.value), u: cu }
    }
    // whole numbers with the unit, "—" for no value
    function vText(m)  { return isFinite(m) ? Math.round(toV(m)) + " " + vUnit() : "—" }
    function hText(m)  { return isFinite(m) ? Math.round(toH(m)) + " " + hUnit() : "—" }
    // stepper step for a step given in metres: 5 m = 15 ft, 10 m = 35 ft, 1 m = 3 ft
    function vStep(mStep) { return _unitStep(toV(mStep)) }
    function hStep(mStep) { return _unitStep(toH(mStep)) }
    function _unitStep(s) { return s < 5 ? Math.max(1, Math.round(s)) : Math.round(s / 5) * 5 }
    // area and route length as on the saved-missions list (ha / km or ac / mi)
    function areaText(m2) { return !isFinite(m2) ? "—" : hUnit() === "m" ? (m2 / 10000).toFixed(1) + " ha" : (m2 / 4046.86).toFixed(1) + " ac" }
    // a folder for people: Android "/storage/emulated/0/Ales QGC/Logs" → "Tablet storage › Ales QGC › Logs" (bug #41569)
    function folderText(p) {
        var s = String(p || "")
        var m = s.match(/^\/storage\/emulated\/\d+\/?(.*)$/) || s.match(/^\/sdcard\/?(.*)$/)
        if (!m) return s
        var parts = m[1].split("/").filter(function(x) { return x !== "" })
        return [qsTr("Tablet storage")].concat(parts).join(" › ")
    }
    function longText(m)  { return !isFinite(m) ? "—" : hUnit() === "m" ? (m / 1000).toFixed(1) + " km" : (m / 1609.34).toFixed(1) + " mi" }

    // Unit system used by Settings › General and the first-start welcome (S57).
    // Metric: m, m, ha, m/s, °C · Imperial: ft, ft, acres, mph, °F (UnitsSettings enum values)
    // The classic "requires restart" popup is suppressed; callers show their own plain hint.
    // Returns true when something changed.
    function applyUnitSystem(units, metric) {
        var rg = [ [units.horizontalDistanceUnits, metric ? 1 : 0],
                   [units.verticalDistanceUnits,   metric ? 1 : 0],
                   [units.areaUnits,               metric ? 3 : 4],
                   [units.speedUnits,              metric ? 1 : 2],
                   [units.temperatureUnits,        metric ? 0 : 1] ]
        var changed = false
        for (var i = 0; i < rg.length; i++) {
            var f = rg[i][0]
            if (f.rawValue !== rg[i][1]) {
                f._setIgnoreQGCRebootRequired(true)
                f.rawValue = rg[i][1]
                f._setIgnoreQGCRebootRequired(false)
                changed = true
            }
        }
        return changed
    }
}

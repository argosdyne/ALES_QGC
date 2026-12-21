pragma Singleton
/****************************************************************************
 * AQGC Simple UI — company reference parameters (user 2026-11-18, Figma S60 / S84 notes).
 * Source: docs/REF_45_SC_AQ3F_reference.param ("NAME,value" per line), bundled as qrc:/simple/reference/AQUILA-3F.param.
 * Used for every connected ArduCopter until there are files per product. Values that differ on every unit
 * (calibration offsets / scales, RC ranges, AHRS trim, device IDs, statistics, learned hover throttle) are never compared.
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0

QtObject {
    id: ref
    readonly property string product: "AQUILA-3F"
    readonly property string source:  "qrc:/simple/reference/AQUILA-3F.param"
    // Flight time of one battery for the S39 battery check (bug #40947, user 2026-12-08: product flight time).
    // Product catalogue: AQUILA series max. flight time 59 min without payload (company decision 2026-11-16).
    // The drone reports no current (reference BATT_MONITOR 3) and QGC has no consumption data for ArduPilot.
    readonly property real flightTimeMin: 59

    // Usable minutes of one battery for the plan's vehicle: company drones (ArduPilot multirotor, same rule as the top
    // bar product name) only, minus the Low battery announce reserve (default 30 %, as the core estimate). 0 = unknown.
    function usableMin(mission) {
        var v = mission && mission.masterController ? mission.masterController.managerVehicle : null
        if (!v || !v.apmFirmware || !v.multiRotor) return 0
        var reserve = Number(QGroundControl.settingsManager.appSettings.batteryPercentRemainingAnnounce.rawValue)
        return flightTimeMin * (100 - reserve) / 100
    }
    // Batteries the mission needs: the core estimate when a firmware gives one, else the product flight time; -1 = unknown.
    // Every Simple screen uses this (S39, plan summaries, scan settings, waypoint editor), not batteriesRequired directly.
    function batteries(mission) {
        if (!mission) return -1
        if (mission.batteriesRequired > 0) return mission.batteriesRequired
        var u = usableMin(mission), t = mission.missionTime / 60
        return u > 0 && t > 0 ? Math.ceil(t / u) : -1
    }
    // Battery left at landing of a one-battery mission, % of a full battery (product flight time); NaN = not estimated
    // (S41 "about N % left at landing", bug #41554)
    function leftAtLandingPct(mission) {
        if (!mission || usableMin(mission) <= 0 || !(mission.missionTime > 0)) return NaN
        var pct = 100 - mission.missionTime / 60 / flightTimeMin * 100
        return pct > 0 ? pct : NaN
    }
    property var  values: ({})                // NAME → number
    property int  count: 0
    property bool loaded: false

    // per-unit or learned values: not part of the comparison
    // (a RegExp in a property var does not survive in Qt 5 QML: keep it inside a function)
    // Also left out (code review round 3 #2, round 4 #13): the battery monitor calibration of each power module
    // (BATT[2-9A-G]_VOLT_MULT, AMP_PERVLT, AMP_OFFSET, VLT_OFFSET), COMPASS_MOTCT with its MOT_X/Y/Z, the learned declination COMPASS_DEC, and FENCE / MIS / RALLY_TOTAL (the
    // number of items stored on the drone: "reset to reference" would have cleared its mission, fence or rally points)
    function perUnit(name) { return /^(AHRS_TRIM_[XYZ]|BARO_GND_TEMP|BARO_ALT_OFFSET|BARO\d_(DEVID|GND_PRESS)|BATT[0-9A-G]?_SERIAL_NUM|BATT[0-9A-G]?_(VOLT_MULT|AMP_PERVLT|AMP_OFFSET|VLT_OFFSET)|COMPASS_DEC|(FENCE|MIS|RALLY)_TOTAL|BRD_SERIAL_NUM|COMPASS_(DEV_ID\d?|DIA\d?_[XYZ]|ODI\d?_[XYZ]|OFS\d?_[XYZ]|MOT\d?_[XYZ]|MOTCT|PRIO\d_ID|SCALE\d?)|INS_(ACC|GYR)\d?_ID|INS_(ACC|GYR)\d?_CALTEMP|INS_(ACC|GYR)\d?(OFFS|SCAL)_[XYZ]|INS_TCAL\d?_\w+|RC\d+_(MIN|MAX|TRIM)|STAT_\w+|FORMAT_VERSION|MOT_THST_HOVER|SYSID_THISMAV)$/.test(name) }

    function compared(name) { return values[name] !== undefined && !perUnit(name) }
    function refValue(name)  { return compared(name) ? values[name] : undefined }
    // true when the fact has a reference value and differs from it
    function differs(fact) {
        if (!fact || !loaded) return false
        var r = refValue(fact.name)
        if (r === undefined) return false
        var v = Number(fact.rawValue)
        if (isNaN(v)) return false
        return Math.abs(v - r) > Math.max(1e-6, 1e-4 * Math.abs(r))
    }
    function text(fact) {
        var r = fact ? refValue(fact.name) : undefined
        if (r === undefined) return ""
        // the file holds raw values: show them in the display units (every ArduPilot unit conversion is a factor)
        var plain = fact.enumStrings.length > 0 || fact.bitmaskStrings.length > 0 || fact.units === ""
        if (plain) return String(r)
        var c = cooked(fact, r)
        return isNaN(c) ? String(r) : String(Number(c.toFixed(Math.max(0, fact.decimalPlaces)))) + " " + fact.units
    }
    // A raw (parameter unit) value in the fact's display unit, NaN when the conversion is not known. The app's unit
    // conversions are factors, except °C -> °F (+32): a ratio of the current values gave a wrong °F value (review
    // 2026-12-09). A current value of 0 shows no factor.
    function cooked(fact, r) {
        if (fact.units === "F") return r * 9 / 5 + 32
        var rawNow = Number(fact.rawValue), shown = Number(fact.value)
        if (rawNow === 0 || !isFinite(rawNow) || !isFinite(shown)) return NaN
        return rawNow === shown ? r : r * shown / rawNow
    }

    // S60 confirm: the index of a list value v in fact.enumValues, -1 when it is not one of the choices. Not through
    // enumIndex / enumStringValue: for a value off the list the core adds an "Unknown: n" choice to the parameter
    // (review 2026-12-09 (2)). The S60 row asks the core for its enumIndex first, so such a choice may already be in the
    // list: it is no name of the value (review 2026-12-09 (3)). It is told by its form, not by the current translation
    // (the core wrote it in the language of that moment; review 2026-12-09 (4)): "<word>: <its own value>" with no
    // digit before the colon, and only in the run of such choices at the end of the list (the core appends them), so a
    // real label such as "Ratio 1:1" stays a name (review 2026-12-09 (5)).
    // Values match within 1e-6 like the core's enumIndex (a float parameter is not exactly its listed value; review
    // 2026-12-09 (4), pre-existing). The lists are copies per read: read once.
    function enumIndexOf(fact, v) {
        var vals = fact.enumValues, strs = fact.enumStrings
        var want = Number(v)
        function same(a) { return a === v || Math.abs(Number(a) - want) < 1e-6 }
        function unknownForm(k) {
            var t = String(strs[k] === undefined ? "" : strs[k])
            var c = Math.max(t.lastIndexOf(":"), t.lastIndexOf("："))
            if (c <= 0 || /[0-9]/.test(t.slice(0, c))) return false
            var n = t.slice(c + 1).trim()
            return n !== "" && !isNaN(Number(n)) && Math.abs(Number(n) - Number(vals[k])) < 1e-6
        }
        var tail = vals.length
        while (tail > 0 && unknownForm(tail - 1)) tail--
        for (var k = 0; k < vals.length; k++) if (same(vals[k]) && k < tail) return k
        return -1
    }

    // ARMING_CHECK (S84 / S75): the reference value is "normal". bitValues = fact.bitmaskValues (without 1 = All).
    function armingFull(bitValues) { var f = 0; for (var i = 0; i < bitValues.length; i++) if (Number(bitValues[i]) !== 1) f |= Number(bitValues[i]); return f }
    function armingEffective(value, bitValues) { return (Number(value) & 1) ? armingFull(bitValues) : Number(value) }
    function armingReference() { var r = values["ARMING_CHECK"]; return r === undefined ? 1 : r }
    // checks the reference has on but the drone has off
    function armingMissing(value, bitValues) {
        return armingEffective(armingReference(), bitValues) & ~armingEffective(value, bitValues)
    }

    function _load() {
        var x = new XMLHttpRequest()
        x.open("GET", source, false)               // small file in the resources: read once, synchronously
        x.send()
        var v = {}, n = 0
        var lines = String(x.responseText).split(/\r?\n/)
        for (var i = 0; i < lines.length; i++) {
            var l = lines[i].trim()
            if (l === "" || l.charAt(0) === "#") continue
            var c = l.indexOf(",")
            if (c < 1) continue
            var num = Number(l.substring(c + 1))
            if (isNaN(num)) continue
            v[l.substring(0, c).trim()] = num; n++
        }
        values = v; count = n; loaded = n > 0
    }
    Component.onCompleted: _load()
}

/****************************************************************************
 * AQGC Simple UI — vehicle state used by the state rules (Figma 02 Flows › C)
 ****************************************************************************/
import QtQuick 2.12
import QGroundControl 1.0
import QGroundControl.FactSystem 1.0
import Qt.labs.settings 1.0

QtObject {
    id: s
    property var vehicle: null

    readonly property bool   present:       !!vehicle
    readonly property bool   lost:          present && vehicle.vehicleLinkManager.communicationLost
    readonly property bool   connected:     present && !lost
    readonly property bool   paramsReady:   connected && vehicle.parameterManager.parametersReady
    readonly property bool   armed:         present && vehicle.armed
    readonly property bool   flying:        present && vehicle.flying
    readonly property string mode:          present ? vehicle.flightMode : ""
    // plain mode name for the top bar (Figma S04 "Position hold", not the firmware name "Loiter"; bug #41524). Same
    // words as the flight mode sheet (S28 / S79); a mode not listed keeps the firmware name.
    readonly property string modeTitle: modeTitleOf(mode)
    function modeTitleOf(n) {
        switch (n) {
        case "Loiter": case "Position":                   return qsTr("Position hold")
        case "Position Hold":                             return qsTr("Position hold (pilot)")
        case "Brake":                                     return qsTr("Brake")
        case "Altitude Hold": case "AltHold": case "Altitude": return qsTr("Altitude hold")
        case "Stabilize": case "Stabilized":              return qsTr("Stabilize")
        case "Acro":                                      return qsTr("Acro")
        case "Sport":                                     return qsTr("Sport")
        case "Drift":                                     return qsTr("Drift")
        case "Auto": case "Mission":                      return qsTr("Mission")
        case "Guided":                                    return qsTr("Guided")
        case "Follow": case "Follow Me":                  return qsTr("Follow")
        case "Circle":                                    return qsTr("Circle")
        case "ZigZag":                                    return qsTr("ZigZag")
        case "RTL": case "Return":                        return qsTr("Return home")
        case "Smart RTL":                                 return qsTr("Smart return")
        case "AutoRTL":                                   return qsTr("Return after mission")
        case "Land":                                      return qsTr("Land")
        case "Slow":                                      return qsTr("Low speed · max 3 m/s")
        }
        return n
    }
    readonly property bool   returning:     present && armed && (mode === vehicle.rtlFlightMode || mode === vehicle.smartRTLFlightMode)
    readonly property bool   landing:       present && armed && (vehicle.landing || mode === vehicle.landFlightMode)
    readonly property bool   missionActive: present && flying && mode === vehicle.missionFlightMode
    readonly property bool   paused:        present && flying && mode === vehicle.pauseFlightMode
    readonly property bool   hasMission:    present && globals.planMasterControllerFlyView && globals.planMasterControllerFlyView.missionController.visualItems.count > 1

    // Round 10 backlog #0 (user 2026-12-11): the last emergency stop of any path (S118, S78 More, S119 controller combo,
    // gamepad button). Core Vehicle.emergencyStopState: 0 none, 1 sent (resent every second, at most 5 s), 2 stopped,
    // 3 refused, 4 no answer. "Stopped" only on the drone's answer or a disarm, never when it is only sent.
    readonly property int    estopState:    present ? (vehicle.emergencyStopState || 0) : 0
    function estopText(state) {
        switch (state) {
        case 1: return qsTr("Emergency stop sent — waiting for the drone…")
        case 2: return qsTr("Motors stopped")
        case 3: return qsTr("The drone refused the emergency stop. The motors may still run — try again.")
        case 4: return qsTr("No answer to the emergency stop. The motors may still run — try again.")
        }
        return ""
    }

    // Battery
    readonly property var    battery:       present && vehicle.batteries.count > 0 ? vehicle.batteries.get(0) : null
    readonly property real   batteryPct:    battery ? Number(battery.percentRemaining.rawValue) : NaN
    // minutes of flight left as the drone reports it (BATTERY_STATUS time_remaining); NaN when not reported
    readonly property real   batteryMinutes: battery && battery.timeRemaining && Number(battery.timeRemaining.rawValue) > 0 ? Math.floor(Number(battery.timeRemaining.rawValue) / 60) : NaN
    // "≈ 21 min" (Figma S01); "< 1 min" under a minute (not "≈ 0 min"); empty when the drone does not report it,
    // not "≈ --:--:--" (bug #41569)
    readonly property string batteryLeftText: isNaN(batteryMinutes) ? "" : batteryMinutes < 1 ? qsTr("< 1 min") : qsTr("≈ %1 min").arg(batteryMinutes)
    // S02 battery row (bug #41543): the limit only when it blocks; the drone's time left when it reports one
    function batteryCheckText() {
        if (isNaN(batteryPct)) return qsTr("The drone does not report the battery level — check the battery yourself before take-off")
        var p = Math.round(batteryPct)
        if (batteryPct <= 30)   return qsTr("%1 % — at least 30 % needed to take off").arg(p)
        if (batteryMinutes >= 1) return qsTr("%1 % · enough for about %2 min").arg(p).arg(batteryMinutes)
        if (batteryMinutes >= 0) return qsTr("%1 % · less than 1 min of flight left").arg(p)
        return qsTr("%1 %").arg(p)
    }
    // low battery banner detail, in minutes like the top bar (bug #41569)
    function batteryLowDetail() {
        return batteryMinutes >= 1 ? qsTr("About %1 min of flight left.").arg(batteryMinutes)
             : batteryMinutes >= 0 ? qsTr("Less than 1 min of flight left.")
             : qsTr("Bring the drone back while there is enough battery.")
    }
    readonly property string batteryLevel:  isNaN(batteryPct) ? "off" : batteryPct <= 20 ? "danger" : batteryPct <= 30 ? "warn" : "ok"

    // GPS
    readonly property int    gpsCount:      present ? Number(vehicle.gps.count.rawValue) : 0
    readonly property int    gpsLock:       present ? Number(vehicle.gps.lock.rawValue) : 0
    readonly property real   gpsHdop:       present ? Number(vehicle.gps.hdop.rawValue) : NaN
    readonly property string gpsQuality:    !present || gpsLock < 3 ? qsTr("No fix") : gpsLock >= 6 ? qsTr("RTK") : (gpsHdop > 2 || gpsCount < 8) ? qsTr("Weak") : qsTr("Good")
    readonly property string gpsLevel:      !present ? "off" : gpsLock < 3 ? "danger" : gpsQuality === qsTr("Weak") ? "warn" : "ok"

    // Link (RC / telemetry RSSI when the radio reports it, otherwise connection state)
    // RC RSSI 0-100; 0 = no signal (user 2026-12-08, code review 8 L3), 255 / out of range = not reported (-1)
    readonly property int    rssi:          present ? (vehicle.rcRSSI >= 0 && vehicle.rcRSSI <= 100 ? vehicle.rcRSSI : -1) : -1
    // S123: C2 link quality from the drone link (core Vehicle: last 5 s packet loss, SiK RSSI dBm or RC RSSI, hysteresis)
    readonly property bool   linkWeak:      present && !lost && vehicle.linkQualityWarning
    readonly property bool   linkVeryWeak:  present && !lost && vehicle.linkQualityCritical
    readonly property real   linkLossPct:   present && vehicle.linkLossRecentPercent !== undefined ? vehicle.linkLossRecentPercent : -1
    readonly property string linkText:      !present ? qsTr("None") : lost ? qsTr("Lost") : linkVeryWeak ? qsTr("Very weak") : linkWeak ? qsTr("Weak")
                                          : rssi < 0 ? qsTr("Connected") : rssi >= 60 ? qsTr("Strong") : rssi >= 30 ? qsTr("Fair") : qsTr("Weak")
    readonly property string linkLevel:     !present ? "off" : (lost || linkVeryWeak) ? "danger" : (linkWeak || (rssi >= 0 && rssi < 30)) ? "warn" : "ok"

    // Remote ID
    readonly property var    rid:           present ? vehicle.remoteIDManager : null
    readonly property bool   ridAvailable:  !!rid && QGroundControl.settingsManager.remoteIDSettings.enable.rawValue
    readonly property bool   ridGood:       ridAvailable && rid.armStatusGood && rid.commsGood
    readonly property string ridLevel:      !ridAvailable ? "off" : ridGood ? "ok" : "danger"

    // Geofence state in flight (S121; the classic toolbar FENCE ON / OFF / PARAMS MISSING). On / off from the drone's
    // SYS_STATUS geofence bit, so a fence turned on by an RC switch or FENCE_AUTOENABLE shows too; FENCE_ENABLE otherwise.
    readonly property int    _gfBit:        1048576     // MAV_SYS_STATUS_GEOFENCE
    readonly property bool   fenceReported: present && (vehicle.sensorsPresentBits & _gfBit) !== 0
    readonly property bool   fenceOn:       present && (fenceReported ? (vehicle.sensorsEnabledBits & _gfBit) !== 0 : vehicle.geoFenceActive)
    readonly property bool   fenceMissing:  present && vehicle.geoFenceParamsMissing
    readonly property bool   fenceBreach:   {
        if (!present) return false
        void vehicle.fcFenceBreachCount; void vehicle.geoFenceAlertTier       // re-read on every FC fence report
        return vehicle.geoFenceBreached || (typeof vehicle.fenceStatusBreached === "function" && vehicle.fenceStatusBreached())
    }
    // round 10 item 45 (user 2026-12-13): the last fence / rally upload or clear failed, so what the drone holds is not
    // confirmed (the app keeps its last copy for Go here / Set home); S121 offers "Read again"
    readonly property var    _flyPlan:      globals.planMasterControllerFlyView
    readonly property bool   fenceNotConfirmed: present && !!_flyPlan && ((!!_flyPlan.geoFenceController && _flyPlan.geoFenceController.copyNotConfirmed)
                                                                       || (!!_flyPlan.rallyPointController && _flyPlan.rallyPointController.copyNotConfirmed))
    readonly property string fenceLevel:    !present ? "off" : fenceBreach ? "danger" : fenceMissing || !fenceOn || fenceNotConfirmed ? "warn" : "ok"
    readonly property string fenceText:     !present ? "—" : fenceBreach ? qsTr("Breach") : fenceMissing || fenceNotConfirmed ? qsTr("Check") : fenceOn ? qsTr("On") : qsTr("Off")
    function fenceParam(n) { return _fenceParam(n) }

    // Pre-flight readiness (S02)
    readonly property bool   homeSet:       present && vehicle.homePosition.isValid
    readonly property bool   sensorsOk:     present && (vehicle.readyToFlyAvailable ? vehicle.readyToFly : vehicle.sensorsUnhealthyBits === 0)
    // Remote ID blocks take-off when it is turned on (Settings › Remote ID) but the module is not broadcasting (S02, S47)
    // Flight zones (decision 2026-11-15): taking off inside a prohibited zone or a "do not enter" zone is blocked;
    // authorisation and warn-only zones are a caution. Checked once a second (2D, FlightZoneManager.zoneAt).
    property var             zoneHere:      null
    readonly property bool   zoneBlocked:   !!zoneHere && (zoneHere.zoneClass === 1 || zoneHere.noEntry)
    readonly property bool   zoneCaution:   !!zoneHere && !zoneBlocked && (zoneHere.zoneClass === 2 || zoneHere.zoneClass === 4)
    // no official zone data loaded where the drone is (no file, download failed, map zoomed out): unknown, a caution
    // (code review 2026-12-04: "No restricted zone here" was shown without data)
    property bool            zoneDataHere:  false
    readonly property bool   zoneUnknown:   present && !armed && !zoneDataHere
    property Timer _zoneTimer: Timer {
        interval: 1000; repeat: true; triggeredOnStart: true
        running: present && !armed && typeof mainWindow !== "undefined" && !!mainWindow.flightZoneManager
        onTriggered: {
            zoneHere = vehicle.coordinate.isValid ? mainWindow.flightZoneManager.zoneAt(vehicle.coordinate) : null
            zoneDataHere = vehicle.coordinate.isValid && mainWindow.flightZoneManager.officialDataCovers([vehicle.coordinate])
        }
        onRunningChanged: if (!running) { zoneHere = null; zoneDataHere = false }
    }
    // In flight: is official zone data loaded where the drone is? False after a failed download for the area it flies
    // into (the old area's zones stay; code review 10 #29): the fly screen says so.
    property bool            zoneDataAirborne: true
    property Timer _zoneAirTimer: Timer {
        interval: 2000; repeat: true
        running: present && armed && typeof mainWindow !== "undefined" && !!mainWindow.flightZoneManager
        onTriggered: zoneDataAirborne = !vehicle.coordinate.isValid || mainWindow.flightZoneManager.officialDataCovers([vehicle.coordinate])
        onRunningChanged: if (!running) zoneDataAirborne = true
    }
    // Tether profile (S11/S16): product profile "Tether" (set in Advanced › General) with the SAFE-T station switched on.
    // Ground power must be on before take-off (S16).
    readonly property var    tetherStation: QGroundControl.corePlugin.elistairStationManager
    readonly property bool   tetherProfile: Number(QGroundControl.corePlugin.settings.simpleProductProfile.rawValue) === 2
    readonly property bool   tethered:      tetherProfile && !!tetherStation && tetherStation.enabled
    // powerOn is the app's last command once Power on was pressed: the watts the station reports say whether power
    // really goes up the cable (an open interlock or e-stop delivers 0 W and raises no alarm; code review 10 #24)
    readonly property bool   tetherPowerDelivered: tethered && tetherStation.powerWatts > 0
    readonly property bool   tetherPowerOk: tethered && tetherStation.connected && tetherStation.hasMonitoring && tetherStation.powerOn && tetherPowerDelivered && !tetherStation.noPower
    readonly property bool   _tetherNoWatts: tethered && tetherStation.connected && tetherStation.hasMonitoring && tetherStation.powerOn && !tetherPowerDelivered
    readonly property string tetherLevel:   !tethered ? "off" : tetherPowerOk ? "ok" : tetherStation.noPower || tetherStation.linkLost || _tetherNoWatts ? "danger" : "warn"
    readonly property string tetherText:    !tethered ? "" : tetherStation.noPower ? qsTr("No power") : tetherStation.linkLost ? qsTr("Station lost")
                                          : !(tetherStation.connected && tetherStation.hasMonitoring) ? qsTr("No station")
                                          : !tetherStation.powerOn ? qsTr("Power off") : _tetherNoWatts ? qsTr("No power delivered") : qsTr("Power OK")

    // user 2026-12-09: no mission start / resume / continue / fly-from-waypoint while the drone is on the tether. The app
    // cannot see the cable itself: "on the tether" = the station answers and power goes up the cable (W > 0); a station
    // that does not answer = attachment unknown = also off. "" = missions allowed.
    // the station's length alarm (cable lock, Go here reach), kept per station address: the station refuses settings
    // reads while armed / flying / above 200 W, and a reconnect or an app restart clears them (review 2026-12-09 (13))
    property Settings _tetherMem: Settings { category: "SimpleTether"; property string lengthAlarms: "{}" }
    readonly property string _tetherKey: tetherStation && tetherStation.stationAddress !== undefined
                                         ? tetherStation.stationAddress + ":" + tetherStation.stationPort : ""
    readonly property real   _liveLengthAlarm: tetherStation && tetherStation.stationSettings && tetherStation.stationSettings.lengthAlarm !== undefined
                                               ? Number(tetherStation.stationSettings.lengthAlarm) : NaN
    function _storedLengthAlarm(key, json) {
        try { var m = JSON.parse(json); return key !== "" && m[key] > 0 ? Number(m[key]) : NaN } catch (e) { return NaN }
    }
    // the station answered a settings read in this connection (cleared on a disconnect): its value counts, 0 = no alarm
    // set = unknown, and the value kept for this address is dropped (review 2026-12-10 (15) I1)
    readonly property bool   _liveLengthRead: !isNaN(_liveLengthAlarm)
    on_LiveLengthAlarmChanged: {
        if (isNaN(_liveLengthAlarm) || _tetherKey === "") return       // not _liveLengthRead: it may not be updated yet here
        var m = {}
        try { m = JSON.parse(_tetherMem.lengthAlarms) } catch (e) { m = {} }
        if (_liveLengthAlarm > 0) {
            if (m[_tetherKey] === _liveLengthAlarm) return
            m[_tetherKey] = _liveLengthAlarm
        } else {
            if (m[_tetherKey] === undefined) return
            delete m[_tetherKey]
        }
        _tetherMem.lengthAlarms = JSON.stringify(m)
    }
    readonly property real   tetherLengthAlarm: _liveLengthRead ? (_liveLengthAlarm > 0 ? _liveLengthAlarm : NaN)
                                                                : _storedLengthAlarm(_tetherKey, _tetherMem.lengthAlarms)
    readonly property bool   _tetherAnswers: tethered && tetherStation.connected && tetherStation.hasMonitoring
    // review 2026-12-09 (13), user: always off while a tethered drone flies (0 W = ground power lost or e-stop, the drone is
    // still on the cable)
    readonly property string tetherMissionBlock: !tethered ? ""
                                               : flying ? qsTr("Missions are off while a tethered drone flies.")
                                               : !_tetherAnswers ? qsTr("Missions are off: the tether station does not answer.")
                                               : tetherStation.powerWatts > 0 ? qsTr("Missions are off while the drone is on the tether (ground power delivered).") : ""

    readonly property bool   readyToTakeOff: connected && !armed && sensorsOk && gpsLock >= 3 && (isNaN(batteryPct) || batteryPct > 30)
                                             && (!ridAvailable || ridGood) && !zoneBlocked && (!tethered || tetherPowerOk)
    // red rows of the S02 pre-flight check (same conditions as readyToTakeOff; top bar "%n items to fix")
    readonly property int    takeoffBlockers: (connected ? 0 : 1) + (gpsLock >= 3 ? 0 : 1) + (isNaN(batteryPct) || batteryPct > 30 ? 0 : 1)
                                             + (sensorsOk ? 0 : 1) + (!ridAvailable || ridGood ? 0 : 1) + (zoneBlocked ? 1 : 0)
                                             + (tethered && !tetherPowerOk ? 1 : 0)

    // Height limit of everything the app sends (S03, S36, S38, tether, plan heights, S39, return altitude; code review
    // round 5 #12): the app's Maximum altitude, lowered to the drone's altitude fence (FENCE_ALT_MAX - FENCE_MARGIN)
    // while FENCE_ENABLE = 1 and FENCE_TYPE has the altitude bit. ArduCopter refuses a Go here above FENCE_ALT_MAX
    // (DO_REPOSITION FAILED) and drops such an altitude target without an answer (SITL Z01.08).
    // The parameters come through a FactPanelController made once parameters are ready, rebuilt for another drone.
    // S81: tells the drone that the RC is being calibrated and checks that it heard it (code review round 6 #1)
    property SimpleRcCal rcCal: SimpleRcCal { vehicle: s.vehicle }
    property SFactLoader _fenceFpc: SFactLoader {      // built again for another drone (round 5 cut V18)
        vehicle: s.connected ? s.vehicle : null
        when: !!s.vehicle && s.vehicle.apmFirmware
    }
    function _fenceParam(n) { var f = _fenceFpc.item; return f && f.parameterExists(-1, n) ? f.getParameterFact(-1, n, false) : null }
    readonly property var    _fenceEnable: _fenceFpc.item ? _fenceParam("FENCE_ENABLE")  : null
    readonly property var    _fenceType:   _fenceFpc.item ? _fenceParam("FENCE_TYPE")    : null
    // the drone's own waypoint speed (WPNAV_SPEED, cm/s): a mission point without its own speed flies at it (bug #41574)
    readonly property var    _wpnavSpeed:  _fenceFpc.item ? _fenceParam("WPNAV_SPEED")   : null
    readonly property real   wpSpeedMps:   _wpnavSpeed ? Number(_wpnavSpeed.rawValue) / 100 : NaN
    readonly property var    _fenceAltMax: _fenceFpc.item ? _fenceParam("FENCE_ALT_MAX") : null
    readonly property var    _fenceMargin: _fenceFpc.item ? _fenceParam("FENCE_MARGIN")  : null
    // FENCE_ENABLE is the value read at connect: an RC fence switch (RCn_OPTION 11) or DO_FENCE_ENABLE turns the fence
    // on in flight without changing it, so the drone's own report (fenceOn) and the switch count too (code review 7, cut V19-a)
    readonly property bool   fenceSwitch: {
        if (!_fenceFpc.item) return false
        for (var ch = 1; ch <= 16; ch++) { var o = _fenceParam("RC" + ch + "_OPTION"); if (o && Number(o.rawValue) === 11) return true }
        return false
    }
    readonly property bool   fenceMayBeOn:  (!!_fenceEnable && Number(_fenceEnable.rawValue) !== 0) || fenceOn || fenceSwitch
    readonly property real   fenceCeilingM: {
        if (!_fenceEnable || !_fenceType || !_fenceAltMax) return NaN
        if (!fenceMayBeOn || (Number(_fenceType.rawValue) & 1) === 0) return NaN
        var top = Number(_fenceAltMax.rawValue) - (_fenceMargin ? Math.max(0, Number(_fenceMargin.rawValue)) : 0)
        return isFinite(top) && top > 0 ? top : NaN
    }
    // ArduCopter raises every guided take-off to PILOT_TKOFF_ALT (cm; 0 = 10 m) in APMFirmwarePlugin::_guidedModeTakeoff:
    // the take-off sheet shows and sends at least this height (code review round 5, cut V10). Other firmware: the
    // plugin's value once (not a parameter the app can follow).
    readonly property var    _pilotTkoff:   _fenceFpc.item ? _fenceParam("PILOT_TKOFF_ALT") : null
    // S33 return-home preview (bug #41548, display only), following ArduCopter RTL: climb to RTL_ALT (cm; 0 = stay at
    // the current height) unless already higher, fly home at RTL_SPEED (cm/s; 0 = WPNAV_SPEED) with WPNAV_ACCEL to
    // speed up and slow down, wait RTL_LOIT_TIME (ms) above home, then descend: to RTL_ALT_FINAL (cm) if set, else land
    // at LAND_SPEED_HIGH (0 = WPNAV_SPEED_DN) down to LAND_ALT_LOW (cm) and LAND_SPEED below it. Defaults = ArduPilot's.
    // NaN when a value is unknown (not ArduPilot, no home, parameters not read).
    readonly property var    _rtlAlt:   _fenceFpc.item ? _fenceParam("RTL_ALT")         : null
    readonly property var    _rtlFinal: _fenceFpc.item ? _fenceParam("RTL_ALT_FINAL")   : null
    readonly property var    _rtlLoit:  _fenceFpc.item ? _fenceParam("RTL_LOIT_TIME")   : null
    readonly property var    _rtlSpd:   _fenceFpc.item ? _fenceParam("RTL_SPEED")       : null
    readonly property var    _wpSpd:    _fenceFpc.item ? _fenceParam("WPNAV_SPEED")     : null
    readonly property var    _wpAcc:    _fenceFpc.item ? _fenceParam("WPNAV_ACCEL")     : null
    readonly property var    _wpUp:     _fenceFpc.item ? _fenceParam("WPNAV_SPEED_UP")  : null
    readonly property var    _wpDn:     _fenceFpc.item ? _fenceParam("WPNAV_SPEED_DN")  : null
    readonly property var    _landHigh: _fenceFpc.item ? _fenceParam("LAND_SPEED_HIGH") : null
    readonly property var    _landLow:  _fenceFpc.item ? _fenceParam("LAND_ALT_LOW")    : null
    readonly property var    _landSpd:  _fenceFpc.item ? _fenceParam("LAND_SPEED")      : null
    readonly property var    _rtlCone:  _fenceFpc.item ? _fenceParam("RTL_CONE_SLOPE")  : null
    readonly property var    _rtlClimb: _fenceFpc.item ? _fenceParam("RTL_CLIMB_MIN")   : null
    readonly property var    _rallyTot: _fenceFpc.item ? _fenceParam("RALLY_TOTAL")     : null
    // with rally points on the drone ArduCopter returns to the nearest rally point (or home), not always home: the
    // preview then shows nothing rather than a distance and time to home (PR #382 review)
    readonly property bool   rtlToHome: !_rallyTot || !(Number(_rallyTot.rawValue) > 0)
    readonly property real   _relAltM:  present && vehicle.altitudeRelative ? Number(vehicle.altitudeRelative.rawValue) : NaN
    readonly property real   homeDistM: present && homeSet && vehicle.distanceToHome ? Number(vehicle.distanceToHome.rawValue) : NaN
    // return height as ArduCopter's ModeRTL::compute_return_target (PR #382 review): at least the current height plus
    // RTL_CLIMB_MIN (and 0.3 m), raised to RTL_ALT, lowered near home by the cone (distance x RTL_CONE_SLOPE, default 3;
    // below 0.5 = no cone), capped by the altitude fence, and never below the current height
    readonly property real   rtlAltM: {
        if (!_rtlAlt || !isFinite(_relAltM)) return NaN
        var cur  = _relAltM
        var minA = Math.max(0.3, cur + _cm(_rtlClimb, 0))
        var t    = Math.max(Math.max(0, Number(_rtlAlt.rawValue) / 100), minA)
        var cone = _rtlCone ? Number(_rtlCone.rawValue) : 3
        if (isFinite(cone) && cone >= 0.5 && isFinite(homeDistM)) t = Math.min(t, Math.max(Math.max(0, homeDistM) * cone, minA))
        if (isFinite(fenceCeilingM)) t = Math.min(t, fenceCeilingM)
        return Math.max(t, cur)
    }
    // a parameter in cm (or cm/s, ms) as m (m/s, s); 0, negative or missing = the default
    function _cm(f, dflt) { var v = f ? Number(f.rawValue) : 0; return isFinite(v) && v > 0 ? v / 100 : dflt }
    readonly property real   rtlSeconds: {
        if (!rtlToHome || !isFinite(rtlAltM) || !isFinite(homeDistM)) return NaN
        var spd  = _cm(_rtlSpd, _cm(_wpSpd, 10))
        var acc  = _cm(_wpAcc, 2.5)
        var d    = Math.max(0, homeDistM)
        // trapezoid speed profile: full speed only when the distance allows it
        var tHor = d > spd * spd / acc ? d / spd + spd / acc : 2 * Math.sqrt(d / acc)
        var tUp  = Math.max(0, rtlAltM - _relAltM) / _cm(_wpUp, 2.5)
        var tLoit = _rtlLoit && Number(_rtlLoit.rawValue) >= 0 ? Number(_rtlLoit.rawValue) / 1000 : 5
        var alt  = Math.max(0, rtlAltM)
        var fin  = _cm(_rtlFinal, 0)
        var tDn
        if (fin > 0) tDn = Math.max(0, alt - fin) / _cm(_wpDn, 1.5)
        else {
            var low = Math.min(alt, _cm(_landLow, 10))
            tDn = (alt - low) / _cm(_landHigh, _cm(_wpDn, 1.5)) + low / _cm(_landSpd, 0.5)
        }
        return tUp + tHor + tLoit + tDn
    }
    readonly property real   minTakeoffM: {
        if (!connected || !vehicle) return 0
        if (vehicle.apmFirmware && !vehicle.vtol) {
            var cm = _pilotTkoff ? Number(_pilotTkoff.rawValue) : 0
            return isFinite(cm) && cm > 0 ? cm / 100 : 10
        }
        return paramsReady && typeof vehicle.minimumTakeoffAltitude === "function" ? Number(vehicle.minimumTakeoffAltitude()) : 0
    }
    readonly property real   appMaxAltM:    Number(QGroundControl.settingsManager.flyViewSettings.guidedMaximumAltitude.rawValue)
    readonly property real   maxAltM:       isFinite(fenceCeilingM) ? Math.min(appMaxAltM, fenceCeilingM) : appMaxAltM
    readonly property bool   maxAltByFence: isFinite(fenceCeilingM) && fenceCeilingM < appMaxAltM

    // QA F5: why the drone returns / lands / stopped a mission, in plain words (Tuleap bug #28582, code reviews 2026-11-21).
    // - Only the flight controller's warnings count (STATUSTEXT from component 1, severity WARNING or worse, no PreArm):
    //   a LiDAR, Remote ID module or camera on the same system must not name the cause. The app's own geofence and
    //   C2 link messages (Vehicle.cc, also sent as component 1) are skipped.
    // - Each kind of cause (EKF, GPS, compass, battery, ...) is kept on its own; the most serious kind still kept is
    //   shown (the newest one on a tie), so a lower cause appears when a higher one expires or is reported cleared
    //   ("GPS Glitch cleared" clears only the GPS kind, not an EKF failsafe).
    // - Lines that report a normal switch-over ("EKF primary changed", "SmartRTL deactivated", "Battery OK", "using GPS")
    //   are ignored; FC warnings with no known cause are kept as "Warning — see the messages" (lowest rank) with their text.
    // - A cause is kept 60 s, but never expires while the drone is returning or landing (the S92 card reads it at
    //   disarm); arming or another active drone clears them.
    // recentWarning keeps the raw FC text of the shown cause (Advanced mode shows it after the plain cause).
    readonly property int    _autopilotComponent: 1         // MAV_COMP_ID_AUTOPILOT1
    readonly property int    _causeKeepMs: 60000
    property var             _causes: ({})                   // kind -> { rank, cause, text, t }
    property string recentWarning: ""
    property string recentCause: ""
    property int    _causeRank: 0
    property int    _appTier: -1                             // the next text is the app's geofence alert of this tier
    // a Pause during a return (and Land from it) is the same return: the latch keeps the hold until the drone flies
    // in another mode or disarms (code review 2026-11-21)
    // The latch reads the vehicle itself, not the returning / paused bindings: on RTL -> Brake the returning handler
    // ran before `paused` was re-evaluated, saw "not paused" and dropped the latch (Tuleap bug #28594)
    property bool            _returnLatch: false
    function _updateReturnLatch() {
        if (!vehicle || !vehicle.armed) { _returnLatch = false; return }      // `present` may still be stale here
        var m = vehicle.flightMode
        if (m === vehicle.rtlFlightMode || m === vehicle.smartRTLFlightMode || vehicle.landing || m === vehicle.landFlightMode)
            _returnLatch = true
        else if (!(vehicle.flying && m === vehicle.pauseFlightMode))
            _returnLatch = false
    }
    onModeChanged:      { _updateReturnLatch(); _updateMissionLatch() }
    onLandingChanged:   _updateReturnLatch()
    onFlyingChanged:    { _updateReturnLatch(); _updateMissionLatch() }
    // Resume continues the drone's mission, so it is offered only for a pause that interrupted the mission: the latch
    // is set while flying the mission and kept only through the pause (any other mode or a disarm ends it). Without it
    // a pause after a take-off or a Go here offered Resume, which started the mission stored on the drone
    // (tablet check 2026-12-23).
    property bool            _missionLatch: false
    function _updateMissionLatch() {
        if (!vehicle || !vehicle.armed) { _missionLatch = false; return }
        var m = vehicle.flightMode
        if (vehicle.flying && m === vehicle.missionFlightMode)
            _missionLatch = true
        else if (!(vehicle.flying && m === vehicle.pauseFlightMode))
            _missionLatch = false
    }
    readonly property bool   pausedInMission: paused && _missionLatch
    readonly property bool   _holdCauses: armed && (returning || landing || (paused && _returnLatch))
    property real            _holdSince: 0                   // when the return / landing began
    property real            _holdEndedAt: 0                 // when the last hold ended
    property real            _startFloor: 0                  // a new return: only causes after the previous one ended start it
    readonly property int    _holdWindowMs: 15000            // only causes from the 15 s before it are held
    readonly property int    _startGraceMs: 2000             // the FC's failsafe line may follow its mode change
    function _now() { return Date.now() }
    function _clearCause() { _causes = ({}); _refreshCause() }
    // The cause that started this return / landing (it came before the hold began, or up to 2 s after it) is marked
    // `st`: it is shown before any later or higher warning, a "... cleared" line does not remove it, and the mark
    // stays after disarm so the S92 card reads it (Tuleap bug #28594). When the pilot flies on in another mode (hold
    // ended while armed) the mark stops counting after 5 s; it goes with the next arming. A hold that comes back
    // within 1 s is the same return (binding order on a mode switch); a later one is a new return, started only by
    // causes that arrived after the previous return ended (code review: GPS return, pilot takes over, battery
    // failsafe return 3 s later named "GPS").
    function _inStartWindow(t) { return _holdCauses && t > _startFloor && t <= _holdSince + _startGraceMs }
    function _isStartCause(e) {
        if (!e) return false
        if (e.st === true && (_holdCauses || !vehicle || !vehicle.armed || _now() - _holdEndedAt <= 5000)) return true
        return _inStartWindow(e.t)
    }
    function _refreshCause() {
        var best = null, k, e
        for (k in _causes) {
            e = _causes[k]
            if (_isStartCause(e) && (!best || e.rank > best.rank || (e.rank === best.rank && e.t >= best.t))) best = e
        }
        if (!best) for (k in _causes) {
            e = _causes[k]
            if (!best || e.rank > best.rank || (e.rank === best.rank && e.t >= best.t)) best = e
        }
        _causeRank = best ? best.rank : 0
        recentCause = best ? best.cause : ""
        // STATUSTEXT arrives HTML-escaped (Vehicle.cc toHtmlEscaped); the reason line is plain text
        recentWarning = best ? best.text.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"")
                                        .replace(/&#39;/g, "'").replace(/&amp;/g, "&") : ""
    }
    function _setCauses(c) { _causes = c; _refreshCause() }
    // drops causes older than 60 s (kept fresh while returning / landing)
    function _expireCauses() {
        var now = _now(), c = {}, changed = false
        for (var k in _causes) {
            var e = _causes[k]
            // t stays the arrival time (newest wins a tie); h = last time it was held, the 60 s count from there
            // only causes that came shortly before the return began (or during it) explain it: an earlier unrelated
            // warning is not named the reason of a manual Return home (code review 2026-11-21)
            // while returning / landing the other causes are dropped at once, so they cannot outrank the real one
            if (_holdCauses) {
                // in this hold: arrived in the window before it, or already held since it began (not in an earlier hold)
                // (held until up to 5 s before: the same return across a mode switch, not an earlier return)
                if (e.t >= _holdSince - _holdWindowMs || (e.h !== undefined && e.h >= _holdSince - 5000))
                    c[k] = { rank: e.rank, cause: e.cause, text: e.text, t: e.t, h: now, st: e.st === true || _inStartWindow(e.t) }
                else changed = true
            }
            else if (now - Math.max(e.t, e.h || 0) < _causeKeepMs) c[k] = e
            else changed = true
        }
        _causes = c
        _refreshCause()             // also when nothing expired: a start mark stops counting 5 s after the pilot flew on
    }
    property Timer _warnTimer: Timer {
        interval: 1000; repeat: true
        running: s._causeRank > 0
        onTriggered: s._expireCauses()
    }
    // a new flight (or another drone) starts without the old causes
    onArmedChanged: {
        if (armed) { _holdEndedAt = 0; _startFloor = 0; _clearCause() }
        _updateReturnLatch(); _updateMissionLatch()
    }
    // another active drone: nothing of the previous one is kept (latch, hold times, app alert tier; bug #28594)
    onVehicleChanged: {
        _returnLatch = false; _missionLatch = false; _holdSince = 0; _holdEndedAt = 0; _startFloor = 0; _appTier = -1; _fcFenceBreachAt = 0
        fwVersion = ""; fwModel = ""
        _clearCause()
        _updateReturnLatch()
        // the new drone may already be returning: the hold then does not change and on_HoldCausesChanged does not
        // run, so start its window here once the bindings follow the new drone (code review)
        Qt.callLater(function() { if (s._holdCauses && s._holdSince === 0) s._holdSince = s._now() })
    }
    on_HoldCausesChanged: {
        var now = _now()
        if (_holdCauses) {
            var sameReturn = _holdSince !== 0 && _holdEndedAt !== 0 && now - _holdEndedAt < 1000
            if (!sameReturn) {
                // a new return: earlier start marks do not start it
                _startFloor = _holdEndedAt
                _holdSince = now
                var c = {}
                for (var k in _causes) {
                    var e = _causes[k]
                    c[k] = { rank: e.rank, cause: e.cause, text: e.text, t: e.t, h: e.h, st: e.st === true && e.t > _startFloor }
                }
                _causes = c
            }
        } else {
            _holdEndedAt = now
        }
        _expireCauses()
    }
    function _causeOf(t) {          // { kind, rank, cause }; rank 0 = not a cause
        function r(kind, rank, cause) { return { kind: kind, rank: rank, cause: cause } }
        if (/crash/i.test(t))                                     return r("crash", 9, qsTr("Crash detected"))
        // GPS / glitch first: ArduCopter's glitch line is "GPS Glitch or Compass error", its end "Glitch cleared"
        if (/GPS|Need Position|Glitch|position (lost|estimate)|bad position/i.test(t)) return r("gps", 8, qsTr("GPS or position lost"))
        if (/EKF|variance/i.test(t))                              return r("ekf", 8, qsTr("GPS or position lost"))
        if (/compass|mag\b|magnet/i.test(t))                      return r("compass", 8, qsTr("Compass problem"))
        if (/batt|voltage|capacity/i.test(t))                     return r("battery", 7, qsTr("Battery low"))
        if (/radio|throttle failsafe|manual control/i.test(t) || /\bRC\d*\b/.test(t)) return r("rc", 6, qsTr("Controller signal lost"))
        if (/GCS|telemetry|link/i.test(t))                        return r("gcs", 5, qsTr("App link lost"))
        if (/fence/i.test(t))                                     return r("fence", 4, qsTr("Geofence reached"))
        if (/terrain|rangefinder/i.test(t))                       return r("terrain", 3, qsTr("Terrain data problem"))
        if (/vibration/i.test(t))                                 return r("vibration", 3, qsTr("Strong vibration"))
        if (/wind/i.test(t))                                      return r("wind", 2, qsTr("Strong wind"))
        return r("", 0, "")
    }
    function _isC2Message(text) {
        return text === qsTranslate("Vehicle", "C2 link quality critical") || text === qsTranslate("Vehicle", "C2 link quality degraded")
    }
    function _addCause(kind, rank, cause, text) {
        var n = {}
        // during a return the starting cause of this kind keeps its time and text (bug #28594); only a missing text
        // is filled in (an FC fence event first, the app's breach text right after it)
        var ex = _causes[kind]
        if (_isStartCause(ex)) {
            if (ex.text !== "" || text === "") return
            for (var k1 in _causes) n[k1] = _causes[k1]
            n[kind] = { rank: ex.rank, cause: ex.cause, text: text, t: ex.t, h: ex.h, st: ex.st }
            _setCauses(n)
            return
        }
        for (var k in _causes) n[k] = _causes[k]
        var now = _now()
        n[kind] = { rank: rank, cause: cause, text: text, t: now, st: _inStartWindow(now) }
        _setCauses(n)
    }
    // Round 10 backlog #36 (user option A 2026-12-12): an FC WARNING (severity 4) was only counted on the bell; it is
    // now also a toast (SimpleRoot) so the pilot sees it in flight. ERROR and worse already open the core popup, NOTICE
    // stays in the bell (S29). Same filters as the causes: autopilot only, no PreArm (S02 shows them), not the app's own
    // geofence / C2 texts (S121 / S123 banners). One toast per text within 30 s (the FC repeats some lines).
    // The 30 s count from the time SimpleRoot really shows it (fcToastShown): a warning dropped from a long toast queue
    // is asked for again when it repeats (review 2026-12-13 #2).
    signal fcWarningToast(string text)
    readonly property int _toastRepeatMs: 30000
    property var _toastShownAt: ({})                      // text -> time shown on screen
    function fcToastShown(text) {
        var now = _now()
        var n = {}
        for (var k in _toastShownAt) if (now - _toastShownAt[k] < _toastRepeatMs) n[k] = _toastShownAt[k]
        n[text] = now
        _toastShownAt = n
    }
    function _unescape(t) {
        return t.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#39;/g, "'").replace(/&amp;/g, "&")
    }
    function _warnToast(severity, text) {
        if (severity !== 4) return                         // MAV_SEVERITY_WARNING
        var plain = _unescape(text)
        var now = _now()
        var last = _toastShownAt[plain]
        if (last !== undefined && now - last < _toastRepeatMs) return
        fcWarningToast(plain)
    }
    function _onFcWarning(componentid, severity, text) {
        var tier = _appTier
        _appTier = -1
        // The app's geofence texts: a breach / contingency the FC reported (FENCE_STATUS) is the fence cause
        // (the text may be translated, so no regex); margin, altitude warning and exit lines are not causes.
        if (tier >= 3) {
            // only a breach the FC reported (FENCE_STATUS breach_status, or a new breach_count just now: bug #28594),
            // not one from the app's own geometry check
            if (present && ((typeof vehicle.fenceStatusBreached === "function" && vehicle.fenceStatusBreached())
                            || (_fcFenceBreachAt > 0 && _now() - _fcFenceBreachAt < 3000)))
                _addCause("fence", 4, qsTr("Geofence reached"), text)
            return
        }
        if (tier >= 0 || _isC2Message(text)) return
        var fc = present && vehicle.defaultComponentId !== undefined ? vehicle.defaultComponentId : _autopilotComponent
        if (componentid !== fc || text === "" || text.indexOf("PreArm") === 0) return
        _warnToast(severity, text)
        // a problem reported gone (any severity): forget that kind ("GPS Glitch cleared", "Radio failsafe cleared")
        if (/\bclear(ed)?\b|\brestored\b|\brecovered\b|\bresolved\b/i.test(text)) {
            var gone = _causeOf(text.replace(/\bclear(ed)?\b|\brestored\b|\brecovered\b|\bresolved\b/ig, ""))
            // the cause that started the return stays until disarm (a "Radio Failsafe Cleared" during it: bug #28594)
            if (gone.rank > 0 && _causes[gone.kind] !== undefined && !_isStartCause(_causes[gone.kind])) {
                var c0 = {}
                for (var k0 in _causes) if (k0 !== gone.kind) c0[k0] = _causes[k0]
                _setCauses(c0)
            }
            return
        }
        if (severity > 4) return
        // a normal switch-over is not a cause
        // exact phrases only: "EKF Failsafe: changed to Land Mode" is a real cause (code review 2026-11-21)
        if (/EKF primary changed|SmartRTL deactivated|is using GPS/i.test(text) || /^Battery ?\d* OK\b/.test(text)) return
        var c = _causeOf(text)
        if (c.rank === 0) c = { kind: "other", rank: 1, cause: qsTr("Warning — see the messages (bell)") }
        _addCause(c.kind, c.rank, c.cause, text)
    }
    // Company firmware version (bug #41562, S58 / S68 / About): ARGOSDYNE ArduCopter sends its banner as
    // "<model> Z01.03.00A (43f79452)" instead of "ArduCopter V4.5.1 (...)". Kept for this connection once seen
    // (Clear in the messages sheet does not remove it); "" = not seen (other firmware: show the ArduPilot version).
    property string fwVersion: ""
    readonly property int _fcComp: present && vehicle.defaultComponentId ? vehicle.defaultComponentId : 1
    function _scanFwText(t) {
        var m = /(?:^|[\s>])([A-Za-z0-9+-]{2,12}) (Z\d{2}\.\d{2}\.\d{2}[A-Za-z0-9]*) \([0-9a-fA-F]{6,}\)/.exec(t || "")
        if (m) { fwModel = m[1]; fwVersion = m[2] }
    }
    // Drone model code from the same banner ("AQ3F", "AQ2"); "" = not seen. The top bar shows the product name for it.
    property string fwModel: ""
    // known company codes → product names (catalogue names); an unknown code is shown as it is
    // "AQ": firmware built without an AQUILA board (SITL, other boards: AQUILA_FIRMWARE_PREFIX default, 2026-12-23)
    readonly property var _productNames: ({ "AQ": "AQUILA", "AQ2": "AQUILA-2", "AQ2P": "AQUILA-2+", "AQ2+": "AQUILA-2+",
                                            "AQ3F": "AQUILA-3F", "AQ3FP": "AQUILA-3F+", "AQ3F+": "AQUILA-3F+" })
    readonly property string productName: fwModel === "" ? "" : (_productNames[fwModel.toUpperCase()] || fwModel)
    // ArduPilot version for screens without the company version: "ArduPilot 4.5.1"
    readonly property string fwText: !present ? "" : fwVersion !== "" ? fwVersion
        : vehicle.firmwareTypeString + " " + vehicle.firmwareMajorVersion + "." + vehicle.firmwareMinorVersion + "." + vehicle.firmwarePatchVersion
    property Connections _warnConn: Connections {
        target: present ? vehicle : null
        ignoreUnknownSignals: true
        function onTextMessageReceived(uasid, componentid, severity, text, description) {
            if (componentid === s._fcComp && s.fwVersion === "") s._scanFwText(text)
            s._onFcWarning(componentid, severity, text)
        }
        // the app's own geofence alert text follows this signal at once (Vehicle._updateGeoFenceAlert)
        function onGeoFenceAlertTierChanged(tier) { s._appTier = tier; Qt.callLater(function() { s._appTier = -1 }) }
        // the FC reported a fence breach (FENCE_STATUS breach_status or a new breach_count; Vehicle.fcFenceBreachCount)
        function onFcFenceBreachCountChanged() { s._onFcFenceBreach() }
    }
    // An event-only breach (breach_count up, breach_status 0) is a fence cause too (bug #28594). The app's alert text
    // usually follows and adds the text; when the app was already in its breach tier no text follows, so the cause is
    // added here at once.
    property real _fcFenceBreachAt: 0
    function _onFcFenceBreach() {
        _fcFenceBreachAt = _now()
        var old = _causes["fence"]
        _addCause("fence", 4, qsTr("Geofence reached"), old !== undefined ? old.text : "")
    }
    // reason line for banners and the S92 card: plain cause; Advanced mode adds the FC text
    readonly property string recentReason: recentCause === "" ? ""
                                         : (QGroundControl.corePlugin.advancedMode && recentWarning !== "" ? recentCause + " (" + recentWarning + ")" : recentCause)

    // Overall state name used by the UI rules
    readonly property string state: !present ? "disconnected"
                                  : lost ? "lost"
                                  : (returning || landing) ? "returning"
                                  : flying ? "flying"
                                  : "ground"

    // Situations that always bring the user back to the fly screen (layer rule 1, 02 Flows D).
    // Link lost counts only in flight (last known state armed or flying): on the ground the user may be
    // swapping the battery or restarting the radio, so Plan / Settings stay open (2026-11-15).
    readonly property bool   lostInFlight:  lost && (armed || flying)
    readonly property bool   lostOnGround:  lost && !lostInFlight
    readonly property bool   critical:      lostInFlight || (returning && !isNaN(batteryPct) && batteryPct <= 20)
}

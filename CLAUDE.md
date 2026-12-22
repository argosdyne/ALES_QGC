# CLAUDE.md — AQGC Simple UI (work in progress)

Context for Claude Code sessions that continue the **AQGC Simple UI** work on this repository.
Reply to the user in Korean unless they write in English.

## Where things are

| What | Where |
|---|---|
| Branch | `feature/aqgc-simple-v1` (from `Argos_Stable4.4` 4c5330c6). Push here; never push to `Argos_Stable4.4`. |
| Pull request | Draft PR #311 → `Argos_Stable4.4`. **Do not merge.** v2 is done by Claude first, then developers take over. |
| Simple UI code | `custom/res/Simple/` — read `custom/res/Simple/README.md` first (wiring, files, mock run, v2 list) |
| Design (source of truth) | Figma file **AQGC-simpler**, key `p7d3GuBZaJNSj8zpBUlaSj`. Pages: `00 Overview` (§8 design rules), `01 Screens` (S01–S103 + UX notes), `02 Flows` (navigation, task flows, state rules), `03 Proto` (layout comparisons), `99 Components` |
| Review deck | `AGD-PRS-ALQGC-100_AQGC-UI-단순화-검토회의` (D08), not in this repo |
| Status doc | claude.ai project "개발 문서 및 User Manual 작성" → `claude/aqgc-simple-ui-v1-status.md` |

## Working rules

1. **Changed 2026-12-08 (user): Figma is reference only.** Do not edit the Figma file when fixing or developing;
   develop from the Figma UI (ask when code and Figma disagree). The old rule, kept for history:
   **Figma first, then code.** If a screen or layout changes, update Figma (`01 Screens`, UX notes, `00 Overview` §8)
   and keep code and Figma consistent. When Figma text and screens disagree, ask the user.
2. Keep Simple UI code in `custom/res/Simple/`. Changes to core QGC files stay small and are guarded by
   `simpleMode` / `mainWindow.simpleUI`, so Advanced mode (classic alesQGC) behaves as before.
   Exception (user 2026-11-17): fixes of real bugs in core QGC code (e.g. the mission-load leak, ArduPilot structure-scan
   ROI, Init Path loading) may apply to both modes, unguarded. Keep them small, in their own commit, and say so.
   Exception (user 2026-11-21): small read-only core accessors the Simple UI needs (e.g. `Vehicle.defaultComponentId`,
   `Vehicle.fenceStatusBreached()`) may be added unguarded, in their own commit, with no behaviour change.
   Exception (user 2026-12-08): existing core plan functions the Simple UI needs may be made callable from QML
   (Q_INVOKABLE), unguarded, in their own "Core:" commit: `PlanElementController.removeAll` / `loadFromVehicle`
   (mission, fence or rally alone) and `GeoFenceController` / `RallyPointController.lastLoadSucceeded` / `lastLoadSerial`.
   Exception (user 2026-12-10, review (16)): `Joystick.blockedFlightModes` (core, unguarded, own "Core:" commit): empty by
   default = no behaviour change; only the Simple UI fills it (tether mission / climb lock).
   Exception (user 2026-12-11, round 10 backlog #0): an emergency stop (21196 or ArduPilot aux 31 high) is the one
   arm / disarm command core resends: own 1 s timer, sent at 0-4 s, "no answer" at 5 s; late ACKs of its sends are taken
   silently for 3 s; only that path, not on a high-latency link; a newer stop replaces another kind still waiting
   (`Vehicle._sendEmergencyStop`, own "Core:" commits); its
   result is `Vehicle.emergencyStopState`, shown by S118 / S78 / S119 / gamepad. Stopped = ACK accepted or a disarm
   (aux 31 keeps the drone armed; Z01.08 auto-disarms it after DISARM_DELAY / 2, in flight too).
3. New QML or icon files must be added to `custom/custom.qrc` (prefix `/simple`) **and** `custom/res/Simple/qmldir`.
4. Do not duplicate flight logic: call `GuidedActionsController.executeAction()`, `PlanMasterController`,
   and FC parameters via `FactPanelController`.
5. Sizes come from Figma at 1920 × 1080: use `SimpleTheme.px()` / `fs()`; colours from `SimpleTheme`.
6. Commit in small, topic-named commits (`Simple UI: …`, `CI(Android): …`). Keep CI fixes separate from UI commits.
7. After pushing, check CI (Windows Release, Android 32/64-bit Release) with `gh` and update the PR #311 description.

## Decisions so far (do not change without asking)

- **Product scope for code reviews (user 2026-12-08, after round 9):** one drone at a time (several drones = argosALES;
  multi-vehicle findings out of scope); TCP links and PX4 vehicles are used but not key functions (their findings rated
  low, not important); forged packets / radio threats only within MAVLink 2 signing (gaps in the signing rules stay in
  scope). Details: `custom/docs/REVIEW-defect-classes.md` "Product scope for reviews".
- **Changed 2026-11-16 (user): no PIN for Advanced mode.** The Advanced mode switch in the menu turns it on at once;
  "Return to Simple" in the S44 panel turns it off. The last state (Simple or Advanced) is kept when the app
  restarts (user 2026-11-16; the old rule returned to Simple on restart). Done 2026-11-17: the PIN dialog, hashing and
  Change PIN row are removed; the mode is the setting `simpleAdvancedMode` (CustomPlugin restores it at start and saves
  every change; the old `simpleAdmin*` values are deleted once). The text below is the old rule (history only).
  S44 done 2026-11-17 (31d3022d0): Advanced mode = Simple screens + S44 panel (menu switch on → panel next to the menu).
  `corePlugin.advancedMode` (C++ CustomPlugin, saved as simpleAdvancedMode) is the mode; `showAdvancedUI` now only
  means "classic screens shown" (S44 › Classic or an item whose new screen does not exist yet; not restored at start;
  every core guard that checks showAdvancedUI keeps meaning "Simple screens hidden"). Items open classic pages via
  `simpleRoot.openClassic(setup|parameters|analyze|settings|fly)`; classic pages have "Close classic screens" in the
  tool header (the tool Drawer covers normal items, even with a high z). Product profile is chosen inside S44.
  Analyze tools S61–S63 done 2026-11-17 (`SimpleAnalyze.qml`, root page "analyze", Loader: controllers only while
  open). Gotchas: compare LogDownloadController status texts with qsTranslate("LogDownloadController", …) (the app
  shows them translated); the MAVLink Inspector fills field values only for `activeSystem.selected`, so select by
  setting it; the App log (debugMessageModel) records only enabled log categories (all off by default). Inspector
  charts stay in the classic inspector for now (QtCharts). Developer tools switch = setting simpleDeveloperTools.
  Parameters S60 done 2026-11-17 (`SimpleParameters.qml`, root page "params"). The bundled ArduPilot parameter
  documentation has no default values, so "Changed from default" is hidden (the classic "modified only" is empty too);
  it needs defaults (e.g. ArduPilot MAVFTP param download with defaults) — ask before adding. ParameterEditorController
  splits groups into Standard / Advanced: groups are merged by name in QML; `QmlObjectListModel.get()` of a category's
  groups returned the category itself at the last index (skip items without `facts`). A page root must not declare
  `property var vs` and be created with `vs: vs` (binding loop).
  Vehicle setup S58 / S59 done 2026-11-17 (`SimpleVehicleSetup.qml`, root page "setup"). APMSensorsComponentController
  needs items it drives: statusLog with append(), progressBar.value, nextButton / cancelButton `enabled`,
  orientationCalAreaHelpText.text. Every calibration end re-enables the buttons first (setAllCalButtonsEnabled(true));
  success = calibrationComplete (level / barometer end with "success, show log" and keep progress 0). Cancel works
  only for the compass (classic too). A failed accelerometer calibration clears the SITL accel offsets (pre-arm
  fails): restart SITL (`sitl.sh run` wipes with -w). Other categories open their classic page via
  `simpleRoot.openClassic("setup:<ComponentQml>")` → MainRootWindow.showSetupComponent().
  S70–S77 done 2026-11-17 (`SimpleSetup*.qml`, shared `SFactField.qml`). Gotchas: the app translates ArduPilot enum
  strings (flight modes show "원형"), so plain / ArduPilot names are looked up by mode number; a motor test makes
  ArduPilot report armed for the spin, so Motors is locked only while flying (not on armed) and "test all" ignores
  that short armed state. Still classic: pre-arm checks, ESC calibration, stick calibration / reversing, motor
  interference, orientation, firmware. ArduPilot has no cell-count parameter (Figma S73 "Cells" not shown).
  Tuning changes go to the security log (PrivacyData.logEvent).
  Settings ADVANCED MODE categories done 2026-11-17 (`SimpleAdvancedSettings.qml`): Video, Devices (S69) as drawn;
  Fly screen, Plan, Data & logs follow the S64 UX note (not drawn in Figma). Video source values are the English
  strings of VideoSettings ("RTSP Video Stream" …, "Video Stream Disabled"); maxVideoSize is MB (shown in GB).
  Fly S78 / S79 and Plan S80 done 2026-11-17: Advanced badge, More sheet (`SimpleMoreSheet.qml`: arm on the ground,
  emergency stop hold 3 s, change speed, set home, raw messages via GuidedActionsController), six values right of the
  telemetry bar, all flight modes in `SimpleModeSheet.qml` (vehicle.flightModes only; names as the APM plugin reports
  them, e.g. "Altitude Hold", "Position Hold", "Smart RTL"), mission editor `SimpleMissionEditor.qml` (Plan card in
  Advanced mode; PlanView.simpleSetEditingLayer switches the classic mission / fence / rally layer). New items go after
  the selected one, never before the take-off. All Advanced redesign screens (S44, S58–S80) now exist; **user 2026-11-18 (step 8): build new screens for every remaining classic use too (list and S81+ numbers in TASK-advanced-mode-redesign.md "Step 8"), then remove the S44 classic item** (keep the classic code; ask before deleting it).
  Step 8 done 2026-11-18 (Figma S81–S90 + S68 notes; code): S81 stick calibration (`SimpleRadioCal.qml`: the app records
  centre / min / max itself, not the classic step machine; only channels with range > 200 are written; throttle trim =
  min), S82 channel reverse (RCn_REVERSED, throttle only back to normal), S83 ESC calibration (`SimpleEscCal.qml` in the
  Vehicle setup root), S84 pre-arm checks (`SimplePrearmChecks.qml`), S85 CompassMot + S86 orientation (sheets in
  `SimpleVehicleSetup.qml`; core `APMSensorsComponentController` now exposes COMPASSMOT_STATUS: compassMotThrottle /
  Current / Interference, compass 1 only), S87 parameter file (`SimpleParamFile.qml`), S88 inspector chart (QML Canvas),
  S89 log categories, S90 save folder (`SimpleFolderPicker.qml`, PrivacyData drives / folderInfo / makeFolder), S68
  firmware (`SimpleSetupFirmware.qml`, signature and downgrade shown "not checked yet"). S44 "More settings" opens
  Settings › Fly screen; the "Classic alesQGC screens" item and `SimpleRoot.openClassic()` are removed (requestAdvanced
  routes to the Simple screens). The classic QML/C++ stays in the app (not reachable from the Simple UI any more).
  Shared `SSheet.qml` (modal sheet, scrolls when taller than the window) and `SNotice.qml`.
  **Company reference parameters (user 2026-11-18, done 2026-11-18, `SimpleReference.qml` singleton; the qrc reads the
  docs file directly as `/simple/reference/AQUILA-3F.param`):**
  `docs/REF_45_SC_AQ3F_reference.param` (AQUILA-3F, 1010 values, "NAME,value") → bundle in the app and use it for
  S60 "Changed from default" = "differs from the company reference" (show the reference value, "reset to reference");
  leave out per-unit values (compass / accel / gyro / baro offsets and scales, RCn_MIN/MAX/TRIM, AHRS_TRIM, device
  IDs, ~104). Apply to every connected ArduCopter (screen says "Reference: AQUILA-3F"; per-product files later).
  S84: the reference ARMING_CHECK = 32254 (rangefinder, camera, aux auth, visual odometry, FFT, airspeed off) is
  normal: green "Company setting"; orange only for checks off beyond the reference; the "All checks" switch becomes
  "Company setting". Reference also has FS_GCS_ENABLE 0, BATT_MONITOR 3 (voltage only). FENCE_ENABLE = 1 (user 2026-11-21: EU drones have the fence on by default; the file had 0), so the S39 distance limit blocks on company drones.
- Simple UI is the default; Advanced mode = classic UI, admin PIN 6 digits (default `000000`), 5 wrong tries = 5 min lock.
  The try count and lock are kept over restarts (`simpleAdminFailures`, `simpleAdminLockUntil`); a stored PIN that is
  not 6 digits is reset to the default (2026-11-14). Since 2026-11-16 the PIN is stored as a PBKDF2-SHA256 hash
  (`custom/src/SimplePinHash.h`, salted, 10000 rounds, canonical form only); a plain PIN is hashed on start, so an
  older build that finds the hash resets the PIN to 000000 (tell testers before they install an older beta). Change PIN: Advanced › Settings › General (current → new → again, 000000 refused).
- Fly screen layout (2026-11-13): **left = flight** (action buttons x 28; telemetry bar x 24, bottom 24),
  **right = camera** (camera rail → Payloads; video PiP bottom-right 400 × 226, tap to swap map/video).
  Map controls (S30) sit left of the PiP; compass/attitude in video-main (S18/S49) sit right of the telemetry bar.
  **Replaced by v1.2 (2026-12-03, branch `feature/simple-ui-v1.2`, Figma pages `v1.2` 314:2 S01–S117, `v1.2 Design System`
  322:2, `Prototype · v1.2` 494:2):** status strip 96 high (logo, drone name + link, status pill, Back, mode block, values,
  Payloads, bell); navigation rail 112 wide on the left (menu, Fly, Mission, Saved missions, Settings; "Flight actions"
  at the bottom: `SimpleNavRail.qml`, `SRailButton.qml`); HUD at x 136, bottom 16; camera panel 264 wide on the right
  (expandable); PiP 448 × 252 at right/bottom 16 with a shadow; menu opens beside the rail (map dimmed only).
  Colour rules (Design System §8): current place = accentTint + green text; selected choice = SButton kind "selected"
  (tint + 2 px green border); one filled green run button per screen; danger = tint + red border; round badges in the
  status colour. User decisions 2026-12-03: **Back** in the status strip closes the newest of tap menu, zone details,
  layers, payloads, camera settings, expanded camera panel, then returns from video-main to the map; dimmed to 40 %
  when there is nothing to close. **Take-off** rail button is green only when ready. **Drone name** = SimpleReference
  product (AQUILA-3F) for ArduPilot multirotors, else the vehicle type. **No blur** on the camera panel (translucent).
  S03 take-off has four height presets + slide (the stepper is not in v1.2). Satellite/hybrid map darkened 28 % and the
  home point purple `#a688ff` (core, Simple mode only). Korean term for mission = **미션** (user 2026-12-03; every 임무
  in the Korean translations was replaced, 임무장비 = payload equipment stays). Use 미션 in new Korean strings.
- Tether climbs and missions (user 2026-12-09, reviews 2026-12-09 (11)-(12)): in the Tether profile (+ SAFE-T station on)
  every climb (Height +, S38, Follow) is off and **Go here is off entirely** (a Go here in progress stops: cable lock at once,
  silent station after 3 s; Continue / Go around refused) while the station does not answer or the cable is at 90 % of its
  length alarm; **return home (RTL / Smart RTL / To station) stays allowed** as the escape path (user 2026-12-10)
  (`SimpleTetherCard.heightUpBlocked` / `heightUpBlockKind`; lowering and landing stay). The length alarm is kept per station
  address (`SimpleVehicleState.tetherLengthAlarm`, used until the station gives it again; the station refuses reads while
  armed / flying / > 200 W); unknown or 0 = caution (a station that answers 0 drops the kept value; review 2026-12-10 (15)).
  Under the lock Follow is refused and a running Follow changes to Brake (cable at once, silent station after 3 s; Brake,
  not Position Hold, which sinks with the throttle stick down); Circle / ZigZag stay allowed (user 2026-12-10). A resumed mission may climb to its mission height, but no mission may start or resume while the drone is on
  the tether: always while a tethered drone flies; on the ground when power goes up the cable (W > 0) or the station does
  not answer (`SimpleVehicleState.tetherMissionBlock`: Start, Resume, S122, S92 Continue, S79 Auto / AutoRTL). The card
  shows station values only while it answers; the cable lock keeps the last known cable (hasMonitoring stays true until
  a disconnect / stop, not 5 s). Gamepad / outside entry (user 2026-12-10, done): core `Joystick.blockedFlightModes` (set by SimpleFlyOverlay) refuses
  Auto / AutoRTL / mission-mode buttons (also the H-button RTL exit) while tetherMissionBlock and Follow under the climb
  lock; a tethered drone in Auto / the mission mode in flight anyway (RC switch, other GCS) goes to Brake (Copter only, retried
  every 1.5 s unless the last mode command still waits, not while the link is lost; not AutoRTL: a failsafe return, an
  RC-switch or other-GCS AutoRTL stay allowed, reviews (16)-(17), user 2026-12-10) (sent once as vehicle.flightMode: pauseVehicle's
  validate loop pops up "Waiting on previous response"); S95 marks such buttons.
  After a link loss the stops (and Resume / set waypoint) wait until the link has been back 1.5 s and a HEARTBEAT came
  after that (reviews (18)-(21)); known limit (user 2026-12-10): HEARTBEAT has no timestamp, so a radio backlog longer
  than 1.5 s cannot be told apart. Review of this race closed here (2026-12-10). Brake / Follow are not in
  vehicle.flightModes (APM plugin: not settable), but the plugin can send them.
  Not defects (user 2026-12-12, round 10 backlog item 11 rest): Set home for a tethered drone, the S11 − / + buttons
  during Go here, and no 3-D cable-length check of the S38 target height (the 90 % lock is the rule).
- Round-10 group 4 decisions (user 2026-12-11): **#22** a drone that has been link-lost for 10 s is closed **only if its
  last known state was disarmed** (never in flight); every drone after that connects like the first one (replaces the
  known issue below once done). **#26** one MAVLink signing key per drone (option 나), kept per board id hash; S66 shows
  the active drone's fingerprint / date; pairing only after AUTOPILOT_VERSION gave the board id; the old single key is
  kept as a shared key and bound to drones that sign with it; "Delete my data" deletes every key. **#27** localhost
  pairing only in a debug build or with Developer tools on; serial pairing only on the FC's own USB VID / PID or, when the FC
  reports no USB ids, the company FC allow list (user 2026-12-11: ArduPilot 1209:5740 / 5741 for now; add the company FC ids after T20).
  Review of group 4 (2026-12-11, user): #6 kept (an auto-closed id accepts an unsigned drone again, shown not protected).
  State: `handoff.md` "2026-12-11 evening".
- Drone swap (done 2026-12-11, #22): a drone lost on every link for 10 s whose last known state is disarmed (not
  flying, within 3 m of home's height above or below: user 2026-12-11 / 12, a drone disarmed in the air keeps its last position) is closed, its links stay connected (`QGCOptions::closeLostVehicleMSecs`, CustomOptions 10000; core default 0); the next drone, also with
  another system id or the same id unpaired / with another tablet's key, connects like the first one (`forgetSystem`
  clears the per-link signing state of that id). A drone lost while armed or flying is never closed. Simple mode keeps
  an unsent plan without the classic "vehicle changed" popup. (Replaces the 2026-12-08 known issue "restart the app
  after a drone swap".)
- S39 rally point height (user 2026-12-08, code review 10 high #2, option A): a rally point above the height limit
  that is the drone's own is an orange caution and Send stays allowed (Send gives it back unchanged). "The drone's own"
  = `SimpleGeoSource.rallyFromDrone`, decided for the rally part alone: rally read "ok", not edited (S80 Rally tab), not
  a file, no failed rally upload (a fence-only failure keeps it the drone's; review 2026-12-09 (2)). Any other rally
  point above the limit (file, edited, read failed / not confirmed, upload failed) is red and blocks Send.
  New plan / S39 "read again" after a failed read read only the failed part again (an edited part stays; review
  2026-12-09 (3)); an edited / unsent part is dropped only after the S39 second tap.
- Settings › Safety (2026-11-14): failsafe actions in plain words; no-protection values in orange; battery level from the drone.
- First start (2026-11-14, S57): one welcome screen (language + Metric/Imperial); classic QGC first-run prompts are
  not shown. Planning vehicle without a drone = **ArduPilot multicopter**. Company drones run ArduPilot.
- Settings › Connection (2026-11-15, S22): Enpulse band change only on the ground (motors off), after a confirm: air unit band,
  ground unit band, restart air then ground. "Restart radio" restarts the ground unit only. RTK switch = keep NTRIP logged in
  (client retries every 5 s); the badge shows the GPS fix type only (no accuracy value in the app).
- Settings › Remote ID (2026-11-15, S47): regions EU and US only (Korea hidden until its format is supported); the EU operator
  number is typed in full with the 3 secret characters, checked, and only the public 16 are saved; emergency is a manual switch.
  Save turns Remote ID on (`remoteIDSettings.enable`); while on, a missing or not-ready module blocks take-off (S02).
  "Turn off Remote ID" (not in Figma) is the way back for places or drones without Remote ID.
- Settings › Map & flight zones (2026-11-15, S46): map style and offline maps done. "Download new area" uses the visible map
  inside a frame (not a drawn rectangle) and the existing QGC download; the companion "<name> Elevation" set is hidden and
  deleted with its map. Flight zone data (ED-269) and My zones (S32) are not in the Simple UI yet (the classic GeoAwareness `FlightZoneManager` reads GeoJSON from a
  file or Altitude Angel) and are a separate task (scope decided 2026-11-15, see "Flight zones" below).
  Map source (user 2026-12-03, Figma v1.2 S46 633:7740 / S46c 634:7740, `SimpleMapSource.qml` singleton): Simple mode
  offers Google · Bing · VWorld (Esri was asked for, but its providers are commented out in QGCMapUrlEngine.cpp, also on
  Argos_Stable4.4: only providers the engine has are listed); Advanced mode also lists every other engine provider
  (Mapbox token / account / style, Custom URL). Changing the provider keeps the style kind (satellite / street / hybrid).
  VWorld (Korea only) needs an API key, typed on S46 (orange row while missing; the Layers panel warns too), kept in
  SecureStore (appSettings.vworldToken). PR #330 (VWorld fixes for Argos_Stable4.4) is already in this branch
  (+ our own offline-map Cancel and Bing-over-Korea fixes): not merged (user). Not tested with a real VWorld key.
- Settings › Payloads (2026-11-15, S52–S55): YellowScan, camera & gimbal, tether station on existing managers. LiDAR camera
  values are read-only (companion board lacks Set Parameter); tether no-power action is shown, changed only in Advanced;
  gimbal tilt limits write FC mount parameters on the ground; gimbal speed is the app setting `simpleGimbalSpeed`.
  S56 cards (megaphone, searchlight, winch, cleaning) come with the fly-screen payload panels.
- Map controls (2026-11-15, S30): button column left of the PiP (Layers, Drone, Me, zoom); scale bar top left under the menu
  (x 180, y 130). Layers: map style, flight trail (`SimpleShowFlightTrail`), keep drone in view, offline map status.
  The "Flight zones" switch appears with the flight zone work.
- Flight zones (2026-11-15, user: do it before Plan): full scope = zones on the Simple map + Layers switch, Settings S46
  data management, in-flight warnings (Simple banner, not the classic GeoAwareness popup) and checks in S02 / plan check,
  and My zones (S32). Data: GeoJSON file import and Altitude Angel online (license key). Build on the existing
  `FlightZoneManager` (custom/src/MissionManager) and GeoZone tools; Figma first.
  Done 2026-11-15: a prohibited zone or a "do not enter" My zone blocks take-off (S02) and plan sending (S39);
  authorisation / warn-only zones are a caution. My zones are stored in `<GeoZone>/MyZones` (the `Custom` folder is
  auto-deleted after 24 h). "Do not enter" zones go to the ArduPilot fence as exclusion polygons; if the fence was off
  only the polygon fence is turned on (FENCE_TYPE = 4), because FENCE_TYPE 7 also enables the circle/altitude fences.
  Test zones near the SITL home: `custom/tests/simple/zones/`.
- ArduPilot parameter documentation (2026-11-15, licence option B): only one file, generated from the company firmware
  (Z01.07.00EASA) with ArduPilot param_parse.py, is bundled for all Copter versions; the ArduPilot-Parameter-Repository
  files are no longer compiled in (Plane/Rover/Sub: no documentation). Listed as GPLv3 in the notices. Regenerate with
  `custom/tools/params/generate.sh` after a firmware release.
- Map tap menu / Go here / change altitude (2026-11-16, S35/S36/S38): with a drone connected a map tap opens the S35 menu;
  zones under the tap are one row with Details → S15 (without a drone a tap still opens S15). Go here sends the classic
  `actionGoto` with the classic GoTo editor data, so progress, arrival and termination stay in FlyViewMap. Refused in red
  inside or across a prohibited / no-entry zone, outside the geofence or beyond `maxGoToLocationDistance`. Ground height
  at the tap is not shown (no terrain query in the app). S38 opens from ALTITUDE only when the classic `showChangeAlt`
  allows it (not during mission / return / landing; user kept this 2026-11-16, no "apply to the rest of the mission").
  The Go here sheet warns that the height is above home, not the ground (user 2026-11-16). SITL: Go here height is above home; flying west of the SITL home
  towards rising ground (Inwangsan) ran into the terrain.
- Payloads panel (2026-11-16, S10/S16/S17/S50/S51): button under the camera rail; cards only for what the drone accepts
  today (megaphone = clip 1–11 play/stop, searchlight on/off, winch = gripper hook / hold-2-s release, life jacket drop,
  tether, YellowScan). Volume, brightness and winch lower/raise are not in the app (no commands). Tether power-off in
  flight and no-power Land / To station use Simple slide sheets: the classic confirm dialog sits in the hidden widget layer.
- Settings › Payloads S56 (2026-11-16, user: "Figma as is, kept in the app"): megaphone, searchlight, winch, cleaning pages;
  values in `SimplePayloadPrefs` (marked * when no device command exists yet). Used today: winch hold time, ground test
  release (motors off), stop clip / searchlight off on landing. "Use" switches = enableAudioController / lifeJacketEnable.
- Camera settings S43 (2026-11-16): "Camera" button at the bottom of the camera rail; sheet in the Payloads panel place.
  MAVLink camera only; auto photos = time lapse 2 s / 5 s (no distance shooting in the camera protocol); no photo-count estimate.
- Tether profile S11 (2026-11-16): product profile "Tether" (combo in Advanced › General; with "Change PIN" the only Simple rows in a core settings page) + SAFE-T
  station on. The station reports no maximum cable length and no tension value: cable = out / station length alarm
  (`stationSettings.lengthAlarm`), tension = SAFE-T alarm state. Ground power must be on to take off (S16). No voice yet.
- Waypoint flight S23 (2026-11-16): take-off → points → RTL; map taps reach the wizard through `PlanView.simpleMapClicked`
  (Simple mode only). ArduPilot ignores waypoint yaw (WP_YAW_BEHAVIOR), so "Drone faces" stays hidden. Known: the first map
  tap after the app's first visit to Plan is lost (map start-up); later taps are fine. S* steppers / segmented controls
  break their binding when edited — rebuild them (Loader) when the edited object changes.
- Saved missions S24 (2026-11-16): files = .plan in the mission save path (on this PC a OneDrive folder). Summaries are
  cached in app settings (`SimpleMissions`), the preview loads only the selected file into its own PlanMasterController.
  Rename = save as + delete. KML/KMZ import: areas only (lines with corridor mapping). Import / Export use the classic
  file dialog (not UI-tested here: the Windows dialog cannot be driven by ui.ps1).
- Corridor S40 / structure S41 (2026-11-16): take-off → scan → RTL; settings panel `SimpleScanSettings.qml` (other options
  in Advanced › Plan). Structure presets rectangle / circle / draw (taps); an opened file keeps its outline (no preset).
  The YellowScan "Init Path" item also has a corridor line (it has `turnRadius`): it is never a corridor kind. A QGeoCoordinate
  property read in QML is a live reference: copy it (`QtPositioning.coordinate(lat, lon)`) before changing its source.
- LiDAR S42 (2026-11-16): take-off → Init Path → YellowScan survey → Init Path → land. Point density is not shown (no
  scanner data); line spacing instead. The classic YellowScan choice saves the camera as "Manual" and keeps YellowScan in a
  global setting (`CameraCalc.isYSLidar` = last choice, not per survey): a file is LiDAR only by its Init Path items.
  Every transect item (survey, corridor, Init Path) has `surveyAreaPolygon`; only a survey has `gridAngle`.
  Core fix (MissionController load): an Init Path (saved as type "CorridorScan") is loaded as Init Path again, not as a corridor.
- Verification 2026-11-16 (heavy / light / abnormal / random / SITL):
  Company firmware accepts DO_SET_ROI (201) but refuses ROI_LOCATION (195), ROI_NONE (197) and ROI_WPNEXT_OFFSET (196):
  structure scans for ArduPilot use one DO_SET_ROI per layer at the structure centre and DO_SET_ROI 0,0,0 to end it
  (core StructureScanComplexItem, both modes). The Simple check shows a refused upload (MissionController
  sendToVehicleFinished). The classic "Flight Plan complete" popup is not shown in Simple mode (plan stays on the
  vehicle); since 2026-11-18 the Simple S91 / S92 mission result card (`SimpleMissionResult.qml`, Figma 165:43128 /
  165:44101) replaces it: same trigger (armed in mission mode → disarmed), S92 when showResumeMission (Continue = actionResumeMission). Saved-missions preview: one controller reused
  (a new one per selection leaked ~7 MB), files over 500 items or damaged files are not loaded. Opening a
  3000-waypoint mission still takes ~3 GB (classic visuals). Corridor default 2 x 110 m (inside a 300 m fence).
  Mission load leak fixed (2026-11-16): loading a plan or a vehicle mission deleted only the old list, not its items
  (parent = master controller): ~1.5 MB per load. Now deleteListAndContents (core MissionController, both modes).
  The YellowScan Init Path visual threw a TypeError on every load (createObject without a component): removed.
  After the fix: 120 opens +~0.4 MB each, QObject count unchanged (17087) over the run, so the rest is caches
  (map tiles etc.), not objects.
  sitl.py pos: the GCS heartbeat (system 255) is forwarded on TCP 5762, filter by the vehicle system id.
- MAVLink 2 signing (2026-11-17, core `src/comm/MAVLinkSigning` + `custom/src/LinkSecurity`, Simple S66/S22/S27):
  company firmware on SITL accepts an unsigned SETUP_SIGNING only while it has no key (any port; it then applies to
  all links); changing or removing a key needs SETUP_SIGNING signed with the old key; unsigned commands are then
  ignored on the TCP ports. The SITL signing clock falls behind real time (155-290 s seen): the library receive
  check drops a new stream more than 60 s old, so our receive path checks the key (signature hash) and drops
  unsigned / wrong-key packets itself once protected (accept_unsigned_callback always true); since 2026-12-11 (code
  review 10 #10) it also drops replays per stream (key, sysid, compid, drone link id) and, for a per-drone key, a new
  stream > 60 s older than the saved newest timestamp of that drone link id (never against our own clock). Library gotchas: it
  checks a signature only when the callback refuses the packet; packing does not fill msg.ck (the parser does);
  outgoing timestamps only grow by 1 per packet unless updated (we follow the wall clock). Pairing only over a
  serial (USB) link or TCP to 127.0.0.1 (SITL); a UDP link is refused (keys never over the radio). For SITL tests
  set `[LinkManager] autoConnectUDP=false` or the UDP link becomes primary. pymavlink scripts (aqgc-build folder):
  signtest.py, keyswap.py, inject.py, otherkey.py, whichkey.py.
  CE RED items 1-2 done 2026-11-17: no built-in NTRIP caster account (the provider password must be changed; it is in
  git history), no credential logging; secrets go to `src/Utilities/SecureStore` (Windows DPAPI, base64 in QSettings
  group SecureStore; Android = plain, TODO Keystore). Doodle Labs radio (**support removed 2026-12-06, round 6 #13, user;
  stored values deleted once at start**): was TLS verification on with a trust-on-first-use
  certificate pin (`doodlePin/<ip>`; a changed certificate is refused, S66 red), own password (S66 Change, ground only,
  min 8, ubus rpc-sys password_set) kept in SecureStore `doodle/<ip>`, factory password as fallback; not tested on a radio.
  Settings facts named passwd / otaPassword / onlineLicenseKey / mapboxToken / esriToken / vworldToken live in
  SecureStore ("<group>/<name>", SettingsFact; NTRIP group = "RTCM"), moved from the ini at start. Facts are created
  lazily (the NTRIP source only while RTK is on): test with values in the ini, not only through the UI.
  **Changed 2026-12-08 (user, code review 9 #15, "secure way; released images must be able to change the key"):
  no CI build carries the key any more; each device sets it in S46 (every released image has that field; the typed key
  wins over a built-in one); the key is sent only to https://*.altitudeangel.com, never through a redirect.
  The old key must be revoked at Altitude Angel.** History: Altitude Angel key (user 2026-11-17, option B(a)): not in the repo. Only tag builds (`v*`, `simple_ui_*`) carried it:
  CI runs `custom/tools/aakey/gen_aa_key.ps1` (env AQGC_AA_KEY from the secret ALTITUDE_ANGEL_KEY) → `aqgc_aa_key.h` in
  the build dir (XOR-masked) → custom.pri defines AQGC_HAS_AA_KEY. `FlyViewSettings::altitudeAngelKey()` = own key, else
  built-in; no key = no request. PR / branch / local builds have no key (enter one in S46, or set AQGC_AA_KEY and run the
  script into the build dir before qmake). `simple_ui_*` tags are Daily builds with no GitHub Release; `v*` stay Stable.
  The old key is in git history: the user revokes it at Altitude Angel. S65 support period / security contact: "not set"
  (user 2026-11-17) until the company gives the values.
  S65 / S67 done 2026-11-17 (`SimpleSecurityPrivacy.qml`, `custom/src/PrivacyData`, core `src/Utilities/SecurityLog`):
  data sizes (logs = Telemetry + Logs + CrashLogs, media = Video + Photo, missions = .plan count), map cache = default
  tile set (deleting it clears all cached tiles incl. saved areas), accounts = SecureStore names (+ link key); delete runs
  in a worker thread and keeps the folders; "accounts" keeps radio certificate pins; "App settings" =
  deleteAllSettingsNextBoot (restart). Windows signature = WinVerifyTrust (local and CI builds are unsigned → orange).
  Location sharing = followTarget (on = 2, Follow Me only), default now 0 in both modes. UI tests of S67 must use a
  scratch `savePath` (the real one is the user's OneDrive folder) and must not tick Map cache (shared real cache).
  S68 Firmware = FC (ArduCopter) firmware over USB from the PC. User 2026-11-17: the company will sign firmware
  (ArduPilot secure boot) but not now → no signature check yet; S68 is built with Vehicle setup and shows the check as
  not available; add it (company public key, signed .apj) when the firmware team signs releases.
  S69 defaults done (f5ef125a8): RTK base (USB) and Zero-Conf auto-connect off by default. Open ports today: drone link
  UDP 14550/14520/14530 (14530 = NextVision LTE), M2 radio discovery UDP 10010 (closes when found). S69 screen comes
  with the Advanced Settings categories (S64).
  Take-off check (resolved 2026-11-18): "Take off 10 m" climbed to ~35 m only in SITL: `SIM_BATT_VOLTAGE 25.2`
  (6S, set for the battery %) doubled the simulated motor thrust (SITL frame is 3S). The app sends 10 m correctly.
  `aqgc-build/aqgc-sitl.parm` now uses 12.6 V with BATT_PCT_VMIN/VMAX 10.5/13.0 (test only); take-off peaks at 10.0 m.
- QML: a child with vertical anchors (e.g. `MouseArea { anchors.fill: parent }`) inside a Column disables the Column
  (warning only in the app log) — wrap such a column in an Item. Check the app log for `qrc:/simple/` warnings after a build.
- Battery warning (2026-11-15): in flight at 30 % or less a banner is shown (red at 20 % or less if not yet returning).
- Link lost (2026-11-15, 02 Flows D): critical (forced back to the fly screen) only in flight (last known state armed or
  flying). On the ground Plan / Settings stay open, the status chip turns red. An unsent Simple plan is not replaced by an
  empty vehicle mission on a ground re-read (MissionController, Simple mode only; Advanced still has the bug-fix-9516 rule).
- Fonts (2026-11-14): Roboto + Noto Sans KR are bundled and registered in both modes (classic UI does not use Roboto).
- Five more languages (2026-11-23, branch `support_multi_lang` from b39159a36, task `custom/docs/TASK-i18n-five-languages.md`):
  vi_VN, de_DE, da_DK, pt_BR, ja_JP next to ko_KR. Figma pages `01 Screens · VI / DE / DA / PT-BR / JA` and the
  `99 i18n Strings (data)` export (`custom/i18n/figma_strings.json`, `glossary.json`) are the source; the rest was
  translated to match them. Tools: `custom/tools/i18n/sync_ts.py` (after any text change), `fill_from_figma.py`,
  `subset_noto_jp.py`. The Simple language list (`SLanguageCombo.qml`) shows only languages with a Simple
  translation; Français is not listed (user 2026-11-23: no French translation, removed from the Figma S57 line too).
  Noto Sans JP (subset) is bundled; CJK fallback Roboto → KR → JP, set once (never change substitutions at runtime:
  on Android old text then drew kanji with Hangul glyphs, found 2026-11-24 on the device). Labels with a fixed width may shrink to
  80 % (`SText.fitMin`); Figma short forms are used where it shortened a text (hold-to-stop "… · %1/%2").
  Number / date formats stay the same for every language (later decision).
- Fly-screen alerts (user 2026-12-18, option A, Figma v1.2 rule §8-A, task 44648): one stack top left (x 136, status
  strip + 16, ≤ 760 wide): 64 px mission strip (no Pause button, tap → Skip), at most 2 rows of 72 px (danger → warn →
  info, oldest first), "+N alerts" chip → messages panel. Info rows leave after 8 s. Titles one line (elided), detail on
  tap. Rows with buttons always stay in the stack, also above 2 (PR #391 review; user confirmed 2026-12-22, exception to §8-A "max 2"). `custom/docs/TASK-fly-alert-compact-stack.md`.
- Slow mode (user 2026-11-28, option 1): until the firmware has `SLOW_ON` (plan A switch S104 / S105,
  `custom/docs/TASK-firmware-low-speed-mode.md`) Advanced S79 lists Slow (mode 30) under OTHER (EU C2 needs a
  low-speed mode the pilot can choose). A drone without mode 30 answers "No such mode 30": the mode is then hidden for
  that drone. Remove the row when SLOW_ON exists. Simple S28 also lists Slow since 2026-12-03 (user; Figma v1.2
  S28b 631:7632: "Low speed · max 3 m/s", says that return home / missions / Go here fly at normal speed, because mode
  30 limits only itself); S28 (386:67994) with the SLOW_ON switch stays the plan A design.
- Traditional Chinese (Taiwan) zh_TW (2026-11-28, `support_multi_lang`, user: Taiwan drone terms from the web):
  `qgc_simple_zh_TW.ts` (glossary column "zh": DJI zh-TW wording, CAA 遙控無人機管理規則 禁航區 / 限航區, 繫留, 喊話器,
  探照燈, 訊號 not 信號; Microsoft zh-TW punctuation), core `qgc_source_zh_TW.ts` / `qgc_json_zh_TW.ts` taken from
  branch `support_zh_tw`; language value 10000 → QLocale(Chinese, TraditionalHanScript, Taiwan); Noto Sans TC subset
  (`subset_noto_tc.py`, source fonts in `aqgc-build/fonts-tc`). CJK fallback order chosen once at start from the loaded
  locale, also "System" on a Taiwan device (zh_TW: TC → JP → KR, ja: JP → TC → KR, else KR → JP → TC). All Simple languages are now release languages (stable builds kept only System,
  Chinese, English, Korean, Azerbaijani + partial German/Turkish; the stable fallback check now really runs).
  Licence notices: Settings › About › Legal & licenses and `<install dir>\licenses` (Windows installer),
  generated by `custom/tools/licenses/` (see `custom/res/Simple/licenses/README.md`).
- Qt is used under the **Qt Commercial License** (2026-11-14): QGC is used under Apache 2.0; list only Qt's third-party parts.
- Advanced mode redesign (2026-11-15): the classic screens (fly, plan, settings) will be redesigned in the Simple UI
  design system (layouts, not only colours/fonts). Start **after** the Settings v2 screens; Figma design first.
  Until then Advanced mode stays the classic UI.
  2026-11-16 (user): option A = one app, the same screen frames; Advanced mode adds items to the Simple UI (Figma 02 Flows
  "E. 고급 모드 구성"). Figma drafts S58–S64: Vehicle setup summary / sensors, Parameters, Analyze tools (Log download,
  Vibration; MAVLink Inspector and App log only behind a "Developer tools" switch), Settings gets 5 Advanced categories
  (Fly screen, Video, Plan, Data & logs, Devices). Not carried over: MAVLink Console (no ArduPilot shell), GeoTag Images
  (PX4 logs only), brand image, Palette Test / Mock Link / Debug (debug builds only). The classic screens stay reachable as
  "Classic alesQGC screens" until every screen is redesigned. User reviewed S58–S69 and asked for the rest
  (2026-11-16): S70–S77 Vehicle setup (Frame, Radio, Flight modes, Power, Motors, Safety all failsafes, Tuning, Gimbal),
  S78 fly screen in Advanced mode ("Advanced" badge, More sheet: Arm on the ground, Emergency stop hold 3 s, Change speed,
  Set home here, raw messages; 6 extra values left of the PiP), S79 all flight modes (plain name + ArduPilot name in
  Advanced only), S80 mission editor (Mission / Fence / Rally tabs; only commands the company firmware accepts).
  Tuning in flight is allowed (user 2026-11-16: pilots tune while flying): S76 shows an orange "In flight: each change is
  sent at once" banner, small steps only, and "Undo changes in this flight" (back to the values at arming). All other
  Vehicle setup categories stay locked while armed.
- Cybersecurity, CE RED 3.3(d)(e) / EN 18031 (2026-11-16, user: put it in Figma so AQGC can apply it). Figma S65 Security &
  privacy (data on this device, Delete my data S67, location sharing off, signed app, security updates period, report a
  security issue, security log), S66 Link security (MAVLink signing, radio password, radio encryption, RTSP / NTRIP /
  Altitude Angel status), S68 Firmware (signed files only, no downgrade), S69 Devices (open services, default off),
  entry points S22 card, S27 "Link protection" row, S48 "Security, privacy & legal". Rules: 00 Overview §10.
  Found in the code (fix with this work, do not copy the values anywhere):
  hard-coded NTRIP caster account in `custom/src/RTCM/NTRIPRTCMSource.cpp` (`get_caster_xml`); Doodle Labs radio login with the
  factory account and TLS peer verification off in `custom/src/ARLink/ARManager.cpp`; NTRIP user/password and API keys
  stored in plain QSettings and NTRIP sent over plain TCP with Basic auth; no MAVLink 2 signing in this QGC
  (ArduPilot supports it via SETUP_SIGNING). No "skip password" option anywhere (EN 18031 restriction). Values on the
  S65 mock (support period, security contact) are examples: the company must set them.
- Tests (2026-11-15): flight-state and memory tests run on ArduPilot SITL — company firmware. Since 2026-11-28 (user):
  firmware `main` Z01.08.00 (`4c9b3258`, Tuleap APM4.5.git), built in its own WSL copy `~/APM-Z01.08` (branch
  z0108-main, `aqgc-build/build_z0108.sh`); `aqgc-build/sitl.sh` uses it (`AQGC_FW=~/APM4.5` for the old tree, whose
  binary is Z01.07.00BT01 `c40bf8f2`, branch Z01.07.00_EASA). Do not build or edit `~/APM4.5`. MockLink only for quick
  UI checks. Gimbal / yaw tests: `aqgc-build/mountsetup.py` (tilt-only servo mount + reboot), `mounttest.py`,
  `mountcand.py`, `run17595.sh` (#17595: on a mount without yaw axis ArduCopter turns the vehicle to param3 of every
  DO_MOUNT_CONTROL; same on Z01.07.00BT01 and Z01.08.00).
- R3 (RHYTHM 3) gimbal on the FC: **MNT1_TYPE = 6** (user 2026-11-28; "Gremsy" = MAVLink Gimbal v2). Firmware facts
  (Z01.08.00): the backend accepts only a HEARTBEAT with MAV_TYPE_GIMBAL from component 154 on a link the FC has (search
  10–60 s after boot, until arming), then needs GIMBAL_DEVICE_INFORMATION and attitude status every second, else the mount
  is "not healthy" (blocks arming only with ARMING_CHECK bit 16 camera; the company value 32254 has it off). Once found,
  the FC streams its own target (RC ch9/10 by default) and overrides commands sent straight to the gimbal. The R3 SDK says
  the R3 sends its heartbeat as MAV_COMP_ID_CAMERA (100) on UDP 192.168.2.119:14551: check on an R3 drone whether the
  FC finds it before changing the app's gimbal command path. The company reference file has MNT1_TYPE 0 (S60 flags 6).
- Tap-to-aim (long press on the video, desktop only, `CodevCameraControl::gimbalControlInImage`) is off on ArduPilot
  (user 2026-12-12, round 10 backlog item 18, option B): the FC turned the vehicle to the image x as a heading.
- `guidedMaximumAltitude` default 120 m. "EasyGripper" is the smart-controller name, not a payload (use "Winch").
- App version shown in the menu / About is a fixed string in `src/QmlControls/QGroundControlQmlGlobal.cc` qgcVersion()
  (not APP_VERSION_STR): **V02.00.00BT03** since 2026-12-05 (BT02 = 2026-11-29, Tuleap Image Release #37569 under SW Milestone #28591).
  Change it for every QA image. Tuleap Image Release links: new image `superseded` → previous, milestone `_is_child`,
  fixed bugs `fixed_in` (user 2026-11-29: keep the bugs' existing V01.30.00BT03 #37279 links).
- #9225 (user 2026-11-29): an ArduPilot drone that starts in Stabilize is switched to Position Hold on the ground once
  it has a 3D fix, once per connection (SimpleRoot). #9570 EG default button mapping: see below.
  Mapping sheet (2026-12-03, "EasyGripper button mapping.pdf", not in git): wheels = gimbal pitch / yaw "as AVIATOR",
  Video = record, Photo = photo, II = thermal on/off, H = RTH **only after holding >= 2 s; a short press does nothing**
  (user 2026-12-03; leaving RTL also needs the 2 s hold, option A; done in core Joystick `_apmRtlHoldMs`, both modes), M = manual / auto (replaced 2026-12-04, see below), C1 / C2 = zoom out / in, C3 = gimbal centre (press) / straight down -90 deg (hold), both
  sticks down and inward = emergency landing (dropped 2026-12-04, see "No stick gesture" below).
  Key codes (2026-12-04, "EasyGripper_keymap.pdf", not in git; Video / Picture names corrected by adb tuning T1
  2026-12-07): Picture KEYCODE_SYSRQ 120 (older images BUTTON_3), Record KEYCODE_MEDIA_RECORD 130 (BUTTON_4; the ROM
  passes it only to the package org.Agosdyne.alesqgc, Tuleap #41000), || BUTTON_5 192, H BUTTON_6 193, M BUTTON_7 194, C2 BUTTON_8 195,
  C1 BUTTON_9 196, C3 BUTTON_10 197; sticks AXIS_X / Y / RX / RY, jog dials AXIS_Z (pitch) / AXIS_RZ (yaw); Power = system.
  User 2026-12-04: **M = Position Hold <-> Guided** (Position Hold -> Guided, any other mode -> Position Hold; **only after a
  2 s hold in every mode** since user 2026-12-06 (round 5 #3; before only in RTL / Land), a short press does nothing,
  like H; no countdown on screen),
  **C3 press < 3 s = centre on release, held 3 s = straight down** (pitch -90, body yaw 0). Done in core Joystick
  (actions "Position Hold / Guided", "Gimbal Center / Down (hold 3 s)", signal pointGimbalDown) and JoystickAndroid:
  a gamepad with these keys + both dials gets the default buttons (only if no button action is stored) and the dial
  gimbal axes (only if not calibrated), matched by key / axis code, never by button number (numbers depend on the
  keys Android reports). Stick axes still come from the calibration. Not tested on an EasyGripper.
  adb tuning on the controller: `custom/docs/TASK-easygripper-adb-tuning.md` (key table, values, adb commands, results).
  **No stick gesture in the app (user 2026-12-04):** both sticks down and inward is the firmware's arm / disarm; the
  app adds no emergency landing or stop to it. Company firmware Z01.08 (`ArduCopter/motors.cpp` arm_motors_check,
  changed from ArduPilot in 557db88a2f): **arm = throttle low + yaw right + roll left + pitch back (both sticks down and
  inward) for 2 s**; disarm = throttle low + yaw left for 2 s (landed, or any time in a manual-throttle mode such as
  Stabilize); armed on the ground with throttle low also auto-disarms after DISARM_DELAY (reference 2 s since user
  2026-12-04, was 6; plus ~1 s land detection; RTL / Land / Auto landings disarm by themselves). Stick arm also in Guided:
  reference GUID_OPTIONS 1 (user 2026-12-04). The drones need these values from the firmware / production side. So holding both sticks
  inward arms a disarmed drone and, once landed, the drone disarms (user 2026-12-04 description). ARMING_RUDDER 2.
  **Emergency stop (user 2026-12-04, controller sheet "Motor Start · Stop · Emergency Stop"):** Thermal (|| BUTTON_5) +
  Zoom In (+ BUTTON_8) pressed within 2 s and held 5 s = force disarm (Vehicle::emergencyStop 21196), core Joystick
  `_handleEmergencyStopCombo` (bound to the keys, not to actions; both keys' own actions are held back during the
  combo, Thermal acts on release); countdown S119. Simple mode: red rail button "Emergency stop" while armed → hold
  3 s sheet (S118, Figma 649:7772 / 649:8079); Advanced mode keeps it in More (S78).
  The Argos_Stable4.4 app has no stick gesture either (its only combo is AVIATOR RC7 + RC15 switches held 5 s =
  force disarm, `AVIATORInterface.cpp`; RC8_OPTION 31 = FC motor e-stop switch).
- Tuleap Bugs workflow: New → In Progress requires Close Date (QA field), so a developer cannot move a New bug; In
  Progress → In QA is the developer step (Resolved comment, 7 items). Fixed is set by QA only.

## Build and run

- CI builds Windows (installer) and Android (APK, Qt 5.15.2, NDK r21e, GStreamer 1.22.12, SDK android-30) on every push.
  Artifacts are on the Actions run page of the PR.
- Local debug run with a mock ArduCopter (debug build only):
  `AlesQGroundControl --simple-mock --fake-mobile` (`--fake-mobile` = full screen like a tablet).
- MockLink cannot switch to Guided/Auto: take off / start mission end with "Vehicle failed to change mode".
  Flight states need SITL or a real drone.

## Gotchas learned

- `FactPanelController` is in `import QGroundControl.FactSystem 1.0`. Create it only after
  `vehicle.parameterManager.parametersReady` (use a `Loader`), or it binds to the offline vehicle.
- Units need an app restart in QGC. `SimpleTheme.applyUnitSystem()` suppresses the classic "requires restart" popup
  (`_setIgnoreQGCRebootRequired`) and the Simple screens show a plain hint instead.
- The PiP view is anchored under `PipView`, so rounded corners are an `OpacityMask` on `mapControl` / `videoControl` in `FlyView.qml`.
- Android CI on the Windows runner: Git's `sh.exe` must be off PATH before qmake; build with `ENABLE_VERBOSE_OUTPUT`
  (qmake `silent` breaks under cmd); Gradle 5.6.4 needs Java 11; androiddeployqt needs a pinned SDK platform.

- Windows release: the VC runtime DLLs must not be older than the compiler (MSVC 14.40+ code crashes in std::mutex with an
  older msvcp140.dll). Post-link copies them from `VCToolsRedistDir`; the installer installs them next to the exe.
- Bing tiles: imagery is requested with en-US (ko-KR returns empty tiles from zoom 16); road tiles use the dynamic endpoint.
- Performance (2026-11-16): in Simple mode the hidden classic mission editor list (PlanView) and GeoZoneMakeView
  (MainRootWindow, Loader built on first Advanced use) are not created. Start-up is ~7.5 s; the rest is framework
  start-up (C++ init, QML load, ~3 s before the first frame) and needs a native profiler (WPR, admin) to go further.
  Beta tags: `simple_ui_v1_2026111501` = 23d510eff (before these two commits); `simple_ui_v1_2026111601` = 3bc7e150a (with them, CI APK / installer).
  Team release (2026-11-17): `simple_ui_v1_2026111701` = 6c9f22a11, files + Korean release notes in
  `AQGC_Simple/builds/simple_ui_v1_2026111701/` (no GitHub Release: the repo is public; user shares the files).
- Local build/test environment: `C:\Users\jsh06\aqgc-build` (Qt 5.15.2 via aqtinstall, jom, `build_rel.bat`, `tests.bat`,
  `test1.bat <file>`, `ui.ps1` UI driver incl. `hold`, `sitl.sh` + `sitl.py`, `payloadtest.ps1`, settings backup).
  Keep nothing durable in `%TEMP%\claude\...`: it was wiped twice on 2026-11-16. The repo is built through `subst Q:`
  (recreate after a reboot). The app connects to SITL over TCP 5763 (a new exe path gets no inbound UDP 14550 through the
  firewall). In .bat files quote `-o "file,txt"` (cmd splits arguments at commas).
- Qt 5.15 QML: an inline `component X:` with a `default property alias` inside an SPanel-based file overflowed the stack
  on creation (0xC00000FD). Put such components in their own .qml file (`SPayloadCard.qml`).
- `vehicle.hasGripper` is CONSTANT but reads GRIP_ENABLE: bind it together with `paramsReady`, or it stays false.
- After changing an app icon (`resources/icons/qgroundcontrol.ico`), delete `AlesQGroundControl_resource.res` in the
  build dir before a local build: the .res is rebuilt only when the .rc changes, so the exe keeps the old icon.
- After changing `CustomPlugin.h` (members), delete `QGCToolbox.obj` in the build dir before a local build: the toolbox
  creates the plugin through `#include CUSTOMHEADER` (a macro), which qmake's dependency scan does not follow, so the
  old object keeps the old class size → heap corruption at start (0xC0000374). CI builds are clean, not affected.
- Step 8 SITL notes (2026-11-18): RC_CHANNELS_OVERRIDE from system 255 on TCP 5762 moves the RC_CHANNELS values the app
  sees (`aqgc-build/rcsweep.py`), good for S81; CompassMot ignores it (throttle stays 0 %) and the company SITL then
  dies with a floating point exception when CompassMot ends — restart SITL after an S85 test. A parameter set by
  another tool (sitl.py set) did not always reach the app's cached value: compare parameter files against a fresh
  app start. A Row child sized from the Row (`MouseArea { width: parent.width }` inside a Row) made a polish() loop
  that hung the app: put such MouseAreas next to the Row with anchors.fill. A Loader that holds a fact must not
  depend on the sheet's `visible` when onClosed still needs the fact (ESC_CALIBRATION reset). Strings with \" in
  qsTr() fail the static translation check: use “ ” quotes.
- Step 9 (user 2026-11-18, "권고한 순서대로"): before deleting classic code, the classic-only features get Simple
  screens: S93 / S94 manual connections + RTK serial source, S95 USB gamepad, S96 custom actions (done 2026-11-18, see
  TASK-advanced-mode-redesign.md "Step 9"). Rajant radio settings: not needed (user 2026-11-18). Classic UI removal
  (user 2026-11-18 "go to step 2"): stages A–C + D1 done (TASK "Step 9" table) with S97 Mission options, S98 on-screen
  sticks, S99 Vision LiDAR. `mainWindow.simpleUI` is now a constant true and the classic screens cannot be opened.
  The build compiles **custom/qgroundcontrol.qrc** (hand-edited; do not regenerate it with custom/updateqrc.py, it
  would drop the Elistair entries); edit it together with the root qgroundcontrol.qrc and the exclusion list. QML
  modules also need their qmldir lines removed. APM / PX4 setup pages live in src/FirmwarePlugin/*/…Resources.qrc. The app's own TCP / UDP links: `linkManager.createConfiguration` → edit copy → `endCreateConfiguration`
  (new) or `endConfigurationEditing` (deletes the copy); a cancelled copy must be deleted with
  `cancelConfigurationEditing`. Custom action tests: point `savePath` in the ini to a scratch folder (restore the backup
  after), never the real OneDrive folder. ui.ps1 `key <vk> [n]` sends key presses (8 = backspace; WM_CHAR backspace
  does not delete in a TextInput).
- YellowScan LiDAR phase 2 (2026-11-19, base #318 / #319): the four watchers (`custom/src/YS/LiDARAcquisition|Alerts|
  TrackRecorder|MissionAuto.qml`, qrc `/qml`) are loaded by MainRootWindow (`mainWindow.lidarAcquisition` etc.);
  `showLiDARCriticalMessage` goes to the Simple red banner (S102, queued, hold to stop). S103 banner only after the
  LiDAR answered once in this connection. S53 Manual / Auto = `ysMissionStartStop`. The app sends status requests as
  system 1 / component 25 (the LiDAR's own ids); test with SITL + `aqgc-build/fakelidar.py` (TCP 5762, control file
  fakelidar.json: silent, USB low/full, overheating, Start reject).
- Elistair SAFE-T connection (2026-11-20, #317, Figma S54): S54 has connection type TCP / UDP, station IP, port,
  "Connect when the app starts" (autoConnect) and Test; each value is saved by ElistairStationManager at once and
  restarts a running connection, so the connection rows are locked while armed. Advanced mode only: frame version
  (Auto default) and the ground-power action (noPowerFailsafe; Auto land asks first). The classic Station Setup is gone.
  S16 torque (user 2026-11-20): 0–10 steps of 10 % with ‹ ›, as the classic #317 panel (presets 0/30/100 % removed);
  the shown step is a reference only (set value, else applied value on Extended V1 "≈"; unknown: ‹ = 0, › = 1).
- QML: a Loader with an explicit height also resizes its item: use `height: active && item ? item.implicitHeight : 0`
  (item.height gives 0 forever; with no height an inactive Loader keeps its last height).
- QML (Qt 5.15): a RegExp kept in a `property var` is not a RegExp any more (TypeError on .test): keep it inside a
  function. Do not name a QML function `valueOf` (or other Object.prototype names): calls resolve to the built-in.
- The NTRIP source writes the caster table to `rtk_data.xml` in the working directory (git-ignored).
- Local build on Windows: nmake/jom rules break when the source path has spaces ("code review") — build from a path
  without spaces (e.g. a directory junction). Tests: `custom/tests/simple/README.md`.
- Qt Quick Controls 1 leaks: every Controls 1 control parents its style QQmlComponent to the global Settings object
  (never freed). QtQuick.Dialogs FileDialog builds such a QML implementation at once → `QGCFileDialog` creates its
  dialogs on first open (2026-11-29). Avoid Controls 1 types in pages that are created often (QGCMapPolygonVisuals
  still has a QGCMenu: ~8 objects per Area mapping visit).
- Android builds compile QML at run time (no qtquickcompiler) with a disk cache in the app cache folder; on a full
  disk start-ups died in QQmlThread (#26657 log): below 200 MB free the disk cache is turned off (fix/eg-storage-settings).
- SITL helpers: the app's GCS heartbeat (system 255) is forwarded on TCP 5762 — a pymavlink script must lock onto the
  vehicle heartbeat, or it uses ArduPlane mode numbers (RTL 11 = Copter DRIFT, GUIDED 15 = AUTOTUNE). `sitl.py` does now.
  ArduPilot battery failsafe stays latched until reboot (blocks every later arm in a test run).
  Signed pymavlink helpers: run them with `MAVLINK20=1` (pymavlink 2.4.50 drops the signing setup when it switches a
  connection to MAVLink 2, so the first connection of a process sends unsigned). A drone keyed with SETUP_SIGNING sets
  its signing clock to initial_timestamp + 60 s. Relay that logs / checks signed frames app <-> SITL:
  `aqgc-build/sigproxy.py` (found 2026-12-11: queued copies signed at queue time = replays, class 22).

## Next steps (agreed order)

1. Verify v1 on a real device (user is testing the CI APK / installer) and SITL: flying, paused, returning, landing,
   link lost, low battery. Fix what the user reports.
2. v2: ~~Korean strings + bundled fonts~~ (done 2026-11-14: `translations/qgc_simple_ko_KR.ts`, `custom/res/Simple/fonts/`;
   check Korean label overflow on the device) → remaining Settings categories (~~Connection S22~~, ~~Remote ID S47~~, ~~Map & offline maps S46~~, ~~Payloads S52–S55~~ done 2026-11-15;
   S56 with the payload panels) → fly screen (~~video main S18/S49~~, ~~map controls S30~~,
   ~~map tap menu S35/S36/S38~~ (2026-11-16), ~~payload panel S10/S16/S17/S50/S51~~ (2026-11-16),
   ~~S56 cards~~, ~~S43 camera settings~~ (2026-11-16); ~~tether profile S11~~ (2026-11-16); S13 cleaning waits for device support) → ~~flight zones~~ (done 2026-11-15) → Plan (~~waypoint S23~~, ~~saved missions S24~~, ~~corridor S40 / structure S41 / LiDAR S42~~ 2026-11-16) →
   ~~change admin PIN and store it hashed~~ (2026-11-16) → Advanced mode redesign in the Simple design system (Figma first).
3. **Confirmed 2026-11-17 (user: "인계 문서대로 모두"): do both hand-off tasks, including the changes to the classic
   Advanced UI (PIN removal + state kept, S44 / S58–S80 redesign) — an agreed exception to rule 2.**
   **Next code task (user 2026-11-16): MAVLink 2 signing (done 2026-11-17) + CE RED security fixes** — read
   `custom/docs/TASK-security-mavlink-signing.md` (design, hook points, SITL checks, tests). Also remove the Advanced PIN.
   Then the **Advanced mode redesign** (Figma S44, S58–S80): read `custom/docs/TASK-advanced-mode-redesign.md`
   (screen list with node ids, classic controllers to reuse, order, tests).
4. Open items: the signed Android release path (push to `Argos_Stable4.4` with keystore secret) is untested (the user
   checks the keystore). No Google Play upload (2026-11-16), so target SDK android-30 stays. `ci/android-diagnose` deleted.
5. (2026-11-20) PR #311 is waiting for developer review. D2 (remove classic QML still named by C++) only after that
   review (user decision). Current status and open items: `handoff.md` section 3.
6. (2026-11-21, user) code-review high Pass criterion for QA images: **no important finding that affects flight
   safety** (flight commands, plan send / block, failsafe behaviour). Display-only importants and nits are Pass and go
   to Tuleap as Low bugs for the next image. Round 12 (47a0985b3..4251bf27d) = Pass; BT01 = tag
   `simple_ui_v1_2026112102`. Core read-only additions for the Simple UI (`Vehicle.defaultComponentId`,
   `Vehicle.fenceStatusBreached()`) are an approved rule-2 exception (user 2026-11-21): small read-only core
   accessors the Simple UI needs may be added unguarded, in their own "Core:" commit, with no behaviour change.
7. (2026-11-29) PR #324 merged (rebase). BT02 = tag `simple_ui_v1_2026112901` (c2039da6b), code-review high Pass.
   Open branches for EasyGripper bugs: `fix/eg-storage-settings`, `fix/eg-qgc-bugs` (not merged, not built). See
   `handoff.md` 2 / 3-0-b. Argos_Stable4.4 merge stays last (its #321 e-stop release is already in fix/eg-qgc-bugs).

8. (2026-12-04) code-review max on `feature/simple-ui-v1.2` = Fail (15 important, flight safety). All 15 fixed in one
   commit each (14d2291cb..3cec73f1d), built, not yet tested on SITL. Next: user re-runs code-review, then SITL checks
   and the items cut by the 15-finding limit: `handoff.md` 3 "0-a" (full list kept locally in
   `aqgc-build/reviews/code-review-max-2026-12-04-candidates.md`, not in the public repo).
9. (2026-12-05) Round-2 fixes (d3e971d41..860f33f73) SITL-tested: all pass except untestable #8 Rajant, #13 joystick
   (EasyGripper T12b) and the e82e4685e armed lock; #1 had a regression, fixed in 7996cce41. Tag
   `simple_ui_v1_2026120501` (7996cce41) CI green = current test APK. EasyGripper adb tuning on the real controller is
   requested from a developer for 2026-12-07 (`custom/docs/TASK-easygripper-adb-tuning.md`). Next: code-review round 3
   (user), the one-off SITL PANIC "Location cannot be (0,0,0)" after a SITL restart with the app connected, memory test.
   State: `handoff.md` 3 "0-0".
10. (2026-12-06) Code-review round 3 (a0bae2f0f) = Fail, 15 important. EasyGripper joystick #6 / #12 / #5 fixed
   (9ecc0e3d2..b0529c191, tests f8b6093bb), SITL 19/19 with a virtual pad; tag `simple_ui_v1_2026120601` = test APK for the
   2026-12-07 EasyGripper tuning (T8 / T19 on the device). Next: the other 12 round-3 findings, then code-review round 4.
11. (2026-12-06) Round-3 fixes, user order #1, #9, #11, #10, #13, #2, #3, #14, #15 (ffbb39fe2..1554e4c5f, local, not pushed):
   all SITL / app checked except #9 terrain-loading state, #14 on a serial link (EasyGripper T20 gives the FC USB VID/PID)
   and #15 against a real camera (no RTSP server here). Rajant: no UI, no built-in password, no login without
   RAJANT_PASSWORD (user: not needed now). #15 Figma S64b 651:62 (v1.2 page) + S66 text. Leaked passwords (RTSP camera,
   Rajant, earlier NTRIP) must be changed on the devices. Left: round-3 #4, #7, #8, then code-review round 4.
   Facts: ArduPilot AUTOPILOT_VERSION uid = 0, the board id is uid2 (`Vehicle::unitIdStr()`, parameter files get
   `# Unit:`; never write the value in public docs). S60 / S87 per-unit list also has BATT*_VOLT_MULT / AMP_PERVLT /
   AMP_OFFSET / VLT_OFFSET (BATT_VLT_OFFSET, not VOLT), COMPASS_DEC, COMPASS_MOTCT / MOT*_XYZ, FENCE / MIS / RALLY_TOTAL. Camera sign-in = VideoSettings rtspUser /
   rtspPassword / fpvUser / fpvPassword (SecureStore), sent as rtspsrc user-id / user-pw only to the address's host.
12. (2026-12-06) Code-review round 4 (whole branch, user rule) = Fail, 15 important + 7 cut by the limit: all fixed in topic
   commits 6bf5b9b8a..d887f0429 (local, not pushed), SITL / app checked except #10, #2 lock, #8 KML, Enpulse, joystick,
   multi-vehicle key. State: `handoff.md` 3 "0-0". Next: push / tag (user), code-review round 5.
   Splitting hunks: never `git apply --cached --unidiff-zero` with a subset of -U0 hunks (pure insertions landed on wrong
   lines); `aqgc-build/hunks.py` writes the index text itself.
13. (2026-12-07) Code-review round 6 fixes (1ff116963..e228a159d, local, not pushed): all 15 done except the round-5
   cut list (21 items) — next. #13 Doodle radio removed (user), #15 S39 ground row / S23 leg terrain, #9 S120 parachute
   (Figma 672:8016). Checklist `custom/docs/REVIEW-defect-classes.md` classes 12–16; class 16 lists classic-only features
   with no Simple place yet (user decides). State: `handoff.md` 3 "0-0". Never commit `src/main.cc` (TEMP-DIAG).
14. (2026-12-07, user) Classic-only features (checklist class 16, both sweeps): **implement all of them** in the Simple UI
   (Figma first), except NextVision (not used) and the "not needed" list (log replay, plan KML export, MGRS / UTM entry,
   force arm, orbit, VTOL-only, ROI: company firmware refuses DO_SET_ROI_LOCATION). Order: finish the round-5 cut
   items first (A -> B -> C), then flight safety (C2 link quality warning, fence state in flight, contingency inputs /
   self-test with GeoCage, alarm distance, set current waypoint) -> payload -> setup -> the first sweep's other items.
15. (2026-12-07) Round-5 cut items all done and pushed; tag `simple_ui_v1_2026120702` (c356a2e51) CI green = test build.
   Class 16 done so far: S121 fence state, S46 zone warning distance, S19 mission progress card + S122 fly from a
   waypoint (Figma S122b paused). C2 link quality warning (user: support it) = S123 / S123b: core judges the last 5 s
   loss (`linkLossRecentPercent`), SiK dBm only, RC RSSI, with hysteresis; banner in flight only. APMFirmwarePlugin
   already scales ArduPilot RC RSSI 0-254 to %: do not scale again. Next: user runs code-review max, then fence
   contingency inputs / self-test + GeoCage editor. State: `handoff.md` 3 "0-0".
16. (2026-12-07) Code-review round 7 (max) = Fail, 15 important. All 15 fixed, one commit per number (6292ae855..cbdcc058f;
   #8 and #9 share one commit), Figma UX note 674:8108 updated. SITL-checked: #1, #10 (S27 loss 0 %), #15 (frame
   + -> X confirmed then restart), #8 (circle zone from a file drawn). Not tested: #3 / #11 (no gamepad), #4 latched
   failsafe, #7 forged link, #9 online zones (no AA key), #12 Stop waiting, #13 in flight, #14 double Go here, #2 / #5 / #6
   on SITL. Next: the 7 cut items and 2 pre-existing bugs of round 7 (`aqgc-build/reviews/code-review-max-2026-12-07-round7/`),
   then code-review round 8. Gotcha: `QJsonArray{arr}` copies arr (no nesting): append into a new array.
17. (2026-12-08) Developer PR #336 (sensor calibration, bug #40946) was on the remote first: round-7 commits rebased onto it,
   overlap fixed in 0c86df268 (abortCalibration also ends #336's answer timer and compass probe). Round-7 cut items
   (V19-b, V5-b, V19-a, V11-b, V3-b, V3-a; V15-a was already fixed by #11) and pre-existing V16-b (CompassMot stop waits
   for the drone) / V17-b (log download on vehicle change) fixed, ad27fcb60..d9e8ed0bc, Figma note 674:8108. Local, not
   pushed. SITL-checked V19-b, V19-a, V16-b (V5-b by unit test); S78 "NaN V" fixed. Pushed, tag `simple_ui_v1_2026120801` (40a394b8f) CI green
   = current test build. Code-review round 8 (max) = Fail 15.
20. (2026-12-08) Code-review round 10 = full backlog (max, all findings; user method: shrink this list, later findings
   = "new" vs "existing"): 40 important, 14 pre_existing, 65 nits; `aqgc-build/reviews/code-review-max-2026-12-08-round10/`
   backlog.json. User decisions: S60 may change parameters in flight (speed etc.) but only after a warning + confirm;
   signed replay must be dropped (per-stream timestamp); per-drone keys (option (나)) also tell drones apart by board id
   + key, so a second drone with the same system id is blocked (RF pairing makes it unlikely). Order: group 4 (signing
   and drone identity) first, then the other groups by class.
   Progress (2026-12-08 evening): high-review fixes + group 6 (settings / parameters) done, cba374a4e..eb93a7814, local, not
   pushed. Next: re-run `/code-review high` (the background run was cut by the session end), then the high-4 deferred items
   and the other backlog groups. State: `handoff.md` 3 "0-0".
   Later (2026-12-08 night): My zones integrity (class 15) fixed for every high re-run finding, 9e00fe4e3..654dc39c9 (rule: every
   outline in `SimpleMyZonesFence/outlines` must be in the list, else "not confirmed" blocks every fence send). Push failed
   (connection reset): not pushed. Next: push, re-run `/code-review high a01ccbbe7..HEAD` (cut unfinished), then H4, H7, H8–H13.
19. (2026-12-08) After round 9 (user): product scope set (one drone, TCP / PX4 low, forgery within signing); second drone
   refused with a warning toast (e2d497f6f, cb61a4847); AA key: no CI key, S46 only, AA host over HTTPS only
   (478b8113b, e6a55e668). Next: #13 pairing key (user decision), then round-9 fixes by class. Local, not pushed.
18. (2026-12-08) Round-8 15 fixed (38ef66e9f..8b590b334) + 9 of 10 cut items (d98d194a2..2a8552335), local, not pushed; Figma note
   674:8108. L3 (user 2026-12-08): RC RSSI 0 = no signal (255 = not reported). Signing: a paired sysid now refuses unsigned flight-state
   messages from any component and other-key packets on every link; forgotten when its Vehicle is removed. Camera sign-in host is
   stored (rtspSignInHost / fpvSignInHost). Next: push / tag (user), L3, code-review round 9. State: `handoff.md` 3 "0-0".
21. (2026-12-07) EasyGripper adb tuning T1–T18 done (results: TASK-easygripper-adb-tuning.md section 6). PR #338
   (`fix/eg-joystick-defaults` -> `feature/simple-ui-v1.2`, not merged): Picture / Record defaults fixed, dial virtual
   buttons = Gimbal Up / Down / Right / Left, R3 Picture / Record keys switch the camera mode (Picture while recording
   = nothing). The R3 moves only through the gimbal button actions (QGCCameraManager -> CodevCameraControl), not the
   dial axes; its speed is the camera setting GB_SPEED. User-checked on EasyGripper + R3. Review fixes (609404098): defaults only on an
   identified EasyGripper; dials drive the gimbal through the virtual buttons only (dial axes unmapped). Merged 2026-12-08
   (squash bfabf5b1c).
22. (2026-12-08, user) UI bugs from Tuleap: **one branch `fix/ui-bugs-2026-12`** (from feature/simple-ui-v1.2), one commit per
   bug (`… (bug #n)`), one PR at the end; flight-safety fixes get their own branch. Update handoff.md / CLAUDE.md with the work.
   #27680 corridor screen showed the classic polyline tool strip (Basic / Trace / Load KML): skipped in the Simple UI like the
   polygon (ff273d11c). The 2026-11-20 Resolved comment on #27680 had the wrong cause (no change then). Not device-checked.
   #40942 S95 stick calibration dots were drawn with the classic 2:1 picture fractions (left / right edge at rest): centred per box,
   move x4 / x2 (5f8684331). Not device-checked.
   Already done, no change: #40943 map provider choice (6757fd0e8, S46), #40945 S03 stepper / presets out of sync (v1.2 S03 has
   no stepper, 16cfbc693). #40944 (user: in this branch) core APMFirmwarePlugin had no multirotor speed support, so S78 Change
   speed was always off: WPNAV_SPEED limit / max and DO_CHANGE_SPEED ground speed (81968d888, built, not SITL-flown).
   2026-12-09: S39 ground fix and change speed in Guided checked on SITL (signed APK eb083a8db). The Guided/Auto-only change-speed
   rule was reverted (user: needs an exact per-mode definition; the applied speed also stays for RTL). User: open the PR for these
   commits first, then fix the Figma v1.2 vs app findings after the merge. PR #345 opened (not merged; no build CI on this
   base, Claude Code Review only); its 4 review comments fixed, replied and resolved (4186f81b0..8c5dcca57): level RTL return
   leg for multirotors only, change speed clamped to WPNAV_SPEED in the plugin, S39 battery text "without payload" (no approved
   loaded flight times: change only SimpleReference.usableMin()), S39 ground "missing" for a point no sampled leg touches.
   #40947 S39 battery = product flight time (user): `SimpleReference.flightTimeMin` 59 (catalogue AQUILA max without payload),
   usable = x (100 - batteryPercentRemainingAnnounce) %, ArduPilot multirotor only; not estimated = orange (afc2cc31f).
23. (2026-12-09) Figma v1.2 vs app comparison: 55 Tuleap bugs #41517–#41571 (+ #41574 waypoint speed shown 5 m/s, flown at
   WPNAV_SPEED; fix method to be decided), all in Notion; list in `aqgc-build/reviews/figma-v12-compare-2026-12-09/FIX-LIST.md`.
   Fixes on branch `fix/ui-bugs-2026-12-b` (from e68cb6a1e), one commit per bug, easiest first: A3 #41519, A6 #41522, B1 #41525, B3 #41527,
   B11 #41535, C17 #41561 done (device + SITL checked, not pushed; SSheet now has a ✕ unless locked, SButton / SToggle got
   fitMin / offColor). Fly-screen overlap (user "비행 화면 겹침부터"): B14 #41538 banners fit their text and stay left of the
   map buttons / camera panel (962135e74), B15 #41539 S25 / S29 open in the camera panel's place and S02 / S29 end above
   the PiP (6e69a9fd8), B16 #41540 S78 More sheet beside the rail above the HUD, opens at the top, rail button marked and
   toggles (9605008ba); device + SITL checked except S02 (ready drone shows S03). Then (user: "colours and shape as
   Figma") S34 pause banner dark + orange border + green Resume mission (SBanner tinted / runAction), S78 More panel =
   Figma rows (new SActionRow: icon, title, line, chevron; arm 1.5 s / emergency stop 3 s hold rows; "추가 동작", 600 wide
   at x 184, min 420 px so Emergency stop stays reachable). Zone banner (user option a): the default zone file name
   "map.geojson" without a file is no zone file, not an error (also B9 #41533, 57212890f). code-review high --fix:
   banner width binding loop, long details, Back with the hidden camera panel, S84 confirm reset. PR #349 (not merged); its review: Emergency stop row above the parachute card, panel floor from
   their real bottom (d65f8784b); S02 shows the whole list over the PiP place as Figma (02b2751ce); map buttons hide while
   a status detail / messages panel is open (a5f5dc082). User 2026-12-09: the PiP stays visible then; the S02 "Flight
   zones" caution row (no zone data) stays; the Android Back key exit prompt is not a bug. PR #349 merged 2026-12-09 (92459bb11);
   next fixes on `fix/ui-bugs-2026-12-c`: A5 #41521 S60 list / bitmask choices wait for Save (80cc46c38). B19, D8, #41574 need a user decision and are deferred (user 2026-12-09). A fixed New bug (user 2026-12-09): Close Date = fix date, then New → In Progress → In QA (no direct
   transition), a comment on each step, plus the Resolved comment. Never Fixed (QA only).
23. (2026-12-14) Branch `fix/ui-bugs-2026-12-d` (worktree `D:\AlesQT\wt-ui-d`; the main repo folder is used by other work, do not switch
   branches there). PR #363 → feature/simple-ui-v1.2 (do not merge): B5 #41529, B10 #41534, B12 #41536, #41002 (S22 M2 radio), drone arrow
   factor 2.1. Next, in this order: B17 #41541, B6 #41530, B18 #41542, C16 #41560, B20 #41544, B13 #41537 (ask: top bar layout),
   C7 #41551 (ask: keep screen on = new setting or Figma row only). Pull first: the main developer may commit to this branch.
24. (2026-12-15) PR #363 merged. Branch `fix/ui-bugs-2026-12-e` (same worktree) → PR #365 → feature/simple-ui-v1.2 (do not merge):
   B13 #41537, C7 #41551 (user: a real setting, `simpleKeepScreenOn`, default on), B17 #41541, B6 #41530, B18 #41542, C16 #41560,
   B20 #41544; all In QA. Open question: drop #27680 from the PPT? Local Android incremental builds do not copy changed Java files:
   delete `ANDROID_PACKAGE_SOURCE_DIR` in the build folder first.
25. (2026-12-16) PR #365 merged. Branch `fix/ui-bugs-2026-12-f` (same worktree) → PR #371 → feature/simple-ui-v1.2 (do not merge):
   A1 #41517, A8 #41524, B4 #41528, B2 #41526, B8 #41532, B7 #41531; all In QA. Core (Simple-only): `PlanView.simpleFitItemsLeftOf`,
   `StructureScanMapVisual` labels behind simpleUI. Next needs a user decision: A2 #41518, A4 #41520, A7 #41523, B19 #41543, D8 #41570,
   G1 #41574; then C (14) and D (8). Deferred: cherry-pick the 5 Argos_Stable4.4 camera / video fixes into the Simple branch.
26. (2026-12-16) PR #371 merged. Branch `fix/ui-bugs-2026-12-g` (same worktree) → PR #372 → feature/simple-ui-v1.2 (do not merge):
   B19 #41543, D2 #41564 (`SButton` kind `outline`), C15 #41559 (`SimpleMavlinkUnits.js`), D3 #41565, D7 #41569 (S60 part left), C11 #41555;
   all In QA with before / after images. D4 #41566: dim already works, In QA with evidence (user option b). C3 #41547: user 2026-12-16 keeps the company mode limit (ArduCopterFirmwarePlugin, 53c2263c0; Figma S79 differs on purpose), QA asked to close Wont Fix. Under a minute of reported flight time: S02 orange warning only, take-off not blocked (user 2026-12-16).
   Next needs a user decision: A2 #41518, A4 #41520, A7 #41523, D8 #41570, G1 #41574.
27. (2026-12-22) Branch `fix/ui-bugs-2026-12-j` → PR → feature/simple-ui-v1.2 (do not merge): #41173, #41523, #41563, #41546,
   C1 #41545, C14 #41558, C6 #41550, C12 #41556, D5 #41567 (S06 / S52 / S70 / S49 card), D6 #41568 (Korean terms); all In QA.
   Task #44648 compact alert stack (above). Deferred: C5 #41549, G1 #41574, A2 #41518; on hold: C8, C13, C9, D9; C3 waits for QA.

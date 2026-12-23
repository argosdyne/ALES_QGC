# Simple UI — defect classes from the code reviews (checklist)

Started 2026-12-06 after code review round 5. Most important findings of rounds 3–5 were older code with the same
mistake in more than one place, and a fix of only the reported line left the others for the next round.
So every finding is fixed **as a class**: look for the same pattern in every `custom/res/Simple` page, fix all of
them, and add a rule to `custom/tests/simple/static_checks.py` when the pattern can be found in the text.

How to use: when a review reports a finding, find its class below (or add one), search the whole Simple UI with the
"Look for" hints, fix every place, and add the place to the table. Run `python custom/tests/simple/static_checks.py`
(0 failures) and the Qt Quick tests (`aqgc-build/tests.bat`) before committing.

## Product scope for reviews (user decision 2026-12-08, after round 9)

Findings outside this scope are not fixed as important; they are rated lower or closed.

- **One drone at a time.** AQGC Simple UI connects one drone; several drones are handled by argosALES. Findings that need
  two or more drones connected at once (active-vehicle switch, sheets acting on another drone, second drone hidden)
  are out of scope (not fixed). Enforcing one connection in the app is a separate decision.
- **TCP links and PX4 vehicles** are used but are not key functions: findings that occur only on a TCP link or only with
  PX4 firmware are rated low (nit / Tuleap Low), not important.
- **Forged packets:** the radio-link threat is handled only within MAVLink 2 signing. In scope: gaps in the signing
  rules themselves (a message that must be signed but is accepted unsigned, key handling, pairing). Out of scope: other
  forgery paths when signing is off, or attacks that do not go through the drone link.
- **Known issue (user 2026-12-08, code review 10 high-4):** after a drone's link is lost, a drone with another system id
  (drone swap, or SYSID_THISMAV changed) is refused with the "one drone at a time" toast until the app restarts (the
  lost Vehicle is never removed; MultiVehicleManager refuses while `_vehicles` is not empty). Kept as is: workaround =
  restart the app after a drone swap. Not reported as a finding again.

## 1. Flight-affecting control without an armed lock

A control that changes how the drone flies or is linked must be locked while the motors run (SSettingRow
`locked: <armed>`, lockReason "Locked while the motors are on"), unless flying with it is the point (Tuning S76,
Remote ID emergency switch).

- Look for: settings facts that send to the drone or change the link (virtual joystick, Go here reference, auto-connect,
  RTK base), Save / Turn off buttons, commands that ArduPilot ignores while armed (log requests), calibrations.
- Static check: `ARMED_LOCK_TOKENS` (SSettingRow without `locked:`) — add new facts to the list. A page that connects,
  disconnects or changes a link (`createConnectedLink`, `link.disconnect`, `removeConfiguration`, …) must use `armed`.

| Place | Round | State |
|---|---|---|
| S95 USB gamepad (mode, use, button actions) | 4 #2 | locked |
| S64 Fly screen: on-screen sticks, throttle centring, Go here height reference | 5 #1 | locked |
| S69 Devices: drone link UDP, serial auto-connect, RTK base (+ survey-in values) | 5 #1 (class) | locked |
| S47 Remote ID: Save, Turn off (emergency switch stays usable) | 5 #1 (class) | locked |
| S61 Log download: Refresh, Download (Erase was locked); a running list / download stops on arming | 5 #5 | locked |
| S81 stick calibration: RC calibration flag on the drone while the sheet is open (ArduPilot "RC calibrating" refuses every arming); ended on Save / Cancel / close / destruction / vehicle switch; propeller warning | 5 #6 | fixed, tests in tst_radiocal.qml, SITL |
| Other calibrations (sensors, CompassMot, ESC, motor test): the FC itself runs them or needs arming on purpose | 5 #6 (sweep) | already fine |
| S93 manual connections: Connect / Disconnect / Edit / Add / Save / Delete locked while any drone is armed; Disconnect asks once on the ground | 6 #3 | fixed, tests in tst_manuallinks.qml |
| S22 Pair / Restart radio, band change | 6 #3 (sweep) | already ground only |
| S60 parameter value while armed: sent at once on Apply / reset to reference; now an "In flight: set %1 from %2 to %3 now?" confirm (user 2026-12-08: in-flight changes allowed after a warning); "Reset all" refused if armed after its confirm opened; S60 / S59 Restart not while armed or while values are still being written (`pendingWrites`) | 10 #21, #32, #56 | fixed (tests.bat; app not checked) |

## 2. A press, slide or hold that does not end on a cancelled touch

A MouseArea that starts a drag or a hold must reset on `onCanceled` (system dialog, screen off, window lost focus)
and must confirm only on a real movement inside the same press.

- Static check: MouseArea with `drag.target` / `onPressed` / `onPressAndHold` and no `onCanceled` fails.

| Place | Round | State |
|---|---|---|
| SSlideConfirm (all slide-to-confirm sheets) | 5 #7 | fixed, tests in tst_controls.qml |
| SHoldButton, SimpleAltitudeSheet, SimpleCameraRail, SimpleFlyOverlay | — | already had onCanceled |

## 3. Link-loss handling switched off and not switched on again

Anything that turns off the link-loss check (`setCommunicationLostEnabled(false)`, `autoDisconnect = true`) must turn
it back on on every way out (done, cancel, error, page closed) and should run only while it is really needed.

- Static check: a Simple file that sets one of them without the reverse fails.

| Place | Round | State |
|---|---|---|
| S68 Firmware: autoDisconnect only when a board is found on USB, reset on cancel / error / done / close | 5 #4 | fixed |
| S61 Log download (core LogDownloadController): never while armed | 5 #5 | fixed |
| Sensor calibration (core APMSensorsComponentController): calRunning never cleared on disconnect | 5 cut 16 | open |

## 4. Overlays stacked over a flight sheet

A flight sheet (emergency stop, return, land, take-off, mission) must be on top when it opens. The menu drawer lies
above the fly overlay, so every sheet opening and every critical alert closes the menu first.

| Place | Round | State |
|---|---|---|
| SimpleFlyOverlay.openSheet(), SimpleRoot critical alert | 5 #2 | fixed |

Round 10 backlog items 3-6 (2026-12-12). Root cause: the fly screen closes or hides what covers an alert only on
`vs.critical`, in several places, and a sheet's confirm does not check the drone's state again; modal popups of
other pages and full-screen video stay over the alerts. One rule set now: `SimpleFlyRules.js` (which fly sheet closes,
may open, may be confirmed), `SimpleAlerts.closeSheets()` (modal popups of every page), SBanner `show` / `appeared`
(full screen). Flight-safety: yes. Search: `rg 'openSheet\(|fly\._act\(|executeAction\(' custom/res/Simple`,
`rg 'modal: *true|parent: Overlay.overlay|showMessageDialog' custom/res/Simple src/ui`, `rg 'SBanner \{' custom/res/Simple/SimpleFlyOverlay.qml`.

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | Return home sheet open when a landing starts (failsafe / pilot Land keeps the state "returning"): closes on `landing`, its slide refused (#3) | fixed | the slide sent RTL over a failsafe Land | tst_flyrules |
| 2 | `openSheet()` (rail Return home / Land / More, banners' Return home / Land, tether alarm Land, mode sheet RTL / Land, mission card Skip → waypoint): command sheets refused while lost (#4) | fixed | one gate for every opener | tst_flyrules |
| 3 | Mode sheet (S28 / S79): closed on lost, `_setMode` refused while lost (#4) | fixed | it was in no close list | tst_modesheet test_nothing_sent_while_lost |
| 4 | Mission card Pause: nothing sent while lost (#4) | fixed | no gate | - |
| 5 | More (S78) closed on a battery alert cancelled its emergency-stop hold: closed on lost only (#4) | fixed | critical = lost or battery while returning | tst_flyrules |
| 6 | Resume rail / pause banner (`_canResume` has !lost), rail Pause (`enabled_: !lost`), Go here card, S11 tether −/+ (hidden unless "flying"), S122 waypoint confirm (`_canSetWaypoint`), Set home confirm (`homeBlockNow`), Take off confirm (`readyToTakeOff`) | not affected | already gated on the link / state | - |
| 7 | S118 emergency stop sheet, tether sheets (`tetheroff` = station, `tethernp` = the station's no-power request) | not affected | e-stop is resent by the core and shows its result; refusing a station request would drop it (its slide works again when the link is back) | tst_flyrules test_estop_never_closed |
| 8 | SSheet popups of Settings / Vehicle setup / Analyze (modal, Overlay.overlay) on a critical alert or the emergency-stop combo: closed (`SimpleAlerts.closeSheets()`), except `locked` (CompassMot phase 1: ground step, critical needs flight) (#5) | fixed | they covered the fly screen and the S119 countdown | tst_alertsheets |
| 9 | S67 Delete my data popup (own Popup, modal) | fixed | same | - |
| 10 | Core message dialogs (`mainWindow.showMessageDialog`, ~140 `showAppMessage` callers, modal) | fixed (`mainWindow.closeMessageDialogs()`, called only by SimpleRoot) | same | - |
| 11 | Classic map click Popup (FlyViewMap), MissionResetBanner dialogs | not affected | Simple mode routes map taps to S35 and shows the reset notice as a Simple banner | - |
| 12 | QGCFileDialog (S24 import / export, S68 firmware, settings file) | known limit | a native file dialog cannot be closed from QML; ground tasks | - |
| 13 | Full-screen video hides the fly overlay: every fly banner (19 in the banner column) uses `show`; one that appears or turns to danger ends full screen, full screen is refused while a danger banner shows (#6) | fixed | link / battery / tether / zone banners were hidden (only `critical` ended full screen) | tst_flyrules test_full_screen_rules, tst_alertsheets test_banner_appears_while_hidden |
| 14 | `mainWindow.closeMessageDialogs()` list (`src/ui/MessageDialogList.js`): a dismissed message dialog destroys itself, its JS wrapper stayed truthy and `close()` threw a TypeError, so the alert handler stopped before `showFly()` (review 2026-12-12 high #1) | fixed | only live dialogs counted (`typeof close === "function"`), each close guarded, a dialog leaves the list in its `closed()` | tst_messagedialogs (3 of 3 failed before) |
| 15 | SimpleRoot `onCriticalChanged` / `onEmergencyStopComboProgress`: covers closed before `showFly()` | fixed | `showFly()` first, `_closeAlertCovers()` after and guarded: a cover can never keep the pilot off the fly screen | - |
| 16 | `SimpleAlerts.closeSheets` listeners (SSheet, S67 popup), SimplePlanWizard map lines, QGCDynamicObjectManager | not affected | a signal (a `Connections` dies with its object) / objects owned and destroyed only by their list | - |
| 17 | S50 tether no-power sheet (`tethernp`) not in the rule lists: open while lost, its Return to station during a no-power Land; Smart RTL in the mode sheet during a landing (review 2026-12-12 high #2) | not affected (user 2026-12-12: keep the sheet as decided in row 7) | the station's request must not be dropped | - |

## 5. A cached state that is not checked again when it is used

A value taken once (resume index, baseline, vehicle pointer) must be checked again at the moment it is used, or be
rebuilt when its source changes (vehicle switch, reconnect, re-read mission).

| Place | Round | State |
|---|---|---|
| S76 "Undo changes in this flight" baseline | 4 #12 | fixed (outside the page) |
| S92 Continue from waypoint N: live showResumeMission at the same waypoint (button + tap); core: no resume mission from 0–1 items | 5 #13 | fixed, tests in tst_missionresult.qml |
| FactPanelController Loaders keep the old vehicle after a switch | 5 cut 1 | open |
| S39 `droneGeo` (the drone's fence / rally counts) kept after a confirmed send or a drone change: cleared then (`planSent`, managerVehicleChanged) | 10 high #3 | fixed |
| New plan with a drone online did nothing at all: QML called the non-invokable MissionController.removeAll() (TypeError in the app log since round 7 #5). Core removeAll Q_INVOKABLE. Rule: check the app log for `TypeError` after every SITL run of a changed page | 10 high (SITL) | fixed (854c8f90c), SITL: New plan works |
| New plan with a drone online kept the old plan's fence / rally points (droneGeo set to null, nothing read): the next send replaced the drone's fence with them. New plan now reads the drone's fence and rally points again (core `loadFromVehicle` Q_INVOKABLE) and keeps `droneGeo` for files opened after it | 10 #14 | fixed (code) |
| **Recurrence (10 high-2 #1 #2, nit 7):** the source of the plan's fence / rally points was still guessed from `droneGeo` and the link: a failed read (empty list) or a file's points after New plan showed "stay as they are". Missed because the path inventory followed `droneGeo` only, not the read result. Now an explicit `geoSource` / `geoState` (drone, file, reading, failed, offline) from `loadComplete` + core `lastLoadSucceeded()`; failed / reading = red with "tap to read again". Search rule added: every S39 text that says what Send does must name its source state | 10 high-2 | fixed (f08a738d5); not tested: failed read |
| **Recurrence 2 (10 high-3 #2 #3):** the fix above took every `loadComplete` as a read result and read a stale flag (false for a new drone), and a .plan could open while a requested read ran (the read then replaced the file's fence). Missed because the inventory listed the consumers of the state, not the producers of `loadComplete` (PlanMasterController sends one without a read when a drone becomes active). Now one place, `SimpleGeoSource.qml`: a read counts only when the core read serial (`lastLoadSerial`) moved; a read that did not replace the plan = failed; vehicle change starts over; S24 Open refused while a fence / rally transaction runs. Rule: for any state fed by a signal, list every emitter of that signal | 10 high-3 | fixed (5569db5fa), tst_geosource.qml |
| 10 high-4, deferred to a later round (user 2026-12-08): a .plan that fails to load still sets geoSource "file"; S39 read again reads fence and rally at the same time | 10 high-4 | open (fix later) |
| S39 said "stay as they are" after S80 Fence / Rally tab edits, and an edited rally point above the limit was only a caution ("the drone's"). `SimpleGeoSource` now has `fenceEdited` / `rallyEdited` (controller turned dirty outside a read or send, after a read that worked) → geoState "edited" (orange, "Send replaces … with the edited ones"); an edited rally point blocks like a file's. Cleared by a read again (also offered on the "edited" row), this plan's own send of that part (sendPlanComplete; not fenceSendComplete, which every controller of the drone's fence manager gets, e.g. from the S32 upload of the Fly view fence), markSent, a vehicle change. A refused send makes the core set the controllers dirty again (Simple mode): not an edit (review of this fix, 2026-12-09). Paths: S80 fence / rally editors, S39 applyMyZonesToFence before Send, S32 upload (all via the controllers' dirty: fixed); wizard openFile droneGeo (n/a: "edited" keeps droneGeo null, the drone's counts are not the plan's) | 10 high-4 / high re-run H12 | fixed, tests in tst_geosource.qml |
| S32 "Read the drone's fence again" turned the S39 row red until a read again: S32 reads through the Fly view controller on the same fence manager, and the plan saw a read end that it had neither asked for nor taken (no loadComplete) → "failed". A read the plan did not ask for now leaves a known state as it is; the connect read is still "failed" when not taken | 10 high re-run 2 (nit) | fixed, tests in tst_geosource.qml |
| **Recurrence (high review of dd6d3800b..3a8b3325a, 2026-12-09):** the "edited" state was built on `dirtyChanged`, but a controller already dirty never reports the next edit (the core leaves fence / rally dirty after a refused send), and the core rally controller never set dirty for a deleted, dragged or re-heighted point (only add / remove all). Missed because the inventory listed who sets dirty in the Simple UI, not what the core does with it. Now: after a refused send the parts without an edit are set clean again (the mission keeps the plan dirty); core `RallyPointController` sets dirty on removePoint and on every point's coordinateChanged (both modes, real core bug). Paths: rally add / remove all (already dirty), removePoint, map drag (setCoordinate), S80 height stepper / editor fields (fact → coordinateChanged), file load / read (swap then clean: n/a); fence polygons / circles (n/a: QmlObjectListModel forwards child dirty) | high review 2026-12-09 #1 #2 | fixed, tests in tst_geosource.qml (rally core change: build only, SITL check) |
| Pre-existing (same review): a fence / rally upload that failed left S39 at "the drone's" (green "stay as they are"), though the drone may hold none, a part or the old ones. Now geoState "unsent" (orange, Send puts the plan's, tap to read the drone's); a tap that would drop edited / unsent fence and rally points asks first ("Tap again …") | high review 2026-12-09 | fixed, tests in tst_geosource.qml |
| **Recurrence (high review of 3a8b3325a..f806da149, 2026-12-09):** "unsent" was one state for fence and rally together, so a fence-only failure made the drone's own rally points the plan's (a rally point above the limit read from the drone turned from caution to block, against option A); New plan read again in "unsent" and dropped S80 edits without asking; a send that ended "not confirmed" (S39 3 s timer, no sendPlanComplete) left "stay as they are"; a part that went through later stayed "unsent". Missed because the paths listed the states, not each part's own state and every way a send ends. Now: `SimpleGeoSource.rallyFromDrone` decides the rally part alone (read ok, not edited, not a file); New plan keeps the lists in "edited" / "unsent"; "not confirmed" → `markUnsent()`; a part without an error leaves "unsent". Paths: sendPlanComplete per part, S39 noResult timer, wizard New plan, S39 row tap, S39 Height row (fixed) | high review 2026-12-09 (2) #1 #2 #3 | fixed, tests in tst_geosource.qml |
| Open (same review, pre-existing): the bundled ArduPilot metadata gives temperatures the unit "degC"; FactMetaData converts only "C" to °F, so ArduPilot temperatures always show in °C (also with Fahrenheit chosen) and the S60 °F branch only runs for PX4. Needs a "degC" row in the core unit table (both modes): ask before changing | high review 2026-12-09 (2) | open (backlog) |
| #9225 auto Position Hold: "started in Stabilize" decided at the first known mode of the connection (was latched only by the switch, so a later Stabilize was switched); a pilot choice or arming before the fix is kept (`SimpleAutoPosHold`) | 6 #8 | fixed, tests in tst_autoposhold.qml |
| S32 My zones "Add corner" stored map.center (a live reference): every corner followed the map and collapsed to the centre at save; corners are copies now. Static rule 11: `map.center` passed on as an argument fails | 6 #5 | fixed (UI check) |
| #9225 auto Position Hold: the once-per-connection mark survived a drone reboot on the same link; `missionResetMonitor.rebootDetectedTime` now starts the check again | 10 #19 | fixed, tests in tst_autoposhold.qml |
| **Recurrence (10 high re-run H7, 2026-12-09):** at the reboot the app still held the drone's old mode and GPS fix, so the new decision latched on the old mode (Position Hold → "nothing to do") or switched a drone with no fix on the old fix. Missed because the inventory listed who starts the decision again, not the age of the values it reads. Now the decision waits for a HEARTBEAT and a GPS_RAW_INT received after the reboot (core read-only counters `Vehicle.heartbeatSerial`, `gps.rawIntSerial`). Paths: SimpleAutoPosHold track / want (fixed); SimpleRoot / SimpleFlyOverlay reboot banners (n/a: they show the monitor's own state, no decision on mode or fix); SimpleModeSheet (n/a: a pilot's choice); classic ModeIndicator / PIDTuning / APMSubMotor (n/a: not reachable in the Simple UI) | 10 high re-run H7 | fixed, tests in tst_autoposhold.qml |

## 6. Zone / distance checks on a different shape than the one flown

Every plan check must use what the drone really flies: rally points, the structure-scan orbit (flightPolygon), every
transect point, the drone's home.

| Place | Round | State |
|---|---|---|
| Rally points in the S39 zone check | 4 #5 | fixed |
| Structure scan: building outline instead of the orbit (route() = flightPolygon, closed ring; also the saved-missions preview) | 5 #14 | fixed, test in tst_missioninfo.qml |
| S39 distance row: farthest route / rally point from the drone's home (was core missionMaxTelemetry; no other user) | 5 #11 | fixed, test in tst_missioninfo.qml |
| S39 / preview route ignored DO_JUMP: the repeated legs are added again (`route()`, `jumpInfo()`); repeats that are not in the battery estimate make the Battery row orange, "forever" too | 10 #16 | fixed, test_route_with_jump |
| S39 Height row checked mission items only: a rally point above the limit is red ("Rally point N is at …"); S80 rally rows now have a height stepper capped at the limit | 10 #13 | fixed (SITL: 200 m rally point red, send blocked) |

## 7. "Sync finished" read as "sent"

The end of `syncInProgress` / `inProgress` is not success: the result of each step (mission, fence, rally) must be
read from its sendComplete(error).

- Static check: an `onSyncInProgressChanged` / `onInProgressChanged` line that sets `true`, `"done"` or `"sent"` fails.
- Core: `PlanMasterController.sendPlanComplete(missionError, fenceError, rallyError)`, `GeoFenceController.fenceSendComplete(error)`.

| Place | Round | State |
|---|---|---|
| S39 "Sent" (mission + fence + rally results; red text per failed part, "not confirmed" after 3 s without a result) | 5 #10 | fixed, SITL: 700-point fence refused |
| S32 "Uploaded to the drone" (fenceSendComplete) | 5 #10 | fixed, SITL |

## 8. A mission item without a real position

An item that flies to a position (waypoint, land, hover, circle, ROI) must never keep NaN or an invalid position. 0 N 0 E
is a mistake only for a waypoint / spline waypoint (16, 82): ArduCopter reads lat / lon 0 as "where the drone is now",
which land / loiter / take-off here, DO_SET_HOME (current position) and an ROI at 0,0 (= stop the ROI) use on purpose,
so those are not blocked (round 6 #11: the round-5 rule refused such missions loaded from files).

- Look for: `.command =` on an item, items inserted with another item's coordinate, positions read with only `isValid`.
- Static check: `.command =` with anything but a command without a position (`NO_POSITION_COMMANDS`) needs
  `setMapCenterHintForCommandChange` just before it.
- Helpers: `SimpleMissionInfo.js` goodCoord / needsPosition / badPositionIndex / positionBefore.

| Place | Round | State |
|---|---|---|
| S80 command change and "+" (position = own, else nearest flown before, else map centre) | 5 #8 | fixed, tests in tst_missioninfo.qml |
| S39: an item without a position blocks the send ("Item N has no position") | 5 #8 | fixed |
| S39 position check: NaN / invalid blocks every item, 0,0 only waypoint / spline (`PLACE_ONLY_COMMANDS`) | 6 #11 | fixed, tests in tst_missioninfo.qml |
| route() (zone check, preview): 0,0 points left out | 5 #8 | fixed |
| Wizard (S23 / S40 / S41 / S42) and S23 editor: map centre / map tap positions only | 5 #8 (sweep) | already fine |

## 9. Writing to the drone before its plan was read

After a connect the app reads the drone's mission, fence and rally points. A write before that replaces what the
drone has with an empty or stale copy and drops the pending read (the connect sequence then stalls). Wait for
`vehicle.initialConnectComplete`. **Not** `initialPlanRequestComplete`: PlanMasterController forces it true when the
drone becomes active, before anything was read (found in the SITL check of round 5 #9).

- Static check: `initialPlanRequestComplete` in a Simple page fails.

| Place | Round | State |
|---|---|---|
| S32 Upload (button, upload(), core uploadMyZonesFence) | 5 #9 | fixed, SITL: "Reading…" during a 402-item read |
| S39 Send (drone row and Send) | 5 #9 | fixed (same property) |

## 10. A height limit that ignores the drone's own limit

Every height the app lets the pilot choose (take-off, change altitude, Go here, return height, plan altitudes, tether)
must stay under the drone's altitude fence: `min(app maximum, FENCE_ALT_MAX − FENCE_MARGIN)` while FENCE_ENABLE ≠ 0 and
FENCE_TYPE has bit 1. Z01.08 refuses a DO_REPOSITION above FENCE_ALT_MAX and drops an altitude target above it
without any answer, so a higher choice looks sent but nothing happens.

- Use `vs.maxAltM` (SimpleVehicleState: `fenceCeilingM`, `maxAltByFence`); a sheet that is tested alone takes
  `fenceCeilingM` from its parent and shows "The drone's altitude fence limits the height to …" while it applies.
- Static check: a page that reads `guidedMaximumAltitude.rawValue` without `fenceCeilingM` / `maxAltM` fails.

| Place | Round | State |
|---|---|---|
| S03 take-off, S38 change altitude, S36 Go here sheet (max + hint) | 5 #12 | fixed, tests in tst_gohere / tst_vehiclestate |
| S23 / S40–S42 wizard altitudes, S39 max altitude, Settings return height, tether height | 5 #12 (class) | fixed |
| S35 / S78 set home in flight: a lower home lifts the drone's height above home past FENCE_ALT_MAX (fence action at once); core checks it with the new home's ground height and does not send (setHomeResult -3); S78 also runs the S35 zone / fence checks | 6 #7 | fixed, test in tst_gohere.qml |
| S39 / S80 rally point heights (see class 6, 10 #13) | 10 #13 | fixed |
| The drone's own rally points above the limit blocked every Simple send (no Simple screen changes them): orange caution; a file's rally points still block | 10 high #2 | fixed, SITL (200 m rally point on the drone) |
| S03 take-off below the drone's minimum: ArduCopter raises a guided take-off to PILOT_TKOFF_ALT (0 = 10 m); the sheet said 5 m. Now shows and sends at least `minTakeoffM`, blocks when it is above the maximum | 5 cut V10 | fixed (521365b4f), test tst_takeoff.qml |

## 11. A command whose answer is not read

A command that the drone can refuse must show its result from the drone's answer, not from "sent". The core already
has the answer in a MAV command result handler: give it to QML with a signal and show a refusal in red.

- Core: `Vehicle.gotoLocationResult(result)` (ArduPilot DO_REPOSITION: 1 accepted, 0 refused, -1 no answer; only
  UNSUPPORTED runs the guided mission item fallback, never a second command while support is unknown).
- The core sends a command once (no retry, except connect-time requests) and drops a second one of the same kind while
  the first waits for its answer (5 s): a page that sends a raw command reads `Vehicle.mavCommandResult` and retries.
- Static check: `.sendCommand(` in a Simple page without `onMavCommandResult` fails.

| Place | Round | State |
|---|---|---|
| S36 Go here progress: "Waiting for the drone…" until ACCEPTED; refused / no answer in 15 s → card closes, red toast | 5 #12 | fixed |
| S36 Go here card: an answer that came before the card turned active is kept (3 s) and used; no answer = orange "No answer from the drone · watch where it flies" (the drone may fly), not a refusal; no false refusal from the old two-command path | 6 #2 | fixed, tests in tst_goherecard.qml |
| S81 RC calibration start / end (`SimpleRcCal`, session lifetime): answer read, no answer / duplicate retried, end retried after the sheet is gone; Next only after the answer | 6 #1 | fixed, tests in tst_radiocal.qml |
| S35 / S78 set home: "Home point set" only from the drone's answer (`Vehicle.setHomeResult`), refused / no answer / no ground height in red / orange | 6 #7 | fixed |
| S91 / S92 "Remove mission from the drone": the card said "removed" at once; now waits for core `MissionController.removeAllFromVehicleFinished(error)` ("Removing…", 20 s timeout), refused / no answer = red toast, card stays; nothing is sent while a sync runs | 10 #35 | fixed, tests in tst_missionresult.qml |
| CompassMot (core `APMSensorsComponentController`): any 241 answer was read as its failure, and failure / timeout did not send the end ACK the drone needs to leave CompassMot; only FAILED / DENIED / UNSUPPORTED end it, `_stopCalibration` always sends the ACK | 10 #33 | fixed (not run: SITL dies at the end of CompassMot) |
| #9225 auto Position Hold counted the switch (toast, once-per-connection latch) when it was sent: a drone that refused Position Hold (EKF not ready) stayed in Stabilize with the case closed. Now the switch counts only when a heartbeat reports Position Hold; still Stabilize after 5 heartbeats = tried again, at most 3 times | 10 high re-run H7 | fixed, tests in tst_autoposhold.qml |

## 12. Secrets that leave the app

A key or password must not be readable outside the app. Since bug #41571 (2026-12-23) Android 6+ encrypts the
SecureStore values and the MAVLink signing keys with an Android Keystore AES key (plain values of older builds are
encrypted at start); Android 5 still keeps them plain. Backup stays off: a Keystore key never moves to another
device, so restored blobs could not be read anyway, and Android 5 has no protection.

- Static check: `android/AndroidManifest.xml` `<application>` without `android:allowBackup="false"` and
  `android:fullBackupContent="false"` fails. Keep the rule (see above).
- A secret must not outlive its feature: when code that keeps a password, token or pin is removed, the app deletes
  the stored values once at start (`CustomPlugin::setToolbox`, next to the old admin-PIN cleanup) and drops them from
  the S67 account list. No static rule (the stored names are built at run time).

| Place | Round | State |
|---|---|---|
| Android manifest: backup off (the app settings are not restored on a new device) | 5 #15 | fixed |
| Android SecureStore / signing key in plain settings (Keystore) | 5 #15 | fixed (bug #41571: Android Keystore AES-GCM, Android 6+) |
| Doodle Labs radio: a transport error latched the factory password for the session. Radio support removed (user decision): ARManager HTTPS polling, S66 radio password / encryption, S22 card, settings; stored radio password and certificate pin deleted at start | 6 #13 | removed |
| Signing key sent over a link that leaves the PC: pairing over any serial port classed "Pixhawk" (generic STM32 0483:5740 = mLRS USB radios) and over TCP 127.0.0.1 in release builds (a local proxy may forward it). Now: serial only when the port VID / PID equal the FC's AUTOPILOT_VERSION ids; localhost only in a debug build or with Developer tools on | 10 #27 | fixed |
| Signing key written in clear to the .tlog (logSentBytes logs every sent frame, SETUP_SIGNING included). Paths: logSentBytes (fixed, `MAVLinkSigning::withoutSetupSigning`, tst_signing); the only other `bytesSent` consumer is none (LinkManager connects logSentBytes only); received side: no drone sends SETUP_SIGNING; MAVLink forwarding forwards received packets only | 10 #27 | fixed |

## 13. A typed value saved at the wrong moment

A text field saves when the user finishes typing (Enter or focus lost). Disabling a field (armed lock, link lost)
also takes the focus, and that must not save the half-typed text. A Save button next to fields must save what is in
the fields now (`currentText`), not only what was saved on the last focus loss.

- Static check: a `TextInput` whose `onEditingFinished` does not check `enabled` fails.

| Place | Round | State |
|---|---|---|
| STextField (every Simple text field: S54 station IP / port, S46 Altitude Angel key, …): disabled while typing → typed text dropped, not saved | 6 #6 | fixed, test in tst_controls.qml |
| SButton / SActionButton / SHoldButton / clickable SSettingRow take the focus before they act, so a field being typed in saves first (S47 Remote ID fixed point, tether alarms, S87 parameter file name, S90 folder name, S46 Altitude Angel key, NTRIP, every other Save next to a field) | 6 #10 | fixed, test in tst_controls.qml |
| S81 stick calibration wrote RCn_TRIM for every moved channel from step 1 (knobs, switches, a stick not centred); now sticks only, refused outside 1300-1700, others keep their trim | 10 #39 | fixed, tests in tst_radiocal.qml |
| S60 in-flight confirm: a second list / bitmask tap while the confirm was open replaced the value the pilot was reading (the first tap was dropped), a bitmask showed the whole integer, and the "from" value was the display value while a reference value was raw (H8). Now the other inputs are off while the confirm is open; a bitmask names the option ("turn on / off “…”") and Send applies only that option to the drone's value at Send; both values in display units with the unit (a current value of 0 gives no factor: the raw reference with the parameter name) | 10 high re-run H8, H9 | fixed (code; S60 has no unit test: ParameterEditorController) |

## 14. Shared state used from another thread

A `Vehicle` (and anything it owns) may be read only on the main thread: it is deleted there when the link goes.
MAVLink packing on a link's channel changes the channel's sequence number and signing timestamp, so it must run on
one thread only. Worker threads (QtConcurrent, the joystick thread) get plain values copied on the main thread, or
post their work to the main thread (`QMetaObject::invokeMethod(…, Qt::QueuedConnection)`).

- Look for: `QtConcurrent::run` / `QThread` code that calls `activeVehicle()`, `*_pack_chan` in a thread.

| Place | Round | State |
|---|---|---|
| Joystick thread packed MANUAL_CONTROL / RC override on the vehicle channel (signing timestamps out of order → drops as replays): `Vehicle::sendJoystickDataThreadSafe` posts to the vehicle thread | 6 #4 | fixed (core, both modes) |
| FlightZoneManager zone check worker read `activeVehicle()->altitudeAMSL()` (use after free on disconnect): values read on the main thread; zone parsing (online data in a worker) reads a main-thread copy of the drone position | 6 #12 | fixed |

## 15. A check that shows "clear" when it has no data

A pre-flight check must say what it could not check. Missing input (no elevation data, no zone data, a value still
loading) is shown orange with "check yourself", never as a green row or as a default value drawn like real data
(e.g. unknown ground drawn at home height). A check whose own result exists in the core (`terrainCollision`,
`readyForSaveState`) must be shown, not only the inputs the Simple UI computes itself.

- Look for: `isFinite(x) ? x : 0` (or `|| 0`) in a safety display, a check list without a row for a core result the
  classic screen showed (the classic TerrainStatus profile showed terrain collisions).

| Place | Round | State |
|---|---|---|
| S02 / S39 Flight zones: "No zone data for the whole route — check the zones yourself" (orange) instead of green | 2026-12-04 | fixed (639e4ff07) |
| S39 had no ground-clearance row: a point or a leg below the map ground (core `terrainCollision`) stayed green, missing ground heights said nothing. New row "Ground clearance" (red / orange), `SimpleMissionInfo.groundCheck` | 6 #15 | fixed, test in tst_missioninfo.qml |
| My zones file unreadable (bad JSON, no folder) read as "no My zones": the next S39 / S32 fence send dropped every "do not enter" polygon. Now `myZonesReadError`: last list kept on the map, S39 "Fence and rally points" red, S32 upload refused, nothing sent (apply returns -3); re-read when S39 / S32 open; a save-folder change copies the zones to the new folder | 10 #12 | fixed (app: corrupted file → row red, log) |
| Online zone reply: a 2xx body without a FeatureCollection / "features" array (error object, []) cleared the zones and counted the area as checked. Now only HTTP 200 + FeatureCollection is data; anything else = error, old zones kept, area unknown | 10 #25 | fixed (code; no zone server here) |
| A failed online download was not asked again until the map moved 2 km: retry after 10 s (same request only, not after 401 / 403 or a switch to a file) | 10 #29 | fixed (code; no zone server here) |
| No save folder blocked every send although no My zones were known: only known zones block | 10 high #6 | fixed |
| The 10 s zone retry cleared the zone error (start()), so the in-flight banner vanished during every retry: retry asks for the area only | 10 high #4 | fixed |
| **Recurrence (10 high-2 #3 #4):** a missing folder / file was "no My zones" although this app had put My-zone polygons into the drone's fence (the next send dropped them), and a save cut by a power loss blocked every send with no way back. Missed because the high #6 path did not check the data flow back from the drone (`SimpleMyZonesFence/outlines`). Now: unknown when outlines are on the drone and no file; QSaveFile + .bak; S32 "Repair My zones file"; S32 reads the file again before the fence parameters; save-path slot queued | 10 high-2 | fixed (11f485112); not tested: Repair in the app |
| **Recurrence 2 (10 high-3 #1):** Repair preferred the .bak (the file before the last save) or wrote an empty list after a restart, and cleared the error. Missed because "last good copy" was assumed, not checked against what is on the drone. Now the list of this session (else .bak) plus every My-zone polygon this app put into the drone's fence (`SimpleMyZonesFence/zones`: name and height band as sent) | 10 high-3 | fixed (c6d3488da), app on SITL |
| **Recurrence 3 (10 high re-run H1–H3, H5, H6, 2026-12-08):** the "unknown" check covered only an empty read with no file. Missed: a readable file of another save folder (H3), a save-folder copy that failed and was cleared by the next read (H2), an S32 save while unknown that made the shown list the confirmed one (H1), a file with one unreadable zone read as "one zone less" (H5), the S32 upload not checking that the drone's fence was read (H6; S39 did). Missed because each fix checked one input (file / folder) instead of the data flow back from the drone. Now one rule in `_loadMyZones`: every My-zone polygon in `SimpleMyZonesFence/outlines` must be in the list unless removed in S32 since the last send (`SimpleMyZonesFence/removed`, cleared by `applyMyZonesToFence`). Paths: `_readMyZones` (cut ring, bad point = unreadable) fixed; `_loadMyZones` fixed; `saveMyZones` (refused while unknown, records removals) fixed; `_onSavePathChanged` (`_myZonesCopyTo` sticky) fixed; `repairMyZonesFile` (a readable file keeps its zones) fixed; `uploadMyZonesFence` (-4 without a fence read) fixed; S32 New / Edit / Delete / Upload off while unknown + "Read the drone's fence again" fixed; S39 send n/a (already -3 and red `geoState` "failed"); S39 / S32 texts updated. Search: `rg "SimpleMyZonesFence|_myZoneCache|saveMyZones|uploadMyZonesFence|applyMyZonesToFence"` | 10 high re-run | fixed; app (`aqgc-build/mztest.ps1`, `mzcase.py`): old build h3 / h5 not caught, new build ok / h3 / h5 / h5b / h5c / h1 as expected; S32 locked, Repair keeps B and adds A, deleting a drone zone stays confirmed. Not tested in the app: H2 (save-folder change), H6 (failed fence read) |
| **Recurrence 4 (10 high re-run 2, review of 9e00fe4e3):** the recurrence-3 fix blocked correctly but (a) an unconfirmed list after an app start had no zones at all (cache empty), so take-off / Go here / in-flight checks lost every My zone; (b) Repair dropped the readable zones of a partly broken file; (c) S32 Upload wrote FENCE_ENABLE / FENCE_TYPE before the -4 refusal; (d) S32 saved from a list shown earlier, so a stale list marked drone zones as removed; (e) 3 equal corners could be saved and then read as broken; (f) a pending copy was dropped by a second folder change; (g) outlines / removed were replaced before the drone confirmed the fence (the 10 high-4 deferred item). Missed because the fix was checked only on the block, not on what the pilot still sees and what the next action writes. Now: unconfirmed = last list + readable zones + drone zones (`aqgcMergeZones`, `aqgcZonesFromDroneOutlines`) on the map and in checks; Repair merges the same; S32 checks the fence read first, saves / deletes from `myZoneList` by identity, follows `myZonesChanged`, Save needs 3 different corners (C++ refuses too); `_onSavePathChanged` retries a pending copy; `applyMyZonesToFence` keeps old + new outlines and the removals until `fenceSendComplete(false)` with every added polygon in the sent fence. Open (nit): S32 "Read again" moves the Plan view read serial, S39 then shows the fence row red until read again (safe direction) | 10 high re-run 2 | fixed; app: h3 keeps 2 zones, h5 keeps 1, h1 keeps 1 (log); S32 h5 shows A locked, Repair keeps A and sets the broken file aside; 3 equal corners: Save off. Not run: fence send confirm / failure, second folder change, read again |
| 10 high-4, deferred to a later round (user 2026-12-08): `SimpleMyZonesFence/outlines` / `zones` written before the drone confirms the fence (pre_existing); in-flight "No flight zone data here" also when only some zones were skipped | 10 high-4 | open (fix later) |
| In flight the "No flight zone data here" banner needed a zone error: a drone flying out of the downloaded area (map not following it), a zoomed-out map (official zones removed below zoom 11) or the 1 s map check calling start() (clears the error) left the drone without zone data and no banner. Now: banner also when online zones are expected (`onlineZonesExpected`: key + allowed server) and the drone is not covered; the drone's area is asked for within 300 m of the edge; an armed drone keeps the official zones at any zoom; the map checks ask for an area without clearing the error. Retries: 10 s doubled to 5 min or Retry-After (429 / 5xx), reload() starts again; a 3xx redirect has its own text and no retry. Review of this fix (2026-12-09): the "ask again" checks use the last downloaded area (not the coverage: a reply with one skipped zone was asked for again every second); a 401 / 403 / 3xx is not asked again with the same key and address until Reload; the fallback box around the drone is at least ±1 km (a zoomed-in far map gave a box under the 300 m margin). Paths: checkCurrentZoomValue zoom ≥ 14 start() / 2 km start() / zoom < 11 removal, onReplyFinished retry, drone outside the area (fixed); updateGeoAwareness (n/a: no caller); S46 Reload / source switch (n/a: user action, start() is right there); no key (n/a: no online zones expected, no banner) | 10 high re-run H4, H13 | fixed (code; not run: no zone server / key here) |
| In flight without zone data at the drone and a zone error: no banner (only S02 / S39 on the ground). New warn banner "No flight zone data here" (`zoneDataAirborne`, checked every 2 s while armed) | 10 #29 (sweep) | fixed |
| S23 height profile drew unknown ground flat at home height and sampled the ground only at the points: now the core's samples along each leg, gaps where unknown, orange note | 6 #15 | fixed (`SimpleMissionInfo.legGround`, test) |
| S87 parameter file from another drone, frame or of unknown origin: every difference was ticked; another frame / type = nothing ticked, another / unknown unit = calibration and model values (ATC_, MOT_, BATT, FS_, FENCE_, PSC_, notch, SERVOn_FUNCTION, ARMING_CHECK) not ticked | 10 #20 | fixed, tests in tst_paramfile.qml |
| Tether take-off check read the station's power switch: on with 0 W delivered (interlock, emergency stop, cable) showed ready; `tetherPowerOk` needs powerWatts > 0, S02 / payload panel / tether card say "0 W delivered" | 10 #24 | fixed, test in tst_vehiclestate.qml |

## 16. A classic feature dropped with the classic UI

The classic screens were removed (D1, 403f7edb0). A drone command or a safety display that only a classic page used
is now unreachable, although the core still has it. Before a classic page goes, every `Vehicle` action and status
it used needs a Simple place or a recorded decision.

- Static check: `MUST_REACH` in `static_checks.py` lists the drone actions that must be called from a Simple page
  (`deployParachute`, emergency stop …); a name no Simple page calls any more fails.
- Look for: `Q_INVOKABLE` / `Q_PROPERTY` of `Vehicle` that `git grep 403f7edb0~1 -- '*.qml'` finds and the current QML
  does not (sweep 2026-12-07, list below).

| Place | Round | State |
|---|---|---|
| Parachute: classic toolbar PARA ARMED / OFF + deploy confirm. S120: "Deploy parachute" card (hold 3 s) in the S118 emergency sheet (Simple) and S78 More (Advanced) when CHUTE_ENABLED is on; one line when off | 6 #9 | fixed, test tst_parachute.qml, SITL (released, disarmed) |
| Sweep 2026-12-07, covered elsewhere: sensor health (`sensorsOk` in S02), GPS fix (status strip, S02), fence (S39 / S35 checks), heading to home (map) | 6 #9 | covered |
| Sweep 2026-12-07, no Simple place yet: NextVision DragonEye fly controls (`nextVisionController`), Gremsy Lynx rate / stop (`sendGremsyGimbalRate`, `stopGremsyGimbal`), non-MAVLink camera trigger / video (`triggerSimpleCamera`, `toggleVideoCapture`), optical flow panel (task 8353: GPS / Optical / Auto, calibration, own command ids 42685–42689; no handler in the company firmware Z01.08 / Z01.07 trees, checked 2026-12-07 — ask who requested 8353), terrain loading progress (`terrain`), FENCE params missing banner (`geoFenceParamsMissing`), RC-to-parameter tuning map (`clearAllParamMapRC`), bootloader flash (`flashBootloader`) | 6 #9 | open: user decides which need a screen |
| Sweep 2026-12-07 (2), every C++ API the classic QML used at 4517d1d2a~1 vs the Simple QML and the core QML still loaded. The 8 items above are confirmed unreachable; DragonEyeControl / GremsyLynxControl.qml were never created by any QML (their live controls were in the classic PhotoVideoControl). New candidates. **Flight safety:** fence state in flight (classic toolbar FENCE ON / OFF / PARAMS MISSING); C2 link quality warning (`linkQualityWarning` / `linkQualityCritical`, only "link lost" is shown); fence contingency inputs and self-test (`cvMaxSpeed` …, `geoFenceSelfTestReport`; the alert tiers still use the stored values); GeoCage editor (#121); GeoAwareness alarm distance (`alarmDistance`, used by FlightZoneManager, no editor); set current waypoint in a mission (`actionSetWaypoint`). **Payload:** Gremsy Lynx / NextVision zoom, photo, record, home through PayloadManager (#8935); FC-triggered camera (`triggerSimpleCamera`, CAM1_TYPE 4 in the reference); video snapshot (`grabImage`); Enpulse radio details (frequency, MCS, SNR, RSSI, temperatures); NTRIP stream health. **Setup:** Follow Me offsets (reference FOLL_ENABLE 1); RC switch functions RCn_OPTION (only through S60); large-vehicle compass calibration (`calibrateCompassNorth`); RTK fixed base position; offline map tile set import / export. **Other:** telemetry log replay, plan KML export, MGRS / UTM coordinate entry. Not needed: ROI (company firmware refuses 195), force arm, orbit, VTOL / land abort, SiYi controls (not loaded before the Simple UI) | 2026-12-07 | **user 2026-12-07: implement all** (both sweeps) except NextVision (not used) and the "Other" / "Not needed" items; after the round-5 cut items |
| Class 16 flight safety, 2026-12-07: fence state in flight → S121 (status strip "Fence" item + details); alarm distance → S46 "Zone warning distance"; set current waypoint → S122 sheet (map item tap / S19 Skip) and S19 mission progress card. C2 link quality warning (off in the classic app since PR #180): user 2026-12-07 "support it" → S123 / S123b (core: last 5 s loss, SiK dBm only, RC RSSI, hysteresis) | 2026-12-07 | S121, S46, S19 / S122, S123 fixed (tst_vehiclestate, tst_waypointsheet, SITL; S123 loss / SiK paths need a real radio); next: contingency inputs / self-test, GeoCage |

## 17. A controller that keeps the drone it was made with

`FactPanelController` (and `ParameterEditorController`, `APMSensorsComponentController`, …) takes the active `Vehicle`
once, when it is created, as a raw pointer. With two drones connected the active drone can change straight from A to
B (A restarted from S60 / S70 / S86, or disconnected in S93) while "parameters ready" stays true, so a Loader that
follows only `parametersReady` keeps A's controller; `MultiVehicleManager` deletes A right after the switch. Reading
or writing through that controller then uses a deleted Vehicle (crash), or writes to the wrong drone.

- Rule: make such a controller in `SFactLoader { vehicle: vs.connected ? vs.vehicle : null }` (built again for every
  other drone; `fpc` is null while the item belongs to another drone), or rebuild its Loader in a vehicle-change
  handler (`<id>.active = false` then the binding again). SimpleSetup* pages live in the Vehicle setup content
  Loader, which is built again for another drone.
- Static check: rule 12 in `static_checks.py` (a Loader holding a FactPanelController without a rebuild, or one
  outside any Loader in a page without a vehicle-change rebuild).

| Place | Round | State |
|---|---|---|
| SimpleRoot S76 tuning baseline (arming B ran `take()` on the deleted A) and ESC_CALIBRATION guard; S83 `SimpleEscCal`; Settings Safety; Payload settings mount limits; My zones; S120 parachute card; SimpleVehicleState fence values; S60 parameter editor; Vehicle setup pages | 5 cut V18 | fixed, `SFactLoader.qml`, test tst_factloader.qml; not run with two SITL drones |
| SimplePlanCheck, SimplePlanWizard, SimpleMapTapMenu already rebuilt on a vehicle change | 5 cut V18 | checked |

## 18. Drone state taken from a component that is not the autopilot

Root cause: the vehicle filters incoming packets by system id only, so a camera, gimbal or LiDAR on the drone's system
id (or any packet with system id 0) that sends GPS_RAW_INT, ALTITUDE, SYS_STATUS … is shown and checked as the
drone's own GPS, height, battery and take-off state (code review 10 #7 #8 #9 #23). Flight-safety: yes.

- Rule: one gate in `Vehicle::_mavlinkMessageReceived`. A message in `MAVLinkSigning::flightStateMessage()` that does
  not pass `Vehicle::isFromAutopilot()` (system id = drone, component = the heartbeat's autopilot component) is not
  handled by the vehicle, its fact groups, the firmware plugin or any `Vehicle::mavlinkMessageReceived` listener;
  only camera-owned BATTERY_STATUS / RC_CHANNELS still reach `QGCCameraManager` (it checks the camera component).
  System id 0 passes only RADIO_STATUS / RADIO. The same list decides which unsigned messages a paired drone may not
  send (class 12 signing). A handler connected to `MAVLinkProtocol::messageReceived` directly checks
  `isFromAutopilot()` itself.
- Search: `rg "MAVLinkProtocol::messageReceived" src custom/src` (direct listeners), `rg "message.sysid != .*id\(\)"`
  (sysid-only filters), new message types the vehicle reads as state → add to `flightStateMessage()`.

| # | Place | Search | Verdict | Reason | Test |
|---|---|---|---|---|---|
| 1 | Vehicle fact groups (GPS, battery, …), switch handlers SYS_STATUS / EXTENDED_SYS_STATE / HOME_POSITION / ALTITUDE / VFR_HUD / ATTITUDE(_QUATERNION) / NAV_CONTROLLER_OUTPUT / FENCE_STATUS / RANGEFINDER / HIGH_LATENCY* / MISSION_ITEM_REACHED | a,b | fixed | single gate | SITL `custom/tests/simple/compinject.py` (component 100: GPS chip and height must not change) |
| 2 | Vehicle: system id 0 accepted as the drone | a | fixed | only RADIO_STATUS / RADIO | SITL `compinject.py 10 0 1` |
| 3 | PlanManager / MissionManager mission messages, CodevRTCMManager GGA, CustomVehicle second-GPS flag (Vehicle signal listeners) | b | fixed | not emitted for a foreign flight-state message | via #1 |
| 4 | APMFirmwarePlugin stream-rate watch (BATTERY_STATUS / HOME_POSITION time) | c | fixed | gate runs before it | via #1 |
| 5 | APMSensorsComponentController `_mavlinkMessageReceived` / `_handleUASTextMessage` (direct listener) | b,c | fixed | `isFromAutopilot()` / component check | unit tests (317) |
| 6 | HEARTBEAT (`_handleHeartbeat`) | c | not affected | already checks `_defaultComponentId` | - |
| 7 | COMMAND_ACK | c | not affected | matched to the pending command by component id | - |
| 8 | QGCCameraManager BATTERY_STATUS / RC_CHANNELS | d | not affected | camera's own values, filtered by camera component | - |
| 9 | Gimbal / NextVision / Gremsy / YSManager listeners | c | not affected | read only their payload's own messages | - |
| 10 | MAVLinkInspectorController (direct listener) | b | not affected | diagnostic, shows every component on purpose | - |
| 11 | ParameterManager PARAM_VALUE | c | not affected | kept per component id | - |
| 12 | STATUSTEXT | c | not affected | other components' texts are legitimate; Simple UI uses `defaultComponentId` for the FC's own | - |

## 19. A height reference that differs between where it is typed and where it is used

Root cause: a height is typed or stored with one reference (above ground, above sea level, above home) and used by
the drone or a check with another, so the same number means a different height (code review 10 #15 #17).
Flight-safety: yes.

- Rule: say the reference next to every height the pilot types; a check compares only heights of the same reference.
- Search: `lowerReference|upperReference|AGL|AMSL|altitudeMode` in custom/res/Simple and FlightZoneManager.

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | My zones floor / ceiling: stored "AGL", sent to the fence and checked in flight as height above home | fixed (10 #17) | now stored and shown as "above home" (labels, list, hint) | app |
| 2 | S39: an item with an AMSL / terrain reference in a relative plan (`_altNotHome` checked only global Mixed mode) | fixed (10 #15) | every item with a position or take-off and a height is checked in every global mode | app: AMSL item → Height row red |
| 3 | Go here / change altitude sheets | not affected | already say "above home" (2026-11-16) | - |

## 20. An item shown converted but sent as it was

Root cause: an editor shows a mission item as the command the drone accepts, but the item is sent unchanged, so the
drone gets a command it refuses or treats otherwise (code review 10 #18: DO_MOUNT_CONTROL 205 shown as the gimbal
command 1000). Flight-safety: low (gimbal only), except row 4 (vehicle heading).

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | S39 send: 205 items are converted to 1000 (pitch / yaw kept) when the drone uses 1000 (`MissionInfo.gimbalCommandFor` / `convertMountControl`) | fixed | the drone gets what the editor showed | test_convert_mount_control |
| 2 | S80 gimbal row: same helper (`gimbalCommandFor`) | fixed | one rule | - |
| 3 | Core `_apmMountWithoutPan`: a MAVLink gimbal (MNT1_TYPE 6, R3) with no yaw range has no pan either | fixed | yaw range checked for every backend | - |
| 4 | Core `CodevCameraControl::gimbalControlInImage` (tap-to-aim, long press on the video, desktop only): DO_MOUNT_CONTROL to compid 154 with the image point (0..1) as pitch / yaw. When the FC has no route to 154 it handles the command itself (Z01.08 `MAVLink_routing.cpp`: not forwarded = processed locally) and `GCS_Mavlink.cpp` handle_command_mount turns the vehicle to param3 (~north) for a mount without pan, in any mount mode | fixed (user 2026-12-12, option B: off on ArduPilot) | flight-safety: unasked heading change in Guided / Auto / RTL (SITL `runs/mounttest_servo.txt`: 135 -> 0 deg) | static_checks `check_mount_control_yaw` |
| 5 | Core `centerGimbal` / `pointGimbalDown` | not affected | `_sendGimbalManagerPitchYaw` first on every firmware: gimbal manager for a mount without pan or with parameters not loaded | static_checks `check_mount_control_yaw` |
| 6 | Core `_sendLegacyMountControl` | not affected | no caller | - |
| 7 | `APMFirmwarePlugin` / `PX4FirmwarePlugin` / `CameraSection` / `MissionItem` (DO_MOUNT_CONTROL in supported-command lists, plan items) | not affected | lists and plan items; plan items are converted at S39 send (#1) | - |

Search patterns: `rg 'MAV_CMD_DO_MOUNT_CONTROL' src custom --glob '!**/mavlink/**'`, `rg 'gimbalControlInImage|_sendLegacyMountControl'`.

Recurrence (review high after group 5): #1 sent pitch 0 / yaw 0. Missed because the test mock named the facts the way the
code looked for them ("Param1:"), not the way SimpleMissionItem names them (translated JSON labels; raw edit = Param1 … Param7
in order). Rule: a mock of a core object copies the core's behaviour (command change resets the params, fact names), and
values are written by position through raw edit, never by a fact name.


## 21. A signed packet taken without asking which drone signed it and when

Root cause: the receive check asked only "is the signature made with our key", not "with *this drone's* key" and not
"is it newer than the last packet of this stream". One app-wide key made every paired drone look the same (pairing a
second drone replaced the first one's key, code review 10 #26), and a recorded signed stream could be replayed
(code review 10 #10). Flight-safety: yes (a replayed stream hides a link loss; a broken key ignores every command).

Search: `rg "signatureMatches|s_sysKey|s_chanKey|setKey\(|keyBytes\(" src/comm custom/src`; receive paths:
`rg "mavlink_parse_char|mavlink_frame_char|packetReceived\(" src custom/src`.

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | `LinkSecurity::pair()` made a new app key for every pairing | fixed | one key per drone (`beginPairing` / `finishPairing` / `cancelPairing`); the old key of that drone stays valid until it answers with the new one, then it is deleted | tst_signing test_pairing_second_drone_keeps_first, test_repair_same_drone_replaces_its_key, test_refused_key_change_goes_back |
| 2 | `MAVLinkSigning::packetReceived` checked the channel's one key | fixed | a system is bound to the key it signs with; another of our keys in its name is not it | same |
| 3 | `LinkSecurity::removeKey()` removed the app key (every drone) | fixed | only the active drone's key (`removeSystemKey`; a shared key only forgets that drone) | test_remove_one_drone_key |
| 4 | A key used by another board (copied key) | fixed | `confirmBoard` on AUTOPILOT_VERSION: a per-drone key accepts only its board; the system is refused (S27 / S66 "Key mismatch") | test_board_must_match_its_key |
| 5 | Old single app key in the settings | migrated | kept as a shared key, learns every board that signs with it; a drone gets its own key when it is paired again | test_shared_old_key_learns_boards; SITL 2026-12-11 (ini with the old key, SITL keyed with it: protected, board recorded) |
| 6 | Channel 0 (plain `mavlink_msg_*_encode`) | fixed | signs with the last drone's key that signed on a link | test_drone_clock_ahead_raises_channel0 |
| 7 | S67 Delete my data / settings reset | not affected | removes every key / keeps the `MAVLinkSigning/` group (array keys included) | - |
| 8 | Pairing while the drone keeps another app's key | fixed | its telemetry stays visible while the pairing waits | test_pairing_a_drone_with_another_apps_key |
| 9 | `MAVLinkSigning::packetReceived`: signed packet with a timestamp not above its stream's last (code review 10 #10) | fixed | `_freshStream` per (key, system, component, drone link id), on every app link, before binding / pairing / protecting | test_replayed_packet_dropped, test_replay_on_another_link_dropped, test_streams_are_separate |
| 10 | New stream after an app restart or a Vehicle gone (per-drone key) | fixed | refused when more than 60 s older than the saved newest timestamp of that drone link id; any age without one (drone clock behind) | test_drone_key_recording_refused_after_restart, test_drone_key_same_drone_after_forget, test_new_stream_any_age; SITL 2026-12-11 app restart + SITL reboot |
| 11 | Old shared key, another drone with the same system id | fixed (limit) | per-stream check only; its streams start again at `forgetSystem` (another drone, another clock); a recording replayed after the Vehicle is gone is taken | test_shared_key_other_drone_same_id |
| 12 | A dropped replay leaves the link unsigned (drone clock came back behind: lockout) | fixed | an unsigned link signs with that key anyway | test_drone_key_recording_refused_after_restart |
| 13 | `LogReplayLink`, `PayloadController`, `AVIATORInterface` parsers | not affected | not a drone link with our keys (log replay is not reachable in the Simple UI, user 2026-12-07; payload UDP socket; RC controller serial channel) | - |
| 14 | Same stream over two app links (UDP bridge: local radio + LTE), review of #10 | fixed | growth checked per app link; on every link a packet more than 5 s older than the stream's newest on any link is dropped (also on a link that went quiet, 2nd review), else growth per link (the slower copy was dropped and that link looked lost). The company firmware gives each FC port its own link id (GCS_Signing.cpp: `signing.link_id = chan`), so only a bridge copy shares a stream | test_copy_on_another_link_taken (failed before, also the quiet-link case), test_replay_on_another_link_dropped |
| 15 | `packetReceived` key switch by any paired system, review of #26 | fixed | a channel (and channel 0) switches to a key only for a system with a Vehicle (`vehicleAdded` .. `forgetSystem`), or any while there is none: a refused second paired drone moved the flown drone's link to its key | test_other_paired_drone_does_not_switch_key (failed before) |
| 16 | `LinkSecurity::_pairTimeout` first key, review of #26 | fixed | a first key not confirmed in 6 s is kept (`abandonPairing`), bound by the drone's next signed packet; a key change still goes back to the old key | test_first_key_kept_when_not_confirmed |
| 17 | `LinkSecurity::removeKey` fixed 800 ms delay (pre-existing) | fixed | the key is deleted only after 2 unsigned autopilot packets on the link the zero key went out on and no signed packet after them (`unsignedCount(chan)`, `signedCount`; forged unsigned packets elsewhere do not count, 2nd review); SETUP_SIGNING sent again every second; none in 4 s = "removefailed", key kept | test_unsigned_packets_counted |
| 18 | `_saveKeys` / migration deleted keys this PC could not read (nit) | fixed | unreadable entries are written back as they were (`_unreadable`); Delete my data deletes them, also when no key is readable (`hasStoredKeys`, S67 lists "Link key"; 2nd review) | test_unreadable_key_kept |
| 19 | `LinkSecurity::pairBlock` serial pairing (decision #27) | fixed | also the company FC USB allow list (user 2026-12-11): ArduPilot 1209:5740 / 5741 only, and only when the FC reports no USB ids (a ground-side ArduPilot relay board has them too; 2nd review); add the company FC's ids after device check T20 | - |

## 22. A packet signed when it was queued, not when it was sent

Root cause: a message was packed (and so signed: sequence number, signing timestamp, link id) when it was queued and
sent later or several times. On a signed link the copy is older than the packets sent in between, and every repeat has
the same timestamp: ArduPilot drops both as replays. Found on SITL 2026-12-11: `Vehicle::sendMessageMultiple` (data
stream requests) never reached a keyed drone, so the fly screen had no GPS / battery. Flight-safety: yes (no telemetry
from a signed drone).

Search: `rg "mavlink_message_t\s+\w+;" src custom/src --glob "*.h"` (stored outgoing messages), and
`rg "mavlink_msg_to_send_buffer|sendMessageOnLink" src custom/src` for a pack far from its send.
Rule: pack right before the send, or finalize a stored message again on the sending link's channel
(`mavlink_get_msg_entry` + `mavlink_finalize_message_chan`).

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | `Vehicle::_sendMessageMultipleNext` (REQUEST_DATA_STREAM x 5, 500 ms apart) | fixed (34db5e603) | each copy is finalized again on the primary link's channel | SITL relay capture `aqgc-build/sigproxy.py`: 62 non-increasing timestamps before, 0 after |
| 2 | Command / mission / parameter retries | not affected | packed again for every send | relay capture (COMMAND_LONG timestamps increase) |
| 3 | `mavlink_msg_to_send_buffer` sites (MAVLinkProtocol log, MultiVehicleManager heartbeat, Vehicle 2440, Payload, YS, AVIATOR, NextVision, MockLink) | not affected | packed and written at once | - |
| 4 | `RequestMessageInfo.message`, `MAVLinkInspectorController._message`, `PayloadController._rxMsg` | not affected | received messages, never sent | - |

## 23. Drone state cleared only when its Vehicle is removed, but the Vehicle is never removed

Root cause: one-drone rules and per-drone state (refused second drones, signing binding / protection per link) were
reset when the Vehicle was removed, but a Vehicle whose drone is gone was removed only when its link went away, which
an auto-connect UDP link never does (`_autoDisconnect` false, no disconnect in the Simple UI). After a drone swap or a
SYSID change every other drone stayed refused until the app restarted (code review 10 #22, user decision 2026-12-11:
close a drone lost for 10 s only if its last known state is disarmed). Flight-safety: yes (the next drone cannot be
flown; a closed drone in flight would lose its link-lost warnings, so never in flight).

Search: `rg "_deleteVehiclePhase1|vehicleRemoved|forgetSystem|allLinksRemoved" src custom/src` (state reset on
removal) and `rg "closeVehicle|_autoDisconnect" src custom` (removal paths).

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | `VehicleLinkManager::_commLostCheck` | fixed | `QGCOptions::closeLostVehicleMSecs` (core default 0, CustomOptions 10 s): total loss that long, last known state not armed, not flying and within 3 m of home's height, above or below (user 2026-12-11 / 12: a drone disarmed in the air keeps its last position, also below a rooftop home) -> `closeVehicle(true)`: the links stay connected (a manual TCP / UDP link was dropped for good, review of #22); regained -> timer off | SITL 2026-12-11 after the review: drone 2 came back on the SITL TCP link (before: only on the auto UDP link); forced disarm at 30 m + SITL stopped: not closed after 40 s (last altitude 25.1 m kept); SITL 2026-12-11: A (ground, SYSID 1 -> 2 + reboot: drone 1 closed after 11 s, refused drone 2 connected, ready to fly); B (10 m in flight, SITL stopped: not closed after 40 s, link-lost banner kept) |
| 2 | `MultiVehicleManager::_deleteVehiclePhase1` (`_refusedVehicleIds`, `forgetSystem`) | not affected | already runs on every close; now reached (the refused id 2 was taken after the close) | SITL A |
| 3 | `MAVLinkSigning::forgetSystem` | fixed | also clears the per-link protected / other-key / drop-logged bits of that id: the next drone with it is shown as it is (the binding alone was cleared before, so S27 showed an unpaired drone B "Protected") | test_next_drone_after_forget_is_shown_as_it_is (failed before), test_other_key_drone_forgotten_too |
| 4 | `PlanView` `promptForPlanUsageOnVehicleChange` (classic popup) | fixed | Simple mode keeps an unsent plan without the popup (Keep current plan); S39 checks it before sending | not UI-tested |
| 5 | `_linkDisconnected` (serial / TCP link closed), `_autoDisconnect` (flashing), reboot `closeVehicle`, `LogReplayStatusBar`, `CustomMainToolBar` | not affected | already close the Vehicle; the last two are not reachable in the Simple UI | - |
| 6 | Simple UI state per connection (#9225 Position Hold once, mission result S91 / S92, tether station values) | not affected | follows `activeVehicle`; a drone that connects again is a new connection (S91 needs armed -> disarmed, never on the ground close) | SITL A |
| 7 | `confirmBoard` refusal reset by `forgetSystem` (review of #22) | fixed | the refused (system, key) is remembered after the close (`s_refusedKey`): such a drone is taken and signed for but shown as a key mismatch, never protected, until `confirmBoard` sees the key's board (then trusted again) or refuses it again; the genuine drone was dropped until a restart (2nd review). Another drone with that id is not affected | test_board_must_match_its_key (failed before) |

## 24. A read retried, and its failure shown, while the drone's link is lost

Root cause: ParameterManager counts read retries and shows "Parameter read failed" while the drone's link is lost, and
a status read the app repeats by itself shows the same popup as a read the pilot asked for. Found on SITL 2026-12-12
(check of round 10 items 3-6): More (S78) open when the link went, the parachute card's CHUTE_ENABLED re-read ran out
of retries during the loss, and the popup covered the fly screen in flight when the link came back. User options A
(quiet read for the card) + B (no retry counted while lost). Rules in one place: `src/FactSystem/ParameterRetryRules.h`.
Flight-safety: yes (modal popup over the fly screen in flight).

Search: `rg "Bump retry count|RetryCount|_maxReadWriteRetry|_maxInitial" src/FactSystem` (retry loops),
`rg "refreshParameter|refreshAllParameters|refreshParametersPrefix" custom src --glob '!*.ts'` (callers),
`rg "maxTries|_mavCommandMaxRetryCount|showAppMessage" src/Vehicle src/MissionManager src/FactSystem` (other retry loops).

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | `ParameterManager::_waitingParamTimeout`, named reads | fixed | link lost: no resend, no retry counted; goes on when the link is back | tst_paramretry (4 of 7 failed with the old rule); SITL 2026-12-12: More open, CHUTE_ENABLED read sent at the pause, 45 s lost: no resend, answered after the link came back, no popup (`runs/chute2.log`, `chute2_d.png`) |
| 2 | `ParameterManager::_fillIndexBatchQueue` (initial-load index reads) | fixed | same rule; the load waits instead of giving up on indices (missing parameters) | tst_paramretry |
| 3 | `ParameterManager::_initialRequestTimeout` (PARAM_REQUEST_LIST) | fixed | same rule; no "did not respond to request for parameters" for a loss during the load | tst_paramretry |
| 4 | `ParameterManager::_waitingParamTimeout`, writes | not affected | a write held through a loss could reach a drone that restarted meanwhile (reviews 2026-12-11 (29)-(31), S83 cancels its write at a loss); "write failed" with the drone's value read back is the right answer | - |
| 5 | `SParachuteCard._reread` (CHUTE_ENABLED every 5 s while S118 / S78 shows it) | fixed | `parameterManager.refreshParameterQuiet`: a failure is logged, no popup; the next round tells the value. A normal `refreshParameter` of the same name makes it loud again | tst_parachute test_rereads_enable_while_shown (failed before) |
| 6 | `SimpleRoot` ESC_CALIBRATION check after the app wrote 0, `SimpleEscCal.refresh`, `SimpleSetupFrame.checkSaved` | not affected | reads the pilot's own task depends on: a failure must be shown (calibration may still be on, frame not confirmed) | - |
| 7 | Core callers (ParameterEditor / Airframe / MissionResetMonitor `refreshAllParameters`, APM MIS_OPTIONS, RCToParam, sensor prefixes) | not affected | asked by the pilot or a ground task; with #1-#3 they wait during a loss instead of failing | - |
| 8 | `Vehicle::_sendMavCommand*` retries ("Vehicle did not respond") | not affected | a command must not run late after a loss (round 10 #0: e-stop resend has its own 5 s rule); the failure is the answer | - |
| 9 | Plan transfers (`PlanManager`), FTP, log download | not affected | ground tasks the pilot started; a transfer cut by a loss must end as failed, not finish late | - |

## 25. A warning for the pilot that goes only to a list the fly screen does not show

Root cause: a warning is put only into a message list (the bell / S29 list, or the classic `CustomQmlInterface`
system message list that no Simple screen shows) and nothing on the fly screen tells the pilot it came. Round 10
backlog #36 (carried over from round 9 B-1). User 2026-12-12, option A: an FC WARNING is a toast on the screen
("Drone: <text> · details in Messages", 6 s), NOTICE stays in the bell, ERROR and worse keep the core popup.
Flight-safety: yes (an FC warning in flight was seen only after opening the bell).

Search: `rg "showMessage\(" custom/src src --glob '*.cc' --glob '*.cpp'` (classic list),
`rg "textMessageReceived" src/Vehicle custom/res/Simple` (FC texts), `rg "actionRefused|showAppMessage" custom/src src`.

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | FC STATUSTEXT WARNING (`Vehicle.textMessageReceived`, severity 4) → bell only | fixed | `SimpleVehicleState.fcWarningToast` → `SimpleRoot` toast. Autopilot only, no PreArm (S02), not the app's own fence / C2 texts (S121 / S123), one toast per text in 30 s, HTML-unescaped | tst_vehiclestate test_fc_warning_toast (failed before); SITL 2026-12-12: mode FOLLOW refused → toast "드론: Mode change to FOLLOW failed: init failed · 자세한 내용은 메시지에서"; same again within 30 s: bell only (`runs/fcwarn_t_1.png`, `fcwarn_r_1.png`) |
| 2 | FC NOTICE | not affected | user option A: bell only | test_fc_warning_toast |
| 3 | FC ERROR / CRITICAL / ALERT / EMERGENCY | not affected | core `showCriticalVehicleMessage` popup (shown in Simple; full screen ends for critical states, class 4) | - |
| 4 | `CustomVehicle::_handleTextMessage` → `CustomPlugin::showMessage` (classic list) | not affected | the same STATUSTEXT also reaches `Vehicle.textMessageReceived` (#1) | - |
| 5 | `ElistairStationManager::_refuseAction` (power off, no-power Land / To station, drone association refused) → classic list | fixed | `actionRefused` → `SimpleRoot` toast with the reason | - (no station here; signal exists, `rg actionRefused`) |
| 6 | Elistair `_announceNoPower`, action sent, station link lost → classic list | not affected | spoken; the S16 no-power banner and the tether chip ("Station lost", red) show it | - |
| 7 | `CustomVehicle` forced landing point set / remove | not affected | no Simple screen sends it (`rg ForcedLanding custom/res/Simple` empty) | - |
| 8 | `CustomVehicle` "Switch to Local / LTE Link" (Info), map tiles updated / map download needed | not affected | information, spoken (link) or shown in Layers / S46 (maps) | - |
| 9 | `qgcApp()->showAppMessage` | not affected | MainRootWindow message dialog, shown in Simple (class 4 rows 14-17) | - |
| 10 | `SimpleRoot` toast line (every writer) | fixed | review 2026-12-12 of #36: a new toast replaced the shown one at once (an FC warning hid a tether refusal; of two warnings in a row only the second was seen, the first then held back 30 s). `SimpleToastQueue.js`: turns of 3 s, no duplicate, oldest of a burst > 6 dropped; text is `Text.PlainText` | tst_toastqueue; SITL: FOLLOW + FLIP refused 1 s apart, three texts shown in turn (`runs/q_strip.png`) |
| 11 | `SimpleRoot` toast queue: one first-in, first-out queue for every text | fixed | review 2026-12-13 #1 (root cause: the queue treats every text alike and drops the oldest of a burst, so a refused flight command waits behind FC warnings or is dropped). Toast items have `urgent`: a tether refusal (`actionRefused`) and both ESC calibration propeller warnings (SimpleRoot, `SimpleEscCal`) go ahead of ordinary texts, replace a shown ordinary text at once (it gets the next ordinary turn) and are never dropped; a burst drops the oldest ordinary text. Other writers (mode change notice, saved-value restart notice, messages waiting, settings restored, FC warnings) stay ordinary: information. The drone-restarted notice keeps its own rule (shown again when the line is free) | tst_toastqueue test_urgent_* / test_requeue_* (failed before) |
| 12 | `SimpleVehicleState._warnToast`: the 30 s repeat filter set when the toast was asked for | fixed | review 2026-12-13 #2: a warning dropped from the queue was never shown, but its repeat within 30 s was held back. Now SimpleRoot reports a shown FC warning (`fcToastShown`, queue item `key`) and the 30 s count from then | tst_vehiclestate test_fc_warning_not_shown_comes_again (failed before) |
| 14 | `SimpleRoot._showToastNow` / `SimpleToastQueue.requeue` (rows 11-12 as first written) | fixed | review 2026-12-13, 2nd run: #1 an FC warning was marked read when put on the line, so one an urgent text replaced after 50 ms (then dropped) was held back 30 s; now marked when it leaves the line after a full turn (`ToastQueue.seen`, `_toastLeaves`). #2 the requeued text was the first one a burst dropped and `requeue` did not keep the limit; requeued items are dropped last, `requeue` trims | tst_toastqueue test_requeued_text_survives_a_burst / test_requeue_keeps_the_limit / test_counts_as_seen_after_a_full_turn (failed before) |
| 15 | `SimpleRoot._toastLeaves` read mark (row 14) | fixed | review 2026-12-13, 3rd run: the read check compared `Date.now()` with the same 3 s the turn timer uses; the timer (animation clock) can end a few ms early, so a warning with a full turn was not marked and repeated. A turn timer end now counts as read (`ToastQueue.readAtLeave`); only the urgent replacement measures the time | tst_toastqueue test_turn_end_counts_as_read (failed before) |
| 13 | `SimpleFlyOverlay.toast` (second toast line, ~28 writers: Go here, mode and sheet feedback) | not affected | each text answers the pilot's own latest tap (the newest answer is the one that matters); FC warnings and tether refusals do not go there | - |

## 26. A link quality figure that hides a burst loss

Root cause: the packet loss count read the 8-bit sequence gap alone: every gap of 128 or more was taken as a duplicate
/ reorder (round 8 L2), so a 2-3 s radio blackout (~150-250 packets of one stream) counted nothing, and a late older
packet moved the newest number back. Round 10 backlog item 28 (round 9 #6). Flight-safety: yes (the S123 warning
did not come before a link failed).

Search: `rg "totalLossCounter|lostCount|receivedCount" src custom/src`, `rg "\.seq\b" src custom/src --glob '*.cc'`,
`rg "linkLossRecentPercent|mavlinkLossPercent" src custom/res/Simple`.

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | `MAVLinkProtocol::receiveBytes` sequence check | fixed | new `src/comm/MAVLinkLossRules.h`: only a packet < 64 behind the newest that comes < 1 s after it is a duplicate / swap (not counted, newest kept); every other gap counts, plus whole 256 turns the silence had room for at the stream's own rate (1 s blocks, received + skipped); a silence counts at most 5 s of packets (the S123 window; longer = link lost). Per stream state in a QHash (the two 1 MB arrays per channel are gone) | tst_linkloss (6 of 12 failed with the old rule); SITL 2026-12-13 through `aqgc-build/lossrelay.py` (drops frames drone -> app): 10 m in flight, 2.5 s blackout -> S123 critical "49 %", 36 % after 4 s, normal after 10 s; 15 % random drop -> orange warning "16 %", normal after it stopped (`runs/loss28_*.png`) |
| 1b | `MAVLinkLossRules` time base (review 2026-12-13 of item 28) | fixed | the turns and the duplicate time limit used the main thread's time: a main-thread stall (packets queued from the link thread, handed over late, none skipped) counted ~250 lost. A first fix dropped time (gap modulo 256 only), but on SITL a 2.5 s blackout of a ~100 Hz stream landed 5 behind the newest and counted nothing. Now MAVLinkProtocol has a 100 ms main-thread tick (`_stallTick`); a tick 300 ms late marks a stall; the silence is used only when the main thread ran since the stream's newest packet, and no rate block in the first second after a stall (buffered packets). | tst_linkloss test_main_thread_stall_is_not_a_loss, test_stall_with_a_real_gap_counts_only_the_gap, test_rate_not_taken_from_the_buffered_packets, test_blackout_landing_just_behind_the_newest (each failed without its rule), test_stall_time_from_the_tick; SITL 2026-12-13 (`runs/loss28c_*.png`): 1.5 s -> 29 %, 2.5 s -> 43 % critical, 15 % random -> 14 % warning, all recover; not tested in the app: a real main-thread stall |
| 1c | `MAVLinkLossRules` time base, 2nd review (2026-12-13) | fixed | row 1b ignored the whole silence after any stall: a blackout with a 400 ms stall inside counted nothing; its duplicate window 16 counted a packet delayed on a second path (20 behind, 20 ms later) as ~250 lost and moved the newest back. Now the rules run on the main thread's running time (`StallClock`: a late tick's time beyond one interval does not count), so a stall is no silence and a blackout keeps its length minus the stall; duplicate = up to 64 behind within 1 s of running time | tst_linkloss test_stall_inside_a_blackout, test_late_packet_20_behind_is_a_duplicate (failed before), test_clock_does_not_run_during_a_stall; SITL (`runs/loss28d_*.png`): 1.5 s -> 31 %, 2.5 s -> 49 % critical, 15 % -> 15 % warning, all recover |
| 1d | `MAVLinkLossRules` duplicate window after a stall (review 2026-12-13, 4th run) | fixed | a blackout mostly inside a stall is short in running time: its first packet landed within 64 behind and counted as a duplicate (0 lost). When a stall ended after the stream's newest packet the window is 16 | tst_linkloss test_blackout_mostly_inside_a_stall (failed before); no SITL run (SITL has no main-thread stall) |
| 1e | `MAVLinkLossRules` time base, structural fix (user 2026-12-13 after the 5th review run: "receive-thread time") | fixed | rows 1b-1d took the time on the main thread, and every review run found a new stall case (5th run: the narrow window after a stall counted a second-path duplicate 20 behind as ~235 lost; a blackout inside a stall landing 1-15 behind counted 0). Now every link stamps its bytes with `LinkInterface::receiveClockMs()` where it reads them (`bytesReceived(link, data, receivedMs)`, all 6 link types). UDP reads on its own thread (`receivesOnOwnThread`): its times stay true through a stall and no stall rule applies. Serial / TCP read on the main thread (a stall delays the read itself): after a main-thread stall (100 ms tick, `stallTime`) no turns of 256 and a 16 window. StallClock removed. **Known limit (user decision):** on Serial / TCP a blackout with a main-thread stall inside counts only its gap modulo 256 (0 when it lands 1-15 behind) | tst_linkloss test_udp_blackout_with_a_stall_inside_is_a_blackout, test_udp_late_packet_after_a_stall_is_a_duplicate, test_known_limit_main_thread_link_blackout_with_a_stall, stall / gap / buffered-rate tests; SITL 2026-12-13 (`runs/loss28f/strip_tcp.png`, `strip_udp2.png`, relay `lossrelay.py [udp]`): TCP 26 / 49 / 14 %, UDP 26 / 49 / 16 %, all recover |
| 1f | Stall of the READING thread (review 2026-12-13, 6th run) | fixed | row 1e assumed a UDP link (own thread) never stalls: when the whole app pauses (Android in the background / screen lock in flight; Windows sleep) the UDP thread reads the buffered datagrams with the resume time and a 3 s pause counted ~256 lost. Now every link ticks every 100 ms on its own reading thread (`LinkInterface::_emitBytesReceived`, timer created on the thread that reads) and sends the last stall with the bytes (`bytesReceived(link, data, receivedMs, stallMs)`); the main-thread tick in MAVLinkProtocol and `receivesOnOwnThread` are gone. Known limit now: a blackout during which the reading thread also stalled | SITL 2026-12-13 (`runs/loss28g`, `pauseproc.py` suspends the whole app): UDP 3 s pause before the fix = 34 % critical (`strip_pre.png`), after = no warning, 2.5 s blackout 49 % (`strip_post.png`); TCP pause none, 2.5 s 42 %, 15 % -> 14 %, recovered (`strip_tcp.png`); tests 498/498 |
| 2 | `Vehicle::_sampleLinkLoss` (5 s window) | not affected | reads the channel counters of #1; during a total blackout its "under 5 packets in 5 s = 100 %" rule already holds | SITL above |
| 3 | `runningLossPercent` / `mavlinkMessageStatus` (S27 loss value) | not affected | same counters as #1 | - |
| 4 | `MAVLinkProtocol::resetMetadataForLink` | fixed | clears the channel's streams (was the firstMessage flags) | - |
| 5 | `MAVLinkSigning::packetReceived` drops (unsigned / other key / replay) | not affected | dropped before the count: a forged packet cannot move a stream's number | - |
| 6 | SiK RADIO_STATUS rxerrors / fixed, Enpulse radio values | not affected | not used for loss; S123 uses SiK dBm only (class 16) | - |

## 27. The app's copy of the drone's fence / rally points cleared by a transfer that failed

Root cause: the core fence and rally managers emptied the app's copy whenever an upload, a clear or a read failed
(and before a clear even started), while ArduPilot keeps its stored list (it writes an upload only when it completes).
The Go here / Set home fence refusals, `Vehicle::isCoordinateOutsideFence` and the fence warning tiers then read an
empty fence for the rest of the flight. Round 10 backlog item 45. Flight-safety: yes.

Search: `rg "_polygons.clear|_circles.clear|_rgPoints.clear|_breachReturnPoint =" src/MissionManager`,
`rg "sendComplete|removeAllComplete|newMissionItemsAvailable" src/MissionManager/*Manager.cc`,
`rg "geoFenceManager\(\)->(polygons|circles)|rallyPointManager\(\)->points" src custom/src`.

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | `GeoFenceManager::_sendComplete` (failed upload) | fixed | the copy is kept and marked not confirmed (`PlanManager::copyNotConfirmed`, controllers `copyNotConfirmed`): the vehicle may hold the old fence or (final ACK lost) the new one. S121 fence chip "Check" + "On the drone: not confirmed" + "Read again from the drone" (user 2026-12-13: no automatic re-read, see 1b) | SITL 2026-12-13 (`runs/fence45`, `lossrelay.py` "dropfence 1"): before the fix the app fence went 1 polygon + 1 circle -> 0 / 0 while the drone kept 5 items (`before_fix.log`); after: copy kept, chip "확인" (`f45n_b.png`), detail (`f45n_c.png`), Read again cleared it (`f45n_d.png`); tst_vehiclestate test_fence_copy_not_confirmed (failed before) |
| 2 | `GeoFenceManager::sendToVehicle` breach return point | fixed | `_breachReturnPoint` was set before the upload (also kept after a local rejection); now `_sendBreachReturn`, taken over only on success | review |
| 3 | `GeoFenceManager::removeAll` / clear | fixed | cleared the copy before the clear was sent (also when it did not start: transfer in progress); now cleared on a confirmed clear, a failed one keeps the copy marked not confirmed | review |
| 4 | `GeoFenceManager::_planManagerLoadComplete` after a failed read | fixed | PlanManager drops the items on a failed read; the copy is kept (a failed read is not an empty fence). A read that succeeds with a broken polygon still clears (the drone holds something the app cannot show) | SITL row 1 (refused re-read kept 1 / 1) |
| 5 | `RallyPointManager::_sendComplete`, `removeAll`, `_planManagerLoadComplete` | fixed | as rows 1, 3, 4; ArduPilot writes rally points one by one, so after a failed upload the drone may hold a mix: the copy is kept and marked not confirmed (S121 says so) | tst_vehiclestate (rally flag) |
| 1c | S121 "Read again" (change review 2026-12-13) | fixed | it was an ordinary read, which an empty Plan view list takes (a file without rally points or a deleted fence came back, marked clean). Now `readVehicleCopy()` -> `PlanManager::loadFromVehicleFlyViewOnly`: the Plan view skips the empty-list reload for it and it is not counted in readSerial; a plan's own read during it becomes an ordinary read | SITL `runs/fence45` fv_*: copy not confirmed -> Read again cleared it (`fv_h.png`); the Plan view rule is checked by code only (the Mission tab opens a new plan, the edited one could not be reached from the UI) |
| 1d | `GeoFenceController` / `RallyPointController::_managerSendComplete` (Fly view), change review 2026-12-13 (sixth) | fixed | after a failed send the Fly view kept the refused list (S32 edits the Fly view fence list), so the map and the Go here way check used a fence the drone may not have; the Fly view now reloads the manager's kept copy after every send | code only (S32 upload with dropped replies not driven on SITL) |
| 6 | `MissionManager` (mission list) | not affected | already keeps a snapshot on a failed read; a failed upload is handled by the plan chain (class 7, item 49) | - |
| 7 | `GeoFenceController` / `RallyPointController` (fly view copy) | not affected | they reload from the manager only on a load or a confirmed clear / send, so the re-read of row 1 updates the fly view | SITL row 1 |
| 1b | Automatic re-read (first fix), change reviews 2026-12-13 | replaced | a background re-read after the failure (3 s, 4 retries) was reviewed twice with 2 + 3 important: it filled an empty Plan editor, read / toasted while the link was lost, kept Send / Clear busy (S39 "Sending 0 %"), rally uploads are not atomic in ArduPilot (a broken one leaves a mix), and once the retries ran out the stale copy stayed without a warning. User 2026-12-13: no automatic read; "not confirmed" + a manual read (row 1) | - |

## 28. A plan sent in parts after the drone refused one part

Root cause: `PlanMasterController` went on from a refused mission upload to the fence and rally uploads, so the drone
kept its old mission but took this plan's fence / rally points (a plan that is not on the drone, half applied), and
S39 said only "the drone did not accept the mission". Round 10 backlog item 49. Flight-safety: yes (fence / rally
points of a plan that does not fly).

Search: `rg "_sendMissionComplete|_sendGeoFenceComplete|_sendRallyPointsComplete|sendPlanComplete" src custom/res/Simple`,
`rg "sendToVehicle\(\)|removeAllFromVehicle" custom/res/Simple src/MissionManager/PlanMasterController.cc`.

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | `PlanMasterController::_sendMissionComplete` (refused mission) | fixed | the chain ends: fence and rally are not sent (marked skipped, `lastSendFence/RallySkipped`), `sendPlanComplete(true, true, true)` | SITL 2026-12-13 `runs/fence45` (plan f49 with DO_SET_ROI_LOCATION, which the company firmware refuses, + fence + rally): before the fix the drone took fence 5 items / rally 1 while refusing the mission; after: fence 0 / rally 0 kept |
| 2 | `PlanMasterController::_sendGeoFenceComplete` | fixed | does not start the rally upload after a refused mission | same run |
| 3 | S39 `SimplePlanCheck` refusal text | fixed | says the fence and rally points were not sent either (the drone keeps its own); 7 translations | SITL screenshot `f49_e.png` |
| 4 | `SimpleGeoSource.onSendPlanComplete` | fixed | a part not sent because the drone refused the mission keeps its state (was "not known"); a part skipped for a busy manager stays "not known" (another controller's transfer, e.g. My zones, changes it: review of item 49) | tst_geosource test_refusedMissionKeepsDronesLists, test_busySkipIsUnsent (each failed before) |
| 5 | `PlanMasterController::removeAllFromVehicle` | not affected | clears the three lists in parallel on purpose (Remove all); the Simple UI uses only `missionController.removeAllFromVehicle()` (S91) | - |
| 6 | My zones upload (S32), Fly view resume upload | not affected | one part each (fence only / mission only), no chain | - |
| 7 | `MissionController::vehicleMissionConfirmed` (Start mission / Continue / Resume, both modes), change review 2026-12-13 | fixed | a failed mission upload left the Fly view's old route "confirmed": Start mission flew a mission the drone may not hold (ArduPilot stores items as they arrive: a refused upload left 6 items of the new plan over the old 51; a lost final ACK looks the same). Now not confirmed while `MissionManager::copyNotConfirmed()` (a failed write / clear; a successful send or read clears it); S39 text says Start mission stays off until a send succeeds | SITL `runs/fence45` mc_*: unfixed build Start mission on after the refusal (`mc_e.png`), fixed build off (`mc_h.png`), on again after a good send (`mc_i.png`) |
| 3b | S39 refusal text, same review | fixed | "did not accept" -> "did not confirm" (a timeout is not a refusal) + Start mission off; 7 translations | `mc_g.png` |
| 8 | `PlanManager::_ackTimeout` AckGuidedItem (Go here on older firmware), change review 2026-12-13 (sixth) | fixed | its timeout was taken as a failed mission write and turned off Start mission; now finished as a guided write (mission unchanged) | code only (Z01.08 takes DO_REPOSITION; the guided-item path is not used on SITL) |
| 9 | `GuidedActionsController.showResumeMission` (S92 Continue), same review | fixed | after one failed resume upload Continue stayed off (no Fly view mission read). Resume uploads a whole new mission built from the read one, so it now needs `resumeSourceConfirmed` (the read) and not the copy check; Start mission / in-flight Continue still need `vehicleMissionConfirmed` | code only (needs a failed resume upload after a flight); SITL regression of row 7 `mc_j` / `mc_k` |

## 29. A route check that ignores the fence's own areas

Root cause: S39 checked the route against flight zones and the circle distance limit, and Go here / Set home checked
only the target point against the fence, never a leg against the fence's inclusion / exclusion polygons and circles:
a route or a straight way out of an inclusion area or through an exclusion area showed green, and in flight the drone
stopped at the fence and ran the fence action. Round 10 backlog item 48 (round 9 A6-3). Flight-safety: yes.

Search: `rg "zoneOnPath|goToTargetBlockReason|isCoordinateOutsideFence|fenceBreach" custom/res/Simple src/Vehicle`.

| # | Place | Verdict | Reason | Test |
|---|---|---|---|---|
| 1 | S39 route (home, route, back home) | fixed | `SimpleMissionInfo.fenceBreach` (ArduPilot rule: inside every inclusion area, outside every exclusion area; leg crossings, circles) against the plan's own fence; red with the polygon fence on (FENCE_TYPE bit 4, as `_fenceOn`), orange when off | tst_missioninfo test_fence* (8, all failed before); SITL 2026-12-13 f45 (route through its exclusion polygon): FENCE_ENABLE 0 orange "not enforced" (`runs/f48_c.png`), 1 red, Send blocked (`f48_d.png`) |
| 2 | S39 rally legs | fixed | same helper on `_rallyPath` | unit tests above |
| 3 | Go here way (`SimpleMapTapMenu.goHereBlockNow`, also the S36 recheck at send) | fixed | the straight way against the drone's fence areas; a drone already outside is judged by the target only (the fence action is in charge) | tst_gohere test_go_here_way_through_excluded_area (failed before) |
| 4 | Set home way (`homeBlockAt`, S35 / S78) | fixed | same, in flight | same test |
| 5 | Mission flight in progress (S19, resume from a waypoint S122) | not affected | the mission was checked by S39 when sent; resuming flies the same legs | - |
| 6 | Flight zones (`FlightZoneManager.zoneOnPath`) | not affected | already per leg (class 6) | - |
| 1b | `fenceBreach` rules, change reviews 2026-12-13 | fixed | it took every area as 2-D at all heights: a 3-D exclusion band under the route blocked Send / Go here. An area with a height band now gives only an "uncertain" result: S39 orange "check the heights", Go here / Set home not refused (the drone's fence decides). Inclusion groups: a first fix used the MAVLink group rule (inside every area of one group); the next review showed ArduPilot ignores the group (AC_PolyFence: inside every inclusion area), so that rule is back (company drones run ArduPilot) | tst_missioninfo test_fenceBandedExclusionIsUncertain, test_fenceInclusionGroupsIgnored, test_fenceBandedInclusionOnlyIsUncertain; tst_gohere test_go_here_banded_area_not_refused (each failed before) |
| 7 | Core `Vehicle::isCoordinateOutsideFence` (target point, Go here / Set home) | pre-existing, open | ignores height bands and inclusion groups the same way (too strict: refuses a target under a high band or in a second group). Not changed here (core, both modes): backlog | - |


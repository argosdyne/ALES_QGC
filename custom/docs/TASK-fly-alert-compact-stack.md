# TASK — Fly screen: compact alert stack (Figma v1.2 rule §8-A, user 2026-12-18)

Put this file in `custom/docs/`. Base: latest Simple UI branch (`fix/ui-bugs-2026-12-h` 07cb6c8dc or its successor).
Follow `CLAUDE.md` rules (Figma first — already done, small topic commits, CI, PR text).

## 1. Problem (user report 2026-12-18, device screenshot)

While a mission flies, the S19 mission progress card (880 × 240) and the banners (zone warning, battery critical,
96–120 high each) stack at the top centre of the map: 495 px high, about 20 % of the map, and they cover the drone and
the home point (the map is centred on the drone). The pilot cannot see the drone position.

## 2. Decision (user chose option A)

Figma file `p7d3GuBZaJNSj8zpBUlaSj`, page `v1.2`. Rule card: page `v1.2 Design System` → "비행 화면 경고 배치 · v1.2"
(node 777:11572). Comparison: page "Proto · 비행 화면 경고 배치 (2026-12-18)" (772:94).

1. **Position:** one stack at the map's top left: x 136 (right of the navigation rail), y = status strip + 16
   (112 at 1920 × 1080), spacing 8. Not centred any more. The screen centre stays free.
2. **Mission progress (`SimpleMissionCard.qml`) → one-line strip, height 64:** plan icon 30 (info colour) · "<plan> ·
   Waypoint i/n" (26 Bold, elide) · progress bar 120 × 8 · "33 %" (24 Bold, info) · "≈ 6 min" (24, secondary) · ⌄.
   Remove the "Pause mission" button (the rail Pause does the same). Tap the strip → small menu with Skip (S122 sheet,
   same `skipRequested(nextWaypoint)` logic).
3. **Banner (`SBanner.qml`) → compact row, height 72:** status icon 34 + title on one line (26 Bold, elide right) + ⌄ +
   at most one button (height 52) or the hold button. The detail line is hidden; tapping the row expands it
   (detail 22, one or two lines) and it collapses after 10 s or on a second tap.
4. **Decision banners** (more than one action, the drone waits for the pilot — S36 obstacle stop): shown expanded
   from the start: title line + a row of choice buttons (52 high). Main choice filled, others outlined (as today).
5. **At most 2 banners** under the mission strip, ordered danger → warn → info (then by age). The rest go into a
   "+N 알림 / +N alerts" chip (48 high, lists the hidden titles, elided); tap → messages panel (`SimpleMessages`, bell).
6. **Info level** moves to the messages panel after 8 s. Warn and danger stay until the condition clears or the pilot
   closes a warn banner; danger has no close. Voice alerts unchanged.
7. **Size limits:** width ≤ 760, stack height ≤ 280 (64 + 72 × 2 + 48 + gaps) at 1920 × 1080 (`SimpleTheme.px`).
   Next to an open right panel the existing `bannerWidth` limit still applies (min 320). Never wrap the title.
8. **Map:** with "Keep drone in view" on, when the drone's screen position falls under the stack's rectangle, pan the
   map so the drone is visible (treat the stack as a padding area). The zone legend (S15) folds to a "범례 / Legend"
   chip when it overlaps the stack or the HUD.

## 3. Changed Figma frames (page `v1.2`)

| Screen | Node | What changed |
|---|---|---|
| S05 low battery → returning | 385:39539 | banner → row |
| S15 zones on map | 411:72582 | warning banner → row |
| S19 mission in progress | 386:56663 | card → mission strip |
| S34 paused | 412:81231 | paused card → row + green "미션 재개" |
| S36 obstacle stop | 412:83341 | decision row (expanded, 3 choices) |
| S37 signal lost | 412:84407 | banner → row |
| S50 tether power lost | 415:87686 | row + "스테이션으로" |
| S51 LiDAR can't start | 415:88756 | row + OK |
| S102 LiDAR critical | 416:95354 | row + hold button |
| S103 LiDAR no response | 416:96439 | row |
| S109 return cause | 416:99660 | row, cause in the title |
| S122 waypoint sheet | 679:21 | card → mission strip |
| S123 / S123b weak link | 684:8370 / 684:8699 | strip + row |
| **S124 (new)** mission + 2 alerts | 777:10571 | the user's case |
| **S124b (new)** 4 alerts → "+2 알림" | 777:10806 | overflow chip |
| **S124c (new)** row tapped → detail | 777:11044 | expanded row |

## 4. Shorter titles (one line ≤ 760 px)

Figma Korean titles below. Make the English sources short to match, update `qgc_simple_ko_KR.ts` with these Korean
texts, and keep the long sentence as the detail.

| Banner | Figma title (ko) |
|---|---|
| Signal lost (S37) | 통신 끊김 — 페일세이프 동작 중 (보통 귀환) |
| Link weak / very weak (S123) | 무선 신호 약함 — 드론과 거리를 줄이세요 / 무선 신호 매우 약함 — 곧 끊길 수 있음 |
| Zone ahead (S15) | 전방 80 m 비행금지구역 — 되돌아가거나 멈추세요 |
| Obstacle stop (S36) | 전방 6 m 장애물 — 드론 정지 · 할 일을 고르세요 |
| Tether power lost (S50) | 테더 전원 끊김 — 배터리로 자동 착륙 중 |
| LiDAR can't start (S51) | LiDAR 기록 시작 불가 — INS 고정 안 됨 |
| LiDAR critical (S102) | LiDAR 위험 — USB 메모리 가득 참 (hold: 길게 눌러 정지) |
| LiDAR no response (S103) | LiDAR 응답 없음 — 5초 동안 상태 없음 |
| Returning with cause (S109) | 귀환 중 — 원인: GPS 또는 위치 손실 (cause from `vs.recentReason`) |
| Battery returning (S05) | 배터리 부족 (24 %) — 자동 귀환 중 |
| Battery critical (S124) | 배터리 매우 부족 (20 %) — 지금 귀환 |
| Paused (S34) | 일시 정지 — 위치 유지 중 |

## 5. Steps

1. `SBanner.qml`: compact layout (72), `expanded` state with 10 s timer, decision layout when `actions.length > 1`,
   hold button compact; keep `show`, `appeared()`, levels and colours (v1.2 §8). Remove the `_stack` / `_stack2`
   rows logic only where the compact layout replaces it (narrow width next to a panel still needs a fallback: elide).
2. `SimpleMissionCard.qml`: strip (64) + tap menu (Skip). Pause button removed.
3. `SimpleFlyOverlay.qml` `bannerCol`: x = `_left`, max width 760, priority ordering, show ≤ 2 banners, "+N" chip
   (new `SAlertMoreChip.qml` → add to `custom.qrc` and `qmldir`), info auto-move after 8 s. The mission result card
   (S91/S92, after landing) keeps its own size.
4. Titles: shorten per §4 (EN + KO); check the five new language files later with `fill_from_figma.py`.
5. Map keep-in-view padding and legend chip (rule 8).
6. Tests: Qt Quick tests for SBanner (compact / expanded / decision / hold; title elide at 760), the stack (priority,
   max 2, chip count, info timeout), mission strip (fraction, skip menu). `static_checks.py`: all banner titles fit 760 px
   at 26 Bold with the bundled fonts (ko + en). SITL: mission + low battery + zone warning at the same time; the drone
   must stay visible.
7. Docs: `CLAUDE.md` decision line (2026-12-18, rule §8-A), `custom/res/Simple/README.md`, PR text.

## 6. Done (2026-12-22, branch `fix/ui-bugs-2026-12-j`, commits 0a284fa15 / 711a120a1)

- Steps 1–4 done as written. The stack order is `SimpleFlyRules.stackPick()`; the rows are placed by
  `bannerCol.layout()` in `SimpleFlyOverlay.qml` (an Item, not a Column: a Column keeps the declaration order).
- Rule 8: no extra pan. With "Keep drone in view" on, `FlyViewMap` keeps the drone at the screen centre, which is right
  of the stack (x 136 + 760 = 896 < 960 at 1920 × 1080; px() scales with the width), so it is never under it. The zone
  legend folds to a "Legend" chip when it would reach the stack bottom (`SimpleMapControls.stackBottom`).
- Not done: a close button for warn rows (only the existing OK / action buttons); the 760 px font check in
  `static_checks.py` (needs fontTools, not installed on the build PC); the map scale bar (x 180, y 130) is now under
  the stack while alerts show.
- Checked on the tablet with SITL: paused row, mission strip + Skip menu, returning row expanded. Tests:
  `tst_alertstack.qml` (rows, order, chip, info timeout), `tst_waypointsheet.qml` (strip).
- PR #391 review (2026-12-22, 62a62a35c): rows with buttons (choices, an action, hold) are always placed, also above the
  2-row limit, so a decision the drone waits for is never behind the chip (the messages panel has no buttons). The limit
  applies to rows without buttons. Differs from the Figma "max 2" when several rows with buttons are up: confirmed by the
  user 2026-12-22 (kept as an exception to §8-A). Info rows count their 8 s only while on screen and never expire when they have a button.

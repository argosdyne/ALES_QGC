# TASK: EasyGripper 스틱·다이얼·버튼 튜닝 (adb)

EasyGripper 스마트 조종기를 PC에 adb로 연결한 뒤, 스틱·다이얼(휠)·버튼 동작을 확인하고 값을 맞추는 작업 문서입니다.
작업을 이어갈 때 Claude Code에 아래처럼 붙여 넣습니다.

```
custom/docs/TASK-easygripper-adb-tuning.md를 읽고 EasyGripper adb 튜닝을 이어서 진행해 줘.
조종기는 adb로 연결돼 있어. 6장 결과 표의 다음 항목부터 해 줘.
```

> 이 저장소는 공개(public)입니다. 조종기 일련번호, 개인 폴더 경로, 사내 PDF(`EasyGripper_keymap.pdf`,
> `EasyGripper button mapping.pdf`)는 커밋하지 않습니다. 결과는 이 문서 6장에 값만 적습니다.

## 1. 지금까지 정해진 것 (2026-12-04)

2026-12-07 수정: keymap 문서의 Video / Picture 이름이 실제 버튼과 반대였습니다(T1). 사진 버튼 = `SYSRQ`, 녹화 버튼 =
`MEDIA_RECORD`. 이전 빌드가 저장한 반대 배정(사진 키 = 녹화, 녹화 키 = 사진)은 앱이 한 번만 바로잡습니다(둘 다 예전
기본값일 때만, 설정 `EasyGripperPhotoRecordFixed`).

| 조작 | Android 코드 | 앱 동작 (기본 배정) | 시간 조건 | 코드 |
|---|---|---|---|---|
| Picture | `KEYCODE_SYSRQ` 120 (옛 이미지 `BUTTON_3`) | 사진 (`Trigger Camera`). R3: 녹화 모드면 사진 모드로 바꾼 뒤 촬영, **녹화 중이면 반응 없음**(녹화를 먼저 멈춰야 함) | 누르는 순간 | `Joystick.cc` `_applyEasyGripperDefaults`, `QGCCameraManager::_triggerCamera` |
| Record | `KEYCODE_MEDIA_RECORD` 130 (옛 이미지 `BUTTON_4`) | 녹화 시작/정지 (`Toggle Recording Video`). R3: 사진 모드면 녹화 모드로 바꾼 뒤 녹화 시작(카메라 패널도 녹화 모드로) | 누르는 순간 | 〃, `Vehicle::toggleVideoCapture` |
| ‖ (II) | `BUTTON_5` 192 | 열화상 켜기/끄기 (`Thermal Mode`) | **뗄 때** (비상 정지 조합과 구분) | 〃 |
| H | `BUTTON_6` 193 | RTL 진입 / RTL 중이면 비행 모드 스위치 모드로 복귀 | **2초 이상** (`_apmRtlHoldMs` 2000), 짧게 = 반응 없음 | `Joystick.cc` RTL hold 블록 |
| M | `BUTTON_7` 194 | Position Hold ↔ Guided (Position Hold → Guided, 그 밖의 모드 → Position Hold) | **모든 모드에서 2초 이상**(짧게 = 반응 없음; 누르는 동안 모드가 바뀌면 무시. 2026-12-06 사용자 결정, code-review 5차 #3. 이전: RTL·Smart RTL·AutoRTL·Land 중에만 2초) | `Joystick.cc` Position Hold / Guided 블록 |
| C2 | `BUTTON_8` 195 | 줌 인 (연속, 떼면 멈춤) | 누르는 동안 | 〃 |
| C1 | `BUTTON_9` 196 | 줌 아웃 (연속) | 누르는 동안 | 〃 |
| C3 | `BUTTON_10` 197 | 3초 전에 떼면 짐벌 정면, 3초 누르면 수직 아래(pitch -90°, body yaw 0) | `_gimbalDownHoldMs` 3000 | `Joystick.cc` Gimbal Center / Down 블록 |
| 왼쪽 스틱 | `AXIS_X` / `AXIS_Y` | 비행 입력 (보정으로 배정) | – | S95 보정 |
| 오른쪽 스틱 | `AXIS_RX` / `AXIS_RY` | 비행 입력 (보정으로 배정) | – | S95 보정 |
| 위 다이얼 왼쪽 | `AXIS_Z` | 짐벌 상하 (pitch). 가상 버튼 화면 22 / 23(로그 21 / 22) = Gimbal Up / Down | 누르는 동안 움직임 | 가상 버튼: EasyGripper로 확인된 장치에서 설치마다 한 번(버튼 배정이 하나도 없으면 다시), 저장된 배정이 없는 버튼만 (`EasyGripperDialButtonsApplied`). 축: 짐벌에 배정하지 않음(예전 배정은 지움, PR #338 리뷰 · 사용자 2026-12-07 "버튼만") |
| 위 다이얼 오른쪽 | `AXIS_RZ` | 짐벌 좌우 (yaw). 가상 버튼 화면 16 / 17(로그 15 / 16) = Gimbal Right / Left | 〃 | 〃 |

다이얼 가상 버튼 (2026-12-07, T8): R3는 가상 버튼의 Gimbal 동작으로만 움직입니다(카메라 관리자 → `CodevCameraControl`,
RC 1500 ± 300). 다이얼 축 경로(`GimbalController` / `PayloadManager`)는 R3에 닿지 않습니다. 속도는 R3 카메라 설정
Gimbal Speed(`GB_SPEED`)로 정합니다. 화면 번호는 버튼 15개·hat 없음 기준입니다.
| Power | 시스템 | 앱이 쓰지 않음 | – | – |

- 버튼은 **번호가 아니라 키·축 코드로** 찾습니다(`JoystickAndroid.cc`, "EasyGripper layout found" 로그). Android가 보고하는 키 목록에 따라 번호가 바뀌기 때문입니다.
- 기본 배정은 **저장된 버튼 동작이 하나도 없을 때만**, 다이얼 짐벌 축은 **보정 전일 때만** 들어갑니다. 다시 기본값을 받으려면 S95에서 배정을 지우는 대신 앱 데이터의 `Joysticks/<장치 이름>` 그룹을 지워야 합니다(5장).
- **양쪽 스틱 안쪽 아래** 조작에는 앱 기능을 넣지 않습니다(사용자 2026-12-04). 펌웨어(Z01.08 `motors.cpp`, `ARMING_RUDDER 2`)가 처리합니다:
  disarm 상태에서 양쪽 스틱 안쪽 아래(스로틀 아래 + 요 오른쪽 + 롤 왼쪽 + 피치 뒤) **2초 = arm**.
  arm·착륙 상태에서는 disarm(스로틀 아래로 `DISARM_DELAY` 자동 disarm — 회사 기준값 2초로 변경(사용자 2026-12-04, 기존 6),
  착륙 판정 약 1초가 더해짐 — 또는 왼쪽 스틱 아래·바깥 2초). RTL·Land·Auto 착륙은 착륙 판정 직후 펌웨어가 스스로 disarm.
  Guided에서도 스틱 arm(사용자 2026-12-04): 기준값 `GUID_OPTIONS 1`(bit0 AllowArmingFromTX, 기존 0).
- **비상 정지(사용자 2026-12-04, 조종기 시나리오 그림):** 열화상(‖ `BUTTON_5`) + 줌 인(+ `BUTTON_8`)을 **2초 안에 함께 눌러 5초 유지**
  → 강제 disarm(`Vehicle::emergencyStop`, 21196). 키·코드로 묶여 있어 버튼 배정을 바꿔도 남습니다. 누르는 동안 두 키의 원래
  동작은 실행되지 않고(먼저 눌린 줌은 멈춤), 화면 아래에 "비상 정지까지 N초"(S119), 놓으면 "취소됨". 2초보다 늦게 함께 누르면
  조합이 아니라 각자 원래 동작. 로그: "Emergency stop combo started / released before the stop / force disarm".
  앱 화면: Simple 모드 레일의 빨간 "비상 정지" → 3초 누르기(S118), Advanced 모드는 More(S78).
- H·M의 2초 유지 중에 비행 모드가 바뀌면(실패 대응 RTL·LAND 등) 그 누름은 무시합니다.

## 2. 준비

1. **APK**: `JoystickAndroid.cc`는 Android 빌드에서만 컴파일됩니다. Windows 로컬 빌드로는 확인할 수 없습니다.
   **태그 `simple_ui_v1_2026120601`(브랜치 `feature/simple-ui-v1.2`)의 CI APK**를 씁니다(64비트 `QGroundControl64.apk`,
   앱 버전 표시는 V02.00.00BT03 그대로). 이전 태그 `simple_ui_v1_2026120501`에 더해 code-review 3차 조이스틱 수정 3건이 들어 있습니다:
   - #6 M: RTL·Smart RTL·AutoRTL·Land 중에는 2초 이상 눌러야 Position Hold (T13)
   - #12 다이얼: S95 스틱 보정 뒤에도 다이얼 축이 전체 범위를 유지 (T8)
   - #5 비상 정지 조합: EasyGripper로 확인된 장치(내장 컨트롤 또는 EG 시스템 이미지)에서만 켜짐, 앱 시작 로그 `EasyGripper identity` (T19, **T18보다 먼저**)
   그 뒤 코드가 바뀌면 새 태그 빌드(push·태그는 사용자 확인 뒤)를 만들어 이 칸을 고칩니다.
   **SITL 확인 (2026-12-06, Windows 앱 + 가상 Xbox 패드 `aqgc-build/vpad.py`, `joytest.py`, Z01.08.00): 19/19 통과.** T13 (RTL·Smart RTL·AutoRTL·Land에서 M 0.5 s·1.5 s = 그대로, 2.6 s = Position Hold, 누르는 중 LAND로 바뀌면 무시), T12 / T12b (H 짧게 = 그대로, 2.6 s = RTL, 누르는 중 LAND면 LAND 유지). 실제 EasyGripper에서는 버튼 번호·키 코드만 다시 확인합니다.
   - CI APK 패키지는 `org.mavlink.qgroundcontrolbeta`(양산 앱 `org.Agosdyne.alesqgc`와 따로 설치됨).
   - PR 빌드(debug 서명)와 태그 빌드(release 서명)를 바꿔 설치하려면 먼저 삭제해야 합니다.
2. **adb**: `adb devices`에 조종기가 보여야 합니다. Git Bash에서는 장치 경로 앞에 `MSYS_NO_PATHCONV=1`.
   화면 캡처가 검은색이면 잠금 상태입니다: `adb shell dumpsys window | grep isKeyguardShowing`.
3. **안전**: 실기체 시험이 끝나면 FC를 재부팅합니다(현재 회사 펌웨어의 RC failsafe 문제, 비공개 메모 `aqgc-build/reviews/` 참고).
   비행 모드·arm 관련 시험(H, M, 스틱 arm)은 **SITL에 연결하거나 프로펠러를 뗀 기체**로만 합니다.
   실제 기체에 연결된 상태에서 H·M을 누르면 실제로 모드가 바뀝니다.
   **비상 정지 조합(T18)은 실제 기체에서 모터를 바로 끕니다(비행 중이면 추락).** 조이스틱 사용이 꺼져 있거나(보정 전) 다른 버튼
   배정이어도 동작하므로, T18은 SITL에서만 하고 실제 기체로 시험하는 동안 ‖와 +를 함께 누르지 않습니다.
4. **앱 로그 켜기**: 고급 모드 › 분석 도구(S61–S63) › "Developer tools" 스위치 켜기 › App log › 로그 분류
   (S89, `SimpleLogCategories.qml`)에서 `JoystickLog`
   (필요하면 `JoystickValuesLog`, `GimbalLog`)를 켭니다. 기본은 모두 꺼져 있습니다.
5. **기체(또는 SITL) 매개변수**: T16·T18 전에 S60에서 회사 기준값과 같은지 확인합니다.
   `ARMING_RUDDER 2`, `DISARM_DELAY 2`, `GUID_OPTIONS 1`, **`RC_OPTIONS 64`**(없으면 롤·피치가 중앙이 아니라는
   PreArm으로 양쪽 스틱 arm이 거부됨, SITL 기본값은 0).

## 3. adb 명령 모음

| 목적 | 명령 |
|---|---|
| 입력 장치 이름·축 범위·키 목록 | `adb shell dumpsys input` (EasyGripper 장치의 `Motion Ranges`, `KeyLayoutFile`) |
| 원시 입력(키 코드·축 값) 실시간 | `adb shell getevent -lt` (장치를 고르려면 `getevent -lt /dev/input/eventN`) |
| 앱 로그 | `adb logcat -v time -s "Ales QGC Daily"` 또는 `adb logcat -v time \| grep -E "Joystick\|EasyGripper\|Held\|Gimbal"` |
| 로그 파일로 | `adb logcat -v time > eg_YYYYMMDD.log` (끝나면 Ctrl+C) |
| 화면 캡처 | `adb exec-out screencap -p > eg_shot.png` |
| USB 장치 목록(T20) | `adb shell 'for d in /sys/bus/usb/devices/*; do [ -f $d/idVendor ] && echo "$d $(cat $d/idVendor):$(cat $d/idProduct) $(cat $d/product 2>/dev/null)"; done'` |
| 앱 재시작 | `adb shell am force-stop org.mavlink.qgroundcontrolbeta` 후 앱 실행 |
| 앱 설정 파일(디버그 서명만) | `adb shell run-as org.mavlink.qgroundcontrolbeta ls files/.config` — release 서명 APK는 run-as가 거부됩니다. 그때는 S95 화면으로 확인 |

찾을 로그 문구:
- `EasyGripper layout found on <이름> buttons ... dials ...` : 키·축 코드로 버튼·다이얼을 찾음 (없으면 키 하나가 빠진 것: `dumpsys input`으로 확인)
- `EasyGripper default buttons applied` / `EasyGripper default gimbal dials applied` : 기본 배정 적용
- `Held action triggered` (H), `Held action triggered (leave return / landing)` (M), `Held gimbal down triggered` (C3)
- `Held RTL ignored` / `Held Position Hold ignored: mode changed during the hold`
- `[GimbalFlow] gimbalAxisControl pitch .. yaw ..` (다이얼, `GimbalLog`)
- `EasyGripper identity: device <이름> vendor <n> product <n> external <true/false> build <빌드> EG image <true/false> -> emergency stop combo on/off` : 장치 확인 결과 (T19, 한 줄 그대로 6장에 기록)
- `EasyGripper emergency stop combo: buttons <‖> <+>` : 비상 정지 조합 키 등록 (장치 확인이 on일 때만)
- `EasyGripper key layout on a device not identified as EasyGripper: no emergency stop combo` : 장치 확인 off → T18 불가, 바로 알려 주세요
- `EasyGripper dial axis <n> had no calibration range: full range set` : 다이얼 보정 복구 (T8, 예전 보정이 남아 있을 때)
- `Emergency stop combo started` / `Emergency stop combo released before the stop` / `Emergency stop combo: force disarm` (T18)

## 4. 튜닝 항목과 현재 값

| # | 항목 | 현재 값 | 위치 | 확인 방법 |
|---|---|---|---|---|
| T1 | 키 코드 확인 | 1장 표 | `JoystickAndroid.cc` 레이아웃 | `getevent -lt`로 키마다 코드 확인, 로그의 버튼 번호 기록 |
| T2 | 스틱 보정 (중앙·끝·방향, Mode 2) | 사용자 보정 | S95 보정 시트 (`SimpleGamepad.qml`, JoystickConfigController) | S95 실시간 막대가 손 방향과 같은지, 놓으면 0인지 |
| T3 | 스틱 데드밴드 | 꺼짐 (`Deadband` false) | S95 / 설정 `Joysticks/<이름>/Deadband` | 손을 뗐을 때 `JoystickValuesLog`의 roll·pitch·yaw가 0인지 |
| T4 | 스틱 지수(expo) | 0 (`Exponential`) | S95 | 가운데 근처 감도 |
| T5 | 스로틀 모드 | 기본 `ThrottleModeDownZero`(S95 "아래 끝 = 스로틀 0": 스틱 중앙 = 50 % = 호버링)를 그대로 쓰세요. EG 왼쪽 스틱처럼 가운데로 돌아오는 스틱에 맞는 모드입니다. **"중앙 = 스로틀 0"(`ThrottleModeCenterZero`)은 쓰지 마세요**: ArduCopter에서는 스틱 중앙이 스로틀 0이라 손을 떼면 하강합니다(2026-12-06 수정 전 S95는 이 모드를 "중앙 = 호버"로 잘못 표시) | S95 | 스틱을 놓았을 때 고도 유지되는지(SITL, PosHold) |
| T6 | 축 전송 주기 | 25 Hz (`_defaultAxisFrequencyHz`) | `Joystick.cc:109` | 보통 그대로 |
| T7 | 버튼 반복 주기 | 5 Hz (`_defaultButtonFrequencyHz`) | `Joystick.cc:110` | 줌 연속 동작 반응 |
| T8 | 다이얼 방향 (짐벌 상하·좌우) | 보정 값 | S95 보정 / 축 reverse | 다이얼을 위로 = 짐벌 위로? (AVIATOR와 같게). **S95 스틱 보정 뒤에도** 다이얼을 놓으면 짐벌이 멈추는지(round-3 #12, b35742da1: 보정이 다이얼을 0으로 저장하던 문제, 로그 `EasyGripper dial axis … full range set`) |
| T9 | 다이얼 속도 | `CameraSlideSpeed` (deg/s, gimbalControllerSettings) × 다이얼 편향 | `GimbalController::gimbalAxisControl` | 끝까지 돌렸을 때 초당 각도. Gremsy·NextVision은 앱 설정 `simpleGimbalSpeed`(느림·보통·빠름 = 35/70/105 deg/s, 200/400/500) |
| T10 | 다이얼 가운데 떨림 | 다이얼 판정 on 0.12 / off 0.06, 움직임 0.006, 유지 120 ms | `Joystick.h:365–369` | 손을 뗐을 때 짐벌이 혼자 움직이지 않는지 |
| T11 | 스틱→가상 버튼 문턱 | on 0.65 / off 0.45 | `Joystick.h:363–364` | 축을 버튼으로 쓸 때만 |
| T12 | H 유지 시간 | 2000 ms | `_apmRtlHoldMs` | 1.5 s = 무반응, 2 s 이상 = RTL / RTL 중 복귀 |
| T12b | H 유지 중 모드 변경 | 무시 | `Joystick.cc` RTL hold 블록 (round-2 #13) | **SITL**: H를 누르고 있는 동안 failsafe LAND(배터리·링크)가 걸리면 RTL로 바뀌지 않음, 로그 `Held RTL ignored` |
| T13 | M 유지 시간 (모든 모드) | 2000 ms (H와 같은 상수) | `_apmRtlHoldMs`, `JoystickHelpers::heldModeActionFires` (round-5 #3, 사용자 2026-12-06; 이전 round-3 #6은 귀환·착륙 중에만) | 어느 모드에서든 짧게 = 무반응, 2 s = 전환(Position Hold → Guided, 그 밖 → Position Hold). 미션 마지막 RTL 구간(Auto)도 같음. 누르는 중 모드가 바뀌면 무시 |
| T14 | C3 유지 시간 | 3000 ms | `_gimbalDownHoldMs` | 3 s 전 뗌 = 정면, 3 s = 수직 아래, 한 번만 |
| T15 | 줌 연속 | 누르는 동안 | Continuous Zoom In/Out | 떼면 바로 멈추는지 |
| T16 | 스틱 arm·disarm (펌웨어) | `ARMING_RUDDER 2`, arm 2 s, `DISARM_DELAY` 2 (기준값, 기체에 반영 필요), `GUID_OPTIONS` 1 | FC `motors.cpp` | **SITL 또는 프로펠러 없이**: EG 양쪽 스틱 안쪽 아래(MANUAL_CONTROL 경유) 2초 → arm, 그대로 두면 착륙 상태에서 몇 초 뒤 disarm. 각 축이 ±4000(끝의 80 %) 넘는지 = 스틱 보정(T2) 확인 |
| T17 | 앱 재시작 후 유지 | – | QSettings `Joysticks/<이름>` | 재시작 뒤 배정·보정이 그대로인지 |
| T19 | EasyGripper 장치 확인 | 내장 컨트롤(`isExternal` false) 또는 EG 시스템 이미지 | `JoystickAndroid.cc` (round-3 #5, b0529c191) | 앱 시작 로그 `EasyGripper identity: device … vendor … product … external … build … -> emergency stop combo on` 한 줄을 그대로 기록. **off이면 T18이 동작하지 않음**: 결과를 바로 알려 주세요(장치 이름·VID/PID로 판정을 바꿈) |
| T20 | 드론 연결 장치 확인 (round-3 #14 서명 키 페어링) | 읽기만, 바꾸는 값 없음 | `custom/src/LinkSecurity.cc` `pairBlock()` | 드론과 연결된 상태에서 (a) 설정 › 연결(S22)에 보이는 드론 링크 종류(USB/시리얼·UDP·TCP)와 포트 이름(화면에 없으면 "없음"), (b) 왼쪽 "USB 장치 목록" 명령 결과 전체, (c) 분석 › 개발자 도구 켜기 → MAVLink 검사기(S62)에서 `AUTOPILOT_VERSION`의 `vendor_id`, `product_id`, `board_version`, `flight_sw_version`. **`uid`·`uid2`는 기체 고유값이라 이 문서(공개 저장소)에 적지 말고 개발 담당에게 따로 전달**. 목적: 서명 키를 FC에 직접 꽂은 USB에서만 보내고, 무선 장치(시리얼로 붙은 무선 모듈)로는 보내지 않도록 FC의 USB VID/PID와 맞춰 보는 규칙을 정함 |
| T18 | 비상 정지 조합 (‖ + 줌 인) | 2 s 안에 함께, 5 s 유지 | `_eStopComboPressWindowMs` / `_eStopComboHoldMs` (`Joystick.h:379–380`) | **SITL에서만**, arm 상태로: (a) ‖와 +를 함께 5 s → 화면 "비상 정지까지 5…1초" 뒤 disarm (비행 중이면 추락). (b) 4 s에 놓기 → "비상 정지 취소됨", 열화상·줌 변화 없음. (c) + 먼저 누르고 1 s 안에 ‖ → 조합, 줌은 바로 멈춤. (d) 줌 3 s 뒤 ‖ → 조합 아님(줌 + 열화상). (e) ‖ 짧게 → 뗄 때 열화상 전환. (f) ‖ 길게(5 s 이상) 혼자 → 뗄 때 한 번만 전환 |

값을 바꿀 때:
- 상수(`Joystick.h`의 `constexpr`)는 코드 수정 → Core 커밋(두 모드 공통, 작게) → Android 태그 빌드로 확인.
- S95에서 바꾸는 값(보정·데드밴드·expo·스로틀 모드·버튼 배정)은 코드 수정 없이 조종기에서 바로 바꿉니다. 정한 값을 **기본값으로** 넣으려면 `_applyEasyGripperDefaults`에 추가합니다(저장된 값이 없을 때만 적용되는 규칙 유지).
- 화면이 바뀌면 Figma 먼저(S95, `AQGC-simpler`).

## 5. 기본 배정을 다시 받기 (시험용)

기본 배정은 저장값이 없을 때만 들어가므로, 다시 시험하려면:
- 디버그 서명 APK: `adb shell run-as <패키지> ...`로 설정 파일의 `[Joysticks]` 안 해당 장치 그룹을 지움, 또는
- 앱 데이터 삭제: `adb shell pm clear <패키지>` (**모든 앱 설정·키·지도 캐시가 지워짐** — 시험 장비에서만, 사용자 확인 후).

## 6. 결과 기록

| # | 날짜 | APK(커밋/태그) | 결과 | 측정값·메모 | 후속 |
|---|---|---|---|---|---|
| T1 | 2026-12-07 | CI Daily APK ¹ | ⚠️ 부분 합격 | 앱 화면 버튼 번호(로그 번호 + 1): **Picture = 14, Record(동영상) = 15**, ‖ = 3, H = 4, M = 5, C2 = 6, C1 = 7, C3 = 8. 다이얼 = 축 3 / 0, 스틱 = 축 1·2·4·5. 로그(0부터 셈) `EasyGripper layout found … buttons 13 14 2 3 4 6 5 7 dials 3 0`. **Picture·Record 바인딩이 반대**: 실제 Picture 버튼 = `KEYCODE_SYSRQ`(화면 14)인데 녹화(`Toggle Recording Video`)가, 실제 Record 버튼 = `KEYCODE_MEDIA_RECORD`(화면 15)인데 사진(`Trigger Camera`)이 배정됨(1장 표와 코드가 keymap PDF의 이름을 바꿔 적음). **Record(화면 15)는 앱에 오지 않음**: ROM이 `KEYCODE_MEDIA_RECORD`를 양산 패키지 `org.Agosdyne.alesqgc`에만 넘기고, 다른 앱에서는 시스템 "화면 녹화" 창을 띄움. `KEYCODE_BUTTON_14`가 부팅 뒤 계속 눌린 상태로 보고됨(앱 배정 없음). 원시 값 범위 548–3548 / 4095(약 ±73 %). 1장에 없는 축 없음 | 배포 APK는 양산 패키지 이름과 회사 키로 서명 (Tuleap #41000). 기본 배정 SYSRQ = 사진, MEDIA_RECORD = 녹화로 바로잡기(코드, 1장 표). BUTTON_14 확인 (하드웨어 담당) |
| T2 | 2026-12-07 | 〃 | ✅ | 네 축 모두 손 방향과 같고 끝값 ±1(pitch 아래는 0.99). 다른 축으로 새는 값 0.01 이하. 왼쪽 스틱은 스프링으로 가운데 복귀(스로틀 0.49–0.50). 로그의 pitch는 부호가 반대(위 = −1, 앞으로 전송) | – |
| T3 | 2026-12-07 | 〃 | ✅ | 손 뗀 35 s(837개): roll 0, pitch +0.004 고정, yaw +0.0065(폭 0.012), throttle 0.4959(폭 0.006). 떨림 없음 | 데드밴드 꺼짐 유지 |
| T4 | 2026-12-07 | 〃 | ✅ | SITL Position Hold에서 가운데 근처 감도 적당(조종자 판단) | expo 0 유지 |
| T5 | 2026-12-07 | 〃 | ✅ | SITL Position Hold, 스틱 놓음 15 s: 고도 30.0 m 유지, 수직 속도 0, 방향 172° 유지, throttle 0.4956 고정. T16 중 05:34:55에 설정이 저장되며 스로틀 모드가 0(가운데 = 0)으로 바뀌었다가 05:35:47에 1로 돌아옴(원인 미확인). 모드 0에서는 arm 2 s 뒤 자동 disarm | `ThrottleModeDownZero` 유지. 모드가 바뀐 원인 확인(S95 조작인지) |
| T8 | 2026-12-07 | 〃 | ✅ (버튼 배정) | Aquila 실기체 + R3(시동 꺼짐). 다이얼이 켜는 가상 버튼 화면 16·17·22·23(로그 15·16·21·22)에 S95에서 Gimbal Right / Left / Up / Down을 배정해 시험. 다이얼 방향대로 짐벌이 움직이고 놓으면 바로 멈춤(눈으로 확인). 앱: 누름·뗌 50쌍이 모두 짝 맞음. 경로: 버튼 → 카메라 관리자 → R3 제어(`CodevCameraControl`)가 누르는 동안 RC 1500 ± 300, 떼면 1500(정지) 전송. 로그의 `active gimbal is nullptr`는 같은 신호를 받는 일반 짐벌 기능(GimbalController)이 R3를 모르는 것이라 동작과 무관. 다이얼 **축**(AXIS_Z / AXIS_RZ)은 배정 없음(값 0) → 축 경로는 미시험 | 다이얼 기본 배정을 축 대신 가상 버튼 16·17·22·23 = Gimbal Right / Left / Up / Down으로 (코드, 5장 4번) |
| T9 | 2026-12-07 | 〃 | ✅ | 속도는 R3 카메라 설정 Gimbal Speed에 따라 바뀜(조종자 확인). 다이얼을 빨리·천천히 돌리는 것과는 관계없음: 앱은 누르는 동안 RC 1500 ± 300(고정)만 보내고, 실제 속도는 R3 카메라 설정 Gimbal Speed(`GB_SPEED` 1–100, 기본 50)가 정함. 앱 설정 Payloads › 짐벌 속도(`simpleGimbalSpeed`)는 Gremsy·NextVision 경로에만 쓰임. 각속도(deg/s)는 재지 않음 | AVIATOR와 속도 비교가 필요하면 측정 |
| T10 | 2026-12-07 | 〃 | ✅ | 다이얼에서 손을 뗀 뒤 짐벌이 흐르지 않음(눈으로 확인). 뗄 때 1500(정지) 전송 | – |
| T12 | 2026-12-07 | 〃 | ✅ | 2 s 이상 = RTL, 짧게 = 무반응, RTL 중 2 s = 복귀(2회 반복). 복귀 모드는 FLTMODE_CH 값을 따름: SITL은 ch5 = 1800 → FLTMODE6 = Stabilize(SITL 값). 회사 기준값은 FLTMODE6 = 16(Position Hold) | SITL FLTMODE를 기준값으로. 기준값도 FLTMODE1·2·3·5 = 0(Stabilize)이라 모드 스위치가 없는 EG에서 비행 중 Stabilize로 돌아갈 수 있음 → "RTL 복귀는 Position Hold 고정" 여부 결정 필요 |
| T12b | 2026-12-07 | 〃 | ✅ | SITL, Position Hold 공중. H를 누르고(06:29:50.7) 약 1 s 뒤 화면에서 Land → 2 s 시점(06:29:52.7)에 `Held RTL ignored: mode changed during the hold 3`, H를 5.6 s 누르고 떼도 RTL로 바뀌지 않고 Land 유지. 화면 모드 변경으로 failsafe LAND를 대신함(앱은 누른 순간과 2 s 시점의 모드만 비교하므로 같은 코드 경로). 비교: 모드 변화 없이 H 2 s → RTL 정상 | 실제 배터리·링크 failsafe로는 미확인 |
| T13 | 2026-12-07 | 〃 | ✅ | 짧게 = 모든 모드에서 무반응(RTL 중 17회 포함). 2 s 유지 = 손을 떼기 전에 전환. Position Hold → Guided, Guided → Position Hold, RTL → Position Hold. 결과 모드는 앱 로그에 남지 않아 화면 확인 | – |
| T14 | 2026-12-07 | 〃 | ✅ | Aquila + R3. 짧게(10회) → 뗄 때 `Short gimbal button: centre`, 짐벌이 정면으로(눈). 3 s 유지(2회) → `Held gimbal down triggered` 한 번씩, 수직 아래(눈), 뗀 뒤 정면 명령 없음. 짐벌이 매번 `DO_MOUNT_CONTROL`(205) ACK result 0. 누른 시각은 로그에 없어 3 s는 앱 타이머 기준 | – |
| T15 | 2026-12-07 | 〃 | ✅ | Aquila + R3. C2 / C1 길게(1.6–2.0 s) 각 2회 이상과 짧게 여러 번: 누름·뗌 짝 맞음, 누르는 동안 계속 줌, 떼면 멈춤(눈). R3 줌은 0.15 s마다 한 단계(최대 2단계 처리 중) | – |
| T16 | 2026-12-07 | 〃 | ✅ | SITL(ARMING_CHECK 0, GUID_OPTIONS 1). 안쪽 아래 2 s = arm (Position Hold, Guided). 축을 거의 끝까지 밀어야 함: 롤 −0.7~−0.8로는 9 s 유지해도 arm 안 됨, −1이면 2 s. Land 모드에서는 FC가 "LAND mode not armable"로 거부. 착륙 후 스로틀 아래 → 약 3 s 뒤 disarm(Position Hold). Guided에서는 스로틀 아래 9 s에도 disarm 안 됨. 왼쪽 스틱 왼쪽 아래 → disarm(자동 disarm과 시간으로 구분 안 됨). 왼쪽 아래 구석은 왼쪽부터 밀어야 요 −1까지 감(아래부터 밀면 −0.35). **시동 꺼진 상태에서 양쪽 스틱 바깥쪽 아래 → FC "Locate Copter alarm"** | 사용 안내: 스틱을 끝까지, 구석은 옆부터. "Locate Copter alarm" 동작은 펌웨어 쪽에 확인. RC_OPTIONS PreArm은 회사 기준 ARMING_CHECK로 다시 확인 |
| T17 | 2026-12-07 | 〃 | ✅ | adb로 앱 재시작 전후 비교: 보정·txmode 2·스로틀 모드 1·축 6개 범위/중앙/반전·버튼 8개 배정이 모두 같음. 재연결 뒤 조이스틱 자동 켜짐 | – |
| T18 | 2026-12-07 | 〃 | ✅ | SITL, arm 상태. (a) 함께 유지 → 정확히 5.0 s에 `force disarm`, 카운트다운 표시. (b) 5 s 전에 놓기 → 취소, 열화상·줌 없음. (c) + 뒤 0.45–1.2 s에 ‖ → 조합, 줌 멈춤. (d) + 3 s 뒤 ‖ → 조합 아님, 줌 계속, 뗄 때 열화상(2회). (e) ‖ 짧게 → 뗄 때 열화상 1번(4회). (f) ‖ 길게 → 뗄 때 1번 | – |
| T19 | 2026-12-07 | 〃 | ✅ | `EasyGripper identity: device "STMicroelectronics ARGOSDYNE DR-1000" vendor 1155 product 4176 external true build "EG01.12.01-CE test-keys" EG image true -> emergency stop combo on`. 조합 버튼 = 화면 3·6 (로그 2·5). 재시작 뒤에도 같음 | – |
| T20 | | | 미시험 | 실제 드론 연결 필요 | – |

¹ `org.mavlink.qgroundcontrolbeta` ("Ales QGC Daily"), 2026-12-07 04:10 설치. 태그는 설치한 분이 기록해 주세요.
시험 환경: EasyGripper 이미지 EG01.12.01-CE, 회사 펌웨어 SITL. SITL 매개변수는 회사 기준값과 다름(ARMING_CHECK 0, FLTMODE6 = 0).

T6·T7·T11은 바꿀 이유가 생길 때만 기록합니다.

## 7. 남은 질문

- 위 다이얼이 실제로 "다이얼(휠)"인지 "패달" 같은 다른 조작부도 있는지: `dumpsys input`의 축 목록으로 확인(1장에 없는 축이 있으면 이 표에 추가).
- 짐벌 방향과 속도는 AVIATOR와 같게(배정표). AVIATOR 값과 나란히 비교할 것.
- M을 여러 버튼에 배정하는 경우(다중 버튼)는 지원하지 않음 — EasyGripper는 M 하나.

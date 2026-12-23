# 작업 인계 (handoff) — AQGC Simple UI

다른 PC에서 이어서 작업하기 위한 현황 정리입니다. **2026-12-12 기준**입니다(최신 상태는 맨 끝 "2026-12-11 evening" 절, 그 앞은 3장 0-0 → 0-a)(2장 맨 위가 최신 세션).
작업 규칙과 결정 사항의 원본은 `CLAUDE.md`, 고급 모드 개편 기록은 `custom/docs/TASK-advanced-mode-redesign.md`,
화면별 파일 목록은 `custom/res/Simple/README.md`입니다. 이 문서는 그 위에 "지금 어디까지 왔고 무엇이 남았는지"만 적습니다.

> 이 저장소는 **공개(public)** 입니다. 이 문서와 커밋에 개인 정보(이메일, 개인 폴더 경로 등)를 넣지 마세요.

## 1. 저장소 · 브랜치 · PR

| 항목 | 상태 |
|---|---|
| 기준 브랜치 (2026-11-29) | **`feature/aqgc-simple-v1`** = `c2039da6b` + 이 문서. PR #324(`support_multi_lang`)는 **rebase로 병합됨**(MERGED). **V02.00.00BT02** = 태그 `simple_ui_v1_2026112901`(`c2039da6b`), CI 성공 |
| 작업 브랜치 (2026-11-29, 병합 전) | **`fix/eg-storage-settings`** (`b2a634885`, #26536·#26657) · **`fix/eg-qgc-bugs`** (`5ae9d4c96`, #26535·#9225·#9614·#7767·#7769·#22893·#25426). 둘 다 `c2039da6b`에서 분기, 원격에 push됨, PR·빌드 아직 없음 |
| 빌드 | feature 브랜치 push는 CI가 돌지 않음(워크플로 branch 조건). 빌드는 태그 `simple_ui_*`로 만듭니다(Daily, GitHub Release 없음). PR base 이름에 "/"가 있으면 PR CI도 돌지 않음 |
| 이전 브랜치 | `support_multi_lang`(병합됨, 보관), 로컬 전용 `backup/feature-local-20261129`(옛 #28594/#28595 사본, 내용 동일) |
| PR | **#311** → `Argos_Stable4.4`, **draft**. 병합하지 않습니다(사용자 지시) |
| CI | `de4606db9` 기준 Windows Release, Android 32/64-bit Release **성공**(그 뒤 커밋은 PR #311 Actions에서 확인). "Deploy Docs"는 매번 실패하는 기존 문제(옛 upload-artifact v3) |
| 기반 브랜치 동기화 | 2026-11-18 `Argos_Stable4.4`의 #308–#310, #314, #315를 병합(`c17723f3c`). 충돌은 `PhotoVideoControl.qml` 1개 — 클래식 UI 삭제로 없앤 파일이라 삭제 유지 |
| #316 (2026-11-19) | SD 카드 없을 때 촬영·녹화 시작 거부(`CodevCameraControl.cc`)만 cherry-pick(`13502145f`). Simple 카메라 레일에 SD 상태 표시(`0d908aa8a`, Figma 99 Components "ui/CameraRail · state: No SD card") |
| 2026-11-19 병합 | `Argos_Stable4.4`의 #312, #317–#320 병합. 충돌 9개: 지운 클래식 파일(Elistair 패널·설정, LiDAR 패널·표시기·연결 페이지, `FlyViewOverlay.qml`)은 삭제 유지, `custom.qrc`·`FlyView.qml`·`MainRootWindow.qml`은 우리 쪽 유지 |
| LiDAR 2단계 (2026-11-19) | #318/#319 감시자 4개를 `MainRootWindow`에서 로드, Simple 화면 연결(Figma S102 경고·위험, S103 무응답, S17/S51/S53 노트). SITL + 가짜 LiDAR(`aqgc-build/fakelidar.py`)로 시작 거부, 경고, 위험, 배너에서 정지, 무응답·복구, S53 자동, 임무 자동 시작·정지, 궤적 확인 |

지켜야 할 것:
- **`Argos_Stable4.4`에 push 금지, PR #311 병합 금지.**
- push할 때마다 CI(Windows, Android)를 확인하고 PR #311 설명(커밋 표)을 갱신합니다.
- 커밋은 주제별로 작게, `git -c user.name=Claude -c user.email=noreply@anthropic.com commit` 형식을 써 왔습니다
  (이 PC에 git 사용자 정보가 없음). 메시지 끝에 `Co-Authored-By: Claude ...` 줄.
- 화면 변경은 **Figma 먼저**(파일 `AQGC-simpler`, key `p7d3GuBZaJNSj8zpBUlaSj`, 페이지 `01 Screens`, 현재 S01–S103), 그다음 코드.
- 새 QML 파일은 `custom/custom.qrc`(prefix `/simple`)와 `custom/res/Simple/qmldir` 두 곳에 등록.
- 빌드가 실제로 쓰는 qrc는 **`custom/qgroundcontrol.qrc`**(손으로 고친 파일). `custom/updateqrc.py`로 다시 만들지 마세요.

## 2-v12. 2026-12-03 세션: Figma v1.2 디자인 적용 (`feature/simple-ui-v1.2`)

- 2026-11-29 이후 `fix/eg-storage-settings`, `fix/eg-qgc-bugs`를 병합(`e5b3c6ba1`, `341f8ca28`)하고, 그 위에 브랜치 `feature/simple-ui-v1.2`를 만들어 Figma `v1.2`(S01–S117)·`v1.2 Design System`·`Prototype · v1.2`를 적용.
- 1단계 `8975bb3f5`: 색 토큰·공통 컴포넌트 규칙. 2단계 `9a2f53eda`·`8eb02fd25`: 비행 화면 골격(상태 줄, 왼쪽 탐색 레일, HUD, 오른쪽 카메라 패널, PiP 448 × 252).
  3단계 `16cfbc693`: 시트·계획 선택·이륙 전 점검·이륙·선택 버튼·저장된 미션. `37a3831e7`(core, Simple 모드만): 위성 지도 28 % 어둡게, 홈 보라색.
- 사용자 결정(2026-12-03): 뒤로 = 최근에 연 것부터 닫기, 이륙 버튼은 준비됐을 때만 초록, 드론 이름 = AQUILA-3F(ArduPilot 멀티콥터), 카메라 패널 블러 없음. 자세한 내용은 `CLAUDE.md`의 "Fly screen layout".
- SITL(Z01.08.00)에서 확인: 지상 → 이륙 → 비행 → 착륙, S02·S03·S07(간편·고급)·S24·S28·S58. 정적 검사 실패 0.
- 사용자 결정(2026-12-03): 한국어 용어는 **미션**으로 통일(번역 파일의 임무 전부 교체). 간편 모드 S28에 **저속(Slow, 모드 30)** 추가(Figma S28b 631:7632, SITL에서 모드 전환 확인).
- push 후 태그 `simple_ui_v1_2026120301`(c5e4c2d07) CI Windows·Android 성공.
- 지도 제공자(사용자 2026-12-03): 간편 모드 Google · Bing · VWorld, 고급 모드는 엔진의 모든 제공자(Mapbox·Custom URL 입력 포함). Esri는 엔진에서 꺼져 있어(Argos_Stable4.4도 동일) 목록에서 뺌. VWorld 키는 S46에서 입력(SecureStore). PR #330 내용은 이미 브랜치에 있음(병합 안 함). 실제 VWorld 키로는 미확인.
- **EasyGripper 버튼 배정표**(2026-12-03, 사용자 제공 `EasyGripper button mapping.pdf`: 저장소 맨 위, git 미추적 — 공개 저장소라 커밋 금지):
  위 다이얼 왼쪽 = 짐벌 상하, 오른쪽 = 짐벌 좌우(AVIATOR와 똑같이), 비디오 = 녹화, 사진 = 촬영, II = 열화상 켜기/끄기(필수),
  H = RTH, M = 수동/자동(수동으로 바꾸면 멈춰서 호버링, 수동에서 M = 화면에 미션 재시작 버튼), C1 = 줌 아웃, C2 = 줌 인,
  C3 = 짐벌 정면(짧게) / 수직 아래 -90°(길게), 양쪽 스틱 가운데 아래 = 비상 착륙.
  - 사용자 결정(2026-12-03): **H 짧게 = 반응 없음, 2초 이상 누르면 RTH.** RTH 중 끝내기도 **2초 이상 누를 때만**(A안).
    구현 `1367bf85d`(Core, `Joystick::_apmRtlHoldMs`, ArduPilot RTL 배정 버튼만, 두 모드 공통; 여러 버튼 배정이면 모두 2초 누른 뒤 한 번).
    게임패드가 없어 PC에서 미시험: EG 실기·SITL에서 확인 필요. 누르는 동안 안내(화면·소리)는 없음 — 넣으려면 Figma 먼저.
  - 키 코드(2026-12-04 `EasyGripper_keymap.pdf`, git 미추적)와 사용자 결정(M = Position Hold ↔ Guided, C3 3초 = 수직 아래)으로
    기본 배정 구현(2026-12-04, CLAUDE.md #9570 참고). 버튼 번호가 아니라 키·축 코드로 찾음. EG 실기 미확인.
  - 사용자 결정(2026-12-04, #9570): **양쪽 스틱 안쪽 아래 = 펌웨어 스틱 arm(ARMING_RUDDER 2)만, 앱은 비상 착륙·정지를 추가하지 않음.**
    Argos_Stable4.4에도 스틱 조합 기능 없음(비상 정지는 AVIATOR RC7+RC15 5초, RC8 스위치, 조이스틱 버튼뿐).
- 남은 것: 나머지 v1.2 화면(설정 세부, 배너 등)은 화면별로 비교하며 이어서 진행.

## 2. 2026-11-29 세션에서 한 일

- **밤샘 SITL 시험**(11-28 23:56–06:38, 회사 펌웨어 Z01.08.00): 앱 종료 0회, 무작위 입력 9,800회, 링크 끊김 5회 모두 자동 재연결.
  비행 시나리오는 시험 스크립트 결함 2개(배터리 failsafe가 재부팅 전까지 유지, 재연결 후 데이터 스트림 미요청)로 유효 88회. 결과 `aqgc-build/runs/night_20261129/`.
- **메모리 증가 원인**(계측 빌드로 단계별·화면별 측정): `QGCFileDialog`가 화면마다 Qt 파일 대화상자(Controls 1 QML)를 만들고,
  Controls 1이 스타일 컴포넌트를 전역 Settings에 매달아 해제 안 됨 → 처음 열 때 만들도록 수정(`ec8a36a23`). 남은 것: 면적 매핑 화면의
  `QGCMapPolygonVisuals` Controls 1 메뉴(방문당 객체 약 8개), 지도 타일 메모리 캐시(상한 128 MB, 정상).
- **PR #324 rebase 병합**, 앱 버전 표시 **V02.00.00BT02**(`QGroundControlQmlGlobal.cc` 고정 문자열, `4e2d96a51`).
- **code-review high**(BT01 `0c3e09c37`..`4e2d96a51`): **Pass**(비행 안전 important 0). important 2(탭 조준 각도, 대기 중 줌 1배 오보고)·nit 3 수정
  (`edf5679a4`, `9f26ff856`, `db400f04a`, `c2039da6b`), 커밋 규칙 nit 2는 병합된 이력이라 미수정.
- **Tuleap**: Image Release **#37569 V02.00.00BT02**(SW Milestone #28591 하위, BT01 #28597 `superseded`, Bug 20건 `fixed_in`;
  기존 V01.30.00BT03 #37279 연결은 유지 — 사용자 결정). 첨부: 리뷰 결과·릴리스 노트. 바이너리·SHA256SUMS는 `aqgc-build/builds/simple_ui_v1_2026112901/`.
- **EasyGripper Bug 44건 대조**(앱 25 / 조종기 OS·HW 19). 결정: **#9570 제외**(EG 버튼 번호·매핑표 필요),
  **#9225 = 지상에서 자동 PosHold**. 조종기 시계 #37044 = OS 문제(재부팅 후 빌드 날짜로 돌아감, 네트워크 시간 전까지; 앱 무관).
- **#26657 로그 분석**: 저장공간 100%에서 시작 직후 `QQmlThread` SIGSEGV 5회 연속(Android는 QML을 실행 중 컴파일·디스크 캐시).
- `fix/eg-storage-settings`: 설정 파일 백업·복구(`.ini.bak`), QSettings 오류 로그, 저장공간 200 MB 미만이면 Android QML 디스크 캐시 끔·비행 로그 시작 안 함,
  조이스틱 백업 원자적 저장, Simple 저장공간 경고 배너(Figma **S114**)·설정 복구 알림. Windows에서 빈 ini 복구 확인.
- `fix/eg-qgc-bugs`: 비상정지 해제(#321에서 가져옴), 위치는 autopilot에서만·궤적 튀는 값 무시, 예상 시간에 WPNAV 속도, TTS 재생성,
  비상정지 알림, Stabilize→PosHold(SITL 확인), Android `adjustPan`·키보드 중 시트 유지. Figma S02·S78 노트.
- SITL 도구 `sitl.py` 수정: 앱의 GCS heartbeat를 드론으로 잡아 **ArduPlane 모드 번호**를 보내던 문제(RTL→Drift, GUIDED→AUTOTUNE).

## 2-d. 2026-11-28 세션에서 한 일 (`support_multi_lang`)

- **번체 중국어(대만) zh_TW** 추가(값 10000, Noto Sans TC 부분 글꼴, 대만 드론 용어). Simple 언어 모두 릴리스 언어.
- **Tuleap alesQGC 열린 Bug 121건 코드 대조**(수정됨 38, 남음 17, 삭제된 화면 40, 코드 아님 5, 장비 확인 20).
- **Bug 수정**(사용자가 정한 순서, 커밋 메시지에 `bug #번호`):
  #28594·#28595(코드 리뷰 지적), #8501(미션 시작 오류 팝업), #36993(Go here 보낼 때 재검사), #8378(거부된 비행 모드, Slow 임시 표시),
  #9428(SD 카드 선택 포맷), #27851(Leo 수정 cherry-pick), #17595(요 축 없는 짐벌 정렬 시 기체 회전, SITL 재현),
  #28119(Android USB 권한 null), #22471·#22472(오프라인 지도 취소·삭제), #25427(서베이 짐벌 -90°, GIMBAL_MANAGER 항목),
  #9422(녹화 중 남은 용량), #22586(계획 화면 단위), #36952·#36953(설정 목록·내 구역 스크롤),
  #36983·#36984·#36986(Go here 도착음, 사유 전부, 조치 안내), #36763(게임패드 기체는 Radio 대신 Joystick, A안).
  정리: Joystick.cc 임시 진단 로그 삭제, qrc 중복 2줄 삭제.
- **Figma**: 각 수정의 UX 노트, 새 상태 그림 "S35 state · Go here refused".
- **SITL 펌웨어**를 회사 `main` **Z01.08.00**(`~/APM-Z01.08`)으로 바꿈. 짐벌 시험 도구 `mountsetup.py`, `mounttest.py`, `run17595.sh` 등.
- **R3 = `MNT1_TYPE 6`**(사용자 결정). FC가 R3를 짐벌로 찾는지 실기 확인 필요(CLAUDE.md 메모: heartbeat 조건, FC 덮어쓰기).
- **Tuleap**: 위 Bug에 Resolved 7항목 코멘트(한/영). In Progress였던 #8378·#9428·#9422·#28119·#27851 → **In QA**.
  New였던 나머지는 **New 유지**: Bugs tracker workflow의 New → In Progress 전환에 "Close Date 필수" 조건이 있어 개발자가 바꿀 수 없음
  (tracker 관리자 확인 필요).
- 시험: Qt Quick 시험 203개 통과, 정적 검사 실패 0. 밤샘 SITL 시험(기본·부하·비정상·무작위) 결과는 `aqgc-build/runs/` 참고.

## 2-c. 2026-11-21 세션에서 한 일

- **SITL 시험 → Bug 21건 수정** (#28551–#28564, #28581, #28582, #28585–#28589): 모두 In QA, SITL 재시험 PASS.
  시험 결과서 AGD-TRP-ALQGC-400 R00(Word, 사내 보관).
- **code-review high 12회**(범위 47a0985b3..4251bf27d): 1–11차 important 모두 수정, 12차 **Pass**.
  Pass 기준(사용자 결정): 비행 안전에 영향을 주는 important 0건. 남은 표시 지적은 Bug #28594, #28595(Low, BT02).
  6차에서 재부팅 배너의 "임무 보기" 동작은 뺌(기체 임무는 비행 화면 지도에 이미 보임).
- **코어 추가**(규칙 2 예외 승인): `Vehicle.defaultComponentId`(NOTIFY), `Vehicle.fenceStatusBreached()` — 읽기 전용, 동작 변화 없음.
- **회사 기준 파라미터 FENCE_ENABLE = 1**(EU 기본값, 사용자 결정): S60 비교와 S39 거리 차단이 펜스 켜짐 기준.
- **BT01 = 태그 `simple_ui_v1_2026112102`**(0c3e09c37), CI Windows·Android 성공. Tuleap Image Release **#28597 V02.00.00BT01**
  (SW Milestone #28591 하위, superseded #27469, delivers Story 8건, Bug 21건 fixed_in) → **In Verification(QA 제출)**.
  첨부: 코드 리뷰 결과, 릴리스 노트(md), SHA256SUMS. 바이너리는 사내 빌드 폴더 `builds/simple_ui_v1_2026112102`.
  같은 날 먼저 만든 태그 `simple_ui_v1_2026112101`은 리뷰 수정 전 빌드라 쓰지 않음.
- **Tuleap**: #28591 연결 Feature → Testing, Story ST-01–12 → Review(#20603 다국어는 미구현이라 New 유지).
  Launch #28590 / SW Milestone #28591(AQGC V02.00.00) 배정 정리.
- **Figma** UX 노트 추가(S05 귀환 원인·재부팅 배너, S10 좁은 배너, S60 FENCE_ENABLE, S91 좁은 카드, S102 경고 대기열);
  늘어난 노트 아래 행을 내려 겹침 없앰.
- **문서**: SW 개발계획서 초안(Word, PiDS–G4 일정안·역할·시험·리스크·결정 사항), CLAUDE.md에 Pass 기준·코어 예외 기록.
- 시험: Qt Quick 시험 165개 통과, 정적 검사 실패 0, 앱 시작 시 QML 경고 0.

## 2-b. 2026-11-20 세션에서 한 일

| 커밋 | Figma | 내용 |
|---|---|---|
| `29b880d72` | S54 | 설정 › 페이로드 › 유선 스테이션: SAFE-T 연결 방식 TCP/UDP · 스테이션 IP · 포트 · 앱 시작 시 연결 · 연결 시험(#317). 고급 모드에서만 프레임 버전과 지상 전원 상실 시 동작(자동 착륙은 확인 후). 시동 중 연결 행 잠금. 정비 카드는 Figma에서 오른쪽 열로 이동 |
| `0ce79def1` | S16 | 비행 화면 테더 카드: 토크 0–10 단계(‹ ›, 1단계 = 10 %), 클래식 #317과 같은 기준값 규칙. 0/30/100 % 프리셋 삭제. Qt Quick 시험 3개 추가 |
| `6f9b004cb` | — | 설정 › 장치(S69): ADSB 서버 포트가 "30003.000"으로 보이던 문제(설정이 문자열 타입) → 일반 포트 입력 |
| `cfa8f42e7` `de4606db9` `accd22db2` | — | CLAUDE.md / handoff.md / README 갱신 |

- 사용자 결정: D2는 PR #311 리뷰 뒤로 미룸. S16 토크는 단계식으로 맞춤.
- 리뷰·인계서 AGD-DEV-ALQGC-401(Claude Docs)에 S54 · S16 · D2 결정 반영(변경 요약표, 장비 체크리스트, 제한 표, 다음 단계).
- 재부팅 토스트를 앱 화면에서 확인(설정 › 장치 ADSB 스위치: 표시 후 6초 뒤 사라짐). Figma S101 노트 제목은 이미 맞았음.
- 시험: 로컬 Release 빌드 오류 없음, Qt Quick 시험 149개 통과, 정적 검사 실패 0. S54 · S16은 스테이션 없이 화면 · 잠금 상태만 앱에서 확인.
- 로컬 도구: `build_rel.bat` / `tests.bat`의 `subst Q:`를 이 클론(`ALES_QGC`)으로 바꿈. 도구 묶음 `aqgc-claude-code-handoff_2026-11-20.zip`을 새로 만듦(4장).

### 2-a. 2026-11-20 오후: SITL 1시간 시험과 Tuleap 결함

**시험** (회사 펌웨어 SITL, 앱은 우리 SITL에만 TCP 127.0.0.1:5763으로 연결. 같은 네트워크에 다른 MAVLink 기체가 UDP 14550으로 보내고 있어 UDP 자동 연결은 끄고 시험)
- 기본: 이륙 10 m, 여기로 이동, 일시정지·계속, 귀환·착륙, 경유점 임무 작성·점검(거리 245 m > 150 m 차단 확인)·전송·실행, 결과 카드 — 통과.
- 비정상: 비행 중 링크 끊김 15 s(빨간 배너·마지막 값·회복), 배터리 27 % / 15 %, GPS 끔(이륙 차단), SITL 재시작, S54 잘못된 IP·포트 — 통과(아래 발견 사항 제외).
- 스트레스: 화면 이동 15바퀴 9분, private 310 → 389 MB(5바퀴 뒤 바퀴당 약 1.3 MB, 캐시로 판단), 비정상 종료 없음, Simple QML 경고 0.
- 무작위: 탭·드래그 700번, 비정상 종료 없음, 메모리 398 → 429 MB.
- 고친 것: 땅에서 임무 시작 실패(`6fa337682`, 코어·두 모드), 비행 전 점검 칩 숫자·설정 스크롤(`0c1839de1`).
- 남긴 것(미수정): ① TCP 링크가 상대 종료로 끊기면 다시 붙지 않고 S93에 "연결됨"으로 남음(코어 TCPLink, 수동 연결 끊기·연결로 복구), ② 클래식 메시지 상자가 Simple 화면에 뜸(링크 오류, 기체 재부팅 감지, 임무 시작 오류 — showAppMessage), ③ 지상에서 링크 끊김에도 비행용 문구 "페일세이프 동작(보통 귀환)", ④ 경유점 패널 제목 "점 5 (4개 중 4번째)", ⑤ "Waiting on previous response to same command" 번역 안 됨.
- 시험 도구: `aqgc-build/stress.ps1`(화면 이동 스트레스), `armprobe.py`, `sniffgimbal.py`, `tools/cam14560.sh`(가짜 카메라를 UDP 14560으로; 시험 ini에 UDP 링크 14560 추가). 시험 ini 준비·복구 스크립트는 세션 scratchpad에 있었음(내용: ini·지도 캐시 백업, savePath 임시 폴더, TCP 5763 링크, autoConnectUDP=false).

**Tuleap 결함 `[AlesQGC-V2.0]` 6건** (Software Work Bugs, found_in #27469 S01.00.00BT00)
| # | 내용 | 처리 |
|---|---|---|
| 27474 | 카메라 IR 도구가 지도 PiP 뒤 | `983893767` IR 도구를 PiP 위로(Simple UI) |
| 27537 | 사진 촬영 시 셔터 변화 없음 | `a14786049` 촬영 중 빨간 사각형 |
| 27594 | Reset(짐벌) 버튼 미동작 | `a14786049` 짐벌 정렬 버튼(피치·요) |
| 27605 | 카메라 설정 버튼 없음 | 이미 해결(`b35aa45a0` S43, `4a3d179b2` S100) |
| 27680 | 회랑 매핑 상단 클래식 UI | 이미 해결(`23cc56619` 클래식 UI 삭제 C) |
| 27681 | 카메라 설정과 줌 겹침 | `a14786049` 시트를 줌 열 왼쪽에 |
- 6건 모두 Resolved 7항목 코멘트(한/영)를 남김. **상태는 New 그대로**: 워크플로 전환 #46(New → In Progress)이 Close Date(358)를 필수로 요구해 거부됨(설정 실수로 보임, Tuleap 관리자 확인 필요). 해결되면 In Progress → In QA로 바꿀 것.
- 6건 모두 User Story 링크와 original_version이 비어 있음(사내 규칙상 필수, 품질팀 확인).
- 27474·27681은 로컬 빌드에 GStreamer가 없어 영상 메인 화면을 확인 못 함 → CI 빌드 + R3 카메라로 재시험 필요.

## 2-0. 2026-11-19 세션에서 한 일

| 커밋 | 내용 |
|---|---|
| `b918c52e5` `a04d43456` `bc7e41c94` | 3장 B 정리: 재시작 토스트, mainWindow 패널 플래그 삭제, CodevCameraVisual TypeError |
| `13502145f` `0d908aa8a` | #316 cherry-pick(SD 카드 없으면 촬영 거부) + 카메라 레일 SD 상태 표시(Figma 99 Components) |
| `c2270766d` | `Argos_Stable4.4` 병합(#312, #316–#320), 지운 클래식 파일 9개 충돌은 삭제·우리 쪽 유지 |
| `956a8791f` | YellowScan LiDAR 2단계(Figma S102, S103 + S17/S51/S53 노트), SITL + 가짜 LiDAR 시험 |

- 리뷰·인계서 AGD-DEV-ALQGC-401(D01, Claude Docs) 작성 — PR #311 리뷰용 변경 요약·코어 변경·시험 체크리스트.
- CI: `7710a4b6a` 기준 Windows, Android 성공.

## 2-1. 2026-11-18 세션에서 한 일

**1단계: 클래식 화면에만 있던 기능을 Simple 화면으로 옮김**

| 커밋 | Figma | 내용 |
|---|---|---|
| `bb70e3234` | S93–S96 | 수동 연결(시리얼/UDP/TCP, `SimpleManualLinks.qml`), RTK 시리얼 소스, USB 게임패드(`SimpleGamepad.qml`), 사용자 동작(Custom actions) |
| `3ee40d209` | S97 | 기체 설정 › 임무(MIS_OPTIONS, `SimpleSetupMission.qml`) |
| `b3a572c5` | S98 | 화면 조종 스틱을 Simple 비행 화면으로 이동 |
| `5b17c39b2` | S99 | 설정 › 페이로드 › Vision LiDAR(BirdCom 장애물 센서) |
| `4a3d179b2` | S100, S101 | 카메라 전체 설정(`SimpleCameraAll.qml`: 해상도·파일 형식 등 카메라가 알려 주는 설정, 열화상 보기, 영상 맞춤, SD 포맷, 카메라 초기화), 기체 설정 › 짐벌의 서보 짐벌(출력 SERVOn_FUNCTION 7/8/6, PWM 범위, 반전, 롤·팬 범위, 시작 모드) |
| `43b77e7c7` | (S50) | SAFE-T 전원 상실 배너에서 "테더에 연결된 드론 확인"(`associateNoPowerVehicle`). 단계 B에서 지운 클래식 테더 패널에만 있던 기능 |

사용자 결정(2026-11-18): Rajant 불필요. YellowScan LiDAR 설정, SAFE-T 스테이션 설정, ArduPilot Remote Support는 **만들지 않고 버림**(안내 문구 삭제).

**2단계: 클래식 UI 삭제**

| 커밋 | 단계 | 내용 |
|---|---|---|
| `4517d1d2a` | A | 메인 창 껍데기(툴바, 도구 대화상자·서랍, 클래식 닫기 버튼, GeoZoneMakeView 등). `simpleUI`는 항상 true |
| `b3a572c52` | B | 비행 화면 클래식 위젯 레이어 |
| `a2d8b5294` | — | 클래식 위젯에서만 동작하던 비행 화면 설정 삭제(체크리스트, 나침반 옵션) |
| `23cc56619` | C | 임무 계획 화면의 도구 막대·오른쪽 패널·편집기 |
| `403f7edb0` | D1 | 어디서도 불러올 수 없는 QML 129개(약 26,000줄) 삭제 |

남긴 것: MainRootWindow, FlyView/PlanView, GuidedActionsController, PlanMasterController, C++ 컨트롤러들.

**시험 결과**
- 로컬 Release 빌드 오류 없음, Qt Quick 테스트 146개 통과(17:33 실행분), 정적 검사(`custom/tests/simple/static_checks.py`) 실패 0.
- SITL(회사 펌웨어 Z01.07.00EASA, ArduPilot 4.5.1)에서: 수동 TCP 연결, 사용자 동작(servo9 1900), MIS_OPTIONS, 이륙 10 m·착륙,
  임무/펜스/랠리 편집, 짐벌 서보 출력 지정·이동·PWM·반전(드론 매개변수로 확인).
- S100은 SITL에 카메라가 없어 **가짜 MAVLink 카메라**(4장 `cam.py`)로 시험: 설정 변경, SD 포맷, 초기화 명령이 카메라에 도착함을 확인.

## 3. 남은 일

**0-0. 현재 상태 (2026-12-10 기준) — 여기부터 시작**

> **2026-12-22 (최신): `fix/ui-bugs-2026-12-j` → `feature/simple-ui-v1.2` PR (merge 안 함).**
> - 버그 #41173, #41523, #41563, #41546, C1 #41545, C14 #41558, C6 #41550, C12 #41556, D5 #41567(S06·S52·S70, S49 컴퍼스 카드), D6 #41568(한국어 용어): Tuleap In QA, Notion 완료.
> - Task #44648 비행 화면 경고 스택(Figma v1.2 §8-A, 옵션 A): 왼쪽 위 스택, 미션 스트립 64 px(일시 정지 버튼 없음, 탭 → 건너뛰기), 경고 행 72 px 최대 2개 + "+N개 알림" 칩,
>   정보 8초 뒤 메시지 패널로, 범례 칩. 기기(SITL)에서 일시 정지·미션·귀환 확인. 남은 것: 경고 닫기 버튼, 760 px 글꼴 점검(fontTools), 축척 막대 위치. `custom/docs/TASK-fly-alert-compact-stack.md`.
> - 보류: C5 #41549, G1 #41574, A2 #41518 / C8, C13, C9, D9. C3은 QA 대기.

> **2026-12-16: UI 버그 3차 쉬운 항목 PR #372 (`fix/ui-bugs-2026-12-g` → `feature/simple-ui-v1.2`, merge 안 함). PR #371은 merge됨(ee6249497).**
> - B19 #41543 S02 배터리 줄(30 % 이하에서만 제한 문구, 드론이 보내면 "≈ N분"; `SimpleVehicleState.batteryMinutes/batteryLeftText`),
>   D2 #41564 `SButton` kind `outline`(보조 동작: 결과 카드, 키 설정, 마법사 다음, 전송 완료, 여기로 이동, 차트 닫기; 화면당 채움 초록 1개),
>   C15 #41559 S88 차트 단위(`SimpleMavlinkUnits.js`)·0선·안내 칩, D3 #41565 위험 동작 빨강(`SSlideConfirm.danger`, `SSegmented.dangerIndex`, S74 배너),
>   D7 #41569 숫자 형식(26.0 V, -0.0 없음, 1시간 미만 mm:ss, "—", "태블릿 저장소 › …", S63 단위, S62 지상 안내), C11 #41555 S23 대기 줄(번역된 "Hold" 라벨 때문에 숨겨짐).
>   6건 Tuleap In QA(변경 전/후 이미지 첨부), Notion 완료(#41569 행은 새로 만듦). 기기(SITL)에서 확인, S24 삭제 슬라이드는 저장된 미션이 없어 못 봄.
> - 코드 변경 없음: D4 #41566 시트 배경 어둡게는 v1부터 동작(40 %) → 사용자 (b)안: 밝기 비교 근거와 함께 In QA, Notion 완료. 사용자 결정 필요:
>   C3 #41547 S79 모드 부족: 사용자 결정(2026-12-16) 제한 유지(`ArduCopterFirmwarePlugin` 53c2263c0). Tuleap 코멘트로 QA에 Wont Fix 요청, 상태 New 그대로. D7의 S60 그룹 이름·영문 설명은 남음.
> - 리뷰 수정(code-review high 3회 + GitHub Claude 리뷰, 비행 안전 지적 없음): "< 1분", 배터리 배너 분 단위, S88 칩, S63 SYSTEM_TIME 단위 없음.
>   결정(사용자 2026-12-16): 드론이 남은 시간 1분 미만을 보내도 S02는 주황 경고만, 이륙은 막지 않음(30 % 규칙 그대로).
> - 다음(사용자 결정 필요): 2단계 A2 #41518, A4 #41520, A7 #41523, D8 #41570, G1 #41574. 보류: Argos_Stable4.4 카메라 수정 5건 cherry-pick.

> **2026-12-16 (이전): UI 버그 3차 1단계 PR #371 (`fix/ui-bugs-2026-12-f` → `feature/simple-ui-v1.2`, merge 안 함). PR #365는 merge됨(20bf5b4a0).**
> - A1 #41517 HUD 상자가 터치를 막음(지도 S35 메뉴 안 열림), A8 #41524 상단 바 쉬운 모드 이름(`SimpleVehicleState.modeTitle`),
>   B4 #41528 S122 시트는 미션 카드 아래·웨이포인트 초록 링·가려지면 지도 한 번 이동(시트가 열린 동안 드론 따라가기 멈춤),
>   B2 #41526 S80 목록 최소 5행·단위 s/°·명령 팝업 8행, B8 #41532 회랑·구조물·LiDAR를 설정 패널 왼쪽에 항목 범위로 직접 맞춤
>   (Core `PlanView.simpleFitItemsLeftOf`, Simple 마법사만 호출; 기존 맞춤은 약 200 m 여백), B7 #41531 기본 구조물 이륙점 북쪽 40 m·최대 줌 20,
>   Entry/Exit 라벨 숨김(Core `StructureScanMapVisual`, simpleUI 가드). 6건 Tuleap In QA, Notion 완료(#41528 행은 새로 만듦).
> - 기기(ZT45GS1400QH, SITL)에서 6건 모두 확인. Windows 시험 안 함. 알려진 차이: S41 궤도 원(Figma에 없음), S80 아래 공간이 없으면 명령 팝업이 위로 열림.
> - 다음(사용자 결정 필요): 2단계 A2 #41518, A4 #41520, A7 #41523, B19 #41543, D8 #41570, G1 #41574. 그 뒤 C 14건, D 8건.
>   보류(사용자): Argos_Stable4.4의 카메라·영상 수정 5건(179a00246, d5fe88c21, 62fcf6c3a, 824dbe869, db65e5a16)을 Simple 브랜치로 cherry-pick.

> **2026-12-15 (이전): UI 버그 2차 PR #365 (`fix/ui-bugs-2026-12-e` → `feature/simple-ui-v1.2`, merge 안 함). PR #363은 2026-12-14 merge됨.**
> - B13 #41537 상단 바 뒤로·모드 버튼 고정(드론 이름 200 px, 상태 블록 = 언어별 가장 긴 문구, 최대 180 px; 모드 버튼은 남은 폭까지, 고급 모드에서 배터리 값을 덮던 문제도 해결),
>   C7 #41551 S45 "화면 켜 두기" 실제 설정(사용자 (a)안, `simpleKeepScreenOn` 기본 켜짐; Android `QGCActivity.setKeepScreenOn` Core 커밋, Windows SetThreadExecutionState),
>   B17 #41541, B6 #41530 (S79 두 열, `SModeColumn.qml`), B18 #41542 (Figma S94 66 px 행), C16 #41560, B20 #41544. 7건 모두 Tuleap In QA.
> - 기기(ZT45GS1400QH, SITL)에서 화면 확인. B20은 SITL 영상이 없어 코드로만 확인. 비행 중 상태 변화에서 버튼 위치는 기기로 못 봄. Windows 시험 안 함.
> - 로컬 Android 증분 빌드는 바뀐 Java 파일을 복사하지 않음: 빌드 폴더의 `ANDROID_PACKAGE_SOURCE_DIR`를 지우고 빌드.
> - 남은 질문: PPT에서 #27680을 뺄지.

> **2026-12-14 (이전): UI 버그 1차 PR #363 (`fix/ui-bugs-2026-12-d` → `feature/simple-ui-v1.2`, merge 안 함).**
> - 수정·push: B5 #41529 (3d5da5be8), B10 #41534 (fed364e46), B12 #41536 (b5bd14013), #41002 S22 M2 무선기 채널 검색·변경·페어링·재시작
>   (a4ddbc9a2, 사용자 추가 요청), 드론 화살표 크기 배율 2.1(~94 px, ae8babfa2·be6d1bb92, 사용자가 눈으로 확인).
>   4건 모두 Tuleap In QA, Notion 완료. #41002는 실제 M2 무선기로 채널 검색만 확인(변경·페어링·재시작 실행 안 함, 사용자 선택).
> - base 병합 f68fbe2e8: 충돌은 Simple 번역 파일뿐 → base 파일 + sync_ts + 이 브랜치 번역 53개 채움(미번역 0). qmllint OK, 정적 검사 0 실패.
> - 남은 버그(이 순서, 다음 PR): B17 #41541, B6 #41530, B18 #41542, C16 #41560, B20 #41544, B13 #41537(상단 바 배치 질문), C7 #41551(화면 켜짐 유지:
>   새 설정인지 Figma 행만인지 질문). PPT에서 #27680을 뺄지도 질문. 메인 개발자도 이 브랜치에 커밋할 수 있음: 시작 전에 pull.

> 2026-12-10 확인: `ec04c0a3f`까지 모두 push됨. 아래 항목의 "로컬, push 전"은 작성 당시 상태입니다.

> **2026-12-10 밤 (최신): round 10 백로그 일부 수정, 커밋 8개 `07c5e9619`..`e61ab8efd`(로컬, push 전).**
> - #37 Go here 늦은 ACK(사용자 (나)안): 대체된 명령의 ACK는 버림, 새 명령에 넘기지 않음(F5 빌리기 삭제). 새 Go here가 자기 응답이 없으면 "응답 없음"(주황). Core 커밋.
> - #29 S120 낙하산: 카드가 보이는 동안 2 s마다 CHUTE_ENABLED를 드론에서 다시 읽음(RC 스위치 RCx_OPTION 21은 드론 메모리만 바꿈). tst_parachute.
> - #30 게임패드 분리: core `JoystickConfigController` 보정 종료 + null 검사(Core 커밋), S95 시트 닫힘.
> - #33 RTK 끄기: 상태와 관계없이 항상 logOut(재시도 타이머 정지).
> - #36 메시지 목록: 열린 비행 시트(RTL·착륙·테더·비상 정지)나 센서 보정 중에는 대기, 끝나면 열림(안내 문구 7개 언어).
>   core `abortCalibration`은 가속도계 보정도 멈춤(Core 커밋).
> - 단위(SW-1/ST-1): 실행 중 단위 변경 뒤 S38 "120 m" 프리셋이 36.6 m로 가던 것 → SimpleTheme `vMetric`/`hMetric`가 단위 설정을 직접 따름,
>   S38·S36과 같은 클래스 표시(Go here 카드, 탭 메뉴, 지도 축척·구역 높이, 홈 거부 문구, 구역 거리, 저장된 미션)도 SimpleTheme 사용. tst_gohere.
> - 확인: tests.bat 410/410(새 시험은 수정 전 실패 확인), 정적 검사 0, Release 빌드 OK, 앱 시작 `qrc:/simple` 경고 0, 설정 ini 복원(해시 일치).
>   **미확인:** S95 게임패드 분리(UI 드라이버로 장치 페이지 스크롤 불가 — `ui.ps1 wheel` 추가했지만 스크롤 안 됨), RTK 재시도 중 끄기, 메시지 대기, 가속도계 중단, 낙하산 RC 스위치(SITL),
>   늦은 ACK(SITL에서 ACK 유실 재현 도구 없음).
> - 남은 결정: #0 S118 비상 정지 재전송·결과 표시(방향 제안함, 사용자 답 대기).
> - **리뷰 23 `/code-review high 9f1a4acbe..HEAD` = important 3 → 모두 수정(사용자), 커밋 2개 `745ffbd76`, `b21d63cac`(로컬, push 전).**
>   #1 낙하산 다시 읽기 2 s가 ParameterManager 공유 3 s 타임아웃을 계속 재시작 → 5 s 간격, 쓰기 대기(pendingWrites) 중에는 읽지 않음.
>   #2 대기 메시지가 화면 이동·보정 끝에 비행 화면으로 강제 이동 → 비행 화면에서 막는 것이 없을 때만 열림, 화면은 바꾸지 않음.
>   #3 S81 스틱 보정·S83 ESC 보정·모터 시험 중에도 대기(`radioCalRunning` / `motorTestRunning` / `escCalSheetRunning`). 안내 문구 수정(7개 언어).
>   확인: tests.bat 410/410(낙하산 시험은 수정 전 실패 확인), 정적 검사 0, Release 빌드 OK, 앱 시작 `qrc:/simple` 경고 0, ini 복원.
>   사고 기록: S81에 `Component.onDestruction`을 두 번 써서 첫 빌드가 QML 컴파일 오류(tests.bat도 실패) → 합쳐서 해결.
>   다음: 변경분 리뷰 `/code-review high 1de8ebd04..HEAD`.
> - **리뷰 24 `/code-review high 1de8ebd04..HEAD` (2026-12-10, `ab0084965`까지 push됨) = important 1 → 수정 전, 사용자 결정 대기.**
>   `SParachuteCard.qml:35`: 쓰기 대기(pendingWrites) 중 건너뛰기 때문에 응답 없는 쓰기 하나가 재시도(3 s × 5)하는 동안
>   다시 읽기가 최대 ~18 s(+ 5 s) 멈춤 → RC 스위치로 켠 낙하산의 펼치기 버튼이 S118에 늦게 나옴.
>   제안(답 대기): 건너뛰기를 없애고 5 s 간격만 유지(3 s 타임아웃은 매 주기 끝나므로 재시도는 계속됨, 간격만 최대 5 s) + pendingWrites가 false가 되면 바로 한 번 읽기.
>   그 밖에 대기: #0 S118 비상 정지 재전송·결과 표시(방향 제안함). 다음 시작: 위 두 결정 → 수정 → 변경분 리뷰.
> - **2026-12-11: 리뷰 24 수정 `0111fe84e`(로컬, push 전, 사용자 선택 = 제안대로).** 쓰기 대기 중에도 5 s 다시 읽기 계속, 쓰기가 끝나면 즉시 1회.
>   확인: tests.bat 410/410(새 시험 수정 전 실패 확인), 정적 검사 0, Release 빌드 OK. 앱 실행·SITL 확인 안 함.
> - **#0 S118 비상 정지 (round 10 backlog #0, 2026-12-11 구체안 제시, 사용자 답 대기).** 지금: S118·S78·S119 조합은 21196 한 번(재시도 없음, core
>   `_sendMavCommandShouldRetry`), S118은 바로 닫히고 "sent — motors stop" 토스트, S119·조이스틱 버튼은 보내기 전 토스트, 조이스틱 버튼은
>   ArduPilot 비행 중 aux 31 high(armed 유지). 응답 없으면 5 s 뒤 "Vehicle did not respond" 창. 제안: 시트 유지 "모터 정지 중…", core 재시도
>   1 s × 최대 5 s(비상 정지만, Core 커밋), 결과 = disarm 보임 → 멈춤 / ACK 거부 → 빨강 / 5 s 응답 없음 → 빨강 "다시 누르세요"(창 대신),
>   네 경로 같은 규칙(aux 31은 ACK 수락 = 성공), 새 문구 8개 언어. 결정: 재전송 여부·간격, 범위(S118만 / 네 곳), aux 31 성공 기준.
> - **#0 수정 (2026-12-11, 사용자: 1 s 간격 최대 5 s, 네 곳 모두).** Core `Vehicle.emergencyStopState`(0 없음, 1 보냄, 2 멈춤, 3 거부,
>   4 응답 없음) + 비상 정지 명령만 자체 1 s 타이머로 5회(0–4 s 전송, 5 s에 응답 없음, "did not respond" 창 없음; 리뷰 25 #1). 멈춤 = ACK 수락 또는
>   disarm(거부·응답 없음 뒤 10 s 안의 disarm도 멈춤). `motorEmergencyStopSent` 삭제(보내기 전 토스트). S118은 시트 유지 + 상태 줄 +
>   "3초 눌러 다시 시도", S78 행 아래 상태 줄, S119·조이스틱·S78은 토스트(보냄·거부·응답 없음 빨강, 멈춤 정보). 문구 5개 7개 언어.
>   **aux 31 성공 기준 확인 (SITL Z01.08, `aqgc-build/aux31test.py`, 고도 14 m, DISARM_DELAY 2):** ACK 수락 0.01 s, SERVO_OUTPUT_RAW
>   모터 1000 µs 0.07 s, STATUSTEXT "Disarming motors" 0.97 s, HEARTBEAT disarm 1.66 s(비행 중에도: motors.cpp auto_disarm_check가
>   e-stop이면 착지 조건 없이 DISARM_DELAY/2 뒤 disarm; DISARM_DELAY 0이면 disarm 없음). 지금 코드: ACK 수락이나 disarm 중 먼저 오는 것.
>   확인: tests.bat 411/411, 정적 검사 0, Release 빌드, 앱 경고 0, ini 복원(해시 일치). SITL S118(`runs/estop_e*.png`, `estop_f*.png`):
>   정상 → 시트 닫힘 + "모터 정지됨" / SITL 일시 정지(SIGSTOP) 중 누르기 → 주황 "보냄 — 기다리는 중"(버튼 꺼짐) → 5 s에 빨강 "응답 없음"(다시 시도 켜짐) →
>   SITL 재개 시 TCP에 쌓인 재전송으로 disarm → 시트 닫힘(무선 링크에서는 사라진 패킷이라 이런 늦은 실행이 없음).
>   **미확인:** S78 More(고급 모드), S119 조합·조이스틱 버튼(장치 없음; 같은 core 상태와 같은 토스트 처리), ACK 거부(SITL에서 재현 못 함).
> - **리뷰 25 `/code-review high bfdb8574e..HEAD` (2026-12-11) = important 3 → 모두 수정(사용자), 커밋 2개(로컬, push 전).**
>   #1 재전송이 1 s가 아니라 0.5 s마다, ~3 s에 포기(500 ms 검사가 항목 시계를 다시 시작하지 않음) → 비상 정지 전용 1 s 타이머(`_emergencyStopResend`).
>   #2 재전송으로 생긴 늦은 ACK가 다음 ARM_DISARM / 218(시동, aux 31 해제)의 결과로 잡힘 → 닫힌·포기·대체된 비상 정지는 보낸 횟수만큼 ACK를 3 s 동안 조용히 받음.
>   #3 낙하산 다시 읽기의 응답(옛 값)이 CHUTE_ENABLED 쓰기를 확인으로 끝냄 → 그 파라미터 쓰기가 대기 중이면 읽지 않음(core 읽기 전용 `ParameterManager.parameterWritePending`).
>   확인: tests.bat 411/411(#3 새 시험은 수정 전 실패 확인), 정적 검사 0, Release 빌드, 앱 경고 0, ini 복원. SITL(VehicleLog 시각, `runs/estop2.log`):
>   SITL 일시 정지 중 S118 → 21196을 0 / 1 / 2 / 3 / 4 s에 전송, 5.0 s에 응답 없음, 재개 뒤 늦은 ACK 5개 모두 조용히 받음, disarm → 시트 닫힘.
>   참고: `tst_parachute` hold 시험이 가끔 실패(마우스 타이밍, 이번 변경과 무관, 다시 돌리면 통과).
> - **리뷰 26 `/code-review high bd97e83d5..HEAD` (2026-12-11) = important 5 → 모두 수정(사용자), 커밋 2개(로컬, push 전).**
>   #1 고지연 링크에서 1 s 타이머가 1회 시도 항목을 바로 포기시킴 → 고지연 링크는 원래 규칙(1회, 120 s), 타이머 없음.
>   #2 다른 종류의 비상 정지 두 개가 대기하면 오래된 것만 재전송 → 새 비상 정지가 다른 종류 대기분을 대체, 타이머는 살아 있는 것 모두 재전송.
>   #3 다른 경로(S96 사용자 동작, QML sendCommand)의 21196 / aux 31에도 1시간 타임아웃이 붙어 재전송도 포기도 없음 → 5회·타이머 설정은 `_sendEmergencyStop`에서만.
>   #4 3 s 안에 다시 누른 비상 정지의 응답을 앞 비상 정지의 흡수 항목이 먹음 → 새 비상 정지가 같은 명령의 흡수 항목을 지움.
>   남은 절충(알고 둠): 비상 정지 뒤 3 s 안의 보통 시동·disarm 응답은 흡수될 수 있음("응답 없음"으로 보임, 잘못된 성공은 없음).
>   #5 낙하산 읽기를 막아도 쓰기 직전에 보낸 읽기(재시도 포함)의 응답이 쓰기를 확인으로 끝냄 → (값 비교로 고쳤다가 리뷰 27에서 되돌림, 아래 참고).
>   확인: tests.bat 411/411, Release 빌드, 앱 경고 0, ini 복원. SITL(`runs/estop3.log`): 비상 정지 0–4 s 전송·5 s 응답 없음·늦은 ACK 5개 흡수 그대로;
>   설정 › 안전 귀환 고도(RTL_ALT, 정수)·최대 거리(FENCE_RADIUS, 실수) 쓰기가 재전송 없이 확인되고 드론 값 일치, 원래 값으로 되돌림.
>   미확인: #2 두 종류 동시(게임패드 없음), #4 다시 누르기 직후 응답(SITL에서 분리 재현 못 함), 고지연 링크.
> - **리뷰 27 `/code-review high 2a9d4d92b..HEAD` (2026-12-11) = important 4 → 모두 수정, 커밋 2개(로컬, push 전).**
>   1–3: 리뷰 26 #5의 ParameterManager 값 비교가 새 문제를 만듦(쓰기 재시도 타이머 정지로 영원히 대기, 드론이 거부한 값을 화면이 계속 보임,
>   전체 다시 읽기에서 "없음") → **사용자 선택 A: 값 비교 되돌림**, 대신 쓰기가 시작되면 같은 이름의 대기 중인 읽기(재시도 포함)를 지움.
>   남는 틈(알고 둠): 쓰기 직전에 이미 보낸 읽기 1개의 응답이 왕복 시간 안에 오고 쓰기 패킷도 사라진 경우. 낙하산 카드의 쓰기 중 읽기 금지는 유지.
>   4: 새 비상 정지가 지운 앞 흡수 항목의 남은 ACK 수를 버림 → 다음 흡수 항목으로 넘김(`_emergencyStopCarryAcks`).
>   확인: tests.bat 411/411, Release 빌드, 앱 경고 0, ini 복원. SITL(`runs/estop4.log`): 귀환 고도 쓰기·되돌리기 재전송 없이 확인, 비상 정지 0–4 s 전송·5 s 응답 없음.
>   #4는 SITL에서 재현 불가(SITL을 멈추면 링크 끊김으로 S118 버튼이 꺼져 두 번째 누르기가 안 됨): 코드 확인만.
> - **리뷰 28 `/code-review high 210626b89..HEAD` (2026-12-11) = important 1 → 수정(로컬, push 전).** 쓰기가 시작된 뒤에 보낸 읽기
>   (`refreshParameter`: SimpleRoot ESC 확인, FactPanelController, RC 튜닝, S97 미션 옵션)의 응답이 쓰기를 확인으로 끝냄 → 쓰기가 기다리는 이름은
>   `refreshParameter`가 읽지 않음(쓰기 응답이 값을 가져옴; S97은 `vehicleUpdated`로 그 응답을 받음). 남는 틈(알고 둠): 전체 다시 읽기의
>   인덱스 읽기, 요청하지 않은 PARAM_VALUE(다른 GCS, FC 자체 저장), 쓰기 직전에 이미 나간 읽기. tests 411/411, Release 빌드.
> - **리뷰 29 `/code-review high 51e3dd80a..HEAD` (2026-12-11) = important 2 → 모두 수정(로컬, push 전).**
>   #2 건너뛴 읽기가 사라져 쓰기가 실패하면 호출자(RC 튜닝, SimpleRoot ESC 확인, S97)가 값을 끝내 못 받음 → 읽기를 미뤄 두고 쓰기가 실패하거나
>   취소되면 보냄(`_deferredReadParamNames`); 쓰기 응답이 오면 그 값이 답. 새 core `ParameterManager.cancelPendingWrite` (Q_INVOKABLE).
>   #1 S83 ESC 보정: Start(3) 쓰기가 응답 전에 드론이 꺼지면, 재시도가 다시 켜진 드론에 3을 써서 "보정 안 됨" 오판·다음 시동 보정 →
>   링크가 끊겨 phase 2로 갈 때와 phase 3 확인 전에 대기 중인 ESC_CALIBRATION 쓰기를 취소. tests 411/411, static 0 실패, Release 빌드, 앱 경고 0.
>   미확인: SITL 재부팅 흐름(ESC 보정은 실제 배터리 재연결이 필요).
> - **리뷰 30 `/code-review high ca1e9af6d..HEAD` (2026-12-11) = important 1 → 수정(로컬, push 전).** phase 1의 짧은 무선 끊김에도 Start 쓰기를
>   취소해 보정이 설정되지 않음 → 링크가 돌아올 때, 끊김이 5 s 이상(배터리 재연결: 빼고 5 s + 부팅)일 때만 취소. 짧은 끊김은 재시도가 3을 전달.
>   tests 411/411, static 0 실패, Release 빌드, 앱 경고 0. 미확인: 실제 기체.
> - **리뷰 31 `/code-review high 4e63a3611..HEAD` (2026-12-11) = important 4 → 모두 수정(로컬, push 전).** 시간으로 재부팅을 판단한 리뷰 30 방식이
>   틀림(끊김 감지 3.5–4.5 s 지연, 끊김 중 재시도가 재부팅된 드론에 도달, phase 2의 끊김 미측정, 18 s 뒤 "Parameter write failed" 팝업) →
>   링크가 끊기면(phase 1–3) 대기 중인 Start 쓰기를 바로 취소하고, 링크가 돌아오면 드론 부팅 시계(새 core 읽기 전용 `Vehicle.onboardBootTimeMs`,
>   ATTITUDE time_boot_ms)로 판단: 줄지 않았으면(재부팅 없음) phase 1로 돌아가 값을 읽고 3이 아니면 Start를 다시 씀. 재부팅이면 그대로.
>   tests 411/411, static 0 실패, Release 빌드, 앱 경고 0. 미확인: SITL·실제 기체의 끊김/재부팅 흐름.
> - **리뷰 32 `/code-review high c5c6d3fd3..HEAD` (2026-12-11) = important 2 → 모두 수정(로컬, push 전).** #1 부팅 시계가 끊기기 전보다
>   크기만 하면 "재부팅 아님"으로 봐서, 재연결이 오래 걸린 재부팅 드론에 3을 다시 씀 → 끊긴 시간만큼 시계가 흘렀을 때만(여유 1 s) 재부팅 아님.
>   #2 재전송 확인 전에 다시 끊기면 Start가 영영 사라짐 → Start가 확인될 때까지 "잃음" 상태와 첫 끊김의 시계를 유지.
>   tests 411/411, static 0 실패, Release 빌드, 앱 경고 0. 미확인: SITL·실제 기체.
> - **리뷰 33 `/code-review high f81971d51..HEAD` (2026-12-11) = important 1 → 수정(로컬, push 전).** 끊긴 시간을 Date.now()(벽시계)로 재서
>   시간 동기화로 시계가 뒤로 가면 재부팅 드론을 "재부팅 아님"으로 봄 → core가 단조 시계로 재부팅을 셈(`Vehicle.onboardRestartCount`, 읽기 전용:
>   부팅 시계가 직전 값 + 지난 시간보다 1 s 넘게 뒤지면 +1). S83은 끊길 때의 값과 비교(끊길 때 부팅 시계가 없으면 "모름" = 다시 보내지 않음).
>   확인: tests 411/411, static 0 실패, Release 빌드, 앱 경고 0, ini 복원. SITL(`runs/boot33.log`): 90 s 정상 스트림 중 0회, SITL 재시작 시 1회
>   (같은 Vehicle). 주의: SITL을 SIGSTOP으로 멈추면 SITL 시계도 멈춰 재부팅으로 셈(실제 기체는 시계가 계속 감). 미확인: S83 흐름 전체(실제 기체).
> - **리뷰 34 `/code-review high d50dca5a8..HEAD` (2026-12-11) = important 1 + nit 1 → 수정(로컬, push 전).** 여유 1 s는 무선 백로그
>   (재연결 때 늦게 오는 패킷)를 재부팅으로 셈 → 여유 10 s(`_onboardRestartMarginMs`); nit: 상태를 바꾼 뒤 신호(재부팅 수 → 부팅 시계 순서 유지).
>   확인: tests 411/411, Release 빌드, 앱 경고 0, ini 복원(해시 일치). SITL(`runs/boot34.log`): ~90 s 정상 스트림 중 0회, SITL 재시작 시 1회.
>   push됨(`85fd467db`). 리뷰 35 `/code-review high dae459ca6..HEAD` = 발견 0 → 재부팅 판단(S83) 영역 리뷰 끝.

> **다시 시작할 때 (2026-12-09 밤 정리)**
> - 브랜치 `feature/simple-ui-v1.2`, 작업 트리 깨끗함(미추적 `.claude/`, `controller_stop_*.png`만), 모두 push됨.
> - 리뷰 상태: `/code-review high` 8회 반복, 마지막(리뷰 8, `0fc8c0614..d92627366`) important 0 → 전송 결과 처리 영역 끝.
>   그 뒤 P8 core 수정(`6001a5044`)은 아직 리뷰 안 받음(한 줄; 다음 리뷰 때 `d92627366..HEAD`로 함께).
> - **2026-12-10 (최신): 변경분 리뷰 `/code-review high 30e484195..HEAD`(리뷰 14) = important 3, nit 7 → 수정 커밋 1개 `949a2e450`(push됨).**
>   - 결정(2026-12-10): 테더 잠금 중에도 **복귀(RTL·Smart RTL·스테이션으로)는 허용**(탈출 경로, 리뷰 13에서 넣은 RTL 거부 제거) /
>     스테이션 무응답이면 진행 중 Go here는 **3초 뒤** 정지(케이블 잠금은 즉시) / **Follow는 잠금 중 거부**.
>   - #1 저장한 길이 경보가 다시 읽기를 막던 버그 수정(스테이션이 값을 줄 때까지 읽음, 저장 값은 그때까지만). 0 = 모름.
>   - nit: 탭 메뉴 도달 90 %, 무전원·링크 끊김이면 읽지 않음, 고도 상한이 하강을 따라감, 시험이 저장 값을 지움.
>   - 확인: tests.bat 405/405, 정적 검사 0, Release 빌드 OK, 앱 시작 경고 0. SITL·SAFE-T 실물 확인 안 함.
>   - 다음(2026-12-10 합의): 테더 수정(리뷰 10–14) SITL 확인(`fakesafet.py`) → 변경분 리뷰 `/code-review high d142c92d9..HEAD` →
>     결정 대기 항목(게임패드 Auto 우회, 리뷰 9 nit 2–6, #41574 / B19 / D8, 다음 백로그) 중 사용자 선택.
>   - **SITL 확인 (2026-12-10, `aqgc-build/runs/tether_20261210/results.md`, `tethertest.ps1`): 7개 통과, 1개 실행 못 함.**
>     지상에서 경보 읽기·저장, 저장값 50 → 스테이션 30 다시 읽기(#1) / 비행 중 케이블 28/30 m → Go here 즉시 Brake, "계속" 거부 /
>     스테이션 무응답 → 높이 + 즉시 잠금, Go here는 3.4 s에 아직 이동, 5.1 s에 Brake / 잠금 중 S79 귀환 → RTL·착륙 / 비행 중 S79 미션 거부.
>     Follow 거부는 S79 시트를 UI 드라이버로 스크롤하지 못해 SITL 미확인(단위 시험만). 관찰(nit): 잠금 중에도 Go here 카드 "계속"이 초록으로 보임(누르면 거부).
>     `fakesafet.py`는 이제 Config Read에 "lengthAlarm" / "tetherLength"를 줌.
>   - **리뷰 15 `/code-review high d142c92d9..HEAD` (2026-12-10) = important 5, pre_existing 1, nit 3 → 수정 전, 사용자 결정 대기.**
>     I1 스테이션이 경보 0을 주면 저장된 옛 값(예: 150 m)을 계속 씀(`SimpleTetherCard.qml:30`, `SimpleVehicleState.qml:138`) /
>     I2 경보 0이면 지상에서 10 s마다 설정 읽기 반복, 그동안 S54 저장 버튼이 꺼짐(`SimpleTetherCard.qml:47`) /
>     I3 스테이션 미확인(silent) 중 케이블 90 % 도달 시 Go here 정지가 3 s 늦음(`SimpleFlyOverlay.qml:106`) /
>     I4 잠금 중 Circle·ZigZag 허용(`SimpleModeSheet.qml:53`, 결정 필요) / I5 잠금 전에 시작한 Follow는 멈추지 않음(`SimpleFlyOverlay.qml:107`, 전환 모드 결정 필요) /
>     P 정지 명령이 유실되면 다시 보내지 않음 / nit: S38 고도 상한이 순간 하강 한 번에 내려감, 탭 메뉴 90 % 거절 문구, tst_modesheet 옛 주석.
>   - **리뷰 15 수정 (2026-12-10, 사용자 결정): 커밋 2개 `d7dad19d8`, `20ed20af7`(로컬, push 전).**
>     I1·I2: 스테이션이 이 연결에서 답했으면 그 값을 씀, 0 = 한계 모름(주황, 케이블 잠금 없음) + 저장값 삭제, 답한 뒤에는 다시 읽지 않음.
>     I4: 잠금 중 거부는 Follow만(Circle·ZigZag 허용, 사용자). I5: 진행 중인 Follow는 잠금 시 Position Hold로(케이블 즉시, 무응답 3 s), 알림 7개 언어.
>     확인: tests.bat 406/406(새 시험 실패 먼저 확인), 정적 검사 0, Release 빌드 OK, SITL G1(경보 0 → 한계 모름, 읽기 1회)·G2(Follow → Position Hold) 통과, 앱 경고 0.
>     **관찰:** SITL 스로틀이 최저(RC3 1000)라 Position Hold로 바뀐 뒤 하강·착륙·시동 꺼짐. 실제 조종기 스로틀이 가운데면 높이 유지.
>     Go here 정지는 Brake(스틱 무관). Position Hold 유지 여부는 사용자 확인 필요.
>     남은 리뷰 15 항목(고치지 않음, 사용자 지시 범위 밖): I3 무응답 중 케이블 90 % 정지 3 s 지연, P 정지 명령 재전송 없음, nit 3.
>   - **게임패드 Auto 우회 해결 (2026-12-10, 사용자: A + B + C, Brake): 커밋 4개 `9db8ebe2a`..`e6ce85e6e`(로컬, push 전).**
>     A core `Joystick.blockedFlightModes`(기본 빈 목록 = 동작 변화 없음) → 비행 화면이 미션 금지 중 Auto·AutoRTL·미션 모드, 상승 잠금 중 Follow를 넣음, 거부 시 알림.
>     B 테더 비행 중 미션 모드에 들어가면(RC·다른 GCS) 바로 Brake + 알림. I5(진행 중 Follow)도 Position Hold → **Brake**로 변경.
>     C S95 테더 프로필에서 해당 버튼에 경고 문구 + 주황 테두리. Brake는 `vehicle.flightMode`로 한 번만 보냄(pauseVehicle 재시도 루프가 클래식 "Waiting on previous response" 창을 띄움).
>     확인: tests.bat 407/407, 정적 검사 0(새 규칙: QtQuick import보다 새 속성 = 실패), Release 빌드, SITL + 가상 패드(A1·B1·B2·C 통과, `results.md`), 앱 경고 0.
>     **사고 기록:** 첫 빌드는 `Binding.restoreMode`(QtQuick 2.14)를 2.12 파일에 써서 비행 화면 전체가 로드되지 않았음 → SITL 앱 시작 로그에서 발견, 수정, 정적 검사 추가.
>     관찰: Follow·Brake는 APM 플러그인에서 "설정 불가" 모드라 게임패드 Follow 버튼은 원래 아무것도 보내지 않음. Brake 뒤 "미션 재개"·"재개" 버튼이 초록으로 남음(누르면 거부, nit).
>   - **리뷰 16 `/code-review high 89ecd0ef3..HEAD` = important 2, nit 6 → 모두 수정(사용자 2026-12-10), 커밋 2개 + 문서(로컬, push 전).**
>     I1 고장 대응 AutoRTL을 Brake로 멈추던 것 → 비행 중 정지는 Auto·미션 모드만(조종자의 AutoRTL은 S79·게임패드에서 계속 거부).
>     I2 H 버튼 RTL 해제(FLTMODEn) 경로도 막을 모드 확인 → 막히면 RTL 유지. nit: Brake 1.5 s마다 재전송, 미션 금지 중 재개 버튼 숨김,
>     거부 알림 1초에 한 번, S95는 테더(프로필 + 스테이션)일 때만 표시, 게임패드 제거 시 TypeError 없음, CLAUDE.md 규칙 2 예외(blockedFlightModes) 기록.
>     확인: tests.bat 407/407, 정적 검사 0, Release 빌드, SITL(외부 AutoRTL 유지, 외부 Auto → Brake + 재개 버튼 없음, H 재해제 → "RTL exit refused"), 앱 qrc:/simple 경고 0.
>   - **리뷰 17 `/code-review high fb3de8be1..HEAD` = important 3, nit 2, pre_existing 1 → 모두 수정(사용자 2026-12-10), 커밋 3개 + 문서(로컬, push 전).**
>     거부 알림 시간은 뮤텍스 안에서 모드별로 / Brake 재전송은 이전 모드 명령이 대기 중이면 건너뜀(core `Vehicle.flightModeCommandPending()`, 읽기 전용) /
>     링크 끊김 중에는 멈춤·재전송 없음 / Brake는 ArduPilot 멀티콥터만(그 밖은 pauseVehicle) / RC 스위치·다른 GCS의 AutoRTL은 허용(사용자, CLAUDE.md).
>     확인: tests.bat 407/407, 정적 검사 0, Release 빌드, SITL 외부 Auto 3회 → Brake, 메시지 상자 0, 앱 경고 0. 링크 끊김 중 동작은 SITL 미재현(코드 확인).
>   - **리뷰 18 `/code-review high 1192c9ffe..HEAD` = important 2, pre_existing 2, nit 1 → 모두 수정(사용자 2026-12-10), 커밋 1개 + 문서(로컬, push 전).**
>     링크 복구 뒤 2 s(하트비트 2회) 동안 멈춤 판정 보류 + 보내기 직전 재확인(Go here 정지 포함) / 1.5 s 재전송은 ArduPilot 멀티콥터만, 그 밖은 pauseVehicle 1회 / 알림은 모드 진입마다 1회.
>     확인: tests.bat 407/407, 정적 검사 0, Release 빌드, SITL 외부 Auto 2회 → Brake·알림 진입마다, SITL 8 s 정지 후 재개 → 잘못된 Brake·메시지 상자 없음, 앱 경고 0.
>   - **리뷰 19 `/code-review high 73dc6393a..HEAD` = important 1, pre_existing 1, nit 3 → 수정(사용자), 커밋 1개(로컬, push 전).**
>     2 s 대기 → 링크 복구 뒤 하트비트 수신(`Vehicle.heartbeatSerial`) 기준, 재개·웨이포인트 지정도 같은 조건, 알림은 모드 + 이유별 1회.
>     안 고침(제품 범위): 멀티콥터가 아닌 기체·PX4의 멈춤은 1회만 보냄(재전송 없음).
>     확인: tests.bat 407/407, 정적 검사 0, Release 빌드, SITL(외부 Auto → Brake, 8 s 정지·재개 뒤 Auto → Brake, 메시지 상자 0), 앱 경고 0.
>   - **리뷰 20 `/code-review high c1b3dde9b..HEAD` = important 1, nit 3 → 모두 수정(사용자), 커밋 1개(로컬, push 전).**
>     링크 복구 뒤 하트비트 2개 + 1.5 s(큐에 남은 옛 하트비트 대비) / 잠금 이유 바뀌면 Follow 알림 재판단 / 알림 키는 vehicle.flightMode /
>     상태 대기 중 "링크가 다시 연결된 뒤 드론 상태를 기다리는 중"(7개 언어). 확인: tests.bat 407/407, 정적 검사 0, SITL(정지·재개 직후 대기 문구, 이후 Auto → Brake), 앱 경고 0.
>   - **리뷰 21 = important 1, nit 3 → 모두 수정(사용자), 이 경합의 리뷰는 여기서 종료(사용자 2026-12-10).**
>     규칙: 링크 복구 뒤 1.5 s가 지난 다음 새 하트비트가 와야 모드를 믿음. 한계: 하트비트에 시각이 없어 1.5 s를 넘는 무선 큐 적체는 구분 불가(CLAUDE.md).
>     Follow 알림은 바인딩 정리 뒤 판단·잠금 없으면 없음, 대기 문구는 링크 끊김 중 표시 안 함. 확인: tests.bat 407/407, SITL 정지·재개 뒤 Auto → Brake, 앱 경고 0.
>   - **리뷰 22 `/code-review high a28a5562b..HEAD` = important 0 (Pass), pre_existing 1, nit 3 → nit 수정, push, 태그 `simple_ui_v1_2026121001`.**
>     링크 끊김 중 "Link lost" 문구, 기체 변경 시 대기 타이머 정지, CLAUDE.md 문장 위치. 남김(pre_existing): 비행 중 Vehicle이 새로 만들어지면
>     첫 하트비트를 바로 믿음(지상 무선기 USB 재연결 등) — 실기에서 생기는지 확인 후 결정.
>   - **EasyGripper 실기 시험 (2026-12-10, 태그 `simple_ui_v1_2026121001`, `aqgc-build/runs/eg_20261210/results.md`): adb reverse로 이 PC의 SITL + 가짜 스테이션.**
>     통과: Android 시작(경고 0), 스테이션 연결, S95 경고(C1 = Auto), 비행 중 C1 → "Missions are off while a tethered drone flies."(Guided 유지), H 2 s → RTL.
>     참고: 새 설치 앱은 게임패드 꺼짐·미보정(먼저 S95 보정), EasyGripper 스로틀은 "Centre = zero throttle".
>     버그 수정: S95 보정 창이 마지막 Next 뒤 닫히지 않던 것 → 보정 저장 시 자동으로 닫힘(Windows + 가상 패드로 확인, 기기 재확인은 다음 태그 빌드).
>     **다음에 할 일:** 태그 `simple_ui_v1_2026121002`(`5dfcc3b3b`) CI APK를 EasyGripper에 설치(시험용 패키지 org.mavlink.qgroundcontrolbeta, 설정 유지) →
>     S95 스틱 보정 후 마지막 Next에서 창이 닫히는지 확인. 재현 환경: `adb reverse tcp:5763 tcp:5763` + `tcp:23232`, `sitl.sh run`, `fakesafet.py`
>     (앱: 수동 TCP 127.0.0.1:5763, 스테이션 127.0.0.1:23232). 기존 문제(별건): 보정 단계 문구가 core 영어 그대로(번역 없음).
>   - **다음 (사용자 질문 2026-12-10): EasyGripper adb 연동 시험.** push → `simple_ui_v1_20261210NN` 태그 → CI APK → USB 연결 후 설치·logcat, 버튼은 사람이 누름
>     (adb root 불가라 게임패드 입력 주입은 미확인). 시험: 테더 미션 금지 중 M·H·Auto 버튼 거부 알림, S95 경고.
>   - **EasyGripper 재시험 (2026-12-10 저녁, 태그 `simple_ui_v1_2026121002`, `aqgc-build/runs/eg_wifi_20261210/results.md`): S95 보정 창이
>     마지막 Next 뒤 저절로 닫힘 = 기기에서 B1 해결 확인.** 쉬는 점 가운데(#40942), SITL·스테이션 연결, 시작 경고 0도 통과.
>     기기의 옛 시험 앱은 서명이 달라 지우고 설치(설정 초기화). 관찰: 보정 저장 때 조이스틱 파일을 0.3 s에 ~10번 씀(무해, 확인 거리).
>     **Wi-Fi 연결 불가(앱 문제 아님):** EG CE ROM이 PMF(802.11w)를 요구해 PMF 없는 공유기(호텔 망, 이 PC의 WPA2 핫스팟)는 건너뜀
>     (`MFP Required but network not MFP Capable`). Wi-Fi 시험은 WPA3 또는 PMF를 켠 WPA2 공유기에서. 그 밖에는 adb reverse.
>     Wi-Fi 시험용 도구: `aqgc-build/wifirelay.py`(Wi-Fi 주소 → 127.0.0.1 TCP 중계), `fakesafet.py`의 세 번째 인자(바인드 주소).
> - **2026-12-09 (밤 12): 변경분 리뷰 `/code-review high 14f5db8f4..HEAD`(리뷰 13) = important 5, pre_existing 2, nit 3 → 사용자 결정 4개로 수정, 커밋 1개(로컬, push 전).**
>   - 결정(2026-12-09): 테더 잠금 중 **Go here 전체 금지**(진행 중 Go here는 자동 정지, 카드 계속·우회 거부) / **길이 경보는 스테이션별로 저장**, 모르면 "한계 모름"(주황) /
>     **테더 드론이 비행 중이면 미션 항상 금지**(0 W여도). 같은 클래스: 모드 시트 AutoRTL·missionFlightMode 차단, 상승 잠금 중 RTL / Smart RTL / AutoRTL 거부.
>   - nit: 설정 읽기는 스테이션이 허용할 때만(지상·시동 꺼짐·200 W 이하·Extended V1), 고도 시트 상한은 잠금 시점 높이(잡음에 안 흔들림), 최소 고도 아래면 상승 없음.
>   - 남김(pre_existing, core): 게임패드 버튼에 Auto 모드를 매핑하면 미션 금지를 우회(`src/Joystick/Joystick.cc`) — 사용자 결정 필요.
>   - 확인: tests.bat 403/403, 정적 검사 0, Release 빌드 OK, 앱 시작 경고 0. SITL·SAFE-T 실물 확인 안 함.
> - **2026-12-09 (밤 11): 테더 미션 금지(사용자 결정), 커밋 1개(로컬, push 전).** 미션 재개는 미션 고도까지 오를 수 있지만, 드론이 테더에
>   연결된 동안은 미션 시작·재개 금지. "연결" = 테더 프로필 + 스테이션 사용 + 스테이션 응답 + 케이블로 전력 공급(W > 0); 스테이션 무응답 = 모름 = 금지.
>   `SimpleVehicleState.tetherMissionBlock`을 미션 시작(레일·시트), 재개(레일·일시정지 배너), S122(열 때·보낼 때), S92 계속(버튼 꺼짐 + 이유),
>   S79 모드 시트 "Mission"(Auto, 같은 클래스)에서 확인. tests.bat 398/398, 정적 검사 0, Release 빌드 OK, 앱 시작 경고 0. SITL·실물 확인 안 함.
>   다음: push → 변경분 리뷰 `/code-review high 14f5db8f4..HEAD`(밤 10 + 밤 11).
> - **2026-12-09 (밤 10): 변경분 리뷰 `/code-review high e1c7ffa02..HEAD`(리뷰 12) = important 1(비행 안전), pre_existing 1, nit 3 → 모두 수정(사용자 1–5), 커밋 1개(로컬, push 전).**
>   - important: 테더 상승 잠금이 높이 + 버튼만 막고 S38(ALTITUDE 탭)·Go here 높이로는 상승 가능 → 두 시트에 `climbBlockedText`(카드 `heightUpReason`):
>     최대 = 현재 고도, 이유 표시, 보낼 때 다시 확인. 하강은 가능.
>   - pre_existing: 스테이션 설정(길이 경보)을 한 번만 읽어 재연결 뒤 케이블 한도 잠금이 영구히 사라짐 → 없으면 연결마다 읽고 10 s마다 재시도.
>   - nit: 지난 세션 경보(감시 없음)는 현재 위험 아님(칩·비행 배너), 무응답 배너는 3 s 뒤(잠금은 즉시), 무응답 중 케이블 배너 "마지막 %1 / %2 m".
>   - 확인: tests.bat 395/395, 정적 검사 0, Release 빌드 OK, 앱 시작 `qrc:/simple` 경고 0. SITL·SAFE-T 실물 확인 안 함.
>   - 남은 상승 경로: 미션 재개 / S122는 미션 고도로 오름 → 사용자 결정(밤 11 참고): 상승은 허용, 테더 연결 중에는 미션 자체 금지.
> - **2026-12-09 (밤 9): 변경분 리뷰 `/code-review high a24fc7b9e..HEAD`(리뷰 11) = important 1(비행 안전: 밤 8 수정의 회귀), pre_existing 1, nit 3 → 한 커밋으로 수정(로컬, push 전).**
>   - important: 밤 8에서 `cableRatio`가 "connected"를 요구 → 스테이션 무응답 1 s 뒤 케이블 한도에서도 높이 + 잠금·"케이블 한도 근접" 배너가 꺼짐.
>     `cableRatio`는 다시 마지막으로 알던 케이블 길이 기준. 원인이 된 틀린 주석("hasMonitoring은 5 s 뒤 false")도 정정: 실제로는 disconnect / stop까지 true.
>   - 사용자 결정(2026-12-09): **스테이션이 응답하지 않는 동안 높이 +를 잠금**(`SimpleTetherCard.heightUpBlocked`), 주황 배너 "Tether station not answering"(새 문장 2개, 7개 언어).
>   - 같은 클래스: 텔레메트리 바 CABLE OUT / TENSION, 패널 W · 케이블 · 스풀과 적용 토크, 케이블 도달 원도 응답할 때만. 알려진 경보는 가리지 않음, "No reply" / "Not connected"는 패널 규칙.
>   - 확인: tests.bat 392/392, 정적 검사 0, Release 빌드 OK, 앱 시작 `qrc:/simple` 경고 0. SITL·SAFE-T 실물 확인 안 함.
> - **2026-12-09 (밤 8): 변경분 리뷰 `/code-review high 65eb78169..HEAD`(리뷰 10) = important 1(S11 칩, 표시만), nit 1, pre_existing 1 →
>   원인 하나(지상 전원 행만 "확인됨" 규칙으로 바꿈)라 한 커밋으로 수정(로컬, push 전).** S11 카드의 모든 스테이션 값은 연결 + 감시일 때만:
>   행은 "—", 지상 전원 "No reply"(주황, 패널 문구, 번역 7개는 패널 것 복사), 칩 "No reply"(주황). tests.bat 390/390, 정적 검사 0, Release 빌드 OK.
>   다음: push(사용자 확인) → 변경분 리뷰 다시 → nit 2–6(아래) / 백로그 / backlog.json 중 사용자 결정.
> - **2026-12-09 (밤 7): `/code-review high d92627366..HEAD`(리뷰 9, #349·#350 포함) = Pass, important 0, nit 7.**
>   - nit 1(제 H10이 감시 없을 때 초록 "켜짐") 수정: 연결 + 감시가 있을 때만 초록, 아니면 주황(이륙 판정 "No station"과 같음). 커밋 1개(로컬, push 전).
>     tests.bat 390/390, 정적 검사 0, Release 빌드 OK.
>   - nit 7(커밋 제목 `fix(...)`가 CLAUDE.md 규칙 6 위반): push된 이력이라 그대로, 앞으로 `Simple UI: …` / `Core: …`.
>   - **개발자 PR 쪽 nit 2–6(고칠지 사용자 결정 대기):** 2 S60 비트마스크 선택 뒤 드론 값이 바뀌면 탭이 안 먹음(`SimpleParameters.qml:196`, #350) /
>     3 S02 다시 열 때 맨 위로 안 감(`SimplePreflightSheet.qml:72`) / 4 배너 여러 개가 가운데 정렬 안 됨(`SimpleFlyOverlay.qml:708`) /
>     5 긴 배너 문구 2줄 넘으면 잘림(`SBanner.qml:46`) / 6 More 패널 독일어 Apply 버튼 잘림 가능(`SimpleMoreSheet.qml:96`, 기기 확인). 3–6은 #349.
>   - rebase 전 백업 브랜치 `backup/h10h11-before-rebase-20261209`.
> - **2026-12-09 (밤 6): H10·H11 끝, 커밋 2개 `c8d352c71`, `51e68c11f`(로컬, push 전).** tests.bat 390/390(새 시험 3개, 수정 전 실패 확인),
>   정적 검사 0 실패, Release 빌드 OK. 앱·기기 확인은 안 함.
>   - H10: S11 카드 지상 전원은 스테이션 감시가 있을 때만 "켜짐 · 0 W 공급"(빨강). 카드 상태 칩도 0 W면 "점검"(패널·이륙 판정과 같은 규칙).
>   - H11: 바인딩은 5cc0a6937 이후 끊기지 않음(지적 일부는 이미 해결). 실제 문제는 반올림: 4.6 m가 "5", 120.4 m가 빨간 한도 초과 옆에 "120".
>     `SStepper.shownText`(범위 밖 값은 한도 숫자로 반올림하지 않음) + `snapToStep`(± = 다음 눈금, 4.6 → 5, 120.4 → 120).
>     같은 클래스: S23 웨이포인트 높이 스테퍼도 같이 고침. 집결점 최소값은 ceil(17 ft).
>   - 다음: push(사용자 확인) → `/code-review high d92627366..HEAD`(P8 core 한 줄 + H10·H11) → 백로그(P9·N12·N13·N14) 또는 round 10 backlog.json(그룹 4부터) — 사용자 결정.
> - (이전) 다음 작업이었던 것: "바로 할 일" 3 = H10·H11. 상세 `aqgc-build/reviews/code-review-max-2026-12-08-round10/high-rerun-2026-12-08.md` 17–18행.
>   - H10 `custom/res/Simple/SimpleTetherCard.qml:334`: 스테이션을 감시하지 않을 때 "켜짐 · 0 W 공급"이 빨강(원 지적 #23).
>   - H11 `custom/res/Simple/SimpleMissionEditor.qml:349`: 집결점 높이 SStepper가 편집 뒤 바인딩이 끊김, 5 m 미만이 5로 보임
>     (CLAUDE.md Gotcha: S* 스테퍼는 편집하면 바인딩이 끊김 → 대상이 바뀌면 Loader로 다시 만들기).
>   - 그다음: 아래 백로그(P9·N12·N13·N14) 또는 round 10 백로그(`backlog.json`, 그룹 4 서명·드론 식별부터) — 사용자 결정.
> - 작업 순서(이번 세션에서 쓴 것): 실패 시험 먼저(`test1.bat <파일>`, PowerShell `cmd /c`) → 수정 → `build_rel.bat > rbuild.log` →
>   `tests.bat`(387) → `python custom/tests/simple/static_checks.py` → (core 변경이면) SITL → 주제별 커밋(core는 "Core:" 별도, 읽기 전용
>   accessor는 자기 커밋) → handoff 갱신 → 사용자 확인 후 push → `/code-review high <base>..HEAD`.
> - SITL S39 전송 확인 절차: `rallytest.ps1 setup` → 20 s → `rallytest.ps1 app`을 **Start-Process로 따로** 실행(`start` 하위 명령은
>   앱의 표준 출력을 물고 멈춤) → 30 s → `ui.ps1 pin 1280 764` → 25 s → 탭 (36,222) 미션 → (700,195) 영역 매핑 →
>   (1182,619) 다음 → (1182,636) 드론으로 보내기 → `ui.ps1 shot` → 로그 `runs/rally_20261209/app<n>.log` → `rallytest.ps1 restore`
>   ("restored, hash ok" 확인). 화면 좌표는 클라이언트 1400 × 700 기준.
- **2026-12-09 (밤 5, 최신): `/code-review high 0fc8c0614..HEAD`(리뷰 8) = important 0 → 전송 결과 처리 영역 마무리(합의).**
  - P8만 수정(사용자 결정): `GeoFenceManager::sendToVehicle`이 활성 기체 대신 자기 기체의 펌웨어를 읽음(활성 기체 없으면 null 종료),
    core 커밋 1개(로컬, push 전). tests.bat 387/387, Release 빌드, SITL S39 전송 "전송 완료", ini 복원 OK.
  - **백로그(고치지 않음, 사용자 결정 2026-12-09):** P9 앱이 스스로 거부한 펜스(3D 고도 범위 오류 등)를 S39가 "드론이 받지 않음"으로 표시
    (`GeoFenceManager.cc:146` rejectSend) / N12 집결점 전송 실패 뒤 S39가 지운 dirty를 RallyPointController가 다시 켬
    (`SimpleGeoSource.qml:212`, 지금은 "unsent"라 안 보임) / N13 집결점만 건너뛰어도 "펜스 또는 집결점을 보내지 못함"
    (`SimplePlanCheck.qml:422`, 펜스·집결점 문구 분리) / N14 되살린 안전장치 주석 "계획은 dirty로 남음"이 미션에는 틀림
    (`PlanMasterController.cc:401`, 실행 안 되는 경로).
  - 다음: push(사용자 확인) → "바로 할 일" 3(H10·H11, 시작 전 확인).
- **2026-12-09 (밤 4, 최신): `/code-review high 43859e150..HEAD`(리뷰 7) = important 1(S39 표시만, 비행 안전 아님 → Pass 기준 충족),
  pre_existing 2, nit 2. I1·N10·P6·P7 수정, 커밋 4개 `14aa089ca`..`178076ae8`(로컬, push 전).**
  - I1: core `lastSendFenceSkipped()` / `lastSendRallySkipped()`(읽기 전용, 자기 커밋) + `SimpleMissionInfo.sendPartFailed()`:
    드론이 거부한 부분은 "받지 않음", 건너뛴 부분만 "앱이 바빠 보내지 못함".
  - N10: "mission send did not start" 확인을 안전장치로 되살림(주석 정정). P6: `Vehicle::sendPlan` 임시 컨트롤러는 자기 체인 끝 또는
    기체 삭제 때만 해제. P7: 펜스·집결점 컨트롤러는 자기 전송이 실패하면 dirty를 다시 켬(단독 전송, 예: S32).
  - N11(기록만): `c47fbbf7e`가 읽기 전용 함수 추가와 동작 변경을 한 커밋에 섞음(CLAUDE.md 규칙 2). push된 이력이라 그대로 둠.
  - 확인: tests.bat 387/387, 정적 검사 0, Release 빌드, SITL S39 전송 "전송 완료", ini 복원 OK. busy 경로·단독 펜스 거부는 재현 안 함.
  - 다음(합의): push → `/code-review high 0fc8c0614..HEAD` → important 0이면 이 영역 마무리, "바로 할 일" 3(H10·H11).
- **2026-12-09 (밤 3, 최신): `/code-review high 3bef211fe..HEAD`(리뷰 6) = Pass(important 0), pre_existing 2·nit 2 모두 수정,
  커밋 2개 `c47fbbf7e`..`395562cf9`(로컬, push 전).**
  - core: `GeoFenceController::sendToVehicle`는 전송 전에 `setDirty(false)`, `PlanMasterController.lastSendStepSkipped()`(읽기 전용)
    추가, `Vehicle::sendPlan`의 임시 컨트롤러는 시작 못 하면 해제, 실행될 수 없던 "mission send did not start" 분기 삭제.
  - S39: 건너뛴 펜스·집결점 단계는 "앱이 바빠 보내지 못함"(새 문장 1개, 7개 언어).
  - 확인: tests.bat 386/386, 정적 검사 0, Release 빌드, SITL S39 영역 매핑 전송 "전송 완료", ini 복원 OK. busy 경로는 재현 못 함.
  - 다음(사용자와 합의): push → 리뷰 한 번 더(`/code-review high 43859e150..HEAD`) → "바로 할 일" 3(H10·H11).
- **2026-12-09 (밤 2, 최신): `/code-review high 6a092c9e7..HEAD`(리뷰 5) = Pass(important 0), pre_existing 1·nit 4 처리,
  커밋 3개 `08de95938`..`03b63a321`(로컬, push 전).**
  - core: 전송 체인의 펜스·집결점 단계가 시작되지 못하면(관리자가 다른 컨트롤러 작업 중) 바로 실패로 끝냄, 미션 단계가 시작 안 되면
    체인을 남기지 않고 계획 dirty 유지, `setDirty(false)`를 펜스 단계 앞으로.
  - Simple: `_ownSend`는 계획 동기화가 결과 없이 끝나면 `markUnsent()`(S39를 다시 열어도), 전송이 시작되지 않으면 깨끗하던 펜스를 다시
    깨끗하게(My zones 재적용 때문의 "편집됨" 방지), S60 "Unknown: n"은 목록 끝·콜론 앞 숫자 없음일 때만.
  - 바꾸지 않음: "전체 읽기 대기 중 부분 문구" — 대기 중에는 rereadBusy라 busy 문구가 먼저 나옴.
  - 확인: tests.bat 386/386, 정적 검사 0, Release 빌드, SITL S39 영역 매핑 전송 "전송 완료"(체인 정상, 경고 없음, ini 복원 OK).
    관리자 busy 경로 자체는 재현 못 함.
  - 다음: (사용자 확인 후) push → `/code-review high 3bef211fe..HEAD` → "바로 할 일" 3(H10·H11).
- **2026-12-09 (밤, 최신): `/code-review high 30f5ebbe1..HEAD`(리뷰 4) = Pass(important 0), pre_existing 3·nit 3 모두 수정,
  커밋 3개 `e3e6efeb9`..`dbd8f49c7`(로컬, push 전).**
  - P1(core, 두 모드): 전송 중 기체가 바뀌면 `PlanMasterController`의 전송 단계 플래그를 지움(옛 전송 체인이 다음 미션 업로드
    — 예: 비행 화면 Resume — 때 계획의 펜스·집결점을 묻지 않고 올리던 문제). Simple: `SimpleGeoSource`는 S39가 시작한
    전송(`sendStarted` → `noteSend()`)의 결과만 받음.
  - P2: S39 Send가 전송을 시작하지 못하면(고지연·링크 없음 등) 바로 "전송이 시작되지 않았습니다" 표시(전에는 버튼이 계속 꺼짐).
  - P3·N3: S60 `SimpleReference.enumIndexOf`는 1e-6 오차로 비교, "Unknown: n"은 언어가 아니라 "<말>: <자기 값>" 형태로 판별.
  - N1: 기다리던 다시 읽기는 끝난 읽기 결과를 먼저 반영(같은 부분 중복 읽기 없음). N2: S39 "failed" 문구에 실패한 부분(펜스/집결점)
    표시, 번역 7개 언어(3문장).
  - 확인: tests.bat 383/383, 정적 검사 0 실패, Release 빌드 OK, 앱 시작 시 `qrc:/simple` 경고 0. SITL 미실행(P1 링크 끊김 중 전송 →
    재연결 → Resume, P2 고지연 링크).
  - 다음: (사용자 확인 후) push → `/code-review high 6a092c9e7..HEAD` → "바로 할 일" 3(H10·H11, 진행 전 확인).
- **2026-12-09 (저녁, 최신): 아래 "바로 할 일" 1·2 끝, 커밋 3개 `5ee2fb093`..`1d35a77d8`(로컬, push 전).**
  - 1: `SimpleGeoSource.reread(missingOnly)` = 읽지 않았거나 실패한 부분만 다시 읽음. 새 계획, S39 "failed"/"reading" 탭이 사용.
    편집·unsent 부분은 S39 두 번째 탭에서만 버림.
  - 2: S39 결과 대기 시간이 끝나면 미션이 거부됐어도 `sendUnconfirmed()`(core는 미션 거부 뒤에도 펜스·집결점 전송),
    드론이 바뀌면 대기 중지, `markUnsent()`는 offline이면 무시, S60 `SimpleReference.enumIndexOf`(core "Unknown: n" 제외, 목록 한 번 읽기),
    CLAUDE.md option A 문구.
  - 확인: tests.bat 377/377(새 시험 7개), 정적 검사 0 실패, Release 빌드 OK. 앱·SITL 확인은 안 함.
  - 다음: (사용자 확인 후) push → `/code-review high 30f5ebbe1..HEAD` → 남은 "바로 할 일" 3(H10·H11, 진행 전 확인).
- **2026-12-09 (저녁, 최신): Figma v1.2 비교 버그 수정 시작 — 브랜치 `fix/ui-bugs-2026-12-b`(e68cb6a1e에서), push 안 함.**
  - PR #345 머지 후 dd6d3800b를 기기(서명 APK) + SITL로 확인: 이륙·속도 변경·Go here·RTL·웨이포인트 미션·S91 정상. 새 버그 #41574
    (S23 속도 표시 5 m/s, 실제 WPNAV_SPEED로 비행; 고치는 방식 (a) 드론 값 표시 / (b) 미션에 속도 넣기 — 사용자 결정 필요).
  - 수정(커밋 1개씩, 기기 + SITL 확인): A3 #41519 S39 열 때 맨 위(864e744ed), A6 #41522 첫 점 = 기본 미션 높이(26bc8c2c5),
    B1 #41525 고급 모드면 메뉴와 S44 패널 함께 열림(236585795). S39 목록은 실제 터치로는 스크롤됨(위 "관찰" 해소).
  - Tuleap: 세 버그 In QA(사용자 2026-12-09: Close Date = 수정일, New → In Progress → In QA, 단계마다 코멘트) + Resolved 코멘트.
    Notion 상태 "진행 중". 목록·번호: `aqgc-build/reviews/figma-v12-compare-2026-12-09/FIX-LIST.md`(🔧 = 수정됨).
  - 이어서 B3 #41527 S92 버튼 글자 줄임(SButton fitMin, 한국어 "웨이포인트 %1부터 계속", 0d2dbf4e9), B11 #41535 S84 꺼진 스위치
    트랙(SToggle offColor, f8fa5361b), C17 #41561 모든 SSheet 제목 줄 X(잠긴 시트 제외) + S44 패널 X(7092fead0). 기기 + SITL 확인,
    Tuleap In QA, Notion 완료.
  - 비행 화면 겹침(사용자 "비행 화면 겹침부터"): B14 #41538 배너 폭 = 문구 길이, 지도 버튼·카메라 패널 왼쪽까지만(962135e74),
    B15 #41539 S25 / S29는 카메라 패널 자리에 열리고 S02 / S29는 PiP 위에서 끝남(6e69a9fd8), B16 #41540 S78 더 보기 시트는 레일 오른쪽
    HUD 위, 열 때 맨 위, 레일 버튼 표시·토글(9605008ba). 기기 + SITL 확인(S02는 준비 완료 상태라 S03만 확인), Tuleap In QA, Notion 완료.
    구역 배너: 사용자 결정 (a) — 기본 이름 "map.geojson" 파일이 없으면 오류가 아님(57212890f, B9 #41533도 해결).
    이어서 사용자 "색과 모양도 Figma대로": S34 일시정지 배너(어두운 바탕·주황 테두리·녹색 미션 재개, c3b7841d8), S78 추가 동작
    패널(SActionRow 줄 목록, 비상 정지 3초 누르는 줄, 3e621e0d7). `/code-review high --fix`: 배너 폭 binding loop·긴 문구(7aed58086),
    패널 최소 420 px로 비상 정지 보장(bc5a39040), 숨은 카메라 패널 뒤로(acaf405b2), S84 확인 초기화(0108533cf). SITL에서 비상 정지 줄
    1.2초 무동작 / 3.6초 모터 정지 확인. Tuleap In QA + 후속 코멘트, Notion 완료. PR #349 → feature/simple-ui-v1.2 (머지 안 함). PR 리뷰 2건 수정: 비상 정지 줄을 낙하산 카드 위로·최소 높이는 실제 위치로(d65f8784b), S02는 Figma처럼 PiP 자리를 덮고 목록 전체 표시(02b2751ce); 사용자 요청으로 상세·메시지 패널이 열리면 지도 버튼도 숨김(a5f5dc082), PiP는 그대로(사용자).
  - 결정이 필요한 B19 #41543 / D8 #41570 / #41574는 사용자가 뒤로 미룸(2026-12-09). 다음: FIX-LIST의 나머지를 쉬운 순서로.
  - PR #349는 2026-12-09 머지됨(squash 92459bb11). 이후 새 브랜치 `fix/ui-bugs-2026-12-c`(92459bb11에서, push됨, PR 아직 없음):
    A5 #41521 S60 목록형·비트마스크 선택은 저장을 눌러야 드론에 씀, 비행 중에는 저장 뒤 기존 확인창(80cc46c38). 기기 + SITL 확인
    (LOG_DISARMED / LOG_BITMASK, 비행 10 m 확인창·취소), Tuleap In QA, Notion 완료. 사용자: 2026-12-09 작업은 A5까지.
- **2026-12-09 (오후, 최신): 변경분 리뷰 3회 반복 끝 — 마지막 리뷰 Pass(새 important 0). HEAD `30f5ebbe1`까지 push됨.**
  - 리뷰 이력(모두 `/code-review high`, 변경분만, `--max-findings all`):
    1) `dd6d3800b..3a8b3325a` = important 2 → 수정 `704e7ecb9`..`f806da149`(S39 "edited" 감지, core 집결점 dirty, "unsent" 상태, 다시 읽기 두 번 탭)
    2) `3a8b3325a..f806da149` = important 2 → 수정 `5c5c5c731`..`30f5ebbe1`(펜스·집결점 따로 판단 `rallyFromDrone`, "확인 안 됨" →
       `markUnsent()`, 새 계획은 edited / unsent 목록 유지, core removePoint `break`)
    3) `f806da149..30f5ebbe1` = **Pass**: pre_existing 1, nit 5(아래 "바로 할 일" 1·2). 고칠지 사용자 결정 전에 세션 종료.
  - 확인: Qt Quick 시험 370/370, 정적 검사 0 실패, Release 빌드 OK. SITL(Advanced): 드론 집결점 2개 중 1개 S80 삭제 → S39 주황
    "편집한 것으로 바뀝니다", 행 1회 탭 = 유지, 2회 탭 = 드론 것 2개 다시 읽음(초록). 미실행: 전송 일부 실패·"확인 안 됨"(SITL로 못 만듦,
    단위 시험만), 구역 재시도(서버·키 없음), core removePoint `break`(빌드만).
  - 관찰(미확인): S39 목록이 ui.ps1 합성 드래그·휠로 스크롤되지 않음(#345에서 바뀐 Flickable). 실제 터치에서 확인 필요.
  - 사용자 결정(2026-12-09): degC → °F(core FactMetaData 단위표에 "degC" 행)는 이번에 안 함, 백로그(REVIEW-defect-classes.md 열린 항목).
    Figma 노트 674:8108에 오늘 덧붙인 문단은 그대로 둠("Figma는 참고만" 결정 뒤에도 유지, 사용자 2026-12-09).
  - **바로 할 일(약 1시간, 이 순서 권장. 1·2는 사용자 결정 대기였음: 시작 전에 사용자에게 확인):**
    1. (20분) 리뷰 3 pre_existing: 펜스 읽기만 실패 + S80 집결점 편집 후 "새 계획" → `_rereadGeo()`가 집결점 편집까지 덮어씀.
       고침: 실패한 부분만 다시 읽기(예: `SimpleGeoSource.reread()`에 부분 지정) 또는 편집이 있으면 묻기. 실패 시험 먼저(tst_geosource).
    2. (20분) 리뷰 3 nit 4개 + 문서 1개:
       - S60 `_currentText`: 행·목록이 먼저 `enumIndex`를 불러 core가 "Unknown: n" 항목을 추가함 → 그 항목을 빼고 찾기, 또는 행·목록 호출 정리.
       - S39 noResult 타이머: `_sendFailed`여도 sendPlanComplete를 못 받았으면 `sendUnconfirmed()`.
       - `markUnsent()`: 전송 때의 managerVehicle과 다르거나 offline이면 무시(또는 managerVehicleChanged에서 noResult 정지).
       - `_enumIndexOf`: `f.enumValues`를 한 번만 읽기.
       - CLAUDE.md "S39 rally point height (option A)" 문구를 `rallyFromDrone`(집결점 부분만: 읽기 ok·미편집·파일 아님) 기준으로 고침.
       끝나면 build_rel → tests.bat → static_checks → 커밋 → (사용자 확인 후) push → `/code-review high 30f5ebbe1..HEAD`.
    3. (20분) high 재실행 nit H10·H11(사용자가 처음에 고르지 않은 것: 진행 전 확인):
       H10 `SimpleTetherCard.qml:334` 스테이션 감시 안 할 때 "켜짐 · 0 W 공급" 빨강; H11 `SimpleMissionEditor.qml:349` 집결점 높이
       SStepper 바인딩이 편집 뒤 끊김 + 5 m 미만이 5로 표시. 상세: `aqgc-build/reviews/code-review-max-2026-12-08-round10/high-rerun-2026-12-08.md`.
    그다음: round 10 백로그의 다른 그룹(backlog.json, 그룹 4 서명·드론 식별부터).
  - 도구: `aqgc-build/rallytest.ps1`(setup / app / restore, 환경변수 R3_ADV=1 = Advanced), `rallyset.py`(SITL에 집결점 2개),
    `h7test.ps1` + `h7mon.py`(모드·GPS fix 시각 기록). test1.bat은 PowerShell `cmd /c` 로 실행(bash에서 상대 경로로 부르면 실패).
- **2026-12-09 (오전): high 재실행 H7·H4·H13·H8·H9·H12 + S80·S32 수정, 커밋 8개, #345 위로 rebase(번역 .ts는 양쪽 메시지 모두 유지) 후 push.**
  - 12-08 커밋 45개는 PR #338(`bfabf5b1c`) 위로 rebase 후 push 완료(백업 브랜치 `backup/r10-before-rebase-20261209`).
  - 작업 트리 변경분 `/code-review high` = important 4, nit 3(모두 이번 수정이 만든 것): 전부 반영해 같은 커밋들에 포함.
  - 확인: Qt Quick 시험 359/359, 정적 검사 0 실패, Release 빌드 OK, SITL H7(재부팅 후 첫 3D fix 0.1 s 뒤 Position Hold).
    미실행: H4·H13(구역 서버·키 없음), S60(단위 시험 없음), H7 거부 재시도(SITL이 거부하지 않음 → 단위 시험만).
  - 백업 브랜치 `backup/hr-before-rebase-20261209`(rebase 전).
  - 남은 것: `/code-review high` (이번 변경분) → 리뷰 반영 → 남은 백로그(H10·H11, 그 밖의 그룹).
- **2026-12-08~09 (PR #345, merge됨 `dd6d3800b`): Tuleap UI 버그 수정 브랜치 `fix/ui-bugs-2026-12`(`feature/simple-ui-v1.2`에서).** 2026-12-09 base에 들어온 커밋 45개 위로 rebase(충돌: S39 배터리 행은 반복 구간 안내 + 제품 비행 시간 둘 다 유지, removeAll·S39 행 높이 커밋은 base에 같은 수정이 있어 빠짐). 사용자 결정: UI 버그는
  브랜치 하나, 버그마다 커밋 하나(메시지에 `bug #번호`), 끝나면 PR 하나. 비행 안전 수정만 별도 브랜치.
  - PR #338(EasyGripper)은 2026-12-08 사용자가 병합(squash `bfabf5b1c`).
  - #27680 회랑 매핑 상단 빈 막대 = 클래식 polyline 편집 도구 막대(Basic / Trace / Load KML). 면적 매핑 polygon처럼 Simple UI에서는
    만들지 않음(`ff273d11c`, `QGCMapPolylineVisuals.qml`). 2026-11-20 Resolved 코멘트의 원인(클래식 전송 진행 표시)은 틀렸고 그때 수정도
    없었음 → 바로잡는 코멘트 필요(사용자 확인 대기). 상태 In QA 유지(Reopen은 품질팀). 기기 확인 안 함(이 PC는 Android 빌드만, 장치 미연결).
  - #40942 고급 모드 › 설정 › 장치 › USB 게임패드 › 스틱 보정(S95)의 점이 대기 상태에서 왼쪽 상자는 왼쪽 끝, 오른쪽 상자는 오른쪽 끝에 있음.
    원인: `JoystickConfigController.stickPositions`는 클래식의 두 스틱 한 장(2:1) 그림 기준 비율(중앙 x 0.25 / 0.75). 상자별 중앙 기준으로
    바꾸고 움직임을 x4 / y2로 키움(`5f8684331`, `SimpleGamepad.qml`). 기기 확인 안 함.
  - **사용자 결정(2026-12-08): Figma는 수정하지 않고 참고만 함**(Figma UI 기반 개발). CLAUDE.md 규칙 1 변경.
  - #40943 지도 Provider 선택: 이미 구현(`6757fd0e8`, 2026-12-03 S46, BT03부터) → 변경 없음.
  - #40945 이륙 고도 스테퍼·프리셋 비동기: v1.2 S03에서 스테퍼가 없어짐(`16cfbc693`) → 변경 없음.
  - #40944 More 시트 "속도 변경" 항상 비활성: core APM 플러그인에 멀티콥터 속도 지원이 없었음(`haveMRSpeedLimits` 항상 false, 명령도
    "지원 안 함"). `WPNAV_SPEED` 있으면 사용 가능·최대 = WPNAV_SPEED/100(기준 5 m/s), `MAV_CMD_DO_CHANGE_SPEED` 지면 속도(`81968d888`,
    양쪽 모드). 사용자 결정으로 이 브랜치에 포함. Android 빌드 OK, **SITL 비행 중 확인 안 함**(Guided/Go here에서 속도 적용,
    PosHold에서 거부 메시지 여부).
  - #40947 S39 배터리 "예상할 수 없음"(초록): QGC가 어떤 펌웨어에도 소모 데이터를 안 줌. 사용자 결정 = 제품 비행 시간:
    `SimpleReference.flightTimeMin` 59분(카탈로그 AQUILA 최대, 페이로드 없음), 사용 가능 = 59 × (100 − 배터리 알림 %)/100(기본 30 % → 41분),
    ArduPilot 멀티콥터만. 1개 = 초록 + 분, 초과 = 주황 "미션을 나누세요", 예상 불가 = 주황(전송은 막지 않음). 번역 7개(`afc2cc31f`).
    페이로드 무게별 비행 시간은 회사 자료에 없음 → 실제보다 길게 볼 수 있음(값 조정은 사용자).
  - Tuleap(2026-12-08): #27680은 원인 정정 Resolved 코멘트(상태 In QA 그대로), #40942·#40943·#40944·#40945·#40947은
    New → In Progress(Close Date 2026-12-08, 상태 코멘트 필수) → In QA + Resolved 코멘트 7항목(한/영). `fixed_in`은 아직
    BT02(#37569)로 잘못 걸려 있음 → 다음 이미지 티켓 때 Integrator가 고침. 코멘트의 커밋은 push 전.
  - #9570(EasyGripper 신규 설치 기본 버튼 배정, Show Stopper): 이미 적용 → In QA + 코멘트. `747a14d75`(키 코드 기본 배정, BT03) +
    PR #338 `bfabf5b1c`(Picture/Record·다이얼·R3 모드 전환). 리뷰 수정 뒤 EasyGripper + R3 재확인은 아직.
  - Windows 빌드 진단(Qt Creator clang 코드 모델이 오류로 표시): `#pragma warning(pop, 0)` → `(pop)`(Vehicle.cc·UAS.cc·QGCMAVLink.h),
    STATUSTEXT `strncpy` → `memcpy`(`894be063a`, 동작 변화 없음). MSVC 빌드로는 아직 확인 안 함(사용자 Windows 빌드에서 확인).
  - 드론 연결 상태에서 미션 생성(새 계획·KML 가져오기) 시 `TypeError: removeAll is not a function`(SimplePlanWizard.qml:130·259):
    7차 #5(`c46714118`)가 QML에서 `_mission.removeAll()`을 불렀는데 core에서 Q_INVOKABLE이 아니었음 → 옛 미션이 안 지워지고 고도 모드 설정도
    건너뜀(Windows·Android 모두, 태그 simple_ui_v1_2026120801부터). `PlanElementController::removeAll` Q_INVOKABLE(`core` 커밋, 빌드 OK,
    SITL 확인 안 함). Simple QML이 부르는 MissionController 메서드 19개 모두 invokable 확인.
  - #40947 후속: 영역 매핑 요약·회랑/구조물/LiDAR 설정의 배터리 수와 경고, 웨이포인트 요약도 같은 계산을 쓰게 함
    (`SimpleReference.batteries(mission)` / `usableMin(mission)` 한 곳으로 모음, Simple QML은 batteriesRequired를 직접 쓰지 않음).
  - Windows Debug 빌드에서 구조물 스캔 선택 시 `ASSERT: "last >= first"`로 앱 종료: 빈 외곽선 복사(appendVertices 빈 목록) →
    `QmlObjectListModel::insertRows(count, 0)`. 행이 0개면 begin/end를 부르지 않게 함(core, 상위 코드). Release(Android 포함)는 영향 없었음.
  - S44 고급 패널: SPanel body 여백(24/28) 위에 열이 다시 x/y 24를 더해 "간편 모드로 돌아가기"가 아래 끝에 붙고 오른쪽이 4 px 넘침 →
    열을 body 0,0·전체 폭으로(`SimpleMenuDrawer.qml`). S80 미션 편집 패널도 같은 중첩이지만 높이 고정·좌우 대칭이라 그대로 둠.
  - S39 마지막 행 "드론"이 "드론으로 보내기" 버튼 아래로 겹침: 행 목록(8–9행 × 92 px)이 버튼 위 공간보다 길었음 → 행을 Flickable로
    (보내기 영역 16 px 위에서 끝, 필요하면 스크롤), 보내기 영역의 중복 여백 28 px 제거. 기기 확인 안 함(장치가 드론에 연결 중이라 설치 안 함).
  - S39 가까운 경로에도 "지면 높이 모름"(주황): groundCheck가 단순 항목의 terrainAltitude NaN도 missing으로 봄. 항목은 좌표가 바뀔 때만
    지면 높이를 물어봐서(VisualMissionItem) 이륙 지점 등은 NaN으로 남음 → missing은 구간(leg) 샘플로만 판단(tst_missioninfo 갱신).
    추정 원인이며 기기 확인 안 함. 같은 화면 행 높이: 제목 + 설명 2줄이 테두리 밖 → 높이 = max(92, 글자 + 24).
  - 실기(시흥, 지면 ~10 m, 경로 60 m)에서 S39 "지면 여유" 빨강 + 지도의 마지막 구간(5→1) 빨강: RTL 뒤 귀환 구간을 core가 마지막 지점에서
    **홈 지면까지 내려가는 직선**(Generic, 착륙 10 m 예외 없음)으로 만듦 → 지도 지형이 드론 GPS 홈 고도보다 몇 m 높으면 "지면 아래".
    ArduCopter RTL은 현재 높이 이상 유지 후 홈에서 수직 하강 → 귀환 구간을 마지막 지점 높이로 수평(core MissionController, 양쪽 모드).
  - 2026-12-09 기기(SITL, 서명 APK eb083a8db) 확인: S39 가까운 경로 "지면 여유" 초록, 행 테두리·보내기 버튼 겹침 없음, 전송 OK.
    #40944 속도 변경: Auto에서는 꺼짐(classic showChangeSpeed), Guided에서 3.0 m/s 적용 → Go here 2.9 m/s 유지. 단, Guided 진입 직후
    Go here 전에 적용한 값은 첫 Go here에서 WPNAV_SPEED로 돌아감(추정), 적용한 속도가 RTL에도 남음(3.0 m/s 귀환). Guided/Auto만
    켜는 수정(eede3b391)은 사용자가 되돌림(2026-12-09: 모드별 정확한 정의 필요, 조종기 모드 Loiter/PosHold/AltHold는 DO_CHANGE_SPEED 거부).
  - Figma v1.2(PNG 내보내기, Figma MCP는 View 시트 호출 한도) ↔ 앱 화면 비교: Fly·Plan 끝, Settings·Vehicle setup 진행 중. 결과는
    로컬 scratchpad(이 PR 뒤 수정 목록으로 정리 예정). 주요: S31 HUD 탭이 지도로 통과(Go here 메뉴), S29 알림 카드·탭 없음, S08 중복도
    숨김(Manual 카메라), S39 목록이 스크롤된 채 열림, S80 목록 4.5행·"secs", S23 새 점 50 m 고정(S107 기본 높이 무시).
  - 사용자 결정 2026-12-09: 지금까지 커밋으로 PR(→ feature/simple-ui-v1.2) 먼저, merge 뒤 비교 결과 수정 이어서.
  - PR #345 (`fix/ui-bugs-2026-12` → `feature/simple-ui-v1.2`, merge 안 함). 이 브랜치 PR은 빌드 CI 없음(Claude Code Review만).
    리뷰 4건 수정·답글·resolve(4186f81b0..8c5dcca57, Android 컴파일 OK): RTL 귀환 수평선은 멀티로터만(고정익·VTOL은 기존 경사선),
    속도 변경을 플러그인에서 WPNAV_SPEED 이하로 제한 + S78 min(speed, 한도) 표시·전송, S39 배터리 문구 "페이로드 없이"(탑재 시
    비행 시간은 승인된 수치 없음 → SimpleReference.usableMin()만 바꾸면 됨), S39 지면 높이 모르는 점은 샘플 있는 구간이 닿지
    않으면 다시 missing(테스트 2건).
- **2026-12-08 (4): My zones 무결성(클래스 15) 수정 끝, 로컬 커밋 45개 push 안 됨(GitHub 연결 끊김 `Connection was reset`, 2회 실패).**
  - 사용자 요청 "My zones 무결성 클래스 이슈 모두 수정": high 재실행 H1·H2·H3·H5·H6 + 재실행 2의 My zones 항목 전부,
    `9e00fe4e3`..`654dc39c9`(+ 이 문서 커밋). 결과 표·수정 상태: `aqgc-build/reviews/code-review-max-2026-12-08-round10/high-rerun-2026-12-08.md`.
    규칙: `SimpleMyZonesFence/outlines`의 모든 다각형이 목록에 있어야 함(S32에서 지운 것은 `.../removed`), 아니면 "확인 안 됨" →
    펜스 전송 전부 차단, 지도·검사에는 캐시 + 파일 + 드론 outline에서 복원한 구역을 모두 유지. S32는 확인 안 됨이면 편집·업로드 잠금,
    Repair = 읽은 것 + 캐시(+ .bak) + 드론 구역, 쓰기 실패 시 원래 파일 복원. 펜스를 못 읽었으면 업로드 -4.
    로그 시험 `aqgc-build/mztest.ps1` + `mzcase.py`(ok, h1, h3, h5, h5b, h5c; `runs/mz_20261208`, ini 해시 복원 OK). Qt Quick 345/345, 정적 검사 0.
    Figma 674:8108 노트 2개 추가. 앱 미확인: H2(저장 폴더 변경 중 복사 대기), H6, 펜스 전송 확인/실패 경로.
  - `/code-review high a01ccbbe7..HEAD`(재실행 3, My zones 2차 수정 검증)는 결과 없이 중단(사용자가 작업 종료).
  - **다음(순서):** ① `git push origin feature/simple-ui-v1.2`(네트워크 확인 후) ② `/code-review high a01ccbbe7..HEAD` 다시 실행 →
    결과를 위 high-rerun 파일과 backlog.json에 비교해 "새 / 기존" 보고 ③ 남은 nit·항목: S32 "Read again" 뒤 S39 펜스 행이 펜스를 다시
    읽기 전까지 빨강, H4(구역 재시도가 지도 영역을 요구), H7(#9225가 재부팅 전 모드로 판단 — 재실행 2에서 important), H8–H13,
    S80 편집 뒤 S39 집결점 주의 ④ 그 다음 백로그 그룹 4b–4d와 나머지(아래 (3) 참고).
- **2026-12-08 (3): code-review 10 백로그 수정 중, 로컬 커밋(push 전, 마지막 `eb93a7814`).**
  - high 2~4차 important 수정 + 그룹 6(설정·파라미터 7건) 수정: `cba374a4e`..`eb93a7814` (Core CompassMot ACK, S81 스틱 trim,
    S60 비행 중 확인·재시작은 pendingWrites 후, S87 다른 기종 파일 미선택, #9225 재부팅 후 재판단, 테더 0 W 이륙 차단, 번역 7개 언어).
    tests.bat 345/345, static_checks 0 실패. 앱·SITL 미확인: S60 비행 중 확인 창, 재시작 대기, 테더 0 W, CompassMot(SITL이 끝에서 죽음).
  - 사용자가 `/code-review high`를 백그라운드로 실행한 상태에서 세션 종료: **다시 시작하면 그 리뷰를 다시 돌리고**(결과는 남지 않음)
    백로그(`aqgc-build/reviews/code-review-max-2026-12-08-round10/backlog.json`)와 비교해 "새 / 기존"으로 나눠 보고.
  - 남은 일: high-4에서 미룬 항목(REVIEW-defect-classes.md "open (fix later)"), 백로그 그룹 4b–4d와 나머지, S39 파일 계획 지면 여유 오탐.
- **2026-12-08 (2): code-review 8차(max, Fail 15건) 전부 + 잘린 10건 중 9건 수정, 로컬 커밋(push 전).** 현재 시험 빌드는 여전히 태그
  `simple_ui_v1_2026120801`(`40a394b8f`, CI 성공). 결과 파일: `aqgc-build/reviews/code-review-max-2026-12-08-round8/round8.md`.
  - 8차 15건(`38ef66e9f`..`8b590b334`, 한 건 한 커밋; #8·#11, #1·#2·#15는 한 커밋): #12 S39 드론 연결 시 드론 홈만(없으면 주황, 내 V5-b 회귀),
    #7 CompassMot 페이지 닫힘에도 ACK(V16-b 누락 경로), #4 Go here 중 S38 금지, #5 링크 끊김 중 Resume·Go here 카드·구역 배너·S78 비활성,
    #6 경로에서 ROI 제외·LOITER_TURNS 반경 팔각형, #3 S39 "펜스와 집결점" 행(파일 열기로 바뀌면 주황), KML 실패 시 미션만 지움,
    #10 테더 드론 Go here 케이블 경보 길이 밖 거부, #9 S50 배너(명령 보냄 / 자동 착륙 안 보냄) + 거부 사유 빨강 토스트,
    #13 S86 쓰기 확인 전 재시작 금지·S83 3 확인 뒤에만 완료·S70 pendingWrites로 판단, #8 같은 구역 요청 중복 금지·마지막 적용보다 새 응답 사용,
    #11 파일로 바꾸면 온라인 요청 중단, #1 페어링된 드론의 서명 없는 비자동조종 컴포넌트는 비행 상태 메시지 거부,
    #2 페어링 sysid의 다른 키 패킷은 모든 링크에서 거부, #15 Vehicle 제거 시 sysid 잊음(tst_signing 갱신), #14 카메라 로그인은 입력 때 호스트에만.
  - 잘린 항목(`d98d194a2`..`2a8552335`): RT-4 S39 지면 확인에 측량·스캔 내부 구간, RT-5 S80 짐벌 각도 = 1000(GIMBAL_MANAGER_PITCHYAW),
    F4b 착륙·귀환 중 구역 배너 Return home 없음, C1 미션 시작 지연 중 취소되면 메시지, C3 조이스틱 스로틀 중심이 끝이면 중간을 중심으로,
    F5 superseded 항목이 가져간 ACK를 새 명령이 사용, L2 중복/뒤바뀐 패킷은 손실로 안 셈(core MAVLinkProtocol), L4 손실 창 단조 시계,
    T3 "Additional errors" 닫으면 메시지 목록. Figma 674:8108에 "코드 리뷰 8" + "잘린 항목" 노트 추가.
  - **L3 결정(사용자 2026-12-08): RC RSSI 0 = 신호 없음.** 링크 항목 "약함"(주황), C2 링크 품질 위험; 255 = 보고 안 함. 함께
    RC_CHANNELS_RAW의 255(보고 안 함)가 100 %로 바뀌던 것도 고침. 시험 317 통과.
  - 빌드 OK, Qt Quick 시험 317 통과, 정적 검사 0 failures. SITL 스모크(`aqgc-build/r8test.ps1`, `runs/r8_20261208`, ini 해시 복원 OK): 연결·준비 완료,
    링크 경고 없음, 새 QML 오류 없음. 개별 SITL 시험은 아직: #4/#5(비행 중), #9(테더 스테이션 없음), #13(S83/S86/S70), #8(AA 키 없음), #14(RTSP 카메라 없음), F5.
  - 남은 것: #11 경계 — 이미 받은 온라인 응답의 작업 스레드가 파일로 바꾼 직후 구역을 추가할 수 있음(작은 창). #3 파일의 펜스·집결점을
    드론 것으로 유지하는 선택은 없음(알림만).
  - **다음: push·태그(사용자) → L3 결정 → code-review 9차.**
- **2026-12-08: code-review 7차(max, Fail 15건) 수정 + 잘린 7건·기존 버그 2건 수정, 모두 로컬 커밋(push 전).** 브랜치 `feature/simple-ui-v1.2`.
  - 7차 15건: 한 건당 한 커밋(#8·#9는 한 커밋), Figma 노트 674:8108. SITL 확인 #1·#10·#15·#8. 미시험 #3·#11(게임패드), #4(래치된 페일세이프),
    #7(위조 링크), #9(AA 키 없음), #12, #13(비행 중), #14(Go here 두 번), #2·#5·#6.
  - **개발자 PR #336**(`dec76c9c5`, 센서 보정 시작 거부·무응답·가속도계 취소, bug #40946)이 원격에 먼저 들어와 있어 7차 커밋을 그 위로 rebase
    (충돌은 `APMSensorsComponentController.h` include 1줄; 백업 `backup/r7-before-rebase-20261208`). 겹친 부분은 `0c86df268`로 맞춤:
    `abortCalibration()`(7차 #12)이 #336의 40초 응답 타이머와 나침반 probe·시작 대기도 끝냄.
  - 잘린 7건(확인된 important): V19-b S02 배터리 값 없음 = 주황(`ad27fcb60`), V5-b S39 마지막 점 → 집결점 구간·계획 홈 사용(`33e9c5b03`),
    V19-a 펜스 = FENCE_ENABLE · 드론 보고(SYS_STATUS) · RC 펜스 스위치(`27b83a468` core, `d50ad86ec`), V11-b 링크 보호를 드론(sysid)별로(`7e2080cf3`),
    V3-b 파일 필터 패턴은 번역 밖(`72387cc33`), V3-a S54 "케이블이 이만큼 풀리면 경보"(`00bbb82db`). V15-a는 7차 #11에서 이미 고쳐짐.
  - 기존 버그 2건: V16-b CompassMot "멈추고 저장"은 드론 확인(최종 ACK, 또는 상태 멈춤 + 시동 꺼짐)까지 ACK 재전송, 6초 뒤 실패 안내
    (`56a12d6b5` core, `ff34ee121` S85 "멈추는 중…"), V17-b 기체 변경 시 진행 중 로그 다운로드 정리(`245cc264b`). 번역 `d9e8ed0bc`.
  - Figma: 674:8108 노트 끝에 "Code review 7 — cut items and pre-existing bugs (2026-12-08)" 추가. 빌드 OK, Qt Quick 시험 312 통과, 정적 검사 0 failures.
  - **SITL 확인(2026-12-08, `aqgc-build/r7ctest.ps1`, 폴더 `runs/r7c_20261208`, ini 복원 해시 일치)**: V19-b 통과(BATT_MONITOR 0 → S02 주황),
    V19-a 통과(FENCE_ENABLE 0 + RC9_OPTION 11 + FENCE_ALT_MAX 60 → S03 "최대 58 m", 상태 줄 펜스 꺼짐), V16-b 통과(S85 멈추고 저장 → 0.3초 안에
    드론 최종 ACK로 결과 단계; 그 뒤 SITL은 기존대로 CompassMot 종료 시 죽음), V5-b는 `MissionInfo.rallyLegs` 단위 시험(`7e8bf1fa4`)으로 확인.
    미시험: V16-b ACK 유실 재전송 경로, V17-b(로그 다운로드 중 기체 변경), V11-b(한 포트에 드론 2대), V3-b(Android 파일 대화상자).
    시험 중 발견: S78 고급 값 "NaN V / NaN A" → "—"(`6db902e03`, Figma 노트 한 줄). Qt Quick 시험 313 통과.
    PLAUSIBLE로 남긴 3건(V2-b Enpulse 대역 ACK, V13-b, V15-b 조이스틱 샘플 묶기)은 하지 않음.
  - **다음: push·태그(사용자) → code-review 8차.** 그다음 CLAUDE.md 14번 순서(펜스 contingency·GeoCage → 페이로드 → 설정).
- **2026-12-07 (4): EasyGripper adb 튜닝 시험 끝, 수정 PR #338(`fix/eg-joystick-defaults` → `feature/simple-ui-v1.2`, 2026-12-08 병합 `bfabf5b1c`).**
  - 시험: 요청서 범위 T1–T18 모두 완료(T1 부분 합격, 나머지 합격) + T19 참고. SITL(T1–T5, T12–T18) + Aquila 실기 + R3(T8–T10, T14, T15).
    결과 = `custom/docs/TASK-easygripper-adb-tuning.md` 6장. 요청자 회신(README·캡처·logcat)은 사용자가 메일로 보냄(저장소 밖).
  - PR #338 커밋 4개: 결과 문서, Picture(SYSRQ)/Record(MEDIA_RECORD) 기본 배정 바로잡기(예전 배정은 한 번 자동 교정),
    다이얼 가상 버튼(피치 Up/Down, 요 Right/Left) 기본 배정, R3에서 Picture/Record 키가 AVIATOR 키처럼 모드 전환
    (녹화 중 Picture = 반응 없음). 사용자가 EasyGripper + R3에서 정상 동작 확인(로컬 서명 빌드, 양산 패키지 이름).
  - 알게 된 것: R3는 다이얼 **축** 경로(GimbalController / PayloadManager)로는 움직이지 않음(로그 `active gimbal is nullptr`는
    GimbalController 쪽이라 무해). 버튼 경로 = QGCCameraManager → CodevCameraControl, RC 1500 ± 300, 속도는 R3 카메라 설정
    Gimbal Speed(`GB_SPEED`). Record 키는 ROM이 양산 패키지 `org.Agosdyne.alesqgc`에만 넘김(CI 패키지는 화면 녹화 창, Tuleap #41000).
  - 남은 것: `tst_joystick.qml` 데스크톱 실행, 리뷰 수정(`609404098`, 확인된 EasyGripper에서만 기본값, 다이얼은 가상 버튼 경로만) 뒤 EasyGripper + R3 재확인, Gremsy 기체 다이얼(버튼 경로만),
    요청자 결정(RTL 해제 시 Position Hold 고정, 스로틀 모드 0 원인, "Locate Copter alarm", BUTTON_14 눌림).
    PR이 `feature/simple-ui-v1.2`로 가면 Windows·Android CI가 돌지 않음(Claude Code Review만) — APK는 태그 빌드 필요.

- **2026-12-07 (3): push·태그 완료, 고전 전용 기능 구현 시작.** 브랜치 `feature/simple-ui-v1.2`, 모두 push됨(작업 트리 깨끗함, 사용자 그림 2개·`.claude/`만 미추적).
  - 태그 `simple_ui_v1_2026120701`: Android 실패(Vehicle.cc set-home 람다 `comp` 캡처, clang -Werror) → `c356a2e51` 수정 →
    **태그 `simple_ui_v1_2026120702`(`c356a2e51`): Windows·Android CI 성공 = 현재 시험용 빌드.** 파일·SHA256SUMS: `aqgc-build/builds/simple_ui_v1_2026120702/`.
    이 태그에는 S121·S46까지 들어 있고, S19·S122는 태그 뒤 커밋(다음 태그에 포함).
  - 체크리스트 클래스 16 비행 안전 항목 진행(각각 Figma 먼저, v1.2 페이지):
    **S121 지오펜스 상태**(`b9e1db3a5`, Figma 676:8198): 상태 줄 5번째 "펜스" 항목(켜짐 / 꺼짐 / 확인 / 이탈, SYS_STATUS geofence 비트 → 없으면
    geoFenceActive), 누르면 최대 고도·거리·폴리곤·펜스 동작·이번 연결 이탈 횟수. SITL 확인(FENCE_ENABLE 0 → 주황 꺼짐, 1 → 초록 켜짐 (드론)).
    **S46 구역 경고 거리**(`e88a3271a`, Figma 678:8175): 고전 GeoAwareness alarmDistance 40–500 m 스테퍼. 시험만, 앱 화면 미확인.
    **S19 미션 진행 카드 + S122 웨이포인트부터 비행**(`6f57ae0fe` Core: 미션 항목 탭 → `simpleWaypointClicked`, `d16bca2e3`, Figma 679:21·S122b 683:102·S19 386:56756):
    카드 = 계획 이름 · 웨이포인트 i/n, 진행률 (i−1)/n, "약 m분 남음"(계획 시간 × 남은 비율), 미션 일시 정지 · 건너뛰기("고도 변경"은 없음, 2026-11-16 결정).
    지도 항목 탭 / 건너뛰기 → S122 시트(앞 = 건너뛴 지점 안내, 뒤 = 다시 비행, 일시 정지 = 재개 시 그 지점부터), 밀어서 확인 → actionSetWaypoint.
    지상 탭 = 안내 토스트만. SITL 확인: 비행 중 4번으로 이동, 일시 정지 문구, 지상 안내. 시험 `tst_waypointsheet.qml`, Qt Quick 시험 311 통과.
  - **C2 링크 품질 경고(S123 / S123b, 사용자 2026-12-07 "지원")**: core `Vehicle::_updateLinkQuality` 다시 켬(PR #180이 끈 이유 = 연결 전체 누적 손실).
    최근 5초 손실(30패킷 이상, `linkLossRecentPercent`), RADIO_STATUS RSSI는 SiK(dBm)만, 아니면 RC RSSI %; 약함 10 % / -90 dBm / RC 40 %, 매우 약함
    25 % / -100 dBm / RC 20 %, 해제는 6·18 % / 3 dB / 5 % 더 좋아져야(깜빡임 없음). STATUSTEXT 없음. Simple: 상태 줄 링크 "약함"/"매우 약함",
    비행 중 배너(원인 = 손실 6 % 이상이면 손실, 아니면 조종기 신호), 매우 약함이면 "귀환"(S33), S27 "패킷 손실 (최근 5초)" 행. Figma S123 684:8370,
    S123b 684:8699. SITL(RSSI_TYPE 2 · RSSI_CHANNEL 8, RSSI_CHAN_HIGH로 % 조절: SITL ch8 = 1800, RC override는 AP_RSSI에 안 들어감)에서
    80 → 10 → 21(매우 약함 유지) → 29(약함) → 41(약함 유지) → 80(해제) 확인. 패킷 손실 경로와 SiK dBm 경로는 SITL에서 못 만듦(ArduPilot이
    RADIO_STATUS를 다른 링크로 안 넘김) → 실제 무선기로 확인 필요. 주의: ArduPilot RC RSSI 0–254 → % 변환은 APMFirmwarePlugin이 이미 함.
  - **다음: 사용자가 code-review max 실행(2026-12-07 요청)** → 지적 수정 → 펜스 contingency 입력·자체 시험(GeoFenceController cv*, geoFenceSelfTestReport)
    + GeoCage 편집기(#121) → 페이로드 → 설정 → 첫 조사 나머지.
- **2026-12-07 (2): 5차 잘린 21건 모두 끝남, 커밋 `521365b4f`..`f782f2aeb`, push 완료(12-07 (3) 참고).** V25·V38은 5차 #10·#8에서 이미 고쳐짐.
  A: **V10**(S03 최소 이륙 고도 PILOT_TKOFF_ALT, tst_takeoff), **V18**(`SFactLoader`, 정적 규칙 12, 체크리스트 클래스 17, tst_factloader; 실제 2대 SITL은 안 함),
  **V08**(꼭짓점 3개 My zone 비행 중 경고, SITL 확인), **V17**(펜스 스위치/자동 켜기 드론은 폴리곤 비트만, SITL 확인), **V13**(S82, tst_radioreverse),
  **V19·V21**(서명 보호 = 송신자 sysid 단위, 브리지 PING 허용, 채널 0 시각을 드론 시각으로; tst_signing; SITL 페어링 시험은 안 함),
  **V04**(비상 정지가 대체한 명령을 조용한 항목으로 남겨 늦은 ACK를 받음, ACK 없는 비상 정지는 HEARTBEAT disarmed면 성공; SITL 화면 시험 안 함),
  **V05**(카메라 링크는 primary 선택 전에 commLost 표시). B: **V39**(숨은 이륙 고도 ≤ 최대 고도), **V37**(보정 잠금은 페이지와 함께 끝남, 45 s 무응답이면
  "Stop waiting"; 앱 화면 시험 안 함), **V31**(S47 운영자 번호를 저장 없이 검사, core `isEUOperatorIDValid`), **V06**(거부된 Simple 계획은 dirty 유지),
  **V34**(DO_GIMBAL_MANAGER_PITCHYAW는 ArduPilot 멀티콥터 4.3+만, 버전 모름 = 사용), **V33**(currentPlanFile을 QString으로), **V23**(NTRIP 표 소켓 람다 context = this,
  소멸자에서 소켓 먼저 정리). C: **V27**(주소 칸 reset), **V30·V24**(QGCVideoStreamInfo::uri()는 로그인 정보 없음, 카메라가 보낸 로그인은 VideoManager 메모리에만,
  저장된 Camera sign-in이 없을 때 같은 호스트에만), **V20**(파라미터 로딩 중 Align = 짐벌 매니저), **S1**. Figma 노트 674:8108에 V37·V39 추가.
  빌드 OK, Qt Quick 시험 302 통과, SITL 앱 시작 경고 없음. 시험 도구: `aqgc-build/r5ctest.ps1`(setup | app | restore), 폴더 `runs/r5c_20261207`.
  **다음(사용자 결정 2026-12-07): 고전 전용 기능 구현** — 체크리스트 클래스 16 마지막 줄, NextVision·불필요 목록 제외. 순서: 비행 안전(C2 링크 품질 경고,
  비행 중 펜스 상태, contingency 입력·자체 시험 + GeoCage, 경보 거리, 미션 중 웨이포인트 지정) → 페이로드 → 설정 → 첫 조사의 나머지. 각각 Figma 먼저.
- **2026-12-07 01:15: code-review 6차(로컬 `aqgc-build/reviews/code-review-max-2026-12-06-round6.md`) 수정 중 — 로컬 커밋 25개 `1ff116963`..`e228a159d`, push 전**
  (마지막 push = `e4ba4bca0`). 사용자 순서: 회귀 #1·#2·#11 → 비행 안전 #3·#7·#8·#6·#10·#5·#4·#12 → #13 Doodle 삭제 → #15 → #9 낙하산 → 5차 잘린 21건.
  **끝남: #1·#2·#11·#3·#7·#8·#6·#10·#5·#4·#12·#13·#15·#9.** 결함 클래스 체크리스트 `custom/docs/REVIEW-defect-classes.md` 12–16, 정적 규칙(MUST_REACH 등) 0 failures, Qt Quick 시험 279+ 통과.
  - #13: Doodle Labs 무선기 지원 삭제(사용자 결정). 시작 시 남은 doodle 설정·SecureStore 값 1회 삭제. S22·S66 Figma 반영.
  - #15: S39 "지면 여유" 행(빨강 = 지면 아래, 주황 = 지면 높이 모름), S23 프로파일이 구간별 지형 표본을 그림. 앱에서 초록 상태 확인(빨강·주황은 단위 시험만).
  - #9: S120 낙하산(Figma 672:8016, 노트 672:8321). CHUTE_ENABLED 켜진 드론: S118 시트 → "비상 조치" + "낙하산 펼치기"(3초), 고급 모드 S78 More에도 같은 카드.
    SITL(CHUTE_TYPE 10, SERVO9_FUNCTION 27, SIM_PARA_ENABLE 1, SIM_PARA_PIN 9): 30 m에서 펼침 → 토스트·모터 정지·"PreArm: Chute is released"(재부팅까지 시동 불가, `sitl.py reboot` 추가).
    클래스 16 정리에서 고전 UI와 함께 없어진 기능 목록(NextVision DragonEye 조종, Gremsy Lynx 속도·정지, 비MAVLink 카메라 촬영·녹화, 광류 패널,
    지형 로딩 표시, 펜스 파라미터 누락 배너, RC→파라미터 튜닝, 부트로더 플래시)은 **사용자 결정 필요**(체크리스트 16 표).
  **다음(이어서 할 일): 5차 잘린 21건**(목록: 로컬 `aqgc-build/reviews/code-review-max-2026-12-06-round5-verdicts.md`·`round5.json`) → push·태그(사용자) → code-review 7차(`--max-findings all`).
  주의: `src/main.cc`의 TEMP-DIAG 변경은 **절대 커밋하지 말 것**(6차 #14). 시험 ini는 `r5test.ps1 restore`로 되돌림. 테스트 SITL 파라미터(CHUTE_*)는 `sitl.sh run`(-w)으로 초기화.
- **2026-12-06 (3): code-review 4차(전체 브랜치 대상, Fail 15건 + 한도로 잘린 7건) 모두 수정, 로컬 커밋 `6bf5b9b8a`..`d887f0429`(27개) — push 전(사용자 확인 필요)**.
  사용자 순서: #8·#13·#14 → #1·#2·#11·#10 → #3·#4·#5 → #6·#7·#9·#12·#15 → 잘린 7건(모터 시험 순서, 새 계획 파일 이름, 작업 카드 덮어쓰기 확인,
  이름 바꾸기 미리보기, Enpulse 대역 변경, 조이스틱 "No Action", 서명 키 변경 시 모든 기체 armed 확인). Figma 노트는 v1.2 페이지 x2000/3000, y27480–29450.
  SITL·앱 확인 통과: #1(확인된 미션만 시작), #3(미션 0 / 펜스 4 / 집결점 1 유지), #4(*_TOTAL 체크 해제·0개 전송), #5(S39 집결점 빨강·보내기 막힘,
  S80 빨간 행), #6(이륙 2·서베이 3–49·귀환 50), #7(SIGSTOP 링크 끊김 → 2단계, 재연결 후 드론 값 3 읽고 끔, 취소 시 0), #9(PX4 계획 빨간 Drone 행,
  미리보기가 계획 기체를 안 바꿈), #11(20 m → 15 m), #12(페이지 다시 열어도 되돌리기 유지), #14(ini·로그에 계정 없음, SecureStore로 이동),
  #15(카메라 로그인 표시, 삭제 후 ini·백업·메모리 모두 비움), 새 계획 이름·덮어쓰기 확인·이름 바꾸기.
  미시험: #10(e-stop 해제 재전송, 장비 필요), #2(armed 잠금은 코드만), #8 KML(파일 대화상자), 모터 시험 순서, Enpulse(무선 장비 없음),
  조이스틱 "No Action"(EasyGripper), 다중 기체 서명 키. S80 지도는 보낸 마우스 메시지로 이동·확대가 안 돼 금지 구역 탭 거부는 같은 판정(`zoneAt`)의 빨간 행으로 확인.
  부수: 미션을 지우면 ArduPilot "Mode requires mission"이 S02 "센서 (나침반, IMU)" 행에 분류됨(기존 표시 문제, Low 후보).
  주의(도구): `git apply --unidiff-zero`로 hunk 일부만 스테이징하면 순수 삽입이 엉뚱한 줄에 들어감 → 되돌려 다시 커밋(`aqgc-build/hunks.py`는 인덱스 텍스트에 직접 적용).
  다음: push·태그 여부(사용자), code-review 5차.
- **2026-12-06 (2): code-review 3차 9건 수정(사용자 순서 #1·#9·#11·#10·#13·#2·#3·#14·#15), 로컬 커밋 `ffbb39fe2`..`1554e4c5f` — push 완료**.
  SITL·앱 확인: #1 AMSL 측량 차단, #9 미완성 항목 차단, #11 고도 시트 자동 닫힘, #10 큰 구역 150 m 접근 경고, #13 드론 없이 펜스 계획 열기,
  #3 파라미터 파일 `# Unit:`(uid2)·다른 드론 파일 보정값 체크 해제, #15 URL 안 계정 → 보안 저장소 이동·로그/ini에 없음·S64b 지우기.
  미확인: #9 지형 로딩 중 상태, #14 시리얼 링크(EasyGripper T20 값 필요), #15 실제 카메라 로그인(RTSP 서버 없음), #2는 코드·정적 검사만.
  Rajant는 UI 없이 기본 비밀번호 삭제(없으면 로그인 안 함). Figma S64b 651:62 + S66 문구. **노출된 비밀번호(RTSP 카메라·Rajant·이전 NTRIP)는 장비에서 바꿔야 함.**
  남은 3차: #4·#7·#8 → code-review 4차.
- **2026-12-06: code-review 3차(HEAD a0bae2f0f, Fail 15건) 중 EasyGripper 조이스틱 3건 수정·push·태그 `simple_ui_v1_2026120601`**
  (`9ecc0e3d2` #6 M은 RTL·Smart RTL·AutoRTL·Land에서 2초, `b35742da1` #12 다이얼 축 보정 범위, `b0529c191` #5 비상 정지 조합은
  EasyGripper로 확인된 장치만(isExternal false 또는 EG 빌드), `614d83918` 판정을 `JoystickHelpers.h`로, `f8b6093bb` `tst_joystick.qml` 9/9).
  SITL: Windows 앱 + 가상 Xbox 패드(ViGEmBus + vgamepad, `aqgc-build/vpad.py`·`joyini.py`·`joytest.py`) 19/19 통과
  (2차 #13 T12b 포함). #5·#12 복구는 Android 전용 → 월요일 실기 T19·T8. 개발자 요청서(claude.ai Docs)도 새 태그·T19로 갱신.
  남은 3차 지적 12건(로컬 `aqgc-build/reviews/code-review-max-2026-12-05-round3.md`)은 다음 작업. `tst_controls` 4건 실패·`tst_gohere` mock 누락은 기존 문제.
- `feature/simple-ui-v1.2`: 4차 수정 27개 커밋이 origin보다 앞섬(push 전). 작업 트리 깨끗함
  (미추적 `controller_stop_EN.png`·`controller_stop_KO.png`는 사용자 그림 — 공개 저장소라 커밋하지 않음).
- **태그 `simple_ui_v1_2026120501`(`7996cce41`): Windows·Android CI 성공** — 현재 QA·EasyGripper 시험용 APK.
  `7996cce41` = 2차 #1 ESC 수정의 회귀 수정(Start가 ESC_CALIBRATION 3을 쓰자마자 SimpleRoot 가드가 0으로 되돌림 → 시트를 먼저 "진행 중"으로).
- **0-a "다음 순서" ①·② 끝남 (12-05)**:
  ① 펌웨어 RC override 수정 SITL 재확인: 6가지 경우 모두 기대대로(결과·세부는 로컬 `aqgc-build/reviews/code-review-max-2026-12-04-round2.md`,
  패치 `aqgc-build/patches/fw-rc-override/`, 3커밋). 펌웨어 팀 전달 여부는 사용자 결정.
  ② 2차 수정 SITL 확인: 1(회귀 수정 후)·2·3·4·5·7·9·10·11·12·14·15 통과. 미시험 = 8 Rajant(장비 없음), 13 조이스틱(게임패드 없음 → EG 실기 T12b),
  10의 armed 잠금(e82e4685e). 부수 발견: 앱 연결 중 SITL 재시작 직후 SITL PANIC "Location cannot be (0,0,0)" 1회(재현 안 됨,
  로그 `aqgc-build/runs/r2_20261205/sitl_panic1.log`·`app5_panic1.log`) — 앱이 갓 부팅한 FC에 위치 0을 보내는지 확인 필요.
- **EasyGripper 실기 튜닝 (월요일 2026-12-07, 개발자에게 요청)**: 저장소 `custom/docs/TASK-easygripper-adb-tuning.md`(APK 태그·T12b·FC 재부팅 반영),
  요청서는 claude.ai Docs "EasyGripper 조이스틱 adb 튜닝 작업 요청 (2026-12-07)"(사용자 계정, 비공개). → 2026-12-07 시험 끝(위 (4)).
- 남은 일: ③ code-review 3차(사용자 실행), SITL PANIC 확인, 메모리 화면 이동 60분 시험, PR #311 설명 갱신
  (v1.2 브랜치는 PR 없음 — 만들지는 사용자 결정).
- 로컬 도구 묶음: `works\aqgc-claude-code-handoff_2026-12-05b.zip`(aqgc-build 스크립트 + `tools\`·`reviews\`·`patches\`(펌웨어 패치 포함);
  빌드·결과·백업 폴더 제외). `reviews\`·`patches\fw-rc-override`는 비공개 기록이므로 이 zip은 공유하지 마세요.
  새 PC의 WSL에서 펌웨어 수정 브랜치가 필요하면 `~/APM-Z01.08`(z0108-main)에서 `git checkout -b fix/rc-override-failsafe && git am <패치>`.

**0-a. 바로 이어서 할 일 (2026-12-04 10:00 기준, `feature/simple-ui-v1.2`; 이후 push·태그 완료 — 0-0 참고)**
- **1차 수정 SITL 확인 (02:00)**: 1차 15건 중 2·3·5·6·7·8·11·13 통과. 1(조이스틱 RTL 2초)은 게임패드가 없어 미시험.
  그때 찾은 것 3건 수정: 공중 비상 정지 뒤 결과 카드가 "미션 완료 100 %"(`7b4d8bf78`), NTRIP·시리얼 RTCM 소스가 같은
  설정 그룹 "RTCM"의 port를 덮어씀 → 시리얼은 `RTCMSerial`, 한 번 옮김(`20d474d2c`), S32 업로드 문구(`19abe70bf`, 번역 `8be1a0640`).
- **50분 스트레스·이상 시험 (02:39–03:25, 8be1a0640)**: 앱 종료·멈춤 0, SITL 강제 종료 2회 모두 자동 재연결, 유효 비행 시나리오 12/12 통과.
  상태 줄 null 차량 TypeError 1건 → `6b63a97e4`(표시만). 시험 도구 보완 필요: "Internal errors" 뒤 SITL 재시작, 이륙 못 한 시나리오는 SKIP,
  재연결 전 소켓 닫기, ui.log tail 금지(Windows 잠금).
- **code-review max 2차 (8be1a0640까지) = Fail, important 15건** → 14건 수정(`d3e971d41`..`860f33f73`, 번역 `2d2e16a21`). 빌드만 함, **SITL 재확인 안 함.**
  | # | 커밋 | 내용 |
  |---|---|---|
  | 1 | d3e971d41 | ESC 보정 취소가 안 닿으면(USB 뽑음·UDP 유실) ESC_CALIBRATION 3 남음 → 앱이 "대기 중"으로 기억, 다음 연결마다 0으로 되돌림 |
  | 2 | 896abe2ea | 새 플랜은 홈 기준 높이(AMSL 플랜을 연 뒤에도), S39는 다른 높이 기준 거부 |
  | 3 | d5098cde4 Core · 6837b2165 | 로그 다운로드 화면을 닫거나 기체가 바뀌면 링크 끊김 검사 복구, armed면 목록 자동 요청 안 함 |
  | 4 | e2a236aae | 다른 등급의 큰 구역 안의 금지 구역을 중복으로 버리지 않음 |
  | 5 | 1c3d9e654 | 드론에서 읽은 My zones 다각형(int32 절삭) 다시 찾음 |
  | 6 | – (앱 아님) | 아래 "펌웨어 RC override" |
  | 7 | 3fa5ebeb8 | CompassMot 측정 중 시트를 Esc·Back·탭으로 못 닫음(`SSheet.locked`) |
  | 8 | 56924696e Core | Rajant BCAPI 길이 검사(무한 루프) |
  | 9 | 639e4ff07 | 공식 구역 자료가 없는 곳은 S02·S39에 "구역 자료 없음" 주의 |
  | 10 | 1ec12b0c4 Core · e82e4685e | 앱 설정 초기화가 서명 키·무선 인증서 핀 유지, armed 중 잠금 |
  | 11 | bfb53f6c9 Core · 4133bb306 | 플랜 로드가 기본 속도 설정을 덮지 않음, 남은 10 m/s는 시작 때 한 번 5 m/s로 |
  | 12 | 447313a2e | 전압 보정 두 번 탭 방지(드론 확인 뒤 다시 가능) |
  | 13 | b91671f5b Core | 조이스틱 RTL 2초: 누르는 중 비행 모드가 바뀌면 무시 |
  | 14 | 2dab808cf | S35 "홈으로 설정"도 Go here처럼 구역·펜스·거리 검사 후 빨간 거부 |
  | 15 | cb03e1e2a | S92 계속하기: 남은 미션 업로드 확인 뒤에만 "준비됨", 실패·20 s 무응답 표시 |
  | + | 860f33f73 | 해제 1.5 s 안에 다시 arm하면 결과 카드가 비행 중에 뜨지 않음(제한으로 빠졌던 항목) |
  2차 목록과 제한으로 빠진 항목은 `aqgc-build/reviews/code-review-max-2026-12-04-round2.md`(로컬 전용).
- **펌웨어 RC override (2차 #6, 앱에서 못 고침)**: 회사 펌웨어 쪽 원인으로 SITL에서 확인, 펌웨어 로컬 브랜치에 수정 3커밋.
  세부 내용·커밋·SITL 결과는 공개 저장소에 적지 않습니다: `aqgc-build/reviews/code-review-max-2026-12-04-round2.md`(#6 SITL result),
  `aqgc-build/reviews/fw-rc-override-failsafe.diff`. 마지막 두 커밋(짐벌·카메라 채널 override)은 **SITL 결과 기록 없음 → `rcover_all.sh`로 재확인.**
  펌웨어 팀 전달 여부·방법은 사용자 결정.
- **EasyGripper 키 코드 배정 (12-04 오후)**: `747a14d75`(Core Joystick, M = Position Hold ↔ Guided, C3 3초 = 짐벌 아래, 키·축 코드로 기본 배정),
  문서 `5d1da36e3`. Windows 빌드만 함(JoystickAndroid는 Android 빌드에서만 컴파일) → 태그 빌드 + EG 실기 확인 필요.
  M은 RTL 중에는 2초 이상 눌러야 Position Hold(사용자 2026-12-04, H와 같게). 비상 착륙 스틱 동작은 넣지 않기로 함(2026-12-04).
  **EG adb 튜닝 문서**: `custom/docs/TASK-easygripper-adb-tuning.md`(조종기 연결 시 이 문서로 이어서 진행).
- **조종기 시나리오 확정 (12-04 저녁, 사용자 그림 "Motor Start · Stop · Emergency Stop")**:
  비상 정지 = 열화상(‖) + 줌 인(+) 2초 안에 함께 5초 유지 → 강제 disarm(Core Joystick 조합, 카운트다운 S119);
  Simple 모드 레일 빨간 "비상 정지" → 3초 누르기(S118, Figma 649:7772 / 649:8079), Advanced는 More(S78).
  기준값 `DISARM_DELAY` 6→2, `GUID_OPTIONS` 0→1(Guided에서 스틱 arm) — **실제 기체 값은 펌웨어·생산 쪽 반영 필요**.
  SITL(Z01.08, `aqgc-build/fwstick.py`): GUID_OPTIONS 0 = "GUIDED mode not armable", 1 = 2.0 s arm; DISARM_DELAY 2 = 2.0 s 뒤 자동 disarm.
  양쪽 스틱 arm은 회사 `RC_OPTIONS 64`(RPY 중립 검사 생략)가 있어야 됨(없으면 "Roll (RC1) is not neutral").
  S118 화면 SITL 확인(비행 중 3.6초 누르기 → disarm·추락, 1–1.5초 = 무반응). **조합(T18)은 EG 실기·태그 빌드에서 확인.**
- **메모리 누수 시험 (12-04 13:46–14:46, `747a14d75` 빌드, `aqgc-build/memleak12.ps1`, 결과 `aqgc-build/runs/memleak_20261204/`)**:
  앱 종료 0, 새 QML 경고 0. private MB: A 지상 대기 10분 288→282, B 비행 15분(시나리오 8/8 통과) 283→285, D 지도 끌기 10분 239→239 = 누수 없음.
  C 화면 이동 20분(27바퀴) 254→329: 처음 4바퀴 +55(첫 생성), 5–24바퀴 309→315(바퀴당 ~0.3 MB, 알려진 면적 매핑 Controls 1 메뉴 수준),
  25바퀴째 +10 한 번. **다음: 화면 이동만 60분 + 화면별로 나눠 증가 위치 확인**, 로그의 "Passing incompatible arguments to C++ functions"(8회) 위치 찾기.
- **다음 순서**: ① 펌웨어 수정 SITL 재확인(CH6·CH13 연속 스트림 + 수신기 끊김 → RTL) ② 2차 수정 SITL 확인(1 ESC 보정 취소 후 재연결,
  2 AMSL 플랜 뒤 새 플랜, 3 로그 화면 닫은 뒤 링크 끊김, 4·5·9 구역, 10 초기화 뒤 서명 드론 명령, 11 옛 플랜 미리보기 뒤 속도, 14 홈 설정 거부,
  15 Continue 실패) ③ code-review 3차(사용자 실행) ④ push·태그 빌드는 사용자 확인 후(push 후 CI·PR 설명 갱신).

**0-a′. code-review max 1차 (2026-12-04 01:00 기준, 끝남 — 기록)**
- **code-review max 결과 (2026-12-04, 브랜치 전체 vs master, HEAD 134936f41까지)**: important 15건 → **합격 기준(비행 안전 important 0) 미달**.
  15건 모두 수정·커밋(`14d2291cb`..`3cec73f1d`, 건당 1커밋, Core 7건은 두 모드 공통 실제 버그 수정). 빌드 성공, 정적 검사 실패 0,
  앱 시작 시 새 QML 경고 없음. **SITL·실기 동작 시험은 안 함.**
  | # | 커밋 | 내용 |
  |---|---|---|
  | 1 | 14d2291cb Core | 조이스틱 RTL 2초: 누른 순간 모드 기준, 누르는 중 모드가 바뀌면(실패 대응 RTL 등) 무시 |
  | 2 | f70f934d6 | "재개"는 일시정지한 미션만(귀환·착륙 latch, 멈춘 Go here 제외, classic showContinueMission 조건) |
  | 3 | 6711422b4 Core | 미션 시작 3초 뒤 MISSION_START 전 재확인(armed·지상·같은 모드) |
  | 4 | 4510062a4 | 비행 중 "내 데이터 삭제"의 계정·키 잠금 + LinkSecurity::forgetLocalKey armed 거부 |
  | 5 | 5cc0a6937 | SStepper가 value를 직접 쓰지 않음(바인딩 유지) → Go here 높이 표시 = 전송 |
  | 6 | 4edc3698b | 미션 비행 중 S39 전송 차단(빨간 항목 + sendToVehiclePreCheck) |
  | 7 | 98397e868 | 귀환·착륙 중 Go here 불가, 이륙·미션 시작 시트는 readyToTakeOff 깨지면 닫힘·슬라이드 때 재확인 |
  | 8 | 931c9d21b Core | 비상 정지 전에 대기 중 ARM_DISARM 제거(중복 거부 방지) |
  | 9 | 61ab6fa79 | 기준값 되돌리기 = rawValue, 기준값 표시 단위 변환, V.SPEED 표시값 |
  | 10 | 6f9c070cc Core | offlineEditingHoverSpeed 기본값 10 → 5 m/s(15eb0496b에서 말없이 바뀜) |
  | 11 | 78ef4c44c | My zones가 만든 펜스 제외 다각형만 교체(설정 `SimpleMyZonesFence/outlines` + 외곽선 비교) |
  | 12 | f0401f728 | 온라인 구역: airspace·천장 500 m 초과 필터는 정보 구역만, 바닥 500 m 초과는 제외(classic GeoZoneMakeViewSettings 필터는 그대로) |
  | 13 | 07b55f185 | NTRIP 기지국 목록 비동기(10 s 제한), RTCM 관리자 하나(CustomQmlInterface가 core plugin 것 사용) |
  | 14 | f8cc5d76d Core | Rajant BCAPI·SUP, SiYi, Codev 패킷 길이 검사 |
  | 15 | 1501920bb Core | 링크 끊김 유예는 autopilot을 거친 링크가 2개 이상일 때만 |
  | – | 3cec73f1d | 새 문구 2개 7개 언어 |
- **다음 순서**: ① 사용자가 code-review 다시 실행(이번 수정 포함) → 결과 정리 ② SITL 시험: 실패 대응 중 RTL 2초(1),
  귀환 중 일시정지·재개·Go here(2·7), 미션 시작 직후 모드 변경(3), 비상 정지(8), RTK 켜기(13), My zones + S80 제외 구역 전송(11)
  ③ 15건 제한으로 빠진 항목(아래) ④ push·태그 빌드는 사용자 확인 후.
- **15건 제한으로 빠진 항목(미수정)**: 목록 전체는 `aqgc-build/reviews/code-review-max-2026-12-04-candidates.md`(로컬, 공개 저장소에 넣지 않음).
  안전: SimpleEscCal.qml:32 취소 후 ESC_CALIBRATION=3 남음, SimpleMissionEditor.qml:141 DO_JUMP 번호, SimplePayloadSettings.qml:649 VL_DIST,
  NextVisionPayloadController.cc:350 RC override, Vehicle.cc:2687/306 모터 e-stop 해제, FlightZoneManager.cpp:456(시작 10 s)·2256·939·2218·885.
  충돌: QGCFencePolygon.cc:134 / QGCFenceCircle.cc:139(드론 없이 펜스 플랜 미리보기). 릴리스: android_release.yml:119 패키지 id, windows_release.yml:158 PDB.
  보안: Rajant 비밀번호·TLS, 공개 저장소의 keystore, SiK를 USB로 판단(LinkSecurity.cc:87), 설정 백업의 비밀값, PrivacyData.cc:241, Vehicle.cc:6000, CodevCameraControl.cc:627.
  계획·장비: TransectStyleComplexItem.cc:1571, CameraCalc.cc:545, SimpleMissionResult.qml:178, SimpleSetupGimbal.qml:31, SimpleSetupTuning.qml:28, APMSensorsComponentController.cc:274.
- 그 밖에 이 세션(2026-12-03)에서 한 일: 지도 제공자(6757fd0e8), EasyGripper H 2초 RTH(1367bf85d, 2-v12 참고), 태그 `simple_ui_v1_2026120301` CI 성공.

**0-b. 다음 세션에서 먼저 (2026-11-29 기준)**
- `fix/eg-storage-settings`, `fix/eg-qgc-bugs`: PR(→ `feature/aqgc-simple-v1`) 또는 태그 빌드 후 EasyGripper에서 확인
  (저장공간 100% 시작·설정 유지, 가상 키보드 #9614, 재부팅 후 음성 #22893, Emergency 키 해제·알림 #26535/#25426, 예상 시간 #7767).
- BT02(#37569) 품질팀 시험 대응. 남은 EG 앱 항목: #9570(배정표 받음 2026-12-03, H 2초 RTH 완료; 키 코드·M·C3 구현, 비상 착륙 스틱 동작은 넣지 않음, 2-v12 참고), #9268(버튼 사진↔영상: 모드 전환 경로), #22845(제품 확인),
  장비 로그 필요 #9278·#27016·#9267·#9339·#9194·#26518. 근본 대책 제안: Android `qtquickcompiler` 켜기(CI 시험 필요).
- 조종기 OS 쪽(Leonard): #37044 시계(RTC/time_daemon, GPS 시간), 저장공간·충전·Wi-Fi 등 19건.
- Tuleap New → In Progress 전환의 "Close Date 필수" 조건(관리자) — New인 수정 완료 Bug 15건이 아직 New.

**0-a. (2026-11-28 기준, 대부분 끝남)**
- 밤샘 SITL 시험 결과 확인·대응, PR #324 검토 후 `feature/aqgc-simple-v1`로 병합 여부(사용자 결정).
- 장비 확인: Go here 도착음(#36983), EasyGripper 조이스틱 화면(#36763), Sony SD 포맷(#9428), 충전기 연결·분리(#28119),
  R3에서 MNT1_TYPE 6일 때 FC가 짐벌을 찾는지와 서베이 -90°(#25427).
- Tuleap Bugs workflow의 New → In Progress "Close Date 필수" 조건 정리(관리자) 뒤 New인 수정 완료 Bug를 In QA로.
- 남은 Tuleap 항목: #36982(조건 미충족 경로선 색), #9508(Dragon Eye 기본 주소, 페이로드 팀). Argos_Stable4.4 병합(023766997 #321)은 맨 마지막.

**0. (2026-11-21 기준, 일부 끝남)**
- ~~**#28119 Show Stopper**(조종기 충전기 연결·분리 시 앱 종료) 재현·원인 확인~~ — 2026-11-28 null 확인 수정, 장비 확인 대기.
- BT01 품질팀 Test Campaign 결과 대응(Reopen된 Bug 수정), BT02에 #28594·#28595 반영.
- 개발계획서 결정 사항: PM·릴리스 담당 지정, PiDS/NPI 일정(G2 12-04, G3 12-16 안), #20603·ST-13/14 포함 여부, 저속 모드 범위,
  12시간 SITL·HIL 통합 시험(AGD-PRC-COM-100 4.3.5) — 아직 미실시.

**A. 리뷰 뒤에 할 일**
- **D2** (사용자 결정 2026-11-20: PR #311 개발자 리뷰 뒤로 미룸): C++가 아직 이름으로 가리키는 클래식 QML 페이지(APM 기체 설정 페이지,
  설정·분석 페이지, 미션 항목 편집기, 툴바 표시기)는 앱에서 열 수 없지만 파일은 남아 있습니다. 지우려면 C++ 참조를 끊어야 해서 코어 수정이 커집니다.
  `tools/reach.py --cpp-roots`(4장)로 대상 목록을 다시 뽑을 수 있습니다.
- 리뷰 의견 반영(PR #311 또는 리뷰 문서 AGD-DEV-ALQGC-401 댓글).

**B. 실기·장비 시험 (SITL로 못 한 것)** — 리뷰 문서 6장 체크리스트로 장비가 있는 사람에게 부탁
- USB 게임패드(S95), Vision LiDAR(S99), RTK 시리얼 데이터, 실제 회사 카메라(R3 등)에서 S100과 SD 포맷.
- SAFE-T: 전원 상실 시 "예, 이 드론입니다"(S50), TCP(Wi-Fi 192.168.4.1:23232) · UDP 연결(S54), 토크 단계 조절(S16).
- 드론 재부팅이 필요한 매개변수를 바꿀 때의 토스트(S60 / S101 밖 화면). 앱 재시작 쪽 토스트는 확인함.

**C. 참고**
- 끝난 정리: 재부팅 토스트(`b918c52e5`), mainWindow 패널 플래그 삭제, CodevCameraVisual TypeError, Elistair 연결 화면(S54), S16 토크 단계, ADSB 포트 표시.
- 토스트 위치(2026-11-20, /code-review high 반영): 비행 화면은 텔레메트리 바 위(S36 토스트가 떠 있으면 한 칸 위), 전체 화면 영상은 아래 24 px, 다른 화면은 헤더 아래. 탭을 받지 않음(6초 뒤 닫힘). Frame 화면(S70)은 자체 안내만. 비행 화면 겹침 처리는 화면으로 확인 안 함.

추천 순서: 리뷰 결과를 기다리는 동안 B(장비 시험 의뢰) → 리뷰 의견 반영 → A의 D2.

## 4. 다른 PC에서 시작하기

**저장소**
```
git clone <원격 URL> ales_qgc        # 또는 기존 클론에서 git fetch && git checkout feature/aqgc-simple-v1 && git pull
```

**로컬 빌드·시험 도구는 저장소에 없습니다.** 이 PC의 `C:\Users\<사용자>\aqgc-build` 폴더에 있던 스크립트를
`aqgc-claude-code-handoff_2026-12-05b.zip`(저장소 밖, `works` 폴더; 2026-11-29 묶음 대체)으로 묶었습니다(스크립트와 `tools\`·`reviews\`·`patches\`, 빌드·결과·백업 폴더 제외; `reviews\`는 비공개 기록이라 공유 금지). 새 PC의 같은 위치에 풀고,
사용자 이름이나 저장소 경로가 다르면 각 스크립트 첫 줄의 경로(`set B=...`, `subst Q: ...`, `/mnt/c/Users/...`)를 고치세요.

| 파일 | 용도 |
|---|---|
| `build_rel.bat` | Release 빌드(`rbuild\`). 저장소를 `subst Q:`로 잡아 빌드(경로에 공백이 있어서). 2026-11-20부터 `subst` 경로는 이 클론(`...\code review\ALES_QGC`). `Q:`가 이미 다른 곳을 가리키면 `subst Q: /d` 후 다시 실행 |
| `tests.bat` | Simple UI Qt Quick 테스트 → `tests.txt`. **PowerShell에서 `cmd /c ...\tests.bat`로 실행**(Git Bash의 `cmd //c`로는 실행되지 않고 옛 결과가 남은 적 있음). 끝난 뒤 `tests.txt` 시각 확인 |
| `ui.ps1` | UI 구동: `start [args\|none] [name]`, `pin`, `tap x y`, `drag`, `slide`, `type`, `key`, `shot name`, `stop`. 스크린샷·로그는 `runs\` |
| `sitl.sh`, `aqgc-sitl.parm` | WSL(Ubuntu-22.04)에서 회사 ArduCopter SITL 실행. **2026-11-28부터 `~/APM-Z01.08`**(펌웨어 main Z01.08.00, `build_z0108.sh`로 빌드; `AQGC_FW=~/APM4.5`면 옛 트리). Git Bash: `MSYS_NO_PATHCONV=1 wsl -d Ubuntu-22.04 -- bash /mnt/c/.../sitl.sh run` |
| `night_ui.ps1`, `night_flight.py`, `night_ini.py`, `sitl_night.sh`, `soak-sitl.parm` | 밤샘 시험(ini·지도 캐시 백업/복구, SITL TCP 5765, 시나리오 basic/stress/abnormal/random). 결함 주의: 배터리 시나리오 뒤 SITL 재부팅, 재연결 때 데이터 스트림 재요청 필요 |
| `memphase*.ps1` | 메모리 단계별 측정(계측 빌드: `src/main.cc`에 임시 `AQGC_MEMPROBE` 훅 — 커밋 안 함, 방법은 2026-11-29 기록) |
| `mountsetup.py`, `mounttest.py`, `run17595.sh`, `missiongimbal.py`, `run25427.sh` | 짐벌·서베이 짐벌 SITL 시험 |
| `sitl.py`, `servo.py` 등 | pymavlink 도우미(TCP 5762): `param NAME..`, `set NAME VALUE`, `takeoff`, `mode` |
| `add_ts.py` | 한국어 번역 추가: `python add_ts.py translations/qgc_simple_ko_KR.ts <json>` |
| `tools/reach.py`, `deld1.py`, `xcheck.py`, `missing.py`, `stale*.py` | 클래식 삭제 때 쓴 도구(도달 가능성 분석, 삭제, 교차 확인, 번역 정리) |
| `tools/cam.py`, `tools/camdef/testcam.xml` | 가짜 MAVLink 카메라(S100 시험). 정의 파일은 Windows에서 `python -m http.server 8765 --bind 127.0.0.1 --directory camdef`로 제공 |
| `fakelidar.py`, `fakelidar.json` | 가짜 YellowScan LiDAR(WSL, SITL TCP 5762, compid 25). json으로 무응답·USB 부족/가득·과열·시작 거부 전환 |
| `stress50.ps1`, `stress_flight.py`, `monkey12.ps1`, `memleak12.ps1` | 2026-12-04 스트레스·이상 50분, 무작위 탭, 메모리 누수(지상·비행·화면 이동·지도 끌기) 시험 |
| `rcover.py`, `rcover_all.sh`, `rcnorx.py`, `rcnorx.sh`, `norx.parm` | 펌웨어 RC override 실패 대응 SITL 시험(code-review 2차 #6) |
| `fwstick.py` | 스틱 arm/disarm, GUID_OPTIONS·DISARM_DELAY SITL 확인 |

새 PC에 필요한 것: Visual Studio 2022 Build Tools(C++), Qt 5.15.2 msvc2019_64(aqtinstall), jom, Python 3,
WSL Ubuntu-22.04 + 회사 ArduPilot 트리(`~/APM4.5`, `./waf configure --board sitl && ./waf copter`) + pymavlink, `gh` CLI(로그인).

**UI 시험 때 반드시**
- 앱 설정 파일(`%APPDATA%\argosdyne.org\Ales QGC Daily.ini`)의 `savePath`가 실제 OneDrive 폴더를 가리킵니다.
  시험 전에 ini를 백업하고 `savePath`를 임시 폴더로 바꾼 뒤, 끝나면 백업으로 되돌립니다. 실제 데이터를 건드리지 않습니다.
- SITL 매개변수를 바꿨으면 시험 뒤 원래 값으로 되돌립니다(2026-11-18 짐벌 시험 값은 모두 복구함).

**Claude Code 시작 지시 (2026-12-05 밤 기준, 그대로 붙여 넣기)**
```
handoff.md와 CLAUDE.md를 읽고 3장 0-0 "현재 상태"를 확인해 줘.
0-0 맨 위 항목의 "남은 것"부터 진행해 줘(EasyGripper 튜닝 결과는 TASK-easygripper-adb-tuning.md 6장에 기록됨).
```
새 PC라면 그 전에: `git fetch && git checkout feature/simple-ui-v1.2 && git pull`, 도구 묶음
`aqgc-claude-code-handoff_2026-12-05b.zip`을 `C:\Users\<사용자>\`에 풀기, WSL에 `~/APM-Z01.08` 빌드(`build_z0108.sh`).

## 2026-12-11 evening: round-10 group 4 (signing and drone identity), stopped here

- Done and committed: #27 (ab82c11f8 .tlog without SETUP_SIGNING; 76d1bc937 pairing only over the FC's own USB port,
  localhost only in debug builds / Developer tools). #7 #8 #9 #23 were already fixed in b69d06159.
- #26 per-drone keys (user option 나): implemented, committed 2026-12-11 night (aa20acd08 + 6ecff7d51: src/comm/MAVLinkSigning.*,
  LinkManager.cc comment, custom/src/LinkSecurity.*, SimpleLinkSecurity.qml, 7 .ts files, tests; docs class 21 in
  REVIEW-defect-classes.md, TASK-security step 1). Tests 419/419. SITL: the old single key is migrated to a shared
  key, the drone is protected and its board is recorded; the app signs with that key (tlog checked).
  **Resolved 2026-12-11 night:** the keyed-SITL "no GPS / battery" was two things, neither the SITL:
  (1) pymavlink 2.4.50 drops the signing setup when it switches a connection to MAVLink 2, so the first connection
  of a new process sends unsigned (cmdtest.py failed, signtest.py's later steps worked): run helpers with
  `MAVLINK20=1`. (2) Core bug: `Vehicle::sendMessageMultiple` sent copies packed earlier, ArduPilot dropped them as
  replays, so no data stream request arrived. Fixed in 34db5e603 (class 22); relay capture (`aqgc-build/sigproxy.py`)
  0 replays, fly screen with battery / GPS / Position Hold.
- Committed 2026-12-11 night (local, not pushed): 34db5e603 (Core, class 22), aa20acd08 (Core #26), 6ecff7d51
  (Simple UI #26), plus this docs commit. tests.bat 419/419 before the Vehicle fix (the test build does not compile
  Vehicle.cc); Release build with all of it.
- #10 replay protection done 2026-12-11 night: 533805981 (per-stream check, per-drone key keeps its newest
  timestamp per drone link id, shared key per-stream only; test runner now has its own temporary ini). tests 426/426,
  SITL app start / restart / SITL reboot OK. #22 done (drone lost 10 s on the ground is closed, class 23), SITL A / B OK. (user: close a lost vehicle after 10 s, **only if its last state was disarmed**; later drones connect
  like the first one; this replaces the CLAUDE.md "Known issue" about another system id after a link loss).
- The ini (hash C11DF91E…) and security.log are restored.
- The patch backup `aqgc-build/patches/group4-26-wip-2026-12-11.patch` is no longer needed (#26 is committed).
- rbuild (Release) holds all of it. Keyed-SITL app test: `aqgc-build/signini.py` (test ini from
  `ini_keys26_after.ini`: scratch save folder, no UDP auto-connect; back up the ini and security.log first) and
  `sigproxy.py` (relay that logs and checks every signed frame; point the ini link to its port).
- `/code-review high d8f844676..HEAD` (2026-12-11 night): 8 important + 1 pre_existing + 1 nit, all fixed except #6
  (user: keep). Decisions: no close above 3 m, USB allow list. Tests 433/433, SITL A'/C + keyed fly screen OK; key
  removal (#9) unit-tested only (no SITL UI run).
- 2nd `/code-review high f45edec8e..HEAD` (2026-12-12): 6 important, all fixed (user: ±3 m of home height; a once-
  refused key is taken as a key mismatch until its board is checked).
- 2026-12-12: pushed (2b76c4469), tag `simple_ui_v1_2026121201` = test build, CI Windows + Android green.
- **Restart order:** the other round-10 backlog groups by class (or another `/code-review high` if the user asks).

## 2026-12-12 morning: round-10 backlog, remaining groups (stopped 10:20)

- Pushed earlier today: 2b76c4469 + tag `simple_ui_v1_2026121201` (CI Windows + Android green).
- Backlog status (1-based item numbers of `aqgc-build/reviews/code-review-max-2026-12-08-round10/backlog.txt`; the
  2026-12-10 commits that say "backlog #N" are 0-based = item N+1): fixed before today 1, 2, 7-10, 12-17, 19-27,
  29-35, 37-39. User 2026-12-12: item 11 rest (tether Set home, S11 −/+ during Go here, S38 3-D cable check) = not
  defects; item 18 tap-to-aim = option B (off on ArduPilot).
- Done today (local, **not pushed**): 37527b3a4 item 18 (class 20 rows 4-7, static check `check_mount_control_yaw`);
  bd88c5b71 + b3f24f61a + 1b943ee0f group A1 = items 3-6 (class 4 rows 1-13: `SimpleFlyRules.js`, `SimpleAlerts`
  singleton, SBanner `show` / `appeared`, `mainWindow.closeMessageDialogs()`), tests tst_flyrules / tst_alertsheets /
  tst_modesheet (failed before), tests 447/447, static 0, Release build OK. Docs commit after these.
- **Not checked yet (do first next time):** app start log (`qrc:/simple` warnings, TypeError), SITL: RTL sheet open
  then failsafe Land, link loss with mode / More / waypoint sheets, a settings SSheet open when the link is lost in
  flight, full screen + battery / link banner. Then `/code-review high 2b76c4469..HEAD`.
- **Next groups (user order A1 → A2 → A3 → A5 → A6 → B):** A2 item 28 (MAVLinkProtocol.cc ~250: gap >= 128 not counted,
  lastIndex moved back by a late packet; S123 under-reports); A3 items 45 (GeoFenceManager clears lists on a failed
  send), 49 (fence / rally sent after a refused mission), 48 (S39 no check against the plan's own fence); A5 item 36
  (FC WARNING / NOTICE only in the bell list); A6 items 40 (EasyGripper default buttons without `layout.identified`),
  41 (JoystickHelpers adjustThrottleRange); B items 42-47, 50-54 (non flight-safety). Nits 55-65 only with their files.
  Evidence per item: the subagent table in this session (summary above is enough to restart).

## 2026-12-12 midday: checks of items 3-6 (A1) on SITL

- App start log (Release build of 10:00 = HEAD code): `qrc:/simple` warnings 0; the only other warnings are the old core
  ones (GeoFenceMapVisuals:111, GuidedActionsController:151, GeoCage "Unsupported path type"), same as runs r22a / r23a.
- SITL (Z01.08, link = SITL paused with SIGSTOP, screenshots `runs/a1_*.png`):
  - Return home sheet open, then LAND from outside (sitl.py mode LAND, stands in for a failsafe Land): sheet closed,
    Return home button gone while landing. Pass.
  - Mode sheet open, link lost in flight: sheet closed; tapping the mode block while lost opens nothing. Pass.
  - Advanced Settings › Data & logs › Save folder sheet open, link lost in flight: sheet closed, back on the fly screen
    with the link-lost banner. Pass.
  - Advanced More sheet open, link lost: closed; reopening while lost refused with the "링크 끊김" toast. Pass.
  - **Not checked:** full screen + banner (the local build has no GStreamer, so the video view never shows a frame and
    its double-tap area is not active; unit tests only), the waypoint sheet (same rule list as the mode sheet; unit test).
- **Found (not fixed, user to decide):** after the More sheet was open when the link was lost, the core modal
  "파라미터 읽기 실패: veh:1 comp:1 param:CHUTE_ENABLED" appeared over the fly screen in flight once the link came back.
  Cause: the S118 / S78 parachute card re-read (round 10 #29) was waiting when the link went; ParameterManager retries
  ran out during the loss and the failure popup was held back until the link returned. Any link loss longer than the
  retries with S118 / More open gives this popup. Options: no failure popup for this background re-read (silent read),
  or no retries counted while the link is lost.
  **Fixed 2026-12-12 (user: both options), class 24:** core `ParameterRetryRules.h` + ParameterManager: while the link is
  lost no read is resent or counted (named reads, initial-load index reads, request list; writes keep counting: a late
  write could reach a restarted drone), `refreshParameterQuiet` (a failure is logged, no popup), used by SParachuteCard.
  Tests 454/454 (tst_paramretry failed 4/7 with the old rule, tst_parachute failed before), static 0, Release build OK,
  SITL: read waited 45 s, answered after the link came back, no popup. Not tested in the app: a quiet read that fails
  with the link up (the drone ignores it; unit test only). Next: `/code-review high 2b76c4469..HEAD`.
- ini and security.log restored (byte-compare), SITL stopped.
- `/code-review high 2b76c4469..HEAD` (2026-12-12): 2 important. **#1 fixed** (class 4 rows 14-16): a dismissed
  message dialog is destroyed, the list kept it and `closeMessageDialogs()` threw a TypeError, so a critical alert /
  e-stop combo did not bring the pilot to the fly screen (reproduced: tst_messagedialogs 3/3 failed before). Now
  `src/ui/MessageDialogList.js` (live dialogs only, guarded close, removed on closed) and SimpleRoot calls `showFly()`
  before closing the covers. **#2 not changed (user 2026-12-12):** the S50 tether no-power sheet stays as decided in
  class 4 row 7 (also its Return to station during a no-power Land, and Smart RTL in the mode sheet while landing).
- `/code-review high 0323f2774..HEAD` (2026-12-12): 0 findings = Pass. 12 commits local, not pushed.
  Next: push / tag (user), then group A2 item 28 (MAVLinkProtocol.cc loss count, S123).
- Pushed 2026-12-12 (7b6c1c441..f7c95f718), tag `simple_ui_v1_2026121202` (CI was running at the time of writing).
- User 2026-12-12 asked about "화면 가림과 상태 규칙": items 3, 4, 5, 6, 37 were already fixed (6 needs a device: no
  GStreamer here), item 11 rest = not defects (user 2026-12-12). **Item 36 fixed (user option A), class 25** (c186c955e):
  FC WARNING = toast "Drone: <text> · details in Messages" (autopilot only, no PreArm, not the app's fence / C2 texts,
  one per text in 30 s), NOTICE stays in the bell, ERROR+ keep the core popup; a refused tether action shows its reason
  as a toast; showToast keeps the drone-restarted notice. Tests 461/461 (test_fc_warning_toast failed before), static 0,
  SITL: mode FOLLOW refused -> toast; same again within 30 s -> bell only. Release link of the last QML-only change was
  blocked by a running app instance (QML compiled). Not pushed.
  Next: `/code-review high f7c95f718..HEAD`, then group A2 item 28.
- `/code-review high f7c95f718..HEAD` (2026-12-12): 2 important + 1 nit, all fixed (class 25 row 10): toasts take
  turns of 3 s (`SimpleToastQueue.js`, every SimpleRoot toast writer), toast text is plain text. Tests 467/467, static 0,
  Release build OK, SITL: three FC warnings 1 s apart shown in turn. ini / security.log restored, SITL stopped.
  Next: `/code-review high fee4095a6..HEAD`, push on approval, then group A2 item 28.
- 2026-12-13: new app icon (b74785fcb: Windows exe / window / installer .ico 16-256 px, Android drawable 36-192 px, Linux
  512 px png from `playstore_icon_512.png`; macOS .icns unchanged). `/code-review high fee4095a6..HEAD`: 2 important,
  both fixed (class 25 rows 11-13): urgent toasts (tether refusal, ESC propeller warnings) go ahead, replace a shown
  ordinary text and are never dropped; an FC warning counts as shown (30 s repeat filter) only when it is on screen.
  Tests 473/473 (new tests failed before), static 0, Release build OK, app start `qrc:/simple` warnings 0, ini /
  security.log restored. Not run: SITL / station (no SAFE-T here) for the urgent path. Local, not pushed.
  `/code-review high 140ceceb2..HEAD`: 2 important in that fix, both fixed (class 25 row 14): an FC warning counts as read
  only after a full 3 s turn; a text an urgent one replaced is dropped last in a burst. Tests 476/476, static 0, Release
  build OK, app start warnings 0, ini / security.log restored. Local, not pushed.
  `/code-review high 3c406c092..HEAD`: 1 important (read mark vs. timer clock), fixed (class 25 row 15): a turn timer end
  counts as read. Tests 477/477, static 0, Release build OK, app start warnings 0, ini / security.log restored.
  `/code-review high 37625bc4e..HEAD`: 0 findings = Pass (toast work closed). Local, not pushed.
  Icon gotcha: the local exe kept the old icon: `rbuild\AlesQGroundControl_resource.res` is not rebuilt when only the
  .ico changes (delete it, then build). CI builds are clean.
  Next: push on approval, then group A2 item 28.
- 2026-12-13: pushed (f7c95f718..ab4030048), tag `simple_ui_v1_2026121301` (new icon + toast fixes; CI was running).
  **Group A2 item 28 fixed (class 26, local, not pushed):** core `src/comm/MAVLinkLossRules.h` counts a burst loss
  (gap >= 128, more than 256 by the stream rate, at most 5 s of packets), never moves the newest number back. tst_linkloss
  (6 failed with the old rule), tests 489/489, static 0, Release build OK; SITL through the new `aqgc-build/lossrelay.py`
  (2.5 s blackout in flight -> S123 critical 49 %; 15 % random -> warning 16 %; both recover). ini / security.log restored.
  `/code-review high ab4030048..HEAD`: 1 important (a main-thread stall counted as ~250 lost) -> fixed with a 100 ms
  main-thread stall tick (class 26 row 1b). SITL (`runs/loss28c_*.png`): 1.5 s -> 29 %, 2.5 s -> 43 % critical, 15 % ->
  14 % warning, all recover. Tests 494 (parachute hold flaky once, passes alone), static 0, app warnings 0, ini restored.
- 2026-12-13 icons: user's set in `docs/icons` (G1 "Wing Check") used everywhere (4544d672d): Windows .ico, Android
  adaptive mipmap icons (manifest @mipmap/ic_launcher + roundIcon, <monochrome> left out for android-30), status strip
  logo, map GCS marker, Linux png, macOS icns, installer header. Exe icon checked (delete the .res first); Android not
  checked yet (needs a tag CI build). Unused old logos left: AgosLogoBlack / White, custom/res/Images/argosdyneLogo.ico,
  resources/icons/android_512x512.png; company wordmark CustomAppIcon*.png kept (brand, not shown in Simple).
  `/code-review high d47c108f5..HEAD`: 2 important (stall inside a blackout = no loss; duplicate window 16) -> fixed
  with a main-thread running-time clock (`StallClock`, class 26 row 1c). Tests 495/495, SITL (`runs/loss28d_*.png`):
  1.5 s -> 31 %, 2.5 s -> 49 %, 15 % -> 15 %, all recover; app warnings 0, ini / security.log restored.
  `/code-review high 445a700fb..HEAD`: 1 important (blackout mostly inside a stall = duplicate) -> fixed (row 1d,
  narrow window after a stall). Tests 496/496, Release build, app warnings 0.
  `/code-review high 90c07a3af..HEAD`: 2 important (stall cases again). User 2026-12-13: stop patching, use the
  receive-thread time -> row 1e: links stamp bytes where they read them; UDP (own thread) needs no stall rule;
  Serial / TCP (main thread) keep a conservative stall rule, known limit documented. Tests 498/498, SITL TCP and UDP
  (`runs/loss28f`): 26 / 49 / 14-16 %, all recover. SITL helper: `AQGC_SITL_UDP=14599` moves SITL's own UDP output away
  so only `lossrelay.py udp` feeds the app (two sources with their own sequence numbers on one UDP link count as heavy
  loss: pre-existing, seen in this test setup only).
  `/code-review high 0df85facf..HEAD`: 1 important (whole-app pause: UDP thread stalls too) -> fixed (row 1f: stall
  tick on each link's reading thread). SITL with `aqgc-build/pauseproc.py <pid> 3000` (suspends the app): false 34 %
  before, none after; blackouts still counted (UDP 49 %, TCP 42 %).
  `/code-review high 465346f5a..HEAD`: Pass (0 findings). Pushed 2026-12-13 (7f5a291b6, user); no tag yet.
- 2026-12-13 A3 item 45 (class 27, core): a failed fence / rally upload, clear or read no longer empties the app's copy;
  the list is read again when the transfers are idle (3 s, retries). SITL `runs/fence45` (relay "dropfence 1"):
  before 1/1 -> 0/0 while the drone kept its fence, after kept 1/1 and re-read 1/1. Seen, not from this change:
  `SimpleMissionEditor.qml:299` TypeError (circle `radius` of undefined) when a plan with a fence circle opens.
  S24 open after a connect shows a "replace the plan" slide (drone's mission not saved): ui.ps1 `slide 380 423 540`.
  `/code-review high 7f5a291b6..HEAD`: 2 important in the re-read (fills an empty Plan editor; reads / toasts while the
  link is lost) -> fixed as a background read (class 27 row 1b).
- 2026-12-13 A3 item 49 (class 28): a refused mission ends the plan chain (fence / rally not sent, S39 says so).
  SITL f49 (DO_SET_ROI_LOCATION refused): before fence 5 / rally 1 reached the drone, after 0 / 0. Tests 499/499.
  Its review (`7f5a291b6..HEAD`): 4 important. #3 fixed (a busy-manager skip stays "not known"). #1 (the background
  re-read keeps Send / Clear busy, S39 shows "Sending 0 %"), #2 (ArduPilot rally upload is not atomic: a broken one
  leaves a mix) and #4 (retries run out: old copy kept, no warning): user 2026-12-13 chose "not confirmed + manual
  read": the automatic re-read is gone; a failed fence / rally upload or clear marks the copy not confirmed
  (`PlanManager::copyNotConfirmed`), S121 chip "Check" with "Read again from the drone" (SITL f45n_*.png).
- 2026-12-13 A3 item 48 (class 29): S39 route / rally legs against the plan's own fence; Go here / Set home way
  against the drone's fence areas. SITL f45: red with the fence on, orange when off. Tests 509/509.
  Review `7f5a291b6..HEAD` (third run): 1 important (fenceBreach ignored height bands / inclusion groups) -> fixed
  (class 29 row 1b); core isCoordinateOutsideFence has the same gap, too strict (class 29 row 7, backlog).
  SimpleMissionEditor.qml:299 TypeError fixed (a circle row ran once without its object after a reload).
  Fourth run: 2 important -> fixed: ArduPilot ignores inclusion groups (inside every inclusion area again, class 29
  row 1b) and S121 Read again is a Fly-view-only read (class 27 row 1c).
  Fifth run: 1 important -> fixed: a failed mission upload kept the old route confirmed (Start mission flew a mission
  the drone may not hold); core vehicleMissionConfirmed now needs copyNotConfirmed false (class 28 row 7).
  The old route stays drawn on the Fly view until a good send / read (display only).
  Sixth run: 3 important -> fixed: Go here guided-item timeout no longer marks the mission (class 28 row 8), S92
  Resume may retry after a failed upload (row 9, core resumeSourceConfirmed), the Fly view fence / rally follow the
  manager's copy after a failed send (class 27 row 1d). Rows 8, 9, 1d are code-only checks.
  Seventh run (2026-12-13 evening): 0 findings = Pass. Commits after 7f5a291b6 are local, not pushed.
  Next: push on approval, then A6 (items 40, 41); A5 item 36 was already done and pushed (c186c955e).

## 2026-12-22 evening: user check list (5 items), branch `fix/ui-bugs-2026-12-k` (stopped here)

From 8fd7c8eb9 (`feature/simple-ui-v1.2` after the PR #391 merge). Local only, not pushed. No Tuleap / Notion
updates for these items (user).
- 1 Drone name (d20c93979): top bar from the company FC banner "<code> Z01.xx.xx (hash)" (AQ2 -> AQUILA-2,
  AQ3F -> AQUILA-3F, unknown code as is, other banner formats -> "AQUILA"). User: keep the Z format only.
- 3 Mission strip % (88f1c274c): moves along the leg (distanceToNextWP against the leg length). Unit tests only;
  device check (fly a mission on SITL) still to do.
- 2 Units (bcb9819b4, 0c7c0e6d0): fly-screen values follow m <-> ft / m/s <-> mph at once (`SimpleTheme.live`).
  Fact has no rawUnits in QML: the kind comes from the cooked unit. Tablet check passed (3 ft -> 1 m, mph -> m/s).
  Plan / settings screens still need a restart (the Settings hint says so).
- Tests 570/570, static checks 0 failures.
- 2026-12-23: item 3 checked on the tablet (SITL mission: 52 % -> 86 % on the way to WP 2/2).
- 4 Empty fence (3cb1e8b3f, user option a): after the drone accepts a plan with no fence areas (My zones included),
  S39 clears FENCE_TYPE bit 4 (7 -> 3); circle / altitude fence and FENCE_ENABLE stay. Tablet: FENCE_TYPE 4 -> 0,
  FENCE_ENABLE still on. Note: the company SITL started the mission with FENCE_TYPE 4 and no polygon (no refusal
  seen there); the refusal was on the real drone.
- 5 Gimbal direction change (37af87eff, Core, both modes): one held direction per axis in Joystick; a release stops
  the axis only while its direction is held (JoystickHelpers::gimbalHeldAfter, tst_joystick). Not checked on an
  EasyGripper + R3 (none here).
- Tests now run without windows: QT_QPA_PLATFORM=offscreen + QT_QPA_FONTDIR=C:/Windows/Fonts (572/572).
- Question from the user: the fly map draws a fence that was not uploaded. The fly map draws the drone's own copy
  (fly-view PlanMasterController); waiting for the user's screenshot.
- 2026-12-23 UI follow-ups (user: "추천 순서대로"):
  - 14696d39f: SITL / other builds report the code "AQ" -> top bar "AQUILA" (tablet checked).
  - ae23b8d3c: the drone's fence (polygons, My zones) is red #c9353d on the Simple fly map, as the S32 zones
    (classic colours unchanged). 1d4db9451: its FENCE_MARGIN band (was classic orange) in the same red.
    Tablet checked with an uploaded My zone (then deleted and 0 zones sent again).
  - 6cc88f59c: warn rows of the alert stack get a close button (x), the alert then lives in the messages panel
    (tst_alertstack test_close_warn_row). Red / controllable rows have none.
    Tablet checked (SITL: Go here next to a My zone -> "12 m ahead" warn row, x closes it, it stays in Messages;
    the scale bar sits under the row and moves back up).
  - d60d36754: the map scale bar moves below the alert stack while alerts show.
  - ed84c6ee0: static check of alert titles in the 760 px stack (578 px at 26 Bold): 35 warnings
    (en 4, ja 10, vi 4, da 5, de 3, pt 9, ko 0); such titles elide. Shorter translations would fix them.
  - Already fixed before: A4 #41520, A7 #41523, D8 #41570, B19 #41543; C3 #41547 Wont Fix (QA).
  - Tests 573/573, static checks 0 failures.
- Pushed, PR #394 (-> feature/simple-ui-v1.2). Local code review high: fixed d5b8f45d1 (S39 sets FENCE_TYPE bit 4 again
  when areas are accepted while the fence is on) and 13ecb23ff (SBanner.key: a closed row comes back for another
  alert). Open: FENCE_TYPE 4 -> 0 leaves FENCE_ENABLE on with no type (SITL started the mission; real drone not checked).
- Branch `fix/ui-c5-rail-2026-12-23` (on top of #394, not pushed): 705f57460 bug #41549 C5, rail Resume while paused
  (Go here too) and Returning / Land now while returning (tablet + SITL checked; Tuleap In QA, Notion 완료).
  8f9b9bc7e bug #41574 G1 (user option a): the point speed shows what the drone flies (own -> set at an earlier point
  -> drone WPNAV_SPEED -> app default without a drone) with a source line; upload unchanged. A set speed stays for
  the following points (ArduPilot DO_CHANGE_SPEED); "only this point" would need the old speed again at the next
  point (asked the user). Tablet + SITL checked; Tuleap In QA, Notion 완료.
  User 2026-12-23: keep "from this point to the end".
  4a4f86d53 bug #41518 A2: telemetry log saving on by default on Android too (QGCCorePlugin turned it off on mobile;
  CustomPlugin sets it back, a saved value is kept). Tablet: switch on; log file not checked (app folder). In QA.
  Also seen: rail "Landing" in Land mode (bug #41549). Left: C8 #41552 S48 About, C9 #41553 S66 NTRIP TLS / key list,
  D9 #41571 Android Keystore, D7 S60 group names. All need scope decisions.
  bug #41557 C13: 6bd37bc77 S39 drone row "Connected · camera <model> detected" (MAVLink camera only; SITL has
  none, so the tablet showed "Connected"). Wind row: first Weatherbit (719559f1f, 25d3e8211), then (user 2026-12-23,
  Weatherbit is paid for a product after its trial; argosALES uses it via RapidAPI with the company key) MET Norway
  Locationforecast 2.0 /complete (free, commercial use allowed, no key, CC BY 4.0 → row says "MET Norway"):
  custom/src/SimpleWeather (CustomQmlInterface singleton), place rounded to 0.01°, 30 min cache, User-Agent
  "AlesQGC/2.0 github.com/argosdyne/ALES_QGC" (no personal contact, user). Strongest wind / gust of the next 2 h;
  no gusts in Korea (speed alone). MissionInfo.windCheck: >= 8 m/s caution, >= 12 strong, never a block; no data =
  grey info row (lvl -1). No key screen. Tablet: "앞으로 2시간: 4 m/s (MET Norway)".
  PR #395 (this branch -> feature/simple-ui-v1.2, rebased after the #394 squash merge). Code review high: 707741c19
  fixes; open by user choice: the place is sent to api.met.no with no off switch (keep as is).
  bug #41552 C8: df6273b9e S48 About (user 2026-12-23): Check for updates opens www.argosdyne.com/ko/downloads;
  drone row = product · firmware (no serial: the FC has no company serial); new Payload row (MAVLink camera model
  and version); Help › User manual [Open] = www.argosdyne.com; Contact support [E-mail] = mailto company e-mail;
  WhatsApp hidden (no number). Deferred: Send flight log (no Android share code yet). Tablet checked; In QA, 완료.
  D7 #41569 S60 group names / English descriptions: no change (user 2026-12-23, option c: expert screen,
  ArduPilot names + 24 plain names stay, ~1,000 descriptions not translated). Tuleap comment added (still In QA).
  Left: no Simple UI bug from this list.
  bug #41571 D9: d47c9d4ec (Core) + 952c2043d + f3d479e9f. Android 6+ SecureStore = AES-256-GCM key in the Android
  Keystore (android/src/.../SecureKeystore.java via JNI), blob "AKS1"+iv+ct; plain values of older builds are
  encrypted at start (SecureStore::protectStored in CustomPlugin), signing keys "none" re-saved as "aks". A keystore
  failure keeps the value plain. Downgrading to an older build cannot read the encrypted values (tell testers).
  Local Android builds: a new Java file in android/src is not copied into build/.../ANDROID_PACKAGE_SOURCE_DIR by
  -SkipQmake builds (xcopy runs only when the manifest is missing): copy it by hand. Tablet: camera sign-in saved
  with the old build → new build shows "kept encrypted", values read after two restarts; test values removed.
  bug #41553 C9: 6d7f3021c (Core, read-only keyIds / keyBoardCount) + 3ff0fb42e. NTRIP TLS = setting Custom/ntripUseTls
  (default off): stream, source table and mountpoint refresh use QSslSocket.connectToHostEncrypted, certificate
  checked, request sent on encrypted(), no plain fallback; switching reconnects. S66 NTRIP row with Use TLS switch
  between RTSP and Altitude Angel (Figma order); MAVLink card lists "Keys in this app" (fingerprint, date, This
  drone), no delete button (remove with the drone over USB). Tablet: TLS to ntrip.data.gnss.ga.gov.au:443 with a
  dummy account gave 401 over TLS; TLS off + port 2101 gave 401 over plain TCP. Tablet RTK values restored, but
  rtcmSource stays 1 (NTRIP, RTK off) instead of 0. Figma MCP call limit reached on 2026-12-23 (S66c frame not read).
  Seen, not fixed: S22 RTK badge said "RTK 고정" while the NTRIP login failed (SITL GPS fix type).


## 2026-12-23 evening: tablet check of the merged build (V02.00.00BT03, 3b335a9f4), branch `fix/ui-resume-result-2026-12-23`
  Passed on tablet + SITL: S48, S66, A2 log switch, take-off 10 m, Land / RTL rail texts, S23 speed, S39 wind and
  drone rows, mission start -> pause -> resume -> end -> land.
  7402cc99e Resume only after a pause that interrupted the mission (found in this check, since f70f934d6 2026-12-04):
  take-off -> Pause -> Resume started the mission stored on the drone (it climbed to 36 m and headed for a waypoint
  inside a red zone; stopped and landed). SimpleVehicleState._missionLatch / pausedInMission, _canResume uses it
  (rail Resume, pause banner "Resume mission", set-waypoint). Failing test first: tst_vehiclestate
  test_pausedInMission_only_after_mission. Tablet: take-off pause = Return home + Land only; mission pause -> Resume
  continues. No Tuleap bug yet (ask the user).
  S91 result card "not shown" in the first check was not a bug: the card comes 1.5 s after the disarm (decide timer)
  and the screenshot was taken within that time. Debug build: the card showed after two missions (with and without
  pause / resume). SITL note: the second-run mission ended in RTL mode (ArduPilot switched, not the app), the first in
  mission mode; both give the card.
  SITL drone holds the test mission (2 waypoints outside the red zone, 50 m, RTL); the plan editor copy is not saved.
  Follow-up tablet check (clean APK of 4016d8b28, SITL): mission pause -> Wi-Fi off 12 s -> back: Resume kept;
  app restart while paused in a mission: no Resume (Return home + Land only; the mode sheet "Mission" continues the
  mission, Advanced mode); mission -> Loiter -> pause: no Resume; Go here -> pause: rail Resume = continue Go here
  (go card, unchanged), after Cancel no Resume; mission -> Return -> pause: no Resume; Land in the middle of a
  mission -> S92 "Mission not finished · stopped after waypoint 2" with Continue from waypoint 2 (not pressed).
  No qrc:/simple warnings. Not checked: S91 after a mission that lands in mission mode (SITL switched to RTL).
  SITL drone is landed ~160 m from home.
  User 2026-12-23: keep "no Resume after an app restart while paused" (unknown = conservative). If the field asks
  for a Simple-mode way to continue, add a slide-confirm sheet ("fly the drone's mission from waypoint N"), Figma first.

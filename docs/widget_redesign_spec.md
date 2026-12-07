# Android 홈 위젯 리디자인 명세 (2차 시안, 2026-12)

사용자가 Figma 2차 시안("VIA Formula 홈 위젯 · 2차 시안")을 확정했다. 이 문서는 그 시안을
Android RemoteViews 레이아웃으로 옮기기 위한 치수·색·데이터 명세다. **Android 만** 바꾼다
(iOS WidgetKit 은 이번 범위 밖 — 새 데이터 키는 iOS 에 해가 없어야 한다).

## 공통 원칙

- 장식을 걷어낸다: 빨간 제목 막대(accent_bar), 구분선, stat 카드 배경, MY PICKS 글로우는 **쓰지 않는다**.
- 위계는 "작은 영문 라벨(킥커) + 큰 값" 으로 세운다.
- 킥커: 9sp, `sans-serif-medium` bold, `letterSpacing 0.14`, 색 `fmk_dim`, 대문자.
- 큰 값·약어: `sans-serif-black`. 보조 숫자: `sans-serif-medium` bold.
- 색은 지금처럼 전부 `context.fmkColor(R.color.fmk_*)` 로 칠한다(투명 모드에서 한 단계씩 진해지는
  기존 규칙 유지). 시안의 white/text/dim/red 는 각각 `fmk_white/fmk_text/fmk_dim/fmk_red`.
- 팀 컬러 세로 줄: 폭 4dp, 모서리 2dp, **위젯 안쪽 높이를 꽉 채운다**(패딩 안쪽 전체 높이).
- 위젯 크기 기준: 4×2 ≈ 336×176dp, 2×2 ≈ 160×176dp. 2셀 폭 판정은 <250dp → 콤팩트(One UI 는 2셀을 201dp 로 알려 줘 180 기준으론 전환되지 않았다 — 2026-12 실기기 확인). 순위 위젯은 <300dp → 콤팩트(오른쪽 칸 150dp 고정이라 그 아래에선 1위 칸이 잘린다).
- 모든 TextView 는 `style="@style/FmkWidgetText"`, `includeFontPadding=false`, `maxLines=1`.
- 기존 구조(본문 `*_content.xml` + 래퍼 `X.xml`·`X_shadow_dark.xml`, `fmkWidgetLayout` 표)를 유지한다.
  레이아웃 파일 이름과 루트 id 는 바꾸지 않는 편이 안전하다(Provider·테스트·미리보기가 참조).
- 투명 + 다크 테마의 글자 그림자를 조금 강화한다(시안: 가까운 그림자 y1 blur3 55% + 넓은 그림자
  y3 blur14 50%). TextView 는 그림자를 하나만 가질 수 있으니 `FmkWidgetShadow.*` 값을
  radius 6~8 / dy 2 / 검정 70% 정도로 올리는 선에서 맞춘다. 실기기에서 번져 보이면 되돌린다.
- 변동 표시(▲/▼)는 기존 `*Change`·`*ChangeColor` 데이터를 그대로 쓴다. 변동이 없으면("–" 또는 빈 값) 숨긴다.

## 1. 일정 4×2 (`widget_fmk_default`)

루트: 가로 배치, 패딩 가로 18dp · 세로 16dp, 좌우 영역 간격 18dp.

- **왼쪽(가변 폭, 세로 배치)**
  - 킥커 `NEXT RACE · ROUND 24` (라운드를 모르면 `NEXT RACE`)
  - 위 여백 5dp → GP 이름 20sp black, `fmk_white` (예: "아부다비 그랑프리")
  - 위 여백 3dp → 날짜·서킷 11sp medium, `fmk_text` (예: "12월 4일 – 6일 · 야스 마리나"). 데이터 없으면 GONE
  - (남는 공간)
  - `다음 세션 · FP1` 10sp bold, `fmk_red` — 하이라이트 세션의 짧은 이름
  - `금 18:30` 25sp black, `fmk_white` — 하이라이트 세션의 요일 + 시각
  - 하이라이트 세션이 없으면(주말 종료 등) 이 두 줄은 GONE
- **오른쪽(고정 폭 128dp, 세로로 5행 균등)**: 세션 행
  - 세션 짧은 이름 12sp (가변 폭) + `금 18:30` 12sp bold (오른쪽 정렬)
  - 다음 세션: 이름 bold `fmk_white`, 시각 `fmk_white`
  - 지난 세션: 이름·시각 `fmk_ghost`
  - 나머지: 이름 medium `fmk_text`, 시각 `fmk_dim`
  - 빨간 점(dot)은 없앤다
- **폭 250~330dp**: 같은 레이아웃을 쓰되 왼쪽 칸이 좁아 전부 말줄임되므로(갤럭시 S21 제보, 2026-12) 문구를 줄인다
  - 같은 칸 수라도 dp 폭은 '화면 크게/작게 보기' 배율에 따라 다르다. 1080px 화면·4열 격자의 3칸은 가장 작게 315dp(S25 실측) / 중간 262dp(S21 제보) / 기본 229dp(→콤팩트), 4칸은 429 / 357 / 313 / 크게 278dp
  - 오른쪽 칸: 128dp 받침(`sp_rows_min`)을 GONE → 내용 폭(≈100dp)까지 줄어듦. 세션 이름은 2×2 와 같은 영문 약어(`QUALI`/`SPRINT`/`SQ`/`RACE`)
  - 왼쪽: 킥커 `NEXT RACE`(라운드 생략), GP 이름은 `그랑프리`→`GP` 후 20~11sp 맞춤, 날짜만(서킷 생략), `NEXT · FP1`, 시각 22sp 이하
- 세션 짧은 이름(세션 id 기준): fp1→FP1, fp2→FP2, fp3→FP3, qualifying→퀄리파잉,
  sprint_qualifying→스프린트 퀄리, sprint→스프린트, race→레이스. 모르는 id 면 저장된 이름.
- 요일은 `session{n}Date`("12.4 금")의 마지막 토큰.

## 2. 일정 2×2 (`widget_fmk_compact`)

루트: 세로 배치, 패딩 가로 16dp · 세로 14dp.

- 킥커 `NEXT · FP1`, 색 `fmk_red` (하이라이트 세션 약어 — 기존 `shortSessionName` 영문 약어 사용)
- 위 여백 3dp → 시각 `18:30` 36sp black `fmk_white`
- 위 여백 2dp → `12월 4일 금요일` 11sp medium `fmk_text` ("12.4 금" 을 풀어 쓴 것)
- (남는 공간)
- GP 짧은 이름 `아부다비 GP` 15sp black `fmk_white` ("그랑프리" → "GP")
- 위 여백 2dp → 킥커 `ROUND 24` (모르면 GONE)

## 3. 드라이버·팀 순위 4×2 (`widget_fmk_standings`)

루트: 가로 배치, 패딩 가로 18dp · 세로 16dp, 간격 14dp. 맨 왼쪽에 **1위 팀 컬러 세로 줄**.

- **왼쪽(가변 폭, 세로)**: 1위 강조
  - 킥커 `DRIVERS · P1` / 팀은 `TEAMS · P1`
  - (남는 공간)
  - 1위 약어(`stDriver1Short`) — 드라이버 44sp black, `letterSpacing -0.03`. 팀은 영문 이름이 길어 **22sp**
  - `390 PTS` 16sp black `fmk_white`
  - 위 여백 2dp → 한글 이름(`stDriver1Name`) 11sp medium `fmk_text`
- **오른쪽(고정 폭: 드라이버 140dp, 팀 150dp, 세로로 4행 균등)**: 2~5위
  - 순위 12sp bold `fmk_dim` (폭 12dp) · 간격 8dp · 약어 (드라이버 17sp black / 팀 12sp black) `fmk_white`
  - 내 드라이버/내 팀이면 약어 옆(간격 6dp)에 **MY 태그**: 8sp black, 패딩 가로 5dp·세로 1dp, 모서리 4dp.
    불투명: 배경 `fmk_red` 16%, 글자 `fmk_red`. 투명: 배경 `fmk_red` 90%, 글자 흰색.
  - 변동 9sp bold (있을 때만) · 포인트 13sp bold `fmk_white` (오른쪽)
- 1위가 내 드라이버/팀이면 킥커를 `DRIVERS · P1 · MY` 로 쓴다.
- **5위 밖의 내 드라이버는 표시하지 않는다**(Top 5 그대로 — 사용자 미결정 사항이라 동작을 바꾸지 않는다).
- 팀 약어/이름: 팀 행은 영문 대문자 이름(`MERCEDES`, `FERRARI`, `RED BULL`…)을 약어 자리에 쓴다.
  지금 `stTeam{n}Short` 가 무엇을 담는지 확인하고, 4×2 에 쓸 영문 이름이 없으면 키를 추가한다.

## 4. 드라이버·팀 순위 2×2 (`widget_fmk_standings_compact`)

루트: 세로, 패딩 가로 16dp · 세로 14dp.

- 킥커 `DRIVERS` / `CONSTRUCTORS`
- 위 여백 4dp → 3행 균등: 순위 13sp bold `fmk_dim`(폭 10dp) · 간격 10dp · 약어 21sp black `fmk_white`(가변)
  · 포인트 14sp bold `fmk_white`
- 팀은 3글자 약어(MER/FER/RBR…). 행별 팀 컬러 막대는 없앤다.

## 5. MY DRIVER / MY TEAM 2×2 (`widget_fmk_my_driver`, `widget_fmk_my_team`)

루트: 가로, 패딩 가로 16dp · 세로 14dp, 간격 11dp. 맨 왼쪽 팀 컬러 세로 줄.

- **내용(가변 폭, 세로)**
  - 윗줄: 킥커 `MY DRIVER`(가변) + 변동 `▼1` 9sp bold(변동색, 없으면 GONE)
  - 위 여백 4dp → 약어: 드라이버 `HAM` 40sp black `letterSpacing -0.03` / 팀 `FERRARI` 24sp black
  - 위 여백 1dp → 보조 10sp bold `fmk_dim`: 드라이버는 영문 이름(`Lewis Hamilton`), 팀은 드라이버 약어(`HAM · LEC`)
  - (남는 공간)
  - 아랫줄(아래 정렬): `P4` 30sp black(가변) + `261` 18sp black + 간격 3dp + `PTS` 9sp bold `fmk_dim`
- 미설정(empty) 상태 화면은 기존 문구·동작을 유지하되 글로우만 없앤다.

## 6. MY DRIVER 4×2 (`widget_fmk_my_driver_wide`)

루트: 가로, 패딩 가로 18dp · 세로 16dp, 간격 14dp. 맨 왼쪽 팀 컬러 세로 줄.

- **왼쪽(가변, 세로)**: 킥커 `MY DRIVER` → (남는 공간) → `HAM` 52sp black `letterSpacing -0.03`
  → 위 여백 2dp → `Lewis Hamilton` 13sp bold `fmk_text` → 위 여백 1dp → `Ferrari` 10sp bold `fmk_dim`
- **오른쪽(내용 폭, 오른쪽 정렬, 위·아래로 벌림)**: 카드 배경 없이 숫자만
  - 위: [변동 `▼1` 9sp bold + 간격 5dp + 킥커 `POS`] 아래에 `P4` 32sp black
  - 아래: 킥커 `PTS` 아래에 `261` 32sp black

## 7. MY TEAM 4×2 (`widget_fmk_my_team_wide`)

루트: 가로, 패딩 가로 18dp · 세로 16dp, 간격 14dp. 맨 왼쪽 팀 컬러 세로 줄.

- **왼쪽(가변, 세로)**: 킥커 `MY TEAM` → (남는 공간) → `FERRARI` 34sp black `letterSpacing -0.025`
  → 위 여백 2dp → 한 줄(아래 정렬): `P2` 22sp black · 간격 10dp · `510` 18sp black · 간격 3dp · `PTS` 9sp bold `fmk_dim`
  (변동은 `PTS` 뒤 9sp bold, 있을 때만)
- **오른쪽(고정 폭 112dp, 세로, 위·아래로 벌림)**: 위에 킥커 `DRIVERS`, 아래에 드라이버 2행(행 간격 8dp)
  - 약어 21sp black `fmk_white`(가변) · 간격 8dp · 순위 `P4` 11sp bold `fmk_dim` · 간격 8dp · 포인트 15sp bold `fmk_white`(폭 30dp, 오른쪽 정렬)

## 새 데이터 키 (브리지 `fmk_home_widget_bridge.dart` → Kotlin, 수동 동기화)

| 키 | 타입 | 예 | 용도 |
|---|---|---|---|
| `scheduleRound` | int | 24 | 일정 킥커. 0/없음이면 라운드 생략 |
| `scheduleDateRange` | String | `12월 4일 – 6일` | 일정 4×2 둘째 줄 (KST 기준, 달이 바뀌면 `11월 29일 – 12월 1일`) |
| `scheduleCircuit` | String | `야스 마리나` | 일정 4×2 둘째 줄. 짧은 서킷 이름 — `lib/data` 에 있는 값 중 가장 짧은 표기를 쓰고, 없으면 생략 |

- 키가 아직 없는 기기(앱을 한 번 열기 전)에서도 깨지지 않아야 한다 — 모두 선택 값.
- MY 태그 판정에는 이미 저장되는 `myDriverCode` / `myTeam*` 를 쓴다.
- 브리지에 주석으로 "Kotlin 과 수동 동기화" 관례를 유지하고, `test/fmk_home_widget_bridge_test.dart` 에 새 키 검증을 추가한다.

## 건드리지 말 것

- 위젯 탭 딥링크(`fmkwidget://…`), 6시간 WorkManager 갱신, 위젯 테마·투명 설정 키와 동작.
- iOS(`ios/`) 코드, Now Bar 관련 코드(`LiveActivityService.kt`, `NowBar*.kt`).
- 위젯 종류·`*_widget_info.xml` 의 크기 설정. 다만 위젯 선택 화면 미리보기(`*_preview.xml`)는 새 디자인에 맞춘다.

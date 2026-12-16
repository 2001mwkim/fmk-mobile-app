# 비아 포뮬러 / Via Formula (fmk_app)

포뮬러 매거진 코리아(Formula Magazine Korea)가 운영하는 F1 팬용 Flutter 앱(Android 우선). 2026 시즌 일정·순위·직관 가이드·라이브 타이밍을 제공한다. 기존 Next.js 웹앱의 UI를 이식한 프로젝트라서, 화면 코드 주석에 웹 컴포넌트 출처(`components/...tsx`)와 색상 원본값을 적는 관례가 있다.

- **앱 표시명**: "비아 포뮬러" (영문 브랜드 "Via Formula", 스토어명 후보 "비아 포뮬러 - 일정·라이브·직관")
- **운영 브랜드**: "Formula Magazine Korea" / "포뮬러 매거진 코리아" — 출처·운영사 맥락에서는 이 이름을 유지한다
- 패키지/번들 ID(`kr.formulamagazine.fmk`)와 `fmk_*` 코드 식별자·파일명은 브랜드 변경과 무관하게 **변경 금지**

## 자매 저장소 (중요)

라이브 데이터는 별도 저장소의 collector가 제공한다:

- **웹/collector**: GitHub `2001mwkim/fmk-f1-calendar` — Windows 머신은 `C:\Users\2001m\fmk-f1-calendar`, Mac 은 `~/Documents/fmk-f1-calendar`
- collector 소스: `scripts/signalr-live-collector.ts` — F1 SignalR 피드 구독 → `live.json` HTTP 서빙
- **배포**: main 브랜치 push → Railway 자동 배포 (`https://live-production-c03d.up.railway.app/live.json`)
- 타입 동기화: 웹 `lib/live/types.ts` ↔ 앱 `lib/models/live_session.dart`는 **수동 복제** 관계다. collector가 내려주는 필드를 바꾸면 양쪽 모두 고칠 것.
- collector mock 모드: `LIVE_MOCK_MODE=live LIVE_MOCK_SESSION_TYPE=race|sprint|qualifying|practice npm run live-collector:dev` (+`LIVE_MOCK_NO_LAP_TIMES=1`로 랩타임 수신 전 상태 재현)
- 소식(뉴스) 수집기도 같은 저장소: `scripts/news-rss-collector.ts` (`npm run news-collector`) — 계약은 앱 `docs/news_api_contract.md`, 사용법은 `docs/news_rss_collector.md`. Railway collector 프로세스가 주기 수집(`scripts/news-scheduler.ts`, 기본 30분) 후 `/news.json` 으로 서빙하고, Vercel `/api/news` 가 `NEWS_JSON_REMOTE_URL` 로 이를 중계한다(배포 계획: `docs/news_deployment_plan.md`). 앱 기본값은 `HttpNewsRepository`(origin 은 `lib/services/news_repository.dart` 의 `kNewsApiBaseUrl`, `--dart-define=NEWS_API_BASE_URL` 로 재정의). 소식 화면은 `fetchFeed` 로 **마지막으로 받은 기사를 prefs 에 보관**(30분 캐시)하고 당겨서 새로고침·'다시 시도'를 제공한다 — 통신 실패는 빈 목록이 아니라 '저장된 기사 + 실패 안내'로 보여준다(2026-12). 강제 새로고침은 Vercel 요청 1건이니 자동 새로고침을 붙이지 말 것
- 챔피언십 순위도 같은 방식: `scripts/standings-scheduler.ts` 가 F1DB 릴리스를 주기 확인(기본 6시간, 태그 같으면 다운로드 스킵) → `/standings.json` → Vercel `/api/standings`(`STANDINGS_JSON_REMOTE_URL`). 앱은 `HttpStandingsRepository` 로 받아오되 **실패 시 `lib/data/standings.dart` 정적 데이터로 폴백** — 정적 파일은 삭제 금지(오프라인/서버 장애 대비 초기값). 수동 갱신 스크립트 `update-standings.ts` 도 같은 `standings-fetcher.ts` 를 사용
- **F1TV 구독 토큰**(2026-10~): Position.z·TeamRadio 는 토큰이 붙은 연결에만 온다(그 외 토픽과 `/static/<연도>` 아카이브도 2026-10-15 부터 토큰 필수 — 단 팀라디오 mp3 는 토큰 없이 열림). collector `scripts/f1tv-token.ts` 가 보관·교체(`POST /admin/f1tv-token`, `npm run f1tv-token`)·만료 메일(Resend)을 맡는다. 토큰 수명 4일이라 **레이스 주말 첫 세션 36시간 전부터 6시간마다 갱신 메일**, 그 밖엔 만료 24시간 전 1회. 만료 토큰은 헤더에서 빠져 기존 공개 토픽은 계속 받는다. 2026-11 부터 Railway 볼륨(`F1TV_TOKEN_FILE=/data/f1tv-token`)에 저장돼 재배포에도 유지되고, 운영자 크롬 확장 `tools/f1tv-token-extension/`(자매 저장소)이 formula1.com 로그인 쿠키에서 새 토큰을 자동 업로드한다. **이 Windows 머신의 Claude 샌드박스에선 node fetch 가 Railway 에 닿지 않아** `npm run f1tv-token` 은 샌드박스 밖에서 돌려야 한다
- 타이어 컴파운드: 앱 `services/tyre_allocation_service.dart` 가 `live.formulamagazine.kr/tyres.json`(collector `data/tyres.json`, 6시간 캐시)을 번들 `gp_guides.dart` 보다 우선한다. **파일은 사람이 채운다** — collector `scripts/tyres-watch.ts` 가 피렐리 RSS 를 6시간마다 읽어 새/다른 값을 근거 문장과 함께 메일(Resend)로 알리고, 반영은 `npm run tyres -- add <raceId> C? C? C? <출처>` → commit → push. 자동 반영하지 않는 이유는 보도자료 문장 파싱 오류가 앱에 그대로 나가기 때문(2026-11 결정)
- 레이스 결과도 같은 방식: `scripts/race-results-scheduler.ts` → `/race-results.json` → Vercel `/api/race-results`(`RACE_RESULTS_JSON_REMOTE_URL`). **앱은 round 가 아니라 raceId 로 조회**(취소 GP 로 F1DB round 와 앱 round 가 어긋남 — 서버가 circuitId 조인으로 앱 raceId 를 내려줌). GP 상세 화면이 `HttpRaceResultsRepository` 로 **세션별 결과**(`sessions[]`: FP1~레이스, 세션 선택 탭)를 받고, 실패/미존재 시 정적 레이스 결과 또는 "결과 데이터 준비 중" 카드 유지. 표시 규칙: 레이스/스프린트는 1위 총시간+갭, 연습/퀄리는 행별 랩타임. `circuitIdByRaceId` 맵은 `race-results-fetcher.ts` 가 단일 출처

## 명령어

```bash
# 개발 머신은 두 대다: Windows(안드로이드 릴리스 서명 키 보유)와 Mac(iOS/워치 빌드).
# Windows 에서 flutter 가 PATH 에 없으면: C:\Users\2001m\flutter\bin\flutter.bat
# Mac 은 /opt/homebrew/bin/flutter (PATH 에 있음)
flutter analyze
flutter test
# 실기기용 빌드는 프로덕션 collector URL을 주입한다
flutter build apk --debug --dart-define=LIVE_JSON_URL=https://live-production-c03d.up.railway.app/live.json
# 릴리스 빌드 — 라이브 URL(Cloudflare)도 레이스 중 10초 폴링도 기본값이라 플래그 불필요
flutter build appbundle --release
# 로컬 collector 사용 시(dart-define 생략): 기본값 http://localhost:8787/live.json
```

## 구조

- `lib/data/` — 정적 데이터(2026 일정 `races.dart`, 결과 `race_results.dart`, 순위, 서킷, 국기, 팀 컬러) + **드라이버 매핑 `drivers.dart`**(코드→한글 이름/팀 액센트 — 시즌 라인업 변경 시 이 파일만 수정)
- `lib/models/live_session.dart` — 라이브 스냅샷 모델 + 표시 규칙(노출 기한, 세션 활성 판정 등 정책 함수 다수)
- `lib/services/` — `live_session_service`(live.json fetch/파싱), `live_session_controller`(폴링·유지 정책), `notification_*`(로컬 알림), `fmk_home_widget_bridge`(Android 홈 위젯 데이터 저장)
- **라이브 트랙맵·팀 라디오**(2026-10, F1TV 토큰 필요): 라이브 센터 상단 `widgets/live_track_map.dart` + 타이밍 표 아래 `widgets/live_team_radio_card.dart`. 좌표는 collector `/positions.json?delay=N`(최근 6초를 2Hz 로 솎은 묶음, `lib/live/positionFeed.ts`)을 `services/live_positions_controller.dart` 가 **카드가 떠 있고 포그라운드일 때만 3초 폴링**해 5초 뒤처져 보간 재생한다(디바이스당 시간당 1,200건·≈1MB, 전부 Cloudflare — Vercel 폴백 없음). 지연은 라이브 센터 영상 지연과 같은 값을 쓴다. 카드는 live.json `positionsAvailable` 이 true 일 때만 뜬다(토큰 없음·세션 사이엔 요청 0). 배경은 `assets/track_outlines.json`(F1 아카이브 1랩 궤적, 24개 서킷 — collector `npm run track-outlines` 로 재생성, 신규 서킷 추가 시 그 GP 첫 세션 후 다시 돌릴 것). 무전은 live.json `teamRadio` 목록만 받고 mp3 는 `just_audio` 로 F1 서버에서 직접 스트리밍(토큰 불필요 실측). 개발용 재생: collector `LIVE_MOCK_MODE=live LIVE_MOCK_RACE_ID=mexico-2026 POSITION_REPLAY_FILE=<Position.z.jsonStream>`. **무전 자막**(2026-11): F1 은 무전 텍스트를 주지 않아 collector `scripts/team-radio-transcriber.ts` 가 새 무전의 mp3 를 미리 받아써(Groq 무료 한도의 `whisper-large-v3-turbo` 우선, 없으면 OpenAI) 화자 구분·한국어 번역(`claude-haiku-5-5`)한 뒤 `teamRadio[].lines`(`speaker`/`en`/`ko`)로 내려준다 — `lines` 없음=준비 전, 빈 배열=말 없는 무전. 수익이 없는 기능이라 비용 0 에 가깝게 유지한다(2026-11 결정) — `GROQ_API_KEY`(또는 `OPENAI_API_KEY`)+`ANTHROPIC_API_KEY` 둘 다 있을 때만 켜지고 앱 요청은 늘지 않는다. 카드의 '원문 보기' 토글로 영어 원문 전환
- **팬 참여 기능**(2026-11, 브랜치 `feature/fan-engagement`, collector 는 자매 저장소 `feature/gap-history-and-polls` — **collector 를 먼저 배포**):
  - 중계 싱크 맞추기: 라이브 센터 지연 시트 › '중계 화면에 맞추기'(`widgets/broadcast_sync_sheet.dart`, 계산 `models/broadcast_sync.dart`). 레이스는 live.json `recentLapStarts`(랩 시작 수신 시각), 연습·퀄리는 `remainingTime`@`updatedAt` 기준. 잰 값은 prefs `live_center_broadcast_sync_seconds`('내 중계' 프리셋)
  - 첫 실행 온보딩 `screens/onboarding_screen.dart`(소개 → MY PICKS → 알림). prefs `onboarding_completed_v1`. 예전 알림 권유 팝업(`notif_optin_prompted_v1`)을 본 기존 사용자는 건너뛴다
  - 알림 세분화: `NotificationPreferences` 에 시점(5/15/30/60분, `notification_lead_minutes`)·결과 알림(`notification_result_reminders`, 예상 종료+5분, id 27xxxx, 순위 미포함)·GP별 끄기(`notification_muted_races`). 설정 변경은 `NotificationSettingsController.apply` — 새 카테고리를 켤 때만 권한 요청. 실시간 이벤트 알림(피트·순위 변동)은 서버 푸시가 필요해 범위 밖
  - 공유 카드 `widgets/share_card.dart`(1080×1350, 항상 검정 배경, F1/팀 로고 없음, `share_plus`). GP 상세 결과·순위 탭
  - 맞대결: 드라이버 상세 H2H 가 팀메이트 기본 + '상대 바꾸기'(MY PICKS 선택기 재사용)
  - 갭 추이 `widgets/live_gap_chart.dart` ← collector `/gap-history.json?delay=N`, `services/gap_history_controller.dart` 가 **카드가 떠 있고 포그라운드일 때만 30초 폴링**(디바이스당 시간당 120건, 전부 Cloudflare). 레이스/스프린트 전용
  - 팬 투표 `widgets/race_polls_card.dart`(GP 상세): 우승·폴 예측 + 레이스 평점. collector `GET /polls.json?raceId=`(Cloudflare 30초 캐시 + 앱 60초 캐시) / `POST /polls/vote`. 계정 없이 설치별 UUID v4(prefs `polls_device_id`), 서버는 소금 친 해시만 저장. 서버가 GP 를 모르거나 실패하면 카드를 숨긴다. collector 쪽은 Railway 볼륨(`POLLS_DATA_DIR`)과 `POLLS_DEVICE_SALT` 가 필요
  - 예측 랭킹(2026-12, collector 는 2026-12-07 배포): 투표 카드 맨 아래 줄 → `screens/prediction_leaderboard_screen.dart`. collector `scripts/polls-leaderboard.ts` 가 우승·폴 예측을 **F1DB 확정 결과로만** 채점한다(우승 = 고른 드라이버의 순위 포인트 25-18-…-1, 폴 = 예선 1~3위 10/6/4, 동점은 적중 수 → 공동 순위). 점수는 저장하지 않고 "투표 파일 + 결과"로 매번 다시 계산. `GET /polls/leaderboard.json`(상위 100, 엣지 5분 캐시) / `POST /polls/me`(내 순위·GP별 기록·인증 코드, 캐시 없음 — **투표한 적 있는 기기만**, 앱 5분 캐시) / `polls.json` 의 `result`(정답 TLA). 닉네임은 서버가 기기 해시에서 자동 생성(입력 없음 → 욕설 필터·신고 불필요), 배점 문구는 화면 `_RulesCard` 와 collector 상수를 함께 고칠 것. **경품 이벤트 본인 확인은 인증 코드**(닉네임은 겹칠 수 있고 캡처는 위조 가능): 앱은 눌러야 보이게 하고, 운영자는 자매 저장소에서 `npm run polls-verify -- "<닉네임>" <코드>`(`POST /admin/polls/verify`, `F1TV_ADMIN_SECRET`). `POLLS_DEVICE_SALT` 를 바꾸면 닉네임·코드가 전부 바뀐다. 기기 ID 를 여러 개 만드는 조작은 못 막으니 경품은 GP 1회 순위가 아니라 시즌 누적·추첨에 걸 것
- **시즌 리캡**(2026-12): 홈 상단 `widgets/home_season_recap_card.dart`(12/1~이듬해 2월 말만 노출, `isSeasonRecapVisible`) + 같은 기간 첫 실행 때 1회만 뜨는 안내 시트 `widgets/season_recap_intro_sheet.dart`(prefs `recap_2026_intro_shown`, 온보딩·업데이트 팝업을 본 실행에는 미루고 리캡을 이미 연 사람은 건너뜀 — `app.dart` `_runStartupPrompts`) → 전체 화면 스토리 `screens/season_recap_screen.dart`(탭으로 넘김·길게 눌러 멈춤·장별 이미지 공유, 항상 검정+팀 컬러 빛이라 테마와 무관). 계산은 `models/season_recap.dart` 의 순수 함수 `buildSeasonRecap` — 새 서버 작업 없이 `/race-results.json`(레이스·퀄리·스프린트 포인트)과 순위만 쓴다. 마지막 그랑프리 결과가 들어오기 전엔 'n라운드까지'로 표기하고 들어오면 자동으로 최종본이 된다. '출발 순위'는 퀄리파잉 결과라 문구는 '퀄리파잉 n위 → 레이스 m위'로만 쓴다(그리드 페널티 미반영). 내년에 다시 쓰려면 노출 기간·시즌 연도 상수만 바꾸면 된다. **나의 관람 기록**: 리캡을 처음 열면 `widgets/recap_setup_view.dart` 가 챙겨본 레이스(기본 전부 선택)·퀄리파잉/연습 포함 여부·올해의 레이스·직관을 묻고 `services/recap_watch_store.dart`(prefs `recap_2026_*`, 서버 전송 없음)에 저장 → `buildWatchRecap` 이 '라이브로 챙겨본 시간 n분+'(레이스는 우승자 기록으로 실제 진행 시간, 10분 단위 내림)·새벽 레이스 횟수(KST 0~6시 시작)·주행 거리·관람 유형을 만든다. 앱은 실제 시청을 모르므로 **다른 사용자와의 비교·'상위 n%'는 만들지 않는다**(지어낸 숫자가 된다). 사진은 `data/standing_profiles.dart` 의 위키미디어 공용 라이선스 확인분만 쓰고, **작가·라이선스를 장 아래 글자로 찍어** 공유 이미지에도 남긴다(CC BY/BY-SA 조건). 인물 사진이 없는 드라이버는 캡션에 이름이 명시된 주행 사진 **디자인(2026-12 리디자인)**: 장마다 다른 그림을 쓴다 — 부품은 `widgets/recap_graphics.dart`(배경 도형 `RecapBackdrop`, 국기 도장판, 서킷 지도, 순위 막대, 타일, 성적표, 배지, 앱 서명 `RecapBrand`). 모든 장 아래 가운데에 앱 아이콘(`assets/icon/app_icon.png`)+"비아 포뮬러"를 찍고 마지막 장은 크게. 그랑프리 사진은 `data/race_photos.dart`(위키미디어 13곳 + 플리커 CC 2곳 — 없는 곳은 서킷 지도만), 사진을 쓴 장은 작가·라이선스를 글자로 찍는다. 장 바탕은 `RecapTone`(dark/solid 팀 컬러 단색/light 종이색) 세 가지를 섞어 쓰고, 글자·도형 색은 `pureWhite` 가 아니라 `RecapInk.of(context)` 로 읽는다(밝은 장에서 안 보임). **리캡의 큰 글자·숫자만 `recapHeavy`(w900)/`recapStrong`(w800)을 쓴다 — 앱의 'w700 초과 금지' 규칙의 유일한 예외(2026-12 결정, 공유용 포스터라서)**. 장 전환은 옆으로 미는 `AnimatedSwitcher`(테스트·내보내기 중엔 즉시), 사진은 켄 번스, 드라이버 사진은 `RecapPhotoSticker`(듀오톤)로 여러 장에 재사용. 팬 유형 18종(`_withArchetype`)·관람 유형 11종(`buildWatchRecap`)은 위에서부터 첫 일치 — 새 유형을 넣으면 화면의 `_archetypeIcon`/`_watchBadgeIcon` 에도 아이콘을 추가. 직관한 사람은 관람 유형이 직관 계열로 먼저 잡히고, '직관 인증' 티켓 장(`RecapTicket`)과 마지막 장 도장이 붙는다. 마지막 장 사진은 '사진 바꾸기'로 사용자가 자기 사진을 넣을 수 있다(`image_picker` 시스템 선택기 → `services/recap_photo_store.dart` 가 앱 문서 폴더에 복사, prefs `recap_2026_custom_photo`, 서버 전송 없음 — 내 사진일 땐 출처 줄을 찍지 않는다). 마지막 장은 `_SummaryPoster`(사진 카드 + 큰 숫자 둘 + 타일) — 내보낼 땐 위쪽 버튼 자리를 줄인다(`compactTop`). 본문은 `_Page`(고정 글 + `Expanded` 그림)라 새 장을 만들 때 그림을 `Expanded`/`_Fit` 안에 넣어야 작은 화면에서 넘치지 않는다
- **삼성 Now Bar(Android Live Update)** — 2026-11 삼성 Allowlist 등재(12월 초 삼성 업데이트부터 일반 사용자에게 표시). `android/.../LiveActivityService.kt`(dataSync 포그라운드 서비스, live.json 10초 폴링) + `NowBarContent.kt`(문구) / `NowBarLifecycle.kt`(유지·종료 규칙) / `NowBarStyles.kt`(Android 17 Metric 세 칸, 16 은 진행 바). Dart `services/live_activity_service.dart` 는 **시작만** 한다(세션이 live 일 때 앱이 포그라운드면 서비스 기동). **표시 문구·동작은 삼성 검증(TC·영상)을 받은 것이라 바꾸면 재검증 대상** — 규칙·문구표·TC 대응·시뮬레이션 방법은 `docs/now_bar_validation.md` 가 단일 출처. 실제 세션 없이 돌리려면 `tools/nowbar_sim_server.mjs`
- `lib/screens/`, `lib/widgets/` — 화면/위젯. 순위 패널 공용 UI는 `widgets/classification_panel_parts.dart`, 트랙맵 SVG 렌더러는 `widgets/circuit_map.dart`
- `android/.../FmkHomeWidgetProvider.kt` — **일정 위젯**(일정만 그린다). 라이브/결과 화면과 토글은 2026-08 에 제거했다 — 위젯 Provider 는 네트워크를 쓰지 못해서 라이브를 보여주려면 앱이 주기 폴링을 대신 돌려야 하는데, 그 폴링이 Vercel 무료 한도를 잡아먹었다(아래 '외부 비용 제약'). 위젯 데이터 키는 브리지와 Kotlin 양쪽에 문자열로 존재하므로 함께 수정. 백그라운드 갱신은 WorkManager **6시간** 주기이고 순위 계열 위젯이 실제로 설치돼 있을 때만 돈다(`main.dart` 의 `fmkWidgetBackgroundDispatcher` → `FmkHomeWidgetBridge.refreshStandingsFromNetwork`). 2셀 폭(<250dp)이면 콤팩트 레이아웃으로 자동 전환(`onAppWidgetOptionsChanged`)
- `android/.../FmkStandingsWidgetProvider.kt` — 챔피언십 순위 위젯. 토글이 아니라 드라이버/팀 **별도 위젯 종류**로 나뉘고, Top 5(콤팩트는 Top 3) + ▲▼ 변동(변동 없으면 숨김). 4×2 는 1위를 왼쪽에 크게 + 2~5위 4행이고 MY PICKS 행엔 MY 태그(`applyFmkMyTag`), 팀 4×2 는 약어 대신 영문명(`stTeam{n}En` → `fmkTeamDisplayName`). 데이터 키 `stDriver*`/`stTeam*` 은 브리지 `_saveStandingsPayload` 와 수동 동기화, 순위 fetch 는 6시간 캐시(서버 갱신 주기와 동일, 실패 시 번들 정적 순위)
- **Android 위젯 디자인**(2026-12 리디자인, 치수·색 명세는 `docs/widget_redesign_spec.md`): 제목 막대·구분선·stat 카드·글로우 없이 "작은 영문 킥커(9sp) + 큰 값"으로만 위계를 세우고, 팀 컬러는 맨 왼쪽 세로 줄(`accent_bar` + `setColorFilter`) 하나로만 쓴다. RemoteViews 는 글자 폭을 못 재서 길이가 제각각인 글자(GP 이름·영문 팀명)는 `fmkFitTextSp` 로 크기를 어림해 줄인다 — 레이아웃 치수를 바꾸면 Provider 의 폭 상수도 함께 바꿀 것. 피커 미리보기(`*_preview.xml`)는 본문과 같은 구조의 다크 고정 하드코딩 사본이라 본문을 바꾸면 같이 고친다. 일정 위젯의 `scheduleRound`/`scheduleDateRange`/`scheduleCircuit` 는 Android 전용 선택 키(없어도 그려짐)
- **MY PICKS(MY DRIVER / MY TEAM)** — 설정 화면의 `widgets/my_picks_card.dart`(타일 + 그리드 선택기)에서 고르고 `services/my_picks_controller.dart`(prefs `my_driver_code`=TLA, `my_team_ko`=teamKo)에 저장. 브리지 `_saveMyPicksPayload` 가 순위 행과 결합해 `myDriver*`/`myTeam*`(+`myTeamD1/D2*`) 키를 저장 — Android `FmkMyPicksWidgetProviders.kt`(`FmkMyDriverWidgetProvider`/`FmkMyTeamWidgetProvider`, 레이아웃 `widget_fmk_my_driver/team.xml`)·iOS `FmkMyPicksWidgets.swift`(kind `FmkMyDriverWidget`/`FmkMyTeamWidget`)와 수동 동기화. 표기는 TLA/영문(`data/drivers.dart` `driverNameEnByCode`, `data/teams.dart` 약어/영문명), 팀 컬러 스트라이프+글로우. 미설정 위젯 탭 → `fmkwidget://mypicks` → 설정 화면(app.dart). **홈에도 MY PICKS 카드**(`widgets/home_my_picks_card.dart`, 2026-12): 고른 드라이버·팀의 순위·포인트 → 상세 화면. `HomeStandingsCard(showMyPicks: true)` 가 품어 같은 순위 스냅샷을 넘기므로 요청이 늘지 않고, '변경'은 설정과 같은 `MyPicksCard` 를 시트로 띄운다
- **위젯 테마**(설정 › 위젯: 다크/라이트/시스템, 기본 다크) — `services/widget_theme_controller.dart` → 브리지 `updateTheme` 이 `widgetThemeMode` 키 저장. Android `FmkWidgetTheme.kt`(`forFmkWidgetTheme`/`applyFmkWidgetBackground` — 새 Provider 는 모든 정적 @color 텍스트를 이 Context 로 `setTextColor` 해야 함), iOS `FmkTheme.swift` `fmkWidgetScheme()`(각 위젯 뷰 최상위에 1회). **위젯 배경 투명**(2026-11, Android 전용 — iOS WidgetKit 은 불가라 설정에서 숨김): 불투명/투명 둘 중 하나(처음엔 25% 단계였으나 줄임), prefs `widget_bg_transparency`(0/100) → 브리지 `updateBackgroundTransparency` 가 `widgetBgTransparency` 키 저장 → `fmkWidgetTransparent()`. 투명이면 ① 배경 `widget_bg_clear` ② `fmkColor()` 가 보조 글씨를 한 단계씩 진하게(`forFmkWidgetTheme` 이 돌려주는 `FmkWidgetContext` 로 판별 — 그래서 위젯 색은 반드시 이 Context 의 `fmkColor` 로 읽을 것) ③ 순위 위젯 MY 태그를 진한 배경+흰 글씨로 ④ **다크 테마에서만 글자 그림자**(라이트의 밝은 후광은 번져 보여 뺐다). 그림자는 RemoteViews 로 못 켜서 위젯 레이아웃을 본문 `*_content.xml` + 테마만 정하는 래퍼 2개(`X.xml`=없음, `X_shadow_dark`, `android:theme`=`FmkWidgetShadow.*`)로 나누고 `fmkWidgetLayout()` 이 고른다. 위젯 TextView 는 전부 `style="@style/FmkWidgetText"`(`?attr/fmkWidgetShadow*` 참조)라서 **래퍼 없이 `*_content` 를 직접 inflate 하면 속성을 못 찾아 위젯이 깨진다**. 새 위젯 레이아웃은 래퍼 2개 + `fmkWidgetLayout` 표에 함께 추가
- `ios/FmkWidgets/` — iOS WidgetKit 익스텐션. **앱 본체·익스텐션 모두 최소 iOS 15**(2026-08-11 `2fb491d` 에서 14 → 15, Podfile 과 pbxproj 양쪽). 현재 번들에 등록된 건 `FmkHomeWidget`(일정 전용, 네트워크 없음) + 순위 2종 + MY PICKS 2종 + Live Activity. `FmkSplitWidgets.swift` 의 `FmkScheduleWidget`·`FmkLiveResultWidget` 은 라이브 제거와 함께 **등록 해제**했고 코드만 남겨 뒀다(되살리는 법은 그 파일 머리 주석). 데이터는 App Group `group.kr.formulamagazine.fmk`(UserDefaults) 공유. 라이브 fetch(`FmkLive.swift` — 표시 정책 포팅본이므로 라이브 규칙 변경 시 함께 수정)는 이제 **애플워치에서만** 쓴다. 위젯 kind 문자열·데이터 키는 브리지와 수동 동기화. Xcode 타깃 빌드 설정은 Generated.xcconfig 를 base 로 사용(버전 자동 동기화). 위젯 탭 딥링크는 `fmkwidget://…?homeWidget`(iOS 는 `homeWidget` 쿼리 파라미터 필수)
- `ios/FmkWatch/`(워치 앱) · `ios/FmkWatchWidgets/`(컴플리케이션) — 애플워치(watchOS 10+, SwiftUI 전용, Flutter 미지원). **데이터 경로**: App Group 은 아이폰↔워치 간 공유되지 않으므로 브리지가 저장을 마친 뒤 `MethodChannel('fmk/watch').sync` → `Runner/FmkWatchSync.swift` 가 App Group 전체를 WatchConnectivity(`updateApplicationContext` + 컴플리케이션 활성 시 `transferCurrentComplicationUserInfo`)로 전송 → 워치 `FmkWatchSessionBridge.swift` 가 같은 키로 워치 App Group 에 저장 후 `reloadAllTimelines`. 덕분에 `FmkWidgets/FmkLive.swift`·`FmkPayloadStore.swift` 를 워치 타깃이 그대로 공유한다(타깃 멤버십만 추가). 팔레트는 `FmkWatchTheme.swift`(다크 고정 — FmkTheme 은 UIKit 동적 색이라 워치 불가). 컴플리케이션 kind: `FmkWatchSchedule`(일정·라이브 자동 전환, 세션 창에서만 live.json fetch) / `FmkWatchDriverStandings` / `FmkWatchMyDriver`, 패밀리 inline·circular·rectangular·corner. 번들 ID `kr.formulamagazine.fmk.watchkitapp(.FmkWatchWidgets)`. **워치 실기기는 arm64_32(Int 가 32비트)** — epoch 밀리초를 `integer(forKey:)` 로 읽거나 `[String: Int]` 로 캐스팅하면 잘리거나 통째로 실패한다(시뮬레이터는 64비트라 재현 불가). `FmkPayloadStore.swift` 의 `epoch()`(double 로 읽기)·`colorMap()`(NSNumber 경유)이 그 대응이니 큰 정수를 새로 읽을 땐 같은 방식을 쓸 것. 검증은 `xcrun swiftc -typecheck -target arm64_32-apple-watchos10.0` 로 가능. 사진 시계 등 작은 슬롯(원형·코너·인라인)의 텍스트는 축약 라벨(`fmkShortSessionName`, TLA, 당일 "오늘")을 쓴다 — 긴 한글 라벨은 잘린다. 빌드: 워치 타깃이 Runner 에 임베드되어 **iOS 빌드에도 watchOS 시뮬레이터 플랫폼 설치가 필요**(`xcodebuild -downloadPlatform watchOS`), `flutter build ios --simulator` 는 `-d <시뮬레이터 UDID>` 필수
- `test/` — 주제별로 파일을 나눈다(현재 40개). 화면: app_navigation / app_ui / tablet_layout / home_hero / home_cards / home_recent_result / live_center_screen / standings_detail / news_screen / my_picks / onboarding / share_card / race_polls / prediction_leaderboard / live_gap_chart / broadcast_sync / season_recap(계산·스토리 화면). 로직: live_session_model / live_session_controller / live_session_label / live_widgets / standing_insights / race_control_ko(레이스 컨트롤 한국어 번역 — 규칙은 `lib/models/race_control_ko.dart`) / live_track_map(좌표 묶음·보간·외곽선 에셋·팀 라디오 파싱과 카드). 서비스: news_repository / race_results_repository / standings_repository / notification_settings_controller / widget_theme_controller / app_theme_controller / fmk_home_widget_bridge / live_session_service. 규약: app_version(앱 정보 화면 버전 표기 `lib/app_version.dart` 가 pubspec `version:` 과 어긋나면 실패 — 릴리스 때 두 곳을 같이 올릴 것)

## 시즌 전환 (2026-12, 현재 2027 일정)

- 일정은 시즌별 파일: `lib/data/races_2027.dart`(현재, `races`) · `races_2026.dart`(지난 시즌, `previousSeasonRaces`). `races.dart` 가 둘을 묶고 헬퍼를 둔다 — `getRaceById` 는 두 시즌 모두, `resolveLiveRace` 는 **현재 시즌 우선**(collector 가 연도 없는 `bahrain` 을 보내도 2026 세팡 개최분이 잡히지 않게), `allSeasonRaces`/`racesOfSeason`/`raceSeason`. 캘린더 화면 머리의 시즌 버튼으로 지난 시즌 일정·결과를 본다
- `lib/data/season.dart` 가 시즌 판정의 단일 출처: `kSeason`(= `races` 의 시즌), `kRecapSeason`(리캡이 다루는 시즌 — 일정이 넘어가도 따라가지 않는다), `resultsSeason()`(**결과·순위는 개막전이 끝나기 전까지 지난 시즌** — `HttpRaceResultsRepository` 의 기본 시즌과 순위 문구 '2026 시즌 최종'이 이 값을 쓴다), `getUpcomingRace`(시즌이 끝나면 null — `getNextRace` 는 끝난 뒤에도 마지막 그랑프리를 돌려주므로 **"다음 일정"을 그리는 화면은 이쪽**), `nextSeasonOpener`(다음 시즌 캘린더만 나오고 세션 시각이 없을 때 개막전만 먼저 넣는 자리, 지금은 null)
- 서킷에 묶인 번들 데이터(관전 가이드·서킷 정보·`assets/circuits/*.svg`·트랙 외곽선)는 2026 raceId 로 저장돼 있고 `circuitDataKey(raceId)` 가 같은 서킷의 2027 그랑프리를 그 키로 잇는다. 가이드는 이어 쓸 때 타이어를 비우고(원격 `tyres.json` 이 채움) 2026 우승자를 번들 결과에서 찾아 앞에 넣는다. **데이터가 없는 2027 그랑프리 3개**: `bahrain-2027`(사키르 — 2026 `bahrain` 은 세팡), `portugal-2027`(포르티망), `turkey-2027`(이스탄불) — 상세 화면은 가이드·서킷 카드 없이 그려지고 트랙맵은 외곽선이 없다. 채울 땐 새 raceId 로 직접 넣는다
- 2027 세션 시각 출처: 스프린트·퀄리·레이스는 FIA/F1 공식 발표(2026-12-09)와 대조, **연습 세션(FP)은 공식 표에 없어 f1calendar.com 공개 데이터** — 개막 전 공식 타임테이블로 재확인할 것
- 시즌이 끝나면: 홈 히어로 → 시즌 종료 카드(개막전 정보가 있으면 D-day), 라이브 센터 → '시즌 종료', 일정 위젯 → 개막전, 순위 문구 → '최종'. 리캡 홈 카드는 다음 시즌 개막 주말 시작 전까지(`isSeasonRecapVisible`), 그 뒤에도 설정 › 시즌 리캡으로 열 수 있다(`isSeasonRecapAvailable`)
- **남은 일(개막 전)**: ① 자매 저장소 — `data/races.ts`(웹 캘린더·라이브 raceId·투표·타이어 알림·토큰 메일이 모두 이 목록을 쓴다)와 `circuitIdByRaceId` 에 2027 추가, 결과·순위 시즌 상수(`RACE_RESULTS_SEASON`/`STANDINGS_SEASON`, Vercel 라우트의 `season: 2026`)는 **개막전 결과가 나온 뒤** 올리되 2026 결과도 계속 내려주게 할 것(지금은 한 시즌만 서빙 — 올리면 지난 시즌 GP 상세가 번들 레이스 결과로만 폴백한다) ② 2027 드라이버·팀 라인업(`drivers`/`teams`/`team_colors`/`driver_bios`, MY PICKS `my_team_ko` 팀명 변경 시 마이그레이션) ③ 새 서킷 3곳 데이터와 트랙 외곽선(그 GP 첫 세션 뒤 `npm run track-outlines`)
- 다음 시즌(2028)을 넣을 때: `races_2028.dart` 추가 → `races`/`previousSeasonRaces`/`kSeason` 교체, `circuitDataKey` 맵에 새 id 추가, 번들 `standings.dart`·`race_results.dart` 를 끝난 시즌 최종으로 갱신

## 컨벤션

- **색상/앱 테마**: 팔레트는 전부 `lib/theme/app_colors.dart`. 2026-08 부터 **앱 테마 3벌**(설정 › 테마) — dark(기본 — 2026-10 디자인 정리로 순검정+무채색 카드+iOS systemRed)/light(흰 배경+레드)/fmk(FMK 브랜드: 검정+옐로). `AppColors.*` 는 `static const` 가 아니라 **현재 `AppPalette` 를 읽는 getter** 라서 ① `const` 위젯 안에 넣을 수 없고 ② 새 토큰은 세 팔레트 모두에 값을 정의해야 한다. 전환은 `services/app_theme_controller.dart`(prefs `app_theme_mode`) → app.dart 가 MaterialApp 을 **키 교체로 리마운트**(내비 스택이 사라져 설정 화면은 `consumeReopenSettings()` 로 복원). 새 hex 리터럴을 화면에 직접 넣지 말고 팔레트 토큰을 추가할 것. **글자 크기·굵기는 `theme/app_tokens.dart` 의 `AppType` 6단계(largeTitle/title/headline/body/subhead/caption)에서 고르고 w700 을 넘기지 말 것, 시간·갭·포인트 숫자엔 `AppType.tabular`, 카드는 테두리 없이 `AppRadius.card`.** 레드는 '진행 중' 의미에만(2026-10 디자인 원칙) 액센트 단색 배경(LIVE 필, 레드/옐로 버튼) 위 텍스트는 `AppColors.onAccent`(FMK 옐로 위엔 검정), "진짜 흰색"은 `pureWhite`(themed `white` 는 라이트에서 잉크색이 된다). **노란색 금지 규칙은 dark/light 테마의 일반 강조에만 적용**(FMK 테마 액센트와 의미색 `tyreMedium`/`flagYellow` 는 예외). 타이어·깃발·날씨·타이밍 퍼플 등 의미색은 테마와 무관한 const(소프트 컴파운드는 `red` 가 아니라 `tyreSoft`, 적기는 `flagRed`). 홈 위젯/워치 팔레트는 별개(네이티브)라 앱 테마의 영향을 받지 않는다
- **시간**: 표시 시각은 **기기 시간대**를 따른다(2026-12 — 해외에 사는 한국어 사용자용. 한국 기기는 전과 같이 KST). 일정 데이터(`races_<연도>.dart`)의 `date`/`time` 문자열은 KST 원본이라 **화면에 직접 쓰지 말고** `sessionDateLabel`/`sessionTimeLabel`/`sessionWeekdayLabel`(races.dart)이나 `models/display_time.dart` 의 `formatDisplayDate`/`formatDisplayTime`/`displayZoneLabel`('KST', 해외는 'UTC+2')을 쓸 것. 카운트다운·알림 예약·세션 진행 판정은 절대 시각(`getSessionDate`)이라 시간대와 무관하다. 위젯·워치에 넘기는 세션 행 문자열도 브리지가 기기 시간대로 만들고 `scheduleZoneLabel` 키로 표기를 함께 넘긴다(iOS 위젯·워치가 'KST' 대신 표시 — **앱을 열어야 갱신**되므로 여행 직후엔 이전 시간대로 남는다). 테스트는 `test/flutter_test_config.dart` 가 표시 시간대를 KST 로 고정한다(CI 는 UTC) — 다른 시간대는 `debugDisplayUtcOffset` 으로 확인(`test/display_time_test.dart`). 시즌 리캡의 '새벽 레이스'와 `season.dart` 의 개막 D-day 는 KST 기준 그대로다. 세션 지속시간 추정은 `races.dart`의 `_sessionDurations`(레이스 120분 = F1 2시간 제한)
- 주석은 한국어로, "왜"(규칙의 근거, 웹 원본 출처)를 남긴다
- 라이브 표시 정책(중요 규칙): Practice/Qualifying은 랩타임만 표시(없으면 '—', gap 폴백 금지, 컬럼 라벨 'BEST'), Race/Sprint는 interval만(없으면 '—' — gapToLeader 폴백 금지, 컬럼 라벨 'INTERVAL'). 세션 종료 노출 기한은 "다음 세션 30분 전까지(마지막 세션은 +1시간)". 퀄리파잉만 세그먼트(Q1/Q2) 사이 ended를 LIVE로 보정
- 검증: 변경 후 `flutter analyze` + `flutter test`, 위젯/알림 등 네이티브 변경은 `flutter build apk --debug`까지. GitHub Actions(`.github/workflows/ci.yml`)가 PR·main 푸시마다 analyze+test 를 돌린다(Flutter 버전을 로컬과 같이 고정 — 업그레이드 시 함께 올릴 것)
- 조용히 폴백하는 catch 블록·"200 인데 쓸 수 없는 응답" 은 `services/error_reporting.dart`(`reportSilentFailure`/`reportDataAnomaly`)로 Sentry 에 남긴다 — 네트워크성은 breadcrumb, 데이터성은 표본 warning 이벤트. 10/31 빈 순위 사고처럼 서버 장애가 폴백 뒤에 숨는 것을 막기 위함

## 외부 비용 제약 (중요)

- Vercel 팀 `formula-magazine-korea` 는 **무료 플랜(엣지 요청 월 100만)** 이고, 초과하면 프로젝트가 자동 일시정지된다. 2026-08-24 기준 75% 소진.
- 릴리스 빌드의 라이브 URL 기본값은 Railway 직결이 아니라 **Vercel `/api/live`** 다(`lib/services/live_session_service.dart` 의 `kLiveJsonUrl` — 한국 지연 500ms→65ms 목적). 즉 **라이브 폴링 = Vercel 비용**. `/api/standings`·`/api/race-results`·`/api/news` 도 전부 Vercel.
- 엣지 캐시 히트도 엣지 요청으로 계산되므로 `s-maxage` 를 늘려도 요청 수는 안 줄어든다. **클라이언트 호출 자체를 줄이는 것만 효과가 있다.**
- 그래서 폴링/백그라운드 동작을 건드리는 변경은 반드시 "디바이스당 하루 몇 건" 으로 환산해서 판단할 것. 2026-08 이전엔 앱이 백그라운드에서도 20초마다 폴링해 디바이스당 하루 약 4,320건을 썼다(현재는 포그라운드 한정 + 세션 창 밖 5분).
- **라이브는 2026-08-24 이전 완료** — `live.formulamagazine.kr`(Cloudflare 무료, 주황 구름 → Railway collector). 구성·점검법·주의사항은 `docs/live_cdn_migration.md`. **`formulamagazine.kr` 네임서버가 Cloudflare 로 옮겨졌고 이 도메인에 다음(Daum) 메일이 붙어 있으니**, DNS 를 손볼 일이 생기면 그 문서의 레코드 표를 먼저 볼 것. 순위·결과·소식은 클라이언트 캐시(6시간/30분)가 있어 Vercel 무료로 충분하니 옮기지 않았다.
- 측정값(2026-08-24): 이전 후 **0.15초 / 4.1 KB / cf-cache-status HIT**(직결은 0.55초·29.5 KB). Cloudflare 가 응답을 자동 압축하므로 collector gzip 은 선택 사항이다. collector 는 `Cache-Control: ... s-maxage=5 ...` 를 이미 보내고 있고, **HEAD 요청에는 404 를 준다** — 점검은 `curl -s -D - -o NUL` 로 할 것.
- 레이스/스프린트 중에는 **10초** 폴링(`LiveSessionController.racePollInterval`). **기본값이 켜짐**이라 플래그 없이 빌드해도 적용된다 — 되돌릴 때만 `--dart-define=LIVE_FAST_POLL=false`. 원래 꺼 두었던 이유는 Vercel 요청 비용이었고 Cloudflare 이전으로 사라졌다. 연습/퀄리는 랩타임 갱신이 드물어 20초를 유지한다.
- 라이브 센터만 영상 동기화용 **0~120초 지연**을 지원한다(`live_center_delay_seconds`, 5초 단위). 홈·위젯·Live Activity는 항상 실시간이다. 앱은 `live.json?delay=N`을 별도 컨트롤러로 폴링하며, collector는 최근 5분을 1초 버킷으로 메모리 보관한다. 지연 응답의 `playback.requestedDelaySeconds`와 `capturedAt`이 없으면 구버전 서버가 쿼리를 무시한 것으로 보고 최신 스냅샷을 노출하지 않는다. 따라서 배포는 collector를 먼저, 앱을 나중에 한다.

## 라이선스·법적 제약 (2026-11 정리)

- 앱은 **비공식** 팬 앱이다. 설정 › 앱 정보 하단의 비공식·상표 고지(`settings_screen.dart` `kUnofficialAppNotice`)를 지우지 말고, 스토어 설명에도 같은 문구를 둔다. 공식 F1·팀 로고, F1 TV 영상·캡처는 쓰지 않는다. 스토어명·아이콘에서 "F1"을 앞세우지 않는다(App Store 5.2.1 리젝션 사례 다수).
- FOM 법적 고지는 라이브 타이밍·과거 레이스 데이터·사진을 보호 대상으로 두고 상업적 이용엔 허락(admin@formula1.com)을 요구한다. 공식 앱은 트래커·팀 라디오를 F1 TV 유료 기능으로 판다 — 우리가 F1TV 토큰으로 받은 위치·무전을 무료 재배포하는 것이 가장 큰 리스크다(제3자 앱 제재 사례는 2026-11 조사에서 찾지 못함).
- 그래서 **수익화(광고·구독)를 붙일 때 라이브 타이밍·트래커·라디오를 과금 대상에 넣지 말 것.** 과금은 매거진 콘텐츠·직관 가이드·위젯 커스터마이즈 쪽으로 하고, 유료화 전에 FOM 미디어 사용 허가 문의나 법률 검토를 먼저 한다.

## 미해결 사항

- iOS·애플워치는 **2026-08-23 빌드 38(0.1.5)로 App Store 에 출시됐다** — IPA 에
  `Payload/Runner.app/Watch/FmkWatch.app`(+ `PlugIns/FmkWatchWidgets.appex`)이 서명까지 포함돼 나갔다.
  실기기에서의 위젯·알림·컴플리케이션 동작은 아직 체계적으로 점검하지 않았다
  (0.1.7 에 워치 실기기 전용 32비트 버그 수정이 들어갔으니 점검은
  `docs/watch_device_checklist.md` 체크리스트로 할 것)
- Wear OS 미착수

## 업데이트 권장 팝업 (릴리스 절차에 포함)

- 앱은 시작 시 하루 1회 `https://live.formulamagazine.kr/app-version.json`(collector
  `data/app-version.json`, Cloudflare 5분 캐시 — Vercel 미사용)을 받아 자기 빌드 번호와
  비교한다(`lib/services/app_update_service.dart`, 팝업은 `app.dart` `_maybePromptAppUpdate`).
  latest 보다 낮으면 "나중에" 가능한 권장 팝업, minSupported 미만이면 닫을 수 없는 강제 팝업.
  "나중에"를 누른 버전은 다시 묻지 않고, 더 새 버전이 나오면 다시 묻는다.
- **스토어에 새 버전이 반영된 뒤** 자매 저장소에서 `npm run app-version -- android 47`
  (iOS 는 `-- ios 0.1.9`) → commit → push → Railway 재배포. 심사 전에 올리면 사용자가 없는
  버전으로 헛걸음하므로 **자동화하지 않는다**. `--min N` 은 심각 버그 때만(강제 업데이트).

## 릴리스 서명

- release 빌드는 실제 업로드 키로 서명됨(CN=Minuk Kim / Formula Magazine Korea).
  키스토어 `C:/Users/2001m/upload-keystore.jks`(별칭 `upload`), 자격증명은
  `android/key.properties`(gitignore 대상, 저장소에 없음). key.properties 가 없는
  머신에서 `flutter build appbundle` 하면 서명 단계에서 실패하니, 릴리스 빌드는
  이 파일이 있는 환경에서만 한다(디버그 빌드는 무관). **Mac 에는 이 파일이 없다**
  — 안드로이드 릴리스는 Windows 머신에서, iOS 아카이브는 Mac 에서 한다.

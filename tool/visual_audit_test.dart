import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/data/live_session_mock.dart';
import 'package:fmk_app/data/races.dart';
import 'package:fmk_app/data/standings.dart';
import 'package:fmk_app/screens/calendar_screen.dart';
import 'package:fmk_app/screens/driver_detail_screen.dart';
import 'package:fmk_app/screens/team_detail_screen.dart';
import 'package:fmk_app/services/race_results_repository.dart';
import 'package:fmk_app/services/standings_repository.dart';
import 'package:fmk_app/screens/home_screen.dart';
import 'package:fmk_app/screens/live_center_screen.dart';
import 'package:fmk_app/screens/race_detail_screen.dart';
import 'package:fmk_app/screens/onboarding_screen.dart';
import 'package:fmk_app/screens/prediction_leaderboard_screen.dart';
import 'package:fmk_app/screens/settings_screen.dart';
import 'package:fmk_app/screens/standings_screen.dart';
import 'package:fmk_app/screens/visit_screen.dart';
import 'package:fmk_app/screens/wec_hub_screen.dart';
import 'package:fmk_app/services/genesis_follow_controller.dart';
import 'package:fmk_app/services/polls_repository.dart';
import 'package:fmk_app/theme/app_theme.dart';
import 'package:fmk_app/widgets/home_prediction_card.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 시스템 '큰 글씨' 점검용 배율. `--dart-define=UI_AUDIT_TEXT_SCALE=1.3` 처럼 주면
/// 모든 캡처에 그 배율을 쓴다(캡처별 기본 배율보다 우선). 기본 1.0 은 "지정 안 함"
/// 이라 기존 캡처가 그대로 나온다.
final double _auditTextScale =
    double.tryParse(const String.fromEnvironment('UI_AUDIT_TEXT_SCALE')) ?? 1.0;

/// 캡처 중 모은 레이아웃 문제. 넘침이 하나 나왔다고 멈추면 화면마다 다시 돌려야
/// 해서, 실패시키지 않고 끝까지 찍은 뒤 `layout_issues.txt` 한 파일로 남긴다.
final List<String> _issues = <String>[];
String _currentCapture = '';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('핵심 화면 시각 감사 PNG 생성', (tester) async {
    // 홈의 MY PICKS·알림 카드 등이 prefs 를 읽는다 — 목 없이는 플러그인 예외로 실패.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.runAsync(_loadAuditFonts);
    // 설정 화면의 Now Bar 디버그 카드가 네이티브 채널을 부른다 — 없으면 캡처는
    // 되지만 테스트가 MissingPluginException 으로 실패 처리된다.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('fmk/live_activity'),
      (_) async => null,
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final output =
        Platform.environment['UI_AUDIT_OUTPUT'] ?? 'docs/ui-audit/after';

    // RenderFlex 넘침은 예외가 아니라 FlutterError 로 보고된다. 테스트 바인딩의
    // 기본 처리기는 첫 건에서 테스트를 실패시키므로, 넘침만 가로채 기록하고
    // 나머지는 원래 처리기로 넘긴다(끝나면 되돌려야 바인딩 검사에 걸리지 않는다).
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      final message = details.exceptionAsString();
      if (!message.contains('overflowed')) {
        previousOnError?.call(details);
        return;
      }
      _issues.add('[$_currentCapture] OVERFLOW ${_overflowSummary(details)}');
    };
    addTearDown(() => FlutterError.onError = previousOnError);
    final longestRace = races.reduce(
      (a, b) => a.nameKo.length >= b.nameKo.length ? a : b,
    );
    final longRaceStart = DateTime.parse(longestRace.startDate);

    await _capture(
      tester,
      output: output,
      name: 'home_360_text130',
      width: 360,
      textScale: 1.3,
      child: HomeScreen(
        nowOverride: longRaceStart.subtract(const Duration(days: 3)),
      ),
    );
    await _capture(
      tester,
      output: output,
      name: 'home_390',
      width: 390,
      // 홈은 아래 섹션(순위·바로가기)까지 한 장에 보이게 길게 찍는다.
      height: 1240,
      child: HomeScreen(nowOverride: DateTime(2026, 7, 14, 12)),
    );
    // 국기 가운데가 흰색이라 앰비언트 배경 위 가독성이 가장 불리한 GP.
    await _capture(
      tester,
      output: output,
      name: 'home_mexico_390',
      width: 390,
      child: HomeScreen(nowOverride: DateTime(2026, 10, 30, 22)),
    );
    // 라이브/세션 직후에만 뜨는 Top 3 카드까지 포함한 홈.
    await _capture(
      tester,
      output: output,
      name: 'home_live_390',
      width: 390,
      height: 1400,
      child: HomeScreen(
        nowOverride: DateTime(2026, 7, 14, 12),
        liveSnapshotOverride: mockLiveSession,
      ),
    );
    await _capture(
      tester,
      output: output,
      name: 'calendar_390',
      width: 390,
      child: const CalendarScreen(),
    );
    await _capture(
      tester,
      output: output,
      name: 'calendar_430_text130',
      width: 430,
      textScale: 1.3,
      child: const CalendarScreen(),
    );
    await _capture(
      tester,
      output: output,
      name: 'gp_detail_390',
      width: 390,
      child: RaceDetailScreen(race: longestRace),
    );
    await _capture(
      tester,
      output: output,
      name: 'standings_390',
      width: 390,
      child: const StandingsScreen(),
    );
    await _capture(
      tester,
      output: output,
      name: 'live_390',
      width: 390,
      child: LiveCenterScreen(snapshotOverride: mockLiveSession),
    );
    await _capture(
      tester,
      output: output,
      name: 'driver_detail_390',
      width: 390,
      height: 2000,
      child: DriverDetailScreen(
        standing: driverStandings.first,
        allDrivers: driverStandings,
        resultsRepository: _FileRaceResultsRepository(),
      ),
    );
    await _capture(
      tester,
      output: output,
      name: 'team_detail_390',
      width: 390,
      height: 2000,
      child: TeamDetailScreen(
        standing: constructorStandings.first,
        allDrivers: driverStandings,
        resultsRepository: _FileRaceResultsRepository(),
      ),
    );
    await _capture(
      tester,
      output: output,
      name: 'live_empty_390',
      width: 390,
      child: const LiveCenterScreen(snapshotOverride: null),
    );

    // 디자인 정리(2026-12) 대상 화면 — 긴 화면은 세로를 늘려 아래쪽 카드까지 본다.
    await _capture(
      tester,
      output: output,
      name: 'settings_390_tall',
      width: 390,
      height: 3200,
      child: const SettingsScreen(),
    );
    await _capture(
      tester,
      output: output,
      name: 'visit_390',
      width: 390,
      height: 1400,
      child: const VisitScreen(),
    );
    await _capture(
      tester,
      output: output,
      name: 'live_390_tall',
      width: 390,
      height: 3200,
      child: LiveCenterScreen(snapshotOverride: mockLiveSession),
    );
    await _capture(
      tester,
      output: output,
      name: 'gp_detail_390_tall',
      width: 390,
      height: 3200,
      child: RaceDetailScreen(
        race: previousSeasonRaces.first,
        resultsRepository: _FileRaceResultsRepository(),
      ),
    );
    await _capture(
      tester,
      output: output,
      name: 'calendar_390_tall',
      width: 390,
      height: 2400,
      child: const CalendarScreen(),
    );
    await _capture(
      tester,
      output: output,
      name: 'standings_390_tall',
      width: 390,
      height: 2000,
      child: const StandingsScreen(),
    );

    // 예측 랭킹·홈 예측 카드 — 서버 응답이 있어야 그려져서 가짜 collector 를 붙인다.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues(<String, Object>{
      'polls_device_id': _auditDeviceId,
    });
    // ignore: invalid_use_of_visible_for_testing_member
    PollsRepository.clearCache();
    await _capture(
      tester,
      output: output,
      name: 'prediction_leaderboard_390_tall',
      width: 390,
      height: 2600,
      asyncSettle: true,
      child: PredictionLeaderboardScreen(repository: _auditPollsRepository()),
    );
    final sprintRace = races.firstWhere(
      (race) => !race.isCancelled && race.sessions.any((s) => s.id == 'sprint'),
    );
    // ignore: invalid_use_of_visible_for_testing_member
    PollsRepository.clearCache();
    await _capture(
      tester,
      output: output,
      name: 'home_prediction_card_390',
      width: 390,
      height: 600,
      asyncSettle: true,
      child: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            HomePredictionCard(
              race: sprintRace,
              now: getSessionDate(
                sprintRace,
                sprintRace.sessions.first,
              ).subtract(const Duration(days: 2, hours: 3)),
              repository: _auditPollsRepository(),
            ),
          ],
        ),
      ),
    );

    // WEC 허브(설정 › 팔로우) — 번들 사본에 개막전 결과를 얹은 가짜 서버 응답.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues(<String, Object>{
      followGenesisPrefsKey: true,
    });
    final wec = GenesisFollowController(
      client: MockClient(
        (_) async => http.Response.bytes(utf8.encode(_auditWecBody()), 200),
      ),
      clock: () => DateTime.utc(2027, 3, 30),
    );
    await tester.runAsync(wec.load);
    for (final tab in WecHubTab.values) {
      await _capture(
        tester,
        output: output,
        name: 'wec_hub_${tab.name}_390',
        width: 390,
        height: tab == WecHubTab.schedule ? 1100 : 1400,
        child: WecHubScreen(
          key: ValueKey(tab),
          controller: wec,
          nowOverride: DateTime.utc(2027, 3, 30),
          tab: tab,
        ),
      );
    }
    await _capture(
      tester,
      output: output,
      name: 'wec_round_result_390',
      width: 390,
      height: 1700,
      child: WecRoundScreen(data: wec.data!, round: wec.data!.rounds.first),
    );
    await _capture(
      tester,
      output: output,
      name: 'wec_round_upcoming_390',
      width: 390,
      height: 900,
      child: WecRoundScreen(
        data: wec.data!,
        round: wec.data!.rounds[_wecAuditRound],
        controller: wec,
        nowOverride: DateTime.utc(2027, 3, 30),
      ),
    );
    await _capture(
      tester,
      output: output,
      name: 'wec_team_390',
      width: 390,
      height: 1900,
      child: WecTeamScreen(
        data: wec.data!,
        manufacturerId: 'toyota',
        controller: wec,
        nowOverride: DateTime.utc(2027, 3, 30),
      ),
    );
    // 온보딩 — 소개(예측 게임 줄)와 알림(예측 마감 알림 토글). 작은 화면(360×640)에서
    // 아래 버튼에 가리지 않고 스크롤되는지도 본다.
    for (final (name, page, width, height) in const [
      ('onboarding_intro_390', 0, 390.0, 844.0),
      ('onboarding_notifications_390', 2, 390.0, 844.0),
      ('onboarding_intro_360x640', 0, 360.0, 640.0),
    ]) {
      await _capture(
        tester,
        output: output,
        name: name,
        width: width,
        height: height,
        asyncSettle: true,
        child: OnboardingScreen(
          key: ValueKey(name),
          initialPage: page,
          standingsRepository: const _NoStandingsRepository(),
          onPicksChanged: () async {},
        ),
      );
    }

    FlutterError.onError = previousOnError;
    await tester.runAsync(() async {
      final file = File('$output/layout_issues.txt');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        'textScale=${_auditTextScale == 1.0 ? '(캡처별 기본)' : _auditTextScale}\n'
        '${_issues.isEmpty ? '(문제 없음)' : _issues.join('\n')}\n',
      );
    });
  });
}

/// WEC 허브 캡처용 서버 응답: 번들 사본(엔트리·2026 최종 순위) + 엔트리 순서대로
/// 만든 개막전 결과 + 소식 한 건.
String _auditWecBody() {
  final json =
      jsonDecode(File('assets/genesis_follow.json').readAsStringSync())
          as Map<String, dynamic>;
  final entries = (json['entries'] as List).cast<Map<String, dynamic>>();
  final round = (json['rounds'] as List).first as Map<String, dynamic>;
  round['classification'] = [
    for (final (index, entry) in entries.indexed)
      {
        'position': index < 14 ? index + 1 : null,
        if (index >= 14) 'status': 'DNF',
        'number': entry['number'],
        'entrant': entry['entrant'],
        'car': entry['car'],
        'manufacturerId': entry['manufacturerId'],
        'drivers': entry['drivers'],
        'laps': index < 14 ? 318 - index ~/ 4 : 120,
        'time': index == 0
            ? '10:01:17.036'
            : index < 14
            ? (index < 4 ? '+${index * 7}.${index}69' : '+${index ~/ 4} Lap')
            : 'Gearbox',
      },
  ];
  round['results'] = [
    {'car': '17', 'position': 9},
    {'car': '19', 'position': 10},
  ];
  json['news'] = [
    {
      'id': 'news-g1',
      'sourceName': 'Genesis Newsroom',
      'originalTitle': 'GENESIS MAGMA RACING CONFIRMS DRIVERS',
      'titleKo': '제네시스, 2027 드라이버 확정',
      'originalLink': 'https://newsroom.genesis.com/a/',
      'publishedAt': '2027-03-20T09:00:00.000Z',
      'aiBriefKo': '여섯 명이 그대로 남습니다.',
    },
  ];
  return jsonEncode(json);
}

/// 넘침 한 건을 "얼마나·어느 쪽 + 넘친 위젯이 만들어진 소스 위치" 한 줄로 줄인다.
String _overflowSummary(FlutterErrorDetails details) {
  final headline = details.exceptionAsString().split('\n').first.trim();
  // 생성 위치는 위젯 인스펙터의 변환기를 거친 전체 문자열에만 들어 있다.
  final text = details.toString();
  // "The relevant error-causing widget was: Row Row:file:///…/x.dart:12:34"
  final creator = RegExp(
    r'(\w+):file:///\S*?/(lib|tool|test)/(\S+)',
  ).firstMatch(text);
  final where = creator == null
      ? '(위치 불명)'
      : '${creator.group(1)} ${creator.group(2)}/${creator.group(3)}';
  return '$headline <- $where';
}

/// 말줄임표로 잘린 글자(RenderParagraph.didExceedMaxLines)를 모은다. 넘침과 달리
/// 오류가 나지 않아 눈으로만 찾게 되는데, 숫자·버튼 라벨이 잘렸는지 목록으로 본다.
void _collectTruncatedText(WidgetTester tester) {
  final seen = <String>{};
  for (final object in tester.allRenderObjects) {
    if (object is! RenderParagraph || !object.hasSize) continue;
    if (!object.didExceedMaxLines) continue;
    final text = object.text.toPlainText().replaceAll('\n', ' ');
    if (!seen.add(text)) continue;
    final origin = object.localToGlobal(Offset.zero);
    _issues.add(
      '[$_currentCapture] TRUNCATED "$text" '
      '@(${origin.dx.round()},${origin.dy.round()}) '
      '${object.size.width.round()}x${object.size.height.round()}',
    );
  }
}

const _auditDeviceId = '3f2b8c1e-9a4d-4c6b-8e2f-1a2b3c4d5e6f';

/// 예측 화면 캡처용 가짜 collector. 닉네임·점수는 실제로 나올 수 있는 가장 긴 꼴
/// (서버가 만드는 "형용사 명사 #0000", 네 자리 점수)로 채운다.
PollsRepository _auditPollsRepository() {
  final live = races.where((r) => !r.isCancelled).toList();
  final sprint = live.firstWhere(
    (r) => r.sessions.any((s) => s.id == 'sprint'),
  );
  http.Response json(Object body) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
  Map<String, dynamic> tally(Map<String, int> counts, int total) => {
    'open': true,
    'total': total,
    'counts': counts,
  };
  const nicknames = [
    '침착한 에이펙스 #0007',
    '과감한 언더컷 #4821',
    '끈질긴 슬립스트림 #1930',
    '번개같은 피트스톱 #0412',
    '노련한 타이어 관리 #7755',
    '용감한 브레이킹 #3301',
  ];
  return PollsRepository(
    baseUrl: 'https://live.example',
    client: MockClient((request) async {
      final path = request.url.path;
      if (path == '/polls/leaderboard.json') {
        return json({
          'season': 2027,
          'seasons': [2026, 2027],
          'participants': 12345,
          'scoredRaces': [live[0].id, live[1].id],
          'top': [
            for (var i = 0; i < nicknames.length; i++)
              {
                'rank': i + 1,
                'nickname': nicknames[i],
                'points': 1280 - i * 137,
                'hits': 24 - i * 3,
                'streak': 6 - i,
              },
          ],
        });
      }
      if (path == '/polls/me') {
        return json({
          'ok': true,
          'season': 2027,
          'seasons': [2026, 2027],
          'nickname': nicknames[1],
          'claimCode': 'K7QM-2XHD',
          'transferCode': 'AB2C-DE3F-GH4J',
          'rank': 2,
          'participants': 12345,
          'points': 1143,
          'hits': 21,
          'streak': 3,
          'bestStreak': 4,
          'races': [
            {
              'raceId': live[1].id,
              'points': 33,
              'rank': 2,
              'sprint': {'pick': 'NOR', 'points': 8},
              'podium': {'pick': 'VER,NOR,LEC', 'points': 25},
            },
            {
              'raceId': live[0].id,
              'points': 31,
              'rank': 128,
              'winner': {'pick': 'VER', 'points': 25},
              'pole': {'pick': 'NOR', 'points': 6},
            },
          ],
        });
      }
      return json({
        'raceId': sprint.id,
        'winner': tally({'VER': 6, 'NOR': 4}, 10),
        'pole': tally({'NOR': 7, 'PIA': 3}, 10),
        'podium': tally({'VER': 2, 'NOR': 2, 'LEC': 1, 'PIA': 1}, 2),
        'sprint': tally({'NOR': 1}, 1),
        'rating': {
          'open': false,
          'total': 0,
          'histogram': [0, 0, 0, 0, 0],
        },
      });
    }),
  );
}

Future<void> _loadAuditFonts() async {
  final flutterRoot =
      Platform.environment['FLUTTER_ROOT'] ?? 'C:/Users/2001m/flutter';
  // 굵기별 파일을 모두 등록해야 실기기처럼 w600/w700 이 합성 볼드가 아닌
  // 실제 글리프로 렌더된다(Regular 하나만 넣으면 위계 판단이 왜곡된다).
  final pretendard = FontLoader('Pretendard');
  for (final weight in const [
    'Regular',
    'Medium',
    'SemiBold',
    'Bold',
    'ExtraBold',
    'Black',
  ]) {
    pretendard.addFont(rootBundle.load('assets/fonts/Pretendard-$weight.otf'));
  }
  final materialIcons = FontLoader('MaterialIcons')
    ..addFont(
      File(
        '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ).readAsBytes().then(ByteData.sublistView),
    );
  await Future.wait([pretendard.load(), materialIcons.load()]);
}

Future<void> _capture(
  WidgetTester tester, {
  required String output,
  required String name,
  required double width,
  required Widget child,
  double textScale = 1,
  double height = 844,
  bool asyncSettle = false,
}) async {
  final key = GlobalKey();
  tester.view.physicalSize = Size(width, height);
  _currentCapture = name;
  // 배율을 지정해 돌리면 캡처별 기본 배율(예: home_360_text130 의 1.3)보다 우선한다.
  if (_auditTextScale != 1.0) textScale = _auditTextScale;

  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MediaQuery(
        data: MediaQueryData(
          size: Size(width, height),
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark(),
          home: child,
        ),
      ),
    ),
  );
  // 가짜 HTTP 응답·prefs 를 기다려야 내용이 뜨는 화면(예측 랭킹)용.
  if (asyncSettle) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }
  // 네트워크/컨트롤러의 첫 비동기 갱신이 같은 프레임에 겹치지 않게 한 뒤 캡처한다.
  await tester.pump(const Duration(milliseconds: 100));
  // 진입 애니메이션(순위 막대 등)이 끝난 모습을 찍는다.
  await tester.pump(const Duration(seconds: 1));

  _collectTruncatedText(tester);
  await expectLater(find.byKey(key), matchesGoldenFile('../$output/$name.png'));
}

/// 상세 화면 캡처용: build/ui-redesign/race-results.json(collector
/// /race-results.json 저장본)이 있으면 실데이터로, 없으면 정적 폴백으로 그린다.
class _FileRaceResultsRepository extends HttpRaceResultsRepository {
  @override
  Future<SeasonRaceResults?> fetchSeasonResults({int? season}) async {
    final file = File('build/ui-redesign/race-results.json');
    if (!file.existsSync()) return null;
    return parseSeasonRaceResultsJson(file.readAsStringSync());
  }
}

/// 라운드 상세 캡처에 쓸 라운드(0부터). 다른 서킷 지도를 보려면
/// `--dart-define=WEC_AUDIT_ROUND=1`(이몰라) 처럼 준다.
const int _wecAuditRound = int.fromEnvironment(
  'WEC_AUDIT_ROUND',
  defaultValue: 3,
);
/// 온보딩은 번들 순위로 선택기를 그리면 된다(캡처에 네트워크 금지).
class _NoStandingsRepository implements StandingsRepository {
  const _NoStandingsRepository();

  @override
  Future<StandingsSnapshot?> fetchLatest() async => null;
}

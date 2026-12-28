import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/data/wec_circuits.dart';
import 'package:fmk_app/models/genesis_follow.dart';
import 'package:fmk_app/models/wec_result_ko.dart';
import 'package:fmk_app/screens/wec_hub_screen.dart';
import 'package:fmk_app/services/genesis_follow_controller.dart';
import 'package:fmk_app/services/app_mode_controller.dart';
import 'package:fmk_app/theme/app_theme.dart';
import 'package:fmk_app/widgets/app_mode_title.dart';
import 'package:fmk_app/widgets/bottom_nav.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 번들 사본(서버 `/wec.json` 응답에서 소식을 뺀 것 — 엔트리·2026 최종 순위 포함).
final String bundled = File('assets/genesis_follow.json').readAsStringSync();

/// 서버 응답: 번들 일정 + 개막전 결과(하이퍼카 전체 중 네 대) + 소식 한 건.
String serverBody() {
  final json = jsonDecode(bundled) as Map<String, dynamic>;
  final rounds = json['rounds'] as List;
  (rounds[0] as Map)['results'] = [
    {'car': '17', 'position': 3},
    {'car': '19', 'position': null, 'note': '리타이어'},
  ];
  Map<String, Object?> car(
    int? position,
    String number,
    String entrant,
    String manufacturerId,
    String time, {
    String? status,
  }) => {
    'position': position,
    'status': ?status,
    'number': number,
    'entrant': entrant,
    'car': '',
    'manufacturerId': manufacturerId,
    'drivers': [
      {'nameEn': 'Driver $number', 'nameKo': ''},
      {'nameEn': 'Other $number', 'nameKo': '드라이버 $number'},
    ],
    'laps': position == null ? 120 : 318,
    'time': time,
  };
  (rounds[0] as Map)['classification'] = [
    car(1, '20', 'BMW M Team WRT', 'bmw', '10:01:17.036'),
    car(2, '8', 'Toyota Racing', 'toyota', '+1.969'),
    car(3, '17', 'Genesis Magma Racing', 'genesis', '+1 Lap'),
    car(
      null,
      '19',
      'Genesis Magma Racing',
      'genesis',
      'Gearbox',
      status: 'DNF',
    ),
  ];
  (rounds[1] as Map)['raceStart'] = '2027-04-11T11:00:00Z';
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

GenesisFollowController controllerWith(http.Client client, {DateTime? now}) =>
    GenesisFollowController(
      client: client,
      clock: () => now ?? DateTime.utc(2027, 3, 30),
      loadBundled: () async => bundled,
    );

void main() {
  group('모델', () {
    final data = GenesisFollowData.tryParse(jsonDecode(serverBody()))!;

    test('번들 사본은 9라운드와 두 대의 라인업을 담는다', () {
      final parsed = GenesisFollowData.tryParse(jsonDecode(bundled))!;
      expect(parsed.season, 2027);
      expect(parsed.rounds.map((r) => r.round), [1, 2, 3, 4, 5, 6, 7, 8, 9]);
      expect(parsed.team.cars.map((c) => c.number), ['17', '19']);
      expect(parsed.news, isEmpty);
      expect(parsed.latestResultRound, isNull);
    });

    test('번들 사본: 전체 엔트리와 개막 전 지난 시즌 순위', () {
      final parsed = GenesisFollowData.tryParse(jsonDecode(bundled))!;
      expect(parsed.entries, hasLength(17));
      expect(parsed.followedManufacturerId, 'genesis');
      expect(parsed.manufacturerName('toyota'), '토요타');
      // 발표 안 된 자리는 드라이버로 세지 않는다.
      expect(
        parsed.entries.firstWhere((e) => e.number == '009').drivers,
        hasLength(1),
      );
      final standings = parsed.standings!;
      expect(standings.season, 2026);
      expect(standings.manufacturers.first.name, '토요타');
      expect(standings.manufacturers.first.points, 215);
      // 한 차의 세 명은 한 줄로 묶인다(54명 → 차 단위).
      final champions = standings.crews.first;
      expect(champions.position, 1);
      expect(champions.drivers.map((d) => d.name), [
        '세바스티앙 부에미',
        '브렌던 하틀리',
        '히라카와 료',
      ]);
      expect(standings.crews.length, lessThan(30));
      expect(parsed.source!.label, 'Wikipedia (CC BY-SA 4.0)');
    });

    test('라운드 결과: 우승 차량과 한글 이름이 없는 드라이버', () {
      final round = data.rounds.first;
      expect(round.classification, hasLength(4));
      expect(round.winner!.number, '20');
      expect(round.classification.last.positionLabel, 'DNF');
      expect(round.classification.first.drivers.map((d) => d.name), [
        'Driver 20',
        '드라이버 20',
      ]);
      expect(wecPointsLabel(97.5), '97.5');
      expect(wecPointsLabel(115), '115');
      // 옛 서버 응답(/genesis.json 형태)도 그대로 읽는다.
      final old = jsonDecode(serverBody()) as Map<String, dynamic>
        ..remove('entries')
        ..remove('standings')
        ..remove('manufacturers')
        ..remove('source');
      final parsed = GenesisFollowData.tryParse(old)!;
      expect(parsed.entries, isEmpty);
      expect(parsed.standings, isNull);
      expect(parsed.followedManufacturerId, isNull);
    });

    test('날짜 표기와 다음 라운드', () {
      expect(data.rounds.first.dateLabel, '3.25~27');
      expect(data.rounds[4].dateLabel, '6.9~13');
      // 개막 전: 1라운드, D-day 는 주말 첫날 기준.
      final before = DateTime.utc(2027, 3, 13, 3);
      expect(data.nextRound(before)!.id, 'wec-2027-qatar');
      expect(data.nextRound(before)!.daysUntil(before), 12);
      // 마지막 날 다음 날 정오(UTC)까지는 그 주말을 유지한다(시차).
      expect(data.nextRound(DateTime.utc(2027, 3, 28, 11))!.round, 1);
      expect(data.nextRound(DateTime.utc(2027, 3, 28, 13))!.round, 2);
      expect(data.nextRound(DateTime.utc(2027, 12, 1)), isNull);
    });

    test('결과 표기와 깨진 항목 건너뛰기', () {
      expect(data.latestResultRound!.results.map((r) => r.label), [
        '#17 3위',
        '#19 리타이어',
      ]);
      expect(data.rounds[1].raceStart, DateTime.utc(2027, 4, 11, 11));
      final json = jsonDecode(bundled) as Map<String, dynamic>;
      (json['rounds'] as List)[0] = {'id': 'x', 'nameKo': '깨짐'};
      expect(GenesisFollowData.tryParse(json)!.rounds, hasLength(8));
      expect(GenesisFollowData.tryParse({'season': 2027}), isNull);
      expect(GenesisFollowData.tryParse('x'), isNull);
    });

    test('D-day 문구', () {
      expect(genesisDdayLabel(12), 'D-12');
      expect(genesisDdayLabel(0), '오늘 시작');
      expect(genesisDdayLabel(-1), '진행 중');
    });
  });

  group('컨트롤러', () {
    test('팔로우를 끈 기기는 서버를 부르지 않는다', () async {
      SharedPreferences.setMockInitialValues({});
      var calls = 0;
      final controller = controllerWith(
        MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );
      await controller.load();
      await controller.refresh(force: true);
      expect(controller.following, isFalse);
      expect(controller.data, isNull);
      expect(calls, 0);
    });

    test('켜면 받아서 저장하고, 6시간 안에는 다시 부르지 않는다', () async {
      SharedPreferences.setMockInitialValues({});
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response.bytes(
          utf8.encode(serverBody()),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final controller = controllerWith(client);
      await controller.load();
      await controller.setFollowing(true);
      expect(controller.data!.news.single.titleKo, '제네시스, 2027 드라이버 확정');
      expect(controller.lastFetchFailed, isFalse);
      await controller.refresh();
      expect(calls, 1);

      // 앱을 다시 켠 것처럼 새 컨트롤러 — 저장분으로 뜨고 요청은 없다.
      final restarted = controllerWith(client);
      await restarted.load();
      expect(restarted.following, isTrue);
      expect(restarted.data!.latestResultRound!.round, 1);
      expect(calls, 1);

      await restarted.refresh(force: true);
      expect(calls, 2);
    });

    test('MY WEC TEAM: 기본은 제네시스, 고르면 저장되고 사라진 제조사는 기본으로', () async {
      SharedPreferences.setMockInitialValues({followGenesisPrefsKey: true});
      final client = MockClient(
        (_) async => http.Response.bytes(utf8.encode(serverBody()), 200),
      );
      final controller = controllerWith(client);
      await controller.load();
      expect(controller.myTeamId, 'genesis');
      expect(controller.isDefaultTeam, isTrue);

      await controller.setMyTeam('toyota');
      expect(controller.myTeamId, 'toyota');
      expect(controller.isDefaultTeam, isFalse);
      // 다른 팀의 성적은 전체 결과에서 뽑는다.
      final round = controller.data!.rounds.first;
      expect(
        round.teamResults('toyota', isDefaultTeam: false).map((r) => r.label),
        ['#8 2위'],
      );
      expect(
        round.teamResults('genesis', isDefaultTeam: true).map((r) => r.label),
        ['#17 3위', '#19 리타이어'],
      );

      final restarted = controllerWith(client);
      await restarted.load();
      expect(restarted.myTeamId, 'toyota');

      SharedPreferences.setMockInitialValues({
        followGenesisPrefsKey: true,
        myWecTeamPrefsKey: 'porsche',
      });
      final gone = controllerWith(client);
      await gone.load();
      expect(gone.myTeamId, 'genesis');
    });

    test('서버 실패: 저장분이 없으면 번들 일정으로 버틴다', () async {
      SharedPreferences.setMockInitialValues({followGenesisPrefsKey: true});
      final controller = controllerWith(
        MockClient((_) async => http.Response('down', 503)),
      );
      await controller.load();
      expect(controller.data!.rounds, hasLength(9));
      expect(controller.data!.news, isEmpty);
      expect(controller.lastFetchFailed, isTrue);
    });
  });

  group('화면', () {
    Future<GenesisFollowController> following(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({followGenesisPrefsKey: true});
      final controller = controllerWith(
        MockClient(
          (_) async => http.Response.bytes(utf8.encode(serverBody()), 200),
        ),
      );
      await tester.runAsync(controller.load);
      return controller;
    }

    Widget app(Widget home) => MaterialApp(theme: AppTheme.dark(), home: home);

    Future<void> pumpHub(
      WidgetTester tester,
      GenesisFollowController controller, {
      WecHubTab tab = WecHubTab.schedule,
      ValueChanged<WecHubTab>? onOpenTab,
    }) async {
      await tester.pumpWidget(
        app(
          WecHubScreen(
            key: ValueKey(tab),
            controller: controller,
            nowOverride: DateTime.utc(2027, 3, 30),
            tab: tab,
            onOpenTab: onOpenTab,
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('일정 탭: 우승·팔로우 팀 성적, 누르면 하이퍼카 전체 결과', (tester) async {
      final controller = await following(tester);
      await pumpHub(tester, controller);
      expect(find.text('우승 BMW #20 · #17 3위 · #19 리타이어'), findsOneWidget);
      // 발표된 레이스 시각은 기기 시간대(테스트는 KST 고정)로.
      expect(find.text('레이스 4.11 일 20:00 KST'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('wec-round-wec-2027-qatar')));
      await tester.pumpAndSettle();
      expect(find.byType(WecRoundScreen), findsOneWidget);
      expect(find.text('카타르 1812km'), findsOneWidget);
      expect(find.text('#20 BMW M Team WRT'), findsOneWidget);
      expect(find.text('318랩 · 10:01:17.036'), findsOneWidget);
      expect(find.text('DNF'), findsOneWidget);
      // 리타이어 사유는 한국어로 옮긴다.
      expect(find.text('120랩 · 기어박스'), findsOneWidget);
    });

    testWidgets('순위 탭: 제조사 ↔ 드라이버, 지난 시즌이면 최종으로 표기', (tester) async {
      final controller = await following(tester);
      await pumpHub(tester, controller, tab: WecHubTab.standings);
      expect(find.text('2026 시즌 최종'), findsOneWidget);
      expect(find.text('토요타'), findsOneWidget);
      expect(find.text('215'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('wec-manufacturer-Genesis')),
        findsOneWidget,
      );
      // 결과·순위는 위키백과에서 온 것이라 출처와 라이선스를 적는다(CC BY-SA).
      await tester.scrollUntilVisible(
        find.textContaining('Wikipedia (CC BY-SA 4.0)'),
        200,
      );
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pump();

      await tester.tap(find.text('드라이버'));
      await tester.pump();
      expect(find.text('부에미 · 하틀리 · 히라카와'), findsOneWidget);
      expect(find.text('Toyota Racing'), findsWidgets);
    });

    testWidgets('팀 탭: 제조사별 엔트리, 팔로우 팀이 맨 위', (tester) async {
      final controller = await following(tester);
      await pumpHub(tester, controller, tab: WecHubTab.teams);
      // 맨 위 MY TEAM 줄과 엔트리 카드, 두 군데에 나온다.
      expect(find.text('제네시스'), findsNWidgets(2));
      // 목록에선 성만, 카드마다 차종과 순위(개막 전이라 지난 시즌).
      expect(find.text('데라니 · 조베르 · 로테러'), findsOneWidget);
      expect(find.text('Genesis GMR-001 · 2026 8위 · 14pt'), findsOneWidget);
      expect(find.text('MY'), findsOneWidget);
      final genesis = tester.getTopLeft(find.text('제네시스').last).dy;
      // MY TEAM 뒤는 제조사 순위 순 — 2026 챔피언 토요타가 바로 다음이다.
      final toyota = tester.getTopLeft(find.text('토요타')).dy;
      expect(genesis, lessThan(toyota));
      expect(toyota, lessThan(tester.getTopLeft(find.text('BMW')).dy));
    });

    testWidgets('팀 카드 → 팀 상세: 순위·라인업·시즌 성적, MY TEAM 으로 설정', (tester) async {
      final controller = await following(tester);
      await pumpHub(tester, controller, tab: WecHubTab.teams);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('wec-team-card-bmw')),
        200,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('wec-team-card-bmw')),
      );
      await tester.pump();
      await tester.tap(find.text('BMW'));
      await tester.pumpAndSettle();
      expect(find.byType(WecTeamScreen), findsOneWidget);
      expect(find.text('제조사 순위 · 2026 시즌 최종'), findsOneWidget);
      expect(find.text('2위'), findsOneWidget);
      expect(find.text('172pt · 1위와 43pt 차'), findsOneWidget);
      expect(find.text('2027 라인업'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('wec-team-round-wec-2027-qatar')),
        200,
      );
      // 개막전에서 BMW #20 이 우승했다(serverBody).
      expect(find.text('#20 1위'), findsOneWidget);

      await tester.drag(find.byType(ListView).last, const Offset(0, 2000));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('wec-team-set-mine')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(controller.myTeamId, 'bmw');
      expect(find.byKey(const ValueKey('wec-team-set-mine')), findsNothing);
    });

    testWidgets('순위 탭의 제조사 줄을 누르면 팀 상세', (tester) async {
      final controller = await following(tester);
      await pumpHub(tester, controller, tab: WecHubTab.standings);
      // 1위와의 포인트 차를 포인트 아래에 적는다(BMW 172 = 토요타 215 - 43).
      expect(find.text('-43'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('wec-manufacturer-Genesis')),
      );
      await tester.pump();
      await tester.tap(find.text('제네시스'));
      await tester.pumpAndSettle();
      expect(find.byType(WecTeamScreen), findsOneWidget);
      // 제네시스 화면에만 소식이 붙는다.
      await tester.scrollUntilVisible(find.text('제네시스 마그마 레이싱 소식'), 300);
    });

    test('서킷 정보: 번들 일정의 모든 라운드에 지도 파일이 있고, 르망 지도는 저작자를 적는다', () {
      final data = GenesisFollowData.tryParse(jsonDecode(bundled))!;
      for (final round in data.rounds) {
        final info = wecCircuitInfo(round.id);
        expect(info, isNotNull, reason: round.id);
        final asset = info!.assetPath;
        expect(asset, isNotNull, reason: round.id);
        expect(File(asset!).existsSync(), isTrue, reason: asset);
      }
      // 르망 지도만 위키미디어 공용(CC BY-SA 3.0) — 저작자 표시가 조건이다.
      final leMans = wecCircuitInfo('wec-2027-le-mans')!;
      expect(leMans.mapCredit, contains('Will Pittenger'));
      expect(leMans.mapCredit, contains('CC BY-SA 3.0'));
      expect(
        File(leMans.assetPath!).readAsStringSync(),
        contains('CC BY-SA 3.0'),
      );
    });

    test('MY TEAM 성적 요약은 실격·미분류를 리타이어로 뭉개지 않는다', () {
      final json = jsonDecode(serverBody()) as Map<String, dynamic>;
      final cars =
          ((json['rounds'] as List).first as Map)['classification'] as List;
      (cars.last as Map)['status'] = 'DSQ';
      final round = GenesisFollowData.tryParse(json)!.rounds.first;
      final results = round.teamResults('genesis', isDefaultTeam: false);
      expect(results.map((r) => r.label), ['#17 3위', '#19 실격']);
      expect(results.last.status, 'DSQ'); // 위젯은 이 코드를 그대로 쓴다
    });

    test('떠난 제조사를 골라 둔 기기는 기본 팀으로 돌아간다', () async {
      // manufacturers 에는 지난 시즌 순위용으로 엔트리 없는 제조사(알핀)도 남아 있다.
      SharedPreferences.setMockInitialValues({
        followGenesisPrefsKey: true,
        myWecTeamPrefsKey: 'alpine',
      });
      final controller = controllerWith(
        MockClient((_) async => http.Response('', 500)),
      );
      await controller.load();
      expect(
        controller.data!.manufacturers.any((m) => m.id == 'alpine'),
        isTrue,
      );
      expect(controller.myTeamId, 'genesis');
    });

    test('결과 표의 시간·사유 한국어 표기', () {
      expect(wecResultTimeKo('+12 Laps'), '+12랩');
      expect(wecResultTimeKo('+1 Lap'), '+1랩');
      expect(wecResultTimeKo('Collision damage'), '충돌 손상');
      // 시간·초 격차와 사전에 없는 사유는 그대로 둔다.
      expect(wecResultTimeKo('+1.969'), '+1.969');
      expect(wecResultTimeKo('10:01:17.036'), '10:01:17.036');
      expect(wecResultTimeKo('Flux capacitor'), 'Flux capacitor');
    });

    testWidgets('일정: 포인트가 더 걸린 긴 레이스는 칩으로', (tester) async {
      final controller = await following(tester);
      await pumpHub(tester, controller);
      // 라운드마다 카드 한 장이라 아래쪽 라운드는 내려가야 그려진다.
      expect(find.text('포인트 1.5배'), findsOneWidget); // 카타르
      await tester.scrollUntilVisible(find.text('르망 24시'), 200);
      expect(find.text('포인트 2배'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('바레인 8시간'), 200);
      expect(find.text('포인트 1.5배'), findsOneWidget); // 바레인
    });

    testWidgets('개막 전 홈: 지난 시즌 챔피언 카드', (tester) async {
      SharedPreferences.setMockInitialValues({followGenesisPrefsKey: true});
      // 결과가 하나도 없는 번들 사본만 받는다(서버 실패).
      final controller = controllerWith(
        MockClient((_) async => http.Response('', 500)),
      );
      await tester.runAsync(controller.load);
      await pumpHub(tester, controller, tab: WecHubTab.home);
      expect(find.text('2026 챔피언'), findsOneWidget);
      expect(find.text('부에미 · 하틀리 · 히라카와'), findsOneWidget);
      expect(find.text('드라이버 115pt · 제조사 토요타 215pt'), findsOneWidget);
    });

    testWidgets('처음 들어오면 MY WEC TEAM 을 한 번만 묻는다', (tester) async {
      final controller = await following(tester);
      Future<void> pumpHome(Key key) async {
        await tester.pumpWidget(
          app(
            WecHubScreen(
              key: key,
              controller: controller,
              nowOverride: DateTime.utc(2027, 3, 30),
              tab: WecHubTab.home,
              promptForTeam: true,
            ),
          ),
        );
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
      }

      await pumpHome(const ValueKey('first'));
      expect(find.text('응원할 팀을 골라 주세요'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('wec-team-option-ferrari')));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(controller.myTeamId, 'ferrari');

      await pumpHome(const ValueKey('second'));
      expect(find.text('응원할 팀을 골라 주세요'), findsNothing);
    });

    testWidgets('다가올 라운드 상세: 서킷 정보와 지난 우승', (tester) async {
      final controller = await following(tester);
      await pumpHub(tester, controller);
      await tester.tap(find.byKey(const ValueKey('wec-round-wec-2027-spa')));
      await tester.pumpAndSettle();
      expect(find.byType(WecRoundScreen), findsOneWidget);
      expect(find.text('스파-프랑코샹 서킷 · 스타벨로, 벨기에'), findsOneWidget);
      expect(find.text('6시간'), findsOneWidget);
      expect(find.text('7.004km'), findsOneWidget);
      expect(find.text('19개'), findsOneWidget);
      expect(find.text('2026 우승'), findsOneWidget);
      expect(find.text('BMW #20'), findsOneWidget);
      expect(find.text('라스트 · 프라인스 · 반더린데'), findsOneWidget);
      // 결과가 없는 라운드엔 결과 표가 없다.
      expect(find.text('하이퍼카 결과'), findsNothing);
    });

    testWidgets('홈 탭: 다음 라운드·MY TEAM·지난 우승·순위 미리보기·소식', (tester) async {
      final controller = await following(tester);
      final opened = <WecHubTab>[];
      await pumpHub(
        tester,
        controller,
        tab: WecHubTab.home,
        onOpenTab: opened.add,
      );
      // 제목이 종목 전환 버튼이다.
      expect(find.byKey(const ValueKey('app-mode-title')), findsOneWidget);
      expect(find.text('다음 레이스 · 2027 · 하이퍼카 · R2/9'), findsOneWidget);
      expect(find.text('이몰라 6시간'), findsOneWidget);
      expect(find.text('D-10'), findsOneWidget);
      // 개막 전 순위는 지난 시즌 것이라 연도를 밝힌다.
      expect(find.text('8위'), findsOneWidget);
      expect(find.text('2026 제조사 순위'), findsOneWidget);
      expect(find.text('#17 3위 · #19 리타이어'), findsOneWidget);
      // 지난 레이스는 포디움으로 — 우승 차가 맨 위.
      await tester.tap(find.byKey(const ValueKey('wec-home-next-round')));
      expect(opened, [WecHubTab.schedule]);

      await tester.scrollUntilVisible(find.text('BMW #20'), 200);
      expect(find.text('지난 레이스'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('전체 보기'), 200);
      expect(find.text('2026 최종 순위'), findsOneWidget);
      await tester.tap(find.text('전체 보기'));
      expect(opened.last, WecHubTab.standings);

      await tester.scrollUntilVisible(find.text('제네시스, 2027 드라이버 확정'), 200);
      expect(find.text('제네시스 마그마 레이싱 소식'), findsOneWidget);
    });

    testWidgets('팀 탭에서 MY TEAM 을 바꾸면 일정 줄과 홈이 따라온다', (tester) async {
      final controller = await following(tester);
      await pumpHub(tester, controller, tab: WecHubTab.teams);
      await tester.tap(find.byKey(const ValueKey('wec-my-team-change')));
      await tester.pumpAndSettle();
      // 이번 시즌 엔트리에 없는 제조사(알핀·푸조)는 고를 수 없다.
      expect(
        find.byKey(const ValueKey('wec-team-option-alpine')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('wec-team-option-toyota')));
      await tester.pumpAndSettle();
      // 선택 저장(prefs)이 끝나길 기다린다.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(controller.myTeamId, 'toyota');

      await pumpHub(tester, controller);
      expect(find.text('우승 BMW #20 · #8 2위'), findsOneWidget);

      await pumpHub(tester, controller, tab: WecHubTab.home);
      expect(find.text('1위'), findsOneWidget);
      expect(find.text('#8 2위'), findsOneWidget);
    });

    testWidgets('제목을 눌러 Via Endurance 를 고르면 팔로우가 켜지고 종목이 저장된다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final follow = controllerWith(
        MockClient(
          (_) async => http.Response.bytes(utf8.encode(serverBody()), 200),
        ),
      );
      await tester.runAsync(follow.load);
      final mode = AppModeController(follow: follow);
      await tester.pumpWidget(
        app(Scaffold(body: AppModeTitle(controller: mode))),
      );
      expect(find.text('Via Formula'), findsOneWidget);
      expect(follow.following, isFalse);

      await tester.tap(find.byKey(const ValueKey('app-mode-title')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('app-mode-option-endurance')));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();

      expect(mode.mode, AppMode.endurance);
      expect(find.text('Via Endurance'), findsOneWidget);
      // 설정의 팔로우 스위치 대신: Endurance 에 들어오는 것이 곧 켜는 것이다.
      expect(follow.following, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(appModePrefsKey), 'endurance');
      expect(prefs.getBool(followGenesisPrefsKey), isTrue);

      // 다음 실행은 마지막에 보던 종목으로 연다.
      final next = AppModeController(follow: follow);
      await tester.runAsync(next.load);
      expect(next.mode, AppMode.endurance);
    });

    testWidgets('Endurance 하단 탭: 홈 / 일정 / 순위 / 팀(라이브 없음)', (tester) async {
      await tester.pumpWidget(
        app(
          Scaffold(
            bottomNavigationBar: BottomNav(
              endurance: true,
              currentIndex: 0,
              onTap: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('팀'), findsOneWidget);
      expect(find.text('라이브'), findsNothing);
    });
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/models/genesis_follow.dart';
import 'package:fmk_app/screens/genesis_follow_screen.dart';
import 'package:fmk_app/screens/news_screen.dart';
import 'package:fmk_app/services/genesis_follow_controller.dart';
import 'package:fmk_app/services/news_repository.dart';
import 'package:fmk_app/theme/app_theme.dart';
import 'package:fmk_app/widgets/genesis_follow_card.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 번들 사본(서버 `data/wec.json` 과 같은 파일).
final String bundled = File('assets/genesis_follow.json').readAsStringSync();

/// 서버 응답: 번들 일정 + 지난 라운드 결과 + 소식 한 건.
String serverBody() {
  final json = jsonDecode(bundled) as Map<String, dynamic>;
  final rounds = json['rounds'] as List;
  (rounds[0] as Map)['results'] = [
    {'car': '17', 'position': 7},
    {'car': '19', 'position': null, 'note': '리타이어'},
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
        '#17 7위',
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

    testWidgets('홈 카드: 끄면 아무것도 없고, 켜면 다음 라운드와 지난 성적', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final off = controllerWith(
        MockClient((_) async => http.Response('', 500)),
      );
      await tester.pumpWidget(
        app(Scaffold(body: HomeGenesisCard(controller: off))),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('home-genesis-card')), findsNothing);

      final on = await following(tester);
      await tester.pumpWidget(
        app(
          Scaffold(
            body: HomeGenesisCard(
              controller: on,
              now: DateTime.utc(2027, 3, 30),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('제네시스 마그마 레이싱'), findsOneWidget);
      expect(find.text('WEC 2라운드 · D-10'), findsOneWidget);
      expect(find.text('이몰라 6시간'), findsOneWidget);
      expect(find.textContaining('#17 7위 · #19 리타이어'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('home-genesis-card')));
      await tester.pumpAndSettle();
      expect(find.byType(GenesisFollowScreen), findsOneWidget);
    });

    testWidgets('팔로우 화면: 일정·라인업·소식', (tester) async {
      final controller = await following(tester);
      await tester.pumpWidget(
        app(
          GenesisFollowScreen(
            controller: controller,
            nowOverride: DateTime.utc(2027, 3, 30),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('2027 일정'), findsOneWidget);
      expect(find.text('#17 7위 · #19 리타이어'), findsOneWidget);
      // 발표된 레이스 시각은 기기 시간대(테스트는 KST 고정)로.
      expect(find.text('레이스 4.11 일 20:00 KST'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('제네시스, 2027 드라이버 확정'), 300);
      expect(find.text('피포 데라니 · 마티스 조베르 · 앙드레 로테러'), findsOneWidget);
    });

    testWidgets('설정 스위치가 팔로우를 저장한다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = controllerWith(
        MockClient(
          (_) async => http.Response.bytes(utf8.encode(serverBody()), 200),
        ),
      );
      await tester.runAsync(controller.load);
      await tester.pumpWidget(
        app(Scaffold(body: GenesisFollowSettingCard(controller: controller))),
      );
      await tester.pump();
      expect(find.text('일정·소식 보기'), findsNothing);
      await tester.runAsync(() async {
        await controller.setFollowing(true);
      });
      await tester.pump();
      expect(find.text('일정·소식 보기'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(followGenesisPrefsKey), isTrue);
    });

    testWidgets('소식 탭: 팔로우한 사람에게만 주제 전환이 보인다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final off = controllerWith(
        MockClient((_) async => http.Response('', 500)),
      );
      await tester.pumpWidget(
        app(
          NewsScreen(
            repository: const SampleNewsRepository(),
            followController: off,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('news-topic-switch')), findsNothing);

      final on = await following(tester);
      await tester.pumpWidget(
        app(
          NewsScreen(
            key: UniqueKey(),
            repository: const SampleNewsRepository(),
            followController: on,
            nowOverride: DateTime.utc(2027, 3, 30),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('news-topic-switch')), findsOneWidget);
      expect(find.text('제네시스, 2027 드라이버 확정'), findsNothing);
      await tester.tap(find.text('제네시스'));
      await tester.pumpAndSettle();
      expect(find.text('제네시스, 2027 드라이버 확정'), findsOneWidget);
    });
  });
}

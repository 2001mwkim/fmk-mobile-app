import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/data/races.dart';
import 'package:fmk_app/models/race_poll.dart';
import 'package:fmk_app/services/notification_service.dart';
import 'package:fmk_app/services/notification_settings_controller.dart';
import 'package:fmk_app/services/polls_repository.dart';
import 'package:fmk_app/widgets/home_prediction_card.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 홈 예측 카드와 예측 마감 알림(2026-12) — 팬 투표가 GP 상세 안쪽에만 있어
/// 참여가 묻히던 문제의 대응. 둘 다 "일정 + 기기에 저장된 표"만으로 판단한다.
const _deviceId = '3f2b8c1e-9a4d-4c6b-8e2f-1a2b3c4d5e6f';

/// 스프린트가 있는 첫 그랑프리(네 가지 예측이 모두 있다).
final _race = races.firstWhere(
  (race) => !race.isCancelled && race.sessions.any((s) => s.id == 'sprint'),
);
DateTime _start(String sessionId) =>
    getSessionDate(_race, _race.sessions.firstWhere((s) => s.id == sessionId));

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> _tally() => {'open': true, 'total': 0, 'counts': {}};

PollsRepository _repository(
  List<String> calls, {
  Map<String, dynamic>? me,
  bool pollMissing = false,
}) => PollsRepository(
  baseUrl: 'https://live.example',
  client: MockClient((request) async {
    calls.add('${request.method} ${request.url.path}');
    if (request.url.path == '/polls/me') return _json(me ?? {});
    if (pollMissing) return _json({'error': 'Not found'}, 404);
    return _json({
      'raceId': _race.id,
      'winner': _tally(),
      'pole': _tally(),
      'podium': _tally(),
      'sprint': _tally(),
      'rating': {'open': false, 'total': 0, 'histogram': [0, 0, 0, 0, 0]},
    });
  }),
);

Future<void> _pump(
  WidgetTester tester,
  PollsRepository repository,
  DateTime now, {
  bool noRace = false,
}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [
            HomePredictionCard(
              race: noRace ? null : _race,
              now: now,
              repository: repository,
            ),
          ],
        ),
      ),
    ),
  );
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PollsRepository.clearCache();
  });

  test('마감은 세션 시작이고, 투표는 첫 세션 2주 전부터 보인다', () {
    final deadlines = predictionDeadlines(_race);
    expect(deadlines.map((e) => e.$1).toSet(), PollKind.values.toSet()
      ..remove(PollKind.rating));
    // 마감이 빠른 순으로 온다.
    for (var i = 1; i < deadlines.length; i++) {
      expect(deadlines[i].$2.isBefore(deadlines[i - 1].$2), isFalse);
    }
    final first = getSessionDate(_race, _race.sessions.first);
    expect(
      isPredictionVisible(_race, first.subtract(const Duration(days: 15))),
      isFalse,
    );
    expect(
      isPredictionVisible(_race, first.subtract(const Duration(days: 13))),
      isTrue,
    );
    expect(
      formatPredictionCountdown(const Duration(days: 2, hours: 3)),
      '2일 3시간',
    );
    expect(
      formatPredictionCountdown(const Duration(hours: 5, minutes: 20)),
      '5시간 20분',
    );
    expect(formatPredictionCountdown(const Duration(seconds: 20)), '1분');
  });

  testWidgets('투표 기간이 아니면 그리지 않고, 홈을 여는 것만으로는 요청하지 않는다', (
    tester,
  ) async {
    final calls = <String>[];
    final far = getSessionDate(
      _race,
      _race.sessions.first,
    ).subtract(const Duration(days: 30));
    // 지난 그랑프리의 결과 줄도 없어야 하므로 시즌 개막 전으로 잡는다.
    final beforeSeason = getSessionDate(
      races.first,
      races.first.sessions.first,
    ).subtract(const Duration(days: 40));
    await _pump(tester, _repository(calls), far.isBefore(beforeSeason) ? far : beforeSeason);
    expect(find.byKey(const ValueKey('home-prediction-card')), findsNothing);
    expect(calls, isEmpty);
  });

  testWidgets('열린 예측이 있으면 가장 빠른 마감과 버튼을 보여주고, 누르면 바로 고르게 한다', (
    tester,
  ) async {
    final calls = <String>[];
    final now = _start('sprint').subtract(const Duration(days: 2, hours: 3));
    await _pump(tester, _repository(calls), now);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('home-prediction-title'))).data,
      '${_race.nameKo}, 누가 가져갈까요?',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('home-prediction-deadline')))
          .data,
      '스프린트 예측 마감까지 2일 3시간',
    );
    // 카드를 그리는 데는 요청이 없다.
    expect(calls, isEmpty);

    await tester.tap(find.byKey(const ValueKey('home-prediction-cta')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(calls, ['GET /polls.json']);
    // 투표 카드의 버튼을 다시 누르지 않아도 첫 선택 시트가 뜬다.
    expect(find.text('스프린트 우승'), findsWidgets);
    expect(find.text('누가 가져갈까요?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('일부만 냈으면 남은 예측을, 다 냈으면 한 줄 요약을 보여준다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'poll_vote_${_race.id}_sprint': 'NOR',
      'poll_vote_${_race.id}_pole': 'NOR',
      'poll_vote_${_race.id}_winner': 'VER',
    });
    final now = _start('sprint').subtract(const Duration(hours: 5));
    await _pump(tester, _repository(<String>[]), now);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('home-prediction-title'))).data,
      '포디움 예측이 남았어요',
    );

    SharedPreferences.setMockInitialValues({
      'poll_vote_${_race.id}_sprint': 'NOR',
      'poll_vote_${_race.id}_pole': 'NOR',
      'poll_vote_${_race.id}_winner': 'VER',
      'poll_vote_${_race.id}_podium': 'VER,NOR,LEC',
    });
    await _pump(tester, _repository(<String>[]), now.add(const Duration(minutes: 1)));
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, _repository(<String>[]), now);
    expect(find.byKey(const ValueKey('home-prediction-cta')), findsNothing);
    expect(find.byKey(const ValueKey('home-prediction-voted')), findsOneWidget);
    expect(
      find.text('스프린트 NOR · 폴 NOR · 우승 VER · 포디움 VER-NOR-LEC'),
      findsOneWidget,
    );
  });

  testWidgets('채점된 그랑프리는 얻은 점수와 GP 순위를 보여준다 — 그 GP 에 예측한 기기만 묻는다', (
    tester,
  ) async {
    final afterRace = _start('race').add(const Duration(days: 2));
    final me = {
      'ok': true,
      'season': 2027,
      'nickname': '과감한 언더컷 #4821',
      'claimCode': 'K7QM-2XHD',
      'rank': 3,
      'participants': 10,
      'points': 33,
      'hits': 1,
      'races': [
        {
          'raceId': _race.id,
          'points': 33,
          'rank': 12,
          'winner': {'pick': 'VER', 'points': 25},
          'sprint': {'pick': 'NOR', 'points': 8},
        },
      ],
    };
    // 예측을 낸 적 없는 기기: 요청 없음, 줄 없음.
    final quiet = <String>[];
    await _pump(tester, _repository(quiet, me: me), afterRace, noRace: true);
    expect(quiet, isEmpty);
    expect(find.byKey(const ValueKey('home-prediction-result')), findsNothing);

    SharedPreferences.setMockInitialValues({
      'polls_device_id': _deviceId,
      'poll_vote_${_race.id}_winner': 'VER',
    });
    await tester.pumpWidget(const SizedBox());
    final calls = <String>[];
    await _pump(tester, _repository(calls, me: me), afterRace, noRace: true);
    expect(calls, ['POST /polls/me']);
    expect(find.text('+33점 · 이번 GP 12위'), findsOneWidget);
    expect(find.text('${_race.nameKo} 예측 결과'), findsOneWidget);
  });

  group('예측 마감 알림', () {
    final planner = SessionNotificationPlanner();
    final before = _start('sprint').subtract(const Duration(days: 3));

    List<ScheduledSessionNotification> plan({
      Set<String> voted = const {},
      NotificationPreferences preferences = const NotificationPreferences(
        predictionReminders: true,
      ),
    }) => planner
        .buildSchedule(
          races: [_race],
          preferences: preferences,
          now: before,
          votedPredictions: voted,
        )
        .where((n) => n.kind == SessionNotificationKind.prediction)
        .toList();

    test('세션 알림을 꺼도 마감 1시간 전에 예약되고, 낸 예측은 빠진다', () {
      final all = plan();
      expect(all.map((n) => n.sessionId), ['sprint', 'qualifying', 'race']);
      for (final notification in all) {
        expect(
          _start(notification.sessionId).difference(notification.scheduledAt),
          const Duration(hours: 1),
        );
        expect(notification.id ~/ 10000, 28);
      }
      expect(all.last.body, contains('우승·포디움 예측 마감'));

      final some = plan(
        voted: {
          predictionVoteKey(_race.id, 'sprint'),
          predictionVoteKey(_race.id, 'winner'),
        },
      );
      expect(some.map((n) => n.sessionId), ['qualifying', 'race']);
      expect(some.last.body, contains('${_race.nameKo} 포디움 예측 마감'));

      expect(plan(preferences: const NotificationPreferences()), isEmpty);
      expect(
        plan(
          preferences: NotificationPreferences(
            predictionReminders: true,
            mutedRaceIds: {_race.id},
          ),
        ),
        isEmpty,
      );
    });

    test('설정이 저장되고, 저장된 표를 읽어 낸 예측을 가려낸다', () async {
      SharedPreferences.setMockInitialValues({
        'poll_vote_${_race.id}_pole': 'NOR',
        'poll_vote_${_race.id}_rating': '4',
      });
      const store = SharedPreferencesNotificationSettingsStore();
      await store.save(const NotificationPreferences(predictionReminders: true));
      final loaded = await store.load();
      expect(loaded.predictionReminders, isTrue);
      expect(loaded.hasAnyEnabled, isFalse);
      expect(loaded.schedulesAnything, isTrue);
      expect(
        await loadVotedPredictions(),
        contains(predictionVoteKey(_race.id, 'pole')),
      );
    });
  });
}

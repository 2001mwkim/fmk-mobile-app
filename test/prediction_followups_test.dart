import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/data/races.dart';
import 'package:fmk_app/models/race_poll.dart';
import 'package:fmk_app/services/notification_service.dart';
import 'package:fmk_app/services/notification_settings_controller.dart';
import 'package:fmk_app/services/polls_repository.dart';
import 'package:fmk_app/models/prediction_leaderboard.dart';
import 'package:fmk_app/widgets/home_prediction_card.dart';
import 'package:fmk_app/widgets/prediction_reminder_offer.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 0.3.1 코드 리뷰(2026-12-25)에서 나온 문제의 회귀 테스트:
/// 홈 카드가 다른 화면에서 낸 표를 모름 / 기록 이전 뒤 기기에 남는 표 /
/// 겹쳐 도는 알림 다시 예약 / 알림 탭이 앱만 엶.
const _deviceId = '3f2b8c1e-9a4d-4c6b-8e2f-1a2b3c4d5e6f';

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

PollsRepository _repository({bool transferOk = true}) => PollsRepository(
  baseUrl: 'https://live.example',
  client: MockClient((request) async {
    if (request.url.path == '/polls/transfer') {
      return transferOk
          ? _json({'ok': true, 'nickname': '빗속의 루키 #1234'})
          : _json({'ok': false}, 404);
    }
    return _json({'error': 'Not found'}, 404);
  }),
);

void main() {
  setUp(PollsRepository.clearCache);

  group('알림 payload', () {
    test('종류까지 실어 보내고 다시 푼다', () {
      for (final kind in SessionNotificationKind.values) {
        final tap = parseNotificationPayload('${_race.id}:race:${kind.name}');
        expect(tap?.raceId, _race.id);
        expect(tap?.sessionId, 'race');
        expect(tap?.kind, kind);
      }
    });

    test('0.3.1 까지 예약된 두 칸짜리는 세션 시작 알림으로 본다', () {
      final tap = parseNotificationPayload('${_race.id}:qualifying');
      expect(tap?.kind, SessionNotificationKind.reminder);
      expect(tap?.sessionId, 'qualifying');
    });

    test('모르는 형식은 버린다', () {
      expect(parseNotificationPayload(null), isNull);
      expect(parseNotificationPayload(''), isNull);
      expect(parseNotificationPayload('nonsense'), isNull);
      expect(
        parseNotificationPayload('${_race.id}:race:someday')?.kind,
        SessionNotificationKind.reminder,
      );
    });
  });

  group('기기에 저장된 내 예측', () {
    test('서버 기록은 빈 칸만 채우고, 이미 있는 표는 덮지 않는다', () async {
      SharedPreferences.setMockInitialValues({
        'polls_device_id': _deviceId,
        'poll_vote_${_race.id}_winner': 'VER',
      });
      final repository = _repository();
      final before = PollsRepository.myVotesRevision.value;
      await repository.rememberServerPicks(_race.id, {
        PollKind.winner: 'NOR',
        PollKind.pole: 'LEC',
      });
      expect(await repository.myVote(_race.id, PollKind.winner), 'VER');
      expect(await repository.myVote(_race.id, PollKind.pole), 'LEC');
      expect(PollsRepository.myVotesRevision.value, before + 1);
      // 예측 마감 알림도 이 표를 '낸 것'으로 본다.
      expect(
        await loadVotedPredictions(),
        contains(predictionVoteKey(_race.id, 'pole')),
      );

      // 바뀐 게 없으면 듣는 쪽을 깨우지 않는다.
      await repository.rememberServerPicks(_race.id, {PollKind.pole: 'LEC'});
      expect(PollsRepository.myVotesRevision.value, before + 1);
    });

    test('기록을 이전하면 이 기기에 남은 표를 지운다 — 실패하면 그대로 둔다', () async {
      SharedPreferences.setMockInitialValues({
        'polls_device_id': _deviceId,
        'poll_vote_${_race.id}_winner': 'VER',
        'poll_vote_${_race.id}_rating': '4',
      });
      final failed = await _repository(transferOk: false).transfer('ZZZZ-ZZZZ-ZZZZ');
      expect(failed.error, TransferError.notFound);
      expect(
        await _repository().myVote(_race.id, PollKind.winner),
        'VER',
      );

      final before = PollsRepository.myVotesRevision.value;
      final done = await _repository().transfer('AB2C-DE3F-GH4J');
      expect(done.nickname, isNotNull);
      expect(await _repository().myVote(_race.id, PollKind.winner), isNull);
      expect(await _repository().myVote(_race.id, PollKind.rating), isNull);
      expect(PollsRepository.myVotesRevision.value, before + 1);
      // 기기 식별자는 그대로다(서버가 연결만 저장한다).
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('polls_device_id'), _deviceId);
    });
  });

  testWidgets('홈 카드는 다른 화면에서 낸 표를 바로 반영한다', (tester) async {
    SharedPreferences.setMockInitialValues({'polls_device_id': _deviceId});
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = _repository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              HomePredictionCard(
                race: _race,
                now: _start('sprint').subtract(const Duration(hours: 5)),
                repository: repository,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-prediction-cta')), findsOneWidget);

    // GP 상세의 투표 카드가 표를 저장한 것과 같은 경로.
    await tester.runAsync(
      () => repository.rememberServerPicks(_race.id, {
        PollKind.sprint: 'NOR',
        PollKind.pole: 'NOR',
        PollKind.winner: 'VER',
        PollKind.podium: 'VER,NOR,LEC',
      }),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-prediction-cta')), findsNothing);
    expect(find.byKey(const ValueKey('home-prediction-voted')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('첫 예측 뒤 마감 알림 권유', () {
    Future<NotificationSettingsController> offer(
      WidgetTester tester,
      _Store store,
    ) async {
      final controller = NotificationSettingsController(
        store: store,
        scheduler: _SlowScheduler(),
        races: [_race],
        now: () => _start('sprint').subtract(const Duration(days: 2)),
        votedPredictions: () async => const <String>{},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    offerPredictionReminder(context, controller: controller),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('받겠다고 하면 예측 마감 알림이 켜지고, 다시 묻지 않는다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = _Store(const NotificationPreferences());
      await offer(tester, store);
      expect(find.text('다음 예측도 잊지 않게 알려 드릴까요?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('prediction-reminder-accept')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(store.preferences.predictionReminders, isTrue);
      expect(find.text('예측 마감 1시간 전에 알려 드릴게요.'), findsOneWidget);

      await tester.tap(find.text('go'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.text('다음 예측도 잊지 않게 알려 드릴까요?'), findsNothing);
    });

    testWidgets('거절하면 그대로 두고 다시 묻지 않는다 — 이미 켠 사람에겐 묻지 않는다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = _Store(const NotificationPreferences());
      await offer(tester, store);
      await tester.tap(find.byKey(const ValueKey('prediction-reminder-decline')));
      await tester.pumpAndSettle();
      expect(store.preferences.predictionReminders, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kPredictionReminderOfferedKey), isTrue);

      SharedPreferences.setMockInitialValues({});
      await offer(
        tester,
        _Store(const NotificationPreferences(predictionReminders: true)),
      );
      expect(find.text('다음 예측도 잊지 않게 알려 드릴까요?'), findsNothing);
    });
  });

  group('서버 응답(연속 적중·역배 보너스·주변 순위)', () {
    test('새 필드를 읽고, 없는 구버전 응답에도 죽지 않는다', () {
      final me = MyPrediction.tryParse(
        jsonEncode({
          'season': 2027,
          'nickname': '빗속의 루키 #1234',
          'claimCode': 'K7QM-2XHD',
          'rank': 152,
          'participants': 900,
          'points': 80,
          'hits': 2,
          'streak': 5,
          'bestStreak': 6,
          'hitStreak': 1,
          'bestHitStreak': 2,
          'around': [
            {'rank': 151, 'nickname': 'a #0001', 'points': 81, 'hits': 2},
            {'rank': 152, 'nickname': '빗속의 루키 #1234', 'points': 80, 'hits': 2, 'me': true},
            {'rank': 153, 'nickname': 'b #0002', 'points': 79, 'hits': 1},
            'garbage',
          ],
          'races': [
            {
              'raceId': _race.id,
              'winner': {'pick': 'HAM', 'points': 35, 'bonus': 10},
              'pole': {'pick': 'NOR', 'points': 10},
            },
          ],
        }),
      )!;
      // 화면의 '연속'은 연속 적중이다(연속 득점 5 가 아니라 1).
      expect([me.streak, me.bestStreak], [1, 2]);
      expect(me.around.map((row) => row.rank), [151, 152, 153]);
      expect(me.around.where((row) => row.isMe).single.rank, 152);
      expect(me.races.single.winner?.bonus, 10);
      expect(me.races.single.pole?.bonus, 0);

      final old = MyPrediction.tryParse(
        jsonEncode({
          'season': 2026,
          'nickname': 'x #0001',
          'claimCode': 'AAAA-BBBB',
          'participants': 1,
          'points': 0,
          'hits': 0,
          'races': <Object>[],
        }),
      )!;
      expect([old.streak, old.bestStreak, old.around.length], [0, 0, 0]);
    });
  });

  test('알림 다시 예약은 겹쳐 돌지 않는다', () async {
    final scheduler = _SlowScheduler();
    final controller = NotificationSettingsController(
      store: _Store(const NotificationPreferences(predictionReminders: true)),
      scheduler: scheduler,
      races: [_race],
      now: () => _start('sprint').subtract(const Duration(days: 2)),
      votedPredictions: () async => const <String>{},
    );
    await Future.wait([
      controller.refreshScheduledNotifications(),
      controller.refreshScheduledNotifications(),
      controller.refreshScheduledNotifications(),
    ]);
    // 겹치면 cancel·cancel·schedule·schedule 처럼 섞인다 — 먼저 시작한 쪽이 예전
    // 상태로 만든 알림을 나중에 걸어, 이미 낸 예측의 마감 알림이 살아남는다.
    expect(scheduler.log, [
      'cancel', 'schedule', //
      'cancel', 'schedule', //
      'cancel', 'schedule', //
    ]);
  });
}

class _Store implements NotificationSettingsStore {
  _Store(this.preferences);

  NotificationPreferences preferences;

  @override
  Future<NotificationPreferences> load() async => preferences;

  @override
  Future<void> save(NotificationPreferences next) async => preferences = next;
}

/// 플랫폼 호출처럼 한 박자 늦게 끝나는 스케줄러.
class _SlowScheduler implements SessionNotificationScheduler {
  final List<String> log = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> cancelNotifications(Iterable<int> ids) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    log.add('cancel');
  }

  @override
  Future<void> schedule(List<ScheduledSessionNotification> notifications) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    log.add('schedule');
  }
}

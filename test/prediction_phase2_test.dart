import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/data/races.dart';
import 'package:fmk_app/models/prediction_leaderboard.dart';
import 'package:fmk_app/models/race_poll.dart';
import 'package:fmk_app/screens/prediction_leaderboard_screen.dart';
import 'package:fmk_app/services/polls_repository.dart';
import 'package:fmk_app/widgets/race_polls_card.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 예측 랭킹 2단계(2026-12): 포디움·스프린트 예측, 연속 득점, 시즌 전환, GP별 순위,
/// 기록 이전. 응답 꼴은 collector `scripts/polls.ts` 와 수동 복제 관계다.
const _deviceId = '3f2b8c1e-9a4d-4c6b-8e2f-1a2b3c4d5e6f';
final _live = races.where((r) => !r.isCancelled).toList();
final _race = _live.first;
final _second = _live[1];

Map<String, dynamic> _tally(bool open, Map<String, int> counts, int total) => {
  'open': open,
  'total': total,
  'counts': counts,
};

Map<String, dynamic> _poll({bool open = true}) => {
  'raceId': _race.id,
  'winner': _tally(open, {'VER': 2}, 2),
  'pole': _tally(open, {'NOR': 2}, 2),
  'podium': _tally(open, {'VER': 2, 'NOR': 2, 'LEC': 1, 'PIA': 1}, 2),
  'sprint': _tally(open, {'NOR': 1}, 1),
  'rating': {'open': false, 'total': 0, 'histogram': [0, 0, 0, 0, 0]},
  if (!open)
    'result': {
      'winner': 'VER',
      'pole': 'NOR',
      'podium': ['VER', 'NOR', 'LEC'],
      'sprint': 'NOR',
    },
};

Map<String, dynamic> _board({int season = 2027, String? raceId}) => {
  'season': season,
  'seasons': [2026, 2027],
  'raceId': ?raceId,
  'participants': raceId == null ? 50 : 20,
  'scoredRaces': season == 2027 ? [_race.id, _second.id] : ['australia-2026'],
  'top': [
    {
      'rank': 1,
      'nickname': '침착한 에이펙스 #0007',
      'points': raceId == null ? 120 : 43,
      'hits': 3,
      'hitStreak': 2,
    },
    {
      'rank': 2,
      'nickname': '과감한 언더컷 #4821',
      'points': raceId == null ? 90 : 33,
      'hits': 2,
      'hitStreak': 1,
    },
  ],
};

Map<String, dynamic> _me({int season = 2027}) => {
  'ok': true,
  'season': season,
  'seasons': [2026, 2027],
  'nickname': '과감한 언더컷 #4821',
  'claimCode': 'K7QM-2XHD',
  'transferCode': 'AB2C-DE3F-GH4J',
  'rank': 2,
  'participants': 50,
  'points': 90,
  'hits': 2,
  'hitStreak': 3,
  'bestHitStreak': 4,
  'races': [
    {
      'raceId': _second.id,
      'points': 33,
      'rank': 2,
      'sprint': {'pick': 'NOR', 'points': 8},
      'podium': {'pick': 'VER,NOR,LEC', 'points': 25},
    },
  ],
};

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// 호출(메서드·경로·쿼리·본문)을 기록하는 가짜 collector.
PollsRepository _repository(List<String> calls, {bool pollOpen = true}) =>
    PollsRepository(
      baseUrl: 'https://live.example',
      client: MockClient((request) async {
        final path = request.url.path;
        final query = request.url.query;
        calls.add(
          '${request.method} $path${query.isEmpty ? '' : '?$query'}'
          '${request.method == 'POST' ? ' ${request.body}' : ''}',
        );
        final params = request.url.queryParameters;
        if (path == '/polls/leaderboard.json') {
          return _json(
            _board(
              season: params['season'] == '2026' ? 2026 : 2027,
              raceId: params['raceId'],
            ),
          );
        }
        if (path == '/polls/me') {
          final season = (jsonDecode(request.body) as Map)['season'];
          return _json(_me(season: season is int ? season : 2027));
        }
        if (path == '/polls/transfer') {
          final code = (jsonDecode(request.body) as Map)['code'];
          return code == 'ZZZZ-ZZZZ-ZZZZ'
              ? _json({'ok': false, 'error': 'not_found'}, 404)
              : _json({'ok': true, 'nickname': '빗속의 루키 #1234'});
        }
        if (path == '/polls/vote') {
          return _json({'ok': true, 'poll': _poll()});
        }
        return _json(_poll(open: pollOpen));
      }),
    );

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

void _tall(WidgetTester tester, [double width = 390]) {
  tester.view.physicalSize = Size(width, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'polls_device_id': _deviceId});
    PollsRepository.clearCache();
  });

  test('포디움·스프린트 집계와 연속 득점·이전 코드를 읽는다', () {
    final poll = RacePoll.tryParse(jsonEncode(_poll(open: false)))!;
    expect(poll.podium.total, 2);
    expect(poll.podium.top(2), [('VER', 1.0), ('NOR', 1.0)]);
    expect(poll.sprint!.total, 1);
    expect(poll.resultFor(PollKind.podium), 'VER,NOR,LEC');
    expect(poll.resultFor(PollKind.sprint), 'NOR');
    // 구버전 서버 응답(포디움·스프린트 없음)은 닫힌 빈 집계 → 타일이 숨는다.
    final old = RacePoll.tryParse(
      jsonEncode(_poll()..remove('podium')..remove('sprint')),
    )!;
    expect(old.podium.open, isFalse);
    expect(old.podium.total, 0);
    expect(old.sprint, isNull);

    final me = MyPrediction.tryParse(jsonEncode(_me()))!;
    expect([me.streak, me.bestStreak], [3, 4]);
    expect(me.transferCode, 'AB2C-DE3F-GH4J');
    expect(me.seasons, [2026, 2027]);
    final picks = me.picksFor(_second.id)!;
    expect(picks.points, 33);
    expect(picks.rank, 2);
    expect(picks.podium!.codes, ['VER', 'NOR', 'LEC']);

    final board = PredictionLeaderboard.tryParse(jsonEncode(_board()))!;
    expect(board.seasons, [2026, 2027]);
    expect(board.top.first.streak, 2);
    expect(board.raceId, isNull);
  });

  testWidgets('포디움은 세 명을 차례로 고르고, 이미 고른 사람·떠난 드라이버는 목록에 없다', (
    tester,
  ) async {
    _tall(tester);
    SharedPreferences.setMockInitialValues({
      'polls_device_id': _deviceId,
      // 다른 예측은 이미 냈다 — 포디움만 남은 상태.
      'poll_vote_${_race.id}_winner': 'VER',
      'poll_vote_${_race.id}_pole': 'NOR',
      'poll_vote_${_race.id}_sprint': 'NOR',
    });
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RacePollsCard(race: _race, repository: _repository(calls)),
          ),
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('포디움 예측'), findsOneWidget);
    expect(find.text('스프린트 우승'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('poll-vote-cta')));
    await tester.pumpAndSettle();
    expect(find.text('포디움 예측 · 1위'), findsOneWidget);
    // 그리드를 떠난 드라이버는 순위(지난 시즌 최종)에 있어도 고를 수 없다.
    expect(find.byKey(const ValueKey('pick-driver-OCO')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pick-driver-ANT')));
    await tester.pumpAndSettle();
    expect(find.text('포디움 예측 · 2위'), findsOneWidget);
    expect(find.byKey(const ValueKey('pick-driver-ANT')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pick-driver-VER')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-driver-RUS')));
    await _settle(tester);

    final vote = calls.firstWhere((call) => call.startsWith('POST /polls/vote'));
    expect(
      jsonDecode(vote.substring('POST /polls/vote '.length)),
      containsPair('value', 'ANT,VER,RUS'),
    );
    expect(find.text('ANT · VER · RUS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('시즌을 바꾸면 그 시즌 순위표와 내 기록을 받고, 지난 시즌엔 새 규칙을 안내하지 않는다', (
    tester,
  ) async {
    _tall(tester);
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PredictionLeaderboardScreen(repository: _repository(calls)),
      ),
    );
    await _settle(tester);
    expect(find.text('2027 시즌'), findsOneWidget);
    expect(find.text('2026 최종'), findsOneWidget);
    expect(find.byKey(const ValueKey('ranking-rule-podium')), findsOneWidget);
    // 히어로 카드의 '연속 적중' 칸(2026-12 리디자인 전엔 '3연속 적중 중' 문장이었다).
    expect(find.text('3 GP'), findsOneWidget);
    expect(find.text('2연속'), findsOneWidget);
    expect(find.text('4 GP'), findsOneWidget);
    expect(find.text('GP 2위'), findsOneWidget);
    expect(find.text('베르스타펜 · 노리스 · 르클레르'), findsOneWidget);

    await tester.tap(find.text('2026 최종'));
    await _settle(tester);
    expect(calls, contains('GET /polls/leaderboard.json?season=2026'));
    expect(
      calls.where((call) => call.startsWith('POST /polls/me')).last,
      contains('"season":2026'),
    );
    expect(find.byKey(const ValueKey('ranking-rule-podium')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GP별 순위는 최근 채점 GP 부터 보여주고 화살표로 넘긴다', (tester) async {
    _tall(tester);
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PredictionLeaderboardScreen(repository: _repository(calls)),
      ),
    );
    await _settle(tester);
    await tester.tap(find.text('GP별'));
    await _settle(tester);
    expect(calls, contains('GET /polls/leaderboard.json?raceId=${_second.id}'));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('ranking-race-name'))).data,
      _second.nameKo,
    );
    expect(find.text('20명 참여'), findsOneWidget);
    // 이 GP 의 내 순위(2위·33점)로 내 줄을 찾는다.
    expect(find.byKey(const ValueKey('ranking-me-tag')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ranking-race-prev')));
    await _settle(tester);
    expect(calls, contains('GET /polls/leaderboard.json?raceId=${_race.id}'));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('ranking-race-name'))).data,
      _race.nameKo,
    );

    await tester.tap(find.text('시즌 누적'));
    await _settle(tester);
    expect(find.text('50명 참여'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('기록 이전: 내 코드는 눌러야 보이고, 다른 기기의 코드로 기록을 가져온다', (
    tester,
  ) async {
    _tall(tester);
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PredictionLeaderboardScreen(repository: _repository(calls)),
      ),
    );
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('ranking-transfer')));
    await tester.pumpAndSettle();
    expect(find.text('AB2C-DE3F-GH4J'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('transfer-my-code')));
    await tester.pumpAndSettle();
    expect(find.text('AB2C-DE3F-GH4J'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('transfer-input')), 'abc');
    await tester.tap(find.byKey(const ValueKey('transfer-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('12자리'), findsOneWidget);
    expect(calls.where((call) => call.contains('/polls/transfer')), isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey('transfer-input')),
      'ZZZZ-ZZZZ-ZZZZ',
    );
    await tester.tap(find.byKey(const ValueKey('transfer-submit')));
    await _settle(tester);
    expect(find.textContaining('찾지 못했어요'), findsOneWidget);

    final before = calls.where((call) => call.startsWith('POST /polls/me')).length;
    await tester.enterText(
      find.byKey(const ValueKey('transfer-input')),
      'qrst-uvwx-yz23',
    );
    await tester.tap(find.byKey(const ValueKey('transfer-submit')));
    await _settle(tester);
    expect(find.text('빗속의 루키 #1234 기록을 가져왔어요.'), findsOneWidget);
    // 가져온 기록으로 화면을 다시 채운다.
    expect(
      calls.where((call) => call.startsWith('POST /polls/me')).length,
      before + 1,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('기록이 없는 새 기기도 랭킹 화면에서 예전 기록을 가져올 수 있다', (tester) async {
    _tall(tester);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: PredictionLeaderboardScreen(repository: _repository(<String>[])),
      ),
    );
    await _settle(tester);
    expect(find.text('다른 기기의 기록 가져오기'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ranking-transfer')));
    await tester.pumpAndSettle();
    // 옮겨 줄 기록이 없으니 내 코드 칸은 없다.
    expect(find.byKey(const ValueKey('transfer-my-code')), findsNothing);
    expect(find.byKey(const ValueKey('transfer-input')), findsOneWidget);
  });
}

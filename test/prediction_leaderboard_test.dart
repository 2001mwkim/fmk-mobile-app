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

const _deviceId = '3f2b8c1e-9a4d-4c6b-8e2f-1a2b3c4d5e6f';
final _race = races.firstWhere((r) => !r.isCancelled);

Map<String, dynamic> _board() => {
  'season': 2026,
  'generatedAt': '2026-12-07T00:00:00Z',
  'participants': 1234,
  'scoredRaces': [_race.id],
  'top': [
    {'rank': 1, 'nickname': '침착한 에이펙스 #0007', 'points': 412, 'hits': 9},
    {'rank': 2, 'nickname': '과감한 언더컷 #4821', 'points': 231, 'hits': 5},
  ],
};

Map<String, dynamic> _me({int? rank = 2}) => {
  'ok': true,
  'season': 2026,
  'nickname': '과감한 언더컷 #4821',
  'claimCode': 'K7QM-2XHD',
  'rank': rank,
  'participants': 1234,
  'points': rank == null ? 0 : 231,
  'hits': rank == null ? 0 : 5,
  'scoredRaces': [_race.id],
  'races': [
    {
      'raceId': _race.id,
      'winner': {'pick': 'VER', 'points': rank == null ? null : 25},
      'pole': {'pick': 'NOR', 'points': rank == null ? null : 6},
    },
  ],
};

/// 마감·채점된 GP 의 집계(우승 VER, 예선 1위 PIA).
Map<String, dynamic> _scoredPoll() => {
  'raceId': _race.id,
  'winner': {'open': false, 'total': 10, 'counts': {'VER': 6, 'NOR': 4}},
  'pole': {'open': false, 'total': 10, 'counts': {'NOR': 7, 'PIA': 3}},
  'rating': {'open': false, 'total': 0, 'histogram': [0, 0, 0, 0, 0]},
  'result': {'winner': 'VER', 'pole': 'PIA'},
};

/// 경로별로 응답하고 호출을 기록하는 가짜 서버.
PollsRepository _repository(
  List<String> calls, {
  Map<String, dynamic>? me,
  bool boardFails = false,
}) => PollsRepository(
  baseUrl: 'https://live.example',
  client: MockClient((request) async {
    final path = request.url.path;
    calls.add('${request.method} $path');
    http.Response json(Object body) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    if (path == '/polls/leaderboard.json') {
      return boardFails ? http.Response('{}', 503) : json(_board());
    }
    if (path == '/polls/me') {
      expect(jsonDecode(request.body), {'deviceId': _deviceId});
      return json(me ?? _me());
    }
    return json(_scoredPoll());
  }),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'polls_device_id': _deviceId});
    PollsRepository.clearCache();
  });

  test('순위표·내 기록·정답을 읽는다', () {
    final board = PredictionLeaderboard.tryParse(jsonEncode(_board()))!;
    expect(board.participants, 1234);
    expect(board.top.first.nickname, '침착한 에이펙스 #0007');
    expect(PredictionLeaderboard.tryParse('{"error":"x"}'), isNull);

    final me = MyPrediction.tryParse(jsonEncode(_me()))!;
    expect(me.rank, 2);
    expect(me.topPercent, 1);
    expect(me.claimCode, 'K7QM-2XHD');
    expect(me.picksFor(_race.id)!.points, 31);
    expect(me.picksFor('nowhere'), isNull);
    // 채점 전: 순위 없음, 점수 null.
    final pending = MyPrediction.tryParse(jsonEncode(_me(rank: null)))!;
    expect(pending.rank, isNull);
    expect(pending.topPercent, isNull);
    expect(pending.races.single.winner!.scored, isFalse);
    expect(pending.races.single.anyScored, isFalse);

    final poll = RacePoll.tryParse(jsonEncode(_scoredPoll()))!;
    expect(poll.resultFor(PollKind.winner), 'VER');
    expect(poll.resultFor(PollKind.pole), 'PIA');
    expect(poll.resultFor(PollKind.rating), isNull);
  });

  test('투표한 적 없는 기기는 내 순위를 요청하지 않고, 응답은 캐시한다', () async {
    final calls = <String>[];
    final repository = _repository(calls);
    SharedPreferences.setMockInitialValues({});
    expect(await repository.fetchMe(onlyIfParticipant: true), isNull);
    expect(calls, isEmpty);

    SharedPreferences.setMockInitialValues({'polls_device_id': _deviceId});
    expect((await repository.fetchMe(onlyIfParticipant: true))!.rank, 2);
    await repository.fetchMe();
    await repository.fetchLeaderboard();
    await repository.fetchLeaderboard();
    expect(calls, ['POST /polls/me', 'GET /polls/leaderboard.json']);
  });

  testWidgets('투표 카드에 채점 결과와 내 순위를 보여주고 랭킹 화면으로 간다', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'polls_device_id': _deviceId,
      'poll_vote_${_race.id}_winner': 'VER',
      'poll_vote_${_race.id}_pole': 'NOR',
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
    await _settle(tester);

    // 우승은 적중(+25, 체크), 폴은 2위(+6, 체크 없음).
    expect(find.text('+25'), findsOneWidget);
    expect(find.text('+6'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.text('2위 · 상위 1%'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('poll-ranking-link')));
    await _settle(tester);
    await _settle(tester);
    expect(find.text('2026 시즌 팬 예측'), findsOneWidget);
    expect(find.byKey(const ValueKey('ranking-my-rank')), findsOneWidget);
    expect(find.text('/ 1,234명 · 상위 1%'), findsOneWidget);
    expect(find.text('1,234명 참여'), findsOneWidget);
    expect(find.text('침착한 에이펙스 #0007'), findsOneWidget);
    // 순위표의 내 줄에 '나' 표시.
    expect(find.byKey(const ValueKey('ranking-me-tag')), findsOneWidget);
    expect(find.text(_race.nameKo), findsOneWidget);
    expect(find.text('폴 노리스 +6 · 우승 베르스타펜 +25'), findsOneWidget);
    // 카드에서 이미 받은 내 순위는 다시 요청하지 않는다(5분 캐시).
    expect(calls.where((c) => c == 'POST /polls/me'), hasLength(1));

    // 인증 코드는 눌러야 보인다.
    expect(find.text('K7QM-2XHD'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('ranking-claim-code')));
    await tester.pumpAndSettle();
    expect(find.text('K7QM-2XHD'), findsOneWidget);
  });

  testWidgets('투표 전 기기는 참여 안내를, 서버 실패는 다시 시도를 보여준다', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PredictionLeaderboardScreen(repository: _repository(calls)),
      ),
    );
    await _settle(tester);
    expect(find.textContaining('우승·폴을 예측하면'), findsOneWidget);
    expect(find.byKey(const ValueKey('ranking-claim-code')), findsNothing);
    expect(calls, ['GET /polls/leaderboard.json']);

    PollsRepository.clearCache();
    await tester.pumpWidget(
      MaterialApp(
        home: PredictionLeaderboardScreen(
          key: const ValueKey('failed'),
          repository: _repository(calls, boardFails: true),
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('랭킹을 불러오지 못했어요.'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
  });
}

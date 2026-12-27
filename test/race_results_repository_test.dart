import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/data/race_results.dart';
import 'package:fmk_app/data/races.dart';
import 'package:fmk_app/models/race.dart';
import 'package:fmk_app/models/race_session.dart';
import 'package:fmk_app/screens/race_detail_screen.dart';
import 'package:fmk_app/services/race_results_repository.dart';
import 'package:fmk_app/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('막 끝난 그랑프리만 결과를 짧은 수명으로 다시 묻는다', () {
    final race = getRaceById('australia-2027')!;
    final end = getSessionEndDate(
      race,
      race.sessions.firstWhere((s) => s.id == 'race'),
    );
    expect(
      awaitingRaceResult(race, end.subtract(const Duration(hours: 1))),
      isFalse,
    );
    expect(
      awaitingRaceResult(race, end.add(const Duration(minutes: 5))),
      isTrue,
    );
    expect(awaitingRaceResult(race, end.add(const Duration(days: 2))), isTrue);
    expect(awaitingRaceResult(race, end.add(const Duration(days: 4))), isFalse);
    expect(awaitingRaceResult(null), isFalse);
  });

  Map<String, dynamic> resultRow(int position, String driverKo, num points) => {
    'position': position,
    'positionLabel': '$position',
    'driverNumber': position,
    'driverCode': 'D$position',
    'driverKo': driverKo,
    'driverEn': 'Driver $position',
    'teamKo': '팀$position',
    'teamEn': 'Team $position',
    'points': points,
    'time': position == 1 ? '1:27:11.335' : null,
    'gap': position == 1 ? null : '+$position.0',
    'timeOrStatus': position == 1 ? '1:27:11.335' : '+$position.0',
  };

  Map<String, dynamic> validBody(String raceId, {String status = 'official'}) =>
      {
        'generatedAt': '2026-07-10T04:00:00.000Z',
        'season': 2026,
        'f1dbTag': 'v2026.9.1',
        'races': [
          {
            'raceId': raceId,
            'round': 9,
            'grandPrixName': 'British Grand Prix',
            'raceName': 'FORMULA 1 BRITISH GRAND PRIX 2026',
            'status': status,
            'results': [
              resultRow(1, '샤를 르클레르', 25),
              for (var i = 2; i <= 12; i++) resultRow(i, '드라이버$i', 30 - i),
            ],
          },
        ],
      };

  http.Response jsonResponse(Object data) => http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  test('정상 응답을 파싱하고 /api/race-results?season&raceId 를 호출한다', () async {
    late Uri requested;
    final client = MockClient((request) async {
      requested = request.url;
      return jsonResponse(validBody('great-britain-2026'));
    });

    final data = await HttpRaceResultsRepository(
      baseUrl: 'https://api.example.com',
      client: client,
    ).fetchResult(raceId: 'great-britain-2026');

    expect(requested.path, '/api/race-results');
    expect(requested.queryParameters['season'], '2026');
    expect(requested.queryParameters['raceId'], 'great-britain-2026');
    expect(data, isNotNull);
    expect(data!.isOfficial, isTrue);
    expect(data.entries.length, 12);
    expect(data.entries.first.driverKo, '샤를 르클레르');
    expect(data.entries.first.time, '1:27:11.335');
  });

  test('잠정 결과 status / 깨진 행 skip / 불완전 응답(10행 미만) 거부', () {
    // provisional 상태 전달
    final provisional = parseRaceResultJson(
      jsonEncode(validBody('gb', status: 'provisional')),
      raceId: 'gb',
    );
    expect(provisional!.isOfficial, isFalse);

    // 깨진 행이 섞여도 나머지로 파싱
    final body = validBody('gb');
    ((body['races'] as List).first['results'] as List).add({'position': 'bad'});
    final ok = parseRaceResultJson(jsonEncode(body), raceId: 'gb');
    expect(ok!.entries.length, 12);

    // 10행 미만 → 불완전 응답으로 null
    final tooFew = validBody('gb');
    (tooFew['races'] as List).first['results'] = [resultRow(1, '한 명', 25)];
    expect(parseRaceResultJson(jsonEncode(tooFew), raceId: 'gb'), isNull);

    // 요청한 raceId 가 응답에 없으면 null (미개최 라운드)
    expect(
      parseRaceResultJson(jsonEncode(validBody('other-race')), raceId: 'gb'),
      isNull,
    );
  });

  test('네트워크 실패/HTTP 오류/비정상 JSON 이면 null (크래시 없음)', () async {
    Future<RaceResultData?> fetchWith(MockClient client) =>
        HttpRaceResultsRepository(
          baseUrl: 'https://api.example.com',
          client: client,
        ).fetchResult(raceId: 'gb');

    expect(
      await fetchWith(
        MockClient((_) async => throw http.ClientException('down')),
      ),
      isNull,
    );
    expect(
      await fetchWith(MockClient((_) async => http.Response('oops', 500))),
      isNull,
    );
    expect(
      await fetchWith(MockClient((_) async => http.Response('not json', 200))),
      isNull,
    );
  });

  test('가장 최근 레이스의 마지막 세션 결과를 선택한다', () {
    final body = validBody('great-britain-2026');
    final race = (body['races'] as List).first as Map<String, dynamic>;
    race['sessions'] = [
      {'sessionType': 'FP1', 'status': 'official', 'results': race['results']},
      {
        'sessionType': 'QUALIFYING',
        'status': 'official',
        'results': race['results'],
      },
    ];

    final latest = parseLatestRaceResultJson(jsonEncode(body));
    expect(latest, isNotNull);
    expect(latest!.raceId, 'great-britain-2026');
    expect(latest.sessionType, 'QUALIFYING');
  });

  test('로슨은 네덜란드 GP만 레드불, 그 외 결과는 레이싱 불스로 보정한다', () {
    Map<String, dynamic> lawsonBody(String raceId) {
      final body = validBody(raceId);
      final row =
          ((body['races'] as List).first['results'] as List)[5]
              as Map<String, dynamic>;
      row
        ..['driverKo'] = '리암 로슨'
        ..['driverEn'] = 'Liam Lawson'
        ..['teamKo'] = '레드불 레이싱'
        ..['teamEn'] = 'Red Bull Racing';
      return body;
    }

    final otherRace = parseRaceResultJson(
      jsonEncode(lawsonBody('italy-2026')),
      raceId: 'italy-2026',
    )!;
    final otherLawson = otherRace.entries.singleWhere(
      (row) => row.driverKo == '리암 로슨',
    );
    expect(otherLawson.teamKo, '레이싱 불스');
    expect(otherLawson.teamEn, 'Racing Bulls');

    final dutchBody = lawsonBody('netherlands-2026');
    final dutchRow =
        ((dutchBody['races'] as List).first['results'] as List)[5]
            as Map<String, dynamic>;
    dutchRow
      ..['teamKo'] = '레이싱 불스'
      ..['teamEn'] = 'Racing Bulls';
    final dutchRace = parseRaceResultJson(
      jsonEncode(dutchBody),
      raceId: 'netherlands-2026',
    )!;
    final dutchLawson = dutchRace.entries.singleWhere(
      (row) => row.driverKo == '리암 로슨',
    );
    expect(dutchLawson.teamKo, '레드불 레이싱');
    expect(dutchLawson.teamEn, 'Red Bull Racing');
  });

  test('시즌 전체 결과를 파싱하고 스프린트 포인트를 순위 흐름에 합산한다', () {
    final body = validBody('china-2026');
    final race = (body['races'] as List).first as Map<String, dynamic>;
    race['sessions'] = [
      {
        'sessionType': 'SPRINT',
        'status': 'official',
        'results': [
          resultRow(1, '샤를 르클레르', 8),
          for (var i = 2; i <= 12; i++) resultRow(i, '드라이버$i', 0),
        ],
      },
      {'sessionType': 'RACE', 'status': 'official', 'results': race['results']},
    ];

    final season = parseSeasonRaceResultsJson(jsonEncode(body));

    expect(season, isNotNull);
    expect(season!.raceResultsByRaceId['china-2026']!.first.points, 25);
    expect(season.championshipResultsByRaceId['china-2026']!.first.points, 33);
  });

  // ---- 상세 화면 위젯 테스트 ----

  // 종료됐지만 번들 정적 결과가 없는 레이스("준비 중"으로 보이는 케이스).
  // 2026 전 경기 결과를 번들에 채운 뒤로는 일정 데이터에 그런 레이스가 없어서
  // (다음 시즌 초반에 다시 생긴다) 테스트용 레이스를 직접 만든다.
  Race endedRaceWithoutStaticResults() {
    const race = Race(
      id: 'test-ended-without-results',
      round: 99,
      nameKo: '테스트 그랑프리',
      nameEn: 'Test Grand Prix',
      countryKo: '영국',
      cityKo: '실버스톤',
      circuitKo: '실버스톤 서킷',
      startDate: '2026-03-06',
      endDate: '2026-03-08',
      hasSprint: false,
      status: RaceStatus.ended,
      sessions: [
        RaceSession(
          id: 'qualifying',
          label: '퀄리파잉',
          fullLabel: '퀄리파잉',
          date: '3.7 토',
          time: '23:00',
          fullDateTime: '3월 7일 토요일 23:00',
        ),
        RaceSession(
          id: 'race',
          label: '레이스',
          fullLabel: '레이스',
          date: '3.8 일',
          time: '23:00',
          fullDateTime: '3월 8일 일요일 23:00',
        ),
      ],
    );
    expect(getRaceResults(race.id), isNull);
    expect(getRaceStatus(race), RaceStatus.ended);
    return race;
  }

  Future<void> pumpDetail(
    WidgetTester tester,
    Race race,
    RaceResultsRepository repository,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: RaceDetailScreen(race: race, resultsRepository: repository),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('서버 결과가 오면 준비 중 카드 대신 순위와 공식 결과 라벨을 표시한다', (tester) async {
    final race = endedRaceWithoutStaticResults();
    final data = parseRaceResultJson(
      jsonEncode(validBody(race.id)),
      raceId: race.id,
    );

    await pumpDetail(tester, race, _FakeRaceResultsRepository(data));

    expect(find.text('결과 데이터 준비 중'), findsNothing);
    expect(find.text('샤를 르클레르'), findsOneWidget); // P1 (상단 3명 강조 영역)
    expect(find.text('공식 결과'), findsOneWidget);
    expect(find.text('4위 이하 순위 보기'), findsOneWidget); // 확장으로 전체 제공
  });

  testWidgets('결과가 없으면(null) 기존 준비 중 카드를 유지한다', (tester) async {
    final race = endedRaceWithoutStaticResults();

    await pumpDetail(tester, race, _FakeRaceResultsRepository(null));

    expect(find.text('결과 데이터 준비 중'), findsOneWidget);
    expect(find.text('공식 결과'), findsNothing);
  });

  testWidgets('저장소가 예외를 던져도 앱이 깨지지 않고 준비 중 카드를 유지한다', (tester) async {
    final race = endedRaceWithoutStaticResults();

    await pumpDetail(tester, race, _ThrowingRaceResultsRepository());

    expect(find.text('결과 데이터 준비 중'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('세션별 결과 파싱: sessions 순서 유지 + 구버전(sessions 없음) 폴백', () {
    // sessions 배열이 있으면 주말 순서대로 전부 파싱한다.
    final body = validBody('gb');
    final race = (body['races'] as List).first as Map<String, dynamic>;
    race['sessions'] = [
      {'sessionType': 'FP1', 'status': 'official', 'results': race['results']},
      {
        'sessionType': 'QUALIFYING',
        'status': 'official',
        'results': race['results'],
      },
      {'sessionType': 'RACE', 'status': 'official', 'results': race['results']},
    ];
    final sessions = parseRaceSessionResultsJson(
      jsonEncode(body),
      raceId: 'gb',
    );
    expect(sessions, isNotNull);
    expect(
      [for (final s in sessions!) s.sessionType],
      ['FP1', 'QUALIFYING', 'RACE'],
    );
    expect(sessions.first.data.entries.length, 12);

    // 구버전 응답(sessions 없음) → 레이스 1개짜리 목록으로 정규화.
    final legacy = parseRaceSessionResultsJson(
      jsonEncode(validBody('gb')),
      raceId: 'gb',
    );
    expect(legacy!.single.sessionType, 'RACE');
  });

  testWidgets('세션 탭으로 퀄리파잉 결과(행별 랩타임)를 볼 수 있다', (tester) async {
    final race = endedRaceWithoutStaticResults();
    final raceData = parseRaceResultJson(
      jsonEncode(validBody(race.id)),
      raceId: race.id,
    )!;
    // 퀄리 결과: 갭 없이 행별 랩타임만 있는 형태.
    final qualiBody = validBody(race.id);
    final qualiRows = ((qualiBody['races'] as List).first['results'] as List)
        .cast<Map<String, dynamic>>();
    for (final row in qualiRows) {
      row['time'] = '1:2${row['position']}.00${row['position']}';
      row['gap'] = null;
      row['points'] = 0;
    }
    final qualiData = parseRaceResultJson(
      jsonEncode(qualiBody),
      raceId: race.id,
    )!;

    await pumpDetail(
      tester,
      race,
      _FakeRaceResultsRepository(
        raceData,
        sessions: [
          SessionResultData(sessionType: 'QUALIFYING', data: qualiData),
          SessionResultData(sessionType: 'RACE', data: raceData),
        ],
      ),
    );

    // 기본 선택은 레이스(주말의 결론).
    expect(find.text('레이스 결과'), findsOneWidget);
    expect(find.text('퀄리파잉'), findsOneWidget); // 세션 탭 칩

    await tester.tap(find.text('퀄리파잉'));
    await tester.pumpAndSettle();

    expect(find.text('퀄리파잉 결과'), findsOneWidget);
    // 갭 기반이 아니라 행별 랩타임 표기 — 2위도 자기 기록이 보인다.
    expect(find.text('1:22.002'), findsOneWidget);
  });
}

class _FakeRaceResultsRepository implements RaceResultsRepository {
  _FakeRaceResultsRepository(this.data, {this.sessions});

  final RaceResultData? data;

  /// 지정하면 세션별 결과로 이 목록을 돌려준다(미지정 시 레이스 1개로 정규화).
  final List<SessionResultData>? sessions;

  @override
  Future<RaceResultData?> fetchResult({
    required String raceId,
    int? season,
  }) async => data;

  @override
  Future<List<SessionResultData>?> fetchSessionResults({
    required String raceId,
    int? season,
  }) async {
    if (sessions != null) return sessions;
    if (data == null) return null;
    return [SessionResultData(sessionType: 'RACE', data: data!)];
  }

  @override
  Future<LatestRaceResult?> fetchLatest({int? season}) async => null;

  @override
  Future<SeasonRaceResults?> fetchSeasonResults({int? season}) async =>
      null;
}

class _ThrowingRaceResultsRepository implements RaceResultsRepository {
  @override
  Future<RaceResultData?> fetchResult({
    required String raceId,
    int? season,
  }) async => throw Exception('boom');

  @override
  Future<List<SessionResultData>?> fetchSessionResults({
    required String raceId,
    int? season,
  }) async => throw Exception('boom');

  @override
  Future<LatestRaceResult?> fetchLatest({int? season}) async =>
      throw Exception('boom');

  @override
  Future<SeasonRaceResults?> fetchSeasonResults({int? season}) async =>
      throw Exception('boom');
}

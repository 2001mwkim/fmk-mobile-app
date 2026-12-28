import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/models/race_result.dart';
import 'package:fmk_app/models/standing.dart';
import 'package:fmk_app/services/race_results_repository.dart';

Map<String, dynamic> _row(
  int position,
  String name, {
  Map<String, dynamic>? extra,
}) => {
  'position': position,
  'positionLabel': '$position',
  'driverKo': name,
  'driverEn': name,
  'teamKo': '맥라렌',
  'teamEn': 'McLaren',
  'points': position == 1 ? 25 : 0,
  'time': null,
  'gap': null,
  ...?extra,
};

String _body() {
  final rows = [
    _row(
      1,
      'A',
      extra: {'gridPosition': 4, 'gridLabel': '4', 'gridPenalty': '3'},
    ),
    _row(2, 'B', extra: {'gridPosition': null, 'gridLabel': 'PL'}),
    _row(
      3,
      'C',
      extra: {'gridPosition': 1, 'gridLabel': '1', 'gridPenalty': 'SFB'},
    ),
    for (var i = 4; i <= 12; i++) _row(i, 'D$i'),
  ];
  return jsonEncode({
    'season': 2026,
    'races': [
      {
        'raceId': 'monaco-2026',
        'round': 6,
        'status': 'official',
        'results': rows,
        'sessions': [
          {'sessionType': 'QUALIFYING', 'status': 'official', 'results': rows},
          {'sessionType': 'RACE', 'status': 'official', 'results': rows},
        ],
        'fastestLap': {
          'driverKo': 'B',
          'teamKo': '맥라렌',
          'time': '1:13.2',
          'lap': 71,
        },
        'driverOfTheDay': {
          'driverKo': 'A',
          'teamKo': '맥라렌',
          'percentage': 31.5,
        },
      },
    ],
    'circuitHistory': {
      'monaco-2027': {
        'racesHeld': 72,
        'winners': [
          {'year': 2026, 'driverKo': '키미 안토넬리', 'teamKo': '메르세데스'},
          {'year': 2025, 'driverKo': '랜도 노리스', 'teamKo': '맥라렌'},
        ],
        'mostWins': [
          {'driverKo': '아일톤 세나', 'count': 6},
        ],
        'lastPole': {'year': 2026, 'driverKo': '키미 안토넬리', 'teamKo': '메르세데스'},
      },
    },
  });
}

void main() {
  test('출발 그리드와 오르내린 자리 수를 읽는다', () {
    final sessions = parseRaceSessionResultsJson(
      _body(),
      raceId: 'monaco-2026',
    )!;
    final race = sessions.last.data.entries;
    expect(race[0].gridPosition, 4);
    expect(race[0].positionsGained, 3);
    expect(race[0].gridSummary, '그리드 4 ▲3 · 3칸 강등');
    // 피트레인 출발은 숫자가 없어 오르내림을 계산하지 않는다.
    expect(race[1].positionsGained, isNull);
    expect(race[1].gridSummary, '피트레인 출발');
    expect(race[2].gridSummary, '그리드 1 ▼2 · 최후미 강등');
    // 서버가 그리드를 주지 않은 줄(예전 응답)은 표시가 없다.
    expect(race[3].gridSummary, isNull);
  });

  test('패스티스트 랩·오늘의 드라이버는 레이스 세션에만 붙는다', () {
    final sessions = parseRaceSessionResultsJson(
      _body(),
      raceId: 'monaco-2026',
    )!;
    expect(sessions.first.sessionType, 'QUALIFYING');
    expect(sessions.first.data.fastestLap, isNull);
    final race = sessions.last.data;
    expect(race.fastestLap?.driverKo, 'B');
    expect(race.fastestLap?.lap, 71);
    expect(race.driverOfTheDay?.percentage, 31.5);
  });

  test('시즌 합산 표도 그리드를 잃지 않는다', () {
    final season = parseSeasonRaceResultsJson(_body())!;
    expect(
      season.championshipResultsByRaceId['monaco-2026']!.first.gridPosition,
      4,
    );
  });

  test('서킷 기록은 그랑프리 id 로 찾고, 예전 응답이면 null', () {
    final history = parseCircuitHistoryJson(_body(), raceId: 'monaco-2027')!;
    expect(history.racesHeld, 72);
    expect(history.winners.map((w) => w.year), [2026, 2025]);
    expect(history.mostWins.single, ('아일톤 세나', 6));
    expect(history.lastPole?.driverKo, '키미 안토넬리');
    expect(parseCircuitHistoryJson(_body(), raceId: 'bahrain-2027'), isNull);
    expect(
      parseCircuitHistoryJson('{"races":[]}', raceId: 'monaco-2027'),
      isNull,
    );
  });

  test('순위 줄의 통산 기록 — 없으면 null', () {
    final withCareer = DriverStanding.fromJson({
      'position': 1,
      'driverKo': '루이스 해밀턴',
      'points': 283,
      'career': {
        'starts': 403,
        'wins': 106,
        'podiums': 209,
        'poles': 105,
        'fastestLaps': 70,
      },
    })!;
    expect(withCareer.career?.wins, 106);
    expect(withCareer.career?.starts, 403);
    final without = DriverStanding.fromJson({
      'position': 1,
      'driverKo': 'A',
      'points': 1,
    })!;
    expect(without.career, isNull);
  });

  test('RaceResultEntry.copyWith 는 그리드를 유지한다', () {
    const entry = RaceResultEntry(
      position: 2,
      positionLabel: '2',
      driverKo: 'A',
      driverEn: 'A',
      teamKo: 'X',
      teamEn: 'X',
      points: 18,
      gridPosition: 7,
    );
    final copy = entry.copyWith(teamKo: 'Y', points: 26);
    expect(copy.teamKo, 'Y');
    expect(copy.points, 26);
    expect(copy.gridPosition, 7);
  });
}

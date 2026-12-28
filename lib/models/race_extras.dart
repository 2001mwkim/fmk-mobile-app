/// 레이스 결과에 딸려 오는 부가 기록(2026-12, 출처 F1DB).
///
/// 서버 `/race-results.json` 이 같은 응답에 실어 주므로 앱 요청은 늘지 않는다.
/// 예전 서버 응답에는 없으니 전부 "없으면 숨김"으로 다룬다.
library;

/// 패스티스트 랩·오늘의 드라이버 한 줄.
class RaceHighlight {
  const RaceHighlight({
    required this.driverKo,
    required this.teamKo,
    this.time,
    this.lap,
    this.percentage,
  });

  final String driverKo;
  final String teamKo;

  /// 패스티스트 랩 기록(예: '1:27.335').
  final String? time;
  final int? lap;

  /// 오늘의 드라이버 득표율(%).
  final num? percentage;

  static RaceHighlight? fromJson(Object? json) {
    if (json is! Map) return null;
    final driverKo = json['driverKo'];
    if (driverKo is! String || driverKo.isEmpty) return null;
    return RaceHighlight(
      driverKo: driverKo,
      teamKo: json['teamKo'] is String ? json['teamKo'] as String : '',
      time: json['time'] is String ? json['time'] as String : null,
      lap: json['lap'] is int ? json['lap'] as int : null,
      percentage: json['percentage'] is num ? json['percentage'] as num : null,
    );
  }
}

class CircuitPastWinner {
  const CircuitPastWinner({
    required this.year,
    required this.driverKo,
    required this.teamKo,
  });

  final int year;
  final String driverKo;
  final String teamKo;

  static CircuitPastWinner? fromJson(Object? json) {
    if (json is! Map) return null;
    final year = json['year'];
    final driverKo = json['driverKo'];
    if (year is! int || driverKo is! String || driverKo.isEmpty) return null;
    return CircuitPastWinner(
      year: year,
      driverKo: driverKo,
      teamKo: json['teamKo'] is String ? json['teamKo'] as String : '',
    );
  }
}

/// 한 서킷의 지난 기록(그 시즌 이전 대회만) — GP 상세 관전 가이드용.
class CircuitHistory {
  const CircuitHistory({
    required this.racesHeld,
    required this.winners,
    required this.mostWins,
    this.lastPole,
  });

  final int racesHeld;

  /// 최근 우승자(최신 연도 먼저, 최대 5).
  final List<CircuitPastWinner> winners;

  /// 최다 우승(공동이면 여럿) — (이름, 횟수).
  final List<(String, int)> mostWins;

  /// 가장 최근 대회의 폴 포지션.
  final CircuitPastWinner? lastPole;

  static CircuitHistory? fromJson(Object? json) {
    if (json is! Map || json['winners'] is! List) return null;
    final winners = [
      for (final raw in json['winners'] as List)
        ?CircuitPastWinner.fromJson(raw),
    ];
    if (winners.isEmpty) return null;
    return CircuitHistory(
      racesHeld: json['racesHeld'] is int
          ? json['racesHeld'] as int
          : winners.length,
      winners: winners,
      mostWins: [
        if (json['mostWins'] is List)
          for (final raw in json['mostWins'] as List)
            if (raw is Map && raw['driverKo'] is String && raw['count'] is int)
              (raw['driverKo'] as String, raw['count'] as int),
      ],
      lastPole: CircuitPastWinner.fromJson(json['lastPole']),
    );
  }
}

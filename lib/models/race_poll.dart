import 'dart:convert';

/// 투표 종류 — collector `scripts/polls.ts` 의 kind 와 같은 문자열.
enum PollKind {
  winner('winner'),
  pole('pole'),

  /// 포디움 세 명(1·2·3위 순, 서버 값은 "NOR,PIA,LEC") — 2027 시즌부터.
  podium('podium'),

  /// 스프린트 우승 — 스프린트 주말에만, 2027 시즌부터.
  sprint('sprint'),
  rating('rating');

  const PollKind(this.wire);
  final String wire;
}

/// 우승·폴 예측 집계.
class PickTally {
  const PickTally({
    required this.open,
    required this.total,
    required this.counts,
    this.closesAt,
  });

  final bool open;
  final DateTime? closesAt;
  final int total;

  /// TLA → 표 수(많은 순).
  final Map<String, int> counts;

  /// 득표율 상위 [limit]개 (TLA, 0~1).
  List<(String, double)> top(int limit) {
    if (total <= 0) return const [];
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final entry in entries.take(limit)) (entry.key, entry.value / total),
    ];
  }
}

/// 레이스 평점(1~5) 집계.
class RatingTally {
  const RatingTally({
    required this.open,
    required this.total,
    required this.histogram,
    this.average,
    this.opensAt,
    this.closesAt,
  });

  final bool open;
  final DateTime? opensAt;
  final DateTime? closesAt;
  final int total;
  final double? average;

  /// 인덱스 0 = 1점.
  final List<int> histogram;
}

/// collector `GET /polls.json?raceId=` 응답.
class RacePoll {
  const RacePoll({
    required this.raceId,
    required this.winner,
    required this.pole,
    required this.podium,
    required this.rating,
    this.sprint,
    this.resultWinner,
    this.resultPole,
    this.resultPodium,
    this.resultSprint,
  });

  final String raceId;
  final PickTally winner;
  final PickTally pole;

  /// 포디움 예측. counts 는 "그 드라이버를 세 명 안에 넣은 표 수", total 은 참여자 수.
  /// 구버전 서버 응답이면 닫힌 빈 집계가 된다(타일이 숨는다).
  final PickTally podium;

  /// 스프린트 우승 예측 — 스프린트 주말이 아니면 null.
  final PickTally? sprint;
  final RatingTally rating;

  /// 채점된 뒤에만 오는 정답 TLA(레이스 우승자 / 예선 1위). 결과 전이면 null.
  final String? resultWinner;
  final String? resultPole;

  /// 실제 포디움(1·2·3위 순).
  final List<String>? resultPodium;
  final String? resultSprint;

  /// [kind] 예측의 정답(내 표와 같은 꼴의 문자열). 평점은 정답이 없다.
  String? resultFor(PollKind kind) => switch (kind) {
    PollKind.winner => resultWinner,
    PollKind.pole => resultPole,
    PollKind.podium => resultPodium?.join(','),
    PollKind.sprint => resultSprint,
    PollKind.rating => null,
  };

  PickTally? tallyFor(PollKind kind) => switch (kind) {
    PollKind.winner => winner,
    PollKind.pole => pole,
    PollKind.podium => podium,
    PollKind.sprint => sprint,
    PollKind.rating => null,
  };

  static RacePoll? tryParse(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      final poll = decoded['poll'] is Map ? decoded['poll'] as Map : decoded;
      final raceId = poll['raceId'];
      if (raceId is! String) return null;
      return RacePoll(
        raceId: raceId,
        winner: _pick(poll['winner']),
        pole: _pick(poll['pole']),
        podium: _pick(poll['podium']),
        sprint: poll['sprint'] is Map ? _pick(poll['sprint']) : null,
        rating: _rating(poll['rating']),
        resultWinner: _resultCode(poll['result'], 'winner'),
        resultPole: _resultCode(poll['result'], 'pole'),
        resultPodium: _resultPodium(poll['result']),
        resultSprint: _resultCode(poll['result'], 'sprint'),
      );
    } catch (_) {
      return null;
    }
  }

  static String? _resultCode(dynamic raw, String key) {
    final value = raw is Map ? raw[key] : null;
    return value is String && value.isNotEmpty ? value : null;
  }

  static List<String>? _resultPodium(dynamic raw) {
    final value = raw is Map ? raw['podium'] : null;
    if (value is! List || value.length != 3) return null;
    final codes = [
      for (final code in value)
        if (code is String && code.isNotEmpty) code,
    ];
    return codes.length == 3 ? codes : null;
  }

  static PickTally _pick(dynamic raw) {
    final map = raw is Map ? raw : const {};
    final counts = <String, int>{};
    final rawCounts = map['counts'];
    if (rawCounts is Map) {
      for (final entry in rawCounts.entries) {
        if (entry.key is String && entry.value is num) {
          counts[entry.key as String] = (entry.value as num).toInt();
        }
      }
    }
    return PickTally(
      open: map['open'] == true,
      closesAt: _date(map['closesAt']),
      total: map['total'] is num ? (map['total'] as num).toInt() : 0,
      counts: counts,
    );
  }

  static RatingTally _rating(dynamic raw) {
    final map = raw is Map ? raw : const {};
    final histogram = [
      for (final value in (map['histogram'] is List ? map['histogram'] : []))
        value is num ? value.toInt() : 0,
    ];
    return RatingTally(
      open: map['open'] == true,
      opensAt: _date(map['opensAt']),
      closesAt: _date(map['closesAt']),
      total: map['total'] is num ? (map['total'] as num).toInt() : 0,
      average: map['average'] is num ? (map['average'] as num).toDouble() : null,
      histogram: histogram.length == 5 ? histogram : List.filled(5, 0),
    );
  }

  static DateTime? _date(dynamic value) =>
      value is String ? DateTime.tryParse(value) : null;
}

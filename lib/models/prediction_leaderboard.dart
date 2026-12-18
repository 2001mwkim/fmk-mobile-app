import 'dart:convert';

/// 예측 랭킹(2026-12) — collector `scripts/polls-leaderboard.ts` 응답 모델.
///
/// 우승·폴 예측을 F1DB 확정 결과로 채점한 시즌 순위다. 계정이 없어서 순위표에는
/// 서버가 기기 해시에서 만든 자동 닉네임만 나온다. 필드를 바꾸면 collector 쪽
/// `handleLeaderboard`/`handleMe` 와 함께 고칠 것(수동 복제 관계).

/// 순위표 한 줄.
class LeaderboardRow {
  const LeaderboardRow({
    required this.rank,
    required this.nickname,
    required this.points,
    required this.hits,
    this.streak = 0,
  });

  final int rank;
  final String nickname;
  final int points;

  /// 1위를 정확히 맞힌 횟수(동점 가르기).
  final int hits;

  /// 지금 이어지고 있는 연속 득점 GP 수(GP별 순위표에선 0).
  final int streak;
}

/// `GET /polls/leaderboard.json` — 상위 100명.
class PredictionLeaderboard {
  const PredictionLeaderboard({
    required this.season,
    required this.participants,
    required this.scoredRaces,
    required this.top,
    this.seasons = const [],
    this.raceId,
  });

  final int season;

  /// 순위표가 있는 시즌(오름차순). 둘 이상이면 화면에 시즌 전환이 생긴다.
  final List<int> seasons;

  /// GP 한 번만 놓고 매긴 순위표면 그 GP id.
  final String? raceId;

  /// 순위가 매겨진 사람 수.
  final int participants;

  /// 채점이 끝난 GP id(일정 순).
  final List<String> scoredRaces;
  final List<LeaderboardRow> top;

  static PredictionLeaderboard? tryParse(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map || decoded['season'] is! num) return null;
      final rows = <LeaderboardRow>[];
      for (final raw in decoded['top'] is List ? decoded['top'] as List : []) {
        if (raw is! Map) continue;
        final rank = raw['rank'];
        final nickname = raw['nickname'];
        if (rank is! num || nickname is! String) continue;
        rows.add(
          LeaderboardRow(
            rank: rank.toInt(),
            nickname: nickname,
            points: _int(raw['points']),
            hits: _int(raw['hits']),
            streak: _int(raw['streak']),
          ),
        );
      }
      return PredictionLeaderboard(
        season: (decoded['season'] as num).toInt(),
        seasons: _ints(decoded['seasons']),
        raceId: decoded['raceId'] is String ? decoded['raceId'] as String : null,
        participants: _int(decoded['participants']),
        scoredRaces: _strings(decoded['scoredRaces']),
        top: rows,
      );
    } catch (_) {
      return null;
    }
  }
}

/// 예측 하나의 채점 결과. [points] 가 null 이면 아직 결과를 기다리는 중.
class PickScore {
  const PickScore({required this.pick, this.points});

  /// 고른 드라이버 TLA. 포디움은 "NOR,PIA,LEC"(1·2·3위 순).
  final String pick;
  final int? points;

  List<String> get codes => pick.split(',');

  bool get scored => points != null;
}

/// 한 GP 에서 낸 예측.
class RacePicks {
  const RacePicks({
    required this.raceId,
    this.winner,
    this.pole,
    this.podium,
    this.sprint,
    this.rank,
  });

  final String raceId;
  final PickScore? winner;
  final PickScore? pole;
  final PickScore? podium;
  final PickScore? sprint;

  /// 이 GP 한 번만 놓고 매긴 내 순위(채점 전이면 null).
  final int? rank;

  List<PickScore?> get _all => [winner, pole, podium, sprint];

  /// 이 GP 에서 얻은 점수(채점 전 예측은 0 으로 센다).
  int get points => _all.fold(0, (sum, pick) => sum + (pick?.points ?? 0));
  bool get anyScored => _all.any((pick) => pick?.scored ?? false);
}

/// `POST /polls/me` — 이 기기의 순위·기록·인증 코드.
class MyPrediction {
  const MyPrediction({
    required this.season,
    required this.nickname,
    required this.claimCode,
    required this.participants,
    required this.points,
    required this.hits,
    required this.races,
    this.rank,
    this.streak = 0,
    this.bestStreak = 0,
    this.transferCode,
    this.seasons = const [],
  });

  final int season;
  final List<int> seasons;
  final String nickname;

  /// 연속 득점 GP 수(지금 / 시즌 최고).
  final int streak;
  final int bestStreak;

  /// 재설치·기기 변경 때 새 기기에 입력하는 코드. 인증 코드와 달리 남에게 주면
  /// 그 사람이 내 기록으로 투표할 수 있다 — 눌러야 보이게 한다. 구버전 서버면 null.
  final String? transferCode;

  /// 경품 이벤트 본인 확인용 코드. 이 기기만 받을 수 있고, 닉네임과 함께 운영자에게
  /// 보내면 서버가 대조한다 — 화면에 기본으로 드러내지 않는다(캡처 유출 방지).
  final String claimCode;

  /// 채점된 예측이 아직 없으면 null.
  final int? rank;
  final int participants;
  final int points;
  final int hits;
  final List<RacePicks> races;

  /// 상위 몇 %인지(1~100). 순위가 없으면 null.
  int? get topPercent {
    final rank = this.rank;
    if (rank == null || participants <= 0) return null;
    return (rank * 100 / participants).ceil().clamp(1, 100);
  }

  RacePicks? picksFor(String raceId) {
    for (final race in races) {
      if (race.raceId == raceId) return race;
    }
    return null;
  }

  static MyPrediction? tryParse(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      final nickname = decoded['nickname'];
      final claimCode = decoded['claimCode'];
      if (decoded['season'] is! num ||
          nickname is! String ||
          claimCode is! String) {
        return null;
      }
      final races = <RacePicks>[];
      for (final raw
          in decoded['races'] is List ? decoded['races'] as List : []) {
        if (raw is! Map || raw['raceId'] is! String) continue;
        races.add(
          RacePicks(
            raceId: raw['raceId'] as String,
            winner: _pick(raw['winner']),
            pole: _pick(raw['pole']),
            podium: _pick(raw['podium']),
            sprint: _pick(raw['sprint']),
            rank: raw['rank'] is num ? (raw['rank'] as num).toInt() : null,
          ),
        );
      }
      return MyPrediction(
        season: (decoded['season'] as num).toInt(),
        nickname: nickname,
        claimCode: claimCode,
        rank: decoded['rank'] is num ? (decoded['rank'] as num).toInt() : null,
        participants: _int(decoded['participants']),
        points: _int(decoded['points']),
        hits: _int(decoded['hits']),
        streak: _int(decoded['streak']),
        bestStreak: _int(decoded['bestStreak']),
        transferCode: decoded['transferCode'] is String
            ? decoded['transferCode'] as String
            : null,
        seasons: _ints(decoded['seasons']),
        races: races,
      );
    } catch (_) {
      return null;
    }
  }

  static PickScore? _pick(dynamic raw) {
    if (raw is! Map || raw['pick'] is! String) return null;
    final points = raw['points'];
    return PickScore(
      pick: raw['pick'] as String,
      points: points is num ? points.toInt() : null,
    );
  }
}

int _int(dynamic value) => value is num ? value.toInt() : 0;

List<int> _ints(dynamic value) => [
  for (final item in value is List ? value : const [])
    if (item is num) item.toInt(),
];

List<String> _strings(dynamic value) => [
  for (final item in value is List ? value : const [])
    if (item is String) item,
];

import '../data/races.dart';
import '../data/season.dart';
import '../models/race.dart';
import '../models/race_result.dart';
import '../models/standing.dart';
import '../services/race_results_repository.dart';

/// 시즌 리캡 계산(2026-12) — MY DRIVER / MY TEAM 의 한 시즌을 카드 몇 장으로 정리한다.
///
/// 새 서버 작업 없이 이미 받는 데이터만 쓴다: `/race-results.json`(레이스·퀄리파잉·
/// 스프린트 포인트 합산)과 챔피언십 순위. 전부 순수 함수라 화면 없이 테스트한다.
///
/// 용어 주의: 서버가 실제 출발 그리드(페널티 반영)를 주면 그것으로 "그리드 n번 →
/// 레이스 m위"를 쓰고(2026-12~), 없으면(예전 응답·번들 결과) 퀄리파잉 결과로 대신해
/// "퀄리파잉 n위 → 레이스 m위"로 표기한다 — 둘을 섞어 '출발 순위'라고 부르지 않는다.

/// 한 그랑프리에서의 성적 한 줄.
class RecapRaceLine {
  const RecapRaceLine({
    required this.raceId,
    required this.nameKo,
    required this.finish,
    required this.classified,
    this.qualifying,
    this.grid,
    this.points = 0,
  });

  final String raceId;
  final String nameKo;

  /// 레이스 결과 순위(완주하지 못했어도 서버가 매긴 순서가 온다).
  final int finish;

  /// 완주(분류)했는지. false 면 DNF/DSQ/DNS 등.
  final bool classified;

  /// 퀄리파잉 순위. 퀄리 데이터가 없으면 null.
  final int? qualifying;

  /// 그 주말에 번 포인트(스프린트 포함).
  final num points;

  /// 실제 출발 그리드(페널티 반영). 서버가 주지 않으면 null.
  final int? grid;

  /// 비교 기준 순위 — 실제 그리드가 있으면 그것, 없으면 퀄리파잉.
  int? get start => grid ?? qualifying;

  /// [start] 가 실제 그리드인지(화면 라벨 '그리드' / '퀄리파잉' 선택용).
  bool get startIsGrid => grid != null;

  /// 출발(그리드, 없으면 퀄리파잉) 대비 올라간 자리 수(완주한 경우만). 내려갔으면 음수.
  int? get gained => classified && start != null ? start! - finish : null;
}

/// 팀메이트 맞대결 전적.
class RecapHeadToHead {
  const RecapHeadToHead({
    required this.teammateKo,
    required this.raceWins,
    required this.raceLosses,
    required this.qualifyingWins,
    required this.qualifyingLosses,
  });

  final String teammateKo;
  final int raceWins;
  final int raceLosses;
  final int qualifyingWins;
  final int qualifyingLosses;

  bool get hasQualifying => qualifyingWins + qualifyingLosses > 0;
}

/// 리캡 마지막에 붙는 "팬 유형". 드라이버의 시즌 성격에서 뽑는다.
class RecapArchetype {
  const RecapArchetype({required this.title, required this.description});

  final String title;
  final String description;
}

class DriverRecap {
  const DriverRecap({
    required this.driverKo,
    required this.driverEn,
    required this.teamKo,
    required this.position,
    required this.points,
    required this.races,
    required this.wins,
    required this.podiums,
    required this.poles,
    required this.pointsFinishes,
    required this.retirements,
    required this.bestFinish,
    required this.bestComeback,
    required this.cumulativePoints,
    required this.headToHead,
    required this.archetype,
    this.lines = const [],
  });

  /// 출전한 레이스별 성적(시즌 순서) — "시즌 한눈에" 성적표의 원본.
  final List<RecapRaceLine> lines;

  final String driverKo;
  final String driverEn;
  final String teamKo;

  /// 챔피언십 순위. 순위 데이터에 없으면 null.
  final int? position;
  final num points;

  /// 출전한 레이스 수.
  final int races;
  final int wins;
  final int podiums;
  final int poles;
  final int pointsFinishes;
  final int retirements;

  /// 가장 높은 순위로 끝낸 레이스(동률이면 먼저 열린 그랑프리).
  final RecapRaceLine? bestFinish;

  /// 퀄리파잉보다 가장 많이 올라간 레이스. 2자리 이상 올라간 적이 없으면 null.
  final RecapRaceLine? bestComeback;

  /// 라운드별 누적 포인트(스프린트 포함). 길이 = 치른 그랑프리 수.
  final List<num> cumulativePoints;
  final RecapHeadToHead? headToHead;
  final RecapArchetype archetype;
}

class TeamRecapDriver {
  const TeamRecapDriver({required this.driverKo, required this.points});

  final String driverKo;
  final num points;
}

class TeamRecap {
  const TeamRecap({
    required this.teamKo,
    required this.position,
    required this.points,
    required this.wins,
    required this.podiums,
    required this.doublePodiums,
    required this.doublePointsFinishes,
    required this.drivers,
    required this.bestWeekend,
    required this.bestWeekendPoints,
  });

  final String teamKo;
  final int? position;
  final num points;
  final int wins;
  final int podiums;

  /// 두 차가 모두 포디움에 오른 레이스 수.
  final int doublePodiums;

  /// 두 차가 모두 포인트를 딴 레이스 수.
  final int doublePointsFinishes;

  /// 포인트 많은 순. 대체 출전 드라이버가 있으면 3명 이상일 수 있다.
  final List<TeamRecapDriver> drivers;

  /// 팀 포인트를 가장 많이 번 그랑프리 이름.
  final String? bestWeekend;
  final num bestWeekendPoints;
}

class SeasonRecap {
  const SeasonRecap({
    required this.season,
    required this.completedRounds,
    required this.totalRounds,
    this.driver,
    this.team,
  });

  final int season;
  final int completedRounds;
  final int totalRounds;
  final DriverRecap? driver;
  final TeamRecap? team;

  /// 마지막 그랑프리 결과까지 들어왔는지. false 면 "n라운드까지"로 표기한다.
  bool get isFinal => completedRounds >= totalRounds;
  bool get isEmpty => driver == null && team == null;
}

bool _isClassified(RaceResultEntry entry) =>
    int.tryParse(entry.positionLabel.trim()) != null;

/// 시즌 순서대로 정렬한, 결과가 있는 그랑프리 id 목록.
List<String> _completedRaceIds(SeasonRaceResults results) {
  final ids = results.raceResultsByRaceId.keys.toList();
  int order(String id) => getRaceById(id)?.round ?? 999;
  ids.sort((a, b) => order(a).compareTo(order(b)));
  return ids;
}

String _raceName(String raceId) => getRaceById(raceId)?.nameKo ?? raceId;

RaceResultEntry? _find(List<RaceResultEntry>? rows, String driverKo) {
  if (rows == null) return null;
  for (final row in rows) {
    if (row.driverKo == driverKo) return row;
  }
  return null;
}

/// 리캡을 계산한다. [driverKo]/[teamKo] 가 null 이거나 그 시즌에 기록이 없으면
/// 해당 쪽은 null.
SeasonRecap buildSeasonRecap({
  required SeasonRaceResults results,
  required List<DriverStanding> driverStandings,
  required List<ConstructorStanding> constructorStandings,
  String? driverKo,
  String? teamKo,
  int season = kRecapSeason,
}) {
  final raceIds = _completedRaceIds(results);
  final totalRounds = racesOfSeason(
    season,
  ).where((race) => !race.isCancelled).length;
  return SeasonRecap(
    season: season,
    completedRounds: raceIds.length,
    totalRounds: totalRounds < raceIds.length ? raceIds.length : totalRounds,
    driver: driverKo == null
        ? null
        : _buildDriverRecap(results, raceIds, driverStandings, driverKo),
    team: teamKo == null
        ? null
        : _buildTeamRecap(results, raceIds, constructorStandings, teamKo),
  );
}

DriverRecap? _buildDriverRecap(
  SeasonRaceResults results,
  List<String> raceIds,
  List<DriverStanding> standings,
  String driverKo,
) {
  final lines = <RecapRaceLine>[];
  final cumulative = <num>[];
  final teammateRaces = <String, int>{};
  num total = 0;
  var wins = 0, podiums = 0, poles = 0, pointsFinishes = 0, retirements = 0;
  String teamKo = '';
  String driverEn = '';

  for (final raceId in raceIds) {
    final raceRows = results.raceResultsByRaceId[raceId];
    final qualiRows = results.qualifyingResultsByRaceId[raceId];
    final race = _find(raceRows, driverKo);
    final quali = _find(qualiRows, driverKo);
    // 스프린트 포인트까지 합친 표에서 포인트를 읽는다(없으면 레이스 표).
    final scored =
        _find(results.championshipResultsByRaceId[raceId], driverKo) ?? race;
    total += scored?.points ?? 0;
    cumulative.add(total);

    if (quali != null && quali.position == 1) poles++;
    if (race == null) continue;

    teamKo = race.teamKo;
    if (race.driverEn.isNotEmpty) driverEn = race.driverEn;
    final classified = _isClassified(race);
    lines.add(
      RecapRaceLine(
        raceId: raceId,
        nameKo: _raceName(raceId),
        finish: race.position,
        classified: classified,
        qualifying: quali?.position,
        grid: race.gridPosition,
        points: scored?.points ?? 0,
      ),
    );
    if (classified) {
      if (race.position == 1) wins++;
      if (race.position <= 3) podiums++;
    } else {
      retirements++;
    }
    if (race.points > 0) pointsFinishes++;
    for (final other in raceRows!) {
      if (other.teamKo == race.teamKo && other.driverKo != driverKo) {
        teammateRaces[other.driverKo] =
            (teammateRaces[other.driverKo] ?? 0) + 1;
      }
    }
  }
  if (lines.isEmpty) return null;

  DriverStanding? standing;
  for (final row in standings) {
    if (row.driverKo == driverKo) standing = row;
  }

  RecapRaceLine? bestFinish;
  RecapRaceLine? bestComeback;
  for (final line in lines) {
    if (!line.classified) continue;
    if (bestFinish == null || line.finish < bestFinish.finish) {
      bestFinish = line;
    }
    final gained = line.gained;
    if (gained != null &&
        gained >= 2 &&
        (bestComeback == null || gained > bestComeback.gained!)) {
      bestComeback = line;
    }
  }

  // 가장 많은 레이스를 함께 뛴 드라이버를 팀메이트로 본다(대체 출전 제외).
  String? teammate;
  var shared = 0;
  teammateRaces.forEach((name, count) {
    if (count > shared) {
      teammate = name;
      shared = count;
    }
  });

  final recap = DriverRecap(
    driverKo: driverKo,
    driverEn: standing?.driverEn.isNotEmpty == true
        ? standing!.driverEn
        : driverEn,
    teamKo: standing?.teamKo.isNotEmpty == true ? standing!.teamKo : teamKo,
    position: standing?.position,
    // 순위표가 있으면 공식 포인트를 쓴다(페널티·보정 반영). 없으면 합산값.
    points: standing?.points ?? total,
    races: lines.length,
    wins: wins,
    podiums: podiums,
    poles: poles,
    pointsFinishes: pointsFinishes,
    retirements: retirements,
    bestFinish: bestFinish,
    bestComeback: bestComeback,
    cumulativePoints: cumulative,
    headToHead: teammate == null
        ? null
        : _headToHead(results, raceIds, driverKo, teammate!),
    archetype: const RecapArchetype(title: '', description: ''),
    lines: lines,
  );
  // 타이틀이 수학적으로 확정됐는지. 최종전 전에 1위라고 "챔피언"이라 부르면 틀린
  // 말이 될 수 있다 — 남은 라운드에서 딸 수 있는 최대 점수(레이스 25 + 스프린트 8)
  // 보다 2위와의 차이가 커야 확정으로 본다.
  final totalRounds = racesOfSeason(
    kRecapSeason,
  ).where((race) => !race.isCancelled).length;
  final remaining = totalRounds - raceIds.length;
  num? runnerUpPoints;
  for (final row in standings) {
    if (row.position == 2) runnerUpPoints = row.points;
  }
  final titleDecided =
      remaining <= 0 ||
      (standing != null &&
          runnerUpPoints != null &&
          standing.points - runnerUpPoints > remaining * 33);
  return _withArchetype(recap, lines, titleDecided: titleDecided);
}

RecapHeadToHead _headToHead(
  SeasonRaceResults results,
  List<String> raceIds,
  String driverKo,
  String teammateKo,
) {
  var raceWins = 0, raceLosses = 0, qualiWins = 0, qualiLosses = 0;
  for (final raceId in raceIds) {
    final mine = _find(results.raceResultsByRaceId[raceId], driverKo);
    final theirs = _find(results.raceResultsByRaceId[raceId], teammateKo);
    if (mine != null && theirs != null) {
      final mineOk = _isClassified(mine);
      final theirsOk = _isClassified(theirs);
      // 둘 다 완주하지 못한 레이스는 승부를 가리지 않는다.
      if (mineOk || theirsOk) {
        final ahead = mineOk && theirsOk
            ? mine.position < theirs.position
            : mineOk;
        ahead ? raceWins++ : raceLosses++;
      }
    }
    final mineQ = _find(results.qualifyingResultsByRaceId[raceId], driverKo);
    final theirsQ = _find(
      results.qualifyingResultsByRaceId[raceId],
      teammateKo,
    );
    if (mineQ != null && theirsQ != null) {
      mineQ.position < theirsQ.position ? qualiWins++ : qualiLosses++;
    }
  }
  return RecapHeadToHead(
    teammateKo: teammateKo,
    raceWins: raceWins,
    raceLosses: raceLosses,
    qualifyingWins: qualiWins,
    qualifyingLosses: qualiLosses,
  );
}

/// 팬 유형(18종). 위에서부터 처음 맞는 규칙을 쓴다 — 눈에 띄는 성과가 먼저다.
DriverRecap _withArchetype(
  DriverRecap r,
  List<RecapRaceLine> lines, {
  bool titleDecided = true,
}) {
  var gainedTotal = 0;
  var gainedCount = 0;
  for (final line in lines) {
    final gained = line.gained;
    if (gained != null) {
      gainedTotal += gained;
      gainedCount++;
    }
  }
  final averageGain = gainedCount == 0 ? 0.0 : gainedTotal / gainedCount;
  final pointsRate = r.races == 0 ? 0.0 : r.pointsFinishes / r.races;

  // 시즌 전반·후반 포인트(뒤로 갈수록 강해졌는지, 초반이 좋았는지).
  final rounds = r.cumulativePoints.length;
  final half = rounds ~/ 2;
  final num firstHalf = half == 0 ? 0 : r.cumulativePoints[half - 1];
  final num secondHalf = rounds == 0 ? 0 : r.cumulativePoints.last - firstHalf;
  final fourths = lines.where((l) => l.classified && l.finish == 4).length;
  final h2h = r.headToHead;
  final duels = h2h == null ? 0 : h2h.raceWins + h2h.raceLosses;
  final duelRate = duels == 0 ? 0.5 : h2h!.raceWins / duels;
  final comeback = r.bestComeback;

  // 위에서부터 처음 맞는 규칙을 쓴다. 드문 일·눈에 띄는 성과가 먼저, 평범한 설명이
  // 나중이다(2026-12 에 8종 → 18종으로 늘렸다 — 드라이버 22명이 서너 유형에 몰리면
  // 공유했을 때 다 같은 카드가 된다).
  final RecapArchetype archetype;
  if (r.position == 1 && !titleDecided) {
    archetype = const RecapArchetype(
      title: '선두의 팬',
      description: '챔피언십 선두로 시즌 막바지를 달리고 있어요. 마지막 체커기까지 함께해요.',
    );
  } else if (r.position == 1) {
    archetype = const RecapArchetype(
      title: '챔피언의 팬',
      description: '시즌 내내 믿은 보람이 있었어요. 올해의 주인공을 응원했네요.',
    );
  } else if (r.position == 2) {
    archetype = const RecapArchetype(
      title: '끝까지 계산기를 든 팬',
      description: '챔피언십 2위. 마지막까지 포인트 차이를 세어 보는 시즌이에요.',
    );
  } else if (r.wins >= 3) {
    archetype = RecapArchetype(
      title: '승리를 아는 팬',
      description: '올해만 ${r.wins}번 우승했어요. 일요일이 즐거운 시즌이었어요.',
    );
  } else if (r.wins >= 1) {
    archetype = RecapArchetype(
      title: '그날을 기억하는 팬',
      description: r.wins == 1 && r.bestFinish != null
          ? '올해 단 한 번의 우승, ${r.bestFinish!.nameKo}. 그날의 체커기를 잊지 못할 거예요.'
          : '올해 ${r.wins}번 정상에 섰어요. 그 순간들을 함께했네요.',
    );
  } else if (r.poles >= 3) {
    archetype = RecapArchetype(
      title: '토요일의 팬',
      description: '폴 포지션 ${r.poles}번. 한 바퀴의 속도만큼은 누구에게도 밀리지 않았어요.',
    );
    // 8계단 기준이면 뒤쪽 그리드 드라이버 대부분이 걸린다(2026 실데이터 22명 중 9명)
    // — 12계단으로 올려 정말 드문 레이스만 남긴다.
  } else if (comeback != null && comeback.gained! >= 12) {
    archetype = RecapArchetype(
      title: '대역전의 목격자',
      description:
          '${comeback.nameKo}에서 ${comeback.gained}계단을 끌어올렸어요. 그 레이스를 본 사람이에요.',
    );
  } else if (r.podiums >= 4) {
    archetype = RecapArchetype(
      title: '샴페인 단골',
      description: '포디움에 ${r.podiums}번 올랐어요. 시상식을 자주 지켜본 시즌이에요.',
    );
  } else if (duels >= 8 && duelRate >= 0.7) {
    archetype = RecapArchetype(
      title: '에이스의 팬',
      description:
          '팀메이트를 ${h2h!.raceWins}대 ${h2h.raceLosses}로 앞섰어요. 팀의 기둥을 응원했네요.',
    );
  } else if (averageGain >= 1.5 && gainedCount >= 5) {
    archetype = const RecapArchetype(
      title: '역전극 애호가',
      description: '일요일마다 순위를 끌어올렸어요. 스타트 신호가 꺼지면 더 재미있어지는 드라이버예요.',
    );
  } else if (rounds >= 8 && secondHalf >= 20 && secondHalf >= firstHalf * 1.8) {
    archetype = const RecapArchetype(
      title: '후반전의 팬',
      description: '시즌 후반에 포인트를 몰아 땄어요. 뒤로 갈수록 강해진 드라이버예요.',
    );
  } else if (rounds >= 8 && firstHalf >= 20 && firstHalf >= secondHalf * 1.8) {
    archetype = const RecapArchetype(
      title: '봄을 기억하는 팬',
      description: '시즌 초반이 눈부셨어요. 그때의 기세를 아직 기억하고 있죠.',
    );
  } else if (fourths >= 3) {
    archetype = RecapArchetype(
      title: '한 끗 차이 수집가',
      description: '4위만 $fourths번. 포디움 바로 아래에서 여러 번 아쉬움을 삼켰어요.',
    );
  } else if (pointsRate >= 0.65) {
    archetype = const RecapArchetype(
      title: '꾸준함을 믿는 팬',
      description: '화려하진 않아도 매 경기 포인트를 챙겼어요. 믿고 보는 드라이버예요.',
    );
  } else if (r.retirements >= 5) {
    archetype = RecapArchetype(
      title: '의리의 팬',
      description: '리타이어만 ${r.retirements}번. 쉽지 않은 시즌에도 끝까지 곁을 지켰어요.',
    );
  } else if (r.races >= 10 && r.retirements == 0) {
    archetype = RecapArchetype(
      title: '완주를 믿는 팬',
      description: '${r.races}경기 동안 한 번도 리타이어하지 않았어요. 체커기까지는 꼭 데려다주는 드라이버예요.',
    );
  } else if (r.points == 0) {
    archetype = const RecapArchetype(
      title: '첫 포인트를 기다리는 팬',
      description: '아직 포인트는 없지만, 그 첫 점을 누구보다 먼저 축하할 사람이에요.',
    );
  } else if (r.pointsFinishes >= 3 && r.points <= r.pointsFinishes * 4) {
    archetype = RecapArchetype(
      title: '한 점의 소중함을 아는 팬',
      description: '포인트 피니시 ${r.pointsFinishes}번. 9위와 10위의 값어치를 아는 팬이에요.',
    );
  } else if (duels >= 8 && duelRate <= 0.3) {
    archetype = const RecapArchetype(
      title: '언더독의 편',
      description: '팀메이트에게 밀린 시즌이었지만 응원은 멈추지 않았어요.',
    );
  } else {
    archetype = const RecapArchetype(
      title: '묵묵한 응원단',
      description: '결과보다 과정을 지켜본 시즌이에요. 내년이 더 기대돼요.',
    );
  }
  return DriverRecap(
    driverKo: r.driverKo,
    driverEn: r.driverEn,
    teamKo: r.teamKo,
    position: r.position,
    points: r.points,
    races: r.races,
    wins: r.wins,
    podiums: r.podiums,
    poles: r.poles,
    pointsFinishes: r.pointsFinishes,
    retirements: r.retirements,
    bestFinish: r.bestFinish,
    bestComeback: r.bestComeback,
    cumulativePoints: r.cumulativePoints,
    headToHead: r.headToHead,
    archetype: archetype,
    lines: r.lines,
  );
}

TeamRecap? _buildTeamRecap(
  SeasonRaceResults results,
  List<String> raceIds,
  List<ConstructorStanding> standings,
  String teamKo,
) {
  final driverPoints = <String, num>{};
  var wins = 0, podiums = 0, doublePodiums = 0, doublePoints = 0;
  String? bestWeekend;
  num bestWeekendPoints = 0;
  num total = 0;
  var appeared = false;

  for (final raceId in raceIds) {
    final raceRows = (results.raceResultsByRaceId[raceId] ?? const [])
        .where((row) => row.teamKo == teamKo)
        .toList();
    final scoredRows =
        (results.championshipResultsByRaceId[raceId] ??
                results.raceResultsByRaceId[raceId] ??
                const <RaceResultEntry>[])
            .where((row) => row.teamKo == teamKo);
    num weekend = 0;
    for (final row in scoredRows) {
      driverPoints[row.driverKo] =
          (driverPoints[row.driverKo] ?? 0) + row.points;
      weekend += row.points;
    }
    total += weekend;
    if (weekend > bestWeekendPoints) {
      bestWeekendPoints = weekend;
      bestWeekend = _raceName(raceId);
    }
    if (raceRows.isEmpty) continue;
    appeared = true;
    final classified = raceRows.where(_isClassified).toList();
    final onPodium = classified.where((row) => row.position <= 3).length;
    podiums += onPodium;
    if (classified.any((row) => row.position == 1)) wins++;
    if (onPodium >= 2) doublePodiums++;
    if (raceRows.where((row) => row.points > 0).length >= 2) doublePoints++;
  }
  if (!appeared) return null;

  ConstructorStanding? standing;
  for (final row in standings) {
    if (row.teamKo == teamKo) standing = row;
  }
  final drivers = [
    for (final entry in driverPoints.entries)
      TeamRecapDriver(driverKo: entry.key, points: entry.value),
  ]..sort((a, b) => b.points.compareTo(a.points));

  return TeamRecap(
    teamKo: teamKo,
    position: standing?.position,
    points: standing?.points ?? total,
    wins: wins,
    podiums: podiums,
    doublePodiums: doublePodiums,
    doublePointsFinishes: doublePoints,
    drivers: drivers,
    bestWeekend: bestWeekend,
    bestWeekendPoints: bestWeekendPoints,
  );
}

// ─────────────────────────────────────────────────────────────────────────
// 나의 관람 기록 — 사용자가 직접 체크한 "챙겨본 레이스"에서 뽑는 이야기
// ─────────────────────────────────────────────────────────────────────────

/// 리캡 시작 전에 사용자가 고르는 것. 앱은 실제 시청 여부를 알 수 없어서
/// 스스로 체크하게 한다(기본은 전부 선택, 안 본 경기만 해제).
class WatchSelection {
  const WatchSelection({
    required this.watchedRaceIds,
    this.includeQualifying = false,
    this.includePractice = false,
    this.favoriteRaceId,
    this.attendedRaceIds = const {},
  });

  final Set<String> watchedRaceIds;

  /// 퀄리파잉·스프린트(스프린트 퀄리파잉 포함)까지 챙겨봤는지.
  final bool includeQualifying;
  final bool includePractice;

  /// 가장 좋았던 레이스(선택).
  final String? favoriteRaceId;

  /// 현장에서 직접 본 그랑프리(선택).
  final Set<String> attendedRaceIds;
}

/// 치른 그랑프리 하나에 대한 내 기록(도장판·고리 그림의 한 칸).
class RecapRaceMark {
  const RecapRaceMark({
    required this.raceId,
    required this.nameKo,
    required this.countryKo,
    required this.watched,
    required this.dawn,
    required this.attended,
    required this.favorite,
    this.startTime,
  });

  final String raceId;
  final String nameKo;
  final String countryKo;
  final bool watched;

  /// 레이스 시작 시각(한국 시간 "04:00"). 일정에 없으면 null.
  final String? startTime;

  /// 한국 시간 새벽에 시작한 레이스인지.
  final bool dawn;
  final bool attended;
  final bool favorite;
}

class WatchRecap {
  const WatchRecap({
    required this.racesWatched,
    required this.racesTotal,
    required this.minutes,
    required this.dawnRaces,
    required this.distanceKm,
    required this.badgeTitle,
    required this.badgeDescription,
    this.favoriteRaceKo,
    this.favoriteRaceId,
    this.attendedRaceNames = const [],
    this.marks = const [],
  });

  /// 치른 그랑프리 전부(시즌 순서)와 각각의 관람 여부.
  final List<RecapRaceMark> marks;
  final String? favoriteRaceId;

  final int racesWatched;
  final int racesTotal;

  /// 챙겨본 세션의 실제 진행 시간 합(분).
  final int minutes;

  /// 한국 시간 자정~새벽 6시에 시작한 레이스 중 챙겨본 횟수.
  final int dawnRaces;

  /// 챙겨본 레이스의 주행 거리 합.
  final double distanceKm;
  final String badgeTitle;
  final String badgeDescription;
  final String? favoriteRaceKo;
  final List<String> attendedRaceNames;

  /// 화면에 '○○분+'로 쓰는 값 — 10분 단위로 내림한다(실제보다 부풀리지 않는다).
  int get minutesFloor => minutes - minutes % 10;
  int get hours => minutes ~/ 60;
}

/// 세션 길이 가정(분). 레이스만 실제 기록을 쓰고 나머지는 편성 시간이다.
const int _qualifyingMinutes = 60;
const int _sprintQualifyingMinutes = 45;
const int _sprintMinutes = 30;
const int _practiceMinutes = 60;
const int _fallbackRaceMinutes = 95;
const double _fallbackRaceDistanceKm = 305;

/// 우승자 기록("1:27:39.624")에서 레이스 진행 시간을 분으로 읽는다.
int? parseRaceMinutes(String? time) {
  if (time == null) return null;
  final match = RegExp(r'^(\d+):(\d{2}):(\d{2})').firstMatch(time.trim());
  if (match == null) return null;
  final hours = int.parse(match.group(1)!);
  final minutes = int.parse(match.group(2)!);
  final seconds = int.parse(match.group(3)!);
  return hours * 60 + minutes + (seconds >= 30 ? 1 : 0);
}

/// 결과가 있는(=이미 치른) 그랑프리를 시즌 순서대로. 관람 체크 목록의 원본.
List<Race> completedRaces(SeasonRaceResults results) => [
  for (final id in _completedRaceIds(results)) ?getRaceById(id),
];

String? _raceStartTime(Race race) {
  for (final session in race.sessions) {
    if (session.id == 'race') return session.time;
  }
  return null;
}

/// 레이스가 한국 시간 새벽(자정~06시)에 시작했는지.
bool isDawnRace(Race race) {
  for (final session in race.sessions) {
    if (session.id != 'race') continue;
    final hour = int.tryParse(session.time.split(':').first);
    return hour != null && hour < 6;
  }
  return false;
}

/// 한 그랑프리를 챙겨봤을 때 더해지는 시간(분).
int watchMinutesFor(
  Race race,
  SeasonRaceResults results, {
  required bool includeQualifying,
  required bool includePractice,
}) {
  final rows = results.raceResultsByRaceId[race.id];
  var minutes =
      parseRaceMinutes(rows == null || rows.isEmpty ? null : rows.first.time) ??
      _fallbackRaceMinutes;
  for (final session in race.sessions) {
    final id = session.id.toLowerCase();
    if (id == 'race') continue;
    if (id.startsWith('fp')) {
      if (includePractice) minutes += _practiceMinutes;
    } else if (includeQualifying) {
      if (id == 'qualifying') {
        minutes += _qualifyingMinutes;
      } else if (id == 'sprint') {
        minutes += _sprintMinutes;
      } else if (id.contains('sprint')) {
        minutes += _sprintQualifyingMinutes;
      }
    }
  }
  return minutes;
}

WatchRecap buildWatchRecap({
  required SeasonRaceResults results,
  required WatchSelection selection,
  double Function(String raceId)? distanceKmOf,
}) {
  final all = completedRaces(results);
  final watched = [
    for (final race in all)
      if (selection.watchedRaceIds.contains(race.id)) race,
  ];
  var minutes = 0;
  var dawn = 0;
  var distance = 0.0;
  for (final race in watched) {
    minutes += watchMinutesFor(
      race,
      results,
      includeQualifying: selection.includeQualifying,
      includePractice: selection.includePractice,
    );
    if (isDawnRace(race)) dawn++;
    distance += distanceKmOf?.call(race.id) ?? _fallbackRaceDistanceKm;
  }

  final ratio = all.isEmpty ? 0.0 : watched.length / all.length;
  final attended = [
    for (final race in all)
      if (selection.attendedRaceIds.contains(race.id)) race.nameKo,
  ];
  final everything = watched.isNotEmpty && watched.length == all.length;
  // 관람 유형(11종). 직관이 맨 앞이다 — 현장에 다녀온 건 가장 자랑할 만한 일이라
  // 다른 어떤 기록보다 먼저 유형에 드러나게 한다(2026-12).
  final String badgeTitle;
  final String badgeDescription;
  if (attended.length >= 3) {
    badgeTitle = '서킷 순례자';
    badgeDescription =
        '올해만 ${attended.length}곳의 서킷을 직접 찾았어요. 화면 밖의 F1 을 아는 사람이에요.';
  } else if (attended.isNotEmpty) {
    badgeTitle = '현장의 증인';
    badgeDescription =
        '${attended.map((n) => n.replaceAll('그랑프리', '').trim()).join(', ')}에서 직접 봤어요. 그 소리는 가 본 사람만 알죠.';
  } else if (everything && selection.includePractice) {
    badgeTitle = '금요일부터 체커기까지';
    badgeDescription = '연습 주행부터 레이스까지 ${all.length}번의 주말을 통째로 챙겼어요.';
  } else if (everything) {
    badgeTitle = '전 경기 완주';
    badgeDescription = '올해 열린 ${all.length}개 레이스를 하나도 빠짐없이 챙겨봤어요.';
  } else if (dawn >= 6) {
    badgeTitle = '새벽반 반장';
    badgeDescription = '새벽 레이스만 $dawn번. 잠보다 레이스를 고른 시즌이에요.';
  } else if (selection.includePractice && ratio >= 0.5) {
    badgeTitle = '금요일의 팬';
    badgeDescription = '연습 주행까지 챙겨봤어요. 주말이 금요일에 시작하는 사람이에요.';
  } else if (ratio >= 0.75) {
    badgeTitle = '시즌 개근상';
    badgeDescription =
        '${all.length}개 중 ${watched.length}개 레이스를 지켜봤어요. 거의 빠지지 않았네요.';
  } else if (selection.includeQualifying && ratio >= 0.4) {
    badgeTitle = '토요일도 출근';
    badgeDescription = '퀄리파잉까지 놓치지 않았어요. 그리드가 어떻게 정해졌는지 아는 팬이에요.';
  } else if (ratio >= 0.4) {
    badgeTitle = '주말의 관람객';
    badgeDescription = '시간이 될 때마다 레이스를 챙겼어요. ${watched.length}번의 일요일을 함께했어요.';
  } else if (dawn >= 2 && dawn * 2 >= watched.length) {
    badgeTitle = '올빼미 관람객';
    badgeDescription = '챙겨본 레이스의 절반이 새벽이었어요. 밤에 더 깨어 있는 팬이에요.';
  } else {
    badgeTitle = '결정적 순간 수집가';
    badgeDescription = '놓칠 수 없는 레이스만 골라 봤어요. 양보다 밀도예요.';
  }

  final favorite = selection.favoriteRaceId == null
      ? null
      : getRaceById(selection.favoriteRaceId);
  return WatchRecap(
    racesWatched: watched.length,
    racesTotal: all.length,
    minutes: minutes,
    dawnRaces: dawn,
    distanceKm: distance,
    badgeTitle: badgeTitle,
    badgeDescription: badgeDescription,
    favoriteRaceKo: favorite?.nameKo,
    favoriteRaceId: favorite?.id,
    marks: [
      for (final race in all)
        RecapRaceMark(
          raceId: race.id,
          nameKo: race.nameKo,
          countryKo: race.countryKo,
          watched: selection.watchedRaceIds.contains(race.id),
          dawn: isDawnRace(race),
          attended: selection.attendedRaceIds.contains(race.id),
          favorite: favorite?.id == race.id,
          startTime: _raceStartTime(race),
        ),
    ],
    attendedRaceNames: attended,
  );
}

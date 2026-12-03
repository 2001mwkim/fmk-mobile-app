import '../data/races.dart';
import '../models/race_result.dart';
import '../models/standing.dart';
import '../services/race_results_repository.dart';

/// 시즌 리캡 계산(2026-12) — MY DRIVER / MY TEAM 의 한 시즌을 카드 몇 장으로 정리한다.
///
/// 새 서버 작업 없이 이미 받는 데이터만 쓴다: `/race-results.json`(레이스·퀄리파잉·
/// 스프린트 포인트 합산)과 챔피언십 순위. 전부 순수 함수라 화면 없이 테스트한다.
///
/// 용어 주의: "출발 순위"는 퀄리파잉 결과다. 그리드 페널티가 반영된 실제 출발
/// 순위는 데이터에 없어서, 화면에서는 "퀄리파잉 n위 → 레이스 m위"로만 표기한다.

/// 한 그랑프리에서의 성적 한 줄.
class RecapRaceLine {
  const RecapRaceLine({
    required this.raceId,
    required this.nameKo,
    required this.finish,
    required this.classified,
    this.qualifying,
  });

  final String raceId;
  final String nameKo;

  /// 레이스 결과 순위(완주하지 못했어도 서버가 매긴 순서가 온다).
  final int finish;

  /// 완주(분류)했는지. false 면 DNF/DSQ/DNS 등.
  final bool classified;

  /// 퀄리파잉 순위. 퀄리 데이터가 없으면 null.
  final int? qualifying;

  /// 퀄리파잉 대비 올라간 자리 수(완주한 경우만). 내려갔으면 음수.
  int? get gained =>
      classified && qualifying != null ? qualifying! - finish : null;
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
  });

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
  int season = 2026,
}) {
  final raceIds = _completedRaceIds(results);
  final totalRounds = races.where((race) => !race.isCancelled).length;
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
        teammateRaces[other.driverKo] = (teammateRaces[other.driverKo] ?? 0) + 1;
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
    if (bestFinish == null || line.finish < bestFinish.finish) bestFinish = line;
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
  );
  return _withArchetype(recap, lines);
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
    final theirsQ = _find(results.qualifyingResultsByRaceId[raceId], teammateKo);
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

/// 팬 유형. 위에서부터 처음 맞는 규칙을 쓴다 — 눈에 띄는 성과가 먼저다.
DriverRecap _withArchetype(DriverRecap r, List<RecapRaceLine> lines) {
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

  final RecapArchetype archetype;
  if (r.position == 1) {
    archetype = const RecapArchetype(
      title: '챔피언의 팬',
      description: '시즌 내내 믿은 보람이 있었어요. 올해의 주인공을 응원했네요.',
    );
  } else if (r.wins >= 3) {
    archetype = RecapArchetype(
      title: '승리를 아는 팬',
      description: '올해만 ${r.wins}번 우승했어요. 일요일이 즐거운 시즌이었어요.',
    );
  } else if (r.poles >= 3) {
    archetype = RecapArchetype(
      title: '토요일의 팬',
      description: '폴 포지션 ${r.poles}번. 한 바퀴의 속도만큼은 누구에게도 밀리지 않았어요.',
    );
  } else if (averageGain >= 1.5 && gainedCount >= 5) {
    archetype = const RecapArchetype(
      title: '역전극 애호가',
      description: '일요일마다 순위를 끌어올렸어요. 스타트 신호가 꺼지면 더 재미있어지는 드라이버예요.',
    );
  } else if (r.podiums >= 4) {
    archetype = RecapArchetype(
      title: '샴페인 단골',
      description: '포디움에 ${r.podiums}번 올랐어요. 시상식을 자주 지켜본 시즌이에요.',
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
      driverPoints[row.driverKo] = (driverPoints[row.driverKo] ?? 0) + row.points;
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

import '../models/circuit_info.dart';
import 'races.dart';

const Map<String, CircuitInfo> circuitInfoByRaceId = {
  'australia-2026': CircuitInfo(
    lengthKm: 5.278,
    turns: 14,
    laps: 58,
    distanceKm: 306.124,
    firstYear: 1996,
    totalRacesHeld: 29,
  ),
  'china-2026': CircuitInfo(
    lengthKm: 5.451,
    turns: 16,
    laps: 56,
    distanceKm: 305.066,
    firstYear: 2004,
    totalRacesHeld: 19,
  ),
  'japan-2026': CircuitInfo(
    lengthKm: 5.807,
    turns: 18,
    laps: 53,
    distanceKm: 307.471,
    firstYear: 1987,
    totalRacesHeld: 36,
  ),
  // 바레인 GP 는 2026 세팡 이전 개최(races.dart 주석 참고) — 수치는
  // 세팡 인터내셔널 서킷 기준(사키르 5.412km/15턴/2004 였던 잔재 교정).
  'bahrain': CircuitInfo(
    lengthKm: 5.543,
    turns: 15,
    laps: 56,
    distanceKm: 310.408,
    firstYear: 1999,
    totalRacesHeld: 19,
  ),
  'saudi-arabia': CircuitInfo(
    lengthKm: 6.174,
    turns: 27,
    firstYear: 2021,
    totalRacesHeld: 5,
  ),
  'miami-2026': CircuitInfo(
    lengthKm: 5.412,
    turns: 19,
    laps: 57,
    distanceKm: 308.326,
    firstYear: 2022,
    totalRacesHeld: 5,
  ),
  'canada-2026': CircuitInfo(
    lengthKm: 4.361,
    turns: 14,
    laps: 68,
    distanceKm: 296.548,
    firstYear: 1978,
    totalRacesHeld: 45,
  ),
  'monaco-2026': CircuitInfo(
    lengthKm: 3.337,
    turns: 19,
    laps: 78,
    distanceKm: 260.286,
    firstYear: 1950,
    totalRacesHeld: 72,
  ),
  'barcelona-catalunya-2026': CircuitInfo(
    lengthKm: 4.657,
    turns: 14,
    laps: 66,
    distanceKm: 307.236,
    firstYear: 1991,
    totalRacesHeld: 36,
  ),
  'austria-2026': CircuitInfo(
    lengthKm: 4.326,
    turns: 10,
    laps: 71,
    distanceKm: 307.018,
    firstYear: 1970,
    totalRacesHeld: 39,
  ),
  'great-britain-2026': CircuitInfo(
    lengthKm: 5.891,
    turns: 18,
    laps: 52,
    distanceKm: 306.198,
    firstYear: 1950,
    totalRacesHeld: 60,
  ),
  'belgium-2026': CircuitInfo(
    lengthKm: 7.004,
    turns: 19,
    laps: 44,
    distanceKm: 308.052,
    firstYear: 1950,
    totalRacesHeld: 58,
  ),
  'hungary-2026': CircuitInfo(
    lengthKm: 4.381,
    turns: 14,
    laps: 70,
    distanceKm: 306.63,
    firstYear: 1986,
    totalRacesHeld: 40,
  ),
  'netherlands-2026': CircuitInfo(
    lengthKm: 4.259,
    turns: 14,
    laps: 72,
    distanceKm: 306.587,
    firstYear: 1952,
    totalRacesHeld: 35,
  ),
  'italy-2026': CircuitInfo(
    lengthKm: 5.793,
    turns: 11,
    laps: 53,
    distanceKm: 306.72,
    firstYear: 1950,
    totalRacesHeld: 75,
  ),
  'spain-2026': CircuitInfo(
    lengthKm: 5.416,
    turns: 22,
    laps: 57,
    distanceKm: 308.524,
    firstYear: 2026,
    totalRacesHeld: 0,
  ),
  'azerbaijan-2026': CircuitInfo(
    lengthKm: 6.003,
    turns: 20,
    laps: 51,
    distanceKm: 306.049,
    firstYear: 2016,
    totalRacesHeld: 9,
  ),
  'singapore-2026': CircuitInfo(
    lengthKm: 4.927,
    turns: 19,
    laps: 62,
    distanceKm: 305.337,
    firstYear: 2008,
    totalRacesHeld: 16,
  ),
  'united-states-2026': CircuitInfo(
    lengthKm: 5.513,
    turns: 20,
    laps: 56,
    distanceKm: 308.405,
    firstYear: 2012,
    totalRacesHeld: 13,
  ),
  'mexico-2026': CircuitInfo(
    lengthKm: 4.304,
    turns: 17,
    laps: 71,
    distanceKm: 305.354,
    firstYear: 1963,
    totalRacesHeld: 25,
  ),
  'brazil-2026': CircuitInfo(
    lengthKm: 4.309,
    turns: 15,
    laps: 71,
    distanceKm: 305.879,
    firstYear: 1973,
    totalRacesHeld: 42,
  ),
  'las-vegas-2026': CircuitInfo(
    lengthKm: 6.201,
    turns: 17,
    laps: 50,
    distanceKm: 309.958,
    firstYear: 2023,
    totalRacesHeld: 3,
  ),
  'qatar-2026': CircuitInfo(
    lengthKm: 5.419,
    turns: 16,
    laps: 57,
    distanceKm: 308.611,
    firstYear: 2021,
    totalRacesHeld: 4,
  ),
  'abu-dhabi-2026': CircuitInfo(
    lengthKm: 5.281,
    turns: 16,
    laps: 58,
    distanceKm: 306.183,
    firstYear: 2009,
    totalRacesHeld: 17,
  ),
  // 2027 에 새로 들어온 서킷 3곳 — 2026 raceId 로 이을 항목이 없어 자기 id 로 둔다.
  // 수치는 F1DB v2026.23.0(서킷 길이·턴 수·통산 개최)과 그 서킷에서 마지막으로
  // 열린 대회의 랩 수·거리. 2027 랩 수가 달라지면 여기만 고친다.
  // 사키르: 통산 22회 = 바레인 GP 21회 + 2020 사키르 GP(외곽 레이아웃).
  'bahrain-2027': CircuitInfo(
    lengthKm: 5.412,
    turns: 15,
    laps: 57,
    distanceKm: 308.238,
    firstYear: 2004,
    totalRacesHeld: 22,
  ),
  // 포르티망: 2020·2021 두 번 열리고 6년 만의 복귀.
  'portugal-2027': CircuitInfo(
    lengthKm: 4.653,
    turns: 15,
    laps: 66,
    distanceKm: 306.826,
    firstYear: 2020,
    totalRacesHeld: 2,
  ),
  // 이스탄불 파크: 2005~2011, 2020~2021.
  'turkey-2027': CircuitInfo(
    lengthKm: 5.338,
    turns: 14,
    laps: 58,
    distanceKm: 309.396,
    firstYear: 2005,
    totalRacesHeld: 9,
  ),
};

/// 같은 서킷의 이후 시즌 그랑프리는 [circuitDataKey] 로 처음 만든 항목을 이어 쓴다.
/// 그 사이 실제로 열린 대회 수만큼 '통산 개최' 를 더한다(항목은 2026 대회 전 기준).
CircuitInfo? getCircuitInfo(String raceId) {
  final own = circuitInfoByRaceId[raceId];
  if (own != null) return own;
  final key = circuitDataKey(raceId);
  final base = circuitInfoByRaceId[key];
  if (base == null) return null;
  final held = base.totalRacesHeld;
  final baseRace = getRaceById(key);
  final ranSince = baseRace != null && !baseRace.isCancelled ? 1 : 0;
  return CircuitInfo(
    lengthKm: base.lengthKm,
    turns: base.turns,
    laps: base.laps,
    distanceKm: base.distanceKm,
    firstYear: base.firstYear,
    totalRacesHeld: held == null ? null : held + ranSince,
  );
}

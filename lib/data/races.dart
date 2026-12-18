import '../models/display_time.dart';
import '../models/race.dart';
import '../models/race_session.dart';
import 'country_flags.dart';
import 'races_2026.dart';
import 'races_2027.dart';

export 'races_2026.dart' show races2026;
export 'races_2027.dart' show races2027;

const String _kstOffset = '+09:00';
const Duration _defaultSessionDuration = Duration(minutes: 60);
// 레이스는 F1 규정상 2시간 제한(통상 1시간 30분 내외). 창을 너무 길게 잡으면
// 레이스가 끝난 뒤에도 스케줄 폴백이 오래 '진행중'으로 표시한다.
const Map<String, Duration> _sessionDurations = {
  'sprint': Duration(minutes: 60),
  'race': Duration(minutes: 120),
};

/// 현재 시즌 일정. 홈·위젯·알림·라이브가 "다음 일정"을 찾는 목록이다.
/// 시즌을 넘길 때는 새 `races_<연도>.dart` 를 만들어 여기와 [previousSeasonRaces],
/// `season.dart` 의 `kSeason` 을 함께 바꾼다.
const List<Race> races = races2027;

/// 지난 시즌 일정. 캘린더의 시즌 전환과 지난 GP 상세·결과·리캡이 쓴다.
const List<Race> previousSeasonRaces = races2026;

/// 보관 중인 모든 시즌의 그랑프리(오래된 것부터). 결과처럼 시즌을 가리지 않고
/// raceId 로 묶인 데이터를 시간순으로 훑을 때 쓴다.
const List<Race> allSeasonRaces = [...previousSeasonRaces, ...races];

/// 그랑프리가 속한 시즌(연도).
int raceSeason(Race race) => int.parse(race.startDate.substring(0, 4));

/// [season] 의 일정. 보관하지 않는 시즌이면 빈 목록.
List<Race> racesOfSeason(int season) => [
  for (final race in allSeasonRaces)
    if (raceSeason(race) == season) race,
];

/// 서킷에 묶인 번들 데이터(관전 가이드·서킷 정보·서킷 SVG·트랙 외곽선)의 키.
///
/// 이 데이터들은 처음 만든 2026 시즌의 raceId 로 저장돼 있다. 같은 서킷에서
/// 열리는 이후 시즌 그랑프리는 여기서 그 키로 이어 준다. 맵에 없는 그랑프리는
/// 자기 id 를 그대로 쓴다 — 새 서킷(포르티망·이스탄불)과 사키르로 돌아간
/// 바레인(2026 `bahrain` 은 세팡 개최)은 이을 2026 항목이 없어서 가이드·서킷
/// 정보·SVG 를 `bahrain-2027`/`portugal-2027`/`turkey-2027` 로 직접 넣었다.
/// 트랙 외곽선만 아직 없다(그 GP 첫 세션 뒤 collector `npm run track-outlines`).
const Map<String, String> _circuitDataKeyByRaceId = {
  'saudi-arabia-2027': 'saudi-arabia',
  'australia-2027': 'australia-2026',
  'japan-2027': 'japan-2026',
  'china-2027': 'china-2026',
  'miami-2027': 'miami-2026',
  'canada-2027': 'canada-2026',
  'monaco-2027': 'monaco-2026',
  'great-britain-2027': 'great-britain-2026',
  'austria-2027': 'austria-2026',
  'belgium-2027': 'belgium-2026',
  'hungary-2027': 'hungary-2026',
  'italy-2027': 'italy-2026',
  'spain-2027': 'spain-2026',
  'azerbaijan-2027': 'azerbaijan-2026',
  'singapore-2027': 'singapore-2026',
  'united-states-2027': 'united-states-2026',
  'mexico-2027': 'mexico-2026',
  'brazil-2027': 'brazil-2026',
  'las-vegas-2027': 'las-vegas-2026',
  'qatar-2027': 'qatar-2026',
  'abu-dhabi-2027': 'abu-dhabi-2026',
};

String circuitDataKey(String raceId) =>
    _circuitDataKeyByRaceId[raceId] ?? raceId;

DateTime getSessionDate(Race race, RaceSession session) {
  final monthDay = session.date.split(' ').first;
  final parts = monthDay.split('.');
  final year = int.parse(race.startDate.substring(0, 4));
  final month = int.parse(parts[0]).toString().padLeft(2, '0');
  final day = int.parse(parts[1]).toString().padLeft(2, '0');

  return DateTime.parse('$year-$month-${day}T${session.time}:00$_kstOffset');
}

/// 세션 시작일 표기('3.12 금') — 기기 시간대 기준(display_time.dart).
/// 데이터의 `session.date`/`session.time` 은 KST 원본이라 화면에 직접 쓰지 않는다.
String sessionDateLabel(Race race, RaceSession session) =>
    formatDisplayDate(getSessionDate(race, session));

/// 세션 시작 시각 표기('20:30') — 기기 시간대 기준.
String sessionTimeLabel(Race race, RaceSession session) =>
    formatDisplayTime(getSessionDate(race, session));

/// 세션 시작 요일 한 글자 — 기기 시간대 기준.
String sessionWeekdayLabel(Race race, RaceSession session) =>
    displayWeekdayKo(getSessionDate(race, session));

DateTime getSessionEndDate(Race race, RaceSession session) {
  final duration = _sessionDurations[session.id] ?? _defaultSessionDuration;
  return getSessionDate(race, session).add(duration);
}

SessionStatus getSessionStatus(
  Race race,
  RaceSession session, [
  DateTime? now,
]) {
  if (race.isCancelled) return SessionStatus.ended;

  final currentTime = now ?? DateTime.now();
  final sessionStart = getSessionDate(race, session);
  if (currentTime.isBefore(sessionStart)) return SessionStatus.upcoming;

  return currentTime.isBefore(getSessionEndDate(race, session))
      ? SessionStatus.live
      : SessionStatus.ended;
}

RaceSession? getLiveSession(Race race, [DateTime? now]) {
  if (race.isCancelled) return null;

  for (final session in race.sessions) {
    if (getSessionStatus(race, session, now) == SessionStatus.live) {
      return session;
    }
  }

  return null;
}

DateTime? getRaceWeekendStartDate(Race race) {
  if (race.sessions.isEmpty) return null;

  DateTime? earliest;
  for (final session in race.sessions) {
    final sessionStart = getSessionDate(race, session);
    if (earliest == null || sessionStart.isBefore(earliest)) {
      earliest = sessionStart;
    }
  }

  return earliest;
}

DateTime? getRaceWeekendEndDate(Race race) {
  if (race.sessions.isEmpty) return null;

  for (final session in race.sessions) {
    if (session.id == 'race') return getSessionEndDate(race, session);
  }

  DateTime? latest;
  for (final session in race.sessions) {
    final sessionEnd = getSessionEndDate(race, session);
    if (latest == null || sessionEnd.isAfter(latest)) {
      latest = sessionEnd;
    }
  }

  return latest;
}

String getRaceStatus(Race race, [DateTime? now]) {
  if (race.isCancelled) return RaceStatus.ended;

  final weekendStart = getRaceWeekendStartDate(race);
  final weekendEnd = getRaceWeekendEndDate(race);
  if (weekendStart == null || weekendEnd == null) return race.status;

  final currentTime = now ?? DateTime.now();
  if (currentTime.isBefore(weekendStart)) return RaceStatus.scheduled;

  return currentTime.isBefore(weekendEnd)
      ? RaceStatus.inProgress
      : RaceStatus.ended;
}

String getRaceDisplayStatus(Race race, [DateTime? now]) {
  return race.isCancelled ? RaceStatus.cancelled : getRaceStatus(race, now);
}

Race getNextRace([DateTime? now]) {
  final currentTime = now ?? DateTime.now();

  for (final race in races) {
    if (race.isCancelled) continue;

    final raceSession = _getRaceSession(race);
    if (raceSession != null &&
        getSessionEndDate(race, raceSession).isAfter(currentTime)) {
      return race;
    }
  }

  return races.last;
}

/// raceId 로 Race 를 찾는다. 없거나 id 가 null 이면 null(라이브 카드 탭/국기용).
/// 현재 시즌을 먼저 보고, 없으면 지난 시즌에서 찾는다(지난 결과·리캡용).
Race? getRaceById(String? id) {
  if (id == null) return null;
  for (final race in races) {
    if (race.id == id) return race;
  }
  for (final race in previousSeasonRaces) {
    if (race.id == id) return race;
  }
  return null;
}

/// 라이브 스냅샷의 raceId/raceName 으로 Race 를 최대한 찾는다.
///
/// live.json 의 raceId 는 'spain' 처럼 연도 접미사가 없을 수 있고, raceName 은
/// 'Spanish Grand Prix' 처럼 영문일 수 있다. 현재 시즌에서 id 정확 매칭 → id 접두
/// 매칭 → 영문/한글 이름 매칭 순으로 시도하고, 그래도 없을 때만 지난 시즌 id 를
/// 본다 — 지난 시즌을 먼저 보면 collector 가 연도 없는 'bahrain' 을 보낼 때
/// 2026 세팡 개최분이 잡힌다. 실패하면 null 을 돌려준다.
Race? resolveLiveRace(String? raceId, String? raceName) {
  final id = raceId?.trim();
  if (id != null && id.isNotEmpty) {
    for (final race in races) {
      if (race.id == id) return race;
    }
    for (final race in races) {
      if (race.id.startsWith('$id-')) return race;
    }
  }

  final name = raceName?.trim();
  if (name != null && name.isNotEmpty) {
    for (final race in races) {
      if (race.nameEn == name || race.nameKo == name) return race;
    }
  }

  return getRaceById(raceId);
}

/// 종료된 라이브 세션 결과를 스케줄 기준 언제까지 노출할지 계산한다.
///
/// 같은 그랑프리 주말에서 [endedAt] 이후 시작하는 다음 세션이 있으면 그 세션
/// 시작 30분 전까지, 없으면(마지막 일요일 레이스) 종료 1시간 후까지 노출한다.
/// raceId/raceName 으로 Race 를 못 찾거나 [endedAt] 이 null 이면 null 을 돌려주고,
/// 호출부는 기존 visibleUntil(종료+30분) 규칙으로 fallback 한다.
DateTime? liveEndedResultVisibleUntil({
  String? raceId,
  String? raceName,
  DateTime? endedAt,
}) {
  if (endedAt == null) return null;
  final race = resolveLiveRace(raceId, raceName);
  if (race == null) return null;

  DateTime? nextStart;
  for (final session in race.sessions) {
    final start = getSessionDate(race, session);
    if (start.isAfter(endedAt) &&
        (nextStart == null || start.isBefore(nextStart))) {
      nextStart = start;
    }
  }

  if (nextStart != null) {
    return nextStart.subtract(const Duration(minutes: 30));
  }
  return endedAt.add(const Duration(hours: 1));
}

/// 라이브 스냅샷 raceId 로 홈 라이브 카드 국기를 구한다. 매핑 실패 시 null.
String? liveCountryFlag(String? raceId) {
  final race = getRaceById(raceId);
  if (race == null) return null;
  final flag = getCountryFlag(race.countryKo);
  return flag.isEmpty ? null : flag;
}

RaceSession? getNextSession(Race race, [DateTime? now]) {
  if (race.sessions.isEmpty) return null;

  final currentTime = now ?? DateTime.now();
  final liveSession = getLiveSession(race, currentTime);
  if (liveSession != null) return liveSession;

  for (final session in race.sessions) {
    if (!getSessionDate(race, session).isBefore(currentTime)) {
      return session;
    }
  }

  return race.sessions.last;
}

int getDaysUntilRace(Race race, [DateTime? now]) {
  final raceStart = _getRaceStart(race);
  if (raceStart == null) return 0;

  final raceDate = _displayDateOnly(raceStart);
  final today = _displayDateOnly(now ?? DateTime.now());

  return raceDate.difference(today).inDays;
}

RaceSession? _getRaceSession(Race race) {
  for (final session in race.sessions) {
    if (session.id == 'race') return session;
  }

  return null;
}

DateTime? _getRaceStart(Race race) {
  final raceSession = _getRaceSession(race);
  return raceSession == null ? null : getSessionDate(race, raceSession);
}

// D-day 는 사용자의 달력 날짜로 센다(표시 시간대 기준).
DateTime _displayDateOnly(DateTime date) {
  final shown = toDisplayTime(date);
  return DateTime.utc(shown.year, shown.month, shown.day);
}

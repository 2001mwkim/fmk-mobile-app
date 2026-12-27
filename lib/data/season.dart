import '../models/race.dart';
import 'races.dart';

/// `races.dart` 의 `races` 가 담고 있는 시즌. 화면 문구("2027 시즌")는 리터럴 대신
/// 이 값을 쓴다 — 다음 시즌 일정을 넣을 때 여기 한 곳만 올리면 문구가 따라온다.
const int kSeason = 2027;

/// 시즌 리캡이 다루는 시즌. 리캡은 끝난 시즌의 결과·사진·직관 기록으로 만들기
/// 때문에 일정이 다음 시즌으로 넘어간 뒤에도 [kSeason] 을 따라가지 않는다.
/// 다음 리캡(2027)을 열 때 올린다.
const int kRecapSeason = 2026;

/// 다음 시즌 개막전(세션 시간 미정이면 `sessions` 를 비운 `Race`).
///
/// 시즌이 끝난 뒤 홈·라이브 센터·위젯이 "끝난 마지막 그랑프리"를 다음 일정처럼
/// 보여주던 문제(2026-12 제보)를 막으려고 둔다. 다음 시즌 캘린더가 발표되면
/// 개막전만 먼저 넣고, 전체 일정을 `races.dart` 에 넣으면서 다시 null 로 바꾼다
/// (2026-12: 2027 전체 일정을 넣어 null).
const Race? nextSeasonOpener = null;

/// 다음 시즌 연도. 개막전 정보가 없으면 올해 다음 해로 본다.
int get nextSeason {
  final opener = nextSeasonOpener;
  return opener == null
      ? kSeason + 1
      : int.parse(opener.startDate.substring(0, 4));
}

/// 아직 끝나지 않은 가장 가까운 그랑프리. 시즌이 끝났으면 null.
///
/// [getNextRace] 는 끝난 뒤에도 마지막 그랑프리를 돌려주기 때문에(널 없는
/// 반환형을 쓰는 호출부가 많다) "다음 일정"을 그리는 화면은 이 함수를 쓴다.
Race? getUpcomingRace([DateTime? now]) {
  final race = getNextRace(now);
  final end = getRaceWeekendEndDate(race);
  if (end == null) return null;
  return end.isAfter(now ?? DateTime.now()) ? race : null;
}

/// 시즌의 모든 그랑프리가 끝났는지.
bool isSeasonOver([DateTime? now]) => getUpcomingRace(now) == null;

/// 다음 시즌 개막 주말이 시작되는 날(KST 자정). 개막전 정보가 없으면 null.
DateTime? nextSeasonStart() {
  final opener = nextSeasonOpener;
  if (opener == null) return null;
  return DateTime.parse('${opener.startDate}T00:00:00+09:00');
}

/// 개막 주말 첫날까지 남은 날 수(KST 달력 기준, 당일·지난 뒤는 0).
int? daysUntilNextSeason([DateTime? now]) {
  final start = nextSeasonStart();
  if (start == null) return null;
  final kstNow = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 9));
  final today = DateTime.utc(kstNow.year, kstNow.month, kstNow.day);
  final kstStart = start.toUtc().add(const Duration(hours: 9));
  final target = DateTime.utc(kstStart.year, kstStart.month, kstStart.day);
  final days = target.difference(today).inDays;
  return days < 0 ? 0 : days;
}

/// "3월 12일 – 14일" / 달이 바뀌면 "7월 31일 – 8월 2일". 세션이 없는 그랑프리도
/// 쓸 수 있게 `startDate`/`endDate` 로 만든다.
String raceDateRangeLabel(Race race) {
  final start = DateTime.tryParse(race.startDate);
  final end = DateTime.tryParse(race.endDate);
  if (start == null || end == null) return '';
  final head = '${start.month}월 ${start.day}일';
  if (start.month == end.month && start.day == end.day) return head;
  final tail = start.month == end.month
      ? '${end.day}일'
      : '${end.month}월 ${end.day}일';
  return '$head – $tail';
}

/// 결과·순위가 가리키는 시즌.
///
/// 일정([kSeason])은 개막 몇 달 전에 다음 시즌으로 넘어가지만, 결과와 챔피언십
/// 순위는 개막전이 끝나기 전까지 지난 시즌 것이 최신이다. 그래서 현재 시즌의 첫
/// 레이스가 끝난 뒤부터 [kSeason], 그 전에는 지난 시즌을 돌려준다. 서버(collector
/// 의 `RACE_RESULTS_SEASON`/`STANDINGS_SEASON`)도 개막전 뒤에 같은 시즌으로
/// 올려야 한다.
int resultsSeason([DateTime? now]) {
  if (previousSeasonRaces.isEmpty) return kSeason;
  for (final race in races) {
    if (race.isCancelled) continue;
    final end = getRaceWeekendEndDate(race);
    if (end == null) continue;
    return end.isAfter(now ?? DateTime.now()) ? kSeason - 1 : kSeason;
  }
  return kSeason - 1;
}

/// 화면에 떠 있는 순위표의 시즌.
///
/// [dataSeason] 은 그 순위 데이터가 스스로 밝힌 시즌(서버 응답의 `season`, 번들은
/// `kBundledStandingsSeason`)이다. 시계([resultsSeason])만 보면 개막전이 끝난 순간
/// 문구가 새 시즌으로 넘어가는데, 표는 F1DB 릴리스와 서버 시즌 상수가 올라갈 때까지
/// 지난 시즌 최종 그대로라 '2027 시즌 기준'에 2026 점수가 뜬다. 모르면(구버전 서버)
/// 시계로 폴백한다.
int standingsSeason([DateTime? now, int? dataSeason]) =>
    dataSeason ?? resultsSeason(now);

/// 지금 보여주는 순위가 확정된 최종 순위인지(지난 시즌 것이거나 시즌이 끝났거나).
bool isStandingsFinal([DateTime? now, int? dataSeason]) =>
    standingsSeason(now, dataSeason) < kSeason || isSeasonOver(now);

/// 순위 화면 눈썹 문구. 시즌이 끝나면 "기준"이 아니라 "최종"이다.
String seasonStandingsLabel([DateTime? now, int? dataSeason]) =>
    isStandingsFinal(now, dataSeason)
    ? '${standingsSeason(now, dataSeason)} 시즌 최종'
    : '${standingsSeason(now, dataSeason)} 시즌 기준';

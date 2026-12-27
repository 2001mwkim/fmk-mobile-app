import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/data/races.dart';
import 'package:fmk_app/data/season.dart';

void main() {
  final finaleEnd = getRaceWeekendEndDate(races.last)!;

  test('시즌 중에는 다음 그랑프리를, 마지막 레이스가 끝나면 null 을 돌려준다', () {
    final midSeason = DateTime.parse('2027-06-01T12:00:00+09:00');
    expect(getUpcomingRace(midSeason), isNotNull);
    expect(isSeasonOver(midSeason), isFalse);

    // 마지막 레이스가 도는 동안은 아직 시즌 중이다.
    final duringFinale = finaleEnd.subtract(const Duration(minutes: 1));
    expect(getUpcomingRace(duringFinale)?.id, races.last.id);

    expect(getUpcomingRace(finaleEnd), isNull);
    expect(isSeasonOver(finaleEnd.add(const Duration(days: 1))), isTrue);
  });

  test('결과·순위 시즌은 개막전이 끝난 뒤에야 새 시즌으로 넘어간다', () {
    final openerEnd = getRaceWeekendEndDate(races.first)!;
    // 일정은 이미 새 시즌이지만 개막 전에는 지난 시즌 결과가 최신이다.
    expect(resultsSeason(DateTime.parse('2026-12-16T12:00:00+09:00')), 2026);
    expect(resultsSeason(openerEnd.subtract(const Duration(minutes: 1))), 2026);
    expect(resultsSeason(openerEnd), kSeason);
    expect(resultsSeason(DateTime.parse('2027-06-01T12:00:00+09:00')), 2027);
  });

  test('순위 문구는 개막 전엔 지난 시즌 최종, 시즌 중엔 기준, 끝나면 최종', () {
    expect(
      seasonStandingsLabel(DateTime.parse('2026-12-16T12:00:00+09:00')),
      '2026 시즌 최종',
    );
    expect(
      seasonStandingsLabel(DateTime.parse('2027-06-01T12:00:00+09:00')),
      '2027 시즌 기준',
    );
    expect(
      seasonStandingsLabel(finaleEnd.add(const Duration(days: 1))),
      '2027 시즌 최종',
    );
  });

  test('순위 문구는 시계보다 데이터가 밝힌 시즌을 따른다', () {
    // 개막전은 끝났지만 서버 순위는 아직 2026 최종 — '2027 시즌 기준'이라고 적으면 안 된다.
    final midSeason = DateTime.parse('2027-06-01T12:00:00+09:00');
    expect(seasonStandingsLabel(midSeason, 2026), '2026 시즌 최종');
    expect(isStandingsFinal(midSeason, 2026), isTrue);
    expect(seasonStandingsLabel(midSeason, 2027), '2027 시즌 기준');
    // 시즌을 모르는 구버전 응답은 시계로 폴백.
    expect(seasonStandingsLabel(midSeason), '2027 시즌 기준');
  });

  test('다음 시즌 개막전 정보가 없으면 남은 날을 계산하지 않는다', () {
    // 2027 전체 일정을 넣으면서 nextSeasonOpener 를 비웠다.
    expect(nextSeasonOpener, isNull);
    expect(nextSeason, kSeason + 1);
    expect(daysUntilNextSeason(finaleEnd), isNull);
  });

  test('날짜 범위 표기: 같은 달은 일만, 달이 바뀌면 두 달을 적는다', () {
    expect(raceDateRangeLabel(getRaceById('bahrain-2027')!), '3월 12일 – 14일');
    expect(raceDateRangeLabel(getRaceById('hungary-2027')!), '7월 30일 – 8월 1일');
  });

  test('일정은 2027 시즌 24라운드이고 지난 시즌 그랑프리도 id 로 찾을 수 있다', () {
    expect(races.length, 24);
    expect(
      [for (final race in races) race.round],
      [for (var round = 1; round <= 24; round++) round],
    );
    expect(races.every((race) => raceSeason(race) == kSeason), isTrue);
    expect(races.where((race) => race.hasSprint).length, 10);
    for (final race in races) {
      expect(race.sessions.length, 5, reason: race.id);
      expect(race.sessions.last.id, 'race', reason: race.id);
      // 세션은 시간순이어야 다음 세션·주말 범위 계산이 맞는다.
      for (var i = 1; i < race.sessions.length; i++) {
        expect(
          getSessionDate(
            race,
            race.sessions[i],
          ).isAfter(getSessionDate(race, race.sessions[i - 1])),
          isTrue,
          reason: '${race.id} ${race.sessions[i].id}',
        );
      }
    }
    // 공식 발표(현지 18:00 = KST 3/15 00:00) 대조.
    final opener = races.first;
    expect(opener.id, 'bahrain-2027');
    expect(
      getSessionDate(opener, opener.sessions.last).toUtc(),
      DateTime.utc(2027, 3, 14, 15),
    );
    expect(getRaceById('abu-dhabi-2026')?.nameKo, '아부다비 그랑프리');
    expect(racesOfSeason(2026).length, previousSeasonRaces.length);
  });

  test('라이브 raceId 는 현재 시즌을 먼저 찾는다', () {
    // collector 가 연도 없는 id 를 보내도 2026 세팡 개최분(`bahrain`)이 아니라
    // 올해 바레인이 잡혀야 한다.
    expect(resolveLiveRace('bahrain', null)?.id, 'bahrain-2027');
    expect(resolveLiveRace('spain', null)?.id, 'spain-2027');
    expect(resolveLiveRace(null, 'Turkish Grand Prix')?.id, 'turkey-2027');
    expect(resolveLiveRace('italy-2026', null)?.id, 'italy-2026');
  });

  test('같은 서킷은 지난 시즌 서킷 데이터를 이어 쓰고 새 서킷은 자기 id 를 쓴다', () {
    expect(circuitDataKey('italy-2027'), 'italy-2026');
    expect(circuitDataKey('saudi-arabia-2027'), 'saudi-arabia');
    // 사키르는 2026 에 열리지 않아(세팡 개최) 이을 항목이 없다 — 자기 id 로 넣었다.
    expect(circuitDataKey('bahrain-2027'), 'bahrain-2027');
    expect(circuitDataKey('portugal-2027'), 'portugal-2027');
  });
}

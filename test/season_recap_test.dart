import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/data/races.dart';
import 'package:fmk_app/models/race_result.dart';
import 'package:fmk_app/models/season_recap.dart';
import 'package:fmk_app/models/standing.dart';
import 'package:fmk_app/screens/season_recap_screen.dart';
import 'package:fmk_app/services/my_picks_controller.dart';
import 'package:fmk_app/services/race_results_repository.dart';
import 'package:fmk_app/services/standings_repository.dart';
import 'package:fmk_app/widgets/home_season_recap_card.dart';
import 'package:fmk_app/widgets/season_recap_intro_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

RaceResultEntry _row(
  int position,
  String driverKo,
  String teamKo, {
  num points = 0,
  String? label,
}) => RaceResultEntry(
  position: position,
  positionLabel: label ?? '$position',
  driverKo: driverKo,
  driverEn: driverKo,
  teamKo: teamKo,
  teamEn: teamKo,
  points: points,
);

const _ham = '루이스 해밀턴';
const _lec = '샤를 르클레르';
const _nor = '랜도 노리스';

/// 세 그랑프리짜리 작은 시즌.
/// - 호주: HAM 퀄리 6위 → 레이스 2위(18점), LEC 1위(25점)
/// - 중국: HAM 퀄리 1위(폴) → 레이스 1위(25점) + 스프린트 8점, LEC 리타이어
/// - 일본: HAM 리타이어, LEC 4위(12점)
SeasonRaceResults _season() => SeasonRaceResults(
  raceResultsByRaceId: {
    'australia-2026': [
      _row(1, _lec, '페라리', points: 25),
      _row(2, _ham, '페라리', points: 18),
      _row(3, _nor, '맥라렌', points: 15),
    ],
    'china-2026': [
      _row(1, _ham, '페라리', points: 25),
      _row(2, _nor, '맥라렌', points: 18),
      _row(20, _lec, '페라리', label: 'DNF'),
    ],
    'japan-2026': [
      _row(1, _nor, '맥라렌', points: 25),
      _row(4, _lec, '페라리', points: 12),
      _row(19, _ham, '페라리', label: 'DNF'),
    ],
  },
  championshipResultsByRaceId: {
    'australia-2026': [
      _row(1, _lec, '페라리', points: 25),
      _row(2, _ham, '페라리', points: 18),
      _row(3, _nor, '맥라렌', points: 15),
    ],
    // 스프린트 8점이 더해진 표.
    'china-2026': [
      _row(1, _ham, '페라리', points: 33),
      _row(2, _nor, '맥라렌', points: 18),
      _row(20, _lec, '페라리', label: 'DNF'),
    ],
    'japan-2026': [
      _row(1, _nor, '맥라렌', points: 25),
      _row(4, _lec, '페라리', points: 12),
      _row(19, _ham, '페라리', label: 'DNF'),
    ],
  },
  qualifyingResultsByRaceId: {
    'australia-2026': [_row(1, _lec, '페라리'), _row(6, _ham, '페라리')],
    'china-2026': [_row(1, _ham, '페라리'), _row(3, _lec, '페라리')],
    'japan-2026': [_row(2, _lec, '페라리'), _row(5, _ham, '페라리')],
  },
);

const _driverStandings = [
  DriverStanding(
    position: 3,
    driverKo: _ham,
    driverEn: 'Lewis Hamilton',
    teamKo: '페라리',
    teamEn: 'Ferrari',
    points: 51,
  ),
];
const _teamStandings = [
  ConstructorStanding(position: 2, teamKo: '페라리', teamEn: 'Ferrari', points: 88),
];

class _FakeResults implements RaceResultsRepository {
  _FakeResults(this.season);
  final SeasonRaceResults? season;

  @override
  Future<SeasonRaceResults?> fetchSeasonResults({int? season}) async =>
      this.season;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStandings implements StandingsRepository {
  @override
  Future<StandingsSnapshot?> fetchLatest() async => const StandingsSnapshot(
    driverStandings: _driverStandings,
    constructorStandings: _teamStandings,
  );
}

void main() {
  group('buildSeasonRecap — driver', () {
    final recap = buildSeasonRecap(
      results: _season(),
      driverStandings: _driverStandings,
      constructorStandings: _teamStandings,
      driverKo: _ham,
      teamKo: '페라리',
    );
    final driver = recap.driver!;

    test('counts wins, podiums, poles, points finishes and retirements', () {
      expect(driver.races, 3);
      expect(driver.wins, 1);
      expect(driver.podiums, 2);
      expect(driver.poles, 1);
      expect(driver.pointsFinishes, 2);
      expect(driver.retirements, 1);
    });

    test('uses official standings for position and points', () {
      expect(driver.position, 3);
      expect(driver.points, 51);
      expect(driver.driverEn, 'Lewis Hamilton');
    });

    test('cumulative points include sprint points', () {
      expect(driver.cumulativePoints, [18, 51, 51]);
    });

    test('best finish and best comeback come from classified races only', () {
      expect(driver.bestFinish!.raceId, 'china-2026');
      expect(driver.bestFinish!.finish, 1);
      // 호주: 퀄리 6위 → 2위 = 4계단. 일본 리타이어는 후보가 아니다.
      expect(driver.bestComeback!.raceId, 'australia-2026');
      expect(driver.bestComeback!.gained, 4);
    });

    test('teammate head-to-head: a finisher beats a retirement', () {
      final h2h = driver.headToHead!;
      expect(h2h.teammateKo, _lec);
      // 호주 패, 중국 승(LEC 리타이어), 일본 패(HAM 리타이어).
      expect((h2h.raceWins, h2h.raceLosses), (1, 2));
      expect((h2h.qualifyingWins, h2h.qualifyingLosses), (1, 2));
    });

    test('an in-progress season is not final', () {
      expect(recap.completedRounds, 3);
      expect(recap.isFinal, isFalse);
    });
  });

  group('buildSeasonRecap — team and edge cases', () {
    test('team totals, double points and best weekend', () {
      final team = buildSeasonRecap(
        results: _season(),
        driverStandings: _driverStandings,
        constructorStandings: _teamStandings,
        teamKo: '페라리',
      ).team!;
      expect(team.position, 2);
      expect(team.points, 88);
      expect(team.wins, 2);
      expect(team.podiums, 3);
      expect(team.doublePodiums, 1);
      expect(team.doublePointsFinishes, 1);
      expect(team.bestWeekend, '호주 그랑프리');
      expect(team.bestWeekendPoints, 43);
      expect(team.drivers.first.driverKo, _ham);
      expect(team.drivers.first.points, 51);
    });

    test('archetype follows the season: champion first, then wins', () {
      DriverRecap of(List<DriverStanding> standings) => buildSeasonRecap(
        results: _season(),
        driverStandings: standings,
        constructorStandings: const [],
        driverKo: _ham,
      ).driver!;
      expect(
        of(const [
          DriverStanding(
            position: 1,
            driverKo: _ham,
            driverEn: '',
            teamKo: '페라리',
            teamEn: '',
            points: 400,
          ),
        ]).archetype.title,
        // 시즌이 한참 남았고 2위 점수도 모르면 아직 챔피언이라 부르지 않는다.
        '선두의 팬',
      );
      expect(
        of(const [
          DriverStanding(
            position: 1,
            driverKo: _ham,
            driverEn: '',
            teamKo: '페라리',
            teamEn: '',
            points: 1000,
          ),
          DriverStanding(
            position: 2,
            driverKo: '다른 드라이버',
            driverEn: '',
            teamKo: '맥라렌',
            teamEn: '',
            points: 10,
          ),
        ]).archetype.title,
        '챔피언의 팬',
      );
      expect(of(_driverStandings).archetype.title, isNotEmpty);
    });

    test('unknown driver or team yields nothing, not a crash', () {
      final recap = buildSeasonRecap(
        results: _season(),
        driverStandings: const [],
        constructorStandings: const [],
        driverKo: '없는 드라이버',
        teamKo: '없는 팀',
      );
      expect(recap.isEmpty, isTrue);
    });
  });

  group('SeasonRecapScreen', () {
    Future<MyPicksController> picks(Map<String, Object> prefs) async {
      SharedPreferences.setMockInitialValues(prefs);
      return MyPicksController();
    }

    testWidgets('walks through the stories by tapping and ends on the summary', (
      tester,
    ) async {
      // 관람 설문은 건너뛴 상태 — 드라이버·팀 장만 나온다.
      final controller = await picks({
        'my_driver_code': 'HAM',
        'my_team_ko': '페라리',
        'recap_2026_setup_done': true,
      });
      await tester.pumpWidget(
        MaterialApp(
          home: SeasonRecapScreen(
            resultsRepository: _FakeResults(_season()),
            standingsRepository: _FakeStandings(),
            picksController: controller,
            autoPlay: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('올해 당신의 드라이버는'), findsOneWidget);
      expect(find.text(_ham), findsOneWidget);
      // 진행 중인 시즌은 범위를 밝힌다.
      expect(find.textContaining('3라운드까지'), findsWidgets);

      final size = tester.getSize(find.byType(Scaffold));
      Future<void> next() async {
        await tester.tapAt(Offset(size.width * 0.8, size.height * 0.6));
        await tester.pump();
      }

      await next();
      expect(find.text('드라이버 순위'), findsOneWidget);
      await next();
      expect(find.text('폴 포지션'), findsOneWidget);
      await next();
      // 레이스별 성적표(한 칸이 그랑프리 하나).
      expect(find.text('레이스마다 받아 든 성적'), findsOneWidget);
      await next();
      expect(find.text('가장 높이 올라간 레이스'), findsOneWidget);
      // 퀄리파잉 6위 → 레이스 2위 를 화살표 양쪽 칸으로 보여 준다.
      expect(find.text('P6'), findsOneWidget);
      expect(find.text('P2'), findsWidgets);
      await next();
      expect(find.text('시즌 흐름'), findsOneWidget);
      await next();
      expect(find.text('$_ham vs $_lec'), findsOneWidget);
      expect(find.text('레이스'), findsOneWidget);
      expect(find.text('퀄리파잉'), findsOneWidget);
      await next();
      expect(find.text('당신의 팬 유형'), findsOneWidget);
      await next();
      expect(find.text('올해 당신의 팀은'), findsOneWidget);
      await next();
      expect(find.text('더블 포디움'), findsOneWidget);
      await next();
      expect(find.textContaining('나의 2026 시즌'), findsOneWidget);

      // 왼쪽을 누르면 뒤로 간다.
      await tester.tapAt(Offset(size.width * 0.1, size.height * 0.6));
      await tester.pump();
      expect(find.text('더블 포디움'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('asks for a driver when no pick is set', (tester) async {
      final controller = await picks({});
      await tester.pumpWidget(
        MaterialApp(
          home: SeasonRecapScreen(
            resultsRepository: _FakeResults(_season()),
            standingsRepository: _FakeStandings(),
            picksController: controller,
            autoPlay: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('누구의 시즌을 돌아볼까요?'), findsOneWidget);
      expect(find.text('드라이버 고르기'), findsOneWidget);
    });

    testWidgets('shows a retry message when results are unavailable', (
      tester,
    ) async {
      final controller = await picks({'my_driver_code': 'HAM'});
      await tester.pumpWidget(
        MaterialApp(
          home: SeasonRecapScreen(
            resultsRepository: _FakeResults(null),
            standingsRepository: _FakeStandings(),
            picksController: controller,
            autoPlay: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('리캡을 불러오지 못했어요'), findsOneWidget);
    });
  });

  group('watch recap', () {
    test('reads the race length from the winner time', () {
      expect(parseRaceMinutes('1:27:39.624'), 88);
      expect(parseRaceMinutes('2:01:10.000'), 121);
      expect(parseRaceMinutes(null), isNull);
      expect(parseRaceMinutes('+5.118'), isNull);
    });

    test('adds up only the races the user kept selected', () {
      final results = _season();
      final all = completedRaces(results);
      expect(all.map((r) => r.id), ['australia-2026', 'china-2026', 'japan-2026']);

      final two = buildWatchRecap(
        results: results,
        selection: const WatchSelection(
          watchedRaceIds: {'australia-2026', 'japan-2026'},
          favoriteRaceId: 'japan-2026',
          attendedRaceIds: {'japan-2026'},
        ),
        distanceKmOf: (_) => 300,
      );
      // 우승자 기록이 없는 표라 레이스당 95분으로 본다.
      expect(two.racesWatched, 2);
      expect(two.racesTotal, 3);
      expect(two.minutes, 190);
      expect(two.minutesFloor, 190);
      expect(two.distanceKm, 600);
      expect(two.favoriteRaceKo, getRaceById('japan-2026')!.nameKo);
      expect(two.attendedRaceNames, [getRaceById('japan-2026')!.nameKo]);
      expect(
        two.dawnRaces,
        [
          'australia-2026',
          'japan-2026',
        ].where((id) => isDawnRace(getRaceById(id)!)).length,
      );
    });

    test('qualifying and practice toggles add their sessions', () {
      final results = _season();
      final race = getRaceById('australia-2026')!;
      final base = watchMinutesFor(
        race,
        results,
        includeQualifying: false,
        includePractice: false,
      );
      final withQuali = watchMinutesFor(
        race,
        results,
        includeQualifying: true,
        includePractice: false,
      );
      final everything = watchMinutesFor(
        race,
        results,
        includeQualifying: true,
        includePractice: true,
      );
      expect(base, 95);
      expect(withQuali, greaterThanOrEqualTo(base + 60));
      final practices = race.sessions.where((s) => s.id.startsWith('fp')).length;
      expect(everything, withQuali + practices * 60);
    });

    test('watching every race earns the full-season badge', () {
      final results = _season();
      final recap = buildWatchRecap(
        results: results,
        selection: WatchSelection(
          watchedRaceIds: completedRaces(results).map((r) => r.id).toSet(),
        ),
      );
      expect(recap.badgeTitle, '전 경기 완주');
    });

    test('attending in person takes over the badge', () {
      final results = _season();
      final ids = completedRaces(results).map((r) => r.id).toList();
      final one = buildWatchRecap(
        results: results,
        selection: WatchSelection(
          watchedRaceIds: ids.toSet(),
          attendedRaceIds: {ids.first},
        ),
      );
      expect(one.badgeTitle, '현장의 증인');
      expect(one.attendedRaceNames, hasLength(1));

      final all = buildWatchRecap(
        results: results,
        selection: WatchSelection(
          watchedRaceIds: ids.toSet(),
          attendedRaceIds: ids.toSet(),
        ),
      );
      // 테스트 시즌은 3경기 — 3곳 이상이면 순례자.
      expect(all.badgeTitle, ids.length >= 3 ? '서킷 순례자' : '현장의 증인');
    });

    test('practice sessions on top of every race earn their own badge', () {
      final results = _season();
      final recap = buildWatchRecap(
        results: results,
        selection: WatchSelection(
          watchedRaceIds: completedRaces(results).map((r) => r.id).toSet(),
          includePractice: true,
        ),
      );
      expect(recap.badgeTitle, '금요일부터 체커기까지');
    });
  });

  group('recap setup', () {
    testWidgets('asks which races were watched, then shows the personal pages', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'my_driver_code': 'HAM'});
      await tester.pumpWidget(
        MaterialApp(
          home: SeasonRecapScreen(
            resultsRepository: _FakeResults(_season()),
            standingsRepository: _FakeStandings(),
            picksController: MyPicksController(),
            autoPlay: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('어떤 레이스를'), findsOneWidget);
      // 기본은 전부 선택: 3개 × 95분 = 4시간 45분.
      expect(find.text('레이스 3개 · 약 4시간 45분'), findsOneWidget);

      // 한 경기를 빼면 합계가 바로 줄어든다.
      await tester.tap(find.text(getRaceById('china-2026')!.nameKo));
      await tester.pump();
      expect(find.text('레이스 2개 · 약 3시간 10분'), findsOneWidget);

      await tester.tap(find.text('다음'));
      await tester.pump();
      expect(find.textContaining('가장 좋았던 레이스'), findsOneWidget);
      // 안 본 레이스는 후보에 없다.
      expect(find.text(getRaceById('china-2026')!.nameKo), findsNothing);
      await tester.tap(find.text(getRaceById('japan-2026')!.nameKo));
      await tester.pump();
      await tester.tap(find.text('다음'));
      await tester.pump();
      expect(find.textContaining('직접 본'), findsOneWidget);
      await tester.tap(find.text('완료하고 리캡 보기'));
      await tester.pumpAndSettle();

      expect(find.text('올해 당신의 드라이버는'), findsOneWidget);
      final size = tester.getSize(find.byType(Scaffold));
      await tester.tapAt(Offset(size.width * 0.8, size.height * 0.6));
      await tester.pump();
      expect(find.text('올해 라이브로 챙겨본 시간'), findsOneWidget);
      expect(find.textContaining('190'), findsWidgets);

      // 선택은 저장돼서 다시 열면 설문 없이 바로 리캡이 나온다.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('recap_2026_setup_done'), isTrue);
      expect(prefs.getStringList('recap_2026_watched')!.toSet(), {
        'australia-2026',
        'japan-2026',
      });
      expect(prefs.getString('recap_2026_favorite'), 'japan-2026');
      expect(tester.takeException(), isNull);
    });

    testWidgets('skipping keeps the recap without personal pages', (tester) async {
      SharedPreferences.setMockInitialValues({'my_driver_code': 'HAM'});
      await tester.pumpWidget(
        MaterialApp(
          home: SeasonRecapScreen(
            resultsRepository: _FakeResults(_season()),
            standingsRepository: _FakeStandings(),
            picksController: MyPicksController(),
            autoPlay: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('건너뛰기'));
      await tester.pumpAndSettle();
      expect(find.text('올해 당신의 드라이버는'), findsOneWidget);
      final size = tester.getSize(find.byType(Scaffold));
      await tester.tapAt(Offset(size.width * 0.8, size.height * 0.6));
      await tester.pump();
      expect(find.text('드라이버 순위'), findsOneWidget);
    });
  });

  test('home recap card shows from the finale week until the next season', () {
    expect(isSeasonRecapVisible(DateTime(2026, 11, 30)), isFalse);
    expect(isSeasonRecapVisible(DateTime(2026, 12, 3)), isTrue);
    expect(isSeasonRecapVisible(DateTime(2027, 2, 28)), isTrue);
    // 끝은 날짜가 아니라 다음 시즌 개막 주말(2027-03-12 KST)에 묶여 있다.
    expect(isSeasonRecapVisible(DateTime(2027, 3, 1)), isTrue);
    expect(
      isSeasonRecapVisible(DateTime.parse('2027-03-11T23:00:00+09:00')),
      isTrue,
    );
    expect(
      isSeasonRecapVisible(DateTime.parse('2027-03-12T00:00:00+09:00')),
      isFalse,
    );
    // 홈 카드가 내려간 뒤에도 설정 화면 진입점은 남는다.
    expect(isSeasonRecapAvailable(DateTime(2026, 11, 30)), isFalse);
    expect(isSeasonRecapAvailable(DateTime(2027, 7, 1)), isTrue);
  });

  group('recap intro sheet', () {
    Future<bool?> show(WidgetTester tester, DateTime now) async {
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await maybeShowSeasonRecapIntro(
                  context,
                  now: now,
                  controller: MyPicksController(),
                );
              },
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      if (find.text('나중에').evaluate().isNotEmpty) {
        await tester.tap(find.text('나중에'));
        await tester.pumpAndSettle();
      }
      return result;
    }

    testWidgets('shows once during the recap window', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => maybeShowSeasonRecapIntro(
                context,
                now: DateTime(2026, 12, 3),
                controller: MyPicksController(),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text('2026 시즌 리캡이\n도착했어요'), findsOneWidget);
      await tester.tap(find.text('나중에'));
      await tester.pumpAndSettle();

      // 두 번째부터는 묻지 않는다 — 홈 카드가 남아 있다.
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text('지금 보기'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kSeasonRecapIntroShownKey), isTrue);
    });

    testWidgets('choosing 지금 보기 reports true', (tester) async {
      SharedPreferences.setMockInitialValues({});
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await maybeShowSeasonRecapIntro(
                  context,
                  now: DateTime(2026, 12, 3),
                  controller: MyPicksController(),
                );
              },
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('지금 보기'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });

    testWidgets('stays quiet outside the window', (tester) async {
      SharedPreferences.setMockInitialValues({});
      expect(await show(tester, DateTime(2026, 11, 20)), isFalse);
      final prefs = await SharedPreferences.getInstance();
      // 기간 밖에서는 기록도 남기지 않는다 — 12월에 떠야 한다.
      expect(prefs.getBool(kSeasonRecapIntroShownKey), isNull);
    });

    testWidgets('skips people who already opened the recap', (tester) async {
      SharedPreferences.setMockInitialValues({'recap_2026_setup_done': true});
      expect(await show(tester, DateTime(2026, 12, 3)), isFalse);
      expect(find.text('지금 보기'), findsNothing);
    });
  });

  testWidgets('home recap card is a hero with a call to action', (tester) async {
    SharedPreferences.setMockInitialValues({'my_driver_code': 'HAM'});
    final picks = MyPicksController();
    await picks.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeSeasonRecapCard(
            now: DateTime(2026, 12, 3),
            controller: picks,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('리캡 보기'), findsOneWidget);
    expect(find.textContaining('함께한 2026 시즌'), findsOneWidget);
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/models/genesis_follow.dart';
import 'package:fmk_app/services/wec_widget_payload.dart';

/// WEC 홈 위젯(일정 · MY WEC TEAM)에 넘기는 값. 키는 Android·iOS 네이티브 코드가
/// 문자열로 읽으므로 이름·형식이 바뀌면 여기서 먼저 깨져야 한다.
void main() {
  final bundled = GenesisFollowData.tryParse(
    jsonDecode(File('assets/genesis_follow.json').readAsStringSync()),
  )!;

  test('팔로우를 끈 기기는 안내만 그리게 wecFollowing 0 만 넘긴다', () {
    expect(buildWecWidgetData(following: false, data: bundled), {
      'wecFollowing': 0,
    });
    expect(buildWecWidgetData(following: true), {'wecFollowing': 0});
  });

  test('일정: 라운드 전체를 날짜(ymd)·종료 시각(초)과 함께 넘긴다', () {
    final values = buildWecWidgetData(
      following: true,
      data: bundled,
      teamId: 'genesis',
    );
    expect(values['wecFollowing'], 1);
    expect(values['wecSeason'], bundled.season);
    final rounds = (jsonDecode(values['wecRoundsJson']! as String) as List)
        .cast<Map<String, dynamic>>();
    expect(rounds, hasLength(bundled.rounds.length));
    final first = bundled.rounds.first;
    expect(rounds.first['round'], 1);
    expect(rounds.first['name'], first.nameKo);
    expect(rounds.first['date'], first.dateLabel);
    expect(
      rounds.first['ymd'],
      first.startDate.year * 10000 +
          first.startDate.month * 100 +
          first.startDate.day,
    );
    // 앱의 isOver 와 같은 경계(마지막 날 + 36시간), 초 단위.
    expect(
      rounds.first['overAt'],
      first.endDate.add(const Duration(hours: 36)).millisecondsSinceEpoch ~/
          1000,
    );
    // 2027 세션 시각은 아직 발표 전이다.
    expect(rounds.first['time'], '');
  });

  test('일정: 레이스 시작 시각은 기기 시간대의 요일·시각 문자열', () {
    final round = bundled.rounds.first;
    final data = GenesisFollowData(
      season: bundled.season,
      seriesKo: bundled.seriesKo,
      team: bundled.team,
      rounds: [
        WecRound(
          id: round.id,
          round: 1,
          nameKo: round.nameKo,
          startDate: DateTime.utc(2027, 3, 26),
          endDate: DateTime.utc(2027, 3, 28),
          // 3/28(일) 18:00 UTC = KST 3/29(월) 03:00.
          raceStart: DateTime.utc(2027, 3, 28, 18),
        ),
      ],
      news: const [],
    );
    final values = buildWecWidgetData(following: true, data: data);
    final rounds = jsonDecode(values['wecRoundsJson']! as String) as List;
    expect((rounds.single as Map)['time'], '월 03:00');
    expect(values['wecZoneLabel'], 'KST');
  });

  test('MY WEC TEAM: 제조사 순위·포인트·차 번호, 개막 전엔 지난 시즌 연도', () {
    final values = buildWecWidgetData(
      following: true,
      data: bundled,
      teamId: 'genesis',
    );
    final standing = bundled.standings!.manufacturers.firstWhere(
      (m) => m.manufacturerId == 'genesis',
    );
    expect(values['wecTeamNameEn'], 'Genesis');
    expect(values['wecTeamPos'], standing.position);
    expect(values['wecTeamPts'], wecPointsLabel(standing.points));
    expect(values['wecTeamStandingsSeason'], bundled.standings!.season);
    expect(values['wecTeamCars'], '#17 · #19');
    // Android 가 부호 있는 32비트 ARGB 로 읽는다(불투명 색은 음수).
    expect(values['wecTeamColor'], isNegative);
    // 2027 결과는 아직 없다.
    expect(values['wecTeamLast1Car'], '');
    expect(values['wecTeamLast2Pos'], '');
  });

  test('MY WEC TEAM: 지난 레이스 성적은 전체 결과에서 고른 팀의 두 대', () {
    final round = bundled.rounds.first;
    const classified = [
      WecClassifiedCar(
        number: '8',
        position: 1,
        entrant: 'Toyota Gazoo Racing',
        car: 'Toyota GR010',
        manufacturerId: 'toyota',
        drivers: [],
        time: '',
      ),
      WecClassifiedCar(
        number: '7',
        position: null,
        status: 'DNF',
        entrant: 'Toyota Gazoo Racing',
        car: 'Toyota GR010',
        manufacturerId: 'toyota',
        drivers: [],
        time: '',
      ),
    ];
    final data = GenesisFollowData(
      season: bundled.season,
      seriesKo: bundled.seriesKo,
      team: bundled.team,
      rounds: [
        WecRound(
          id: round.id,
          round: 1,
          nameKo: round.nameKo,
          startDate: round.startDate,
          endDate: round.endDate,
          classification: classified,
        ),
      ],
      news: const [],
      manufacturers: bundled.manufacturers,
      entries: bundled.entries,
    );
    final values = buildWecWidgetData(
      following: true,
      data: data,
      teamId: 'toyota',
      isDefaultTeam: false,
    );
    expect(values['wecTeamLastName'], round.nameKo);
    expect(values['wecTeamLast1Car'], '#8');
    expect(values['wecTeamLast1Pos'], 'P1');
    expect(values['wecTeamLast2Car'], '#7');
    expect(values['wecTeamLast2Pos'], 'DNF');
    // 순위표에 없는 팀은 순위 0·포인트 빈 값(위젯이 '–' 로 그린다).
    expect(values['wecTeamPos'], 0);
    expect(values['wecTeamPts'], '');
    expect(values['wecTeamStandingsSeason'], 0);
  });

  test('위젯 딥링크: wec → 허브, wecfollow → 설정', () {
    expect(fmkWidgetOpensWecHub(Uri.parse('fmkwidget://wec')), isTrue);
    expect(
      fmkWidgetOpensWecHub(Uri.parse('fmkwidget://wec?homeWidget')),
      isTrue,
    );
    expect(fmkWidgetOpensWecHub(Uri.parse('fmkwidget://wecfollow')), isFalse);
    expect(
      fmkWidgetOpensWecFollowSetting(Uri.parse('fmkwidget://wecfollow')),
      isTrue,
    );
    expect(fmkWidgetOpensWecHub(null), isFalse);
  });
}

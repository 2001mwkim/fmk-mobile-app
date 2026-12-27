import 'dart:convert';

import '../data/wec_manufacturers.dart';
import '../models/display_time.dart';
import '../models/genesis_follow.dart';

/// WEC 홈 위젯(일정 · MY WEC TEAM)에 넘기는 값. 키는 Android
/// `FmkWecWidgetProviders.kt` · iOS `FmkWecWidgets.swift` 와 문자열로 수동 동기화.
///
/// 일정은 '다음 라운드' 한 건이 아니라 **라운드 목록 전체**를 JSON 으로 넘긴다 —
/// 위젯은 앱을 열지 않아도 스스로 다시 그려지므로(Android 6시간 주기, iOS 타임라인),
/// 라운드가 끝난 뒤 다음 라운드로 넘어가는 것과 D-day 계산을 위젯이 직접 한다.
/// 날짜는 서킷 현지 달력 날짜라 epoch 가 아니라 `ymd`(20270326)로 넘기고,
/// 위젯이 기기의 오늘 날짜와 빼서 D-day 를 만든다(앱의 `WecRound.daysUntil` 과 같은 규칙).
Map<String, Object> buildWecWidgetData({
  required bool following,
  GenesisFollowData? data,
  String? teamId,
  bool isDefaultTeam = true,
}) {
  if (!following || data == null) {
    // 팔로우를 끈 기기: 위젯은 '앱에서 WEC 팔로우 켜기' 안내만 그린다.
    return const {'wecFollowing': 0};
  }

  final rounds = [
    for (final round in data.rounds)
      {
        'round': round.round,
        'name': round.nameKo,
        'circuit': round.circuitKo,
        'date': round.dateLabel,
        'ymd': _ymd(round.startDate),
        // 주말이 끝난 것으로 보는 시각(앱 `WecRound.isOver` 와 같은 +36시간).
        // 워치(arm64_32)가 읽을 일은 없지만 같은 이유로 초 단위 정수로 둔다
        // (밀리초는 32비트 Int 를 넘는다).
        'overAt':
            round.endDate
                .add(const Duration(hours: 36))
                .millisecondsSinceEpoch ~/
            1000,
        // 레이스 시작 시각('일 03:00')은 기기 시간대 문자열로 만들어 넘긴다(앱을 열 때
        // 갱신). 날짜는 서킷 현지 기준이라 요일을 함께 적는다 — 한국에선 다음 날일 수 있다.
        'time': round.raceStart == null
            ? ''
            : '${displayWeekdayKo(round.raceStart!)} '
                  '${formatDisplayTime(round.raceStart!)}',
      },
  ];

  final standing = data.standings?.manufacturers
      .where((m) => m.manufacturerId == teamId)
      .firstOrNull;
  final manufacturer = data.manufacturers
      .where((m) => m.id == teamId)
      .firstOrNull;
  final cars = [
    for (final entry in data.entries)
      if (entry.manufacturerId == teamId) entry.number,
  ];

  // 가장 최근에 그 팀 성적이 있는 라운드.
  WecRound? lastRound;
  var lastResults = const <WecCarResult>[];
  for (final round in data.rounds.reversed) {
    final results = round.teamResults(teamId, isDefaultTeam: isDefaultTeam);
    if (results.isNotEmpty) {
      lastRound = round;
      lastResults = results;
      break;
    }
  }

  final standingsSeason = data.standings?.season;
  return {
    'wecFollowing': 1,
    'wecSeason': data.season,
    'wecZoneLabel': displayZoneLabel(),
    'wecRoundsJson': jsonEncode(rounds),
    'wecTeamNameEn': manufacturer?.nameEn ?? '',
    'wecTeamNameKo': manufacturer?.nameKo ?? '',
    'wecTeamColor': wecManufacturerColor(teamId).toARGB32().toSigned(32),
    'wecTeamPos': standing?.position ?? 0,
    'wecTeamPts': standing == null ? '' : wecPointsLabel(standing.points),
    // 개막 전엔 순위가 지난 시즌 최종이다 — 위젯 킥커에 그 연도를 적는다.
    'wecTeamStandingsSeason': standing != null && standingsSeason != data.season
        ? (standingsSeason ?? 0)
        : 0,
    'wecTeamCars': cars.map((n) => '#$n').join(' · '),
    'wecTeamLastName': lastRound?.nameKo ?? '',
    // 4×2 오른쪽 칸은 두 줄이라 앞의 두 대만.
    for (var i = 0; i < 2; i++) ...{
      'wecTeamLast${i + 1}Car': i < lastResults.length
          ? '#${lastResults[i].car}'
          : '',
      'wecTeamLast${i + 1}Pos': i < lastResults.length
          ? (lastResults[i].position != null
                ? 'P${lastResults[i].position}'
                : (lastResults[i].status ?? 'DNF'))
          : '',
    },
  };
}

int _ymd(DateTime date) => date.year * 10000 + date.month * 100 + date.day;

/// 위젯 탭(fmkwidget://wec, 팔로우 전 위젯은 fmkwidget://wecfollow) → 둘 다 앱의
/// Via Endurance 홈(들어가는 것이 곧 팔로우를 켜는 것).
bool fmkWidgetOpensWecHub(Uri? uri) =>
    uri != null && uri.scheme == 'fmkwidget' && uri.host == 'wec';

bool fmkWidgetOpensWecFollowSetting(Uri? uri) =>
    uri != null && uri.scheme == 'fmkwidget' && uri.host == 'wecfollow';

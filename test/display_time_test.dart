import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/data/races.dart';
import 'package:fmk_app/models/display_time.dart';
import 'package:fmk_app/models/race_session.dart';
import 'package:fmk_app/screens/race_detail_screen.dart';
import 'package:fmk_app/services/fmk_home_widget_bridge.dart';
import 'package:fmk_app/theme/app_theme.dart';

/// 해외 기기처럼 표시 시간대를 바꿔 [body] 를 돌리고 KST 로 되돌린다
/// (기본값은 test/flutter_test_config.dart 가 KST 로 고정).
T _withOffset<T>(Duration offset, T Function() body) {
  final previous = debugDisplayUtcOffset;
  debugDisplayUtcOffset = offset;
  try {
    return body();
  } finally {
    debugDisplayUtcOffset = previous;
  }
}

void main() {
  final bahrain = getRaceById('bahrain-2027')!;
  final race = bahrain.sessions.last; // 현지 일 18:00 = 15:00Z = KST 월 00:00
  final fp1 = bahrain.sessions.first; // 11:30Z = KST 금 20:30

  test('한국 기기에서는 전과 같이 KST 로 보인다', () {
    expect(sessionDateLabel(bahrain, fp1), fp1.date);
    expect(sessionTimeLabel(bahrain, fp1), fp1.time);
    expect(sessionDateLabel(bahrain, race), '3.15 월');
    expect(sessionTimeLabel(bahrain, race), '00:00');
    expect(displayZoneLabel(), 'KST');
    expect(displayZoneNameKo(), '한국시간');
    // 모든 세션에서 데이터의 KST 원본 문자열과 같아야 한다.
    for (final r in allSeasonRaces) {
      for (final s in r.sessions) {
        expect(sessionDateLabel(r, s), s.date, reason: '${r.id} ${s.id}');
        expect(sessionTimeLabel(r, s), s.time, reason: '${r.id} ${s.id}');
      }
    }
  });

  test('해외 기기에서는 같은 세션을 그 시간대의 날짜·요일·시각으로 보여준다', () {
    // 런던 겨울(UTC): 레이스는 일요일 15:00.
    _withOffset(Duration.zero, () {
      expect(sessionDateLabel(bahrain, race), '3.14 일');
      expect(sessionTimeLabel(bahrain, race), '15:00');
      expect(sessionWeekdayLabel(bahrain, race), '일');
      expect(displayZoneLabel(), 'UTC');
    });
    // 뉴욕(UTC-4): 일요일 11:00, FP1 은 금요일 07:30.
    _withOffset(const Duration(hours: -4), () {
      expect(sessionDateLabel(bahrain, race), '3.14 일');
      expect(sessionTimeLabel(bahrain, race), '11:00');
      expect(sessionTimeLabel(bahrain, fp1), '07:30');
      expect(displayZoneLabel(), 'UTC-4');
      expect(displayZoneNameKo(), '현지 시간(UTC-4)');
    });
    // 30분 단위 시간대(인도 UTC+5:30).
    _withOffset(const Duration(hours: 5, minutes: 30), () {
      expect(sessionTimeLabel(bahrain, race), '20:30');
      expect(displayZoneLabel(), 'UTC+5:30');
    });
  });

  test('시간대를 바꿔도 세션의 실제 시각과 진행 판정은 그대로다', () {
    final start = getSessionDate(bahrain, race);
    final shifted = _withOffset(
      const Duration(hours: -8),
      () => getSessionDate(bahrain, race),
    );
    expect(shifted.toUtc(), start.toUtc());
    expect(start.toUtc(), DateTime.utc(2027, 3, 14, 15));
    _withOffset(const Duration(hours: -8), () {
      expect(
        getSessionStatus(
          bahrain,
          race,
          start.add(const Duration(minutes: 5)),
        ),
        SessionStatus.live,
      );
    });
  });

  test('D-day 는 사용자의 달력 날짜로 센다', () {
    // 레이스 시작 12시간 전(03:00Z). 한국: 일 12:00 → 레이스 월 00:00 이라 D-1.
    // 런던: 일 03:00 → 같은 일요일 15:00 이라 D-0. 뉴욕: 토 23:00 → 일 11:00 이라 D-1.
    final now = getSessionDate(bahrain, race).subtract(const Duration(hours: 12));
    expect(getDaysUntilRace(bahrain, now), 1);
    _withOffset(Duration.zero, () {
      expect(getDaysUntilRace(bahrain, now), 0);
    });
    _withOffset(const Duration(hours: -4), () {
      expect(getDaysUntilRace(bahrain, now), 1);
    });
  });

  test('위젯 일정 행과 날짜 범위도 기기 시간대를 따른다', () {
    final now = DateTime.parse('2027-03-01T12:00:00+09:00');
    final kst = buildFmkHomeWidgetPayload(now: now);
    expect(kst.sessions.last.date, '3.15 월');
    expect(kst.sessions.last.time, '00:00');
    expect(kst.scheduleDateRange, '3월 12일 – 15일');

    _withOffset(const Duration(hours: 1), () {
      final lisbon = buildFmkHomeWidgetPayload(now: now);
      expect(lisbon.sessions.first.date, '3.12 금');
      expect(lisbon.sessions.first.time, '12:30');
      expect(lisbon.sessions.last.date, '3.14 일');
      expect(lisbon.sessions.last.time, '16:00');
      expect(lisbon.scheduleDateRange, '3월 12일 – 14일');
      // 다음 세션 판정은 절대 시각이라 그대로다.
      expect(lisbon.sessionHighlightIndex, kst.sessionHighlightIndex);
    });
  });

  testWidgets('GP 상세의 세션 일정은 기기 시간대의 날짜로 묶인다', (tester) async {
    tester.view.physicalSize = const Size(800, 4200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final previous = debugDisplayUtcOffset;
    addTearDown(() => debugDisplayUtcOffset = previous);

    // 뉴욕(UTC-4): 스프린트 퀄리파잉(15:30Z)이 KST 로는 토요일 00:30 이지만
    // 현지에서는 금요일 11:30 이다.
    debugDisplayUtcOffset = const Duration(hours: -4);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: RaceDetailScreen(race: bahrain),
      ),
    );
    await tester.pump();

    expect(find.text('11:30'), findsOneWidget); // 스프린트 퀄리파잉
    expect(find.text('07:30'), findsOneWidget); // FP1
    expect(find.text('00:30'), findsNothing); // KST 원본 시각은 나오지 않는다
    expect(find.text('3.15 월'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

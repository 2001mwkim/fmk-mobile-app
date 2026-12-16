import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/app.dart';
import 'package:fmk_app/data/season.dart';
import 'package:fmk_app/screens/settings_screen.dart';

void main() {
  testWidgets('bottom tabs, race detail, and settings navigation work', (
    tester,
  ) async {
    await tester.pumpWidget(const FmkApp(runStartupPrompts: false));

    expect(find.text('Via Formula'), findsOneWidget);
    // 정보 없는 눈썹 문구는 2026-10 디자인 정리에서 뺐다.
    expect(find.text('F1 관련 정보를 내 손안에'), findsNothing);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    expect(find.byIcon(Icons.notifications_outlined), findsWidgets);
    expect(find.text('홈'), findsWidgets);
    expect(find.text('일정'), findsOneWidget);
    expect(find.text('순위'), findsOneWidget);
    expect(find.text('라이브'), findsOneWidget);
    // 히어로 상태 캡션은 시점에 따라 '다음 그랑프리', (주말 중) '이번 주말',
    // (마지막 GP 가 끝난 오프시즌) '시즌 종료'.
    expect(
      find.text('다음 그랑프리').evaluate().isNotEmpty ||
          find.text('이번 주말').evaluate().isNotEmpty ||
          // 시즌이 끝난 뒤(12월~개막 전)에는 시즌 종료 히어로.
          find.text('$kSeason 시즌 종료').evaluate().isNotEmpty,
      isTrue,
    );
    // 주말 일정은 히어로 카드에 통합됨(별도 '이번 주말 일정' 카드 제거).
    expect(find.text('이번 주말 일정'), findsNothing);
    expect(find.text('한국 시간 (KST) 기준'), findsNothing);
    // 홈 하단: 챔피언십 순위 미리보기(드라이버·컨스트럭터) + 빠른 설정.
    expect(
      find.text('챔피언십 순위').evaluate().isNotEmpty ||
          find.textContaining('최종 순위').evaluate().isNotEmpty,
      isTrue,
    );
    expect(find.text('드라이버'), findsWidgets);
    expect(find.text('컨스트럭터'), findsWidgets);
    expect(find.text('위젯 추가'), findsOneWidget);

    await tester.tap(find.text('일정'));
    await tester.pumpAndSettle();
    expect(find.text('시즌 캘린더'), findsOneWidget);
    expect(find.text('다가오는 그랑프리'), findsOneWidget);
    expect(find.text('전체'), findsOneWidget);
    expect(find.text('예정'), findsWidgets);
    expect(find.text('진행중'), findsWidgets);
    expect(find.text('종료'), findsWidgets);

    // 지난 시즌으로 넘겨 끝난 그랑프리의 상세(결과 포함)를 연다 — 현재 시즌은
    // 실제 시계에 따라 끝난 그랑프리가 없을 수 있다.
    expect(find.text('$kSeason SEASON'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('calendar-season-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('${kSeason - 1} SEASON'), findsOneWidget);
    expect(find.text('${kSeason - 1} 시즌 그랑프리'), findsOneWidget);
    expect(find.text('다가오는 그랑프리'), findsNothing);
    await tester.tap(find.text('호주 그랑프리'));
    await tester.pumpAndSettle();
    expect(find.text('일정으로'), findsOneWidget);
    expect(find.text('레이스 결과'), findsOneWidget);
    // '레이스 시작' 박스는 제거됨(세션 일정 카드가 동일 정보를 담음).
    await tester.scrollUntilVisible(find.text('세션 일정'), 200);
    expect(find.text('세션 일정'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('서킷 정보'), 200);
    expect(find.text('서킷 정보'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Circuit layouts: F1DB (CC BY 4.0)'),
      200,
    );
    expect(find.text('Circuit layouts: F1DB (CC BY 4.0)'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.text('순위'));
    await tester.pumpAndSettle();
    expect(find.text('챔피언십 순위'), findsOneWidget);
    expect(find.text('키미 안토넬리'), findsOneWidget);
    await tester.tap(find.text('컨스트럭터'));
    await tester.pumpAndSettle();
    expect(find.text('키미 안토넬리'), findsNothing);
    expect(find.text('메르세데스'), findsWidgets);

    // 소식 탭을 라이브 센터로 교체했다. 비라이브 때는 다음 세션과
    // 세션 중 제공될 핵심 데이터를 한 패널에서 안내한다.
    await tester.tap(find.text('라이브'));
    await tester.pumpAndSettle();
    expect(find.text('직관'), findsNothing);
    expect(find.text('라이브 센터'), findsOneWidget);
    // 시즌이 끝난 뒤에는 '다음 라이브' 대신 '시즌 종료' + 다음 시즌 개막전.
    expect(
      find.text('다음 라이브').evaluate().isNotEmpty ||
          find.text('시즌 종료').evaluate().isNotEmpty,
      isTrue,
    );
    // 비라이브에도 실시간 순위/날씨/레이스 컨트롤의 정보 구조를 유지한다.
    expect(find.text('실시간 순위'), findsOneWidget);
    expect(find.text('트랙 & 날씨'), findsOneWidget);
    expect(find.text('레이스 컨트롤'), findsOneWidget);

    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
    await tester.fling(find.byType(ListView).first, const Offset(0, 800), 1000);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-notification-button')));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationSettingsScreen), findsOneWidget);
    expect(find.text('프랙티스'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-settings-button')));
    await tester.pumpAndSettle();
    expect(find.text('설정'), findsWidgets);
    expect(find.text('일정 관리'), findsNothing);
    expect(find.text('캘린더에 추가'), findsNothing);
    expect(find.text('MY PICKS'), findsOneWidget);
    expect(find.text('알림 설정'), findsNothing);
    // 채널 정리: 제휴=이메일, 제보=인스타 DM(별도 인스타 행은 제거됨).
    await tester.scrollUntilVisible(find.text('오류 제보 / 기능 제안'), 200);
    expect(find.text('오류 제보 / 기능 제안'), findsOneWidget);
    expect(find.text('문의는 인스타그램 DM으로 보내주세요'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('F1DB · CC BY 4.0'), 200);
    expect(find.text('F1DB · CC BY 4.0'), findsOneWidget);
    // 설정 최하단 개인정보 처리방침 링크
    await tester.scrollUntilVisible(find.text('개인정보 처리방침'), 200);
    expect(find.text('개인정보 처리방침'), findsOneWidget);
    // 비공식 앱·상표 고지(App Store 5.2.1 대비) — 앱 정보 카드 하단.
    await tester.scrollUntilVisible(find.text(kUnofficialAppNotice), 200);
    expect(find.text(kUnofficialAppNotice), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/models/standing.dart';
import 'package:fmk_app/screens/settings_screen.dart';
import 'package:fmk_app/services/fmk_home_widget_bridge.dart';
import 'package:fmk_app/services/standings_repository.dart';
import 'package:fmk_app/theme/app_theme.dart';
import 'package:fmk_app/widgets/home_quick_actions_card.dart';
import 'package:fmk_app/widgets/home_standings_card.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(body: Center(child: child)),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('HomeStandingsCard', () {
    // 제목이 시즌 종료 여부에 따라 바뀌므로 시즌 중 시각으로 고정한다.
    final seasonNow = DateTime.parse('2027-06-01T12:00:00+09:00');

    testWidgets('개막전이 끝나기 전에는 지난 시즌 최종 순위로 부른다', (tester) async {
      await pump(
        tester,
        HomeStandingsCard(
          now: DateTime.parse('2026-12-16T12:00:00+09:00'),
          repository: _FakeStandingsRepo(null),
        ),
      );

      expect(find.text('2026 최종 순위'), findsOneWidget);
      expect(find.text('챔피언십 순위'), findsNothing);
    });

    testWidgets('서버 순위로 TOP 3와 변동(▲/▼)을 표시한다', (tester) async {
      await pump(
        tester,
        HomeStandingsCard(
          now: seasonNow,
          repository: _FakeStandingsRepo(
            StandingsSnapshot(
              driverStandings: const [
                DriverStanding(
                  position: 1,
                  driverKo: '드라이버A',
                  driverEn: 'A',
                  teamKo: '메르세데스',
                  teamEn: 'Mercedes',
                  points: 200,
                  positionChange: 0,
                ),
                DriverStanding(
                  position: 2,
                  driverKo: '드라이버B',
                  driverEn: 'B',
                  teamKo: '페라리',
                  teamEn: 'Ferrari',
                  points: 180.5,
                  positionChange: 2,
                ),
                DriverStanding(
                  position: 3,
                  driverKo: '드라이버C',
                  driverEn: 'C',
                  teamKo: '맥라렌',
                  teamEn: 'McLaren',
                  points: 150,
                  positionChange: -1,
                ),
                DriverStanding(
                  position: 4,
                  driverKo: '표시 안 됨',
                  driverEn: 'D',
                  teamKo: '윌리엄스',
                  teamEn: 'Williams',
                  points: 90,
                ),
              ],
              constructorStandings: const [],
            ),
          ),
        ),
      );

      expect(find.text('챔피언십 순위'), findsOneWidget);
      expect(find.text('드라이버A'), findsOneWidget);
      expect(find.text('드라이버B'), findsOneWidget);
      expect(find.text('드라이버C'), findsOneWidget);
      expect(find.text('표시 안 됨'), findsNothing);
      // 홈 미니 카드는 변동(▲/▼) 없이 순위·팀컬러·포인트만 보여준다
      // (변동 표시는 순위 탭 담당 — 나란히 2열 리디자인에서 제거됨).
      expect(find.text('▲2'), findsNothing);
      expect(find.text('180.5'), findsOneWidget);
    });

    testWidgets('서버 실패 시 번들 정적 순위를 그대로 보여준다', (tester) async {
      await pump(
        tester,
        HomeStandingsCard(now: seasonNow, repository: _FakeStandingsRepo(null)),
      );

      // 번들 순위는 지난 시즌 최종이다 — 시즌 중이어도 그렇게 적는다(표와 문구가 어긋나지 않게).
      expect(find.text('2026 최종 순위'), findsOneWidget);
      // 정적 데이터 선두(순위 탭과 같은 출처).
      expect(find.text('키미 안토넬리'), findsOneWidget);
    });

    testWidgets('카드를 탭하면 순위 탭 콜백이 호출된다', (tester) async {
      var opened = false;
      await pump(
        tester,
        HomeStandingsCard(
          now: seasonNow,
          repository: _FakeStandingsRepo(null),
          onOpenStandings: () => opened = true,
        ),
      );

      await tester.tap(find.text('2026 최종 순위'));
      expect(opened, isTrue);
    });
  });

  group('HomeQuickActionsCard', () {
    testWidgets('알림 설정을 탭하면 알림 전용 화면으로 이동한다', (tester) async {
      await pump(tester, const HomeQuickActionsCard());

      expect(find.text('위젯 추가'), findsOneWidget);
      await tester.tap(find.text('알림 설정'));
      await tester.pumpAndSettle();

      expect(find.byType(NotificationSettingsScreen), findsOneWidget);
    });

    testWidgets('위젯 추가를 누르면 위젯 종류를 선택하는 시트가 뜬다', (tester) async {
      String? requested;
      await pump(
        tester,
        HomeQuickActionsCard(
          pinRequester: (name) async {
            requested = name;
            return true;
          },
        ),
      );

      await tester.tap(find.text('위젯 추가'));
      await tester.pumpAndSettle();

      expect(find.text('추가할 위젯 선택'), findsOneWidget);
      expect(find.text('일정 위젯'), findsOneWidget);
      expect(find.text('라이브 · 결과 위젯'), findsNothing);
      expect(find.text('드라이버 순위 위젯'), findsOneWidget);
      expect(find.text('컨스트럭터 순위 위젯'), findsOneWidget);

      await tester.tap(find.text('드라이버 순위 위젯'));
      await tester.pumpAndSettle();

      expect(requested, fmkStandingsWidgetProviderQualifiedName);
      expect(find.byType(SnackBar), findsNothing); // 성공 → 안내 불필요
    });

    testWidgets('pin 미지원이면 수동 추가 안내 스낵바를 띄운다', (tester) async {
      await pump(
        tester,
        HomeQuickActionsCard(pinRequester: (_) async => false),
      );

      await tester.tap(find.text('위젯 추가'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('일정 위젯'));
      await tester.pumpAndSettle();

      expect(find.textContaining('홈 화면을 길게 눌러'), findsOneWidget);
    });
  });
}

class _FakeStandingsRepo implements StandingsRepository {
  _FakeStandingsRepo(this.snapshot);

  final StandingsSnapshot? snapshot;

  @override
  Future<StandingsSnapshot?> fetchLatest() async => snapshot;
}

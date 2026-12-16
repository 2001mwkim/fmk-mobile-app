import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fmk_app/models/standing.dart';
import 'package:fmk_app/services/my_picks_controller.dart';
import 'package:fmk_app/theme/app_theme.dart';
import 'package:fmk_app/widgets/home_my_picks_card.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
    'home picks update immediately and handle team-only and missing standings',
    (tester) async {
      final controller = MyPicksController();
      await controller.load();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: HomeMyPicksCard(
                controller: controller,
                drivers: const [
                  DriverStanding(
                    position: 4,
                    driverKo: '샤를 르클레르',
                    driverEn: 'Charles Leclerc',
                    teamKo: '페라리',
                    teamEn: 'Ferrari',
                    points: 120,
                  ),
                ],
                teams: const [
                  ConstructorStanding(
                    position: 2,
                    teamKo: '페라리',
                    teamEn: 'Ferrari',
                    points: 250,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('응원하는 드라이버와 팀'), findsOneWidget);
      await controller.saveTeam('페라리');
      await tester.pumpAndSettle();
      expect(find.text('2위 · 250 PT'), findsOneWidget);
      expect(find.text('샤를 르클레르'), findsNothing);
      await controller.saveDriver('LEC');
      await tester.pumpAndSettle();
      expect(find.text('4위 · 120 PT'), findsOneWidget);
      await controller.saveDriver('TSU');
      await tester.pumpAndSettle();
      expect(find.text('유키 츠노다'), findsOneWidget);
      expect(find.text('순위 데이터 준비 중'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('picks fit a narrow screen with large text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = MyPicksController();
    await controller.load();
    await controller.saveDriver('BOR');
    await controller.saveTeam('애스턴 마틴');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: HomeMyPicksCard(
              controller: controller,
              drivers: const [],
              teams: const [],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('가브리엘 보르톨레토'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

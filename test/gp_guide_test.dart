import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/data/circuit_info.dart';
import 'package:fmk_app/data/gp_guides.dart';
import 'package:fmk_app/data/race_results.dart';
import 'package:fmk_app/data/races.dart';
import 'package:fmk_app/models/race.dart';
import 'package:fmk_app/screens/race_detail_screen.dart';
import 'package:fmk_app/theme/app_theme.dart';

Race _race(String id) => getRaceById(id)!;

Future<void> _pumpDetail(WidgetTester tester, Race race) async {
  // 상세 페이지 카드 전부가 빌드되도록 세로로 긴 화면을 쓴다(ListView lazy).
  tester.view.physicalSize = const Size(800, 4200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: RaceDetailScreen(race: race),
    ),
  );
  await tester.pump();
}

void main() {
  group('gp_guides 데이터 정합성', () {
    test('모든 그랑프리에 가이드가 있다', () {
      // 가이드는 처음 만든 2026 시즌 raceId 로 저장돼 있다.
      for (final race in previousSeasonRaces) {
        expect(
          gpGuideByRaceId.containsKey(race.id),
          isTrue,
          reason: '${race.id} 의 관전 가이드가 없다',
        );
      }
      // 반대로 달력에 없는 raceId 가 가이드에 남아 있지 않아야 한다.
      final raceIds = allSeasonRaces.map((r) => r.id).toSet();
      for (final id in gpGuideByRaceId.keys) {
        expect(raceIds.contains(id), isTrue, reason: '$id 는 달력에 없는 가이드 키');
      }
    });

    test('traits 는 1~5, 타이어는 C1~C5, 우승자는 최신 연도 먼저', () {
      final compound = RegExp(r'^C[1-5]$');
      gpGuideByRaceId.forEach((id, guide) {
        final traits = guide.traits;
        if (traits != null) {
          for (final level in [
            traits.downforce,
            traits.tyreStress,
            traits.overtaking,
          ]) {
            expect(level, inInclusiveRange(1, 5), reason: '$id traits');
          }
        }
        final tyres = guide.tyres;
        if (tyres != null) {
          for (final c in [tyres.hard, tyres.medium, tyres.soft]) {
            expect(compound.hasMatch(c), isTrue, reason: '$id tyre $c');
          }
        }
        for (var i = 1; i < guide.recentWinners.length; i++) {
          expect(
            guide.recentWinners[i].year,
            lessThan(guide.recentWinners[i - 1].year),
            reason: '$id 우승자 정렬',
          );
        }
      });
    });

    test('취소 그랑프리에는 타이어 할당이 없다', () {
      for (final race in allSeasonRaces.where((r) => r.isCancelled)) {
        expect(gpGuideByRaceId[race.id]?.tyres, isNull, reason: race.id);
      }
    });
  });

  group('같은 서킷의 다음 시즌 가이드', () {
    test('타이어는 비우고 그 사이 열린 대회 우승자를 맨 앞에 넣는다', () {
      final base = getGpGuide('italy-2026')!;
      final next = getGpGuide('italy-2027')!;

      expect(next.tyres, isNull); // 컴파운드는 시즌마다 새로 발표된다
      expect(next.watchPoints, base.watchPoints);
      expect(next.lapRecord?.time, base.lapRecord?.time);
      expect(next.recentWinners.length, lessThanOrEqualTo(3));
      final winner2026 = getRaceResults('italy-2026')!.first;
      expect(next.recentWinners.first.year, 2026);
      expect(next.recentWinners.first.driverKo, winner2026.driverKo);
      for (var i = 1; i < next.recentWinners.length; i++) {
        expect(
          next.recentWinners[i].year,
          lessThan(next.recentWinners[i - 1].year),
        );
      }
    });

    test('끝난 그랑프리는 자기 대회 우승자가 맨 앞에 온다', () {
      final guide = getGpGuide('italy-2026')!;
      expect(guide.recentWinners.length, 3);
      expect(guide.recentWinners.first.year, 2026);
      expect(
        guide.recentWinners.first.driverKo,
        getRaceResults('italy-2026')!.first.driverKo,
      );
      // 타이어 같은 나머지 항목은 그대로다.
      expect(guide.tyres, isNotNull);
      // 처음 열린 서킷(마드리드)도 2026 우승자 한 줄이 생긴다.
      expect(getGpGuide('spain-2026')!.recentWinners.single.year, 2026);
    });

    test('서킷이 바뀐 바레인: 2027 상세에 세팡에서 열린 2026 우승자가 꼬리표와 함께', () {
      final winners = getGpGuide('bahrain-2027')!.recentWinners;
      expect(winners.map((w) => w.year), [2026, 2025, 2024]);
      expect(winners.first.driverKo, getRaceResults('bahrain')!.first.driverKo);
      expect(winners.first.noteKo, '세팡 개최');
      expect(winners[1].noteKo, isNull);
      expect(getGpGuide('bahrain')!.recentWinners.first.noteKo, '세팡 개최');
    });

    test('2026 에 취소된 대회는 우승자를 더하지 않고 통산 개최도 그대로다', () {
      expect(
        getGpGuide('saudi-arabia-2027')!.recentWinners.first.year,
        getGpGuide('saudi-arabia')!.recentWinners.first.year,
      );
      expect(
        getCircuitInfo('saudi-arabia-2027')?.totalRacesHeld,
        getCircuitInfo('saudi-arabia')?.totalRacesHeld,
      );
      expect(
        getCircuitInfo('italy-2027')!.totalRacesHeld,
        getCircuitInfo('italy-2026')!.totalRacesHeld! + 1,
      );
    });

    test('2027 에 새로 들어온 서킷은 자기 id 로 가이드·서킷 정보를 갖는다', () {
      for (final id in ['bahrain-2027', 'portugal-2027', 'turkey-2027']) {
        final guide = getGpGuide(id);
        expect(guide, isNotNull, reason: id);
        // 타이어는 피렐리 발표 뒤 원격 tyres.json 이 채운다.
        expect(guide!.tyres, isNull, reason: id);
        expect(guide.lapRecord, isNotNull, reason: id);
        expect(guide.recentWinners, isNotEmpty, reason: id);
        expect(guide.watchPoints.length, greaterThanOrEqualTo(3), reason: id);
        final info = getCircuitInfo(id);
        expect(info?.laps, isNotNull, reason: id);
        expect(
          File('assets/circuits/$id.svg').existsSync(),
          isTrue,
          reason: '$id 서킷 SVG',
        );
      }
      // 사키르 데이터가 2026 세팡 개최분('bahrain')과 섞이지 않는다.
      expect(getCircuitInfo('bahrain-2027')!.lengthKm, 5.412);
      expect(getCircuitInfo('bahrain')!.lengthKm, 5.543);
    });

    testWidgets('새 서킷 상세 화면에 관전 가이드가 그려진다', (tester) async {
      await _pumpDetail(tester, _race('portugal-2027'));

      expect(find.text('포르투갈 그랑프리'), findsWidgets);
      expect(find.text('세션 일정'), findsOneWidget);
      expect(find.text('관전 가이드'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('관전 가이드 카드', () {
    testWidgets('타이어·특성·관전 포인트·우승자·랩 레코드가 렌더된다', (tester) async {
      await _pumpDetail(tester, _race('italy-2026'));

      expect(find.text('관전 가이드'), findsOneWidget);
      expect(find.text('타이어 컴파운드'), findsOneWidget);
      expect(find.text('소프트'), findsOneWidget);
      expect(find.text('C5'), findsOneWidget);
      expect(find.text('서킷 특성'), findsOneWidget);
      expect(find.text('추월 난이도'), findsOneWidget);
      expect(find.text('관전 포인트'), findsOneWidget);
      expect(find.text('최근 우승자'), findsOneWidget);
      expect(find.text('샤를 르클레르'), findsOneWidget); // 2024 몬자 우승
      // 서킷 정보 카드의 랩 레코드(2025 노리스).
      expect(find.text('랩 레코드'), findsOneWidget);
      expect(find.text('1:20.901'), findsOneWidget);
    });

    testWidgets('타이어 미발표 라운드는 발표 예정 문구를 보여준다', (tester) async {
      await _pumpDetail(tester, _race('qatar-2026'));

      expect(find.text('피렐리 발표 예정'), findsOneWidget);
      expect(find.text('소프트'), findsNothing);
    });

    testWidgets('취소 그랑프리는 타이어 섹션 없이 가이드만 보여준다', (tester) async {
      await _pumpDetail(tester, _race('saudi-arabia'));

      expect(find.text('관전 가이드'), findsOneWidget);
      expect(find.text('타이어 컴파운드'), findsNothing);
      expect(find.text('피렐리 발표 예정'), findsNothing);
      expect(find.text('최근 우승자'), findsOneWidget);
    });

    testWidgets('신규 서킷(마드리드)은 첫 대회의 우승자·랩 레코드 한 줄씩만', (tester) async {
      await _pumpDetail(tester, _race('spain-2026'));

      expect(find.text('관전 가이드'), findsOneWidget);
      // 대회가 끝난 뒤라 그 대회(2026) 우승자가 유일한 줄이다.
      expect(find.text('최근 우승자'), findsOneWidget);
      expect(find.text('2025'), findsNothing);
      expect(find.text('랩 레코드'), findsOneWidget);
      expect(find.textContaining('1:35.587'), findsOneWidget);
    });
  });
}

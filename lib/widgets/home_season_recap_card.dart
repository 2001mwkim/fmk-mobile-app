import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/drivers.dart';
import '../data/races.dart';
import '../data/season.dart';
import '../data/team_colors.dart';
import '../screens/season_recap_screen.dart';
import '../services/my_picks_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'season_recap_intro_sheet.dart';

/// 홈의 시즌 리캡 진입 카드(2026-12).
///
/// 시즌이 끝나는 주부터 다음 시즌 개막 전까지만 보인다([isSeasonRecapVisible]).
/// 리캡 화면과 같은 "검정 + 팀 컬러 빛" 표면이라 테마와 무관하게 같은 색이다.
class HomeSeasonRecapCard extends StatelessWidget {
  const HomeSeasonRecapCard({super.key, required this.now, this.controller});

  final DateTime now;

  /// 테스트 주입용. 기본은 전역 [myPicksController].
  final MyPicksController? controller;

  @override
  Widget build(BuildContext context) {
    if (!isSeasonRecapVisible(now)) return const SizedBox.shrink();
    final picks = controller ?? myPicksController;
    return ListenableBuilder(
      listenable: picks,
      builder: (context, _) {
        final code = picks.picks.driverCode;
        final name = code == null ? null : driverNameKoByCode[code];
        final teamKo = picks.picks.teamKo;
        final accent = teamKo != null && teamKo.isNotEmpty
            ? getTeamColor(teamKo)
            : (code == null ? AppColors.red : liveDriverAccent(code));
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: Colors.black,
            borderRadius: AppRadius.cardBorder,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => openSeasonRecap(context, controller: controller),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-1, -1.2),
                    radius: 1.8,
                    colors: [accent.withValues(alpha: 0.7), Colors.black],
                  ),
                ),
                child: Stack(
                  children: [
                    // 리캡 화면과 같은 큰 TLA 워터마크 — 사진 없이도 "내 것"으로 보이게.
                    // (홈에 사진을 쓰면 출처 표기 줄이 카드마다 붙어야 해서 뺐다.)
                    if (code != null)
                      Positioned(
                        right: -8,
                        bottom: -26,
                        child: IgnorePointer(
                          child: Text(
                            code,
                            style: TextStyle(
                              color: AppColors.pureWhite.withValues(alpha: 0.09),
                              fontSize: 112,
                              fontWeight: FontWeight.w700,
                              height: 1.0,
                              letterSpacing: -4,
                            ),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '2026 SEASON RECAP',
                            style: AppType.caption.copyWith(
                              color: AppColors.pureWhite.withValues(alpha: 0.7),
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            name == null
                                ? '나의 2026 시즌을\n돌아보세요'
                                : '$name${_withParticle(name)}\n함께한 2026 시즌',
                            style: AppType.largeTitle.copyWith(
                              color: AppColors.pureWhite,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            name == null
                                ? '드라이버를 고르면 바로 볼 수 있어요'
                                : '우승, 최고의 순간, 챙겨본 시간까지',
                            style: AppType.subhead.copyWith(
                              color: AppColors.pureWhite.withValues(alpha: 0.75),
                            ),
                          ),
                          const SizedBox(height: 16),
                          // 카드 전체가 눌리지만, 누를 수 있다는 걸 알리는 표시가 필요하다.
                          Container(
                            padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                            decoration: BoxDecoration(
                              color: AppColors.pureWhite,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '리캡 보기',
                                  style: AppType.subhead.copyWith(
                                    color: Colors.black,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.play_arrow_rounded,
                                  color: Colors.black,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 리캡 화면을 전체 화면으로 연다(홈 카드와 '도착했어요' 안내가 함께 쓴다).
Future<void> openSeasonRecap(
  BuildContext context, {
  MyPicksController? controller,
}) {
  // 리캡을 한 번이라도 열었으면 "도착했어요" 안내는 뒷북이다. 시작 직후 업데이트
  // 확인을 기다리는 몇 초 사이에 홈 카드를 누르면 안내 시트가 리캡 위에 뜨던 문제.
  unawaited(
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setBool(kSeasonRecapIntroShownKey, true),
    ),
  );
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => SeasonRecapScreen(picksController: controller),
    ),
  );
}

/// 이름 뒤 조사 '과/와' — 마지막 글자에 받침이 있으면 '과'(해밀턴과, 르클레르와).
String _withParticle(String word) {
  if (word.isEmpty) return '와';
  final code = word.runes.last;
  if (code < 0xAC00 || code > 0xD7A3) return '와';
  return (code - 0xAC00) % 28 == 0 ? '와' : '과';
}

/// 리캡 카드를 띄우는 기간: 시즌 마지막 그랑프리 주간(12/1)부터 다음 시즌 개막
/// 주말이 시작되기 전까지. 시즌 중에는 "지금까지의 리캡"이 스포일러 없이도
/// 어색해서 숨긴다. 끝을 날짜로 박지 않고 개막전 일정에 묶은 이유는 개막이
/// 3월 초든 중순이든 홈 맨 위 자리를 새 시즌 히어로에 제때 내주기 위함이다
/// (개막전 정보가 없으면 예전 규칙대로 3/1). 그 뒤에도 리캡은 설정 화면에서
/// 계속 열 수 있다.
bool isSeasonRecapVisible(DateTime now) {
  DateTime? opening;
  for (final race in racesOfSeason(kRecapSeason + 1)) {
    if (race.isCancelled) continue;
    opening = DateTime.parse('${race.startDate}T00:00:00+09:00');
    break;
  }
  final end = opening ?? DateTime(kRecapSeason + 1, 3, 1);
  return isSeasonRecapAvailable(now) && now.isBefore(end);
}

/// 리캡을 열 수 있는 기간(끝 없음). 홈 카드는 개막과 함께 내려가지만 리캡 자체는
/// 설정 화면에 남긴다 — 사용자가 넣은 사진·직관 기록이 기기에 저장돼 있어서
/// 진입점을 없애면 그 기록을 다시 볼 길이 사라진다.
bool isSeasonRecapAvailable(DateTime now) {
  return !now.isBefore(DateTime(kRecapSeason, 12, 1));
}

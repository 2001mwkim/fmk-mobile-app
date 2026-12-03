import 'package:flutter/material.dart';

import '../data/drivers.dart';
import '../data/team_colors.dart';
import '../screens/season_recap_screen.dart';
import '../services/my_picks_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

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
              onTap: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (_) => SeasonRecapScreen(picksController: controller),
                ),
              ),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-1, -1.2),
                    radius: 2.2,
                    colors: [accent.withValues(alpha: 0.6), Colors.black],
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '2026 시즌 리캡',
                            style: AppType.caption.copyWith(
                              color: AppColors.pureWhite.withValues(alpha: 0.75),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            name == null
                                ? '나의 시즌을 돌아보세요'
                                : '$name${_withParticle(name)} 함께한 시즌',
                            style: AppType.title.copyWith(
                              color: AppColors.pureWhite,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            name == null
                                ? '드라이버를 고르면 바로 볼 수 있어요'
                                : '우승, 최고의 순간, 팬 유형까지',
                            style: AppType.subhead.copyWith(
                              color: AppColors.pureWhite.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.play_circle_fill_rounded,
                      color: AppColors.pureWhite,
                      size: 34,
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

/// 이름 뒤 조사 '과/와' — 마지막 글자에 받침이 있으면 '과'(해밀턴과, 르클레르와).
String _withParticle(String word) {
  if (word.isEmpty) return '와';
  final code = word.runes.last;
  if (code < 0xAC00 || code > 0xD7A3) return '와';
  return (code - 0xAC00) % 28 == 0 ? '와' : '과';
}

/// 리캡 카드를 띄우는 기간: 시즌 마지막 그랑프리 주간(12/1)부터 이듬해 2월 말까지.
/// 시즌 중에는 "지금까지의 리캡"이 스포일러 없이도 어색해서 숨긴다.
bool isSeasonRecapVisible(DateTime now) {
  final start = DateTime(2026, 12, 1);
  final end = DateTime(2027, 3, 1);
  return !now.isBefore(start) && now.isBefore(end);
}

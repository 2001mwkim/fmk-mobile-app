import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/drivers.dart';
import '../data/team_colors.dart';
import '../services/my_picks_controller.dart';
import '../services/recap_watch_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'home_season_recap_card.dart';

/// "리캡이 도착했어요" 안내를 이미 띄웠는지(1회만 노출).
const String kSeasonRecapIntroShownKey = 'recap_2026_intro_shown';

/// 리캡 기간에 앱을 처음 열면 한 번만 뜨는 안내 시트(2026-12).
///
/// 홈 카드만으로는 업데이트한 사용자가 리캡이 생긴 줄 모르고 지나칠 수 있어서
/// 한 번은 직접 알린다. 다시 묻지 않는 이유는 홈 맨 위 카드가 시즌 내내 남아
/// 있기 때문 — 두 번째부터는 방해일 뿐이다.
///
/// '지금 보기'를 고르면 true. 화면을 여는 일은 호출한 쪽이 한다(테스트에서
/// 네트워크가 필요한 리캡 화면까지 띄우지 않으려고 나눴다).
Future<bool> maybeShowSeasonRecapIntro(
  BuildContext context, {
  DateTime? now,
  MyPicksController? controller,
}) async {
  if (!isSeasonRecapVisible(now ?? DateTime.now())) return false;
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(kSeasonRecapIntroShownKey) ?? false) return false;
  // 홈 카드로 이미 리캡을 열어 본 사람에게 "도착했어요"는 뒷북이다.
  if (await const RecapWatchStore().isSetupDone()) {
    await prefs.setBool(kSeasonRecapIntroShownKey, true);
    return false;
  }
  if (!context.mounted) return false;
  // 띄우는 순간 기록한다 — 시트를 둔 채 앱을 꺼도 다음 실행에 또 뜨지 않게.
  await prefs.setBool(kSeasonRecapIntroShownKey, true);
  if (!context.mounted) return false;

  final picks = (controller ?? myPicksController).picks;
  final code = picks.driverCode;
  final teamKo = picks.teamKo;
  final accent = teamKo != null && teamKo.isNotEmpty
      ? getTeamColor(teamKo)
      : (code == null ? AppColors.red : liveDriverAccent(code));

  final open = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _RecapIntroSheet(
      accent: accent,
      onOpen: () => Navigator.of(sheetContext).pop(true),
      onLater: () => Navigator.of(sheetContext).pop(false),
    ),
  );
  return open ?? false;
}

class _RecapIntroSheet extends StatelessWidget {
  const _RecapIntroSheet({
    required this.accent,
    required this.onOpen,
    required this.onLater,
  });

  final Color accent;
  final VoidCallback onOpen;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    // 리캡 화면과 같은 "검정 + 팀 컬러 빛" 표면 — 테마와 무관하게 같은 색이다.
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        gradient: RadialGradient(
          center: const Alignment(-1, -1.3),
          radius: 1.6,
          colors: [accent.withValues(alpha: 0.6), Colors.black],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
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
                '2026 시즌 리캡이\n도착했어요',
                style: AppType.largeTitle.copyWith(
                  color: AppColors.pureWhite,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '응원한 드라이버와 팀의 한 해, 내가 챙겨본 시간까지 '
                '한 번에 돌아보고 공유할 수 있어요.',
                style: AppType.body.copyWith(
                  color: AppColors.pureWhite.withValues(alpha: 0.78),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.pureWhite,
                    foregroundColor: Colors.black,
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: onOpen,
                  child: const Text('지금 보기'),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: onLater,
                  child: Text(
                    '나중에',
                    style: TextStyle(
                      color: AppColors.pureWhite.withValues(alpha: 0.75),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Center(
                child: Text(
                  '홈 맨 위 카드에서 언제든 다시 볼 수 있어요',
                  style: AppType.caption.copyWith(
                    color: AppColors.pureWhite.withValues(alpha: 0.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

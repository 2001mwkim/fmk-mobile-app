import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/notification_settings_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

/// 첫 예측을 낸 직후 '예측 마감 알림'을 켤지 한 번 묻는다(2026-12).
///
/// 이 알림은 기본이 꺼짐이고 설정 › 알림 안쪽에 있어, 그대로 두면 켜는 사람이 거의
/// 없다. 예측을 방금 낸 순간이 "다음에도 잊지 않게 알려 달라"고 하기 가장 좋은 때다.
/// 한 번만 묻고(거절해도 다시 묻지 않는다), 이미 켠 사람에겐 묻지 않는다.
const String kPredictionReminderOfferedKey = 'prediction_reminder_offered_v1';

Future<void> offerPredictionReminder(
  BuildContext context, {
  NotificationSettingsController? controller,
}) async {
  final settings = controller ?? notificationSettingsController;
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(kPredictionReminderOfferedKey) ?? false) return;
  final current = await settings.load();
  // 물어본 것으로 기록부터 한다 — 시트가 떠 있는 동안 앱이 꺼져도 또 묻지 않게.
  await prefs.setBool(kPredictionReminderOfferedKey, true);
  if (current.predictionReminders || !context.mounted) return;

  final accepted = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: AppColors.card,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '다음 예측도 잊지 않게 알려 드릴까요?',
              style: AppType.headline.copyWith(color: AppColors.white),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '아직 안 낸 예측이 있을 때만, 마감 1시간 전에 한 번 알려 드려요. '
              '설정 › 알림에서 언제든 끌 수 있어요.',
              style: AppType.body.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    key: const ValueKey('prediction-reminder-decline'),
                    onPressed: () => Navigator.of(sheetContext).pop(false),
                    child: Text(
                      '괜찮아요',
                      style: AppType.body.copyWith(color: AppColors.textMuted),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('prediction-reminder-accept'),
                    // 레드는 '진행 중' 전용이라 홈 예측 카드의 버튼처럼 흰색을 쓴다.
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.white,
                      foregroundColor: AppColors.background,
                    ),
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                    child: Text(
                      '알림 받기',
                      style: AppType.body.copyWith(
                        color: AppColors.background,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (accepted != true) return;

  final result = await settings.apply(
    current.copyWith(predictionReminders: true),
  );
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text(
        result.permissionDenied
            ? '알림 권한이 꺼져 있어요. 기기 설정에서 알림을 허용해 주세요.'
            : '예측 마감 1시간 전에 알려 드릴게요.',
      ),
    ),
  );
}

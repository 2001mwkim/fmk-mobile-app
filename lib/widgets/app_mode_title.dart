import 'package:flutter/material.dart';

import '../services/app_mode_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

String appModeTitle(AppMode mode) => switch (mode) {
  AppMode.formula => 'Via Formula',
  AppMode.endurance => 'Via Endurance',
};

String _modeSubtitle(AppMode mode) => switch (mode) {
  AppMode.formula => 'F1 · 일정 · 순위 · 라이브',
  AppMode.endurance => 'WEC 하이퍼카 · 일정 · 순위 · 팀',
};

/// 홈의 라지 타이틀이자 종목 전환 버튼. 누르면 Via Formula / Via Endurance 를 고른다.
///
/// 토글 대신 제목 자체를 버튼으로 쓴다 — 자리를 따로 차지하지 않고 종목이 늘어도
/// 그대로 쓸 수 있다.
class AppModeTitle extends StatelessWidget {
  const AppModeTitle({super.key, this.controller});

  final AppModeController? controller;

  AppModeController get _controller => controller ?? appModeController;

  Future<void> _pick(BuildContext context) async {
    final current = _controller.mode;
    final picked = await showModalBottomSheet<AppMode>(
      context: context,
      backgroundColor: AppColors.card,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final mode in AppMode.values)
              ListTile(
                key: ValueKey('app-mode-option-${mode.name}'),
                title: Text(
                  appModeTitle(mode),
                  style: AppType.headline.copyWith(color: AppColors.white),
                ),
                subtitle: Text(
                  _modeSubtitle(mode),
                  style: AppType.caption.copyWith(color: AppColors.textMuted),
                ),
                trailing: mode == current
                    ? Icon(Icons.check, size: 20, color: AppColors.white)
                    : null,
                onTap: () => Navigator.of(context).pop(mode),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked != null) await _controller.setMode(picked);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Semantics(
        button: true,
        label: '${appModeTitle(_controller.mode)}, 종목 바꾸기',
        excludeSemantics: true,
        child: InkWell(
          key: const ValueKey('app-mode-title'),
          onTap: () => _pick(context),
          borderRadius: BorderRadius.circular(8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 'Via Endurance' 는 길다 — 큰 글씨·좁은 화면에선 줄여서 한 줄을 지킨다.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    appModeTitle(_controller.mode),
                    maxLines: 1,
                    style: AppType.largeTitle.copyWith(color: AppColors.white),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.keyboard_arrow_down,
                size: 26,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../models/genesis_follow.dart';
import '../screens/genesis_follow_screen.dart';
import '../services/genesis_follow_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'app_card.dart';

/// 설정 › 팔로우의 스위치. 켜면 홈에 카드가 생기고 거기서 팔로우 화면으로 간다.
class GenesisFollowSettingCard extends StatefulWidget {
  const GenesisFollowSettingCard({super.key, this.controller});

  /// 테스트 주입 지점(기본은 앱 전역 [genesisFollowController]).
  final GenesisFollowController? controller;

  @override
  State<GenesisFollowSettingCard> createState() =>
      _GenesisFollowSettingCardState();
}

class _GenesisFollowSettingCardState extends State<GenesisFollowSettingCard> {
  GenesisFollowController get _controller =>
      widget.controller ?? genesisFollowController;

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final following = _controller.following;
        return AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 카드 배경(DecoratedBox) 위에서 잉크가 보이도록 자기 Material 을 둔다.
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile.adaptive(
                  key: const ValueKey('follow-genesis-switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('제네시스 마그마 레이싱'),
                  subtitle: const Text('홈에 카드가 생기고 WEC 일정과 결과, 팀 소식을 볼 수 있어요.'),
                  value: following,
                  onChanged: _controller.isLoaded
                      ? _controller.setFollowing
                      : null,
                ),
              ),
              if (following)
                TextButton(
                  onPressed: () => openGenesisFollowScreen(
                    context,
                    controller: widget.controller,
                  ),
                  child: const Text('일정·소식 보기'),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// 홈의 제네시스 카드 — 팔로우를 켠 사람에게만 보인다(그 밖엔 빈 위젯).
///
/// 다음 WEC 라운드와 지난 라운드 성적 한 줄. F1 일정(히어로)과 섞이지 않게
/// MY PICKS 아래에 따로 둔다.
class HomeGenesisCard extends StatefulWidget {
  const HomeGenesisCard({super.key, this.controller, this.now});

  final GenesisFollowController? controller;
  final DateTime? now;

  @override
  State<HomeGenesisCard> createState() => _HomeGenesisCardState();
}

class _HomeGenesisCardState extends State<HomeGenesisCard> {
  GenesisFollowController get _controller =>
      widget.controller ?? genesisFollowController;

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final data = _controller.data;
        if (data == null) return const SizedBox.shrink();
        final now = widget.now ?? DateTime.now();
        final next = data.nextRound(now);
        final last = data.latestResultRound;

        return Padding(
          padding: const EdgeInsets.only(top: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 섹션 제목은 카드 밖(홈의 다른 섹션과 같은 방식).
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Text(
                  data.team.nameKo,
                  style: AppType.title.copyWith(
                    fontSize: 20,
                    color: AppColors.white,
                  ),
                ),
              ),
              AppCard(
                key: const ValueKey('home-genesis-card'),
                onTap: () => openGenesisFollowScreen(
                  context,
                  controller: widget.controller,
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 팀 색은 세로 줄 하나로만 쓴다(로고는 쓰지 않는다).
                      Container(
                        width: 3,
                        decoration: BoxDecoration(
                          color: AppColors.genesisMagma,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _NextRoundBlock(
                              season: data.season,
                              round: next,
                              now: now,
                            ),
                            if (last != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                '지난 레이스 · ${last.nameKo}  '
                                '${last.results.map((r) => r.label).join(' · ')}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.caption.copyWith(
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: AppColors.textMuted),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NextRoundBlock extends StatelessWidget {
  const _NextRoundBlock({
    required this.season,
    required this.round,
    required this.now,
  });

  final int season;
  final WecRound? round;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final round = this.round;
    if (round == null) {
      return Text(
        '$season WEC 시즌이 끝났어요',
        style: AppType.body.copyWith(color: AppColors.white),
      );
    }
    final days = round.daysUntil(now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'WEC ${round.round}라운드 · ${genesisDdayLabel(days)}',
          style: AppType.caption.copyWith(
            color: AppColors.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          round.nameKo,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.headline.copyWith(color: AppColors.white),
        ),
        const SizedBox(height: 2),
        Text(
          [
            round.dateLabel,
            if (round.circuitKo.isNotEmpty) round.circuitKo,
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.subhead.copyWith(
            color: AppColors.nameMuted,
            fontFeatures: AppType.tabular,
          ),
        ),
      ],
    );
  }
}

/// 'D-12' / '오늘 시작' / '진행 중'(첫날이 지난 주말).
String genesisDdayLabel(int daysUntilStart) {
  if (daysUntilStart > 0) return 'D-$daysUntilStart';
  return daysUntilStart == 0 ? '오늘 시작' : '진행 중';
}

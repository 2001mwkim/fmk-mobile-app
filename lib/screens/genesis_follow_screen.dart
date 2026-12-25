import 'package:flutter/material.dart';

import '../models/display_time.dart';
import '../models/genesis_follow.dart';
import '../services/genesis_follow_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_card.dart';
import '../widgets/app_chip.dart';
import '../widgets/flag_icon.dart';
import '../widgets/genesis_follow_card.dart' show genesisDdayLabel;
import 'news_screen.dart' show NewsCard;

void openGenesisFollowScreen(
  BuildContext context, {
  GenesisFollowController? controller,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => GenesisFollowScreen(controller: controller),
    ),
  );
}

/// 제네시스 마그마 레이싱 팔로우 화면 — WEC 일정(제네시스 두 대의 결과 포함),
/// 라인업, 팀 소식. 라이브 타이밍은 없다(공식 타이밍이 유료 계정제).
///
/// 순위표를 만들지 않는 이유: WEC 전체 결과를 자동으로 받을 출처가 없어 사람이
/// 넣는데, 두 대의 클래스 순위까지만 넣기로 했다(2026-12).
class GenesisFollowScreen extends StatefulWidget {
  const GenesisFollowScreen({super.key, this.controller, this.nowOverride});

  final GenesisFollowController? controller;
  final DateTime? nowOverride;

  @override
  State<GenesisFollowScreen> createState() => _GenesisFollowScreenState();
}

class _GenesisFollowScreenState extends State<GenesisFollowScreen> {
  GenesisFollowController get _controller =>
      widget.controller ?? genesisFollowController;

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final data = _controller.data;
            final now = widget.nowOverride ?? DateTime.now();
            return RefreshIndicator(
              onRefresh: () => _controller.refresh(force: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: AppLayout.pagePadding(context),
                children: [
                  const _BackButton(),
                  const SizedBox(height: 14),
                  if (data == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Center(
                        child: _controller.following
                            ? CircularProgressIndicator(color: AppColors.red)
                            : Text(
                                '설정 › 팔로우에서 켜면 볼 수 있어요.',
                                style: AppType.body.copyWith(
                                  color: AppColors.textMuted,
                                ),
                              ),
                      ),
                    )
                  else
                    ..._content(data, now),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _content(GenesisFollowData data, DateTime now) {
    final next = data.nextRound(now);
    final team = data.team;
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ['WEC', if (team.classKo.isNotEmpty) team.classKo].join(' · '),
              style: AppType.caption.copyWith(
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              team.nameKo,
              style: AppType.largeTitle.copyWith(color: AppColors.white),
            ),
            if (team.carName.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                team.carName,
                style: AppType.subhead.copyWith(color: AppColors.heroSub),
              ),
            ],
          ],
        ),
      ),
      if (_controller.lastFetchFailed) ...[
        const SizedBox(height: 14),
        Text(
          '새 정보를 가져오지 못해 저장된 내용을 보여드려요. 아래로 당기면 다시 시도해요.',
          style: AppType.caption.copyWith(color: AppColors.textMuted),
        ),
      ],
      const SizedBox(height: 24),
      _SectionTitle('${data.season} 일정'),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          children: [
            for (final (index, round) in data.rounds.indexed) ...[
              if (index > 0) Divider(height: 1, color: AppColors.divider),
              _RoundRow(round: round, now: now, isNext: round.id == next?.id),
            ],
          ],
        ),
      ),
      const SizedBox(height: 24),
      const _SectionTitle('라인업'),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          children: [
            for (final (index, car) in team.cars.indexed) ...[
              if (index > 0) Divider(height: 1, color: AppColors.divider),
              _CarRow(car: car),
            ],
          ],
        ),
      ),
      const SizedBox(height: 24),
      const _SectionTitle('팀 소식'),
      if (data.news.isEmpty)
        AppCard(
          child: Text(
            '새 소식이 올라오면 여기에 보여드려요.',
            style: AppType.body.copyWith(color: AppColors.textMuted),
          ),
        )
      else
        for (final item in data.news) ...[
          NewsCard(item: item, now: now),
          const SizedBox(height: 12),
        ],
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          '비공식 팬 정보입니다. 결과는 레이스가 끝난 뒤 운영자가 직접 입력해 조금 늦을 수 있어요.',
          style: AppType.caption.copyWith(color: AppColors.muted),
        ),
      ),
    ];
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => Navigator.of(context).maybePop(),
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            child: Icon(Icons.chevron_left, size: 24, color: AppColors.white),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
      child: Text(
        title,
        style: AppType.caption.copyWith(
          color: AppColors.textMuted,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _RoundRow extends StatelessWidget {
  const _RoundRow({
    required this.round,
    required this.now,
    required this.isNext,
  });

  final WecRound round;
  final DateTime now;
  final bool isNext;

  @override
  Widget build(BuildContext context) {
    final over = round.isOver(now);
    final raceStart = round.raceStart;
    final titleColor = over ? AppColors.nameMuted : AppColors.white;
    return Padding(
      key: ValueKey('wec-round-${round.id}'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: AppType.scaledWidth(context, 26),
            child: Text(
              'R${round.round}',
              style: AppType.caption.copyWith(
                color: AppColors.textMuted,
                fontWeight: FontWeight.w600,
                fontFeatures: AppType.tabular,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (round.countryKo.isNotEmpty) ...[
                      FlagIcon(countryKo: round.countryKo, size: 14),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        round.nameKo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body.copyWith(
                          color: titleColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isNext) ...[
                      const SizedBox(width: 8),
                      AppChip(label: genesisDdayLabel(round.daysUntil(now))),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    round.dateLabel,
                    if (round.circuitKo.isNotEmpty) round.circuitKo,
                  ].join(' · '),
                  style: AppType.caption.copyWith(
                    color: AppColors.textMuted,
                    fontFeatures: AppType.tabular,
                  ),
                ),
                // 레이스 시작 시각은 발표된 라운드만(기기 시간대).
                if (raceStart != null && !over) ...[
                  const SizedBox(height: 3),
                  Text(
                    '레이스 ${formatDisplayDate(raceStart)} '
                    '${formatDisplayTime(raceStart)} '
                    '${displayZoneLabel(raceStart)}',
                    style: AppType.caption.copyWith(
                      color: AppColors.nameMuted,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                ],
                if (round.hasResults) ...[
                  const SizedBox(height: 6),
                  Text(
                    round.results.map((r) => r.label).join(' · '),
                    style: AppType.subhead.copyWith(
                      color: AppColors.white,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                ] else if (over) ...[
                  const SizedBox(height: 6),
                  Text(
                    '결과 입력 전',
                    style: AppType.caption.copyWith(color: AppColors.muted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CarRow extends StatelessWidget {
  const _CarRow({required this.car});

  final WecCar car;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: AppType.scaledWidth(context, 44),
            child: Text(
              '#${car.number}',
              style: AppType.headline.copyWith(
                color: AppColors.genesisMagma,
                fontFeatures: AppType.tabular,
              ),
            ),
          ),
          Expanded(
            child: Text(
              car.drivers.map((d) => d.nameKo).join(' · '),
              style: AppType.body.copyWith(color: AppColors.white),
            ),
          ),
        ],
      ),
    );
  }
}

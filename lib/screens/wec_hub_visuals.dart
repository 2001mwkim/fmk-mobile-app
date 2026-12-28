part of 'wec_hub_screen.dart';

// Via Endurance 의 눈에 보이는 부품들(2026-12-28 리디자인).
//
// 첫 버전은 글자 줄만 나열한 카드라 Via Formula 옆에 두면 한 세대 뒤처져 보였다(사용자
// 피드백). F1 쪽 화면이 쓰는 문법을 그대로 가져왔다 — 국기 색이 번지는 히어로와 글래스
// 타일(홈 히어로), 포인트 비율만큼 차오르는 색 막대(홈 순위), 순위 원 + 색 세로 줄 + PTS
// (순위 화면), 라운드마다 한 장인 일정 카드(캘린더). F1 의 팀 컬러 자리는 제조사 색
// (`wecManufacturerColor`)이 맡는다. 로고는 여전히 쓰지 않는다.

/// 긴 레이스의 배점 — WEC: 6시간 25점, 8~10시간(바레인 8시간·카타르 1812km) 38점,
/// 르망 50점. 배점이 바뀌면 여기만 고친다.
String? _wecPointsMultiplierLabel(WecRound round) =>
    switch (wecCircuitInfo(round.id)?.raceLength) {
      '24시간' => '포인트 2배',
      '8시간' || '1812km' => '포인트 1.5배',
      _ => null,
    };

/// 위쪽 모서리에 [color] 가 은은하게 번지는 카드(F1 홈 순위 카드의 `_GlowCard` 와 같은
/// 방식). [color] 를 안 주면 화면의 MY TEAM 색.
class _WecGlowCard extends StatelessWidget {
  const _WecGlowCard({
    super.key,
    required this.child,
    this.color,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final Color? color;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final glow = color ?? _MyTeamColor.of(context);
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppRadius.cardBorder,
        gradient: RadialGradient(
          center: const Alignment(-0.9, -1.1),
          radius: 1.3,
          colors: [
            Color.alphaBlend(glow.withValues(alpha: 0.24), AppColors.card),
            AppColors.card,
          ],
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return surface;
    return Material(
      color: Colors.transparent,
      borderRadius: AppRadius.cardBorder,
      child: InkWell(
        borderRadius: AppRadius.cardBorder,
        onTap: onTap,
        child: surface,
      ),
    );
  }
}

/// 순위 원. 색 규칙은 F1 순위 화면(`standings_screen.dart` `_rankColor`)과 같다 —
/// 1위는 가장 밝은 무채색(노랑·레드 금지), 2위 회색, 3위 주황, 그 밖은 흐리게.
class _WecRankBadge extends StatelessWidget {
  const _WecRankBadge({required this.label, this.position});

  /// 원 안 글자('1', 'DNF').
  final String label;

  /// 색을 정하는 순위. 완주 실패는 null.
  final int? position;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (position) {
      1 => (AppColors.white.withValues(alpha: 0.16), AppColors.white),
      2 => (AppColors.slate400.withValues(alpha: 0.15), AppColors.slate300),
      3 => (AppColors.orangeSoft.withValues(alpha: 0.15), AppColors.orangeSoft),
      _ => (AppColors.rowBorder, AppColors.textMuted),
    };
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      // 두 자리 순위·'DNF' 가 원 밖으로 나가지 않게 원 안에서만 줄인다.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Text(
            label,
            style: AppType.subhead.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
              fontFeatures: AppType.tabular,
            ),
          ),
        ),
      ),
    );
  }
}

/// 제조사 색 세로 줄(순위 줄·포디움 줄의 이름 앞).
class _WecColorBar extends StatelessWidget {
  const _WecColorBar({required this.color, this.height = 32});

  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 3,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// 히어로의 글래스 타일 한 칸 — 큰 값 + 작은 단위(F1 히어로의 카운트다운 타일 자리).
class _WecHeroTile extends StatelessWidget {
  const _WecHeroTile({required this.value, required this.unit});

  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: AppRadius.largeBorder,
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
      child: Column(
        children: [
          // 글자가 칸보다 길어 줄어든 타일도 옆 타일과 높이가 같게 숫자 줄 높이를 고정한다.
          SizedBox(
            height: AppType.scaledWidth(context, 34),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: AppType.title.copyWith(
                    fontSize: 26,
                    color: AppColors.white,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            unit,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(color: heroSecondaryText()),
          ),
        ],
      ),
    );
  }
}

/// 히어로 아래쪽의 한 줄(왼쪽 이름표, 오른쪽 값) — F1 히어로의 세션 줄과 같은 모양.
class _WecHeroFact extends StatelessWidget {
  const _WecHeroFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Text(label, style: AppType.body.copyWith(color: heroSecondaryText())),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: AppType.body.copyWith(
                color: AppColors.white,
                fontWeight: FontWeight.w600,
                fontFeatures: AppType.tabular,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Endurance 홈의 히어로 — 다음 라운드. 그 나라 국기 색이 번지는 바탕(F1 히어로와 같은
/// [HeroCard]) 위에 D-day·레이스 길이·서킷 길이 타일, 그 아래 알려진 사실 몇 줄.
/// 누르면 일정 탭.
class _NextRoundHero extends StatelessWidget {
  const _NextRoundHero({
    required this.seasonLabel,
    required this.season,
    required this.round,
    required this.total,
    required this.now,
    required this.previousWinnerLabel,
    required this.onTap,
  });

  final String seasonLabel;
  final int season;
  final WecRound? round;
  final int total;
  final DateTime now;

  /// 'BMW #20'. 지난해 우승을 모르면 빈 문자열.
  final String previousWinnerLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final round = this.round;
    if (round == null) {
      return AppCard(
        key: const ValueKey('wec-home-next-round'),
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
        child: Text(
          '$season WEC 시즌이 끝났어요',
          style: AppType.headline.copyWith(color: AppColors.white),
        ),
      );
    }
    final muted = heroSecondaryText();
    final info = wecCircuitInfo(round.id);
    final raceStart = round.raceStart;
    final multiplier = _wecPointsMultiplierLabel(round);
    final facts = <(String, String)>[
      // 레이스 시작 시각은 발표된 라운드만(기기 시간대).
      if (raceStart != null)
        (
          '레이스 시작',
          '${formatDisplayDate(raceStart)} ${formatDisplayTime(raceStart)} '
              '${displayZoneLabel(raceStart)}',
        ),
      if (previousWinnerLabel.isNotEmpty)
        ('${round.previousWinner!.season} 우승', previousWinnerLabel),
      if (multiplier != null) ('배점', multiplier.replaceFirst('포인트 ', '')),
    ];
    return HeroCard(
      key: const ValueKey('wec-home-next-round'),
      onTap: onTap,
      ambientCountryKo: round.countryKo.isEmpty ? null : round.countryKo,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '다음 레이스 · $seasonLabel · R${round.round}/$total',
            style: AppType.caption.copyWith(
              color: muted,
              fontWeight: FontWeight.w600,
              fontFeatures: AppType.tabular,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (round.countryKo.isNotEmpty) ...[
                FlagIcon(countryKo: round.countryKo, size: 20),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  round.nameKo,
                  maxLines: AppType.nameMaxLines(context),
                  overflow: TextOverflow.ellipsis,
                  style: AppType.title.copyWith(color: AppColors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              round.dateLabel,
              if (round.circuitKo.isNotEmpty) round.circuitKo,
              if (info != null) info.placeKo,
            ].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppType.subhead.copyWith(
              color: muted,
              fontFeatures: AppType.tabular,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _WecHeroTile(
                  value: genesisDdayLabel(round.daysUntil(now)),
                  unit: '레이스 주말',
                ),
              ),
              if (info != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _WecHeroTile(value: info.raceLength, unit: '레이스'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _WecHeroTile(
                    value: '${info.lengthKm}km',
                    unit: '코너 ${info.turns}개',
                  ),
                ),
              ],
            ],
          ),
          if (facts.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: AppColors.white.withValues(alpha: 0.10)),
            const SizedBox(height: 5),
            for (final (label, value) in facts)
              _WecHeroFact(label: label, value: value),
          ] else
            const SizedBox(height: 6),
        ],
      ),
    );
  }
}

/// 홈의 MY TEAM 카드 — 제조사 색이 번지는 바탕에 순위·포인트를 크게, 그 아래 지난
/// 레이스의 차별 성적. 누르면 팀 상세, '변경'은 선택 시트.
class _MyTeamCard extends StatelessWidget {
  const _MyTeamCard({
    required this.name,
    required this.car,
    required this.position,
    required this.points,
    required this.standingCaption,
    required this.lastRaceName,
    required this.lastResults,
    required this.onTap,
    required this.onChange,
  });

  final String name;

  /// 차종('Genesis GMR-001'). 모르면 빈 문자열.
  final String car;

  /// 제조사 순위·포인트. 순위에 없는 새 팀이면 null.
  final int? position;
  final num? points;

  /// '제조사 순위'(개막 전엔 지난 시즌 것이라 '2026 제조사 순위').
  final String standingCaption;

  /// 결과가 들어온 가장 최근 라운드와 그 라운드의 MY TEAM 차량 성적.
  final String lastRaceName;
  final List<WecCarResult> lastResults;

  final VoidCallback? onTap;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final color = _MyTeamColor.of(context);
    return _WecGlowCard(
      key: const ValueKey('wec-home-my-team'),
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 8, 6, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _WecColorBar(color: color, height: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MY TEAM',
                      style: AppType.caption.copyWith(
                        color: heroSecondaryText(),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.title.copyWith(
                        fontSize: 20,
                        color: AppColors.white,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                key: const ValueKey('wec-my-team-change'),
                onPressed: onChange,
                child: const Text('변경'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: position == null
                ? Text(
                    '첫 레이스가 끝나면 순위가 올라와요.',
                    style: AppType.subhead.copyWith(color: heroSecondaryText()),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _MyTeamStat(value: '$position위', label: standingCaption),
                      const SizedBox(width: 22),
                      _MyTeamStat(
                        value: wecPointsLabel(points ?? 0),
                        suffix: 'PTS',
                        label: '포인트',
                      ),
                      if (car.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            car,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: AppType.caption.copyWith(
                              color: heroSecondaryText(),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          if (lastResults.isNotEmpty) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.white.withValues(alpha: 0.05),
                  borderRadius: AppRadius.mediumBorder,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                  // 세 대인 팀(페라리)·큰 글씨에서 옆으로 두면 성적이 낱말 중간에서 꺾여서
                  // 라운드 이름 아래에 적는다.
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '지난 레이스 · $lastRaceName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.caption.copyWith(
                            color: heroSecondaryText(),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lastResults.map((r) => r.label).join(' · '),
                          style: AppType.subhead.copyWith(
                            color: AppColors.white,
                            fontWeight: FontWeight.w600,
                            fontFeatures: AppType.tabular,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MyTeamStat extends StatelessWidget {
  const _MyTeamStat({required this.value, required this.label, this.suffix});

  final String value;
  final String label;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: AppType.largeTitle.copyWith(
                color: AppColors.white,
                fontFeatures: AppType.tabular,
              ),
            ),
            if (suffix != null) ...[
              const SizedBox(width: 4),
              Text(
                suffix!,
                style: AppType.caption.copyWith(
                  color: heroSecondaryText(),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        Text(
          label,
          style: AppType.caption.copyWith(
            color: heroSecondaryText(),
            fontFeatures: AppType.tabular,
          ),
        ),
      ],
    );
  }
}

/// 홈의 지난 레이스 카드 — 포디움 세 대(순위 원 + 제조사 색 줄 + 차·드라이버).
class _LastRacePodiumCard extends StatelessWidget {
  const _LastRacePodiumCard({
    required this.round,
    required this.nameOf,
    required this.myTeamId,
    required this.onTap,
  });

  final WecRound round;

  /// 제조사 id → 한글 이름.
  final String Function(String? id) nameOf;
  final String? myTeamId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final podium =
        round.classification
            .where((c) => c.position != null && c.position! <= 3)
            .toList()
          ..sort((a, b) => a.position!.compareTo(b.position!));
    return AppCard(
      key: const ValueKey('wec-home-last-race'),
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (round.countryKo.isNotEmpty) ...[
                FlagIcon(countryKo: round.countryKo, size: 16),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  round.nameKo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.headline.copyWith(color: AppColors.white),
                ),
              ),
              Text(
                '전체 결과',
                style: AppType.subhead.copyWith(color: AppColors.textMuted),
              ),
              Icon(Icons.chevron_right, size: 20, color: AppColors.textMuted),
            ],
          ),
          const SizedBox(height: 6),
          for (final (index, car) in podium.indexed) ...[
            if (index > 0) Divider(height: 1, color: AppColors.divider),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  _WecRankBadge(
                    label: '${car.position}',
                    position: car.position,
                  ),
                  const SizedBox(width: 10),
                  _WecColorBar(color: wecManufacturerColor(car.manufacturerId)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                [
                                  if (nameOf(car.manufacturerId).isNotEmpty)
                                    nameOf(car.manufacturerId)
                                  else
                                    car.entrant,
                                  '#${car.number}',
                                ].join(' '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.body.copyWith(
                                  color: AppColors.white,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: AppType.tabular,
                                ),
                              ),
                            ),
                            if (myTeamId != null &&
                                car.manufacturerId == myTeamId) ...[
                              const SizedBox(width: 8),
                              const AppChip(label: 'MY'),
                            ],
                          ],
                        ),
                        if (car.drivers.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            car.drivers.map((d) => d.shortName).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.caption.copyWith(
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 홈 순위 미리보기의 한 줄 — 줄 뒤를 제조사 색 막대가 선두 대비 포인트 비율만큼 채운다
/// (F1 홈 순위 카드와 같은 그래프).
class _WecBarRow extends StatelessWidget {
  const _WecBarRow({
    required this.position,
    required this.title,
    required this.points,
    required this.leaderPoints,
    required this.color,
    required this.isMine,
    this.onTap,
  });

  final int position;
  final String title;
  final num points;
  final num leaderPoints;
  final Color color;
  final bool isMine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final share = leaderPoints <= 0
        ? 0.0
        : (points / leaderPoints).clamp(0.0, 1.0).toDouble();
    final gap = leaderPoints - points;
    final numberStyle = AppType.body.copyWith(fontFeatures: AppType.tabular);
    const radius = BorderRadius.all(Radius.circular(10));
    final row = ClipRRect(
      borderRadius: radius,
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(color: AppColors.white.withValues(alpha: 0.04)),
          ),
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: share),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: value,
                child: child,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    colors: [
                      color.withValues(alpha: 0.42),
                      color.withValues(alpha: 0.16),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                SizedBox(
                  width: AppType.scaledWidth(context, 20),
                  child: Text(
                    '$position',
                    style: numberStyle.copyWith(
                      color: AppColors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.body.copyWith(
                            color: AppColors.white,
                            fontWeight: position == 1
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (isMine) ...[
                        const SizedBox(width: 8),
                        const AppChip(label: 'MY'),
                      ],
                    ],
                  ),
                ),
                if (gap > 0) ...[
                  Text(
                    '-${wecPointsLabel(gap)}',
                    style: AppType.caption.copyWith(
                      color: heroSecondaryText(),
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  wecPointsLabel(points),
                  style: numberStyle.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 3),
                Text(
                  'PTS',
                  style: AppType.caption.copyWith(color: heroSecondaryText()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(borderRadius: radius, onTap: onTap, child: row),
    );
  }
}

/// 일정 탭의 라운드 한 장. 다음 라운드([isNext])는 크게, 끝난 라운드는 이름을 흐리게 하고
/// 우승·MY TEAM 성적을 적는다(F1 캘린더의 카드 문법).
class _RoundCard extends StatelessWidget {
  const _RoundCard({
    required this.round,
    required this.now,
    required this.isNext,
    required this.winnerName,
    required this.teamResults,
    required this.onTap,
  });

  final WecRound round;
  final DateTime now;
  final bool isNext;

  /// 우승 제조사(한글). 결과가 없으면 빈 문자열.
  final String winnerName;

  /// MY TEAM 차량들의 성적.
  final List<WecCarResult> teamResults;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final over = round.isOver(now);
    final winner = round.winner;
    final resultLine = [
      if (winner != null)
        '우승 ${winnerName.isNotEmpty ? winnerName : winner.entrant} #${winner.number}',
      ...teamResults.map((r) => r.label),
    ].join(' · ');
    final card = AppCard(
      key: ValueKey('wec-round-${round.id}'),
      onTap: onTap,
      padding: isNext
          ? const EdgeInsets.all(18)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      backgroundColor: over ? AppColors.card.withValues(alpha: 0.6) : null,
      child: isNext
          ? _featured(context)
          : _compact(context, over: over, resultLine: resultLine),
    );
    return card;
  }

  Widget _multiplierChip() => switch (_wecPointsMultiplierLabel(round)) {
    final label? => Padding(
      padding: const EdgeInsets.only(left: 8),
      child: AppChip(label: label, variant: AppChipVariant.blue),
    ),
    null => const SizedBox.shrink(),
  };

  /// 레이스 시작 시각 — 발표된 라운드만(기기 시간대).
  String? get _raceStartLabel {
    final raceStart = round.raceStart;
    if (raceStart == null) return null;
    return '레이스 ${formatDisplayDate(raceStart)} '
        '${formatDisplayTime(raceStart)} ${displayZoneLabel(raceStart)}';
  }

  Widget _featured(BuildContext context) {
    final info = wecCircuitInfo(round.id);
    final startLabel = _raceStartLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AppChip(label: 'R${round.round}', variant: AppChipVariant.mono),
            const Spacer(),
            AppChip(label: genesisDdayLabel(round.daysUntil(now))),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (round.countryKo.isNotEmpty) ...[
              FlagIcon(countryKo: round.countryKo, size: 22),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Text(
                round.nameKo,
                maxLines: AppType.nameMaxLines(context),
                overflow: TextOverflow.ellipsis,
                style: AppType.title.copyWith(
                  fontSize: 20,
                  color: AppColors.white,
                ),
              ),
            ),
            _multiplierChip(),
          ],
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: round.dateLabel,
                style: AppType.body.copyWith(
                  color: AppColors.white,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppType.tabular,
                ),
              ),
              TextSpan(
                text: [
                  '',
                  if (round.circuitKo.isNotEmpty) round.circuitKo,
                  if (info != null) info.raceLength,
                ].join('  ·  '),
                style: AppType.caption.copyWith(color: AppColors.textMuted),
              ),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (startLabel != null) ...[
          const SizedBox(height: 4),
          Text(
            startLabel,
            style: AppType.caption.copyWith(
              color: AppColors.nameMuted,
              fontFeatures: AppType.tabular,
            ),
          ),
        ],
        const SizedBox(height: 14),
        Divider(height: 1, color: AppColors.divider),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                '서킷·지난 우승 보기',
                style: AppType.subhead.copyWith(color: AppColors.nameMuted),
              ),
            ),
            Icon(Icons.arrow_forward, size: 18, color: AppColors.textMuted),
          ],
        ),
      ],
    );
  }

  Widget _compact(
    BuildContext context, {
    required bool over,
    required String resultLine,
  }) {
    final startLabel = over ? null : _raceStartLabel;
    return Row(
      children: [
        if (round.countryKo.isNotEmpty) ...[
          Opacity(
            opacity: over ? 0.6 : 1,
            child: FlagIcon(countryKo: round.countryKo, size: 20),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'R${round.round}',
                    style: AppType.caption.copyWith(
                      color: AppColors.textMuted,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      round.nameKo,
                      maxLines: AppType.nameMaxLines(context),
                      overflow: TextOverflow.ellipsis,
                      style: AppType.headline.copyWith(
                        color: over ? AppColors.nameMuted : AppColors.white,
                      ),
                    ),
                  ),
                  _multiplierChip(),
                ],
              ),
              const SizedBox(height: 3),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: round.dateLabel,
                      style: AppType.subhead.copyWith(
                        color: over ? AppColors.textMuted : AppColors.white,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppType.tabular,
                      ),
                    ),
                    if (round.circuitKo.isNotEmpty)
                      TextSpan(
                        text: '   ${round.circuitKo}',
                        style: AppType.caption.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (startLabel != null) ...[
                const SizedBox(height: 3),
                Text(
                  startLabel,
                  style: AppType.caption.copyWith(
                    color: AppColors.nameMuted,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ],
              if (resultLine.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  resultLine,
                  style: AppType.subhead.copyWith(
                    color: AppColors.white,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ] else if (over) ...[
                const SizedBox(height: 6),
                Text(
                  '결과 반영 전',
                  style: AppType.caption.copyWith(color: AppColors.muted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 4),
        if (over && resultLine.isEmpty)
          const AppChip(label: '종료', variant: AppChipVariant.ended)
        else
          Icon(Icons.chevron_right, size: 20, color: AppColors.textMuted),
      ],
    );
  }
}

/// 차 번호 — 제조사 색을 옅게 깐 둥근 칸에 그 색 글자(팀 탭 카드·팀 상세 라인업).
class _WecNumberBadge extends StatelessWidget {
  const _WecNumberBadge({required this.number, this.large = false});

  final String number;

  /// 팀 상세 라인업의 큰 칸.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final color = _MyTeamColor.of(context);
    return Container(
      constraints: BoxConstraints(minWidth: large ? 60 : 46),
      padding: EdgeInsets.symmetric(
        horizontal: large ? 10 : 7,
        vertical: large ? 10 : 4,
      ),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(large ? 14 : 8),
      ),
      child: Text(
        '#$number',
        maxLines: 1,
        style: (large ? AppType.title : AppType.subhead).copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          fontFeatures: AppType.tabular,
        ),
      ),
    );
  }
}

/// 라운드 상세의 머리 — 국기 색이 번지는 바탕에 서킷 지도, 이름, 글래스 타일 셋
/// (F1 그랑프리 상세의 머리 카드 자리).
class _RoundHero extends StatelessWidget {
  const _RoundHero({
    required this.round,
    required this.info,
    required this.now,
    required this.over,
  });

  final WecRound round;
  final WecCircuitInfo? info;
  final DateTime now;
  final bool over;

  @override
  Widget build(BuildContext context) {
    final info = this.info;
    final muted = heroSecondaryText();
    final mapAsset = info?.assetPath;
    final raceStart = round.raceStart;
    return HeroCard(
      key: const ValueKey('wec-round-circuit'),
      ambientCountryKo: round.countryKo.isEmpty ? null : round.countryKo,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'WEC ${round.round}라운드 · ${round.dateLabel}',
                  style: AppType.caption.copyWith(
                    color: muted,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ),
              if (over)
                const AppChip(label: '종료', variant: AppChipVariant.ended)
              else
                AppChip(label: genesisDdayLabel(round.daysUntil(now))),
            ],
          ),
          if (mapAsset != null) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: 150,
              width: double.infinity,
              child: SvgCircuitMap(assetPath: mapAsset),
            ),
            // CC BY-SA 지도(르망)는 저작자를 글자로 남긴다 — 지우지 말 것.
            if (info?.mapCredit != null)
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  info!.mapCredit!,
                  textAlign: TextAlign.right,
                  style: AppType.caption.copyWith(fontSize: 10, color: muted),
                ),
              ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (round.countryKo.isNotEmpty) ...[
                FlagIcon(countryKo: round.countryKo, size: 22),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  round.nameKo,
                  style: AppType.title.copyWith(
                    fontSize: 24,
                    color: AppColors.white,
                  ),
                ),
              ),
            ],
          ),
          if (round.circuitKo.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              [round.circuitKo, if (info != null) info.placeKo].join(' · '),
              style: AppType.subhead.copyWith(color: muted),
            ),
          ],
          // 레이스 시작 시각은 발표된 라운드만(기기 시간대).
          if (raceStart != null && !over) ...[
            const SizedBox(height: 4),
            Text(
              '레이스 ${formatDisplayDate(raceStart)} '
              '${formatDisplayTime(raceStart)} '
              '${displayZoneLabel(raceStart)}',
              style: AppType.subhead.copyWith(
                color: AppColors.white,
                fontWeight: FontWeight.w600,
                fontFeatures: AppType.tabular,
              ),
            ),
          ],
          if (info != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _WecHeroTile(value: info.raceLength, unit: '레이스'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _WecHeroTile(
                    value: '${info.lengthKm}km',
                    unit: '서킷 길이',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _WecHeroTile(value: '${info.turns}개', unit: '코너'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 팀 상세의 머리 — 제조사 색이 번지는 카드에 이름·차종, 순위를 크게, 선두 대비 포인트
/// 막대, 맨 아래 MY TEAM 설정([footer]).
class _TeamHero extends StatelessWidget {
  const _TeamHero({
    required this.kicker,
    required this.name,
    required this.car,
    required this.standing,
    required this.leaderPoints,
    required this.standingCaption,
    required this.emptyMessage,
    required this.footer,
  });

  final String kicker;
  final String name;
  final String car;
  final WecManufacturerStanding? standing;
  final num? leaderPoints;
  final String standingCaption;

  /// 순위에 없을 때의 안내.
  final String emptyMessage;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final standing = this.standing;
    final leader = leaderPoints;
    final muted = heroSecondaryText();
    final color = _MyTeamColor.of(context);
    return _WecGlowCard(
      key: const ValueKey('wec-team-standing'),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kicker,
            style: AppType.caption.copyWith(
              color: muted,
              fontWeight: FontWeight.w600,
              fontFeatures: AppType.tabular,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              _WecColorBar(color: color, height: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  name,
                  style: AppType.largeTitle.copyWith(color: AppColors.white),
                ),
              ),
            ],
          ),
          if (car.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(car, style: AppType.subhead.copyWith(color: muted)),
          ],
          const SizedBox(height: 18),
          if (standing == null)
            Text(emptyMessage, style: AppType.body.copyWith(color: muted))
          else ...[
            Text(
              standingCaption,
              style: AppType.caption.copyWith(
                color: muted,
                fontWeight: FontWeight.w600,
                fontFeatures: AppType.tabular,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '${standing.position}위',
                  style: AppType.largeTitle.copyWith(
                    color: AppColors.white,
                    fontFeatures: AppType.tabular,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    [
                      '${wecPointsLabel(standing.points)}pt',
                      if (leader != null && leader > standing.points)
                        '1위와 ${wecPointsLabel(leader - standing.points)}pt 차',
                    ].join(' · '),
                    textAlign: TextAlign.right,
                    style: AppType.subhead.copyWith(
                      color: AppColors.white,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // 선두 포인트 대비 이 팀의 포인트.
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 6,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ColoredBox(
                        color: AppColors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: leader == null || leader <= 0
                          ? 0
                          : (standing.points / leader)
                                .clamp(0.0, 1.0)
                                .toDouble(),
                      child: ColoredBox(
                        color: color,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          footer,
        ],
      ),
    );
  }
}

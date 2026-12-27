part of 'wec_hub_screen.dart';

void _openWecRound(
  BuildContext context, {
  required GenesisFollowData data,
  required WecRound round,
  required GenesisFollowController controller,
  DateTime? now,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => WecRoundScreen(
        data: data,
        round: round,
        controller: controller,
        nowOverride: now,
      ),
    ),
  );
}

void _openWecTeam(
  BuildContext context, {
  required GenesisFollowData data,
  required String manufacturerId,
  required GenesisFollowController controller,
  DateTime? now,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => WecTeamScreen(
        data: data,
        manufacturerId: manufacturerId,
        controller: controller,
        nowOverride: now,
      ),
    ),
  );
}

/// 라운드 상세 — 다가올 라운드는 서킷·레이스 길이·지난 우승, 끝난 라운드는 그 아래에
/// 하이퍼카 전체 결과. 처음엔 결과가 들어온 라운드만 열렸는데(결과 화면), 일정에서 눌러도
/// 아무 일이 없는 줄이 대부분이라 모든 라운드가 열리게 했다(2026-12-27).
class WecRoundScreen extends StatelessWidget {
  const WecRoundScreen({
    super.key,
    required this.data,
    required this.round,
    this.controller,
    this.nowOverride,
  });

  final GenesisFollowData data;
  final WecRound round;
  final GenesisFollowController? controller;
  final DateTime? nowOverride;

  @override
  Widget build(BuildContext context) {
    final controller = this.controller ?? genesisFollowController;
    final followed = controller.myTeamId ?? data.followedManufacturerId;
    final now = nowOverride ?? DateTime.now();
    final info = wecCircuitInfo(round.id);
    final over = round.isOver(now);
    final raceStart = round.raceStart;
    final previous = round.previousWinner;
    final mapAsset = info?.assetPath;
    return _MyTeamColor(
      color: wecManufacturerColor(followed),
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: AppLayout.pagePadding(context),
            children: [
              const _BackButton(),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (round.countryKo.isNotEmpty) ...[
                          FlagIcon(countryKo: round.countryKo, size: 14),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            'WEC ${round.round}라운드 · ${round.dateLabel}',
                            style: AppType.caption.copyWith(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600,
                              fontFeatures: AppType.tabular,
                            ),
                          ),
                        ),
                        if (!over)
                          AppChip(
                            label: genesisDdayLabel(round.daysUntil(now)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      round.nameKo,
                      style: AppType.largeTitle.copyWith(
                        color: AppColors.white,
                      ),
                    ),
                    if (round.circuitKo.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        [
                          round.circuitKo,
                          if (info != null) info.placeKo,
                        ].join(' · '),
                        style: AppType.subhead.copyWith(
                          color: AppColors.heroSub,
                        ),
                      ),
                    ],
                    // 레이스 시작 시각은 발표된 라운드만(기기 시간대).
                    if (raceStart != null && !over) ...[
                      const SizedBox(height: 6),
                      Text(
                        '레이스 ${formatDisplayDate(raceStart)} '
                        '${formatDisplayTime(raceStart)} '
                        '${displayZoneLabel(raceStart)}',
                        style: AppType.subhead.copyWith(
                          color: AppColors.white,
                          fontFeatures: AppType.tabular,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (info != null) ...[
                const SizedBox(height: 20),
                AppCard(
                  key: const ValueKey('wec-round-circuit'),
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      if (mapAsset != null)
                        SizedBox(
                          height: 170,
                          width: double.infinity,
                          child: SvgCircuitMap(assetPath: mapAsset),
                        ),
                      // CC BY-SA 지도(르망)는 저작자를 글자로 남긴다.
                      if (mapAsset != null && info.mapCredit != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              info.mapCredit!,
                              textAlign: TextAlign.right,
                              style: AppType.caption.copyWith(
                                fontSize: 10,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        child: Row(
                          children: [
                            _FactTile(label: '레이스', value: info.raceLength),
                            _FactTile(
                              label: '서킷 길이',
                              value: '${info.lengthKm}km',
                            ),
                            _FactTile(label: '코너', value: '${info.turns}개'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (previous != null) ...[
                const SizedBox(height: 24),
                _SectionTitle('${previous.season} 우승'),
                _MyTeamColor(
                  color: wecManufacturerColor(previous.manufacturerId),
                  child: AppCard(
                    key: const ValueKey('wec-round-previous-winner'),
                    onTap: previous.manufacturerId == null
                        ? null
                        : () => _openWecTeam(
                            context,
                            data: data,
                            manufacturerId: previous.manufacturerId!,
                            controller: controller,
                            now: nowOverride,
                          ),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _FollowBar(highlighted: true),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  [
                                    if (data
                                        .manufacturerName(
                                          previous.manufacturerId,
                                        )
                                        .isNotEmpty)
                                      data.manufacturerName(
                                        previous.manufacturerId,
                                      )
                                    else
                                      previous.entrant,
                                    '#${previous.number}',
                                  ].join(' '),
                                  style: AppType.headline.copyWith(
                                    color: AppColors.white,
                                    fontFeatures: AppType.tabular,
                                  ),
                                ),
                                if (previous.drivers.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    previous.drivers
                                        .map((d) => d.shortName)
                                        .join(' · '),
                                    maxLines: AppType.nameMaxLines(context),
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.subhead.copyWith(
                                      color: AppColors.nameMuted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (previous.manufacturerId != null)
                            Icon(
                              Icons.chevron_right,
                              size: 20,
                              color: AppColors.textMuted,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (round.classification.isNotEmpty) ...[
                const SizedBox(height: 24),
                const _SectionTitle('하이퍼카 결과'),
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      for (final (index, car)
                          in round.classification.indexed) ...[
                        if (index > 0)
                          Divider(height: 1, color: AppColors.divider),
                        _ClassifiedRow(
                          car: car,
                          highlighted:
                              followed != null &&
                              car.manufacturerId == followed,
                        ),
                      ],
                    ],
                  ),
                ),
              ] else if (over) ...[
                const SizedBox(height: 24),
                const _EmptyCard('결과가 아직 반영되지 않았어요. 레이스 뒤 하루쯤 걸릴 수 있어요.'),
              ],
              const SizedBox(height: 16),
              _Footnote(source: data.source),
            ],
          ),
        ),
      ),
    );
  }
}

/// 서킷 카드의 한 칸(작은 라벨 + 값).
class _FactTile extends StatelessWidget {
  const _FactTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppType.caption.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 3),
          // 숫자는 말줄임 대신 줄인다(큰 글씨).
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppType.headline.copyWith(
                color: AppColors.white,
                fontFeatures: AppType.tabular,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 제조사(팀) 상세 — 순위, 차 두 대와 드라이버, 라운드별 성적. 팀 탭의 카드와 순위 탭의
/// 제조사 줄에서 들어온다. F1 팀 상세의 WEC 판이지만 로고·사진은 쓰지 않고 제조사 색
/// 세로 줄과 차 번호 색으로만 구분한다.
class WecTeamScreen extends StatelessWidget {
  const WecTeamScreen({
    super.key,
    required this.data,
    required this.manufacturerId,
    this.controller,
    this.nowOverride,
  });

  final GenesisFollowData data;
  final String manufacturerId;
  final GenesisFollowController? controller;
  final DateTime? nowOverride;

  @override
  Widget build(BuildContext context) {
    final controller = this.controller ?? genesisFollowController;
    final now = nowOverride ?? DateTime.now();
    final manufacturer = data.manufacturers
        .where((m) => m.id == manufacturerId)
        .firstOrNull;
    final entries = data.entries
        .where((e) => e.manufacturerId == manufacturerId)
        .toList();
    final standings = data.standings;
    final standing = standings?.manufacturers
        .where((m) => m.manufacturerId == manufacturerId)
        .firstOrNull;
    final leader = standings?.manufacturers.firstOrNull;
    final crews =
        standings?.crews
            .where((c) => c.manufacturerId == manufacturerId)
            .toList() ??
        const <WecCrewStanding>[];
    // 개막 전엔 지난 시즌 최종 순위라 연도를 밝힌다.
    final previousSeason = standings != null && standings.season != data.season;
    final seasonLabel = standings == null
        ? ''
        : previousSeason
        ? '${standings.season} 시즌 최종'
        : '${standings.season} 시즌';
    final isGenesis = manufacturerId == data.followedManufacturerId;
    final car = entries.firstOrNull?.car ?? '';
    return _MyTeamColor(
      color: wecManufacturerColor(manufacturerId),
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: AppLayout.pagePadding(context),
            children: [
              const _BackButton(),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'WEC ${data.season} · ${data.team.classKo}',
                      style: AppType.caption.copyWith(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppType.tabular,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      manufacturer?.nameKo ?? manufacturerId,
                      style: AppType.largeTitle.copyWith(
                        color: AppColors.white,
                      ),
                    ),
                    if (car.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        car,
                        style: AppType.subhead.copyWith(
                          color: AppColors.heroSub,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              AppCard(
                key: const ValueKey('wec-team-standing'),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _FollowBar(highlighted: true),
                      Expanded(
                        child: standing == null
                            ? Text(
                                previousSeason
                                    ? '${data.season} 시즌에 새로 합류해요. '
                                          '첫 레이스가 끝나면 순위가 올라와요.'
                                    : '첫 레이스가 끝나면 순위가 올라와요.',
                                style: AppType.body.copyWith(
                                  color: AppColors.textMuted,
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '제조사 순위 · $seasonLabel',
                                    style: AppType.caption.copyWith(
                                      color: AppColors.textMuted,
                                      fontWeight: FontWeight.w600,
                                      fontFeatures: AppType.tabular,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      '${standing.position}위',
                                      style: AppType.largeTitle.copyWith(
                                        color: AppColors.white,
                                        fontFeatures: AppType.tabular,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      '${wecPointsLabel(standing.points)}pt',
                                      if (leader != null &&
                                          leader.points > standing.points)
                                        '1위와 ${wecPointsLabel(leader.points - standing.points)}pt 차',
                                    ].join(' · '),
                                    style: AppType.subhead.copyWith(
                                      color: AppColors.nameMuted,
                                      fontFeatures: AppType.tabular,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // MY WEC TEAM 으로 고르기 — 이번 시즌에 차가 있는 제조사만.
              AnimatedBuilder(
                animation: controller,
                builder: (context, _) {
                  final mine = controller.myTeamId == manufacturerId;
                  if (!mine && entries.isEmpty) return const SizedBox.shrink();
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: mine
                        ? Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check,
                                  size: 16,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'MY TEAM',
                                  style: AppType.caption.copyWith(
                                    color: AppColors.textMuted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : TextButton(
                            key: const ValueKey('wec-team-set-mine'),
                            onPressed: () =>
                                controller.setMyTeam(manufacturerId),
                            child: const Text('MY TEAM 으로 설정'),
                          ),
                  );
                },
              ),
              if (entries.isNotEmpty) ...[
                const SizedBox(height: 14),
                _SectionTitle('${data.season} 라인업'),
                for (final entry in entries) ...[
                  _EntryCard(entry: entry),
                  const SizedBox(height: 12),
                ],
              ],
              if (crews.isNotEmpty) ...[
                const SizedBox(height: 12),
                _SectionTitle('드라이버 순위 · $seasonLabel'),
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      for (final (index, crew) in crews.indexed) ...[
                        if (index > 0)
                          Divider(height: 1, color: AppColors.divider),
                        _StandingRow(
                          position: crew.position,
                          title: crew.drivers.length == 1
                              ? crew.drivers.first.name
                              : crew.drivers
                                    .map((d) => d.shortName)
                                    .join(' · '),
                          subtitle: crew.entrant,
                          points: crew.points,
                          highlighted: false,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              // 이번 시즌 그리드에 없는 제조사(지난 시즌 순위에만 남은 알핀·푸조)는 성적표가
              // 없다 — 그리면 이번 시즌 일정이 그 팀의 성적처럼 보인다.
              if (entries.isNotEmpty ||
                  data.rounds.any(
                    (r) => r.classification.any(
                      (c) => c.manufacturerId == manufacturerId,
                    ),
                  )) ...[
                const SizedBox(height: 24),
                _SectionTitle('${data.season} 시즌 성적'),
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      for (final (index, round) in data.rounds.indexed) ...[
                        if (index > 0)
                          Divider(height: 1, color: AppColors.divider),
                        _TeamRoundRow(
                          round: round,
                          over: round.isOver(now),
                          hasClassification: round.classification.isNotEmpty,
                          results: round.teamResults(
                            manufacturerId,
                            isDefaultTeam: isGenesis,
                          ),
                          onTap: () => _openWecRound(
                            context,
                            data: data,
                            round: round,
                            controller: controller,
                            now: nowOverride,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              // 소식은 제네시스 뉴스룸 글뿐이라 제네시스 화면에만 붙인다.
              if (isGenesis && data.news.isNotEmpty) ...[
                const SizedBox(height: 24),
                _SectionTitle('${data.team.nameKo} 소식'),
                for (final item in data.news.take(3)) ...[
                  NewsCard(item: item, now: now),
                  const SizedBox(height: 12),
                ],
              ],
              const SizedBox(height: 16),
              _Footnote(source: data.source),
            ],
          ),
        ),
      ),
    );
  }
}

/// 팀 상세의 차 한 대 — 번호를 크게, 드라이버는 한 사람씩 한 줄.
class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry});

  final WecEntry entry;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: AppType.scaledWidth(context, 72),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: Text(
                '#${entry.number}',
                style: AppType.title.copyWith(
                  color: _MyTeamColor.of(context),
                  fontFeatures: AppType.tabular,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (entry.entrant.isNotEmpty) ...[
                  Text(
                    entry.entrant,
                    style: AppType.caption.copyWith(
                      color: AppColors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                if (entry.drivers.isEmpty)
                  Text(
                    '드라이버 미정',
                    style: AppType.body.copyWith(color: AppColors.textMuted),
                  )
                else
                  for (final (index, driver) in entry.drivers.indexed) ...[
                    if (index > 0) const SizedBox(height: 6),
                    Text(
                      driver.name,
                      style: AppType.body.copyWith(
                        color: AppColors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    // 한글 이름이 있을 때만 영문을 작게 덧붙인다.
                    if (driver.nameKo.isNotEmpty && driver.nameEn.isNotEmpty)
                      Text(
                        driver.nameEn,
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
    );
  }
}

/// 팀 상세 '시즌 성적'의 한 줄 — 끝난 라운드는 두 대의 순위, 앞으로의 라운드는 날짜.
class _TeamRoundRow extends StatelessWidget {
  const _TeamRoundRow({
    required this.round,
    required this.over,
    required this.results,
    required this.onTap,
    this.hasClassification = false,
  });

  final WecRound round;
  final bool over;

  /// 그 라운드의 전체 결과가 들어와 있는지 — 들어왔는데 이 팀 차가 없으면 불참이다.
  final bool hasClassification;
  final List<WecCarResult> results;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final trailing = results.isNotEmpty
        ? results.map((r) => r.label).join(' · ')
        : over
        ? (hasClassification ? '—' : '결과 반영 전')
        : round.dateLabel;
    // 세 대 이상(페라리)은 성적 글자가 한 줄을 다 써서 이름이 잘린다 — 이름 아래로 내린다.
    final below = results.length >= 3;
    final trailingText = Text(
      trailing,
      textAlign: below ? TextAlign.start : TextAlign.end,
      style: AppType.subhead.copyWith(
        color: results.isEmpty ? AppColors.textMuted : AppColors.white,
        fontWeight: results.isEmpty ? null : FontWeight.w600,
        fontFeatures: AppType.tabular,
      ),
    );
    final name = Text(
      round.nameKo,
      maxLines: AppType.nameMaxLines(context),
      overflow: TextOverflow.ellipsis,
      style: AppType.body.copyWith(
        color: results.isEmpty ? AppColors.nameMuted : AppColors.white,
      ),
    );
    return InkWell(
      key: ValueKey('wec-team-round-${round.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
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
              child: below
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [name, const SizedBox(height: 3), trailingText],
                    )
                  : name,
            ),
            if (!below) ...[
              const SizedBox(width: 10),
              // 긴 사유 두 개('완주 미인정' ×2)는 넘칠 때만 줄을 바꾼다.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.5,
                ),
                child: trailingText,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

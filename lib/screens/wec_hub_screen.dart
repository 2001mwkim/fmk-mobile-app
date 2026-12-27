import 'dart:async';

import 'package:flutter/material.dart';

import '../data/wec_circuits.dart';
import '../data/wec_manufacturers.dart';
import '../models/display_time.dart';
import '../models/genesis_follow.dart';
import '../models/wec_result_ko.dart';
import '../services/genesis_follow_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_card.dart';
import '../widgets/app_chip.dart';
import '../widgets/app_ui.dart';
import '../widgets/circuit_map.dart';
import '../widgets/flag_icon.dart';
import '../widgets/app_mode_title.dart';
import '../widgets/news_card.dart';
import 'home_screen.dart' show HomeHeaderActions;

part 'wec_detail_screens.dart';

enum WecHubTab { home, schedule, standings, teams }

/// Via Endurance(WEC) 의 하단 탭 한 장 — 홈 / 일정 / 순위 / 팀.
///
/// 홈 제목을 눌러 종목을 Endurance 로 바꾸면 `MainShell` 이 탭마다 이 화면을 하나씩
/// 띄운다. 처음엔 F1 홈 맨 아래 카드에서 들어오는 한 화면(안쪽 탭 4개)이었는데, 묻혀서
/// 잘 안 보인다는 피드백으로 종목 전환 방식이 됐다(2026-12-27).
///
/// 하이퍼카 전체를 다룬다(라이브를 뺀 나머지는 F1 만큼). MY WEC TEAM(기본 제네시스,
/// 홈·팀 탭의 '변경'으로 고른다)의 줄은 그 제조사 색 세로 줄로 표시한다 — 팀 로고는
/// 쓰지 않는다. 결과·순위는 서버가 위키백과에서 받아 온 것이라 화면 아래에 출처를 적는다.
class WecHubScreen extends StatefulWidget {
  const WecHubScreen({
    super.key,
    this.controller,
    this.nowOverride,
    this.tab = WecHubTab.home,
    this.onOpenTab,
    this.promptForTeam = false,
  });

  final GenesisFollowController? controller;
  final DateTime? nowOverride;
  final WecHubTab tab;

  /// 홈의 카드가 다른 하단 탭(일정·순위)으로 보낼 때 부른다.
  final ValueChanged<WecHubTab>? onOpenTab;

  /// 홈 탭에서: MY WEC TEAM 을 고른 적 없는 사람에게 처음 한 번 선택 시트를 띄운다
  /// (앱 셸만 켠다 — 화면 단위 테스트·캡처에선 시트가 끼어들지 않게 기본 꺼짐).
  final bool promptForTeam;

  @override
  State<WecHubScreen> createState() => _WecHubScreenState();
}

class _WecHubScreenState extends State<WecHubScreen>
    with WidgetsBindingObserver {
  bool _driverStandings = false;

  /// 직전에 이 탭이 보이고 있었는지(처음엔 모름).
  bool? _wasVisible;

  GenesisFollowController get _controller =>
      widget.controller ?? genesisFollowController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.load();
    if (widget.promptForTeam && widget.tab == WecHubTab.home) {
      _controller.addListener(_maybePromptTeam);
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybePromptTeam());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_maybePromptTeam);
    super.dispose();
  }

  /// 앱으로 돌아왔을 때 보이는 탭이면 6시간 캐시를 다시 확인한다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _wasVisible == true) {
      unawaited(_controller.refresh());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 탭 화면은 앱 셸의 IndexedStack 에 프로세스가 끝날 때까지 살아 있어 initState 의
    // load() 가 한 번뿐이다 — 다른 탭·종목에서 돌아올 때 캐시 수명을 다시 본다(수명 안이면
    // 요청 없음, 하루 최대 4건 그대로). 안 하면 앱을 완전히 껐다 켜야 결과가 갱신된다.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && _wasVisible == false) unawaited(_controller.refresh());
    _wasVisible = visible;
    // 탭·종목이 바뀌어 이 화면이 다시 보이게 되면(TickerMode) 한 번 더 시도한다.
    if (widget.promptForTeam && widget.tab == WecHubTab.home) {
      TickerMode.valuesOf(context);
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybePromptTeam());
    }
  }

  bool _teamPromptStarted = false;

  /// 이 화면이 지금 사용자 앞에 있는지 — 다른 탭·다른 종목(IndexedStack 이 살려 둔
  /// 상태)이거나 위에 다른 화면·팝업이 떠 있으면 false.
  bool get _inFront =>
      TickerMode.valuesOf(context).enabled &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  /// 데이터가 준비되고 화면이 앞에 있을 때 한 번만: 처음 온 사람에게 MY WEC TEAM 을
  /// 묻는다. 앞에 없으면 기록 없이 미룬다 — F1 홈이나 설정·온보딩 위에 뜨면 안 된다.
  Future<void> _maybePromptTeam() async {
    final data = _controller.data;
    if (_teamPromptStarted || data == null || !mounted) return;
    if (data.selectableManufacturers.length < 2 || !_inFront) return;
    _teamPromptStarted = true;
    final ask = await _controller.shouldPromptTeam();
    if (!mounted) return;
    if (!ask) {
      _controller.removeListener(_maybePromptTeam);
      return;
    }
    if (!_inFront) {
      // 확인하는 사이 화면이 가려졌다 — 다음 기회에.
      _teamPromptStarted = false;
      return;
    }
    _controller.removeListener(_maybePromptTeam);
    unawaited(_controller.markTeamPrompted());
    await _pickTeam(data, firstTime: true);
  }

  static String _tabTitle(WecHubTab tab) => switch (tab) {
    WecHubTab.home => 'WEC',
    WecHubTab.schedule => 'WEC 일정',
    WecHubTab.standings => 'WEC 순위',
    WecHubTab.teams => 'WEC 팀',
  };

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    return Scaffold(
      // 아래는 떠 있는 탭 바 밑으로 흐르게 둔다(여백은 pagePadding 이 준다).
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final data = _controller.data;
            final now = widget.nowOverride ?? DateTime.now();
            return _MyTeamColor(
              color: wecManufacturerColor(_controller.myTeamId),
              child: RefreshIndicator(
                onRefresh: () => _controller.refresh(force: true),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: AppLayout.pagePadding(
                    context,
                    top: tab == WecHubTab.home ? 8 : 12,
                    bottom: 32,
                  ),
                  children: [
                    if (tab == WecHubTab.home)
                      // F1 홈과 같은 머리: 제목(종목 전환) + 알림·설정.
                      const Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: AppModeTitle(),
                            ),
                          ),
                          HomeHeaderActions(),
                        ],
                      )
                    else
                      AppPageHeader(
                        title: _tabTitle(tab),
                        eyebrow: data == null ? null : _seasonLabel(data),
                      ),
                    const SizedBox(height: 14),
                    if (data == null)
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.red,
                          ),
                        ),
                      )
                    else ...[
                      if (_controller.lastFetchFailed) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                          child: Text(
                            '새 정보를 가져오지 못해 저장된 내용을 보여드려요. 아래로 당기면 다시 시도해요.',
                            style: AppType.caption.copyWith(
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                      ...switch (tab) {
                        WecHubTab.home => _home(data, now),
                        WecHubTab.schedule => _schedule(data, now),
                        WecHubTab.standings => _standings(data),
                        WecHubTab.teams => _teams(data),
                      },
                      const SizedBox(height: 16),
                      _Footnote(source: data.source),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// '2027 · 하이퍼카'.
  static String _seasonLabel(GenesisFollowData data) => [
    '${data.season}',
    if (data.team.classKo.isNotEmpty) data.team.classKo,
  ].join(' · ');

  // ----- 홈 -----

  List<Widget> _home(GenesisFollowData data, DateTime now) {
    final next = data.nextRound(now);
    final followed = _controller.myTeamId;
    final standings = data.standings;
    final standing = followed == null
        ? null
        : standings?.manufacturers
              .where((m) => m.manufacturerId == followed)
              .firstOrNull;
    // 결과가 들어온 가장 최근 라운드(전체 결과든 기본 팀 두 대의 성적이든).
    final last = data.rounds
        .where((r) => r.classification.isNotEmpty || r.hasResults)
        .lastOrNull;
    final lastWinner = data.manufacturerName(last?.winner?.manufacturerId);
    final lastResults =
        last?.teamResults(followed, isDefaultTeam: _controller.isDefaultTeam) ??
        const <WecCarResult>[];
    final seasonPrefix = standings == null || standings.season == data.season
        ? ''
        : '${standings.season} ';
    return [
      _NextRoundHero(
        seasonLabel: _seasonLabel(data),
        season: data.season,
        round: next,
        total: data.rounds.length,
        now: now,
        onTap: () => widget.onOpenTab?.call(WecHubTab.schedule),
      ),
      const SizedBox(height: 12),
      _MyTeamRow(
        name: data.manufacturerName(followed),
        // 개막 전엔 지난 시즌 최종 순위라 연도를 밝힌다.
        detail: [
          if (standing != null)
            '$seasonPrefix제조사 ${standing.position}위 · '
                '${wecPointsLabel(standing.points)}pt',
          if (last != null && lastResults.isNotEmpty)
            '${last.nameKo} ${lastResults.map((r) => r.label).join(' · ')}',
        ].join('  ·  '),
        onChange: () => _pickTeam(data),
      ),
      if (last != null && lastWinner.isNotEmpty) ...[
        const SizedBox(height: 12),
        AppCard(
          key: const ValueKey('wec-home-last-race'),
          onTap: () => _openWecRound(
            context,
            data: data,
            round: last,
            controller: _controller,
            now: widget.nowOverride,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '지난 레이스 · ${last.nameKo}',
                      style: AppType.caption.copyWith(
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '우승 $lastWinner',
                      style: AppType.headline.copyWith(color: AppColors.white),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: AppColors.textMuted),
            ],
          ),
        ),
      ],
      // 개막 전(이번 시즌 결과가 아직 없음)엔 지난 시즌 챔피언을 그 자리에.
      if (last == null &&
          standings != null &&
          standings.season != data.season &&
          standings.crews.isNotEmpty &&
          standings.manufacturers.isNotEmpty) ...[
        const SizedBox(height: 12),
        _MyTeamColor(
          color: wecManufacturerColor(
            standings.manufacturers.first.manufacturerId,
          ),
          child: AppCard(
            key: const ValueKey('wec-home-champions'),
            onTap: () => widget.onOpenTab?.call(WecHubTab.standings),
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
                          '${standings.season} 챔피언',
                          style: AppType.caption.copyWith(
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w600,
                            fontFeatures: AppType.tabular,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          standings.crews.first.drivers
                              .map((d) => d.shortName)
                              .join(' · '),
                          maxLines: AppType.nameMaxLines(context),
                          overflow: TextOverflow.ellipsis,
                          style: AppType.headline.copyWith(
                            color: AppColors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '드라이버 ${wecPointsLabel(standings.crews.first.points)}pt'
                          ' · 제조사 ${standings.manufacturers.first.name} '
                          '${wecPointsLabel(standings.manufacturers.first.points)}pt',
                          style: AppType.caption.copyWith(
                            color: AppColors.nameMuted,
                            fontFeatures: AppType.tabular,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: AppColors.textMuted),
                ],
              ),
            ),
          ),
        ),
      ],
      if (standings != null && standings.manufacturers.isNotEmpty) ...[
        const SizedBox(height: 28),
        _HomeSectionHeader(
          title: standings.season == data.season
              ? '제조사 순위'
              : '${standings.season} 최종 순위',
          actionLabel: '전체 보기',
          onAction: () => widget.onOpenTab?.call(WecHubTab.standings),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              for (final (index, row)
                  in standings.manufacturers.take(3).indexed) ...[
                if (index > 0) Divider(height: 1, color: AppColors.divider),
                _StandingRow(
                  position: row.position,
                  title: row.name,
                  points: row.points,
                  highlighted:
                      followed != null && row.manufacturerId == followed,
                  onTap: _teamOpener(data, row.manufacturerId),
                ),
              ],
            ],
          ),
        ),
      ],
      const SizedBox(height: 28),
      // 소식은 제네시스 뉴스룸 글만 받는다 — WEC 전체 소식은 아직 출처가 없다.
      _HomeSectionHeader(title: '${data.team.nameKo} 소식'),
      if (data.news.isEmpty)
        const _EmptyCard('새 소식이 올라오면 여기에 보여드려요.')
      else
        for (final item in data.news) ...[
          NewsCard(item: item, now: now),
          const SizedBox(height: 12),
        ],
    ];
  }

  /// MY WEC TEAM 선택 — 이번 시즌 엔트리에 차가 있는 제조사 중에서.
  Future<void> _pickTeam(
    GenesisFollowData data, {
    bool firstTime = false,
  }) async {
    final current = _controller.myTeamId;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.card,
      showDragHandle: true,
      // 제조사 8곳이 기본 높이(화면의 9/16)에 다 들어가지 않는다.
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    firstTime ? '응원할 팀을 골라 주세요' : 'MY WEC TEAM',
                    style: AppType.headline.copyWith(color: AppColors.white),
                  ),
                  if (firstTime) ...[
                    const SizedBox(height: 4),
                    Text(
                      '고른 팀의 순위와 성적을 먼저 보여드려요. 나중에 홈에서 바꿀 수 있어요.',
                      style: AppType.subhead.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            for (final m in data.selectableManufacturers)
              ListTile(
                key: ValueKey('wec-team-option-${m.id}'),
                leading: Container(
                  width: 3,
                  height: 22,
                  decoration: BoxDecoration(
                    color: wecManufacturerColor(m.id),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                title: Text(
                  m.nameKo,
                  style: AppType.body.copyWith(color: AppColors.white),
                ),
                trailing: m.id == current
                    ? Icon(Icons.check, size: 20, color: AppColors.white)
                    : null,
                onTap: () => Navigator.of(context).pop(m.id),
              ),
          ],
        ),
      ),
    );
    // 처음 묻는 자리에선 지금 팀(제네시스)을 그대로 골라도 '고름'으로 저장한다.
    if (picked != null && (picked != current || firstTime)) {
      await _controller.setMyTeam(picked);
    }
  }

  // ----- 일정 -----

  List<Widget> _schedule(GenesisFollowData data, DateTime now) {
    final next = data.nextRound(now);
    return [
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          children: [
            for (final (index, round) in data.rounds.indexed) ...[
              if (index > 0) Divider(height: 1, color: AppColors.divider),
              _RoundRow(
                round: round,
                now: now,
                isNext: round.id == next?.id,
                winnerName: data.manufacturerName(round.winner?.manufacturerId),
                teamResults: round.teamResults(
                  _controller.myTeamId,
                  isDefaultTeam: _controller.isDefaultTeam,
                ),
                onTap: () => _openWecRound(
                  context,
                  data: data,
                  round: round,
                  controller: _controller,
                  now: widget.nowOverride,
                ),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  // ----- 순위 -----

  List<Widget> _standings(GenesisFollowData data) {
    final standings = data.standings;
    if (standings == null) {
      return const [_EmptyCard('첫 레이스가 끝나면 순위가 올라와요.')];
    }
    final followed = _controller.myTeamId;
    return [
      AppSegmentedControl<bool>(
        values: const [false, true],
        selected: _driverStandings,
        labelFor: (drivers) => drivers ? '드라이버' : '제조사',
        onChanged: (value) => setState(() => _driverStandings = value),
      ),
      const SizedBox(height: 14),
      _SectionTitle(
        // 개막 전에는 서버가 지난 시즌 최종 순위를 준다(F1 순위와 같은 규칙).
        standings.season == data.season
            ? '${standings.season} 시즌'
            : '${standings.season} 시즌 최종',
      ),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          children: _driverStandings
              ? [
                  for (final (index, crew) in standings.crews.indexed) ...[
                    if (index > 0) Divider(height: 1, color: AppColors.divider),
                    _StandingRow(
                      key: ValueKey('wec-crew-$index'),
                      position: crew.position,
                      // 세 명의 전체 이름은 두 줄로 넘쳐서 성만 적는다(혼자면 전체 이름).
                      title: crew.drivers.length == 1
                          ? crew.drivers.first.name
                          : crew.drivers.map((d) => d.shortName).join(' · '),
                      subtitle: crew.entrant,
                      points: crew.points,
                      gap: standings.crews.first.points - crew.points,
                      highlighted:
                          followed != null && crew.manufacturerId == followed,
                    ),
                  ],
                ]
              : [
                  for (final (index, row)
                      in standings.manufacturers.indexed) ...[
                    if (index > 0) Divider(height: 1, color: AppColors.divider),
                    _StandingRow(
                      key: ValueKey('wec-manufacturer-${row.nameEn}'),
                      position: row.position,
                      title: row.name,
                      points: row.points,
                      gap: standings.manufacturers.first.points - row.points,
                      highlighted:
                          followed != null && row.manufacturerId == followed,
                      onTap: _teamOpener(data, row.manufacturerId),
                    ),
                  ],
                ],
        ),
      ),
    ];
  }

  /// '3위 · 150pt'(개막 전엔 지난 시즌 것이라 '2026 3위 · 150pt'). 순위에 없으면 빈 문자열.
  static String _standingLabel(GenesisFollowData data, String? manufacturerId) {
    final standings = data.standings;
    final row = standings?.manufacturers
        .where(
          (m) => manufacturerId != null && m.manufacturerId == manufacturerId,
        )
        .firstOrNull;
    if (standings == null || row == null) return '';
    final prefix = standings.season == data.season
        ? ''
        : '${standings.season} ';
    return '$prefix${row.position}위 · ${wecPointsLabel(row.points)}pt';
  }

  /// 제조사 줄을 눌렀을 때 — 팀 상세. 서버가 제조사를 못 이은 줄(id 없음)은 누를 수 없다.
  VoidCallback? _teamOpener(GenesisFollowData data, String? manufacturerId) {
    if (manufacturerId == null) return null;
    return () => _openWecTeam(
      context,
      data: data,
      manufacturerId: manufacturerId,
      controller: _controller,
      now: widget.nowOverride,
    );
  }

  // ----- 팀 -----

  List<Widget> _teams(GenesisFollowData data) {
    if (data.entries.isEmpty) {
      return const [_EmptyCard('엔트리가 발표되면 여기에 보여드려요.')];
    }
    final followed = _controller.myTeamId;
    // 제조사별로 묶는다. MY TEAM 을 맨 위로, 그 뒤는 제조사 순위 순(순위에 없는 새 팀은
    // 엔트리 순서대로 맨 뒤) — 목록만 봐도 판도가 보이게.
    final groups = <String, List<WecEntry>>{};
    for (final entry in data.entries) {
      final name = data.manufacturerName(entry.manufacturerId);
      groups
          .putIfAbsent(name.isNotEmpty ? name : entry.entrant, () => [])
          .add(entry);
    }
    final positions = {
      for (final m
          in data.standings?.manufacturers ?? const <WecManufacturerStanding>[])
        if (m.manufacturerId != null) m.manufacturerId!: m.position,
    };
    int rank(MapEntry<String, List<WecEntry>> g) {
      final id = g.value.first.manufacturerId;
      if (followed != null && id == followed) return 0;
      return positions[id] ?? 1000;
    }

    // List.sort 는 안정 정렬이 아니라서 원래 순서를 둘째 기준으로 둔다.
    final indexed = groups.entries.toList().indexed.toList()
      ..sort((a, b) {
        final byRank = rank(a.$2).compareTo(rank(b.$2));
        return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
      });
    final ordered = [for (final item in indexed) item.$2];
    return [
      _MyTeamRow(
        name: data.manufacturerName(followed),
        onChange: () => _pickTeam(data),
      ),
      const SizedBox(height: 14),
      for (final group in ordered) ...[
        // 카드마다 그 제조사 색 — 세로 줄과 차 번호가 이 색을 읽는다.
        _MyTeamColor(
          color: wecManufacturerColor(group.value.first.manufacturerId),
          child: _ManufacturerCard(
            key: ValueKey('wec-team-card-${group.value.first.manufacturerId}'),
            name: group.key,
            entries: group.value,
            isMine:
                followed != null &&
                group.value.first.manufacturerId == followed,
            standingLabel: _standingLabel(
              data,
              group.value.first.manufacturerId,
            ),
            onTap: _teamOpener(data, group.value.first.manufacturerId),
          ),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }
}

class _MyTeamColor extends InheritedWidget {
  const _MyTeamColor({required this.color, required super.child});

  final Color color;

  static Color of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MyTeamColor>()?.color ??
      AppColors.genesisMagma;

  @override
  bool updateShouldNotify(_MyTeamColor oldWidget) => color != oldWidget.color;
}

class _MyTeamRow extends StatelessWidget {
  const _MyTeamRow({
    required this.name,
    required this.onChange,
    this.detail = '',
  });

  final String name;

  /// 이름 아래 한 줄(순위·지난 성적). 비면 그리지 않는다.
  final String detail;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 3,
              margin: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: _MyTeamColor.of(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'MY TEAM',
                          style: AppType.caption.copyWith(
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.body.copyWith(
                              color: AppColors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (detail.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        detail,
                        // 큰 글씨에선 두 줄로 넘긴다(말줄임이면 포인트가 잘린다).
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          color: AppColors.textMuted,
                          fontFeatures: AppType.tabular,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            TextButton(
              key: const ValueKey('wec-my-team-change'),
              onPressed: onChange,
              child: const Text('변경'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Endurance 홈의 히어로 — 다음 라운드와 D-day. 누르면 일정 탭.
class _NextRoundHero extends StatelessWidget {
  const _NextRoundHero({
    required this.seasonLabel,
    required this.season,
    required this.round,
    required this.total,
    required this.now,
    required this.onTap,
  });

  final String seasonLabel;
  final int season;
  final WecRound? round;
  final int total;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final round = this.round;
    return AppCard(
      key: const ValueKey('wec-home-next-round'),
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      child: round == null
          ? Text(
              '$season WEC 시즌이 끝났어요',
              style: AppType.headline.copyWith(color: AppColors.white),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '다음 레이스 · $seasonLabel · R${round.round}/$total',
                  style: AppType.caption.copyWith(
                    color: AppColors.textMuted,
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
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.subhead.copyWith(
                    color: AppColors.nameMuted,
                    fontFeatures: AppType.tabular,
                  ),
                ),
                const SizedBox(height: 16),
                // 주인공은 남은 날 수 하나(F1 히어로의 카운트다운 자리).
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    genesisDdayLabel(round.daysUntil(now)),
                    style: AppType.largeTitle.copyWith(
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

/// 홈 섹션 제목(+ 오른쪽 '전체 보기'). F1 홈의 섹션 머리와 같은 크기.
class _HomeSectionHeader extends StatelessWidget {
  const _HomeSectionHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: AppType.title.copyWith(
                fontSize: 20,
                color: AppColors.white,
              ),
            ),
          ),
          if (actionLabel != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      actionLabel!,
                      style: AppType.subhead.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 'D-12' / '오늘 시작' / '진행 중'(첫날이 지난 주말).
String genesisDdayLabel(int daysUntilStart) {
  if (daysUntilStart > 0) return 'D-$daysUntilStart';
  return daysUntilStart == 0 ? '오늘 시작' : '진행 중';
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

class _EmptyCard extends StatelessWidget {
  const _EmptyCard(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Text(
        message,
        style: AppType.body.copyWith(color: AppColors.textMuted),
      ),
    );
  }
}

class _Footnote extends StatelessWidget {
  const _Footnote({required this.source});

  final WecSource? source;

  @override
  Widget build(BuildContext context) {
    final source = this.source;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        [
          '비공식 팬 정보입니다.',
          // CC BY-SA 조건 — 출처와 라이선스를 글자로 남긴다.
          if (source != null)
            '결과·순위 출처: ${source.label}. 레이스가 끝난 뒤 반영까지 하루쯤 걸릴 수 있어요.',
        ].join(' '),
        style: AppType.caption.copyWith(color: AppColors.muted),
      ),
    );
  }
}

/// MY TEAM 줄의 왼쪽 세로 줄. 강조가 아닐 땐 같은 폭을 비워 글자 줄을 맞춘다.
class _FollowBar extends StatelessWidget {
  const _FollowBar({required this.highlighted});

  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 3,
      margin: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(
        color: highlighted ? _MyTeamColor.of(context) : Colors.transparent,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

class _RoundRow extends StatelessWidget {
  const _RoundRow({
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

  /// WEC 배점: 6시간 25점, 8~10시간(바레인 8시간·카타르 1812km) 38점, 르망 50점.
  static String? _longRaceLabel(WecRound round) =>
      switch (wecCircuitInfo(round.id)?.raceLength) {
        '24시간' => '포인트 2배',
        '8시간' || '1812km' => '포인트 1.5배',
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final over = round.isOver(now);
    final raceStart = round.raceStart;
    final winner = round.winner;
    final titleColor = over ? AppColors.nameMuted : AppColors.white;
    final resultLine = [
      if (winner != null)
        '우승 ${winnerName.isNotEmpty ? winnerName : winner.entrant} #${winner.number}',
      ...teamResults.map((r) => r.label),
    ].join(' · ');
    return InkWell(
      key: ValueKey('wec-round-${round.id}'),
      onTap: onTap,
      child: Padding(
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
                          // 큰 글씨에선 칩에 밀려 잘리므로 두 줄까지.
                          maxLines: AppType.nameMaxLines(context),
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
                  // 긴 레이스는 포인트가 더 걸린다(르망 2배, 8~10시간 1.5배). 제목 줄에 칩으로
                  // 두면 D-day 칩과 겹치는 줄에서 라운드 이름이 잘려서 따로 한 줄로 적는다.
                  if (_longRaceLabel(round) case final label?) ...[
                    const SizedBox(height: 3),
                    Text(
                      label,
                      style: AppType.caption.copyWith(
                        color: AppColors.nameMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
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
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 2),
              child: Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StandingRow extends StatelessWidget {
  const _StandingRow({
    super.key,
    required this.position,
    required this.title,
    required this.points,
    required this.highlighted,
    this.subtitle = '',
    this.gap,
    this.onTap,
  });

  /// 1위와의 포인트 차. 1위거나 모르면 null — 포인트 아래에 '-43' 으로 적는다.
  final num? gap;

  final int position;
  final String title;
  final String subtitle;
  final num points;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    if (onTap == null) return _row(context);
    return InkWell(onTap: onTap, child: _row(context));
  }

  Widget _row(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FollowBar(highlighted: highlighted),
            SizedBox(
              width: AppType.scaledWidth(context, 26),
              child: Align(
                alignment: Alignment.topLeft,
                child: Text(
                  '$position',
                  style: AppType.body.copyWith(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: AppType.nameMaxLines(context),
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      color: AppColors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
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
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  wecPointsLabel(points),
                  style: AppType.body.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppType.tabular,
                  ),
                ),
                if (gap != null && gap! > 0) ...[
                  const SizedBox(height: 2),
                  Text(
                    '-${wecPointsLabel(gap!)}',
                    style: AppType.caption.copyWith(
                      color: AppColors.textMuted,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ManufacturerCard extends StatelessWidget {
  const _ManufacturerCard({
    super.key,
    required this.name,
    required this.entries,
    required this.isMine,
    required this.standingLabel,
    required this.onTap,
  });

  final String name;
  final List<WecEntry> entries;
  final bool isMine;

  /// '3위 · 150pt'. 순위에 없는 제조사(새로 합류)는 빈 문자열.
  final String standingLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // 같은 제조사라도 개인 팀이 섞일 수 있다(페라리의 AF Corse) — 팀 이름은 차마다.
    final car = entries.first.car;
    return AppCard(
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 모든 카드에 제조사 색 줄 — MY TEAM 은 이름 옆 'MY' 로 구분한다.
            const _FollowBar(highlighted: true),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.headline.copyWith(
                                  color: AppColors.white,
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
                      if (onTap != null)
                        Icon(
                          Icons.chevron_right,
                          size: 20,
                          color: AppColors.textMuted,
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (car.isNotEmpty) car,
                      if (standingLabel.isNotEmpty) standingLabel,
                    ].join(' · '),
                    style: AppType.caption.copyWith(
                      color: AppColors.textMuted,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                  for (final entry in entries) ...[
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: AppType.scaledWidth(context, 44),
                          child: Text(
                            '#${entry.number}',
                            style: AppType.body.copyWith(
                              color: _MyTeamColor.of(context),
                              fontWeight: FontWeight.w600,
                              fontFeatures: AppType.tabular,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.drivers.isEmpty
                                    ? '드라이버 미정'
                                    // 목록에선 성만 — 전체 이름은 팀 상세에 있다.
                                    : entry.drivers
                                          .map((d) => d.shortName)
                                          .join(' · '),
                                maxLines: AppType.nameMaxLines(context),
                                overflow: TextOverflow.ellipsis,
                                style: AppType.body.copyWith(
                                  color: entry.drivers.isEmpty
                                      ? AppColors.textMuted
                                      : AppColors.white,
                                ),
                              ),
                              if (entry.entrant.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  entry.entrant,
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
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClassifiedRow extends StatelessWidget {
  const _ClassifiedRow({required this.car, required this.highlighted});

  final WecClassifiedCar car;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final classified = car.position != null;
    return Padding(
      key: ValueKey('wec-result-${car.number}'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FollowBar(highlighted: highlighted),
            SizedBox(
              width: AppType.scaledWidth(context, 34),
              child: Align(
                alignment: Alignment.topLeft,
                child: Text(
                  car.positionLabel,
                  style: (classified ? AppType.body : AppType.caption).copyWith(
                    color: classified ? AppColors.white : AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '#${car.number} ${car.entrant}',
                    style: AppType.body.copyWith(
                      color: AppColors.white,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    car.drivers.map((d) => d.name).join(' · '),
                    style: AppType.caption.copyWith(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 2),
                  // 1위는 총 시간, 그 뒤는 격차나 리타이어 사유(한국어로 옮긴 것).
                  Text(
                    [
                      if (car.laps != null) '${car.laps}랩',
                      wecResultTimeKo(car.time),
                    ].where((s) => s.isNotEmpty).join(' · '),
                    style: AppType.caption.copyWith(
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
    );
  }
}

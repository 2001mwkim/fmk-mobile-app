import 'package:flutter/material.dart';

import '../data/circuit_info.dart';
import '../data/gp_guides.dart';
import '../widgets/flag_icon.dart';
import '../data/race_results.dart';
import '../data/races.dart';
import '../data/team_colors.dart';
import '../models/circuit_info.dart';
import '../models/gp_guide.dart';
import '../models/race.dart';
import '../models/race_extras.dart';
import '../models/race_result.dart';
import '../models/race_session.dart';
import '../services/polls_repository.dart';
import '../services/race_results_repository.dart';
import '../services/tyre_allocation_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_card.dart';
import '../widgets/app_chip.dart';
import '../widgets/circuit_map.dart';
import '../widgets/live_session_builder.dart';
import '../widgets/race_live_classification_panel.dart';
import '../widgets/race_polls_card.dart';
import '../widgets/race_result_classification_panel.dart';
import '../widgets/share_card.dart';

// 웹 상세 페이지 전용 색 (page.tsx / globals 에서 사용하는 값).
final Color _muted = AppColors.muted; // #7880a0
final Color _heroSub = AppColors.heroSub; // #8088a8
final Color _nameMuted = AppColors.nameMuted; // #aab0cc
final Color _tileSurface = AppColors.tileSurface; // #0e1018
final Color _faintBorder = AppColors.faintBorder; // white/6

class RaceDetailScreen extends StatefulWidget {
  const RaceDetailScreen({
    super.key,
    required this.race,
    this.resultsRepository,
    this.pollsRepository,
    this.tyreService,
  });

  final Race race;

  /// 테스트/개발용 주입 지점. 기본값은 실서버(/api/race-results).
  final RaceResultsRepository? resultsRepository;

  /// 테스트용 팬 투표 저장소 주입 지점. 기본값은 collector(Cloudflare).
  final PollsRepository? pollsRepository;

  /// 테스트용 타이어 컴파운드 원격 소스. 기본값은 collector(Cloudflare).
  final TyreAllocationService? tyreService;

  @override
  State<RaceDetailScreen> createState() => _RaceDetailScreenState();
}

class _RaceDetailScreenState extends State<RaceDetailScreen> {
  Race get race => widget.race;

  // 첫 프레임은 번들된 정적 결과(없으면 빈 목록 → "준비 중" 카드)로 그리고,
  // 서버 결과(세션별)가 오면 교체한다. 서버 실패/미존재 시 기존 상태 유지.
  late List<RaceResultEntry> _results;

  /// 서버가 내려준 세션별 결과(FP1~레이스, 주말 순서). null 이면 정적 경로.
  List<SessionResultData>? _sessions;
  String? _selectedSessionType;

  /// collector `/tyres.json` 의 이 GP 컴파운드 — 번들 정적값보다 우선.
  TyreAllocation? _remoteTyres;

  /// 서버(F1DB)가 주는 이 서킷의 지난 기록 — 번들 '최근 우승자'보다 우선.
  CircuitHistory? _history;

  @override
  void initState() {
    super.initState();
    if (!race.isCancelled) _loadRemoteTyres();
    if (!race.isCancelled) _loadCircuitHistory();
    _results = getRaceResults(race.id) ?? const <RaceResultEntry>[];
    if (getRaceStatus(race) == RaceStatus.ended && !race.isCancelled) {
      _refreshResults();
    }
  }

  Future<void> _loadRemoteTyres() async {
    final service = widget.tyreService ?? TyreAllocationService.instance;
    final tyres = (await service.load())[race.id];
    if (tyres == null || !mounted) return;
    setState(() => _remoteTyres = tyres);
  }

  Future<void> _loadCircuitHistory() async {
    final repository =
        widget.resultsRepository ?? const HttpRaceResultsRepository();
    if (repository is! CircuitHistorySource) return;
    CircuitHistory? history;
    try {
      history = await (repository as CircuitHistorySource).fetchCircuitHistory(
        raceId: race.id,
      );
    } catch (_) {
      return; // 실패하면 번들 가이드의 우승자 목록을 그대로 쓴다.
    }
    if (history == null || !mounted) return;
    setState(() => _history = history);
  }

  Future<void> _refreshResults() async {
    final repository =
        widget.resultsRepository ?? const HttpRaceResultsRepository();
    List<SessionResultData>? sessions;
    try {
      sessions = await repository.fetchSessionResults(raceId: race.id);
    } catch (_) {
      return; // 어떤 실패도 화면을 깨지 않는다 — 기존 카드 유지.
    }
    if (sessions == null || sessions.isEmpty || !mounted) return;
    setState(() {
      _sessions = sessions;
      // 기본 선택: 레이스(주말의 결론). 아직 레이스 전이면 가장 최근 세션.
      _selectedSessionType = sessions!.any((s) => s.sessionType == 'RACE')
          ? 'RACE'
          : sessions.last.sessionType;
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = getRaceDisplayStatus(race);
    final circuitInfo = getCircuitInfo(race.id);
    final guide = getGpGuide(race.id);
    // 종료(취소 제외) 그랑프리면 결과 노출 (결과 없으면 placeholder).
    final showResultCard =
        getRaceStatus(race) == RaceStatus.ended && !race.isCancelled;
    final results = showResultCard ? _results : const <RaceResultEntry>[];

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: AppLayout.pagePadding(context),
          children: [
            const _DetailBackButton(),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                race.isCancelled ? '그랑프리 상세 · 취소됨' : '그랑프리 상세 · R${race.round}',
                style: AppType.caption.copyWith(
                  color: _muted,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.6,
                ),
              ),
            ),
            const SizedBox(height: 12),
            // 라이브 순위 패널 (실데이터 없으면 렌더되지 않음)
            LiveSessionBuilder(
              builder: (_, snapshot, isStale) => RaceLiveClassificationPanel(
                snapshot: snapshot,
                raceId: race.id,
                isStale: isStale,
              ),
            ),
            _HeroCard(race: race, status: status),
            if (showResultCard) ...[
              const SizedBox(height: 12),
              // 서버 세션별 결과가 있으면 세션 선택 탭 + 패널.
              // 없으면 번들 정적 레이스 결과, 그마저 없으면 placeholder 유지.
              if (_sessions != null)
                _buildSessionResults()
              else if (results.isEmpty)
                const _RaceResultsPlaceholderCard()
              else ...[
                RaceResultClassificationPanel(results: results),
                _ShareResultButton(
                  onPressed: () => _shareResults(results, 'RACE', null),
                ),
              ],
            ],
            // 팬 투표: 서버가 이 GP 를 모르거나 실패하면 카드가 스스로 숨는다.
            if (!race.isCancelled) ...[
              const SizedBox(height: 12),
              RacePollsCard(race: race, repository: widget.pollsRepository),
            ],
            const SizedBox(height: 12),
            _SessionScheduleCard(race: race),
            if (guide != null) ...[
              const SizedBox(height: 12),
              _GpGuideCard(
                race: race,
                guide: guide,
                tyres: _remoteTyres ?? guide.tyres,
                history: _history,
              ),
            ],
            if (circuitInfo != null) ...[
              const SizedBox(height: 12),
              _CircuitInfoCard(
                race: race,
                info: circuitInfo,
                lapRecord: guide?.lapRecord,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 세션 선택 탭 + 선택된 세션의 결과 패널.
  Widget _buildSessionResults() {
    final sessions = _sessions!;
    final selected = sessions.firstWhere(
      (s) => s.sessionType == _selectedSessionType,
      orElse: () => sessions.last,
    );
    // 레이스/스프린트만 갭 기반 표기(연습·퀄리는 행별 랩타임).
    final gapBased =
        selected.sessionType == 'RACE' || selected.sessionType == 'SPRINT';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (sessions.length > 1) ...[
          _SessionResultTabs(
            types: [for (final s in sessions) s.sessionType],
            selected: selected.sessionType,
            onChanged: (type) => setState(() => _selectedSessionType = type),
          ),
          const SizedBox(height: 10),
        ],
        RaceResultClassificationPanel(
          results: selected.data.entries,
          statusLabel: selected.data.isOfficial ? '공식 결과' : '잠정 결과',
          title: '${raceSessionTypeLabel(selected.sessionType)} 결과',
          gapBased: gapBased,
        ),
        if (selected.data.fastestLap != null ||
            selected.data.driverOfTheDay != null)
          _RaceHighlights(
            fastestLap: selected.data.fastestLap,
            driverOfTheDay: selected.data.driverOfTheDay,
          ),
        if (selected.data.entries.isNotEmpty)
          _ShareResultButton(
            onPressed: () => _shareResults(
              selected.data.entries,
              selected.sessionType,
              selected.data.isOfficial ? null : '잠정 결과',
            ),
          ),
      ],
    );
  }

  void _shareResults(
    List<RaceResultEntry> entries,
    String sessionType,
    String? note,
  ) {
    final session = raceSessionTypeLabel(sessionType);
    final gapBased = sessionType == 'RACE' || sessionType == 'SPRINT';
    showShareCardSheet(
      context,
      fileName: 'via-formula-${race.id}-${sessionType.toLowerCase()}',
      text: '${race.nameKo} $session 결과 · 비아 포뮬러',
      card: ShareCard(
        eyebrow: 'R${race.round} · ${race.startDate.substring(0, 4)}',
        title: '${race.nameKo} $session 결과',
        rows: shareRowsFromResults(entries, gapBased: gapBased),
        note: note,
      ),
    );
  }
}

/// 결과 패널 아래 '이미지로 공유' 버튼.
class _ShareResultButton extends StatelessWidget {
  const _ShareResultButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        key: const ValueKey('result-share'),
        onPressed: onPressed,
        icon: Icon(
          Icons.ios_share_rounded,
          size: 16,
          color: AppColors.textMuted,
        ),
        label: Text(
          '이미지로 공유',
          style: AppType.subhead.copyWith(color: AppColors.textMuted),
        ),
      ),
    );
  }
}

/// 세션별 결과 선택 탭(FP1 | 퀄리파잉 | 레이스 …). 순위 탭 토글과 같은
/// 알약 스타일 — 활성 칩은 반전(레드는 '진행 중' 전용이라 쓰지 않는다).
class _SessionResultTabs extends StatelessWidget {
  const _SessionResultTabs({
    required this.types,
    required this.selected,
    required this.onChanged,
  });

  final List<String> types;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final type in types) ...[
            _chip(type),
            if (type != types.last) const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  Widget _chip(String type) {
    final isActive = type == selected;
    return Material(
      color: isActive ? AppColors.white : AppColors.card,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => onChanged(type),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            raceSessionTypeLabel(type),
            style: AppType.caption.copyWith(
              color: isActive ? AppColors.background : AppColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailBackButton extends StatelessWidget {
  const _DetailBackButton();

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
            padding: const EdgeInsets.only(left: 10, right: 14),
            height: 40,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.chevron_left, size: 22, color: AppColors.white),
                SizedBox(width: 2),
                Text(
                  '일정으로',
                  style: AppType.subhead.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.race, required this.status});

  final Race race;
  final String status;

  static const BorderRadius _radius = AppRadius.cardBorder;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: AppColors.card, borderRadius: _radius),
      child: ClipRRect(
        borderRadius: _radius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TrackMapPanel(race: race, status: status),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _Flag(race.countryKo, size: 26),
                      Expanded(
                        child: Text(
                          race.nameKo,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.title.copyWith(color: AppColors.white),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${race.circuitKo} · ${race.locationLabel}',
                    style: AppType.subhead.copyWith(color: _heroSub),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${race.startDate} – ${race.endDate}',
                    style: AppType.subhead.copyWith(
                      color: AppColors.textMuted,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                  if (race.hasSprint) ...[
                    const SizedBox(height: 12),
                    const AppChip(
                      label: '스프린트 주말',
                      variant: AppChipVariant.blue,
                    ),
                  ],
                  if (race.isCancelled && race.cancelNote != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      race.cancelNote!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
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
    );
  }
}

class _TrackMapPanel extends StatelessWidget {
  const _TrackMapPanel({required this.race, required this.status});

  final Race race;
  final String status;

  @override
  Widget build(BuildContext context) {
    final statusVariant = status == RaceStatus.inProgress
        ? AppChipVariant.red
        : AppChipVariant.neutral;

    return SizedBox(
      height: 158,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: _faintBorder)),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: SvgCircuitMap(assetPath: _circuitAssetPath(race.id)),
            ),
            Positioned(
              left: 14,
              top: 12,
              child: _RoundPill(
                label: race.isCancelled ? '취소된 그랑프리' : 'ROUND ${race.round}',
              ),
            ),
            Positioned(
              right: 14,
              top: 12,
              child: AppChip(label: status, variant: statusVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundPill extends StatelessWidget {
  const _RoundPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.scrimPill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: AppType.caption.copyWith(
          color: AppColors.scrimPillText,
          fontWeight: FontWeight.w600,
          fontFeatures: AppType.tabular,
        ),
      ),
    );
  }
}

class _Flag extends StatelessWidget {
  const _Flag(this.countryKo, {required this.size});

  final String countryKo;
  final double size;

  @override
  Widget build(BuildContext context) {
    // 이모지 대신 벡터 국기(FlagIcon) — 기기별 이모지 룩 편차 제거.
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: FlagIcon(countryKo: countryKo, size: size),
    );
  }
}

class _SessionScheduleCard extends StatelessWidget {
  const _SessionScheduleCard({required this.race});

  final Race race;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle('세션 일정'),
          const SizedBox(height: 14),
          if (race.sessions.isEmpty)
            Text(
              race.cancelNote ?? '세션 일정이 없습니다.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
            )
          else
            _SessionScheduleList(race: race),
        ],
      ),
    );
  }
}

// 날짜별 타임라인을 평면으로 배치하고, 현재 세션 또는 가장 가까운
// 예정 세션 하나만 강조한다. 시각은 기기 시간대의 24시간제(display_time.dart).
class _SessionScheduleList extends StatelessWidget {
  const _SessionScheduleList({required this.race});

  final Race race;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final statuses = <RaceSession, SessionStatus>{
      for (final session in race.sessions)
        session: getSessionStatus(race, session, now),
    };
    RaceSession? highlightedSession;
    for (final session in race.sessions) {
      if (statuses[session] == SessionStatus.live) {
        highlightedSession = session;
        break;
      }
    }
    if (highlightedSession == null) {
      for (final session in race.sessions) {
        if (statuses[session] == SessionStatus.upcoming) {
          highlightedSession = session;
          break;
        }
      }
    }

    // 날짜(=하루)별 그룹화 — 데이터 순서(금→토→일) 유지.
    final groups = <_SessionGroup>[];
    for (final session in race.sessions) {
      // 기기 시간대의 날짜로 묶는다 — 시차에 따라 같은 세션이 다른 날이 된다.
      final date = sessionDateLabel(race, session);
      if (groups.isNotEmpty && groups.last.date == date) {
        groups.last.sessions.add(session);
      } else {
        groups.add(_SessionGroup(date, [session]));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var g = 0; g < groups.length; g++) ...[
          if (g > 0) ...[
            const SizedBox(height: 10),
            Divider(height: 1, thickness: 1, color: AppColors.rowBorder),
            const SizedBox(height: 10),
          ],
          _DayLabel(date: groups[g].date),
          const SizedBox(height: 4),
          _SessionTimeline(
            race: race,
            sessions: groups[g].sessions,
            statuses: statuses,
            highlightedSession: highlightedSession,
          ),
        ],
      ],
    );
  }
}

class _DayLabel extends StatelessWidget {
  const _DayLabel({required this.date});

  final String date;

  @override
  Widget build(BuildContext context) {
    final parts = date.split(' ');
    final dateText = parts.isNotEmpty ? parts.first : date;
    final dowText = parts.length > 1 ? parts[1] : '';
    final label = dowText.isEmpty ? dateText : '$dateText $dowText';

    return Text(
      label,
      style: AppType.subhead.copyWith(
        color: _muted,
        fontWeight: FontWeight.w600,
        fontFeatures: AppType.tabular,
      ),
    );
  }
}

class _SessionTimeline extends StatelessWidget {
  const _SessionTimeline({
    required this.race,
    required this.sessions,
    required this.statuses,
    required this.highlightedSession,
  });

  final Race race;
  final List<RaceSession> sessions;
  final Map<RaceSession, SessionStatus> statuses;
  final RaceSession? highlightedSession;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (sessions.length > 1)
          Positioned(
            left: 5,
            top: 24,
            bottom: 24,
            child: SizedBox(
              width: 1,
              child: ColoredBox(color: AppColors.divider),
            ),
          ),
        Column(
          children: [
            for (final session in sessions)
              _SessionRow(
                status: statuses[session]!,
                session: session,
                time: sessionTimeLabel(race, session),
                isHighlighted: identical(session, highlightedSession),
              ),
          ],
        ),
      ],
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.status,
    required this.session,
    required this.time,
    required this.isHighlighted,
  });

  final SessionStatus status;
  final RaceSession session;

  /// 시작 시각(기기 시간대).
  final String time;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context) {
    final isEnded = status == SessionStatus.ended;
    final color = isHighlighted ? AppColors.white : AppColors.nameMuted;
    // 레드는 실제로 진행 중인 세션에만 — 다음 예정 세션 강조는 무채색.
    final isLive = status == SessionStatus.live;
    final highlightTint = isLive ? AppColors.red : AppColors.white;

    Widget content = Container(
      key: isHighlighted ? const ValueKey('highlighted-session-row') : null,
      constraints: const BoxConstraints(minHeight: 46),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: isHighlighted
          ? BoxDecoration(
              color: highlightTint.withValues(alpha: isLive ? 0.12 : 0.07),
              borderRadius: AppRadius.mediumBorder,
            )
          : null,
      child: Row(
        children: [
          Expanded(
            child: Text(
              session.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.body.copyWith(
                color: color,
                fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            time,
            style: AppType.body.copyWith(
              color: isHighlighted ? AppColors.white : _muted,
              fontWeight: FontWeight.w600,
              fontFeatures: AppType.tabular,
            ),
          ),
        ],
      ),
    );

    if (isEnded) {
      content = Opacity(opacity: 0.4, child: content);
    }
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isHighlighted ? highlightTint : AppColors.dotInactive,
                ),
              ),
            ),
          ),
          Expanded(child: content),
        ],
      ),
    );
  }
}

class _SessionGroup {
  _SessionGroup(this.date, this.sessions);

  final String date;
  final List<RaceSession> sessions;
}

class _CircuitInfoCard extends StatelessWidget {
  const _CircuitInfoCard({
    required this.race,
    required this.info,
    this.lapRecord,
  });

  final Race race;
  final CircuitInfo info;
  final GpLapRecord? lapRecord;

  @override
  Widget build(BuildContext context) {
    final stats = <_CircuitStat>[
      if (info.lengthKm != null)
        _CircuitStat('서킷 길이', _formatNumber(info.lengthKm!), unit: 'km'),
      if (info.turns != null) _CircuitStat('코너 수', '${info.turns}'),
      if (info.laps != null) _CircuitStat('레이스 랩 수', '${info.laps}'),
      if (info.distanceKm != null)
        _CircuitStat('총 거리', info.distanceKm!.toStringAsFixed(1), unit: 'km'),
      if (info.firstYear != null) _CircuitStat('첫 개최', '${info.firstYear}'),
      // 통산 개최 — 0(신규 서킷)이면 숨긴다.
      if ((info.totalRacesHeld ?? 0) > 0)
        _CircuitStat('통산 개최', '${info.totalRacesHeld}', unit: '회'),
    ];

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle('서킷 정보'),
          const SizedBox(height: 6),
          Text(
            '${race.circuitKo} · ${race.locationLabel}',
            style: AppType.caption.copyWith(color: _muted),
          ),
          if (stats.isNotEmpty) ...[
            const SizedBox(height: 16),
            _CircuitStatStrip(stats: stats),
          ],
          if (lapRecord != null) ...[
            const SizedBox(height: 16),
            Divider(height: 1, thickness: 1, color: AppColors.rowBorder),
            const SizedBox(height: 14),
            _LapRecordRow(record: lapRecord!),
          ],
          const SizedBox(height: 14),
          Divider(height: 1, color: _faintBorder),
          const SizedBox(height: 10),
          Text(
            'Circuit layouts: F1DB (CC BY 4.0)',
            style: AppType.caption.copyWith(color: AppColors.textEnded),
          ),
        ],
      ),
    );
  }
}

// 서킷 지표를 F1 중계 그래픽풍 스탯 스트립으로 — 3열 × N행, 열 사이는
// 세로 헤어라인으로만 구분(박스 중첩 없음). 값은 큰 Pretendard, 단위는
// 작은 뮤트로 분리해 숫자가 먼저 읽히게 한다.
class _CircuitStatStrip extends StatelessWidget {
  const _CircuitStatStrip({required this.stats});

  final List<_CircuitStat> stats;

  static const int _cols = 3;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < stats.length; i += _cols) {
      final cells = <Widget>[];
      for (var c = 0; c < _cols; c++) {
        final idx = i + c;
        final hasStat = idx < stats.length;
        if (c > 0) {
          // 다음 슬롯이 비어 있으면 헤어라인도 그리지 않는다.
          cells.add(
            hasStat
                ? Container(
                    width: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 14),
                    color: AppColors.rowBorder,
                  )
                : const SizedBox(width: 29),
          );
        }
        cells.add(
          Expanded(
            child: hasStat
                ? _CircuitStatCell(stat: stats[idx])
                : const SizedBox.shrink(),
          ),
        );
      }
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 16));
      rows.add(IntrinsicHeight(child: Row(children: cells)));
    }
    return Column(children: rows);
  }
}

class _CircuitStatCell extends StatelessWidget {
  const _CircuitStatCell({required this.stat});

  final _CircuitStat stat;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 숫자는 말줄임으로 자르지 않는다 — 큰 글씨에서 '5.278 km' 가 '5.… km'
        // 로 나왔다. 칸에 안 들어가면 값·단위를 함께 줄여서라도 전부 보여준다.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                stat.value,
                maxLines: 1,
                style: AppType.title.copyWith(
                  color: AppColors.white,
                  fontFeatures: AppType.tabular,
                ),
              ),
              if (stat.unit != null) ...[
                const SizedBox(width: 3),
                Text(
                  stat.unit!,
                  style: AppType.caption.copyWith(color: _muted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          stat.label,
          // 한 줄에 안 들어가는 라벨('레이스 랩 수')은 자르지 말고 내려 쓴다.
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppType.caption.copyWith(color: _muted),
        ),
      ],
    );
  }
}

/// 결과 데이터가 아직 없는 종료 그랑프리용 placeholder 카드.
/// (결과가 있으면 [RaceResultClassificationPanel] 이 대신 렌더링된다.)
class _RaceResultsPlaceholderCard extends StatelessWidget {
  const _RaceResultsPlaceholderCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          _SectionTitle('레이스 결과'),
          SizedBox(height: 14),
          _ResultsPlaceholder(),
        ],
      ),
    );
  }
}

class _ResultsPlaceholder extends StatelessWidget {
  const _ResultsPlaceholder();

  @override
  Widget build(BuildContext context) {
    return DottedBorderBox(
      child: Column(
        children: [
          Text(
            '결과 데이터 준비 중',
            style: AppType.body.copyWith(
              color: _nameMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 4),
          Text(
            '공식 결과가 반영되면 표시됩니다.',
            style: AppType.caption.copyWith(color: _muted),
          ),
        ],
      ),
    );
  }
}

class DottedBorderBox extends StatelessWidget {
  const DottedBorderBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // 웹 원본은 border-dashed 였지만 카드 테두리를 없애면서 표면 색만 남겼다.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(
        color: _tileSurface,
        borderRadius: AppRadius.mediumBorder,
      ),
      child: child,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: AppType.headline.copyWith(color: AppColors.white));
  }
}

class _CircuitStat {
  const _CircuitStat(this.label, this.value, {this.unit});

  final String label;
  final String value;
  final String? unit;
}

/// 서킷 정보 카드 하단의 랩 레코드 행 — 결승 레이스 중 기록(퀄리 아님).
/// 기록은 라이브 타이밍과 같은 퍼플(F1 패스티스트 랩 관례색)의 큰 타이포로.
class _LapRecordRow extends StatelessWidget {
  const _LapRecordRow({required this.record});

  final GpLapRecord record;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // 이름 쪽이 남는 폭을 쓰고(길면 줄바꿈) 기록은 항상 온전히 보인다.
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('랩 레코드', style: AppType.caption.copyWith(color: _muted)),
              const SizedBox(height: 4),
              Text(
                '${record.driverKo} · ${record.year}',
                style: AppType.subhead.copyWith(color: _nameMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          record.time,
          style: AppType.title.copyWith(
            color: AppColors.timingPurple,
            fontFeatures: AppType.tabular,
          ),
        ),
      ],
    );
  }
}

/// 관전 가이드 카드 — 타이어 할당·서킷 특성·관전 포인트·최근 우승자.
/// 데이터는 lib/data/gp_guides.dart 큐레이션(빠진 섹션은 렌더하지 않는다).
class _GpGuideCard extends StatelessWidget {
  const _GpGuideCard({
    required this.race,
    required this.guide,
    required this.tyres,
    this.history,
  });

  final Race race;
  final GpGuide guide;

  /// 서버가 준 이 서킷의 지난 기록(없으면 번들 우승자 목록).
  final CircuitHistory? history;

  /// 원격(/tyres.json) 값이 있으면 그것, 없으면 번들 정적값.
  final TyreAllocation? tyres;

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[];

    // 타이어: 미발표 상태는 안내 문구, 취소 GP 는 섹션 자체를 숨긴다.
    final tyres = this.tyres;
    if (tyres != null) {
      sections.add(
        _GuideSection(
          label: '타이어 컴파운드',
          child: _TyreAllocationRow(tyres: tyres),
        ),
      );
    } else if (!race.isCancelled) {
      sections.add(
        _GuideSection(
          label: '타이어 컴파운드',
          child: Text(
            '피렐리 발표 예정',
            style: AppType.subhead.copyWith(color: _nameMuted),
          ),
        ),
      );
    }

    if (guide.traits != null) {
      sections.add(
        _GuideSection(
          label: '서킷 특성',
          child: _TraitGauges(traits: guide.traits!),
        ),
      );
    }

    if (guide.watchPoints.isNotEmpty) {
      sections.add(
        _GuideSection(
          label: '관전 포인트',
          child: _WatchPointList(points: guide.watchPoints),
        ),
      );
    }

    final history = this.history;
    // 서버 기록이 있으면 그쪽(레이스마다 저절로 갱신), 없으면 번들 큐레이션.
    final winners = history != null
        ? [
            for (final winner in history.winners)
              GpWinner(
                year: winner.year,
                driverKo: winner.driverKo,
                teamKo: winner.teamKo,
              ),
          ]
        : guide.recentWinners;
    if (winners.isNotEmpty) {
      final notes = <String>[
        if (history != null && history.mostWins.isNotEmpty)
          '최다 우승 ${history.mostWins.map((entry) => entry.$1).join(' · ')} '
              '${history.mostWins.first.$2}회',
        if (history?.lastPole case final pole?)
          '${pole.year} 폴 포지션 ${pole.driverKo}',
      ];
      sections.add(
        _GuideSection(
          label: '최근 우승자',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RecentWinnerList(winners: winners),
              for (final note in notes)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    note,
                    style: AppType.subhead.copyWith(color: _nameMuted),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (sections.isEmpty) return const SizedBox.shrink();

    // 섹션 사이는 중첩 박스 대신 얇은 디바이더 — 세션 일정 카드와 같은 문법.
    final children = <Widget>[
      const _SectionTitle('관전 가이드'),
      const SizedBox(height: 16),
    ];
    for (var i = 0; i < sections.length; i++) {
      if (i > 0) {
        children.add(const SizedBox(height: 16));
        children.add(
          Divider(height: 1, thickness: 1, color: AppColors.rowBorder),
        );
        children.add(const SizedBox(height: 14));
      }
      children.add(sections[i]);
    }

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

/// 관전 가이드의 소제목(뮤트 라벨) + 내용 묶음.
class _GuideSection extends StatelessWidget {
  const _GuideSection({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppType.caption.copyWith(color: _muted)),
        const SizedBox(height: 10),
        child,
      ],
    );
  }
}

/// 컴파운드 3종을 피렐리 실물 마킹색 링(소프트=레드/미디엄=옐로/하드=화이트)
/// 으로 표기. 미디엄 옐로는 "노란색 금지" 규칙의 승인 예외(app_colors.dart).
class _TyreAllocationRow extends StatelessWidget {
  const _TyreAllocationRow({required this.tyres});

  final TyreAllocation tyres;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _TyreRing(
            compound: tyres.soft,
            label: '소프트',
            ringColor: AppColors.tyreSoft,
            labelColor: AppColors.tyreSoftLabel,
          ),
        ),
        Expanded(
          child: _TyreRing(
            compound: tyres.medium,
            label: '미디엄',
            ringColor: AppColors.tyreMedium,
            labelColor: AppColors.tyreMediumLabel,
          ),
        ),
        Expanded(
          child: _TyreRing(
            compound: tyres.hard,
            label: '하드',
            ringColor: AppColors.tyreHard,
            labelColor: AppColors.tyreHardLabel,
          ),
        ),
      ],
    );
  }
}

class _TyreRing extends StatelessWidget {
  const _TyreRing({
    required this.compound,
    required this.label,
    required this.ringColor,
    required this.labelColor,
  });

  final String compound;
  final String label;
  final Color ringColor;

  /// 라벨 텍스트 색 — 라이트 테마에선 링 색보다 진한 변형(팔레트 참조).
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // 실물 타이어 사이드월처럼 검은 원판 + 컬러 링, 은은한 글로우.
        Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.pureBlack,
            border: Border.all(color: ringColor, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: ringColor.withValues(alpha: 0.28),
                blurRadius: 14,
              ),
            ],
          ),
          child: Text(
            compound,
            style: AppType.body.copyWith(
              // 원판이 테마와 무관하게 검정(실물 타이어)이라 항상 흰색.
              color: AppColors.pureWhite,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: AppType.caption.copyWith(
            color: labelColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// 서킷 성격 게이지 3종(1~5). 채움은 모노톤 — 레드 액센트는 라이브 전용이라
/// 쓰지 않는다.
class _TraitGauges extends StatelessWidget {
  const _TraitGauges({required this.traits});

  final GpTraits traits;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _TraitGaugeRow(
          label: '다운포스',
          level: traits.downforce,
          levelText: _levelWord(traits.downforce),
        ),
        const SizedBox(height: 12),
        _TraitGaugeRow(
          label: '타이어 부하',
          level: traits.tyreStress,
          levelText: _levelWord(traits.tyreStress),
        ),
        const SizedBox(height: 12),
        _TraitGaugeRow(
          label: '추월 난이도',
          level: traits.overtaking,
          levelText: _difficultyWord(traits.overtaking),
        ),
      ],
    );
  }

  static String _levelWord(int level) {
    switch (level) {
      case 1:
        return '매우 낮음';
      case 2:
        return '낮음';
      case 3:
        return '보통';
      case 4:
        return '높음';
      default:
        return '매우 높음';
    }
  }

  static String _difficultyWord(int level) {
    switch (level) {
      case 1:
        return '매우 쉬움';
      case 2:
        return '쉬움';
      case 3:
        return '보통';
      case 4:
        return '어려움';
      default:
        return '매우 어려움';
    }
  }
}

class _TraitGaugeRow extends StatelessWidget {
  const _TraitGaugeRow({
    required this.label,
    required this.level,
    required this.levelText,
  });

  final String label;
  final int level;
  final String levelText;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          // 라벨 열은 글자 크기를 따라 넓힌다 — 고정 78 이면 큰 글씨에서
          // '타이어 부/하'처럼 낱말 중간에서 꺾인다.
          width: AppType.scaledWidth(context, 78),
          child: Text(
            label,
            style: AppType.subhead.copyWith(color: _nameMuted),
          ),
        ),
        Expanded(
          child: Row(
            children: [
              for (var i = 1; i <= 5; i++) ...[
                if (i > 1) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      // 채움은 본문색 단색, 빈 칸은 흐린 본문색 — 대비가
                      // 충분해 레드 없이도 칸 수가 읽힌다.
                      color: i <= level
                          ? AppColors.white
                          : AppColors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: AppType.scaledWidth(context, 76),
          child: Text(
            levelText,
            textAlign: TextAlign.right,
            style: AppType.subhead.copyWith(color: AppColors.white),
          ),
        ),
      ],
    );
  }
}

class _WatchPointList extends StatelessWidget {
  const _WatchPointList({required this.points});

  final List<String> points;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < points.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 매거진식 번호(01 02 03) — 불릿/바보다 편집물 톤이 산다.
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  (i + 1).toString().padLeft(2, '0'),
                  style: AppType.caption.copyWith(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  points[i],
                  style: AppType.body.copyWith(
                    height: 1.5,
                    color: AppColors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _RecentWinnerList extends StatelessWidget {
  const _RecentWinnerList({required this.winners});

  final List<GpWinner> winners;

  @override
  Widget build(BuildContext context) {
    // 평면 행 + 팀 컬러 스트라이프(순위 화면과 같은 문법) — 박스 중첩 제거.
    return Column(
      children: [
        for (var i = 0; i < winners.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                // 연도 네 자리가 한 줄에 들어가게 글자 크기를 따라 넓힌다.
                width: AppType.scaledWidth(context, 42),
                child: Text(
                  '${winners[i].year}',
                  maxLines: 1,
                  softWrap: false,
                  style: AppType.subhead.copyWith(
                    color: _muted,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ),
              Container(
                width: 3,
                height: 16,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: getTeamColor(winners[i].teamKo),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Expanded(
                child: Text(
                  winners[i].driverKo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                // 다른 곳에서 열린 해는 꼬리표를 붙인다('레드불 레이싱 · 세팡 개최').
                [winners[i].teamKo, ?winners[i].noteKo].join(' · '),
                style: AppType.subhead.copyWith(color: _nameMuted),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 레이스 결과 아래의 부가 기록 두 줄 — 패스티스트 랩·팬 투표 '오늘의 드라이버'.
class _RaceHighlights extends StatelessWidget {
  const _RaceHighlights({this.fastestLap, this.driverOfTheDay});

  final RaceHighlight? fastestLap;
  final RaceHighlight? driverOfTheDay;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, RaceHighlight item, String detail) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            Container(
              width: 3,
              height: 16,
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(
                color: getTeamColor(item.teamKo),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Text(label, style: AppType.subhead.copyWith(color: _nameMuted)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.driverKo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.subhead.copyWith(
                  color: AppColors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              detail,
              style: AppType.subhead.copyWith(
                color: _nameMuted,
                fontFeatures: AppType.tabular,
              ),
            ),
          ],
        ),
      );
    }

    final fastest = fastestLap;
    final voted = driverOfTheDay;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
      child: Column(
        children: [
          if (fastest != null)
            row(
              '패스티스트 랩',
              fastest,
              [
                ?fastest.time,
                if (fastest.lap != null) '${fastest.lap}랩',
              ].join(' · '),
            ),
          if (voted != null)
            row(
              '오늘의 드라이버',
              voted,
              voted.percentage == null ? '' : '${voted.percentage}%',
            ),
        ],
      ),
    );
  }
}

// 같은 서킷의 이후 시즌 그랑프리는 처음 만든 SVG 를 이어 쓴다(circuitDataKey).
String _circuitAssetPath(String raceId) =>
    'assets/circuits/${circuitDataKey(raceId)}.svg';

String _formatNumber(double value) {
  var text = value.toStringAsFixed(3);
  while (text.contains('.') && text.endsWith('0')) {
    text = text.substring(0, text.length - 1);
  }
  if (text.endsWith('.')) {
    text = text.substring(0, text.length - 1);
  }
  return text;
}

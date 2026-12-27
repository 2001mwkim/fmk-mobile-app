import 'package:flutter/material.dart';

import '../data/season.dart';
import '../data/standings.dart' as static_standings;
import '../data/team_colors.dart';
import '../models/standing.dart';
import '../services/race_results_repository.dart';
import '../services/standings_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_card.dart';
import '../widgets/app_ui.dart';
import '../widgets/share_card.dart';
import 'driver_detail_screen.dart';
import 'team_detail_screen.dart';

// 웹 순위 페이지 전용 색.
final Color _muted = AppColors.muted; // #7880a0
final Color _rowBorder = AppColors.rowBorder; // white/5 (행 구분선)

enum _StandingsTab { drivers, constructors }

class StandingsScreen extends StatefulWidget {
  const StandingsScreen({
    super.key,
    this.repository,
    this.resultsRepository = const HttpRaceResultsRepository(),
  });

  /// 테스트/개발용 주입 지점. 기본값은 실서버(/api/standings).
  final StandingsRepository? repository;
  final RaceResultsRepository resultsRepository;

  @override
  State<StandingsScreen> createState() => _StandingsScreenState();
}

class _StandingsScreenState extends State<StandingsScreen> {
  _StandingsTab _tab = _StandingsTab.drivers;

  // 첫 프레임은 번들된 정적 순위로 그리고(로딩 화면 없음), 서버 응답이
  // 오면 최신 순위로 교체한다. 서버 실패 시 정적 데이터가 그대로 남는다.
  List<DriverStanding> _drivers = static_standings.driverStandings;
  List<ConstructorStanding> _constructors =
      static_standings.constructorStandings;

  /// 지금 떠 있는 표의 시즌 — 문구('n 시즌 최종/기준')는 시계가 아니라 이 값을 따른다.
  int? _dataSeason = static_standings.kBundledStandingsSeason;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final repository = widget.repository ?? const HttpStandingsRepository();
    final snapshot = await repository.fetchLatest();
    if (snapshot == null || !mounted) return;
    setState(() {
      _drivers = snapshot.driverStandings;
      _constructors = snapshot.constructorStandings;
      _dataSeason = snapshot.season;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDrivers = _tab == _StandingsTab.drivers;

    return Scaffold(
      // 아래는 떠 있는 탭 바 밑으로 흐르게 둔다(여백은 pagePadding 이 준다).
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: AppLayout.pagePadding(context),
          children: [
            // 상단 제목/설명
            AppPageHeader(
              title: '챔피언십 순위',
              eyebrow: seasonStandingsLabel(null, _dataSeason),
              trailing: IconButton(
                key: const ValueKey('standings-share'),
                tooltip: '이미지로 공유',
                onPressed: () => _share(isDrivers),
                icon: Icon(Icons.ios_share_rounded, color: AppColors.white),
              ),
            ),
            const SizedBox(height: 16),
            // 드라이버 / 컨스트럭터 알약 토글
            _SegmentedTabs(
              tab: _tab,
              onChanged: (tab) => setState(() => _tab = tab),
            ),
            const SizedBox(height: 16),
            if (isDrivers)
              _StandingsCard(rows: _driverRows(_drivers))
            else
              _StandingsCard(rows: _constructorRows(_constructors)),
            const SizedBox(height: 16),
            const _DataSourceFooter(),
          ],
        ),
      ),
    );
  }

  void _share(bool drivers) {
    final kind = drivers ? '드라이버' : '컨스트럭터';
    showShareCardSheet(
      context,
      fileName: drivers ? 'via-formula-drivers' : 'via-formula-constructors',
      text: '${standingsSeason(null, _dataSeason)} $kind 챔피언십 순위 · 비아 포뮬러',
      card: ShareCard(
        eyebrow:
            '${isStandingsFinal(null, _dataSeason) ? '${standingsSeason(null, _dataSeason)} 시즌 최종' : '${standingsSeason(null, _dataSeason)} 시즌'} · TOP 10',
        title: '$kind 챔피언십 순위',
        rows: drivers
            ? shareRowsFromDriverStandings(_drivers)
            : shareRowsFromConstructorStandings(_constructors),
      ),
    );
  }

  List<_RowData> _driverRows(List<DriverStanding> standings) {
    if (standings.isEmpty) return const [];
    return [
      for (final d in standings)
        _RowData(
          position: d.position,
          teamKo: d.teamKo,
          title: d.driverKo,
          teamLabel: d.teamKo,
          points: d.points,
          positionChange: d.positionChange,
          onTap: () => _openDriver(d),
        ),
    ];
  }

  List<_RowData> _constructorRows(List<ConstructorStanding> standings) {
    if (standings.isEmpty) return const [];
    return [
      for (final c in standings)
        _RowData(
          position: c.position,
          teamKo: c.teamKo,
          title: c.teamKo,
          teamLabel: null,
          points: c.points,
          positionChange: c.positionChange,
          onTap: () => _openTeam(c),
        ),
    ];
  }

  void _openDriver(DriverStanding standing) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DriverDetailScreen(
          standing: standing,
          allDrivers: _drivers,
          onOpenTeam: () {
            final teams = _constructors.where(
              (team) => team.teamKo == standing.teamKo,
            );
            if (teams.isNotEmpty) _openTeam(teams.first);
          },
          onOpenDriver: _openDriver,
          resultsRepository: widget.resultsRepository,
        ),
      ),
    );
  }

  void _openTeam(ConstructorStanding standing) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TeamDetailScreen(
          standing: standing,
          allDrivers: _drivers,
          onOpenDriver: _openDriver,
          resultsRepository: widget.resultsRepository,
        ),
      ),
    );
  }
}

class _SegmentedTabs extends StatelessWidget {
  const _SegmentedTabs({required this.tab, required this.onChanged});

  final _StandingsTab tab;
  final ValueChanged<_StandingsTab> onChanged;

  @override
  Widget build(BuildContext context) {
    return AppSegmentedControl<_StandingsTab>(
      values: _StandingsTab.values,
      selected: tab,
      labelFor: (value) => value == _StandingsTab.drivers ? '드라이버' : '컨스트럭터',
      onChanged: onChanged,
    );
  }
}

class _StandingsCard extends StatelessWidget {
  const _StandingsCard({required this.rows});

  final List<_RowData> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const AppStateView(message: '순위 데이터가 없습니다.');
    }

    return AppCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: AppRadius.cardBorder,
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++)
              _StandingRow(data: rows[i], isFirst: i == 0),
          ],
        ),
      ),
    );
  }
}

class _StandingRow extends StatelessWidget {
  const _StandingRow({required this.data, required this.isFirst});

  final _RowData data;
  final bool isFirst;

  @override
  Widget build(BuildContext context) {
    final teamColor = getTeamColor(
      data.teamKo,
    ).withValues(alpha: isLightTeamColor(data.teamKo) ? 0.7 : 1.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: data.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            border: isFirst ? null : Border(top: BorderSide(color: _rowBorder)),
          ),
          child: Row(
            children: [
              _RankBadge(position: data.position),
              const SizedBox(width: 10),
              Container(
                width: 3,
                height: 32,
                decoration: BoxDecoration(
                  color: teamColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.title,
                      maxLines: AppType.nameMaxLines(context),
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        color: AppColors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (data.teamLabel != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        data.teamLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(color: _muted),
                      ),
                    ],
                  ],
                ),
              ),
              // 변동 표시가 없는 행(시즌 최종 순위 등)은 큰 글씨일 때 빈 칸을 이름에
              // 돌려준다 — 포인트 칸은 오른쪽 고정이라 행끼리 어긋나지 않는다.
              if (data.positionChange != null ||
                  AppType.nameMaxLines(context) == 1) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 36,
                  child: _PositionChange(change: data.positionChange),
                ),
              ],
              const SizedBox(width: 8),
              SizedBox(
                // 'PTS' 를 12pt 로 올리면서 세 자리 포인트가 들어가게 넓혔다.
                width: 92,
                // 포인트는 자르지 않는다 — 아주 큰 글씨에서 칸을 넘으면 줄여서 보인다.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: _PointsLabel(points: data.points),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textEnded,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.position});

  final int position;

  @override
  Widget build(BuildContext context) {
    final spec = _rankColor(position);

    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: spec.background, shape: BoxShape.circle),
      // 두 자리 순위가 큰 글씨에서 원 밖으로 나가지 않게 원 안에서만 줄인다.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Text(
            '$position',
            style: AppType.subhead.copyWith(
              color: spec.foreground,
              fontWeight: FontWeight.w700,
              fontFeatures: AppType.tabular,
            ),
          ),
        ),
      ),
    );
  }
}

class _PointsLabel extends StatelessWidget {
  const _PointsLabel({required this.points});

  final num points;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _formatPoints(points),
          style: AppType.body.copyWith(
            color: AppColors.slate300,
            fontWeight: FontWeight.w600,
            fontFeatures: AppType.tabular,
          ),
        ),
        const SizedBox(width: 4),
        Padding(
          padding: EdgeInsets.only(bottom: 2),
          child: Text(
            'PTS',
            style: AppType.caption.copyWith(
              color: AppColors.textEnded,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _PositionChange extends StatelessWidget {
  const _PositionChange({required this.change});

  final int? change;

  @override
  Widget build(BuildContext context) {
    if (change == null) return const SizedBox.shrink();

    final isUp = change! > 0;
    final isDown = change! < 0;
    return Text(
      isUp
          ? '▲$change'
          : isDown
          ? '▼${change!.abs()}'
          : '—',
      textAlign: TextAlign.center,
      style: AppType.caption.copyWith(
        color: isUp
            ? AppColors.greenSoft
            : isDown
            ? AppColors.redSoft
            : _muted,
        fontWeight: FontWeight.w700,
        fontFeatures: AppType.tabular,
      ),
    );
  }
}

class _DataSourceFooter extends StatelessWidget {
  const _DataSourceFooter();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        '데이터 출처: F1DB (CC BY 4.0)',
        textAlign: TextAlign.center,
        style: AppType.caption.copyWith(color: AppColors.textEnded),
      ),
    );
  }
}

class _RowData {
  const _RowData({
    required this.position,
    required this.teamKo,
    required this.title,
    required this.teamLabel,
    required this.points,
    required this.positionChange,
    this.onTap,
  });

  final int position;
  final String teamKo;
  final String title;
  final String? teamLabel;
  final num points;
  final int? positionChange;
  final VoidCallback? onTap;
}

// 웹 getRankColor. P1 은 노란색(금지)도 레드('진행 중' 전용)도 아닌 가장 밝은
// 무채색으로 둔다.
({Color background, Color foreground}) _rankColor(int position) {
  switch (position) {
    case 1:
      return (
        background: AppColors.white.withValues(alpha: 0.16),
        foreground: AppColors.white,
      );
    case 2:
      return (
        background: AppColors.slate400.withValues(alpha: 0.15), // slate-400/15
        foreground: AppColors.slate300,
      );
    case 3:
      return (
        background: AppColors.orangeSoft.withValues(
          alpha: 0.15,
        ), // orange-500/15
        foreground: AppColors.orangeSoft, // orange-400
      );
    default:
      return (background: AppColors.rowBorder, foreground: _muted);
  }
}

String _formatPoints(num points) {
  if (points is int || points == points.roundToDouble()) {
    return points.toInt().toString();
  }

  return points.toString();
}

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
              eyebrow: seasonStandingsLabel(),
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
      text: '${resultsSeason()} $kind 챔피언십 순위 · 비아 포뮬러',
      card: ShareCard(
        eyebrow:
            '${isStandingsFinal() ? '${resultsSeason()} 시즌 최종' : '${resultsSeason()} 시즌'} · TOP 10',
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
        borderRadius: BorderRadius.circular(16),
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
            border: isFirst
                ? null
                : Border(top: BorderSide(color: _rowBorder)),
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (data.teamLabel != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        data.teamLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: _muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 36,
                child: _PositionChange(change: data.positionChange),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 82,
                child: Align(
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
      child: Text(
        '$position',
        style: TextStyle(
          fontSize: 13,
          fontFamily: 'Pretendard',
          color: spec.foreground,
          fontWeight: FontWeight.w800,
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
          style: TextStyle(
            fontSize: 15,
            fontFamily: 'Pretendard',
            color: AppColors.slate300,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 4),
        Padding(
          padding: EdgeInsets.only(bottom: 2),
          child: Text(
            'PTS',
            style: TextStyle(
              fontSize: 9,
              color: AppColors.textEnded,
              fontWeight: FontWeight.w700,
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
      style: TextStyle(
        fontSize: 11,
        color: isUp
            ? AppColors.greenSoft
            : isDown
            ? AppColors.redSoft
            : _muted,
        fontWeight: FontWeight.w800,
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
        style: TextStyle(
          fontSize: 10,
          color: AppColors.textEnded,
          fontWeight: FontWeight.w500,
        ),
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

// 웹 getRankColor. P1은 노란색 대신 레드 톤 사용(앱 규칙상 노란색 금지).
({Color background, Color foreground}) _rankColor(int position) {
  switch (position) {
    case 1:
      return (
        background: AppColors.red.withValues(alpha: 0.15),
        foreground: AppColors.redSoft,
      );
    case 2:
      return (
        background: AppColors.slate400.withValues(alpha: 0.15), // slate-400/15
        foreground: AppColors.slate300,
      );
    case 3:
      return (
        background: AppColors.orangeSoft.withValues(alpha: 0.15), // orange-500/15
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

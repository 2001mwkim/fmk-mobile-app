import 'package:flutter/material.dart';

import '../data/drivers.dart';
import '../data/season.dart';
import '../data/team_colors.dart';
import '../models/standing.dart';
import '../screens/driver_detail_screen.dart';
import '../screens/team_detail_screen.dart';
import '../services/my_picks_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'app_card.dart';
import 'my_picks_card.dart';

/// 홈의 MY PICKS — 고른 드라이버·팀의 순위와 포인트를 보여주고 상세로 보낸다.
///
/// 설정에서만 고르고 위젯에서만 보이던 선택을 앱 첫 화면으로 끌어왔다(2026-12).
/// 순위는 [HomeStandingsCard] 가 받은 스냅샷을 그대로 넘겨받아 **요청을 늘리지
/// 않는다**. 아무것도 고르지 않았으면 고르라는 한 줄만 보여준다.
class HomeMyPicksCard extends StatefulWidget {
  const HomeMyPicksCard({
    super.key,
    required this.drivers,
    required this.teams,
    this.controller,
    this.now,
    this.dataSeason,
  });

  final List<DriverStanding> drivers;
  final List<ConstructorStanding> teams;

  /// 테스트 주입 지점(기본은 앱 전역 [myPicksController]).
  final MyPicksController? controller;

  /// 순위가 지난 시즌 최종인지 고를 기준 시각(테스트 주입용).
  final DateTime? now;

  /// 넘겨받은 순위의 시즌(없으면 시계로 판정) — 아래 '최종 순위 기준' 꼬리표용.
  final int? dataSeason;

  @override
  State<HomeMyPicksCard> createState() => _HomeMyPicksCardState();
}

class _HomeMyPicksCardState extends State<HomeMyPicksCard> {
  MyPicksController get _controller => widget.controller ?? myPicksController;

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  // 설정 화면과 같은 선택기를 시트로 띄운다(선택 UI 를 두 벌 만들지 않는다).
  void _edit() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: MyPicksCard(controller: _controller),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final picks = _controller.picks;
        final driver = picks.hasDriver
            ? widget.drivers
                  .where(
                    (d) => driverCodeByNameKo[d.driverKo] == picks.driverCode,
                  )
                  .firstOrNull
            : null;
        final team = picks.hasTeam
            ? widget.teams.where((t) => t.teamKo == picks.teamKo).firstOrNull
            : null;
        final empty = !picks.hasDriver && !picks.hasTeam;

        return Padding(
          padding: const EdgeInsets.only(top: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 섹션 제목은 카드 밖(홈의 다른 섹션과 같은 방식).
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        'MY PICKS',
                        style: AppType.title.copyWith(
                          fontSize: 20,
                          color: AppColors.white,
                        ),
                      ),
                    ),
                    if (!empty)
                      GestureDetector(
                        key: const ValueKey('home-my-picks-edit'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _edit,
                        child: Text(
                          '변경',
                          style: AppType.subhead.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w400,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (empty)
                AppCard(
                  key: const ValueKey('home-my-picks-empty'),
                  onTap: _edit,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '응원하는 드라이버와 팀을 고르면 여기서 성적을 바로 볼 수 있어요.',
                          style: AppType.body.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right, color: AppColors.textMuted),
                    ],
                  ),
                )
              else
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Column(
                    children: [
                      if (picks.hasDriver)
                        _PickRow(
                          key: const ValueKey('home-my-driver'),
                          label: 'MY DRIVER',
                          title: driverNameKo(
                            picks.driverCode!,
                            picks.driverCode!,
                          ),
                          detail: driver == null
                              ? '순위 데이터 준비 중'
                              : '${driver.position}위 · ${driver.points} PT',
                          accent: liveDriverAccent(picks.driverCode!),
                          onTap: driver == null
                              ? null
                              : () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => DriverDetailScreen(
                                      standing: driver,
                                      allDrivers: widget.drivers,
                                    ),
                                  ),
                                ),
                        ),
                      if (picks.hasDriver && picks.hasTeam)
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: AppColors.rowBorder,
                        ),
                      if (picks.hasTeam)
                        _PickRow(
                          key: const ValueKey('home-my-team'),
                          label: 'MY TEAM',
                          title: picks.teamKo!,
                          detail: team == null
                              ? '순위 데이터 준비 중'
                              : '${team.position}위 · ${team.points} PT',
                          accent: getTeamColor(picks.teamKo!),
                          onTap: team == null
                              ? null
                              : () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => TeamDetailScreen(
                                      standing: team,
                                      allDrivers: widget.drivers,
                                    ),
                                  ),
                                ),
                        ),
                    ],
                  ),
                ),
              // 개막 전에는 지난 시즌 최종 순위라는 것을 밝힌다.
              if (!empty && isStandingsFinal(widget.now, widget.dataSeason))
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 8),
                  child: Text(
                    '${standingsSeason(widget.now, widget.dataSeason)} 시즌 최종 순위 기준',
                    style: AppType.caption.copyWith(color: AppColors.textMuted),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({
    super.key,
    required this.label,
    required this.title,
    required this.detail,
    required this.accent,
    this.onTap,
  });

  final String label;
  final String title;
  final String detail;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            // 팀 컬러는 왼쪽 세로 줄 하나로만(위젯과 같은 원칙).
            Container(
              width: 4,
              height: 36,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppType.caption.copyWith(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.headline.copyWith(color: AppColors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              detail,
              style: AppType.subhead.copyWith(
                color: AppColors.textMuted,
                fontFeatures: AppType.tabular,
              ),
            ),
            if (onTap != null)
              Icon(Icons.chevron_right, size: 20, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

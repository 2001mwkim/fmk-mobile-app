import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/drivers.dart';
import '../data/races.dart';
import '../models/prediction_leaderboard.dart';
import '../services/polls_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_card.dart';

/// 예측 랭킹 — 우승·폴 예측을 실제 결과로 채점한 시즌 순위(2026-12).
///
/// 공식 챔피언십 순위와 헷갈리지 않게 순위 탭이 아니라 GP 상세 '팬 투표' 카드에서
/// 들어온다. 계정이 없어 닉네임은 서버가 정해 주고, 경품 이벤트 때 본인 확인은
/// '인증 코드'로 한다(닉네임은 겹칠 수 있고 캡처는 위조할 수 있다). 코드는 눌러야
/// 보이게 해서 순위 화면을 캡처해 올려도 새지 않게 한다.
///
/// 요청은 화면을 열 때 순위표 1건 + (투표한 적 있는 기기만) 내 순위 1건, 5분 캐시.
class PredictionLeaderboardScreen extends StatefulWidget {
  const PredictionLeaderboardScreen({super.key, this.repository});

  /// 테스트 주입 지점.
  final PollsRepository? repository;

  @override
  State<PredictionLeaderboardScreen> createState() =>
      _PredictionLeaderboardScreenState();
}

class _PredictionLeaderboardScreenState
    extends State<PredictionLeaderboardScreen> {
  late final PollsRepository _repository =
      widget.repository ?? PollsRepository();

  PredictionLeaderboard? _board;
  MyPrediction? _me;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    setState(() => _loading = true);
    final (board, me) = await (
      _repository.fetchLeaderboard(force: force),
      _repository.fetchMe(force: force, onlyIfParticipant: true),
    ).wait;
    if (!mounted) return;
    setState(() {
      _board = board;
      _me = me;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final board = _board;
    final me = _me;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: AppLayout.pagePadding(context),
          children: [
            const _BackButton(),
            const SizedBox(height: 14),
            _Header(season: board?.season ?? me?.season),
            const SizedBox(height: AppSpacing.lg),
            if (board == null && _loading)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (board == null)
              _LoadFailed(onRetry: () => _load(force: true))
            else ...[
              _MyCard(me: me),
              const SizedBox(height: AppSpacing.sm),
              const _RulesCard(),
              const SizedBox(height: AppSpacing.lg),
              _SectionTitle(
                'TOP ${board.top.length < 100 ? board.top.length : 100}',
                trailing: '${_grouped(board.participants)}명 참여',
              ),
              if (board.top.isEmpty)
                const _EmptyCard(
                  '아직 채점된 GP가 없어요.\n첫 결과가 나오면 순위가 매겨져요.',
                )
              else
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  child: Column(
                    children: [
                      for (final row in board.top)
                        _BoardRow(row: row, isMine: _isMine(row, me)),
                    ],
                  ),
                ),
              if (me != null && me.races.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                const _SectionTitle('내 기록'),
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  child: Column(
                    children: [
                      // 최근 GP 가 위로.
                      for (final picks in me.races.reversed)
                        _MyRaceRow(picks: picks),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// 순위표에서 내 줄 찾기 — 응답에 기기 식별자가 없어 닉네임·순위·점수로 맞춘다
/// (닉네임이 겹쳐도 셋이 모두 같은 다른 사람일 가능성은 무시할 만하다).
bool _isMine(LeaderboardRow row, MyPrediction? me) =>
    me != null &&
    me.rank == row.rank &&
    me.nickname == row.nickname &&
    me.points == row.points;

/// 1234 → "1,234".
String _grouped(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

String _raceName(String raceId) {
  for (final race in races) {
    if (race.id == raceId) return race.nameKo;
  }
  return raceId;
}

class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: AppColors.card,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).maybePop(),
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(Icons.chevron_left, size: 24, color: AppColors.white),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({this.season});

  final int? season;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            season == null ? '팬 예측' : '$season 시즌 팬 예측',
            style: AppType.caption.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            '예측 랭킹',
            style: AppType.largeTitle.copyWith(color: AppColors.white),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: AppType.subhead.copyWith(
                color: AppColors.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: AppType.caption.copyWith(
                color: AppColors.textMuted,
                fontFeatures: AppType.tabular,
              ),
            ),
        ],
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
        textAlign: TextAlign.center,
        style: AppType.subhead.copyWith(color: AppColors.textMuted),
      ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        children: [
          Text(
            '랭킹을 불러오지 못했어요.',
            style: AppType.subhead.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextButton(
            onPressed: onRetry,
            child: Text(
              '다시 시도',
              style: AppType.subhead.copyWith(color: AppColors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/// 내 순위 카드. 투표한 적 없는 기기(me == null)는 참여 안내만 보여준다.
class _MyCard extends StatelessWidget {
  const _MyCard({required this.me});

  final MyPrediction? me;

  @override
  Widget build(BuildContext context) {
    final me = this.me;
    if (me == null) {
      return const _EmptyCard(
        'GP 상세의 팬 투표에서 우승·폴을 예측하면\n내 닉네임과 순위가 여기에 표시돼요.',
      );
    }
    final rank = me.rank;
    final percent = me.topPercent;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '내 닉네임',
            style: AppType.caption.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: 2),
          Text(
            me.nickname,
            key: const ValueKey('ranking-my-nickname'),
            style: AppType.headline.copyWith(color: AppColors.white),
          ),
          const SizedBox(height: AppSpacing.md),
          if (rank == null)
            Text(
              '아직 채점된 예측이 없어요. 결과가 확정되면 순위에 올라요.',
              style: AppType.subhead.copyWith(color: AppColors.textMuted),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${_grouped(rank)}위',
                  key: const ValueKey('ranking-my-rank'),
                  style: AppType.largeTitle.copyWith(
                    color: AppColors.white,
                    fontFeatures: AppType.tabular,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text(
                      '/ ${_grouped(me.participants)}명'
                      '${percent == null ? '' : ' · 상위 $percent%'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.subhead.copyWith(
                        color: AppColors.textMuted,
                        fontFeatures: AppType.tabular,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          if (rank != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${_grouped(me.points)}점 · 적중 ${me.hits}회',
              style: AppType.subhead.copyWith(
                color: AppColors.textMuted,
                fontFeatures: AppType.tabular,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          _ClaimCodeTile(code: me.claimCode),
        ],
      ),
    );
  }
}

/// 인증 코드 — 눌러야 보인다. 경품 이벤트 당첨 시 닉네임과 함께 운영자에게 보낸다.
class _ClaimCodeTile extends StatefulWidget {
  const _ClaimCodeTile({required this.code});

  final String code;

  @override
  State<_ClaimCodeTile> createState() => _ClaimCodeTileState();
}

class _ClaimCodeTileState extends State<_ClaimCodeTile> {
  bool _revealed = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('인증 코드를 복사했어요.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.tileSurface,
      borderRadius: AppRadius.mediumBorder,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('ranking-claim-code'),
        onTap: _revealed ? _copy : () => setState(() => _revealed = true),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Expanded(
                    child: Text(
                      '인증 코드',
                      style: AppType.subhead.copyWith(color: AppColors.white),
                    ),
                  ),
                  Text(
                    _revealed ? widget.code : '눌러서 보기',
                    style: AppType.subhead.copyWith(
                      color: _revealed ? AppColors.white : AppColors.textMuted,
                      fontWeight: _revealed ? FontWeight.w700 : null,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                  if (_revealed) ...[
                    const SizedBox(width: AppSpacing.xxs),
                    Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: AppColors.textMuted,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                '이벤트에 당첨되면 닉네임과 이 코드로 본인을 확인해요. '
                '다른 사람에게 보여주지 마세요. 앱을 지우면 기록과 코드가 사라져요.',
                style: AppType.caption.copyWith(color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 배점 안내 — collector `polls-leaderboard.ts` 의 WINNER_POINTS / POLE_POINTS 와 같은 값.
class _RulesCard extends StatelessWidget {
  const _RulesCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Text(
        '우승 예측은 고른 드라이버가 실제로 얻은 순위 점수(1위 25 · 2위 18 · 3위 15 … 10위 1), '
        '폴 예측은 예선 1위 10 · 2위 6 · 3위 4점이에요. '
        '공식 결과가 확정된 뒤 채점하고, 동점이면 정확히 맞힌 횟수가 많은 쪽이 앞서요.',
        style: AppType.caption.copyWith(color: AppColors.textMuted),
      ),
    );
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({required this.row, required this.isMine});

  final LeaderboardRow row;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final nameColor = isMine ? AppColors.white : AppColors.textSoft;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Text(
              '${row.rank}',
              style: AppType.subhead.copyWith(
                color: row.rank <= 3 ? AppColors.white : AppColors.textMuted,
                fontWeight: FontWeight.w700,
                fontFeatures: AppType.tabular,
              ),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    row.nickname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.subhead.copyWith(
                      color: nameColor,
                      fontWeight: isMine ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                if (isMine) ...[
                  const SizedBox(width: AppSpacing.xxs),
                  Container(
                    key: const ValueKey('ranking-me-tag'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.tileSurface,
                      borderRadius: AppRadius.smallBorder,
                    ),
                    child: Text(
                      '나',
                      style: AppType.caption.copyWith(color: AppColors.white),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            '${_grouped(row.points)}점',
            style: AppType.subhead.copyWith(
              color: AppColors.white,
              fontFeatures: AppType.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _MyRaceRow extends StatelessWidget {
  const _MyRaceRow({required this.picks});

  final RacePicks picks;

  String _part(String label, PickScore pick) {
    final name = driverNameKo(pick.pick, pick.pick).split(' ').last;
    final points = pick.points;
    return '$label $name ${points == null ? '대기' : '+$points'}';
  }

  @override
  Widget build(BuildContext context) {
    final parts = [
      if (picks.pole != null) _part('폴', picks.pole!),
      if (picks.winner != null) _part('우승', picks.winner!),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _raceName(picks.raceId),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.subhead.copyWith(color: AppColors.white),
                ),
                const SizedBox(height: 2),
                Text(
                  parts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    color: AppColors.textMuted,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            picks.anyScored ? '${picks.points}점' : '채점 전',
            style: AppType.subhead.copyWith(
              color: picks.anyScored ? AppColors.white : AppColors.textMuted,
              fontFeatures: AppType.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

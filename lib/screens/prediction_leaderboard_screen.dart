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
                _BoardCard(board: board, me: me),
              if (me != null && me.races.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                _SectionTitle(
                  '내 기록',
                  trailing: '${me.races.length}개 GP 참여',
                ),
                _MyHistoryCard(me: me),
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
  for (final race in allSeasonRaces) {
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

/// 배점표 — collector `polls-leaderboard.ts` 의 WINNER_POINTS / POLE_POINTS 와 같은 값.
/// 정확히 맞혔는지(1위)도 이 표의 첫 값으로 가린다.
const List<int> _winnerPoints = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];
const List<int> _polePoints = [10, 6, 4];

/// 배점 안내. 처음엔 한 문단이었는데 숫자가 문장에 묻혀 읽히지 않아서(2026-12 피드백)
/// "무엇을 고르나 → 순위별 점수표 → 예시" 순서의 표로 바꿨다.
class _RulesCard extends StatelessWidget {
  const _RulesCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '점수는 이렇게 매겨요',
            style: AppType.subhead.copyWith(
              color: AppColors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '내가 고른 드라이버의 실제 순위가 곧 내 점수예요.',
            style: AppType.caption.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: AppSpacing.md),
          const _RuleBlock(
            title: '우승 예측',
            basis: '레이스 순위',
            points: _winnerPoints,
            perRow: 5,
          ),
          const SizedBox(height: AppSpacing.md),
          const _RuleBlock(
            title: '폴 예측',
            basis: '예선 순위',
            points: _polePoints,
            perRow: 5,
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: AppColors.tileSurface,
              borderRadius: AppRadius.mediumBorder,
            ),
            child: Text(
              '예) 우승으로 고른 드라이버가 3위로 들어오면 +15점',
              style: AppType.caption.copyWith(
                color: AppColors.textSoft,
                fontFeatures: AppType.tabular,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final note in const [
            '표에 없는 순위와 미완주는 0점',
            '공식 결과가 확정된 뒤에 채점',
            '동점이면 정확히 맞힌 횟수가 많은 쪽이 앞서요',
          ])
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '· $note',
                style: AppType.caption.copyWith(color: AppColors.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}

/// 예측 한 종류의 점수표. 칸 폭을 [perRow] 등분으로 고정해 우승(10칸)과 폴(3칸)의
/// 칸 크기가 같게 한다.
class _RuleBlock extends StatelessWidget {
  const _RuleBlock({
    required this.title,
    required this.basis,
    required this.points,
    required this.perRow,
  });

  final String title;
  final String basis;
  final List<int> points;
  final int perRow;

  @override
  Widget build(BuildContext context) {
    const gap = 6.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              title,
              style: AppType.subhead.copyWith(color: AppColors.white),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              basis,
              style: AppType.caption.copyWith(color: AppColors.textMuted),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        LayoutBuilder(
          builder: (context, constraints) {
            final width =
                (constraints.maxWidth - gap * (perRow - 1)) / perRow;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < points.length; i++)
                  SizedBox(
                    // 반올림 오차로 마지막 칸이 다음 줄로 밀리지 않게 내림.
                    width: width.floorToDouble(),
                    child: _PointCell(rank: i + 1, points: points[i]),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PointCell extends StatelessWidget {
  const _PointCell({required this.rank, required this.points});

  final int rank;
  final int points;

  @override
  Widget build(BuildContext context) {
    final top = rank == 1;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.tileSurface,
        borderRadius: AppRadius.smallBorder,
      ),
      child: Column(
        children: [
          Text(
            '$rank위',
            style: AppType.caption.copyWith(
              color: AppColors.textMuted,
              fontFeatures: AppType.tabular,
            ),
          ),
          Text(
            '$points',
            style: AppType.subhead.copyWith(
              color: top ? AppColors.white : AppColors.textSoft,
              fontWeight: FontWeight.w700,
              fontFeatures: AppType.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

/// 카드 맨 아래의 펼치기/접기 줄.
class _ExpandToggle extends StatelessWidget {
  const _ExpandToggle({
    super.key,
    required this.expanded,
    required this.label,
    required this.onTap,
  });

  final bool expanded;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.mediumBorder,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              expanded ? '접기' : label,
              style: AppType.subhead.copyWith(color: AppColors.textSoft),
            ),
            const SizedBox(width: 2),
            Icon(
              expanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

/// 순위표. 100줄을 다 펼치면 그 아래 '내 기록'까지 한참 내려가야 해서(2026-12 피드백)
/// 처음엔 [_collapsedCount] 위까지만 보여준다. 내 줄이 그 밖이면 접힌 상태에서도
/// 따로 붙여서, 펼치지 않아도 내 위치가 보이게 한다.
class _BoardCard extends StatefulWidget {
  const _BoardCard({required this.board, required this.me});

  final PredictionLeaderboard board;
  final MyPrediction? me;

  @override
  State<_BoardCard> createState() => _BoardCardState();
}

class _BoardCardState extends State<_BoardCard> {
  static const int _collapsedCount = 10;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final top = widget.board.top;
    final me = widget.me;
    final canExpand = top.length > _collapsedCount;
    final visible = _expanded || !canExpand
        ? top
        : top.sublist(0, _collapsedCount);
    LeaderboardRow? mineBelow;
    if (canExpand && !_expanded) {
      for (final row in top.skip(_collapsedCount)) {
        if (_isMine(row, me)) {
          mineBelow = row;
          break;
        }
      }
    }
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Column(
        children: [
          for (final row in visible)
            _BoardRow(row: row, isMine: _isMine(row, me)),
          if (mineBelow != null) ...[
            Icon(Icons.more_vert_rounded, size: 16, color: AppColors.textMuted),
            _BoardRow(row: mineBelow, isMine: true),
          ],
          if (canExpand)
            _ExpandToggle(
              key: const ValueKey('ranking-top-toggle'),
              expanded: _expanded,
              label: 'TOP ${top.length} 모두 보기',
              onTap: () => setState(() => _expanded = !_expanded),
            ),
        ],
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

/// 내 기록 — 요약 세 칸 + GP별 예측. 한 줄 문장("폴 노리스 +6 · 우승 …")이던 것을
/// 예측마다 타일로 나눠 "누구를 골랐고 몇 점을 얻었는지"가 바로 읽히게 했다.
/// 시즌이 길어지면 20줄이 넘으므로 최근 [_collapsedCount] 개만 먼저 보여준다.
class _MyHistoryCard extends StatefulWidget {
  const _MyHistoryCard({required this.me});

  final MyPrediction me;

  @override
  State<_MyHistoryCard> createState() => _MyHistoryCardState();
}

class _MyHistoryCardState extends State<_MyHistoryCard> {
  static const int _collapsedCount = 5;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    // 최근 GP 가 위로.
    final all = me.races.reversed.toList();
    final canExpand = all.length > _collapsedCount;
    final visible = _expanded || !canExpand
        ? all
        : all.sublist(0, _collapsedCount);
    var best = 0;
    for (final picks in all) {
      if (picks.points > best) best = picks.points;
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _HistoryStat(label: '총점', value: _grouped(me.points)),
              _HistoryStat(label: '정확히 적중', value: '${me.hits}회'),
              _HistoryStat(label: 'GP 최고', value: '$best점'),
            ],
          ),
          for (final picks in visible) ...[
            const SizedBox(height: AppSpacing.md),
            _MyRaceRow(picks: picks),
          ],
          if (canExpand) ...[
            const SizedBox(height: AppSpacing.xxs),
            _ExpandToggle(
              key: const ValueKey('ranking-history-toggle'),
              expanded: _expanded,
              label: '지난 기록 ${all.length - _collapsedCount}개 더 보기',
              onTap: () => setState(() => _expanded = !_expanded),
            ),
          ],
        ],
      ),
    );
  }
}

class _HistoryStat extends StatelessWidget {
  const _HistoryStat({required this.label, required this.value});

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
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.headline.copyWith(
              color: AppColors.white,
              fontFeatures: AppType.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

int? _roundOf(String raceId) {
  for (final race in allSeasonRaces) {
    if (race.id == raceId) return race.round;
  }
  return null;
}

class _MyRaceRow extends StatelessWidget {
  const _MyRaceRow({required this.picks});

  final RacePicks picks;

  @override
  Widget build(BuildContext context) {
    final round = _roundOf(picks.raceId);
    final pole = picks.pole;
    final winner = picks.winner;
    return Column(
      key: ValueKey('ranking-history-${picks.raceId}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (round != null) ...[
              Text(
                'R$round',
                style: AppType.caption.copyWith(
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppType.tabular,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            Expanded(
              child: Text(
                _raceName(picks.raceId),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.subhead.copyWith(
                  color: AppColors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              picks.anyScored ? '${picks.points}점' : '채점 전',
              style: AppType.subhead.copyWith(
                color: picks.anyScored ? AppColors.white : AppColors.textMuted,
                fontWeight: picks.anyScored ? FontWeight.w700 : null,
                fontFeatures: AppType.tabular,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        // 세션 순서(예선 → 레이스)대로 폴이 왼쪽. 하나만 냈어도 칸 폭은 절반을 유지한다.
        Row(
          children: [
            Expanded(
              child: pole == null
                  ? const SizedBox.shrink()
                  : _PickResultTile(
                      label: '폴',
                      pick: pole,
                      fullPoints: _polePoints.first,
                    ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: winner == null
                  ? const SizedBox.shrink()
                  : _PickResultTile(
                      label: '우승',
                      pick: winner,
                      fullPoints: _winnerPoints.first,
                    ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 예측 하나의 결과 타일: 팀 컬러 줄 · 종류 · 드라이버 · 얻은 점수.
class _PickResultTile extends StatelessWidget {
  const _PickResultTile({
    required this.label,
    required this.pick,
    required this.fullPoints,
  });

  final String label;
  final PickScore pick;

  /// 정확히 맞혔을 때의 점수(1위 배점) — 체크 표시 판별용.
  final int fullPoints;

  @override
  Widget build(BuildContext context) {
    final points = pick.points;
    final hit = points == fullPoints;
    final name = driverNameKo(pick.pick, pick.pick).split(' ').last;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppColors.tileSurface,
        borderRadius: AppRadius.mediumBorder,
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 30,
            decoration: BoxDecoration(
              color: liveDriverAccent(pick.pick),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppType.caption.copyWith(color: AppColors.textMuted),
                ),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.subhead.copyWith(color: AppColors.white),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xxs),
          if (hit) ...[
            Icon(
              Icons.check_circle_rounded,
              size: 14,
              color: AppColors.white,
            ),
            const SizedBox(width: 2),
          ],
          Text(
            points == null ? '대기' : '+$points',
            style: AppType.subhead.copyWith(
              color: points != null && points > 0
                  ? AppColors.white
                  : AppColors.textMuted,
              fontWeight: points != null && points > 0 ? FontWeight.w700 : null,
              fontFeatures: AppType.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

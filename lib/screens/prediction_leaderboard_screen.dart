import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/drivers.dart';
import '../data/races.dart';
import '../models/prediction_leaderboard.dart';
import '../services/polls_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_card.dart';
import '../widgets/app_ui.dart';
import '../widgets/share_card.dart';

/// 예측 랭킹 — 우승·폴 예측을 실제 결과로 채점한 시즌 순위(2026-12).
///
/// 공식 챔피언십 순위와 헷갈리지 않게 순위 탭이 아니라 GP 상세 '팬 투표' 카드에서
/// 들어온다. 계정이 없어 닉네임은 서버가 정해 주고, 경품 이벤트 때 본인 확인은
/// '인증 코드'로 한다(닉네임은 겹칠 수 있고 캡처는 위조할 수 있다). 코드는 눌러야
/// 보이게 해서 순위 화면을 캡처해 올려도 새지 않게 한다.
///
/// 2단계(2026-12): 시즌 전환(지난 시즌은 '최종'), GP별 순위, 연속 득점, 포디움·스프린트
/// 예측, 랭킹 공유 카드, 기록 이전 코드(재설치·기기 변경).
///
/// 요청은 화면을 열 때 순위표 1건 + (투표한 적 있는 기기만) 내 순위 1건, 5분 캐시.
/// 시즌·GP 를 바꿀 때만 그 조합의 순위표를 1건 더 받는다(같은 5분 캐시, 엣지 캐시).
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

  /// 보고 있는 시즌. null 이면 서버가 고른 현재 시즌.
  int? _season;

  /// GP별 순위 보기 — 고른 GP 와 그 순위표.
  bool _byRace = false;
  String? _raceId;
  PredictionLeaderboard? _raceBoard;

  /// GP별 순위표를 못 받았다(오프라인·서버 오류) — 끝없이 도는 표시 대신 다시 시도를 띄운다.
  bool _raceBoardFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    setState(() => _loading = true);
    final (board, me) = await (
      _repository.fetchLeaderboard(force: force, season: _season),
      _repository.fetchMe(
        force: force,
        onlyIfParticipant: true,
        season: _season,
      ),
    ).wait;
    if (!mounted) return;
    setState(() {
      _board = board;
      _me = me;
      _loading = false;
      _byRace = false;
      _raceId = null;
      _raceBoard = null;
    });
  }

  void _selectSeason(int season) {
    if (season == (_board?.season)) return;
    _season = season;
    _load();
  }

  Future<void> _showRace(String raceId) async {
    setState(() {
      _byRace = true;
      _raceId = raceId;
      _raceBoard = null;
      _raceBoardFailed = false;
    });
    final board = await _repository.fetchLeaderboard(raceId: raceId);
    if (!mounted || _raceId != raceId) return;
    setState(() {
      _raceBoard = board;
      _raceBoardFailed = board == null;
    });
  }

  void _setScope(bool byRace) {
    final scored = _board?.scoredRaces ?? const <String>[];
    if (!byRace || scored.isEmpty) {
      setState(() => _byRace = false);
      return;
    }
    // 가장 최근에 채점된 GP 부터 보여준다.
    _showRace(_raceId ?? scored.last);
  }

  void _share() {
    final me = _me;
    final rank = me?.rank;
    if (me == null || rank == null) return;
    final percent = me.topPercent;
    final accent = AppColors.pureWhite;
    showShareCardSheet(
      context,
      fileName: 'via-formula-prediction-ranking',
      text: '${me.season} 시즌 예측 랭킹 ${_grouped(rank)}위 · 비아 포뮬러',
      card: ShareCard(
        eyebrow: '${me.season} 시즌 예측 랭킹',
        title: me.nickname,
        rows: [
          ShareRow(
            position: '',
            title: '시즌 순위',
            subtitle:
                '${_grouped(me.participants)}명 참여'
                '${percent == null ? '' : ' · 상위 $percent%'}',
            value: '${_grouped(rank)}위',
            accent: accent,
          ),
          ShareRow(
            position: '',
            title: '총점',
            subtitle: '${me.races.length}개 GP 예측',
            value: '${_grouped(me.points)}점',
            accent: accent,
          ),
          ShareRow(
            position: '',
            title: '정확히 적중',
            subtitle: '우승·폴·포디움을 그대로 맞힌 횟수',
            value: '${me.hits}회',
            accent: accent,
          ),
          if (me.bestStreak >= 2)
            ShareRow(
              position: '',
              title: '최고 연속 적중',
              subtitle: '점수를 얻은 GP 가 이어진 수',
              value: '${me.bestStreak} GP',
              accent: accent,
            ),
        ],
      ),
    );
  }

  Future<void> _openTransfer() async {
    final nickname = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (_) =>
          _TransferSheet(repository: _repository, myCode: _me?.transferCode),
    );
    if (nickname == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('$nickname 기록을 가져왔어요.'),
      ),
    );
    await _load(force: true);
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
            if (board != null && board.seasons.length > 1) ...[
              const SizedBox(height: AppSpacing.md),
              // 지난 시즌은 더 바뀌지 않는 최종 순위다.
              AppSegmentedControl<int>(
                key: const ValueKey('ranking-season-switch'),
                values: board.seasons,
                selected: board.season,
                labelFor: (season) =>
                    season == board.seasons.last ? '$season 시즌' : '$season 최종',
                onChanged: _selectSeason,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            if (board == null && _loading)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (board == null)
              _LoadFailed(onRetry: () => _load(force: true))
            else ...[
              _MyCard(me: me, onShare: _share, onTransfer: _openTransfer),
              const SizedBox(height: AppSpacing.sm),
              _RulesCard(season: board.season),
              const SizedBox(height: AppSpacing.lg),
              if (board.scoredRaces.isNotEmpty) ...[
                AppSegmentedControl<bool>(
                  key: const ValueKey('ranking-scope-switch'),
                  values: const [false, true],
                  selected: _byRace,
                  labelFor: (byRace) => byRace ? 'GP별' : '시즌 누적',
                  onChanged: _setScope,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (_byRace)
                ..._raceBoardSection(board, me)
              else ...[
                _SectionTitle(
                  'TOP ${board.top.length < 100 ? board.top.length : 100}',
                  trailing: '${_grouped(board.participants)}명 참여',
                ),
                if (board.top.isEmpty)
                  const _EmptyCard('아직 채점된 GP가 없어요.\n첫 결과가 나오면 순위가 매겨져요.')
                else
                  _BoardCard(board: board, me: me),
              ],
              if (me != null && me.races.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                _SectionTitle('내 기록', trailing: '${me.races.length}개 GP 참여'),
                _MyHistoryCard(me: me),
              ],
            ],
          ],
        ),
      ),
    );
  }

  /// GP별 순위 — 좌우 화살표로 채점된 GP 를 넘긴다.
  List<Widget> _raceBoardSection(
    PredictionLeaderboard board,
    MyPrediction? me,
  ) {
    final scored = board.scoredRaces;
    final raceId = _raceId ?? scored.last;
    final index = scored.indexOf(raceId);
    final raceBoard = _raceBoard;
    return [
      Row(
        children: [
          IconButton(
            key: const ValueKey('ranking-race-prev'),
            tooltip: '이전 그랑프리',
            onPressed: index > 0 ? () => _showRace(scored[index - 1]) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  _raceName(raceId),
                  key: const ValueKey('ranking-race-name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.headline.copyWith(color: AppColors.white),
                ),
                Text(
                  raceBoard == null
                      ? (_raceBoardFailed ? '불러오지 못했어요' : '불러오는 중')
                      : '${_grouped(raceBoard.participants)}명 참여',
                  style: AppType.caption.copyWith(
                    color: AppColors.textMuted,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('ranking-race-next'),
            tooltip: '다음 그랑프리',
            onPressed: index >= 0 && index < scored.length - 1
                ? () => _showRace(scored[index + 1])
                : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.xs),
      if (raceBoard == null && _raceBoardFailed)
        _LoadFailed(onRetry: () => _showRace(raceId))
      else if (raceBoard == null)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (raceBoard.top.isEmpty)
        const _EmptyCard('이 그랑프리에는 채점된 예측이 없어요.')
      else
        _BoardCard(board: raceBoard, me: me),
    ];
  }
}

/// 순위표에서 내 줄 찾기 — 응답에 기기 식별자가 없어 닉네임·순위·점수로 맞춘다
/// (닉네임이 겹쳐도 셋이 모두 같은 다른 사람일 가능성은 무시할 만하다).
/// GP별 순위표([raceId])에서는 그 GP 의 내 순위·점수와 견준다.
/// 역배 보너스 — collector `polls-leaderboard.ts` 의 `UNDERDOG_*` 와 같은 값.
const int _underdogShare = 10;
const int _underdogMinVoters = 20;
const int _underdogWinner = 10;
const int _underdogPole = 5;
const int _underdogSprint = 4;

bool _isMine(LeaderboardRow row, MyPrediction? me, [String? raceId]) {
  if (me == null || me.nickname != row.nickname) return false;
  if (raceId == null) return me.rank == row.rank && me.points == row.points;
  final picks = me.picksFor(raceId);
  return picks != null && picks.rank == row.rank && picks.points == row.points;
}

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
///
/// 2026-12 리디자인: 순위 숫자를 주인공으로 둔 히어로 카드 + 그 아래 '인증 코드·기록 이전'
/// 묶음. 예전엔 한 카드 안에 회색 타일을 쌓아 숫자가 묻혔다.
class _MyCard extends StatelessWidget {
  const _MyCard({
    required this.me,
    required this.onShare,
    required this.onTransfer,
  });

  final MyPrediction? me;
  final VoidCallback onShare;
  final VoidCallback onTransfer;

  @override
  Widget build(BuildContext context) {
    final me = this.me;
    if (me == null) {
      // 새 기기·재설치 직후에도 여기서 예전 기록을 가져올 수 있어야 한다.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _EmptyCard('GP 상세의 팬 투표에서 우승·폴을 예측하면\n내 닉네임과 순위가 여기에 표시돼요.'),
          const SizedBox(height: AppSpacing.xs),
          _TransferTile(onTap: onTransfer, fresh: true),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MyHero(me: me, onShare: onShare),
        const SizedBox(height: AppSpacing.xs),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.xxs),
          child: Column(
            children: [
              _ClaimCodeTile(code: me.claimCode),
              Divider(
                height: 1,
                indent: AppSpacing.sm,
                endIndent: AppSpacing.sm,
                color: AppColors.divider,
              ),
              _TransferTile(onTap: onTransfer),
            ],
          ),
        ),
      ],
    );
  }
}

/// 히어로 — 닉네임 · 큰 순위 · 상위 n% 막대 · 요약 세 칸.
/// 색은 쓰지 않고(레드는 '진행 중' 전용) 밝기와 크기로만 위계를 만든다.
class _MyHero extends StatelessWidget {
  const _MyHero({required this.me, required this.onShare});

  final MyPrediction me;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final rank = me.rank;
    final percent = me.topPercent;
    final initial = me.nickname.isEmpty ? '?' : me.nickname.characters.first;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadius.cardBorder,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.tileSurface, AppColors.card],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.white.withValues(alpha: 0.1),
                  ),
                  child: ExcludeSemantics(
                    child: Text(
                      initial,
                      style: AppType.headline.copyWith(color: AppColors.white),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '내 닉네임',
                        style: AppType.caption.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        me.nickname,
                        key: const ValueKey('ranking-my-nickname'),
                        style: AppType.headline.copyWith(
                          color: AppColors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                if (rank != null)
                  IconButton(
                    key: const ValueKey('ranking-share'),
                    tooltip: '이미지로 공유',
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.white.withValues(alpha: 0.08),
                    ),
                    onPressed: onShare,
                    icon: Icon(
                      Icons.ios_share_rounded,
                      size: 18,
                      color: AppColors.textSoft,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            if (rank == null)
              Text(
                '아직 채점된 예측이 없어요. 결과가 확정되면 순위에 올라요.',
                style: AppType.subhead.copyWith(color: AppColors.textMuted),
              )
            else ...[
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
              if (percent != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _PercentBar(percent: percent),
              ],
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  _HeroStat(label: '점수', value: '${_grouped(me.points)}점'),
                  const SizedBox(width: AppSpacing.xs),
                  _HeroStat(label: '적중', value: '${me.hits}회'),
                  const SizedBox(width: AppSpacing.xs),
                  _HeroStat(
                    label: '연속 적중',
                    value: me.streak >= 2 ? '${me.streak} GP' : '—',
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 참가자 중 내 위치 — 오른쪽 끝이 1위. 상위 1% 도 막대가 보이게 최소 폭을 둔다.
class _PercentBar extends StatelessWidget {
  const _PercentBar({required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    final fill = ((100 - percent) / 100).clamp(0.04, 1.0);
    return Semantics(
      label: '참가자 중 상위 $percent%',
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(3)),
        child: SizedBox(
          height: 6,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: AppColors.white.withValues(alpha: 0.1)),
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: fill,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: const BorderRadius.all(Radius.circular(3)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.white.withValues(alpha: 0.06),
          borderRadius: AppRadius.mediumBorder,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              style: AppType.caption.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: 2),
            // 큰 글씨 설정에서도 숫자를 말줄임하지 않고 칸에 맞춰 줄인다.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: AppType.headline.copyWith(
                  color: AppColors.white,
                  fontFeatures: AppType.tabular,
                ),
              ),
            ),
          ],
        ),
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
      color: Colors.transparent,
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
                '다른 사람에게 보여주지 마세요.',
                style: AppType.caption.copyWith(color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// '기록 이전' 진입 줄. [fresh] 는 아직 기록이 없는 기기(가져오기만 의미가 있다).
class _TransferTile extends StatelessWidget {
  const _TransferTile({required this.onTap, this.fresh = false});

  final VoidCallback onTap;
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: fresh ? AppColors.card : Colors.transparent,
      borderRadius: fresh ? AppRadius.cardBorder : AppRadius.mediumBorder,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('ranking-transfer'),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(fresh ? AppSpacing.md : AppSpacing.sm),
          child: Row(
            children: [
              Icon(
                Icons.swap_horiz_rounded,
                size: 16,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: Text(
                  fresh ? '다른 기기의 기록 가져오기' : '기록 이전',
                  style: AppType.subhead.copyWith(color: AppColors.white),
                ),
              ),
              if (!fresh)
                Text(
                  '기기 변경 · 재설치',
                  style: AppType.caption.copyWith(color: AppColors.textMuted),
                ),
              Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 기록 이전 시트 — 위는 "이 기기의 코드"(옮겨 갈 때 적어 둔다), 아래는 "다른 기기의
/// 코드 입력"(옮겨 올 때). 성공하면 가져온 닉네임을 돌려준다.
///
/// 이전 코드는 그 기록으로 투표할 수 있는 열쇠라서 눌러야 보인다.
class _TransferSheet extends StatefulWidget {
  const _TransferSheet({required this.repository, this.myCode});

  final PollsRepository repository;
  final String? myCode;

  @override
  State<_TransferSheet> createState() => _TransferSheetState();
}

class _TransferSheetState extends State<_TransferSheet> {
  final TextEditingController _input = TextEditingController();
  bool _revealed = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.myCode ?? ''));
    if (!mounted) return;
    setState(() => _error = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('이전 코드를 복사했어요.'),
      ),
    );
  }

  Future<void> _submit() async {
    final code = _input.text.trim();
    if (code.replaceAll(RegExp('[^A-Za-z0-9]'), '').length != 12) {
      setState(() => _error = '코드는 12자리예요. 다시 확인해 주세요.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.repository.transfer(code);
    if (!mounted) return;
    final nickname = result.nickname;
    if (nickname != null) {
      Navigator.of(context).pop(nickname);
      return;
    }
    setState(() {
      _busy = false;
      _error = switch (result.error) {
        TransferError.notFound => '맞는 기록을 찾지 못했어요. 코드를 다시 확인해 주세요.',
        TransferError.rateLimited => '시도가 너무 많아요. 잠시 후 다시 해 주세요.',
        _ => '기록을 가져오지 못했어요. 잠시 후 다시 해 주세요.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final myCode = widget.myCode;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '기록 이전',
              style: AppType.title.copyWith(color: AppColors.white),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              '기기를 바꾸거나 앱을 다시 설치해도 닉네임과 점수를 이어 쓸 수 있어요.',
              style: AppType.subhead.copyWith(color: AppColors.textMuted),
            ),
            if (myCode != null) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(
                '이 기기의 이전 코드',
                style: AppType.caption.copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Material(
                color: AppColors.tileSurface,
                borderRadius: AppRadius.mediumBorder,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const ValueKey('transfer-my-code'),
                  onTap: _revealed
                      ? _copy
                      : () => setState(() => _revealed = true),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _revealed ? myCode : '눌러서 보기',
                            style: AppType.headline.copyWith(
                              color: _revealed
                                  ? AppColors.white
                                  : AppColors.textMuted,
                              fontFeatures: AppType.tabular,
                            ),
                          ),
                        ),
                        if (_revealed)
                          Icon(
                            Icons.copy_rounded,
                            size: 16,
                            color: AppColors.textMuted,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                '앱을 지우기 전에 적어 두세요. 이 코드를 아는 사람은 내 기록으로 '
                '투표할 수 있으니 남에게 보여주지 마세요.',
                style: AppType.caption.copyWith(color: AppColors.textMuted),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text(
              '다른 기기의 코드 입력',
              style: AppType.caption.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: AppSpacing.xxs),
            TextField(
              key: const ValueKey('transfer-input'),
              controller: _input,
              enabled: !_busy,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              style: AppType.headline.copyWith(
                color: AppColors.white,
                fontFeatures: AppType.tabular,
              ),
              decoration: InputDecoration(
                hintText: 'XXXX-XXXX-XXXX',
                errorText: _error,
                errorMaxLines: 2,
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              '가져오면 이 기기는 그 기록을 이어 써요. 이 기기에서 이미 낸 예측은 '
              '합쳐지지 않아요.',
              style: AppType.caption.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              key: const ValueKey('transfer-submit'),
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.white,
                foregroundColor: AppColors.background,
                minimumSize: const Size.fromHeight(48),
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadius.mediumBorder,
                ),
              ),
              child: Text(_busy ? '가져오는 중' : '기록 가져오기'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 배점표 — collector `polls-leaderboard.ts` 의 WINNER_POINTS / POLE_POINTS /
/// SPRINT_POINTS / PODIUM_* 와 같은 값. 정확히 맞혔는지도 만점과 견줘 가린다.
const List<int> _winnerPoints = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];
const List<int> _polePoints = [10, 6, 4];
const List<int> _sprintPoints = [8, 7, 6, 5, 4, 3, 2, 1];
const int _podiumEach = 5;
const int _podiumBonus = 10;
const int _podiumFull = 3 * _podiumEach + _podiumBonus;

/// 포디움·스프린트 예측이 생긴 시즌.
const int _extraPicksSince = 2027;

/// 배점 안내. 처음엔 한 문단이었는데 숫자가 문장에 묻혀 읽히지 않아서(2026-12 피드백)
/// "무엇을 고르나 → 순위별 점수표 → 예시" 순서의 표로 바꿨다.
class _RulesCard extends StatelessWidget {
  const _RulesCard({required this.season});

  /// 지난 시즌 순위표엔 그때 없던 예측(포디움·스프린트)을 안내하지 않는다.
  final int season;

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
          if (season >= _extraPicksSince) ...[
            const SizedBox(height: AppSpacing.md),
            const _RuleBlock(
              title: '스프린트 우승',
              basis: '스프린트 순위',
              points: _sprintPoints,
              perRow: 5,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              '포디움 예측',
              style: AppType.caption.copyWith(
                color: AppColors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '고른 세 명 중 시상대에 오른 드라이버마다 +$_podiumEach점, '
              '1·2·3위 순서까지 모두 맞히면 +$_podiumBonus점 (최대 $_podiumFull점)',
              key: const ValueKey('ranking-rule-podium'),
              style: AppType.caption.copyWith(
                color: AppColors.textMuted,
                fontFeatures: AppType.tabular,
              ),
            ),
          ],
          if (season >= _extraPicksSince) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              '역배 보너스',
              style: AppType.caption.copyWith(
                color: AppColors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              // 숫자는 collector `UNDERDOG_*` 상수와 함께 고칠 것.
              '고른 사람이 $_underdogShare%가 안 되는 드라이버로 정확히 맞히면 '
              '우승 +$_underdogWinner점, 폴 +$_underdogPole점, '
              '스프린트 우승 +$_underdogSprint점을 더 받아요 '
              '(그 예측에 $_underdogMinVoters명 이상 참여했을 때)',
              key: const ValueKey('ranking-rule-underdog'),
              style: AppType.caption.copyWith(
                color: AppColors.textMuted,
                fontFeatures: AppType.tabular,
              ),
            ),
          ],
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
            '레이스가 끝난 GP에서 하나라도 정확히 맞히면 연속 적중이 이어져요',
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
            final width = (constraints.maxWidth - gap * (perRow - 1)) / perRow;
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
        if (_isMine(row, me, widget.board.raceId)) {
          mineBelow = row;
          break;
        }
      }
    }
    // 순위표(상위 100명)에 내 줄이 없으면 내 앞뒤 순위를 아래에 붙인다 —
    // 그러지 않으면 대부분의 참가자는 자기 자리를 숫자 하나로만 본다.
    // 시즌 순위표에서만(GP별 순위의 주변은 서버가 주지 않는다).
    final around =
        widget.board.raceId == null &&
            me != null &&
            !top.any((row) => _isMine(row, me))
        ? me.around
        : const <LeaderboardRow>[];
    // 상위 3명은 시상대로 올리고 표는 4위부터 — 세 명이 안 되면 표만 그린다.
    final podium = top.length >= 3;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: Column(
        children: [
          if (podium) ...[
            const SizedBox(height: AppSpacing.sm),
            _Podium(rows: top, me: me, raceId: widget.board.raceId),
            const SizedBox(height: AppSpacing.xs),
          ],
          for (final row in podium ? visible.skip(3) : visible)
            _BoardRow(row: row, isMine: _isMine(row, me, widget.board.raceId)),
          if (mineBelow != null) ...[
            Icon(Icons.more_vert_rounded, size: 16, color: AppColors.textMuted),
            _BoardRow(row: mineBelow, isMine: true),
          ],
          if (around.isNotEmpty) ...[
            Icon(Icons.more_vert_rounded, size: 16, color: AppColors.textMuted),
            for (final row in around)
              _BoardRow(
                key: row.isMe ? const ValueKey('ranking-around-me') : null,
                row: row,
                isMine: row.isMe,
              ),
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

/// 시상대 — 2위·1위·3위 순으로 세우고 단 높이로 순위를 보여준다.
/// 공동 순위면 배지 숫자는 서버가 준 순위 그대로(1·1·3)다.
class _Podium extends StatelessWidget {
  const _Podium({required this.rows, required this.me, required this.raceId});

  final List<LeaderboardRow> rows;
  final MyPrediction? me;
  final String? raceId;

  @override
  Widget build(BuildContext context) {
    Widget step(int index, double height) => Expanded(
      child: _PodiumStep(
        row: rows[index],
        height: height,
        first: index == 0,
        isMine: _isMine(rows[index], me, raceId),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          step(1, 40),
          const SizedBox(width: AppSpacing.xs),
          step(0, 60),
          const SizedBox(width: AppSpacing.xs),
          step(2, 26),
        ],
      ),
    );
  }
}

class _PodiumStep extends StatelessWidget {
  const _PodiumStep({
    required this.row,
    required this.height,
    required this.first,
    required this.isMine,
  });

  final LeaderboardRow row;
  final double height;
  final bool first;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final badge = first ? 36.0 : 30.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: badge,
          height: badge,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: first
                ? AppColors.white
                : AppColors.white.withValues(alpha: 0.14),
          ),
          child: Text(
            '${row.rank}',
            style: (first ? AppType.headline : AppType.subhead).copyWith(
              color: first ? AppColors.card : AppColors.white,
              fontWeight: FontWeight.w700,
              fontFeatures: AppType.tabular,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          row.nickname,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppType.caption.copyWith(
            color: first || isMine ? AppColors.white : AppColors.textSoft,
            fontWeight: first || isMine ? FontWeight.w700 : null,
          ),
        ),
        if (isMine) ...[const SizedBox(height: AppSpacing.xxs), const _MeTag()],
        const SizedBox(height: AppSpacing.xxs),
        Text(
          '${_grouped(row.points)}점',
          style: AppType.subhead.copyWith(
            color: AppColors.white,
            fontWeight: FontWeight.w700,
            fontFeatures: AppType.tabular,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppColors.white.withValues(alpha: first ? 0.18 : 0.1),
                AppColors.white.withValues(alpha: 0.02),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MeTag extends StatelessWidget {
  const _MeTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('ranking-me-tag'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: AppRadius.smallBorder,
      ),
      child: Text(
        '나',
        style: AppType.caption.copyWith(
          color: AppColors.card,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({super.key, required this.row, required this.isMine});

  final LeaderboardRow row;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final nameColor = isMine ? AppColors.white : AppColors.textSoft;
    // 내 줄은 글자 굵기만이 아니라 면으로 띄운다 — 100줄 사이에서 바로 찾게.
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 1),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xs,
      ),
      decoration: isMine
          ? BoxDecoration(
              color: AppColors.tileSurface,
              borderRadius: AppRadius.mediumBorder,
            )
          : null,
      child: Row(
        children: [
          SizedBox(
            // 세 자리 순위('100')가 큰 글씨에서도 한 줄에 들어가게 넓힌다.
            width: AppType.scaledWidth(context, 36),
            child: Text(
              '${row.rank}',
              maxLines: 1,
              softWrap: false,
              style: AppType.subhead.copyWith(
                color: row.rank <= 3 || isMine
                    ? AppColors.white
                    : AppColors.textMuted,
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
                    // 닉네임 끝의 '#4821' 이 사람을 구분하는 부분이라 큰 글씨에선
                    // 자르지 않고 두 줄로 내린다.
                    maxLines: AppType.nameMaxLines(context),
                    overflow: TextOverflow.ellipsis,
                    style: AppType.subhead.copyWith(
                      color: nameColor,
                      fontWeight: isMine ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                if (isMine) ...[
                  const SizedBox(width: AppSpacing.xxs),
                  const _MeTag(),
                ],
              ],
            ),
          ),
          if (row.streak >= 2) ...[
            const SizedBox(width: AppSpacing.xs),
            Icon(
              Icons.local_fire_department_rounded,
              size: 13,
              color: AppColors.textMuted,
            ),
            const SizedBox(width: 1),
            Text(
              '${row.streak}연속',
              style: AppType.caption.copyWith(
                color: AppColors.textMuted,
                fontFeatures: AppType.tabular,
              ),
            ),
          ],
          const SizedBox(width: AppSpacing.xs),
          Text(
            '${_grouped(row.points)}점',
            style: AppType.subhead.copyWith(
              color: AppColors.white,
              fontWeight: isMine ? FontWeight.w700 : null,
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
              _HistoryStat(label: '최고 연속', value: '${me.bestStreak} GP'),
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
          // 총점 같은 숫자는 말줄임으로 자르지 않고 칸에 맞춰 줄인다.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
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
    final rank = picks.rank;
    // 세션 순서(스프린트 → 예선 → 레이스)대로. 포디움은 이름이 셋이라 한 줄을 다 쓴다.
    final half = <Widget>[
      if (picks.sprint case final sprint?)
        _PickResultTile(
          label: '스프린트',
          pick: sprint,
          fullPoints: _sprintPoints.first,
        ),
      if (picks.pole case final pole?)
        _PickResultTile(label: '폴', pick: pole, fullPoints: _polePoints.first),
      if (picks.winner case final winner?)
        _PickResultTile(
          label: '우승',
          pick: winner,
          fullPoints: _winnerPoints.first,
        ),
    ];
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
                maxLines: AppType.nameMaxLines(context),
                overflow: TextOverflow.ellipsis,
                style: AppType.subhead.copyWith(
                  color: AppColors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (rank != null) ...[
              const SizedBox(width: AppSpacing.xs),
              Text(
                'GP $rank위',
                style: AppType.caption.copyWith(
                  color: AppColors.textMuted,
                  fontFeatures: AppType.tabular,
                ),
              ),
            ],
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
        // 하나만 있어도 칸 폭은 절반을 유지한다.
        for (var i = 0; i < half.length; i += 2) ...[
          if (i > 0) const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(child: half[i]),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: i + 1 < half.length
                    ? half[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
        if (picks.podium case final podium?) ...[
          if (half.isNotEmpty) const SizedBox(height: AppSpacing.xs),
          _PickResultTile(label: '포디움', pick: podium, fullPoints: _podiumFull),
        ],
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
    // 역배 보너스는 점수에 이미 들어 있어, 빼고 봐야 만점(정확히 맞힘)인지 알 수 있다.
    final hit = points != null && points - pick.bonus == fullPoints;
    final codes = pick.codes;
    final name = [
      for (final code in codes) driverNameKo(code, code).split(' ').last,
    ].join(' · ');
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
              color: liveDriverAccent(codes.first),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pick.bonus > 0 ? '$label · 역배 +${pick.bonus}' : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(color: AppColors.textMuted),
                ),
                Text(
                  name,
                  // 포디움 예측은 세 명이라 큰 글씨에서 마지막 이름이 잘린다.
                  maxLines: AppType.nameMaxLines(context),
                  overflow: TextOverflow.ellipsis,
                  style: AppType.subhead.copyWith(color: AppColors.white),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xxs),
          if (hit) ...[
            Icon(Icons.check_circle_rounded, size: 14, color: AppColors.white),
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

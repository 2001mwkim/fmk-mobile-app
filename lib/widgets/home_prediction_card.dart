import 'package:flutter/material.dart';

import '../data/races.dart';
import '../models/prediction_leaderboard.dart';
import '../models/race.dart';
import '../models/race_poll.dart';
import '../screens/prediction_leaderboard_screen.dart';
import '../services/polls_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'app_card.dart';
import 'race_polls_card.dart';

/// 그랑프리 투표가 열리는 시점 — collector `POLL_VISIBLE_BEFORE_MS` 와 같은 값.
const Duration kPollVisibleBefore = Duration(days: 14);

/// 끝난 그랑프리의 채점 결과를 홈에 보여주는 기간.
const Duration kPredictionResultWindow = Duration(days: 7);

/// 한 세션 시작에 마감되는 예측(collector `pollWindowsFor` 와 같은 규칙).
const Map<PollKind, String> _closingSession = {
  PollKind.sprint: 'sprint',
  PollKind.pole: 'qualifying',
  PollKind.winner: 'race',
  PollKind.podium: 'race',
};

const Map<PollKind, String> _kindLabels = {
  PollKind.sprint: '스프린트',
  PollKind.pole: '폴',
  PollKind.winner: '우승',
  PollKind.podium: '포디움',
};

/// [race] 에서 낼 수 있는 예측과 각각의 마감 시각(마감이 빠른 순). 일정만으로
/// 계산한다 — 서버에 묻지 않고도 홈에서 "지금 낼 예측이 있는지"를 알 수 있다.
List<(PollKind, DateTime)> predictionDeadlines(Race race) {
  final deadlines = <(PollKind, DateTime)>[];
  for (final entry in _closingSession.entries) {
    for (final session in race.sessions) {
      if (session.id == entry.value) {
        deadlines.add((entry.key, getSessionDate(race, session)));
        break;
      }
    }
  }
  deadlines.sort((a, b) => a.$2.compareTo(b.$2));
  return deadlines;
}

/// [race] 의 투표가 [now] 에 보이는지(첫 세션 2주 전부터).
bool isPredictionVisible(Race race, DateTime now) {
  if (race.isCancelled || race.sessions.isEmpty) return false;
  final first = getSessionDate(race, race.sessions.first);
  return !now.isBefore(first.subtract(kPollVisibleBefore));
}

/// "2일 3시간" / "5시간 20분" / "40분".
String formatPredictionCountdown(Duration left) {
  if (left.inDays >= 1) {
    final hours = left.inHours % 24;
    return hours == 0 ? '${left.inDays}일' : '${left.inDays}일 $hours시간';
  }
  if (left.inHours >= 1) {
    final minutes = left.inMinutes % 60;
    return minutes == 0
        ? '${left.inHours}시간'
        : '${left.inHours}시간 $minutes분';
  }
  return '${left.inMinutes < 1 ? 1 : left.inMinutes}분';
}

/// 가장 최근에 레이스가 시작된 그랑프리 — 채점 결과 줄의 대상.
Race? _latestStartedRace(DateTime now) {
  Race? latest;
  DateTime? latestStart;
  for (final race in races) {
    if (race.isCancelled) continue;
    for (final session in race.sessions) {
      if (session.id != 'race') continue;
      final start = getSessionDate(race, session);
      if (start.isAfter(now)) continue;
      if (latestStart == null || start.isAfter(latestStart)) {
        latest = race;
        latestStart = start;
      }
    }
  }
  if (latestStart == null ||
      now.difference(latestStart) > kPredictionResultWindow) {
    return null;
  }
  return latest;
}

/// 예측 시트 — 홈 카드와 '예측 마감' 알림 탭이 같이 쓴다.
/// [autoStart] 면 안 낸 예측을 마감이 빠른 것부터 바로 묻는다.
Future<void> showPredictionSheet(
  BuildContext context,
  Race race, {
  PollsRepository? repository,
  bool autoStart = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md + MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: SingleChildScrollView(
          child: RacePollsCard(
            race: race,
            repository: repository,
            autoStart: autoStart,
            unavailable: AppCard(
              child: Text(
                '지금은 투표를 불러올 수 없어요. 잠시 후 다시 시도해 주세요.',
                style: AppType.body.copyWith(color: AppColors.textMuted),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 홈의 예측 카드(2026-12) — 팬 투표가 GP 상세 안쪽에만 있어 참여가 묻히던 문제.
///
/// 늘 떠 있는 배너가 아니라 **할 일이 있을 때만** 나타난다: 열린 예측이 있으면
/// 마감까지 남은 시간과 '예측하기', 다 냈으면 한 줄 요약, 채점되면 얻은 점수.
/// 투표 기간이 아니고 보여 줄 결과도 없으면 아무것도 그리지 않는다.
///
/// 열림 여부는 일정으로, 참여 여부는 기기에 저장된 표로 판단해 **홈을 여는 것만으로는
/// 요청이 생기지 않는다**. 채점 결과 줄만 `/polls/me`(그 GP 에 예측을 낸 기기만,
/// 레이스 뒤 7일, 5분 캐시)를 쓴다.
class HomePredictionCard extends StatefulWidget {
  const HomePredictionCard({
    super.key,
    required this.race,
    required this.now,
    this.repository,
  });

  /// 다음 그랑프리(시즌이 끝났으면 null).
  final Race? race;
  final DateTime now;

  /// 테스트 주입 지점.
  final PollsRepository? repository;

  @override
  State<HomePredictionCard> createState() => _HomePredictionCardState();
}

class _HomePredictionCardState extends State<HomePredictionCard> {
  late final PollsRepository _repository =
      widget.repository ?? PollsRepository();

  /// 다음 그랑프리에 이 기기가 낸 표.
  Map<PollKind, String> _mine = const {};
  bool _loaded = false;

  /// 끝난 그랑프리의 채점 결과(없으면 줄을 그리지 않는다).
  Race? _resultRace;
  RacePicks? _result;

  @override
  void initState() {
    super.initState();
    // GP 상세에서 낸 표·기록 이전도 바로 반영한다. 홈은 IndexedStack 에 살아 있어
    // 다른 화면에 다녀와도 initState 가 다시 돌지 않는다.
    PollsRepository.myVotesRevision.addListener(_loadMine);
    _load();
  }

  @override
  void dispose() {
    PollsRepository.myVotesRevision.removeListener(_loadMine);
    super.dispose();
  }

  @override
  void didUpdateWidget(HomePredictionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.race?.id != widget.race?.id) _load();
  }

  Future<void> _load() async {
    await _loadMine();
    await _loadResult();
  }

  /// 기기에 저장된 표만 다시 읽는다(서버 요청 없음).
  Future<void> _loadMine() async {
    final race = widget.race;
    final mine = <PollKind, String>{};
    if (race != null && isPredictionVisible(race, widget.now)) {
      for (final (kind, _) in predictionDeadlines(race)) {
        final vote = await _repository.myVote(race.id, kind);
        if (vote != null) mine[kind] = vote;
      }
    }
    if (!mounted) return;
    setState(() {
      _mine = mine;
      _loaded = true;
    });
  }

  Future<void> _loadResult() async {
    final race = _latestStartedRace(widget.now);
    if (race == null || !_repository.isEnabled) return;
    // 그 GP 에 예측을 낸 기기만 묻는다.
    var voted = false;
    for (final (kind, _) in predictionDeadlines(race)) {
      if (await _repository.myVote(race.id, kind) != null) {
        voted = true;
        break;
      }
    }
    if (!voted) return;
    final me = await _repository.fetchMe(onlyIfParticipant: true);
    final picks = me?.picksFor(race.id);
    if (!mounted || picks == null || !picks.anyScored) return;
    setState(() {
      _resultRace = race;
      _result = picks;
    });
  }

  Future<void> _openPicker({required bool autoStart}) async {
    final race = widget.race;
    if (race == null) return;
    await showPredictionSheet(
      context,
      race,
      repository: _repository,
      autoStart: autoStart,
    );
    if (mounted) await _load();
  }

  void _openRanking() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PredictionLeaderboardScreen(repository: _repository),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || !_repository.isEnabled) return const SizedBox.shrink();
    final race = widget.race;
    final now = widget.now;
    final open = race != null && isPredictionVisible(race, now)
        ? [
            for (final entry in predictionDeadlines(race))
              if (entry.$2.isAfter(now)) entry,
          ]
        : const <(PollKind, DateTime)>[];
    final pending = [
      for (final entry in open)
        if (!_mine.containsKey(entry.$1)) entry,
    ];
    final result = _result;
    final resultRace = _resultRace;

    final sections = <Widget>[
      if (race != null && pending.isNotEmpty)
        _PendingSection(
          race: race,
          pending: pending,
          votedSome: _mine.isNotEmpty,
          now: now,
          onPredict: () => _openPicker(autoStart: true),
        )
      else if (race != null && open.isNotEmpty)
        _VotedSection(
          race: race,
          mine: _mine,
          onTap: () => _openPicker(autoStart: false),
        ),
      if (result != null && resultRace != null)
        _ResultSection(race: resultRace, picks: result, onTap: _openRanking),
    ];
    if (sections.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        key: const ValueKey('home-prediction-card'),
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < sections.length; i++) ...[
              if (i > 0) Divider(height: 1, color: AppColors.hairline),
              sections[i],
            ],
          ],
        ),
      ),
    );
  }
}

class _Kicker extends StatelessWidget {
  const _Kicker(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.bar_chart_rounded, size: 16, color: AppColors.textMuted),
        const SizedBox(width: AppSpacing.xxs),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(color: AppColors.textMuted),
          ),
        ),
      ],
    );
  }
}

/// 아직 안 낸 예측이 있다 — 마감까지 남은 시간과 버튼.
class _PendingSection extends StatelessWidget {
  const _PendingSection({
    required this.race,
    required this.pending,
    required this.votedSome,
    required this.now,
    required this.onPredict,
  });

  final Race race;
  final List<(PollKind, DateTime)> pending;
  final bool votedSome;
  final DateTime now;
  final VoidCallback onPredict;

  @override
  Widget build(BuildContext context) {
    final (firstKind, firstDeadline) = pending.first;
    final labels = [for (final (kind, _) in pending) _kindLabels[kind]!];
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Kicker('팬 예측'),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            votedSome
                ? '${labels.join('·')} 예측이 남았어요'
                : '${race.nameKo}, 누가 가져갈까요?',
            key: const ValueKey('home-prediction-title'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppType.headline.copyWith(color: AppColors.white),
          ),
          const SizedBox(height: 2),
          Text(
            '${_kindLabels[firstKind]} 예측 마감까지 '
            '${formatPredictionCountdown(firstDeadline.difference(now))}',
            key: const ValueKey('home-prediction-deadline'),
            style: AppType.subhead.copyWith(
              color: AppColors.textMuted,
              fontFeatures: AppType.tabular,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          FilledButton(
            key: const ValueKey('home-prediction-cta'),
            onPressed: onPredict,
            // 레드는 '진행 중' 전용이라 홈의 행동 버튼은 무채색 반전으로 둔다.
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.white,
              foregroundColor: AppColors.background,
              minimumSize: const Size.fromHeight(44),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadius.mediumBorder,
              ),
            ),
            child: const Text('예측하기', style: AppType.headline),
          ),
        ],
      ),
    );
  }
}

/// 열린 예측을 다 냈다 — 한 줄 요약(탭하면 바꿀 수 있다).
class _VotedSection extends StatelessWidget {
  const _VotedSection({
    required this.race,
    required this.mine,
    required this.onTap,
  });

  final Race race;
  final Map<PollKind, String> mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final summary = [
      for (final kind in _kindLabels.keys)
        if (mine[kind] case final pick?)
          '${_kindLabels[kind]} ${pick.replaceAll(',', '-')}',
    ].join(' · ');
    return InkWell(
      key: const ValueKey('home-prediction-voted'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Kicker('${race.nameKo} 예측 완료'),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.subhead.copyWith(color: AppColors.white),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

/// 끝난 그랑프리의 채점 결과 — 예측 랭킹으로 간다.
class _ResultSection extends StatelessWidget {
  const _ResultSection({
    required this.race,
    required this.picks,
    required this.onTap,
  });

  final Race race;
  final RacePicks picks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rank = picks.rank;
    return InkWell(
      key: const ValueKey('home-prediction-result'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Kicker('${race.nameKo} 예측 결과'),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    '+${picks.points}점${rank == null ? '' : ' · 이번 GP $rank위'}',
                    style: AppType.headline.copyWith(
                      color: AppColors.white,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '예측 랭킹',
              style: AppType.caption.copyWith(color: AppColors.textMuted),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

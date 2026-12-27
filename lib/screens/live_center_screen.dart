import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/races.dart';
import '../data/season.dart';
import '../models/broadcast_sync.dart';
import '../models/display_time.dart';
import '../models/live_session.dart';
import '../models/race.dart';
import '../models/race_control_ko.dart';
import '../models/race_session.dart';
import '../services/live_session_controller.dart';
import '../services/live_session_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_card.dart';
import '../widgets/broadcast_sync_sheet.dart';
import '../widgets/classification_panel_parts.dart';
import '../widgets/flag_icon.dart';
import '../widgets/live_gap_chart.dart';
import '../widgets/live_session_builder.dart';
import '../widgets/live_team_radio_card.dart';
import '../widgets/live_track_map.dart';
import '../widgets/app_ui.dart';

const String _liveCenterDelayPrefsKey = 'live_center_delay_seconds';
const int _maxLiveCenterDelaySeconds = kMaxBroadcastDelaySeconds;

/// 싱크 맞추기로 마지막에 잰 '내 중계' 지연(초).
const String _broadcastSyncPrefsKey = 'live_center_broadcast_sync_seconds';

class LiveCenterScreen extends StatefulWidget {
  const LiveCenterScreen({super.key, this.snapshotOverride, this.nowOverride});

  final LiveSessionSnapshot? snapshotOverride;
  final DateTime? nowOverride;

  @override
  State<LiveCenterScreen> createState() => _LiveCenterScreenState();
}

class _LiveCenterScreenState extends State<LiveCenterScreen> {
  int _delaySeconds = 0;
  LiveSessionController? _delayedController;
  bool _delayChangedByUser = false;

  LiveSessionController get _activeController =>
      _delayedController ?? liveSessionController;

  /// 라이브 탭이 보이는지 — 다른 탭·다른 종목에 있는 동안 지연 폴링을 멈춘다.
  bool _visible = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    _delayedController?.visible = _visible;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadSavedDelay());
  }

  Future<void> _loadSavedDelay() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getInt(_liveCenterDelayPrefsKey) ?? 0;
      if (!mounted || _delayChangedByUser) return;
      _setDelay(saved.clamp(0, _maxLiveCenterDelaySeconds), persist: false);
    } catch (_) {
      // 설정 로드 실패는 실시간 기본값으로 안전하게 폴백한다.
    }
  }

  void _setDelay(int seconds, {bool persist = true}) {
    final next = seconds.clamp(0, _maxLiveCenterDelaySeconds);
    if (persist) _delayChangedByUser = true;
    if (next == _delaySeconds) return;

    final previous = _delayedController;
    LiveSessionController? delayed;
    if (next > 0) {
      delayed = LiveSessionController(LiveSessionService(delaySeconds: next));
      delayed.enabled = true;
      delayed.visible = _visible;
      delayed.attachLifecycle();
    }

    setState(() {
      _delaySeconds = next;
      _delayedController = delayed;
    });
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    if (persist) unawaited(_saveDelay(next));
  }

  Future<void> _saveDelay(int seconds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_liveCenterDelayPrefsKey, seconds);
    } catch (_) {
      // 설정 저장 실패가 라이브 시청을 방해하지 않게 한다.
    }
  }

  Future<void> _openDelayPicker() async {
    int? savedSync;
    try {
      final prefs = await SharedPreferences.getInstance();
      savedSync = prefs.getInt(_broadcastSyncPrefsKey);
    } catch (_) {
      // 저장값 없이도 시트는 열린다.
    }
    if (!mounted) return;
    final selected = await showModalBottomSheet<_DelayChoice>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (context) => _LiveDelaySheet(
        initialSeconds: _delaySeconds,
        savedSyncSeconds: savedSync,
      ),
    );
    if (selected == null || !mounted) return;
    _setDelay(selected.seconds);
    if (selected.measured) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_broadcastSyncPrefsKey, selected.seconds);
      } catch (_) {
        // 저장 실패해도 이번 시청엔 적용됐다.
      }
    }
  }

  @override
  void dispose() {
    _delayedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 아래는 떠 있는 탭 바 밑으로 흐르게 둔다(여백은 pagePadding 이 준다).
      body: SafeArea(
        bottom: false,
        child: LiveSessionBuilder(
          controller: widget.snapshotOverride == null
              ? _activeController
              : liveSessionController,
          latestSession: true,
          builder: (context, snapshot, isStale) {
            final value = widget.snapshotOverride ?? snapshot;
            return RefreshIndicator(
              color: AppColors.red,
              backgroundColor: AppColors.card,
              onRefresh: _activeController.refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: AppLayout.pagePadding(context, top: 14, bottom: 28),
                children: [
                  const AppPageHeader(
                    title: '라이브 센터',
                    description: '실시간 순위와 세션 상황을 한곳에서 확인하세요.',
                  ),
                  const SizedBox(height: 16),
                  if (value?.status == LiveSessionStatus.live ||
                      _delaySeconds > 0) ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: _LiveDelayControls(
                        delaySeconds: _delaySeconds,
                        onConfigure: _openDelayPicker,
                        onReturnLive: () => _setDelay(0),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (value == null && _delaySeconds > 0)
                    _DelayPreparing(delaySeconds: _delaySeconds)
                  else if (value == null)
                    _OfflineCenter(now: widget.nowOverride ?? DateTime.now())
                  else
                    _LiveContent(
                      snapshot: value,
                      isStale: isStale,
                      delaySeconds: _delaySeconds,
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LiveDelayControls extends StatelessWidget {
  const _LiveDelayControls({
    required this.delaySeconds,
    required this.onConfigure,
    required this.onReturnLive,
  });

  final int delaySeconds;
  final VoidCallback onConfigure;
  final VoidCallback onReturnLive;

  @override
  Widget build(BuildContext context) {
    final delayed = delaySeconds > 0;
    final configureButton = OutlinedButton.icon(
      onPressed: onConfigure,
      icon: const Icon(Icons.history_rounded, size: 17),
      label: Text(delayed ? '$delaySeconds초 지연' : '영상 지연'),
      style: OutlinedButton.styleFrom(
        foregroundColor: delayed ? AppColors.warningAmber : AppColors.textMuted,
        side: BorderSide(
          color: delayed
              ? AppColors.warningAmber.withValues(alpha: 0.55)
              : AppColors.hairline,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        textStyle: AppType.caption.copyWith(fontWeight: FontWeight.w700),
        visualDensity: VisualDensity.compact,
      ),
    );

    if (!delayed) return configureButton;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        configureButton,
        const SizedBox(width: 6),
        IconButton.outlined(
          onPressed: onReturnLive,
          tooltip: '실시간으로 복귀',
          icon: const Icon(Icons.sensors_rounded, size: 18),
          color: AppColors.textMuted,
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            side: BorderSide(color: AppColors.hairline),
          ),
        ),
      ],
    );
  }
}

class _DelayPreparing extends StatelessWidget {
  const _DelayPreparing({required this.delaySeconds});

  final int delaySeconds;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.warningAmber,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '$delaySeconds초 지연 데이터 준비 중',
              style: AppType.subhead.copyWith(
                color: AppColors.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 지연 시트의 선택 결과. [measured] 는 싱크 맞추기로 잰 값이라 '내 중계'
/// 프리셋으로도 저장한다.
class _DelayChoice {
  const _DelayChoice(this.seconds, {this.measured = false});

  final int seconds;
  final bool measured;
}

class _LiveDelaySheet extends StatefulWidget {
  const _LiveDelaySheet({required this.initialSeconds, this.savedSyncSeconds});

  final int initialSeconds;

  /// 마지막으로 잰 '내 중계' 지연. 한 번도 안 쟀으면 null.
  final int? savedSyncSeconds;

  @override
  State<_LiveDelaySheet> createState() => _LiveDelaySheetState();
}

class _LiveDelaySheetState extends State<_LiveDelaySheet> {
  late int _seconds = widget.initialSeconds;

  String get _label => _seconds == 0 ? '실시간' : '$_seconds초 지연';

  Future<void> _openBroadcastSync() async {
    final measured = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      builder: (context) => BroadcastSyncSheet(
        readSnapshot: () => liveSessionController.snapshot,
        refresh: liveSessionController.refresh,
      ),
    );
    if (measured != null && mounted) {
      Navigator.pop(context, _DelayChoice(measured, measured: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    const presets = <int>[0, 30, 60, 90];
    final saved = widget.savedSyncSeconds;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '영상 지연 맞추기',
                    style: AppType.headline.copyWith(color: AppColors.white),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: '닫기',
                  icon: const Icon(Icons.close_rounded),
                  color: AppColors.textMuted,
                ),
              ],
            ),
            const SizedBox(height: 4),
            // 쿠팡플레이 등 중계 지연은 기기·네트워크마다 달라 고정 프리셋 대신
            // 사용자가 직접 재게 한다(models/broadcast_sync.dart).
            FilledButton.tonalIcon(
              onPressed: _openBroadcastSync,
              icon: const Icon(Icons.timer_outlined, size: 18),
              label: const Text('중계 화면에 맞추기'),
            ),
            if (saved != null) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => Navigator.pop(context, _DelayChoice(saved)),
                child: Text('내 중계 $saved초 다시 쓰기'),
              ),
            ],
            const SizedBox(height: 18),
            SegmentedButton<int>(
              segments: presets
                  .map(
                    (value) => ButtonSegment<int>(
                      value: value,
                      label: Text(value == 0 ? '실시간' : '$value초'),
                    ),
                  )
                  .toList(growable: false),
              selected: presets.contains(_seconds) ? <int>{_seconds} : <int>{},
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  setState(() => _seconds = selection.first);
                }
              },
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                textStyle: WidgetStateProperty.all(
                  AppType.caption.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                IconButton.outlined(
                  onPressed: _seconds == 0
                      ? null
                      : () => setState(
                          () => _seconds = (_seconds - 5).clamp(
                            0,
                            _maxLiveCenterDelaySeconds,
                          ),
                        ),
                  tooltip: '5초 줄이기',
                  icon: const Icon(Icons.remove_rounded),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        _label,
                        style: AppType.title.copyWith(
                          color: _seconds > 0
                              ? AppColors.warningAmber
                              : AppColors.white,
                          fontFeatures: AppType.tabular,
                        ),
                      ),
                      Slider(
                        value: _seconds.toDouble(),
                        min: 0,
                        max: _maxLiveCenterDelaySeconds.toDouble(),
                        divisions: _maxLiveCenterDelaySeconds ~/ 5,
                        label: _label,
                        onChanged: (value) =>
                            setState(() => _seconds = value.round()),
                      ),
                    ],
                  ),
                ),
                IconButton.outlined(
                  onPressed: _seconds == _maxLiveCenterDelaySeconds
                      ? null
                      : () => setState(
                          () => _seconds = (_seconds + 5).clamp(
                            0,
                            _maxLiveCenterDelaySeconds,
                          ),
                        ),
                  tooltip: '5초 늘리기',
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, _DelayChoice(_seconds)),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('적용'),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfflineCenter extends StatelessWidget {
  const _OfflineCenter({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    // 시즌이 끝나면 끝난 마지막 그랑프리를 '다음 라이브'라 부르지 않고 다음
    // 시즌 개막전을 알린다. 트랙맵 자리는 마지막 서킷을 그대로 둔다(개막전
    // 외곽선은 그 GP 첫 세션 뒤에야 생긴다).
    final upcoming = getUpcomingRace(now);
    final opener = upcoming == null ? nextSeasonOpener : null;
    final race = upcoming ?? getNextRace(now);
    final session = upcoming == null ? null : getNextSession(race, now);
    final title = upcoming != null
        ? '${race.nameKo} · ${session?.fullLabel ?? '일정 준비 중'}'
        : opener != null
        ? '$nextSeason 개막전 · ${opener.nameKo}'
        : '$kSeason 시즌이 끝났어요';
    final subtitle = upcoming != null
        ? (session == null
              ? null
              : '${sessionDateLabel(race, session)} '
                    '${sessionTimeLabel(race, session)} '
                    '${displayZoneLabel(getSessionDate(race, session))}')
        : opener != null
        ? raceDateRangeLabel(opener)
        : null;
    // 비라이브에도 라이브 때 나타날 카드들을 빈 상태(안내 문구 + '—')로
    // 유지한다 — 처음 들어온 사용자가 "세션 중에 여기서 뭘 보게 되는지"를
    // 화면 구조만으로 알 수 있게(숨기면 결과 다시보기 화면처럼 보인다).
    return Column(
      children: [
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              _StatusPill(
                label: upcoming == null ? '시즌 종료' : '다음 라이브',
                color: AppColors.blueSoft,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      // 뒤쪽이 세션 이름('… · 프리 프랙티스 1')이라 잘리면 어떤
                      // 세션인지 알 수 없다 — 길면 두 줄로 내린다.
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.subhead.copyWith(
                        color: AppColors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: AppType.caption.copyWith(
                          color: AppColors.textMuted,
                          fontFeatures: AppType.tabular,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.schedule, color: AppColors.textMuted, size: 18),
            ],
          ),
        ),
        // 라이브가 아닐 때도 다음 GP 서킷과 팀 라디오 자리를 보여준다(외곽선은
        // 번들 에셋이라 네트워크 요청 없음).
        const SizedBox(height: 12),
        LiveTrackMapCard(raceId: race.id, delaySeconds: 0),
        const SizedBox(height: 12),
        const LiveTeamRadioCard(
          radios: [],
          drivers: [],
          emptyMessage: '세션이 시작되면 팀 라디오가 여기에 표시돼요',
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            // stretch: 레이스 컨트롤처럼 Row/Expanded 없는 섹션도 카드 폭을
            // 가득 채워야 제목·본문이 다른 섹션과 좌측 정렬로 맞는다.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TimingPreviewCard(race: race, session: session),
              Divider(height: 1, color: AppColors.rowBorder),
              const _RaceControlPreviewCard(),
              Divider(height: 1, color: AppColors.rowBorder),
              const _WeatherPreviewCard(),
            ],
          ),
        ),
      ],
    );
  }
}

/// 비라이브용 실시간 순위 자리 카드 — 라이브 때와 같은 헤더에 안내만 채운다.
class _TimingPreviewCard extends StatelessWidget {
  const _TimingPreviewCard({required this.race, this.session});

  final Race race;
  final RaceSession? session;

  @override
  Widget build(BuildContext context) {
    final startLabel = session == null
        ? null
        : '${sessionDateLabel(race, session!)} '
              '${sessionTimeLabel(race, session!)} 세션 시작과 함께 표시됩니다.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '실시간 순위',
                  style: AppType.headline.copyWith(color: AppColors.white),
                ),
              ),
              Text(
                'TIME / GAP',
                style: AppType.caption.copyWith(
                  color: AppColors.faint,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 18),
          child: Text(
            '전체 드라이버 순위와 랩타임·타이어·섹터가 실시간으로 올라옵니다.'
            '${startLabel == null ? '' : '\n$startLabel'}',
            style: AppType.caption.copyWith(
              color: AppColors.textMuted,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}

/// 비라이브용 트랙 & 날씨 자리 — 값이 전부 '—'인 타일을 크게 깔던 것을
/// 제목과 안내 한 줄로 줄였다(빈 값이 자리만 차지했다).
class _WeatherPreviewCard extends StatelessWidget {
  const _WeatherPreviewCard();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '트랙 & 날씨',
              style: AppType.headline.copyWith(color: AppColors.white),
            ),
          ),
          Text(
            '세션 중에 표시돼요',
            style: AppType.subhead.copyWith(
              color: AppColors.textMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

/// 비라이브용 레이스 컨트롤 자리 카드.
class _RaceControlPreviewCard extends StatelessWidget {
  const _RaceControlPreviewCard();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '레이스 컨트롤',
            style: AppType.headline.copyWith(color: AppColors.white),
          ),
          SizedBox(height: 12),
          Text(
            '세이프티카, 플래그 등 스튜어드의 메시지가 실시간으로 표시됩니다.',
            style: AppType.caption.copyWith(
              color: AppColors.textMuted,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveContent extends StatelessWidget {
  const _LiveContent({
    required this.snapshot,
    required this.isStale,
    required this.delaySeconds,
  });

  final LiveSessionSnapshot snapshot;
  final bool isStale;
  final int delaySeconds;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SessionHeader(
          snapshot: snapshot,
          isStale: isStale,
          delaySeconds: delaySeconds,
        ),
        // 트랙·날씨는 한 줄짜리라 세션 헤더 바로 아래 상황 정보로 둔다.
        if (snapshot.weather != null) ...[
          const SizedBox(height: 8),
          _WeatherCard(weather: snapshot.weather!),
        ],
        // 트랙맵은 상단(2026-10 결정)이고 늘 띄운다(사용자 요청). 차량 좌표는
        // 카드가 알아서 세션 진행 중 + positionsAvailable 일 때만 받아서,
        // 그 밖에는 외곽선만 그리고 좌표 요청을 한 건도 보내지 않는다.
        const SizedBox(height: 12),
        LiveTrackMapCard(snapshot: snapshot, delaySeconds: delaySeconds),
        const SizedBox(height: 12),
        _TimingCard(snapshot: snapshot),
        // 갭 추이는 레이스/스프린트에서만. 카드가 떠 있을 때만 30초 폴링한다.
        if (LiveGapChartCard.appliesTo(snapshot)) ...[
          const SizedBox(height: 12),
          LiveGapChartCard(snapshot: snapshot, delaySeconds: delaySeconds),
        ],
        // 팀 라디오도 늘 띄운다 — 무전이 없으면 빈 상태 안내.
        const SizedBox(height: 12),
        LiveTeamRadioCard(
          radios: snapshot.teamRadio,
          drivers: snapshot.classification,
        ),
        const SizedBox(height: 12),
        _RaceControlCard(messages: snapshot.raceControlMessages),
      ],
    );
  }
}

class _SessionHeader extends StatelessWidget {
  const _SessionHeader({
    required this.snapshot,
    required this.isStale,
    required this.delaySeconds,
  });

  final LiveSessionSnapshot snapshot;
  final bool isStale;
  final int delaySeconds;

  @override
  Widget build(BuildContext context) {
    final track =
        snapshot.trackStatusMessage ?? _trackStatusLabel(snapshot.trackStatus);
    final race = resolveLiveRace(snapshot.raceId, snapshot.raceName);
    final (statusLabel, statusColor) = switch (snapshot.status) {
      LiveSessionStatus.live => (
        delaySeconds > 0 ? 'LIVE · $delaySeconds초 지연' : 'LIVE',
        delaySeconds > 0 ? AppColors.warningAmber : AppColors.red,
      ),
      LiveSessionStatus.ended => ('최종 결과', AppColors.muted),
      LiveSessionStatus.inactive => ('세션 준비', AppColors.blueSoft),
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _StatusPill(label: statusLabel, color: statusColor),
              if (isStale) ...[
                const SizedBox(width: 8),
                const _StatusPill(
                  label: '업데이트 지연',
                  color: AppColors.warningAmber,
                ),
              ],
              // 지연·업데이트 지연 필이 함께 뜨면 시각이 밀려 넘친다 — 남는 폭만 쓴다.
              Expanded(
                child: Text(
                  snapshot.updatedAtLabel ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppType.caption.copyWith(
                    color: AppColors.faint,
                    fontFeatures: AppType.tabular,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // 트랙 상태는 색 점 하나로 축약해 이름 앞에 둔다(텍스트 생략,
                        // 색으로만 표시). 스크린리더용 라벨은 Semantics 로 유지.
                        Semantics(
                          label: '트랙 상태: $track',
                          child: _TrackStatusDot(
                            color: _trackStatusColor(snapshot.trackStatus),
                          ),
                        ),
                        const SizedBox(width: 9),
                        if (race != null) ...[
                          FlagIcon(countryKo: race.countryKo, size: 22),
                          const SizedBox(width: 9),
                        ],
                        Expanded(
                          child: Text(
                            // 피드 영문명 대신 한글 이름(races.dart 매핑) 우선.
                            race?.nameKo ?? snapshot.raceName ?? 'F1 라이브',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.title.copyWith(
                              color: AppColors.white,
                              height: 1.15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      snapshot.sessionTitleKo,
                      style: AppType.subhead.copyWith(
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 트랙 상태를 색 점 하나로 표시(GP명 앞). 색(GREEN/YELLOW/SC…)만으로 상태를
/// 알리고, 솔리드 코어 + 같은 색 반투명 헤일로로 '상태등'처럼 보이게 한다.
class _TrackStatusDot extends StatelessWidget {
  const _TrackStatusDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        shape: BoxShape.circle,
      ),
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}

/// 실시간 순위 헤더 우측의 현재 세션 진행 정보.
class _TimingMetricChip extends StatelessWidget {
  const _TimingMetricChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.controlSurface,
        borderRadius: AppRadius.smallBorder,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppType.caption.copyWith(
              color: AppColors.textMuted,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            value,
            style: AppType.body.copyWith(
              color: AppColors.white,
              fontWeight: FontWeight.w700,
              fontFeatures: AppType.tabular,
              letterSpacing: -0.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// '남은 시간' 로컬 티커 — 서버 값은 스냅샷 시점 기준이라 그대로 두면 멈춰
/// 보인다. 수신 시점부터 1초씩 로컬로 감산하고, 새 스냅샷이 오면 그 값으로
/// 재동기화한다. 시계 정지(레드 플래그 등, clockStopped) 중에는 멈춘다.
class _RemainingMetric extends StatefulWidget {
  const _RemainingMetric({
    required this.label,
    required this.remaining,
    required this.stopped,
    this.playbackOffset = Duration.zero,
  });

  final String label;
  final String remaining;
  final bool stopped;
  final Duration playbackOffset;

  @override
  State<_RemainingMetric> createState() => _RemainingMetricState();
}

class _RemainingMetricState extends State<_RemainingMetric> {
  Timer? _timer;
  int _baseSeconds = -1; // -1 = 파싱 불가(원본 그대로 표시)
  int _segmentCount = 2;
  DateTime _receivedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _sync();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant _RemainingMetric oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.remaining != widget.remaining ||
        oldWidget.stopped != widget.stopped ||
        oldWidget.playbackOffset != widget.playbackOffset) {
      _sync();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _sync() {
    _receivedAt = DateTime.now();
    final parts = widget.remaining
        .split(':')
        .map((part) => int.tryParse(part.trim()))
        .toList();
    if (parts.isEmpty || parts.any((value) => value == null)) {
      _baseSeconds = -1;
      return;
    }
    var seconds = 0;
    for (final part in parts) {
      seconds = seconds * 60 + part!;
    }
    _baseSeconds = seconds;
    _segmentCount = parts.length;
  }

  String _display() {
    if (_baseSeconds < 0) return widget.remaining;
    var seconds = _baseSeconds;
    if (!widget.stopped) {
      seconds -= widget.playbackOffset.inSeconds;
      seconds -= DateTime.now().difference(_receivedAt).inSeconds;
    }
    if (seconds < 0) seconds = 0;
    String pad(int value) => value.toString().padLeft(2, '0');
    final h = seconds ~/ 3600;
    final m = (seconds ~/ 60) % 60;
    final s = seconds % 60;
    return _segmentCount >= 3
        ? '${pad(h)}:${pad(m)}:${pad(s)}'
        : '${pad(h * 60 + m)}:${pad(s)}';
  }

  @override
  Widget build(BuildContext context) {
    return _TimingMetricChip(label: widget.label, value: _display());
  }
}

/// 트랙·날씨 지표 한 줄. 이전엔 색 타일 2x2(높이 ~150)였는데 세션 중에
/// 거의 변하지 않는 값이라 그만한 자리를 차지할 이유가 없었다(사용자 피드백
/// 2026-10). 네 칸을 한 줄에 고르게 놓고, 좁거나 큰 글씨면 칸 안에서 줄인다.
/// 의미색(대기/트랙/습도/바람)은 아이콘에만 남긴다.
class _WeatherMetrics extends StatelessWidget {
  const _WeatherMetrics({
    required this.airTemperature,
    required this.trackTemperature,
    required this.humidity,
    required this.windSpeed,
  });

  final String airTemperature;
  final String trackTemperature;
  final String humidity;
  final String windSpeed;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _WeatherMetric(
          label: '대기 온도',
          shortLabel: '대기',
          value: airTemperature,
          icon: Icons.thermostat_rounded,
          color: AppColors.weatherAir,
        ),
        _WeatherMetric(
          label: '트랙 온도',
          shortLabel: '트랙',
          value: trackTemperature,
          icon: Icons.route_rounded,
          color: AppColors.weatherTrack,
        ),
        _WeatherMetric(
          label: '습도',
          shortLabel: '습도',
          value: humidity,
          icon: Icons.water_drop_rounded,
          color: AppColors.weatherHumidity,
        ),
        _WeatherMetric(
          label: '바람',
          shortLabel: '바람',
          value: windSpeed,
          icon: Icons.air_rounded,
          color: AppColors.weatherWind,
        ),
      ],
    );
  }
}

class _WeatherMetric extends StatelessWidget {
  const _WeatherMetric({
    required this.label,
    required this.shortLabel,
    required this.value,
    required this.icon,
    required this.color,
  });

  /// 접근성 라벨과 테스트 키에 쓰는 전체 이름.
  final String label;
  final String shortLabel;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      key: ValueKey('weather-metric-$label'),
      child: Semantics(
        label: '$label $value',
        excludeSemantics: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
              Text(
                shortLabel,
                style: AppType.caption.copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(width: 4),
              Text(
                value,
                style: AppType.subhead.copyWith(
                  color: AppColors.white,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppType.tabular,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 라이브 보드 탭 — 랩타임 / 섹터 / 타이어 관점을 전환한다.
enum _BoardTab { lap, sector, tire }

int? _lapTimeMilliseconds(String? value) {
  if (value == null) return null;
  final parts = value.trim().split(':');
  if (parts.isEmpty || parts.length > 2) return null;

  final seconds = double.tryParse(parts.last);
  if (seconds == null) return null;
  final minutes = parts.length == 2 ? int.tryParse(parts.first) : 0;
  if (minutes == null) return null;
  return ((minutes * 60 + seconds) * 1000).round();
}

String? _driverBestLap(LiveDriverPosition driver, {required bool raceLike}) {
  return raceLike
      ? driver.bestLapTime
      : driver.displayTime ?? driver.bestLapTime;
}

int? _overallBestLapMilliseconds(
  Iterable<LiveDriverPosition> drivers, {
  required bool raceLike,
}) {
  int? fastest;
  for (final driver in drivers) {
    final value = _lapTimeMilliseconds(
      _driverBestLap(driver, raceLike: raceLike),
    );
    if (value != null && (fastest == null || value < fastest)) {
      fastest = value;
    }
  }
  return fastest;
}

int _driverStintLaps(LiveDriverPosition driver) => driver.stints.fold(
  0,
  (total, stint) => total + ((stint.laps ?? 0) > 0 ? stint.laps! : 0),
);

int _tireScaleLaps(Iterable<LiveDriverPosition> drivers) {
  var maximum = 1;
  for (final driver in drivers) {
    final total = _driverStintLaps(driver);
    if (total > maximum) maximum = total;
  }
  return maximum;
}

/// 타이밍 표가 따르는 시스템 글자 배율의 상한(근거는 [_TimingCardState.build]).
const double _timingBoardMaxTextScale = 1.3;

class _TimingCard extends StatefulWidget {
  const _TimingCard({required this.snapshot});

  final LiveSessionSnapshot snapshot;

  @override
  State<_TimingCard> createState() => _TimingCardState();
}

class _TimingCardState extends State<_TimingCard> {
  _BoardTab _tab = _BoardTab.lap;

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.snapshot;
    final drivers = snapshot.classification.isNotEmpty
        ? snapshot.classification
        : snapshot.topThree;
    // 22명 전부 펼치면 탭이 너무 길어진다 — Top 3만 상시, 나머지는 결과
    // 패널과 같은 접기/펼치기(ClassificationExpander)로 감춘다.
    final topThree = drivers.take(3).toList();
    final remaining = drivers.skip(3).toList();
    final raceLike = snapshot.isRaceOrSprint;
    final qualifyingPrefix = _qualifyingEliminationPrefix(snapshot);
    final overallBestLapMilliseconds = _overallBestLapMilliseconds(
      drivers,
      raceLike: raceLike,
    );
    final tireScaleLaps = _tireScaleLaps(drivers);
    final headerLabel = switch (_tab) {
      _BoardTab.lap => raceLike ? 'INTERVAL' : 'BEST LAP',
      _BoardTab.sector => 'SECTOR TIME',
      _BoardTab.tire => null,
    };
    // 타이밍 표는 한 행에 순위·TLA·랩타임 둘·갭이 들어가는 밀도 높은 데이터 UI 라
    // 시스템 글자 배율을 1.3 까지만 따른다(그 이상이면 한 행에 다 들어가지 않아
    // 숫자가 잘린다). 본문·설명 글은 제한하지 않는다 — 이 카드 안쪽만이다.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _timingBoardMaxTextScale,
      child: _buildCard(
        context,
        snapshot: snapshot,
        drivers: drivers,
        topThree: topThree,
        remaining: remaining,
        raceLike: raceLike,
        qualifyingPrefix: qualifyingPrefix,
        overallBestLapMilliseconds: overallBestLapMilliseconds,
        tireScaleLaps: tireScaleLaps,
        headerLabel: headerLabel,
      ),
    );
  }

  Widget _buildCard(
    BuildContext context, {
    required LiveSessionSnapshot snapshot,
    required List<LiveDriverPosition> drivers,
    required List<LiveDriverPosition> topThree,
    required List<LiveDriverPosition> remaining,
    required bool raceLike,
    required String? qualifyingPrefix,
    required int? overallBestLapMilliseconds,
    required int tireScaleLaps,
    required String? headerLabel,
  }) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            // 한 줄 구성: '실시간 순위' 바로 오른쪽에 세션/남은시간 칩을 붙이고,
            // BEST LAP(INTERVAL) 컬럼 라벨은 오른쪽 끝(시간 컬럼 위)으로 민다.
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  '실시간 순위',
                  style: AppType.headline.copyWith(color: AppColors.white),
                ),
                const SizedBox(width: 10),
                // 칩이 남는 폭을 쓰고, 큰 글씨에서 모자라면 칩만 줄어든다(예전엔
                // 칩 + Spacer 라 1.5배에서 'INTERVAL' 이 카드 밖으로 넘쳤다).
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: _TimingSessionMetric(snapshot: snapshot),
                  ),
                ),
                const SizedBox(width: 8),
                if (headerLabel != null)
                  Text(
                    headerLabel,
                    style: AppType.caption.copyWith(
                      color: AppColors.faint,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: _BoardTabs(
              tab: _tab,
              onChanged: (tab) => setState(() => _tab = tab),
            ),
          ),
          if (drivers.isEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(16, 6, 16, 18),
              child: Text(
                '타이밍 데이터 수신 대기 중',
                style: AppType.subhead.copyWith(color: AppColors.textMuted),
              ),
            )
          else if (_tab == _BoardTab.tire) ...[
            for (final driver in drivers)
              _DriverRow(
                driver: driver,
                raceLike: raceLike,
                tab: _tab,
                overallBestLapMilliseconds: overallBestLapMilliseconds,
                tireScaleLaps: tireScaleLaps,
                qualifyingPrefix: qualifyingPrefix,
              ),
          ] else ...[
            for (final driver in topThree)
              _DriverRow(
                driver: driver,
                raceLike: raceLike,
                tab: _tab,
                overallBestLapMilliseconds: overallBestLapMilliseconds,
                tireScaleLaps: tireScaleLaps,
                qualifyingPrefix: qualifyingPrefix,
              ),
            if (remaining.isNotEmpty)
              ClassificationExpander(
                accent: AppColors.nameMuted,
                startPosition: remaining.first.position,
                endPosition: remaining.last.position,
                count: remaining.length,
                collapsedCountLabel: '+ ${remaining.length} DRIVERS',
                rows: [
                  for (final driver in remaining)
                    _DriverRow(
                      driver: driver,
                      raceLike: raceLike,
                      tab: _tab,
                      overallBestLapMilliseconds: overallBestLapMilliseconds,
                      tireScaleLaps: tireScaleLaps,
                      qualifyingPrefix: qualifyingPrefix,
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

class _TimingSessionMetric extends StatelessWidget {
  const _TimingSessionMetric({required this.snapshot});

  final LiveSessionSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    if (snapshot.showLap) {
      return _TimingMetricChip(
        label: 'LAP',
        value: '${snapshot.currentLap} / ${snapshot.totalLaps}',
      );
    }
    if (snapshot.showRemainingTime) {
      return _RemainingMetric(
        label: _sessionAbbreviation(snapshot),
        remaining: snapshot.remainingTime!,
        stopped: snapshot.clockStopped || snapshot.isEnded,
        playbackOffset: snapshot.playbackOffsetAt(DateTime.now()),
      );
    }
    return const SizedBox.shrink();
  }
}

String _sessionAbbreviation(LiveSessionSnapshot snapshot) {
  final qualifying = snapshot.qualifyingSegment;
  if (qualifying != null) return qualifying;

  final text = '${snapshot.sessionType ?? ''} ${snapshot.sessionName ?? ''}'
      .toLowerCase();
  if (text.contains('practice') || text.contains('프랙티스')) {
    final part = RegExp(r'[123]').firstMatch(text)?.group(0);
    return part == null ? 'FP' : 'FP$part';
  }
  if (text.contains('qualifying') ||
      text.contains('qualy') ||
      text.contains('shootout') ||
      text.contains('퀄리')) {
    final sprint =
        text.contains('sprint') ||
        text.contains('shootout') ||
        text.contains('스프린트');
    return sprint ? 'SQ' : 'Q';
  }
  return 'TIME';
}

/// LAP | SECTOR | TIRE 세그먼트 탭.
class _BoardTabs extends StatelessWidget {
  const _BoardTabs({required this.tab, required this.onChanged});

  final _BoardTab tab;
  final ValueChanged<_BoardTab> onChanged;

  static const Map<_BoardTab, String> _labels = {
    _BoardTab.lap: 'LAP',
    _BoardTab.sector: 'SECTOR',
    _BoardTab.tire: 'TIRE',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.controlSurface,
        borderRadius: AppRadius.mediumBorder,
      ),
      child: Row(
        children: [
          for (final value in _BoardTab.values)
            Expanded(
              child: Material(
                color: value == tab
                    ? AppColors.resultChipSurface
                    : Colors.transparent,
                borderRadius: AppRadius.smallBorder,
                child: InkWell(
                  borderRadius: AppRadius.smallBorder,
                  onTap: () => onChanged(value),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Center(
                      child: Text(
                        _labels[value]!,
                        style: AppType.caption.copyWith(
                          letterSpacing: 0.8,
                          fontWeight: FontWeight.w700,
                          color: value == tab
                              ? AppColors.white
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DriverRow extends StatelessWidget {
  const _DriverRow({
    required this.driver,
    required this.raceLike,
    required this.tab,
    required this.overallBestLapMilliseconds,
    required this.tireScaleLaps,
    required this.qualifyingPrefix,
  });

  final LiveDriverPosition driver;
  final bool raceLike;
  final _BoardTab tab;
  final int? overallBestLapMilliseconds;
  final int tireScaleLaps;
  final String? qualifyingPrefix;

  static final TextStyle _tinyLabelStyle = AppType.caption.copyWith(
    color: AppColors.faint,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.5,
  );

  /// 최고기록 플래그 → 색: 'ob' 퍼플(전체) / 'pb' 그린(개인) / 기본.
  static Color _flagColor(String? flag, {Color? fallback}) {
    if (flag == 'ob') return AppColors.timingPurple;
    if (flag == 'pb') return AppColors.greenSoft;
    return fallback ?? AppColors.slate300;
  }

  /// 섹터 상세 — 서버가 구버전이면 sector1~3 값으로 폴백.
  List<LiveSectorDetail> get _sectors {
    final details = driver.sectorDetails;
    if (details.any((s) => s.value != null || s.segments.isNotEmpty)) {
      return details;
    }
    return [
      LiveSectorDetail(value: driver.sector1),
      LiveSectorDetail(value: driver.sector2),
      LiveSectorDetail(value: driver.sector3),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (tab == _BoardTab.tire) return _tireRow(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.rowBorder)),
      ),
      child: Row(
        children: [
          SizedBox(
            // 순위·TLA 칸은 글자 크기를 따라 넓힌다('NOR' 이 'NO/R' 로 꺾였다).
            width: AppType.scaledWidth(context, 25),
            child: Text(
              '${driver.position}',
              maxLines: 1,
              softWrap: false,
              style: AppType.body.copyWith(
                color: AppColors.slate300,
                fontWeight: FontWeight.w700,
                fontFeatures: AppType.tabular,
              ),
            ),
          ),
          Container(
            width: 3,
            height: 32,
            decoration: BoxDecoration(
              color: liveDriverAccent(driver.code),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: AppType.scaledWidth(context, 44),
            child: Text(
              driver.code,
              maxLines: 1,
              softWrap: false,
              style: AppType.body.copyWith(
                color: AppColors.white,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ),
          Expanded(child: _content()),
          const SizedBox(width: 8),
          _trailing(),
        ],
      ),
    );
  }

  Widget _content() {
    return switch (tab) {
      // 12pt 로 올린 라벨이 좁은 폭·큰 글씨에서 넘치지 않게 칸 안에서 줄인다.
      _BoardTab.lap => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: _lapContent(),
      ),
      _BoardTab.sector => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: _sectorContent(),
      ),
      _BoardTab.tire => const SizedBox.shrink(),
    };
  }

  /// LAP 탭은 랩 기록만 보인다. 섹터 값은 SECTOR 탭에만 두어 중복을 없앤다.
  Widget _lapContent() {
    final best = _driverBestLap(driver, raceLike: raceLike);
    final bestMilliseconds = _lapTimeMilliseconds(best);
    final bestColor = best == null
        ? AppColors.slate300
        : driver.bestLapIsOverall ||
              (bestMilliseconds != null &&
                  bestMilliseconds == overallBestLapMilliseconds)
        ? AppColors.timingPurple
        : AppColors.slate300;
    final lastColor = _lastLapColor(
      bestMilliseconds: bestMilliseconds,
      lastMilliseconds: _lapTimeMilliseconds(driver.lastLapTime),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (raceLike) ...[
              _lapCluster('LAST', driver.lastLapTime, lastColor),
              const SizedBox(width: 14),
              _lapCluster('BEST', best, bestColor),
            ] else ...[
              _lapCluster('BEST', best, bestColor),
              const SizedBox(width: 14),
              _lapCluster('LAST', driver.lastLapTime, lastColor),
            ],
          ],
        ),
      ],
    );
  }

  Color _lastLapColor({
    required int? bestMilliseconds,
    required int? lastMilliseconds,
  }) {
    if (driver.lastLapFlag == 'ob') return AppColors.timingPurple;
    if (driver.lastLapFlag == 'pb') return AppColors.greenSoft;
    if (lastMilliseconds == null || bestMilliseconds == null) {
      return AppColors.slate300;
    }
    if (lastMilliseconds == overallBestLapMilliseconds) {
      return AppColors.timingPurple;
    }
    return lastMilliseconds <= bestMilliseconds
        ? AppColors.greenSoft
        : AppColors.flagYellow;
  }

  Widget _lapCluster(String label, String? value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _tinyLabelStyle),
        const SizedBox(height: 1),
        Text(
          value ?? '—',
          style: AppType.caption.copyWith(
            color: value == null ? AppColors.faint : color,
            fontWeight: FontWeight.w700,
            fontFeatures: AppType.tabular,
          ),
        ),
      ],
    );
  }

  /// SECTOR 탭: 현재 섹터와 수신된 미니섹터만 표시한다.
  Widget _sectorContent() {
    final sectors = _sectors;
    return Row(
      children: [
        for (var i = 0; i < sectors.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('S${i + 1} ', style: _tinyLabelStyle),
                  Text(
                    sectors[i].value ?? '—',
                    style: AppType.caption.copyWith(
                      color: sectors[i].value == null
                          ? AppColors.faint
                          : _flagColor(sectors[i].flag),
                      fontWeight: FontWeight.w700,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                ],
              ),
              if (sectors[i].segments.isNotEmpty) ...[
                const SizedBox(height: 2),
                _MiniSectorBar(segments: sectors[i].segments),
              ],
            ],
          ),
        ],
      ],
    );
  }

  /// TIRE 탭: 드라이버별 실제 주행 랩을 공통 축에 그린 스틴트 타임라인.
  Widget _tireRow(BuildContext context) {
    final stints = driver.stints
        .where((stint) => (stint.laps ?? 0) > 0)
        .toList();
    final pitStops =
        driver.pitStops ?? (stints.isEmpty ? 0 : stints.length - 1);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.rowBorder)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: AppType.scaledWidth(context, 18),
            child: Text(
              '${driver.position}',
              maxLines: 1,
              softWrap: false,
              style: AppType.subhead.copyWith(
                color: AppColors.nameMuted,
                fontWeight: FontWeight.w700,
                fontFeatures: AppType.tabular,
              ),
            ),
          ),
          Container(
            width: 3,
            height: 27,
            decoration: BoxDecoration(
              color: liveDriverAccent(driver.code),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 7),
          SizedBox(
            width: AppType.scaledWidth(context, 38),
            child: Text(
              driver.code,
              maxLines: 1,
              softWrap: false,
              style: AppType.subhead.copyWith(
                color: AppColors.white,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ),
          if (driver.compound != null)
            _TyreBadge(compound: driver.compound!)
          else
            const SizedBox(width: 20, height: 20),
          const SizedBox(width: 6),
          SizedBox(
            width: AppType.scaledWidth(context, 42),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${pitStops}PIT', style: _tireMetaStyle),
                Text(
                  driver.tyreAge == null ? '—LAP' : '${driver.tyreAge}LAP',
                  style: _tireMetaStyle,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _StintTimeline(
              driverCode: driver.code,
              stints: stints,
              scaleLaps: tireScaleLaps,
            ),
          ),
        ],
      ),
    );
  }

  static final TextStyle _tireMetaStyle = AppType.caption.copyWith(
    color: AppColors.slate300,
    height: 1.15,
    fontWeight: FontWeight.w600,
    fontFeatures: AppType.tabular,
  );

  Widget _trailing() {
    // 퀄리파잉 탈락 구간이 확정되면 PIT 대신 Q1/Q2(SQ1/SQ2)를 표시한다.
    // 그 외 PIT/OUT 상태, LAP 탭 레이스의 INTERVAL 순으로 표시한다.
    final eliminatedIn = driver.qualifyingEliminatedIn;
    final eliminationLabel =
        qualifyingPrefix != null &&
            eliminatedIn != null &&
            eliminatedIn >= 1 &&
            eliminatedIn <= 2
        ? '$qualifyingPrefix$eliminatedIn'
        : null;
    final String text;
    if (eliminationLabel != null) {
      text = eliminationLabel;
    } else if (driver.retired) {
      text = 'OUT';
    } else if (driver.inPit) {
      text = 'PIT';
    } else if (tab == _BoardTab.lap && raceLike) {
      text = driver.gap(raceLike: true);
    } else {
      return const SizedBox.shrink();
    }
    return Text(
      text,
      style: AppType.subhead.copyWith(
        color: eliminationLabel != null || driver.inPit || driver.retired
            ? AppColors.redSoft
            : AppColors.slate300,
        fontWeight: FontWeight.w700,
        fontFeatures: AppType.tabular,
      ),
    );
  }
}

String? _qualifyingEliminationPrefix(LiveSessionSnapshot snapshot) {
  final text = '${snapshot.sessionType ?? ''} ${snapshot.sessionName ?? ''}'
      .toLowerCase();
  final qualifying =
      text.contains('qualifying') ||
      text.contains('qualy') ||
      text.contains('shootout') ||
      text.contains('퀄리');
  if (!qualifying) return null;

  final sprint =
      text.contains('sprint') ||
      text.contains('shootout') ||
      text.contains('스프린트');
  return sprint ? 'SQ' : 'Q';
}

/// 미니섹터 상태 코드 → 색 점 바.
/// 2048 완주(옐로) / 2049 개인최고(그린) / 2051 전체최고(퍼플) / 2064 핏(블루).
class _MiniSectorBar extends StatelessWidget {
  const _MiniSectorBar({required this.segments});

  final List<int> segments;

  static Color _segmentColor(int code) {
    switch (code) {
      case 2051:
        return AppColors.timingPurple;
      case 2049:
        return AppColors.greenSoft;
      case 2064:
        return AppColors.blueSoft;
      case 2048:
        return AppColors.flagYellow;
      default:
        return AppColors.dotInactive; // 미주행 구간
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final code in segments)
          Container(
            width: 3.5,
            height: 6,
            margin: const EdgeInsets.only(right: 1.5),
            decoration: BoxDecoration(
              color: _segmentColor(code),
              borderRadius: BorderRadius.circular(1),
            ),
          ),
      ],
    );
  }
}

/// 스틴트 히스토리 바 — 컴파운드 색 구간을 사용 랩 수 비율로 나눈다.
class _StintTimeline extends StatelessWidget {
  const _StintTimeline({
    required this.driverCode,
    required this.stints,
    required this.scaleLaps,
  });

  final String driverCode;
  final List<LiveStint> stints;
  final int scaleLaps;

  static const double _labelWidth = 24;
  static const double _minimumLabelGap = 27;

  @override
  Widget build(BuildContext context) {
    if (stints.isEmpty) {
      return SizedBox(
        height: 30,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '타이어 데이터 대기',
            style: AppType.caption.copyWith(color: AppColors.faint),
          ),
        ),
      );
    }

    final boundaries = <int>[0];
    for (final stint in stints) {
      boundaries.add(boundaries.last + (stint.laps ?? 0));
    }

    return SizedBox(
      key: ValueKey('tire-timeline-$driverCode'),
      height: 30,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          if (!width.isFinite || width <= 0) return const SizedBox.shrink();
          final scale = scaleLaps <= 0 ? 1 : scaleLaps;
          final labelIndexes = _visibleLabelIndexes(boundaries, width, scale);

          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (final index in labelIndexes)
                Positioned(
                  left: _labelLeft(boundaries[index], width, scale),
                  top: 0,
                  width: _labelWidth,
                  child: Text(
                    '${boundaries[index]}',
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: AppType.caption.copyWith(
                      color: AppColors.slate300,
                      height: 1,
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
                ),
              for (var i = 0; i < stints.length; i++)
                Positioned(
                  key: ValueKey('tire-stint-$driverCode-$i'),
                  left: boundaries[i] / scale * width,
                  top: 17,
                  width: (stints[i].laps ?? 0) / scale * width,
                  height: 8,
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: i == stints.length - 1 ? 0 : 2,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: _compoundColor(stints[i].compound ?? ''),
                        borderRadius: BorderRadius.horizontal(
                          left: i == 0 ? const Radius.circular(4) : Radius.zero,
                          right: i == stints.length - 1
                              ? const Radius.circular(4)
                              : Radius.zero,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  List<int> _visibleLabelIndexes(
    List<int> boundaries,
    double width,
    int scale,
  ) {
    final selected = <int>[0];
    for (var index = 1; index < boundaries.length; index++) {
      final x = boundaries[index] / scale * width;
      final last = index == boundaries.length - 1;
      if (last) {
        while (selected.length > 1 &&
            x - boundaries[selected.last] / scale * width < _minimumLabelGap) {
          selected.removeLast();
        }
        selected.add(index);
      } else if (x - boundaries[selected.last] / scale * width >=
          _minimumLabelGap) {
        selected.add(index);
      }
    }
    return selected;
  }

  double _labelLeft(int lap, double width, int scale) {
    final centered = lap / scale * width - _labelWidth / 2;
    return centered.clamp(0, width - _labelWidth);
  }
}

/// 타이어 컴파운드 배지 — 컴파운드 색 링 + 약어(S/M/H/I/W).
class _TyreBadge extends StatelessWidget {
  const _TyreBadge({required this.compound});

  final String compound;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: _compoundColor(compound), width: 2),
      ),
      child: Text(
        _compoundShort(compound),
        style: AppType.caption.copyWith(
          color: AppColors.white,
          height: 1,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// 컴파운드 표준 의미색(소프트 레드 · 미디엄 옐로 · 하드 화이트 계열 ·
/// 인터미디엇 그린 · 웻 블루). 노란색 금지 규칙의 예외 — 깃발처럼 F1
/// 도메인 의미색이라 다른 색으로 바꾸면 오히려 오독된다.
Color _compoundColor(String value) => switch (value.trim().toUpperCase()) {
  // 테마 액센트(red)가 아니라 고정 의미색 — FMK(옐로 액센트) 테마에서도
  // 소프트는 레드로 보여야 미디엄과 구분된다.
  'SOFT' => AppColors.tyreSoft,
  'MEDIUM' => AppColors.flagYellow,
  'HARD' => AppColors.slate300,
  'INTERMEDIATE' => AppColors.greenSoft,
  'WET' => AppColors.blueSoft,
  _ => AppColors.textMuted,
};

/// 라이브 중 트랙·날씨. 제목 없이 한 줄짜리 얇은 카드로, 세션 헤더 바로
/// 아래(상황 정보 자리)에 둔다.
class _WeatherCard extends StatelessWidget {
  const _WeatherCard({required this.weather});

  final LiveWeather weather;

  @override
  Widget build(BuildContext context) {
    String number(double? value, String suffix) =>
        value == null ? '—' : '${value.toStringAsFixed(1)}$suffix';
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: _WeatherMetrics(
              airTemperature: number(weather.airTemperature, '°'),
              trackTemperature: number(weather.trackTemperature, '°'),
              humidity: number(weather.humidity, '%'),
              windSpeed: number(weather.windSpeed, 'm/s'),
            ),
          ),
          if (weather.rainfall == true) ...[
            const SizedBox(width: 8),
            _StatusPill(label: '강수 감지', color: AppColors.blueSoft),
          ],
        ],
      ),
    );
  }
}

class _RaceControlCard extends StatefulWidget {
  const _RaceControlCard({required this.messages});

  final List<LiveRaceControlMessage> messages;

  @override
  State<_RaceControlCard> createState() => _RaceControlCardState();
}

class _RaceControlCardState extends State<_RaceControlCard> {
  final ScrollController _controller = ScrollController();

  /// 한국어 번역 대신 FIA 원문을 보여 줄지. 용어를 원문으로 익힌 팬도 있어서
  /// 카드 단위로 바로 바꿀 수 있게 한다(화면을 나가면 기본값 번역으로 돌아감).
  bool _showOriginal = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.messages;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '레이스 컨트롤',
                  style: AppType.headline.copyWith(color: AppColors.white),
                ),
              ),
              if (messages.isNotEmpty)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _showOriginal = !_showOriginal),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: Text(
                      _showOriginal ? '번역 보기' : '원문 보기',
                      style: AppType.caption.copyWith(
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (messages.isEmpty)
            Text(
              '새로운 레이스 컨트롤 메시지가 없습니다.',
              style: AppType.subhead.copyWith(color: AppColors.textMuted),
            )
          else
            // 접기/펴기 없이 전체 메시지를 최신 3개 정도 높이의 스크롤 영역에
            // 담아 스크롤로 확인한다(메시지가 적으면 그만큼만 차지).
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 186),
              child: Scrollbar(
                controller: _controller,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _controller,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final message in messages)
                        _ControlMessage(
                          message: message,
                          showOriginal: _showOriginal,
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ControlMessage extends StatelessWidget {
  const _ControlMessage({required this.message, required this.showOriginal});

  final LiveRaceControlMessage message;
  final bool showOriginal;

  @override
  Widget build(BuildContext context) {
    final local = message.timestamp?.toLocal();
    final time = local == null
        ? null
        : '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.rowBorder)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 카테고리별 아이콘(정보/플래그/세이프티카) + 심각도 색으로 가독성↑.
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              _messageIcon(message),
              size: 18,
              color: _messageColor(message),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  // 번역 규칙에 없는 문형은 null → 원문 그대로.
                  showOriginal
                      ? message.message
                      : translateRaceControlMessage(message.message) ??
                            message.message,
                  style: AppType.caption.copyWith(
                    color: AppColors.slate300,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (time != null || message.category != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    [?time, ?message.category].join(' · '),
                    style: AppType.caption.copyWith(
                      color: AppColors.faint,
                      fontFeatures: AppType.tabular,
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

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: AppType.caption.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

String _compoundShort(String value) {
  switch (value.trim().toUpperCase()) {
    case 'SOFT':
      return 'S';
    case 'MEDIUM':
      return 'M';
    case 'HARD':
      return 'H';
    case 'INTERMEDIATE':
      return 'I';
    case 'WET':
      return 'W';
    default:
      return value.toUpperCase();
  }
}

String _trackStatusLabel(String? value) {
  switch (value?.trim().toUpperCase()) {
    case '1':
    case 'ALL_CLEAR':
    case 'GREEN':
      return 'GREEN';
    case '2':
    case 'YELLOW':
      return 'YELLOW';
    case '4':
    case 'SC':
    case 'SAFETY_CAR':
      return 'SAFETY CAR';
    case '5':
    case 'RED':
      return 'RED FLAG';
    case '6':
    case 'VSC':
      return 'VSC';
    case '7':
    case 'VSC_ENDING':
      return 'VSC ENDING';
    default:
      return value ?? '—';
  }
}

Color _trackStatusColor(String? value) {
  final label = _trackStatusLabel(value);
  if (label.contains('RED')) return AppColors.redSoft;
  if (label.contains('YELLOW') ||
      label.contains('SC') ||
      label.contains('VSC')) {
    return AppColors.flagYellow;
  }
  if (label == 'GREEN') return AppColors.greenSoft;
  return AppColors.white;
}

/// 레이스 컨트롤 메시지 카테고리 아이콘. 세이프티카/VSC → 자동차, 플래그
/// 계열 → 깃발(체커기는 스포츠 스코어), 그 외 → 정보. 색은 [_messageColor].
IconData _messageIcon(LiveRaceControlMessage message) {
  final text =
      '${message.flag ?? ''} ${message.category ?? ''} ${message.message}'
          .toUpperCase();
  if (text.contains('SAFETY CAR') ||
      text.contains('VSC') ||
      text.contains('VIRTUAL SAFETY')) {
    return Icons.directions_car_filled;
  }
  final isFlag =
      (message.category ?? '').toUpperCase().contains('FLAG') ||
      message.flag != null ||
      text.contains('FLAG');
  if (isFlag) {
    if (text.contains('CHEQUERED') || text.contains('CHECKERED')) {
      return Icons.sports_score;
    }
    return Icons.flag;
  }
  return Icons.info_outline;
}

Color _messageColor(LiveRaceControlMessage message) {
  final text =
      '${message.flag ?? ''} ${message.category ?? ''} ${message.message}'
          .toUpperCase();
  // FIA 적기 의미색 — 테마 액센트와 무관하게 항상 레드.
  if (text.contains('RED')) return AppColors.flagRed;
  if (text.contains('YELLOW') ||
      text.contains('SAFETY CAR') ||
      text.contains('VSC')) {
    return AppColors.flagYellow;
  }
  if (text.contains('GREEN')) return AppColors.greenSoft;
  return AppColors.blueSoft;
}

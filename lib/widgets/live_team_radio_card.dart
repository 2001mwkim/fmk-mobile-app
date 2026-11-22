import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../data/drivers.dart';
import '../models/live_session.dart';
import '../theme/app_colors.dart';
import 'app_card.dart';

/// 지금 무전을 재생 중인 차량 번호. 트랙맵이 이 값을 보고 해당 차량을
/// 강조한다(카드끼리 상태를 넘기려고 둔 전역 신호 — 라이브 센터 한 화면 안에서만 쓴다).
final ValueNotifier<String?> liveTalkingRacingNumber = ValueNotifier<String?>(
  null,
);

/// 라이브 센터 팀 라디오(2026-10).
///
/// 목록은 live.json `teamRadio`(최신순 20건)이고, 재생 버튼을 누를 때만
/// F1 정적 서버의 mp3 를 직접 스트리밍한다(한 건 100~700KB, 우리 서버 비용 0).
/// 플레이어는 첫 재생 때 만든다 — 목록만 보는 사용자는 오디오 세션을 잡지 않는다.
///
/// 자막 UI 원칙(2026-11 결정):
/// - 자막은 **조작 없이 전부 보인다** — 재생하지 않고 대화를 읽는 것이 이 카드의
///   장점이다. 긴 무전(6줄 초과)만 4줄로 접고 '더 보기'를 둔다.
/// - 재생과 자막 노출은 서로 독립이다(재생해도 펼쳐지거나 접히지 않는다).
///   재생 진행은 정지 버튼을 감싼 링으로 보여 준다.
/// - 지난 무전을 읽는 중에 새 무전이 와도 목록이 밀리지 않는다 — 맨 위를 보고
///   있을 때만 바로 끼워 넣고, 아니면 '새 팀 라디오 N건' 버튼으로 알린다.
class LiveTeamRadioCard extends StatefulWidget {
  const LiveTeamRadioCard({
    super.key,
    required this.radios,
    required this.drivers,
    this.clock,
    this.emptyMessage = '아직 들어온 무전이 없어요',
  });

  /// 무전이 없을 때 안내(카드는 평소에도 뜬다 — 사용자 요청 2026-10).
  final String emptyMessage;

  final List<LiveTeamRadio> radios;
  final List<LiveDriverPosition> drivers;
  final DateTime Function()? clock;

  @override
  State<LiveTeamRadioCard> createState() => _LiveTeamRadioCardState();
}

class _LiveTeamRadioCardState extends State<LiveTeamRadioCard>
    with WidgetsBindingObserver {
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _stateSub;
  String? _playingUrl;
  String? _loadingUrl;

  /// 자막을 번역 대신 영어 원문으로 볼지(레이스 컨트롤 카드의 '원문 보기'와 같은 방식).
  bool _showOriginal = false;

  final ScrollController _scroll = ScrollController();

  /// 이미 본 적 있는 무전 — 새로 들어온 무전을 가려내는 기준.
  final Set<String> _knownUrls = {};

  /// 사용자가 아래쪽을 읽는 동안 들어와 아직 목록에 끼워 넣지 않은 무전.
  final Set<String> _pendingUrls = {};

  /// '더 보기'로 펼친 긴 무전.
  final Set<String> _expandedUrls = {};

  /// 이 값보다 아래로 스크롤해 있으면 "지난 무전을 읽는 중"으로 본다.
  static const double _atTopThreshold = 24;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _knownUrls.addAll(widget.radios.map((r) => r.url));
    _scroll.addListener(_releasePendingAtTop);
  }

  @override
  void didUpdateWidget(covariant LiveTeamRadioCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final readingOlder = _scroll.hasClients && _scroll.offset > _atTopThreshold;
    final current = <String>{};
    for (final radio in widget.radios) {
      current.add(radio.url);
      if (_knownUrls.add(radio.url) && readingOlder) {
        _pendingUrls.add(radio.url);
      }
    }
    // 목록에서 빠진 무전(20건 밖으로 밀림·세션 전환)은 상태에서도 지운다.
    _pendingUrls.retainAll(current);
    _expandedUrls.retainAll(current);
  }

  /// 사용자가 직접 맨 위로 올라오면 보류해 둔 새 무전을 바로 보여 준다.
  void _releasePendingAtTop() {
    if (_pendingUrls.isEmpty || _scroll.offset > _atTopThreshold) return;
    setState(_pendingUrls.clear);
  }

  void _showPending() {
    setState(_pendingUrls.clear);
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  /// 앱이 백그라운드로 가면 무전을 멈춘다.
  ///
  /// 앱에 백그라운드 오디오 모드가 없어 iOS 는 어차피 소리를 끊는다. 문제는
  /// 전화·다른 앱 소리로 재생이 '중단'된 상태에서 백그라운드로 가는 경우다 —
  /// just_audio 가 중단 종료 때 await 없이 play() 를 다시 부르고, iOS 가
  /// 백그라운드 세션 활성화를 거부해(561015905 '!pla') 잡히지 않은 예외가 된다
  /// (Sentry, 0.2.3+55 iOS 26.6.1). stop() 이 그 자동 재개 플래그를 지운다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.hidden &&
        state != AppLifecycleState.paused) {
      return;
    }
    if (_playingUrl != null || _loadingUrl != null) _stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _stateSub?.cancel();
    _player?.dispose();
    if (_playingUrl != null) liveTalkingRacingNumber.value = null;
    super.dispose();
  }

  Future<void> _toggle(LiveTeamRadio radio) async {
    if (_playingUrl == radio.url) {
      await _stop();
      return;
    }
    final player = _player ??= AudioPlayer();
    _stateSub ??= player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) _stop();
    });
    setState(() {
      _loadingUrl = radio.url;
      _playingUrl = null;
    });
    try {
      await player.setUrl(radio.url);
      if (!mounted) return;
      // 로딩 중에 앱을 나갔으면 재생하지 않는다(백그라운드 play 는 위와 같이 실패).
      if (_loadingUrl != radio.url) return;
      setState(() {
        _loadingUrl = null;
        _playingUrl = radio.url;
      });
      liveTalkingRacingNumber.value = radio.racingNumber;
      await player.play();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingUrl = null;
        _playingUrl = null;
      });
      liveTalkingRacingNumber.value = null;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('무전을 재생하지 못했어요. 잠시 후 다시 시도해 주세요.')),
      );
    }
  }

  Future<void> _stop() async {
    await _player?.stop();
    if (!mounted) return;
    setState(() {
      _playingUrl = null;
      _loadingUrl = null;
    });
    liveTalkingRacingNumber.value = null;
  }

  @override
  Widget build(BuildContext context) {
    final byNumber = {
      for (final d in widget.drivers)
        if (d.racingNumber != null) d.racingNumber!: d,
    };
    final now = (widget.clock ?? DateTime.now)();
    final radios = [
      for (final r in widget.radios)
        if (!_pendingUrls.contains(r.url)) r,
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '팀 라디오',
                  style: TextStyle(
                    color: AppColors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (widget.radios.any((r) => r.lines?.isNotEmpty ?? false))
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _showOriginal = !_showOriginal),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      _showOriginal ? '번역 보기' : '원문 보기',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              // 빈 상태에선 '0건' 대신 아래 안내 문구만 둔다.
              if (widget.radios.isNotEmpty)
                Text(
                  '${widget.radios.length}건',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_pendingUrls.isNotEmpty) ...[
            Center(
              child: Semantics(
                button: true,
                child: Material(
                  color: AppColors.red,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: _showPending,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.arrow_upward_rounded,
                            size: 13,
                            color: AppColors.onAccent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '새 팀 라디오 ${_pendingUrls.length}건',
                            style: TextStyle(
                              color: AppColors.onAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (widget.radios.isEmpty)
            Text(
              widget.emptyMessage,
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            )
          else
            ConstrainedBox(
              // 레이스 컨트롤 카드처럼 고정 높이 안에서 스크롤 — 20건이 화면을 밀지 않게.
              // 자막이 붙으면 행이 길어져 높이를 넉넉히 준다.
              constraints: const BoxConstraints(maxHeight: 360),
              child: ListView.separated(
                controller: _scroll,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: radios.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final radio = radios[index];
                  final playing = _playingUrl == radio.url;
                  return _RadioRow(
                    key: ValueKey(radio.url),
                    radio: radio,
                    driver: byNumber[radio.racingNumber],
                    now: now,
                    playing: playing,
                    loading: _loadingUrl == radio.url,
                    player: playing ? _player : null,
                    showOriginal: _showOriginal,
                    expanded: _expandedUrls.contains(radio.url),
                    onToggleExpanded: () => setState(() {
                      if (!_expandedUrls.remove(radio.url)) {
                        _expandedUrls.add(radio.url);
                      }
                    }),
                    onTap: () => _toggle(radio),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// 화자 라벨 — 드라이버/엔지니어를 색 대신 글자로 구분한다(색맹·작은 화면 대비).
String _speakerLabel(LiveTeamRadioSpeaker speaker) => switch (speaker) {
  LiveTeamRadioSpeaker.driver => '드라이버',
  LiveTeamRadioSpeaker.engineer => '엔지니어',
  LiveTeamRadioSpeaker.unknown => '',
};

class _RadioRow extends StatelessWidget {
  const _RadioRow({
    super.key,
    required this.radio,
    required this.driver,
    required this.now,
    required this.playing,
    required this.loading,
    required this.player,
    required this.showOriginal,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onTap,
  });

  final bool showOriginal;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final LiveTeamRadio radio;
  final LiveDriverPosition? driver;
  final DateTime now;
  final bool playing;
  final bool loading;

  /// 재생 중일 때만 넘어온다 — 진행 막대의 위치 스트림 출처.
  final AudioPlayer? player;
  final VoidCallback onTap;

  /// 자막 영역. 준비 전이면 방금 들어온 무전에만 '자막 준비 중'을 보여 준다 —
  /// 받아쓰기·번역에 보통 10~30초가 걸리고, 그보다 오래 비어 있으면 자막이 없는
  /// 무전(구버전 서버·실패)이라 안내를 계속 띄우지 않는다.
  Widget? _subtitle(Duration age) {
    final lines = radio.lines;
    if (lines == null) {
      if (age.inSeconds >= 90) return null;
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          '자막 준비 중…',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      );
    }
    if (lines.isEmpty) return null;
    return _Subtitles(
      lines: lines,
      showOriginal: showOriginal,
      expanded: expanded,
      onToggleExpanded: onToggleExpanded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final code = driver?.code ?? '#${radio.racingNumber}';
    final name = driver == null
        ? ''
        : driverNameKo(driver!.code, driver!.displayName);
    final accent = driver == null
        ? AppColors.muted
        : liveDriverAccent(driver!.code);
    final kst = radio.utc.toUtc().add(const Duration(hours: 9));
    final clock =
        '${kst.hour.toString().padLeft(2, '0')}:${kst.minute.toString().padLeft(2, '0')}';
    final age = now.difference(radio.utc);
    final fresh = age.inSeconds < 60;
    final ago = age.inSeconds < 60
        ? '방금'
        : age.inMinutes < 60
        ? '${age.inMinutes}분 전'
        : '${age.inHours}시간 전';
    final subtitle = _subtitle(age);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.resultRowSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      // 팀 컬러 띠는 왼쪽 테두리로 그린다. 예전엔 IntrinsicHeight 로 띠를 행 높이에
      // 맞췄는데, 자막 줄 수를 재는 LayoutBuilder 가 그 안에서는 동작하지 않는다.
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: accent, width: 4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              code,
                              style: TextStyle(
                                color: AppColors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(
                              '$clock · $ago',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 11,
                              ),
                            ),
                            if (fresh) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.red.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  'NEW',
                                  style: TextStyle(
                                    color: AppColors.redSoft,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        ?subtitle,
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Semantics(
                    button: true,
                    label: '$code 무전 ${playing ? '정지' : '재생'}',
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Material(
                          // 재생 중엔 버튼을 어둡게 가라앉히고 진행 링만 액센트로 남긴다.
                          color: playing
                              ? AppColors.textSoft.withValues(alpha: 0.14)
                              : AppColors.red,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: onTap,
                            child: SizedBox(
                              width: 36,
                              height: 36,
                              child: loading
                                  ? Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.onAccent,
                                      ),
                                    )
                                  : Icon(
                                      playing
                                          ? Icons.stop_rounded
                                          : Icons.play_arrow_rounded,
                                      size: 20,
                                      color: playing
                                          ? AppColors.white
                                          : AppColors.onAccent,
                                    ),
                            ),
                          ),
                        ),
                        if (playing && player != null)
                          IgnorePointer(
                            child: _PlaybackProgress(player: player!),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 재생 중인 무전의 진행 링 — 정지 버튼을 감싼다.
///
/// 처음엔 행 맨 아래 2px 막대였는데 둥근 모서리에 묻혀 거의 보이지 않았다
/// (2026-11 시안 검토). 손가락이 가는 버튼 자리에 두면 따로 찾을 필요가 없고,
/// 무전이 10~40초로 짧아 남은 길이는 숫자 없이 링으로 충분하다.
class _PlaybackProgress extends StatelessWidget {
  const _PlaybackProgress({required this.player});

  final AudioPlayer player;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Duration>(
      stream: player.positionStream,
      builder: (context, snapshot) {
        final total = player.duration?.inMilliseconds ?? 0;
        final position = snapshot.data?.inMilliseconds ?? 0;
        return SizedBox(
          width: 36,
          height: 36,
          child: CircularProgressIndicator(
            // 길이를 아직 모르면(스트림 시작 직후) 빈 링으로 둔다.
            value: total > 0 ? (position / total).clamp(0.0, 1.0) : 0,
            strokeWidth: 3,
            strokeCap: StrokeCap.round,
            color: AppColors.red,
            backgroundColor: AppColors.textSoft.withValues(alpha: 0.22),
          ),
        );
      },
    );
  }
}

/// 자막 본문 — 화자 라벨을 왼쪽 열에 두는 대본형 레이아웃.
///
/// 말풍선 대신 텍스트 레이아웃을 유지하되, 화자가 바뀌는 지점이 눈에 띄도록
/// ① 라벨을 고정 폭 열로 빼서 발화가 길어져도 본문과 섞이지 않게 하고
/// ② 같은 화자가 이어 말하면 라벨을 생략하고 간격을 좁히며
/// ③ 화자가 바뀌면 간격을 넓힌다.
class _Subtitles extends StatelessWidget {
  const _Subtitles({
    required this.lines,
    required this.showOriginal,
    required this.expanded,
    required this.onToggleExpanded,
  });

  final List<LiveTeamRadioLine> lines;
  final bool showOriginal;
  final bool expanded;
  final VoidCallback onToggleExpanded;

  /// 전체가 이 줄 수를 넘는 무전만 접는다 — 1~3줄짜리 일반 무전은 그대로 다 보인다.
  static const int _collapseOverLines = 6;

  /// 접었을 때 보여 주는 줄 수. 대화 초반은 조작 없이 읽히게 한다.
  static const int _collapsedLines = 4;
  static const double _labelWidth = 46;

  @override
  Widget build(BuildContext context) {
    final bodyStyle = TextStyle(
      color: AppColors.textSoft,
      fontSize: 13,
      height: 1.4,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final textWidth = (constraints.maxWidth - _labelWidth).clamp(
          40.0,
          double.infinity,
        );
        final texts = [
          for (final line in lines)
            showOriginal || line.ko.isEmpty ? line.en : line.ko,
        ];
        final lineCounts = [
          for (final text in texts)
            _lineCount(context, text, bodyStyle, textWidth),
        ];
        final total = lineCounts.fold<int>(0, (sum, n) => sum + n);
        final collapsible = total > _collapseOverLines;
        final clamped = collapsible && !expanded;

        final children = <Widget>[];
        var budget = _collapsedLines;
        for (var i = 0; i < lines.length; i++) {
          if (clamped && budget <= 0) break;
          final sameSpeaker =
              i > 0 &&
              lines[i].speaker == lines[i - 1].speaker &&
              lines[i].speaker != LiveTeamRadioSpeaker.unknown;
          final label = sameSpeaker ? '' : _speakerLabel(lines[i].speaker);
          children.add(
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 6 : (sameSpeaker ? 2 : 8)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: _labelWidth,
                    child: Padding(
                      // 11px 라벨의 기준선을 13px 본문 첫 줄에 맞춘다.
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        label,
                        style: TextStyle(
                          color: lines[i].speaker == LiveTeamRadioSpeaker.driver
                              ? AppColors.white
                              : AppColors.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      texts[i],
                      style: bodyStyle,
                      maxLines: clamped ? budget : null,
                      overflow: clamped ? TextOverflow.ellipsis : null,
                    ),
                  ),
                ],
              ),
            ),
          );
          budget -= lineCounts[i];
        }
        if (collapsible) {
          children.add(
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggleExpanded,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: _labelWidth,
                  top: 6,
                  bottom: 2,
                  right: 12,
                ),
                child: Text(
                  expanded ? '접기' : '더 보기',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        );
      },
    );
  }

  static int _lineCount(
    BuildContext context,
    String text,
    TextStyle style,
    double width,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final count = painter.computeLineMetrics().length;
    painter.dispose();
    return count < 1 ? 1 : count;
  }
}

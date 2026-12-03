import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../data/circuit_info.dart';
import '../data/drivers.dart';
import '../data/standing_profiles.dart';
import '../data/team_colors.dart';
import '../data/teams.dart';
import '../models/licensed_image.dart';
import '../models/season_recap.dart';
import '../models/standing.dart';
import '../services/error_reporting.dart';
import '../services/my_picks_controller.dart';
import '../services/race_results_repository.dart';
import '../services/recap_watch_store.dart';
import '../services/standings_repository.dart';
import '../theme/app_colors.dart';
import '../widgets/licensed_image_view.dart';
import '../widgets/my_picks_card.dart';
import '../widgets/recap_setup_view.dart';

/// 나의 시즌 리캡(2026-12) — 전체 화면 스토리.
///
/// 음악·영상 앱의 연말 리캡처럼 한 화면에 한 가지 사실만 크게 보여 준다:
/// 위쪽 진행 막대, 탭으로 넘기기(왼쪽 1/3 은 뒤로), 길게 누르면 멈춤, 숫자 카운트업,
/// 마지막엔 "팬 유형"과 공유용 요약. 각 장은 그대로 이미지로 공유할 수 있다.
///
/// 색은 앱 테마와 무관하게 **항상 검정 바탕 + 팀 컬러 빛**이다(공유 카드와 같은
/// 원칙 — 공유된 이미지는 어느 테마에서 만들었든 같아 보여야 한다). 그래서 이
/// 화면은 `AppColors.pureWhite` 계열만 쓰고, 큰 숫자는 `AppType` 6단계 밖의
/// 전용 크기를 쓴다. 공식 로고·사진은 쓰지 않는다(CLAUDE.md 라이선스 제약).
class SeasonRecapScreen extends StatefulWidget {
  const SeasonRecapScreen({
    super.key,
    this.resultsRepository = const HttpRaceResultsRepository(),
    this.standingsRepository = const HttpStandingsRepository(),
    this.picksController,
    this.watchStore = const RecapWatchStore(),
    this.autoPlay = true,
  });

  final RaceResultsRepository resultsRepository;
  final StandingsRepository standingsRepository;

  /// 테스트 주입용. 기본은 전역 [myPicksController].
  final MyPicksController? picksController;

  /// "챙겨본 레이스" 선택 저장소.
  final RecapWatchStore watchStore;

  /// false 면 자동 넘김과 등장 애니메이션 타이머를 돌리지 않는다(테스트용).
  final bool autoPlay;

  @override
  State<SeasonRecapScreen> createState() => _SeasonRecapScreenState();
}

enum _LoadState { loading, setup, ready, needsPick, unavailable }

class _SeasonRecapScreenState extends State<SeasonRecapScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _storyDuration = Duration(seconds: 7);

  /// 마지막 장 아래 버튼 두 개(공유 + 모두 내보내기)가 차지하는 높이.
  static const double _lastPageButtonsHeight = 118;

  late final AnimationController _progress;
  final GlobalKey _captureKey = GlobalKey();
  _LoadState _state = _LoadState.loading;
  SeasonRecap? _recap;
  SeasonRaceResults? _results;
  WatchSelection? _selection;
  List<DriverStanding> _drivers = const [];
  List<_Story> _stories = const [];
  int _index = 0;
  bool _sharing = false;

  /// 이미지로 내보내는 중 — 등장 애니메이션 없이 최종 상태로 그린다.
  bool _capturing = false;

  MyPicksController get _picks => widget.picksController ?? myPicksController;

  @override
  void initState() {
    super.initState();
    _progress = AnimationController(vsync: this, duration: _storyDuration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _next(auto: true);
      });
    unawaited(_load());
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _state = _LoadState.loading);
    final picks = await _picks.load();
    final results = await widget.resultsRepository.fetchSeasonResults();
    final standings = await widget.standingsRepository.fetchLatest();
    if (!mounted) return;
    _drivers = standings?.driverStandings ?? const [];
    if (results == null || results.raceResultsByRaceId.isEmpty) {
      setState(() => _state = _LoadState.unavailable);
      return;
    }
    final driverKo = picks.hasDriver
        ? driverNameKoByCode[picks.driverCode!]
        : null;
    final recap = buildSeasonRecap(
      results: results,
      driverStandings: _drivers,
      constructorStandings: standings?.constructorStandings ?? const [],
      driverKo: driverKo,
      teamKo: picks.hasTeam ? picks.teamKo : null,
    );
    if (recap.isEmpty) {
      setState(() => _state = _LoadState.needsPick);
      return;
    }
    _recap = recap;
    _results = results;
    // 처음 열 때만 "어떤 레이스를 챙겨봤나요?"를 묻는다(건너뛰어도 기록된다).
    if (!await widget.watchStore.isSetupDone()) {
      if (mounted) setState(() => _state = _LoadState.setup);
      return;
    }
    _selection = await widget.watchStore.load();
    if (!mounted) return;
    await _showStories();
  }

  Future<void> _showStories() async {
    final recap = _recap!;
    final selection = _selection;
    final watch = selection == null
        ? null
        : buildWatchRecap(
            results: _results!,
            selection: selection,
            distanceKmOf: (id) => getCircuitInfo(id)?.distanceKm ?? 305,
          );
    final stories = _buildStories(recap, watch);
    // 사진을 미리 받아 둔다 — 첫 장이 빈 배경으로 떴다가 바뀌거나, 공유 이미지에
    // 사진이 빠지는 일을 줄인다. 실패해도 리캡은 사진 없이 그대로 나온다.
    final photos = {
      for (final story in stories)
        if (story.photo != null) story.photo!.imageUrl,
    };
    await Future.wait([
      for (final url in photos)
        precacheImage(
          NetworkImage(url),
          context,
          onError: (_, _) {},
        ).timeout(const Duration(seconds: 6), onTimeout: () {}),
    ]);
    if (!mounted) return;
    setState(() {
      _stories = stories;
      _index = 0;
      _state = _LoadState.ready;
    });
    _restartProgress();
  }

  Future<void> _finishSetup(WatchSelection? selection) async {
    await widget.watchStore.save(selection);
    _selection = selection;
    if (!mounted) return;
    setState(() => _state = _LoadState.loading);
    await _showStories();
  }

  void _editSetup() {
    _progress.stop();
    setState(() => _state = _LoadState.setup);
  }

  void _restartProgress() {
    if (!widget.autoPlay) return;
    _progress.forward(from: 0);
  }

  void _next({bool auto = false}) {
    if (_index >= _stories.length - 1) {
      // 마지막 장에서는 멈춘다 — 자동으로 닫으면 공유할 틈이 없다.
      if (!auto) Navigator.of(context).maybePop();
      return;
    }
    setState(() => _index++);
    _restartProgress();
  }

  void _previous() {
    if (_index == 0) {
      _restartProgress();
      return;
    }
    setState(() => _index--);
    _restartProgress();
  }

  Future<void> _pickDriver() async {
    final result = await showModalBottomSheet<MyPickResult>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => MyDriverPickerSheet(
        current: _picks.picks.driverCode,
        drivers: _drivers,
        subtitle: '리캡을 볼 드라이버를 고르세요',
        allowClear: false,
        includeUnranked: false,
      ),
    );
    if (result == null || result.clear || !mounted) return;
    await _picks.saveDriver(result.value);
    if (mounted) await _load();
  }

  /// 지금 보이는 장을 PNG 로 찍는다.
  Future<XFile> _captureCurrent(String name) async {
    final boundary =
        _captureKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (bytes == null) throw StateError('png encode failed');
    return XFile.fromData(
      bytes.buffer.asUint8List(),
      mimeType: 'image/png',
      name: name,
    );
  }

  /// [all] 이면 모든 장을 차례로 그려서 한 번에 내보낸다(공유 시트에서 저장 가능).
  Future<void> _share({bool all = false}) async {
    if (_sharing) return;
    _progress.stop();
    final restore = _index;
    setState(() {
      _sharing = true;
      _capturing = true;
    });
    try {
      final files = <XFile>[];
      final names = <String>[];
      if (all) {
        for (var i = 0; i < _stories.length; i++) {
          setState(() => _index = i);
          // 새 장이 실제로 그려진 뒤에 찍는다.
          await WidgetsBinding.instance.endOfFrame;
          final name =
              'via-formula-recap-2026-${(i + 1).toString().padLeft(2, '0')}.png';
          files.add(await _captureCurrent(name));
          names.add(name);
        }
        if (mounted) setState(() => _index = restore);
      } else {
        await WidgetsBinding.instance.endOfFrame;
        const name = 'via-formula-recap-2026.png';
        files.add(await _captureCurrent(name));
        names.add(name);
      }
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: files,
          fileNameOverrides: names,
          text: '나의 2026 시즌 리캡 · 비아 포뮬러',
          // iPad 는 공유 팝오버 기준 위치가 없으면 예외를 던진다.
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (error, stackTrace) {
      reportSilentFailure('season_recap_share', error, stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('이미지를 공유하지 못했어요.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _sharing = false;
          _capturing = false;
          _index = restore;
        });
        if (widget.autoPlay && _index < _stories.length - 1) {
          _progress.forward();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: switch (_state) {
        _LoadState.loading => const Center(
          child: CircularProgressIndicator(color: AppColors.pureWhite),
        ),
        _LoadState.unavailable => _Message(
          title: '리캡을 불러오지 못했어요',
          body: '시즌 결과를 받아오지 못했어요. 잠시 후 다시 시도해 주세요.',
          action: '다시 시도',
          onAction: _load,
        ),
        _LoadState.needsPick => _Message(
          title: '누구의 시즌을 돌아볼까요?',
          body: 'MY DRIVER 를 고르면 그 드라이버와 함께한 2026 시즌을 정리해 드려요.',
          action: '드라이버 고르기',
          onAction: _pickDriver,
        ),
        _LoadState.setup => RecapSetupView(
          results: _results!,
          accent: _setupAccent(),
          initial: _selection,
          onDone: _finishSetup,
        ),
        _LoadState.ready => _buildStory(context),
      },
    );
  }

  Color _setupAccent() {
    final recap = _recap!;
    return getTeamColor(recap.driver?.teamKo ?? recap.team?.teamKo ?? '');
  }

  Widget _buildStory(BuildContext context) {
    final story = _stories[_index];
    final animate = widget.autoPlay && !_capturing;
    final width = MediaQuery.sizeOf(context).width;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) =>
          details.localPosition.dx < width / 3 ? _previous() : _next(),
      onLongPressStart: (_) => _progress.stop(),
      onLongPressEnd: (_) {
        if (widget.autoPlay && _index < _stories.length - 1) {
          _progress.forward();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 공유 이미지는 이 경계 안쪽(배경 + 본문 + 서명)만 찍는다. 마지막 장은
          // 아래 버튼 자리만큼 줄여서, 요약 표가 버튼 뒤에 가려지지 않게 한다.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: _index == _stories.length - 1 && !_capturing
                ? _lastPageButtonsHeight + MediaQuery.paddingOf(context).bottom
                : 0,
            child: RepaintBoundary(
              key: _captureKey,
              child: _StoryCanvas(
                accent: story.accent,
                watermark: story.watermark,
                photo: story.photo,
                dense: story.dense,
                variant: _index,
                footer: _footerLabel(),
                child: KeyedSubtree(
                  key: ValueKey('$_index-$animate'),
                  child: story.builder(context, animate),
                ),
              ),
            ),
          ),
          // 마지막 요약 장에는 공유 버튼을 크게 둔다. 캡처 경계 밖이라 이미지엔 안 찍힌다.
          if (_index == _stories.length - 1)
            Positioned(
              left: 28,
              right: 28,
              bottom: 10 + MediaQuery.paddingOf(context).bottom,
              // 내보내는 동안엔 버튼을 치운다(찍히지는 않지만 화면이 장마다 바뀐다).
              child: _capturing
                  ? const SizedBox.shrink()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.pureWhite,
                            foregroundColor: Colors.black,
                            minimumSize: const Size.fromHeight(50),
                          ),
                          onPressed: _sharing ? null : () => _share(),
                          icon: const Icon(Icons.ios_share_rounded, size: 18),
                          label: const Text('나의 리캡 공유하기'),
                        ),
                        TextButton(
                          onPressed: _sharing ? null : () => _share(all: true),
                          child: Text(
                            '모든 장 한 번에 내보내기 (${_stories.length}장)',
                            style: TextStyle(
                              color: AppColors.pureWhite.withValues(
                                alpha: 0.85,
                              ),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 0),
              child: Column(
                children: [
                  AnimatedBuilder(
                    animation: _progress,
                    builder: (_, _) => _ProgressBars(
                      count: _stories.length,
                      index: _index,
                      value: widget.autoPlay ? _progress.value : 0,
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: '챙겨본 레이스 고치기',
                        onPressed: _sharing ? null : _editSetup,
                        icon: const Icon(Icons.tune_rounded, size: 21),
                        color: AppColors.pureWhite,
                      ),
                      IconButton(
                        tooltip: '이 장 공유',
                        onPressed: _sharing ? null : () => _share(),
                        icon: const Icon(Icons.ios_share_rounded, size: 21),
                        color: AppColors.pureWhite,
                      ),
                      IconButton(
                        tooltip: '닫기',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close_rounded, size: 24),
                        color: AppColors.pureWhite,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _footerLabel() {
    final recap = _recap!;
    return recap.isFinal
        ? '${recap.season} 시즌 리캡 · 비아 포뮬러'
        : '${recap.season} 시즌 리캡 · ${recap.completedRounds}라운드까지 · 비아 포뮬러';
  }
}

// ─────────────────────────────────────────────────────────────────────────
// 스토리 구성
// ─────────────────────────────────────────────────────────────────────────

class _Story {
  const _Story({
    required this.accent,
    required this.builder,
    this.watermark = '',
    this.photo,
    this.dense = false,
  });

  final Color accent;

  /// 장 위쪽에 깔리는 사진(위키미디어 공용, 라이선스 확인분). 출처는 장 아래에
  /// 글자로 찍혀서 공유 이미지에도 남는다.
  final LicensedImage? photo;

  /// 요약 장처럼 글이 많은 장: 사진을 위쪽 띠로만 쓰고 글을 아래에 채운다.
  final bool dense;

  /// 배경에 아주 옅게 깔리는 큰 글자(드라이버 TLA·팀 약어). 장마다 같은 틀이
  /// 반복돼 보이지 않게 하는 장식이라 정보는 담지 않는다.
  final String watermark;

  /// [animate] 가 false 면 최종 상태를 바로 그린다(테스트·공유 캡처 안정성).
  final Widget Function(BuildContext context, bool animate) builder;
}

String _points(num value) => value == value.roundToDouble()
    ? '${value.round()}'
    : value.toStringAsFixed(1);

String _thousands(num value) {
  final digits = value.round().toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

/// 서울–부산 왕복 약 800km.
const double _seoulBusanRoundTripKm = 800;

List<_Story> _buildStories(SeasonRecap recap, WatchRecap? watch) {
  final stories = <_Story>[];
  final driver = recap.driver;
  final team = recap.team;
  final season = recap.season;
  final scope = recap.isFinal ? '' : ' · ${recap.completedRounds}라운드까지';
  final driverPhoto = driver == null
      ? null
      : driverProfilesByCode[driverCodeByNameKo[driver.driverKo]]?.image;
  final teamPhoto = team == null ? null : teamProfilesByKo[team.teamKo]?.image;
  final baseAccent = getTeamColor(driver?.teamKo ?? team?.teamKo ?? '');
  final baseMark = driver != null
      ? (driverCodeByNameKo[driver.driverKo] ?? '')
      : teamCode(team!.teamKo);

  // ── 나의 시즌: 사용자가 직접 고른 관람 기록에서 나오는 장들 ──
  final personal = <_Story>[];
  if (watch != null && watch.racesWatched > 0) {
    personal.add(
      _Story(
        accent: baseAccent,
        watermark: baseMark,
        builder: (_, animate) => _Lines(
          animate: animate,
          children: [
            const _Eyebrow('나의 시즌'),
            const _Lead('올해 라이브로 챙겨본 시간'),
            _CountUp(
              value: watch.minutesFloor,
              suffix: '분+',
              animate: animate,
              grouped: true,
            ),
            _Sub(
              '약 ${watch.hours}시간이에요. '
              '${watch.racesTotal}개 중 ${watch.racesWatched}개 레이스를 함께했어요.',
            ),
          ],
        ),
      ),
    );
    if (watch.dawnRaces > 0) {
      personal.add(
        _Story(
          accent: baseAccent,
          watermark: baseMark,
          builder: (_, animate) => _Lines(
            animate: animate,
            children: [
              const _Eyebrow('새벽을 지킨 횟수'),
              const _Lead('모두가 잠든 시간에 깨어 있던 레이스'),
              _CountUp(value: watch.dawnRaces, suffix: '번', animate: animate),
              const _Sub('한국 시간 자정부터 새벽 6시 사이에 시작한 레이스예요. 다음 날 아침은 무사했나요?'),
            ],
          ),
        ),
      );
    }
    final trips = watch.distanceKm / _seoulBusanRoundTripKm;
    personal.add(
      _Story(
        accent: baseAccent,
        watermark: baseMark,
        builder: (_, animate) => _Lines(
          animate: animate,
          children: [
            const _Eyebrow('함께 달린 거리'),
            const _Lead('챙겨본 레이스의 주행 거리'),
            _CountUp(
              value: watch.distanceKm.round(),
              suffix: 'km',
              animate: animate,
              grouped: true,
              small: true,
            ),
            _Sub(
              trips >= 1
                  ? '서울에서 부산까지 ${trips.round()}번 왕복한 거리예요.'
                  : '레이스 한 번이 서울에서 부산까지 가는 거리쯤 돼요.',
            ),
          ],
        ),
      ),
    );
    if (watch.favoriteRaceKo != null || watch.attendedRaceNames.isNotEmpty) {
      personal.add(
        _Story(
          accent: baseAccent,
          watermark: baseMark,
          builder: (_, animate) => _Lines(
            animate: animate,
            children: [
              const _Eyebrow('내가 고른 순간'),
              if (watch.favoriteRaceKo != null) ...[
                const _Lead('나의 올해의 레이스'),
                _Hero(watch.favoriteRaceKo!, compact: true),
              ],
              if (watch.attendedRaceNames.isNotEmpty) ...[
                const SizedBox(height: 22),
                _Lead('현장에서 본 그랑프리 ${watch.attendedRaceNames.length}곳'),
                _Sub(watch.attendedRaceNames.join(' · ')),
              ],
            ],
          ),
        ),
      );
    }
    personal.add(
      _Story(
        accent: baseAccent,
        watermark: baseMark,
        builder: (_, animate) => _Lines(
          animate: animate,
          children: [
            const _Eyebrow('나의 관람 유형'),
            const _Lead('올 시즌 당신은'),
            _Hero(watch.badgeTitle),
            _Sub(watch.badgeDescription),
          ],
        ),
      ),
    );
  }

  if (driver != null) {
    final accent = getTeamColor(driver.teamKo);
    final mark = driverCodeByNameKo[driver.driverKo] ?? '';
    stories.add(
      _Story(
        accent: accent,
        watermark: driverPhoto == null ? mark : '',
        photo: driverPhoto,
        builder: (_, animate) => _Lines(
          animate: animate,
          children: [
            _Eyebrow('$season 시즌 리캡$scope'),
            const _Lead('올해 당신의 드라이버는'),
            _Hero(driver.driverKo),
            _Sub('${driver.teamKo} · ${driver.races}경기를 함께했어요'),
          ],
        ),
      ),
    );
    stories.addAll(personal);
    stories.add(
      _Story(
        accent: accent,
        watermark: mark,
        builder: (_, animate) => _Lines(
          animate: animate,
          children: [
            const _Eyebrow('챔피언십'),
            if (driver.position != null) ...[
              const _Lead('드라이버 순위'),
              _CountUp(
                value: driver.position!,
                suffix: '위',
                animate: animate,
                fromHigh: true,
              ),
            ],
            const _Lead('시즌 포인트'),
            _CountUp(
              value: driver.points.round(),
              suffix: '점',
              animate: animate,
              small: driver.position != null,
            ),
          ],
        ),
      ),
    );
    stories.add(
      _Story(
        accent: accent,
        watermark: mark,
        builder: (_, animate) => _Lines(
          animate: animate,
          children: [
            const _Eyebrow('숫자로 본 시즌'),
            _Lead('${driver.driverKo}의 ${driver.races}경기'),
            _StatGrid(
              stats: [
                ('우승', driver.wins),
                ('포디움', driver.podiums),
                ('폴 포지션', driver.poles),
                ('포인트 피니시', driver.pointsFinishes),
                ('리타이어', driver.retirements),
              ],
            ),
          ],
        ),
      ),
    );
    final best = driver.bestFinish;
    final comeback = driver.bestComeback;
    if (best != null) {
      stories.add(
        _Story(
          accent: accent,
          watermark: mark,
          builder: (_, animate) => _Lines(
            animate: animate,
            children: [
              const _Eyebrow('최고의 순간'),
              const _Lead('가장 높이 올라간 레이스'),
              _Hero(best.nameKo, compact: true),
              _Sub('${best.finish}위로 체커기를 받았어요'),
              if (comeback != null && comeback.raceId != best.raceId) ...[
                const SizedBox(height: 28),
                const _Lead('가장 많이 끌어올린 레이스'),
                _Hero(comeback.nameKo, compact: true),
                _Sub(
                  '퀄리파잉 ${comeback.qualifying}위 → 레이스 ${comeback.finish}위 '
                  '(${comeback.gained}계단 상승)',
                ),
              ] else if (comeback != null)
                _Sub(
                  '퀄리파잉 ${comeback.qualifying}위에서 ${comeback.gained}계단을 끌어올린 레이스이기도 해요',
                ),
            ],
          ),
        ),
      );
    }
    if (driver.cumulativePoints.length >= 3) {
      stories.add(
        _Story(
          accent: accent,
          watermark: mark,
          builder: (_, animate) => _Lines(
            animate: animate,
            children: [
              const _Eyebrow('시즌 흐름'),
              const _Lead('한 경기씩 쌓아 올린 포인트'),
              _PointsChart(
                values: driver.cumulativePoints,
                color: accent,
                animate: animate,
              ),
              _Sub(
                '${driver.cumulativePoints.length}번의 그랑프리 끝에 ${_points(driver.points)}점',
              ),
            ],
          ),
        ),
      );
    }
    final h2h = driver.headToHead;
    if (h2h != null && h2h.raceWins + h2h.raceLosses > 0) {
      stories.add(
        _Story(
          accent: accent,
          watermark: mark,
          builder: (_, animate) => _Lines(
            animate: animate,
            children: [
              const _Eyebrow('팀메이트 맞대결'),
              _Lead('${driver.driverKo} vs ${h2h.teammateKo}'),
              _Versus(
                label: '레이스',
                wins: h2h.raceWins,
                losses: h2h.raceLosses,
                color: accent,
              ),
              if (h2h.hasQualifying)
                _Versus(
                  label: '퀄리파잉',
                  wins: h2h.qualifyingWins,
                  losses: h2h.qualifyingLosses,
                  color: accent,
                ),
            ],
          ),
        ),
      );
    }
    stories.add(
      _Story(
        accent: accent,
        watermark: mark,
        builder: (_, animate) => _Lines(
          animate: animate,
          children: [
            const _Eyebrow('당신의 팬 유형'),
            const _Lead('올 시즌 당신은'),
            _Hero(driver.archetype.title),
            _Sub(driver.archetype.description),
          ],
        ),
      ),
    );
  }

  if (team != null) {
    final accent = getTeamColor(team.teamKo);
    final mark = teamCode(team.teamKo);
    stories.add(
      _Story(
        accent: accent,
        watermark: teamPhoto == null ? mark : '',
        photo: teamPhoto,
        builder: (_, animate) => _Lines(
          animate: animate,
          children: [
            _Eyebrow(driver == null ? '$season 시즌 리캡$scope' : 'MY TEAM'),
            const _Lead('올해 당신의 팀은'),
            _Hero(team.teamKo),
            _Sub(
              [
                if (team.position != null) '컨스트럭터 ${team.position}위',
                '${_points(team.points)}점',
              ].join(' · '),
            ),
          ],
        ),
      ),
    );
    stories.add(
      _Story(
        accent: accent,
        watermark: mark,
        builder: (_, animate) => _Lines(
          animate: animate,
          children: [
            const _Eyebrow('팀의 시즌'),
            _StatGrid(
              stats: [
                ('우승', team.wins),
                ('포디움', team.podiums),
                ('더블 포디움', team.doublePodiums),
                ('두 차 모두 포인트', team.doublePointsFinishes),
              ],
            ),
            if (team.bestWeekend != null && team.bestWeekendPoints > 0)
              _Sub(
                '최고의 주말은 ${team.bestWeekend} — ${_points(team.bestWeekendPoints)}점을 챙겼어요',
              ),
            if (team.drivers.length >= 2)
              _Share(drivers: team.drivers.take(2).toList(), color: accent),
          ],
        ),
      ),
    );
  }

  if (driver == null) stories.addAll(personal);

  // 마지막 장: 드라이버·팀·관람 기록을 한 장에 — 공유용.
  stories.add(
    _Story(
      accent: baseAccent,
      photo: driverPhoto ?? teamPhoto,
      dense: true,
      builder: (_, animate) => _Lines(
        animate: animate,
        children: [
          _Eyebrow('나의 $season 시즌$scope'),
          _Hero(driver?.driverKo ?? team!.teamKo, compact: true),
          _Sub(
            [
              if (driver?.position != null) '챔피언십 ${driver!.position}위',
              if (driver != null) '${_points(driver.points)}점',
              if (team != null) 'MY TEAM ${team.teamKo}',
            ].join(' · '),
          ),
          _SummaryRows(
            rows: [
              if (watch != null && watch.racesWatched > 0) ...[
                ('라이브로 챙겨본 시간', '${_thousands(watch.minutesFloor)}분+'),
                ('챙겨본 레이스', '${watch.racesWatched} / ${watch.racesTotal}'),
                if (watch.dawnRaces > 0) ('새벽을 지킨 레이스', '${watch.dawnRaces}번'),
                if (watch.favoriteRaceKo != null)
                  ('올해의 레이스', watch.favoriteRaceKo!),
                if (watch.attendedRaceNames.isNotEmpty)
                  ('직관', '${watch.attendedRaceNames.length}곳'),
                ('관람 유형', watch.badgeTitle),
              ],
              if (driver != null) ...[
                ('우승 · 포디움', '${driver.wins} · ${driver.podiums}'),
                ('팬 유형', driver.archetype.title),
              ],
              if (driver == null && team != null) ...[
                if (team.position != null) ('컨스트럭터', '${team.position}위'),
                ('우승 · 포디움', '${team.wins} · ${team.podiums}'),
              ],
            ],
          ),
        ],
      ),
    ),
  );
  return stories;
}

// ─────────────────────────────────────────────────────────────────────────
// 그리기 부품
// ─────────────────────────────────────────────────────────────────────────

/// 검정 바탕 + 팀 컬러 빛. 밝은 팀 컬러(하스 등)에서도 흰 글자가 읽히도록
/// 색을 면으로 깔지 않고 모서리에서 번지는 빛으로만 쓴다.
class _StoryCanvas extends StatelessWidget {
  const _StoryCanvas({
    required this.accent,
    required this.footer,
    required this.child,
    this.watermark = '',
    this.photo,
    this.dense = false,
    this.variant = 0,
  });

  final Color accent;
  final String footer;
  final Widget child;
  final String watermark;
  final LicensedImage? photo;
  final bool dense;

  /// 장 번호. 빛이 번지는 모서리를 장마다 바꿔 넘길 때 화면이 달라 보이게 한다.
  final int variant;

  static const List<Alignment> _glow = [
    Alignment(-0.9, -1.0),
    Alignment(1.0, -0.8),
    Alignment(-1.0, 0.2),
    Alignment(0.9, -1.1),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black,
        gradient: RadialGradient(
          center: _glow[variant % _glow.length],
          radius: 1.5,
          colors: [accent.withValues(alpha: 0.55), Colors.black],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (photo != null)
            Align(
              alignment: Alignment.topCenter,
              child: FractionallySizedBox(
                heightFactor: dense ? 0.3 : 0.5,
                widthFactor: 1,
                child: ShaderMask(
                  // 아래로 갈수록 검정에 녹아들게 해서 글자가 사진 위에 얹히지 않게 한다.
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0, 0.45, 1],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: Image.network(
                    photo!.imageUrl,
                    fit: BoxFit.cover,
                    alignment: licensedImageAlignment(photo!.objectPosition),
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          if (watermark.isNotEmpty)
            Positioned(
              right: -18,
              bottom: 72,
              child: IgnorePointer(
                child: Text(
                  watermark,
                  style: TextStyle(
                    color: AppColors.pureWhite.withValues(alpha: 0.06),
                    fontSize: 190,
                    fontWeight: FontWeight.w700,
                    height: 1.0,
                    letterSpacing: -6,
                  ),
                ),
              ),
            ),
          _content(),
        ],
      ),
    );
  }

  Widget _content() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 96, 28, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Align(
                // 사진이 있으면 글을 아래쪽으로 내려 사진과 겹치지 않게 한다.
                alignment: dense
                    ? Alignment.bottomLeft
                    : photo == null
                    ? Alignment.centerLeft
                    : const Alignment(-1, 0.72),
                child: child,
              ),
            ),
            if (photo != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                // CC BY / BY-SA 사진은 작가와 라이선스를 함께 밝혀야 한다. 공유
                // 이미지에도 남도록 버튼이 아니라 글자로 찍는다.
                child: Text(
                  '사진 ${photo!.author} · ${photo!.license} · Wikimedia Commons',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.pureWhite.withValues(alpha: 0.45),
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            Row(
              children: [
                Container(width: 18, height: 3, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    footer,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.pureWhite.withValues(alpha: 0.6),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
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

class _ProgressBars extends StatelessWidget {
  const _ProgressBars({
    required this.count,
    required this.index,
    required this.value,
  });

  final int count;
  final int index;
  final double value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < count; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  value: i < index ? 1 : (i == index ? value : 0),
                  color: AppColors.pureWhite,
                  backgroundColor: AppColors.pureWhite.withValues(alpha: 0.25),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 자식들을 위에서부터 차례로 떠오르게 한다.
class _Lines extends StatelessWidget {
  const _Lines({required this.children, required this.animate});

  final List<Widget> children;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++)
            animate
                ? TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(milliseconds: 450 + i * 160),
                    curve: Interval(
                      (i * 160) / (450 + i * 160),
                      1,
                      curve: Curves.easeOutCubic,
                    ),
                    builder: (_, t, child) => Opacity(
                      opacity: t,
                      child: Transform.translate(
                        offset: Offset(0, (1 - t) * 18),
                        child: child,
                      ),
                    ),
                    child: children[i],
                  )
                : children[i],
        ],
      ),
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Text(
        text,
        style: TextStyle(
          color: AppColors.pureWhite.withValues(alpha: 0.7),
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

class _Lead extends StatelessWidget {
  const _Lead(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          color: AppColors.pureWhite.withValues(alpha: 0.82),
          fontSize: 18,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero(this.text, {this.compact = false});

  final String text;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      // 긴 이름(가브리엘 보르톨레토, 에밀리아 로마냐 그랑프리)은 줄이지 않고
      // 한 줄에 맞게 축소한다 — 두 줄로 꺾이면 장마다 높이가 달라진다.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
            color: AppColors.pureWhite,
            fontSize: compact ? 38 : 52,
            fontWeight: FontWeight.w700,
            height: 1.15,
            letterSpacing: -0.5,
          ),
        ),
      ),
    );
  }
}

class _Sub extends StatelessWidget {
  const _Sub(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          color: AppColors.pureWhite.withValues(alpha: 0.78),
          fontSize: 16,
          fontWeight: FontWeight.w500,
          height: 1.45,
        ),
      ),
    );
  }
}

/// 큰 숫자 카운트업. 순위처럼 작을수록 좋은 값은 큰 수에서 내려온다.
class _CountUp extends StatelessWidget {
  const _CountUp({
    required this.value,
    required this.suffix,
    required this.animate,
    this.fromHigh = false,
    this.small = false,
    this.grouped = false,
  });

  final int value;
  final String suffix;
  final bool animate;
  final bool fromHigh;
  final bool small;

  /// 천 단위 쉼표(2,340분).
  final bool grouped;

  @override
  Widget build(BuildContext context) {
    Widget text(int shown) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: grouped ? _thousands(shown) : '$shown'),
            TextSpan(
              text: suffix,
              style: TextStyle(fontSize: small ? 24 : 34),
            ),
          ],
        ),
        style: TextStyle(
          color: AppColors.pureWhite,
          fontSize: small || (grouped && value >= 1000) ? 68 : 104,
          fontWeight: FontWeight.w700,
          height: 1.0,
          letterSpacing: -2,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    if (!animate) return text(value);
    final start = fromHigh ? (value + 12).toDouble() : 0.0;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: start, end: value.toDouble()),
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => text(v.round()),
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.stats});

  final List<(String, int)> stats;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 12),
      child: Wrap(
        spacing: 28,
        runSpacing: 22,
        children: [
          for (final (label, value) in stats)
            SizedBox(
              width: 128,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$value',
                    style: TextStyle(
                      color: AppColors.pureWhite,
                      fontSize: 54,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: TextStyle(
                      color: AppColors.pureWhite.withValues(alpha: 0.7),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 요약 장의 '항목 — 값' 표.
class _SummaryRows extends StatelessWidget {
  const _SummaryRows({required this.rows});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          for (final (label, value) in rows)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: AppColors.pureWhite.withValues(alpha: 0.14),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: AppColors.pureWhite.withValues(alpha: 0.65),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: AppColors.pureWhite,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Versus extends StatelessWidget {
  const _Versus({
    required this.label,
    required this.wins,
    required this.losses,
    required this.color,
  });

  final String label;
  final int wins;
  final int losses;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final total = wins + losses;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: AppColors.pureWhite.withValues(alpha: 0.7),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$wins : $losses',
            style: const TextStyle(
              color: AppColors.pureWhite,
              fontSize: 56,
              fontWeight: FontWeight.w700,
              height: 1.05,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Row(
              children: [
                if (wins > 0)
                  Expanded(
                    flex: wins,
                    child: Container(height: 8, color: AppColors.pureWhite),
                  ),
                if (losses > 0)
                  Expanded(
                    flex: losses,
                    child: Container(
                      height: 8,
                      color: AppColors.pureWhite.withValues(alpha: 0.22),
                    ),
                  ),
                if (total == 0) const Expanded(child: SizedBox(height: 8)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 두 드라이버가 팀 포인트를 나눠 가진 비율.
class _Share extends StatelessWidget {
  const _Share({required this.drivers, required this.color});

  final List<TeamRecapDriver> drivers;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final a = drivers[0];
    final b = drivers[1];
    final total = a.points + b.points;
    if (total <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Row(
              children: [
                Expanded(
                  flex: (a.points * 10).round().clamp(1, 1 << 30),
                  child: Container(height: 8, color: AppColors.pureWhite),
                ),
                Expanded(
                  flex: (b.points * 10).round().clamp(1, 1 << 30),
                  child: Container(
                    height: 8,
                    color: AppColors.pureWhite.withValues(alpha: 0.3),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${a.driverKo} ${_points(a.points)}점 · ${b.driverKo} ${_points(b.points)}점',
            style: TextStyle(
              color: AppColors.pureWhite.withValues(alpha: 0.78),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// 라운드별 누적 포인트 선 그래프. 왼쪽에서 오른쪽으로 그려진다.
class _PointsChart extends StatelessWidget {
  const _PointsChart({
    required this.values,
    required this.color,
    required this.animate,
  });

  final List<num> values;
  final Color color;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    Widget chart(double t) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: SizedBox(
        height: 190,
        width: double.infinity,
        child: CustomPaint(painter: _ChartPainter(values, color, t)),
      ),
    );
    if (!animate) return chart(1);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1600),
      curve: Curves.easeOutCubic,
      builder: (_, t, _) => chart(t),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.values, this.color, this.t);

  final List<num> values;
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final max = values.fold<num>(1, (m, v) => v > m ? v : m).toDouble();
    Offset at(int i) => Offset(
      values.length == 1 ? 0 : size.width * i / (values.length - 1),
      size.height - size.height * (values[i] / max),
    );
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final metric = line.computeMetrics().first;
    final shown = metric.extractPath(0, metric.length * t);
    final end =
        metric.getTangentForOffset(metric.length * t)?.position ?? at(0);

    final fill = Path.from(shown)
      ..lineTo(end.dx, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.pureWhite.withValues(alpha: 0.22),
            AppColors.pureWhite.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()
        ..color = AppColors.pureWhite.withValues(alpha: 0.25)
        ..strokeWidth = 1,
    );
    canvas.drawPath(
      shown,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = AppColors.pureWhite,
    );
    canvas.drawCircle(end, 5.5, Paint()..color = AppColors.pureWhite);
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) =>
      old.t != t || old.values != values || old.color != color;
}

class _Message extends StatelessWidget {
  const _Message({
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
  });

  final String title;
  final String body;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: '닫기',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.close_rounded),
                color: AppColors.pureWhite,
              ),
            ),
            const Spacer(),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.pureWhite,
                fontSize: 30,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              body,
              style: TextStyle(
                color: AppColors.pureWhite.withValues(alpha: 0.75),
                fontSize: 16,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 28),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.pureWhite,
                foregroundColor: Colors.black,
              ),
              onPressed: onAction,
              child: Text(action),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

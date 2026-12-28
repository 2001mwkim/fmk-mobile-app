import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../data/circuit_info.dart';
import '../data/drivers.dart';
import '../data/race_photos.dart';
import '../data/races.dart';
import '../data/season.dart';
import '../data/standing_profiles.dart';
import '../data/standings.dart' as bundled;
import '../data/team_colors.dart';
import '../data/teams.dart';
import '../models/licensed_image.dart';
import '../models/race.dart';
import '../models/season_recap.dart';
import '../models/standing.dart';
import '../services/error_reporting.dart';
import '../services/my_picks_controller.dart';
import '../services/race_results_repository.dart';
import '../services/recap_photo_store.dart';
import '../services/recap_watch_store.dart';
import '../services/standings_repository.dart';
import '../theme/app_colors.dart';
import '../widgets/licensed_image_view.dart';
import '../widgets/my_picks_card.dart';
import '../widgets/recap_graphics.dart';
import '../widgets/recap_setup_view.dart';

/// 나의 시즌 리캡(2026-12) — 전체 화면 스토리.
///
/// 음악·영상 앱의 연말 리캡처럼 한 화면에 한 가지 사실만 크게 보여 준다:
/// 위쪽 진행 막대, 탭으로 넘기기(왼쪽 1/3 은 뒤로), 길게 누르면 멈춤, 숫자 카운트업,
/// 마지막엔 "팬 유형"과 공유용 요약. 각 장은 그대로 이미지로 공유할 수 있다.
///
/// 2026-12 리디자인: 글자만 있던 장들을 사진·서킷 지도·국기 도장·도형으로 다시
/// 짰다(부품은 `widgets/recap_graphics.dart`). 모든 장 아래 가운데에 앱 아이콘과
/// "비아 포뮬러"를 찍어, 공유된 이미지가 어디서 나왔는지 알 수 있게 한다.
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
    this.photoStore = const RecapPhotoStore(),
    this.autoPlay = true,
    this.previewShareLayout = false,
  });

  /// 공유 이미지가 어떻게 찍히는지 화면에 그대로 그린다(테스트·디자인 확인용).
  @visibleForTesting
  final bool previewShareLayout;

  /// 마지막 장에 넣은 내 사진 저장소.
  final RecapPhotoStore photoStore;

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

  /// 마지막 장 아래 버튼들(공유 / 다시 고르기 · 모두 저장)이 차지하는 높이.
  static const double _lastPageButtonsHeight = 112;

  late final AnimationController _progress;
  final GlobalKey _captureKey = GlobalKey();
  _LoadState _state = _LoadState.loading;
  SeasonRecap? _recap;
  SeasonRaceResults? _results;
  WatchSelection? _selection;

  /// 마지막 장에 사용자가 직접 넣은 사진. null 이면 기본(드라이버·팀) 사진.
  File? _customPhoto;
  List<DriverStanding> _drivers = const [];
  List<_Story> _stories = const [];
  int _index = 0;

  /// 마지막 이동 방향 — 전환 애니메이션이 들어오는 쪽을 정한다.
  bool _forward = true;
  bool _sharing = false;

  /// 이미지로 내보내는 중 — 등장 애니메이션 없이 최종 상태로 그린다.
  bool _capturing = false;

  /// 공유 이미지용 9:16 판으로 그릴지.
  bool get _shareLayout => _capturing || widget.previewShareLayout;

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
    final results = await widget.resultsRepository.fetchSeasonResults(
      season: kRecapSeason,
    );
    // 서버 순위가 다음 시즌으로 넘어간 뒤에는 번들된 최종 순위를 쓴다(null →
    // 아래에서 정적 순위로 폴백) — 리캡에 새 시즌 순위가 섞이면 안 된다.
    final standings = resultsSeason() == kRecapSeason
        ? await widget.standingsRepository.fetchLatest()
        : null;
    if (!mounted) return;
    // 번들 순위가 리캡 시즌의 최종본일 때만 쓴다(다음 해 리캡에 지난 시즌 순위가
    // 섞이지 않게). 이 폴백이 없으면 개막전이 끝난 순간부터 최종 순위가 비어
    // '챔피언십 n위'와 순위 기반 팬 유형이 말없이 바뀐다.
    final useBundled =
        standings == null && bundled.kBundledStandingsSeason == kRecapSeason;
    final constructors =
        standings?.constructorStandings ??
        (useBundled ? bundled.constructorStandings : const <ConstructorStanding>[]);
    _drivers =
        standings?.driverStandings ??
        (useBundled ? bundled.driverStandings : const <DriverStanding>[]);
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
      constructorStandings: constructors,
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
    final selection = await widget.watchStore.load();
    _selection = selection;
    // 설문 뒤에 새 레이스가 끝났으면(최종전) 그 레이스를 봤는지 한 번 더 묻는다.
    // 안 그러면 "전부 봤다"던 사람의 리캡이 말없이 "23개 중 22개"가 된다.
    final done = completedRaces(results).map((race) => race.id).toSet();
    final known = await widget.watchStore.loadKnownRaces();
    if (known == null) {
      await widget.watchStore.saveKnownRaces(done);
    } else if (selection != null && done.difference(known).isNotEmpty) {
      // 설문 기본값과 같게 새 레이스는 체크해 둔다 — 안 봤으면 빼면 된다.
      _selection = WatchSelection(
        watchedRaceIds: {
          ...selection.watchedRaceIds,
          ...done.difference(known),
        },
        includeQualifying: selection.includeQualifying,
        includePractice: selection.includePractice,
        favoriteRaceId: selection.favoriteRaceId,
        attendedRaceIds: selection.attendedRaceIds,
      );
      _savedSelection = selection;
      _setupDone = true;
      if (mounted) setState(() => _state = _LoadState.setup);
      return;
    }
    if (!mounted) return;
    await _showStories();
  }

  /// 설문을 고치다 '취소'하면 돌아갈 선택.
  WatchSelection? _savedSelection;
  bool _setupDone = false;

  Future<void> _rememberRaces() async {
    final results = _results;
    if (results == null) return;
    await widget.watchStore.saveKnownRaces(
      completedRaces(results).map((race) => race.id),
    );
  }

  Future<void> _cancelSetup() async {
    _selection = _savedSelection;
    await _rememberRaces();
    if (!mounted) return;
    setState(() => _state = _LoadState.loading);
    await _showStories();
  }

  WatchRecap? _watchRecap() {
    final selection = _selection;
    return selection == null
        ? null
        : buildWatchRecap(
            results: _results!,
            selection: selection,
            distanceKmOf: (id) => getCircuitInfo(id)?.distanceKm ?? 305,
          );
  }

  Future<void> _showStories() async {
    final recap = _recap!;
    final watch = _watchRecap();
    try {
      _customPhoto = await widget.photoStore.load();
    } catch (error, stackTrace) {
      reportSilentFailure('season_recap_photo_load', error, stackTrace);
    }
    if (!mounted) return;
    final custom = _customPhoto;
    if (custom != null) {
      await precacheImage(
        FileImage(custom),
        context,
        onError: (_, _) {},
      ).timeout(const Duration(seconds: 4), onTimeout: () {});
      if (!mounted) return;
    }
    final stories = _buildStories(recap, watch, _drivers, _customPhoto);
    // 사진을 미리 받아 둔다 — 첫 장이 빈 배경으로 떴다가 바뀌거나, 공유 이미지에
    // 사진이 빠지는 일을 줄인다. 실패해도 리캡은 사진 없이 그대로 나온다.
    final photos = {
      for (final story in stories)
        for (final photo in story.allPhotos) photo.imageUrl,
    };
    await Future.wait([
      for (final url in photos)
        precacheImage(
          NetworkImage(url),
          context,
          onError: (_, _) {},
        ).timeout(const Duration(seconds: 6), onTimeout: () {}),
    ]);
    // 서킷 지도는 첫 프레임부터 그려져야 한다(장을 그리자마자 이미지로 찍는다).
    await precacheRecapCircuits([
      ?recap.driver?.bestFinish?.raceId,
      ?watch?.favoriteRaceId,
      if (watch != null)
        for (final mark in watch.marks)
          if (mark.attended) mark.raceId,
    ]);
    if (!mounted) return;
    // 앱 서명 아이콘 — 기다리지는 않는다(첫 장이 뜨는 사이에 풀린다).
    unawaited(
      precacheImage(
        const AssetImage('assets/icon/app_icon.png'),
        context,
        onError: (_, _) {},
      ),
    );
    setState(() {
      _stories = stories;
      _index = 0;
      _state = _LoadState.ready;
    });
    _restartProgress();
  }

  Future<void> _finishSetup(WatchSelection? selection) async {
    await widget.watchStore.save(selection);
    await _rememberRaces();
    _selection = selection;
    if (!mounted) return;
    setState(() => _state = _LoadState.loading);
    await _showStories();
  }

  void _editSetup() {
    _progress.stop();
    _savedSelection = _selection;
    _setupDone = true;
    setState(() => _state = _LoadState.setup);
  }

  void _restartProgress() {
    if (!widget.autoPlay) return;
    _progress.forward(from: 0);
  }

  void _next({bool auto = false}) {
    // 이미지를 만드는 동안 장이 바뀌면 엉뚱한 장이 찍힌다.
    if (_capturing) return;
    if (_index >= _stories.length - 1) {
      // 마지막 장에서는 멈춘다 — 자동으로 닫으면 공유할 틈이 없다.
      if (!auto) Navigator.of(context).maybePop();
      return;
    }
    // 자동 넘김에는 진동을 주지 않는다(가만히 보는데 폰이 떨리면 거슬린다).
    if (!auto) unawaited(HapticFeedback.selectionClick());
    setState(() {
      _forward = true;
      _index++;
    });
    _restartProgress();
  }

  void _previous() {
    if (_capturing) return;
    if (_index == 0) {
      _restartProgress();
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _forward = false;
      _index--;
    });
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

  /// 마지막 장 사진을 내 사진으로 바꾸거나 기본으로 되돌린다.
  Future<void> _changePhoto() async {
    _progress.stop();
    var pick = true;
    if (_customPhoto != null) {
      final choice = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: const Color(0xFF1C1C1E),
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.photo_library_rounded,
                  color: AppColors.pureWhite,
                ),
                title: const Text(
                  '다른 사진 고르기',
                  style: TextStyle(color: AppColors.pureWhite),
                ),
                onTap: () => Navigator.of(sheetContext).pop('pick'),
              ),
              ListTile(
                leading: const Icon(
                  Icons.restore_rounded,
                  color: AppColors.pureWhite,
                ),
                title: const Text(
                  '기본 사진으로 되돌리기',
                  style: TextStyle(color: AppColors.pureWhite),
                ),
                onTap: () => Navigator.of(sheetContext).pop('reset'),
              ),
            ],
          ),
        ),
      );
      if (choice == null || !mounted) return;
      pick = choice == 'pick';
    }
    try {
      if (pick) {
        // 시스템 사진 선택기를 쓴다 — 고른 사진 한 장만 넘어와서 사진첩 권한이 필요 없다.
        final picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 2400,
          imageQuality: 92,
          // 기본값(true)이면 iOS 가 사진 한 장을 고르는 데도 사진첩 전체 접근
          // 권한을 먼저 묻는다. 촬영 정보(EXIF)는 쓰지 않으므로 끈다.
          requestFullMetadata: false,
        );
        if (picked == null || !mounted) return;
        _customPhoto = await widget.photoStore.save(picked.path);
      } else {
        await widget.photoStore.clear();
        _customPhoto = null;
      }
      if (!mounted) return;
      final custom = _customPhoto;
      if (custom != null) {
        await precacheImage(FileImage(custom), context, onError: (_, _) {});
      }
      if (!mounted) return;
      setState(() {
        _stories = _buildStories(_recap!, _watchRecap(), _drivers, custom);
        _index = _stories.length - 1;
      });
    } catch (error, stackTrace) {
      reportSilentFailure('season_recap_photo', error, stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('사진을 불러오지 못했어요.'),
          ),
        );
      }
    }
  }

  /// 지금 보이는 장을 PNG 로 찍는다.
  Future<XFile> _captureCurrent(String name) async {
    final boundary =
        _captureKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    // 가로 1080px 로 맞춘다(9:16 판이면 1080×1920).
    final image = await boundary.toImage(
      pixelRatio: 1080 / boundary.size.width,
    );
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
        // 닫기 버튼을 둔다 — 전체 화면 다이얼로그라 iOS 에선 뒤로 밀기가 안 되고,
        // 네트워크가 느리면 20초 가까이 빠져나갈 길이 없었다.
        _LoadState.loading => SafeArea(
          child: Stack(
            children: [
              const Center(
                child: CircularProgressIndicator(color: AppColors.pureWhite),
              ),
              Positioned(
                top: 4,
                right: 8,
                child: IconButton(
                  tooltip: '닫기',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close_rounded),
                  color: AppColors.pureWhite,
                ),
              ),
            ],
          ),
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
          onCancel: _setupDone ? _cancelSetup : null,
        ),
        _LoadState.ready => _buildStory(context),
      },
    );
  }

  Color _setupAccent() {
    final recap = _recap!;
    return getTeamColor(recap.driver?.teamKo ?? recap.team?.teamKo ?? '');
  }

  /// 공유 이미지의 논리 크기 — 9:16(인스타그램 스토리 1080×1920 의 절반).
  ///
  /// 예전엔 폰 화면 그대로(대개 9:19.5~9:21) 찍어서 스토리에 올리면 위아래가
  /// 잘렸다(2026-12 제보). 내보낼 때만 이 고정 판에 다시 그려서 찍는다 — 폰 크기와
  /// 무관하게 같은 이미지가 나오고, 작은 폰에서 빽빽하던 문제도 같이 사라진다.
  static const Size _shareCanvas = Size(540, 960);

  /// 내보내는 동안에는 [page] 를 9:16 판에 그리고 화면엔 줄여서 보여 준다.
  Widget _shareFrame(BuildContext context, Widget page) {
    if (!_shareLayout) return page;
    return Center(
      child: FittedBox(
        child: SizedBox.fromSize(
          size: _shareCanvas,
          child: MediaQuery(
            // 노치·제스처 바 여백은 이미지에 필요 없다.
            data: MediaQuery.of(context).copyWith(
              size: _shareCanvas,
              padding: EdgeInsets.zero,
              viewPadding: EdgeInsets.zero,
            ),
            child: page,
          ),
        ),
      ),
    );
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
            bottom: _index == _stories.length - 1 && !_shareLayout
                ? _lastPageButtonsHeight + MediaQuery.paddingOf(context).bottom
                : 0,
            child: _shareFrame(
              context,
              RepaintBoundary(
                key: _captureKey,
                child: ClipRect(
                  // 장이 옆에서 밀려 들어오고 이전 장은 살짝 밀리며 사라진다. 테스트·
                  // 이미지 내보내기 중에는 즉시 바꾼다(중간 프레임이 찍히면 안 된다).
                  child: AnimatedSwitcher(
                    duration: animate
                        ? const Duration(milliseconds: 420)
                        : Duration.zero,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (current, previous) => Stack(
                      fit: StackFit.expand,
                      children: [...previous, ?current],
                    ),
                    transitionBuilder: (child, animation) {
                      final incoming = child.key == ValueKey<int>(_index);
                      final direction = _forward ? 1.0 : -1.0;
                      final slide = Tween<Offset>(
                        begin: Offset(
                          incoming ? direction : -direction * 0.25,
                          0,
                        ),
                        end: Offset.zero,
                      ).animate(animation);
                      return SlideTransition(
                        position: slide,
                        child: incoming
                            ? child
                            : FadeTransition(opacity: animation, child: child),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey<int>(_index),
                      child: _StoryCanvas(
                        story: story,
                        variant: _index,
                        caption: _footerLabel(),
                        animate: animate,
                        compactTop: _shareLayout,
                        child: KeyedSubtree(
                          key: ValueKey('$_index-$animate'),
                          child: story.builder(context, animate),
                        ),
                      ),
                    ),
                  ),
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
              child: _shareLayout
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
                        // 잘못 고른 사람이 위쪽 작은 아이콘을 못 찾을 수 있어서 끝에서
                        // 한 번 더 길을 열어 둔다. 좁은 화면에서는 통째로 줄인다.
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _lastAction(
                                Icons.refresh_rounded,
                                '다시 고르기',
                                _editSetup,
                              ),
                              _lastAction(
                                Icons.add_photo_alternate_rounded,
                                '사진 바꾸기',
                                _changePhoto,
                              ),
                              _lastAction(
                                Icons.collections_rounded,
                                '모두 저장',
                                () => _share(all: true),
                              ),
                            ],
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
                      color: story.ink,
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
                        color: story.ink,
                      ),
                      IconButton(
                        tooltip: '이 장 공유',
                        onPressed: _sharing ? null : () => _share(),
                        icon: const Icon(Icons.ios_share_rounded, size: 21),
                        color: story.ink,
                      ),
                      IconButton(
                        tooltip: '닫기',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close_rounded, size: 24),
                        color: story.ink,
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

  Widget _lastAction(IconData icon, String label, VoidCallback onPressed) {
    return TextButton.icon(
      onPressed: _sharing ? null : onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.pureWhite.withValues(alpha: 0.88),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
    );
  }

  String _footerLabel() {
    final recap = _recap!;
    // 앱 이름은 서명([RecapBrand])이 크게 찍는다 — 여기는 그 아래 한 줄.
    return recap.isFinal
        ? '${recap.season} 시즌 리캡'
        : '${recap.season} 시즌 리캡 · ${recap.completedRounds}라운드까지';
  }
}

// ─────────────────────────────────────────────────────────────────────────
// 스토리 구성
// ─────────────────────────────────────────────────────────────────────────

class _Story {
  const _Story({
    required this.accent,
    required this.builder,
    this.backdrop = RecapBackdropStyle.glow,
    this.tone = RecapTone.dark,
    this.photo,
    this.credits = const [],
    this.brandLarge = false,
  });

  final Color accent;
  final RecapBackdropStyle backdrop;

  /// 바탕색(검정 / 팀 컬러 단색 / 밝은 종이색) — 넘길 때마다 화면이 달라지게.
  final RecapTone tone;

  Color get ink => recapInkFor(tone, accent);

  /// 장 위쪽에 깔리는 사진(위키미디어 공용, 라이선스 확인분).
  final LicensedImage? photo;

  /// 본문 안에 붙인 사진(폴라로이드)들 — 출처 줄에 함께 찍는다.
  final List<LicensedImage> credits;

  /// 마지막 요약 장: 앱 서명을 크게.
  final bool brandLarge;

  /// [animate] 가 false 면 최종 상태를 바로 그린다(테스트·공유 캡처 안정성).
  final Widget Function(BuildContext context, bool animate) builder;

  Iterable<LicensedImage> get allPhotos => [?photo, ...credits];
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

/// 사진 출처 한 줄: 작가 · 라이선스 · 받아온 곳.
String _credit(LicensedImage photo) {
  final from = photo.sourceUrl.contains('flickr.com')
      ? 'Flickr'
      : 'Wikimedia Commons';
  return '${photo.author} · ${photo.license} · $from';
}

/// "모나코 그랑프리" → "모나코". 도장·칩처럼 좁은 자리에 쓴다.
String _shortGp(String nameKo) => nameKo.replaceAll('그랑프리', '').trim();

/// 서울–부산 왕복 약 800km.
const double _seoulBusanRoundTripKm = 800;

IconData _watchBadgeIcon(String title) => switch (title) {
  '서킷 순례자' => Icons.flight_takeoff_rounded,
  '현장의 증인' => Icons.stadium_rounded,
  '금요일부터 체커기까지' => Icons.all_inclusive_rounded,
  '전 경기 완주' => Icons.sports_score_rounded,
  '새벽반 반장' => Icons.nightlight_round,
  '금요일의 팬' => Icons.event_available_rounded,
  '시즌 개근상' => Icons.workspace_premium_rounded,
  '토요일도 출근' => Icons.timer_rounded,
  '주말의 관람객' => Icons.weekend_rounded,
  '올빼미 관람객' => Icons.dark_mode_rounded,
  _ => Icons.bolt_rounded,
};

IconData _archetypeIcon(String title) => switch (title) {
  '챔피언의 팬' => Icons.emoji_events_rounded,
  '선두의 팬' => Icons.flag_circle_rounded,
  '끝까지 계산기를 든 팬' => Icons.calculate_rounded,
  '승리를 아는 팬' => Icons.military_tech_rounded,
  '그날을 기억하는 팬' => Icons.sports_score_rounded,
  '토요일의 팬' => Icons.timer_rounded,
  '대역전의 목격자' => Icons.rocket_launch_rounded,
  '샴페인 단골' => Icons.celebration_rounded,
  '에이스의 팬' => Icons.star_rounded,
  '역전극 애호가' => Icons.trending_up_rounded,
  '후반전의 팬' => Icons.show_chart_rounded,
  '봄을 기억하는 팬' => Icons.local_florist_rounded,
  '한 끗 차이 수집가' => Icons.looks_4_rounded,
  '꾸준함을 믿는 팬' => Icons.verified_rounded,
  '의리의 팬' => Icons.favorite_rounded,
  '완주를 믿는 팬' => Icons.flag_rounded,
  '첫 포인트를 기다리는 팬' => Icons.hourglass_top_rounded,
  '한 점의 소중함을 아는 팬' => Icons.exposure_plus_1_rounded,
  '언더독의 편' => Icons.shield_rounded,
  _ => Icons.campaign_rounded,
};

String _dateRange(Race race) {
  // "2026-03-27" ~ "2026-03-29" → "2026.03.27 – 29"
  final start = race.startDate.replaceAll('-', '.');
  final end = race.endDate.split('-').last;
  return '$start – $end';
}

/// 순위 막대에 올릴 줄: 상위 4명 + 내 드라이버(이미 안에 있으면 상위 5명).
List<RecapBoardRow> _boardRows(
  List<DriverStanding> standings,
  String driverKo,
) {
  final sorted = [...standings]
    ..sort((a, b) => a.position.compareTo(b.position));
  final mine = sorted.indexWhere((row) => row.driverKo == driverKo);
  if (mine < 0 || sorted.length < 3) return const [];
  final picked = <DriverStanding>[
    ...sorted.take(mine < 5 ? 5 : 4),
    if (mine >= 5) sorted[mine],
  ];
  return [
    for (final row in picked)
      RecapBoardRow(
        position: row.position,
        name: row.driverKo,
        points: row.points,
        color: recapBrightAccent(getTeamColor(row.teamKo)),
        highlight: row.driverKo == driverKo,
      ),
  ];
}

List<_Story> _buildStories(
  SeasonRecap recap,
  WatchRecap? watch,
  List<DriverStanding> standings, [
  File? customPhoto,
]) {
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
  final baseBright = recapBrightAccent(baseAccent);
  // 팀 컬러 단색 장 위의 글자·도형 색.
  final baseOn = recapOnAccent(baseAccent);

  // ── 나의 시즌: 사용자가 직접 고른 관람 기록에서 나오는 장들 ──
  final personal = <_Story>[];
  if (watch != null && watch.racesWatched > 0) {
    final marks = watch.marks;
    personal.add(
      _Story(
        accent: baseAccent,
        builder: (_, animate) => _Page(
          animate: animate,
          children: [
            RecapSticker('나의 시즌', color: baseAccent),
            const SizedBox(height: 14),
            const _Lead('올해 라이브로 챙겨본 시간'),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Center(
                  child: _Anim(
                    animate: animate,
                    builder: (t) => RecapSegmentRing(
                      lit: [for (final mark in marks) mark.watched],
                      color: baseBright,
                      progress: t,
                      child: Padding(
                        padding: const EdgeInsets.all(44),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _CountUp(
                                value: watch.minutesFloor,
                                suffix: '분+',
                                animate: animate,
                                grouped: true,
                                size: 64,
                              ),
                              Text(
                                '약 ${watch.hours}시간',
                                style: TextStyle(
                                  color: AppColors.pureWhite.withValues(
                                    alpha: 0.75,
                                  ),
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _Sub(
              '고리 한 칸이 레이스 하나예요. '
              '${watch.racesTotal}개 중 ${watch.racesWatched}개 레이스를 함께했어요.',
            ),
          ],
        ),
      ),
    );
    // 그랑프리 여권: 챙겨본 곳에 국기 도장.
    personal.add(
      _Story(
        accent: baseAccent,
        backdrop: RecapBackdropStyle.checker,
        // 여권 종이처럼 밝은 장 — 국기 색이 검정 바탕보다 훨씬 또렷하다.
        tone: RecapTone.light,
        builder: (_, animate) => _Page(
          animate: animate,
          children: [
            RecapSticker('GP 패스포트', color: baseAccent),
            const SizedBox(height: 14),
            const _Lead('올해 도장을 찍은 그랑프리'),
            _CountUp(
              value: watch.racesWatched,
              suffix: '곳',
              animate: animate,
              size: 72,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: RecapStampGrid(
                  accent: baseAccent,
                  stamps: [
                    for (final mark in marks)
                      RecapStamp(
                        countryKo: mark.countryKo,
                        label: _shortGp(mark.nameKo),
                        watched: mark.watched,
                        attended: mark.attended,
                        favorite: mark.favorite,
                      ),
                  ],
                ),
              ),
            ),
            if (watch.attendedRaceNames.isNotEmpty)
              _Sub(
                '현장에서 본 그랑프리 ${watch.attendedRaceNames.length}곳 · '
                '${watch.attendedRaceNames.map(_shortGp).take(4).join(', ')}'
                '${watch.attendedRaceNames.length > 4 ? ' 외' : ''}',
              )
            else
              const _Sub('색이 들어온 국기가 챙겨본 레이스예요.'),
          ],
        ),
      ),
    );
    // 직관 인증: 현장에 다녀온 그랑프리마다 티켓 한 장.
    final attendedMarks = [
      for (final mark in marks)
        if (mark.attended) mark,
    ];
    if (attendedMarks.isNotEmpty) {
      final single = attendedMarks.length == 1 ? attendedMarks.first : null;
      final singlePhoto = single == null
          ? null
          : racePhotoByRaceId[single.raceId];
      Widget ticket(RecapRaceMark mark, int i) {
        final race = getRaceById(mark.raceId);
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: RecapTicket(
            countryKo: mark.countryKo,
            title: mark.nameKo,
            subtitle: race == null ? '' : '${race.circuitKo} · ${race.cityKo}',
            date: race == null ? '' : _dateRange(race),
            stub: race?.roundLabel ?? '',
            accent: baseAccent,
            // 여러 장이면 번갈아 기울여 겹쳐 놓은 티켓 더미처럼.
            angle: single != null ? -0.03 : (i.isEven ? -0.025 : 0.02),
          ),
        );
      }

      personal.add(
        _Story(
          accent: baseAccent,
          backdrop: RecapBackdropStyle.stripes,
          credits: [?singlePhoto],
          builder: (_, animate) => _Page(
            animate: animate,
            children: [
              RecapSticker('직관 인증', color: baseAccent),
              const SizedBox(height: 14),
              const _Lead('올해 서킷에서 직접 본 그랑프리'),
              _CountUp(
                value: attendedMarks.length,
                suffix: '곳',
                animate: animate,
                size: 72,
              ),
              if (single != null) ...[
                Expanded(
                  child: _RaceVisual(
                    raceId: single.raceId,
                    photo: singlePhoto,
                    caption:
                        getRaceById(single.raceId)?.circuitKo ?? single.nameKo,
                  ),
                ),
                ticket(single, 0),
              ] else
                Expanded(
                  child: _Fit(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 5장까지만 — 더 쌓으면 줄어들어 글자를 읽을 수 없다.
                        for (var i = 0; i < attendedMarks.length && i < 5; i++)
                          ticket(attendedMarks[i], i),
                        if (attendedMarks.length > 5)
                          Text(
                            '외 ${attendedMarks.length - 5}곳 더',
                            style: const TextStyle(
                              color: AppColors.pureWhite,
                              fontSize: 20,
                              fontWeight: recapHeavy,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              const _Sub('화면이 아니라 현장에서. 그 소리는 가 본 사람만 알아요.'),
            ],
          ),
        ),
      );
    }
    if (watch.dawnRaces > 0) {
      final dawn = [
        for (final mark in marks)
          if (mark.watched && mark.dawn) mark,
      ];
      personal.add(
        _Story(
          accent: baseAccent,
          backdrop: RecapBackdropStyle.night,
          builder: (_, animate) => _Page(
            animate: animate,
            children: [
              RecapSticker('새벽을 지킨 횟수', color: AppColors.pureWhite),
              const SizedBox(height: 14),
              const _Lead('모두가 잠든 시간에 깨어 있던 레이스'),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _CountUp(
                    value: watch.dawnRaces,
                    suffix: '번',
                    animate: animate,
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.nightlight_round,
                    size: 84,
                    color: Color(0xFFFFF3C4),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: _Fit(
                    alignment: Alignment.topCenter,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final mark in dawn)
                          _DawnRow(
                            countryKo: mark.countryKo,
                            name: _shortGp(mark.nameKo),
                            time: mark.startTime,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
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
        backdrop: RecapBackdropStyle.grid,
        tone: RecapTone.solid,
        builder: (_, animate) => _Page(
          animate: animate,
          children: [
            RecapSticker('함께 달린 거리', color: baseOn),
            const SizedBox(height: 14),
            const _Lead('챙겨본 레이스의 주행 거리'),
            _CountUp(
              value: watch.distanceKm.round(),
              suffix: 'km',
              animate: animate,
              grouped: true,
              size: 72,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: _Anim(
                  animate: animate,
                  ms: 2200,
                  builder: (t) => RecapRoad(
                    color: baseOn,
                    from: '서울',
                    to: '부산',
                    progress: t,
                  ),
                ),
              ),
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
    final favoriteId = watch.favoriteRaceId;
    if (favoriteId != null && watch.favoriteRaceKo != null) {
      final favoritePhoto = racePhotoByRaceId[favoriteId];
      final favoriteRace = getRaceById(favoriteId);
      personal.add(
        _Story(
          accent: baseAccent,
          backdrop: RecapBackdropStyle.rings,
          credits: [?favoritePhoto],
          builder: (_, animate) => _Page(
            animate: animate,
            children: [
              RecapSticker('내가 고른 순간', color: baseAccent),
              const SizedBox(height: 14),
              const _Lead('나의 올해의 레이스'),
              Expanded(
                child: _RaceVisual(
                  raceId: favoriteId,
                  photo: favoritePhoto,
                  caption: favoriteRace?.circuitKo ?? watch.favoriteRaceKo!,
                ),
              ),
              _RaceTitle(
                countryKo: favoriteRace?.countryKo ?? '',
                name: watch.favoriteRaceKo!,
              ),
              if (favoriteRace != null)
                _Sub('${favoriteRace.circuitKo} · ${favoriteRace.cityKo}'),
            ],
          ),
        ),
      );
    }
    personal.add(
      _Story(
        accent: baseAccent,
        backdrop: RecapBackdropStyle.rings,
        tone: RecapTone.solid,
        builder: (_, animate) => _Page(
          animate: animate,
          children: [
            RecapSticker('나의 관람 유형', color: baseOn),
            Expanded(
              child: Center(
                child: _Pop(
                  animate: animate,
                  child: RecapEmblem(
                    icon: _watchBadgeIcon(watch.badgeTitle),
                    color: baseOn,
                    iconColor: baseAccent,
                  ),
                ),
              ),
            ),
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
    final bright = recapBrightAccent(accent);
    final mark = driverCodeByNameKo[driver.driverKo] ?? '';
    stories.add(
      _Story(
        accent: accent,
        photo: driverPhoto,
        backdrop: RecapBackdropStyle.rings,
        builder: (_, animate) => _Page(
          animate: animate,
          children: [
            if (driverPhoto == null)
              Expanded(child: Center(child: _Outline(mark, size: 150)))
            else
              const Spacer(),
            _Outline('$season', size: 92),
            const SizedBox(height: 2),
            RecapSticker('시즌 리캡$scope', color: accent),
            const SizedBox(height: 16),
            const _Lead('올해 당신의 드라이버는'),
            _Hero(driver.driverKo),
            _TeamLine(
              color: bright,
              text: '${driver.teamKo} · ${driver.races}경기를 함께했어요',
            ),
          ],
        ),
      ),
    );
    stories.addAll(personal);
    final board = _boardRows(standings, driver.driverKo);
    stories.add(
      _Story(
        accent: accent,
        backdrop: RecapBackdropStyle.grid,
        credits: [?driverPhoto],
        builder: (_, animate) => _Page(
          animate: animate,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RecapSticker('챔피언십', color: accent),
                const Spacer(),
                // 표지에 쓴 사진을 팀 컬러 스티커로 다시 쓴다.
                if (driverPhoto != null)
                  RecapPhotoSticker(
                    image: driverPhoto,
                    size: 104,
                    tint: bright,
                  ),
              ],
            ),
            SizedBox(height: driverPhoto == null ? 14 : 0),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (driver.position != null)
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _Lead('드라이버 순위'),
                        _CountUp(
                          value: driver.position!,
                          suffix: '위',
                          animate: animate,
                          fromHigh: true,
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Lead('시즌 포인트'),
                      _CountUp(
                        value: driver.points.round(),
                        suffix: '점',
                        animate: animate,
                        size: driver.position == null ? 104 : 56,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (board.isEmpty)
              const Spacer()
            else
              Expanded(
                child: _Fit(
                  child: _Anim(
                    animate: animate,
                    ms: 1100,
                    builder: (t) => RecapLeaderboard(rows: board, progress: t),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    stories.add(
      _Story(
        accent: accent,
        tone: RecapTone.light,
        backdrop: RecapBackdropStyle.stripes,
        builder: (_, animate) => _Page(
          animate: animate,
          children: [
            RecapSticker('숫자로 본 시즌', color: accent),
            const SizedBox(height: 14),
            _Lead('${driver.driverKo}의 ${driver.races}경기'),
            Expanded(
              child: _Fit(
                child: RecapTiles(
                  accent: accent,
                  tiles: [
                    RecapTile(
                      label: '우승',
                      value: '${driver.wins}',
                      icon: Icons.emoji_events_rounded,
                      filled: true,
                    ),
                    RecapTile(
                      label: '포디움',
                      value: '${driver.podiums}',
                      icon: Icons.celebration_rounded,
                    ),
                    RecapTile(
                      label: '폴 포지션',
                      value: '${driver.poles}',
                      icon: Icons.timer_rounded,
                    ),
                    RecapTile(
                      label: '포인트 피니시',
                      value: '${driver.pointsFinishes}',
                      icon: Icons.add_circle_rounded,
                    ),
                    RecapTile(
                      label: '리타이어',
                      value: '${driver.retirements}',
                      icon: Icons.warning_rounded,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (driver.lines.length >= 3) {
      stories.add(
        _Story(
          accent: accent,
          builder: (_, animate) => _Page(
            animate: animate,
            children: [
              RecapSticker('시즌 한눈에', color: accent),
              const SizedBox(height: 14),
              const _Lead('레이스마다 받아 든 성적'),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: RecapResultGrid(
                    accent: accent,
                    results: [
                      for (final line in driver.lines)
                        RecapResult(
                          countryKo: getRaceById(line.raceId)?.countryKo ?? '',
                          label: getRaceById(line.raceId)?.roundLabel ?? '',
                          finish: line.finish,
                          classified: line.classified,
                          scored: line.points > 0,
                        ),
                    ],
                  ),
                ),
              ),
              _Legend(
                items: [
                  (AppColors.pureWhite, '우승'),
                  (accent, '포디움'),
                  (AppColors.pureWhite.withValues(alpha: 0.2), '포인트'),
                ],
              ),
            ],
          ),
        ),
      );
    }
    final best = driver.bestFinish;
    final comeback = driver.bestComeback;
    if (best != null) {
      final bestPhoto = racePhotoByRaceId[best.raceId];
      final bestRace = getRaceById(best.raceId);
      stories.add(
        _Story(
          accent: accent,
          backdrop: RecapBackdropStyle.checker,
          credits: [?bestPhoto],
          builder: (_, animate) => _Page(
            animate: animate,
            children: [
              RecapSticker('최고의 순간', color: accent),
              const SizedBox(height: 14),
              const _Lead('가장 높이 올라간 레이스'),
              Expanded(
                child: _RaceVisual(
                  raceId: best.raceId,
                  photo: bestPhoto,
                  caption: bestRace?.circuitKo ?? best.nameKo,
                  badge: 'P${best.finish}',
                  badgeColor: accent,
                ),
              ),
              _RaceTitle(
                countryKo: bestRace?.countryKo ?? '',
                name: best.nameKo,
              ),
              _Sub('${best.finish}위로 체커기를 받았어요'),
              if (comeback != null) ...[
                const SizedBox(height: 10),
                _Comeback(
                  line: comeback,
                  color: bright,
                  sameRace: comeback.raceId == best.raceId,
                ),
              ],
            ],
          ),
        ),
      );
    }
    if (driver.cumulativePoints.length >= 3) {
      stories.add(
        _Story(
          accent: accent,
          builder: (_, animate) => _Page(
            animate: animate,
            children: [
              RecapSticker('시즌 흐름', color: accent),
              const SizedBox(height: 14),
              const _Lead('한 경기씩 쌓아 올린 포인트'),
              _CountUp(
                value: driver.points.round(),
                suffix: '점',
                animate: animate,
                size: 72,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: _Anim(
                    animate: animate,
                    ms: 1800,
                    builder: (t) => RecapPointsChart(
                      values: driver.cumulativePoints,
                      color: bright,
                      progress: t,
                    ),
                  ),
                ),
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
    final teammatePhoto = h2h == null
        ? null
        : driverProfilesByCode[driverCodeByNameKo[h2h.teammateKo]]?.image;
    if (h2h != null && h2h.raceWins + h2h.raceLosses > 0) {
      stories.add(
        _Story(
          accent: accent,
          backdrop: RecapBackdropStyle.grid,
          credits: [?driverPhoto, ?teammatePhoto],
          builder: (_, animate) => _Page(
            animate: animate,
            children: [
              RecapSticker('팀메이트 맞대결', color: accent),
              const SizedBox(height: 18),
              // 테스트·접근성용으로 한 줄 문장도 그대로 둔다.
              _Lead('${driver.driverKo} vs ${h2h.teammateKo}'),
              Expanded(
                child: _Fit(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _DuelNames(
                        left:
                            driverCodeByNameKo[driver.driverKo] ??
                            driver.driverKo,
                        right:
                            driverCodeByNameKo[h2h.teammateKo] ??
                            h2h.teammateKo,
                        color: bright,
                        leftPhoto: driverPhoto,
                        rightPhoto: teammatePhoto,
                      ),
                      const SizedBox(height: 26),
                      _Anim(
                        animate: animate,
                        builder: (t) => RecapDuelBar(
                          label: '레이스',
                          wins: h2h.raceWins,
                          losses: h2h.raceLosses,
                          color: bright,
                          progress: t,
                        ),
                      ),
                      if (h2h.hasQualifying) ...[
                        const SizedBox(height: 26),
                        _Anim(
                          animate: animate,
                          builder: (t) => RecapDuelBar(
                            label: '퀄리파잉',
                            wins: h2h.qualifyingWins,
                            losses: h2h.qualifyingLosses,
                            color: bright,
                            progress: t,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    stories.add(
      _Story(
        accent: accent,
        backdrop: RecapBackdropStyle.rings,
        tone: RecapTone.light,
        builder: (_, animate) => _Page(
          animate: animate,
          children: [
            RecapSticker('당신의 팬 유형', color: accent),
            Expanded(
              child: Center(
                child: _Pop(
                  animate: animate,
                  child: RecapEmblem(
                    icon: _archetypeIcon(driver.archetype.title),
                    color: accent,
                  ),
                ),
              ),
            ),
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
    final bright = recapBrightAccent(accent);
    final mark = teamCode(team.teamKo);
    stories.add(
      _Story(
        accent: accent,
        photo: teamPhoto,
        backdrop: RecapBackdropStyle.stripes,
        builder: (_, animate) => _Page(
          animate: animate,
          children: [
            if (teamPhoto == null)
              Expanded(child: Center(child: _Outline(mark, size: 150)))
            else
              const Spacer(),
            RecapSticker(
              driver == null ? '$season 시즌 리캡$scope' : 'MY TEAM',
              color: accent,
            ),
            const SizedBox(height: 16),
            const _Lead('올해 당신의 팀은'),
            _Hero(team.teamKo),
            _TeamLine(
              color: bright,
              text: [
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
        backdrop: RecapBackdropStyle.checker,
        builder: (_, animate) => _Page(
          animate: animate,
          children: [
            RecapSticker('팀의 시즌', color: accent),
            const SizedBox(height: 14),
            _Lead('${team.teamKo}의 한 해'),
            Expanded(
              child: _Fit(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RecapTiles(
                      accent: accent,
                      tiles: [
                        RecapTile(
                          label: '우승',
                          value: '${team.wins}',
                          icon: Icons.emoji_events_rounded,
                          filled: true,
                        ),
                        RecapTile(
                          label: '포디움',
                          value: '${team.podiums}',
                          icon: Icons.celebration_rounded,
                        ),
                        RecapTile(
                          label: '더블 포디움',
                          value: '${team.doublePodiums}',
                          icon: Icons.looks_two_rounded,
                        ),
                        RecapTile(
                          label: '두 차 모두 포인트',
                          value: '${team.doublePointsFinishes}',
                          icon: Icons.add_circle_rounded,
                        ),
                      ],
                    ),
                    if (team.drivers.length >= 2)
                      _Share(
                        drivers: team.drivers.take(2).toList(),
                        color: bright,
                      ),
                  ],
                ),
              ),
            ),
            if (team.bestWeekend != null && team.bestWeekendPoints > 0)
              _Sub(
                '최고의 주말은 ${team.bestWeekend} — ${_points(team.bestWeekendPoints)}점을 챙겼어요',
              ),
          ],
        ),
      ),
    );
  }

  if (driver == null) stories.addAll(personal);

  // 마지막 장: 드라이버·팀·관람 기록을 한 장에 — 공유용 포스터.
  // 음악 앱 리캡의 공유 카드처럼 "큰 사진 + 이름 + 큰 숫자 둘 + 짧은 목록"으로
  // 줄였다. 작은 칸을 여럿 늘어놓으면 SNS 썸네일에서 아무것도 안 읽힌다.
  final summaryPhoto = driverPhoto ?? teamPhoto;
  final hasWatch = watch != null && watch.racesWatched > 0;
  stories.add(
    _Story(
      accent: baseAccent,
      // 내 사진을 넣었으면 출처 줄을 찍지 않는다(위키미디어 사진이 아니다).
      credits: [if (customPhoto == null) ?summaryPhoto],
      brandLarge: true,
      builder: (_, animate) => _SummaryPoster(
        sticker: '나의 $season 시즌$scope',
        role: driver != null ? 'MY DRIVER' : 'MY TEAM',
        name: driver?.driverKo ?? team!.teamKo,
        line: [
          if (driver?.position != null) '챔피언십 ${driver!.position}위',
          if (driver != null) '${_points(driver.points)}점',
          if (driver != null && team != null) 'MY TEAM ${team.teamKo}',
          if (driver == null && team?.position != null)
            '컨스트럭터 ${team!.position}위',
          if (driver == null && team != null) '${_points(team.points)}점',
        ].join(' · '),
        mark: driver != null
            ? (driverCodeByNameKo[driver.driverKo] ?? '')
            : teamCode(team!.teamKo),
        rank: driver?.position ?? team?.position,
        accent: baseAccent,
        bright: baseBright,
        photo: summaryPhoto,
        customPhoto: customPhoto,
        attended: hasWatch ? watch.attendedRaceNames.length : 0,
        bigs: [
          if (hasWatch) ...[
            ('라이브로 챙겨본 시간', '${_thousands(watch.minutesFloor)}분+'),
            ('챙겨본 레이스', '${watch.racesWatched} / ${watch.racesTotal}'),
          ] else ...[
            ('우승', '${driver?.wins ?? team!.wins}'),
            ('포디움', '${driver?.podiums ?? team!.podiums}'),
          ],
        ],
        tiles: [
          if (driver != null)
            RecapTile(
              label: '팬 유형',
              value: driver.archetype.title,
              icon: _archetypeIcon(driver.archetype.title),
            ),
          if (hasWatch)
            RecapTile(
              label: '관람 유형',
              value: watch.badgeTitle,
              icon: _watchBadgeIcon(watch.badgeTitle),
            ),
          if (hasWatch && watch.favoriteRaceKo != null)
            RecapTile(
              label: '올해의 레이스',
              value: _shortGp(watch.favoriteRaceKo!),
              icon: Icons.star_rounded,
            ),
          if (hasWatch)
            RecapTile(
              label: '우승 · 포디움',
              value:
                  '${driver?.wins ?? team!.wins} · ${driver?.podiums ?? team!.podiums}',
              icon: Icons.emoji_events_rounded,
            ),
        ],
        note: [
          if (hasWatch && watch.dawnRaces > 0) '새벽을 지킨 레이스 ${watch.dawnRaces}번',
          // 직관은 사진 위 도장으로 따로 찍는다 — 여기선 어디였는지를 적는다.
          if (hasWatch && watch.attendedRaceNames.isNotEmpty)
            '직관 ${watch.attendedRaceNames.map(_shortGp).take(3).join(', ')}'
                '${watch.attendedRaceNames.length > 3 ? ' 외 ${watch.attendedRaceNames.length - 3}곳' : ''}',
        ].join('  ·  '),
        marks: hasWatch ? watch.marks : const [],
      ),
    ),
  );
  return stories;
}

// ─────────────────────────────────────────────────────────────────────────
// 그리기 부품
// ─────────────────────────────────────────────────────────────────────────

/// 마지막 요약 장 — SNS 에 올라갈 포스터.
class _SummaryPoster extends StatelessWidget {
  const _SummaryPoster({
    required this.sticker,
    required this.role,
    required this.name,
    required this.line,
    required this.mark,
    required this.accent,
    required this.bright,
    required this.bigs,
    required this.tiles,
    this.rank,
    this.photo,
    this.customPhoto,
    this.attended = 0,
    this.note = '',
    this.marks = const [],
  });

  /// 직관한 그랑프리 수. 1 이상이면 사진 위에 "직관 인증" 도장을 찍는다.
  final int attended;

  /// 사용자가 직접 넣은 사진 — 있으면 [photo] 대신 쓴다.
  final File? customPhoto;

  final String sticker;

  /// "MY DRIVER" / "MY TEAM" — 이름만 있으면 누구의 무엇인지 알 수 없다.
  final String role;
  final String name;
  final String line;

  /// 사진이 없을 때 대신 크게 찍는 약어.
  final String mark;
  final int? rank;
  final Color accent;
  final Color bright;
  final LicensedImage? photo;

  /// 가장 크게 보여 줄 숫자 둘(왼쪽은 팀 컬러 칸, 오른쪽은 흰 칸).
  final List<(String, String)> bigs;
  final List<RecapTile> tiles;
  final String note;
  final List<RecapRaceMark> marks;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 사진을 뺀 나머지 높이를 어림해서, 남는 만큼을 사진에 준다(화면이 길수록·
        // 내보낼 때일수록 사진이 커진다).
        final rows = (tiles.length / 2).ceil();
        final fixed =
            10 +
            96 +
            rows * 66.0 +
            (note.isEmpty ? 0 : 30) +
            (marks.isEmpty ? 0 : 34);
        final photoHeight = (constraints.maxHeight - fixed).clamp(150.0, 520.0);
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: constraints.maxWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: photoHeight, child: _card()),
                const SizedBox(height: 10),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < bigs.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: _big(bigs[i], filled: i == 0)),
                      ],
                    ],
                  ),
                ),
                if (tiles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  RecapTiles(accent: accent, compact: true, tiles: tiles),
                ],
                if (note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      note,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.pureWhite.withValues(alpha: 0.85),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (marks.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    // 챙겨본 그랑프리 국기 띠 — 여권 도장의 축소판.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final mark in marks)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 1.5,
                              ),
                              child: RecapFlag(
                                countryKo: mark.countryKo,
                                size: 16,
                                dimmed: !mark.watched,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _card() {
    final photo = this.photo;
    final custom = customPhoto;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (custom != null)
            Image.file(
              custom,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => ColoredBox(color: accent),
            )
          else if (photo != null)
            Image.network(
              photo.imageUrl,
              fit: BoxFit.cover,
              alignment: licensedImageAlignment(photo.objectPosition),
              errorBuilder: (_, _, _) => ColoredBox(color: accent),
            )
          else
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [accent, Color.lerp(accent, Colors.black, 0.6)!],
                ),
              ),
              child: Align(
                alignment: const Alignment(0.8, -0.5),
                child: Text(
                  mark,
                  style: TextStyle(
                    color: recapOnAccent(accent).withValues(alpha: 0.22),
                    fontSize: 120,
                    fontWeight: recapHeavy,
                    letterSpacing: -4,
                    height: 1.0,
                  ),
                ),
              ),
            ),
          // 이름이 사진 위에서도 읽히게 아래쪽을 어둡게 덮는다.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x00000000),
                  Color(0x22000000),
                  Color(0xE6000000),
                ],
                stops: [0, 0.45, 1],
              ),
            ),
          ),
          Positioned(
            left: 12,
            top: 14,
            child: RecapSticker(sticker, color: accent),
          ),
          if (rank != null)
            Positioned(
              right: 12,
              top: 10,
              child: Transform.rotate(
                angle: 0.07,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.pureWhite,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'P$rank',
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 30,
                      fontWeight: recapHeavy,
                      height: 1.1,
                      letterSpacing: -1,
                    ),
                  ),
                ),
              ),
            ),
          if (attended > 0)
            Positioned(
              right: 14,
              top: 62,
              child: Transform.rotate(
                angle: -0.16,
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent,
                    border: Border.all(color: AppColors.pureWhite, width: 3),
                    boxShadow: const [
                      BoxShadow(color: Color(0x66000000), blurRadius: 10),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '직관 인증',
                        style: TextStyle(
                          color: recapOnAccent(accent),
                          fontSize: 11.5,
                          fontWeight: recapStrong,
                          letterSpacing: 0.4,
                        ),
                      ),
                      Text(
                        '$attended곳',
                        style: TextStyle(
                          color: recapOnAccent(accent),
                          fontSize: 26,
                          fontWeight: recapHeavy,
                          height: 1.05,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // 팀 컬러 글씨는 같은 색 차 사진 위에서 묻힌다 — 흰 딱지에 검정 글씨로.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.pureWhite,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    role,
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 11.5,
                      fontWeight: recapStrong,
                      letterSpacing: 1.2,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    name,
                    maxLines: 1,
                    style: const TextStyle(
                      color: AppColors.pureWhite,
                      fontSize: 46,
                      fontWeight: recapHeavy,
                      height: 1.12,
                      letterSpacing: -1,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.pureWhite.withValues(alpha: 0.9),
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _big((String, String) item, {required bool filled}) {
    final (label, value) = item;
    final background = filled ? accent : AppColors.pureWhite;
    final foreground = filled ? recapOnAccent(accent) : Colors.black;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foreground.withValues(alpha: 0.75),
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                color: foreground,
                fontSize: 40,
                fontWeight: recapHeavy,
                height: 1.1,
                letterSpacing: -1.2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 한 장의 틀: 배경 도형 + (선택) 위쪽 사진 + 본문 + 사진 출처 + 앱 서명.
/// 밝은 팀 컬러(하스 등)에서도 흰 글자가 읽히도록 색을 면 전체에 깔지 않는다.
class _StoryCanvas extends StatelessWidget {
  const _StoryCanvas({
    required this.story,
    required this.caption,
    required this.child,
    this.variant = 0,
    this.animate = false,
    this.compactTop = false,
  });

  final _Story story;

  /// 이미지로 내보낼 때: 위쪽 진행 막대·버튼 자리를 비워 둘 필요가 없다(그대로
  /// 두면 공유 이미지 위에 빈 띠가 생긴다).
  final bool compactTop;

  /// true 면 사진이 천천히 다가온다(켄 번스).
  final bool animate;

  /// 앱 서명 아래 한 줄("2026 시즌 리캡 · 22라운드까지").
  final String caption;
  final Widget child;
  final int variant;

  @override
  Widget build(BuildContext context) {
    final photo = story.photo;
    final credits = story.allPhotos.toList();
    final ink = story.ink;
    return RecapInk(
      ink: ink,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RecapBackdrop(
            accent: story.accent,
            style: story.backdrop,
            variant: variant,
            tone: story.tone,
          ),
          if (photo != null)
            Align(
              alignment: Alignment.topCenter,
              child: FractionallySizedBox(
                // 사진이 화면 위쪽 절반 남짓을 차지한다.
                heightFactor: 0.58,
                widthFactor: 1,
                child: ShaderMask(
                  // 아래로 갈수록 검정에 녹아들게 해서 글자가 사진 위에 얹히지 않게 한다.
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0, 0.5, 1],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: _KenBurns(
                    animate: animate,
                    child: Image.network(
                      photo.imageUrl,
                      fit: BoxFit.cover,
                      alignment: licensedImageAlignment(photo.objectPosition),
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          SafeArea(
            child: Padding(
              // 내보낼 때는 인스타그램 스토리의 위 프로필 줄·아래 답장 칸에 글자가
              // 가리지 않도록 위아래를 넉넉히 비운다(배경은 끝까지 채운다).
              padding: compactTop
                  ? const EdgeInsets.fromLTRB(28, 96, 28, 76)
                  : const EdgeInsets.fromLTRB(24, 92, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: child),
                  if (credits.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      // CC BY / BY-SA 사진은 작가와 라이선스를 함께 밝혀야 한다. 공유
                      // 이미지에도 남도록 버튼이 아니라 글자로 찍는다.
                      child: Text(
                        // 리캡은 사진을 잘라 쓰고 색을 입힌다 — CC BY/BY-SA 는 변경
                        // 사실도 밝히라고 요구한다. 두 장을 쓰는 장(맞대결)에서 출처가
                        // 잘리지 않게 세 줄까지 허용한다.
                        '사진(편집) ${credits.map(_credit).join(' / ')}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: ink.withValues(alpha: 0.5),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                        ),
                      ),
                    ),
                  SizedBox(height: story.brandLarge ? 14 : 12),
                  // 공유된 이미지가 어느 앱에서 나왔는지 — 아이콘과 이름을 가운데에.
                  RecapBrand(caption: caption, large: story.brandLarge),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 사진이 7초 동안 아주 천천히 커진다 — 멈춰 있는 사진에 숨을 불어넣는다.
class _KenBurns extends StatelessWidget {
  const _KenBurns({required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!animate) return child;
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1.0, end: 1.09),
        duration: const Duration(seconds: 7),
        curve: Curves.easeOut,
        builder: (_, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: child,
      ),
    );
  }
}

class _ProgressBars extends StatelessWidget {
  const _ProgressBars({
    required this.count,
    required this.index,
    required this.value,
    this.color = AppColors.pureWhite,
  });

  /// 그 장의 글자색(밝은 장에서는 검정).
  final Color color;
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
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.25),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 장 본문. 고정 높이 자식은 위에서부터 차례로 떠오르고, [Expanded]/[Spacer] 는
/// 남는 높이를 가져간다(그림 자리) — 화면이 작아도 글이 잘리지 않게 그림이 줄어든다.
class _Page extends StatelessWidget {
  const _Page({required this.children, required this.animate});

  final List<Widget> children;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    var order = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final child in children)
          if (child is Flexible || child is Spacer)
            child
          else
            _Reveal(order: order++, animate: animate, child: child),
      ],
    );
  }
}

class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.order,
    required this.animate,
    required this.child,
  });

  final int order;
  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!animate) return child;
    final delay = order * 110;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 450 + delay),
      curve: Interval(delay / (450 + delay), 1, curve: Curves.easeOutCubic),
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 18),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// 0→1 로 진행하는 그림용 애니메이션. [animate] 가 false 면 완성된 그림.
class _Anim extends StatelessWidget {
  const _Anim({required this.animate, required this.builder, this.ms = 1400});

  final bool animate;
  final int ms;
  final Widget Function(double t) builder;

  @override
  Widget build(BuildContext context) {
    if (!animate) return builder(1);
    const delay = 250;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: ms + delay),
      curve: Interval(delay / (ms + delay), 1, curve: Curves.easeOutCubic),
      builder: (_, t, _) => builder(t),
    );
  }
}

/// 배지가 툭 튀어나오는 등장.
class _Pop extends StatelessWidget {
  const _Pop({required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!animate) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.elasticOut,
      builder: (_, t, child) => Transform.rotate(
        angle: (1 - t) * -0.5,
        child: Transform.scale(scale: 0.4 + 0.6 * t, child: child),
      ),
      child: child,
    );
  }
}

/// 주어진 폭은 그대로 쓰고, 높이가 모자라면 통째로 줄인다.
class _Fit extends StatelessWidget {
  const _Fit({required this.child, this.alignment = Alignment.center});

  final Widget child;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: SizedBox(width: constraints.maxWidth, child: child),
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
          color: RecapInk.of(context).withValues(alpha: 0.85),
          fontSize: 18,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      // 긴 이름(가브리엘 보르톨레토)은 줄이지 않고 한 줄에 맞게 축소한다 — 두 줄로
      // 꺾이면 장마다 높이가 달라진다.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
            color: RecapInk.of(context),
            fontSize: 54,
            fontWeight: recapHeavy,
            height: 1.15,
            letterSpacing: -0.8,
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
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        text,
        style: TextStyle(
          color: RecapInk.of(context).withValues(alpha: 0.78),
          fontSize: 15.5,
          fontWeight: FontWeight.w500,
          height: 1.45,
        ),
      ),
    );
  }
}

/// 속이 빈 큰 글자(2026, TLA). 사진·배경 위에 겹쳐 포스터처럼 보이게 한다.
class _Outline extends StatelessWidget {
  const _Outline(this.text, {required this.size});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontSize: size,
          fontWeight: recapHeavy,
          height: 1.0,
          letterSpacing: -3,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = RecapInk.of(context).withValues(alpha: 0.9),
        ),
      ),
    );
  }
}

/// 팀 컬러 세로 줄 + 한 줄 설명.
class _TeamLine extends StatelessWidget {
  const _TeamLine({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 5,
          height: 20,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: RecapInk.of(context).withValues(alpha: 0.85),
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _DawnRow extends StatelessWidget {
  const _DawnRow({required this.countryKo, required this.name, this.time});

  final String countryKo;
  final String name;

  /// "04:00" 형식의 한국 시간.
  final String? time;

  @override
  Widget build(BuildContext context) {
    final parts = time?.split(':');
    final hour = parts == null ? null : int.tryParse(parts.first);
    final label = hour == null || parts!.length < 2
        ? null
        : '새벽 $hour:${parts[1]}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 9, 14, 9),
      decoration: BoxDecoration(
        color: AppColors.pureWhite.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          RecapFlag(countryKo: countryKo, size: 30),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.pureWhite,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (label != null)
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFFFFF3C4),
                fontSize: 15,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }
}

/// 그랑프리 한 곳의 그림: 서킷 지도 + (있으면) 현장 사진 + (있으면) 순위 딱지.
class _RaceVisual extends StatelessWidget {
  const _RaceVisual({
    required this.raceId,
    required this.caption,
    this.photo,
    this.badge,
    this.badgeColor,
  });

  final String raceId;
  final String caption;
  final LicensedImage? photo;
  final String? badge;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final photoWidth = (constraints.maxWidth * 0.5).clamp(120.0, 190.0);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              // 사진이 있으면 지도를 왼쪽 위로 밀어 겹치는 면적을 줄인다.
              right: photo == null ? 0 : constraints.maxWidth * 0.18,
              bottom: photo == null ? 0 : constraints.maxHeight * 0.12,
              child: RecapCircuit(raceId: raceId, color: AppColors.pureWhite),
            ),
            if (photo != null)
              Positioned(
                right: 2,
                bottom: 6,
                width: photoWidth,
                child: RecapPolaroid(image: photo!, caption: caption),
              ),
            if (badge != null)
              Positioned(
                left: 0,
                bottom: 4,
                child: Transform.rotate(
                  angle: -0.09,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor ?? AppColors.pureWhite,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      badge!,
                      style: TextStyle(
                        color: recapOnAccent(badgeColor ?? AppColors.pureWhite),
                        fontSize: 44,
                        fontWeight: FontWeight.w700,
                        height: 1.05,
                        letterSpacing: -1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 국기 + 그랑프리 이름.
class _RaceTitle extends StatelessWidget {
  const _RaceTitle({required this.countryKo, required this.name});

  final String countryKo;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          if (countryKo.isNotEmpty) ...[
            RecapFlag(countryKo: countryKo, size: 34),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                name,
                maxLines: 1,
                style: const TextStyle(
                  color: AppColors.pureWhite,
                  fontSize: 34,
                  fontWeight: recapStrong,
                  height: 1.15,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "퀄리파잉 12위 → 레이스 5위" 를 화살표 그림으로.
class _Comeback extends StatelessWidget {
  const _Comeback({
    required this.line,
    required this.color,
    required this.sameRace,
  });

  final RecapRaceLine line;
  final Color color;
  final bool sameRace;

  @override
  Widget build(BuildContext context) {
    Widget box(String label, String value, {bool strong = false}) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppColors.pureWhite.withValues(alpha: 0.6),
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: strong
                ? AppColors.pureWhite
                : AppColors.pureWhite.withValues(alpha: 0.7),
            fontSize: 24,
            fontWeight: FontWeight.w700,
            height: 1.15,
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.pureWhite.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sameRace ? '이 레이스에서' : '가장 많이 끌어올린 레이스',
                  style: TextStyle(
                    color: AppColors.pureWhite.withValues(alpha: 0.65),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  sameRace ? '${line.gained}계단 상승' : _shortGp(line.nameKo),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.pureWhite,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          box(line.startIsGrid ? '그리드' : '퀄리파잉', 'P${line.start}'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Icon(Icons.trending_up_rounded, color: color, size: 26),
          ),
          box('레이스', 'P${line.finish}', strong: true),
        ],
      ),
    );
  }
}

/// 맞대결 양쪽 이름(TLA). 내 드라이버는 팀 컬러, 상대는 흐리게.
class _DuelNames extends StatelessWidget {
  const _DuelNames({
    required this.left,
    required this.right,
    required this.color,
    this.leftPhoto,
    this.rightPhoto,
  });

  final String left;
  final String right;
  final Color color;
  final LicensedImage? leftPhoto;
  final LicensedImage? rightPhoto;

  @override
  Widget build(BuildContext context) {
    TextStyle style(Color c) => TextStyle(
      color: c,
      fontSize: 60,
      fontWeight: recapHeavy,
      height: 1.0,
      letterSpacing: -2,
    );
    final hasPhotos = leftPhoto != null || rightPhoto != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasPhotos)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // 내 드라이버는 팀 컬러, 상대는 흑백 — 누가 주인공인지 색으로 가른다.
                if (leftPhoto != null)
                  RecapPhotoSticker(image: leftPhoto!, size: 124, tint: color)
                else
                  const SizedBox(width: 124),
                if (rightPhoto != null)
                  RecapPhotoSticker(image: rightPhoto!, size: 104, angle: 0.06)
                else
                  const SizedBox(width: 104),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(left, style: style(color)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.pureWhite,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'VS',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 13,
                    fontWeight: recapStrong,
                  ),
                ),
              ),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  right,
                  style: style(AppColors.pureWhite.withValues(alpha: 0.45)),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.items});

  final List<(Color, String)> items;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (color, label) in items) ...[
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: AppColors.pureWhite.withValues(alpha: 0.75),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 14),
        ],
      ],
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
    this.grouped = false,
    this.size = 104,
  });

  final int value;
  final String suffix;
  final bool animate;
  final bool fromHigh;

  /// 천 단위 쉼표(2,340분).
  final bool grouped;
  final double size;

  @override
  Widget build(BuildContext context) {
    Widget text(int shown) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: grouped ? _thousands(shown) : '$shown'),
            TextSpan(
              text: suffix,
              style: TextStyle(fontSize: size * 0.36, letterSpacing: 0),
            ),
          ],
        ),
        maxLines: 1,
        style: TextStyle(
          color: RecapInk.of(context),
          fontSize: size,
          fontWeight: recapHeavy,
          height: 1.05,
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
    Widget name(TeamRecapDriver d, {required bool right}) => Expanded(
      child: Column(
        crossAxisAlignment: right
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Text(
            d.driverKo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.pureWhite.withValues(alpha: 0.75),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            '${_points(d.points)}점',
            style: const TextStyle(
              color: AppColors.pureWhite,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [name(a, right: false), name(b, right: true)]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: SizedBox(
              height: 14,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: (a.points * 10).round().clamp(1, 1 << 30),
                    child: ColoredBox(color: color),
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    flex: (b.points * 10).round().clamp(1, 1 << 30),
                    child: ColoredBox(
                      color: AppColors.pureWhite.withValues(alpha: 0.3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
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

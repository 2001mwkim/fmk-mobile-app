import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../models/display_time.dart';
import '../data/country_flags.dart';
import '../data/drivers.dart';
import '../data/races.dart';
import '../data/season.dart';
import '../data/standings.dart' as static_standings;
import '../data/team_colors.dart';
import '../data/teams.dart';
import '../models/race.dart';
import '../models/race_session.dart';
import '../models/standing.dart';
import 'live_session_service.dart' show kLiveJsonUrl;
import 'my_picks_controller.dart';
import 'genesis_follow_controller.dart';
import 'race_results_repository.dart';
import 'standings_repository.dart';
import 'wec_widget_payload.dart';

/// 일정 위젯 Provider(과거 토글형 홈 위젯 → 일정 전용으로 분리, 클래스명은 유지).
const String fmkHomeWidgetProviderQualifiedName =
    'kr.formulamagazine.fmk.FmkHomeWidgetProvider';

/// 드라이버 챔피언십 순위 위젯 Provider.
const String fmkStandingsWidgetProviderQualifiedName =
    'kr.formulamagazine.fmk.FmkStandingsWidgetProvider';

/// 컨스트럭터(팀) 챔피언십 순위 위젯 Provider.
const String fmkConstructorStandingsWidgetProviderQualifiedName =
    'kr.formulamagazine.fmk.FmkConstructorStandingsWidgetProvider';

/// MY DRIVER / MY TEAM 위젯(각각 별도 위젯 종류)의 Provider.
const String fmkMyDriverWidgetProviderQualifiedName =
    'kr.formulamagazine.fmk.FmkMyDriverWidgetProvider';
const String fmkMyTeamWidgetProviderQualifiedName =
    'kr.formulamagazine.fmk.FmkMyTeamWidgetProvider';

/// WEC 위젯 2종(일정 · MY WEC TEAM)의 Provider. WEC 팔로우를 켠 기기에서만 내용이
/// 나오고, 끈 기기에선 '앱에서 켜기' 안내를 그린다.
const String fmkWecScheduleWidgetProviderQualifiedName =
    'kr.formulamagazine.fmk.FmkWecScheduleWidgetProvider';
const String fmkWecTeamWidgetProviderQualifiedName =
    'kr.formulamagazine.fmk.FmkWecTeamWidgetProvider';

/// iOS App Group — Runner/FmkWidgets 익스텐션 entitlements 와 문자열로
/// 수동 동기화(ios/Runner/Runner.entitlements, ios/FmkWidgets/*.entitlements).
const String fmkWidgetAppGroupId = 'group.kr.formulamagazine.fmk';

/// iOS WidgetKit kind 문자열 — ios/FmkWidgets/ 의 Widget kind 와 수동 동기화.
/// iOS 는 토글 대신 종류를 나눈다(드라이버/팀 순위가 각각 별도 위젯).
const String fmkHomeWidgetIOSKind = 'FmkHomeWidget';
const String fmkDriverStandingsWidgetIOSKind = 'FmkDriverStandingsWidget';
const String fmkTeamStandingsWidgetIOSKind = 'FmkTeamStandingsWidget';
const String fmkMyDriverWidgetIOSKind = 'FmkMyDriverWidget';
const String fmkMyTeamWidgetIOSKind = 'FmkMyTeamWidget';
const String fmkWecScheduleWidgetIOSKind = 'FmkWecScheduleWidget';
const String fmkWecTeamWidgetIOSKind = 'FmkWecTeamWidget';

/// iOS 전용 분리형 위젯 2종(자동 전환 위젯의 "선택권" 보완 — Android 토글
/// 대응). 라이브 제거 후 FmkHomeWidget 과 동일해져 위젯 번들에서 등록을 해제했다
/// (ios/FmkWidgets/FmkSplitWidgets.swift 주석 참고). 되살릴 때 kind 를 다시 쓴다.
const String fmkScheduleWidgetIOSKind = 'FmkScheduleWidget';

/// 위젯 탭 딥링크 URI(fmkwidget://…) → 하단 탭 인덱스.
/// 인덱스는 app.dart 의 MainShell._screens / BottomNav._items 순서와 1:1
/// (홈 0 · 일정 1 · 순위 2 · 라이브 3). URI 는 Kotlin Provider 들이 만든다.
int? fmkWidgetTabIndexForUri(Uri? uri) {
  if (uri == null || uri.scheme != 'fmkwidget') return null;
  return switch (uri.host) {
    'home' => 0,
    'standings' => 2,
    'live' => 3,
    _ => null,
  };
}

/// MY DRIVER/MY TEAM 위젯 탭(fmkwidget://mypicks) — 탭 전환이 아니라 설정
/// 화면(MY PICKS 섹션)을 연다. 미설정 상태의 위젯이 "앱에서 설정" 안내를
/// 띄우므로, 탭 한 번에 선택기까지 닿아야 한다.
bool fmkWidgetOpensMyPicks(Uri? uri) =>
    uri != null && uri.scheme == 'fmkwidget' && uri.host == 'mypicks';

const String _modeDefault = 'default';

/// 라이브가 없을 때 우측 화면에 최근 확정 결과를 보여주는 모드.
const String _modeResult = 'result';

class FmkHomeWidgetPayload {
  const FmkHomeWidgetPayload({
    required this.mode,
    required this.gpFlag,
    required this.gpName,
    required this.scheduleGpFlag,
    required this.scheduleGpName,
    this.scheduleRaceId = '',
    this.scheduleRound = 0,
    this.scheduleDateRange = '',
    this.scheduleCircuit = '',
    required this.sessions,
    required this.sessionHighlightIndex,
    required this.liveBadge,
    required this.lapCurrent,
    required this.lapTotal,
    required this.topThree,
    required this.topThreePositions,
    required this.topThreeNames,
    required this.topThreeTimes,
    required this.topThreeColors,
    this.resultSessionLabel = '',
  });

  final String mode;
  final String gpFlag;
  final String gpName;

  /// 위젯 토글용 일정 화면 헤더. live 모드에서도 항상 채워서, 위젯이 앱 실행
  /// 없이 라이브 ↔ 일정 화면을 전환할 수 있게 한다.
  final String scheduleGpFlag;
  final String scheduleGpName;

  /// 일정 화면 그랑프리의 races.dart id. iOS 위젯이 라이브 스냅샷의 raceId 와
  /// 대조해 '다음 세션 30분 전까지 노출' 규칙을 적용할 때 쓴다(Android 미사용).
  final String scheduleRaceId;

  /// 일정 위젯 킥커('NEXT RACE · ROUND 24')용 라운드. 0 이면 위젯이 라운드를
  /// 생략한다. 아래 두 값과 함께 2026-12 Android 위젯 리디자인에서 추가했고
  /// (docs/widget_redesign_spec.md), 키가 없는 기기에서도 위젯이 그려지도록
  /// 네이티브는 셋 다 선택 값으로 읽는다.
  final int scheduleRound;

  /// 주말 날짜 범위(KST) — '12월 4일 – 6일', 달이 바뀌면 '11월 29일 – 12월 1일'.
  final String scheduleDateRange;

  /// 짧은 서킷 이름('야스 마리나'). 일정 4×2 둘째 줄에 날짜와 함께 쓴다.
  final String scheduleCircuit;

  /// 다음 그랑프리 세션 일정(최대 5개). 모드와 무관하게 항상 채운다.
  final List<FmkHomeWidgetSessionRow> sessions;

  /// 아직 시작 전인 첫 세션(1-based). 0이면 하이라이트 없음(주말 종료 등).
  /// 위젯이 이 행에 레드 도트를 찍고 지난 세션을 가라앉힌다.
  final int sessionHighlightIndex;
  final String liveBadge;
  final int lapCurrent;
  final int lapTotal;
  final List<String> topThree;
  final List<int> topThreePositions;
  final List<String> topThreeNames;
  final List<String> topThreeTimes;
  final List<int> topThreeColors;

  /// result 모드의 세션 라벨('레이스'/'퀄리파잉'/'FP2' …). iOS 라이브·결과
  /// 위젯이 배지에 "FP2 결과"처럼 표기한다(Android 미사용, 다른 모드는 '').
  final String resultSessionLabel;

  bool get isResult => mode == _modeResult;
}

class FmkHomeWidgetSessionRow {
  const FmkHomeWidgetSessionRow({
    required this.name,
    required this.date,
    required this.time,
    this.id = '',
    this.startEpochMs = 0,
    this.endEpochMs = 0,
  });

  final String name;
  final String date;
  final String time;

  /// races.dart 의 세션 id('fp1'/'qualifying'/'race' 등). iOS 위젯 타임라인이
  /// 세션 경계 전환·퀄리 세그먼트 보정에 쓴다(Android 위젯은 무시).
  final String id;

  /// 세션 시작/종료(UTC epoch millis). 0 이면 정보 없음.
  final int startEpochMs;
  final int endEpochMs;
}

class FmkHomeWidgetBridge {
  const FmkHomeWidgetBridge._();

  /// 홈 위젯 지원 플랫폼(Android 위젯 + iOS WidgetKit).
  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static bool get _isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static bool _appGroupConfigured = false;

  /// iOS 는 저장 전에 App Group 지정이 필수(플러그인이 UserDefaults suite 로
  /// 기록). Android 에서는 no-op 이지만 분기 없이 한 번만 호출해 둔다.
  static Future<void> _ensureAppGroup() async {
    if (_appGroupConfigured || !_isIOS) return;
    await HomeWidget.setAppGroupId(fmkWidgetAppGroupId);
    _appGroupConfigured = true;
  }

  /// 애플워치 동기화 채널(iOS 네이티브 FmkWatchSync.swift). App Group 은
  /// 아이폰↔워치 간 공유되지 않으므로, 저장을 마친 뒤 네이티브가 App Group
  /// 전체를 WatchConnectivity 로 워치에 밀어준다. 워치 앱/컴플리케이션은
  /// 같은 키로 워치 쪽 App Group 에 저장해 FmkPayloadStore.swift 를 공유한다.
  static const MethodChannel _watchChannel = MethodChannel('fmk/watch');

  static Future<void> _syncWatch() async {
    if (!_isIOS) return;
    try {
      await _watchChannel.invokeMethod<void>('sync');
    } on MissingPluginException {
      // 네이티브 미설치(테스트 등) — 무시.
    }
  }

  /// 챔피언십 순위 캐시 — 순위 위젯 데이터. 서버 실패 시 번들 정적 순위 사용.
  static StandingsSnapshot? _standings;
  static DateTime? _standingsFetchedAt;

  /// Apple Watch 최근 결과 화면용 마지막 정상 데이터. iOS에서만 갱신하며,
  /// 홈 화면 라이브·결과 위젯에는 사용하지 않는다.
  static LatestRaceResult? _latestResult;
  static DateTime? _latestResultFetchedAt;

  @visibleForTesting
  static RaceResultsRepository resultsRepository =
      const HttpRaceResultsRepository();

  /// 테스트 주입 지점(기본은 실서버 /api/standings).
  @visibleForTesting
  static StandingsRepository standingsRepository =
      const HttpStandingsRepository();

  /// 챔피언십 순위 갱신(최대 6시간에 한 번 — 서버 갱신 주기와 동일).
  /// 실패는 무시: 기존 캐시, 그것도 없으면 번들 정적 순위로 그린다.
  static Future<void> _ensureStandings() async {
    final now = DateTime.now();
    if (_standingsFetchedAt != null &&
        now.difference(_standingsFetchedAt!) < const Duration(hours: 6)) {
      return;
    }
    _standingsFetchedAt = now;
    try {
      _standings = await standingsRepository.fetchLatest() ?? _standings;
    } catch (_) {
      // 유지.
    }
  }

  static Future<void> _ensureLatestResult() async {
    final now = DateTime.now();
    if (_latestResultFetchedAt != null &&
        now.difference(_latestResultFetchedAt!) < kRaceResultsCacheTtl) {
      return;
    }
    _latestResultFetchedAt = now;
    try {
      _latestResult = await resultsRepository.fetchLatest() ?? _latestResult;
    } catch (_) {
      // 네트워크 실패 시 워치에는 마지막 정상 결과를 유지한다.
    }
  }

  /// 위젯 데이터 저장. 홈 위젯은 일정만 그리므로 라이브 스냅샷을 받지 않는다 —
  /// Android 위젯 Provider 는 네트워크를 못 써서 라이브를 보여주려면 앱이 주기
  /// 폴링을 대신 돌려야 하는데, 그 폴링이 Vercel 무료 한도를 잡아먹었다.
  static Future<void> update({DateTime? now}) async {
    if (!_supported) return;

    // Publish offline schedule data before waiting for standings/results HTTP.
    if (_isIOS) {
      try {
        await _ensureAppGroup();
        await HomeWidget.saveWidgetData<String>(
          'scheduleCalendarV1',
          buildFmkWidgetScheduleCalendar(),
        );
        await HomeWidget.updateWidget(iOSName: fmkHomeWidgetIOSKind);
      } catch (error) {
        debugPrint('Failed to publish iOS widget calendar: $error');
      }
    }

    await _ensureStandings();
    if (_isIOS) await _ensureLatestResult();
    final payload = buildFmkHomeWidgetPayload(now: now);

    try {
      await _ensureAppGroup();
      await _savePayload(payload);
      await _saveStandingsPayload(_standings);
      await _saveMyPicksPayload(_standings);
      if (_isIOS) await _saveIOSExtras();
      // 일정 위젯(Android) · iOS 홈 위젯(일정/라이브/결과 자동 전환).
      await HomeWidget.updateWidget(
        qualifiedAndroidName: fmkHomeWidgetProviderQualifiedName,
        iOSName: fmkHomeWidgetIOSKind,
      );
      // 라이브·결과 위젯(Android 전용 — iOS 는 홈 위젯이 겸한다).
      // iOS 에서 iOSName 없이 호출하면 PlatformException 으로 이후 갱신이
      // 전부 끊기므로 반드시 Android 에서만 호출한다.
      await HomeWidget.updateWidget(
        qualifiedAndroidName: fmkStandingsWidgetProviderQualifiedName,
        iOSName: fmkDriverStandingsWidgetIOSKind,
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName:
            fmkConstructorStandingsWidgetProviderQualifiedName,
        iOSName: fmkTeamStandingsWidgetIOSKind,
      );
      if (_isIOS) {}
      await HomeWidget.updateWidget(
        qualifiedAndroidName: fmkMyDriverWidgetProviderQualifiedName,
        iOSName: fmkMyDriverWidgetIOSKind,
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName: fmkMyTeamWidgetProviderQualifiedName,
        iOSName: fmkMyTeamWidgetIOSKind,
      );
      await updateWec(syncWatch: false);
      await _syncWatch();
    } catch (error, stackTrace) {
      debugPrint('Failed to update Fmk home widget: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// 사용자가 고른 위젯 팔레트(dark/light/system)를 네이티브 위젯 저장소에
  /// 기록하고 모든 위젯을 즉시 갱신한다. 값은 Android FmkWidgetTheme.kt·iOS
  /// FmkTheme.swift 에서 'widgetThemeMode' 키로 동일하게 읽는다.
  static Future<void> updateTheme(String mode) async {
    if (!_supported) return;
    try {
      await _ensureAppGroup();
      await HomeWidget.saveWidgetData<String>('widgetThemeMode', mode);
      await HomeWidget.updateWidget(
        qualifiedAndroidName: fmkHomeWidgetProviderQualifiedName,
        iOSName: fmkHomeWidgetIOSKind,
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName: fmkStandingsWidgetProviderQualifiedName,
        iOSName: fmkDriverStandingsWidgetIOSKind,
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName:
            fmkConstructorStandingsWidgetProviderQualifiedName,
        iOSName: fmkTeamStandingsWidgetIOSKind,
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName: fmkMyDriverWidgetProviderQualifiedName,
        iOSName: fmkMyDriverWidgetIOSKind,
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName: fmkMyTeamWidgetProviderQualifiedName,
        iOSName: fmkMyTeamWidgetIOSKind,
      );
      await _redrawWecWidgets();
      await _syncWatch();
    } catch (error, stackTrace) {
      debugPrint('Failed to update widget theme: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// 위젯 배경 투명도(0=불투명 ~ 100=완전 투명)를 저장하고 Android 위젯을 즉시
  /// 다시 그린다. Android 전용 — iOS WidgetKit 은 홈 화면 위젯 배경을 투명하게
  /// 만들 수 없어서 값을 보내지 않는다. FmkWidgetTheme.kt 가
  /// 'widgetBgTransparency' 키로 읽는다.
  static Future<void> updateBackgroundTransparency(int percent) async {
    if (!_supported || _isIOS) return;
    try {
      await HomeWidget.saveWidgetData<int>('widgetBgTransparency', percent);
      for (final provider in const [
        fmkHomeWidgetProviderQualifiedName,
        fmkStandingsWidgetProviderQualifiedName,
        fmkConstructorStandingsWidgetProviderQualifiedName,
        fmkMyDriverWidgetProviderQualifiedName,
        fmkMyTeamWidgetProviderQualifiedName,
        fmkWecScheduleWidgetProviderQualifiedName,
        fmkWecTeamWidgetProviderQualifiedName,
      ]) {
        await HomeWidget.updateWidget(qualifiedAndroidName: provider);
      }
    } catch (error, stackTrace) {
      debugPrint('Failed to update widget transparency: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  static String? _wecSignature;

  /// 테스트용: 마지막으로 저장한 WEC 위젯 값의 기억을 지운다.
  @visibleForTesting
  static void debugResetWec() => _wecSignature = null;

  /// WEC 위젯(일정 · MY WEC TEAM) 데이터를 저장하고 다시 그린다. 팔로우 여부·
  /// 일정·순위·MY WEC TEAM 이 바뀔 때마다 `genesisFollowController` 리스너로
  /// 불리므로, 저장할 값이 그대로면 아무것도 하지 않는다. 새 요청은 만들지 않는다 —
  /// 컨트롤러가 이미 받아 둔 `/wec.json`(6시간 캐시)만 쓴다.
  static Future<void> updateWec({
    GenesisFollowController? controller,
    bool syncWatch = true,
  }) async {
    if (!_supported) return;
    final follow = controller ?? genesisFollowController;
    try {
      if (!follow.isLoaded) await follow.load();
      // 팔로우는 켜져 있는데 데이터가 아직 안 온 순간(앱 시작 직후)엔 아무것도 쓰지
      // 않는다 — 여기서 쓰면 위젯이 잠깐 'Via Endurance 열기' 안내로 바뀌고 저장·
      // 다시 그리기·워치 전송이 매 실행 두 번씩 돈다. 데이터가 오면 다시 불린다.
      if (follow.following && follow.data == null) return;
      final values = buildWecWidgetData(
        following: follow.following,
        data: follow.data,
        teamId: follow.myTeamId,
        isDefaultTeam: follow.isDefaultTeam,
      );
      final signature = jsonEncode(values);
      if (signature == _wecSignature) return;
      await _ensureAppGroup();
      await Future.wait([
        for (final entry in values.entries)
          switch (entry.value) {
            final int value => HomeWidget.saveWidgetData<int>(entry.key, value),
            final value => HomeWidget.saveWidgetData<String>(
              entry.key,
              value.toString(),
            ),
          },
      ]);
      _wecSignature = signature;
      await _redrawWecWidgets();
      if (syncWatch) await _syncWatch();
    } catch (error, stackTrace) {
      debugPrint('Failed to update WEC widgets: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  static Future<void> _redrawWecWidgets() async {
    await HomeWidget.updateWidget(
      qualifiedAndroidName: fmkWecScheduleWidgetProviderQualifiedName,
      iOSName: fmkWecScheduleWidgetIOSKind,
    );
    await HomeWidget.updateWidget(
      qualifiedAndroidName: fmkWecTeamWidgetProviderQualifiedName,
      iOSName: fmkWecTeamWidgetIOSKind,
    );
  }

  /// iOS 위젯 전용 보조 데이터. 위젯 익스텐션이 live.json 을 직접 fetch 할 때
  /// 필요한 것들을 앱(Dart)이 단일 출처로 내려보낸다:
  /// 드라이버 한글 이름/팀 액센트(drivers.dart), fetch URL(dart-define 반영).
  static Future<void> _saveIOSExtras() async {
    // 리저브(FP1 대체 출전)도 함께 보낸다 — 워치 라이브 화면이 이 맵으로만
    // 한글 이름을 찾아서, 빠지면 FP1 에서 이름 앞 3글자로 나온다. 정규 라인업이
    // 우선(같은 코드가 겹치면 덮어씀). 액센트는 팀이 정해지지 않아 넣지 않는다.
    final names = <String, String>{
      ...reserveDriverNameKoByCode,
      ...driverNameKoByCode,
    };
    final accents = <String, int>{
      for (final code in driverNameKoByCode.keys)
        code: liveDriverAccent(code).toARGB32(),
    };
    await Future.wait<bool?>([
      HomeWidget.saveWidgetData<String>('driverNamesKoJson', jsonEncode(names)),
      HomeWidget.saveWidgetData<String>(
        'driverAccentsJson',
        jsonEncode(accents),
      ),
      HomeWidget.saveWidgetData<String>('liveJsonUrl', kLiveJsonUrl),
    ]);
    await _saveLatestResultExtras();
  }

  /// 최근 확정 결과(lr* 키) — mode 와 무관하게 항상 저장한다. 워치 앱 라이브
  /// 페이지가 라이브/결과 노출 창 밖에서도 "최근 세션 결과"를 보여주기 위한
  /// 것(iOS 위젯은 mode==result 의 p1~p3 를 쓰므로 미사용). 행 표시 규칙은
  /// _buildResultPayload 와 동일(그 함수를 그대로 호출해 Top3 만 뽑는다).
  static Future<void> _saveLatestResultExtras() async {
    final latest = _latestResult;
    // 결과 fetch 실패(네트워크 등) 시에는 이전에 저장한 값을 지우지 않는다 —
    // 확정 결과는 낡아도 틀리지 않으므로 마지막 성공값을 유지하는 편이 낫다.
    if (latest == null || latest.data.entries.isEmpty) return;
    final result = _buildResultPayload(latest, DateTime.now());
    final writes = <Future<bool?>>[];
    {
      writes.addAll([
        HomeWidget.saveWidgetData<String>('lrGpName', result.gpName),
        HomeWidget.saveWidgetData<String>('lrGpFlag', result.gpFlag),
        HomeWidget.saveWidgetData<String>('lrLabel', result.resultSessionLabel),
      ]);
      for (var i = 0; i < 3; i++) {
        final has = i < result.topThreeNames.length;
        writes.addAll([
          HomeWidget.saveWidgetData<String>(
            'lr${i + 1}Name',
            has ? result.topThreeNames[i] : '',
          ),
          HomeWidget.saveWidgetData<String>(
            'lr${i + 1}Time',
            has ? result.topThreeTimes[i] : '',
          ),
          HomeWidget.saveWidgetData<int>(
            'lr${i + 1}Pos',
            has ? result.topThreePositions[i] : 0,
          ),
          HomeWidget.saveWidgetData<int>(
            'lr${i + 1}Color',
            has ? result.topThreeColors[i] : 0,
          ),
        ]);
      }
    }
    await Future.wait(writes);
  }

  /// 앱이 위젯 탭으로 "시작"됐을 때의 딥링크 URI. 아니거나 실패하면 null
  /// (테스트/플러그인 미등록 환경 포함 — 절대 던지지 않는다).
  static Future<Uri?> initialLaunchUri() async {
    if (!_supported) return null;
    try {
      await _ensureAppGroup();
      return await HomeWidget.initiallyLaunchedFromHomeWidget();
    } catch (_) {
      return null;
    }
  }

  /// 앱 "실행 중" 위젯 탭 딥링크 스트림. 미지원 플랫폼이면 빈 스트림.
  /// 채널 오류는 구독부에서 onError 로 무시할 것(테스트 환경 대비).
  static Stream<Uri?> widgetClicks() {
    if (!_supported) return const Stream<Uri?>.empty();
    return HomeWidget.widgetClicked;
  }

  /// 런처에 위젯 고정(pin) 다이얼로그를 요청한다. 다이얼로그를 띄웠으면 true,
  /// 미지원 런처/플랫폼이면 false — 호출부가 수동 추가 안내를 띄운다.
  /// [qualifiedAndroidName]으로 위젯 종류(메인/순위)를 고른다.
  static Future<bool> requestPinWidget({
    String qualifiedAndroidName = fmkHomeWidgetProviderQualifiedName,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      if (await HomeWidget.isRequestPinWidgetSupported() != true) return false;
      await HomeWidget.requestPinWidget(
        qualifiedAndroidName: qualifiedAndroidName,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 백그라운드(WorkManager)에서 호출 — 앱이 실행 중이 아니어도 라이브
  /// 스냅샷과 확정 결과를 직접 받아 위젯 데이터를 갱신한다.
  static Future<void> refreshStandingsFromNetwork() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await _ensureStandings();
    await _ensureAppGroup();
    await _saveStandingsPayload(_standings);
    await _saveMyPicksPayload(_standings);
    await HomeWidget.updateWidget(
      qualifiedAndroidName: fmkStandingsWidgetProviderQualifiedName,
    );
    await HomeWidget.updateWidget(
      qualifiedAndroidName: fmkConstructorStandingsWidgetProviderQualifiedName,
    );
    await HomeWidget.updateWidget(
      qualifiedAndroidName: fmkMyDriverWidgetProviderQualifiedName,
    );
    await HomeWidget.updateWidget(
      qualifiedAndroidName: fmkMyTeamWidgetProviderQualifiedName,
    );
  }

  /// 백그라운드(WorkManager)에서 호출 — 일정 위젯만 다시 그린다.
  ///
  /// 일정 위젯 내용은 번들 일정과 현재 시각으로만 정해지는데, 예전엔 앱을 열 때만
  /// 다시 계산해서 몇 주 동안 앱을 안 연 기기는 지난 그랑프리가 그대로 남았다.
  /// 네트워크를 쓰지 않으므로 요청 수는 늘지 않는다.
  static Future<void> refreshScheduleOffline({DateTime? now}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await _ensureAppGroup();
    await _savePayload(buildFmkHomeWidgetPayload(now: now));
    await HomeWidget.updateWidget(
      qualifiedAndroidName: fmkHomeWidgetProviderQualifiedName,
    );
  }

  static Future<void> _savePayload(FmkHomeWidgetPayload payload) async {
    final writes = <Future<bool?>>[
      HomeWidget.saveWidgetData<String>('mode', payload.mode),
      HomeWidget.saveWidgetData<String>('gpFlag', payload.gpFlag),
      HomeWidget.saveWidgetData<String>('gpName', payload.gpName),
      HomeWidget.saveWidgetData<String>(
        'scheduleGpFlag',
        payload.scheduleGpFlag,
      ),
      HomeWidget.saveWidgetData<String>(
        'scheduleGpName',
        payload.scheduleGpName,
      ),
      // iOS 위젯의 라이브 노출 기한 판정용(Android 미사용).
      HomeWidget.saveWidgetData<String>(
        'scheduleRaceId',
        payload.scheduleRaceId,
      ),
      // Android 일정 위젯(FmkHomeWidgetProvider.kt)과 수동 동기화 — 킥커의
      // 라운드, 4×2 둘째 줄의 날짜 범위·서킷. iOS 는 읽지 않는다.
      HomeWidget.saveWidgetData<int>('scheduleRound', payload.scheduleRound),
      HomeWidget.saveWidgetData<String>(
        'scheduleDateRange',
        payload.scheduleDateRange,
      ),
      HomeWidget.saveWidgetData<String>(
        'scheduleCircuit',
        payload.scheduleCircuit,
      ),
      // 세션 행의 날짜·시각은 기기 시간대로 만든 문자열이다. iOS 위젯·워치가
      // 그 옆에 붙이는 시간대 표기('KST', 해외는 'UTC+2')를 함께 넘긴다
      // (Android 위젯은 표기를 그리지 않는다. 키가 없으면 네이티브는 'KST').
      HomeWidget.saveWidgetData<String>(
        'scheduleZoneLabel',
        displayZoneLabel(),
      ),
      HomeWidget.saveWidgetData<String>('liveBadge', payload.liveBadge),
      // iOS 라이브·결과 위젯 배지용(Android 미사용).
      HomeWidget.saveWidgetData<String>(
        'resultSessionLabel',
        payload.resultSessionLabel,
      ),
      HomeWidget.saveWidgetData<int>('lapCurrent', payload.lapCurrent),
      HomeWidget.saveWidgetData<int>('lapTotal', payload.lapTotal),
      HomeWidget.saveWidgetData<int>(
        'sessionHighlightIndex',
        payload.sessionHighlightIndex,
      ),
    ];

    for (var i = 0; i < 5; i++) {
      final session = i < payload.sessions.length ? payload.sessions[i] : null;
      final index = i + 1;
      writes.addAll([
        HomeWidget.saveWidgetData<String>(
          'session${index}Name',
          session?.name ?? '',
        ),
        HomeWidget.saveWidgetData<String>(
          'session${index}Date',
          session?.date ?? '',
        ),
        HomeWidget.saveWidgetData<String>(
          'session${index}Time',
          session?.time ?? '',
        ),
        HomeWidget.saveWidgetData<int>(
          'session${index}Visible',
          session == null ? 0 : 1,
        ),
        // iOS 위젯 타임라인용(세션 경계 자동 전환·라이브 창 판정).
        HomeWidget.saveWidgetData<String>(
          'session${index}Id',
          session?.id ?? '',
        ),
        HomeWidget.saveWidgetData<int>(
          'session${index}StartEpoch',
          session?.startEpochMs ?? 0,
        ),
        HomeWidget.saveWidgetData<int>(
          'session${index}EndEpoch',
          session?.endEpochMs ?? 0,
        ),
      ]);
    }

    for (var i = 0; i < 3; i++) {
      writes.addAll([
        HomeWidget.saveWidgetData<String>(
          'p${i + 1}Code',
          i < payload.topThree.length ? payload.topThree[i] : '',
        ),
        HomeWidget.saveWidgetData<int>(
          'p${i + 1}Position',
          i < payload.topThreePositions.length
              ? payload.topThreePositions[i]
              : i + 1,
        ),
        HomeWidget.saveWidgetData<String>(
          'p${i + 1}Name',
          i < payload.topThreeNames.length ? payload.topThreeNames[i] : '',
        ),
        HomeWidget.saveWidgetData<String>(
          'p${i + 1}Time',
          i < payload.topThreeTimes.length ? payload.topThreeTimes[i] : '',
        ),
        HomeWidget.saveWidgetData<int>(
          'p${i + 1}Color',
          i < payload.topThreeColors.length
              ? payload.topThreeColors[i]
              : _androidColorInt(0xFFEF4444),
        ),
      ]);
    }

    await Future.wait(writes);
  }

  /// 순위 위젯 데이터 저장. 서버 순위가 없으면 번들 정적 순위(초기값)로
  /// 채워서, 위젯을 추가한 직후에도 빈 화면이 나오지 않게 한다.
  static Future<void> _saveStandingsPayload(StandingsSnapshot? snapshot) async {
    final drivers = buildFmkStandingsWidgetRows(
      driverStandings:
          snapshot?.driverStandings ?? static_standings.driverStandings,
    );
    final teams = buildFmkStandingsWidgetRows(
      constructorStandings:
          snapshot?.constructorStandings ??
          static_standings.constructorStandings,
    );

    final writes = <Future<bool?>>[];
    void writeRows(String prefix, List<FmkStandingsWidgetRow> rows) {
      for (var i = 0; i < 5; i++) {
        final row = i < rows.length ? rows[i] : null;
        final key = '$prefix${i + 1}';
        writes.addAll([
          HomeWidget.saveWidgetData<int>('${key}Visible', row == null ? 0 : 1),
          HomeWidget.saveWidgetData<int>('${key}Pos', row?.position ?? i + 1),
          HomeWidget.saveWidgetData<String>('${key}Name', row?.name ?? ''),
          // 2×2(콤팩트) 위젯용 약어 — 한글 이름은 2셀 폭에서 잘린다.
          HomeWidget.saveWidgetData<String>(
            '${key}Short',
            row?.shortName ?? '',
          ),
          // 4×2 팀 순위 위젯이 약어 자리에 쓰는 영문 이름('Red Bull Racing').
          // 대문자화·' Racing' 생략 같은 표기 규칙은 Kotlin(fmkTeamDisplayName)
          // 한 곳에 둔다 — MY TEAM 위젯의 myTeamEn 과 같은 규칙을 쓰기 위함.
          HomeWidget.saveWidgetData<String>('${key}En', row?.nameEn ?? ''),
          HomeWidget.saveWidgetData<String>('${key}Pts', row?.points ?? ''),
          HomeWidget.saveWidgetData<String>(
            '${key}Change',
            row?.changeLabel ?? '',
          ),
          HomeWidget.saveWidgetData<int>(
            '${key}ChangeColor',
            _androidColorInt(row?.changeColor ?? 0xFF7880A0),
          ),
          HomeWidget.saveWidgetData<int>(
            '${key}Color',
            _androidColorInt(row?.teamColor ?? 0xFFEF4444),
          ),
        ]);
      }
    }

    writeRows('stDriver', drivers);
    writeRows('stTeam', teams);
    await Future.wait(writes);
  }

  /// MY DRIVER / MY TEAM 위젯 데이터(myDriver*/myTeam* 키). 저장된 선택
  /// (my_picks_controller)을 순위 행과 이어 붙인다. 키는 Kotlin
  /// (FmkMyDriverWidgetProvider/FmkMyTeamWidgetProvider)·Swift
  /// (FmkMyPicksWidgets.swift)와 수동 동기화 — 한쪽을 바꾸면 함께 수정할 것.
  static Future<void> _saveMyPicksPayload(StandingsSnapshot? snapshot) async {
    final picks = await myPicksController.load();
    final payload = buildFmkMyPicksPayload(
      picks: picks,
      driverStandings:
          snapshot?.driverStandings ?? static_standings.driverStandings,
      constructorStandings:
          snapshot?.constructorStandings ??
          static_standings.constructorStandings,
    );
    final d = payload.driver;
    final t = payload.team;
    await Future.wait<bool?>([
      // ── MY DRIVER ──
      // set: 골랐는지(0 → 위젯이 "앱에서 설정" 안내), found: 순위에 있는지
      // (0 → 이름/팀만, 순위·포인트는 '—').
      HomeWidget.saveWidgetData<int>('myDriverSet', d == null ? 0 : 1),
      HomeWidget.saveWidgetData<int>('myDriverFound', d?.found == true ? 1 : 0),
      HomeWidget.saveWidgetData<String>('myDriverCode', d?.code ?? ''),
      HomeWidget.saveWidgetData<String>('myDriverNameEn', d?.nameEn ?? ''),
      HomeWidget.saveWidgetData<String>('myDriverNameKo', d?.nameKo ?? ''),
      HomeWidget.saveWidgetData<String>('myDriverTeamKo', d?.teamKo ?? ''),
      HomeWidget.saveWidgetData<String>('myDriverTeamEn', d?.teamEn ?? ''),
      HomeWidget.saveWidgetData<int>('myDriverPos', d?.position ?? 0),
      HomeWidget.saveWidgetData<String>('myDriverPts', d?.points ?? ''),
      HomeWidget.saveWidgetData<String>('myDriverGap', d?.gapToLeader ?? ''),
      HomeWidget.saveWidgetData<String>('myDriverChange', d?.changeLabel ?? ''),
      HomeWidget.saveWidgetData<int>(
        'myDriverChangeColor',
        _androidColorInt(d?.changeColor ?? 0xFF7880A0),
      ),
      HomeWidget.saveWidgetData<int>(
        'myDriverColor',
        _androidColorInt(d?.teamColor ?? 0xFFEF4444),
      ),
      // ── MY TEAM ──
      HomeWidget.saveWidgetData<int>('myTeamSet', t == null ? 0 : 1),
      HomeWidget.saveWidgetData<int>('myTeamFound', t?.found == true ? 1 : 0),
      HomeWidget.saveWidgetData<String>('myTeamKo', t?.teamKo ?? ''),
      HomeWidget.saveWidgetData<String>('myTeamEn', t?.teamEn ?? ''),
      HomeWidget.saveWidgetData<String>('myTeamCode', t?.code ?? ''),
      HomeWidget.saveWidgetData<int>('myTeamPos', t?.position ?? 0),
      HomeWidget.saveWidgetData<String>('myTeamPts', t?.points ?? ''),
      HomeWidget.saveWidgetData<String>('myTeamGap', t?.gapToLeader ?? ''),
      HomeWidget.saveWidgetData<String>('myTeamChange', t?.changeLabel ?? ''),
      HomeWidget.saveWidgetData<int>(
        'myTeamChangeColor',
        _androidColorInt(t?.changeColor ?? 0xFF7880A0),
      ),
      HomeWidget.saveWidgetData<int>(
        'myTeamColor',
        _androidColorInt(t?.teamColor ?? 0xFFEF4444),
      ),
      // 팀 소속 드라이버 2명(순위순) — 팀 위젯 medium 의 보조 행.
      for (var i = 0; i < 2; i++) ...[
        HomeWidget.saveWidgetData<String>(
          'myTeamD${i + 1}Code',
          t != null && i < t.drivers.length ? t.drivers[i].code : '',
        ),
        HomeWidget.saveWidgetData<int>(
          'myTeamD${i + 1}Pos',
          t != null && i < t.drivers.length ? t.drivers[i].position : 0,
        ),
        HomeWidget.saveWidgetData<String>(
          'myTeamD${i + 1}Pts',
          t != null && i < t.drivers.length ? t.drivers[i].points : '',
        ),
      ],
    ]);
  }
}

/// MY DRIVER 위젯 한 장의 표시 데이터.
class FmkMyDriverWidgetData {
  const FmkMyDriverWidgetData({
    required this.code,
    required this.nameEn,
    required this.nameKo,
    required this.teamKo,
    required this.teamEn,
    required this.teamColor,
    required this.found,
    this.position = 0,
    this.points = '',
    this.gapToLeader = '',
    this.changeLabel = '',
    this.changeColor = 0xFF7880A0,
  });

  final String code;
  final String nameEn;
  final String nameKo;
  final String teamKo;
  final String teamEn;
  final int teamColor;

  /// 순위 데이터에서 찾았는지. false 면 이름/팀만 유효(순위·포인트 '—').
  final bool found;
  final int position;
  final String points;

  /// 선두와의 포인트 차. 선두면 'LEADER', 모르면 빈 문자열, 그 외 '-41' 형식.
  final String gapToLeader;
  final String changeLabel;
  final int changeColor;
}

/// MY TEAM 위젯 소속 드라이버 한 줄.
class FmkMyTeamDriverData {
  const FmkMyTeamDriverData({
    required this.code,
    required this.position,
    required this.points,
  });

  final String code;
  final int position;
  final String points;
}

/// MY TEAM 위젯 한 장의 표시 데이터.
class FmkMyTeamWidgetData {
  const FmkMyTeamWidgetData({
    required this.teamKo,
    required this.teamEn,
    required this.code,
    required this.teamColor,
    required this.found,
    this.position = 0,
    this.points = '',
    this.gapToLeader = '',
    this.changeLabel = '',
    this.changeColor = 0xFF7880A0,
    this.drivers = const [],
  });

  final String teamKo;
  final String teamEn;
  final String code;
  final int teamColor;
  final bool found;
  final int position;
  final String points;
  final String gapToLeader;
  final String changeLabel;
  final int changeColor;

  /// 소속 드라이버(순위순, 최대 2명).
  final List<FmkMyTeamDriverData> drivers;
}

/// MY PICKS 위젯 페이로드. 미설정 항목은 null(위젯이 안내 문구 표시).
class FmkMyPicksPayload {
  const FmkMyPicksPayload({this.driver, this.team});

  final FmkMyDriverWidgetData? driver;
  final FmkMyTeamWidgetData? team;
}

/// 저장된 선택([picks])을 순위 데이터와 결합해 위젯 페이로드를 만든다.
/// 순수 함수 — 서버 순위가 없으면 호출부가 정적 순위를 넘긴다.
FmkMyPicksPayload buildFmkMyPicksPayload({
  required MyPicks picks,
  required List<DriverStanding> driverStandings,
  required List<ConstructorStanding> constructorStandings,
}) {
  FmkMyDriverWidgetData? driver;
  if (picks.hasDriver) {
    final code = picks.driverCode!.trim().toUpperCase();
    final nameKo = driverNameKoByCode[code];
    DriverStanding? row;
    for (final d in driverStandings) {
      if (nameKo != null && d.driverKo == nameKo) {
        row = d;
        break;
      }
    }
    // 한글 이름 매핑이 없으면(신인 등) 서버 영문 이름의 성(lastName)으로 한 번 더.
    if (row == null && nameKo == null) {
      for (final d in driverStandings) {
        final en = d.driverEn.trim().toUpperCase();
        if (en.isNotEmpty && _lastNameCode(en) == code) {
          row = d;
          break;
        }
      }
    }
    final leaderPoints = driverStandings.isEmpty
        ? null
        : driverStandings.first.points;
    final change = _changeStyle(row?.positionChange);
    final teamKo = row?.teamKo ?? '';
    driver = FmkMyDriverWidgetData(
      code: code,
      nameEn: driverNameEn(code, row?.driverEn ?? code),
      nameKo: nameKo ?? row?.driverKo ?? code,
      teamKo: teamKo,
      teamEn: teamNameEn(teamKo, row?.teamEn ?? ''),
      teamColor: row != null
          ? getTeamColorHex(row.teamKo)
          : liveDriverAccent(code).toARGB32(),
      found: row != null,
      position: row?.position ?? 0,
      points: row == null ? '' : _formatWidgetPoints(row.points),
      gapToLeader: row == null || leaderPoints == null
          ? ''
          : _gapLabel(row.position, row.points, leaderPoints),
      changeLabel: change.label,
      changeColor: change.color,
    );
  }

  FmkMyTeamWidgetData? team;
  if (picks.hasTeam) {
    final teamKo = picks.teamKo!.trim();
    ConstructorStanding? row;
    for (final c in constructorStandings) {
      if (c.teamKo == teamKo) {
        row = c;
        break;
      }
    }
    final leaderPoints = constructorStandings.isEmpty
        ? null
        : constructorStandings.first.points;
    final change = _changeStyle(row?.positionChange);
    final members = [
      for (final d in driverStandings)
        if (d.teamKo == teamKo)
          FmkMyTeamDriverData(
            code: driverCodeByNameKo[d.driverKo] ?? _lastNameCode(d.driverEn),
            position: d.position,
            points: _formatWidgetPoints(d.points),
          ),
    ]..sort((a, b) => a.position.compareTo(b.position));
    team = FmkMyTeamWidgetData(
      teamKo: teamKo,
      teamEn: teamNameEn(teamKo, row?.teamEn ?? teamKo),
      code: teamCode(teamKo, fallbackEn: row?.teamEn ?? ''),
      teamColor: getTeamColorHex(teamKo),
      found: row != null,
      position: row?.position ?? 0,
      points: row == null ? '' : _formatWidgetPoints(row.points),
      gapToLeader: row == null || leaderPoints == null
          ? ''
          : _gapLabel(row.position, row.points, leaderPoints),
      changeLabel: change.label,
      changeColor: change.color,
      drivers: members.take(2).toList(),
    );
  }

  return FmkMyPicksPayload(driver: driver, team: team);
}

/// 순위 탭 _PositionChange 와 같은 규칙/색(green/redSoft/muted).
({String label, int color}) _changeStyle(int? change) {
  if (change == null) return (label: '', color: 0xFF7880A0);
  if (change > 0) return (label: '▲$change', color: 0xFF4ADE80);
  if (change < 0) return (label: '▼${change.abs()}', color: 0xFFF87171);
  return (label: '—', color: 0xFF7880A0);
}

/// 선두와의 격차 라벨: 1위는 'LEADER', 그 외 '-41'(소수점 포인트는 그대로).
String _gapLabel(int position, num points, num leaderPoints) {
  if (position == 1) return 'LEADER';
  final gap = leaderPoints - points;
  if (gap <= 0) return 'LEADER';
  return '-${_formatWidgetPoints(gap)}';
}

/// 영문 이름의 성 앞 3글자(대문자) — 코드 매핑이 없을 때의 임시 TLA.
String _lastNameCode(String nameEn) {
  final parts = nameEn
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty && !p.endsWith('.'))
      .toList();
  if (parts.isEmpty) return '';
  final last = parts.last.toUpperCase();
  return last.length <= 3 ? last : last.substring(0, 3);
}

/// 순위 위젯 한 행의 표시 데이터(색상은 ARGB, 라벨은 표시 문자열 그대로).
class FmkStandingsWidgetRow {
  const FmkStandingsWidgetRow({
    required this.position,
    required this.name,
    required this.shortName,
    this.nameEn = '',
    required this.points,
    required this.changeLabel,
    required this.changeColor,
    required this.teamColor,
  });

  final int position;
  final String name;

  /// 작은(2×2) 위젯용 약어 — 드라이버는 TLA('VER'), 팀은 팀 약어('MCL').
  /// 한글 이름이 2셀 폭에서 잘린다는 사용자 제보(2026-11)로 추가.
  /// 네이티브는 이 값이 비면(구버전 저장 데이터) [name] 으로 폴백한다.
  final String shortName;

  /// 영문 이름 — 팀은 'Red Bull Racing'(teams.dart), 드라이버는 영문 풀네임.
  /// 4×2 팀 순위 위젯이 3글자 약어 대신 영문 팀명을 쓰려고 추가(2026-12).
  /// 비어 있으면(구버전 저장 데이터) 네이티브가 [shortName] 으로 폴백한다.
  final String nameEn;
  final String points;

  /// 순위 탭과 같은 표기: '▲2'/'▼1'/'—', 변동 정보 없으면 빈 문자열.
  final String changeLabel;
  final int changeColor;
  final int teamColor;
}

/// 드라이버 또는 컨스트럭터 순위 상위 5개를 위젯 행으로 변환한다.
/// (둘 중 하나만 넘길 것 — 드라이버가 우선.)
List<FmkStandingsWidgetRow> buildFmkStandingsWidgetRows({
  List<DriverStanding>? driverStandings,
  List<ConstructorStanding>? constructorStandings,
}) {
  FmkStandingsWidgetRow row({
    required int position,
    required String name,
    required String shortName,
    required String nameEn,
    required String teamKo,
    required num points,
    required int? change,
  }) {
    // 순위 탭 _PositionChange 와 같은 규칙/색(green/redSoft/muted).
    final String label;
    final int color;
    if (change == null) {
      label = '';
      color = 0xFF7880A0;
    } else if (change > 0) {
      label = '▲$change';
      color = 0xFF4ADE80;
    } else if (change < 0) {
      label = '▼${change.abs()}';
      color = 0xFFF87171;
    } else {
      label = '—';
      color = 0xFF7880A0;
    }
    return FmkStandingsWidgetRow(
      position: position,
      name: name,
      shortName: shortName,
      nameEn: nameEn,
      points: _formatWidgetPoints(points),
      changeLabel: label,
      changeColor: color,
      teamColor: getTeamColor(teamKo).toARGB32(),
    );
  }

  if (driverStandings != null) {
    return [
      for (final d in driverStandings.take(5))
        row(
          position: d.position,
          name: d.driverKo,
          // MY TEAM 위젯 소속 드라이버와 같은 규칙(매핑 없으면 성 앞 3글자).
          shortName:
              driverCodeByNameKo[d.driverKo] ?? _lastNameCode(d.driverEn),
          nameEn: d.driverEn,
          teamKo: d.teamKo,
          points: d.points,
          change: d.positionChange,
        ),
    ];
  }
  return [
    for (final c
        in (constructorStandings ?? const <ConstructorStanding>[]).take(5))
      row(
        position: c.position,
        name: c.teamKo,
        shortName: teamCode(c.teamKo, fallbackEn: c.teamEn),
        nameEn: teamNameEn(c.teamKo, c.teamEn),
        teamKo: c.teamKo,
        points: c.points,
        change: c.positionChange,
      ),
  ];
}

String _formatWidgetPoints(num points) {
  if (points is int || points == points.roundToDouble()) {
    return points.toInt().toString();
  }
  return points.toString();
}

/// 홈 위젯 페이로드. 2026-08 부터 라이브/결과 화면 없이 **일정만** 그린다
/// (라이브 유지 비용은 [FmkHomeWidgetBridge.update] 주석 참고).
/// [latestResult] 는 애플워치 최근 결과 화면(`lr*` 키) 전용 경로로만 쓰인다.
FmkHomeWidgetPayload buildFmkHomeWidgetPayload({
  LatestRaceResult? latestResult,
  DateTime? now,
}) {
  final currentTime = now ?? DateTime.now();
  if (latestResult != null && latestResult.data.entries.isNotEmpty) {
    return _buildResultPayload(latestResult, currentTime);
  }
  return _buildDefaultPayload(currentTime);
}

/// 확정 결과 모드: 우측 화면에 최근 그랑프리 Top 3(공식 결과)를 그린다.
/// 일정 화면 데이터는 항상 함께 저장한다(토글 전환용).
FmkHomeWidgetPayload _buildResultPayload(
  LatestRaceResult latest,
  DateTime now,
) {
  final race = getRaceById(latest.raceId);
  final schedule = _nextRaceSchedule(now);
  final topThree = latest.data.entries.take(3).toList();
  // 결과 패널과 같은 표시 규칙: 레이스/스프린트는 1위 총시간+갭, 연습/퀄리는
  // 행별 랩타임(time) — 갭 폴백 금지.
  final raceLike =
      latest.sessionType == 'RACE' || latest.sessionType == 'SPRINT';

  return FmkHomeWidgetPayload(
    mode: _modeResult,
    resultSessionLabel: raceSessionTypeLabel(latest.sessionType),
    gpFlag: race != null ? _flagForRace(race) : '',
    gpName: race?.nameKo ?? '최근 레이스',
    scheduleGpFlag: _flagForRace(schedule.race),
    scheduleGpName: schedule.race.nameKo,
    scheduleRaceId: schedule.race.id,
    scheduleRound: schedule.race.round,
    scheduleDateRange: fmkScheduleDateRange(schedule.race),
    scheduleCircuit: fmkShortCircuitName(schedule.race.circuitKo),
    sessions: schedule.rows,
    sessionHighlightIndex: schedule.highlightIndex,
    liveBadge: 'RESULT',
    lapCurrent: 0,
    lapTotal: 0,
    // 확정 결과에는 드라이버 약어가 필요 없다(위젯이 이름만 그린다).
    topThree: List.filled(topThree.length, ''),
    topThreePositions: [for (final e in topThree) e.position],
    topThreeNames: [for (final e in topThree) e.driverKo],
    topThreeTimes: [
      for (final e in topThree)
        ((raceLike && e.position != 1 ? e.gap : e.time) ?? '—').trim(),
    ],
    topThreeColors: [
      for (final e in topThree)
        _androidColorInt(getTeamColor(e.teamKo).toARGB32()),
    ],
  );
}

/// Versioned, single-write snapshot for autonomous iOS schedule timelines.
/// Keep all known races so reopening the app is not required between weekends.
@visibleForTesting
String buildFmkWidgetScheduleCalendar({Iterable<Race>? raceList}) {
  final calendarRaces =
      (raceList ?? races)
          .where((race) => !race.isCancelled && race.sessions.isNotEmpty)
          .toList()
        ..sort(
          (a, b) => getRaceWeekendStartDate(
            a,
          )!.compareTo(getRaceWeekendStartDate(b)!),
        );
  return jsonEncode({
    'version': 1,
    'races': [
      for (final race in calendarRaces)
        {
          'id': race.id,
          'name': race.nameKo,
          'flag': _flagForRace(race),
          'endEpochMs': getRaceWeekendEndDate(
            race,
          )!.toUtc().millisecondsSinceEpoch,
          'sessions': [
            for (final session in race.sessions.take(5))
              {
                'id': session.id,
                'name': _sessionName(session),
                'date': formatDisplayDate(getSessionDate(race, session)),
                'time': formatDisplayTime(getSessionDate(race, session)),
                'startEpochMs': getSessionDate(
                  race,
                  session,
                ).toUtc().millisecondsSinceEpoch,
                'endEpochMs': getSessionEndDate(
                  race,
                  session,
                ).toUtc().millisecondsSinceEpoch,
              },
          ],
        },
    ],
  });
}

/// 다음 그랑프리와 세션 일정 행(최대 5개). 두 모드가 공유한다.
/// highlightIndex는 아직 시작 전인 첫 세션(1-based, 없으면 0).
({Race race, List<FmkHomeWidgetSessionRow> rows, int highlightIndex})
_nextRaceSchedule(DateTime now) {
  // 시즌이 끝나면 다음 시즌 개막전을 그린다(세션 시간 미정이라 행은 비어 있고
  // 위젯은 GP 이름·라운드·날짜만 보여준다). 끝난 마지막 그랑프리를 'NEXT RACE'
  // 로 계속 띄우지 않기 위함. 개막전 정보도 없으면 예전처럼 마지막 그랑프리.
  final race = getUpcomingRace(now) ?? nextSeasonOpener ?? getNextRace(now);
  final sessions = race.sessions.take(5).toList();
  var highlightIndex = 0;
  final rows = <FmkHomeWidgetSessionRow>[];
  for (var i = 0; i < sessions.length; i++) {
    final start = getSessionDate(race, sessions[i]);
    final end = getSessionEndDate(race, sessions[i]);
    if (highlightIndex == 0 && start.isAfter(now)) highlightIndex = i + 1;
    rows.add(
      FmkHomeWidgetSessionRow(
        name: _sessionName(sessions[i]),
        date: formatDisplayDate(start),
        time: formatDisplayTime(start),
        id: sessions[i].id,
        startEpochMs: start.toUtc().millisecondsSinceEpoch,
        endEpochMs: end.toUtc().millisecondsSinceEpoch,
      ),
    );
  }
  return (race: race, rows: rows, highlightIndex: highlightIndex);
}

FmkHomeWidgetPayload _buildDefaultPayload(DateTime now) {
  final schedule = _nextRaceSchedule(now);

  return FmkHomeWidgetPayload(
    mode: _modeDefault,
    gpFlag: _flagForRace(schedule.race),
    gpName: schedule.race.nameKo,
    scheduleGpFlag: _flagForRace(schedule.race),
    scheduleGpName: schedule.race.nameKo,
    scheduleRaceId: schedule.race.id,
    scheduleRound: schedule.race.round,
    scheduleDateRange: fmkScheduleDateRange(schedule.race),
    scheduleCircuit: fmkShortCircuitName(schedule.race.circuitKo),
    sessions: schedule.rows,
    sessionHighlightIndex: schedule.highlightIndex,
    liveBadge: '',
    lapCurrent: 0,
    lapTotal: 0,
    topThree: const [],
    topThreePositions: const [],
    topThreeNames: const [],
    topThreeTimes: const [],
    topThreeColors: const [],
  );
}

/// 주말 날짜 범위(기기 시간대): 첫 세션 시작일 – 마지막 세션 시작일.
/// '12월 4일 – 6일', 달이 바뀌면 '11월 29일 – 12월 1일', 하루뿐이면 '12월 4일'.
/// races.dart 의 startDate/endDate 대신 세션 시각을 쓰는 이유: 위젯의 세션
/// 행과 같은 출처(같은 시간대)여야 날짜가 서로 어긋나지 않는다.
@visibleForTesting
String fmkScheduleDateRange(Race race) {
  // 세션 시간이 아직 없는 그랑프리(다음 시즌 개막전)는 발표된 주말 날짜를 쓴다.
  if (race.sessions.isEmpty) return raceDateRangeLabel(race);
  final first = toDisplayTime(getSessionDate(race, race.sessions.first));
  final last = toDisplayTime(getSessionDate(race, race.sessions.last));
  final start = '${first.month}월 ${first.day}일';
  if (first.month == last.month && first.day == last.day) return start;
  if (first.month == last.month) return '$start – ${last.day}일';
  return '$start – ${last.month}월 ${last.day}일';
}

/// 위젯용 짧은 서킷 이름. lib/data 에 따로 짧은 표기가 없어 circuitKo 에서
/// 뜻 없는 꼬리말만 떼어 낸다('야스 마리나 서킷' → '야스 마리나',
/// '루사일 인터내셔널 서킷' → '루사일'). 꼬리말이 없는 이름('레드불 링',
/// '헝가로링')은 그대로 — 길면 위젯이 말줄임한다.
@visibleForTesting
String fmkShortCircuitName(String circuitKo) {
  var name = circuitKo.trim();
  for (final suffix in const [' 서킷', ' 인터내셔널', ' 스트리트']) {
    if (name.endsWith(suffix)) {
      name = name.substring(0, name.length - suffix.length).trim();
    }
  }
  return name;
}

int _androidColorInt(int argb) {
  final value = argb & 0xFFFFFFFF;
  return value >= 0x80000000 ? value - 0x100000000 : value;
}

String _sessionName(RaceSession session) {
  final fullLabel = session.fullLabel.trim();
  if (fullLabel.isNotEmpty) return fullLabel;
  return session.label.trim().isEmpty ? '세션' : session.label.trim();
}

String _flagForRace(Race race) => getCountryFlag(race.countryKo);

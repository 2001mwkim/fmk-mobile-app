import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/services/fmk_home_widget_bridge.dart';
import 'package:fmk_app/services/race_results_repository.dart';
import 'package:fmk_app/services/standings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wear OS 워치 동기화(Android): 워치용 부가 데이터는 워치 앱이 있는 기기에서만
/// 저장한다. 그중 최근 결과는 Vercel `/api/race-results` 요청이라, 워치가 없는
/// 대다수 Android 사용자에게 켜지면 요청만 늘어난다(외부 비용 제약).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> widgetCalls;
  late List<String> watchCalls;
  late _CountingResults results;
  var hasWatch = false;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues({});
    widgetCalls = [];
    watchCalls = [];
    results = _CountingResults();
    final oldStandings = FmkHomeWidgetBridge.standingsRepository;
    final oldResults = FmkHomeWidgetBridge.resultsRepository;
    FmkHomeWidgetBridge.standingsRepository = _NoStandings();
    FmkHomeWidgetBridge.resultsRepository = results;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const widgetChannel = MethodChannel('home_widget');
    const watchChannel = MethodChannel('fmk/watch');
    messenger.setMockMethodCallHandler(widgetChannel, (call) async {
      widgetCalls.add(call);
      return true;
    });
    messenger.setMockMethodCallHandler(watchChannel, (call) async {
      watchCalls.add(call.method);
      return call.method == 'hasWatch' ? hasWatch : null;
    });
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      FmkHomeWidgetBridge.standingsRepository = oldStandings;
      FmkHomeWidgetBridge.resultsRepository = oldResults;
      messenger.setMockMethodCallHandler(widgetChannel, null);
      messenger.setMockMethodCallHandler(watchChannel, null);
    });
  });

  Set<String> savedKeys() => {
    for (final call in widgetCalls)
      if (call.method == 'saveWidgetData')
        (call.arguments as Map)['id'] as String,
  };

  // 순서 주의: 결과 fetch 는 캐시(TTL)가 있어, 워치 없는 경우를 먼저 확인한다.
  test('워치 앱이 없으면 워치용 데이터도 결과 요청도 없다', () async {
    hasWatch = false;
    await FmkHomeWidgetBridge.update();

    expect(results.calls, 0);
    final keys = savedKeys();
    expect(keys, contains('scheduleGpName')); // 위젯 데이터는 평소대로.
    expect(keys, isNot(contains('scheduleCalendarV1')));
    expect(keys, isNot(contains('driverNamesKoJson')));
    expect(keys, isNot(contains('liveJsonUrl')));
    // 물어보고(hasWatch) 넘기기(sync)는 한다 — 네이티브가 워치 없으면 조용히 끝낸다.
    expect(watchCalls, ['hasWatch', 'sync']);
  });

  test('워치 앱이 있으면 일정 사본·이름표·라이브 주소를 저장한 뒤 넘긴다', () async {
    hasWatch = true;
    await FmkHomeWidgetBridge.update();

    expect(results.calls, 1);
    final keys = savedKeys();
    expect(keys, contains('scheduleCalendarV1'));
    expect(keys, contains('driverNamesKoJson'));
    expect(keys, contains('driverAccentsJson'));
    expect(keys, contains('liveJsonUrl'));
    expect(watchCalls, ['hasWatch', 'sync']);
    // 저장이 전부 끝난 뒤에 넘긴다(중간 상태가 워치로 가지 않게).
    expect(widgetCalls.last.method, 'updateWidget');
  });
}

class _NoStandings implements StandingsRepository {
  @override
  Future<StandingsSnapshot?> fetchLatest() async => null;
}

class _CountingResults extends HttpRaceResultsRepository {
  int calls = 0;

  @override
  Future<LatestRaceResult?> fetchLatest({int? season}) async {
    calls++;
    return null;
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fmk_app/models/live_session.dart';
import 'package:fmk_app/services/live_activity_service.dart';
import 'package:fmk_app/services/live_session_controller.dart';
import 'package:fmk_app/services/live_session_service.dart';
import 'package:fmk_app/services/my_picks_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('fmk/live_activity');
  final calls = <MethodCall>[];
  var enabled = false;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls.clear();
    enabled = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'setEnabled':
              enabled = (call.arguments as Map)['enabled'] == true;
              return null;
            case 'status':
              return {'enabled': enabled, 'supported': true, 'allowed': false};
            case 'start':
              return true;
            case 'getDesign':
              return 'auto';
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'opt-in remains distinct from OS permission; disabling is persisted',
    () async {
      await LiveActivityBridge.setEnabled(true);
      expect((await LiveActivityBridge.status())['enabled'], isTrue);
      expect((await LiveActivityBridge.status())['allowed'], isFalse);
      await LiveActivityBridge.setEnabled(false);
      expect((await LiveActivityBridge.status())['enabled'], isFalse);
      expect(calls.where((call) => call.method == 'start'), isEmpty);
    },
  );

  test('iOS does not receive Android status or debug calls', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await LiveActivityBridge.status(), isEmpty);
    expect(await LiveActivityBridge.debugDesign(), 'auto');
    await LiveActivityBridge.debugStop();
    expect(calls, isEmpty);
  });

  // 브리지는 정적이라 한 번만 묶인다. 시작·종료 정책을 한 테스트에서 차례로 본다.
  test('starts for any live session with MY DRIVER and never stops the '
      'native card when the session ends', () async {
    SharedPreferences.setMockInitialValues({'my_driver_code': 'HAM'});
    await myPicksController.load(force: true);
    const live = LiveSessionSnapshot(
      status: LiveSessionStatus.live,
      updatedAt: '2026-06-30T04:34:00.000Z',
      raceId: 'spain',
      raceName: '스페인 그랑프리',
      sessionType: 'Qualifying',
      sessionName: 'Qualifying',
    );
    const ended = LiveSessionSnapshot(
      status: LiveSessionStatus.ended,
      updatedAt: '2026-06-30T04:50:00.000Z',
      raceId: 'spain',
      raceName: '스페인 그랑프리',
      sessionType: 'Qualifying',
      sessionName: 'Qualifying',
    );
    final controller = LiveSessionController(
      _FakeLiveSessionService([
        LiveSessionFetchResult.success(live),
        LiveSessionFetchResult.success(ended),
      ]),
      now: () => DateTime(2026, 6, 30, 13, 34),
    );
    LiveActivityBridge.bindTo(controller);

    await controller.refresh();
    await pumpEventQueue();
    final start = calls.singleWhere((call) => call.method == 'start');
    final args = Map<String, dynamic>.from(start.arguments as Map);
    // 퀄리파잉도 대상이고(예전엔 레이스·스프린트만), MY DRIVER 가 네이티브로 넘어간다.
    expect(args['myDriver'], 'HAM');
    expect(args['raceName'], isNotEmpty);

    calls.clear();
    await controller.refresh();
    await pumpEventQueue();
    // 종료 뒤 결과 카드를 유지할지는 네이티브 서비스가 정한다 — 여기서 멈추면
    // 체커기 직후 결과 문구가 사라진다.
    expect(calls.where((call) => call.method.startsWith('stop')), isEmpty);
    expect(calls.where((call) => call.method == 'start'), isEmpty);
  });
}

class _FakeLiveSessionService extends LiveSessionService {
  _FakeLiveSessionService(this.results)
    : super(url: 'test://live', fallbackUrl: 'test://fallback');

  final List<LiveSessionFetchResult> results;
  int _calls = 0;

  @override
  Future<LiveSessionFetchResult> fetchResult() async {
    final index = _calls++;
    if (index >= results.length) return const LiveSessionFetchResult.failed();
    return results[index];
  }
}

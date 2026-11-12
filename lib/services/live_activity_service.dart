import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/drivers.dart';
import '../data/races.dart';
import '../models/live_session.dart';
import 'live_session_controller.dart';
import 'live_session_service.dart' show kLiveJsonUrl;
import 'my_picks_controller.dart';

/// Android Now Bar(Live Update) 카드의 시작 신호를 네이티브 서비스에 넘긴다.
///
/// 이 브리지는 **시작만** 맡는다. 세션이 라이브가 된 것을 앱이 보면 서비스를
/// 띄우고, 그 뒤 갱신·결과 유지·종료는 서비스가 live.json 을 직접 폴링하며
/// 스스로 판단한다(`NowBarLifecycle.kt`). 예전엔 스냅샷이 라이브가 아니면 여기서
/// 서비스를 멈췄는데, 그러면 체커기 직후 결과 카드가 곧바로 사라지고 퀄리파잉
/// 단계 사이(Q1 종료~Q2 시작)에도 카드가 내려갔다.
///
/// 켜고 끄는 설정은 네이티브 prefs 에 있어 앱이 꺼진 뒤에도 서비스가 따른다.
class LiveActivityBridge with WidgetsBindingObserver {
  LiveActivityBridge._();
  static final _observer = LiveActivityBridge._();
  static const _channel = MethodChannel('fmk/live_activity');
  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static LiveSessionController? _controller;
  static Future<void> _pending = Future.value();

  static void bindTo(LiveSessionController controller) {
    if (!isAndroid || _controller != null) return;
    _controller = controller;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openLive') openLiveRequested.value = true;
    });
    // 카드 탭으로 앱이 새로 켜진 경우(콜드 스타트)는 네이티브가 기억해 둔다.
    _channel
        .invokeMethod<bool>('consumeOpenLive')
        .then((pending) {
          if (pending == true) openLiveRequested.value = true;
        })
        .catchError((Object _) {});
    WidgetsBinding.instance.addObserver(_observer);
    controller.addListener(_queueSync);
    _queueSync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _queueSync();
  }

  /// Now Bar 카드(또는 "라이브 센터" 버튼)를 탭했다는 신호. 메인 셸이 듣고
  /// 라이브 탭으로 옮긴 뒤 [consumeOpenLive] 로 내린다.
  static final ValueNotifier<bool> openLiveRequested = ValueNotifier(false);

  static bool consumeOpenLive() {
    final requested = openLiveRequested.value;
    openLiveRequested.value = false;
    return requested;
  }

  static void _queueSync() {
    _pending = _pending.then((_) => _sync()).catchError((Object _) {});
  }

  static Future<void> _sync() async {
    // 포그라운드 서비스는 앱이 화면에 있을 때만 시작할 수 있다.
    if (WidgetsBinding.instance.lifecycleState != null &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final snapshot = _controller?.snapshot;
    // 연습·퀄리파잉·스프린트·레이스 모두 대상. 진행 중인 세션에서만 새로 띄운다.
    if (snapshot == null || snapshot.status != LiveSessionStatus.live) return;
    final race = resolveLiveRace(snapshot.raceId, snapshot.raceName);
    final picks = await myPicksController.load();
    await _channel.invokeMethod<bool>('start', {
      'liveJsonUrl': kLiveJsonUrl,
      'driverNames': driverNameKoByCode,
      'driverColors': _driverColors(),
      'raceName': race?.nameKo ?? snapshot.raceName ?? 'F1 라이브',
      'myDriver': picks.driverCode,
    });
  }

  static Future<Map<String, dynamic>> status() async {
    if (!isAndroid) return {};
    return Map<String, dynamic>.from(
      await _channel.invokeMapMethod<String, dynamic>('status') ?? {},
    );
  }

  static Future<void> setEnabled(bool enabled) async {
    await _channel.invokeMethod<void>('setEnabled', {'enabled': enabled});
    _queueSync();
    await _pending;
  }

  static Future<void> openSettings() =>
      _channel.invokeMethod<void>('openSettings');

  /// 선두 배지·진행 바 색. 네이티브는 TLA 로 찾고, 매핑에 없으면 앱 레드로 그린다.
  static Map<String, int> _driverColors() => {
    for (final code in driverNameKoByCode.keys)
      code: liveDriverAccent(code).toARGB32(),
  };

  /// Now Bar 표현(auto/metric/progress). 디버그 설정에서만 바꾼다.
  static const designs = ['auto', 'metric', 'progress'];

  static Future<String> debugDesign() async {
    if (!isAndroid) return 'auto';
    return await _channel.invokeMethod<String>('getDesign') ?? 'auto';
  }

  static Future<void> debugSetDesign(String design) async {
    if (isAndroid) {
      await _channel.invokeMethod<void>('setDesign', {'design': design});
    }
  }

  /// 떠 있는 카드를 내린다(설정은 그대로). 다음 동기화 때 세션이 라이브면 다시 뜬다.
  static Future<void> debugStop() async {
    if (isAndroid) await _channel.invokeMethod<void>('stop');
  }
}

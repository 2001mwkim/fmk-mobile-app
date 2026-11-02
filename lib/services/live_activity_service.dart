import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/drivers.dart';
import '../data/races.dart';
import '../models/live_session.dart';
import 'live_session_controller.dart';
import 'live_session_service.dart' show kLiveJsonUrl;

/// Opt-in is stored natively so background work obeys it too.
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
    WidgetsBinding.instance.addObserver(_observer);
    controller.addListener(_queueSync);
    _queueSync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _queueSync();
  }

  static void _queueSync() {
    _pending = _pending.then((_) => _sync()).catchError((Object _) {});
  }

  static Future<void> _sync() async {
    if (WidgetsBinding.instance.lifecycleState != null &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final snapshot = _controller?.snapshot;
    if (snapshot == null ||
        !snapshot.isRaceOrSprint ||
        snapshot.status != LiveSessionStatus.live) {
      await _channel.invokeMethod<void>('stopLive');
      return;
    }
    final race = resolveLiveRace(snapshot.raceId, snapshot.raceName);
    await _channel.invokeMethod<bool>('start', {
      'liveJsonUrl': kLiveJsonUrl,
      'driverNames': driverNameKoByCode,
      'driverColors': _driverColors(),
      'raceName': race?.nameKo ?? snapshot.raceName ?? 'F1 라이브',
      'sessionName': snapshot.sessionTitleKo,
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

  /// Now Bar 시안(classic/progress/metric/auto). 디버그 설정에서만 바꾼다.
  static const designs = ['auto', 'progress', 'metric', 'classic'];

  static Future<String> debugDesign() async {
    if (!isAndroid) return 'auto';
    return await _channel.invokeMethod<String>('getDesign') ?? 'auto';
  }

  static Future<void> debugSetDesign(String design) async {
    if (isAndroid) {
      await _channel.invokeMethod<void>('setDesign', {'design': design});
    }
  }

  static Future<bool> debugStartDemo() async =>
      isAndroid &&
      (await _channel.invokeMethod<bool>('startDemo', {
            'driverColors': _driverColors(),
          }) ??
          false);

  static Future<void> debugStop() async {
    if (isAndroid) await _channel.invokeMethod<void>('stop');
  }
}

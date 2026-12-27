import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'error_reporting.dart';
import 'genesis_follow_controller.dart';

/// 앱이 보여주는 종목. 홈 제목('Via Formula ▾')을 눌러 오간다.
///
/// WEC 는 F1 홈 맨 아래 카드로 두면 묻혀서(2026-12-27 피드백) 종목 자체를 전환하는
/// 방식으로 바꿨다 — 제목과 하단 탭이 함께 바뀐다.
enum AppMode { formula, endurance }

const String appModePrefsKey = 'app_mode';

class AppModeController extends ChangeNotifier {
  AppModeController({GenesisFollowController? follow})
    // ignore: prefer_initializing_formals
    : _follow = follow;

  final GenesisFollowController? _follow;
  AppMode _mode = AppMode.formula;

  AppMode get mode => _mode;

  /// 마지막에 보던 종목으로 연다.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(appModePrefsKey);
      final mode = AppMode.values.where((m) => m.name == stored).firstOrNull;
      if (mode != null && mode != _mode) {
        _mode = mode;
        notifyListeners();
      }
    } catch (error, stack) {
      reportSilentFailure('app_mode_prefs', error, stack);
    }
  }

  Future<void> setMode(AppMode mode) async {
    // Endurance 에 한 번이라도 들어온 기기를 'WEC 팔로우'로 본다 — 설정의 팔로우
    // 스위치를 없앤 대신이다. 위젯·알림·6시간 캐시 요청이 이 값으로 켜진다.
    if (mode == AppMode.endurance) {
      final follow = _follow ?? genesisFollowController;
      // 데이터 받기(최대 8초)를 기다리지 않는다 — 화면은 바로 넘어가고 받는 대로 채워진다.
      if (!follow.following) unawaited(follow.setFollowing(true));
    }
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(appModePrefsKey, mode.name);
    } catch (error, stack) {
      reportSilentFailure('app_mode_prefs', error, stack);
    }
  }
}

final AppModeController appModeController = AppModeController();

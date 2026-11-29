import 'package:shared_preferences/shared_preferences.dart';

import 'fmk_home_widget_bridge.dart';

const String widgetThemeModePrefsKey = 'widget_theme_mode';

/// 위젯 팔레트 정책. 기본은 dark — 앱이 다크 브랜드라 위젯도 다크가 기본이며,
/// 원하면 시스템 추종/라이트로 바꿀 수 있다. 네이티브(FmkWidgetTheme.kt)·
/// iOS(FmkTheme.swift)의 'widgetThemeMode' 키와 문자열로 수동 동기화.
enum WidgetThemeMode {
  dark('dark', '다크'),
  light('light', '라이트'),
  system('system', '시스템');

  const WidgetThemeMode(this.storageValue, this.label);

  final String storageValue;
  final String label;

  static WidgetThemeMode fromStorage(String? value) {
    return WidgetThemeMode.values.firstWhere(
      (mode) => mode.storageValue == value,
      orElse: () => WidgetThemeMode.dark,
    );
  }
}

const String widgetBgTransparencyPrefsKey = 'widget_bg_transparency';

/// 위젯 배경 투명도(%). 0 = 불투명(기본), 100 = 배경 없음(글자만). 처음엔
/// 25% 단계였지만 중간 단계는 쓸모가 적어 둘로 줄였다(2026-11). Android 전용 —
/// FmkWidgetTheme.kt 가 50 을 기준으로 투명 여부를 가른다.
const List<int> widgetTransparencySteps = [0, 100];

/// 저장값을 0/100 으로 맞춘다(없으면 0, 예전 25% 단계 값은 가까운 쪽으로).
int snapWidgetTransparency(int? value) => (value ?? 0) >= 50 ? 100 : 0;

class WidgetThemeController {
  const WidgetThemeController();

  Future<WidgetThemeMode> load() async {
    final prefs = await SharedPreferences.getInstance();
    return WidgetThemeMode.fromStorage(
      prefs.getString(widgetThemeModePrefsKey),
    );
  }

  Future<void> save(WidgetThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(widgetThemeModePrefsKey, mode.storageValue);
    await FmkHomeWidgetBridge.updateTheme(mode.storageValue);
  }

  Future<int> loadTransparency() async {
    final prefs = await SharedPreferences.getInstance();
    return snapWidgetTransparency(prefs.getInt(widgetBgTransparencyPrefsKey));
  }

  Future<void> saveTransparency(int percent) async {
    final snapped = snapWidgetTransparency(percent);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(widgetBgTransparencyPrefsKey, snapped);
    await FmkHomeWidgetBridge.updateBackgroundTransparency(snapped);
  }
}

const WidgetThemeController widgetThemeController = WidgetThemeController();

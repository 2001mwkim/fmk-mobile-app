package kr.formulamagazine.fmk

import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import android.os.Build
import android.widget.RemoteViews

private const val WIDGET_THEME_KEY = "widgetThemeMode"
private const val WIDGET_BG_TRANSPARENCY_KEY = "widgetBgTransparency"

/**
 * 앱 설정(dark/light/system)이 확정하는 야간모드 여부. 기본은 dark.
 * system 이면 기기의 현재 라이트/다크 설정을 읽는다.
 */
internal fun Context.fmkWidgetNight(data: SharedPreferences): Boolean {
  return when (data.getString(WIDGET_THEME_KEY, "dark")) {
    "light" -> false
    "system" ->
        (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
    else -> true // dark(기본)
  }
}

/**
 * 위젯 텍스트 색(@color 리소스) 조회용 Context. 항상 [fmkWidgetNight] 로 확정한
 * 야간모드를 강제한 설정 Context 를 돌려준다. RemoteViews 의 setTextColor 는
 * 이 Context 로 색을 해석해야 배경 drawable([applyFmkWidgetBackground])과 항상
 * 일치한다 — 런처의 시스템 모드에 의존하면 다크 배경에 검은 글씨가 묻히는
 * 버그가 난다. dark/light 는 그대로, system 은 기기 설정을 읽어 강제한다.
 */
internal fun Context.forFmkWidgetTheme(data: SharedPreferences): Context {
  val night = fmkWidgetNight(data)
  val configuration = Configuration(resources.configuration)
  val nightFlag =
      if (night) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO
  configuration.uiMode =
      (configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or nightFlag
  return createConfigurationContext(configuration)
}

internal fun Context.fmkColor(resId: Int): Int =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) getColor(resId)
    else @Suppress("DEPRECATION") resources.getColor(resId)

/**
 * 위젯 루트 배경을 확정 야간모드에 맞는 하드코딩 색 drawable 로 지정한다.
 * RemoteViews 배경은 런처가 inflate 하므로 @color 대신 하드코딩 drawable
 * (widget_bg_dark/light)을 써야 텍스트 색과 어긋나지 않는다.
 */
internal fun RemoteViews.applyFmkWidgetBackground(
    context: Context,
    data: SharedPreferences,
    rootId: Int,
) {
  val night = context.fmkWidgetNight(data)
  val drawable =
      when (fmkWidgetBgTransparency(data)) {
        25 -> if (night) R.drawable.widget_bg_dark_t25 else R.drawable.widget_bg_light_t25
        50 -> if (night) R.drawable.widget_bg_dark_t50 else R.drawable.widget_bg_light_t50
        75 -> if (night) R.drawable.widget_bg_dark_t75 else R.drawable.widget_bg_light_t75
        100 -> R.drawable.widget_bg_clear
        else -> if (night) R.drawable.widget_bg_dark else R.drawable.widget_bg_light
      }
  setInt(rootId, "setBackgroundResource", drawable)
}

/**
 * 설정 › 위젯 › 배경 투명도(0/25/50/75/100, 기본 0 = 불투명). 브리지
 * updateBackgroundTransparency 가 'widgetBgTransparency' 키로 저장한다.
 * 플러그인이 Dart int 를 Int/Long 어느 쪽으로 넣든 읽히도록 Number 로 받고,
 * 단계 밖의 값은 가장 가까운 단계로 맞춘다(단계별 drawable 만 있어서).
 */
internal fun fmkWidgetBgTransparency(data: SharedPreferences): Int {
  val raw = (data.all[WIDGET_BG_TRANSPARENCY_KEY] as? Number)?.toInt() ?: 0
  return ((raw.coerceIn(0, 100) + 12) / 25) * 25
}

/**
 * 글자 그림자까지 반영한 위젯 레이아웃. 배경 투명도 50% 이상이면 배경화면 위에서
 * 글씨가 묻히므로 그림자 래퍼(_shadow_dark/_shadow_light)를 고르고, 그 밖에는
 * [base](그림자 없음)를 그대로 쓴다. RemoteViews 에는 그림자를 켜는 호출이 없어
 * 레이아웃을 갈아 끼우는 방식이다 — 세 래퍼 모두 같은 *_content 를 include 하므로
 * 뷰 id 는 동일하다. 새 위젯 레이아웃을 만들면 래퍼 3개와 이 표를 함께 추가할 것.
 */
internal fun Context.fmkWidgetLayout(data: SharedPreferences, base: Int): Int {
  if (fmkWidgetBgTransparency(data) < 50) return base
  val night = fmkWidgetNight(data)
  return when (base) {
    R.layout.widget_fmk_default ->
        if (night) R.layout.widget_fmk_default_shadow_dark
        else R.layout.widget_fmk_default_shadow_light
    R.layout.widget_fmk_compact ->
        if (night) R.layout.widget_fmk_compact_shadow_dark
        else R.layout.widget_fmk_compact_shadow_light
    R.layout.widget_fmk_standings ->
        if (night) R.layout.widget_fmk_standings_shadow_dark
        else R.layout.widget_fmk_standings_shadow_light
    R.layout.widget_fmk_standings_compact ->
        if (night) R.layout.widget_fmk_standings_compact_shadow_dark
        else R.layout.widget_fmk_standings_compact_shadow_light
    R.layout.widget_fmk_my_driver ->
        if (night) R.layout.widget_fmk_my_driver_shadow_dark
        else R.layout.widget_fmk_my_driver_shadow_light
    R.layout.widget_fmk_my_driver_wide ->
        if (night) R.layout.widget_fmk_my_driver_wide_shadow_dark
        else R.layout.widget_fmk_my_driver_wide_shadow_light
    R.layout.widget_fmk_my_team ->
        if (night) R.layout.widget_fmk_my_team_shadow_dark
        else R.layout.widget_fmk_my_team_shadow_light
    R.layout.widget_fmk_my_team_wide ->
        if (night) R.layout.widget_fmk_my_team_wide_shadow_dark
        else R.layout.widget_fmk_my_team_wide_shadow_light
    else -> base
  }
}

/** Subtle inset panel used by the wide MY PICKS layouts. */
internal fun RemoteViews.applyFmkWidgetCard(
    context: Context,
    data: SharedPreferences,
    viewId: Int,
) {
  val drawable =
      if (context.fmkWidgetNight(data)) R.drawable.widget_stat_card_dark
      else R.drawable.widget_stat_card_light
  setInt(viewId, "setBackgroundResource", drawable)
}

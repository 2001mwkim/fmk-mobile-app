package kr.formulamagazine.fmk

import android.content.Context
import android.content.ContextWrapper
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
  return FmkWidgetContext(createConfigurationContext(configuration), fmkWidgetTransparent(data))
}

/** [forFmkWidgetTheme] 이 돌려주는 Context — 투명 배경 여부를 [fmkColor] 까지 실어 나른다. */
internal class FmkWidgetContext(base: Context, val transparent: Boolean) : ContextWrapper(base)

/**
 * 위젯 텍스트 색. 투명 배경에서는 보조 글씨를 한 단계씩 진하게 올린다
 * (text→white, dim→text, faint·ghost→dim) — 불투명 카드 위에서 고른 회색
 * 단계는 배경화면 위에서 대비가 모자라 읽히지 않는다. 다크·라이트 모두 같은
 * 팔레트 안에서 올리므로 값은 colors.xml 만 따른다.
 */
internal fun Context.fmkColor(resId: Int): Int {
  val resolved =
      if (this is FmkWidgetContext && transparent) {
        when (resId) {
          R.color.fmk_text -> R.color.fmk_white
          R.color.fmk_dim -> R.color.fmk_text
          R.color.fmk_faint, R.color.fmk_ghost -> R.color.fmk_dim
          else -> resId
        }
      } else {
        resId
      }
  return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) getColor(resolved)
  else @Suppress("DEPRECATION") resources.getColor(resolved)
}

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
  val drawable =
      when {
        fmkWidgetTransparent(data) -> R.drawable.widget_bg_clear
        context.fmkWidgetNight(data) -> R.drawable.widget_bg_dark
        else -> R.drawable.widget_bg_light
      }
  setInt(rootId, "setBackgroundResource", drawable)
}

/**
 * 설정 › 위젯 › 배경(불투명/투명). 브리지 updateBackgroundTransparency 가
 * 'widgetBgTransparency' 키에 0 또는 100 을 저장한다. 처음엔 25% 단계였지만
 * 중간 단계는 쓸모가 적어 둘로 줄였다(2026-11) — 예전 값이 남아 있어도 50 을
 * 기준으로 갈린다. 플러그인이 Dart int 를 Int/Long 어느 쪽으로 넣든 읽히도록
 * Number 로 받는다.
 */
internal fun fmkWidgetTransparent(data: SharedPreferences): Boolean =
    ((data.all[WIDGET_BG_TRANSPARENCY_KEY] as? Number)?.toInt() ?: 0) >= 50

/**
 * 글자 그림자까지 반영한 위젯 레이아웃. 투명 배경 + 다크 테마(흰 글씨)일 때만
 * 그림자 래퍼(_shadow_dark)를 고른다 — 흰 글씨는 밝은 배경화면에서 묻히기
 * 때문이다. 라이트 테마(검은 글씨)는 밝은 후광을 넣어 봤지만 글씨가 번져 보여
 * 뺐다(2026-11 실기기 확인). RemoteViews 에는 그림자를 켜는 호출이 없어 레이아웃을
 * 갈아 끼우는 방식이고, 두 래퍼가 같은 *_content 를 include 하므로 뷰 id 는
 * 동일하다. 새 위젯 레이아웃을 만들면 래퍼 2개와 이 표를 함께 추가할 것.
 */
internal fun Context.fmkWidgetLayout(data: SharedPreferences, base: Int): Int {
  if (!fmkWidgetTransparent(data) || !fmkWidgetNight(data)) return base
  return when (base) {
    R.layout.widget_fmk_default -> R.layout.widget_fmk_default_shadow_dark
    R.layout.widget_fmk_compact -> R.layout.widget_fmk_compact_shadow_dark
    R.layout.widget_fmk_standings -> R.layout.widget_fmk_standings_shadow_dark
    R.layout.widget_fmk_standings_compact -> R.layout.widget_fmk_standings_compact_shadow_dark
    R.layout.widget_fmk_my_driver -> R.layout.widget_fmk_my_driver_shadow_dark
    R.layout.widget_fmk_my_driver_wide -> R.layout.widget_fmk_my_driver_wide_shadow_dark
    R.layout.widget_fmk_my_team -> R.layout.widget_fmk_my_team_shadow_dark
    R.layout.widget_fmk_my_team_wide -> R.layout.widget_fmk_my_team_wide_shadow_dark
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

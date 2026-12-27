package kr.formulamagazine.fmk

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import android.content.res.Configuration
import android.graphics.Color
import android.os.Build
import android.view.View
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
    R.layout.widget_fmk_wec_schedule -> R.layout.widget_fmk_wec_schedule_shadow_dark
    R.layout.widget_fmk_wec_schedule_wide -> R.layout.widget_fmk_wec_schedule_wide_shadow_dark
    R.layout.widget_fmk_wec_team -> R.layout.widget_fmk_wec_team_shadow_dark
    R.layout.widget_fmk_wec_team_wide -> R.layout.widget_fmk_wec_team_wide_shadow_dark
    else -> base
  }
}

/**
 * 순위 위젯 행의 MY 태그(내 드라이버/내 팀 표시)를 켜고 끈다. 불투명 배경에선
 * 레드 16% 틴트 + 레드 글씨, 투명 배경에선 레드 90% + 흰 글씨 — 배경화면 위에서는
 * 옅은 틴트가 묻혀서다. 배경 drawable 은 런처가 inflate 하므로 위젯 배경처럼
 * 테마별 하드코딩 파일(widget_my_tag_*)을 고른다. [theme] 은 [forFmkWidgetTheme] 의 Context.
 */
internal fun RemoteViews.applyFmkMyTag(
    theme: Context,
    data: SharedPreferences,
    viewId: Int,
    visible: Boolean,
) {
  setViewVisibility(viewId, if (visible) View.VISIBLE else View.GONE)
  if (!visible) return
  val night = theme.fmkWidgetNight(data)
  if (fmkWidgetTransparent(data)) {
    setInt(
        viewId,
        "setBackgroundResource",
        if (night) R.drawable.widget_my_tag_solid_dark else R.drawable.widget_my_tag_solid_light,
    )
    setTextColor(viewId, Color.WHITE)
  } else {
    setInt(
        viewId,
        "setBackgroundResource",
        if (night) R.drawable.widget_my_tag_dark else R.drawable.widget_my_tag_light,
    )
    setTextColor(viewId, theme.fmkColor(R.color.fmk_red))
  }
}

/**
 * 변동 표시(▲2/▼1)를 그린다. 변동이 없으면 숨긴다 — 브리지는 '변동 없음'을
 * '—'(순위 행)·'–'(구버전)·빈 값으로 저장하는데, 리디자인에서는 자리만 차지하는
 * 대시를 보여주지 않는다.
 */
internal fun RemoteViews.setFmkChange(viewId: Int, label: String?, color: Int) {
  val has = fmkHasChange(label)
  setViewVisibility(viewId, if (has) View.VISIBLE else View.GONE)
  if (!has) return
  setTextViewText(viewId, label.orEmpty().trim())
  setTextColor(viewId, color)
}

/** 변동 라벨이 실제 변동(▲/▼)인지 — 빈 값과 대시는 '변동 없음'이다. */
internal fun fmkHasChange(label: String?): Boolean {
  val text = label?.trim().orEmpty()
  return text.isNotEmpty() && text != "—" && text != "–" && text != "-"
}

/**
 * 위젯용 영문 팀 표기: 대문자 + 꼬리의 ' RACING' 생략('Red Bull Racing' → 'RED BULL').
 * 팀 순위 4×2 와 MY TEAM 이 같은 규칙을 쓰도록 여기 한 곳에 둔다. 'Racing Bulls' 는
 * 꼬리가 아니라 그대로 남는다.
 */
internal fun fmkTeamDisplayName(nameEn: String): String =
    nameEn.trim().uppercase().removeSuffix(" RACING").trim()

/**
 * [text] 가 [availableDp] 폭에 한 줄로 들어가도록 글자 크기(sp)를 [maxSp]~[minSp] 에서
 * 고른다. RemoteViews 는 글자 폭을 잴 수 없고(뷰는 런처 프로세스에 있다) autoSize 도
 * wrap_content 높이에선 동작하지 않아, 글자 종류별 대략적인 폭 비율로 추정한다.
 * 추정이 빗나가도 TextView 의 말줄임이 받쳐 주므로 '대부분 안 잘리게'가 목표다.
 * 시스템 글꼴 배율(fontScale)이 크면 sp 가 dp 보다 커지므로 그만큼 더 줄인다.
 */
internal fun Context.fmkFitTextSp(
    text: String,
    maxSp: Float,
    minSp: Float,
    availableDp: Float,
): Float {
  var em = 0f
  for (ch in text) {
    em +=
        when {
          ch == ' ' -> 0.28f
          ch == 'I' || ch == '1' || ch == '.' || ch == '·' -> 0.34f
          ch == 'M' || ch == 'W' -> 0.88f
          ch.code >= 0x1100 -> 1.0f // 한글 등 전각 문자
          ch.isUpperCase() || ch.isDigit() -> 0.66f // sans-serif-black 대문자·숫자
          else -> 0.56f
        }
  }
  if (em <= 0f) return maxSp
  val fontScale = resources.configuration.fontScale.takeIf { it > 0f } ?: 1f
  val fit = availableDp / (em * fontScale)
  return fit.coerceIn(minSp, maxSp)
}

/**
 * 선택 정수 키 읽기. 키가 없거나(업데이트 뒤 앱을 아직 열지 않은 기기) 플러그인이
 * Long 으로 저장했어도 예외 없이 읽히도록 Number 로 받는다.
 */
internal fun SharedPreferences.fmkInt(key: String, default: Int = 0): Int =
    (all[key] as? Number)?.toInt() ?: default

/** dp → px(RemoteViews 의 setViewPadding·setMaxWidth 는 px 를 받는다). */
internal fun Context.fmkDp(dp: Float): Int = (dp * resources.displayMetrics.density + 0.5f).toInt()

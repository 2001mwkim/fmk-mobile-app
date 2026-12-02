package kr.formulamagazine.fmk

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider

// 글자 크기 맞춤(fmkFitTextSp)용 본문 폭 어림값 — 레이아웃 XML 과 함께 바꿀 것.
// Android 12+ 는 크기별 RemoteViews 묶음을 한 번에 넘겨서 실제 폭을 알 수 없다.
// 시안 기준 폭(2×2 ≈ 160dp, 4×2 ≈ 336dp)에서 패딩·세로 줄·옆 칸을 뺀 값에
// 런처별 편차를 감안해 조금 줄여 잡았다.
/** 2×2: 160 − 패딩 32 − 세로 줄 4 − 간격 11 = 113 → 104. */
private const val COMPACT_TEXT_DP = 104f
/** MY TEAM 4×2 왼쪽 칸: 336 − 패딩 36 − 세로 줄 4 − 간격 28 − 오른쪽 칸 112 = 156 → 144. */
private const val TEAM_WIDE_TEXT_DP = 144f

/**
 * MY DRIVER / MY TEAM 위젯(2×2 + 가로로 늘린 4×2). iOS MY PICKS 위젯의 Android 대응.
 *
 * 레이아웃은 2026-12 리디자인(docs/widget_redesign_spec.md §5~§7): 맨 왼쪽에 위젯
 * 안쪽 높이를 꽉 채우는 팀 컬러 세로 줄, 킥커 + 큰 약어, 카드 배경 없는 숫자.
 * 글로우와 stat 카드 배경은 없앴다. 데이터 키(myDriver·myTeam 접두)는
 * lib/services/fmk_home_widget_bridge.dart 의 _saveMyPicksPayload 와 수동 동기화.
 */
abstract class FmkMyPickWidgetProvider : HomeWidgetProvider() {
  protected abstract val tag: String
  protected abstract val compactLayoutRes: Int
  protected abstract val wideLayoutRes: Int
  protected abstract val keyPrefix: String
  protected abstract val ids: Ids

  /** 2×2·4×2 레이아웃이 공유하는 뷰 id(두 레이아웃에서 이름이 같다). */
  class Ids(
      val root: Int, val bar: Int, val content: Int, val empty: Int,
      val kicker: Int, val change: Int, val code: Int,
      val pos: Int, val pts: Int, val ptsLabel: Int,
      /** 빈 상태(미설정) 텍스트 — 킥커/안내는 콤팩트·와이드 공통, 힌트는 콤팩트 전용. */
      val emptyKicker: Int, val emptyTitle: Int, val emptyHint: Int,
  )

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    appWidgetIds.forEach { widgetId ->
      val views = buildViewsSafely(context, appWidgetManager, widgetId, widgetData)
      try {
        appWidgetManager.updateAppWidget(widgetId, views)
      } catch (error: Throwable) {
        Log.e(tag, "updateAppWidget failed for id=$widgetId", error)
      }
    }
  }

  override fun onAppWidgetOptionsChanged(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetId: Int,
      newOptions: Bundle?,
  ) {
    super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
    try {
      onUpdate(context, appWidgetManager, intArrayOf(appWidgetId), HomeWidgetPlugin.getData(context))
    } catch (error: Throwable) {
      Log.e(tag, "options-changed rebuild failed for id=$appWidgetId", error)
    }
  }

  private fun buildViewsSafely(
      context: Context,
      manager: AppWidgetManager,
      widgetId: Int,
      data: SharedPreferences,
  ): RemoteViews {
    return try {
      val compact = build(context, data, compactLayoutRes, wide = false)
      val wide = build(context, data, wideLayoutRes, wide = true)
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        RemoteViews(
            mapOf(
                SizeF(COMPACT_WIDTH_DP, WIDGET_HEIGHT_DP) to compact,
                SizeF(WIDE_WIDTH_DP, WIDGET_HEIGHT_DP) to wide,
            )
        )
      } else if (widgetMinWidth(manager, widgetId) >= WIDE_BREAKPOINT_DP) wide else compact
    } catch (error: Throwable) {
      Log.e(tag, "build failed, using minimal fallback", error)
      RemoteViews(context.packageName, compactLayoutRes)
    }
  }

  private fun widgetMinWidth(manager: AppWidgetManager, widgetId: Int): Int =
      try {
        manager.getAppWidgetOptions(widgetId)
            .getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
      } catch (error: Throwable) {
        Log.e(tag, "Failed to read widget width for id=$widgetId", error)
        0
      }

  /**
   * 약어·이름·보조 줄처럼 드라이버/팀마다 다른 부분을 채운다. [theme] 은 색 해석용
   * Context — 레이아웃의 정적 @color 글씨는 전부 여기서 [fmkColor] 로 다시 칠해야
   * 위젯 테마(다크/라이트)·투명 모드와 어긋나지 않는다.
   */
  protected abstract fun bindIdentity(
      views: RemoteViews,
      data: SharedPreferences,
      theme: Context,
      wide: Boolean,
  )

  private fun build(
      context: Context,
      data: SharedPreferences,
      layoutRes: Int,
      wide: Boolean,
  ): RemoteViews {
    val theme = context.forFmkWidgetTheme(data)
    return RemoteViews(context.packageName, context.fmkWidgetLayout(data, layoutRes)).apply {
      applyFmkWidgetBackground(theme, data, ids.root)
      val isSet = data.getInt("${keyPrefix}Set", 0) == 1
      setOnClickPendingIntent(
          ids.root,
          HomeWidgetLaunchIntent.getActivity(
              context, MainActivity::class.java,
              Uri.parse(if (isSet) "fmkwidget://standings" else "fmkwidget://mypicks"),
          ),
      )
      if (!isSet) {
        setViewVisibility(ids.content, View.GONE)
        setViewVisibility(ids.empty, View.VISIBLE)
        // 빈 상태 텍스트도 테마 Context 로 강제 — 런처 모드에 맡기면 "다크 고정 +
        // 기기 라이트"에서 어두운 배경에 어두운 글씨가 된다.
        setTextColor(ids.emptyKicker, theme.fmkColor(R.color.fmk_dim))
        setTextColor(ids.emptyTitle, theme.fmkColor(R.color.fmk_text))
        if (!wide) setTextColor(ids.emptyHint, theme.fmkColor(R.color.fmk_ghost))
        return@apply
      }
      setViewVisibility(ids.content, View.VISIBLE)
      setViewVisibility(ids.empty, View.GONE)

      val white = theme.fmkColor(R.color.fmk_white)
      val dim = theme.fmkColor(R.color.fmk_dim)
      setTextColor(ids.kicker, dim)
      setTextColor(ids.code, white)
      setTextColor(ids.pos, white)
      setTextColor(ids.pts, white)
      setTextColor(ids.ptsLabel, dim)
      // 팀 컬러는 맨 왼쪽 세로 줄 하나로만 쓴다.
      setInt(ids.bar, "setColorFilter", color(data, "${keyPrefix}Color"))

      bindIdentity(this, data, theme, wide)

      val found = data.getInt("${keyPrefix}Found", 0) == 1
      val pos = if (found) data.getInt("${keyPrefix}Pos", 0) else 0
      val pts = if (found) data.getString("${keyPrefix}Pts", "").orEmpty().trim() else ""
      setTextViewText(ids.pos, if (pos > 0) "P$pos" else "–")
      setTextViewText(ids.pts, pts)
      // 숫자 없이 'PTS' 만 남지 않게 한다(순위표에서 못 찾은 경우). 자리는 지킨다.
      setViewVisibility(ids.ptsLabel, if (pts.isEmpty()) View.INVISIBLE else View.VISIBLE)
      setFmkChange(
          ids.change,
          if (found) data.getString("${keyPrefix}Change", "") else "",
          color(data, "${keyPrefix}ChangeColor", dim),
      )
    }
  }

  protected fun color(data: SharedPreferences, key: String, fallback: Int = FMK_RED): Int {
    val stored = try { data.getInt(key, fallback) } catch (error: Throwable) {
      Log.e(tag, "Failed to read color for key=$key", error)
      fallback
    }
    return if (stored == 0) fallback else stored
  }

  companion object {
    private const val COMPACT_WIDTH_DP = 110f
    private const val WIDE_WIDTH_DP = 250f
    private const val WIDGET_HEIGHT_DP = 110f
    private const val WIDE_BREAKPOINT_DP = 220
    private const val FMK_RED = -1095588
  }
}

class FmkMyDriverWidgetProvider : FmkMyPickWidgetProvider() {
  override val tag = "FmkMyDriverWidget"
  override val compactLayoutRes = R.layout.widget_fmk_my_driver
  override val wideLayoutRes = R.layout.widget_fmk_my_driver_wide
  override val keyPrefix = "myDriver"
  override val ids = Ids(
      R.id.widget_root_my_driver, R.id.iv_myDriver_bar,
      R.id.grp_myDriver_content, R.id.grp_myDriver_empty, R.id.tv_myDriver_kicker,
      R.id.tv_myDriver_change, R.id.tv_myDriver_code,
      R.id.tv_myDriver_pos, R.id.tv_myDriver_pts, R.id.tv_myDriver_pts_label,
      R.id.tv_myDriver_empty_kicker, R.id.tv_myDriver_empty_title, R.id.tv_myDriver_empty_hint)

  override fun bindIdentity(
      views: RemoteViews,
      data: SharedPreferences,
      theme: Context,
      wide: Boolean,
  ) {
    val code = data.getString("myDriverCode", "").orEmpty()
    val nameEn = data.getString("myDriverNameEn", "").orEmpty().ifEmpty { code }
    val teamEn = data.getString("myDriverTeamEn", "").orEmpty()
    views.setTextViewText(R.id.tv_myDriver_code, code.ifEmpty { "–" })
    if (!wide) {
      // 2×2: 약어 아래 한 줄은 영문 이름(팀은 세로 줄 색으로 대신한다).
      views.setTextViewText(R.id.tv_myDriver_sub, nameEn)
      views.setTextColor(R.id.tv_myDriver_sub, theme.fmkColor(R.color.fmk_dim))
      return
    }
    // 4×2: 영문 이름 + 팀 두 줄, 오른쪽 숫자 위에 POS 킥커.
    views.setTextViewText(R.id.tv_myDriver_name, nameEn)
    views.setTextColor(R.id.tv_myDriver_name, theme.fmkColor(R.color.fmk_text))
    views.setTextViewText(R.id.tv_myDriver_sub, teamEn)
    views.setTextColor(R.id.tv_myDriver_sub, theme.fmkColor(R.color.fmk_dim))
    views.setViewVisibility(R.id.tv_myDriver_sub, if (teamEn.isEmpty()) View.GONE else View.VISIBLE)
    views.setTextColor(R.id.tv_myDriver_pos_label, theme.fmkColor(R.color.fmk_dim))
  }
}

class FmkMyTeamWidgetProvider : FmkMyPickWidgetProvider() {
  override val tag = "FmkMyTeamWidget"
  override val compactLayoutRes = R.layout.widget_fmk_my_team
  override val wideLayoutRes = R.layout.widget_fmk_my_team_wide
  override val keyPrefix = "myTeam"
  override val ids = Ids(
      R.id.widget_root_my_team, R.id.iv_myTeam_bar,
      R.id.grp_myTeam_content, R.id.grp_myTeam_empty, R.id.tv_myTeam_kicker,
      R.id.tv_myTeam_change, R.id.tv_myTeam_code,
      R.id.tv_myTeam_pos, R.id.tv_myTeam_pts, R.id.tv_myTeam_pts_label,
      R.id.tv_myTeam_empty_kicker, R.id.tv_myTeam_empty_title, R.id.tv_myTeam_empty_hint)

  override fun bindIdentity(
      views: RemoteViews,
      data: SharedPreferences,
      theme: Context,
      wide: Boolean,
  ) {
    // 팀 순위 위젯과 같은 표기('RED BULL') — 영문명이 없으면 한글명, 약어 순.
    val team =
        fmkTeamDisplayName(data.getString("myTeamEn", "").orEmpty())
            .ifEmpty { data.getString("myTeamKo", "").orEmpty() }
            .ifEmpty { data.getString("myTeamCode", "").orEmpty() }
            .ifEmpty { "–" }
    views.setTextViewText(R.id.tv_myTeam_code, team)
    // 팀명은 'AUDI' 부터 'ASTON MARTIN' 까지 길이가 달라, 시안 크기를 상한으로
    // 폭에 맞춰 줄인다(말줄임된 팀명은 읽을 수 없다).
    views.setTextViewTextSize(
        R.id.tv_myTeam_code,
        TypedValue.COMPLEX_UNIT_SP,
        if (wide) theme.fmkFitTextSp(team, 34f, 16f, TEAM_WIDE_TEXT_DP)
        else theme.fmkFitTextSp(team, 24f, 12f, COMPACT_TEXT_DP),
    )

    if (!wide) {
      val drivers =
          listOf("myTeamD1Code", "myTeamD2Code")
              .map { data.getString(it, "").orEmpty() }
              .filter { it.isNotEmpty() }
              .joinToString(" · ")
      views.setTextViewText(R.id.tv_myTeam_sub, drivers)
      views.setTextColor(R.id.tv_myTeam_sub, theme.fmkColor(R.color.fmk_dim))
      return
    }
    views.setTextColor(R.id.tv_myTeam_drivers_label, theme.fmkColor(R.color.fmk_dim))
    bindDriverRow(data, views, theme, 1, R.id.row_myTeam_d1,
        R.id.tv_myTeam_d1_code, R.id.tv_myTeam_d1_pos, R.id.tv_myTeam_d1_pts)
    bindDriverRow(data, views, theme, 2, R.id.row_myTeam_d2,
        R.id.tv_myTeam_d2_code, R.id.tv_myTeam_d2_pos, R.id.tv_myTeam_d2_pts)
  }

  /** 4×2 오른쪽 칸의 소속 드라이버 한 행(약어 · 순위 · 포인트). 드라이버가 없으면 자리만 둔다. */
  private fun bindDriverRow(
      data: SharedPreferences, views: RemoteViews, theme: Context,
      index: Int, rowId: Int, codeId: Int, posId: Int, ptsId: Int,
  ) {
    val code = data.getString("myTeamD${index}Code", "").orEmpty()
    views.setViewVisibility(rowId, if (code.isEmpty()) View.INVISIBLE else View.VISIBLE)
    if (code.isEmpty()) return
    val position = data.getInt("myTeamD${index}Pos", 0)
    views.setTextViewText(codeId, code)
    views.setTextViewText(posId, if (position > 0) "P$position" else "–")
    views.setTextViewText(ptsId, data.getString("myTeamD${index}Pts", "").orEmpty())
    views.setTextColor(codeId, theme.fmkColor(R.color.fmk_white))
    views.setTextColor(posId, theme.fmkColor(R.color.fmk_dim))
    views.setTextColor(ptsId, theme.fmkColor(R.color.fmk_white))
  }
}

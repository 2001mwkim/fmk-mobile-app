package kr.formulamagazine.fmk

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Bundle
import android.util.Log
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * 챔피언십 순위 위젯(기본 = 드라이버). 예전엔 토글로 드라이버↔컨스트럭터를
 * 오갔지만, 위젯을 종류별로 분리(iOS 와 동일)하면서 토글을 제거하고 각 위젯이
 * 한 순위만 고정 표시한다. 컨스트럭터는 [FmkConstructorStandingsWidgetProvider]
 * 서브클래스가 [showTeams] 만 true 로 바꿔 재사용한다.
 *
 * 레이아웃은 2026-12 리디자인(docs/widget_redesign_spec.md §3·§4): 4×2 는 1위를
 * 왼쪽에 크게 세우고 2~5위를 오른쪽 4행으로, 2×2 는 Top 3 만. 내 드라이버/내 팀
 * (MY PICKS) 행에는 MY 태그를 붙인다. Top 5 밖의 내 드라이버는 표시하지 않는다
 * (사용자 미결정 사항이라 동작을 바꾸지 않았다).
 *
 * 데이터 키(stDriver·stTeam 접두)는 lib/services/fmk_home_widget_bridge.dart 의
 * _saveStandingsPayload 와 수동 동기화. 색/배경/테마 헬퍼는 FmkWidgetTheme.kt.
 */
open class FmkStandingsWidgetProvider : HomeWidgetProvider() {
  /** false = 드라이버 순위(stDriver), true = 컨스트럭터 순위(stTeam). */
  protected open val showTeams: Boolean = false

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    appWidgetIds.forEach { widgetId ->
      val views = buildViewsSafely(context, widgetData, widgetId, minWidthDp(appWidgetManager, widgetId))
      try {
        appWidgetManager.updateAppWidget(widgetId, views)
      } catch (error: Throwable) {
        Log.e(TAG, "updateAppWidget failed for id=$widgetId", error)
      }
    }
  }

  /** 리사이즈 시 사이즈에 맞는 레이아웃(2셀 폭 → 콤팩트)으로 다시 그린다. */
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
      Log.e(TAG, "options-changed rebuild failed for id=$appWidgetId", error)
    }
  }

  /** 위젯의 최소 폭(dp, 세로 화면 기준). 옵션을 못 읽으면 0. */
  private fun minWidthDp(manager: AppWidgetManager, widgetId: Int): Int {
    return try {
      manager.getAppWidgetOptions(widgetId)
          ?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) ?: 0
    } catch (error: Throwable) {
      Log.e(TAG, "Failed to read widget options for id=$widgetId", error)
      0
    }
  }

  private fun buildViewsSafely(
      context: Context,
      data: SharedPreferences,
      widgetId: Int,
      widthDp: Int,
  ): RemoteViews {
    val prefix = if (showTeams) "stTeam" else "stDriver"

    // 앱 설정(dark/light/system) 반영 색 해석용 Context(FmkWidgetTheme.kt).
    val renderContext = context.forFmkWidgetTheme(data)

    // 2셀 폭이면 콤팩트. 폭을 못 읽으면(0) 풀 레이아웃 쪽이 안전하다.
    if (widthDp in 1 until COMPACT_MAX_WIDTH_DP) {
      try {
        return buildCompact(renderContext, data, prefix)
      } catch (error: Throwable) {
        Log.e(TAG, "buildCompact failed for id=$widgetId, falling back to full", error)
      }
    }

    return try {
      buildFull(renderContext, data, prefix, widthDp)
    } catch (error: Throwable) {
      Log.e(TAG, "buildFull failed for id=$widgetId, using minimal fallback", error)
      RemoteViews(renderContext.packageName, R.layout.widget_fmk_standings)
    }
  }

  private fun buildFull(
      context: Context,
      data: SharedPreferences,
      prefix: String,
      widthDp: Int,
  ): RemoteViews {
    return RemoteViews(context.packageName, context.fmkWidgetLayout(data, R.layout.widget_fmk_standings)).apply {
      applyFmkWidgetBackground(context, data, R.id.widget_root_standings)
      // 순위 위젯 탭 → 순위 탭(딥링크 매핑: 앱 fmk_home_widget_bridge.dart).
      setOnClickPendingIntent(
          R.id.widget_root_standings,
          HomeWidgetLaunchIntent.getActivity(
              context, MainActivity::class.java, Uri.parse("fmkwidget://standings")),
      )

      val white = context.fmkColor(R.color.fmk_white)
      val dim = context.fmkColor(R.color.fmk_dim)

      // 오른쪽 칸은 XML 에서 150dp(팀 기준)다. 드라이버는 3글자 약어라 140dp 면
      // 충분해서 왼쪽 패딩 10dp 로 줄여 쓴다 — RemoteViews 는 API 31 전까지 뷰 폭을
      // 직접 바꿀 수 없어 패딩으로 맞춘다.
      setViewPadding(
          R.id.grp_st_rows, if (showTeams) 0 else context.fmkDp(ROWS_DRIVER_INSET_DP), 0, 0, 0)

      // ── 왼쪽: 1위 강조 ──
      val leaderKey = "${prefix}1"
      val hasLeader = data.getInt("${leaderKey}Visible", 0) == 1
      val leaderMine = hasLeader && isMine(data, leaderKey)
      val kind = if (showTeams) "TEAMS" else "DRIVERS"
      setTextViewText(
          R.id.tv_st_title,
          when {
            !hasLeader -> kind
            leaderMine -> "$kind · P${data.getInt("${leaderKey}Pos", 1)} · MY"
            else -> "$kind · P${data.getInt("${leaderKey}Pos", 1)}"
          },
      )
      setTextColor(R.id.tv_st_title, dim)
      // 맨 왼쪽 세로 줄은 1위의 팀 컬러.
      setInt(R.id.iv_st_stripe, "setColorFilter", rowColor(data, "${leaderKey}Color"))

      val leaderVisibility = if (hasLeader) View.VISIBLE else View.INVISIBLE
      setViewVisibility(R.id.tv_st1_name, leaderVisibility)
      setViewVisibility(R.id.tv_st1_pts, leaderVisibility)
      setViewVisibility(R.id.tv_st1_sub, leaderVisibility)
      if (hasLeader) {
        val label = rowLabel(data, leaderKey)
        setTextViewText(R.id.tv_st1_name, label)
        setTextColor(R.id.tv_st1_name, white)
        // 드라이버 TLA 는 44sp, 팀 영문명은 길어서 22sp 가 상한이다. 왼쪽 칸 폭에
        // 안 들어가는 이름('ASTON MARTIN', 약어 키가 없는 구버전 데이터의 한글
        // 이름)은 더 줄인다.
        val leftDp =
            (if (widthDp > 0) widthDp else DESIGN_WIDTH_DP) - LEFT_CHROME_DP - ROWS_WIDTH_DP
        setTextViewTextSize(
            R.id.tv_st1_name,
            TypedValue.COMPLEX_UNIT_SP,
            context.fmkFitTextSp(label, if (showTeams) 22f else 44f, 13f, leftDp.toFloat()),
        )
        val pts = data.getString("${leaderKey}Pts", "").orEmpty().trim()
        setTextViewText(R.id.tv_st1_pts, if (pts.isEmpty()) "" else "$pts PTS")
        setTextColor(R.id.tv_st1_pts, white)
        setTextViewText(R.id.tv_st1_sub, data.getString("${leaderKey}Name", "").orEmpty())
        setTextColor(R.id.tv_st1_sub, context.fmkColor(R.color.fmk_text))
      }

      // ── 오른쪽: 2~5위 ──
      val rowIds = intArrayOf(R.id.row_st_2, R.id.row_st_3, R.id.row_st_4, R.id.row_st_5)
      val posIds = intArrayOf(R.id.tv_st2_pos, R.id.tv_st3_pos, R.id.tv_st4_pos, R.id.tv_st5_pos)
      val nameIds = intArrayOf(R.id.tv_st2_name, R.id.tv_st3_name, R.id.tv_st4_name, R.id.tv_st5_name)
      val myIds = intArrayOf(R.id.tv_st2_my, R.id.tv_st3_my, R.id.tv_st4_my, R.id.tv_st5_my)
      val changeIds = intArrayOf(R.id.tv_st2_change, R.id.tv_st3_change, R.id.tv_st4_change, R.id.tv_st5_change)
      val ptsIds = intArrayOf(R.id.tv_st2_pts, R.id.tv_st3_pts, R.id.tv_st4_pts, R.id.tv_st5_pts)

      for (i in rowIds.indices) {
        val key = "$prefix${i + 2}"
        val visible = data.getInt("${key}Visible", 0) == 1
        // 행이 비어도 자리는 지킨다(INVISIBLE) — 남은 행이 늘어나 간격이 달라지면
        // 시즌 초(순위 5개 미만)에 표가 어색해진다.
        setViewVisibility(rowIds[i], if (visible) View.VISIBLE else View.INVISIBLE)
        if (!visible) continue

        setTextViewText(posIds[i], data.getInt("${key}Pos", i + 2).toString())
        setTextColor(posIds[i], dim)

        val label = rowLabel(data, key)
        val mine = isMine(data, key)
        setTextViewText(nameIds[i], label)
        setTextColor(nameIds[i], white)
        applyFmkMyTag(context, data, myIds[i], mine)

        // 드라이버 TLA(17sp)는 태그·변동·포인트와 함께 140dp 에 들어간다. 팀 영문명은
        // 길이가 제각각이라 남는 폭을 어림해 맞춘다: MY 태그가 붙는 행에서 이름이
        // 길면 변동 표시를 양보하고, 그래도 넘치면 글자를 12sp → 9sp 까지 줄인다.
        // 태그가 있는 행은 이름 폭에 상한을 걸어 태그가 밀려 잘리는 일을 막는다
        // (넘치면 이름이 말줄임된다).
        val change = data.getString("${key}Change", "")
        var showChange = fmkHasChange(change)
        if (showTeams && mine && label.length > TEAM_NAME_CHARS_WITH_TAG_AND_CHANGE) {
          showChange = false
        }
        if (showTeams) {
          val nameDp =
              TEAM_NAME_ROOM_DP - (if (mine) MY_TAG_DP else 0f) - (if (showChange) CHANGE_DP else 0f)
          setTextViewTextSize(
              nameIds[i],
              TypedValue.COMPLEX_UNIT_SP,
              context.fmkFitTextSp(label, 12f, 9f, nameDp),
          )
          setInt(nameIds[i], "setMaxWidth", if (mine) context.fmkDp(nameDp) else Int.MAX_VALUE)
        } else {
          setTextViewTextSize(nameIds[i], TypedValue.COMPLEX_UNIT_SP, 17f)
          setInt(nameIds[i], "setMaxWidth", Int.MAX_VALUE)
        }
        setFmkChange(
            changeIds[i],
            if (showChange) change else "",
            rowColor(data, "${key}ChangeColor", dim),
        )

        setTextViewText(ptsIds[i], data.getString("${key}Pts", "").orEmpty())
        setTextColor(ptsIds[i], white)
      }
    }
  }

  private fun buildCompact(
      context: Context,
      data: SharedPreferences,
      prefix: String,
  ): RemoteViews {
    return RemoteViews(context.packageName, context.fmkWidgetLayout(data, R.layout.widget_fmk_standings_compact)).apply {
      applyFmkWidgetBackground(context, data, R.id.widget_root_standings_compact)
      setOnClickPendingIntent(
          R.id.widget_root_standings_compact,
          HomeWidgetLaunchIntent.getActivity(
              context, MainActivity::class.java, Uri.parse("fmkwidget://standings")),
      )
      setTextViewText(R.id.tv_stc_title, if (showTeams) "CONSTRUCTORS" else "DRIVERS")
      setTextColor(R.id.tv_stc_title, context.fmkColor(R.color.fmk_dim))

      val rowIds = intArrayOf(R.id.row_stc_1, R.id.row_stc_2, R.id.row_stc_3)
      val posIds = intArrayOf(R.id.tv_stc1_pos, R.id.tv_stc2_pos, R.id.tv_stc3_pos)
      val nameIds = intArrayOf(R.id.tv_stc1_name, R.id.tv_stc2_name, R.id.tv_stc3_name)
      val ptsIds = intArrayOf(R.id.tv_stc1_pts, R.id.tv_stc2_pts, R.id.tv_stc3_pts)

      for (i in 0 until 3) {
        val key = "$prefix${i + 1}"
        val visible = data.getInt("${key}Visible", 0) == 1
        setViewVisibility(rowIds[i], if (visible) View.VISIBLE else View.INVISIBLE)
        if (!visible) continue

        setTextViewText(posIds[i], data.getInt("${key}Pos", i + 1).toString())
        setTextColor(posIds[i], context.fmkColor(R.color.fmk_dim))
        // 2셀 폭에선 한글 이름이 잘려서 약어(TLA/팀 3글자 약어)를 쓴다. 약어 키가
        // 없는 구버전 저장 데이터는 기존 이름으로 폴백.
        val short = data.getString("${key}Short", "").orEmpty().trim()
        setTextViewText(
            nameIds[i],
            short.ifEmpty { data.getString("${key}Name", "").orEmpty() },
        )
        setTextColor(nameIds[i], context.fmkColor(R.color.fmk_white))
        setTextViewText(ptsIds[i], data.getString("${key}Pts", "").orEmpty())
        setTextColor(ptsIds[i], context.fmkColor(R.color.fmk_white))
      }
    }
  }

  /**
   * 4×2 행의 약어 자리 글자. 드라이버는 TLA(stDriver{n}Short), 팀은 영문 대문자
   * 이름(stTeam{n}En → 'MERCEDES'/'RED BULL'). stTeam{n}Short 는 2×2 용 3글자
   * 약어('MER')라서 4×2 에는 2026-12 에 추가한 En 키를 쓰고, 그 키가 아직 없는
   * 기기에서는 약어 → 한글 이름 순으로 폴백한다.
   */
  private fun rowLabel(data: SharedPreferences, key: String): String {
    val short = data.getString("${key}Short", "").orEmpty().trim()
    val name = data.getString("${key}Name", "").orEmpty().trim()
    if (!showTeams) return short.ifEmpty { name }
    val english = fmkTeamDisplayName(data.getString("${key}En", "").orEmpty())
    return english.ifEmpty { short.ifEmpty { name } }
  }

  /**
   * 이 행이 MY PICKS 의 내 드라이버/내 팀인지. 새 키 없이 이미 저장되는 값으로
   * 판정한다 — 드라이버는 TLA(myDriverCode), 팀은 한글 팀명(myTeamKo, 순위 행의
   * Name 과 같은 teamKo) 우선에 약어(myTeamCode)를 보조로 본다.
   */
  private fun isMine(data: SharedPreferences, key: String): Boolean {
    val short = data.getString("${key}Short", "").orEmpty().trim()
    if (!showTeams) {
      if (data.getInt("myDriverSet", 0) != 1) return false
      val mine = data.getString("myDriverCode", "").orEmpty().trim()
      return mine.isNotEmpty() && mine.equals(short, ignoreCase = true)
    }
    if (data.getInt("myTeamSet", 0) != 1) return false
    val mineKo = data.getString("myTeamKo", "").orEmpty().trim()
    val name = data.getString("${key}Name", "").orEmpty().trim()
    if (mineKo.isNotEmpty() && name.isNotEmpty()) return mineKo == name
    val mineCode = data.getString("myTeamCode", "").orEmpty().trim()
    return mineCode.isNotEmpty() && mineCode.equals(short, ignoreCase = true)
  }

  private fun rowColor(data: SharedPreferences, key: String, fallback: Int = FMK_RED): Int {
    val stored = try {
      data.getInt(key, fallback)
    } catch (error: Throwable) {
      Log.e(TAG, "Failed to read color for key=$key", error)
      fallback
    }
    return if (stored == 0) fallback else stored
  }

  companion object {
    private const val TAG = "FmkStandingsWidget"
    private const val FMK_RED = -1095588 // 0xFFEF4444

    /**
     * 이 폭(dp) 미만이면 콤팩트(Top 3). 일정 위젯(250)보다 높은 이유: 오른쪽 칸이
     * 150dp 고정이라 300dp 아래에선 1위 칸이 80dp 도 안 남아 TLA·포인트가 잘린다.
     * 배율별 폭 표는 FmkHomeWidgetProvider 의 MEDIUM_MAX_WIDTH_DP 주석 — 중간 배율
     * 3칸(262dp)·크게 배율 4칸(278dp)이 여기서 콤팩트로 넘어간다. 콤팩트는 행이
     * 가로로 늘어나는 배치라 넓은 폭에서도 깨지지 않는다.
     */
    private const val COMPACT_MAX_WIDTH_DP = 300

    // 아래 치수는 widget_fmk_standings_content.xml 과 함께 바꿀 것.
    /** 폭을 못 읽었을 때 가정하는 시안 기준 폭(4×2 ≈ 336dp). */
    private const val DESIGN_WIDTH_DP = 336
    /** 왼쪽 칸·오른쪽 칸을 뺀 나머지: 좌우 패딩 18×2 + 세로 줄 4 + 간격 14×2. */
    private const val LEFT_CHROME_DP = 36 + 4 + 28
    /** 오른쪽 칸 폭(XML). 드라이버는 이 중 [ROWS_DRIVER_INSET_DP] 를 패딩으로 비운다. */
    private const val ROWS_WIDTH_DP = 150
    private const val ROWS_DRIVER_INSET_DP = 10f

    // 팀 행의 폭 어림값(dp). 글자 폭은 런처 쪽에서만 잴 수 있어 대략으로 잡는다.
    /** 팀 이름 + 태그 + 변동이 나눠 쓰는 폭: 150(칸) − 순위 12 − 간격 8 − 포인트 ≈30(세 자리 + 간격 6). */
    private const val TEAM_NAME_ROOM_DP = 100f
    /** MY 태그 ≈ 글자 12 + 패딩 10 + 간격 6. */
    private const val MY_TAG_DP = 28f
    /** 변동('▲2') ≈ 글자 14 + 간격 6. */
    private const val CHANGE_DP = 20f
    /** 태그·변동과 한 행에 같이 들어가는 팀 이름 길이('ALPINE' 까지). 더 길면 변동을 뺀다. */
    private const val TEAM_NAME_CHARS_WITH_TAG_AND_CHANGE = 6
  }
}

/** 컨스트럭터(팀) 챔피언십 순위 위젯 — 드라이버 위젯과 렌더링을 공유한다. */
class FmkConstructorStandingsWidgetProvider : FmkStandingsWidgetProvider() {
  override val showTeams: Boolean = true
}

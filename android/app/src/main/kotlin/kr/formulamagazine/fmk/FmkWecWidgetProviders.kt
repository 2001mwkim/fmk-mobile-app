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
import java.util.Calendar
import java.util.TimeZone
import org.json.JSONArray

// 글자 크기 맞춤(fmkFitTextSp)용 본문 폭 어림값 — 레이아웃 XML 과 함께 바꿀 것
// (근거는 FmkMyPicksWidgetProviders.kt 의 같은 상수).
/** 2×2: 160 − 패딩 32 − 세로 줄 4 − 간격 11 = 113 → 104. */
private const val WEC_COMPACT_TEXT_DP = 104f
/** MY WEC TEAM 4×2 왼쪽 칸(MY TEAM 4×2 와 같다). */
private const val WEC_TEAM_WIDE_TEXT_DP = 144f
/** 일정 4×2 왼쪽 칸: 336 − 패딩 36 − 세로 줄 4 − 간격 28 − 오른쪽 칸('일 03:00 KST' 어림 92) = 176 → 160. */
private const val WEC_SCHEDULE_WIDE_TEXT_DP = 160f

/** 제네시스 마그마(lib/theme/app_colors.dart `genesisMagma`) — 일정 위젯의 세로 줄. */
private const val WEC_MAGMA = -895955 // 0xFFF2542D

/**
 * WEC 위젯 2종(일정 · MY WEC TEAM)의 공통 뼈대: 2×2 + 가로로 늘린 4×2, 팔로우를
 * 끈 기기의 빈 상태, 탭 딥링크. 레이아웃은 MY PICKS 위젯과 같은 치수·규칙
 * (docs/widget_redesign_spec.md)을 따른다 — 맨 왼쪽 세로 줄, 킥커 + 큰 값.
 *
 * 데이터 키(wec 접두)는 lib/services/wec_widget_payload.dart 와 수동 동기화. 앱은
 * WEC 팔로우를 켠 기기에만 내용을 저장하고(`wecFollowing` = 1), 끈 기기에선
 * '앱에서 켜기' 안내를 그린다. Provider 는 네트워크를 쓰지 않는다 — 6시간마다
 * 다시 그려 D-day 와 '다음 라운드'만 스스로 넘긴다(updatePeriodMillis).
 */
abstract class FmkWecWidgetProvider : HomeWidgetProvider() {
  protected abstract val tag: String
  protected abstract val compactLayoutRes: Int
  protected abstract val wideLayoutRes: Int
  protected abstract val ids: Ids

  /** 2×2·4×2 레이아웃이 공유하는 뷰 id(두 레이아웃에서 이름이 같다). */
  class Ids(
      val root: Int, val bar: Int, val content: Int, val empty: Int,
      val kicker: Int, val change: Int, val code: Int,
      val pos: Int, val pts: Int, val ptsLabel: Int,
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
   * 내용 채우기. [theme] 은 색 해석용 Context — 레이아웃의 정적 @color 글씨는 전부
   * 여기서 [fmkColor] 로 다시 칠해야 위젯 테마(다크/라이트)·투명 모드와 어긋나지 않는다.
   */
  protected abstract fun bind(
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
      val following = data.fmkInt("wecFollowing") == 1
      setOnClickPendingIntent(
          ids.root,
          HomeWidgetLaunchIntent.getActivity(
              context, MainActivity::class.java,
              // 둘 다 앱의 Via Endurance 홈으로 간다(들어가는 것이 곧 팔로우를 켜는 것).
              Uri.parse(if (following) "fmkwidget://wec" else "fmkwidget://wecfollow"),
          ),
      )
      if (!following) {
        setViewVisibility(ids.content, View.GONE)
        setViewVisibility(ids.empty, View.VISIBLE)
        setTextColor(ids.emptyKicker, theme.fmkColor(R.color.fmk_dim))
        setTextColor(ids.emptyTitle, theme.fmkColor(R.color.fmk_text))
        if (!wide) setTextColor(ids.emptyHint, theme.fmkColor(R.color.fmk_ghost))
        return@apply
      }
      setViewVisibility(ids.content, View.VISIBLE)
      setViewVisibility(ids.empty, View.GONE)
      // 순위 변동(▲▼)은 WEC 에 없다 — 레이아웃을 MY PICKS 와 맞추느라 자리만 있다.
      setViewVisibility(ids.change, View.GONE)

      val white = theme.fmkColor(R.color.fmk_white)
      val dim = theme.fmkColor(R.color.fmk_dim)
      setTextColor(ids.kicker, dim)
      setTextColor(ids.code, white)
      setTextColor(ids.pos, white)
      setTextColor(ids.pts, white)
      setTextColor(ids.ptsLabel, dim)

      bind(this, data, theme, wide)
    }
  }

  companion object {
    private const val COMPACT_WIDTH_DP = 110f
    private const val WIDE_WIDTH_DP = 250f
    private const val WIDGET_HEIGHT_DP = 110f
    private const val WIDE_BREAKPOINT_DP = 220
  }
}

/** 위젯이 그릴 WEC 라운드 한 줄(`wecRoundsJson` 의 항목). */
private class WecRoundRow(
    val round: Int,
    val name: String,
    val circuit: String,
    val date: String,
    /** 주말 첫날(서킷 현지 달력 날짜), 20270326. */
    val ymd: Int,
    /** 주말이 끝난 것으로 보는 시각(epoch 초). */
    val overAt: Long,
    /** 레이스 시작 시각 문자열(앱이 기기 시간대로 만든 것). 발표 전엔 빈 문자열. */
    val time: String,
)

private fun wecRounds(data: SharedPreferences, tag: String): List<WecRoundRow> =
    try {
      val array = JSONArray(data.getString("wecRoundsJson", "").orEmpty().ifEmpty { "[]" })
      (0 until array.length()).map { i ->
        val o = array.getJSONObject(i)
        WecRoundRow(
            round = o.optInt("round"),
            name = o.optString("name"),
            circuit = o.optString("circuit"),
            date = o.optString("date"),
            ymd = o.optInt("ymd"),
            overAt = o.optLong("overAt"),
            time = o.optString("time"),
        )
      }
    } catch (error: Throwable) {
      Log.e(tag, "Failed to parse wecRoundsJson", error)
      emptyList()
    }

/**
 * 주말 첫날까지 남은 날 수(오늘이면 0, 지났으면 음수). 앱의 `WecRound.daysUntil` 과
 * 같은 규칙 — 서킷 현지 날짜와 기기의 오늘 날짜를 달력 날짜끼리 뺀다.
 */
private fun wecDaysUntil(ymd: Int): Int {
  val today = Calendar.getInstance()
  val utc = TimeZone.getTimeZone("UTC")
  val from =
      Calendar.getInstance(utc).apply {
        clear()
        set(today.get(Calendar.YEAR), today.get(Calendar.MONTH), today.get(Calendar.DAY_OF_MONTH))
      }
  val to =
      Calendar.getInstance(utc).apply {
        clear()
        set(ymd / 10000, ymd / 100 % 100 - 1, ymd % 100)
      }
  return ((to.timeInMillis - from.timeInMillis) / 86_400_000L).toInt()
}

/** WEC 일정 위젯: 다음 라운드 이름·날짜·D-day(4×2 는 서킷과 레이스 시작 시각까지). */
class FmkWecScheduleWidgetProvider : FmkWecWidgetProvider() {
  override val tag = "FmkWecScheduleWidget"
  override val compactLayoutRes = R.layout.widget_fmk_wec_schedule
  override val wideLayoutRes = R.layout.widget_fmk_wec_schedule_wide
  override val ids = Ids(
      R.id.widget_root_wec_schedule, R.id.iv_wecSched_bar,
      R.id.grp_wecSched_content, R.id.grp_wecSched_empty, R.id.tv_wecSched_kicker,
      R.id.tv_wecSched_change, R.id.tv_wecSched_code,
      R.id.tv_wecSched_pos, R.id.tv_wecSched_pts, R.id.tv_wecSched_pts_label,
      R.id.tv_wecSched_empty_kicker, R.id.tv_wecSched_empty_title, R.id.tv_wecSched_empty_hint)

  override fun bind(
      views: RemoteViews,
      data: SharedPreferences,
      theme: Context,
      wide: Boolean,
  ) {
    val dim = theme.fmkColor(R.color.fmk_dim)
    views.setInt(R.id.iv_wecSched_bar, "setColorFilter", WEC_MAGMA)
    views.setTextColor(R.id.tv_wecSched_sub, dim)
    if (wide) {
      views.setTextColor(R.id.tv_wecSched_name, theme.fmkColor(R.color.fmk_text))
      views.setTextColor(R.id.tv_wecSched_pos_label, dim)
    }

    val rounds = wecRounds(data, tag)
    val nowSeconds = System.currentTimeMillis() / 1000
    val next = rounds.firstOrNull { it.overAt > nowSeconds }
    if (next == null) {
      // 시즌이 끝났거나(다음 시즌 일정 전) 일정이 비었다.
      val season = data.fmkInt("wecSeason")
      views.setTextViewText(R.id.tv_wecSched_kicker, "WEC")
      setName(views, theme, wide, "시즌 종료")
      views.setTextViewText(R.id.tv_wecSched_sub, if (season > 0) "$season 시즌" else "")
      views.setTextViewText(R.id.tv_wecSched_pos, "")
      views.setTextViewText(R.id.tv_wecSched_pts, "")
      views.setViewVisibility(R.id.tv_wecSched_pts_label, View.INVISIBLE)
      if (wide) {
        views.setViewVisibility(R.id.tv_wecSched_name, View.GONE)
        views.setViewVisibility(R.id.tv_wecSched_pos_label, View.INVISIBLE)
      }
      return
    }

    val total = rounds.size
    views.setTextViewText(
        R.id.tv_wecSched_kicker,
        if (wide) "WEC · ROUND ${next.round}/$total" else "WEC · R${next.round}",
    )
    setName(views, theme, wide, next.name)
    val days = wecDaysUntil(next.ymd)
    // 주말이 시작됐으면(첫날~끝날 때까지) D-DAY.
    views.setTextViewText(R.id.tv_wecSched_pos, if (days > 0) "D-$days" else "D-DAY")

    if (!wide) {
      views.setTextViewText(R.id.tv_wecSched_sub, next.date)
      // 2×2 의 아래 줄 오른쪽(MY TEAM 의 포인트 자리)은 쓰지 않는다.
      views.setTextViewText(R.id.tv_wecSched_pts, "")
      views.setViewVisibility(R.id.tv_wecSched_pts_label, View.GONE)
      // 'D-DAY' 는 'D-12' 보다 길다 — 30sp 상한에서 폭에 맞춘다.
      views.setTextViewTextSize(
          R.id.tv_wecSched_pos, TypedValue.COMPLEX_UNIT_SP,
          theme.fmkFitTextSp(if (days > 0) "D-$days" else "D-DAY", 30f, 20f, WEC_COMPACT_TEXT_DP),
      )
      return
    }
    views.setViewVisibility(R.id.tv_wecSched_name, if (next.circuit.isEmpty()) View.GONE else View.VISIBLE)
    views.setTextViewText(R.id.tv_wecSched_name, next.circuit)
    views.setTextViewText(R.id.tv_wecSched_sub, next.date)
    views.setViewVisibility(R.id.tv_wecSched_pos_label, View.VISIBLE)
    // 레이스 시작 시각은 발표 전엔 없다 — 라벨까지 숨기고 자리만 둔다.
    val zone = data.getString("wecZoneLabel", "").orEmpty()
    views.setTextViewText(
        R.id.tv_wecSched_pts,
        if (next.time.isEmpty()) "" else listOf(next.time, zone).filter { it.isNotEmpty() }.joinToString(" "),
    )
    views.setViewVisibility(
        R.id.tv_wecSched_pts_label, if (next.time.isEmpty()) View.INVISIBLE else View.VISIBLE)
  }

  /** 라운드 이름('카타르 1812km' ~ '상파울루 6시간')은 길이가 달라 폭에 맞춰 줄인다. */
  private fun setName(views: RemoteViews, theme: Context, wide: Boolean, name: String) {
    views.setTextViewText(R.id.tv_wecSched_code, name)
    views.setTextViewTextSize(
        R.id.tv_wecSched_code,
        TypedValue.COMPLEX_UNIT_SP,
        if (wide) theme.fmkFitTextSp(name, 28f, 15f, WEC_SCHEDULE_WIDE_TEXT_DP)
        else theme.fmkFitTextSp(name, 20f, 11f, WEC_COMPACT_TEXT_DP),
    )
  }
}

/** MY WEC TEAM 위젯: 고른 제조사의 순위·포인트(4×2 는 지난 레이스의 두 대 성적까지). */
class FmkWecTeamWidgetProvider : FmkWecWidgetProvider() {
  override val tag = "FmkWecTeamWidget"
  override val compactLayoutRes = R.layout.widget_fmk_wec_team
  override val wideLayoutRes = R.layout.widget_fmk_wec_team_wide
  override val ids = Ids(
      R.id.widget_root_wec_team, R.id.iv_wecTeam_bar,
      R.id.grp_wecTeam_content, R.id.grp_wecTeam_empty, R.id.tv_wecTeam_kicker,
      R.id.tv_wecTeam_change, R.id.tv_wecTeam_code,
      R.id.tv_wecTeam_pos, R.id.tv_wecTeam_pts, R.id.tv_wecTeam_pts_label,
      R.id.tv_wecTeam_empty_kicker, R.id.tv_wecTeam_empty_title, R.id.tv_wecTeam_empty_hint)

  override fun bind(
      views: RemoteViews,
      data: SharedPreferences,
      theme: Context,
      wide: Boolean,
  ) {
    val white = theme.fmkColor(R.color.fmk_white)
    val dim = theme.fmkColor(R.color.fmk_dim)
    val color = data.fmkInt("wecTeamColor").let { if (it == 0) WEC_MAGMA else it }
    views.setInt(R.id.iv_wecTeam_bar, "setColorFilter", color)

    // 개막 전엔 순위가 지난 시즌 최종이다 — 킥커에 그 연도를 적는다.
    val standingsSeason = data.fmkInt("wecTeamStandingsSeason")
    views.setTextViewText(
        R.id.tv_wecTeam_kicker,
        if (standingsSeason > 0) "MY WEC TEAM · $standingsSeason" else "MY WEC TEAM",
    )

    val team =
        data.getString("wecTeamNameEn", "").orEmpty().uppercase()
            .ifEmpty { data.getString("wecTeamNameKo", "").orEmpty() }
            .ifEmpty { "–" }
    views.setTextViewText(R.id.tv_wecTeam_code, team)
    views.setTextViewTextSize(
        R.id.tv_wecTeam_code,
        TypedValue.COMPLEX_UNIT_SP,
        if (wide) theme.fmkFitTextSp(team, 34f, 16f, WEC_TEAM_WIDE_TEXT_DP)
        else theme.fmkFitTextSp(team, 24f, 12f, WEC_COMPACT_TEXT_DP),
    )

    val pos = data.fmkInt("wecTeamPos")
    val pts = data.getString("wecTeamPts", "").orEmpty().trim()
    views.setTextViewText(R.id.tv_wecTeam_pos, if (pos > 0) "P$pos" else "–")
    views.setTextViewText(R.id.tv_wecTeam_pts, pts)
    // 숫자 없이 'PTS' 만 남지 않게 한다(순위표에 없는 신규 제조사). 자리는 지킨다.
    views.setViewVisibility(
        R.id.tv_wecTeam_pts_label, if (pts.isEmpty()) View.INVISIBLE else View.VISIBLE)

    if (!wide) {
      views.setTextViewText(R.id.tv_wecTeam_sub, data.getString("wecTeamCars", "").orEmpty())
      views.setTextColor(R.id.tv_wecTeam_sub, dim)
      return
    }
    // 4×2 오른쪽 칸: 지난 레이스의 두 대 성적. 아직 없으면(시즌 첫 레이스 전) 다음
    // 라운드와 D-day 를 같은 두 행 자리에 그린다 — 비워 두면 칸이 허전했다.
    val hasLast = data.getString("wecTeamLast1Car", "").orEmpty().isNotEmpty()
    views.setTextColor(R.id.tv_wecTeam_last_label, dim)
    if (!hasLast) {
      bindNextRound(data, views, theme, white)
      return
    }
    views.setTextViewText(R.id.tv_wecTeam_last_label, "LAST RACE")
    views.setViewVisibility(R.id.tv_wecTeam_last_label, View.VISIBLE)
    // 다음 라운드를 그렸던 행을 다시 쓸 수 있으니 글자 크기를 되돌린다.
    views.setTextViewTextSize(R.id.tv_wecTeam_d1_code, TypedValue.COMPLEX_UNIT_SP, 21f)
    views.setTextViewTextSize(R.id.tv_wecTeam_d2_code, TypedValue.COMPLEX_UNIT_SP, 21f)
    bindCarRow(data, views, white, 1, R.id.row_wecTeam_d1,
        R.id.tv_wecTeam_d1_code, R.id.tv_wecTeam_d1_pos, R.id.tv_wecTeam_d1_pts)
    bindCarRow(data, views, white, 2, R.id.row_wecTeam_d2,
        R.id.tv_wecTeam_d2_code, R.id.tv_wecTeam_d2_pos, R.id.tv_wecTeam_d2_pts)
  }

  /** 오른쪽 칸에 'NEXT · R1' / 라운드 이름 / D-day. 시즌이 끝났으면 칸을 비운다. */
  private fun bindNextRound(
      data: SharedPreferences, views: RemoteViews, theme: Context, white: Int,
  ) {
    val nowSeconds = System.currentTimeMillis() / 1000
    val next = wecRounds(data, tag).firstOrNull { it.overAt > nowSeconds }
    if (next == null) {
      views.setViewVisibility(R.id.tv_wecTeam_last_label, View.INVISIBLE)
      views.setViewVisibility(R.id.row_wecTeam_d1, View.INVISIBLE)
      views.setViewVisibility(R.id.row_wecTeam_d2, View.INVISIBLE)
      return
    }
    val days = wecDaysUntil(next.ymd)
    views.setTextViewText(R.id.tv_wecTeam_last_label, "NEXT · R${next.round}")
    views.setViewVisibility(R.id.tv_wecTeam_last_label, View.VISIBLE)
    views.setViewVisibility(R.id.row_wecTeam_d1, View.VISIBLE)
    views.setViewVisibility(R.id.row_wecTeam_d2, View.VISIBLE)
    // 윗행: 라운드 이름(칸 폭 112dp 에 맞춰 줄인다), 아랫행: D-day.
    views.setTextViewText(R.id.tv_wecTeam_d1_code, next.name)
    views.setTextViewTextSize(
        R.id.tv_wecTeam_d1_code, TypedValue.COMPLEX_UNIT_SP,
        theme.fmkFitTextSp(next.name, 15f, 10f, 112f),
    )
    views.setTextViewText(R.id.tv_wecTeam_d2_code, if (days > 0) "D-$days" else "D-DAY")
    views.setTextViewTextSize(R.id.tv_wecTeam_d2_code, TypedValue.COMPLEX_UNIT_SP, 21f)
    views.setTextColor(R.id.tv_wecTeam_d1_code, white)
    views.setTextColor(R.id.tv_wecTeam_d2_code, white)
    for (id in intArrayOf(
        R.id.tv_wecTeam_d1_pos, R.id.tv_wecTeam_d1_pts,
        R.id.tv_wecTeam_d2_pos, R.id.tv_wecTeam_d2_pts)) {
      views.setTextViewText(id, "")
      // 글자만 비우면 칸 폭(8+40+8dp)이 남아 이름이 절반 폭에서 잘린다 — 접는다.
      views.setViewVisibility(id, View.GONE)
    }
  }

  /** 차 한 대의 한 행('#17' · 'P3'). MY TEAM 의 드라이버 행 자리를 그대로 쓴다. */
  private fun bindCarRow(
      data: SharedPreferences, views: RemoteViews, white: Int,
      index: Int, rowId: Int, codeId: Int, posId: Int, ptsId: Int,
  ) {
    val car = data.getString("wecTeamLast${index}Car", "").orEmpty()
    views.setViewVisibility(rowId, if (car.isEmpty()) View.INVISIBLE else View.VISIBLE)
    if (car.isEmpty()) return
    views.setTextViewText(codeId, car)
    // bindNextRound 가 접어 둔 칸을 되돌린다(같은 행을 지난 레이스 성적에 다시 쓴다).
    views.setViewVisibility(posId, View.VISIBLE)
    views.setViewVisibility(ptsId, View.VISIBLE)
    // 가운데 칸(MY TEAM 의 순위 자리)은 비우고 오른쪽 끝에 결과를 둔다.
    views.setTextViewText(posId, "")
    views.setTextViewText(ptsId, data.getString("wecTeamLast${index}Pos", "").orEmpty())
    views.setTextColor(codeId, white)
    views.setTextColor(ptsId, white)
  }
}

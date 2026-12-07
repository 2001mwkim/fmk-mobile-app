package kr.formulamagazine.fmk

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Typeface
import android.net.Uri
import android.os.Bundle
import android.text.SpannableString
import android.text.Spanned
import android.text.style.StyleSpan
import android.util.Log
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider

// 위젯 색/배경/테마 헬퍼(Context.forFmkWidgetTheme, fmkColor,
// RemoteViews.applyFmkWidgetBackground)는 FmkWidgetTheme.kt 참조.

/**
 * 일정 위젯 — 다가오는/진행 중 그랑프리의 세션 일정을 보여준다. 예전엔 우상단
 * 토글로 일정↔라이브/결과를 오갔고 라이브 전용 서브클래스(FmkLiveResultWidget-
 * Provider)도 있었지만 2026-08 에 걷어냈다. 위젯 Provider 는 네트워크를 쓰지
 * 못해서 라이브를 유지하려면 앱이 주기 폴링을 대신 돌려야 하는데, 그 폴링이
 * Vercel 무료 한도(엣지 요청 100만)를 잡아먹었기 때문이다.
 *
 * 레이아웃은 2026-12 리디자인(docs/widget_redesign_spec.md §1·§2)을 따른다 —
 * 제목 막대·구분선·점 같은 장식 없이 "작은 킥커 + 큰 값"으로만 위계를 세운다.
 */
class FmkHomeWidgetProvider : HomeWidgetProvider() {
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

  /**
   * Builds the RemoteViews for a widget while guaranteeing that a non-null,
   * inflatable RemoteViews is always returned. If the live/default build throws
   * for any reason we degrade gracefully so the launcher never shows
   * "위젯을 추가할 수 없습니다".
   */
  private fun buildViewsSafely(
      context: Context,
      data: SharedPreferences,
      widgetId: Int,
      widthDp: Int,
  ): RemoteViews {
    // 앱 설정(dark/light/system)을 반영한 색 해석용 Context. 텍스트 색·배경을
    // 이 Context 로 통일해 런처 모드와 무관하게 일치시킨다(FmkWidgetTheme.kt).
    val renderContext = context.forFmkWidgetTheme(data)

    // 2셀 폭(<250dp)이면 콤팩트 레이아웃을 쓴다. 폭을 못 읽으면(0) 기본(풀)
    // 레이아웃 — 잘못 커도 내용은 다 보이는 쪽이 안전하다.
    if (widthDp in 1 until COMPACT_MAX_WIDTH_DP) {
      try {
        return buildCompact(renderContext, data, widthDp)
      } catch (error: Throwable) {
        Log.e(TAG, "buildCompact failed for id=$widgetId, falling back to full", error)
      }
    }

    return try {
      buildDefault(renderContext, data, widthDp)
    } catch (error: Throwable) {
      Log.e(TAG, "buildDefault failed for id=$widgetId, using minimal fallback", error)
      buildMinimal(renderContext, data)
    }
  }

  /** Pure inflate of the default layout with no dynamic mutation — cannot fail on data. */
  private fun buildMinimal(context: Context, data: SharedPreferences): RemoteViews {
    return RemoteViews(context.packageName, context.fmkWidgetLayout(data, R.layout.widget_fmk_default)).apply {
      applyFmkWidgetBackground(context, data, R.id.widget_root_default)
      setTextColor(R.id.tv_gp_kicker, context.fmkColor(R.color.fmk_dim))
    }
  }

  private fun buildDefault(
      context: Context,
      data: SharedPreferences,
      widthDp: Int,
  ): RemoteViews {
    return RemoteViews(context.packageName, context.fmkWidgetLayout(data, R.layout.widget_fmk_default)).apply {
      applyFmkWidgetBackground(context, data, R.id.widget_root_default)
      // 일정 화면 탭 → 홈 탭(딥링크 매핑: 앱 fmk_home_widget_bridge.dart).
      setOnClickPendingIntent(
          R.id.widget_root_default,
          HomeWidgetLaunchIntent.getActivity(
              context, MainActivity::class.java, Uri.parse("fmkwidget://home")),
      )

      // 250~330dp 폭에 4×2 배치를 그대로 그리면 왼쪽 칸이 70~130dp 밖에 안 남아
      // 킥커·GP 이름·날짜가 전부 말줄임된다(갤럭시 S21 제보, 2026-12). 이 폭에선
      // 같은 구조를 유지하되 문구를 줄이고 오른쪽 칸을 좁힌다.
      val medium = widthDp in 1 until MEDIUM_MAX_WIDTH_DP
      setViewVisibility(R.id.sp_rows_min, if (medium) View.GONE else View.VISIBLE)

      // ── 왼쪽: 킥커 + GP 이름 + 날짜·서킷 ──
      // scheduleRound/DateRange/Circuit 은 2026-12 에 추가한 선택 키다. 업데이트 뒤
      // 앱을 아직 열지 않은 기기엔 없으므로, 없으면 그 조각만 빼고 그린다.
      val round = data.fmkInt("scheduleRound")
      setTextViewText(
          R.id.tv_gp_kicker,
          if (round > 0 && !medium) "NEXT RACE · ROUND $round" else "NEXT RACE",
      )
      setTextColor(R.id.tv_gp_kicker, context.fmkColor(R.color.fmk_dim))

      // live 모드에서 gpName 은 라이브 그랑프리 정보라서, 일정 화면은 전용 키
      // (scheduleGpName)를 우선 사용한다(없으면 기존 키).
      val name =
          (data.getString("scheduleGpName", null) ?: data.getString("gpName", null))
              .orEmpty().ifBlank { "비아 포뮬러" }
              // 좁은 폭에선 2×2 와 같이 '그랑프리'를 'GP' 로 줄인다.
              .let { if (medium) it.replace("그랑프리", "GP").trim() else it }
      setTextViewText(R.id.tv_gp_name, name)
      setTextColor(R.id.tv_gp_name, context.fmkColor(R.color.fmk_white))
      // '라스베이거스 그랑프리' 같은 긴 이름은 20sp 로 왼쪽 칸에 안 들어간다.
      // 말줄임보다 한 단계 작은 글씨가 낫다 — 그래도 넘치면 말줄임.
      val leftDp =
          if (medium) widthDp - MEDIUM_LEFT_CHROME_DP
          else (if (widthDp > 0) widthDp else DESIGN_WIDTH_DP) - DEFAULT_LEFT_CHROME_DP
      setTextViewTextSize(
          R.id.tv_gp_name,
          TypedValue.COMPLEX_UNIT_SP,
          context.fmkFitTextSp(name, 20f, if (medium) 11f else 14f, leftDp.toFloat()),
      )

      // 좁은 폭에선 서킷 이름을 빼고 날짜만 남긴다.
      val meta =
          listOf(
                  data.getString("scheduleDateRange", ""),
                  if (medium) "" else data.getString("scheduleCircuit", ""),
              )
              .map { it.orEmpty().trim() }
              .filter { it.isNotEmpty() }
              .joinToString(" · ")
      setViewVisibility(R.id.tv_gp_meta, if (meta.isEmpty()) View.GONE else View.VISIBLE)
      setTextViewText(R.id.tv_gp_meta, meta)
      setTextColor(R.id.tv_gp_meta, context.fmkColor(R.color.fmk_text))

      // ── 왼쪽 아래: 다음 세션(하이라이트) ──
      // 다음 세션(1-based, 0=없음). 주말의 마지막 세션이 시작된 뒤에는 0 이라
      // 두 줄을 숨긴다 — 지나간 세션을 '다음 세션'이라고 부를 수는 없다.
      val highlight = data.getInt("sessionHighlightIndex", 0)
      val hasNext = highlight in 1..5 && data.getInt("session${highlight}Visible", 0) == 1
      setViewVisibility(R.id.tv_next_label, if (hasNext) View.VISIBLE else View.GONE)
      setViewVisibility(R.id.tv_next_time, if (hasNext) View.VISIBLE else View.GONE)
      if (hasNext) {
        setTextViewText(
            R.id.tv_next_label,
            if (medium) "NEXT · ${rowLabel(data, highlight, medium)}"
            else "다음 세션 · ${rowLabel(data, highlight, medium)}",
        )
        setTextColor(R.id.tv_next_label, context.fmkColor(R.color.fmk_red))
        val nextTime = dayAndTime(data, highlight)
        setTextViewText(R.id.tv_next_time, nextTime)
        setTextColor(R.id.tv_next_time, context.fmkColor(R.color.fmk_white))
        // '금 18:30' 은 25sp 로 약 95dp 라 좁은 왼쪽 칸(94dp~)에 빠듯하다.
        if (medium) {
          setTextViewTextSize(
              R.id.tv_next_time,
              TypedValue.COMPLEX_UNIT_SP,
              context.fmkFitTextSp(nextTime, 22f, 16f, leftDp.toFloat()),
          )
        }
      }

      // ── 오른쪽: 세션 5행 ──
      val rowIds =
          intArrayOf(R.id.row_s1, R.id.row_s2, R.id.row_s3, R.id.row_s4, R.id.row_s5)
      val nameIds =
          intArrayOf(
              R.id.tv_s1_name, R.id.tv_s2_name, R.id.tv_s3_name, R.id.tv_s4_name, R.id.tv_s5_name)
      val timeIds =
          intArrayOf(
              R.id.tv_s1_time, R.id.tv_s2_time, R.id.tv_s3_time, R.id.tv_s4_time, R.id.tv_s5_time)

      for (i in 0 until 5) {
        val index = i + 1
        val visible = data.getInt("session${index}Visible", 0) == 1
        setViewVisibility(rowIds[i], if (visible) View.VISIBLE else View.GONE)
        if (!visible) continue

        // 빨간 점 대신 굵기와 밝기로만 구분한다: 다음 세션은 굵은 흰색, 지난 세션은
        // ghost 로 가라앉혀 "지금 어디까지 왔는지"가 위젯만 봐도 읽히게 한다.
        val isNext = hasNext && highlight == index
        // highlight 가 0 이면 전부 시작된 것이므로 모두 지난 세션이다.
        val isPast = if (highlight == 0) true else highlight > index
        val label = rowLabel(data, index, medium)
        // RemoteViews 로는 글꼴 굵기를 바꿀 수 없어 굵게 표시는 스팬으로 넣는다.
        setTextViewText(nameIds[i], if (isNext) bold(label) else label)
        setTextViewText(timeIds[i], dayAndTime(data, index))
        val white = context.fmkColor(R.color.fmk_white)
        val ghost = context.fmkColor(R.color.fmk_ghost)
        setTextColor(nameIds[i], if (isNext) white else if (isPast) ghost else context.fmkColor(R.color.fmk_text))
        setTextColor(timeIds[i], if (isNext) white else if (isPast) ghost else context.fmkColor(R.color.fmk_dim))
      }
    }
  }

  /**
   * 2x2 콤팩트 화면. 다음 세션 약어(킥커) + 시작 시각(KST)을 크게, 아래에 GP 짧은
   * 이름과 라운드.
   */
  private fun buildCompact(
      context: Context,
      data: SharedPreferences,
      widthDp: Int,
  ): RemoteViews {
    return RemoteViews(context.packageName, context.fmkWidgetLayout(data, R.layout.widget_fmk_compact)).apply {
      applyFmkWidgetBackground(context, data, R.id.widget_root_compact)
      setTextColor(R.id.tv_c_label, context.fmkColor(R.color.fmk_red))
      setTextColor(R.id.tv_c_big, context.fmkColor(R.color.fmk_white))
      setTextColor(R.id.tv_c_sub, context.fmkColor(R.color.fmk_text))
      setTextColor(R.id.tv_c_gp, context.fmkColor(R.color.fmk_white))
      setTextColor(R.id.tv_c_round, context.fmkColor(R.color.fmk_dim))
      setOnClickPendingIntent(
          R.id.widget_root_compact,
          HomeWidgetLaunchIntent.getActivity(
              context, MainActivity::class.java, Uri.parse("fmkwidget://home")),
      )

      // 다음 세션(하이라이트) 우선. 전부 시작됐으면(0) 마지막 세션 — 방금 시작한
      // 레이스를 두고 첫 행(FP1)으로 돌아가면 엉뚱한 시각이 크게 뜬다.
      val stored = data.getInt("sessionHighlightIndex", 0)
      val hasNext = stored in 1..5 && data.getInt("session${stored}Visible", 0) == 1
      val index =
          if (hasNext) stored
          else (5 downTo 1).firstOrNull { data.getInt("session${it}Visible", 0) == 1 } ?: 1
      // 2셀 폭에선 '프리 프랙티스 1' 같은 한글 풀네임이 잘려서 영문 약어를 쓴다.
      val short =
          shortSessionName(data.getString("session${index}Id", ""))
              ?: data.getString("session${index}Name", "").orEmpty().trim()
      // 'NEXT' 는 아직 시작 전일 때만 붙인다.
      setTextViewText(
          R.id.tv_c_label,
          when {
            short.isEmpty() -> "NEXT"
            hasNext -> "NEXT · $short"
            else -> short
          },
      )
      setTextViewText(R.id.tv_c_big, data.getString("session${index}Time", "").dashIfBlank())
      val date = longDate(data.getString("session${index}Date", ""))
      setViewVisibility(R.id.tv_c_sub, if (date.isEmpty()) View.GONE else View.VISIBLE)
      setTextViewText(R.id.tv_c_sub, date)

      // 2셀 폭에 '아부다비 그랑프리'는 안 들어가서 '그랑프리'를 'GP' 로 줄인다.
      val gpName =
          (data.getString("scheduleGpName", null) ?: data.getString("gpName", null))
              .orEmpty().ifBlank { "비아 포뮬러" }
              .replace("그랑프리", "GP").trim()
      setTextViewText(R.id.tv_c_gp, gpName)
      val innerDp = (if (widthDp > 0) widthDp else COMPACT_DESIGN_WIDTH_DP) - COMPACT_CHROME_DP
      setTextViewTextSize(
          R.id.tv_c_gp,
          TypedValue.COMPLEX_UNIT_SP,
          context.fmkFitTextSp(gpName, 15f, 11f, innerDp.toFloat()),
      )

      val round = data.fmkInt("scheduleRound")
      setViewVisibility(R.id.tv_c_round, if (round > 0) View.VISIBLE else View.GONE)
      setTextViewText(R.id.tv_c_round, "ROUND $round")
    }
  }

  /**
   * 4×2 화면용 세션 짧은 이름(한글). 저장된 이름은 '프리 프랙티스 1' 같은 풀네임이라
   * 128dp 행에 안 들어간다. 세션 id 는 races.dart 와 동일하고, 모르는 id 면 저장된
   * 이름으로 폴백한다.
   */
  private fun sessionLabel(data: SharedPreferences, index: Int): String =
      when (data.getString("session${index}Id", "")?.trim()) {
        "fp1" -> "FP1"
        "fp2" -> "FP2"
        "fp3" -> "FP3"
        "qualifying" -> "퀄리파잉"
        "sprint_qualifying" -> "스프린트 퀄리"
        "sprint" -> "스프린트"
        "race" -> "레이스"
        else -> data.getString("session${index}Name", "").orEmpty().trim()
      }

  /**
   * 세션 행 라벨. 좁은 폭에선 2×2 와 같은 영문 약어(QUALI/SPRINT/SQ)를 써서 오른쪽
   * 칸을 좁힌다 — '스프린트 퀄리' 는 그 폭에 안 들어간다.
   */
  private fun rowLabel(data: SharedPreferences, index: Int, medium: Boolean): String =
      (if (medium) shortSessionName(data.getString("session${index}Id", "")) else null)
          ?: sessionLabel(data, index)

  /** '금 18:30' — 요일은 저장된 날짜('12.4 금')의 마지막 토큰. 날짜가 없으면 시각만. */
  private fun dayAndTime(data: SharedPreferences, index: Int): String {
    val weekday =
        data.getString("session${index}Date", "").orEmpty().trim().substringAfterLast(' ', "")
    val time = data.getString("session${index}Time", "").orEmpty().trim()
    return listOf(weekday, time).filter { it.isNotEmpty() }.joinToString(" ")
  }

  /** '12.4 금' → '12월 4일 금요일'. 형식이 다르면 받은 그대로 돌려준다. */
  private fun longDate(raw: String?): String {
    val value = raw.orEmpty().trim()
    val match = LONG_DATE_PATTERN.matchEntire(value) ?: return value
    val (month, day, weekday) = match.destructured
    return "${month}월 ${day}일 ${weekday}요일"
  }

  private fun bold(text: String): CharSequence =
      SpannableString(text).apply {
        setSpan(StyleSpan(Typeface.BOLD), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
      }

  /**
   * 콤팩트 화면용 세션 약어. 세션 id 는 races.dart 와 동일하다. 모르는 id 면
   * null 을 돌려 호출부가 원래 이름으로 폴백한다. iOS `fmkCompactSessionName`
   * (FmkPayloadStore.swift)과 같은 표기 — 한쪽을 바꾸면 함께 수정할 것.
   */
  private fun shortSessionName(id: String?): String? =
      when (id?.trim()) {
        "fp1" -> "FP1"
        "fp2" -> "FP2"
        "fp3" -> "FP3"
        "qualifying" -> "QUALI"
        "sprint_qualifying" -> "SQ"
        "sprint" -> "SPRINT"
        "race" -> "RACE"
        else -> null
      }

  private fun String?.dashIfBlank(): String {
    val value = this?.trim().orEmpty()
    return if (value.isEmpty()) "---" else value
  }

  companion object {
    private const val TAG = "FmkHomeWidget"

    /**
     * 이 폭(dp) 미만이면 2셀로 보고 콤팩트 레이아웃을 쓴다. 180 이었으나 One UI 는
     * 2셀 폭을 201dp 로 알려 줘(S25 실측, 3셀 315dp·4셀 429dp) 콤팩트로 넘어가지
     * 않고 4셀 레이아웃이 찌그러졌다(2026-12).
     */
    private const val COMPACT_MAX_WIDTH_DP = 250

    /**
     * 이 폭(dp) 미만(콤팩트 이상)이면 문구를 줄인 배치를 쓴다. 같은 칸 수라도 dp 폭은
     * '화면 크게/작게 보기' 배율에 따라 달라진다(1080px 화면, 4열 격자 기준):
     *   배율      화면폭   2칸    3칸    4칸
     *   가장 작게  500dp   201    315    429   ← S25 실측(2026-12)
     *   중간      411dp   167    262    357   ← S21 제보(3칸이 4×2 배치로 찌그러짐)
     *   기본      360dp   146    229    313
     *   크게      320dp   130    204    278
     * 4×2 배치의 킥커·날짜 줄은 왼쪽 칸이 약 128dp(전체 310dp) 이상이어야 들어간다.
     * 기본 배율 4칸(313dp)은 거기에 딱 걸려 글꼴을 키우면 잘리므로 여유를 두고
     * 330dp 로 잡았다 — 그래서 가장 작게 배율의 3칸(315dp)도 줄인 배치를 쓴다.
     */
    private const val MEDIUM_MAX_WIDTH_DP = 330

    /**
     * 줄인 배치에서 왼쪽 칸 밖의 폭: 좌우 패딩 36 + 간격 18 + 오른쪽 칸 ≈102
     * ('SPRINT' + 간격 6 + '토 23:00').
     */
    private const val MEDIUM_LEFT_CHROME_DP = 36 + 18 + 102

    // 글자 크기 맞춤(fmkFitTextSp)에 쓰는 치수 — 레이아웃 XML 과 함께 바꿀 것.
    /** 폭을 못 읽었을 때 가정하는 시안 기준 폭(4×2 ≈ 336dp, 2×2 ≈ 160dp). */
    private const val DESIGN_WIDTH_DP = 336
    private const val COMPACT_DESIGN_WIDTH_DP = 160
    /** 4×2 에서 왼쪽 칸 밖의 폭: 좌우 패딩 18×2 + 간격 18 + 오른쪽 칸 128. */
    private const val DEFAULT_LEFT_CHROME_DP = 36 + 18 + 128
    /** 2×2 좌우 패딩 16×2. */
    private const val COMPACT_CHROME_DP = 32

    private val LONG_DATE_PATTERN = Regex("""^(\d{1,2})\.(\d{1,2})\s+(\S)$""")
  }
}

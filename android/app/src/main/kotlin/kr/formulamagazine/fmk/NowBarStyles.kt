package kr.formulamagazine.fmk

import android.app.Notification
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.Icon
import android.os.Build
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import org.json.JSONObject

/**
 * 시안별 Now Bar 표현. Live Update 는 커스텀 RemoteViews·colorized 가 금지라
 * 시스템 템플릿(BigText / Progress / Metric) 선택과 문구 길이, 아이콘이 디자인의 전부다.
 */
internal object NowBarStyles {
    private const val ACCENT = 0xFFE10600.toInt()

    fun apply(
        context: Context,
        builder: Notification.Builder,
        data: NowBarContent.LiveData,
        design: NowBarDesign,
        teamColors: JSONObject,
    ) {
        val leaderColor = data.leaderCode?.let { teamColors.optInt(it, 0) }?.takeIf { it != 0 }
        when (design.resolve(Build.VERSION.SDK_INT)) {
            NowBarDesign.CLASSIC -> classic(builder, data)
            NowBarDesign.METRIC -> if (!metric(builder, data)) progress(context, builder, data, leaderColor)
            else -> progress(context, builder, data, leaderColor)
        }
        if (design.resolve(Build.VERSION.SDK_INT) != NowBarDesign.CLASSIC) {
            data.leaderCode?.let { code ->
                builder.setLargeIcon(Icon.createWithBitmap(leaderBadge(code, leaderColor ?: ACCENT)))
            }
        }
    }

    private fun classic(builder: Notification.Builder, data: NowBarContent.LiveData) {
        val styled = SpannableString(data.text)
        if (data.text.startsWith("1 ")) styled.setSpan(ForegroundColorSpan(ACCENT), 0, 1,
            Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        builder.setContentTitle(data.title)
            .setContentText(data.text.replace('\n', ' '))
            .setStyle(Notification.BigTextStyle().bigText(styled))
            .setShortCriticalText(data.chip)
    }

    /** 랩 진행을 실제 막대로. 막대 색은 선두 팀 컬러, 끝을 달리는 트래커는 차 아이콘. */
    private fun progress(
        context: Context,
        builder: Notification.Builder,
        data: NowBarContent.LiveData,
        leaderColor: Int?,
    ) {
        builder.setContentTitle(data.compactTitle)
            .setContentText(data.compactText)
            .setShortCriticalText(data.compactChip)
        if (data.total <= 0) {
            builder.setStyle(Notification.BigTextStyle().bigText(data.tableText))
            return
        }
        builder.setStyle(
            Notification.ProgressStyle()
                .setProgressSegments(listOf(
                    Notification.ProgressStyle.Segment(data.total).setColor(leaderColor ?: ACCENT)))
                .setProgress(data.lap.coerceIn(0, data.total))
                .setProgressTrackerIcon(Icon.createWithResource(context, R.drawable.ic_nowbar_car))
                .setStyledByProgress(true)
        )
    }

    /**
     * Android 17 MetricStyle: LAP · 선두 · 2위 간격 세 칸.
     * compileSdk 가 36 이라 리플렉션으로 만든다(공개 API — 숨김 API 제한 대상 아님).
     * compileSdk 37 로 올리면 직접 호출로 바꿀 것. 실패하면 false → 진행 바로 대체.
     */
    private fun metric(builder: Notification.Builder, data: NowBarContent.LiveData): Boolean {
        if (Build.VERSION.SDK_INT < 37) return false
        return runCatching {
            val metricCls = Class.forName("android.app.Notification\$Metric")
            val valueCls = Class.forName("android.app.Notification\$Metric\$MetricValue")
            val textCtor = Class.forName("android.app.Notification\$Metric\$FixedText")
                .getConstructor(CharSequence::class.java)
            val metricCtor = metricCls.getConstructor(valueCls, CharSequence::class.java)
            val styleCls = Class.forName("android.app.Notification\$MetricStyle")
            val style = styleCls.getConstructor().newInstance()
            val add = styleCls.getMethod("addMetric", metricCls)
            fun metric(value: String, label: String) =
                add.invoke(style, metricCtor.newInstance(textCtor.newInstance(value), label))

            metric(if (data.total > 0) "${data.lap}/${data.total}" else "—", "LAP")
            data.rows.getOrNull(0)?.let { metric(it.code, "P1") }
            data.rows.getOrNull(1)?.let { metric(it.interval, "P2 ${it.code}") }
            styleCls.getMethod("setCriticalMetric", Int::class.javaPrimitiveType).invoke(style, 0)
            // 세 칸이 이미 진행 중임을 말해 주므로 서브텍스트 "LIVE" 는 뺀다(2026-11 시안 결정).
            builder.setContentTitle(data.compactTitle)
                .setContentText(data.compactText)
                .setShortCriticalText(data.compactChip)
                .setSubText(null)
                .setStyle(style as Notification.Style)
            true
        }.getOrDefault(false)
    }

    /** 선두 드라이버 배지: 팀 컬러 원 + TLA. 공식 로고는 라이선스 문제로 쓰지 않는다. */
    internal fun leaderBadge(code: String, color: Int): Bitmap {
        val size = 192
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }
        canvas.drawCircle(size / 2f, size / 2f, size / 2f, fill)
        // 하스(흰색)처럼 밝은 팀 컬러 위에선 글자를 검정으로.
        val luminance = (0.2126 * Color.red(color) + 0.7152 * Color.green(color) +
            0.0722 * Color.blue(color)) / 255
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.color = if (luminance > 0.7) Color.BLACK else Color.WHITE
            textSize = size * 0.34f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            textAlign = Paint.Align.CENTER
        }
        val y = size / 2f - (text.descent() + text.ascent()) / 2
        canvas.drawText(code, size / 2f, y, text)
        return bitmap
    }
}

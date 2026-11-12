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
import android.util.Log
import org.json.JSONObject

/**
 * Now Bar 표현. Live Update 는 커스텀 RemoteViews·colorized 가 금지라
 * 시스템 템플릿(Metric / Progress / BigText) 선택과 문구 길이, 아이콘이 디자인의 전부다.
 * 2026-11 시안 비교에서 Metric 으로 확정했고, Android 16 기기는 진행 바로 대신한다.
 */
internal object NowBarStyles {
    private const val ACCENT = 0xFFE10600.toInt()
    private const val SAFETY_CAR = 0xFFF5B301.toInt()

    fun apply(
        context: Context,
        builder: Notification.Builder,
        data: NowBarContent.LiveData,
        design: NowBarDesign,
        teamColors: JSONObject,
        now: Long = System.currentTimeMillis(),
    ) {
        builder.setContentTitle(data.title).setContentText(data.text)
        applyChip(builder, data, now)

        val leaderColor = data.leader?.code?.let { teamColors.optInt(it, 0) }?.takeIf { it != 0 }
        if (design.resolve(Build.VERSION.SDK_INT) == NowBarDesign.METRIC && metric(builder, data, now)) return

        // Android 16 대체 표현: 레이스 진행 중이면 랩 진행 바, 그 밖엔 순위 표.
        builder.setSubText(if (data.phase == NowBarContent.Phase.RUNNING) "LIVE" else null)
        if (data.raceLike && data.total > 0 && data.phase == NowBarContent.Phase.RUNNING) {
            val color = when (data.flag) {
                NowBarContent.Flag.RED -> ACCENT
                null -> leaderColor ?: ACCENT
                else -> SAFETY_CAR
            }
            builder.setStyle(
                Notification.ProgressStyle()
                    .setProgressSegments(listOf(Notification.ProgressStyle.Segment(data.total).setColor(color)))
                    .setProgress(data.lap.coerceIn(0, data.total))
                    .setProgressTrackerIcon(Icon.createWithResource(context, R.drawable.ic_nowbar_car))
                    .setStyledByProgress(true)
            )
        } else {
            builder.setStyle(Notification.BigTextStyle().bigText(table(data)))
        }
        data.leader?.let { builder.setLargeIcon(Icon.createWithBitmap(leaderBadge(it.code, leaderColor ?: ACCENT))) }
    }

    /**
     * 칩 = 상태바 Info Chip 과 잠금화면 알약 둘째 줄. 시간제 세션은 문자열 대신
     * 시스템 카운트다운을 써서 폴링 주기(10초)와 무관하게 매초 흐르게 한다.
     */
    private fun applyChip(builder: Notification.Builder, data: NowBarContent.LiveData, now: Long) {
        val chip = data.chip
        val remaining = data.remainingMs
        if (chip == null && remaining != null) {
            builder.setShortCriticalText(null)
                .setWhen(now + remaining)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setShowWhen(true)
        } else {
            builder.setShortCriticalText(chip ?: "LIVE")
                .setUsesChronometer(false)
                .setShowWhen(false)
        }
    }

    private fun table(data: NowBarContent.LiveData): String {
        val top = data.rows.take(3).map { r ->
            val gap = if (data.raceLike && r.position > 1) "   ${r.interval}" else ""
            "${r.position}   ${r.code}$gap"
        }
        val my = data.my?.let { "MY   ${it.code}   P${it.position}" }
        return (top + listOfNotNull(my)).joinToString("\n").ifBlank { NowBarContent.WAITING }
    }

    /**
     * Android 17 MetricStyle 세 칸.
     * compileSdk 가 36 이라 리플렉션으로 만든다(공개 API — 숨김 API 제한 대상 아님).
     * compileSdk 37 로 올리면 직접 호출로 바꿀 것. 실패하면 false → 대체 표현.
     */
    private fun metric(builder: Notification.Builder, data: NowBarContent.LiveData, now: Long): Boolean {
        if (Build.VERSION.SDK_INT < 37) return false
        val metrics = data.metrics
        if (metrics.isEmpty()) return false
        return runCatching {
            val metricCls = Class.forName("android.app.Notification\$Metric")
            val valueCls = Class.forName("android.app.Notification\$Metric\$MetricValue")
            val textCtor = Class.forName("android.app.Notification\$Metric\$FixedText")
                .getConstructor(CharSequence::class.java)
            val metricCtor = metricCls.getConstructor(valueCls, CharSequence::class.java)
            val styleCls = Class.forName("android.app.Notification\$MetricStyle")
            val style = styleCls.getConstructor().newInstance()
            val add = styleCls.getMethod("addMetric", metricCls)
            for (m in metrics) {
                val value = if (m.value == null && m.countdownMs != null) {
                    // FORMAT_CHRONOMETER(2): "18:42" 처럼 매초 줄어드는 시계.
                    // java.time.Instant 를 코드에서 직접 쓰면 core library desugaring 이
                    // j$.time.Instant 로 바꿔치기해 시스템 메서드 시그니처와 어긋난다
                    // (NoSuchMethodException 으로 Metric 전체가 대체 표현으로 떨어졌다).
                    // 문자열로 찾은 플랫폼 클래스는 바뀌지 않는다.
                    val instantCls = Class.forName("java.time.Instant")
                    val end = instantCls.getMethod("ofEpochMilli", Long::class.javaPrimitiveType)
                        .invoke(null, now + m.countdownMs)
                    Class.forName("android.app.Notification\$Metric\$TimeDifference")
                        .getMethod("forTimer", instantCls, Int::class.javaPrimitiveType)
                        .invoke(null, end, 2)
                } else {
                    textCtor.newInstance(m.value ?: "—")
                }
                add.invoke(style, metricCtor.newInstance(value, m.label))
            }
            styleCls.getMethod("setCriticalMetric", Int::class.javaPrimitiveType).invoke(style, 0)
            // 세 칸이 이미 진행 중임을 말해 주므로 서브텍스트 "LIVE" 는 뺀다(2026-11 시안 결정).
            builder.setSubText(null).setStyle(style as Notification.Style)
            true
        }.onFailure { Log.w("NowBar", "MetricStyle unavailable, falling back", it) }.getOrDefault(false)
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

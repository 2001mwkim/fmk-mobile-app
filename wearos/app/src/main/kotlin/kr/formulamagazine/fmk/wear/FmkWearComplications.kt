package kr.formulamagazine.fmk.wear

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.MonochromaticImage
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

// 워치 페이스 컴플리케이션 3종 — 애플워치 `FmkWatchComplications.swift` 와 같은 구성.
//  1) 일정·라이브: 평소엔 다음 세션 D-day, 세션 창에서는 선두(직접 fetch)
//  2) 드라이버 순위: 1위
//  3) MY DRIVER: 내가 고른 드라이버의 순위
//
// 지원 형태는 SHORT_TEXT(작은 원형 자리)와 LONG_TEXT(가로로 긴 자리) 둘이다. 작은 자리는
// 글자 7자 안팎이 한계라 짧은 라벨만 쓴다(fmkShortSessionName, TLA, 당일 "오늘").

private fun plain(value: String) = PlainComplicationText.Builder(value).build()

private fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
    context, 0, Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
)

private fun icon(context: Context, drawable: Int) =
    MonochromaticImage.Builder(Icon.createWithResource(context, drawable)).build()

/** 작은 자리: [text] 가 큰 글자, [title] 이 그 위 작은 글자. 긴 자리: [title] 한 줄 + [longText] 한 줄. */
private fun build(
    context: Context,
    type: ComplicationType,
    text: String,
    title: String,
    longTitle: String,
    longText: String,
    description: String,
    drawable: Int,
): ComplicationData? = when (type) {
    ComplicationType.SHORT_TEXT ->
        ShortTextComplicationData.Builder(plain(text), plain(description))
            .setTitle(plain(title))
            .setTapAction(openApp(context))
            .build()
    ComplicationType.LONG_TEXT ->
        LongTextComplicationData.Builder(plain(longText), plain(description))
            .setTitle(plain(longTitle))
            .setMonochromaticImage(icon(context, drawable))
            .setTapAction(openApp(context))
            .build()
    else -> null
}

/** 일정 · 라이브. 매니페스트의 갱신 주기(10분)마다 불린다. */
class FmkScheduleComplicationService : SuspendingComplicationDataSourceService() {
    override fun getPreviewData(type: ComplicationType): ComplicationData? = build(
        this, type, "D-3", "RACE", "바레인 그랑프리", "레이스 · D-3", "다음 세션", R.drawable.ic_fmk_flag,
    )

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        val now = System.currentTimeMillis()
        val payload = FmkWearData.payload(this, now)
        if (payload.isEmpty) {
            return build(this, request.complicationType, "—", "F1", "비아 포뮬러", "휴대폰 앱을 열어 주세요", "비아 포뮬러", R.drawable.ic_fmk_flag)
        }
        // 세션 창 안에서만 네트워크(창 밖이면 fetchLiveState 가 요청 없이 null).
        // 워치 페이스에 이 컴플리케이션을 올려 둔 기기만, 세션 중 10분에 한 번이다.
        val live = withContext(Dispatchers.IO) {
            try {
                FmkWearData.fetchLiveState(this@FmkScheduleComplicationService, payload, now)
            } catch (_: Exception) {
                null
            }
        }
        val leader = live?.rows?.firstOrNull()
        if (live != null && leader != null) {
            val code = payload.driverCode(leader.name, leader.code)
            val badge = if (live.isLive) "LIVE" else live.badgeText
            return build(
                this, request.complicationType,
                text = code, title = "P${leader.position}",
                longTitle = "$badge ${live.gpName}".trim(), longText = "P${leader.position} ${leader.name} ${leader.time}".trim(),
                description = "$badge 선두 ${leader.name}", drawable = R.drawable.ic_fmk_flag,
            )
        }
        val next = payload.nextRow(now)
        val dday = fmkDdayLabel(next?.startMs, now)
        return build(
            this, request.complicationType,
            text = dday, title = fmkShortSessionName(next),
            longTitle = "${payload.scheduleGpFlag} ${payload.scheduleGpName}".trim(),
            longText = if (next == null) "일정 준비 중" else "${next.name} ${next.time} · $dday",
            description = if (next == null) "다음 일정 없음" else "다음 세션 ${next.name} ${next.date} ${next.time}",
            drawable = R.drawable.ic_fmk_flag,
        )
    }
}

/** 드라이버 순위 1위. */
class FmkStandingsComplicationService : SuspendingComplicationDataSourceService() {
    override fun getPreviewData(type: ComplicationType): ComplicationData? = build(
        this, type, "ANT", "P1", "드라이버 순위", "P1 ANT · 442 PTS", "드라이버 순위", R.drawable.ic_fmk_trophy,
    )

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        val store = FmkWearData.store(this)
        val leader = FmkPayload.standings(store, "stDriver").firstOrNull()
            ?: return build(this, request.complicationType, "—", "P1", "드라이버 순위", "데이터 없음", "드라이버 순위", R.drawable.ic_fmk_trophy)
        val code = leader.shortName.ifEmpty { FmkPayload.load(store).driverCode(leader.name) }
        return build(
            this, request.complicationType,
            text = code, title = "P${leader.position}",
            longTitle = "드라이버 순위", longText = "P${leader.position} ${leader.name} · ${leader.points} PTS",
            description = "드라이버 순위 ${leader.position}위 ${leader.name}", drawable = R.drawable.ic_fmk_trophy,
        )
    }
}

/** MY DRIVER. */
class FmkMyDriverComplicationService : SuspendingComplicationDataSourceService() {
    override fun getPreviewData(type: ComplicationType): ComplicationData? = build(
        this, type, "NOR", "P4", "MY DRIVER", "NOR P4 · 284 PTS", "MY DRIVER", R.drawable.ic_fmk_star,
    )

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        val mine = FmkPayload.myDriver(FmkWearData.store(this))
        if (!mine.ready) {
            return build(this, request.complicationType, "—", "MY", "MY DRIVER", "휴대폰 앱 설정에서 선택", "MY DRIVER 미설정", R.drawable.ic_fmk_star)
        }
        return build(
            this, request.complicationType,
            text = mine.code, title = "P${mine.position}",
            longTitle = "MY DRIVER", longText = "${mine.code} P${mine.position} · ${mine.points} PTS",
            description = "MY DRIVER ${mine.code} ${mine.position}위", drawable = R.drawable.ic_fmk_star,
        )
    }
}

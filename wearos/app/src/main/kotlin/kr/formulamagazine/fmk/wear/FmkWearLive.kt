package kr.formulamagazine.fmk.wear

import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant

// live.json 받기 + 표시 정책의 최소 포팅. iOS `FmkWidgets/FmkLive.swift` 와 같은 내용이고
// 원본 규칙은 Dart `lib/models/live_session.dart` 다 — 라이브 규칙을 바꾸면 세 곳을 함께.
//
// 표시 정책(CLAUDE.md 라이브 표시 규칙):
// - Race/Sprint 는 interval 만(없으면 '—', gapToLeader 폴백 금지)
// - Practice/Qualifying 은 랩타임만(displayTime → lapTime, 없으면 '—')
// - 종료 결과 노출 기한: 다음 세션 30분 전까지(마지막 세션은 +1시간)
// - 퀄리파잉 계열만 세그먼트(Q1/Q2) 사이 ended 를 LIVE 로 보정

data class FmkLiveDriver(
    val position: Int,
    val code: String,
    val displayName: String,
    val interval: String?,
    val displayTime: String?,
    val lapTime: String?,
)

data class FmkLiveSnapshot(
    val status: String,
    val raceId: String?,
    val raceName: String?,
    val sessionType: String?,
    val sessionName: String?,
    val currentLap: Int?,
    val totalLaps: Int?,
    val endedAtMs: Long?,
    val visibleUntilMs: Long?,
    val topThree: List<FmkLiveDriver>,
) {
    private val text: String get() = "${sessionType ?: ""} ${sessionName ?: ""}".lowercase()

    /** live_session.dart 의 liveTextIsRaceOrSprint. */
    val isRaceOrSprint: Boolean
        get() {
            val t = text
            if (listOf("practice", "qualifying", "shootout", "프랙티스", "퀄리").any { it in t }) return false
            return listOf("race", "sprint", "레이스", "스프린트").any { it in t }
        }

    /** 스냅샷 세션 → races.dart 세션 id. */
    val sessionId: String?
        get() {
            val t = text
            for (n in 1..3) {
                if (listOf("practice $n", "fp$n", "프랙티스 $n").any { it in t }) return "fp$n"
            }
            val sprint = "sprint" in t || "스프린트" in t
            val qualifying = "qualifying" in t || "shootout" in t || "퀄리" in t
            return when {
                sprint && qualifying -> "sprint_qualifying"
                sprint -> "sprint"
                qualifying -> "qualifying"
                "race" in t || "레이스" in t -> "race"
                else -> null
            }
        }
}

object FmkLive {
    /**
     * Railway 직결 — 폰이 준 주소(Cloudflare)가 없거나 실패했을 때 쓴다. 국내 리졸버 문제로
     * Cloudflare 호스트가 간헐적으로 안 풀린 사고가 있었다(0.1.6). 워치는 세션 창에서만
     * 드물게 받으므로 Vercel 비용이 없는 직결을 폴백으로 둔다(iOS 워치와 같은 선택).
     */
    const val FALLBACK_URL = "https://live-production-c03d.up.railway.app/live.json"

    /**
     * live.json 을 받아 온다(막히는 호출 — IO 스레드에서 부를 것). [preferred] 는 지난번에
     * 성공한 주소로, 한쪽이 죽어 있을 때 매번 타임아웃을 먼저 먹지 않게 앞에 둔다.
     * 성공하면 (스냅샷, 성공한 주소).
     */
    fun fetch(liveJsonUrl: String, preferred: String?): Pair<FmkLiveSnapshot, String>? {
        val primary = liveJsonUrl.ifEmpty { FALLBACK_URL }
        val endpoints = mutableListOf(primary)
        if (primary != FALLBACK_URL) endpoints += FALLBACK_URL
        if (preferred != null && endpoints.remove(preferred)) endpoints.add(0, preferred)

        for (endpoint in endpoints) {
            val body = try {
                val connection = URL(endpoint).openConnection() as HttpURLConnection
                connection.connectTimeout = 8_000
                connection.readTimeout = 8_000
                try {
                    if (connection.responseCode != 200) null
                    else connection.inputStream.bufferedReader().use { it.readText() }
                } finally {
                    connection.disconnect()
                }
            } catch (_: Exception) {
                null
            } ?: continue
            val snapshot = parse(body) ?: continue
            return snapshot to endpoint
        }
        return null
    }

    fun parse(body: String): FmkLiveSnapshot? {
        val root = try {
            JSONObject(body)
        } catch (_: Exception) {
            return null
        }
        // collector 는 { snapshot, collector } 로 감싸지만 snapshot 단독도 받는다.
        val map = root.optJSONObject("snapshot") ?: root
        fun str(key: String): String? = if (map.isNull(key)) null else map.optString(key)
        fun int(key: String): Int? = if (map.isNull(key)) null else map.optDouble(key).takeIf { !it.isNaN() }?.toInt()
        fun date(key: String): Long? = str(key)?.let(::parseIso)

        val status = str("status") ?: return null
        val drivers = mutableListOf<FmkLiveDriver>()
        val list = map.optJSONArray("topThree")
        if (list != null) {
            for (i in 0 until minOf(list.length(), 3)) {
                val item = list.optJSONObject(i) ?: continue
                if (item.isNull("position")) continue
                fun field(key: String): String? = if (item.isNull(key)) null else item.optString(key)
                drivers += FmkLiveDriver(
                    position = item.optDouble("position").toInt(),
                    code = field("code") ?: "?",
                    displayName = field("displayName") ?: "Unknown",
                    interval = field("interval"),
                    displayTime = field("displayTime"),
                    lapTime = field("lapTime"),
                )
            }
        }
        return FmkLiveSnapshot(
            status = status,
            raceId = str("raceId"),
            raceName = str("raceName"),
            sessionType = str("sessionType"),
            sessionName = str("sessionName"),
            currentLap = int("currentLap"),
            totalLaps = int("totalLaps"),
            endedAtMs = date("endedAt"),
            visibleUntilMs = date("visibleUntil"),
            topThree = drivers,
        )
    }

    /** 스냅샷 → 표시 상태. 노출 기한이 지났으면 null(저장된 결과·일정으로 돌아간다). */
    fun displayState(snapshot: FmkLiveSnapshot, payload: FmkPayload, nowMs: Long): FmkLiveState? {
        val active = isSessionActive(snapshot, payload, nowMs)
        if (!active) {
            if (snapshot.status != "ended") return null
            val until = resultVisibleUntil(snapshot, payload) ?: return null
            if (nowMs >= until) return null
        }
        val raceLike = snapshot.isRaceOrSprint
        val rows = snapshot.topThree.mapNotNull { driver ->
            val code = driver.code.trim().uppercase()
            if (code.isEmpty() || code == "?") return@mapNotNull null
            FmkTopRow(
                position = driver.position,
                name = payload.driverNamesKo[code] ?: driver.displayName,
                // race/sprint 는 interval, 그 외 랩타임 — 서로 폴백하지 않는다.
                time = if (raceLike) driver.interval ?: "—" else driver.displayTime ?: driver.lapTime ?: "—",
                colorArgb = payload.driverAccents[code] ?: FMK_FALLBACK_RED,
                code = code,
            )
        }
        val gpName = listOf(snapshot.raceName, payload.gpName, "비아 포뮬러 라이브")
            .firstOrNull { !it.isNullOrBlank() }?.trim() ?: ""
        return FmkLiveState(
            badge = if (active) "LIVE" else "RESULT",
            gpName = gpName,
            lapCurrent = (snapshot.currentLap ?: 0).coerceAtLeast(0),
            lapTotal = (snapshot.totalLaps ?: 0).coerceAtLeast(0),
            rows = rows,
        )
    }

    /** 퀄리파잉 계열만 세그먼트 사이 ended 를 일정 창 기준으로 LIVE 보정한다. */
    fun isSessionActive(snapshot: FmkLiveSnapshot, payload: FmkPayload, nowMs: Long): Boolean {
        if (snapshot.status == "live") return true
        if (snapshot.status != "ended") return false
        val sessionId = snapshot.sessionId
        if (sessionId != "qualifying" && sessionId != "sprint_qualifying") return false
        val row = matchedScheduleRow(snapshot, payload) ?: return false
        val start = row.startMs ?: return false
        val end = row.endMs ?: return false
        return nowMs in start until end
    }

    /**
     * 종료 결과 노출 기한: 다음 세션 30분 전까지, 마지막 세션은 종료 +1시간.
     * 일정과 못 맞추면 collector 의 visibleUntil → endedAt+30분 순으로 폴백.
     */
    fun resultVisibleUntil(snapshot: FmkLiveSnapshot, payload: FmkPayload): Long? {
        val row = matchedScheduleRow(snapshot, payload)
        if (row != null) {
            val index = payload.sessions.indexOfFirst { it.id == row.id }
            val nextStart = payload.sessions.drop(index + 1).firstNotNullOfOrNull { it.startMs }
            if (nextStart != null) return nextStart - 30 * 60_000
            (snapshot.endedAtMs ?: row.endMs)?.let { return it + 60 * 60_000 }
        }
        snapshot.visibleUntilMs?.let { return it }
        snapshot.endedAtMs?.let { return it + 30 * 60_000 }
        return null
    }

    /** 일정이 '다음 그랑프리'라서, 라이브 중인 그랑프리와 다르면 맞추지 않는다. */
    fun matchedScheduleRow(snapshot: FmkLiveSnapshot, payload: FmkPayload): FmkSessionRow? {
        val raceId = snapshot.raceId ?: return null
        if (payload.scheduleRaceId.isEmpty() || raceId != payload.scheduleRaceId) return null
        val sessionId = snapshot.sessionId ?: return null
        return payload.sessions.firstOrNull { it.id == sessionId }
    }

    private fun parseIso(raw: String): Long? = try {
        Instant.parse(raw).toEpochMilli()
    } catch (_: Exception) {
        null
    }
}

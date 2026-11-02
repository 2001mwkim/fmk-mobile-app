package kr.formulamagazine.fmk

import org.json.JSONObject

/** iOS Live Activity information adapted to the system notification template. */
internal object NowBarContent {
    internal data class Row(val code: String, val name: String, val interval: String)

    internal data class LiveData(
        val live: Boolean,
        val gp: String,
        val session: String,
        val lap: Int,
        val total: Int,
        val rows: List<Row>,
    ) {
        // CLASSIC(2026-09 첫 구현) 표현 — 시안 비교용으로 그대로 둔다.
        val title: String get() = "$gp · $session" + if (total > 0) " · $lap/$total LAP" else ""
        val text: String get() = rows.mapIndexed { i, r -> "${i + 1} ${r.name}  ${r.interval}" }
            .joinToString("\n").ifBlank { WAITING }
        val chip: String get() = if (total > 0) "L$lap" else "LIVE"

        // 시안(2026-11) 표현. 잠금화면 알약은 "제목 / 칩" 두 줄이라, 칩이 랩(37/44)을
        // 맡고 제목은 선두를 맡는다(둘 다 랩이면 같은 값이 두 번 보였다).
        // 좁은 칸에는 한글 풀네임 대신 TLA 를 쓴다.
        val compactTitle: String get() = shortGp(gp) + when {
            rows.isNotEmpty() -> " · P1 ${rows[0].code}"
            total > 0 -> " · $lap/$total"
            else -> " · $session"
        }
        val compactText: String get() = rows.mapIndexed { i, r ->
            if (i == 0) r.code else "${r.code} ${r.interval}"
        }.joinToString("  ·  ").ifBlank { WAITING }
        val tableText: String get() = rows.mapIndexed { i, r -> "${i + 1}   ${r.code}   ${r.interval}" }
            .joinToString("\n").ifBlank { WAITING }
        // 칩은 7자 안팎만 보이므로 의미가 바로 읽히는 "42/44" 꼴. 랩 정보가 없으면 선두.
        val compactChip: String get() = when {
            total > 0 -> "$lap/$total"
            rows.isNotEmpty() -> "P1 ${rows[0].code}"
            else -> "LIVE"
        }
        val leaderCode: String? get() = rows.firstOrNull()?.code
    }

    const val WAITING = "순위 정보 기다리는 중…"

    /** "벨기에 그랑프리" → "벨기에 GP". 칩·알약 폭이 좁아 접미사만 줄인다. */
    internal fun shortGp(gp: String): String =
        gp.replace("그랑프리", "GP").replace("Grand Prix", "GP").trim()

    internal fun parse(snapshot: JSONObject, names: JSONObject, gpName: String, sessionLabel: String): LiveData {
        val session = (snapshot.optString("sessionType") + " " + snapshot.optString("sessionName")).lowercase()
        val raceLike = listOf("race", "sprint", "레이스", "스프린트").any { session.contains(it) } &&
            listOf("practice", "qualifying", "shootout", "프랙티스", "퀄리").none { session.contains(it) }
        val live = snapshot.optString("status") == "live" && raceLike
        val drivers = snapshot.optJSONArray("topThree")
        val rows = (0 until minOf(3, drivers?.length() ?: 0)).mapNotNull { index ->
            val driver = drivers?.optJSONObject(index) ?: return@mapNotNull null
            val code = driver.optString("code").trim().uppercase()
            if (code.isBlank()) return@mapNotNull null
            val name = names.optString(code).ifBlank { driver.optString("displayName").ifBlank { code } }
            val interval = if (driver.isNull("interval")) "—" else driver.optString("interval").ifBlank { "—" }
            Row(code, name, interval)
        }
        return LiveData(
            live = live,
            gp = gpName.ifBlank { snapshot.optString("raceName").ifBlank { "F1 라이브" } },
            session = sessionLabel.ifBlank { snapshot.optString("sessionName") },
            lap = snapshot.optInt("currentLap").coerceAtLeast(0),
            total = snapshot.optInt("totalLaps").coerceAtLeast(0),
            rows = rows,
        )
    }

    /** 데모(디버그) 고정 데이터. 랩만 바꿔 진행 바가 움직이는 모습을 확인한다. */
    internal fun demo(lap: Int): LiveData = LiveData(
        live = true, gp = "벨기에 그랑프리", session = "레이스", lap = lap, total = 44,
        rows = listOf(
            Row("NOR", "랜도 노리스", "—"),
            Row("VER", "막스 베르스타펜", "+1.234"),
            Row("LEC", "샤를 르클레르", "+2.567"),
        ),
    )
}

/** Now Bar 시안. 디버그 설정에서 고르며, 기본값은 AUTO. */
internal enum class NowBarDesign(val key: String) {
    CLASSIC("classic"),
    PROGRESS("progress"),
    METRIC("metric"),
    AUTO("auto");

    /** METRIC 은 Android 17(API 37) 전용이라, 그 아래에선 PROGRESS 로 내려간다. */
    fun resolve(sdkInt: Int): NowBarDesign = when (this) {
        AUTO, METRIC -> if (sdkInt >= 37) METRIC else PROGRESS
        else -> this
    }

    companion object {
        fun from(key: String?): NowBarDesign = entries.firstOrNull { it.key == key } ?: AUTO
    }
}

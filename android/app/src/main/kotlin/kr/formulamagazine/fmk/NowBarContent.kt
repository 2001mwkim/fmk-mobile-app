package kr.formulamagazine.fmk

import org.json.JSONObject

/** iOS Live Activity information adapted to the system notification template. */
internal object NowBarContent {
    internal data class LiveData(val live: Boolean, val title: String, val text: String, val chip: String)

    internal fun parse(snapshot: JSONObject, names: JSONObject, gpName: String, sessionLabel: String): LiveData {
        val session = (snapshot.optString("sessionType") + " " + snapshot.optString("sessionName")).lowercase()
        val raceLike = listOf("race", "sprint", "레이스", "스프린트").any { session.contains(it) } &&
            listOf("practice", "qualifying", "shootout", "프랙티스", "퀄리").none { session.contains(it) }
        val live = snapshot.optString("status") == "live" && raceLike
        val lap = snapshot.optInt("currentLap").coerceAtLeast(0)
        val total = snapshot.optInt("totalLaps").coerceAtLeast(0)
        val drivers = snapshot.optJSONArray("topThree")
        val rows = (0 until minOf(3, drivers?.length() ?: 0)).mapNotNull { index ->
            val driver = drivers?.optJSONObject(index) ?: return@mapNotNull null
            val code = driver.optString("code").trim().uppercase()
            if (code.isBlank()) return@mapNotNull null
            val name = names.optString(code).ifBlank { driver.optString("displayName").ifBlank { code } }
            val interval = if (driver.isNull("interval")) "—" else driver.optString("interval").ifBlank { "—" }
            "${index + 1} $name  $interval"
        }
        val gp = gpName.ifBlank { snapshot.optString("raceName").ifBlank { "F1 라이브" } }
        val label = sessionLabel.ifBlank { snapshot.optString("sessionName") }
        val progress = if (total > 0) " · $lap/$total LAP" else ""
        return LiveData(live, "$gp · $label$progress",
            rows.joinToString("\n").ifBlank { "순위 정보 기다리는 중…" },
            if (total > 0) "L$lap" else "LIVE")
    }
}

package kr.formulamagazine.fmk.wear

import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit

// 폰이 넘겨준 위젯 데이터를 읽는 층. iOS `FmkWidgets/FmkPayloadStore.swift` 의 포팅본이다.
//
// 키 이름의 단일 출처는 Dart `lib/services/fmk_home_widget_bridge.dart` — 폰의 홈 위젯
// (Kotlin Provider), iOS 위젯·애플워치, 그리고 이 파일이 같은 키를 읽는다. 키를 바꾸면
// 네 곳을 함께 고칠 것.
//
// Android 프레임워크에 기대지 않는 순수 Kotlin 으로 둔다(JVM 단위 테스트 대상).

/** 키-값 저장소. 워치에서는 SharedPreferences, 테스트에서는 Map. 숫자는 전부 Long 으로 온다. */
interface FmkStore {
    fun str(key: String): String
    fun num(key: String): Long
}

class FmkMapStore(private val map: Map<String, Any?>) : FmkStore {
    override fun str(key: String) = map[key] as? String ?: ""
    override fun num(key: String) = (map[key] as? Number)?.toLong() ?: 0L
}

data class FmkSessionRow(
    val name: String,
    val date: String,
    val time: String,
    /** races.dart 의 세션 id(fp1~fp3/qualifying/sprint_qualifying/sprint/race). */
    val id: String,
    val startMs: Long?,
    val endMs: Long?,
)

data class FmkTopRow(
    val position: Int,
    val name: String,
    val time: String,
    val colorArgb: Int,
    /** 드라이버 TLA — 라이브 행만 채워진다(저장된 결과 행은 ""). */
    val code: String = "",
)

data class FmkStandingRow(
    val position: Int,
    val name: String,
    val points: String,
    val changeLabel: String,
    val changeColorArgb: Int,
    val teamColorArgb: Int,
    /** TLA/팀 약어(`{prefix}{n}Short`). 구버전 폰 데이터엔 없어 비면 name 을 쓴다. */
    val shortName: String = "",
) {
    val compactName: String get() = shortName.ifEmpty { name }
}

data class FmkMyDriver(
    val isSet: Boolean,
    val found: Boolean,
    val code: String,
    val nameEn: String,
    val teamEn: String,
    val position: Int,
    val points: String,
    val gap: String,
    val changeLabel: String,
    val changeColorArgb: Int,
    val colorArgb: Int,
) {
    /** 고르기만 하고 순위 데이터에서 못 찾은 경우(시즌 초 등)는 미설정처럼 그린다. */
    val ready: Boolean get() = isSet && found
}

data class FmkMyTeamDriver(val code: String, val position: Int, val points: String)

data class FmkMyTeam(
    val isSet: Boolean,
    val found: Boolean,
    val teamEn: String,
    val position: Int,
    val points: String,
    val gap: String,
    val changeLabel: String,
    val changeColorArgb: Int,
    val colorArgb: Int,
    val drivers: List<FmkMyTeamDriver>,
) {
    val ready: Boolean get() = isSet && found
}

/** 화면에 그릴 라이브/결과 상태(Top 3). */
data class FmkLiveState(
    val badge: String, // "LIVE" | "RESULT"
    val gpName: String,
    val lapCurrent: Int,
    val lapTotal: Int,
    val rows: List<FmkTopRow>,
    /** 결과 배지 앞에 붙는 세션 라벨("FP2 결과"). 비면 "결과". */
    val sessionLabel: String = "",
) {
    val isLive: Boolean get() = badge == "LIVE"
    val badgeText: String
        get() = if (isLive) "LIVE" else if (sessionLabel.isEmpty()) "결과" else "$sessionLabel 결과"
}

/** 시즌 일정 사본(`scheduleCalendarV1`)의 그랑프리 하나. */
data class FmkCalendarRace(
    val id: String,
    val name: String,
    val flag: String,
    val endMs: Long,
    val sessions: List<FmkSessionRow>,
) {
    val startMs: Long get() = sessions.minOf { it.startMs ?: Long.MAX_VALUE }
}

const val FMK_FALLBACK_RED: Int = 0xFFEF4444.toInt()
const val FMK_FALLBACK_DIM: Int = 0xFFA1A1AA.toInt()

/** 0(미저장/투명)이면 폴백 색 — 폰 위젯의 accentColor()/rowColor() 와 같은 규칙. */
private fun color(stored: Long, fallback: Int = FMK_FALLBACK_RED): Int =
    if (stored == 0L) fallback else stored.toInt()

data class FmkPayload(
    val mode: String,
    val gpName: String,
    val scheduleGpFlag: String,
    val scheduleGpName: String,
    val scheduleRaceId: String,
    val resultSessionLabel: String,
    val sessionHighlightIndex: Int,
    val sessions: List<FmkSessionRow>,
    val topThree: List<FmkTopRow>,
    val driverNamesKo: Map<String, String>,
    val driverAccents: Map<String, Int>,
    val liveJsonUrl: String,
    /** 세션 행의 날짜·시각 문자열이 어느 시간대인지("KST", 해외는 "UTC+2"). */
    val zoneLabel: String,
    val calendar: List<FmkCalendarRace>?,
) {
    /** 폰 앱이 한 번도 데이터를 보내지 않은 상태. */
    val isEmpty: Boolean get() = sessions.isEmpty() && gpName.isEmpty() && calendar == null

    /**
     * [nowMs] 시점의 일정으로 바꾼 사본. 폰이 마지막으로 저장한 '다음 그랑프리'가 아니라
     * 시즌 일정 사본에서 지금 기준으로 다시 고른다 — 폰 앱을 몇 주 안 열어도 워치가
     * 끝난 그랑프리에 머물지 않는다. 사본이 없으면(구버전 폰 앱) 저장된 값 그대로.
     */
    fun scheduleAt(nowMs: Long): FmkPayload {
        val races = calendar ?: return this
        val race = races.filter { it.endMs > nowMs }.minByOrNull { it.startMs }
        return copy(
            scheduleGpFlag = race?.flag ?: "",
            scheduleGpName = race?.name ?: "일정 종료",
            scheduleRaceId = race?.id ?: "",
            sessionHighlightIndex = 0,
            sessions = race?.sessions?.sortedBy { it.startMs ?: Long.MAX_VALUE } ?: emptyList(),
        )
    }

    /**
     * 강조할 세션(0-based). 아직 시작 안 한 첫 세션, 없으면 지금 진행 중인 세션.
     * 다가오는 세션이 없다고 첫 행으로 되돌리면 레이스가 달리는 중에 이미 끝난 FP1 을
     * 다음 일정으로 보여주게 된다(애플워치에서 겪은 문제).
     */
    fun nextScheduleIndex(nowMs: Long): Int? {
        var sawEpoch = false
        for ((index, row) in sessions.withIndex()) {
            val start = row.startMs ?: continue
            sawEpoch = true
            if (start > nowMs) return index
        }
        if (!sawEpoch) {
            // epoch 가 없는 아주 오래된 데이터 — 폰이 저장한 강조 번호(1-based)를 쓴다.
            return (sessionHighlightIndex - 1).takeIf { it in sessions.indices }
        }
        return sessions.indexOfFirst {
            val start = it.startMs
            val end = it.endMs
            start != null && end != null && start <= nowMs && nowMs < end
        }.takeIf { it >= 0 }
    }

    fun nextRow(nowMs: Long): FmkSessionRow? = nextScheduleIndex(nowMs)?.let { sessions[it] }

    /** 세션 창(시작 5분 전 ~ 종료 40분 후). 이 안에서만 live.json 을 받는다. */
    fun inLiveWindow(nowMs: Long): Boolean = sessions.any {
        val start = it.startMs
        val end = it.endMs
        start != null && end != null && nowMs >= start - 5 * 60_000 && nowMs <= end + 40 * 60_000
    }

    /** 폰이 result 모드로 저장한 Top 3(p1~p3). */
    val storedResultState: FmkLiveState?
        get() = if (mode == "result" && topThree.isNotEmpty()) {
            FmkLiveState("RESULT", gpName, 0, 0, topThree, resultSessionLabel)
        } else {
            null
        }

    /** 드라이버 TLA — 행에 code 가 있으면 그대로, 없으면 한글 이름으로 거꾸로 찾는다. */
    fun driverCode(name: String, code: String = ""): String {
        if (code.isNotEmpty()) return code.uppercase()
        val trimmed = name.trim()
        driverNamesKo.entries.firstOrNull { it.value == trimmed }?.let { return it.key.uppercase() }
        return trimmed.take(3).uppercase()
    }

    companion object {
        fun load(store: FmkStore): FmkPayload {
            val sessions = (1..5).mapNotNull { index ->
                if (store.num("session${index}Visible") != 1L) return@mapNotNull null
                FmkSessionRow(
                    name = store.str("session${index}Name"),
                    date = store.str("session${index}Date"),
                    time = store.str("session${index}Time"),
                    id = store.str("session${index}Id"),
                    startMs = store.num("session${index}StartEpoch").takeIf { it > 0 },
                    endMs = store.num("session${index}EndEpoch").takeIf { it > 0 },
                )
            }
            val topThree = (1..3).mapNotNull { index ->
                val name = store.str("p${index}Name").trim()
                if (name.isEmpty()) return@mapNotNull null
                FmkTopRow(
                    position = store.num("p${index}Position").toInt().takeIf { it != 0 } ?: index,
                    name = name,
                    time = store.str("p${index}Time"),
                    colorArgb = color(store.num("p${index}Color")),
                )
            }
            return FmkPayload(
                mode = store.str("mode").ifEmpty { "default" },
                gpName = store.str("gpName"),
                scheduleGpFlag = store.str("scheduleGpFlag"),
                scheduleGpName = store.str("scheduleGpName"),
                scheduleRaceId = store.str("scheduleRaceId"),
                resultSessionLabel = store.str("resultSessionLabel"),
                sessionHighlightIndex = store.num("sessionHighlightIndex").toInt(),
                sessions = sessions,
                topThree = topThree,
                driverNamesKo = stringMap(store.str("driverNamesKoJson")),
                driverAccents = colorMap(store.str("driverAccentsJson")),
                liveJsonUrl = store.str("liveJsonUrl"),
                zoneLabel = store.str("scheduleZoneLabel").ifEmpty { "KST" },
                calendar = decodeCalendar(store.str("scheduleCalendarV1")),
            )
        }

        /** 최근 확정 결과(lr* 키). mode 와 무관하게 저장돼 세션 창 밖에서 "최근 결과"로 쓴다. */
        fun latestResultState(store: FmkStore): FmkLiveState? {
            val gpName = store.str("lrGpName")
            if (gpName.isEmpty()) return null
            val rows = (1..3).mapNotNull { index ->
                val name = store.str("lr${index}Name").trim()
                if (name.isEmpty()) return@mapNotNull null
                FmkTopRow(
                    position = store.num("lr${index}Pos").toInt().takeIf { it != 0 } ?: index,
                    name = name,
                    time = store.str("lr${index}Time"),
                    colorArgb = color(store.num("lr${index}Color")),
                )
            }
            if (rows.isEmpty()) return null
            return FmkLiveState(
                "RESULT", "${store.str("lrGpFlag")} $gpName".trim(), 0, 0, rows, store.str("lrLabel"),
            )
        }

        /** 순위 행(prefix: "stDriver" 또는 "stTeam"). 폰이 Top 5 만 저장한다. */
        fun standings(store: FmkStore, prefix: String): List<FmkStandingRow> = (1..5).mapNotNull { index ->
            val key = "$prefix$index"
            if (store.num("${key}Visible") != 1L) return@mapNotNull null
            FmkStandingRow(
                position = store.num("${key}Pos").toInt().takeIf { it != 0 } ?: index,
                name = store.str("${key}Name"),
                points = store.str("${key}Pts"),
                changeLabel = store.str("${key}Change"),
                changeColorArgb = color(store.num("${key}ChangeColor"), FMK_FALLBACK_DIM),
                teamColorArgb = color(store.num("${key}Color")),
                shortName = store.str("${key}Short"),
            )
        }

        fun myDriver(store: FmkStore) = FmkMyDriver(
            isSet = store.num("myDriverSet") == 1L,
            found = store.num("myDriverFound") == 1L,
            code = store.str("myDriverCode"),
            nameEn = store.str("myDriverNameEn"),
            teamEn = store.str("myDriverTeamEn"),
            position = store.num("myDriverPos").toInt(),
            points = store.str("myDriverPts"),
            gap = store.str("myDriverGap"),
            changeLabel = store.str("myDriverChange"),
            changeColorArgb = color(store.num("myDriverChangeColor"), FMK_FALLBACK_DIM),
            colorArgb = color(store.num("myDriverColor")),
        )

        fun myTeam(store: FmkStore) = FmkMyTeam(
            isSet = store.num("myTeamSet") == 1L,
            found = store.num("myTeamFound") == 1L,
            teamEn = store.str("myTeamEn"),
            position = store.num("myTeamPos").toInt(),
            points = store.str("myTeamPts"),
            gap = store.str("myTeamGap"),
            changeLabel = store.str("myTeamChange"),
            changeColorArgb = color(store.num("myTeamChangeColor"), FMK_FALLBACK_DIM),
            colorArgb = color(store.num("myTeamColor")),
            drivers = (1..2).mapNotNull { index ->
                val code = store.str("myTeamD${index}Code")
                if (code.isEmpty()) return@mapNotNull null
                FmkMyTeamDriver(code, store.num("myTeamD${index}Pos").toInt(), store.str("myTeamD${index}Pts"))
            },
        )

        private fun stringMap(raw: String): Map<String, String> = try {
            val json = JSONObject(raw)
            json.keys().asSequence().associateWith { json.optString(it) }
        } catch (_: Exception) {
            emptyMap()
        }

        /** ARGB 는 0xFF…… 라 Int 범위를 넘는 양수로 올 수 있다 — Long 으로 읽어 비트만 옮긴다. */
        private fun colorMap(raw: String): Map<String, Int> = try {
            val json = JSONObject(raw)
            json.keys().asSequence().associateWith { json.optLong(it).toInt() }
        } catch (_: Exception) {
            emptyMap()
        }

        /**
         * `scheduleCalendarV1` 해석. 하나라도 이상하면 통째로 버린다(null) — 반쯤 맞는
         * 일정을 그리느니 폰이 저장한 '다음 그랑프리'로 돌아가는 편이 안전하다.
         */
        fun decodeCalendar(raw: String): List<FmkCalendarRace>? {
            if (raw.isEmpty()) return null
            return try {
                val root = JSONObject(raw)
                if (root.optInt("version") != 1) return null
                val list = root.getJSONArray("races")
                val races = (0 until list.length()).map { r ->
                    val race = list.getJSONObject(r)
                    val sessionList = race.getJSONArray("sessions")
                    val endMs = race.getDouble("endEpochMs").toLong()
                    val sessions = (0 until sessionList.length()).map { s ->
                        val session = sessionList.getJSONObject(s)
                        FmkSessionRow(
                            name = session.getString("name"),
                            date = session.getString("date"),
                            time = session.getString("time"),
                            id = session.getString("id"),
                            startMs = session.getDouble("startEpochMs").toLong(),
                            endMs = session.getDouble("endEpochMs").toLong(),
                        )
                    }
                    val id = race.getString("id")
                    val valid = id.isNotEmpty() && sessions.isNotEmpty() && sessions.size <= 5 &&
                        endMs > 0 && sessions.all {
                            it.startMs!! > 0 && it.endMs!! > it.startMs && it.endMs <= endMs
                        }
                    if (!valid) return null
                    FmkCalendarRace(id, race.getString("name"), race.optString("flag"), endMs, sessions)
                }
                races
            } catch (_: Exception) {
                null
            }
        }
    }
}

/**
 * 좁은 자리(컴플리케이션·타일 머리)용 짧은 세션 라벨. 폰이 보내는 이름은 '프리 프랙티스 1'
 * 같은 한글 풀네임이라 그대로는 잘린다. 애플워치 `fmkShortSessionName` 과 같은 표기.
 */
fun fmkShortSessionName(row: FmkSessionRow?): String {
    if (row == null) return "NEXT"
    return when (row.id) {
        "fp1" -> "FP1"
        "fp2" -> "FP2"
        "fp3" -> "FP3"
        "qualifying" -> "Q"
        "sprint_qualifying" -> "SQ"
        "sprint" -> "SPR"
        "race" -> "RACE"
        else -> row.name.trim().take(3).ifEmpty { "NEXT" }
    }
}

/** [startMs] 까지 남은 날 수(당일 0, 지났어도 0). 달력 날짜 기준이라 23시→다음날 1시는 1. */
fun fmkDaysLeft(startMs: Long?, nowMs: Long, zone: ZoneId = ZoneId.systemDefault()): Int? {
    if (startMs == null) return null
    val today = Instant.ofEpochMilli(nowMs).atZone(zone).toLocalDate()
    val day = Instant.ofEpochMilli(startMs).atZone(zone).toLocalDate()
    return ChronoUnit.DAYS.between(today, day).toInt().coerceAtLeast(0)
}

/** "오늘" / "D-3". 좁은 자리에서 "D-DAY" 는 다른 날보다 길어 글자가 작아진다. */
fun fmkDdayLabel(startMs: Long?, nowMs: Long, zone: ZoneId = ZoneId.systemDefault()): String =
    fmkDaysLeft(startMs, nowMs, zone)?.let { if (it == 0) "오늘" else "D-$it" } ?: "—"

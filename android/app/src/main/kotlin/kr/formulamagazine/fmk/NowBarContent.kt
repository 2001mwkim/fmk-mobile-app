package kr.formulamagazine.fmk

import org.json.JSONObject

/**
 * live.json 스냅샷 → Now Bar 표시 내용.
 *
 * 문구 규칙(2026-11, 삼성 Now Bar 검증 TC 기준으로 확정):
 * - 잠금화면 알약은 "제목 / 칩" 두 줄이라 제목은 선두(또는 깃발·결과), 칩은 랩(또는 남은 시간)을 맡는다.
 * - 좁은 칸이라 드라이버는 한글 풀네임 대신 TLA, "그랑프리"는 "GP" 로 줄인다.
 * - 깃발은 세이프티카·VSC·레드 플래그만 띄운다. 옐로는 구간 단위로 잦아 카드가 계속 바뀌기만 한다.
 */
internal object NowBarContent {
    internal enum class Kind { RACE, SPRINT, QUALIFYING, SPRINT_QUALIFYING, PRACTICE }

    /** BREAK = 퀄리파잉 단계 사이(Q1 종료~Q2 시작). 피드는 이 사이에 ended 를 보낸다. */
    internal enum class Phase { RUNNING, BREAK, ENDED, INACTIVE }

    /** 피드 TrackStatus 코드 → 표시. 코드 표는 앱 live_center_screen 의 _trackStatusLabel 과 같다. */
    internal enum class Flag(val code: String, val title: String, val chip: String) {
        SAFETY_CAR("4", "세이프티카", "SC"),
        VSC("6", "VSC", "VSC"),
        VSC_ENDING("7", "VSC 종료", "VSC"),
        RED("5", "레드 플래그", "적기");

        companion object {
            fun from(code: String?): Flag? = entries.firstOrNull { it.code == code?.trim() }
        }
    }

    internal data class Row(
        val position: Int,
        val code: String,
        val name: String,
        val interval: String,
        val gapToLeader: String,
    )

    internal data class LiveData(
        val kind: Kind,
        val phase: Phase,
        val gp: String,
        val practiceNumber: Int?,
        val lap: Int,
        val total: Int,
        val flag: Flag?,
        val clockStopped: Boolean,
        val qualifyingPart: Int?,
        /** 남은 시간(ms). 스냅샷을 해석한 시점 기준이며 레이스는 쓰지 않는다. */
        val remainingMs: Long?,
        val rows: List<Row>,
        val myCode: String?,
        /**
         * 글자 크기를 키운 기기. 잠금화면 알약 폭은 그대로라 제목이 잘리므로
         * ("상파울루 GP · P1 …", 2026-11 실기기 글자 크기 1.5) GP 이름을 뺀 짧은 제목을 쓴다.
         */
        val compact: Boolean = false,
    ) {
        val raceLike: Boolean get() = kind == Kind.RACE || kind == Kind.SPRINT
        val qualifyingLike: Boolean get() = kind == Kind.QUALIFYING || kind == Kind.SPRINT_QUALIFYING
        val leader: Row? get() = rows.firstOrNull()
        /** MY DRIVER 가 선두면 따로 보여 줄 필요가 없다. */
        val my: Row? get() = myCode?.let { code -> rows.firstOrNull { it.code == code } }
            ?.takeIf { it.position != leader?.position }

        val sessionLabel: String get() = when (kind) {
            Kind.RACE -> "레이스"
            Kind.SPRINT -> "스프린트"
            Kind.QUALIFYING -> "퀄리파잉"
            Kind.SPRINT_QUALIFYING -> "스프린트 퀄리파잉"
            Kind.PRACTICE -> practiceNumber?.let { "FP$it" } ?: "프랙티스"
        }

        /** "Q1" / "SQ2". 퀄리파잉이 아니거나 단계를 모르면 null. */
        val segment: String? get() = qualifyingPart?.takeIf { qualifyingLike && it in 1..3 }
            ?.let { (if (kind == Kind.SPRINT_QUALIFYING) "SQ" else "Q") + it }

        /**
         * 제목에 들어가는 짧은 세션 표기. 잠금화면 알약은 16자쯤에서 잘리므로
         * 레이스는 생략하고(랩 칩이 레이스임을 말해 준다) 퀄리파잉은 단계(Q1)만 쓴다.
         */
        private val shortSession: String get() = when (kind) {
            Kind.RACE -> ""
            Kind.SPRINT -> " 스프린트"
            Kind.QUALIFYING -> " " + (segment ?: "퀄리파잉")
            Kind.SPRINT_QUALIFYING -> " " + (segment ?: "스프린트 퀄리")
            Kind.PRACTICE -> " $sessionLabel"
        }
        private val endedLabel: String get() =
            if (kind == Kind.SPRINT_QUALIFYING) "스프린트 퀄리" else sessionLabel
        private val shortGp: String get() = shortGp(gp)

        val title: String get() = if (compact) compactTitle else fullTitle

        /** GP 이름 없이 지금 상황만. 둘째 줄(랩·"종료" 칩)이 나머지를 말해 준다. */
        private val compactTitle: String get() {
            val leaderCode = leader?.code
            return when {
                phase == Phase.ENDED -> leaderCode
                    ?.let { "${if (qualifyingLike) "폴" else winnerWord()} $it" }
                    ?: "${if (kind == Kind.SPRINT_QUALIFYING) "SQ" else endedLabel} 종료"
                phase == Phase.BREAK -> "${segment ?: endedLabel} 종료"
                flag != null -> flag.title
                kind == Kind.QUALIFYING -> "퀄리파잉" + (segment?.let { " $it" } ?: "")
                !raceLike -> shortSession.trim()
                leaderCode == null -> sessionLabel
                // 쉬운 사용 모드 알약은 한글 6자쯤에서 잘린다("레이스 · P1 N…", 2026-11 실기기).
                // 레이스·스프린트는 둘째 줄의 랩 칩이 구분해 주므로 선두만 쓴다.
                else -> "P1 $leaderCode"
            }
        }

        private val fullTitle: String get() {
            val leaderCode = leader?.code
            return when {
                // 결과 문구는 GP 이름을 빼야 우승자까지 한 줄에 들어간다. 잠금화면 알약은
                // 한글 10자 남짓에서 잘려서("퀄리파잉 종료 · 폴 포지…", 2026-11 실기기)
                // 제목에서만 "폴 포지션" 을 "폴" 로, 스프린트 퀄리는 "SQ" 로 줄인다.
                phase == Phase.ENDED ->
                    (if (kind == Kind.SPRINT_QUALIFYING) "SQ" else endedLabel) + " 종료" +
                    (leaderCode?.let {
                        " · ${if (qualifyingLike) "폴" else winnerWord()} $it"
                    } ?: "")
                phase == Phase.BREAK -> "$shortGp · ${segment ?: endedLabel} 종료"
                flag != null -> "$shortGp · ${flag.title}"
                // 시간제 세션은 칩이 카운트다운이라 잠금화면 알약 둘째 줄에 본문이 온다.
                // 제목은 세션만 짧게 쓰고 선두는 본문("P1 NOR · MY HAM P5")이 맡는다.
                !raceLike -> "$shortGp ·$shortSession"
                leaderCode != null -> "$shortGp$shortSession · P1 $leaderCode"
                else -> "$shortGp$shortSession"
            }
        }

        private fun winnerWord(): String = when {
            raceLike -> "우승"
            qualifyingLike -> "폴 포지션"
            else -> "1위"
        }

        /**
         * 칩(상태바·잠금화면 알약 둘째 줄). null 이면 남은 시간 카운트다운(크로노미터)을 쓴다.
         * 7자 안팎만 보이므로 짧게 유지한다.
         */
        val chip: String? get() = when {
            phase == Phase.ENDED -> "종료"
            phase == Phase.BREAK -> "${segment ?: ""} 종료".trim()
            flag != null -> flag.chip
            raceLike && total > 0 -> "$lap/$total"
            raceLike -> "LIVE"
            countdownUsable -> null
            else -> leader?.let { "P1 ${it.code}" } ?: "LIVE"
        }

        /** 시계가 멈춘(적기 등) 동안 카운트다운을 돌리면 틀린 시간이 흐른다. */
        val countdownUsable: Boolean get() =
            !raceLike && phase == Phase.RUNNING && !clockStopped && (remainingMs ?: 0) > 0

        /**
         * 본문 한 줄. 레이스: 상위 3명과 앞차 간격 + MY DRIVER.
         * 시간제 세션: 선두 + MY DRIVER(없으면 2위) — 잠금화면 알약 둘째 줄에 그대로 보인다.
         */
        val text: String get() {
            if (!raceLike) {
                val lead = leader ?: return WAITING
                val second = my?.let { "MY ${it.code} P${it.position}" }
                    ?: rows.getOrNull(1)?.let { "P2 ${it.code}" }
                return listOfNotNull("P1 ${lead.code}", second).joinToString("  ·  ")
            }
            val top = rows.take(3).mapIndexed { i, r -> if (i == 0) r.code else "${r.code} ${r.interval}" }
            val parts = top + listOfNotNull(my?.let { "MY ${it.code} P${it.position}" })
            return parts.joinToString("  ·  ").ifBlank { WAITING }
        }

        /** Metric 세 칸. 첫 칸은 진행 정도, 둘째는 선두, 셋째는 MY DRIVER(없으면 2위). */
        val metrics: List<Metric> get() {
            if (phase == Phase.ENDED) {
                return rows.take(3).mapIndexed { i, r ->
                    val label = if (i == 0) winnerWord() else "P${i + 1}"
                    Metric(r.code, label)
                }.let { podium -> my?.let { podium.take(2) + Metric("P${it.position}", "MY ${it.code}") } ?: podium }
            }
            val first = when {
                phase == Phase.BREAK -> Metric("${segment ?: ""} 종료".trim(), "단계")
                raceLike -> Metric(if (total > 0) "$lap/$total" else "—", "LAP")
                countdownUsable -> Metric(null, segment?.let { "$it 남은 시간" } ?: "남은 시간",
                    countdownMs = remainingMs)
                else -> Metric(remainingMs?.let { formatClock(it) } ?: "—",
                    segment?.let { "$it 남은 시간" } ?: "남은 시간")
            }
            val second = leader?.let { Metric(it.code, "P1") }
            val third = my?.let { Metric("P${it.position}", "MY ${it.code}") }
                ?: rows.getOrNull(1)?.let {
                    if (raceLike) Metric(it.interval, "P2 ${it.code}") else Metric(it.code, "P2")
                }
            return listOfNotNull(first, second, third)
        }
    }

    /** value 가 null 이면 countdownMs 로 카운트다운을 그린다. */
    internal data class Metric(val value: String?, val label: String, val countdownMs: Long? = null)

    const val WAITING = "순위 정보 기다리는 중…"

    /** "벨기에 그랑프리" → "벨기에 GP". 칩·알약 폭이 좁아 접미사만 줄인다. */
    internal fun shortGp(gp: String): String =
        gp.replace("그랑프리", "GP").replace("Grand Prix", "GP").trim()

    internal fun kindOf(sessionType: String, sessionName: String): Kind {
        val text = "$sessionType $sessionName".lowercase()
        val qualifying = "qualifying" in text || "shootout" in text || "퀄리" in text
        return when {
            "sprint" in text && qualifying -> Kind.SPRINT_QUALIFYING
            qualifying -> Kind.QUALIFYING
            "sprint" in text || "스프린트" in text -> Kind.SPRINT
            "race" in text || "레이스" in text -> Kind.RACE
            else -> Kind.PRACTICE
        }
    }

    /** "00:18:42" / "18:42" → ms. 해석할 수 없으면 null. */
    internal fun parseClock(raw: String?): Long? {
        val parts = raw?.trim()?.split(":")?.map { it.toLongOrNull() ?: return null } ?: return null
        val seconds = when (parts.size) {
            3 -> parts[0] * 3600 + parts[1] * 60 + parts[2]
            2 -> parts[0] * 60 + parts[1]
            else -> return null
        }
        return seconds.coerceAtLeast(0) * 1000
    }

    internal fun formatClock(ms: Long): String {
        val total = (ms / 1000).coerceAtLeast(0)
        val h = total / 3600
        val m = (total % 3600) / 60
        val s = total % 60
        return if (h > 0) "%d:%02d:%02d".format(h, m, s) else "%d:%02d".format(m, s)
    }

    internal fun parse(
        snapshot: JSONObject, names: JSONObject, gpName: String, myCode: String?,
        compact: Boolean = false,
    ): LiveData {
        val sessionType = snapshot.optString("sessionType")
        val sessionName = snapshot.optString("sessionName")
        val kind = kindOf(sessionType, sessionName)
        val qualifyingPart = snapshot.optInt("qualifyingPart", 0).takeIf { it in 1..3 }
        val status = snapshot.optString("status")
        val phase = when (status) {
            "live" -> Phase.RUNNING
            // 퀄리파잉은 단계 사이마다 ended 가 온다. 마지막 단계(Q3/SQ3) 뒤의 ended 만 진짜 종료.
            "ended" -> if ((kind == Kind.QUALIFYING || kind == Kind.SPRINT_QUALIFYING) &&
                qualifyingPart != null && qualifyingPart < 3) Phase.BREAK else Phase.ENDED
            // 연습·퀄리파잉은 레드 플래그 때 피드 상태가 Aborted(→ inactive)로 바뀐다.
            // 취소가 아니라 중단이므로 카드를 유지한다.
            else -> if (Flag.from(snapshot.optNullableString("trackStatus")) == Flag.RED) Phase.RUNNING
                else Phase.INACTIVE
        }
        val drivers = snapshot.optJSONArray("classification")?.takeIf { it.length() > 0 }
            ?: snapshot.optJSONArray("topThree")
        val rows = (0 until (drivers?.length() ?: 0)).mapNotNull { index ->
            val driver = drivers?.optJSONObject(index) ?: return@mapNotNull null
            val code = driver.optString("code").trim().uppercase()
            if (code.isBlank()) return@mapNotNull null
            Row(
                position = driver.optInt("position", index + 1),
                code = code,
                name = names.optString(code).ifBlank { driver.optString("displayName").ifBlank { code } },
                interval = driver.optNullableString("interval") ?: "—",
                gapToLeader = driver.optNullableString("gapToLeader") ?: "—",
            )
        }.sortedBy { it.position }
        val practiceNumber = Regex("""(\d)""").find(sessionName)?.value?.toIntOrNull()
            ?.takeIf { kind == Kind.PRACTICE }
        return LiveData(
            kind = kind,
            phase = phase,
            gp = gpName.ifBlank { snapshot.optString("raceName").ifBlank { "F1 라이브" } },
            practiceNumber = practiceNumber,
            lap = snapshot.optInt("currentLap").coerceAtLeast(0),
            total = snapshot.optInt("totalLaps").coerceAtLeast(0),
            flag = Flag.from(snapshot.optNullableString("trackStatus")),
            clockStopped = snapshot.optBoolean("clockStopped", false),
            qualifyingPart = qualifyingPart,
            remainingMs = parseClock(snapshot.optNullableString("remainingTime")),
            rows = rows,
            myCode = myCode?.trim()?.uppercase()?.ifBlank { null },
            compact = compact,
        )
    }

    private fun JSONObject.optNullableString(key: String): String? =
        if (isNull(key)) null else optString(key).trim().ifBlank { null }
}

/** Now Bar 시안. 2026-11 Metric 으로 확정 — AUTO 는 17+ Metric, 16 은 진행 바. */
internal enum class NowBarDesign(val key: String) {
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

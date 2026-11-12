package kr.formulamagazine.fmk

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class NowBarContentTest {
    private val order = listOf("NOR", "VER", "LEC", "PIA", "HAM", "RUS")

    private fun classification(codes: List<String> = order) = JSONArray(codes.mapIndexed { i, code ->
        JSONObject().put("position", i + 1).put("code", code).put("displayName", code)
            .put("interval", if (i == 0) JSONObject.NULL else "+${i}.234")
            .put("gapToLeader", if (i == 0) JSONObject.NULL else "+${i * 2}.468")
    })

    private fun race() = JSONObject()
        .put("status", "live").put("sessionType", "Race").put("sessionName", "Race")
        .put("currentLap", 12).put("totalLaps", 57).put("trackStatus", "1")
        .put("classification", classification())

    private fun qualifying(part: Int) = JSONObject()
        .put("status", "live").put("sessionType", "Qualifying").put("sessionName", "Qualifying")
        .put("qualifyingPart", part).put("remainingTime", "00:18:00").put("trackStatus", "1")
        .put("classification", classification())

    private fun parse(snapshot: JSONObject, my: String? = "HAM") =
        NowBarContent.parse(snapshot, JSONObject(), "벨기에 그랑프리", my)

    @Test fun raceShowsLeaderInTitleAndLapInChip() {
        val data = parse(race())
        // 잠금화면 알약은 "제목 / 칩" 두 줄 — 제목은 선두, 칩은 랩을 맡아 겹치지 않는다.
        assertEquals("벨기에 GP · P1 NOR", data.title)
        assertEquals("12/57", data.chip)
        assertEquals("NOR  ·  VER +1.234  ·  LEC +2.234  ·  MY HAM P5", data.text)
        assertEquals(listOf("12/57" to "LAP", "NOR" to "P1", "P5" to "MY HAM"),
            data.metrics.map { it.value to it.label })
    }

    @Test fun withoutMyDriverThirdMetricIsSecondPlaceInterval() {
        val data = parse(race(), my = null)
        assertEquals("+1.234" to "P2 VER", data.metrics[2].let { it.value to it.label })
        assertFalse(data.text.contains("MY"))
        // 내 드라이버가 선두면 선두 칸과 겹치므로 따로 띄우지 않는다.
        assertNull(parse(race(), my = "NOR").my)
    }

    @Test fun safetyCarVscAndRedFlagReplaceTitleAndChip() {
        assertEquals("벨기에 GP · 세이프티카", parse(race().put("trackStatus", "4")).title)
        assertEquals("SC", parse(race().put("trackStatus", "4")).chip)
        assertEquals("벨기에 GP · VSC", parse(race().put("trackStatus", "6")).title)
        val red = parse(race().put("trackStatus", "5").put("clockStopped", true))
        assertEquals("벨기에 GP · 레드 플래그", red.title)
        assertEquals("적기", red.chip)
        // 옐로(2)는 구간 단위로 잦아 카드에 올리지 않는다.
        assertEquals("12/57", parse(race().put("trackStatus", "2")).chip)
    }

    @Test fun qualifyingShowsSegmentAndCountdown() {
        val data = parse(qualifying(1))
        assertEquals("벨기에 GP · Q1", data.title)
        // 칩이 null 이면 시스템 카운트다운(남은 시간)을 쓴다.
        assertNull(data.chip)
        assertTrue(data.countdownUsable)
        assertEquals(18 * 60_000L, data.remainingMs)
        assertEquals("Q1 남은 시간", data.metrics[0].label)
        assertEquals(18 * 60_000L, data.metrics[0].countdownMs)
        // 칩이 카운트다운이면 잠금화면 알약 둘째 줄은 본문이다 — 선두와 MY 를 짧게.
        assertEquals("P1 NOR  ·  MY HAM P5", data.text)
        assertEquals("P1 NOR  ·  P2 VER", parse(qualifying(1), my = null).text)
        val sprint = parse(qualifying(2).put("sessionName", "Sprint Qualifying"))
        assertEquals("벨기에 GP · SQ2", sprint.title)
    }

    @Test fun stoppedClockShowsFrozenTimeInsteadOfRunningCountdown() {
        val data = parse(qualifying(2).put("trackStatus", "5").put("clockStopped", true)
            .put("remainingTime", "00:07:30"))
        assertFalse(data.countdownUsable)
        assertEquals("적기", data.chip)
        assertEquals("7:30", data.metrics[0].value)
    }

    @Test fun qualifyingBreakBetweenSegmentsIsNotTheEnd() {
        val q1Over = parse(qualifying(1).put("status", "ended"))
        assertEquals(NowBarContent.Phase.BREAK, q1Over.phase)
        assertEquals("벨기에 GP · Q1 종료", q1Over.title)
        assertEquals("Q1 종료", q1Over.chip)
        val q3Over = parse(qualifying(3).put("status", "ended"))
        assertEquals(NowBarContent.Phase.ENDED, q3Over.phase)
        assertEquals("퀄리파잉 종료 · 폴 NOR", q3Over.title)
        assertEquals("종료", q3Over.chip)
    }

    @Test fun largeFontUsesTitlesWithoutGpName() {
        fun compact(snapshot: JSONObject) =
            NowBarContent.parse(snapshot, JSONObject(), "벨기에 그랑프리", "HAM", compact = true)
        assertEquals("레이스 · P1 NOR", compact(race()).title)
        assertEquals("세이프티카", compact(race().put("trackStatus", "4")).title)
        assertEquals("우승 NOR", compact(race().put("status", "ended")).title)
        assertEquals("퀄리파잉 Q1", compact(qualifying(1)).title)
        assertEquals("Q1 종료", compact(qualifying(1).put("status", "ended")).title)
        assertEquals("폴 NOR", compact(qualifying(3).put("status", "ended")).title)
        // 칩·본문·세 칸은 그대로다.
        assertEquals("12/57", compact(race()).chip)
    }

    @Test fun endedRaceShowsWinnerAndPodium() {
        val data = parse(race().put("status", "ended"))
        assertEquals("레이스 종료 · 우승 NOR", data.title)
        assertEquals(listOf("NOR" to "우승", "VER" to "P2", "P5" to "MY HAM"),
            data.metrics.map { it.value to it.label })
        assertEquals(listOf("NOR" to "우승", "VER" to "P2", "LEC" to "P3"),
            parse(race().put("status", "ended"), my = null).metrics.map { it.value to it.label })
    }

    @Test fun inactiveIsCancelledUnlessRedFlagged() {
        assertEquals(NowBarContent.Phase.INACTIVE, parse(race().put("status", "inactive")).phase)
        // 연습·퀄리파잉의 레드 플래그는 피드 상태가 Aborted(inactive)로 온다 — 중단이지 취소가 아니다.
        assertEquals(NowBarContent.Phase.RUNNING,
            parse(qualifying(2).put("status", "inactive").put("trackStatus", "5")).phase)
    }

    @Test fun practiceAndSprintLabels() {
        val fp = parse(JSONObject().put("status", "live").put("sessionType", "Practice")
            .put("sessionName", "Practice 2").put("remainingTime", "45:10")
            .put("classification", classification()))
        assertEquals("벨기에 GP · FP2", fp.title)
        assertEquals(45 * 60_000L + 10_000L, fp.remainingMs)
        val sprint = parse(race().put("sessionName", "Sprint"))
        assertEquals("벨기에 GP 스프린트 · P1 NOR", sprint.title)
    }

    @Test fun missingDataNeverProducesNullTextOrFakeProgress() {
        val data = parse(JSONObject().put("status", "live").put("sessionType", "Race"))
        assertEquals("벨기에 GP", data.title)
        assertEquals("LIVE", data.chip)
        assertEquals(NowBarContent.WAITING, data.text)
        assertEquals("—", data.metrics[0].value)
        // classification 이 비면 topThree 로 대신한다.
        val top = parse(race().put("classification", JSONArray()).put("topThree", classification(order.take(3))))
        assertEquals("NOR", top.leader?.code)
    }

    @Test fun metricDesignFallsBackToProgressBelowAndroid17() {
        assertEquals(NowBarDesign.PROGRESS, NowBarDesign.METRIC.resolve(36))
        assertEquals(NowBarDesign.METRIC, NowBarDesign.AUTO.resolve(37))
        assertEquals(NowBarDesign.AUTO, NowBarDesign.from("classic"))
    }
}

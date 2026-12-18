package kr.formulamagazine.fmk.wear

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneId

/** 폰이 넘겨준 데이터를 읽는 규칙과 라이브 표시 정책(iOS 워치와 같은 규칙)의 회귀 테스트. */
class FmkWearLogicTest {
    private fun ms(iso: String) = Instant.parse(iso).toEpochMilli()

    private val fp1Start = ms("2027-03-12T11:30:00Z")
    private val qualiStart = ms("2027-03-13T16:00:00Z")
    private val raceStart = ms("2027-03-14T15:00:00Z")

    /** 브리지가 저장하는 모양 그대로(숫자는 Long). 세션 3개짜리 바레인 주말. */
    private fun baseStore(extra: Map<String, Any?> = emptyMap()): FmkMapStore {
        val map = mutableMapOf<String, Any?>(
            "mode" to "default",
            "gpName" to "바레인 그랑프리",
            "scheduleGpFlag" to "🇧🇭",
            "scheduleGpName" to "바레인 그랑프리",
            "scheduleRaceId" to "bahrain-2027",
            "scheduleZoneLabel" to "KST",
            "driverNamesKoJson" to """{"VER":"막스 베르스타펜","NOR":"랜도 노리스"}""",
            // 0xFF1E41FF 는 Int 범위를 넘는 양수로 직렬화된다.
            "driverAccentsJson" to """{"VER":4280173055,"NOR":4294936320}""",
            "liveJsonUrl" to "https://live.formulamagazine.kr/live.json",
        )
        val sessions = listOf(
            Triple("fp1", "프리 프랙티스 1", fp1Start),
            Triple("qualifying", "퀄리파잉", qualiStart),
            Triple("race", "레이스", raceStart),
        )
        sessions.forEachIndexed { i, (id, name, start) ->
            val n = i + 1
            map["session${n}Visible"] = 1L
            map["session${n}Id"] = id
            map["session${n}Name"] = name
            map["session${n}Date"] = "3.1${n + 1}"
            map["session${n}Time"] = "20:30"
            map["session${n}StartEpoch"] = start
            map["session${n}EndEpoch"] = start + (if (id == "race") 120 else 60) * 60_000L
        }
        map.putAll(extra)
        return FmkMapStore(map)
    }

    private fun payload(extra: Map<String, Any?> = emptyMap()) = FmkPayload.load(baseStore(extra))

    @Test
    fun `빈 저장소는 비어 있다고 판정한다`() {
        assertTrue(FmkPayload.load(FmkMapStore(emptyMap())).isEmpty)
        assertFalse(payload().isEmpty)
    }

    @Test
    fun `다음 세션은 아직 시작 안 한 첫 세션이다`() {
        val p = payload()
        assertEquals("fp1", p.nextRow(fp1Start - 1)?.id)
        assertEquals("qualifying", p.nextRow(fp1Start + 1)?.id)
        assertEquals("race", p.nextRow(qualiStart + 1)?.id)
    }

    @Test
    fun `마지막 세션이 달리는 중에는 그 세션을 강조하고 끝나면 강조가 없다`() {
        val p = payload()
        // 첫 행(FP1)으로 되돌아가면 안 된다.
        assertEquals("race", p.nextRow(raceStart + 30 * 60_000)?.id)
        assertNull(p.nextRow(raceStart + 121 * 60_000))
    }

    @Test
    fun `세션 창은 시작 5분 전부터 종료 40분 뒤까지다`() {
        val p = payload()
        assertFalse(p.inLiveWindow(fp1Start - 6 * 60_000))
        assertTrue(p.inLiveWindow(fp1Start - 4 * 60_000))
        assertTrue(p.inLiveWindow(fp1Start + 99 * 60_000))
        assertFalse(p.inLiveWindow(fp1Start + 101 * 60_000))
    }

    @Test
    fun `팀 컬러는 Int 범위를 넘는 값도 비트 그대로 읽는다`() {
        assertEquals(0xFF1E41FF.toInt(), payload().driverAccents["VER"])
    }

    @Test
    fun `D-day 는 달력 날짜 기준이고 당일은 오늘이다`() {
        val seoul = ZoneId.of("Asia/Seoul")
        // 3/12 20:30 KST 시작.
        assertEquals("오늘", fmkDdayLabel(fp1Start, ms("2027-03-12T00:10:00Z"), seoul))
        // 전날 23:50 KST → 21시간도 안 남았지만 날짜로는 하루 전.
        assertEquals("D-1", fmkDdayLabel(fp1Start, ms("2027-03-11T14:50:00Z"), seoul))
        assertEquals("D-3", fmkDdayLabel(fp1Start, ms("2027-03-09T03:00:00Z"), seoul))
        assertEquals("—", fmkDdayLabel(null, 0))
    }

    @Test
    fun `짧은 세션 라벨`() {
        val rows = payload().sessions
        assertEquals(listOf("FP1", "Q", "RACE"), rows.map(::fmkShortSessionName))
        assertEquals("NEXT", fmkShortSessionName(null))
    }

    // ── 시즌 일정 사본 ──

    private fun calendarJson(): String {
        fun race(id: String, name: String, start: Long) = """
            {"id":"$id","name":"$name","flag":"🏁","endEpochMs":${start + 3 * 86_400_000L},
             "sessions":[
               {"id":"race","name":"레이스","date":"d","time":"t","startEpochMs":${start + 2 * 86_400_000L},"endEpochMs":${start + 2 * 86_400_000L + 7_200_000}},
               {"id":"fp1","name":"프리 프랙티스 1","date":"d","time":"t","startEpochMs":$start,"endEpochMs":${start + 3_600_000}}
             ]}"""
        return """{"version":1,"races":[${race("bahrain-2027", "바레인 그랑프리", fp1Start)},${race("saudi-arabia-2027", "사우디아라비아 그랑프리", fp1Start + 7 * 86_400_000L)}]}"""
    }

    @Test
    fun `일정 사본이 있으면 폰 앱을 안 열어도 다음 그랑프리로 넘어간다`() {
        val p = payload(mapOf("scheduleCalendarV1" to calendarJson()))
        val during = p.scheduleAt(fp1Start + 86_400_000L)
        assertEquals("bahrain-2027", during.scheduleRaceId)
        // 세션은 시작 순으로 정렬된다.
        assertEquals(listOf("fp1", "race"), during.sessions.map { it.id })

        val after = p.scheduleAt(fp1Start + 4 * 86_400_000L)
        assertEquals("saudi-arabia-2027", after.scheduleRaceId)
        assertEquals("사우디아라비아 그랑프리", after.scheduleGpName)

        val seasonOver = p.scheduleAt(fp1Start + 30 * 86_400_000L)
        assertEquals("일정 종료", seasonOver.scheduleGpName)
        assertTrue(seasonOver.sessions.isEmpty())
    }

    @Test
    fun `일정 사본이 없거나 깨졌으면 폰이 저장한 일정을 그대로 쓴다`() {
        assertEquals(3, payload().scheduleAt(fp1Start).sessions.size)
        assertNull(FmkPayload.decodeCalendar("""{"version":2,"races":[]}"""))
        assertNull(FmkPayload.decodeCalendar("not json"))
        // 끝이 시작보다 이른 세션이 하나라도 있으면 통째로 버린다.
        val broken = calendarJson().replace("\"endEpochMs\":${fp1Start + 3_600_000}", "\"endEpochMs\":1")
        assertNull(FmkPayload.decodeCalendar(broken))
        assertEquals(3, payload(mapOf("scheduleCalendarV1" to broken)).scheduleAt(fp1Start).sessions.size)
    }

    // ── 순위 · MY PICKS · 저장된 결과 ──

    @Test
    fun `순위 행과 MY DRIVER 를 읽는다`() {
        val store = baseStore(
            mapOf(
                "stDriver1Visible" to 1L, "stDriver1Pos" to 1L, "stDriver1Name" to "키미 안토넬리",
                "stDriver1Pts" to "442", "stDriver1Short" to "ANT", "stDriver1Color" to 0xFF00D2BE,
                "stDriver2Visible" to 0L,
                "myDriverSet" to 1L, "myDriverFound" to 1L, "myDriverCode" to "NOR",
                "myDriverPos" to 4L, "myDriverPts" to "284",
            )
        )
        val rows = FmkPayload.standings(store, "stDriver")
        assertEquals(1, rows.size)
        assertEquals("ANT", rows[0].compactName)
        assertEquals(0xFF00D2BE.toInt(), rows[0].teamColorArgb)
        // 변동 색이 저장돼 있지 않으면 회색.
        assertEquals(FMK_FALLBACK_DIM, rows[0].changeColorArgb)
        val mine = FmkPayload.myDriver(store)
        assertTrue(mine.ready)
        assertEquals(4, mine.position)
        assertFalse(FmkPayload.myDriver(baseStore()).ready)
    }

    @Test
    fun `최근 확정 결과는 lr 키에서 읽는다`() {
        assertNull(FmkPayload.latestResultState(baseStore()))
        val state = FmkPayload.latestResultState(
            baseStore(
                mapOf(
                    "lrGpName" to "아부다비 그랑프리", "lrGpFlag" to "🇦🇪", "lrLabel" to "레이스",
                    "lr1Name" to "막스 베르스타펜", "lr1Time" to "1:26:07.469", "lr1Pos" to 1L,
                    "lr2Name" to "랜도 노리스", "lr2Time" to "+5.832", "lr2Pos" to 2L,
                )
            )
        )!!
        assertEquals("레이스 결과", state.badgeText)
        assertEquals("🇦🇪 아부다비 그랑프리", state.gpName)
        assertEquals(2, state.rows.size)
        assertFalse(state.isLive)
    }

    // ── 라이브 표시 정책 ──

    private fun liveJson(
        status: String,
        type: String,
        extra: String = "",
        raceId: String = "bahrain-2027",
    ) = """{"snapshot":{"status":"$status","raceId":"$raceId","raceName":"Bahrain Grand Prix",
        "sessionType":"$type","sessionName":"$type","currentLap":12,"totalLaps":57$extra,
        "topThree":[
          {"position":1,"code":"VER","displayName":"M. Verstappen","interval":null,"displayTime":"1:29.841","lapTime":"1:29.900","gapToLeader":"LEADER"},
          {"position":2,"code":"NOR","displayName":"L. Norris","interval":"+1.204","displayTime":null,"lapTime":"1:30.100","gapToLeader":"+1.204"},
          {"position":3,"code":"XXX","displayName":"New Driver","interval":"+3.0","displayTime":null,"lapTime":null}
        ]},"collector":{}}"""

    @Test
    fun `레이스는 interval 만 쓰고 없으면 줄표다`() {
        val snapshot = FmkLive.parse(liveJson("live", "Race"))!!
        assertTrue(snapshot.isRaceOrSprint)
        val state = FmkLive.displayState(snapshot, payload(), raceStart + 60_000)!!
        assertTrue(state.isLive)
        assertEquals(12, state.lapCurrent)
        // 선두는 interval 이 없다 — 랩타임이나 gapToLeader 로 채우지 않는다.
        assertEquals(listOf("—", "+1.204", "+3.0"), state.rows.map { it.time })
        assertEquals("막스 베르스타펜", state.rows[0].name)
        assertEquals(0xFF1E41FF.toInt(), state.rows[0].colorArgb)
        // 이름표에 없는 드라이버는 서버 이름과 기본 색.
        assertEquals("New Driver", state.rows[2].name)
        assertEquals(FMK_FALLBACK_RED, state.rows[2].colorArgb)
    }

    @Test
    fun `연습과 퀄리는 랩타임만 쓰고 gap 으로 채우지 않는다`() {
        val snapshot = FmkLive.parse(liveJson("live", "Practice 1"))!!
        assertFalse(snapshot.isRaceOrSprint)
        assertEquals("fp1", snapshot.sessionId)
        val state = FmkLive.displayState(snapshot, payload(), fp1Start + 60_000)!!
        assertEquals(listOf("1:29.841", "1:30.100", "—"), state.rows.map { it.time })
    }

    @Test
    fun `세션 종류를 일정의 세션 id 로 옮긴다`() {
        fun id(type: String) = FmkLive.parse(liveJson("live", type))!!.sessionId
        assertEquals("qualifying", id("Qualifying"))
        assertEquals("sprint_qualifying", id("Sprint Qualifying"))
        assertEquals("sprint_qualifying", id("Sprint Shootout"))
        assertEquals("sprint", id("Sprint"))
        assertEquals("race", id("Race"))
        assertEquals("fp3", id("Practice 3"))
    }

    @Test
    fun `퀄리파잉만 세그먼트 사이 ended 를 LIVE 로 본다`() {
        val p = payload()
        val quali = FmkLive.parse(liveJson("ended", "Qualifying"))!!
        assertTrue(FmkLive.isSessionActive(quali, p, qualiStart + 20 * 60_000))
        assertFalse(FmkLive.isSessionActive(quali, p, qualiStart + 61 * 60_000))
        val practice = FmkLive.parse(liveJson("ended", "Practice 1"))!!
        assertFalse(FmkLive.isSessionActive(practice, p, fp1Start + 20 * 60_000))
    }

    @Test
    fun `끝난 세션 결과는 다음 세션 30분 전까지, 마지막 세션은 1시간 보인다`() {
        val p = payload()
        val practice = FmkLive.parse(liveJson("ended", "Practice 1"))!!
        assertEquals(qualiStart - 30 * 60_000, FmkLive.resultVisibleUntil(practice, p))
        assertNotNull(FmkLive.displayState(practice, p, qualiStart - 31 * 60_000))
        assertNull(FmkLive.displayState(practice, p, qualiStart - 29 * 60_000))

        val ended = ms("2027-03-14T16:40:00Z")
        val race = FmkLive.parse(liveJson("ended", "Race", ""","endedAt":"2027-03-14T16:40:00.000Z""""))!!
        assertEquals(ended + 60 * 60_000, FmkLive.resultVisibleUntil(race, p))
        assertEquals("RESULT", FmkLive.displayState(race, p, ended + 59 * 60_000)!!.badge)
    }

    @Test
    fun `일정과 다른 그랑프리면 collector 의 기한을 따른다`() {
        val p = payload()
        val other = FmkLive.parse(
            liveJson("ended", "Race", ""","endedAt":"2027-03-07T16:00:00Z","visibleUntil":"2027-03-07T17:00:00Z"""", raceId = "other-2027")
        )!!
        assertNull(FmkLive.matchedScheduleRow(other, p))
        assertEquals(ms("2027-03-07T17:00:00Z"), FmkLive.resultVisibleUntil(other, p))
        // 기한 정보가 전혀 없으면 보여주지 않는다.
        val bare = FmkLive.parse(liveJson("ended", "Race", raceId = "other-2027"))!!
        assertNull(FmkLive.displayState(bare, p, raceStart))
    }

    @Test
    fun `쓸 수 없는 응답은 null 이다`() {
        assertNull(FmkLive.parse("<html>502</html>"))
        assertNull(FmkLive.parse("""{"snapshot":{"raceId":"x"}}"""))
        // 세션이 없는 대기 상태는 그릴 것이 없다.
        val idle = FmkLive.parse("""{"snapshot":{"status":"idle","topThree":[]}}""")!!
        assertNull(FmkLive.displayState(idle, payload(), fp1Start))
    }

    @Test
    fun `드라이버 코드는 행의 코드, 없으면 한글 이름으로 찾는다`() {
        val p = payload()
        assertEquals("VER", p.driverCode("아무개", "ver"))
        assertEquals("NOR", p.driverCode("랜도 노리스"))
        assertEquals("하파엘", p.driverCode("하파엘 카마라").take(3))
    }
}

package kr.formulamagazine.fmk

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class NowBarContentTest {
    private fun snapshot() = JSONObject("""{
        "status":"live", "sessionType":"Race", "sessionName":"Race",
        "currentLap":42, "totalLaps":53,
        "topThree":[
            {"code":"NOR","displayName":"Norris","interval":null,"gapToLeader":"LEADER"},
            {"code":"VER","displayName":"Verstappen","interval":"+1.2","gapToLeader":"+9.9"},
            {"code":"LEC","displayName":"Leclerc","interval":"+2.3"}
        ]
    }""")

    @Test fun usesLocalizedTopThreeAndIntervalsLikeIOS() {
        val data = NowBarContent.parse(snapshot(), JSONObject("""{"NOR":"랜도 노리스"}"""), "이탈리아 GP", "레이스")
        assertTrue(data.live)
        assertEquals("이탈리아 GP · 레이스 · 42/53 LAP", data.title)
        assertEquals("L42", data.chip)
        assertEquals("1 랜도 노리스  —\n2 Verstappen  +1.2\n3 Leclerc  +2.3", data.text)
        assertFalse(data.text.contains("9.9"))
    }

    @Test fun compactFormsPutLapFirstAndUseCodes() {
        val data = NowBarContent.parse(snapshot(), JSONObject(), "이탈리아 그랑프리", "레이스")
        // 잠금화면 알약은 "제목 / 칩" 두 줄 — 제목은 선두, 칩은 랩을 맡아 겹치지 않는다.
        assertEquals("이탈리아 GP · P1 NOR", data.compactTitle)
        assertEquals("NOR  ·  VER +1.2  ·  LEC +2.3", data.compactText)
        assertEquals("42/53", data.compactChip)
        assertEquals("NOR", data.leaderCode)
    }

    @Test fun compactChipFallsBackToLeaderThenLive() {
        val noLap = NowBarContent.parse(snapshot().put("totalLaps", 0), JSONObject(), "", "")
        assertEquals("P1 NOR", noLap.compactChip)
        val noDrivers = NowBarContent.parse(snapshot().put("topThree", org.json.JSONArray()),
            JSONObject(), "이탈리아 그랑프리", "레이스")
        assertEquals("이탈리아 GP · 42/53", noDrivers.compactTitle)
        val empty = NowBarContent.parse(JSONObject("""{"status":"live","sessionType":"Race"}"""), JSONObject(), "", "")
        assertEquals("LIVE", empty.compactChip)
        assertNull(empty.leaderCode)
    }

    @Test fun stopsForEndedRaceAndSprintQualifying() {
        assertFalse(NowBarContent.parse(snapshot().put("status", "ended"), JSONObject(), "", "").live)
        assertFalse(NowBarContent.parse(snapshot().put("sessionType", "Sprint Qualifying"), JSONObject(), "", "").live)
        assertTrue(NowBarContent.parse(snapshot().put("sessionType", "Sprint"), JSONObject(), "", "").live)
    }

    @Test fun missingDriversAndLapDoNotProduceNullTextOrFakeProgress() {
        val data = NowBarContent.parse(JSONObject("""{"status":"live","sessionType":"Race"}"""), JSONObject(), "", "")
        assertEquals("LIVE", data.chip)
        assertEquals(NowBarContent.WAITING, data.text)
        assertEquals(NowBarContent.WAITING, data.compactText)
        assertFalse(data.title.contains("LAP"))
    }

    @Test fun metricDesignFallsBackToProgressBelowAndroid17() {
        assertEquals(NowBarDesign.PROGRESS, NowBarDesign.METRIC.resolve(36))
        assertEquals(NowBarDesign.METRIC, NowBarDesign.AUTO.resolve(37))
        assertEquals(NowBarDesign.CLASSIC, NowBarDesign.CLASSIC.resolve(37))
        assertEquals(NowBarDesign.AUTO, NowBarDesign.from("nonsense"))
    }
}

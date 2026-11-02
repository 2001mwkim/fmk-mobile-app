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

    @Test fun stopsForEndedRaceAndSprintQualifying() {
        assertFalse(NowBarContent.parse(snapshot().put("status", "ended"), JSONObject(), "", "").live)
        assertFalse(NowBarContent.parse(snapshot().put("sessionType", "Sprint Qualifying"), JSONObject(), "", "").live)
        assertTrue(NowBarContent.parse(snapshot().put("sessionType", "Sprint"), JSONObject(), "", "").live)
    }

    @Test fun missingDriversAndLapDoNotProduceNullTextOrFakeProgress() {
        val data = NowBarContent.parse(JSONObject("""{"status":"live","sessionType":"Race"}"""), JSONObject(), "", "")
        assertEquals("LIVE", data.chip)
        assertEquals("순위 정보 기다리는 중…", data.text)
        assertFalse(data.title.contains("LAP"))
    }
}

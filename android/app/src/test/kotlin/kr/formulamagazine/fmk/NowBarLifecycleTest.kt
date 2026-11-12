package kr.formulamagazine.fmk

import kr.formulamagazine.fmk.NowBarLifecycle.Action
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class NowBarLifecycleTest {
    private val t0 = 1_800_000_000_000L
    private val minute = 60_000L

    private fun data(status: String = "live", lap: Int = 12, type: String = "Race",
                     part: Int? = null, track: String = "1", remaining: String? = null) =
        NowBarContent.parse(JSONObject().put("status", status).put("sessionType", type)
            .put("sessionName", type).put("currentLap", lap).put("totalLaps", 57)
            .put("trackStatus", track).put("qualifyingPart", part ?: JSONObject.NULL)
            .put("remainingTime", remaining ?: JSONObject.NULL)
            .put("classification", JSONArray().put(JSONObject().put("position", 1).put("code", "NOR"))),
            JSONObject(), "벨기에 그랑프리", null)

    @Test fun repostsOnlyWhenContentChanges() {
        val life = NowBarLifecycle(t0)
        assertEquals(Action.SHOW, life.onData(data(lap = 12), null, t0))
        assertEquals(Action.UNCHANGED, life.onData(data(lap = 12), null, t0 + 10_000))
        assertEquals(Action.SHOW, life.onData(data(lap = 13), null, t0 + 20_000))
        assertEquals(Action.SHOW, life.onData(data(lap = 13, track = "4"), null, t0 + 30_000))
    }

    @Test fun countdownIsNotRepostedForPollingJitter() {
        val life = NowBarLifecycle(t0)
        assertEquals(Action.SHOW, life.onData(data(type = "Qualifying", part = 1, remaining = "18:00"), null, t0))
        // 10초 뒤 남은 시간이 10초 줄었으면 끝나는 시각은 그대로다.
        assertEquals(Action.UNCHANGED,
            life.onData(data(type = "Qualifying", part = 1, remaining = "17:50"), null, t0 + 10_000))
        // 시계가 다시 맞춰졌으면(끝나는 시각이 움직임) 갱신한다.
        assertEquals(Action.SHOW,
            life.onData(data(type = "Qualifying", part = 1, remaining = "17:10"), null, t0 + 20_000))
    }

    @Test fun resultIsHeldForFiveMinutesThenRemoved() {
        val life = NowBarLifecycle(t0)
        life.onData(data(), null, t0)
        assertEquals(Action.SHOW, life.onData(data(status = "ended"), null, t0 + minute))
        assertEquals(Action.UNCHANGED, life.onData(data(status = "ended"), null, t0 + 5 * minute))
        assertEquals(Action.REMOVE, life.onData(data(status = "ended"), null, t0 + 6 * minute))
    }

    @Test fun collectorEndTimeWinsOverFirstSeenTime() {
        val life = NowBarLifecycle(t0)
        // collector 가 4분 전에 끝났다고 알려 주면 1분만 더 유지한다.
        assertEquals(Action.SHOW, life.onData(data(status = "ended"), t0 - 4 * minute, t0))
        assertEquals(Action.REMOVE, life.onData(data(status = "ended"), t0 - 4 * minute, t0 + minute))
    }

    @Test fun cancelledSessionIsRemovedAfterTwoConsecutiveInactivePolls() {
        val life = NowBarLifecycle(t0)
        life.onData(data(), null, t0)
        assertEquals(Action.UNCHANGED, life.onData(data(status = "inactive"), null, t0 + 10_000))
        assertEquals(Action.REMOVE, life.onData(data(status = "inactive"), null, t0 + 20_000))
        // 한 번 튄 inactive 는 무시된다.
        val flaky = NowBarLifecycle(t0)
        flaky.onData(data(), null, t0)
        flaky.onData(data(status = "inactive"), null, t0 + 10_000)
        flaky.onData(data(), null, t0 + 20_000)
        assertEquals(Action.UNCHANGED, flaky.onData(data(status = "inactive"), null, t0 + 30_000))
    }

    @Test fun qualifyingBreakIsKeptButNotForever() {
        val life = NowBarLifecycle(t0)
        assertEquals(Action.SHOW, life.onData(data("ended", type = "Qualifying", part = 1), null, t0))
        assertEquals(Action.UNCHANGED,
            life.onData(data("ended", type = "Qualifying", part = 1), null, t0 + 8 * minute))
        assertEquals(Action.REMOVE,
            life.onData(data("ended", type = "Qualifying", part = 1), null, t0 + 20 * minute))
    }

    @Test fun networkLossKeepsLastCardForTenMinutes() {
        val life = NowBarLifecycle(t0)
        life.onData(data(), null, t0)
        // 비행기 모드 3분: 카드 유지.
        assertTrue(life.onFailure(t0 + 3 * minute))
        assertTrue(life.onFailure(t0 + 10 * minute))
        assertFalse(life.onFailure(t0 + 10 * minute + 1))
        // 복구되면 기준 시각이 새로 잡힌다.
        life.onData(data(lap = 14), null, t0 + 4 * minute)
        assertTrue(life.onFailure(t0 + 13 * minute))
    }
}

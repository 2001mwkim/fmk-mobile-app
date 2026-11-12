package kr.formulamagazine.fmk

import kotlin.math.abs

/**
 * Now Bar 카드를 언제 유지하고 언제 내릴지 정한다(서비스에서 분리 — 단위 테스트 대상).
 *
 * 규칙(2026-11, 삼성 Now Bar 검증 TC 기준):
 * - 세션 종료: 결과 문구로 [RESULT_HOLD_MS] 동안 유지한 뒤 자동 제거.
 * - 세션 취소(inactive): 제거. 단 피드가 순간적으로 inactive 를 흘릴 수 있어 연속 2회 확인한다.
 *   레드 플래그 중단은 NowBarContent.parse 가 RUNNING 으로 돌려주므로 여기 오지 않는다.
 * - 퀄리파잉 단계 사이: 유지. 다음 단계가 [BREAK_LIMIT_MS] 안에 안 열리면 중단된 세션으로 보고 제거.
 * - 통신 실패: 마지막 정보를 그대로 둔다. [STALE_LIMIT_MS] 넘게 못 받으면 낡은 정보라 제거.
 */
internal class NowBarLifecycle(startedAt: Long) {
    companion object {
        const val RESULT_HOLD_MS = 5 * 60_000L
        const val BREAK_LIMIT_MS = 20 * 60_000L
        const val STALE_LIMIT_MS = 10 * 60_000L
        /** 카운트다운 끝 시각이 이보다 덜 움직였으면 같은 내용으로 본다(폴링 지터). */
        const val COUNTDOWN_DRIFT_MS = 3_000L
    }

    enum class Action { SHOW, UNCHANGED, REMOVE }

    private var lastSuccess = startedAt
    private var endedAt: Long? = null
    private var breakSince: Long? = null
    private var inactiveCount = 0
    private var lastShown: NowBarContent.LiveData? = null
    private var lastCountdownEnd: Long? = null

    /** 스냅샷을 못 받았을 때. false 면 카드를 내린다. */
    fun onFailure(now: Long): Boolean = now - lastSuccess <= STALE_LIMIT_MS

    /** [snapshotEndedAt] 은 collector 가 내려준 종료 시각(없으면 처음 본 시각을 쓴다). */
    fun onData(data: NowBarContent.LiveData, snapshotEndedAt: Long?, now: Long): Action {
        lastSuccess = now
        when (data.phase) {
            NowBarContent.Phase.INACTIVE -> {
                inactiveCount += 1
                return if (inactiveCount >= 2) Action.REMOVE else Action.UNCHANGED
            }
            NowBarContent.Phase.ENDED -> {
                val ended = endedAt ?: (snapshotEndedAt?.takeIf { it <= now } ?: now).also { endedAt = it }
                if (now - ended >= RESULT_HOLD_MS) return Action.REMOVE
            }
            NowBarContent.Phase.BREAK -> {
                val since = breakSince ?: now.also { breakSince = it }
                if (now - since >= BREAK_LIMIT_MS) return Action.REMOVE
            }
            NowBarContent.Phase.RUNNING -> Unit
        }
        inactiveCount = 0
        if (data.phase != NowBarContent.Phase.ENDED) endedAt = null
        if (data.phase != NowBarContent.Phase.BREAK) breakSince = null

        // 내용이 같으면 다시 게시하지 않는다. 남은 시간은 매 폴링마다 달라지므로
        // 값이 아니라 "카운트다운이 끝나는 시각"이 움직였는지로 비교한다.
        val countdownEnd = if (data.countdownUsable) now + (data.remainingMs ?: 0) else null
        val comparable = data.copy(remainingMs = if (data.countdownUsable) null else data.remainingMs)
        val previousEnd = lastCountdownEnd
        val sameCountdown = (countdownEnd == null && previousEnd == null) ||
            (countdownEnd != null && previousEnd != null &&
                abs(countdownEnd - previousEnd) < COUNTDOWN_DRIFT_MS)
        if (comparable == lastShown && sameCountdown) return Action.UNCHANGED
        lastShown = comparable
        lastCountdownEnd = countdownEnd
        return Action.SHOW
    }
}

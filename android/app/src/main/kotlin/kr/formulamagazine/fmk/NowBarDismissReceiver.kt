package kr.formulamagazine.fmk

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Explicit dismissal disables tracking, including while Flutter is not running. */
class NowBarDismissReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // apply() 가 아니라 commit(). 앱을 최근 앱에서 밀어 닫은 상태면 서비스가 멈추는
        // 즉시 시스템이 프로세스를 죽여서, 비동기 저장이 디스크에 닿기 전에 사라진 적이
        // 있다(2026-11 실기기 — "표시 중지" 를 눌렀는데 설정이 켜진 채 남음).
        context.getSharedPreferences("now_bar", Context.MODE_PRIVATE).edit()
            .putBoolean("enabled", false).putBoolean("active", false).commit()
        LiveActivityService.stop(context)
    }
}

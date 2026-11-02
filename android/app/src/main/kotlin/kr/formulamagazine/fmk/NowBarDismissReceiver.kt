package kr.formulamagazine.fmk

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Explicit dismissal disables tracking, including while Flutter is not running. */
class NowBarDismissReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        context.getSharedPreferences("now_bar", Context.MODE_PRIVATE).edit()
            .putBoolean("enabled", false).apply()
        LiveActivityService.stop(context)
    }
}

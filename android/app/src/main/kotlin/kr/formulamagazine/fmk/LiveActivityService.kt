package kr.formulamagazine.fmk

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit

/** Samsung Android 16+ Live Updates, explicitly enabled by the user. */
class LiveActivityService : Service() {
    companion object {
        private const val CHANNEL_ID = "fmk_live_activity"
        private const val NOTIFICATION_ID = 424242
        private const val ACCENT = 0xFFE10600.toInt()
        var demoRunning = false
            private set
        private var running = false

        fun status(context: Context): Map<String, Boolean> {
            val manager = context.getSystemService(NotificationManager::class.java)
            val prefs = context.getSharedPreferences("now_bar", Context.MODE_PRIVATE)
            val supported = Build.VERSION.SDK_INT >= 36 && Build.MANUFACTURER.equals("samsung", true)
            val notifications = androidx.core.app.NotificationManagerCompat.from(context).areNotificationsEnabled() &&
                (Build.VERSION.SDK_INT < 26 ||
                (manager.getNotificationChannel(CHANNEL_ID)?.importance ?: NotificationManager.IMPORTANCE_DEFAULT) > 0)
            val allowed = Build.VERSION.SDK_INT >= 36 && supported && notifications && manager.canPostPromotedNotifications()
            return mapOf("supported" to supported, "notifications" to notifications,
                "allowed" to allowed, "enabled" to prefs.getBoolean("enabled", false),
                "blocked" to prefs.getBoolean("blocked", false))
        }

        private fun canStart(context: Context): Boolean {
            val state = status(context)
            return state["allowed"] == true && state["enabled"] == true && state["blocked"] != true
        }

        fun start(context: Context, liveJsonUrl: String): Boolean {
            if (Build.VERSION.SDK_INT < 36 || !canStart(context)) return false
            if (running) return true
            context.startForegroundService(Intent(context, LiveActivityService::class.java)
                .putExtra("liveJsonUrl", liveJsonUrl))
            return true
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, LiveActivityService::class.java))
        }

        fun startDemo(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < 36 || !canStart(context) || running) return false
            context.startForegroundService(Intent(context, LiveActivityService::class.java)
                .putExtra("demo", true))
            return true
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var executor: ScheduledExecutorService? = null
    private var destroyed = false
    private var lastSuccess = System.currentTimeMillis()
    private var localizedRace = ""
    private var localizedSession = ""
    private var names = JSONObject()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (Build.VERSION.SDK_INT < 36 || intent == null || !canStart(this)) {
            stopCleanly()
            return START_NOT_STICKY
        }
        if (running) return START_NOT_STICKY
        running = true
        demoRunning = intent.getBooleanExtra("demo", false)
        val prefs = getSharedPreferences("now_bar", MODE_PRIVATE)
        localizedRace = prefs.getString("raceName", "").orEmpty()
        localizedSession = prefs.getString("sessionName", "").orEmpty()
        names = runCatching { JSONObject(prefs.getString("driverNames", "{}") ?: "{}") }.getOrDefault(JSONObject())
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL_ID, "Now Bar 경기 정보",
            NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "레이스·스프린트 실시간 상위 3명과 랩 수"
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
        })
        val initial = if (demoRunning) notification(
            "벨기에 그랑프리 · 레이스 · 42/66 LAP",
            "1 랜도 노리스  —\n2 막스 베르스타펜  +1.234\n3 샤를 르클레르  +2.567", "L42")
        else notification("$localizedRace · $localizedSession", "순위 정보 기다리는 중…", "LIVE")
        startForeground(NOTIFICATION_ID, initial, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        // OEM eligibility is not a guarantee. Remove unpromoted notifications instead of
        // retaining an ordinary notification fallback. A brief initial card is OS-managed.
        handler.postDelayed({ verifyPromotion() }, 2000)
        if (demoRunning) {
            handler.postDelayed({ stopCleanly() }, 120_000)
        } else {
            val url = intent.getStringExtra("liveJsonUrl")
            if (url.isNullOrBlank()) stopCleanly()
            else {
                executor = Executors.newSingleThreadScheduledExecutor().also {
                    it.scheduleWithFixedDelay({ poll(url) }, 0, 20, TimeUnit.SECONDS)
                }
            }
        }
        return START_NOT_STICKY
    }

    private fun verifyPromotion() {
        if (destroyed) return
        val posted = getSystemService(NotificationManager::class.java).activeNotifications
            .firstOrNull { it.id == NOTIFICATION_ID }?.notification
        if (posted == null || posted.flags and Notification.FLAG_PROMOTED_ONGOING == 0) {
            getSharedPreferences("now_bar", MODE_PRIVATE).edit().putBoolean("blocked", true).apply()
            stopCleanly()
        }
    }

    private fun notification(title: String, text: String, chip: String): Notification {
        if (Build.VERSION.SDK_INT < 36) {
            throw IllegalStateException("Now Bar requires Android 16")
        }
        val styled = SpannableString(text)
        if (text.startsWith("1 ")) styled.setSpan(ForegroundColorSpan(ACCENT), 0, 1,
            Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            data = Uri.parse("fmkwidget://live")
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val dismiss = PendingIntent.getBroadcast(this, 1, Intent(this, NowBarDismissReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(text.replace('\n', ' '))
            .setStyle(Notification.BigTextStyle().bigText(styled))
            .setSubText("LIVE")
            .setShortCriticalText(chip)
            .setColor(ACCENT)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setContentIntent(open)
            .setDeleteIntent(dismiss)
            .addAction(Notification.Action.Builder(null, "표시 중지", dismiss).build())
            .addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
            .build()
    }

    private fun poll(url: String) {
        if (!canStart(this) || System.currentTimeMillis() - lastSuccess > 180_000) {
            handler.post { stopCleanly() }
            return
        }
        val data = runCatching { fetch(url) }.getOrNull() ?: return
        lastSuccess = System.currentTimeMillis()
        handler.post {
            if (destroyed) return@post
            if (!data.live || !canStart(this)) {
                stopCleanly()
                return@post
            }
            try {
                getSystemService(NotificationManager::class.java)
                    .notify(NOTIFICATION_ID, notification(data.title, data.text, data.chip))
            } catch (_: SecurityException) {
                stopCleanly()
                return@post
            }
            handler.postDelayed({ verifyPromotion() }, 1000)
        }
    }

    private fun fetch(url: String): NowBarContent.LiveData? {
        val connection = (URL(url).openConnection() as HttpURLConnection).apply {
            connectTimeout = 8000
            readTimeout = 8000
        }
        try {
            if (connection.responseCode != 200) return null
            val snapshot = JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
                .optJSONObject("snapshot") ?: return null
            return NowBarContent.parse(snapshot, names, localizedRace, localizedSession)
        } finally {
            connection.disconnect()
        }
    }

    private fun stopCleanly() {
        destroyed = true
        running = false
        demoRunning = false
        handler.removeCallbacksAndMessages(null)
        executor?.shutdownNow()
        executor = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onTimeout(startId: Int, fgsType: Int) = stopCleanly()

    override fun onDestroy() {
        stopCleanly()
        super.onDestroy()
    }

}

package kr.formulamagazine.fmk

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit

/**
 * Samsung Now Bar(Android 16+ Live Updates) 카드. 사용자가 설정에서 켠 경우에만 돈다.
 *
 * 앱(Flutter)이 꺼져도 이 서비스가 live.json 을 직접 폴링해 카드를 갱신한다.
 * 유지·종료 규칙은 [NowBarLifecycle], 문구는 [NowBarContent], 모양은 [NowBarStyles].
 */
class LiveActivityService : Service() {
    companion object {
        private const val CHANNEL_ID = "fmk_live_activity"
        private const val NOTIFICATION_ID = 424242
        private const val ACCENT = 0xFFE10600.toInt()
        // 앱의 레이스 중 폴링 주기와 같다. Cloudflare 경유라 Vercel 요청 수와 무관하고,
        // 세션이 진행 중이고 사용자가 Now Bar 를 켠 기기에서만 돈다(시간당 360건).
        private const val POLL_SECONDS = 10L
        // 카드 탭 → 라이브 탭. MainActivity 가 이 extra 를 보고 Flutter 에 직접 알린다.
        // home_widget 의 위젯 클릭 스트림에 얹었더니(LAUNCH 액션) 런처로 켠 앱에선
        // 신호가 Flutter 까지 오지 않는 경우가 있었다(2026-11 실기기 재현).
        const val EXTRA_OPEN_LIVE = "kr.formulamagazine.fmk.OPEN_LIVE"
        // 기본(1.0)보다 한 단계 이상 키우면 잠금화면 알약에서 제목이 잘리기 시작한다.
        private const val LARGE_FONT_SCALE = 1.15f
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
            // 시스템이 서비스를 되살릴 때(최근 앱에서 밀어 종료 등)는 인텐트 없이 오므로 저장해 둔다.
            context.getSharedPreferences("now_bar", Context.MODE_PRIVATE).edit()
                .putString("liveJsonUrl", liveJsonUrl).putBoolean("active", true).apply()
            context.startForegroundService(Intent(context, LiveActivityService::class.java))
            return true
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, LiveActivityService::class.java))
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var executor: ScheduledExecutorService? = null
    private var destroyed = false
    private var lifecycle = NowBarLifecycle(System.currentTimeMillis())
    private var localizedRace = ""
    private var myDriver: String? = null
    private var names = JSONObject()
    private var teamColors = JSONObject()
    private var design = NowBarDesign.AUTO

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val prefs = getSharedPreferences("now_bar", MODE_PRIVATE)
        val url = prefs.getString("liveJsonUrl", null)
        if (Build.VERSION.SDK_INT < 36 || !prefs.getBoolean("active", false) ||
            url.isNullOrBlank() || !canStart(this)) {
            stopCleanly()
            return START_NOT_STICKY
        }
        if (running) return START_STICKY
        running = true
        lifecycle = NowBarLifecycle(System.currentTimeMillis())
        localizedRace = prefs.getString("raceName", "").orEmpty()
        myDriver = prefs.getString("myDriver", null)
        names = runCatching { JSONObject(prefs.getString("driverNames", "{}") ?: "{}") }.getOrDefault(JSONObject())
        teamColors = runCatching { JSONObject(prefs.getString("driverColors", "{}") ?: "{}") }.getOrDefault(JSONObject())
        design = NowBarDesign.from(prefs.getString("design", null))
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL_ID, "Now Bar 경기 정보",
            NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "세션 진행 상황(랩·남은 시간·선두·깃발)"
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
        })
        try {
            startForeground(NOTIFICATION_ID, placeholder(), ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } catch (_: Exception) {
            // 백그라운드에서 되살아났는데 시스템이 포그라운드 승격을 막은 경우 등.
            stopCleanly()
            return START_NOT_STICKY
        }
        // OEM eligibility is not a guarantee. Remove unpromoted notifications instead of
        // retaining an ordinary notification fallback. A brief initial card is OS-managed.
        handler.postDelayed({ verifyPromotion() }, 2000)
        executor = Executors.newSingleThreadScheduledExecutor().also {
            it.scheduleWithFixedDelay({ poll(url) }, 0, POLL_SECONDS, TimeUnit.SECONDS)
        }
        // 프로세스가 죽어도 진행 중이던 카드를 이어 가도록 되살아난다(prefs 의 active·url 로 복원).
        return START_STICKY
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

    private fun baseBuilder(): Notification.Builder {
        // 인텐트에 data URI 를 붙이지 않는다. Flutter 가 data 가 있는 인텐트를 딥링크로
        // 받아 새 라우트(홈 화면)를 한 겹 더 쌓아서, 라이브 탭으로 바꾼 직후 홈으로
        // 덮였다. CLEAR_TOP 도 뺀다 — 실행 중인 화면을 그대로 두고 onNewIntent 만 받는다.
        val open = PendingIntent.getActivity(this, 2, Intent(this, MainActivity::class.java).apply {
            putExtra(EXTRA_OPEN_LIVE, true)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val dismiss = PendingIntent.getBroadcast(this, 1, Intent(this, NowBarDismissReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(ACCENT)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setContentIntent(open)
            .setDeleteIntent(dismiss)
            .addAction(Notification.Action.Builder(null, "라이브 센터", open).build())
            .addAction(Notification.Action.Builder(null, "표시 중지", dismiss).build())
            .addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
    }

    /** 첫 스냅샷을 받기 전(보통 1초 이내) 잠깐 보이는 카드. */
    private fun placeholder(): Notification = baseBuilder()
        .setContentTitle(NowBarContent.shortGp(localizedRace).ifBlank { "F1 라이브" })
        .setContentText(NowBarContent.WAITING)
        .setShortCriticalText("LIVE")
        .build()

    private fun notification(content: NowBarContent.LiveData): Notification {
        val builder = baseBuilder()
        NowBarStyles.apply(this, builder, content, design, teamColors)
        return builder.build()
    }

    private fun poll(url: String) {
        if (!canStart(this)) {
            handler.post { stopCleanly() }
            return
        }
        val snapshot = runCatching { fetch(url) }.getOrNull()
        handler.post { onSnapshot(snapshot) }
    }

    private fun onSnapshot(snapshot: JSONObject?) {
        if (destroyed) return
        val now = System.currentTimeMillis()
        if (snapshot == null) {
            // 통신이 끊겨도 마지막 정보를 그대로 둔다(빈 카드·오류 문구 금지).
            if (!lifecycle.onFailure(now)) stopCleanly()
            return
        }
        // 글자 크기를 키운 기기는 짧은 제목을 쓴다(매 폴링마다 읽어 설정 변경을 따라간다).
        val largeFont = hasLargeText()
        val data = NowBarContent.parse(snapshot, names, localizedRace, myDriver, largeFont)
        val endedAt = runCatching { Instant.parse(snapshot.optString("endedAt")).toEpochMilli() }.getOrNull()
        when (lifecycle.onData(data, endedAt, now)) {
            NowBarLifecycle.Action.REMOVE -> stopCleanly()
            NowBarLifecycle.Action.UNCHANGED -> Unit
            NowBarLifecycle.Action.SHOW -> {
                try {
                    getSystemService(NotificationManager::class.java)
                        .notify(NOTIFICATION_ID, notification(data))
                } catch (_: SecurityException) {
                    stopCleanly()
                    return
                }
                handler.postDelayed({ verifyPromotion() }, 1000)
            }
        }
    }

    /**
     * 글자가 기본보다 눈에 띄게 크거나 굵은가. 글자 크기 설정만 보면 안 된다 — 삼성 쉬운 사용
     * 모드는 fontScale 은 1.08 로 두고 화면 배율(480→540dpi)과 굵은 글꼴로 키워서, 잠금화면
     * 알약 제목이 "상파울루 GP ·…" 로 잘렸다(2026-11 실기기). 화면 크게 보기·굵은 글꼴도 같다.
     */
    private fun hasLargeText(): Boolean {
        val config = resources.configuration
        val zoom = config.densityDpi.toFloat() / android.util.DisplayMetrics.DENSITY_DEVICE_STABLE
        val bold = Build.VERSION.SDK_INT >= 31 && config.fontWeightAdjustment > 0
        return config.fontScale * zoom > LARGE_FONT_SCALE || bold
    }

    private fun fetch(url: String): JSONObject? {
        val connection = (URL(url).openConnection() as HttpURLConnection).apply {
            connectTimeout = 8000
            readTimeout = 8000
        }
        try {
            if (connection.responseCode != 200) return null
            return JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
                .optJSONObject("snapshot")
        } finally {
            connection.disconnect()
        }
    }

    private fun stopCleanly() {
        destroyed = true
        running = false
        // 스스로 끝낸 카드는 시스템이 되살리지 않게 한다(세션 종료·취소·사용자 끄기).
        getSharedPreferences("now_bar", MODE_PRIVATE).edit().putBoolean("active", false).apply()
        handler.removeCallbacksAndMessages(null)
        executor?.shutdownNow()
        executor = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onTimeout(startId: Int, fgsType: Int) = stopCleanly()

    override fun onDestroy() {
        // 시스템이 프로세스를 죽일 때는 onDestroy 가 불리지 않는다. 여기로 오는 건
        // stopService·stopSelf 같은 의도된 종료뿐이라 active 를 내려도 된다.
        stopCleanly()
        super.onDestroy()
    }
}

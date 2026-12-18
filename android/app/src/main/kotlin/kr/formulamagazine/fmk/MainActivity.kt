package kr.formulamagazine.fmk

import android.content.pm.ActivityInfo
import android.os.Bundle
import android.os.Build
import android.content.Intent
import android.provider.Settings
import org.json.JSONObject
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    // 폰은 매니페스트에서 portrait 고정(웹 UI 이식 디자인). 태블릿(sw≥600dp)만
    // 전방향 허용. screenOrientation 은 매니페스트 리소스로 설정별 분기가 안 되므로
    // (릴리스 lint: ManifestResource) 런타임에서 처리한다. smallestScreenWidthDp 는
    // 기기 고정값이라 onCreate 1회 판정으로 충분하다.
    private var liveActivityChannel: MethodChannel? = null
    // Now Bar 카드 탭으로 앱이 새로 켜진 경우. Flutter 가 준비되면 한 번 가져간다.
    private var pendingOpenLive = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 시스템이 액티비티를 복원할 때(savedInstanceState != null)는 옛 인텐트가
        // 다시 오므로 탭으로 치지 않는다.
        if (savedInstanceState == null &&
            intent?.getBooleanExtra(LiveActivityService.EXTRA_OPEN_LIVE, false) == true) {
            pendingOpenLive = true
        }
        if (resources.configuration.smallestScreenWidthDp >= 600) {
            requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_FULL_USER
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra(LiveActivityService.EXTRA_OPEN_LIVE, false)) {
            val channel = liveActivityChannel
            if (channel != null) channel.invokeMethod("openLive", null) else pendingOpenLive = true
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Wear OS 워치 동기화 채널(iOS 의 FmkWatchSync.swift 와 같은 이름).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fmk/watch")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sync" -> {
                        FmkWearSync.sync(applicationContext)
                        result.success(null)
                    }
                    "hasWatch" -> FmkWearSync.hasWatch(applicationContext) { result.success(it) }
                    else -> result.notImplemented()
                }
            }

        // 라이브 액티비티(Now Bar) 제어 채널. Dart(LiveActivityBridge)가
        // 라이브 세션 시작/종료에 맞춰 포그라운드 서비스를 켜고 끈다.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LIVE_ACTIVITY_CHANNEL)
            .also { liveActivityChannel = it }
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeOpenLive" -> {
                        result.success(pendingOpenLive)
                        pendingOpenLive = false
                    }
                    "start" -> {
                        val url = call.argument<String>("liveJsonUrl")
                        if (url.isNullOrBlank()) {
                            result.error("no_url", "liveJsonUrl required", null)
                        } else {
                            val prefs = getSharedPreferences("now_bar", MODE_PRIVATE)
                            prefs.edit()
                                .putString("driverNames", JSONObject(call.argument<Map<String, String>>("driverNames") ?: emptyMap<String, String>()).toString())
                                .putString("driverColors", JSONObject(call.argument<Map<String, Any>>("driverColors") ?: emptyMap<String, Any>()).toString())
                                .putString("raceName", call.argument<String>("raceName"))
                                // MY DRIVER(TLA). 고르지 않았으면 키를 지워 카드에서도 뺀다.
                                .putString("myDriver", call.argument<String>("myDriver"))
                                .apply()
                            try {
                                result.success(LiveActivityService.start(applicationContext, url))
                            } catch (e: Exception) {
                                result.error("start_failed", e.message, null)
                            }
                        }
                    }
                    "status" -> result.success(LiveActivityService.status(this))
                    // 시안 선택(디버그). 카드를 새로 띄울 때 적용된다.
                    "getDesign" -> result.success(NowBarDesign.from(
                        getSharedPreferences("now_bar", MODE_PRIVATE).getString("design", null)).key)
                    "setDesign" -> {
                        getSharedPreferences("now_bar", MODE_PRIVATE).edit()
                            .putString("design", NowBarDesign.from(call.argument<String>("design")).key).apply()
                        result.success(null)
                    }
                    "setEnabled" -> {
                        getSharedPreferences("now_bar", MODE_PRIVATE).edit()
                            .putBoolean("enabled", call.argument<Boolean>("enabled") == true)
                            .putBoolean("blocked", false).apply()
                        LiveActivityService.stop(this)
                        result.success(null)
                    }
                    "openSettings" -> {
                        if (Build.VERSION.SDK_INT < 36) {
                            result.error("unsupported", "Now Bar requires Android 16", null)
                            return@setMethodCallHandler
                        }
                        val status = LiveActivityService.status(this)
                        val intent = Intent(if (status["notifications"] == true)
                            "android.settings.MANAGE_APP_PROMOTED_NOTIFICATIONS"
                            else Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        try {
                            startActivity(intent)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("settings_unavailable", e.message, null)
                        }
                    }
                    "stop" -> {
                        LiveActivityService.stop(applicationContext)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    companion object {
        private const val LIVE_ACTIVITY_CHANNEL = "fmk/live_activity"
    }
}

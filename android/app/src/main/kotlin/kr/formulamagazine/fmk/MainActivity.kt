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
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (resources.configuration.smallestScreenWidthDp >= 600) {
            requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_FULL_USER
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 라이브 액티비티(Now Bar) 제어 채널. Dart(LiveActivityBridge)가
        // 라이브 세션 시작/종료에 맞춰 포그라운드 서비스를 켜고 끈다.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LIVE_ACTIVITY_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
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
                                .putString("sessionName", call.argument<String>("sessionName"))
                                .apply()
                            try {
                                result.success(LiveActivityService.start(applicationContext, url))
                            } catch (e: Exception) {
                                result.error("start_failed", e.message, null)
                            }
                        }
                    }
                    "status" -> result.success(LiveActivityService.status(this))
                    // 시안 선택(디버그). 다음 알림 게시부터 적용되므로 데모는 다시 시작해야 반영된다.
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
                    "stopLive" -> {
                        if (!LiveActivityService.demoRunning) LiveActivityService.stop(this)
                        result.success(null)
                    }
                    "stop" -> {
                        LiveActivityService.stop(applicationContext)
                        result.success(true)
                    }
                    "startDemo" -> {
                        // 데모도 실제 세션과 같은 팀 컬러 배지·진행 바 색을 쓰도록 저장한다.
                        call.argument<Map<String, Any>>("driverColors")?.let {
                            getSharedPreferences("now_bar", MODE_PRIVATE).edit()
                                .putString("driverColors", JSONObject(it).toString()).apply()
                        }
                        try {
                            result.success(LiveActivityService.startDemo(applicationContext))
                        } catch (e: Exception) {
                            result.error("demo_failed", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    companion object {
        private const val LIVE_ACTIVITY_CHANNEL = "fmk/live_activity"
    }
}

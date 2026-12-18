package kr.formulamagazine.fmk

import android.content.Context
import com.google.android.gms.wearable.CapabilityClient
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import es.antonborri.home_widget.HomeWidgetPlugin

/**
 * 폰 → Wear OS 워치 데이터 동기화(2026-12). iOS 의 Runner/FmkWatchSync.swift 와 같은 역할.
 *
 * 워치 앱(저장소 `wearos/`)은 일정·순위·MY PICKS 를 스스로 만들지 못한다 — 원본이
 * Dart 쪽에 있어서다. 그래서 브리지(fmk_home_widget_bridge.dart)가 위젯용
 * SharedPreferences 저장을 마친 뒤 MethodChannel `fmk/watch` 의 `sync` 를 부르면,
 * 여기서 그 저장소 전체를 Wearable Data Layer 의 DataItem 하나로 올린다. 워치는
 * 같은 키로 받아 저장하므로 키 이름은 브리지 한 곳에서만 정해진다.
 *
 * DataItem 을 쓰는 이유: 워치가 꺼져 있거나 멀리 있어도 다시 연결될 때 최신 1건이
 * 전달되고, 내용이 같으면 전송 자체가 일어나지 않는다(메시지는 둘 다 안 된다).
 * 폰과 워치 앱은 패키지명과 서명 키가 같아야 서로의 DataItem 을 본다.
 */
object FmkWearSync {
    /** 워치 앱 `wearos/app/src/main/res/values/wear.xml` 의 capability 와 같은 값. */
    private const val CAPABILITY = "fmk_wear_app"

    /** 워치 앱 `FmkWearData.PATH` 와 같은 값. */
    private const val PATH = "/fmk/payload"

    /**
     * 비아 포뮬러 워치 앱이 깔린 워치가 (지금 연결돼 있지 않더라도) 있는지.
     * Play 서비스가 없거나 Wear 앱이 없는 기기에서는 실패 → false.
     */
    fun hasWatch(context: Context, callback: (Boolean) -> Unit) {
        try {
            Wearable.getCapabilityClient(context)
                .getCapability(CAPABILITY, CapabilityClient.FILTER_ALL)
                .addOnSuccessListener { callback(it.nodes.isNotEmpty()) }
                .addOnFailureListener { callback(false) }
        } catch (_: Exception) {
            callback(false)
        }
    }

    fun sync(context: Context) {
        try {
            val request = PutDataMapRequest.create(PATH)
            val map = request.dataMap
            for ((key, value) in HomeWidgetPlugin.getData(context).all) {
                when (value) {
                    is String -> map.putString(key, value)
                    // 정수는 전부 Long 으로 보낸다 — epoch 밀리초(Long)와 색·순위(Int)가
                    // 섞여 있어 워치가 타입을 가려 읽지 않아도 되게.
                    is Int -> map.putLong(key, value.toLong())
                    is Long -> map.putLong(key, value)
                    is Boolean -> map.putLong(key, if (value) 1L else 0L)
                    else -> Unit
                }
            }
            if (map.isEmpty) return
            // 워치를 켰을 때 바로 보이도록 지연 없이 보낸다(하루 몇 번뿐이라 배터리 영향 없음).
            Wearable.getDataClient(context)
                .putDataItem(request.asPutDataRequest().setUrgent())
                .addOnFailureListener { /* 워치 없음·Play 서비스 없음 — 조용히 넘어간다 */ }
        } catch (_: Exception) {
            // 위젯 갱신 경로에서 불리므로 절대 던지지 않는다.
        }
    }
}

package kr.formulamagazine.fmk.wear

import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMap
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * 폰이 올린 위젯 데이터(DataItem 하나)를 워치 SharedPreferences 에 같은 키로 옮겨 둔다.
 * 애플워치의 `FmkWatchSessionBridge.swift` 와 같은 역할 — 그 뒤로는 앱 화면·타일·
 * 컴플리케이션이 모두 [FmkPayload] 로 같은 저장소를 읽는다.
 */
object FmkWearData {
    /** 폰 쪽 `android/.../FmkWearSync.kt` 의 PATH 와 같은 값. */
    const val PATH = "/fmk/payload"

    private const val PREFS = "fmk_payload"
    private const val LIVE_PREFS = "fmk_live"
    private const val KEY_PREFERRED_ENDPOINT = "preferredEndpoint"

    private val _revision = MutableStateFlow(0L)

    /** 새 데이터가 저장될 때마다 바뀐다 — 화면이 이 값을 보고 다시 읽는다. */
    val revision: StateFlow<Long> = _revision

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun store(context: Context): FmkStore {
        val all = prefs(context).all
        return FmkMapStore(all)
    }

    /** 지금 시점의 일정으로 맞춘 페이로드. */
    fun payload(context: Context, nowMs: Long = System.currentTimeMillis()): FmkPayload =
        FmkPayload.load(store(context)).scheduleAt(nowMs)

    /** 마지막으로 성공한 live.json 주소(프로세스가 수시로 죽으므로 디스크에 둔다). */
    fun preferredEndpoint(context: Context): String? =
        context.applicationContext.getSharedPreferences(LIVE_PREFS, Context.MODE_PRIVATE)
            .getString(KEY_PREFERRED_ENDPOINT, null)

    fun rememberEndpoint(context: Context, endpoint: String) {
        context.applicationContext.getSharedPreferences(LIVE_PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY_PREFERRED_ENDPOINT, endpoint).apply()
    }

    /** 세션 창 안이면 live.json 을 받아 표시 상태로 바꾼다(막히는 호출). 창 밖이면 요청하지 않는다. */
    fun fetchLiveState(context: Context, payload: FmkPayload, nowMs: Long): FmkLiveState? {
        if (!payload.inLiveWindow(nowMs)) return null
        val (snapshot, endpoint) = FmkLive.fetch(payload.liveJsonUrl, preferredEndpoint(context)) ?: return null
        rememberEndpoint(context, endpoint)
        return FmkLive.displayState(snapshot, payload, nowMs)
    }

    /** 받은 DataMap 으로 저장소를 통째로 바꾼다(폰에서 지워진 키가 남지 않게). */
    fun save(context: Context, map: DataMap) {
        val editor = prefs(context).edit().clear()
        for (key in map.keySet()) {
            when (val value = map.get<Any>(key)) {
                is String -> editor.putString(key, value)
                is Long -> editor.putLong(key, value)
                is Int -> editor.putLong(key, value.toLong())
                else -> Unit
            }
        }
        // 바로 이어서 타일·컴플리케이션이 읽으므로 동기 저장.
        editor.commit()
        _revision.value = System.currentTimeMillis()
        refreshSurfaces(context)
    }

    /** 타일과 컴플리케이션을 다시 그리게 한다. */
    fun refreshSurfaces(context: Context) {
        val app = context.applicationContext
        try {
            TileService.getUpdater(app).requestUpdate(FmkScheduleTileService::class.java)
            TileService.getUpdater(app).requestUpdate(FmkStandingsTileService::class.java)
        } catch (_: Exception) {
            // 타일이 추가돼 있지 않으면 할 일이 없다.
        }
        for (service in listOf(
            FmkScheduleComplicationService::class.java,
            FmkStandingsComplicationService::class.java,
            FmkMyDriverComplicationService::class.java,
        )) {
            try {
                ComplicationDataSourceUpdateRequester.create(app, ComponentName(app, service)).requestUpdateAll()
            } catch (_: Exception) {
            }
        }
    }

    /**
     * 이미 올라와 있는 최신 DataItem 을 직접 읽어 온다. 리스너는 "바뀔 때"만 불리므로,
     * 워치 앱을 나중에 설치했거나 저장소가 지워졌을 때를 위해 앱을 열 때 한 번 부른다.
     */
    fun pull(context: Context) {
        val app = context.applicationContext
        try {
            Wearable.getDataClient(app).dataItems
                .addOnSuccessListener { items ->
                    try {
                        for (item in items) {
                            if (item.uri.path == PATH) save(app, DataMapItem.fromDataItem(item).dataMap)
                        }
                    } finally {
                        items.release()
                    }
                }
                .addOnFailureListener { }
        } catch (_: Exception) {
        }
    }
}

/** 폰이 데이터를 바꾸면 깨어나 저장한다(앱이 꺼져 있어도 타일·컴플리케이션이 갱신된다). */
class FmkWearListenerService : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        for (event in events) {
            if (event.type == DataEvent.TYPE_CHANGED && event.dataItem.uri.path == FmkWearData.PATH) {
                FmkWearData.save(this, DataMapItem.fromDataItem(event.dataItem).dataMap)
            }
        }
    }
}

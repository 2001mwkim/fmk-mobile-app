package kr.formulamagazine.fmk.wear

import android.app.Service
import android.content.Context
import android.content.ContextWrapper
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.wear.watchface.complications.data.ComplicationText
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.time.Instant

/**
 * 컴플리케이션이 기기에서 실제로 만들어 내는 글자를 확인한다(워치·에뮬레이터에서 실행:
 * `gradlew connectedDebugAndroidTest`). 워치 페이스에 올려 눈으로 보는 것을 대신하지는
 * 못하지만, 데이터 조립이 기기 런타임에서 터지지 않고 짧은 자리에 맞는 글자를 내는지는 잡는다.
 */
@RunWith(AndroidJUnit4::class)
class FmkWearComplicationsTest {
    private val context: Context = InstrumentationRegistry.getInstrumentation().targetContext
    private val prefs = context.getSharedPreferences("fmk_payload", Context.MODE_PRIVATE)
    private var backup: Map<String, *> = emptyMap<String, Any>()

    @Before
    fun seed() {
        backup = prefs.all.toMap()
        // 세션 창 밖(먼 미래)으로 잡아 네트워크 없이 일정 쪽이 나오게 한다.
        val start = Instant.now().plusSeconds(3 * 86_400L).toEpochMilli()
        prefs.edit().clear()
            .putString("gpName", "바레인 그랑프리")
            .putString("scheduleGpFlag", "🇧🇭").putString("scheduleGpName", "바레인 그랑프리")
            .putLong("session1Visible", 1).putString("session1Id", "qualifying")
            .putString("session1Name", "퀄리파잉").putString("session1Date", "3.14 일")
            .putString("session1Time", "01:00")
            .putLong("session1StartEpoch", start).putLong("session1EndEpoch", start + 3_600_000)
            .putLong("stDriver1Visible", 1).putLong("stDriver1Pos", 1)
            .putString("stDriver1Name", "키미 안토넬리").putString("stDriver1Short", "ANT")
            .putString("stDriver1Pts", "442")
            .putLong("myDriverSet", 1).putLong("myDriverFound", 1)
            .putString("myDriverCode", "NOR").putLong("myDriverPos", 4).putString("myDriverPts", "284")
            .commit()
    }

    @After
    fun restore() {
        val editor = prefs.edit().clear()
        for ((key, value) in backup) {
            when (value) {
                is String -> editor.putString(key, value)
                is Long -> editor.putLong(key, value)
            }
        }
        editor.commit()
    }

    /** 시스템이 바인딩하지 않은 서비스에 컨텍스트만 붙여 요청 함수를 직접 부른다. */
    private fun <T : SuspendingComplicationDataSourceService> attach(service: T): T {
        ContextWrapper::class.java.getDeclaredMethod("attachBaseContext", Context::class.java)
            .apply { isAccessible = true }
            .invoke(service as Service, context)
        return service
    }

    private fun text(value: ComplicationText?) = value?.getTextAt(context.resources, Instant.now()).toString()

    private fun short(service: SuspendingComplicationDataSourceService) = runBlocking {
        service.onComplicationRequest(ComplicationRequest(1, ComplicationType.SHORT_TEXT, false))
    } as ShortTextComplicationData

    private fun long(service: SuspendingComplicationDataSourceService) = runBlocking {
        service.onComplicationRequest(ComplicationRequest(1, ComplicationType.LONG_TEXT, false))
    } as LongTextComplicationData

    @Test
    fun schedule() {
        val service = attach(FmkScheduleComplicationService())
        val small = short(service)
        assertEquals("D-3", text(small.text))
        assertEquals("Q", text(small.title))
        assertNotNull(small.tapAction)
        val wide = long(service)
        assertEquals("🇧🇭 바레인 그랑프리", text(wide.title))
        assertEquals("퀄리파잉 01:00 · D-3", text(wide.text))
        assertNotNull(wide.monochromaticImage)
    }

    @Test
    fun standings() {
        val service = attach(FmkStandingsComplicationService())
        assertEquals("ANT", text(short(service).text))
        assertEquals("P1", text(short(service).title))
        assertEquals("P1 키미 안토넬리 · 442 PTS", text(long(service).text))
    }

    @Test
    fun myDriver() {
        val service = attach(FmkMyDriverComplicationService())
        assertEquals("NOR", text(short(service).text))
        assertEquals("P4", text(short(service).title))
        assertEquals("NOR P4 · 284 PTS", text(long(service).text))
    }

    @Test
    fun previewsAndUnsupportedType() {
        for (service in listOf(
            attach(FmkScheduleComplicationService()),
            attach(FmkStandingsComplicationService()),
            attach(FmkMyDriverComplicationService()),
        )) {
            assertNotNull(service.getPreviewData(ComplicationType.SHORT_TEXT))
            assertNotNull(service.getPreviewData(ComplicationType.LONG_TEXT))
            assertEquals(null, service.getPreviewData(ComplicationType.RANGED_VALUE))
        }
    }
}

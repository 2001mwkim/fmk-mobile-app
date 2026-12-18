package kr.formulamagazine.fmk.wear

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        // 리스너는 데이터가 "바뀔 때"만 불린다 — 열 때마다 최신 항목을 한 번 직접 읽는다.
        FmkWearData.pull(this)
        setContent { FmkWearApp() }
    }
}

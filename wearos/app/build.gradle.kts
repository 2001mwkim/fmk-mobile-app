import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// 버전은 Flutter pubspec 한 곳에서 읽는다("version: 0.3.0+64").
// Play 는 같은 패키지의 폰·워치 번들에 서로 다른 versionCode 를 요구하므로
// 워치는 빌드 번호에 1,000,000 을 더한다(폰 64 → 워치 1000064).
val pubspecVersion: Pair<String, Int> = run {
    val line = rootProject.file("../pubspec.yaml").readLines()
        .first { it.startsWith("version:") }
        .removePrefix("version:").trim()
    val (name, build) = line.split("+")
    name to build.toInt()
}

// 폰 앱과 같은 업로드 키(android/key.properties, gitignore 대상)로 서명한다.
// 서명이 다르면 워치가 폰의 Data Layer 데이터를 받지 못한다.
val keystorePropertiesFile = rootProject.file("../android/key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}

android {
    namespace = "kr.formulamagazine.fmk.wear"
    compileSdk = 36

    defaultConfig {
        // 폰 앱과 같은 applicationId 여야 Play 에서 한 앱으로 묶이고 Data Layer 가 통한다.
        applicationId = "kr.formulamagazine.fmk"
        minSdk = 30 // Wear OS 3 (갤럭시 워치4 이상)
        targetSdk = 35
        versionCode = 1_000_000 + pubspecVersion.second
        versionName = pubspecVersion.first
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                // 경로는 android/app 기준으로 적혀 있다(폰 빌드와 같은 해석).
                storeFile = rootProject.file("../android/app").resolve(
                    keystoreProperties.getProperty("storeFile")
                )
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            } else {
                gradle.taskGraph.whenReady {
                    if (allTasks.any { it.name.contains("Release") }) {
                        throw GradleException(
                            "android/key.properties 가 없습니다. 워치 앱은 폰 앱과 같은 키로 " +
                                "서명해야 하므로 release 빌드는 그 파일이 있는 머신에서만 합니다."
                        )
                    }
                }
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("androidx.activity:activity-compose:1.12.4")
    implementation("androidx.compose.foundation:foundation:1.11.4")
    implementation("androidx.wear.compose:compose-foundation:1.6.2")
    implementation("androidx.wear.compose:compose-material:1.6.2")
    implementation("androidx.core:core-splashscreen:1.2.0")

    // 폰이 올린 위젯 데이터를 받는다(폰 쪽 android/.../FmkWearSync.kt).
    implementation("com.google.android.gms:play-services-wearable:20.0.1")

    // 타일 · 컴플리케이션
    implementation("androidx.wear.tiles:tiles:1.6.2")
    implementation("androidx.wear.protolayout:protolayout:1.4.2")
    implementation("androidx.wear.watchface:watchface-complications-data-source-ktx:1.3.0")
    implementation("com.google.guava:guava:33.4.8-android")

    // 기기 위에서 도는 테스트(컴플리케이션 출력) — `gradlew connectedDebugAndroidTest`.
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")

    testImplementation("junit:junit:4.13.2")
    // android.jar 의 org.json 은 JVM 테스트에서 스텁이라 실제 구현을 붙인다.
    testImplementation("org.json:json:20240303")
}

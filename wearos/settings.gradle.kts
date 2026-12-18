// Wear OS 워치 앱 — Flutter 프로젝트(android/)와 **분리된** Gradle 프로젝트다.
// android/ 에 모듈로 넣지 않은 이유: Flutter 빌드가 모든 서브프로젝트를 구성하므로
// 워치 쪽 설정 오류가 삼성 검증을 받은 폰 앱 릴리스 빌드까지 막을 수 있다.
// 플러그인 버전은 android/settings.gradle.kts 와 맞춘다(업그레이드 시 함께 올릴 것).
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("com.android.application") version "9.0.1" apply false
    id("org.jetbrains.kotlin.android") version "2.3.20" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.3.20" apply false
}

dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "fmk-wearos"
include(":app")

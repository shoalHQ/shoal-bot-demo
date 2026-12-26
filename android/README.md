# Android Developer Guide

Native **Material 3 Dark** Jetpack Compose app (`com.useshoal.demo`) for **Shoal Bot** — `minSdk 26`, `target/compileSdk 36`.

## Prerequisites

- JDK 17+ (JDK 21 works)
- Android SDK with Platform 36 and Build-Tools 36
- `ANDROID_HOME` configured (e.g. `/opt/homebrew/share/android-commandlinetools` or `~/Library/Android/sdk`)
- Running local backend (`../scripts/backend.sh start` on port `8787`)

## Features

- Idiomatic **Material 3 Dark** tonal surface system (`#0E1014` obsidian canvas, deep blue tonal user bubbles, sans-serif UI with monospace strictly for code)
- Native `ModalNavigationDrawer` + `ModalDrawerSheet` with search pill, bots-only list, account status footer, and `ExtendedFloatingActionButton` (`New Bot`)
- `Scaffold` + `TopAppBar`, docked voice companion banner, `SmallFloatingActionButton` scroll-to-bottom control, and Material 3 composer bar
- Live backend sync with OkHttp + real-time SSE streaming (`/bots/:agentId/runs/:runId/events`)
- Markdown + tables, inline code chips, interactive question/approval cards, and in-app file previews (`PdfRenderer`, images, text/code)
- Android Chrome Custom Tab-style native WebSocket browser (zero `WebView`) with Watch / Control segmented button, touch/scroll/keyboard forwarding, and tab switcher
- Cartesia Managed Voice Companion (`AudioRecord` with hardware AEC/NS/AGC + `AudioTrack` + barge-in) and `ink-whisper` dictation

## Structure

```text
android/
├── settings.gradle.kts
├── build.gradle.kts
├── gradle.properties
├── gradle/libs.versions.toml          # Version catalog (Compose BOM, Material 3, OkHttp)
└── app/
    ├── build.gradle.kts
    └── src/
        ├── main/
        │   ├── AndroidManifest.xml
        │   └── java/com/useshoal/demo/
        │       ├── ShoalBotApplication.kt
        │       ├── MainActivity.kt
        │       ├── core/
        │       │   ├── config/AppConfig.kt
        │       │   ├── network/
        │       │   │   ├── ApiClient.kt
        │       │   │   └── ShoalBackendClient.kt
        │       │   └── theme/Theme.kt
        │       ├── navigation/ShoalBotNavHost.kt
        │       └── features/chat/
        │           ├── ChatScreen.kt
        │           ├── ChatController.kt
        │           ├── ChatModels.kt
        │           ├── MessageRowView.kt
        │           ├── MarkdownMessageView.kt
        │           ├── FilePreviewSheet.kt
        │           ├── FeatureSheets.kt
        │           ├── BotMascotView.kt
        │           ├── NativeBrowserRenderer.kt
        │           ├── BrowserLiveScreen.kt
        │           └── CartesiaVoiceEngine.kt
        ├── debug/                     # Cleartext HTTP enabled for local dev
        └── test/java/com/useshoal/demo/
```

## Configuration

`AppConfig.fromBuildConfig()` reads Gradle properties `APP_ENV` and `API_BASE_URL`:

```bash
# Default (development — emulator reaches host localhost via 10.0.2.2)
./gradlew assembleDebug
# → APP_ENV=development, API_BASE_URL=http://10.0.2.2:8787

# Override for a physical Android phone on the same Wi-Fi
./gradlew assembleDebug -PAPI_BASE_URL=http://<YOUR-LAN-IP>:8787

# Staging / custom backend
./gradlew assembleDebug -PAPP_ENV=staging -PAPI_BASE_URL=https://custom.api
```

Notes:
- Cleartext HTTP is enabled in `debug` builds only (`app/src/debug/res/xml/network_security_config.xml`).
- Voice calls and dictation require the `RECORD_AUDIO` runtime permission (prompted automatically when starting voice or dictation).

## Build, Test & Install

```bash
export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools   # or ~/Library/Android/sdk

./gradlew testDebugUnitTest
./gradlew assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n com.useshoal.demo/.MainActivity
```

Or use the helper script from the repository root:

```bash
./scripts/android.sh test
./scripts/android.sh build
./scripts/android.sh install
```

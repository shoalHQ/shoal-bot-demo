# Android Developer Guide

Native Jetpack Compose app (minSdk 26, target/compileSdk 36).

## Prerequisites

- JDK 17+ (JDK 21 works)
- Android SDK with Platform 36 and Build-Tools 36
- Set `ANDROID_HOME` (e.g. `/opt/homebrew/share/android-commandlinetools` or `~/Library/Android/sdk`)

## Structure

```
android/
├── settings.gradle.kts
├── build.gradle.kts
├── gradle.properties
├── gradle/libs.versions.toml          # Version catalog
└── app/
    ├── build.gradle.kts
    └── src/
        ├── main/
        │   ├── AndroidManifest.xml
        │   ├── java/com/shoalbot/app/
        │   │   ├── ShoalBotApplication.kt
        │   │   ├── MainActivity.kt
        │   │   ├── core/
        │   │   │   ├── config/AppConfig.kt      # Env + API base URL
        │   │   │   ├── network/ApiClient.kt     # Coroutine HTTP + JSON client
        │   │   │   └── theme/Theme.kt           # Material 3 theme + monospace typography
        │   │   ├── navigation/ShoalBotNavHost.kt # Bottom tabs + NavHost
        │   │   └── features/
        │   │       ├── home/HomeScreen.kt
        │   │       └── settings/SettingsScreen.kt
        │   └── res/
        ├── debug/                            # Cleartext localhost/10.0.2.2 config for dev
        └── test/                             # JUnit unit tests
```

## Configuration

`AppConfig.fromBuildConfig()` reads Gradle properties `APP_ENV` and `API_BASE_URL`:

```bash
# Default (development)
./gradlew assembleDebug
# → APP_ENV=development, API_BASE_URL=http://10.0.2.2:8080

# Override at build time
./gradlew assembleDebug -PAPP_ENV=staging -PAPI_BASE_URL=https://custom.api
```

Notes:
- Android Emulator reaches host `localhost` via `10.0.2.2`.
- Cleartext HTTP is enabled in `debug` builds only, scoped to `10.0.2.2` and `localhost`.
- For a physical Android device on the same Wi-Fi, pass your machine's LAN IP: `-PAPI_BASE_URL=http://<your-lan-ip>:8080`.

## Build & Test

```bash
export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools   # or ~/Library/Android/sdk

./gradlew testDebugUnitTest
./gradlew assembleDebug
```

## Install on Emulator / Device

```bash
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n com.useshoal.demo/.MainActivity
```

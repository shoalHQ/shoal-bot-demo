# Shoal Bot — Grokbot Mobile Apps

Native mobile apps for **Grokbot** — a Grok-style chat assistant — built for **iOS (SwiftUI)** and **Android (Jetpack Compose)**. Currently powered by **dummy data** (mock threads, starter prompts, and simulated streaming replies) so the interface can be designed and tested before wiring a backend.

## Project Layout

```
shoal-bot/
├── .env.example             # Shared environment defaults
├── .gitignore
├── scripts/
│   ├── ios.sh               # iOS build / test / run helpers
│   └── android.sh           # Android build / test / install helpers
├── ios/                     # SwiftUI app (iOS 17+, Swift 6, XcodeGen)
└── android/                 # Jetpack Compose app (minSdk 26, compileSdk 36)
```

## Quick Start

### iOS

```bash
./scripts/ios.sh run        # generate project, build, boot simulator, install & launch
./scripts/ios.sh test       # run XCTest unit tests on iPhone 17 simulator
./scripts/ios.sh build      # build for simulator
```

Or use Xcode directly:
```bash
cd ios && xcodegen generate && open ShoalBot.xcodeproj
```

### Android

```bash
./scripts/android.sh test   # run JUnit tests
./scripts/android.sh build  # assemble debug APK
./scripts/android.sh install # install and launch on connected emulator/device
```

## Configuration

| Setting | iOS | Android |
|---|---|---|
| Environment | `APP_ENV` env var (default `development`) | `-PAPP_ENV=development` Gradle property |
| API Base URL | `API_BASE_URL` env var (default `http://localhost:8080`) | `-PAPI_BASE_URL=http://10.0.2.2:8080` Gradle property |
| Theme | `ios/ShoalBot/Core/Theme/AppTheme.swift` | `android/app/src/main/java/com/shoalbot/app/core/theme/Theme.kt` |
| Networking | `APIClient` (async/await `URLSession`) | `ApiClient` (coroutines + `HttpURLConnection`) |
| Navigation | `RootView` (chat + slide-in drawer + bot menu sheet) | `ShoalBotNavHost` (chat + drawer overlay + bottom sheet) |
| Chat state | `ChatViewModel` (`@Observable`, dummy threads + streaming) | `ChatController` (Compose state, dummy threads + streaming) |

See [ios/README.md](ios/README.md) and [android/README.md](android/README.md) for detailed instructions.

## Adding Dependencies

- **iOS**: Add Swift packages in `ios/project.yml` under `packages:` and `dependencies:`, then run `xcodegen generate`.
- **Android**: Add versions and libraries to `android/gradle/libs.versions.toml`, then reference them in `android/app/build.gradle.kts`.

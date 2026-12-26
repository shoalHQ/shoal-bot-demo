# Shoal Bot

Native mobile apps and local Bun/TypeScript backend for **Shoal Bot** — a cloud-computer AI assistant powered by [Shoal](https://dev.useshoal.com/docs) and [Cartesia](https://cartesia.ai) voice — built for **iOS (SwiftUI)** and **Android (Material 3 Jetpack Compose)**.

## Features

- **Shoal Cloud Computers**: Create, configure, and chat with bots backed by real Shoal cloud computers, persistent conversation history, and interactive question/approval cards.
- **Real-Time SSE Streaming**: Token-by-token responses streamed over Server-Sent Events (`/bots/:agentId/runs/:runId/events`).
- **Rich Markdown & File Previews**: Styled headings, lists, links, fenced code blocks, inline monospace code, tables, and in-app previews for images, multi-page PDFs (`PDFKit` on iOS, `PdfRenderer` on Android), and text/code files.
- **100% Native WebSocket Browser**: Zero `WebView` — live browser frames streamed over binary WebSocket with **Watch** and **Take Control** modes, touch/scroll/keyboard forwarding, and live tab switching.
- **Cartesia Managed Voice Companion**: Full-duplex voice calls (`POST /voice/session`) with hardware AEC/NS/AGC, interruption/barge-in handling, live transcripts, and workspace client tools, plus composer dictation (`ink-whisper`).
- **Platform-Native Design**:
  - **iOS**: Pure-black dark UI with Liquid Glass floating chrome and spring message transitions.
  - **Android**: Idiomatic **Material 3 Dark** tonal surface system, `ModalNavigationDrawer`, `TopAppBar`, docked voice call banner, and Chrome Custom Tab-style live browser bar.

## Screenshots

### Android (Material 3 Jetpack Compose)

| Chat (Live Backend) | Navigation Drawer | Bot Profile Sheet |
| :---: | :---: | :---: |
| <img src="docs/screenshots/android-chat.png" width="240" alt="Android Chat Screen" /> | <img src="docs/screenshots/android-drawer.png" width="240" alt="Android Navigation Drawer" /> | <img src="docs/screenshots/android-bot-profile.png" width="240" alt="Android Bot Profile Bottom Sheet" /> |

### iOS (SwiftUI)

| Chat & Markdown Tables | Inline PDF Preview |
| :---: | :---: |
| <img src="docs/screenshots/ios-chat-table.png" width="240" alt="iOS Chat Screen with Table" /> | <img src="docs/screenshots/ios-pdf-preview.png" width="240" alt="iOS Chat Screen with Inline PDF Preview" /> |

## Project Layout

```text
shoal-bot/
├── .env.example                 # Environment variable template
├── backend/                     # Bun + TypeScript proxy API (port 8787)
│   └── src/
│       ├── server.ts            # REST + SSE + browser + voice routes
│       ├── shoal.ts             # Shoal Cloud Computers API client
│       ├── cartesia.ts          # Cartesia Managed Voice Companion & tokens
│       └── server.test.ts       # Backend unit tests (bun test)
├── ios/                         # SwiftUI app (iOS 17+, Swift 6, XcodeGen)
│   ├── project.yml
│   ├── ShoalBot/
│   └── ShoalBotTests/
├── android/                     # Jetpack Compose Material 3 app (minSdk 26, compileSdk 36)
│   └── app/src/
│       ├── main/java/com/useshoal/demo/
│       └── test/java/com/useshoal/demo/
├── scripts/
│   ├── backend.sh               # start | dev | test
│   ├── ios.sh                   # build | test | run | open
│   └── android.sh               # test | build | install
└── docs/screenshots/            # App screenshots
```

## Prerequisites

- **Backend**: [Bun](https://bun.sh) 1.x and a Shoal API key (`SHOAL_API_KEY`). Optional: Cartesia API key (`CARTESIA_API_KEY`) for voice calls and dictation.
- **iOS**: macOS with Xcode 16+ (Swift 6) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
- **Android**: JDK 17+ (JDK 21 recommended) and Android SDK with Platform 36 & Build-Tools 36 (`ANDROID_HOME` configured).

## Setup & Running Locally

### 1. Configure Environment

Copy the template and fill in your API keys (`.env` is gitignored and never bundled inside the mobile apps):

```bash
cp .env.example .env
```

```env
PORT=8787
SHOAL_API_URL=https://dev.useshoal.com/api/v1
SHOAL_API_KEY=<your-shoal-api-key>
SHOAL_MODEL_PROVIDER=deepseek
SHOAL_MODEL=deepseek-flash

# Optional — enables Cartesia Managed Voice Companion & dictation
CARTESIA_API_KEY=<your-cartesia-api-key>
```

### 2. Start the Backend

```bash
cd backend && bun install && cd ..
./scripts/backend.sh start       # listens on http://0.0.0.0:8787
./scripts/backend.sh test        # runs backend unit tests (bun test)
```

For hot reload during development:

```bash
./scripts/backend.sh dev
```

### 3. Run the iOS App

```bash
./scripts/ios.sh run             # generate Xcode project, build, boot simulator, install & launch
./scripts/ios.sh test            # run XCTest suite on iPhone 17 simulator
./scripts/ios.sh open            # generate project and open in Xcode
```

- **iOS Simulator**: Uses `http://localhost:8787` automatically.
- **Physical iPhone (same Wi-Fi)**: Set `API_BASE_URL=http://<YOUR-LAN-IP>:8787` in the Xcode scheme environment variables before running on device.

See [ios/README.md](ios/README.md) for more details.

### 4. Run the Android App

```bash
./scripts/android.sh test        # run JUnit unit tests
./scripts/android.sh install     # build debug APK, install on emulator/device, and launch
```

- **Android Emulator**: Defaults to `http://10.0.2.2:8787` (maps to host `localhost:8787`).
- **Physical Android Phone (same Wi-Fi)**: Pass your computer's LAN IP at build time:

```bash
cd android
./gradlew assembleDebug -PAPI_BASE_URL=http://<YOUR-LAN-IP>:8787
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n com.useshoal.demo/.MainActivity
```

See [android/README.md](android/README.md) for more details.

## Configuration Summary

| Setting | iOS | Android |
|---|---|---|
| Bundle / App ID | `com.useshoal.demo` | `com.useshoal.demo` |
| Environment | `APP_ENV` env var (`development`) | `-PAPP_ENV=development` |
| Default Dev Backend | `http://localhost:8787` | `http://10.0.2.2:8787` |
| Theme | `ios/ShoalBot/Core/Theme/AppTheme.swift` | `android/app/src/main/java/com/useshoal/demo/core/theme/Theme.kt` |
| Backend Client | `ShoalBackendClient.swift` (`URLSession`) | `ShoalBackendClient.kt` (`OkHttp` + SSE) |
| Voice Engine | `CartesiaVoiceEngine.swift` | `CartesiaVoiceEngine.kt` |
| Native Browser | `NativeBrowserRenderer.swift` | `NativeBrowserRenderer.kt` |

## Backend API Overview

All secrets stay strictly in `backend/`. Mobile apps talk only to the local backend:

| Method & Route | Description |
|---|---|
| `GET /health` | Health check and feature status (including voice enabled/disabled) |
| `GET /bots`, `POST /bots`, `PATCH /bots/:agentId`, `DELETE /bots/:agentId` | Manage Shoal bots and computers |
| `GET /bots/:agentId/messages`, `POST /bots/:agentId/messages` | Fetch conversation history and send messages |
| `GET /bots/:agentId/runs/:runId` | Fetch run state |
| `GET /bots/:agentId/runs/:runId/events` | Stream run output over SSE |
| `POST /bots/:agentId/runs/:runId/cancel` | Cancel an active run |
| `POST /bots/:agentId/runs/:runId/questions/:questionId` | Answer a bot's question prompt |
| `POST /bots/:agentId/runs/:runId/approvals/:approvalId` | Approve or deny a bot's action |
| `GET /bots/:agentId/browser`, `POST .../start`, `.../stop`, `.../live_view`, `.../actions` | Control the cloud browser and request live WebSocket views |
| `GET /bots/:agentId/files`, `PUT /bots/:agentId/files` | Download or upload files on the bot's computer |
| `GET /voice/status`, `GET /voice/voices`, `POST /voice/token`, `POST /voice/session` | Cartesia voice status, dictation token, and managed voice companion session |

## Adding Dependencies

- **Backend**: Run `cd backend && bun add <package>`.
- **iOS**: Add Swift packages in `ios/project.yml` and run `xcodegen generate`.
- **Android**: Add versions and libraries to `android/gradle/libs.versions.toml` and reference them in `android/app/build.gradle.kts`.

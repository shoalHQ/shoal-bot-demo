<div align="center">

# Shoal Bot

**Give every AI assistant its own cloud computer — right from your phone.**

Reference mobile demo for the [Shoal API](https://dev.useshoal.com/docs) featuring native **iOS (SwiftUI)** and **Android (Material 3 Jetpack Compose)** apps backed by a lightweight **Bun / TypeScript** proxy server.

<p>
  <a href="https://dev.useshoal.com/docs"><img src="https://img.shields.io/badge/Shoal-API%20Docs-0A7CFF?style=flat-square" alt="Shoal API Docs" /></a>
  <img src="https://img.shields.io/badge/iOS-17%2B%20%7C%20Swift%206-111111?style=flat-square&logo=apple&logoColor=white" alt="iOS 17+ Swift 6" />
  <img src="https://img.shields.io/badge/Android-Material%203%20%7C%20API%2026--36-1E3A5F?style=flat-square&logo=android&logoColor=34D399" alt="Android Material 3" />
  <img src="https://img.shields.io/badge/Backend-Bun%20%7C%20TypeScript-1C2028?style=flat-square&logo=bun&logoColor=FBF0DF" alt="Bun TypeScript" />
  <a href="https://cartesia.ai"><img src="https://img.shields.io/badge/Voice-Cartesia-34D399?style=flat-square" alt="Cartesia Voice" /></a>
</p>

<p>
  <a href="#screenshots">Screenshots</a> &nbsp;·&nbsp;
  <a href="#features">Features</a> &nbsp;·&nbsp;
  <a href="#architecture">Architecture</a> &nbsp;·&nbsp;
  <a href="#quick-start">Quick Start</a> &nbsp;·&nbsp;
  <a href="#api-reference">API Reference</a> &nbsp;·&nbsp;
  <a href="#testing">Testing</a>
</p>

</div>

---

## Screenshots

### Android — Material 3 Dark

<div align="center">
  <table>
    <tr>
      <td align="center" width="33%">
        <img src="docs/screenshots/android-chat.png" width="230" alt="Android live chat with Material 3 dark theme" /><br />
        <sub><b>Live Chat &amp; Markdown</b></sub>
      </td>
      <td align="center" width="33%">
        <img src="docs/screenshots/android-drawer.png" width="230" alt="Android Material 3 navigation drawer" /><br />
        <sub><b>Navigation Drawer</b></sub>
      </td>
      <td align="center" width="33%">
        <img src="docs/screenshots/android-bot-profile.png" width="230" alt="Android bot profile bottom sheet" /><br />
        <sub><b>Bot Profile Sheet</b></sub>
      </td>
    </tr>
  </table>
</div>

### iOS — SwiftUI Dark

<div align="center">
  <table>
    <tr>
      <td align="center" width="50%">
        <img src="docs/screenshots/ios-chat-table.png" width="230" alt="iOS chat with rich markdown table" /><br />
        <sub><b>Chat &amp; Rich Tables</b></sub>
      </td>
      <td align="center" width="50%">
        <img src="docs/screenshots/ios-pdf-preview.png" width="230" alt="iOS inline PDF preview" /><br />
        <sub><b>Inline PDF Preview</b></sub>
      </td>
    </tr>
  </table>
</div>

---

## Features

| Capability | Description |
| :--- | :--- |
| **Shoal Cloud Computers** | Create, configure, rename, and delete bots — each paired with a real Shoal cloud computer, persistent message history, and interactive question/approval prompts. |
| **Real-Time SSE Streaming** | Token-by-token responses streamed live over Server-Sent Events (`/bots/:agentId/runs/:runId/events`) with instant cancellation and automatic history reconciliation. |
| **100% Native WebSocket Browser** | Zero `WebView` — live browser frames streamed over a binary WebSocket protocol with **Watch** and **Take Control** modes, touch/scroll/keyboard forwarding, and live tab switching. |
| **Cartesia Voice Companion** | Full-duplex 24 kHz PCM voice calls (`POST /voice/session`) with hardware AEC/NS/AGC, barge-in interruption, live transcripts, 4 workspace client tools, and `ink-whisper` dictation. |
| **Rich Markdown &amp; File Previews** | Headings, lists, links, fenced code blocks, inline monospace chips, formatted tables, and native in-app previews for images, multi-page PDFs (`PDFKit` / `PdfRenderer`), and text/code files. |
| **Platform-Native Craft** | **iOS** uses a pure-black Liquid Glass design with spring physics; **Android** uses an idiomatic **Material 3 Dark** tonal surface system, `ModalNavigationDrawer`, docked voice banner, and Chrome Custom Tab-style browser bar. |

---

## Architecture

```mermaid
flowchart LR
  subgraph Mobile["Native Mobile Clients (zero API keys)"]
    iOS["iOS App<br/>SwiftUI · Swift 6"]
    Android["Android App<br/>Compose · Material 3"]
  end

  Backend["Local Backend Proxy<br/>Bun · TypeScript (:8787)"]

  subgraph Cloud["External Services"]
    Shoal["Shoal API<br/>Cloud Computers &amp; Agent"]
    BrowserWS["Shoal Live Browser<br/>Binary WebSocket"]
    Cartesia["Cartesia Voice API<br/>Managed Agent &amp; STT"]
  end

  iOS -- "REST + SSE" --> Backend
  Android -- "REST + SSE" --> Backend
  Backend -- "SHOAL_API_KEY" --> Shoal
  Backend -- "CARTESIA_API_KEY" --> Cartesia
  iOS -. "Scoped live view token" .-> BrowserWS
  Android -. "Scoped live view token" .-> BrowserWS
  iOS -. "Scoped voice session token" .-> Cartesia
  Android -. "Scoped voice session token" .-> Cartesia
```

> [!IMPORTANT]
> **Apps never hold API keys.** `SHOAL_API_KEY` and `CARTESIA_API_KEY` live exclusively in the backend `.env` file. Mobile clients receive short-lived, scoped WebSocket tokens only when opening a live browser view or starting a voice session.

---

## Quick Start

### Prerequisites

| Component | Requirements |
| :--- | :--- |
| **Backend** | [Bun](https://bun.sh) 1.x · `SHOAL_API_KEY` ([get one here](https://dev.useshoal.com/docs)) · optional `CARTESIA_API_KEY` for voice |
| **iOS** | macOS · Xcode 16+ (Swift 6) · [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) |
| **Android** | JDK 17+ (JDK 21 recommended) · Android SDK Platform 36 &amp; Build-Tools 36 (`ANDROID_HOME` set) |

### 1. Clone &amp; Configure

```bash
git clone https://github.com/shoalHQ/shoal-bot-demo.git
cd shoal-bot-demo
cp .env.example .env
```

Edit `.env` with your credentials:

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
./scripts/backend.sh start     # listens on http://0.0.0.0:8787
```

Use `./scripts/backend.sh dev` for hot reload during development.

### 3. Launch iOS

```bash
./scripts/ios.sh run           # generate Xcode project, build, boot simulator & launch
```

- Uses `http://localhost:8787` automatically on the iOS Simulator.
- Run `./scripts/ios.sh open` to generate `ShoalBot.xcodeproj` and open in Xcode.
- Full guide: [ios/README.md](ios/README.md)

### 4. Launch Android

```bash
./scripts/android.sh install   # assemble debug APK, install on emulator/device & launch
```

- Defaults to `http://10.0.2.2:8787` on the Android Emulator (maps to host `localhost:8787`).
- Full guide: [android/README.md](android/README.md)

<details>
<summary><b>Running on a Physical iPhone (same Wi-Fi)</b></summary>
<br />

1. Find your Mac's local IP address (e.g. `ipconfig getifaddr en0`).
2. Run `./scripts/ios.sh open` to open `ios/ShoalBot.xcodeproj`.
3. In Xcode, select the `ShoalBot` scheme → **Edit Scheme → Run → Arguments → Environment Variables** and set:
   ```text
   API_BASE_URL = http://<YOUR-LAN-IP>:8787
   ```
4. Select your iPhone as the run destination and press **Run**.

</details>

<details>
<summary><b>Running on a Physical Android Phone (same Wi-Fi)</b></summary>
<br />

1. Find your machine's local IP address.
2. Override `API_BASE_URL` at build time and install:
   ```bash
   cd android
   ./gradlew assembleDebug -PAPI_BASE_URL=http://<YOUR-LAN-IP>:8787
   adb install -r app/build/outputs/apk/debug/app-debug.apk
   adb shell am start -n com.useshoal.demo/.MainActivity
   ```

</details>

---

## Platform Comparison

| | iOS | Android |
| :--- | :--- | :--- |
| **App / Bundle ID** | `com.useshoal.demo` | `com.useshoal.demo` |
| **UI Framework** | SwiftUI + UIKit (`iOS 17+`, `Swift 6`) | Jetpack Compose + Material 3 (`API 26–36`, `Kotlin`) |
| **Networking** | `URLSession` (`async/await` + SSE) | `OkHttp 4.12` (Coroutines + SSE) |
| **Live Browser** | Native binary WebSocket (`NativeBrowserRenderer.swift`) | Native binary WebSocket (`NativeBrowserRenderer.kt`) |
| **Voice &amp; AEC** | `AVAudioEngine` (voice processing) + Cartesia | `AudioRecord` / `AudioTrack` (hardware AEC/NS/AGC) + Cartesia |
| **PDF Preview** | `PDFKit` | `PdfRenderer` |
| **Default Dev URL** | `http://localhost:8787` | `http://10.0.2.2:8787` |

<details>
<summary><b>Project Layout</b></summary>
<br />

```text
shoal-bot-demo/
├── .env.example                 # Environment variable template
├── backend/                     # Bun + TypeScript proxy API (port 8787)
│   └── src/
│       ├── server.ts            # REST + SSE + browser + voice routes
│       ├── shoal.ts             # Shoal Cloud Computers API client
│       ├── cartesia.ts          # Cartesia Managed Voice Companion & tokens
│       └── server.test.ts       # Backend unit tests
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
└── docs/screenshots/            # Verified iOS & Android screenshots
```

</details>

---

## API Reference

All mobile traffic goes through the local backend (`http://localhost:8787`):

<details>
<summary><b>View all endpoints</b></summary>
<br />

| Group | Method &amp; Route | Purpose |
| :--- | :--- | :--- |
| **Health** | `GET /health` | Server health &amp; feature flags (e.g. voice enabled) |
| **Bots** | `GET /bots`, `POST /bots`, `PATCH /bots/:agentId`, `DELETE /bots/:agentId` | Create, list, update, and remove Shoal bots/computers |
| **Chat** | `GET /bots/:agentId/messages`, `POST /bots/:agentId/messages` | Load history and send messages |
| **Runs** | `GET /bots/:agentId/runs/:runId` | Inspect run status |
| **Streaming** | `GET /bots/:agentId/runs/:runId/events` | Stream assistant output over SSE |
| **Controls** | `POST /bots/:agentId/runs/:runId/cancel` | Stop an in-progress run |
| **Prompts** | `POST /bots/:agentId/runs/:runId/questions/:questionId` | Answer a bot's question prompt |
| **Approvals** | `POST /bots/:agentId/runs/:runId/approvals/:approvalId` | Approve or deny a requested tool action |
| **Browser** | `GET /bots/:agentId/browser`, `POST .../start`, `.../stop`, `.../live_view`, `.../actions` | Cloud browser lifecycle, tabs, and scoped live WebSocket views |
| **Files** | `GET /bots/:agentId/files`, `PUT /bots/:agentId/files` | Download or upload files on the bot's computer |
| **Voice** | `GET /voice/status`, `GET /voice/voices`, `POST /voice/token`, `POST /voice/session` | Voice availability, dictation token, and managed companion session |

</details>

---

## Testing

| Suite | Command | Covers |
| :--- | :--- | :--- |
| **Backend** | `./scripts/backend.sh test` | Routes, SSE proxying, Shoal client, Cartesia session setup |
| **iOS** | `./scripts/ios.sh test` | Networking, Markdown parser, file previews, native browser protocol, voice engine, view model |
| **Android** | `./scripts/android.sh test` | Config, API client, Markdown/file extractor, native browser protocol, voice PCM/protocol, chat controller |

---

<div align="center">
  <sub>Built with <a href="https://dev.useshoal.com/docs">Shoal Cloud Computers</a> and <a href="https://cartesia.ai">Cartesia Voice</a>.</sub>
</div>

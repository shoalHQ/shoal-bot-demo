# iOS Developer Guide

Native SwiftUI app (`com.useshoal.demo`) for **Shoal Bot** — iOS 17+, Swift 6, generated with XcodeGen.

## Prerequisites

- macOS with Xcode 16+ (Swift 6)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- Running local backend (`../scripts/backend.sh start` on port `8787`)

## Setup

```bash
cd ios
xcodegen generate
open ShoalBot.xcodeproj
```

`ShoalBot.xcodeproj` is generated from `project.yml` and ignored by git. Re-run `xcodegen generate` whenever `project.yml` or source files change.

## Features

- Pure-black dark UI with Liquid Glass header/composer chrome and bots-only slide-in drawer
- Real-time SSE streaming synced to the Shoal backend
- Markdown rendering with tables, syntax-styled code blocks, and inline monospace code
- In-app file previews (`PDFKit`, images, text/code)
- 100% native WebSocket browser renderer with Watch / Take Control and live tab switching
- Cartesia Managed Voice Companion (`AVAudioEngine` with AEC/barge-in) and `ink-whisper` dictation

## Structure

```text
ios/
├── project.yml
├── ShoalBot/
│   ├── App/
│   │   ├── ShoalBotApp.swift         # @main entry point
│   │   └── RootView.swift            # Main chat + drawer shell
│   ├── Core/
│   │   ├── Config/AppConfig.swift    # Environment + API base URL config
│   │   ├── Networking/
│   │   │   ├── APIClient.swift
│   │   │   ├── ShoalBackendClient.swift
│   │   │   └── FilePreviewStore.swift
│   │   └── Theme/AppTheme.swift      # Pure-black + glass tokens & typography
│   ├── Features/Chat/
│   │   ├── ChatView.swift
│   │   ├── ChatViewModel.swift
│   │   ├── DrawerView.swift
│   │   ├── MessageRowView.swift
│   │   ├── MarkdownMessageView.swift
│   │   ├── FilePreviewViews.swift
│   │   ├── NativeBrowserRenderer.swift
│   │   ├── BrowserLiveView.swift
│   │   ├── CartesiaVoiceEngine.swift
│   │   ├── FeatureSheets.swift
│   │   ├── BotMascotView.swift
│   │   ├── BotMenuView.swift
│   │   ├── CreateBotView.swift
│   │   └── ComposerTextView.swift
│   └── Resources/
│       ├── Info.plist
│       └── Assets.xcassets/
└── ShoalBotTests/                    # XCTest unit tests
```

## Configuration

`AppConfig` reads `APP_ENV` and `API_BASE_URL` with this priority:

1. Xcode scheme environment variables
2. `Info.plist` values (from build settings)
3. Environment defaults:
   - `development` → `http://localhost:8787`
   - `staging` → `https://staging-api.shoalbot.app`
   - `production` → `https://api.shoalbot.app`

For a **physical iPhone** on the same Wi-Fi, set `API_BASE_URL=http://<YOUR-LAN-IP>:8787` in the Xcode scheme environment variables before running on device.

## Build, Test & Run

From the repository root:

```bash
./scripts/ios.sh build   # generate project and build for simulator
./scripts/ios.sh test    # run XCTest unit tests on iPhone 17 simulator
./scripts/ios.sh run     # build, boot simulator, install, and launch
./scripts/ios.sh open    # generate project and open in Xcode
```

Or run `xcodebuild` directly:

```bash
xcodebuild test -project ShoalBot.xcodeproj -scheme ShoalBot \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO
```

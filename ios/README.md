# iOS Developer Guide

Native SwiftUI app (iOS 17+, Swift 6).

## Prerequisites

- Xcode 16+ (uses Swift 6)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

## Setup

```bash
cd ios
xcodegen generate
open ShoalBot.xcodeproj
```

The `ShoalBot.xcodeproj` is generated from `project.yml` and ignored by git. Run `xcodegen generate` whenever `project.yml` or source files change.

## Structure

```
ios/
├── project.yml                       # XcodeGen project spec
├── ShoalBot/
│   ├── App/
│   │   ├── ShoalBotApp.swift         # @main entry point
│   │   └── RootView.swift            # TabView + NavigationStacks
│   ├── Core/
│   │   ├── Config/AppConfig.swift    # Environment + API base URL config
│   │   ├── Networking/APIClient.swift # async/await URLSession client
│   │   └── Theme/AppTheme.swift      # Colors, monospace fonts, card style
│   ├── Features/
│   │   ├── Home/HomeView.swift       # Starter home + health check
│   │   └── Settings/SettingsView.swift
│   └── Resources/
│       ├── Info.plist
│       └── Assets.xcassets/
└── ShoalBotTests/                    # XCTest unit tests
```

## Configuration

`AppConfig` reads `APP_ENV` and `API_BASE_URL` with this priority:

1. Xcode scheme environment variables (already set for `development` / `http://localhost:8080`)
2. Info.plist values (from build settings)
3. Environment defaults:
   - `development` → `http://localhost:8080`
   - `staging` → `https://staging-api.shoalbot.app`
   - `production` → `https://api.shoalbot.app`

## Build & Test

```bash
# Build for simulator
xcodebuild -project ShoalBot.xcodeproj -scheme ShoalBot \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build

# Run unit tests
xcodebuild test -project ShoalBot.xcodeproj -scheme ShoalBot \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO
```

## Run on Simulator

Use Xcode, or boot a simulator and install the built app:

```bash
xcrun simctl boot "iPhone 17"
open -a Simulator
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/ShoalBot.app
xcrun simctl launch booted com.useshoal.demo
```

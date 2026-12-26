#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IOS_DIR="$ROOT_DIR/ios"
PROJECT="$IOS_DIR/ShoalBot.xcodeproj"
SCHEME="ShoalBot"
BUILD_DIR="$IOS_DIR/build"
BUNDLE_ID="com.useshoal.demo"
SIMULATOR="${SIMULATOR:-iPhone 17}"

generate_project() {
  if ! command -v xcodegen >/dev/null 2>&1; then
    echo "xcodegen is required. Install with: brew install xcodegen" >&2
    exit 1
  fi
  (cd "$IOS_DIR" && xcodegen generate)
}

cmd_build() {
  generate_project
  xcodebuild \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -sdk iphonesimulator \
    -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$BUILD_DIR" \
    CODE_SIGNING_ALLOWED=NO \
    build
}

cmd_test() {
  generate_project
  xcodebuild test \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -destination "platform=iOS Simulator,name=$SIMULATOR" \
    -derivedDataPath "$BUILD_DIR" \
    CODE_SIGNING_ALLOWED=NO
}

cmd_run() {
  cmd_build
  xcrun simctl boot "$SIMULATOR" 2>/dev/null || true
  open -a Simulator 2>/dev/null || open -a DeviceHub 2>/dev/null || true
  xcrun simctl bootstatus "$SIMULATOR" -b
  xcrun simctl install "$SIMULATOR" "$BUILD_DIR/Build/Products/Debug-iphonesimulator/ShoalBot.app"
  xcrun simctl launch "$SIMULATOR" "$BUNDLE_ID"
}

usage() {
  cat <<EOF
Usage: $0 <command>

Commands:
  build   Generate Xcode project and build for iOS Simulator
  test    Run XCTest unit tests (SIMULATOR=$SIMULATOR)
  run     Build, boot simulator, install, and launch the app
  open    Generate project and open in Xcode
EOF
}

case "${1:-}" in
  build) cmd_build ;;
  test) cmd_test ;;
  run) cmd_run ;;
  open) generate_project && open "$PROJECT" ;;
  *) usage; exit 1 ;;
esac

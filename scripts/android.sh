#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ANDROID_DIR="$ROOT_DIR/android"
APK_PATH="$ANDROID_DIR/app/build/outputs/apk/debug/app-debug.apk"
APP_ID="com.useshoal.demo"
MAIN_ACTIVITY=".MainActivity"

if [[ -z "${ANDROID_HOME:-}" ]]; then
  if [[ -d "/opt/homebrew/share/android-commandlinetools" ]]; then
    export ANDROID_HOME="/opt/homebrew/share/android-commandlinetools"
  elif [[ -d "$HOME/Library/Android/sdk" ]]; then
    export ANDROID_HOME="$HOME/Library/Android/sdk"
  fi
fi
export PATH="${ANDROID_HOME:+$ANDROID_HOME/platform-tools:$PATH}"

run_gradle() {
  (cd "$ANDROID_DIR" && ./gradlew "$@")
}

cmd_test() {
  run_gradle testDebugUnitTest
}

cmd_build() {
  run_gradle assembleDebug
}

cmd_install() {
  cmd_build
  if ! command -v adb >/dev/null 2>&1; then
    echo "adb not found. Set ANDROID_HOME to your Android SDK." >&2
    exit 1
  fi
  adb install -r "$APK_PATH"
  adb shell am start -n "$APP_ID/$MAIN_ACTIVITY"
}

usage() {
  cat <<EOF
Usage: $0 <command>

Commands:
  test     Run JUnit unit tests
  build    Assemble debug APK
  install  Build, install on connected emulator/device, and launch
EOF
}

case "${1:-}" in
  test) cmd_test ;;
  build) cmd_build ;;
  install) cmd_install ;;
  *) usage; exit 1 ;;
esac

#!/usr/bin/env bash
# TAS-1067: App Store / Google Play screenshots from a dev build with fake
# accounts, without the «DEV» ribbon (--dart-define=STORE_SCREENSHOTS=true).
#
#   bash scripts/store_screenshots.sh build-apk
#       dev APK with the store-screenshot define (needs devMapsAndroidKey in
#       android/local.properties). Prints the APK path.
#   bash scripts/store_screenshots.sh android <serial> <out-dir> -- <cmd...>
#       Google Play phone size (1080x1920, 420dpi) and a clean status bar on
#       the emulator, then runs <cmd> (e.g. a Maestro flow that logs in and
#       calls `shot`). Size, density and demo mode are reset on exit, also on
#       failure or Ctrl-C, so the emulator is left as it was.
#   bash scripts/store_screenshots.sh android-shot <serial> <file.png>
#   bash scripts/store_screenshots.sh ios <device-name> <out-dir> -- <cmd...>
#       App Store: iOS Simulator (iPhone 16 Pro Max = 1320x2868 / 6.9",
#       iPhone 11 Pro Max = 1242x2688 / 6.5") with a clean status bar
#       (9:41, full bars), cleared on exit.
#   bash scripts/store_screenshots.sh ios-shot <device-name> <file.png>
#
# Never uploads anything: the files are for the person who uploads them.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ADB="${ADB:-$HOME/Library/Android/sdk/platform-tools/adb}"

die() { echo "store_screenshots: $*" >&2; exit 1; }

cmd="${1:-}"
shift || true

case "$cmd" in
  build-apk)
    grep -q '^devMapsAndroidKey=.\+' "$ROOT/android/local.properties" 2>/dev/null \
      || die "android/local.properties has no devMapsAndroidKey (copy it from another worktree, never print it)"
    cd "$ROOT"
    bash scripts/ci/app_check_debug_define.sh flutter build apk --flavor dev --release \
      --dart-define=ENV=dev --dart-define=STORE_SCREENSHOTS=true \
      --dart-define=GIT_SHA="$(git rev-parse HEAD)"
    echo "$ROOT/build/app/outputs/flutter-apk/app-dev-release.apk"
    ;;

  android)
    serial="${1:?serial}"; out="${2:?out-dir}"; shift 2
    [ "${1:-}" = "--" ] && shift
    mkdir -p "$out"
    reset_android() {
      "$ADB" -s "$serial" shell wm size reset >/dev/null 2>&1 || true
      "$ADB" -s "$serial" shell wm density reset >/dev/null 2>&1 || true
      "$ADB" -s "$serial" shell am broadcast -a com.android.systemui.demo -e command exit >/dev/null 2>&1 || true
    }
    trap reset_android EXIT INT TERM
    "$ADB" -s "$serial" shell wm size 1080x1920
    "$ADB" -s "$serial" shell wm density 420
    "$ADB" -s "$serial" shell settings put global sysui_demo_allowed 1
    demo() { "$ADB" -s "$serial" shell am broadcast -a com.android.systemui.demo "$@" >/dev/null; }
    demo -e command enter
    demo -e command clock -e hhmm 0941
    demo -e command battery -e level 100 -e plugged false
    demo -e command network -e wifi show -e level 4
    demo -e command network -e mobile show -e datatype none -e level 4
    demo -e command notifications -e visible false
    STORE_SHOTS_DIR="$out" STORE_SHOTS_SERIAL="$serial" "$@"
    ;;

  android-shot)
    serial="${1:?serial}"; file="${2:?file}"
    "$ADB" -s "$serial" exec-out screencap -p > "$file"
    echo "saved $file"
    ;;

  ios)
    device="${1:?device name}"; out="${2:?out-dir}"; shift 2
    [ "${1:-}" = "--" ] && shift
    mkdir -p "$out"
    trap 'xcrun simctl status_bar "$device" clear >/dev/null 2>&1 || true' EXIT INT TERM
    xcrun simctl status_bar "$device" override --time "9:41" --batteryState charged \
      --batteryLevel 100 --wifiBars 3 --cellularBars 4 --dataNetwork wifi
    STORE_SHOTS_DIR="$out" STORE_SHOTS_DEVICE="$device" "$@"
    ;;

  ios-shot)
    device="${1:?device name}"; file="${2:?file}"
    xcrun simctl io "$device" screenshot "$file"
    ;;

  *)
    sed -n '2,24p' "$0"
    exit 2
    ;;
esac

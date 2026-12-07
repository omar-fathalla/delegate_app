#!/usr/bin/env bash
# TAS-675: patrol is a dev dependency, it must never ship in the store ipa.
#
# Since Flutter 3.50.1 the plugins are Swift packages, which may be linked
# statically into the app binary, so looking for Frameworks/*patrol* alone is
# not enough. This checks, independently of how the plugins are linked:
#   1. no Patrol framework under Payload/<app>/Frameworks,
#   2. no Patrol symbol (PatrolImpl / PatrolServer) in the app executable,
#   3. if given, the generated plugin Package.swift lists no patrol package.
#
#   bash scripts/ci/check_ipa_no_patrol.sh build/ios/ipa/x.ipa \
#     [ios/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift]
#
# Exit 0 when clean, 1 when Patrol is found, 2 on a bad input.
set -euo pipefail

IPA="${1:?usage: check_ipa_no_patrol.sh <app.ipa> [Package.swift]}"
PKG="${2:-}"
[[ -f "$IPA" ]] || { echo "check_ipa_no_patrol: no such file: $IPA" >&2; exit 2; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Unzip on its own line: under pipefail a failing `unzip | grep` would only
# make the condition false and the check would pass.
unzip -q "$IPA" -d "$WORK/x"
APP="$(find "$WORK/x/Payload" -maxdepth 1 -name '*.app' -type d | head -1)"
[[ -n "$APP" ]] || { echo "check_ipa_no_patrol: no Payload/*.app in $IPA" >&2; exit 2; }
EXE_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Info.plist")"
EXE="$APP/$EXE_NAME"
[[ -f "$EXE" ]] || { echo "check_ipa_no_patrol: no executable $EXE_NAME in $APP" >&2; exit 2; }

FOUND=0
if [[ -d "$APP/Frameworks" ]]; then
  FW="$(find "$APP/Frameworks" -maxdepth 1 -iname '*patrol*' || true)"
  if [[ -n "$FW" ]]; then
    echo "❌ Patrol framework in the ipa: $FW"
    FOUND=1
  fi
fi

# strings on its own line too, so a failure stops the check (set -e).
strings -a "$EXE" > "$WORK/strings.txt"
SYMS="$(grep -E 'PatrolImpl|PatrolServer|patrol_PatrolImpl' "$WORK/strings.txt" | head -5 || true)"
if [[ -n "$SYMS" ]]; then
  echo "❌ Patrol symbols in $EXE_NAME:"
  echo "$SYMS"
  FOUND=1
fi

if [[ -n "$PKG" ]]; then
  if [[ -f "$PKG" ]]; then
    if grep -qi 'patrol' "$PKG"; then
      echo "❌ the generated plugin package lists patrol: $PKG"
      FOUND=1
    fi
  else
    echo "check_ipa_no_patrol: $PKG not found, skipping the Package.swift check"
  fi
fi

if [[ "$FOUND" -ne 0 ]]; then
  exit 1
fi
echo "OK: no Patrol in $(basename "$IPA") (frameworks, $EXE_NAME symbols${PKG:+, Package.swift})"

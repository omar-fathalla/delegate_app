#!/usr/bin/env bash
# TAS-675: check_ipa_no_patrol.sh refuses an ipa with Patrol inside, whether
# it is a framework, symbols linked into the app binary, or a patrol package
# in the generated plugin Package.swift. macOS only (PlistBuddy).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/ci/check_ipa_no_patrol.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# make_ipa <name> <binary text> [framework dir]
make_ipa() {
  local name="$1" bin="$2" fw="${3:-}"
  local d="$TMP/$name"
  mkdir -p "$d/Payload/Runner.app/Frameworks"
  cat > "$d/Payload/Runner.app/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleExecutable</key><string>Runner</string></dict></plist>
EOF
  printf '%s\n' "$bin" > "$d/Payload/Runner.app/Runner"
  [[ -z "$fw" ]] || mkdir -p "$d/Payload/Runner.app/Frameworks/$fw/x"
  [[ -z "$fw" ]] || touch "$d/Payload/Runner.app/Frameworks/$fw/x/f"
  (cd "$d" && zip -qr "$TMP/$name.ipa" Payload)
}

fail() { echo "check_ipa_no_patrol.test: FAIL: $*" >&2; exit 1; }

make_ipa clean 'FirebaseCore GalPlugin flutter_local_notifications' 'FirebaseCore.framework'
make_ipa fw 'FirebaseCore' 'patrol.framework'
make_ipa sym 'FirebaseCore _$s6patrol10PatrolImplC symbol'

echo 'let package = Package(name: "FlutterGeneratedPluginSwiftPackage", dependencies: [.package(name: "gal")])' > "$TMP/Package-clean.swift"
echo 'let package = Package(name: "FlutterGeneratedPluginSwiftPackage", dependencies: [.package(name: "patrol")])' > "$TMP/Package-patrol.swift"

bash "$SCRIPT" "$TMP/clean.ipa" >/dev/null || fail "clean ipa refused"
bash "$SCRIPT" "$TMP/clean.ipa" "$TMP/Package-clean.swift" >/dev/null || fail "clean ipa + package refused"
bash "$SCRIPT" "$TMP/clean.ipa" "$TMP/no-such-Package.swift" >/dev/null || fail "missing Package.swift should be skipped"

if bash "$SCRIPT" "$TMP/fw.ipa" >/dev/null 2>&1; then fail "patrol framework accepted"; fi
if bash "$SCRIPT" "$TMP/sym.ipa" >/dev/null 2>&1; then fail "PatrolImpl symbol accepted"; fi
if bash "$SCRIPT" "$TMP/clean.ipa" "$TMP/Package-patrol.swift" >/dev/null 2>&1; then
  fail "patrol in Package.swift accepted"
fi

# A broken ipa must fail, not pass silently.
echo 'not a zip' > "$TMP/broken.ipa"
if bash "$SCRIPT" "$TMP/broken.ipa" >/dev/null 2>&1; then fail "broken ipa accepted"; fi
if bash "$SCRIPT" "$TMP/missing.ipa" >/dev/null 2>&1; then fail "missing ipa accepted"; fi

echo "check_ipa_no_patrol.test: OK"

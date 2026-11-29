#!/usr/bin/env bash
# TAS-212: check_ipa_entitlements.sh passes only aps-environment=production.
# TAS-418: and appattest-environment=production, each reported on its own.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/ci/check_ipa_entitlements.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

plist() {
  local file="$1" body="$2"
  cat > "$file" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>$body</dict></plist>
EOF
}

ATT='com.apple.developer.devicecheck.appattest-environment'
plist "$TMP/prod.plist" "<key>aps-environment</key><string>production</string><key>$ATT</key><string>production</string>"
plist "$TMP/dev.plist" "<key>aps-environment</key><string>development</string><key>$ATT</key><string>production</string>"
plist "$TMP/none.plist" '<key>application-identifier</key><string>X.com.tashil.delegate</string>'
plist "$TMP/att-missing.plist" '<key>aps-environment</key><string>production</string>'
plist "$TMP/att-dev.plist" "<key>aps-environment</key><string>production</string><key>$ATT</key><string>development</string>"

bash "$SCRIPT" "$TMP/prod.plist" >/dev/null

# Each failing key is named in its own FAIL line.
OUT="$(bash "$SCRIPT" "$TMP/att-dev.plist" 2>&1 || true)"
if [[ "$OUT" != *"FAIL $ATT='development'"* ]]; then
  echo "check_ipa_entitlements.test: FAIL: att-dev.plist did not name $ATT" >&2
  exit 1
fi
if [[ "$OUT" == *"FAIL aps-environment"* ]]; then
  echo "check_ipa_entitlements.test: FAIL: att-dev.plist blamed aps-environment" >&2
  exit 1
fi

for bad in dev none att-missing att-dev; do
  if bash "$SCRIPT" "$TMP/$bad.plist" >/dev/null 2>&1; then
    echo "check_ipa_entitlements.test: FAIL: $bad.plist was accepted" >&2
    exit 1
  fi
done

if bash "$SCRIPT" "$TMP/missing.ipa" >/dev/null 2>&1; then
  echo "check_ipa_entitlements.test: FAIL: missing file was accepted" >&2
  exit 1
fi

echo "check_ipa_entitlements.test: OK"

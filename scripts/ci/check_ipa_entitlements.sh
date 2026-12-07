#!/usr/bin/env bash
# TAS-21 / TAS-212: refuse a store build whose app cannot receive push.
#
# The App Store build of 19 Oct 2026 shipped without `aps-environment`, so no
# iOS user got any push. Run this on the exported .ipa before uploading:
#
#   bash scripts/ci/check_ipa_entitlements.sh build/ios/ipa/Runner.ipa
#
# It also accepts an entitlements .plist directly (used by the test):
#
#   bash scripts/ci/check_ipa_entitlements.sh path/to/entitlements.plist
#
# TAS-418: the App Attest environment must be production too (App Check on
# iOS uses App Attest). Each key is checked and reported on its own.
#
# Exit 0 only when aps-environment == production AND
# com.apple.developer.devicecheck.appattest-environment == production.
# Prints the values found.
set -euo pipefail

INPUT="${1:?usage: check_ipa_entitlements.sh <app.ipa | entitlements.plist>}"
[[ -f "$INPUT" ]] || { echo "check_ipa_entitlements: no such file: $INPUT" >&2; exit 2; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

case "$INPUT" in
  *.ipa)
    unzip -q "$INPUT" -d "$WORK/x"
    APP="$(find "$WORK/x/Payload" -maxdepth 1 -name '*.app' -type d | head -1)"
    [[ -n "$APP" ]] || { echo "check_ipa_entitlements: no Payload/*.app in $INPUT" >&2; exit 2; }
    codesign -d --entitlements :- "$APP" > "$WORK/ent.plist" 2>/dev/null || {
      echo "check_ipa_entitlements: could not read entitlements of $APP (unsigned?)" >&2
      exit 2
    }
    PLIST="$WORK/ent.plist"
    ;;
  *)
    PLIST="$INPUT"
    ;;
esac

STATUS=0
for KEY in aps-environment com.apple.developer.devicecheck.appattest-environment; do
  VALUE="$(/usr/libexec/PlistBuddy -c "Print :$KEY" "$PLIST" 2>/dev/null || true)"
  if [[ "$VALUE" == "production" ]]; then
    echo "check_ipa_entitlements: OK $KEY=production"
  else
    echo "check_ipa_entitlements: FAIL $KEY='${VALUE:-<missing>}' (must be production for the App Store)" >&2
    STATUS=1
  fi
done
exit "$STATUS"

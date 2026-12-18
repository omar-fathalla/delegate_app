#!/usr/bin/env bash
# TAS-698: upload the store build's dSYMs to Crashlytics (prod), so iOS
# crashes are symbolicated. Called by deploy-ios.yml after `flutter build ipa`.
#
#   bash scripts/ci/upload_dsyms.sh [dSYMs dir] [GoogleService-Info.plist]
#
# The last line is always one of:
#   dSYM upload: done via <pod|swiftpm> (<UUIDs>)
#   dSYM upload: skipped (<reason>)          exit 0, nothing to upload with
#   dSYM upload: failed via <source> (<UUIDs>) exit 1, upload-symbols failed
# The workflow step has continue-on-error, so neither stops the release.
#
# upload-symbols: the CocoaPods copy first, else the SwiftPM checkout (the
# plugins are Swift packages since Flutter 3.50.1). Overrides for tests:
#   DSYM_POD_TOOL      path of the pod's upload-symbols
#   DSYM_SEARCH_ROOTS  space-separated dirs to search for the SwiftPM copy
set -euo pipefail

DSYMS="${1:-build/ios/archive/Runner.xcarchive/dSYMs}"
GSP="${2:-ios/config/prod/GoogleService-Info.plist}"
POD_TOOL="${DSYM_POD_TOOL:-ios/Pods/FirebaseCrashlytics/upload-symbols}"
read -r -a ROOTS <<< "${DSYM_SEARCH_ROOTS:-$HOME/Library/Developer/Xcode/DerivedData build/ios}"

skip() {
  echo "::warning::dSYM upload skipped: $1"
  echo "dSYM upload: skipped ($1)"
  exit 0
}

if [[ ! -d "$DSYMS" ]] || [[ -z "$(ls -A "$DSYMS" 2>/dev/null)" ]]; then
  skip "no dSYMs in $DSYMS"
fi
[[ -f "$GSP" ]] || skip "no $GSP"

TOOL="$POD_TOOL"
SOURCE="pod"
if [[ ! -x "$TOOL" ]]; then
  SOURCE="swiftpm"
  TOOL=""
  for ROOT in "${ROOTS[@]}"; do
    [[ -d "$ROOT" ]] || continue
    # -print -quit, not | head -1: no SIGPIPE under pipefail.
    TOOL="$(find "$ROOT" -path '*SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/upload-symbols' \
      -print -quit 2>/dev/null || true)"
    [[ -n "$TOOL" ]] && break
  done
fi
[[ -n "$TOOL" && -x "$TOOL" ]] || skip "no upload-symbols (pod or SwiftPM checkout)"
echo "upload-symbols ($SOURCE): $TOOL"

UUIDS="n/a"
if command -v dwarfdump >/dev/null 2>&1; then
  UUIDS="$(find "$DSYMS" -maxdepth 1 -name '*.dSYM' -exec dwarfdump --uuid {} \; 2>/dev/null \
    | awk '{print $2 " " $NF}' | tr '\n' ' ' || true)"
  UUIDS="${UUIDS% }"
fi
echo "dSYM UUIDs: ${UUIDS:-n/a}"

if "$TOOL" -gsp "$GSP" -p ios "$DSYMS"; then
  echo "dSYM upload: done via $SOURCE (${UUIDS:-n/a})"
else
  echo "::warning::upload-symbols failed"
  echo "dSYM upload: failed via $SOURCE (${UUIDS:-n/a})"
  exit 1
fi

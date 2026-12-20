#!/usr/bin/env bash
# TAS-1084: `dart format` check on the .dart files this change touched, so the
# format TAS-1056 put on lib/ and test/ does not drift back. Only the changed
# files: a whole-repo check would fail every PR for one file somebody forgot.
#   bash scripts/ci/dart_format_changed.sh [<base-ref>]   # default origin/dev
# Compares <base>...HEAD (what HEAD added since it left the base). Generated
# files (*.g.dart, *.freezed.dart, lib/l10n/app_localizations*.dart) are left
# out. Exit 1 lists the files to format. bash 3.2 compatible.
set -euo pipefail
base="${1:-origin/dev}"
if ! changed="$(git diff --name-only --diff-filter=ACMR "$base"...HEAD -- '*.dart')"; then
  echo "dart format: cannot diff against $base (fetch it first)" >&2
  exit 2
fi
files="$(grep -Ev '\.g\.dart$|\.freezed\.dart$|^lib/l10n/app_localizations[^/]*\.dart$' <<<"$changed" || true)"
if [[ -z "$files" ]]; then
  echo "dart format: no changed Dart files vs $base"
  exit 0
fi
echo "dart format: checking $(grep -c . <<<"$files") changed Dart file(s) vs $base"
if ! tr '\n' '\0' <<<"$files" | xargs -0 dart format --output=none --set-exit-if-changed; then
  echo "dart format: the files marked 'Formatted' above need formatting. Run:" >&2
  echo "  dart format $(tr '\n' ' ' <<<"$files")" >&2
  exit 1
fi

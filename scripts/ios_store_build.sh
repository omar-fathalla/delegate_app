#!/usr/bin/env bash
# TAS-751: the one way to build the iOS store ipa by hand on the Mac.
#
# Same steps as .github/workflows/deploy-ios.yml: remove dev-only plugins
# (patrol), build the prod flavor, then refuse the ipa if Patrol is inside it
# or push / App Attest are not production. pubspec.yaml, pubspec.lock and
# ios/Podfile.lock are restored when it ends, and `flutter pub get` puts
# patrol back for the dev / Patrol builds. It never uploads anything.
#
#   bash scripts/ios_store_build.sh                       # ios/ExportOptions.plist (automatic signing)
#   bash scripts/ios_store_build.sh --export-method app-store
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# Grok review on 6290551b: while it builds (~10 min) patrol is gone from this
# tree, so Patrol / flutter test in the same tree would fail. Run it only in
# its own git worktree (like worktrees/ios-release-*), never in the main
# tashil-app checkout that other sessions use.
if [[ "$(git rev-parse --absolute-git-dir)" == "$(cd "$(git rev-parse --git-common-dir)" && pwd)" ]]; then
  echo "❌ run this in a dedicated release worktree, not the main checkout:" >&2
  echo "   git worktree add ../worktrees/ios-release-<version> <ref>" >&2
  exit 1
fi

RESTORE=(pubspec.yaml pubspec.lock ios/Podfile.lock)
if [[ -n "$(git status --porcelain -- "${RESTORE[@]}")" ]]; then
  echo "❌ uncommitted changes in ${RESTORE[*]}; commit or drop them first (this script restores those files)" >&2
  exit 1
fi

restore() {
  git checkout -- "${RESTORE[@]}"
  flutter pub get > /dev/null || echo "⚠️ flutter pub get failed; run it again to bring patrol back" >&2
}
trap restore EXIT

bash scripts/ci/strip_dev_plugins_for_store.sh

if [[ $# -eq 0 ]]; then
  set -- --export-options-plist=ios/ExportOptions.plist
fi
rm -rf build/ios/ipa
flutter build ipa --flavor prod --release --dart-define=ENV=prod "$@"

IPA="$(ls build/ios/ipa/*.ipa | head -1)"
[[ -f "$IPA" ]] || { echo "❌ no ipa in build/ios/ipa" >&2; exit 1; }
bash scripts/ci/check_ipa_no_patrol.sh "$IPA" \
  ios/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift
bash scripts/ci/check_ipa_entitlements.sh "$IPA"
echo "Store ipa ready: $IPA"

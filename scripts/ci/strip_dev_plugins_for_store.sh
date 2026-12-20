#!/usr/bin/env bash
# TAS-751: remove dev-only Flutter plugins before an iOS store build.
#
# Flutter 3.50.1 does not leave dev_dependencies out of iOS release builds
# (flutter_tools/lib/src/flutter_plugins.dart: "iOS and macOS doesn't yet
# support filtering out dev dependencies", flutter#163874). The Runner target
# gets every plugin from flutter_install_all_ios_pods (CocoaPods) or from
# FlutterGeneratedPluginSwiftPackage (Swift Package Manager), so patrol ended
# up inside the 1.15.0 (83) store ipa. Android already drops them.
#
# This edits pubspec.yaml / pubspec.lock of the checkout it runs in, so run it
# only on a throwaway checkout (CI) or through scripts/ios_store_build.sh,
# which restores both files. Run it after `flutter test` (the tests use
# patrol) and before `pod install` / `flutter build ipa`.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

# Dev-only plugins with native iOS code. App code must never import them.
DEV_PLUGINS=(patrol)

for p in "${DEV_PLUGINS[@]}"; do
  if grep -rnE "package:${p}/" lib; then
    echo "❌ lib/ imports package:${p}; a dev-only plugin cannot be removed from the store build" >&2
    exit 1
  fi
done

for p in "${DEV_PLUGINS[@]}"; do
  if grep -qE "^  ${p}:" pubspec.yaml; then
    echo "Removing dev-only plugin ${p} from this checkout"
    flutter pub remove "${p}"
  else
    echo "${p} is not in pubspec.yaml, nothing to remove"
  fi
done

# The plugin list Flutter writes for CocoaPods / SPM must not name them now.
DEPS=".flutter-plugins-dependencies"
[[ -f "$DEPS" ]] || flutter pub get
for p in "${DEV_PLUGINS[@]}"; do
  if grep -q "\"name\":\"${p}\"" "$DEPS"; then
    echo "❌ ${p} is still listed in ${DEPS}" >&2
    exit 1
  fi
done

# Any other dev-only plugin with iOS code would ship in the store ipa too
# (check_ipa_no_patrol.sh only knows patrol). Add it to DEV_PLUGINS.
LEFT="$(ruby -rjson -e '
  deps = JSON.parse(File.read(ARGV[0]))
  ios = (deps.dig("plugins", "ios") || [])
  puts ios.select { |p| p["dev_dependency"] == true }.map { |p| p["name"] }.join(" ")
' "$DEPS")"
if [[ -n "$LEFT" ]]; then
  echo "❌ dev-only iOS plugins still in the store build: ${LEFT} (add them to DEV_PLUGINS)" >&2
  exit 1
fi
echo "OK: dev-only plugins removed (${DEV_PLUGINS[*]})"

#!/usr/bin/env bash
# TAS-1031: run a dev build command with the fixed tashil-dev App Check debug
# token. This script never prints the value and never puts it in plain text on
# the command line (it goes in through a private temp file).
#
# Where the value still ends up (all local, never commit or share them):
# - Flutter base64-encodes every define into DART_DEFINES: it stays in the
#   gitignored ios/Flutter/Generated.xcconfig and flutter_export_environment.sh,
#   and is on the Gradle / xcodebuild command line, so a `-v` / `--verbose`
#   build log contains it (base64). Keep verbose logs of these builds out of
#   Linear, PRs and shared artifacts.
# - The built app (APK / .app) contains it: an APK from these builds must not
#   be attached to a ticket or sent to anyone.
# - The Firebase debug provider itself prints the token to logcat / the Xcode
#   console on every launch (SDK behaviour, also before TAS-1031).
#
#   bash scripts/ci/app_check_debug_define.sh flutter build apk --flavor dev --dart-define=ENV=dev
#   bash scripts/ci/app_check_debug_define.sh flutter run --flavor dev --dart-define=ENV=dev
#
# Reads the token from $APP_CHECK_DEBUG_TOKEN_FILE (default
# ~/.tashil-admin-dev-appcheck-debug.local, outside git), writes it to a
# mode-600 JSON file in a private temp dir, appends
# --dart-define-from-file=<that file> to the command, runs it, and deletes the
# file. The app reads it as APP_CHECK_DEBUG_TOKEN on dev builds only
# (lib/core/services/app_check_bootstrap.dart, appCheckDebugToken).
#
# The command runs unchanged (the SDK then makes its own random token, as
# before TAS-1031) when: the file is missing or empty, its content does not
# look like a token, or the command is a prod build (ENV=prod / --flavor prod).
#
# Never use it for scripts/android_dev_distribute.sh: that APK leaves the Mac
# (Firebase App Distribution), and the token must not (TAS-1031 review).
#
# Revoke: Firebase console > tashil-dev > App Check > Apps > (Android / iOS /
# Web dev app) > Manage debug tokens > delete
# "TAS-1031 fixed dev token (emulators/simulators)".
set -euo pipefail

if [[ $# -eq 0 ]]; then
  echo "usage: $0 <command> [args...]" >&2
  exit 2
fi

token_file="${APP_CHECK_DEBUG_TOKEN_FILE:-$HOME/.tashil-admin-dev-appcheck-debug.local}"

_acd_note() { echo "app_check_debug_define: $*" >&2; }

_acd_is_prod() {
  local prev="" a
  for a in "$@"; do
    case "$a" in
      --dart-define=ENV=prod | ENV=prod | --flavor=prod) return 0 ;;
    esac
    if [[ "$prev" == "--flavor" && "$a" == "prod" ]]; then return 0; fi
    prev="$a"
  done
  return 1
}

if _acd_is_prod "$@"; then
  _acd_note "prod build: running without the dev token"
  exec "$@"
fi

if [[ ! -s "$token_file" ]]; then
  _acd_note "no token file ($token_file): running without the fixed dev token"
  exec "$@"
fi

# Read without echoing; strip whitespace / newlines.
token="$(tr -d '[:space:]' <"$token_file")"
# A debug token is a UUID. Anything else (and any quote or backslash, which
# would break the JSON) is refused so the file can never inject other defines.
if [[ ! "$token" =~ ^[A-Za-z0-9-]{16,128}$ ]]; then
  unset token
  _acd_note "token file content is not a token: running without the fixed dev token"
  exec "$@"
fi

old_umask="$(umask)"
umask 077
tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/tashil-appcheck.XXXXXX")"
umask "$old_umask"
cleanup() { rm -rf "$tmp_dir"; }
trap cleanup EXIT INT TERM
define_file="$tmp_dir/app_check_debug.json"
# TAS-1149: the map on the photo stamp needs a Geoapify key; without the file
# the stamp has no map.
maps_file="${GEOAPIFY_KEY_FILE:-$HOME/.tashil-geoapify.local}"
maps_key=""
if [[ -s "$maps_file" ]]; then maps_key="$(tr -d '[:space:]' <"$maps_file")"; fi
if [[ "$maps_key" =~ ^[A-Za-z0-9]{16,64}$ ]]; then
  printf '{"APP_CHECK_DEBUG_TOKEN":"%s","GEOAPIFY_KEY":"%s"}\n' \
    "$token" "$maps_key" >"$define_file"
else
  printf '{"APP_CHECK_DEBUG_TOKEN":"%s"}\n' "$token" >"$define_file"
fi
chmod 600 "$define_file"
unset token maps_key

_acd_note "fixed dev token passed with --dart-define-from-file (value not printed)"
set +e
"$@" "--dart-define-from-file=$define_file"
status=$?
set -e
exit "$status"

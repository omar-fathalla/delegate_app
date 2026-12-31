#!/usr/bin/env bash
# TAS-1031: scripts/ci/app_check_debug_define.sh passes the fixed dev App Check
# token only through a private --dart-define-from-file, never prints it, skips
# prod builds, and is never wired into the App Distribution build.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HELPER="$ROOT/scripts/ci/app_check_debug_define.sh"
[[ -f "$HELPER" ]]

work="$(mktemp -d "${TMPDIR:-/tmp}/acd-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT

fail() { echo "app_check_debug_define.test: FAIL: $*" >&2; exit 1; }

# Fake build command: records its args, and the define file (content + mode)
# while it still exists.
fake="$work/fake-build.sh"
cat >"$fake" <<'EOF'
#!/usr/bin/env bash
out="$FAKE_OUT"
: >"$out.args"
for a in "$@"; do printf '%s\n' "$a" >>"$out.args"; done
for a in "$@"; do
  case "$a" in
    --dart-define-from-file=*)
      f="${a#--dart-define-from-file=}"
      cat "$f" >"$out.content"
      stat -f '%Lp' "$f" 2>/dev/null >"$out.mode" || stat -c '%a' "$f" >"$out.mode"
      printf '%s\n' "$f" >"$out.path" ;;
  esac
done
exit "${FAKE_RC:-0}"
EOF
chmod +x "$fake"

token="0f0e0d0c-1111-2222-3333-444455556666"
printf '%s\n' "$token" >"$work/token"

run() {
  # run <label> <token file> <args...>; output of the helper in $work/<label>.log
  local label="$1" file="$2"
  shift 2
  rm -f "$work/$label".*
  set +e
  FAKE_OUT="$work/$label" APP_CHECK_DEBUG_TOKEN_FILE="$file" \
    GEOAPIFY_KEY_FILE="${MAPS_FILE:-$work/no-maps-key}" \
    bash "$HELPER" "$fake" "$@" >"$work/$label.log" 2>&1
  echo $? >"$work/$label.rc"
  set -e
}

# 1. Valid token: appended as a define file, JSON with the token, mode 600,
#    deleted afterwards, value never in the helper's output.
run ok "$work/token" build apk --flavor dev --dart-define=ENV=dev
[[ "$(cat "$work/ok.rc")" == 0 ]] || fail "ok: exit $(cat "$work/ok.rc")"
grep -qx -- '--dart-define-from-file=.*app_check_debug.json' "$work/ok.args" || fail "ok: no define file arg"
[[ "$(head -1 "$work/ok.args")" == build ]] || fail "ok: original args changed"
[[ "$(cat "$work/ok.content")" == "{\"APP_CHECK_DEBUG_TOKEN\":\"$token\"}" ]] || fail "ok: wrong JSON"
[[ "$(cat "$work/ok.mode")" == 600 ]] || fail "ok: define file mode $(cat "$work/ok.mode")"
[[ ! -e "$(cat "$work/ok.path")" ]] || fail "ok: define file not deleted"
[[ ! -e "$(dirname "$(cat "$work/ok.path")")" ]] || fail "ok: temp dir not deleted"
if grep -q "$token" "$work/ok.log" "$work/ok.args"; then fail "ok: token printed / on the command line"; fi

# 1b. TAS-1149: the Geoapify key goes in the same private file, never printed;
#     content that is not a key is left out.
maps_key="abcdef0123456789abcdef0123456789"
printf '%s\n' "$maps_key" >"$work/maps"
MAPS_FILE="$work/maps" run maps "$work/token" build apk --flavor dev
[[ "$(cat "$work/maps.content")" == "{\"APP_CHECK_DEBUG_TOKEN\":\"$token\",\"GEOAPIFY_KEY\":\"$maps_key\"}" ]] \
  || fail "maps: wrong JSON"
if grep -q "$maps_key" "$work/maps.log" "$work/maps.args"; then fail "maps: key printed"; fi
printf '%s\n' 'x","ENV":"prod' >"$work/badmaps"
MAPS_FILE="$work/badmaps" run badmaps "$work/token" build apk --flavor dev
[[ "$(cat "$work/badmaps.content")" == "{\"APP_CHECK_DEBUG_TOKEN\":\"$token\"}" ]] \
  || fail "badmaps: file content used"

# 2. Exit status of the build is kept.
FAKE_RC=7 run rc "$work/token" build apk --flavor dev
[[ "$(cat "$work/rc.rc")" == 7 ]] || fail "rc: exit $(cat "$work/rc.rc"), want 7"

# 3. No token file: command unchanged.
run missing "$work/nope" build apk --flavor dev --dart-define=ENV=dev
[[ "$(cat "$work/missing.rc")" == 0 ]] || fail "missing: exit"
if grep -q -- '--dart-define-from-file' "$work/missing.args"; then fail "missing: define added"; fi

# 4. Content that is not a token (JSON injection attempt): command unchanged.
printf '%s\n' 'x","ENV":"prod' >"$work/bad"
run bad "$work/bad" build apk --flavor dev
if grep -q -- '--dart-define-from-file' "$work/bad.args"; then fail "bad: define added"; fi
if grep -q 'ENV' "$work/bad.log"; then fail "bad: file content printed"; fi

# 5. Prod builds never get the dev token (every spelling).
for spec in "--flavor prod" "--flavor=prod" "--dart-define=ENV=prod"; do
  # shellcheck disable=SC2086
  run prod "$work/token" build apk $spec
  if grep -q -- '--dart-define-from-file' "$work/prod.args"; then fail "prod ($spec): define added"; fi
done

# 6. The App Distribution build must not use the helper (the APK leaves the Mac).
if grep -q 'app_check_debug_define' "$ROOT/scripts/android_dev_distribute.sh"; then
  fail "android_dev_distribute.sh uses the dev token helper"
fi

# 7. The dev builds that stay on the Mac do use it.
for f in scripts/ci/jobs.sh scripts/patrol_run_dev_integration.sh; do
  grep -q 'app_check_debug_define.sh' "$ROOT/$f" || fail "$f does not pass the dev token"
done
[[ "$(grep -c 'app_check_debug_define.sh' "$ROOT/scripts/ci/jobs.sh")" -ge 3 ]] \
  || fail "jobs.sh: android-dev-build, mac-gate ios-install and apk must all use the helper"

echo "app_check_debug_define.test: OK"

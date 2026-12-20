#!/usr/bin/env bash
# TAS-1047: android_dev_distribute_guard.test.sh pulls bash:3.2 with a local
# image check, a mirror, retries, and skips only on Docker Hub rate limits.
# Uses a fake `docker` on PATH; no daemon or network needed.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GUARD="$ROOT/test/scripts/android_dev_distribute_guard.test.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/tas1047.XXXXXX")"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/bin"
cat >"$work/bin/docker" <<'SHIM'
#!/usr/bin/env bash
echo "$*" >>"$SHIM_LOG"
case "$1" in
  info) exit 0 ;;
  image) [[ "$SHIM_MODE" == present ]] && exit 0 || exit 1 ;;
  tag) exit 0 ;;
  pull)
    case "$SHIM_MODE" in
      ratelimit) echo "toomanyrequests: 429 Too Many Requests" >&2; exit 1 ;;
      manifest) echo "manifest unknown" >&2; exit 1 ;;
      mirror-ok) [[ "$3" == mirror.gcr.io/* ]] && exit 0; exit 1 ;;
    esac ;;
  run)
    # Drop docker flags up to the image, map /repo to the checkout, run host bash.
    shift; while [[ "$1" != bash:3.2 ]]; do shift; done; shift; shift
    cd "$SHIM_ROOT"; PATH="${PATH//\/repo\//$SHIM_ROOT/}"
    exec bash "${@//\/repo/$SHIM_ROOT}" ;;
esac
exit 1
SHIM
chmod +x "$work/bin/docker"

run_case() {
  local mode="$1"
  : >"$work/log"
  set +e
  SHIM_MODE="$mode" SHIM_LOG="$work/log" SHIM_ROOT="$ROOT" BASH32_PULL_DELAYS="0 0" \
    PATH="$work/bin:$PATH" bash "$GUARD" >"$work/out" 2>&1
  rc=$?
  set -e
}

fail() { echo "android_dev_distribute_guard_docker_pull: FAIL: $*" >&2; cat "$work/out" >&2; exit 1; }

run_case ratelimit
[[ $rc -eq 0 ]] || fail "429 on every pull should skip with exit 0 (got $rc)"
grep -q '::warning::' "$work/out" || fail "429 skip should print ::warning::"
[[ $(grep -c '^pull' "$work/log") -eq 6 ]] || fail "expected 3 mirror + 3 hub pulls, got $(grep -c '^pull' "$work/log")"

run_case manifest
[[ $rc -ne 0 ]] || fail "non-429 pull error must fail"

run_case mirror-ok
[[ $rc -eq 0 ]] || fail "mirror pull should succeed (got $rc)"
grep -q '^tag mirror.gcr.io/library/bash:3.2 bash:3.2' "$work/log" || fail "mirror image should be tagged bash:3.2"
grep -q 'bash 3.2 suite skipped' "$work/out" && fail "suite must run after a mirror pull"

run_case present
[[ $rc -eq 0 ]] || fail "local image should run the suite (got $rc)"
grep -q '^pull' "$work/log" && fail "no pull expected when the image is present"
grep -q '^run ' "$work/log" || fail "bash 3.2 suite should run"

echo "android_dev_distribute_guard_docker_pull: OK"

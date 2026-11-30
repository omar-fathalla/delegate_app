#!/usr/bin/env bash
# TAS-615: emulators_exec.sh keeps its emulator jars in a folder of its own
# pin, and the cloud-agent prewarm reads the same pin and warms the same
# folder. No emulator or network needed: firebase-tools is replaced by a stub.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# 1. One pin, x.y.z, and no other hard-coded firebase-tools version.
pins="$(grep -c '^FIREBASE_TOOLS_PIN="[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*"$' "$ROOT/scripts/emulators_exec.sh" || true)"
[[ "$pins" == 1 ]] || fail "want exactly one FIREBASE_TOOLS_PIN=\"x.y.z\" line, got $pins"
pin="$(sed -n 's/^FIREBASE_TOOLS_PIN="\(.*\)"$/\1/p' "$ROOT/scripts/emulators_exec.sh")"
if grep -n 'firebase-tools@[0-9]' "$ROOT/scripts/emulators_exec.sh"; then
  fail "a second hard-coded firebase-tools version in emulators_exec.sh"
fi
echo "ok: one pin ($pin)"

# 2. The cloud-agent prewarm reads the same pin.
eval "$(sed -n '/^read_firebase_tools_version()/,/^}/p' "$ROOT/.cursor/cloud-agent-install.sh")"
got="$(cd "$ROOT" && read_firebase_tools_version)"
[[ "$got" == "$pin" ]] || fail "cloud-agent-install reads pin '$got', want '$pin'"
echo "ok: cloud agent reads the same pin"

# 3. emulators_exec.sh hands firebase-tools a per-version jar folder.
stub="$tmp/firebase-stub.sh"
cat > "$stub" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "${FIREBASE_EMULATORS_PATH:-unset}" > "$STUB_OUT"
STUB
chmod +x "$stub"
run_exec() {
  (cd "$ROOT" && HOME="$tmp/home" STUB_OUT="$tmp/out" FIREBASE_TOOLS_BIN="$stub" \
    bash scripts/emulators_exec.sh --only firestore "true" >/dev/null 2>&1)
}
mkdir -p "$tmp/home"
( unset FIREBASE_EMULATORS_PATH; run_exec ) || fail "emulators_exec.sh with the stub failed"
want="$tmp/home/.cache/firebase/emulators-$pin"
[[ "$(cat "$tmp/out")" == "$want" ]] || fail "FIREBASE_EMULATORS_PATH '$(cat "$tmp/out")', want '$want'"
[[ -d "$want" ]] || fail "$want not created"
echo "ok: per-version folder $want"

# 4. An explicit FIREBASE_EMULATORS_PATH is kept.
FIREBASE_EMULATORS_PATH="$tmp/custom" run_exec || fail "emulators_exec.sh with a custom path failed"
[[ "$(cat "$tmp/out")" == "$tmp/custom" ]] || fail "custom FIREBASE_EMULATORS_PATH not kept"
echo "ok: explicit FIREBASE_EMULATORS_PATH kept"

# 5. The prewarm defaults to the same folder.
grep -q 'cache_dir="${FIREBASE_EMULATORS_PATH:-$HOME/.cache/firebase/emulators-${tools_version}}"' \
  "$ROOT/.cursor/cloud-agent-install.sh" || fail "cloud-agent-install cache_dir is not the per-version folder"
[[ "$(grep -c 'FIREBASE_EMULATORS_PATH="$cache_dir" npx' "$ROOT/.cursor/cloud-agent-install.sh")" == 2 ]] \
  || fail "setup:emulators:* not pointed at cache_dir"
echo "ok: prewarm uses the same folder"
echo "PASS emulator_cache_dir"

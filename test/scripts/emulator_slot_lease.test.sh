#!/usr/bin/env bash
# TAS-617: a local emulator slot is leased (scripts/ci/lease.sh) before its
# ports are checked, so two sessions starting at the same moment never take
# the same slot (the second one used to die with EADDRINUSE). No emulator
# needed: firebase is a stub. Leases live in a private folder for this run.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }

for v in LOCAL_CI_FIRESTORE_PORT LOCAL_CI_FIRESTORE_HUB_PORT LOCAL_CI_AUTH_PORT LOCAL_CI_STORAGE_PORT \
  LOCAL_CI_FUNCTIONS_PORT LOCAL_CI_LOGGING_PORT LOCAL_CI_FIRESTORE_WEBSOCKET_PORT \
  EMULATOR_PORT_LEASE GITHUB_ACTIONS; do unset "$v"; done
SCRATCH="$(mktemp -d "${TMPDIR:-/tmp}/emu-lease.XXXXXX")"
export CI_LEASE_ROOT="$SCRATCH/leases"
POOL="$CI_LEASE_ROOT/emulator-local"
pids=""
cleanup() {
  local p
  for p in $pids; do kill -9 "$p" 2>/dev/null || true; done
  chmod -R u+w "$SCRATCH" 2>/dev/null || true
  rm -rf "$SCRATCH"
  return 0
}
trap cleanup EXIT

# shellcheck disable=SC1091
source "$ROOT/scripts/emulator_ports.env.sh"

leases() { ls "$POOL" 2>/dev/null | tr '\n' ' ' | sed 's/ $//'; }
hold_port() {
  python3 -c "import socket,time; s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(('127.0.0.1', $1)); s.listen(1); time.sleep(60)" &
  pids="$pids $!"
  for _ in $(seq 1 20); do lsof -nP -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1 && return 0; sleep 0.2; done
  fail "could not hold port $1"
}
set_mtime_ago() { python3 -c "import os,sys,time; t=time.time()-int(sys.argv[2]); os.utime(sys.argv[1],(t,t))" "$1" "$2"; }

# 1. pick leases the slot; release frees it; a second pick reuses it.
emulator_pick_local_slot || fail "no free local slot"
F="${EMULATOR_PORT_SLOT_USED##*:}"
[[ "$EMULATOR_PORT_LEASE" == "$F" && -d "$POOL/$F" ]] || fail "slot $F not leased (lease '$EMULATOR_PORT_LEASE', pool '$(leases)')"
read -r owner _ <"$POOL/$F/owner"
[[ "$owner" == "$$" ]] || fail "lease owner $owner, want $$"
emulator_release_local_slot
[[ ! -d "$POOL/$F" ]] || fail "release left $POOL/$F"
emulator_pick_local_slot || fail "no slot after release"
[[ "${EMULATOR_PORT_SLOT_USED##*:}" == "$F" ]] || fail "after release got $EMULATOR_PORT_SLOT_USED, want slot $F"
echo "ok: slot $F leased, released and taken again"

# 2. a second pick in the same process frees the first lease (no leak).
emulator_pick_local_slot || fail "second pick failed"
[[ "$(leases)" == "$EMULATOR_PORT_LEASE" ]] || fail "leases after two picks: '$(leases)', want only '$EMULATOR_PORT_LEASE'"
emulator_release_local_slot
[[ -z "$(leases)" ]] || fail "leases left: $(leases)"
echo "ok: picking twice keeps one lease"

# 3. a slot whose port is held WITHOUT a lease is skipped (no endless loop).
emulator_use_slot 30000 "$F"
hold_port "$LOCAL_CI_FIRESTORE_HUB_PORT"
emulator_pick_local_slot || fail "no slot next to the busy one"
[[ "${EMULATOR_PORT_SLOT_USED##*:}" != "$F" ]] || fail "took slot $F with its port busy"
[[ ! -d "$POOL/$F" ]] || fail "lease of the busy slot $F was kept"
G="${EMULATOR_PORT_SLOT_USED##*:}"
emulator_release_local_slot
for p in $pids; do kill -9 "$p" 2>/dev/null || true; wait "$p" 2>/dev/null || true; done; pids=""
echo "ok: busy port without a lease skipped ($F -> $G)"

# 4. a slot leased by another live process is skipped even with free ports.
sleep 60 & live=$!; pids="$pids $live"
mkdir -p "$POOL/$F"; printf '%s %s %s %s\n' "$live" "$(id -un)" "$(date +%s)" other >"$POOL/$F/owner"
emulator_pick_local_slot || fail "no slot next to the leased one"
[[ "${EMULATOR_PORT_SLOT_USED##*:}" != "$F" ]] || fail "took slot $F leased by pid $live"
emulator_release_local_slot
kill -9 "$live" 2>/dev/null || true; wait "$live" 2>/dev/null || true
echo "ok: live lease skipped"

# 5. kill -9 of a holder: its lease is stale and the next pick takes the slot.
emulator_pick_local_slot || fail "no slot to take over"
[[ "${EMULATOR_PORT_SLOT_USED##*:}" == "$F" ]] || fail "dead owner's slot $F not reaped (got $EMULATOR_PORT_SLOT_USED)"
emulator_release_local_slot
bash -c "source '$ROOT/scripts/emulator_ports.env.sh'; emulator_pick_local_slot; echo \$EMULATOR_PORT_LEASE >'$SCRATCH/held'; sleep 60" &
holder=$!; pids="$pids $holder"
for _ in $(seq 1 25); do [[ -s "$SCRATCH/held" ]] && break; sleep 0.2; done
H="$(cat "$SCRATCH/held")"
kill -9 "$holder"; wait "$holder" 2>/dev/null || true
[[ -d "$POOL/$H" ]] || fail "killed holder left no lease to reap"
emulator_pick_local_slot || fail "no slot after kill -9"
[[ "${EMULATOR_PORT_SLOT_USED##*:}" == "$H" ]] || fail "stale lease $H not reaped (got $EMULATOR_PORT_SLOT_USED)"
emulator_release_local_slot
echo "ok: lease of a kill -9'd holder is reaped"

# 6. a lease folder without owner: busy for 10 s, then reaped.
mkdir "$POOL/7"
_ci_lease_reap_if_stale "$POOL/7" && fail "fresh lease without owner was reaped"
set_mtime_ago "$POOL/7" 30
_ci_lease_reap_if_stale "$POOL/7" || fail "old lease without owner was kept"
[[ ! -e "$POOL/7" ]] || fail "reaped lease 7 still there"
echo "ok: owner-less lease waits 10 s"

# 7. reap race: the lease is re-taken between reading the dead owner and the
#    move; it is given back whole, never nested, and no *.stale.* is left.
mkdir "$POOL/8"; printf '%s %s %s %s\n' 999999 test "$(date +%s)" dead >"$POOL/8/owner"
(
  _ci_lease_alive() { printf '%s %s %s %s\n' "$$" test "$(date +%s)" new >"$POOL/8/owner"; return 1; }
  _ci_lease_reap_if_stale "$POOL/8" && exit 1
  exit 0
) || fail "re-taken lease reported as reaped"
read -r owner _ <"$POOL/8/owner" || fail "re-taken lease lost its owner"
[[ "$owner" == "$$" ]] || fail "re-taken lease owner $owner, want $$"
[[ -z "$(find "$POOL/8" -mindepth 1 -type d)" ]] || fail "folder nested inside lease 8"
[[ -z "$(ls -d "$POOL"/*.stale.* 2>/dev/null)" ]] || fail "stale folder left: $(ls -d "$POOL"/*.stale.*)"
rm -rf "$POOL/8"
mkdir "$POOL/3.stale.1"; printf '%s %s %s %s\n' 999999 test "$(date +%s)" x >"$POOL/3.stale.1/owner"
[[ "$(ci_lease_status emulator-local)" != *stale* ]] || fail "ci_lease_status lists a stale folder"
rm -rf "$POOL/3.stale.1"
# A half-reaped folder older than a minute is swept on the next lease.
mkdir "$POOL/4.stale.1"; set_mtime_ago "$POOL/4.stale.1" 120
ci_lease_try emulator-local 9 sweep || fail "lease 9 not taken"
[[ ! -e "$POOL/4.stale.1" ]] || fail "old stale folder not swept"
ci_lease_release emulator-local 9
[[ "$(stat -c %a "$POOL" 2>/dev/null || stat -f %Lp "$POOL")" == 777 ]] || fail "emulator-local pool is sticky (another user's dead lease could never be reaped)"
echo "ok: reap race gives the lease back; status and the next lease handle stale folders; pool not sticky"

# 7b. a mkdir that returns 0 for a folder that already exists (the uutils
#     mkdir of Ubuntu 26.04 does that when it loses a race to another mkdir,
#     which is how two runs on CI both took slot 1) must not give a second
#     owner the same lease: the owner file is the lock.
(
  mkdir() { command mkdir "$@" 2>/dev/null || [[ -d "${!#}" ]]; }
  CI_LEASE_PID=111 _ci_lease_take emulator-local 6 first || exit 2
  CI_LEASE_PID=222 _ci_lease_take emulator-local 6 second && exit 3
  exit 0
) || fail "second owner took a lease that mkdir said it created (rc $?)"
read -r owner _ <"$POOL/6/owner"
[[ "$owner" == 111 ]] || fail "lease 6 owner $owner, want 111"
rm -rf "$POOL/6"
echo "ok: a mkdir that ignores EEXIST cannot give one lease to two owners"

# 7c. a pool that `-w` calls writable but refuses mkdir (a sandbox) is
#     "cannot write" (2, fallback with a warning), not "busy" (1).
(
  mkdir() { [[ "${!#}" == "$POOL"/* ]] && return 1; command mkdir "$@"; }
  rc=0; ci_lease_try emulator-local 5 sandbox 2>/dev/null || rc=$?
  exit "$rc"
) && rc=0 || rc=$?
[[ "$rc" == 2 ]] || fail "sandboxed pool gave rc $rc, want 2"
echo "ok: a pool that refuses mkdir is 'cannot write', not 'busy'"

# 8. two emulators_exec.sh runs at the same moment get different slots, both
#    pass, and leave no lease and no config behind.
cat >"$SCRATCH/fake-firebase.sh" <<EOF
#!/usr/bin/env bash
# args: emulators:exec --config <cfg> ...
echo "\$3" >>"$SCRATCH/cfgs"
python3 -c "import socket,time; s=socket.socket(); s.bind(('127.0.0.1', \$LOCAL_CI_FIRESTORE_HUB_PORT)); s.listen(1); time.sleep(\${FAKE_SECONDS:-2})"
exit \${FAKE_EXIT:-0}
EOF
chmod +x "$SCRATCH/fake-firebase.sh"
# The picks above exported LOCAL_CI_*; the runs must choose their own slot.
fresh() {
  env -u LOCAL_CI_FIRESTORE_PORT -u LOCAL_CI_FIRESTORE_HUB_PORT -u LOCAL_CI_AUTH_PORT \
    -u LOCAL_CI_STORAGE_PORT -u LOCAL_CI_FUNCTIONS_PORT -u LOCAL_CI_LOGGING_PORT \
    -u LOCAL_CI_FIRESTORE_WEBSOCKET_PORT -u EMULATOR_PORT_SLOT_USED "$@"
}
run() { fresh FIREBASE_TOOLS_BIN="$SCRATCH/fake-firebase.sh" bash "$ROOT/scripts/emulators_exec.sh" --only firestore true; }
run >"$SCRATCH/a.out" 2>&1 & a=$!
run >"$SCRATCH/b.out" 2>&1 & b=$!
wait "$a" || fail "run a failed: $(cat "$SCRATCH/a.out")"
wait "$b" || fail "run b failed: $(cat "$SCRATCH/b.out")"
sa="$(sed -n 's/^emulator ports: slot \([^ ]*\).*/\1/p' "$SCRATCH/a.out")"
sb="$(sed -n 's/^emulator ports: slot \([^ ]*\).*/\1/p' "$SCRATCH/b.out")"
[[ -n "$sa" && -n "$sb" && "$sa" != "$sb" ]] || fail "same or missing slot: a='$sa' b='$sb'"
[[ -z "$(leases)" ]] || fail "leases left after both runs: $(leases)"
while read -r c; do [[ ! -e "$c" ]] || fail "config $c left behind"; done <"$SCRATCH/cfgs"
echo "ok: simultaneous runs took $sa and $sb, nothing left behind"

# 9. a failing command keeps its exit code and still releases the lease.
rc=0; FAKE_EXIT=3 run >"$SCRATCH/c.out" 2>&1 || rc=$?
[[ "$rc" == 3 ]] || fail "exit code $rc, want 3: $(cat "$SCRATCH/c.out")"
[[ -z "$(leases)" ]] || fail "lease left after a failing run: $(leases)"
echo "ok: failing run releases its lease"

# 10. Ctrl-C (SIGINT to the run's process group) releases the lease too.
: >"$SCRATCH/cfgs"
set -m
fresh FAKE_SECONDS=30 FIREBASE_TOOLS_BIN="$SCRATCH/fake-firebase.sh" bash "$ROOT/scripts/emulators_exec.sh" --only firestore true >"$SCRATCH/d.out" 2>&1 &
d=$!
set +m
for _ in $(seq 1 50); do [[ -s "$SCRATCH/cfgs" && -n "$(leases)" ]] && break; sleep 0.2; done
[[ -n "$(leases)" ]] || fail "interrupted run never leased a slot: $(cat "$SCRATCH/d.out")"
kill -INT -- "-$d"
rc=0; wait "$d" || rc=$?
[[ "$rc" != 0 ]] || fail "interrupted run exited 0"
[[ -z "$(leases)" ]] || fail "lease left after Ctrl-C: $(leases)"
while read -r c; do [[ ! -e "$c" ]] || fail "config $c left after Ctrl-C"; done <"$SCRATCH/cfgs"
echo "ok: Ctrl-C releases the lease and removes the config"

# 11. a lease folder that cannot be written: a warning, and the run goes on
#     with the first free slot (no lease), as before TAS-617. A plain file
#     where the root should be, so it holds for root too (containers).
: >"$SCRATCH/ro"
out="$(fresh CI_LEASE_ROOT="$SCRATCH/ro/leases" bash -c "source '$ROOT/scripts/emulator_ports.env.sh'; emulator_pick_local_slot && echo \"picked \$EMULATOR_PORT_SLOT_USED lease='\$EMULATOR_PORT_LEASE'\"" 2>&1)" \
  || fail "pick failed on a read-only lease folder: $out"
[[ "$out" == *"cannot write"* && "$out" == *"picked 30000:"* && "$out" == *"lease=''"* ]] || fail "unexpected read-only output: $out"
echo "ok: read-only lease folder falls back with a warning"

echo "ok: emulator slot lease tests passed"

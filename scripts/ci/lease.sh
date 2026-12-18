#!/usr/bin/env bash
# Shared leases for CI on one Mac: several GitHub runners, local_ci.sh runs and
# AI agents can hold different slots at once, never the same one.
#
# A lease is a directory under $CI_LEASE_ROOT/<pool>/<n> with an `owner`
# file: "<pid> <user> <unix-start> <label>". The owner file, created with
# bash noclobber (O_EXCL), is the atomic step, not mkdir (TAS-617).
# A lease is stale (and taken over) when its pid is gone or it is older than
# CI_LEASE_MAX_AGE seconds.
#
#   source scripts/ci/lease.sh
#   n="$(ci_lease_acquire slot 3 900 "rules@abc123")" || exit 1   # waits up to 900 s
#   ...
#   ci_lease_release slot "$n"
#
#   ci_lease_try <pool> <n> [label]   # one given slot: 0 taken, 1 busy, 2 cannot write
#
# bash 3.2 compatible. Works on macOS and Linux.

# TAS-617: the Mac's shared folder, else a fixed /tmp path on Linux (cloud
# agents). Never ${TMPDIR}: it differs between sessions, so they would not see
# each other's leases.
if [[ -z "${CI_LEASE_ROOT:-}" ]]; then
  if [[ -d /Users/Shared ]]; then
    CI_LEASE_ROOT=/Users/Shared/tashil-ci/leases
  else
    CI_LEASE_ROOT=/tmp/tashil-leases
  fi
fi
CI_LEASE_MAX_AGE="${CI_LEASE_MAX_AGE:-14400}" # 4 h: longer than any job timeout

_ci_lease_dir_init() {
  local pool_dir="$CI_LEASE_ROOT/$1"
  if [[ ! -d "$pool_dir" ]]; then
    mkdir -p "$pool_dir" 2>/dev/null || return 1
  fi
  # Shared between fathalla, delegate-ci and tashil-ci: world-writable + sticky.
  chmod 1777 "$CI_LEASE_ROOT" 2>/dev/null || true
  # TAS-617: emulator-local is shared by local sessions (fathalla) and CI
  # tests on the Mac (delegate-ci). Not sticky, so either user can reap the
  # other's dead lease (the reap renames it, and a sticky pool refuses that
  # for another user's folder: the slot would stay taken for good).
  case "$1" in
    emulator-local) chmod 0777 "$pool_dir" 2>/dev/null || true ;;
    *) chmod 1777 "$pool_dir" 2>/dev/null || true ;;
  esac
  # A real write, not `-w`: access() can say yes inside a sandbox that then
  # refuses the mkdir, and every slot would look busy instead of falling
  # back with a warning (TAS-617).
  local probe="$pool_dir/.probe.$$"
  { mkdir "$probe" && rmdir "$probe"; } 2>/dev/null || return 1
  # Folders a reaper left half way (killed between its mv and rm).
  local s
  for s in "$pool_dir"/*.stale.*; do
    [[ -d "$s" ]] && _ci_lease_reap_if_stale "$s" >/dev/null 2>&1
  done
  return 0
}

_ci_lease_alive() {
  # ps works across users (kill -0 does not: EPERM for other users' pids).
  # Without ps (small Linux images) use /proc; with neither, call it alive
  # rather than reap a live lease (TAS-617).
  if command -v ps >/dev/null 2>&1; then
    ps -p "$1" >/dev/null 2>&1
  elif [[ -d /proc/self ]]; then
    [[ -d "/proc/$1" ]]
  else
    return 0
  fi
}

# mtime in seconds. GNU first: GNU `stat -f` means file-system status and
# prints text; BSD stat has no -c and fails silently.
_ci_lease_mtime() {
  stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0
}

# Returns 0 if the lease dir was stale and is gone (the path is free), 1 if it
# is in use (or could not be taken away).
_ci_lease_reap_if_stale() {
  local d="$1" pid="" user started label now
  [[ -d "$d" ]] || return 1
  now="$(date +%s)"
  case "$(basename "$d")" in
    *.stale.*)
      # Left by a reaper that stopped half way (TAS-617): gone after a minute.
      if (( now - $(_ci_lease_mtime "$d") > 60 )); then rm -rf "$d" 2>/dev/null; fi
      return 0
      ;;
  esac
  if ! read -r pid user started label 2>/dev/null <"$d/owner"; then
    # Owner file not written yet: give the creator 10 s.
    (( now - $(_ci_lease_mtime "$d") > 10 )) || return 1
    pid=""
  elif _ci_lease_alive "$pid" && (( now - started <= CI_LEASE_MAX_AGE )); then
    return 1
  fi
  # TAS-617: move it away first (rename is atomic). In the sticky pool only
  # the lease's own user may rename it, so another user's stale lease is left
  # whole (busy) instead of losing its owner file. Then check the moved owner
  # is still the dead one we read: if someone re-took the lease in between,
  # give it back (folder, then the owner file with noclobber as in
  # _ci_lease_take; never mv a folder onto a path, BSD mv would nest it).
  # Accepted gap: if a third session takes the free path before the
  # give-back, the re-taker loses its lease; that needs a dead lease plus
  # three sessions on one slot in the same instant.
  local moved="$d.stale.$$" mpid=""
  mv "$d" "$moved" 2>/dev/null || return 1
  read -r mpid _ 2>/dev/null <"$moved/owner" || true
  if [[ "$mpid" != "$pid" ]]; then
    if mkdir "$d" 2>/dev/null; then
      ( set -C; cat "$moved/owner" >"$d/owner" ) 2>/dev/null || true
      chmod 0777 "$d" 2>/dev/null || true
    fi
    rm -rf "$moved" 2>/dev/null
    return 1
  fi
  rm -rf "$moved" 2>/dev/null
  [[ ! -e "$d" ]]
}

# Takes lease <n> of an initialised pool. 0 taken, 1 busy.
_ci_lease_take() {
  local pool="$1" n="$2" label="$3" pid="${CI_LEASE_PID:-$$}"
  local d="$CI_LEASE_ROOT/$pool/$n"
  if mkdir "$d" 2>/dev/null || { _ci_lease_reap_if_stale "$d" && mkdir "$d" 2>/dev/null; }; then
    # TAS-617: mkdir alone is not the lock. The uutils mkdir of Ubuntu 26.04
    # (before uutils bf423f3, Aug 2026) returns 0 when it loses the race to
    # another mkdir of the same path, so two sessions both "created" the
    # lease. The owner file is the lock: bash noclobber opens it with
    # O_EXCL (bash itself, no coreutils), so only one session can create it.
    # The loser leaves the folder alone (it is the winner's). It also fails
    # when the folder was reaped away before the owner is written.
    ( set -C; printf '%s %s %s %s\n' "$pid" "$(id -un)" "$(date +%s)" "$label" >"$d/owner" ) 2>/dev/null || return 1
    chmod 0777 "$d" 2>/dev/null || true
    return 0
  fi
  return 1
}

# ci_lease_try <pool> <n> [label]: lease one given slot, no waiting.
#   0 taken, 1 busy (held by a live owner), 2 the pool cannot be written.
ci_lease_try() {
  local pool="$1" n="$2" label="${3:-${CI_JOB:-job}}"
  _ci_lease_dir_init "$pool" || {
    echo "ci_lease: cannot write $CI_LEASE_ROOT/$pool" >&2
    return 2
  }
  _ci_lease_take "$pool" "$n" "$label"
}

# ci_lease_acquire <pool> <size> <wait-seconds> [label]  -> prints slot number
ci_lease_acquire() {
  local pool="$1" size="$2" wait="${3:-0}" label="${4:-${CI_JOB:-job}}"
  local pid="${CI_LEASE_PID:-$$}"
  _ci_lease_dir_init "$pool" || {
    echo "ci_lease: cannot write $CI_LEASE_ROOT/$pool" >&2
    return 2
  }
  local deadline=$(( $(date +%s) + wait )) n announced=0
  while :; do
    n=1
    while (( n <= size )); do
      if CI_LEASE_PID="$pid" _ci_lease_take "$pool" "$n" "$label"; then
        echo "$n"
        return 0
      fi
      n=$((n + 1))
    done
    if (( $(date +%s) >= deadline )); then
      echo "ci_lease: no free $pool lease after ${wait}s" >&2
      ci_lease_status "$pool" >&2
      return 1
    fi
    if (( announced == 0 )); then
      echo "ci_lease: all $size $pool leases busy, waiting (max ${wait}s)" >&2
      announced=1
    fi
    sleep 3
  done
}

# ci_lease_release <pool> <n>  (only releases a lease this pid owns)
ci_lease_release() {
  local d="$CI_LEASE_ROOT/$1/$2" pid rest
  local me="${CI_LEASE_PID:-$$}"
  [[ -d "$d" ]] || return 0
  read -r pid rest 2>/dev/null <"$d/owner" || true
  if [[ "$pid" == "$me" ]]; then
    rm -rf "$d"
  fi
}

ci_lease_status() {
  local pool="$1" d pid user started label
  for d in "$CI_LEASE_ROOT/$pool"/*; do
    [[ -d "$d" ]] || continue
    case "$d" in *.stale.*) continue ;; esac
    if read -r pid user started label 2>/dev/null <"$d/owner"; then
      echo "  $pool/$(basename "$d"): pid=$pid user=$user age=$(( $(date +%s) - started ))s $label"
    fi
  done
}

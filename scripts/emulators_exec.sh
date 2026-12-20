#!/usr/bin/env bash
# Run firebase emulators:exec with generated config + emulator host env (TA-39).
#
# TAS-107: picks a port slot so CI jobs on the shared Mac runners and local
# sessions never fight over 8080/4400/9099 (see scripts/emulator_ports.env.sh).
#   EMULATOR_PORT_SLOT=off  use the plain LOCAL_CI_* defaults (old behaviour)
#   LOCAL_CI_* set          used as given
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/scripts/emulator_ports.env.sh"

# TAS-617: one EXIT trap for everything (a second `trap ... EXIT` would replace
# it): drop the generated config, clear our leftover emulators once firebase
# ran, and only then release the slot lease, since a JVM can keep the ports a
# moment after firebase exits (TAS-111). Ctrl-C goes through it too. No TERM
# trap: bash would hold it until firebase ends; a killed run's lease has a
# dead pid and the next pick reaps it.
CFG=""
FIREBASE_RAN=0
_cleanup() {
  if [[ -n "${CFG}" ]]; then rm -f "${CFG}"; fi
  if (( FIREBASE_RAN )) && ! emulator_ports_free; then
    emulator_kill_orphans_on_ports || true
  fi
  emulator_release_local_slot
}
trap _cleanup EXIT
trap 'exit 130' INT

if [[ "${EMULATOR_PORTS_EXPLICIT}" -eq 0 && "${EMULATOR_PORT_SLOT:-auto}" != "off" ]]; then
  if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
    emulator_use_slot 20000 "$(emulator_runner_slot "${RUNNER_NAME:-}")"
  elif ! emulator_pick_local_slot; then
    echo "emulator ports: no free local slot (30000 + 1..9 x 1000). Holders of slot 1:" >&2
    emulator_use_slot 30000 1
    emulator_ports_busy_report >&2
    exit 1
  fi
  echo "emulator ports: slot ${EMULATOR_PORT_SLOT_USED} (firestore ${LOCAL_CI_FIRESTORE_PORT}, hub ${LOCAL_CI_FIRESTORE_HUB_PORT}, auth ${LOCAL_CI_AUTH_PORT})" >&2
fi

# Fail fast with the holder's details instead of firebase's bare "port taken".
if ! emulator_ports_free; then
  # In CI a busy port on our own runner slot can only be a leftover of an
  # earlier cancelled job: clear orphans first.
  if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
    emulator_kill_orphans_on_ports
  fi
  if ! wait_emulator_ports_free; then
    echo "emulator ports busy; another emulator is using them:" >&2
    emulator_ports_busy_report >&2
    echo "Stop it, or set LOCAL_CI_* to other ports (scripts/kill_stale_emulators.sh lists orphans)." >&2
    exit 1
  fi
fi

emulator_export_hosts

_cfg_base="$(mktemp "${TMPDIR:-/tmp}/firebase-emulator.XXXXXX")"
CFG="${_cfg_base}.json"
mv "${_cfg_base}" "${CFG}"
node "$ROOT/scripts/generate_emulator_firebase_config.js" "$CFG"

# TAS-615: the one firebase-tools pin (.cursor/cloud-agent-install.sh reads
# this line), and an emulator jar folder of its own. Every firebase-tools
# version keeps its jars in ~/.cache/firebase/emulators and, after a download,
# deletes the other versions' Firestore jar there (removeOldFiles), so the
# global `firebase` (brew) or another npx version could pull our jar away just
# as a suite starts. firebase-tools reads only FIREBASE_EMULATORS_PATH for this.
FIREBASE_TOOLS_PIN="14.15.1"
export FIREBASE_EMULATORS_PATH="${FIREBASE_EMULATORS_PATH:-$HOME/.cache/firebase/emulators-${FIREBASE_TOOLS_PIN}}"
mkdir -p "$FIREBASE_EMULATORS_PATH"
FB_TOOLS="${FIREBASE_TOOLS_BIN:-npx --yes firebase-tools@${FIREBASE_TOOLS_PIN}}"
status=0
FIREBASE_RAN=1
# shellcheck disable=SC2086
$FB_TOOLS emulators:exec --config "$CFG" "$@" || status=$?

# TAS-111: firebase sometimes logs "Error stopping Firestore Emulator" and
# leaves the JVM running on our ports; the next step in the same job then
# reuses this slot. _cleanup clears our own leftovers on exit.
exit "${status}"

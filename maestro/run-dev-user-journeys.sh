#!/usr/bin/env bash
# Black-box Maestro user journeys (tashil-dev). No secrets in repo — pass via -e / env.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
LOG_DIR="${TASHIL_MAESTRO_LOG_DIR:-$ROOT/maestro/logs}"
SHORT_SHA="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)"
LOG="${TASHIL_MAESTRO_LOG:-$LOG_DIR/maestro_dev_journeys_${SHORT_SHA}.log}"

: "${TASHIL_MAESTRO_DEV_SECRET:?Set TASHIL_MAESTRO_DEV_SECRET from Project store only}"

mkdir -p "$LOG_DIR"

# TAS-1060: the flows were written and last checked on this Maestro CLI. A
# different version only prints a warning (a small version gap must not stop
# the whole Mac gate); when a journey then fails, look at the version first.
# Bump it in the same PR that moves the Mac to a new Maestro.
MAESTRO_EXPECTED_VERSION="2.13.0"
MAESTRO_INSTALLED_VERSION="$(maestro --version 2>/dev/null | head -n 1 | tr -d '[:space:]' || true)"
MAESTRO_INSTALLED_VERSION="${MAESTRO_INSTALLED_VERSION#cli-}"
if [[ "$MAESTRO_INSTALLED_VERSION" != "$MAESTRO_EXPECTED_VERSION" ]]; then
  echo "maestro: WARNING installed CLI is '${MAESTRO_INSTALLED_VERSION:-missing}', the flows expect ${MAESTRO_EXPECTED_VERSION} (TAS-1060); continuing" | tee -a "$LOG" >&2
fi

if [[ "${TASHIL_CAPTURE_LOGIN_ROLES:-1}" == 1 ]]; then
  bash "$ROOT/scripts/capture-dev-login-roles-screenshot.sh" || true
fi

PHONE="${TASHIL_MAESTRO_DEV_PHONE:-01500000002}"
# TAS-410: 01500000003 is bound to the M31 (TAS-228). Only the M31 logs in
# with it; any other device (simulator, emulator) defaults to seed beta-1, so
# a gate run never steals the M31's binding.
M31_SERIAL="R58R222H6PX"
# TAS-550: when the delegate is in more than one chain, the login asks
# «اختر المؤسسة» and pick-org-delegate.yaml taps this text. Each card shows
# the chain name and the company name below it (organization_selector_sheet.dart).
# - M31 (dlg_dev_test_1): the chain «منظمة تجريبية DEV» (org_dev_test), where
#   seed-delegate-journey-data.js writes the journey data. TAS-561: the
#   company «إنجايزر تجريبي DEV» is on all three of its cards, so it cannot
#   pick one; the seed fills the chain name on the delegate when empty.
# - Seed delegates (beta-1, the gate's alpha-1, beta-4): the chain
#   «Fake Test Organization» (ORG_NAME, hr-web-fake-accounts-lib.js); alpha
#   also has an autoLink copy in «فتح الله (تجريبي)», never the one to pick.
if [[ "${MAESTRO_DEVICE_ID:-}" == "$M31_SERIAL" ]]; then
  DELEGATE_PHONE="01500000003"
  DELEGATE_NID="29901015740919"
  DELEGATE_ORG="منظمة تجريبية DEV"
else
  DELEGATE_PHONE="${TASHIL_MAESTRO_DEV_DELEGATE_PHONE:-01000000018}"
  DELEGATE_NID="${TASHIL_MAESTRO_DEV_DELEGATE_NATIONAL_ID:-00000000000201}"
  DELEGATE_ORG="${TASHIL_MAESTRO_DEV_DELEGATE_ORG:-Fake Test Organization}"
fi
SEED_DELEGATE_ORG="Fake Test Organization"

MARKETING_PHONE="${TASHIL_MAESTRO_DEV_MARKETING_PHONE:-01000000007}"
MAESTRO_ARGS=(
  -e "TASHIL_MAESTRO_DEV_PHONE=${PHONE}"
  -e "TASHIL_MAESTRO_DEV_SECRET=${TASHIL_MAESTRO_DEV_SECRET}"
  -e "TASHIL_MAESTRO_DEV_DELEGATE_PHONE=${DELEGATE_PHONE}"
  -e "TASHIL_MAESTRO_DEV_DELEGATE_NATIONAL_ID=${DELEGATE_NID}"
  -e "TASHIL_MAESTRO_DEV_DELEGATE_ORG=${DELEGATE_ORG}"
  -e "TASHIL_MAESTRO_DEV_MARKETING_PHONE=${MARKETING_PHONE}"
  -e "TASHIL_MAESTRO_DEV_MARKETING_SECRET=${TASHIL_MAESTRO_DEV_MARKETING_SECRET:-}"
  -e "TASHIL_MAESTRO_DEV_BMM_PHONE=${TASHIL_MAESTRO_DEV_BMM_PHONE:-01000006271}"
  -e "TASHIL_MAESTRO_DEV_BMM_SECRET=${TASHIL_MAESTRO_DEV_BMM_SECRET:-}"
)

# TAS-393: the marketing journey needs its own fake account secret; without it
# the flow is skipped with a notice (the gate does not fail on a missing
# optional account).
run_marketing() {
  if [[ -z "${TASHIL_MAESTRO_DEV_MARKETING_SECRET:-}" ]]; then
    echo "maestro: TASHIL_MAESTRO_DEV_MARKETING_SECRET not set, skipping the dev-marketing-* journeys" | tee -a "$LOG"
    return 0
  fi
  local flow
  # Android device: push the fake evidence image so the gallery picker in
  # journey 5 picks it (newest photo), never a personal photo.
  if [[ -n "${MAESTRO_DEVICE_ID:-}" ]] && command -v adb >/dev/null 2>&1 \
      && adb -s "$MAESTRO_DEVICE_ID" get-state >/dev/null 2>&1; then
    adb -s "$MAESTRO_DEVICE_ID" push maestro/assets/tashil-fake-evidence.png \
      /sdcard/Pictures/tashil-fake-evidence-tas393.png >/dev/null
    adb -s "$MAESTRO_DEVICE_ID" shell am broadcast \
      -a android.intent.action.MEDIA_SCANNER_SCAN_FILE \
      -d file:///sdcard/Pictures/tashil-fake-evidence-tas393.png >/dev/null
  fi
  # Reset the journey's fake data (tasks, notifications, penalty, photos):
  # without it a second run the same day finds the tasks finished and the
  # notifications read. A failed reset fails the marketing journeys only.
  if ! (cd functions && node scripts/seed-marketing-journey-data.js --project tashil-dev --apply) 2>&1 | tee -a "$LOG"; then
    FAILED_FLOWS+=("seed-marketing-journey-data.js")
    return 0
  fi
  # Full marketing journey (TAS-393), one file per area so a failure names it.
  for flow in maestro/flows/dev-marketing-[1-5]-*.yaml; do
    run_one "$@" "${MAESTRO_ARGS[@]}" "$flow"
  done
}

# TAS-1140: branches marketing manager (seed-fake-tas627-bmm). Skipped with a
# notice without its secret, like marketing. One login for the 3 files.
run_bmm() {
  if [[ -z "${TASHIL_MAESTRO_DEV_BMM_SECRET:-}" ]]; then
    echo "maestro: TASHIL_MAESTRO_DEV_BMM_SECRET not set, skipping the dev-bmm-* journeys" | tee -a "$LOG"
    return 0
  fi
  local flow seed
  for seed in seed-marketing-journey-data.js seed-bmm-journey-data.js; do
    if ! (cd functions && node "scripts/$seed" --project tashil-dev --apply) 2>&1 | tee -a "$LOG"; then
      FAILED_FLOWS+=("$seed (bmm)")
      return 0
    fi
  done
  for flow in maestro/flows/dev-bmm-[1-3]-*.yaml; do
    run_one "$@" "${MAESTRO_ARGS[@]}" "$flow"
  done
  if ! (cd functions && node scripts/seed-bmm-journey-data.js --project tashil-dev --check) 2>&1 | tee -a "$LOG"; then
    FAILED_FLOWS+=("seed-bmm-journey-data.js --check")
  fi
}

# TAS-410: full delegate journey on the M31 only, where its data lives
# (dlg_dev_test_1 on org_dev_test, company «إنجايزر تجريبي DEV»). Before it: the server callables must
# be deployed (else the app silently falls back to the old direct write), and
# the fake data is reset. Elsewhere only journey 5 (profile, settings, logout).
run_delegate() {
  local flow
  if [[ "${MAESTRO_DEVICE_ID:-}" != "$M31_SERIAL" ]]; then
    # TAS-531: free only the seed delegate this journey logs in with (beta-1,
    # or the gate's alpha account), right before it, so it can log in here
    # and other devices' bindings are left alone.
    reset_seed_delegate --only-phone "$DELEGATE_PHONE"
    run_one "$@" "${MAESTRO_ARGS[@]}" maestro/flows/dev-delegate-5-profile-settings-logout.yaml
    return 0
  fi
  local fn
  for fn in delegateCheckIn delegateCheckOut; do
    if ! gcloud functions describe "$fn" --project tashil-dev --region us-central1 >/dev/null 2>&1; then
      echo "maestro: $fn is not deployed on tashil-dev; the delegate journey would not reach the server" | tee -a "$LOG"
      FAILED_FLOWS+=("$fn not deployed")
      return 0
    fi
  done
  # TAS-638: the seed resets the data first, then prints
  # `skip-journey <n> <reason>` for a journey the account's state would break
  # (an open check-in: 2 and 7; a branch of the chain on the M31: 2). Only
  # those are skipped, and listed as failed with the reason.
  # TAS-638 review: the output goes to the log live (a hung seed shows how
  # far it got) and is kept in a temp file for the skip lines; `timeout`
  # (when the machine has it) stops a seed stuck on Firestore / ADC.
  local seed_out seed_file seed_timeout=()
  seed_file="$(mktemp)"
  if command -v timeout >/dev/null 2>&1; then seed_timeout=(timeout 300); fi
  if ! (cd functions && ${seed_timeout[@]+"${seed_timeout[@]}"} node scripts/seed-delegate-journey-data.js --project tashil-dev --apply) 2>&1 | tee -a "$LOG" "$seed_file"; then
    rm -f "$seed_file"
    FAILED_FLOWS+=("seed-delegate-journey-data.js")
    return 0
  fi
  seed_out="$(cat "$seed_file")"
  rm -f "$seed_file"
  # Journey 10 attaches a task proof from the gallery: the fake image is the
  # newest photo, never a personal one.
  adb -s "$M31_SERIAL" push maestro/assets/tashil-fake-evidence.png \
    /sdcard/Pictures/tashil-fake-evidence-tas410.png >/dev/null
  adb -s "$M31_SERIAL" shell am broadcast \
    -a android.intent.action.MEDIA_SCANNER_SCAN_FILE \
    -d file:///sdcard/Pictures/tashil-fake-evidence-tas410.png >/dev/null
  # Every delegate journey (1-11), in number order.
  local num reason
  while IFS= read -r flow; do
    num="$(basename "$flow" | cut -d- -f3)"
    reason="$(printf '%s\n' "$seed_out" | sed -n "s/^skip-journey ${num} //p" | sed -n 1p)"
    if [[ -n "$reason" ]]; then
      echo "maestro: skipping $flow: $reason" | tee -a "$LOG"
      FAILED_FLOWS+=("$flow (skipped: $reason)")
      continue
    fi
    run_one "$@" "${MAESTRO_ARGS[@]}" "$flow"
  done < <(ls maestro/flows/dev-delegate-[0-9]*-*.yaml | sort -t- -k3,3n)
}

# TAS-531: clear the device binding of one seed delegate (tashil-dev only).
# A phone outside the seed block (01000000xxx) is not a seed account: left
# alone. A failed reset only warns; the journey then shows the real error.
reset_seed_delegate() {
  local value="${*: -1}"
  if [[ "$1" == "--only-phone" && "$value" != 01000000??? ]]; then
    return 0
  fi
  # TAS-550: GOOGLE_CLOUD_PROJECT tells the Admin SDK which project to use;
  # without it the ADC has no project id and the reset failed with a warning.
  (cd functions && GOOGLE_CLOUD_PROJECT=tashil-dev node scripts/hr-web-fake-accounts.js --project tashil-dev \
    --reset-device-bindings "$@" --apply) 2>&1 | tee -a "$LOG" \
    || echo "maestro: warning: could not reset the device binding ($*)" | tee -a "$LOG"
}

# TAS-415 / TAS-434: seed beta-4 journey, on the M31 (or an Android emulator
# where one is allowed; docs/DEV_ENVIRONMENT.md). beta-4 used to be a
# "supervisor delegate"; since TAS-434 it is a plain delegate (Promoter) and
# the journey checks it is treated as one. Only beta-4's binding is reset
# first (TAS-531) so it can log in on this device; other seed delegates and
# the M31's account (not a seed account) are not touched.
run_supervisor_delegate() {
  # User decision 2026-11-28: no Android emulator on the Mac, M31 only. The
  # beta-4 journey runs on the M31 too (beta-4's binding is reset first, so
  # it can log in there; 01500000003 is not a seed account and is kept).
  if [[ "${MAESTRO_DEVICE_ID:-}" != emulator-* && "${MAESTRO_DEVICE_ID:-}" != "$M31_SERIAL" ]]; then
    return 0
  fi
  if ! (cd functions && GOOGLE_CLOUD_PROJECT=tashil-dev node scripts/hr-web-fake-accounts.js --project tashil-dev --reset-device-bindings \
        --only-uid seed-fake-del-beta-4 --apply \
      && node scripts/seed-supervisor-delegate-journey-data.js --project tashil-dev --apply) 2>&1 | tee -a "$LOG"; then
    FAILED_FLOWS+=("seed-supervisor-delegate-journey-data.js")
    return 0
  fi
  local flow
  for flow in maestro/flows/dev-delegate-supervisor-[0-9]*-*.yaml; do
    run_one "$@" "${MAESTRO_ARGS[@]}" \
      -e "TASHIL_MAESTRO_DEV_DELEGATE_PHONE=01000000021" \
      -e "TASHIL_MAESTRO_DEV_DELEGATE_NATIONAL_ID=00000000000204" \
      -e "TASHIL_MAESTRO_DEV_DELEGATE_ORG=${SEED_DELEGATE_ORG}" "$flow"
  done
}

# TAS-414: company supervisor journey (seed-fake-supervisor-alpha, the staff
# account of TASHIL_MAESTRO_DEV_PHONE), on an Android emulator only. One login
# for the 8 files (file 1); the seed resets its own fake data first and the
# check afterwards proves the server wrote the delegate's leave / unbind
# decision notifications in this run (TAS-371) and that no renewal request
# was written.
run_company_supervisor() {
  if [[ "${MAESTRO_DEVICE_ID:-}" != emulator-* ]]; then
    return 0
  fi
  local seed_out start flow
  if ! seed_out="$(cd functions && node scripts/seed-supervisor-journey-data.js --project tashil-dev --apply 2>&1)"; then
    echo "$seed_out" | tee -a "$LOG"
    FAILED_FLOWS+=("seed-supervisor-journey-data.js")
    return 0
  fi
  echo "$seed_out" | tee -a "$LOG"
  start="$(echo "$seed_out" | sed -n 's/^run start //p')"
  for flow in maestro/flows/dev-supervisor-[1-8]-*.yaml; do
    run_one "$@" "${MAESTRO_ARGS[@]}" "$flow"
  done
  if ! (cd functions && node scripts/seed-supervisor-journey-data.js --project tashil-dev --check "$start") 2>&1 | tee -a "$LOG"; then
    FAILED_FLOWS+=("seed-supervisor-journey-data.js --check")
  fi
}

# TAS-410: one failed flow no longer stops the others; the run still fails
# at the end and names every failed flow.
FAILED_FLOWS=()
# TAS-801: each flow writes its Maestro debug output (logs with the typed
# dev secret, screenshots) to its own folder of this run. A passing flow's
# folder is removed; a failing one stays for the investigation. Only this
# run's folders are touched, never ~/.maestro/tests (other sessions share it).
# The run id is always in the path, even with an overridden root, so a
# passing run never removes another run's failed folder.
DEBUG_ROOT="${TASHIL_MAESTRO_DEBUG_ROOT:-$LOG_DIR}/debug-$(date +%Y%m%d-%H%M%S)-$$"
# A failed flow's folder keeps commands-*.json with the typed dev secret.
# Inside the repo it must be git-ignored (maestro/.gitignore: logs/), so a
# later `git add -A` can never commit it; refuse to run otherwise.
if [[ "$DEBUG_ROOT" == "$ROOT"/* ]] &&
  ! git -C "$ROOT" check-ignore -q "$DEBUG_ROOT/flow/commands-x.json"; then
  echo "maestro: $DEBUG_ROOT is inside the repo but not git-ignored; set TASHIL_MAESTRO_DEBUG_ROOT outside it" >&2
  exit 2
fi
run_one() {
  local flow="${*: -1}"
  local dir="$DEBUG_ROOT/$(basename "$flow" .yaml)"
  mkdir -p "$dir"
  if maestro test --debug-output "$dir" "$@" 2>&1 | tee -a "$LOG"; then
    rm -rf -- "${dir:?}"
  else
    FAILED_FLOWS+=("$flow")
    echo "maestro: debug output for $flow kept in $dir" | tee -a "$LOG"
  fi
}

if [[ -n "${MAESTRO_DEVICE_ID:-}" ]]; then
  run_one --device "$MAESTRO_DEVICE_ID" "${MAESTRO_ARGS[@]}" \
    maestro/flows/dev-staff-navigation-logout.yaml
  run_delegate --device "$MAESTRO_DEVICE_ID"
  run_supervisor_delegate --device "$MAESTRO_DEVICE_ID"
  run_company_supervisor --device "$MAESTRO_DEVICE_ID"
  run_marketing --device "$MAESTRO_DEVICE_ID"
  run_bmm --device "$MAESTRO_DEVICE_ID"
else
  run_one "${MAESTRO_ARGS[@]}" maestro/flows/dev-staff-navigation-logout.yaml
  run_delegate
  run_marketing
  run_bmm
fi

if (( ${#FAILED_FLOWS[@]} )); then
  echo "maestro: ${#FAILED_FLOWS[@]} flow(s) failed: ${FAILED_FLOWS[*]}" | tee -a "$LOG"
  exit 1
fi

#!/usr/bin/env bash
# TAS-410: successful check-in + check-out through delegateCheckIn /
# delegateCheckOut, on an Android EMULATOR, as seed beta-1 (never the M31
# account). Puts the GPS inside «Fake Branch Beta», runs the flow, then
# reads the session back from tashil-dev. beta-1 is in several chains, so
# the chain is named like run-dev-user-journeys.sh does (TAS-1086).
#
#   MAESTRO_DEVICE_ID=emulator-5554 bash maestro/run-delegate-geo-checkin.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
DEV="${MAESTRO_DEVICE_ID:?Set MAESTRO_DEVICE_ID to an Android emulator (emulator-NNNN)}"
[[ "$DEV" == emulator-* ]] || { echo "run-delegate-geo-checkin: emulator only (got $DEV)" >&2; exit 1; }
: "${TASHIL_MAESTRO_DEV_SECRET:?Set TASHIL_MAESTRO_DEV_SECRET from Project store only}"

adb -s "$DEV" emu geo fix 31.2002 30.1002 >/dev/null
maestro --device "$DEV" test \
  -e TASHIL_MAESTRO_DEV_DELEGATE_PHONE=01000000018 \
  -e TASHIL_MAESTRO_DEV_DELEGATE_NATIONAL_ID=00000000000201 \
  -e "TASHIL_MAESTRO_DEV_DELEGATE_ORG=${TASHIL_MAESTRO_DEV_DELEGATE_ORG:-Fake Test Organization}" \
  maestro/flows/dev-delegate-geo-checkin.yaml
(cd functions && node scripts/check-delegate-journey-attendance.js --project tashil-dev --delegate seed-fake-del-beta-1)

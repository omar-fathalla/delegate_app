# Maestro (tashil-dev black-box journeys)

Maestro covers **installed dev builds** (`com.tashil.delegate.dev`): login, navigation, profile/settings, logout, and session persist. **No native OS permission dialogs** — those live under `patrol_test/` (Patrol).

## Prerequisites

- Debug-dev build on device or simulator
- [Maestro CLI](https://maestro.mobile.dev/) on `PATH`
- Staff password from Project store (`internal/tashil-dev-test-accounts.txt`) — **never commit**

## User journeys (both login modes)

| Flow | Role segment | Accounts |
| --- | --- | --- |
| `flows/dev-staff-navigation-logout.yaml` | **موظف إداري** | Default phone `01500000002` |
| `flows/dev-delegate-[1-5]-*.yaml` | **مندوب** (TAS-410) | On the M31 only: `01500000003` + fake national ID, data from `functions/scripts/seed-delegate-journey-data.js`. Other devices run journey 5 only, as seed `beta-1` |
| `flows/dev-delegate-geo-checkin.yaml` | **مندوب** (TAS-410) | Android emulator only, seed `beta-1`, `adb emu geo fix` inside the branch: check-in and check-out through `delegateCheckIn` / `delegateCheckOut` |
| `flows/dev-marketing-[1-5]-*.yaml` | **التسويق** (`marketing`, TAS-393): 1 home + notifications, 2 branches, 3 permissions + Private Label, 4 search, 5 tasks + penalties + profile/settings/logout | `TASHIL_MAESTRO_DEV_MARKETING_PHONE` (default `01000000007`) + `TASHIL_MAESTRO_DEV_MARKETING_SECRET`; skipped when the secret is unset. Tabs, search mode, logout |
| `flows/pr215-supervisor-identity-persist.yaml` | Staff + relaunch persist | Same as staff smoke |

```bash
export TASHIL_MAESTRO_DEV_SECRET='<from store>'
# optional: export MAESTRO_DEVICE_ID=<sim UDID>
bash maestro/run-dev-user-journeys.sh
```

Pass `-e` variables explicitly (some Maestro versions ignore shell export alone). See `maestro/env.example`.

## Semantics (ENV=dev only)

- `tashil_main_menu_button` — header menu
- `tashil_profile_phone_value` — profile phone row (staff flows)

Patrol integration tests reuse login helpers in `patrol_test/support/` for **setup only**; journey assertions stay in Maestro YAML here.

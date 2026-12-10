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
| `flows/dev-delegate-[1-11]-*.yaml` | **مندوب** (TAS-410) | On the M31 only: `01500000003` + fake national ID, data from `functions/scripts/seed-delegate-journey-data.js`. Other devices run journey 5 only, as seed `beta-1` |
| `flows/dev-delegate-geo-checkin.yaml` | **مندوب** (TAS-410) | Android emulator only, seed `beta-1`, `adb emu geo fix` inside the branch: check-in and check-out through `delegateCheckIn` / `delegateCheckOut` |
| `flows/dev-delegate-supervisor-[1-3]-*.yaml` | **مندوب مشرف** (TAS-415) | Android emulator only (`MAESTRO_DEVICE_ID=emulator-*`), seed `beta-4` (position Supervisor). The runner resets the seed device bindings and runs `functions/scripts/seed-supervisor-delegate-journey-data.js` first. Checks the «مشرف» badge, the supervisors card, the manager photo report and that no «إضافة جزاء» exists (TAS-424) |
| `flows/dev-supervisor-[1-8]-*.yaml` | **مشرف الشركة / HR** (TAS-414) | Android emulator only, the staff account of `TASHIL_MAESTRO_DEV_PHONE` (`seed-fake-supervisor-alpha`). One login in file 1 with «تذكرني» (`subflows/login-staff-remember.yaml`, TAS-671; `login-staff.yaml` stays without it), files 2-8 keep the session (`subflows/resume-staff-journey.yaml` waits for home, logs in again only if the session is gone), logout in 8. The runner runs `functions/scripts/seed-supervisor-journey-data.js` before (journey-only delegate `seed-fake-tas414-del`, pending leaves and unbinds) and `--check` after (server decision notifications written in this run, no renewal request, and since TAS-424 one ISSUED 1 EGP penalty by the company supervisor from journey 6) |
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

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
| `flows/dev-marketing-[1-5]-*.yaml` | **التسويق** (`marketing`, TAS-393): 1 home + notifications, 2 branches, 3 permissions, 4 search, 5 tasks + penalties + profile/settings/logout | `TASHIL_MAESTRO_DEV_MARKETING_PHONE` (default `01000000007`) + `TASHIL_MAESTRO_DEV_MARKETING_SECRET`; skipped when the secret is unset. Tabs, search mode, logout |
| `flows/dev-bmm-[1-3]-*.yaml` | **مدير تسويق الفروع** (`branches_marketing`, TAS-1140): 1 home + menu + permissions + branches, 2 penalties (first approval stage), 3 menu screens + settings + logout | `TASHIL_MAESTRO_DEV_BMM_PHONE` (default `01000006271`, `seed-fake-tas627-bmm`) + `TASHIL_MAESTRO_DEV_BMM_SECRET`; skipped when the secret is unset. One login with «تذكرني» in file 1. The runner runs `seed-marketing-journey-data.js` and `functions/scripts/seed-bmm-journey-data.js` before, and the latter with `--check` after (saved status of the 3 penalties) |
| `flows/pr215-supervisor-identity-persist.yaml` | Staff + relaunch persist | Same as staff smoke |

```bash
export TASHIL_MAESTRO_DEV_SECRET='<from store>'
# optional: export MAESTRO_DEVICE_ID=<sim UDID>
bash maestro/run-dev-user-journeys.sh
```

Pass `-e` variables explicitly (some Maestro versions ignore shell export alone). See `maestro/env.example`.

## Maestro CLI version (TAS-1060)

The flows are checked on Maestro CLI **2.13.0** (`MAESTRO_EXPECTED_VERSION` in `run-dev-user-journeys.sh`; the single-journey runners `run-delegate-geo-checkin.sh` and `run-pr215-supervisor-identity-persist.sh` do not check it). Another installed version prints a `WARNING` line in the log and the run goes on. When a journey fails after a Maestro upgrade, check that line first. Moving the Mac to a new Maestro: run all journeys on an emulator before and after, then bump the version in the same PR.

## Exploring a new journey with `maestro mcp` (TAS-1060)

`maestro mcp` (Maestro CLI 2.13.0+) starts an MCP server over STDIO so an agent can look at the screen and tap through a new journey, or see which popup (snackbar, permission sheet) blocks a flow (TAS-611, TAS-658, TAS-410).

```bash
# one emulator/simulator with the dev build installed, nothing else
maestro mcp --no-viewer --working-dir maestro
```

- **dev only:** the `com.tashil.delegate.dev` build (`--flavor dev`, `ENV=dev`) and the fake accounts of `TEST-ACCOUNTS.md`. Never a prod build, a prod account or `practice-firebase-72df1`.
- Secrets come from the env files the runner already uses; never paste them into the MCP chat or the YAML.
- A new flow file starts with `appId: com.tashil.delegate.dev` before `---` (checked by `scripts/maestro_check_flow_headers.sh`), takes phones and secrets only through `${...}` env variables, and no MCP debug output or log is committed.
- The MCP is for exploring only. What it finds is saved as a normal YAML flow in `maestro/flows/` (with subflows from `maestro/subflows/`), reviewed like any other flow, and run by `run-dev-user-journeys.sh`. No journey depends on the MCP at run time.
- Use a free emulator with its lock (skill `devices`); the M31 stays for what an emulator cannot do.

## Semantics (ENV=dev only)

- `tashil_main_menu_button` — header menu
- `tashil_profile_phone_value` — profile phone row (staff flows)

Patrol integration tests reuse login helpers in `patrol_test/support/` for **setup only**; journey assertions stay in Maestro YAML here.

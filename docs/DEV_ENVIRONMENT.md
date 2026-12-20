# Dev environment (tashil-dev) runbook

Prod is unchanged: `firebase deploy --only hosting` (default project
`practice-firebase-72df1`) still deploys to site `tashil-hr-test` through the
hosting target `web` in `.firebaserc`. The alias `dev` maps to `tashil-dev`,
where the same target points at site `tashil-dev`.

**Always pass `--project tashil-dev` (or `-P dev`) explicitly for dev work.**
Never deploy dev builds to `practice-firebase-72df1`.

## Warm the CDN after every web deploy (TAS-200)
Right after a Hosting deploy the CDN is empty and the first visitor waits
25-48 s for `main.dart.js` from the origin. Run this right after the deploy,
from the same checkout (it also requests every big file in `build/web`):
```bash
bash scripts/warm_web_cdn.sh https://tashil-dev.web.app     # dev
bash scripts/warm_web_cdn.sh https://hr.sw-point.com        # prod, after the prod deploy
```
It only warms the edge nearest to the machine that runs it.

## Storage bucket
No `bucket` override is needed: the CLI uses each project's default bucket
(`tashil-dev.firebasestorage.app` for dev, the existing bucket for prod).

## Preview channel deploy
```bash
flutter pub get
./scripts/build_web.sh dev        # ENV=dev build + dev Maps key in index.html
firebase hosting:channel:deploy <channel> --project tashil-dev --expires 7d
```
ALWAYS build dev web with `scripts/build_web.sh dev`. A plain
`flutter build web --dart-define=ENV=dev` leaves the prod Maps key in
`index.html`. The script fails if any prod Maps/Places key remains in
`build/web` or the dev Maps key is missing from `index.html`.
Note: a `--dart-define=MAPS_API_KEY=...` override only changes the Dart side;
it does NOT change the key in `index.html`.
Rules / indexes / functions (dev only):
```bash
firebase deploy --only firestore:rules,firestore:indexes,storage --project tashil-dev
(cd functions && npm ci && npm run build)   # no predeploy hook
firebase deploy --only functions:tashil-mobile-notifications:<fn> --project tashil-dev
```

## Referrer step (required for every new preview host)
API key referrer wildcards such as `tashil-dev--*.web.app/*` do **not** match
preview hosts. After the first deploy of a channel, add its exact host
(e.g. `tashil-dev--<channel>-<hash>.web.app/*`) to BOTH dev keys:

- "Browser key (auto created by Firebase)" (Firebase web key)
- "Dev Maps/Places web key" (Maps JavaScript API + Places API)

`gcloud services api-keys update` **replaces** restrictions, so always pass the
full referrer list and every API target in one call. For the Browser key that
means re-passing all its Firebase API targets
(`gcloud services api-keys describe <KEY_ID> --project tashil-dev` first).

### Local web on tashil-dev: use port 8787 (TAS-926, 2026-12-20)
Google API key referrers do **not** support a wildcard port: `localhost:*` and
`http://localhost:*/*` match nothing (checked with curl: `http://localhost:5555/`
→ 403 `ACCESS_DENIED`). The Browser key now also lists the exact entries
`http://localhost:8787/*`, `http://127.0.0.1:8787/*`,
`https://tashil-dev.web.app/*` and `https://tashil-dev.firebaseapp.com/*`.
So run the local web build on port **8787**:
```bash
flutter build web --dart-define=ENV=dev && (cd build/web && python3 -m http.server 8787)
```
A 403 `Permission denied on the service` / `ACCESS_DENIED` on
`identitytoolkit` or `firebaseinstallations` means the key's application
restriction refused the request (wrong referrer, bundle id or package). A
blocked API would say `API_KEY_SERVICE_BLOCKED` instead. After any change wait
1-2 minutes, then check with a fake email: 400 `INVALID_LOGIN_CREDENTIALS`
means the request got through.

Patch the key with the REST API and the **full** restrictions object, so the
API targets are not dropped:
```bash
gcloud services api-keys describe <KEY_ID> --project tashil-dev --format=json > key-before.json
# edit restrictions.browserKeyRestrictions.allowedReferrers in a copy, then:
jq '{restrictions: .restrictions}' key-after.json > patch.json
curl -X PATCH "https://apikeys.googleapis.com/v2/projects/tashil-dev/locations/global/keys/<KEY_ID>?updateMask=restrictions" \
  -H "Authorization: Bearer $(gcloud auth print-access-token)" -H "x-goog-user-project: tashil-dev" \
  -H "Content-Type: application/json" -d @patch.json
```

### iOS key and the reCAPTCHA page (TAS-1018)
The "iOS key (auto created by Firebase)" is limited to the bundle id
`com.tashil.delegate.dev` (prod: `com.tashil.delegate`). Firebase phone auth's
reCAPTCHA fallback page (`tashil-dev.firebaseapp.com/__/auth/handler`) calls
Identity Toolkit with that key from a web page, so it gets 403
`ACCESS_DENIED`. A key takes one kind of application restriction only, so a
referrer cannot be added next to the bundle id. User decision (2026-12-14):
keep the bundle restriction; test phone OTP on a real iPhone (silent push,
TAS-1015). On the iOS simulator OTP sending fails with this 403 by design.

### zsh note
In zsh, flags stored in a string variable are not word-split. Use an array:
```zsh
T=(); for s in identitytoolkit.googleapis.com securetoken.googleapis.com; do T+=(--api-target=service=$s); done
R="localhost:*,127.0.0.1:*,tashil-dev.web.app/*,tashil-dev.firebaseapp.com/*,tashil-dev--<channel>-<hash>.web.app/*"
gcloud services api-keys update <KEY_ID> --project tashil-dev --allowed-referrers="$R" "${T[@]}"
```

## Fake test accounts (tashil-dev only, fictional data)
| Role | Phone | Login |
|---|---|---|
| super-admin | 01500000001 | phone + password |
| supervisor (`supervisor`) | 01500000002 | phone + password |
| delegate | 01500000003 | phone + fake national ID |

Auth test phone numbers +201500000003 / +971500000001 use a fixed code.
Passwords and codes are **not** in the repo; they are kept in the operator's
creds file (`/workspace/tashil-dev-test-accounts.txt`, chmod 600, on the
agent box). Log in at most once per account per smoke run (lockout).

### Delegates and device binding (TAS-228)
A delegate is bound to the first device that logs in. Any other device then
stops at «الحساب مقترن بجهاز آخر». So each device type gets its own account:

| Use | Account | Phone | Fake national ID |
|---|---|---|---|
| Real Android device (M31) | shared dev delegate | 01500000003 | 29901015740919 |
| Local Mac gate (Maestro, Patrol) | seed `alpha` delegates | set in `~/.tashil-ci.env` | — |
| Manual emulator / simulator, delegate | seed `beta-1` (Promoter) | 01000000018 | 00000000000201 |
| Manual emulator / simulator, delegate (TAS-434: no supervisor delegate) | seed `beta-4` (Promoter) | 01000000021 | 00000000000204 |

- Seed delegates come from `functions/scripts/hr-web-fake-accounts.js`. In
  each fake company, delegates 1-3 are Promoters, 4 is a Supervisor and 5 is
  suspended. The national ID is `0000000000` + company code (`01` alpha,
  `02` beta) + the two-digit index (`fakeNationalId`).
- Free a seed delegate's device binding (tashil-dev only). Name the account
  you are about to log in with, so a journey running on another device keeps
  its binding (TAS-531). `--only-uid` / `--only-phone` can be repeated; any
  value that is not a seed delegate stops the run before it writes:
  ```bash
  cd functions && node scripts/hr-web-fake-accounts.js --project tashil-dev --reset-device-bindings --only-phone 01000000018 --apply
  ```
  The Maestro runner frees only the delegate of each journey (beta-1 or the
  gate's alpha account before journey 5, beta-4 before the beta-4 journey).
  The Mac gate frees alpha-1..alpha-4 before each device step. Without
  `--only-*` the command frees every seed delegate; use that only when no
  other device is running a journey.
- Keep 01500000003 for the M31. If you log it in somewhere else, the M31
  needs its binding cleared before it can log in again.

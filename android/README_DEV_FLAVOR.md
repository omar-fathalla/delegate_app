# Android `dev` flavor (tashil-dev)

The **`dev`** product flavor installs **beside** the store app (`com.tashil.delegate.dev` vs `com.tashil.delegate`), uses Firebase project **tashil-dev**, and is wired in `android/app/build.gradle.kts`.

| Item | `prod` | `dev` |
|------|--------|-------|
| `applicationId` | `com.tashil.delegate` | `com.tashil.delegate.dev` (`applicationIdSuffix = ".dev"`) |
| `google-services.json` | `android/app/google-services.json` | `android/app/src/dev/google-services.json` |
| Firebase project | `practice-firebase-72df1` | `tashil-dev` |
| Dart `ENV` | `prod` or unset | **`dev`** (`--dart-define=ENV=dev`) |
| Label | Tashil Employee | Tashil Dev |

Gradle **fails closed** if `--flavor` is missing, if flavor and `ENV` disagree, or if the dev Maps key is unset. See `docs/DEV_WORKFLOW_RULES_AR.md`.

## Build commands

**Debug** (local emulator / device):

```bash
# Requires dev Maps key — android/README_MAPS_KEYS.md
flutter build apk --debug --flavor dev --dart-define=ENV=dev
```

**Release** (smoke / App Distribution; not Play Store):

```bash
export DEV_MAPS_ANDROID_KEY='<from GCP tashil-dev Dev Maps Android key>'
# Without android/key.properties a dev release is signed with the local debug
# cert (~/.android/debug.keystore). Never copy the upload keystore here (TAS-12).

flutter build apk --release --flavor dev --dart-define=ENV=dev
# Output: build/app/outputs/flutter-apk/app-dev-release.apk
```

**Run:**

```bash
flutter run --flavor dev --dart-define=ENV=dev
```

Signing configs and keystores are **unchanged** from store release: this doc does not add or rotate keys.

## Firebase App Distribution (manual)

There is **no** automated CI upload for dev APKs (no Firebase tokens in the repo). Build locally or on the Mac runner, then distribute with the Firebase CLI.

1. Install [Firebase CLI](https://firebase.google.com/docs/cli) and sign in (`firebase login`).
2. Build the release dev APK (command above).
3. Upload:

```bash
firebase appdistribution:distribute build/app/outputs/flutter-apk/app-dev-release.apk \
  --app "1:582609039627:android:40c38c45d1bdb99add720e" \
  --project tashil-dev \
  --release-notes "Android dev build (manual)"
```

Or use the wrapper (targets locked to **tashil-dev**; pass-through Firebase CLI args such as `-P` / `--project` / `--app` are **not** accepted):

```bash
bash scripts/android_dev_distribute.sh
# Dry-run by default; confirm upload:
bash scripts/android_dev_distribute.sh --no-dry-run --yes
```

Tester groups / emails: configure in the [Firebase Console](https://console.firebase.google.com/project/tashil-dev/appdistribution) (App Distribution → testers).

## SHA-1 fingerprints for Mohamed (Firebase Console)

Register these on the **tashil-dev** Android app **`com.tashil.delegate.dev`**  
(Firebase Console → Project settings → Your apps → Android → **Add fingerprint**).

| Certificate | When it applies | SHA-1 |
|-------------|-----------------|-------|
| **Release without `key.properties`** (dev flavor smoke, PR User Test prod APKs) | `flutter build apk --release` with no `android/key.properties`: signed with the **debug** cert. A **prod** release fails unless `ORG_GRADLE_PROJECT_allowDebugSignedRelease=true` (TAS-12) | Same as local debug below |
| **Local debug** | `flutter run` / `--debug` using the machine’s `~/.android/debug.keystore` | **Per machine** — run locally (do not commit): |

```bash
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android | grep SHA1
```

Also add that debug SHA-1 to the **Dev Maps Android key** restrictions in GCP (`tashil-dev`) if Maps fails on debug builds (`android/README_MAPS_KEYS.md`).

**Store release** (`key.properties` + upload keystore, only in `android-release.yml` on `main`) uses the upload key reset on 2026-11-22 (TAS-12 / TAS-223), `CN=Tashil Employee`, SHA-1 `DE:FE:6A:AA:16:49:BB:E3:C2:C9:08:18:A2:61:9E:BA:92:B2:01:8A`. The workflow fails if the keystore from secrets has another fingerprint. The old upload key `42:52:13:BF…` leaked and must not be used or registered anywhere new.

## Firebase Android app IDs (reference)

| App | Package | Firebase App ID |
|-----|---------|-----------------|
| Dev | `com.tashil.delegate.dev` | `1:582609039627:android:40c38c45d1bdb99add720e` |
| Prod (delegate) | `com.tashil.delegate` | see `android/app/google-services.json` |

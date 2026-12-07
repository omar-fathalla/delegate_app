import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

import 'package:delegate_app/core/config/app_env.dart';
import 'package:delegate_app/core/services/crashlytics_service.dart';

/// TAS-16 step 1: Firebase App Check in monitoring mode only.
///
/// Nothing is enforced: Firestore / Functions / Storage keep accepting
/// requests without a valid token until enforcement is switched on in the
/// Firebase console. Until then the console only reports verified vs
/// unverified traffic.
///
/// Providers:
/// - Android release on prod: Play Integrity.
/// - iOS release on prod: App Attest (TAS-418). The class falls back to
///   DeviceCheck only on iOS below 14, and the deployment target is 15.0, so
///   in practice every iPhone uses App Attest. A failed attestation gives no
///   token at all (attendance is then marked `deviceIntegrity: missing`, never
///   refused). Needs the App Attest capability on the App ID, the
///   `appattest-environment` entitlement and App Attest registered in
///   Firebase App Check before a store build. The entitlement is
///   `production` in both Runner.entitlements and Runner-dev.entitlements:
///   App Check does not accept App Attest sandbox tokens (TAS-418 review 2).
/// - Dev (ENV=dev, the `dev` flavor) or any non-release build: the debug
///   provider. Its token is printed to logcat / the Xcode console and must be
///   registered under App Check > Manage debug tokens on tashil-dev.
/// - Dev release built with `--dart-define=APP_CHECK_REAL_PROVIDER=true`:
///   the real providers, to try App Attest / Play Integrity on tashil-dev
///   from a real device. Non-release builds keep the debug provider (App
///   Attest does not run on the simulator).
///
/// Must never block or crash startup: the call is fire-and-forget, and any
/// error is swallowed and reported as a non-fatal (prod only).
void activateAppCheckMonitoring() {
  // TODO(TAS-16): HR web needs a reCAPTCHA Enterprise site key before it can
  // activate App Check (providerWeb). Skipped on web until then.
  if (kIsWeb) return;
  unawaited(_activate());
}

@visibleForTesting
bool appCheckUsesDebugProvider({
  bool isDev = AppEnv.isDev,
  bool releaseMode = kReleaseMode,
  bool realProviderOnDev = const bool.fromEnvironment(
    'APP_CHECK_REAL_PROVIDER',
  ),
}) => !releaseMode || (isDev && !realProviderOnDev);

Future<void> _activate() async {
  try {
    final debug = appCheckUsesDebugProvider();
    await FirebaseAppCheck.instance.activate(
      providerAndroid: debug
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
      providerApple: debug
          ? const AppleDebugProvider()
          : const AppleAppAttestWithDeviceCheckFallbackProvider(),
    );
    // Provider names only, never a token (TAS-418 review: proves which
    // provider a test build picked).
    debugPrint(
      'App Check activated (monitoring, providers: '
      '${debug ? 'debug' : 'playIntegrity / appAttest'})',
    );
  } catch (e, st) {
    // Only the error type: never a token or user data in the log.
    debugPrint('App Check activation skipped: ${e.runtimeType}');
    unawaited(
      CrashlyticsService.recordError(
        e,
        st,
        reason: 'TAS-16 App Check activation failed (monitoring only)',
      ).catchError((Object _) {}),
    );
  }
}

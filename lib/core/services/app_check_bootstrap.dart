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
///   provider. On a dev build the token comes from
///   `--dart-define=APP_CHECK_DEBUG_TOKEN` (TAS-1031: one fixed token,
///   registered on the tashil-dev Android and iOS apps, so a wiped emulator or
///   a new simulator passes without manual registration). The local build
///   scripts pass it with `scripts/ci/app_check_debug_define.sh`; it is never
///   in the source, and never sent by a prod build (see
///   [appCheckDebugToken]). Without the define the SDK makes a random token,
///   printed to logcat / the Xcode console, that must be registered under
///   App Check > Manage debug tokens on tashil-dev.
/// - Dev release built with `--dart-define=APP_CHECK_REAL_PROVIDER=true`:
///   the real providers, to try App Attest / Play Integrity on tashil-dev
///   from a real device. Non-release builds keep the debug provider (App
///   Attest does not run on the simulator).
///
/// - Web (HR Flutter web, TAS-1032): release builds use reCAPTCHA Enterprise
///   with the key of their project ([AppEnv.appCheckWebSiteKeyFor], the same
///   key as the Angular web). Non-release web runs (`flutter run -d chrome`)
///   use the web debug provider with the fixed dev token on ENV=dev. See
///   [appCheckWebProvider].
///
/// Must never block or crash startup: the call is fire-and-forget, and any
/// error is swallowed and reported as a non-fatal (prod only).
///
/// On web it must stay right after `Firebase.initializeApp` and before the
/// first Firestore / Storage / Functions call (`di.init`): a request sent
/// before `activate` goes out without a token, which an enforced service
/// refuses (TAS-1032 review).
void activateAppCheckMonitoring() {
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

/// TAS-1032: the App Check provider for web.
///
/// Unlike mobile, a dev *release* web build uses reCAPTCHA Enterprise (the
/// tashil-dev key allows the dev hosting origins and localhost), because a web
/// debug provider without a registered token gives no valid token. Only
/// non-release ENV=dev runs use the debug provider, with the fixed dev token
/// ([appCheckDebugToken], registered on the tashil-dev web app). A prod
/// non-release run keeps reCAPTCHA Enterprise: a debug provider there would
/// print a random production debug token, and registering one on production
/// would be an App Check bypass (TAS-1032 code review).
@visibleForTesting
WebProvider appCheckWebProvider({
  bool releaseMode = kReleaseMode,
  bool isDev = AppEnv.isDev,
  String token = const String.fromEnvironment('APP_CHECK_DEBUG_TOKEN'),
}) {
  if (!releaseMode && isDev) {
    return WebDebugProvider(
      debugToken: appCheckDebugToken(
        usesDebugProvider: true,
        isDev: isDev,
        token: token,
      ),
    );
  }
  return ReCaptchaEnterpriseProvider(
    AppEnv.appCheckWebSiteKeyFor(isDev: isDev),
  );
}

/// TAS-1031: the fixed tashil-dev debug token, or `null`.
///
/// Only a dev build (`ENV=dev`) that uses the debug provider sends it: a prod
/// flavor run in debug mode also uses the debug provider, but the token is
/// registered on tashil-dev only, so it must never reach the prod project.
/// An absent define is `''`, which also gives `null` (the SDK then makes its
/// own random token, as before).
@visibleForTesting
String? appCheckDebugToken({
  required bool usesDebugProvider,
  bool isDev = AppEnv.isDev,
  String token = const String.fromEnvironment('APP_CHECK_DEBUG_TOKEN'),
}) {
  final value = token.trim();
  if (!isDev || !usesDebugProvider || value.isEmpty) return null;
  return value;
}

Future<void> _activate() async {
  try {
    if (kIsWeb) {
      final provider = appCheckWebProvider();
      await FirebaseAppCheck.instance.activate(providerWeb: provider);
      // Provider kind only: never the token or the site key.
      debugPrint(
        'App Check activated (monitoring, web provider: '
        '${provider is WebDebugProvider ? 'debug, fixed dev token: ${provider.debugToken != null}' : 'reCAPTCHA Enterprise'})',
      );
      return;
    }
    final debug = appCheckUsesDebugProvider();
    final debugToken = appCheckDebugToken(usesDebugProvider: debug);
    await FirebaseAppCheck.instance.activate(
      providerAndroid: debug
          ? AndroidDebugProvider(debugToken: debugToken)
          : const AndroidPlayIntegrityProvider(),
      providerApple: debug
          ? AppleDebugProvider(debugToken: debugToken)
          : const AppleAppAttestWithDeviceCheckFallbackProvider(),
    );
    // Provider names only, never a token (TAS-418 review: proves which
    // provider a test build picked). TAS-1031: only whether the fixed dev
    // token was set, never its value.
    debugPrint(
      'App Check activated (monitoring, providers: '
      '${debug ? 'debug' : 'playIntegrity / appAttest'}'
      '${debug ? ', fixed dev token: ${debugToken != null}' : ''})',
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

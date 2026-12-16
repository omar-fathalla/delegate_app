import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:delegate_app/core/config/app_env.dart';
import 'package:delegate_app/core/services/analytics_events.dart';

import 'analytics_ops.dart' deferred as analytics_ops;

/// What the service needs from Firebase Analytics (faked in tests).
abstract interface class AnalyticsBackend {
  Future<void> setCollectionEnabled(bool enabled);
  Future<void> logEvent(String name, Map<String, Object> params);
  Future<void> logScreenView(String screenName);
  Future<void> setUserProperty(String name, String? value);
  Future<void> clearUserId();
  Future<void> resetAnalyticsData();
}

/// The Remote Config kill switch `analytics_enabled` (faked in tests).
abstract interface class AnalyticsKillSwitch {
  /// The activated value: true = collection allowed. Never fetches.
  bool read();
}

/// Firebase Analytics (GA4), TAS-683. Store builds only, no personal data.
///
/// **When anything is sent.** Native collection is OFF by default in every
/// build (`firebase_analytics_collection_enabled=false` in the Android
/// manifest, `FIREBASE_ANALYTICS_COLLECTION_ENABLED=NO` in `Info.plist`).
/// This service turns it on with `setAnalyticsCollectionEnabled(true)` only
/// when all of these hold:
/// 1. `ENV=prod` and not web ([enabledForEnv]);
/// 2. `--dart-define=ANALYTICS=on` ([storeBuild]): only the store workflows
///    pass it, so the `PR User Test builds` prod APK/IPA stay silent;
/// 3. the settings switch «مشاركة إحصائيات الاستخدام» is on ([userOptIn],
///    on by default, kept in SharedPreferences);
/// 4. the Remote Config kill switch `analytics_enabled` is not `false`
///    (missing / never fetched = allowed, like `LegacyStorageUrls`).
/// Turning 3 or 4 off calls `setAnalyticsCollectionEnabled(false)` (the SDK
/// keeps it), and the switch also calls `resetAnalyticsData()`.
///
/// **Kill switch timing.** No `setDefaults` and no third `fetchAndActivate`:
/// at [initialize] the value activated by an earlier run is read at once
/// (a cached `false` turns collection off before anything else), then the
/// decision is taken again after [AppVersionGate.ready], the fetch that
/// already runs at startup.
///
/// **Background isolates.** The workmanager `callbackDispatcher` and the FCM
/// background handler never call [initialize], so every method is a no-op
/// there (statics are per isolate). `offline_sync_done` is sent from the
/// attendance repository's queue run (`offlineSyncRunObserver`), so a run
/// in the workmanager isolate sends nothing.
///
/// Every public method returns at once, never throws and is never awaited
/// on a critical path (login, attendance, sync, notifications).
abstract final class AnalyticsService {
  /// SharedPreferences key of the settings switch.
  static const String prefsKey = 'analytics_user_opt_in';

  /// Remote Config kill switch.
  static const String killSwitchKey = 'analytics_enabled';

  /// Salt of [AnalyticsUserProperties.companyIdHash]. Never change it: the
  /// numbers would split between versions. Not a secret (see the docs).
  static const String companyHashSalt = 'tashil-ga4-company-v1';

  static const bool enabledForEnv = !kIsWeb && AppEnv.name == 'prod';
  static const bool storeBuild = String.fromEnvironment('ANALYTICS') == 'on';

  /// Events logged before the startup decision wait here (at most this many).
  static const int maxPending = 30;

  /// The settings switch. Listened to by the settings tile.
  static final ValueNotifier<bool> userOptIn = ValueNotifier<bool>(true);

  static bool? _envOverride;
  static bool? _storeOverride;

  static bool get _env => _envOverride ?? enabledForEnv;
  static bool get _store => _storeOverride ?? storeBuild;

  /// True once [initialize] ran in this isolate in a store build.
  static bool _active = false;

  /// True once the startup decision was taken.
  static bool _decided = false;

  /// Whether collection is on right now (as far as this service knows).
  static bool _collecting = false;

  static AnalyticsBackend? _backend;
  static AnalyticsKillSwitch? _killSwitch;
  static SharedPreferences? _prefs;
  static final List<FutureOr<void> Function(AnalyticsBackend)> _pending = [];
  static String? _lastScreen;

  /// `private_label` from [setPrivateLabel], kept until [clearUser] so a
  /// later sign-in transition does not overwrite it with the default.
  static bool? _privateLabel;

  /// Store build on a phone: the trackers attach their listeners only then
  /// (dev and User Test builds attach nothing).
  static bool get isActiveForTracking => _env && _store;

  @visibleForTesting
  static bool get isActive => _active;

  @visibleForTesting
  static bool get isCollecting => _collecting;

  @visibleForTesting
  static int get pendingCount => _pending.length;

  /// Forces the compile-time gates in tests.
  @visibleForTesting
  static void debugOverrideGates({bool? enabledForEnv, bool? storeBuild}) {
    _envOverride = enabledForEnv;
    _storeOverride = storeBuild;
  }

  @visibleForTesting
  static void debugReset() {
    _envOverride = null;
    _storeOverride = null;
    _active = false;
    _decided = false;
    _collecting = false;
    _backend = null;
    _killSwitch = null;
    _prefs = null;
    _pending.clear();
    _lastScreen = null;
    _privateLabel = null;
    userOptIn.value = true;
  }

  /// Kill switch value: missing or never fetched (`valueStatic`) = allowed;
  /// only an explicit `false` / `0` / `off` / `no` turns it off.
  static bool killSwitchAllows({required bool isStatic, required String raw}) {
    if (isStatic) return true;
    final s = raw.trim().toLowerCase();
    return !(s == 'false' || s == '0' || s == 'off' || s == 'no');
  }

  /// Startup, from `main()` only (the foreground isolate), after
  /// `AppVersionGate.refresh()` started. [gateReady] is
  /// `() => AppVersionGate.ready`. Never throws.
  static Future<void> initialize({
    required SharedPreferences prefs,
    required Future<void> Function() gateReady,
    AnalyticsBackend? backend,
    AnalyticsKillSwitch? killSwitch,
  }) async {
    // The switch is read (and kept) in every build, so it shows the saved
    // value in dev too; only store builds act on it.
    _prefs = prefs;
    try {
      userOptIn.value = prefs.getBool(prefsKey) ?? true;
    } catch (_) {
      userOptIn.value = true;
    }
    if (!_env) return;
    // Events from now on wait in [_pending] until the decision below.
    _active = _store;
    try {
      if (backend == null || killSwitch == null) {
        await analytics_ops.loadLibrary();
      }
      final b = backend ?? analytics_ops.createFirebaseAnalyticsBackend();
      if (!_store) {
        // A prod build that is not a store build (PR User Test): keep it
        // off even if an older run on this install turned it on.
        await _safe(() => b.setCollectionEnabled(false));
        return;
      }
      _backend = b;
      _killSwitch = killSwitch ?? analytics_ops.createRemoteConfigKillSwitch();

      // Grok review (9 Dec): a `false` activated by an earlier run, or the
      // switch off, turns collection off before the fetch finishes.
      if (!userOptIn.value || !_readKillSwitch()) {
        await _setCollecting(false);
      }

      await gateReady();
      _decide();
    } catch (e) {
      debugPrint('Analytics init skipped: $e');
      _decided = true;
      _collecting = false;
      _pending.clear();
    }
  }

  /// The settings switch. Off = collection off + `resetAnalyticsData()`.
  static Future<void> setUserOptIn(bool on) async {
    userOptIn.value = on;
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setBool(prefsKey, on);
    } catch (e) {
      debugPrint('Analytics opt-in not saved: $e');
    }
    if (!_active) return;
    if (!on) {
      await _setCollecting(false);
      final b = _backend;
      if (b != null) await _safe(b.resetAnalyticsData);
      return;
    }
    if (_decided) await _setCollecting(_readKillSwitch());
  }

  /// One event. Unknown parameters are dropped, unknown values become
  /// `other` ([sanitize]).
  static void logEvent(String name, [Map<String, String> params = const {}]) {
    if (!_active) return;
    final clean = sanitize(params);
    _run((b) => b.logEvent(name, clean));
  }

  /// A screen, by route pattern (e.g. `/tasks/:taskId`), never a real id.
  static void logScreenView(String routePattern) {
    if (!_active) return;
    if (routePattern.isEmpty || routePattern == _lastScreen) return;
    _lastScreen = routePattern;
    _run((b) => b.logScreenView(routePattern));
  }

  /// User properties after sign-in. No user id, no name, no company id.
  /// [privateLabel] is the default until [setPrivateLabel] sent the real
  /// value in this session.
  static void setUserContext({
    required String role,
    required String companyId,
    required bool privateLabel,
  }) {
    if (!_active) return;
    final hash = companyId.trim().isEmpty ? null : companyIdHash(companyId);
    final label = _privateLabel ?? privateLabel;
    _run((b) async {
      await b.setUserProperty(AnalyticsUserProperties.role, role);
      await b.setUserProperty(AnalyticsUserProperties.companyIdHash, hash);
      await b.setUserProperty(
        AnalyticsUserProperties.privateLabel,
        label ? AnalyticsValues.yes : AnalyticsValues.no,
      );
    });
  }

  /// `private_label` once the marketing screen knows the permissions.
  static void setPrivateLabel(bool hasAccess) {
    if (!_active) return;
    _privateLabel = hasAccess;
    _run(
      (b) => b.setUserProperty(
        AnalyticsUserProperties.privateLabel,
        hasAccess ? AnalyticsValues.yes : AnalyticsValues.no,
      ),
    );
  }

  /// Sign-out: user id and the 3 properties cleared, then
  /// `resetAnalyticsData()` (shared devices, TAS-76).
  static void clearUser() {
    if (!_active) return;
    _lastScreen = null;
    _privateLabel = null;
    _run((b) async {
      await b.clearUserId();
      for (final p in AnalyticsUserProperties.all) {
        await b.setUserProperty(p, null);
      }
      await b.resetAnalyticsData();
    });
  }

  /// First 16 hex characters of SHA-256([companyHashSalt] + [companyId]).
  static String companyIdHash(String companyId) => sha256
      .convert(utf8.encode('$companyHashSalt$companyId'))
      .toString()
      .substring(0, 16);

  /// Keeps only known parameters with known values (else `other`).
  static Map<String, Object> sanitize(Map<String, String> params) {
    final allowed = AnalyticsParams.allowed;
    final out = <String, Object>{};
    params.forEach((key, value) {
      final values = allowed[key];
      if (values == null) return;
      out[key] = values.contains(value) ? value : AnalyticsValues.other;
    });
    return out;
  }

  static bool _readKillSwitch() {
    try {
      return _killSwitch?.read() ?? true;
    } catch (_) {
      return true;
    }
  }

  static void _decide() {
    _decided = true;
    final on = userOptIn.value && _readKillSwitch();
    final queued = List.of(_pending);
    _pending.clear();
    unawaited(
      _setCollecting(on).then((_) async {
        final b = _backend;
        if (!on || b == null) return;
        for (final call in queued) {
          // The switch may be turned off while the queue is replayed.
          if (!_collecting) return;
          await _safe(() async => call(b));
        }
      }),
    );
  }

  static Future<void> _setCollecting(bool on) async {
    _collecting = on;
    final b = _backend;
    if (b == null) return;
    await _safe(() => b.setCollectionEnabled(on));
  }

  static void _run(FutureOr<void> Function(AnalyticsBackend) call) {
    if (!_decided) {
      if (_pending.length < maxPending) _pending.add(call);
      return;
    }
    final b = _backend;
    if (b == null || !_collecting) return;
    unawaited(_safe(() async => call(b)));
  }

  static Future<void> _safe(FutureOr<void> Function() call) async {
    try {
      await call();
    } catch (e) {
      debugPrint('Analytics call failed: $e');
    }
  }
}

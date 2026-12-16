import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';

import 'package:delegate_app/core/services/analytics_service.dart';

/// Firebase Analytics implementation, loaded only through the [deferred
/// import] in [AnalyticsService] in prod builds (TAS-683). Dev builds never
/// load this library.
AnalyticsBackend createFirebaseAnalyticsBackend() =>
    _FirebaseAnalyticsBackend(FirebaseAnalytics.instance);

/// Reads the activated `analytics_enabled` value. No `setDefaults` (the
/// native call replaces every default, TAS-683) and no fetch of its own: the
/// fetch is the one [AppVersionGate] and `DelegateOtpConfig` already run.
AnalyticsKillSwitch createRemoteConfigKillSwitch() =>
    _RemoteConfigKillSwitch(FirebaseRemoteConfig.instance);

final class _FirebaseAnalyticsBackend implements AnalyticsBackend {
  _FirebaseAnalyticsBackend(this._fa);

  final FirebaseAnalytics _fa;

  @override
  Future<void> setCollectionEnabled(bool enabled) =>
      _fa.setAnalyticsCollectionEnabled(enabled);

  @override
  Future<void> logEvent(String name, Map<String, Object> params) =>
      _fa.logEvent(name: name, parameters: params.isEmpty ? null : params);

  @override
  Future<void> logScreenView(String screenName) =>
      _fa.logScreenView(screenName: screenName, screenClass: screenName);

  @override
  Future<void> setUserProperty(String name, String? value) =>
      _fa.setUserProperty(name: name, value: value);

  @override
  Future<void> clearUserId() => _fa.setUserId(id: null);

  @override
  Future<void> resetAnalyticsData() => _fa.resetAnalyticsData();
}

final class _RemoteConfigKillSwitch implements AnalyticsKillSwitch {
  _RemoteConfigKillSwitch(this._remote);

  final FirebaseRemoteConfig _remote;

  @override
  bool read() {
    final value = _remote.getValue(AnalyticsService.killSwitchKey);
    return AnalyticsService.killSwitchAllows(
      isStatic: value.source == ValueSource.valueStatic,
      raw: value.asString(),
    );
  }
}

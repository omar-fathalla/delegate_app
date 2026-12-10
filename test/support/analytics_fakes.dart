import 'package:delegate_app/core/services/analytics_service.dart';

/// TAS-683: fakes for [AnalyticsService] tests.
/// Records every call; can be told to throw.
class FakeBackend implements AnalyticsBackend {
  final List<String> calls = [];
  bool throwAll = false;

  Future<void> _rec(String c) async {
    calls.add(c);
    if (throwAll) throw StateError('boom');
  }

  @override
  Future<void> setCollectionEnabled(bool enabled) =>
      _rec('collection:$enabled');

  @override
  Future<void> logEvent(String name, Map<String, Object> params) =>
      _rec('event:$name:$params');

  @override
  Future<void> logScreenView(String screenName) => _rec('screen:$screenName');

  @override
  Future<void> setUserProperty(String name, String? value) =>
      _rec('prop:$name=$value');

  @override
  Future<void> clearUserId() => _rec('userId:null');

  @override
  Future<void> resetAnalyticsData() => _rec('reset');
}

class FakeKillSwitch implements AnalyticsKillSwitch {
  FakeKillSwitch(this.value);
  bool value;
  bool throws = false;

  @override
  bool read() {
    if (throws) throw StateError('no remote config');
    return value;
  }
}

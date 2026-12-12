import 'dart:async';

import 'package:delegate_app/core/services/analytics_events.dart';
import 'package:delegate_app/core/services/analytics_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/analytics_fakes.dart';

Future<void> _flush() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeBackend backend;
  late FakeKillSwitch kill;
  late SharedPreferences prefs;

  setUp(() async {
    AnalyticsService.debugReset();
    backend = FakeBackend();
    kill = FakeKillSwitch(true);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  tearDown(AnalyticsService.debugReset);

  Future<void> init({Future<void> Function()? gateReady}) =>
      AnalyticsService.initialize(
        prefs: prefs,
        gateReady: gateReady ?? () async {},
        backend: backend,
        killSwitch: kill,
      );

  group('gates', () {
    test('dev / web (enabledForEnv false): backend never touched', () async {
      AnalyticsService.debugOverrideGates(
        enabledForEnv: false,
        storeBuild: true,
      );
      await init();
      AnalyticsService.logEvent(AnalyticsEvents.loginSuccess);
      AnalyticsService.logScreenView('/home');
      AnalyticsService.setUserContext(
        role: 'delegate',
        companyId: 'c1',
        privateLabel: false,
      );
      AnalyticsService.clearUser();
      await _flush();
      expect(backend.calls, isEmpty);
      expect(AnalyticsService.isActive, isFalse);
    });

    test('this test run (ENV=dev default) is not a store build', () {
      expect(AnalyticsService.enabledForEnv, isFalse);
      expect(AnalyticsService.storeBuild, isFalse);
      expect(AnalyticsService.isActiveForTracking, isFalse);
    });

    test(
      'ENV=prod without ANALYTICS=on: collection forced off, no events',
      () async {
        AnalyticsService.debugOverrideGates(
          enabledForEnv: true,
          storeBuild: false,
        );
        await init();
        AnalyticsService.logEvent(AnalyticsEvents.loginSuccess);
        AnalyticsService.logScreenView('/home');
        await _flush();
        expect(backend.calls, ['collection:false']);
        expect(AnalyticsService.isActive, isFalse);
      },
    );

    test('background isolate (initialize never called): all no-op', () async {
      AnalyticsService.debugOverrideGates(
        enabledForEnv: true,
        storeBuild: true,
      );
      AnalyticsService.logEvent(AnalyticsEvents.offlineSyncDone, {
        AnalyticsParams.result: AnalyticsValues.success,
      });
      AnalyticsService.clearUser();
      await _flush();
      expect(backend.calls, isEmpty);
      expect(AnalyticsService.pendingCount, 0);
    });

    test('store build: collection on after the gate, events flow', () async {
      AnalyticsService.debugOverrideGates(
        enabledForEnv: true,
        storeBuild: true,
      );
      await init();
      await _flush();
      expect(backend.calls, ['collection:true']);
      AnalyticsService.logEvent(AnalyticsEvents.checkInSuccess, {
        AnalyticsParams.flow: AnalyticsValues.normal,
      });
      await _flush();
      expect(backend.calls.last, 'event:check_in_success:{flow: normal}');
    });
  });

  group('kill switch', () {
    setUp(() {
      AnalyticsService.debugOverrideGates(
        enabledForEnv: true,
        storeBuild: true,
      );
    });

    test('valueStatic (never fetched / missing) counts as allowed', () {
      expect(
        AnalyticsService.killSwitchAllows(isStatic: true, raw: ''),
        isTrue,
      );
      expect(
        AnalyticsService.killSwitchAllows(isStatic: true, raw: 'false'),
        isTrue,
      );
      expect(
        AnalyticsService.killSwitchAllows(isStatic: false, raw: 'true'),
        isTrue,
      );
      for (final off in ['false', 'FALSE', ' 0 ', 'off', 'no']) {
        expect(
          AnalyticsService.killSwitchAllows(isStatic: false, raw: off),
          isFalse,
          reason: off,
        );
      }
    });

    test('a cached false turns collection off before the fetch ends', () async {
      kill.value = false;
      final gate = Completer<void>();
      unawaited(init(gateReady: () => gate.future));
      await _flush();
      // Before AppVersionGate.ready: already off.
      expect(backend.calls, ['collection:false']);
      gate.complete();
      await _flush();
      expect(backend.calls, ['collection:false', 'collection:false']);
      AnalyticsService.logEvent(AnalyticsEvents.loginSuccess);
      await _flush();
      expect(backend.calls.where((c) => c.startsWith('event:')), isEmpty);
    });

    test(
      'decision waits for AppVersionGate.ready (fetched value wins)',
      () async {
        final gate = Completer<void>();
        unawaited(init(gateReady: () => gate.future));
        await _flush();
        expect(backend.calls, isEmpty, reason: 'nothing before the fetch');
        kill.value = false; // the fetch activated `false`
        gate.complete();
        await _flush();
        expect(backend.calls, ['collection:false']);
      },
    );

    test('a kill switch that throws counts as allowed', () async {
      kill.throws = true;
      await init();
      await _flush();
      expect(backend.calls, ['collection:true']);
    });
  });

  group('settings switch', () {
    setUp(() {
      AnalyticsService.debugOverrideGates(
        enabledForEnv: true,
        storeBuild: true,
      );
    });

    test('on by default', () async {
      await init();
      expect(AnalyticsService.userOptIn.value, isTrue);
    });

    test('off: collection off + resetAnalyticsData, and saved', () async {
      await init();
      await _flush();
      backend.calls.clear();
      await AnalyticsService.setUserOptIn(false);
      await _flush();
      expect(backend.calls, ['collection:false', 'reset']);
      expect(prefs.getBool(AnalyticsService.prefsKey), isFalse);
      AnalyticsService.logEvent(AnalyticsEvents.loginSuccess);
      await _flush();
      expect(backend.calls, ['collection:false', 'reset']);
    });

    test(
      'saved off stays off after a restart (no collection at all)',
      () async {
        SharedPreferences.setMockInitialValues({
          AnalyticsService.prefsKey: false,
        });
        prefs = await SharedPreferences.getInstance();
        await init();
        await _flush();
        expect(AnalyticsService.userOptIn.value, isFalse);
        expect(backend.calls, ['collection:false', 'collection:false']);
      },
    );

    test(
      'back on: collection on again unless the kill switch is off',
      () async {
        await init();
        await AnalyticsService.setUserOptIn(false);
        backend.calls.clear();
        await AnalyticsService.setUserOptIn(true);
        expect(backend.calls, ['collection:true']);
        await AnalyticsService.setUserOptIn(false);
        kill.value = false;
        backend.calls.clear();
        await AnalyticsService.setUserOptIn(true);
        expect(backend.calls, ['collection:false']);
      },
    );

    test('saved in dev too (Maestro: switch kept after restart)', () async {
      AnalyticsService.debugOverrideGates(
        enabledForEnv: false,
        storeBuild: false,
      );
      await init();
      await AnalyticsService.setUserOptIn(false);
      expect(prefs.getBool(AnalyticsService.prefsKey), isFalse);
      AnalyticsService.debugReset();
      await init();
      expect(AnalyticsService.userOptIn.value, isFalse);
      expect(backend.calls, isEmpty);
    });
  });

  group('events and user', () {
    setUp(() {
      AnalyticsService.debugOverrideGates(
        enabledForEnv: true,
        storeBuild: true,
      );
    });

    test('events before the decision wait, then are sent', () async {
      final gate = Completer<void>();
      unawaited(init(gateReady: () => gate.future));
      AnalyticsService.logEvent(AnalyticsEvents.loginSuccess, {
        AnalyticsParams.method: AnalyticsValues.auto,
      });
      await _flush();
      expect(AnalyticsService.pendingCount, 1);
      gate.complete();
      await _flush();
      expect(backend.calls, [
        'collection:true',
        'event:login_success:{method: auto}',
      ]);
    });

    test('the wait list is capped', () async {
      final gate = Completer<void>();
      unawaited(init(gateReady: () => gate.future));
      for (var i = 0; i < AnalyticsService.maxPending + 10; i++) {
        AnalyticsService.logEvent(AnalyticsEvents.taskOpened);
      }
      expect(AnalyticsService.pendingCount, AnalyticsService.maxPending);
      gate.complete();
      await _flush();
    });

    test('unknown values become other, unknown params are dropped', () {
      expect(
        AnalyticsService.sanitize({
          AnalyticsParams.reason: 'Phone 01000000000 not found',
          AnalyticsParams.type: 'task',
          'uid': 'abc',
          'phone': '010',
        }),
        {AnalyticsParams.reason: 'other', AnalyticsParams.type: 'task'},
      );
    });

    test(
      'user context: role, 16-char company hash, private_label bool',
      () async {
        await init();
        await _flush();
        backend.calls.clear();
        AnalyticsService.setUserContext(
          role: 'delegate',
          companyId: 'company-123',
          privateLabel: true,
        );
        await _flush();
        final hash = AnalyticsService.companyIdHash('company-123');
        expect(hash, hasLength(16));
        expect(hash, matches(RegExp(r'^[0-9a-f]{16}$')));
        expect(hash, isNot(contains('company')));
        expect(backend.calls, [
          'prop:role=delegate',
          'prop:company_id_hash=$hash',
          'prop:private_label=true',
        ]);
        backend.calls.clear();
        AnalyticsService.setPrivateLabel(false);
        AnalyticsService.setUserContext(
          role: 'hr',
          companyId: '',
          privateLabel: false,
        );
        await _flush();
        expect(backend.calls, [
          'prop:private_label=false',
          'prop:role=hr',
          'prop:company_id_hash=null',
          'prop:private_label=false',
        ]);
      },
    );

    test('the company hash is stable (same salt every version)', () {
      expect(
        AnalyticsService.companyIdHash('c1'),
        AnalyticsService.companyIdHash('c1'),
      );
      expect(AnalyticsService.companyHashSalt, 'tashil-ga4-company-v1');
    });

    test(
      'logout: userId null, 3 properties null, resetAnalyticsData',
      () async {
        await init();
        await _flush();
        backend.calls.clear();
        AnalyticsService.clearUser();
        await _flush();
        expect(backend.calls, [
          'userId:null',
          'prop:role=null',
          'prop:company_id_hash=null',
          'prop:private_label=null',
          'reset',
        ]);
      },
    );

    test('screen views: same pattern twice is sent once', () async {
      await init();
      await _flush();
      backend.calls.clear();
      AnalyticsService.logScreenView('/home');
      AnalyticsService.logScreenView('/home');
      AnalyticsService.logScreenView('/tasks/:taskId');
      await _flush();
      expect(backend.calls, ['screen:/home', 'screen:/tasks/:taskId']);
    });

    test('never throws, even when Firebase does', () async {
      backend.throwAll = true;
      await init();
      AnalyticsService.logEvent(AnalyticsEvents.loginSuccess);
      AnalyticsService.logScreenView('/home');
      AnalyticsService.setUserContext(
        role: 'delegate',
        companyId: 'c',
        privateLabel: false,
      );
      AnalyticsService.clearUser();
      await AnalyticsService.setUserOptIn(false);
      await _flush();
      expect(backend.calls, isNotEmpty);
    });

    test('a failing init leaves everything off and silent', () async {
      await AnalyticsService.initialize(
        prefs: prefs,
        gateReady: () async => throw StateError('gate'),
        backend: backend,
        killSwitch: kill,
      );
      AnalyticsService.logEvent(AnalyticsEvents.loginSuccess);
      await _flush();
      expect(backend.calls.where((c) => c.startsWith('event:')), isEmpty);
      expect(AnalyticsService.pendingCount, 0);
    });
  });
}

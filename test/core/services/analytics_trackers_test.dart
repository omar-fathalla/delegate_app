import 'package:bloc/bloc.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/messages/delegate_problem.dart';
import 'package:delegate_app/core/services/analytics_events.dart';
import 'package:delegate_app/core/services/analytics_service.dart';
import 'package:delegate_app/core/services/analytics_trackers.dart';
import 'package:delegate_app/core/services/app_version_gate.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';
import 'package:delegate_app/features/attendance/presentation/bloc/attendance_bloc.dart';
import 'package:delegate_app/features/auth/domain/mfa_required_failure.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_inner_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/analytics_fakes.dart';

Transition<Object?, Object?> _t(Object? event, Object? from, Object? to) =>
    Transition(currentState: from, event: event, nextState: to);

final _attendance = Attendance(
  id: 'a1',
  userId: 'u1',
  organizationId: 'o1',
  checkInTime: DateTime(2026, 12, 10, 9),
);

const _checkIn = CheckInRequested(
  userId: 'u1',
  companyId: 'c1',
  organizationId: 'o1',
  deviceInfo: 'd',
  lat: 30,
  long: 31,
);

const _checkOut = CheckOutRequested(
  attendanceId: 'a1',
  userId: 'u1',
  organizationId: 'o1',
  lat: 30,
  long: 31,
);

final _delegate = Delegate(
  uid: 'u1',
  firstName: 'A',
  middleName: 'B',
  lastName: 'C',
  fullName: 'A B C',
  nationalityID: '29001010101010',
  motherName: 'M',
  city: 'Cairo',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: 'org1',
  organizationName: 'Org',
  companyUID: 'comp1',
  companyName: 'Comp',
  status: DelegateStatus.active,
  delegatePublicId: 'DEL-1',
  allReceiptCodes: const [],
  createdAt: DateTime(2024),
  createdBy: 'admin',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.delegate,
);

final _bloc = Object();

void main() {
  group('auth transitions', () {
    const login = LoginRequested(phoneNumber: '01000000000', password: 'x');

    test('login success per method; already signed in = no event', () {
      final ok = AuthAuthenticated(delegate: _delegate);
      for (final (event, method) in <(Object, String)>[
        (login, AnalyticsValues.manual),
        (CheckAutoLoginRequested(), AnalyticsValues.auto),
        (const PhoneOtpVerified(), AnalyticsValues.phoneOtp),
        (const MfaVerified(), AnalyticsValues.mfa),
        (
          OrganizationSelected(delegate: _delegate, rememberMe: false),
          AnalyticsValues.organizationSelect,
        ),
      ]) {
        expect(analyticsCallsForTransition(_t(event, AuthLoading(), ok)), [
          AnalyticsCall(AnalyticsEvents.loginSuccess, {
            AnalyticsParams.method: method,
          }),
        ]);
      }
      expect(analyticsCallsForTransition(_t(login, ok, ok)), isEmpty);
    });

    test('login failure with the error code, else other', () {
      expect(
        analyticsCallsForTransition(
          _t(login, AuthLoading(), const AuthError(message: 'x')),
        ),
        [
          const AnalyticsCall(AnalyticsEvents.loginFailure, {
            AnalyticsParams.reason: AnalyticsValues.other,
          }),
        ],
      );
      expect(
        analyticsCallsForTransition(
          _t(
            login,
            AuthLoading(),
            const AuthError(message: 'x', code: 'invalid_phone'),
          ),
        ).single.params,
        {AnalyticsParams.reason: 'invalid_phone'},
      );
    });

    test('OTP / MFA steps', () {
      expect(
        analyticsCallsForTransition(
          _t(
            login,
            AuthLoading(),
            const AuthMfaRequired(
              challenge: MfaRequiredFailure(resolve: _resolve),
              rememberMe: false,
            ),
          ),
        ).single.name,
        AnalyticsEvents.loginMfaRequired,
      );
      expect(
        analyticsCallsForTransition(
          _t(
            login,
            AuthLoading(),
            const AuthPhoneOtpRequired(
              delegates: [],
              rememberMe: false,
              e164Phone: '+201000000000',
            ),
          ),
        ).single,
        const AnalyticsCall(AnalyticsEvents.loginOtpRequired),
      );
    });

    test('auto login failing is not a login_failure', () {
      expect(
        analyticsCallsForTransition(
          _t(
            CheckAutoLoginRequested(),
            AuthLoading(),
            const AuthError(message: 'x'),
          ),
        ),
        isEmpty,
      );
    });

    test('logout and other events send no login event', () {
      expect(
        analyticsCallsForTransition(
          _t(
            const LogoutRequested(),
            AuthLoading(),
            const AuthUnauthenticated(fromLogout: true),
          ),
        ),
        isEmpty,
      );
    });

    test('the phone number in the event never reaches a parameter', () {
      final calls = analyticsCallsForTransition(
        _t(
          login,
          AuthLoading(),
          const AuthError(message: 'x', code: '01000000000'),
        ),
      );
      final sent = AnalyticsService.sanitize(calls.single.params);
      expect(sent.values, isNot(contains('01000000000')));
      expect(sent, {AnalyticsParams.reason: AnalyticsValues.other});
    });
  });

  group('attendance transitions', () {
    test('check in success / failure with reason', () {
      expect(
        analyticsCallsForTransition(
          _t(
            _checkIn,
            AttendanceLoading(),
            AttendanceCheckedIn(attendance: _attendance),
          ),
        ),
        [
          const AnalyticsCall(AnalyticsEvents.checkInSuccess, {
            AnalyticsParams.flow: AnalyticsValues.normal,
          }),
        ],
      );
      expect(
        analyticsCallsForTransition(
          _t(
            _checkIn,
            AttendanceLoading(),
            const AttendanceError(message: 'far', outsideGeofence: true),
          ),
        ).single.params,
        {
          AnalyticsParams.flow: AnalyticsValues.normal,
          AnalyticsParams.reason: AnalyticsValues.outsideGeofence,
        },
      );
      expect(
        analyticsCallsForTransition(
          _t(
            _checkIn,
            AttendanceLoading(),
            const AttendanceError(
              message: 'x',
              problem: DelegateProblemFailure('x', DelegateMessage.noInternet),
            ),
          ),
        ).single.params[AnalyticsParams.reason],
        'no_internet',
      );
    });

    test('every DelegateMessage reason is an allowed value', () {
      final allowed = AnalyticsParams.allowed[AnalyticsParams.reason]!;
      for (final m in DelegateMessage.values) {
        expect(allowed, contains(AnalyticsParams.snakeCase(m.name)));
      }
    });

    test('check out success / failure', () {
      expect(
        analyticsCallsForTransition(
          _t(
            _checkOut,
            AttendanceLoading(),
            AttendanceCheckedOut(attendance: _attendance),
          ),
        ),
        [const AnalyticsCall(AnalyticsEvents.checkOutSuccess)],
      );
      expect(
        analyticsCallsForTransition(
          _t(
            _checkOut,
            AttendanceLoading(),
            AttendanceError.fromFailure(const ServerFailure('x')),
          ),
        ),
        [
          const AnalyticsCall(AnalyticsEvents.checkOutFailure, {
            AnalyticsParams.reason: AnalyticsValues.other,
          }),
        ],
      );
    });

    test('offline_sync_done once per finished sync (new lastSync id)', () {
      const before = AttendanceHistoryLoaded(
        history: [],
        lastSync: AttendanceSyncResult(
          id: 1,
          status: SyncStatus.success,
          announce: false,
        ),
      );
      const after = AttendanceHistoryLoaded(
        history: [],
        lastSync: AttendanceSyncResult(
          id: 2,
          status: SyncStatus.rejected,
          announce: true,
        ),
      );
      expect(
        analyticsCallsForTransition(
          _t(const SyncRequested(), before, after),
          lastReportedSyncId: 1,
          syncHadPending: true,
        ),
        [
          const AnalyticsCall(AnalyticsEvents.offlineSyncDone, {
            AnalyticsParams.result: AnalyticsValues.rejected,
          }),
        ],
      );
      // Same sync seen again (another emit): nothing.
      expect(
        analyticsCallsForTransition(
          _t(const SyncRequested(), after, after),
          lastReportedSyncId: 2,
          syncHadPending: true,
        ),
        isEmpty,
      );
      // A sync still running: nothing.
      expect(
        analyticsCallsForTransition(
          _t(
            const SyncRequested(),
            before,
            before.copyWith(syncStatus: SyncStatus.inProgress),
          ),
          lastReportedSyncId: 1,
          syncHadPending: true,
        ),
        isEmpty,
      );
    });
  });

  group('offline sync with nothing to send (Grok review 1)', () {
    test('a new sync result is not counted when no record was waiting', () {
      for (final status in [
        SyncStatus.success,
        SyncStatus.failure,
        SyncStatus.rejected,
      ]) {
        expect(
          analyticsCallsForTransition(
            _t(
              const SyncRequested(userId: 'u1'),
              const AttendanceHistoryLoaded(history: []),
              AttendanceHistoryLoaded(
                history: const [],
                lastSync: AttendanceSyncResult(
                  id: 1,
                  status: status,
                  announce: false,
                ),
              ),
            ),
          ),
          isEmpty,
          reason: '$status',
        );
      }
    });
  });

  group('offline sync counted once', () {
    const sync7 = AttendanceHistoryLoaded(
      history: [],
      lastSync: AttendanceSyncResult(
        id: 7,
        status: SyncStatus.success,
        announce: false,
      ),
    );

    test('the same sync put back after an error is not sent again', () {
      // attendance_bloc `_withSync`: Error → HistoryLoaded(lastSync 7).
      expect(
        analyticsCallsForTransition(
          _t(_checkIn, const AttendanceError(message: 'x'), sync7),
          lastReportedSyncId: 7,
          syncHadPending: true,
        ),
        isEmpty,
      );
      expect(
        analyticsCallsForTransition(
          _t(_checkIn, const AttendanceError(message: 'x'), sync7),
          lastReportedSyncId: 6,
          syncHadPending: true,
        ).single.name,
        AnalyticsEvents.offlineSyncDone,
      );
    });
  });

  group('route patterns', () {
    late GoRouter router;

    setUp(() {
      router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const SizedBox()),
          GoRoute(path: '/tasks/:taskId', builder: (_, _) => const SizedBox()),
          GoRoute(path: '/hr/delegates', builder: (_, _) => const SizedBox()),
        ],
      );
    });

    tearDown(() => router.dispose());

    testWidgets('the pattern, never the real id (go and push)', (tester) async {
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      expect(
        analyticsRoutePattern(router.routerDelegate.currentConfiguration),
        '/',
      );
      router.go('/tasks/abc123');
      await tester.pumpAndSettle();
      expect(
        analyticsRoutePattern(router.routerDelegate.currentConfiguration),
        '/tasks/:taskId',
      );
      router.go('/');
      await tester.pumpAndSettle();
      router.push('/tasks/zzz999');
      await tester.pumpAndSettle();
      final pushed = analyticsRoutePattern(
        router.routerDelegate.currentConfiguration,
      );
      expect(pushed, '/tasks/:taskId');
      expect(pushed, isNot(contains('zzz999')));
    });

    testWidgets('an unknown location is not_found', (tester) async {
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      router.go('/nope/123');
      await tester.pumpAndSettle();
      expect(
        analyticsRoutePattern(router.routerDelegate.currentConfiguration),
        'not_found',
      );
    });
  });

  group('navigator observer', () {
    test('named pageless routes only; unnamed routes are ignored', () {
      expect(
        AnalyticsNavigatorObserver.screenNameFor(
          MaterialPageRoute<void>(builder: (_) => const SizedBox()),
        ),
        isNull,
      );
      expect(
        AnalyticsNavigatorObserver.screenNameFor(
          MaterialPageRoute<void>(
            builder: (_) => const SizedBox(),
            settings: const RouteSettings(name: '/penalties'),
          ),
        ),
        '/penalties',
      );
      expect(
        AnalyticsNavigatorObserver.screenNameFor(
          MaterialPageRoute<void>(
            builder: (_) => const SizedBox(),
            settings: const RouteSettings(name: 'dialog-x'),
          ),
        ),
        isNull,
      );
    });

    test('HR inner pages (title may be a delegate name) are never sent', () {
      expect(
        AnalyticsNavigatorObserver.screenNameFor(
          MaterialPageRoute<void>(
            builder: (_) => const SizedBox(),
            settings: const RouteSettings(name: '${kHrInnerRoutePrefix}A B C'),
          ),
        ),
        isNull,
      );
      expect(
        AnalyticsNavigatorObserver.screenNameFor(
          MaterialPageRoute<void>(
            builder: (_) => const SizedBox(),
            settings: const RouteSettings(
              name: '$kHrInnerRoutePrefix/hr/delegates',
            ),
          ),
        ),
        isNull,
      );
    });
  });

  group('wiring (store build)', () {
    late FakeBackend backend;

    setUp(() async {
      AnalyticsService.debugReset();
      AnalyticsService.debugOverrideGates(
        enabledForEnv: true,
        storeBuild: true,
      );
      backend = FakeBackend();
      SharedPreferences.setMockInitialValues({});
      await AnalyticsService.initialize(
        prefs: await SharedPreferences.getInstance(),
        gateReady: () async {},
        backend: backend,
        killSwitch: FakeKillSwitch(true),
      );
      await Future<void>.delayed(Duration.zero);
      backend.calls.clear();
    });

    tearDown(AnalyticsService.debugReset);

    test('sign-in sets role + hashed company, never uid/phone/name', () async {
      trackBlocTransition(
        _bloc,
        _t(
          const LoginRequested(phoneNumber: '01000000000', password: 'x'),
          AuthLoading(),
          AuthAuthenticated(delegate: _delegate),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      final hash = AnalyticsService.companyIdHash('comp1');
      expect(backend.calls, [
        'event:login_success:{method: manual}',
        'prop:role=delegate',
        'prop:company_id_hash=$hash',
        'prop:private_label=false',
      ]);
      final all = backend.calls.join(' ');
      for (final secret in [
        'u1',
        '01000000000',
        '29001010101010',
        'comp1',
        'A B C',
      ]) {
        expect(all, isNot(contains(secret)));
      }
    });

    test('trackBlocTransition remembers the reported sync per bloc', () async {
      const loaded = AttendanceHistoryLoaded(
        history: [],
        lastSync: AttendanceSyncResult(
          id: 1,
          status: SyncStatus.success,
          announce: false,
        ),
      );
      final bloc = Object();
      analyticsPendingOfflineCount = (_) => 1;
      trackBlocEvent(bloc, const SyncRequested(userId: 'u1'));
      trackBlocTransition(
        bloc,
        _t(const SyncRequested(), AttendanceLoading(), loaded),
      );
      trackBlocTransition(
        bloc,
        _t(_checkIn, const AttendanceError(message: 'x'), loaded),
      );
      trackBlocTransition(
        bloc,
        _t(const SyncRequested(), AttendanceLoading(), loaded),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        backend.calls.where((c) => c.contains('offline_sync_done')),
        hasLength(1),
      );
    });

    group('offline_sync_done only when records were waiting', () {
      AttendanceHistoryLoaded loaded(int id, SyncStatus status) =>
          AttendanceHistoryLoaded(
            history: const [],
            lastSync: AttendanceSyncResult(
              id: id,
              status: status,
              announce: false,
            ),
          );
      final pending = <String, int>{};

      setUp(() {
        pending.clear();
        analyticsPendingOfflineCount = (uid) => pending[uid] ?? 0;
      });
      tearDown(() => analyticsPendingOfflineCount = null);

      Future<List<String>> run(Object bloc, Object? event, int id) async {
        trackBlocEvent(bloc, event);
        trackBlocTransition(
          bloc,
          _t(
            event,
            const AttendanceHistoryLoaded(history: []),
            loaded(id, SyncStatus.success),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        return backend.calls
            .where((c) => c.contains('offline_sync_done'))
            .toList();
      }

      test('empty queue (opening the tab, refresh): no event', () async {
        expect(
          await run(Object(), const SyncRequested(userId: 'u1'), 1),
          isEmpty,
        );
      });

      test('view-only screen (empty user id): no event', () async {
        pending['u1'] = 3;
        expect(await run(Object(), const SyncRequested(), 1), isEmpty);
      });

      test('records waiting: one event per sync, then none', () async {
        final bloc = Object();
        pending['u1'] = 2;
        expect(
          await run(bloc, const SyncRequested(userId: 'u1'), 1),
          hasLength(1),
        );
        // Queue sent: the next sync (tab opened again) is not counted.
        pending['u1'] = 0;
        expect(
          await run(bloc, const SyncRequested(userId: 'u1'), 2),
          hasLength(1),
        );
      });

      for (final status in [SyncStatus.failure, SyncStatus.rejected]) {
        test('records waiting and the sync ends $status: sent', () async {
          final bloc = Object();
          pending['u1'] = 1;
          trackBlocEvent(bloc, const SyncRequested(userId: 'u1'));
          trackBlocTransition(
            bloc,
            _t(
              const SyncRequested(userId: 'u1'),
              const AttendanceHistoryLoaded(history: []),
              loaded(5, status),
            ),
          );
          await Future<void>.delayed(Duration.zero);
          expect(backend.calls.where((c) => c.contains('offline_sync_done')), [
            'event:offline_sync_done:{result: ${status.name}}',
          ]);
        });
      }
    });

    test('a later sign-in keeps the private_label the screen sent', () async {
      AnalyticsService.setPrivateLabel(true);
      trackBlocTransition(
        _bloc,
        _t(
          OrganizationSelected(delegate: _delegate, rememberMe: false),
          AuthLoading(),
          AuthAuthenticated(delegate: _delegate),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(backend.calls.last, 'prop:private_label=true');
    });

    test('closing a named route reports the page under it again', () async {
      var routerReports = 0;
      AnalyticsNavigatorObserver.onRouterPageVisible = () => routerReports++;
      addTearDown(() => AnalyticsNavigatorObserver.onRouterPageVisible = null);
      final observer = AnalyticsNavigatorObserver();
      final named = MaterialPageRoute<void>(
        builder: (_) => const SizedBox(),
        settings: const RouteSettings(name: '/x'),
      );
      final unnamed = MaterialPageRoute<void>(builder: (_) => const SizedBox());
      observer.didPush(named, null);
      observer.didPop(named, null);
      expect(routerReports, 1);
      observer.didPop(unnamed, null);
      expect(routerReports, 1, reason: 'unnamed routes are ignored');
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, ['screen:/x']);
    });

    test('sign-out from a signed-in state clears the user', () async {
      trackBlocTransition(
        _bloc,
        _t(
          const SessionLostDetected(),
          AuthLoading(),
          const AuthUnauthenticated(),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, isEmpty, reason: 'not signed in before');
      trackBlocTransition(
        _bloc,
        _t(
          const LogoutRequested(),
          AuthLoading(),
          const AuthUnauthenticated(fromLogout: true),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(backend.calls.first, 'userId:null');
      expect(backend.calls.last, 'reset');
    });

    test('app_update_prompt once when the gate blocks', () async {
      final decision = ValueNotifier(AppVersionGateDecision.allowed);
      attachUpdatePromptTracking(
        decision: decision,
        platform: TargetPlatform.android,
      );
      decision.value = const AppVersionGateDecision(
        updateRequired: true,
        currentVersion: '1.0.0',
        minVersion: '2.0.0',
        storeUrl: '',
      );
      decision.value = const AppVersionGateDecision(
        updateRequired: true,
        currentVersion: '1.0.0',
        minVersion: '3.0.0',
        storeUrl: '',
      );
      await Future<void>.delayed(Duration.zero);
      expect(backend.calls, ['event:app_update_prompt:{platform: android}']);
    });
  });
}

Future<void> _resolve(String code) async {}

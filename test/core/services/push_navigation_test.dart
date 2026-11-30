import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/core/services/push_navigation.dart';
import 'package:delegate_app/core/services/push_route.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

Delegate _viewer(UserRole role) => Delegate(
  uid: 'u1',
  firstName: 'Fake',
  middleName: '',
  lastName: 'User',
  fullName: 'Fake User',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01500000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: 'Org',
  companyUID: 'co',
  companyName: 'Co',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  version: 1,
  documents: const [],
  role: role,
);

PhotoPermission _approved() => PhotoPermission(
  uid: 'pp1',
  organizationUID: 'org',
  companyUID: 'co',
  companyName: 'Co',
  branchIds: const [],
  branchNames: const [],
  startDate: DateTime(2026, 11, 29),
  endDate: DateTime(2026, 11, 30),
  status: 'approved',
  requestedBy: 'u1',
  createdAt: DateTime(2026, 11, 28),
  updatedAt: DateTime(2026, 11, 28),
  isSupervisorEnabled: true,
);

const _photo = {
  'type': 'photo_permission',
  'permissionId': 'pp1',
  'organizationId': 'org',
  'companyId': 'co',
};

void main() {
  group('payload', () {
    test('JSON round trip keeps permissionId and drops nulls', () {
      final text = encodePushPayload({..._photo, 'taskId': null, 'extra': 3});
      expect(decodePushPayload(text), {..._photo, 'extra': '3'});
    });

    test('the old type|taskId|organizationId text still opens a task', () {
      expect(decodePushPayload('task|t1|org'), {
        'type': 'task',
        'taskId': 't1',
        'organizationId': 'org',
      });
      // The old text wrote "null" for a missing taskId: not a task.
      final old = decodePushPayload('photo_permission|null|org')!;
      expect(pushTargetFor(old, viewer: _viewer(UserRole.admin)), isNull);
    });

    test('empty, short or broken payloads are ignored', () {
      expect(decodePushPayload(null), isNull);
      expect(decodePushPayload(''), isNull);
      expect(decodePushPayload('a|b'), isNull);
      expect(decodePushPayload('{not json'), isNull);
    });
  });

  group('resolvePushTarget', () {
    test('reads the permission only for a delegate photo push', () async {
      var reads = 0;
      Future<PhotoPermission?> load(Map<String, dynamic> _) async {
        reads++;
        return _approved();
      }

      final now = () => DateTime(2026, 11, 29, 12);
      final admin = await resolvePushTarget(
        _photo,
        viewer: () => _viewer(UserRole.admin),
        loadPermission: load,
        now: now,
      );
      expect(admin!.location, startsWith('/photo-permissions/supervisor'));
      expect(reads, 0);

      final delegate = await resolvePushTarget(
        _photo,
        viewer: () => _viewer(UserRole.delegate),
        loadPermission: load,
        now: now,
      );
      expect(delegate!.location, '/photo-permissions/delegate');
      expect(
        (delegate.extra as DelegateCameraArgs).initialPermission!.uid,
        'pp1',
      );
      expect(reads, 1);
    });
  });

  group('viewerFromContext', () {
    testWidgets('reads the signed-in user from the AuthBloc in the tree', (
      t,
    ) async {
      final bloc = _MockAuthBloc();
      final user = _viewer(UserRole.admin);
      when(() => bloc.state).thenReturn(AuthAuthenticated(delegate: user));
      final key = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: bloc,
          child: MaterialApp(navigatorKey: key, home: const SizedBox()),
        ),
      );
      expect(viewerFromContext(key.currentContext), same(user));
    });

    testWidgets('no AuthBloc above, signed out, or no context: null', (
      t,
    ) async {
      final key = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        MaterialApp(navigatorKey: key, home: const SizedBox()),
      );
      expect(viewerFromContext(key.currentContext), isNull);
      expect(viewerFromContext(null), isNull);

      final bloc = _MockAuthBloc();
      when(() => bloc.state).thenReturn(AuthInitial());
      await t.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: bloc,
          child: MaterialApp(navigatorKey: key, home: const SizedBox()),
        ),
      );
      expect(viewerFromContext(key.currentContext), isNull);
    });
  });
}

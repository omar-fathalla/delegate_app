import 'package:delegate_app/core/services/push_navigation.dart';
import 'package:delegate_app/core/services/push_route.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';

Delegate _viewer(UserRole role) => Delegate(
  uid: 'u1',
  firstName: 'Fake',
  middleName: '',
  lastName: 'User',
  fullName: 'Fake User',
  nationalityID: '00000000000001',
  motherName: '',
  city: '',
  phoneNumber: '01500000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990, 1, 1),
  organizationUID: 'org-1',
  organizationName: 'Fake Org',
  companyUID: 'co-1',
  companyName: 'Fake Co',
  status: DelegateStatus.active,
  delegatePublicId: 'D-1',
  allReceiptCodes: const [],
  createdAt: DateTime(2026, 1, 1),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

PhotoPermission _permission({
  String id = 'pp1',
  String status = 'approved',
  DateTime? start,
  DateTime? end,
  bool enabled = true,
  String org = 'org-1',
}) => PhotoPermission(
  uid: id,
  organizationUID: org,
  companyUID: 'co-1',
  companyName: 'Fake Co',
  branchIds: const ['br1'],
  branchNames: const ['Fake Branch'],
  startDate: start ?? DateTime(2026, 11, 29),
  endDate: end ?? DateTime(2026, 11, 30),
  status: status,
  requestedBy: 'u1',
  createdAt: DateTime(2026, 11, 28),
  updatedAt: DateTime(2026, 11, 28),
  isSupervisorEnabled: enabled,
);

const _photo = {
  'type': 'photo_permission',
  'permissionId': 'pp1',
  'organizationId': 'org-1',
  'companyId': 'co-1',
  'taskId': '',
};

final _now = DateTime(2026, 11, 29, 21);

void main() {
  group('pushValue', () {
    test('missing, empty, blank and the text "null" are absent', () {
      expect(pushValue({}, 'k'), isNull);
      expect(pushValue({'k': ''}, 'k'), isNull);
      expect(pushValue({'k': '  '}, 'k'), isNull);
      expect(pushValue({'k': 'null'}, 'k'), isNull);
      expect(pushValue({'k': ' x '}, 'k'), 'x');
    });
  });

  group('pushTargetFor', () {
    test('a task push opens the task with go, as before', () {
      final t = pushTargetFor({
        'type': 'task',
        'taskId': 't1',
      }, viewer: _viewer(UserRole.delegate));
      expect(t!.location, '/tasks/t1');
      expect(t.push, isFalse);
    });

    // TAS-532: the task's chain rides along, so the loader reads from it.
    test('a task push carries its chain as ?org=', () {
      final t = pushTargetFor({
        'type': 'task',
        'taskId': 't1',
        'organizationId': 'o2',
      });
      expect(t!.location, '/tasks/t1?org=o2');
      expect(t.push, isFalse);
    });

    test('no / empty / "null" / bad organizationId: plain /tasks/<id>', () {
      for (final org in [null, '', '  ', 'null', 'a/b']) {
        final t = pushTargetFor({
          'type': 'task',
          'taskId': 't1',
          'organizationId': ?org,
        });
        expect(t!.location, '/tasks/t1', reason: '$org');
      }
    });

    // TAS-1106
    test('a guide video push opens «شرح التطبيق» on its video', () {
      for (final role in [UserRole.delegate, UserRole.admin]) {
        final t = pushTargetFor({
          'type': 'help_video',
          'videoId': 'v 1',
        }, viewer: _viewer(role));
        expect(t!.location, '/help-videos?video=v+1');
        expect(t.push, isTrue);
        expect((t.extra as Delegate).role, role);
      }
      expect(
        pushTargetFor({
          'type': 'help_video',
        }, viewer: _viewer(UserRole.delegate))!.location,
        '/help-videos',
      );
    });

    test('a guide video push opens nothing for other roles or signed out', () {
      final data = {'type': 'help_video', 'videoId': 'v1'};
      expect(pushTargetFor(data), isNull);
      expect(pushTargetFor(data, viewer: _viewer(UserRole.hr)), isNull);
    });

    test('the chain id is encoded', () {
      final t = pushTargetFor({
        'type': 'task',
        'taskId': 't1',
        'organizationId': 'o 2&x=1',
      });
      expect(t!.location, '/tasks/t1?org=o+2%26x%3D1');
      expect(Uri.parse(t.location).queryParameters['org'], 'o 2&x=1');
    });

    test('the old type|taskId|organizationId payload keeps its chain', () {
      final t = pushTargetFor(decodePushPayload('task|t1|o2')!);
      expect(t!.location, '/tasks/t1?org=o2');
      final none = pushTargetFor(decodePushPayload('task|t1|null')!);
      expect(none!.location, '/tasks/t1');
    });

    test('taskOrgParam trims and drops empty, "null" and slashes', () {
      expect(taskOrgParam(' o2 '), 'o2');
      expect(taskOrgParam(null), isNull);
      expect(taskOrgParam(''), isNull);
      expect(taskOrgParam('null'), isNull);
      expect(taskOrgParam('o/2'), isNull);
    });

    test('taskId "null" (old local payload) is not a task', () {
      expect(pushTargetFor({'type': 'task', 'taskId': 'null'}), isNull);
    });

    // TAS-1100: the cases of the removed task_push_route_test.dart.
    test('a task push with no or blank taskId stays put', () {
      expect(pushTargetFor({'type': 'task'}), isNull);
      expect(pushTargetFor({'type': 'task', 'taskId': ''}), isNull);
      expect(pushTargetFor({'type': 'task', 'taskId': '  '}), isNull);
      expect(pushTargetFor({}), isNull);
    });

    test('unknown type, no permissionId, or no viewer stays put', () {
      final admin = _viewer(UserRole.admin);
      expect(pushTargetFor({'type': 'penalty'}, viewer: admin), isNull);
      expect(
        pushTargetFor({'type': 'photo_permission'}, viewer: admin),
        isNull,
      );
      expect(
        pushTargetFor({
          'type': 'photo_permission',
          'permissionId': 'null',
        }, viewer: admin),
        isNull,
      );
      expect(pushTargetFor(_photo), isNull);
    });

    test('every UserRole maps to the screen it opens today', () {
      const supervisor = '/photo-permissions/supervisor?permissionId=pp1';
      const marketing = '/photo-permissions/marketing?permissionId=pp1';
      final expected = <UserRole, String?>{
        UserRole.admin: supervisor,
        UserRole.organizationAdmin: marketing,
        UserRole.branchesMarketingManager: marketing,
        UserRole.marketing: marketing,
        UserRole.marketingPromotion: marketing,
        UserRole.technicalSupport: marketing,
        UserRole.superAdmin: null,
        UserRole.hr: null,
        UserRole.accountant: null,
        // A delegate without the permission doc stays put.
        UserRole.delegate: null,
      };
      expect(
        expected.keys.toSet(),
        UserRole.values.toSet(),
        reason: 'a new role must be mapped here',
      );
      for (final role in UserRole.values) {
        final viewer = _viewer(role);
        final t = pushTargetFor(_photo, viewer: viewer, now: _now);
        expect(t?.location, expected[role], reason: '$role');
        if (t != null) {
          expect(t.push, isTrue, reason: '$role opens with push');
          expect(t.extra, same(viewer), reason: '$role extra is the viewer');
        }
        // The in-app «عرض الطلب» button shows exactly for roles with a screen
        // (the delegate's screen depends on the permission doc).
        expect(
          roleOpensPhotoRequest(role),
          expected[role] != null || role == UserRole.delegate,
          reason: '$role button',
        );
      }
    });

    test('the permissionId is URL-encoded in the location', () {
      final t = pushTargetFor({
        'type': 'photo_permission',
        'permissionId': 'a b/c',
      }, viewer: _viewer(UserRole.admin));
      expect(Uri.parse(t!.location).queryParameters['permissionId'], 'a b/c');
    });

    test('delegate: an approved permission running today opens the capture '
        'screen on it', () {
      final viewer = _viewer(UserRole.delegate);
      final p = _permission();
      final t = pushTargetFor(_photo, viewer: viewer, permission: p, now: _now);
      expect(t!.location, '/photo-permissions/delegate');
      expect(t.push, isTrue);
      final args = t.extra as DelegateCameraArgs;
      expect(args.delegate, same(viewer));
      expect(args.initialPermission, same(p));
    });

    test('delegate: rejected, not started, ended, disabled or another '
        'permission stays put', () {
      final viewer = _viewer(UserRole.delegate);
      for (final p in [
        _permission(status: 'rejected'),
        _permission(status: 'pending'),
        _permission(start: DateTime(2026, 11, 30), end: DateTime(2026, 12, 1)),
        _permission(start: DateTime(2026, 11, 20), end: DateTime(2026, 11, 28)),
        _permission(enabled: false),
        _permission(id: 'other'),
        _permission(org: 'org-2'),
      ]) {
        expect(
          pushTargetFor(_photo, viewer: viewer, permission: p, now: _now),
          isNull,
          reason: '${p.uid} ${p.status} ${p.startDate}',
        );
      }
    });
  });

  group('pushNeedsPermission', () {
    test('only a delegate photo-permission push reads the doc', () {
      expect(pushNeedsPermission(_photo, _viewer(UserRole.delegate)), isTrue);
      expect(pushNeedsPermission(_photo, _viewer(UserRole.admin)), isFalse);
      expect(pushNeedsPermission(_photo, null), isFalse);
      expect(
        pushNeedsPermission({
          'type': 'task',
          'taskId': 't1',
        }, _viewer(UserRole.delegate)),
        isFalse,
      );
    });
  });
}

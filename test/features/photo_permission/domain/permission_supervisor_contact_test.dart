import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/permission_supervisor_contact.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-656: «تواصل مع مشرف الشركة» on the photo-permissions screen.
const _org = 'seed-fake-hr-org';
const _co = 'seed-fake-co-alpha';

PhotoPermission _permission(String requestedBy) => PhotoPermission(
  uid: 'seed-fake-perm-tas656',
  organizationUID: _org,
  companyUID: _co,
  companyName: 'Fake Company Alpha',
  branchIds: const [],
  branchNames: const [],
  startDate: DateTime(2026, 11, 30),
  endDate: DateTime(2026, 12, 1),
  status: 'approved',
  requestedBy: requestedBy,
  createdAt: DateTime(2026, 11, 30),
  updatedAt: DateTime(2026, 11, 30),
  isSupervisorEnabled: true,
);

CollectionReference<Map<String, dynamic>> _admins(FirebaseFirestore fs) => fs
    .collection('organizations')
    .doc(_org)
    .collection('companies')
    .doc(_co)
    .collection('admins');

/// `users` reads are denied by the rules (e.g. branches marketing, or a
/// requester in another chain): the next source must still be tried.
class _UsersDeniedFirestore extends FakeFirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    if (path == 'users') {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    }
    return super.collection(path);
  }
}

void main() {
  group('canContactCompanySupervisor', () {
    test('hidden for the marketing roles (TAS-612 decision)', () {
      expect(canContactCompanySupervisor(UserRole.marketing), isFalse);
      expect(canContactCompanySupervisor(UserRole.marketingPromotion), isFalse);
      expect(
        canContactCompanySupervisor(UserRole.branchesMarketingManager),
        isFalse,
      );
    });

    test('kept for chain admin, super admin and technical support', () {
      expect(canContactCompanySupervisor(UserRole.organizationAdmin), isTrue);
      expect(canContactCompanySupervisor(UserRole.superAdmin), isTrue);
      expect(canContactCompanySupervisor(UserRole.technicalSupport), isTrue);
    });
  });

  group('resolvePermissionSupervisorContact', () {
    test('company supervisor requester: from users', () async {
      final fs = FakeFirebaseFirestore();
      await fs.collection('users').doc('sup').set({
        'role': 'supervisor',
        'fullName': 'Fake Company Supervisor alpha',
        'phoneNumber': '01000000005',
      });
      final c = await resolvePermissionSupervisorContact(
        fs,
        _permission('sup'),
      );
      expect(c?['name'], 'Fake Company Supervisor alpha');
      expect(c?['phone'], '01000000005');
    });

    test(
      'HR requester is not shown as the supervisor: admins instead',
      () async {
        final fs = FakeFirebaseFirestore();
        await fs.collection('users').doc('hr').set({
          'role': 'hr',
          'fullName': 'Fake HR',
          'phoneNumber': '01000000006',
        });
        await _admins(fs).doc('sup').set({
          'name': 'Fake Company Supervisor alpha',
          'phone': '01000000005',
        });
        final c = await resolvePermissionSupervisorContact(
          fs,
          _permission('hr'),
        );
        expect(c?['phone'], '01000000005');
        expect(c?['name'], 'Fake Company Supervisor alpha');
      },
    );

    test('admins/{requestedBy} when users has no supervisor', () async {
      final fs = FakeFirebaseFirestore();
      await _admins(
        fs,
      ).doc('sup').set({'name': 'مشرف', 'phone': '01000000014'});
      await _admins(
        fs,
      ).doc('other').set({'name': 'آخر', 'phone': '01000000099'});
      final c = await resolvePermissionSupervisorContact(
        fs,
        _permission('sup'),
      );
      expect(c?['phone'], '01000000014');
    });

    test('users denied: the next source is still tried', () async {
      final fs = _UsersDeniedFirestore();
      await _admins(
        fs,
      ).doc('sup').set({'name': 'مشرف', 'phone': '01000000005'});
      final c = await resolvePermissionSupervisorContact(
        fs,
        _permission('sup'),
      );
      expect(c?['phone'], '01000000005');
    });

    test('never reads the company document (TAS-524)', () async {
      final fs = FakeFirebaseFirestore();
      await fs
          .collection('organizations')
          .doc(_org)
          .collection('companies')
          .doc(_co)
          .set({'phone': '01099999999', 'supervisorPhone': '01099999998'});
      final c = await resolvePermissionSupervisorContact(fs, _permission('x'));
      expect(c, isNull);
    });

    test('admin docs without a phone are skipped', () async {
      final fs = FakeFirebaseFirestore();
      await _admins(fs).doc('a').set({'name': 'بدون رقم', 'phone': ''});
      expect(
        await resolvePermissionSupervisorContact(fs, _permission('a')),
        isNull,
      );
    });
  });
}

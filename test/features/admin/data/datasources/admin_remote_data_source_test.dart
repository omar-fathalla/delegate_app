import 'package:cloud_functions/cloud_functions.dart';
import 'package:mocktail/mocktail.dart';
import 'package:delegate_app/features/admin/data/datasources/admin_remote_data_source.dart';
import 'package:delegate_app/features/admin/data/models/admin_user_model.dart';
import 'package:delegate_app/features/admin/data/models/branch_model.dart';
import 'package:delegate_app/core/services/branches_session_cache.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_hold_access.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AdminRemoteDataSourceImpl dataSource;
  late FakeFirebaseFirestore fakeFirestore;

  setUp(() {
    fakeFirestore = FakeFirebaseFirestore();
    dataSource = AdminRemoteDataSourceImpl(firestore: fakeFirestore);
  });

  group('BranchesSessionCache invalidation', () {
    setUp(() {
      BranchesSessionCache.invalidate();
      BranchesSessionCache.debugSessionKey = () => 'u1';
    });
    tearDown(() {
      BranchesSessionCache.invalidate();
      BranchesSessionCache.debugSessionKey = null;
    });

    test('addBranch refreshes the cached branches list', () async {
      expect(await BranchesSessionCache.load(fakeFirestore), isEmpty);
      await dataSource.addBranch(
        BranchModel(
          id: '',
          branchName: 'فرع جديد',
          latitude: 30,
          longitude: 31,
          geofenceRadius: 100,
        ),
      );
      final after = await BranchesSessionCache.load(fakeFirestore);
      expect(after.map((d) => d['branchName']), contains('فرع جديد'));
    });

    test('deleteBranch refreshes the cached branches list', () async {
      await fakeFirestore.collection('branches').doc('b1').set({
        'branchName': 'قديم',
        'organizationUID': 'o1',
      });
      await fakeFirestore
          .collection('organizations')
          .doc('o1')
          .collection('branches')
          .doc('b1')
          .set({'branchName': 'قديم'});
      expect(await BranchesSessionCache.load(fakeFirestore), hasLength(1));
      await dataSource.deleteBranch('b1');
      expect(await BranchesSessionCache.load(fakeFirestore), isEmpty);
    });

    test(
      'deleteBranch of a branch without org also refreshes the cache',
      () async {
        await fakeFirestore.collection('branches').doc('b2').set({
          'branchName': 'بدون منظمة',
        });
        expect(await BranchesSessionCache.load(fakeFirestore), hasLength(1));
        await dataSource.deleteBranch('b2');
        expect(await BranchesSessionCache.load(fakeFirestore), isEmpty);
      },
    );

    test('updateBranch refreshes the cached branches list', () async {
      await fakeFirestore.collection('branches').doc('b1').set({
        'branchName': 'قديم',
      });
      expect(
        (await BranchesSessionCache.load(fakeFirestore)).single['branchName'],
        'قديم',
      );
      await dataSource.updateBranch(
        BranchModel(
          id: 'b1',
          branchName: 'جديد',
          latitude: 30,
          longitude: 31,
          geofenceRadius: 100,
        ),
      );
      expect(
        (await BranchesSessionCache.load(fakeFirestore)).single['branchName'],
        'جديد',
      );
    });
  });

  group('getBranches', () {
    test('should return list of branches from Firestore', () async {
      await fakeFirestore.collection('branches').doc('b1').set({
        'branchName': 'الفرع الرئيسي',
        'location': {'latitude': 30.0444, 'longitude': 31.2357},
        'geofenceRadius': 200.0,
      });
      await fakeFirestore.collection('branches').doc('b2').set({
        'branchName': 'فرع المعادي',
        'location': {'latitude': 29.96, 'longitude': 31.25},
        'geofenceRadius': 150.0,
      });

      final result = await dataSource.getBranches();

      expect(result.length, 2);
      expect(result.first.branchName, 'الفرع الرئيسي');
      expect(result.first.latitude, 30.0444);
    });

    test('should return empty list when no branches exist', () async {
      final result = await dataSource.getBranches();
      expect(result, isEmpty);
    });
  });

  group('addBranch', () {
    test('should add branch and return model with generated id', () async {
      const branch = BranchModel(
        id: '',
        branchName: 'فرع جديد',
        latitude: 30.1,
        longitude: 31.3,
        geofenceRadius: 100.0,
      );

      final result = await dataSource.addBranch(branch);

      expect(result.id, isNotEmpty);
      expect(result.branchName, 'فرع جديد');
      expect(result.latitude, 30.1);

      // Verify Firestore state
      final doc = await fakeFirestore
          .collection('branches')
          .doc(result.id)
          .get();
      expect(doc.exists, true);
      expect(doc.data()!['branchName'], 'فرع جديد');
    });
  });

  group('updateBranch', () {
    test('should update branch data in Firestore', () async {
      await fakeFirestore.collection('branches').doc('b1').set({
        'branchName': 'الفرع القديم',
        'location': {'latitude': 30.0, 'longitude': 31.0},
        'geofenceRadius': 100.0,
      });

      const updatedBranch = BranchModel(
        id: 'b1',
        branchName: 'الفرع المحدّث',
        latitude: 30.5,
        longitude: 31.5,
        geofenceRadius: 250.0,
      );

      final result = await dataSource.updateBranch(updatedBranch);

      expect(result.branchName, 'الفرع المحدّث');

      // Verify Firestore state
      final doc = await fakeFirestore.collection('branches').doc('b1').get();
      expect(doc.data()!['branchName'], 'الفرع المحدّث');
    });
  });

  group('deleteBranch', () {
    test('should remove branch from Firestore', () async {
      await fakeFirestore.collection('branches').doc('b1').set({
        'branchName': 'فرع للحذف',
        'location': {'latitude': 30.0, 'longitude': 31.0},
        'geofenceRadius': 100.0,
      });

      await dataSource.deleteBranch('b1');

      final doc = await fakeFirestore.collection('branches').doc('b1').get();
      expect(doc.exists, false);
    });
  });

  group('createAdmin', () {
    test(
      'calls createStaffUser with no password and writes nothing client-side',
      () async {
        final functions = _MockFunctions();
        final callable = _MockCallable();
        final result = _MockResult();
        Map<String, dynamic>? sent;
        when(
          () => functions.httpsCallable('createStaffUser'),
        ).thenReturn(callable);
        when(() => result.data).thenReturn({'uid': 'new-uid'});
        when(() => callable.call<Map<String, dynamic>>(any())).thenAnswer((
          inv,
        ) async {
          sent = Map<String, dynamic>.from(
            inv.positionalArguments.first as Map,
          );
          return result;
        });
        final ds = AdminRemoteDataSourceImpl(
          firestore: fakeFirestore,
          functions: functions,
        );
        final admin = AdminUserModel(
          uid: '',
          phoneNumber: '01000000000',
          email: 'test@test.com',
          displayName: 'Test',
          role: 'company-admin',
          organizationUID: 'o1',
          companyUID: 'c1',
          createdAt: DateTime.now(),
          createdBy: 'admin',
          temporaryPassword: '',
        );

        final created = await ds.createAdmin(admin);
        expect(created.uid, 'new-uid');
        expect(sent!['email'], 'test@test.com');
        expect(
          sent!.keys.any((k) => k.toLowerCase().contains('password')),
          isFalse,
        );
        expect((await fakeFirestore.collection('users').get()).docs, isEmpty);
        expect((await fakeFirestore.collection('mail').get()).docs, isEmpty);
      },
    );
  });

  group('getAdmins', () {
    test('should return list of admins', () async {
      await fakeFirestore.collection('users').add({
        'role': 'company-admin',
        'email': 'admin@test.com',
        'displayName': 'Admin 1',
      });
      await fakeFirestore.collection('users').add({
        'role': 'user',
        'email': 'user@test.com',
      });

      final result = await dataSource.getAdmins();
      expect(result.length, 1);
      expect(result.first.email, 'admin@test.com');
    });
  });
  group(
    'getCompanyDelegates skips ghost docs (no name, phone or national ID)',
    () {
      const ghost = {
        'boundDeviceId': 'RP1A.200720.011',
        'boundDeviceModel': 'OPPO CPH1989',
        'boundDeviceBrand': 'OPPO',
        'boundDeviceOs': 'Android 11 (SDK 30)',
        'isDeviceLocked': true,
        'position': 'Promoter',
        'delegatePublicId': 'DEL-6179',
      };

      Future<void> seed() async {
        await fakeFirestore.collection('organizations').doc('o1').set({
          'name': 'fathalla market',
        });
        final del = fakeFirestore
            .collection('organizations')
            .doc('o1')
            .collection('companies')
            .doc('c1')
            .collection('delegates');
        await del.doc('real1').set({
          'uid': 'real1',
          'fullName': 'Salma saber Abdelsalam',
          'phoneNumber': '01227420366',
          'companyUID': 'c1',
          'organizationUID': 'o1',
          'status': 'active',
        });
        await del.doc('nameOnlyPhone').set({
          'uid': 'nameOnlyPhone',
          'phoneNumber': '01091737301',
          'companyUID': 'c1',
          'status': 'active',
        });
        await del.doc('ghost1').set(ghost);
        await del.doc('ghost2').set({
          ...ghost,
          'forceLogoutAt': 1,
          'requireReLogin': false,
        });
      }

      test('direct org path (payroll / attendance / dashboard)', () async {
        await seed();
        final list = await dataSource.getCompanyDelegates('o1', 'c1');
        expect(list.map((d) => d.uid).toSet(), {'real1', 'nameOnlyPhone'});
        expect(
          list.every((d) => d.fullName.isNotEmpty || d.phoneNumber.isNotEmpty),
          isTrue,
        );
      });

      test('all-organizations path', () async {
        await seed();
        final list = await dataSource.getCompanyDelegates('all', 'c1');
        expect(list.map((d) => d.uid).toSet(), {'real1', 'nameOnlyPhone'});
      });

      test('org-wide path (no company)', () async {
        await seed();
        await fakeFirestore
            .collection('organizations')
            .doc('o1')
            .collection('companies')
            .doc('c1')
            .set({'name': 'new start'});
        final list = await dataSource.getCompanyDelegates('o1', '');
        expect(list.map((d) => d.uid), isNot(contains('ghost1')));
        expect(list.map((d) => d.uid), isNot(contains('ghost2')));
        expect(list.map((d) => d.uid), contains('real1'));
      });
    },
  );

  /// TAS-894: the super admin path (no chain, no company) loads the chains
  /// in parallel. The result is the same as the old one-by-one loop: every
  /// chain, every company, and on a duplicate uid the later chain's copy.
  test(
    'super admin path: every chain and company, later chain wins (TAS-894)',
    () async {
      Future<void> put(String org, String comp, String uid, String name) async {
        await fakeFirestore.collection('organizations').doc(org).set({
          'name': org,
        });
        await fakeFirestore
            .collection('organizations')
            .doc(org)
            .collection('companies')
            .doc(comp)
            .set({'name': comp});
        await fakeFirestore
            .collection('organizations')
            .doc(org)
            .collection('companies')
            .doc(comp)
            .collection('delegates')
            .doc(uid)
            .set({
              'uid': uid,
              'fullName': name,
              'organizationUID': org,
              'companyUID': comp,
            });
      }

      await put('seed-fake-tas894-a', 'c1', 'd1', 'One');
      await put('seed-fake-tas894-a', 'c2', 'd2', 'Two');
      await put('seed-fake-tas894-b', 'c1', 'd3', 'Three');
      await put('seed-fake-tas894-b', 'c1', 'd1', 'One in B');

      final list = await dataSource.getCompanyDelegates('', '');
      final byUid = {for (final d in list) d.uid: d};
      expect(byUid.keys.toSet(), {'d1', 'd2', 'd3'});
      expect(byUid['d1']!.fullName, 'One in B');
      expect(dataSource.lastDelegatesWarning, isNull);
    },
  );

  /// TAS-894: on the super admin path a chain that fails (denied here) no
  /// longer fails the whole list: the other chains load and the warning says
  /// some chains are missing. If every chain fails, the error goes through
  /// the usual handling.
  group('super admin path with a chain that fails (TAS-894)', () {
    const rules = """
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /organizations/{org} {
      allow read, write: if true;
      match /{rest=**} {
        allow write: if true;
        allow read: if org != 'seed-fake-tas894-denied';
      }
    }
  }
}
""";

    Future<FakeFirebaseFirestore> seed(List<String> orgs) async {
      final db = FakeFirebaseFirestore(securityRules: rules);
      for (final org in orgs) {
        await db.collection('organizations').doc(org).set({'name': org});
        await db
            .collection('organizations')
            .doc(org)
            .collection('companies')
            .doc('c1')
            .set({'name': 'c1'});
        await db
            .collection('organizations')
            .doc(org)
            .collection('companies')
            .doc('c1')
            .collection('delegates')
            .doc('d-$org')
            .set({'uid': 'd-$org', 'fullName': 'Fake $org'});
      }
      return db;
    }

    test('one chain denied: the others load, with the warning', () async {
      final db = await seed(['seed-fake-tas894-ok', 'seed-fake-tas894-denied']);
      final ds = AdminRemoteDataSourceImpl(firestore: db);
      final list = await ds.getCompanyDelegates('', '');
      expect(list.map((d) => d.uid), contains('d-seed-fake-tas894-ok'));
      expect(
        list.map((d) => d.uid),
        isNot(contains('d-seed-fake-tas894-denied')),
      );
      expect(ds.lastDelegatesWarning, contains('(1)'));
    });

    test('every chain denied: the load fails', () async {
      final db = await seed(['seed-fake-tas894-denied']);
      final ds = AdminRemoteDataSourceImpl(firestore: db);
      await expectLater(ds.getCompanyDelegates('', ''), throwsA(anything));
    });
  });

  /// TAS-642: a delegate in two chains of one company (the autolink copy).
  /// The other chain's id sorts first, like `seed-fake-fathalla` before
  /// `seed-fake-hr-org`.
  group('getCompanyDelegates: the caller chain copy wins (TAS-642)', () {
    const own = 'seed-fake-hr-org';
    const other = 'seed-fake-fathalla';

    Future<void> seedCopies({
      required String ownStatus,
      required String otherStatus,
    }) async {
      for (final (org, status) in [(other, otherStatus), (own, ownStatus)]) {
        await fakeFirestore.collection('organizations').doc(org).set({
          'name': org,
        });
        await fakeFirestore
            .collection('organizations')
            .doc(org)
            .collection('companies')
            .doc('seed-fake-co-alpha')
            .collection('delegates')
            .doc('seed-fake-tas414-del')
            .set({
              'uid': 'seed-fake-tas414-del',
              'fullName': 'Fake Delegate TAS-414',
              'phoneNumber': '01000000414',
              'companyUID': 'seed-fake-co-alpha',
              'organizationUID': org,
              'status': status,
            });
      }
    }

    test(
      'the copy in the caller chain is shown, even if listed second',
      () async {
        await seedCopies(ownStatus: 'active', otherStatus: 'active');
        final list = await dataSource.getCompanyDelegates(
          '',
          'seed-fake-co-alpha',
          preferOrganizationUID: own,
        );
        expect(list, hasLength(1));
        expect(list.single.organizationUID, own);
        expect(list.single.allOrganizationNames, containsAll([own, other]));

        // The card's hold payload then goes to the caller's own chain.
        final payload = buildDelegateHoldPayload(
          callerRole: UserRole.admin,
          callerOrganizationUID: own,
          callerCompanyUID: 'seed-fake-co-alpha',
          uid: list.single.uid,
          organizationUID: list.single.organizationUID,
          companyUID: list.single.companyUID,
          op: 'add',
        );
        expect(payload, isNotNull);
        expect(payload!['orgId'], own);
      },
    );

    test(
      'a suspended copy in the caller chain beats an active one elsewhere',
      () async {
        await seedCopies(ownStatus: 'suspended', otherStatus: 'active');
        final list = await dataSource.getCompanyDelegates(
          '',
          'seed-fake-co-alpha',
          preferOrganizationUID: own,
        );
        expect(list.single.organizationUID, own);
        expect(list.single.status, DelegateStatus.suspended);
      },
    );

    test('without a preferred chain the old rule stays (HR, tasks)', () async {
      await seedCopies(ownStatus: 'active', otherStatus: 'active');
      final first = await dataSource.getCompanyDelegates(
        '',
        'seed-fake-co-alpha',
      );
      expect(first.single.organizationUID, other);

      await seedCopies(ownStatus: 'active', otherStatus: 'suspended');
      final live = await dataSource.getCompanyDelegates(
        '',
        'seed-fake-co-alpha',
      );
      expect(live.single.organizationUID, own);
    });

    test('TAS-1193: a copy its chain did not approve yet never hides the '
        'working one, in either list', () async {
      // The caller's own chain is the one still waiting.
      await seedCopies(ownStatus: 'pending', otherStatus: 'active');
      await fakeFirestore
          .doc(
            'organizations/$own/companies/seed-fake-co-alpha/delegates/'
            'seed-fake-tas414-del',
          )
          .update({'statusReason': 'create'});
      for (final org in [own, other]) {
        await fakeFirestore
            .doc('organizations/$org/companies/seed-fake-co-alpha')
            .set({'name': 'alpha'});
      }
      final company = await dataSource.getCompanyDelegates(
        '',
        'seed-fake-co-alpha',
        preferOrganizationUID: own,
      );
      final everyone = await dataSource.getCompanyDelegates('', '');
      for (final list in [company, everyone]) {
        final d = list.singleWhere((d) => d.uid == 'seed-fake-tas414-del');
        expect(d.organizationUID, other);
        expect(d.status, DelegateStatus.active);
        expect(d.allOrganizationNames, isNot(contains(own)));
      }
    });
  });
}

class _MockFunctions extends Mock implements FirebaseFunctions {}

class _MockCallable extends Mock implements HttpsCallable {}

class _MockResult extends Mock
    implements HttpsCallableResult<Map<String, dynamic>> {}

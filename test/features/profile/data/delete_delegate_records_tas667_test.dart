// TAS-667: deleting a delegate from the profile reports a partial delete
// instead of success, and each role runs only the steps the rules allow it
// (test/rules/tas667-profile-delete-steps.test.js).
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/profile/data/delete_delegate_records.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// A fake Firestore whose reads of some collections are denied, like the
/// rules deny them.
class _DenyingFirestore extends FakeFirebaseFirestore {
  _DenyingFirestore();

  final Set<String> deniedCollections = {};
  bool denyGroup = false;
  final List<String> groupQueries = [];
  final List<String> collectionsUsed = [];

  FirebaseException _denied(String what) => FirebaseException(
    plugin: 'cloud_firestore',
    code: 'permission-denied',
    message: 'denied: $what',
  );

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    collectionsUsed.add(path);
    if (deniedCollections.contains(path)) throw _denied(path);
    return super.collection(path);
  }

  @override
  CollectionReference<Map<String, dynamic>> collectionGroup(
    String collectionId,
  ) {
    groupQueries.add(collectionId);
    if (denyGroup) throw _denied('collectionGroup $collectionId');
    return super.collectionGroup(collectionId);
  }
}

void main() {
  const uid = 'seed-fake-tas667-d1';
  const co = 'seed-fake-tas667-co';
  const o1 = 'seed-fake-tas667-o1';
  const o2 = 'seed-fake-tas667-o2';
  const superAdmin = DelegateDeleteCaller(role: UserRole.superAdmin);
  const chainAdmin = DelegateDeleteCaller(
    role: UserRole.organizationAdmin,
    organizationUID: o1,
  );
  String copy(String org) => 'organizations/$org/companies/$co/delegates/$uid';

  late _DenyingFirestore db;

  setUp(() async {
    db = _DenyingFirestore();
    for (final org in [o1, o2]) {
      await db.doc('organizations/$org').set({'name': org});
      await db.doc(copy(org)).set({
        'uid': uid,
        'organizationUID': org,
        'companyUID': co,
      });
    }
    // Older top-level copies, one per chain.
    await db.doc('delegates/old-$o1').set({'uid': uid, 'organizationUID': o1});
    await db.doc('delegates/old-$o2').set({'uid': uid, 'organizationUID': o2});
    await db.doc('users/$uid').set({'role': 'delegate'});
    await db.doc('notifications/n1').set({'requestId': uid});
    db.collectionsUsed.clear();
    db.groupQueries.clear();
  });

  Future<bool> exists(String path) async => (await db.doc(path).get()).exists;

  test('the step table matches the rules test', () {
    expect(delegateDeleteStepsByRole[UserRole.superAdmin], {
      DelegateDeleteStep.chainCopies,
      DelegateDeleteStep.groupCopies,
      DelegateDeleteStep.notifications,
      DelegateDeleteStep.usersDoc,
      DelegateDeleteStep.storage,
    });
    expect(delegateDeleteStepsByRole[UserRole.organizationAdmin], {
      DelegateDeleteStep.chainCopies,
      DelegateDeleteStep.groupCopies,
    });
    // Every other role deletes nothing from the profile (TAS-659, TAS-666).
    for (final r in UserRole.values) {
      if (r == UserRole.superAdmin || r == UserRole.organizationAdmin) continue;
      expect(DelegateDeleteCaller(role: r).steps, isEmpty, reason: r.name);
    }
  });

  group('super admin', () {
    test(
      'full delete: every copy, notifications, users doc, storage',
      () async {
        var storageRan = false;
        final res = await deleteDelegateRecords(
          db,
          uid: uid,
          companyUID: co,
          caller: superAdmin,
          deleteStorage: () async => storageRan = true,
        );
        expect(res.isPartial, isFalse);
        expect(await exists(copy(o1)), isFalse);
        expect(await exists(copy(o2)), isFalse);
        expect(await exists('delegates/old-$o1'), isFalse);
        expect(await exists('delegates/old-$o2'), isFalse);
        expect(await exists('notifications/n1'), isFalse);
        expect(await exists('users/$uid'), isFalse);
        expect(storageRan, isTrue);
      },
    );

    test('step 1 fails: thrown, nothing deleted', () async {
      db.deniedCollections.add('organizations');
      await expectLater(
        deleteDelegateRecords(db, uid: uid, companyUID: co, caller: superAdmin),
        throwsA(isA<FirebaseException>()),
      );
      db.deniedCollections.clear();
      expect(await exists(copy(o1)), isTrue);
      expect(await exists('users/$uid'), isTrue);
      expect(await exists('notifications/n1'), isTrue);
    });

    test('step 2 fails after step 1: partial, the rest still runs', () async {
      db.denyGroup = true;
      final res = await deleteDelegateRecords(
        db,
        uid: uid,
        companyUID: co,
        caller: superAdmin,
      );
      expect(res.isPartial, isTrue);
      expect(res.failed.map((f) => f.step), [DelegateDeleteStep.groupCopies]);
      expect(await exists(copy(o1)), isFalse);
      expect(await exists('users/$uid'), isFalse);
    });

    test('cleanup errors are collected, not swallowed', () async {
      db.deniedCollections.add('notifications');
      final res = await deleteDelegateRecords(
        db,
        uid: uid,
        companyUID: co,
        caller: superAdmin,
        deleteStorage: () async => throw StateError('storage down'),
      );
      expect(res.failed.map((f) => f.step), [
        DelegateDeleteStep.notifications,
        DelegateDeleteStep.storage,
      ]);
      expect(await exists('users/$uid'), isFalse);
    });

    test('no companyUID: step 2 is the delete, its error is thrown', () async {
      db.denyGroup = true;
      await expectLater(
        deleteDelegateRecords(db, uid: uid, companyUID: '', caller: superAdmin),
        throwsA(isA<FirebaseException>()),
      );
    });
  });

  group('chain admin', () {
    test('own chain only; other chains, users, notifications, storage stay; '
        'not partial', () async {
      // The rules deny these to him: if the code tried them, this would be
      // a (wrong) partial delete.
      db.deniedCollections.addAll(['notifications', 'users']);
      var storageRan = false;
      final res = await deleteDelegateRecords(
        db,
        uid: uid,
        companyUID: co,
        caller: chainAdmin,
        deleteStorage: () async => storageRan = true,
      );
      expect(res.isPartial, isFalse);
      expect(await exists(copy(o1)), isFalse);
      expect(await exists('delegates/old-$o1'), isFalse);
      db.deniedCollections.clear();
      expect(await exists(copy(o2)), isTrue);
      expect(await exists('delegates/old-$o2'), isTrue);
      expect(await exists('users/$uid'), isTrue);
      expect(await exists('notifications/n1'), isTrue);
      expect(storageRan, isFalse);
    });

    test('never lists every chain (the rules deny other chains)', () async {
      // The organizations list is what made findDelegateChainCopies read a
      // copy in every chain; deny it to prove it is not used.
      db.deniedCollections.add('organizations');
      final res = await deleteDelegateRecords(
        db,
        uid: uid,
        companyUID: co,
        caller: chainAdmin,
      );
      expect(res.isPartial, isFalse);
      db.deniedCollections.clear();
      expect(await exists(copy(o1)), isFalse);
      expect(await exists(copy(o2)), isTrue);
    });

    test('step 2 fails after step 1: partial', () async {
      db.denyGroup = true;
      final res = await deleteDelegateRecords(
        db,
        uid: uid,
        companyUID: co,
        caller: chainAdmin,
      );
      expect(res.isPartial, isTrue);
      expect(await exists(copy(o1)), isFalse);
    });

    test('without organizationUID: refused before any delete', () async {
      await expectLater(
        deleteDelegateRecords(
          db,
          uid: uid,
          companyUID: co,
          caller: const DelegateDeleteCaller(role: UserRole.organizationAdmin),
        ),
        throwsA(isA<DelegateDeleteFailed>()),
      );
      expect(await exists(copy(o1)), isTrue);
    });
  });

  test('nothing in the caller\'s reach: refused, not a success', () async {
    // The delegate only lives in another chain.
    final res = deleteDelegateRecords(
      db,
      uid: uid,
      companyUID: co,
      caller: const DelegateDeleteCaller(
        role: UserRole.organizationAdmin,
        organizationUID: 'seed-fake-tas667-o3',
      ),
    );
    await expectLater(res, throwsA(isA<DelegateDeleteFailed>()));
    expect(await exists(copy(o1)), isTrue);
    expect(await exists(copy(o2)), isTrue);
  });

  test('a step that never answers is reported, not waited on', () async {
    final res = await deleteDelegateRecords(
      db,
      uid: uid,
      companyUID: co,
      caller: superAdmin,
      stepTimeout: const Duration(milliseconds: 200),
      deleteStorage: () => Completer<void>().future,
    );
    expect(res.failed.map((f) => f.step), [DelegateDeleteStep.storage]);
    expect(await exists(copy(o1)), isFalse);
  });

  test('no companyUID: step 2 is the delete, own chain only', () async {
    final res = await deleteDelegateRecords(
      db,
      uid: uid,
      companyUID: '',
      caller: chainAdmin,
    );
    expect(res.isPartial, isFalse);
    expect(await exists('delegates/old-$o1'), isFalse);
    expect(await exists(copy(o1)), isFalse); // has organizationUID o1
    expect(await exists(copy(o2)), isTrue);
  });

  test('a role without steps is refused', () async {
    await expectLater(
      deleteDelegateRecords(
        db,
        uid: uid,
        companyUID: co,
        caller: const DelegateDeleteCaller(role: UserRole.admin),
      ),
      throwsA(isA<DelegateDeleteFailed>()),
    );
    expect(await exists(copy(o1)), isTrue);
  });
}

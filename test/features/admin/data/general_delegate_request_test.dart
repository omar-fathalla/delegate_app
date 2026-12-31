// TAS-1189: a «الشركات العامة» request carries baseChainExcluded, writes one
// pending copy whatever the number of company chains, and its approval by the
// super admin adds no copy in the supervisor's base chain. Fake data only.
import 'dart:async';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Functions extends Mock implements FirebaseFunctions {}

class _Callable extends Mock implements HttpsCallable {}

class _Result<T> extends Fake implements HttpsCallableResult<T> {
  _Result(this.data);
  @override
  final T data;
}

class _Storage extends Fake implements FirebaseStorage {
  @override
  Reference ref([String? path]) => _Ref(path ?? '');
}

class _Ref extends Fake implements Reference {
  _Ref(this.fullPath);
  @override
  final String fullPath;
  @override
  UploadTask putFile(File file, [SettableMetadata? metadata]) =>
      _Task(_Snap(this));
  @override
  Future<String> getDownloadURL() async => 'https://fake.test/$fullPath';
}

class _Snap extends Fake implements TaskSnapshot {
  _Snap(this.ref);
  @override
  final Reference ref;
}

class _Task extends Fake implements UploadTask {
  _Task(this.snapshot);
  @override
  final TaskSnapshot snapshot;
  @override
  Future<S> then<S>(
    FutureOr<S> Function(TaskSnapshot) onValue, {
    Function? onError,
  }) => Future.value(snapshot).then(onValue, onError: onError);
}

_Functions _functions() {
  final functions = _Functions();
  final ok = _Callable();
  final staff = _Callable();
  when(() => functions.httpsCallable(any())).thenReturn(ok);
  when(
    () => functions.httpsCallable(CloudCallableNames.listGlobalNotifyStaff),
  ).thenReturn(staff);
  when(
    () => ok.call<dynamic>(any()),
  ).thenAnswer((_) async => _Result<dynamic>(<String, dynamic>{}));
  when(() => staff.call<Map<String, dynamic>>(any())).thenAnswer(
    (_) async => _Result<Map<String, dynamic>>({'users': <dynamic>[]}),
  );
  return functions;
}

/// The company is in 15 chains and the base one (the supervisor's own).
Future<FakeFirebaseFirestore> _db() async {
  final db = FakeFirebaseFirestore();
  for (final id in ['base', for (var i = 0; i < 15; i++) 'o$i']) {
    await db.doc('organizations/$id').set({'name': 'chain $id'});
    await db.doc('organizations/$id/companies/co').set({'name': 'Co'});
  }
  await db.doc('users/sup').set({
    'role': 'supervisor',
    'companyUID': 'co',
    'organizationUID': 'base',
    'organizationName': 'chain base',
  });
  return db;
}

Future<Map<String, Map<String, dynamic>>> _copies(
  FakeFirebaseFirestore db,
) async {
  final snap = await db.collectionGroup('delegates').get();
  return {
    for (final d in snap.docs)
      d.reference.parent.parent!.parent.parent!.id: d.data(),
  };
}

Future<String> _submit(
  DelegateSubscriptionRepositoryImpl repo, {
  required bool excluded,
}) async {
  final file = File('unused.jpg');
  final result = await repo.submitSubscriptionRequest(
    supervisorUid: 'sup',
    supervisorName: 'Fake',
    supervisorPhone: '',
    companyUID: 'co',
    companyName: 'Co',
    organizationUID: 'o3',
    organizationName: 'chain o3',
    organizationUIDs: const ['o3'],
    organizationNames: const ['chain o3'],
    baseChainExcluded: excluded,
    firstName: 'A',
    secondName: 'B',
    thirdName: 'C',
    phoneNumber: '01000001189',
    nationalId: '29001010101189',
    profileImage: file,
    nationalIdFront: file,
    nationalIdBack: file,
    paymentMethod: SubscriptionPaymentMethod.companyDeduction,
  );
  return result.fold((f) => fail(f.message), (id) => id);
}

void main() {
  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  for (final excluded in [true, false]) {
    test('submit then approve, baseChainExcluded: $excluded', () async {
      final db = await _db();
      final repo = DelegateSubscriptionRepositoryImpl(
        firestore: db,
        storage: _Storage(),
        functions: _functions(),
      );
      await _submit(repo, excluded: excluded);

      final request =
          (await db.collection('delegate_requests').get()).docs.single;
      final mark = excluded ? true : null;
      expect(request.data()['baseChainExcluded'], mark);
      final pending = await _copies(db);
      expect(pending.keys, ['o3']);
      expect(pending['o3']!['status'], 'pending');
      expect(pending['o3']!['baseChainExcluded'], mark);

      final approved = await repo.approveSubscriptionRequest(
        // Paid: an unpaid company deduction is approved by the server only.
        request: DelegateSubscriptionRequest.fromMap({
          ...request.data(),
          'paymentStatus': 'paid',
        }, request.id),
        reviewerUid: 'sa',
        reviewerName: 'SA',
      );
      expect(approved.isRight(), isTrue, reason: '$approved');
      final active = await _copies(db);
      // Without the mark the supervisor's chain copy is added, as before.
      expect(active.keys.toSet(), excluded ? {'o3'} : {'o3', 'base'});
      expect(active['o3']!['status'], 'active');
      expect(active['o3']!['baseChainExcluded'], mark);
    });
  }
}

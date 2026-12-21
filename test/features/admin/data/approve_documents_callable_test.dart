// TAS-336 / TAS-446: technical support always approves through
// approveDelegateDocuments: missing docs are created 'pending' first, then
// the callable activates them. Fake data only.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:delegate_app/core/utils/request_type.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';

class _MockStorage extends Mock implements FirebaseStorage {}

class _MockFunctions extends Mock implements FirebaseFunctions {}

class _MockCallable extends Mock implements HttpsCallable {}

class _MockResult extends Mock implements HttpsCallableResult<dynamic> {}

const _req = <String, dynamic>{
  'status': 'pending',
  'requestType': 'new_delegate',
  'supervisorUid': 'sup',
  'companyUID': 'c1',
  'companyName': 'C1',
  'organizationUID': 'o1',
  'organizationName': 'O1',
  'firstName': 'Fake',
  'secondName': 'Test',
  'thirdName': 'User',
  'phoneNumber': '0100000000',
  'nationalId': '',
  'profileImageUrl': 'p0',
  'nationalIdFrontUrl': 'f0',
  'nationalIdBackUrl': 'b0',
  'orgCompanyCheck': 'ok',
};

const _path = 'organizations/o1/companies/c1/delegates/r1';

/// Keys of the rules-test placeholder fixture (keep both lists in sync),
/// plus the optional ones the app adds only for some requests.
const _placeholderFixtureKeys = <String>{
  'uid',
  'delegatePublicId',
  'firstName',
  'secondName',
  'thirdName',
  'fullName',
  'phoneNumber',
  'nationalId',
  'nationalityID',
  'city',
  'birthDate',
  'gender',
  'organizationUID',
  'organizationName',
  'companyUID',
  'companyName',
  'profileImageUrl',
  'nationalIdFrontUrl',
  'nationalIdBackUrl',
  'profileImagePath',
  'nationalIdFrontPath',
  'nationalIdBackPath',
  'receiptImagePath',
  'documents',
  'status',
  'position',
  'role',
  'isDeductedFromCompany',
  'receiptCode',
  'subscription',
  'originOrganizationName',
  'isExternal',
  'registeredVia',
  'allOrganizationNames',
  'updatedAt',
  'createdAt',
};

List<Map<String, dynamic>> _pendingDocs(int n) => [
  for (var i = 0; i < n; i++)
    {
      'documentKey': 'personalPhoto',
      'documentStatus': 'pending',
      'documentURL': 'p0',
    },
];

Future<void> _seed(FakeFirebaseFirestore db, {bool delegateDoc = true}) async {
  await db.doc('organizations/o1').set({'name': 'O1'});
  await db.doc('organizations/o1/companies/c1').set({
    'name': 'C1',
    'organizationUID': 'o1',
  });
  await db.doc('users/sup').set({
    'role': 'supervisor',
    'organizationUID': 'o1',
    'companyUID': 'c1',
  });
  await db.doc('delegate_requests/r1').set(_req);
  if (delegateDoc) {
    await db.doc(_path).set({
      'uid': 'r1',
      'status': 'pending',
      'companyUID': 'c1',
      'organizationUID': 'o1',
      'documents': _pendingDocs(6),
    });
  }
}

void main() {
  late _MockFunctions functions;
  late _MockCallable callable;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  setUp(() {
    functions = _MockFunctions();
    callable = _MockCallable();
    when(
      () =>
          functions.httpsCallable(CloudCallableNames.approveDelegateDocuments),
    ).thenReturn(callable);
  });

  test(
    'tech support + pending doc: calls the callable, no client batch on status',
    () async {
      final db = FakeFirebaseFirestore();
      await _seed(db);
      when(
        () => callable.call<dynamic>(any()),
      ).thenAnswer((_) async => _MockResult());
      final repo = DelegateSubscriptionRepositoryImpl(
        firestore: db,
        storage: _MockStorage(),
        functions: functions,
      );
      final result = await repo.approveSubscriptionRequest(
        request: DelegateSubscriptionRequest.fromMap(_req, 'r1'),
        reviewerUid: 'ts',
        reviewerName: 'TS',
        reviewerRole: 'technicalSupport',
      );
      expect(result.isRight(), isTrue);
      final payload =
          verify(() => callable.call<dynamic>(captureAny())).captured.single
              as Map;
      expect(payload, {
        'requestId': 'r1',
        'organizationUIDs': ['o1'],
        'reviewerName': 'TS',
      });
      // The client wrote neither the approval nor the flips (the mock wrote nothing).
      expect(
        (await db.doc('delegate_requests/r1').get()).data()!['status'],
        'pending',
      );
      final d = (await db.doc(_path).get()).data()!;
      expect(d['status'], 'pending');
      expect(
        (d['documents'] as List).every((e) => e['documentStatus'] == 'pending'),
        isTrue,
      );
      // Profile follow-up merge and the login record still run.
      expect(d['fullName'], 'Fake Test User');
      expect((await db.doc('users/r1').get()).data()!['role'], 'delegate');
      // TAS-492: technical support never writes admins (the callable adds the supervisor).
      expect(
        (await db.doc('organizations/o1/companies/c1/admins/sup').get()).exists,
        isFalse,
      );
    },
  );

  test('callable error: server message shown, follow-ups skipped', () async {
    final db = FakeFirebaseFirestore();
    await _seed(db);
    when(() => callable.call<dynamic>(any())).thenThrow(
      FirebaseFunctionsException(
        code: 'failed-precondition',
        message: 'الطلب لم يعد قيد المراجعة.',
        details: {'reason': 'request_not_pending'},
      ),
    );
    final repo = DelegateSubscriptionRepositoryImpl(
      firestore: db,
      storage: _MockStorage(),
      functions: functions,
    );
    final result = await repo.approveSubscriptionRequest(
      request: DelegateSubscriptionRequest.fromMap(_req, 'r1'),
      reviewerUid: 'ts',
      reviewerName: 'TS',
      reviewerRole: 'technicalSupport',
    );
    expect(
      result.fold((f) => f.message, (_) => ''),
      'الطلب لم يعد قيد المراجعة.',
    );
    expect((await db.doc('users/r1').get()).exists, isFalse);
    expect((await db.doc(_path).get()).data()!['fullName'], isNull);
  });

  test(
    'function not deployed: generic unavailable message, no fallback write',
    () async {
      final db = FakeFirebaseFirestore();
      await _seed(db);
      when(() => callable.call<dynamic>(any())).thenThrow(
        FirebaseFunctionsException(code: 'not-found', message: 'NOT_FOUND'),
      );
      final repo = DelegateSubscriptionRepositoryImpl(
        firestore: db,
        storage: _MockStorage(),
        functions: functions,
      );
      final result = await repo.approveSubscriptionRequest(
        request: DelegateSubscriptionRequest.fromMap(_req, 'r1'),
        reviewerUid: 'ts',
        reviewerName: 'TS',
        reviewerRole: 'technicalSupport',
      );
      expect(result.fold((f) => f.message, (_) => ''), contains('غير متاحة'));
      expect(
        (await db.doc('delegate_requests/r1').get()).data()!['status'],
        'pending',
      );
      expect((await db.doc(_path).get()).data()!['status'], 'pending');
    },
  );

  test('super-admin keeps the client batch (no callable)', () async {
    final db = FakeFirebaseFirestore();
    await _seed(db);
    final repo = DelegateSubscriptionRepositoryImpl(
      firestore: db,
      storage: _MockStorage(),
      functions: functions,
    );
    final result = await repo.approveSubscriptionRequest(
      request: DelegateSubscriptionRequest.fromMap(_req, 'r1'),
      reviewerUid: 'sa',
      reviewerName: 'SA',
      reviewerRole: 'superAdmin',
    );
    expect(result.isRight(), isTrue);
    verifyNever(() => functions.httpsCallable(any()));
    expect(
      (await db.doc('delegate_requests/r1').get()).data()!['status'],
      'approved',
    );
    expect((await db.doc(_path).get()).data()!['status'], 'active');
    // TAS-492: the super-admin still adds the supervisor as admin from the app.
    expect(
      (await db.doc('organizations/o1/companies/c1/admins/sup').get()).exists,
      isTrue,
    );
  });

  Future<dynamic> approveAsTech(
    FakeFirebaseFirestore db, [
    Map<String, dynamic> req = _req,
  ]) {
    final repo = DelegateSubscriptionRepositoryImpl(
      firestore: db,
      storage: _MockStorage(),
      functions: functions,
    );
    return repo.approveSubscriptionRequest(
      request: DelegateSubscriptionRequest.fromMap(req, 'r1'),
      reviewerUid: 'ts',
      reviewerName: 'TS',
      reviewerRole: 'technicalSupport',
    );
  }

  test(
    'TAS-446: no prior doc: pending placeholder, then the callable (no client approval)',
    () async {
      final db = FakeFirebaseFirestore();
      await _seed(db, delegateDoc: false);
      when(
        () => callable.call<dynamic>(any()),
      ).thenAnswer((_) async => _MockResult());
      final result = await approveAsTech(db);
      expect(result.isRight(), isTrue);
      final payload =
          verify(() => callable.call<dynamic>(captureAny())).captured.single
              as Map;
      expect(payload['organizationUIDs'], ['o1']);
      expect(
        (await db.doc('delegate_requests/r1').get()).data()!['status'],
        'pending',
      );
      final d = (await db.doc(_path).get()).data()!;
      expect(d['status'], 'pending');
      expect(d.containsKey('approvedRequestId'), isFalse);
      expect(
        (d['documents'] as List).every((e) => e['documentStatus'] == 'pending'),
        isTrue,
      );
      expect(d['createdAt'], isNotNull);
      // Grok review 4, point 2: every key the app writes in step 1 is in the
      // rules-test fixture (test/rules/tas446-tech-placeholder-create.test.js
      // `placeholder`). A new key fails here until the fixture has it too.
      expect(
        _placeholderFixtureKeys.containsAll(d.keys),
        isTrue,
        reason:
            'not in the rules fixture: ${d.keys.toSet().difference(_placeholderFixtureKeys)}',
      );
    },
  );

  test(
    'TAS-446: mixed request (existing pending + supervisor copy to create) goes to the callable',
    () async {
      final db = FakeFirebaseFirestore();
      await _seed(db);
      await db.doc('users/sup').set({
        'role': 'supervisor',
        'organizationUID': 'o7',
        'organizationName': 'O7',
        'companyUID': 'c1',
      });
      await db.doc('organizations/o7/companies/c1').set({
        'name': 'C1',
        'organizationUID': 'o7',
      });
      when(
        () => callable.call<dynamic>(any()),
      ).thenAnswer((_) async => _MockResult());
      final result = await approveAsTech(db);
      expect(result.isRight(), isTrue);
      final payload =
          verify(() => callable.call<dynamic>(captureAny())).captured.single
              as Map;
      expect(payload['organizationUIDs'], ['o1', 'o7']);
      final copy =
          (await db.doc('organizations/o7/companies/c1/delegates/r1').get())
              .data()!;
      expect(copy['status'], 'pending');
      // The existing pending doc keeps its documents (not rewritten in step 1).
      final d = (await db.doc(_path).get()).data()!;
      expect((d['documents'] as List).length, 6);
      expect(d['status'], 'pending');
    },
  );

  test(
    'TAS-446: rejected doc: stopped before step 1, nothing written, no callable',
    () async {
      final db = FakeFirebaseFirestore();
      await _seed(db);
      await db.doc(_path).update({'status': 'rejected'});
      final result = await approveAsTech(db);
      expect(result.fold((f) => f.message, (_) => ''), contains('السوبر أدمن'));
      verifyNever(() => callable.call<dynamic>(any()));
      expect((await db.doc(_path).get()).data()!['status'], 'rejected');
    },
  );

  test(
    'TAS-446: own request (tech support is the supervisor): no placeholder, no callable',
    () async {
      final db = FakeFirebaseFirestore();
      final req = {..._req, 'supervisorUid': 'ts'};
      await _seed(db, delegateDoc: false);
      await db.doc('delegate_requests/r1').set(req);
      final result = await approveAsTech(db, req);
      expect(result.fold((f) => f.message, (_) => ''), contains('قمت بإنشائه'));
      verifyNever(() => callable.call<dynamic>(any()));
      expect((await db.doc(_path).get()).exists, isFalse);
    },
  );

  test('TAS-446: unpaid Paymob request: no placeholder is created', () async {
    final db = FakeFirebaseFirestore();
    final req = {
      ..._req,
      'paymentMethod': 'paymob',
      'paymentStatus': 'pending',
    };
    await _seed(db, delegateDoc: false);
    await db.doc('delegate_requests/r1').set(req);
    final result = await approveAsTech(db, req);
    expect(result.fold((f) => f.message, (_) => ''), contains('Paymob'));
    verifyNever(() => callable.call<dynamic>(any()));
    expect((await db.doc(_path).get()).exists, isFalse);
  });

  test(
    'TAS-446: callable failure after step 1: placeholder stays pending, retry reuses it',
    () async {
      final db = FakeFirebaseFirestore();
      await _seed(db, delegateDoc: false);
      when(() => callable.call<dynamic>(any())).thenThrow(
        FirebaseFunctionsException(code: 'unavailable', message: 'x'),
      );
      expect((await approveAsTech(db)).isLeft(), isTrue);
      final first = (await db.doc(_path).get()).data()!;
      expect(first['status'], 'pending');
      when(
        () => callable.call<dynamic>(any()),
      ).thenAnswer((_) async => _MockResult());
      expect((await approveAsTech(db)).isRight(), isTrue);
      final second = (await db.doc(_path).get()).data()!;
      // Not rewritten in the retry (same documents, same public id).
      expect(second['documents'], first['documents']);
      expect(second['delegatePublicId'], first['delegatePublicId']);
    },
  );

  test(
    'TAS-491: add_organization on an autoLinked active target: no profile merge on it, login record updated',
    () async {
      final db = FakeFirebaseFirestore();
      await _seed(db, delegateDoc: false);
      await db.doc('organizations/o2').set({'name': 'O2'});
      await db.doc('organizations/o2/companies/c1').set({
        'name': 'C1',
        'organizationUID': 'o2',
      });
      await db.doc('users/sup').set({
        'role': 'supervisor',
        'organizationUID': 'o1',
        'companyUID': 'c1',
      });
      final sub = {
        'periodCode': SubscriptionCycleHelper.getCycleCode(),
        'paymentStatus': 'paid',
        'amountDue': 150,
      };
      // The delegate's own chain (paid, same company) and the copy autoLink made in o2.
      await db.doc('organizations/o1/companies/c1/delegates/d9').set({
        'uid': 'd9',
        'status': 'active',
        'companyUID': 'c1',
        'organizationUID': 'o1',
        'fullName': 'Live Name',
        'nationalId': '29001010100009',
        'subscription': sub,
      });
      const autoPath = 'organizations/o2/companies/c1/delegates/d9';
      final autoDoc = {
        'uid': 'd9',
        'status': 'active',
        'companyUID': 'c1',
        'organizationUID': 'o2',
        'autoLinked': true,
        'approvedRequestId': 'old-registration',
        'fullName': 'Live Name',
        'phoneNumber': '0100000009',
        'position': 'Promoter',
        'subscription': sub,
        'registeredVia': 'web',
      };
      await db.doc(autoPath).set(autoDoc);
      final req = {
        ..._req,
        'requestType': 'add_organization',
        'existingDelegateUid': 'd9',
        'organizationUID': 'o2',
        'organizationName': 'O2',
        'organizationUIDs': ['o2'],
        'firstName': 'Stale',
        'secondName': 'Request',
        'thirdName': 'Name',
      };
      await db.doc('delegate_requests/r1').set(req);
      when(
        () => callable.call<dynamic>(any()),
      ).thenAnswer((_) async => _MockResult());
      final result = await approveAsTech(db, req);
      expect(result.isRight(), isTrue);
      final payload =
          verify(() => callable.call<dynamic>(captureAny())).captured.single
              as Map;
      expect(payload['organizationUIDs'], ['o2']);
      // The autoLinked doc is untouched by the app (the callable only stamps it).
      final after = (await db.doc(autoPath).get()).data()!;
      for (final k in autoDoc.keys) {
        expect(after[k], autoDoc[k], reason: k);
      }
      // The login record still gets the new chain.
      final user = (await db.doc('users/d9').get()).data()!;
      expect(user['role'], 'delegate');
      expect((user['organizationNames'] as List).contains('O2'), isTrue);
    },
  );

  test(
    'TAS-493: retry after a success on an autoLinked target: still no profile merge on it',
    () async {
      final db = FakeFirebaseFirestore();
      await _seed(db, delegateDoc: false);
      await db.doc('organizations/o2').set({'name': 'O2'});
      await db.doc('organizations/o2/companies/c1').set({
        'name': 'C1',
        'organizationUID': 'o2',
      });
      await db.doc('users/sup').set({
        'role': 'supervisor',
        'organizationUID': 'o1',
        'companyUID': 'c1',
      });
      final sub = {
        'periodCode': SubscriptionCycleHelper.getCycleCode(),
        'paymentStatus': 'paid',
        'amountDue': 150,
      };
      await db.doc('organizations/o1/companies/c1/delegates/d9').set({
        'uid': 'd9',
        'status': 'active',
        'companyUID': 'c1',
        'organizationUID': 'o1',
        'fullName': 'Live Name',
        'nationalId': '29001010100009',
        'subscription': sub,
      });
      // The callable already stamped the copy and approved the request; the app
      // never saw the answer (timeout) and the reviewer presses approve again.
      const autoPath = 'organizations/o2/companies/c1/delegates/d9';
      final autoDoc = {
        'uid': 'd9',
        'status': 'active',
        'companyUID': 'c1',
        'organizationUID': 'o2',
        'autoLinked': true,
        'approvedRequestId': 'r1',
        'fullName': 'Live Name',
        'phoneNumber': '0100000009',
        'position': 'Promoter',
        'subscription': sub,
        'registeredVia': 'web',
      };
      await db.doc(autoPath).set(autoDoc);
      final req = {
        ..._req,
        'status': 'approved',
        'requestType': 'add_organization',
        'existingDelegateUid': 'd9',
        'organizationUID': 'o2',
        'organizationName': 'O2',
        'organizationUIDs': ['o2'],
        'firstName': 'Stale',
        'secondName': 'Request',
        'thirdName': 'Name',
      };
      await db.doc('delegate_requests/r1').set(req);
      when(
        () => callable.call<dynamic>(any()),
      ).thenAnswer((_) async => _MockResult());
      final result = await approveAsTech(db, req);
      expect(result.isRight(), isTrue);
      final after = (await db.doc(autoPath).get()).data()!;
      for (final k in autoDoc.keys) {
        expect(after[k], autoDoc[k], reason: k);
      }
      expect(after.containsKey('firstName'), isFalse);
      final user = (await db.doc('users/d9').get()).data()!;
      expect((user['organizationNames'] as List).contains('O2'), isTrue);
    },
  );

  test('TAS-446 helpers', () {
    final full = {
      'status': 'active',
      'approvedRequestId': 'r1',
      'nationalId': '1',
      'nationalityID': '1',
      'fullName': 'F',
      'documents': [
        {
          'documentKey': 'personalPhoto',
          'documentStatus': 'approved',
          'documentURL': 'p0',
        },
      ],
    };
    final ph = pendingPlaceholderData(full);
    expect(ph['status'], 'pending');
    expect(ph.containsKey('approvedRequestId'), isFalse);
    expect((ph['documents'] as List).single['documentStatus'], 'pending');
    expect(full['status'], 'active');
    final f = callableFollowUpFields(full);
    expect(f.containsKey('nationalId'), isFalse);
    expect(f.containsKey('nationalityID'), isFalse);
    expect(f['fullName'], 'F');
    expect(techPlaceholderUsable({'status': 'pending'}, 'r1'), isTrue);
    expect(
      techPlaceholderUsable({
        'status': 'active',
        'approvedRequestId': 'r1',
      }, 'r1'),
      isTrue,
    );
    expect(
      techPlaceholderUsable({
        'status': 'active',
        'approvedRequestId': 'r2',
      }, 'r1'),
      isFalse,
    );
    expect(
      techPlaceholderUsable({
        'status': 'pending',
        'statusReason': 'delete',
      }, 'r1'),
      isFalse,
    );
    // TAS-491: add_organization target active by the server's autoLink
    // (approvedRequestId copied from the source or none): usable.
    expect(
      techPlaceholderUsable(
        {'status': 'active', 'autoLinked': true},
        'r1',
        addOrganization: true,
      ),
      isTrue,
    );
    expect(
      techPlaceholderUsable(
        {'status': 'active', 'autoLinked': true, 'approvedRequestId': 'r9'},
        'r1',
        addOrganization: true,
      ),
      isTrue,
    );
    // new_delegate, or not autoLinked: refused.
    expect(
      techPlaceholderUsable({'status': 'active', 'autoLinked': true}, 'r1'),
      isFalse,
    );
    expect(
      techPlaceholderUsable(
        {'status': 'active', 'approvedRequestId': 'r9'},
        'r1',
        addOrganization: true,
      ),
      isFalse,
    );
    expect(techPlaceholderUsable({'status': 'active'}, 'r1'), isFalse);
    expect(
      isAutoLinkedStampTarget(
        {'status': 'active', 'autoLinked': true, 'approvedRequestId': 'old'},
        'r1',
        addOrganization: true,
      ),
      isTrue,
    );
    // TAS-493: already bound to this request (retry after a success) is still stamp-only.
    expect(
      isAutoLinkedStampTarget(
        {'status': 'active', 'autoLinked': true, 'approvedRequestId': 'r1'},
        'r1',
        addOrganization: true,
      ),
      isTrue,
    );
    expect(
      isAutoLinkedStampTarget(
        {'status': 'active', 'approvedRequestId': 'r1'},
        'r1',
        addOrganization: true,
      ),
      isFalse,
    );
    expect(
      isAutoLinkedStampTarget(
        {'status': 'active', 'autoLinked': true},
        'r1',
        addOrganization: false,
      ),
      isFalse,
    );
    expect(
      isAutoLinkedStampTarget(
        {'status': 'pending', 'autoLinked': true},
        'r1',
        addOrganization: true,
      ),
      isFalse,
    );
    expect(
      techApprovalPrecheck(
        request: {
          'status': 'pending',
          'orgCompanyCheck': 'ok',
          'requestType': 'add_organization',
          'existingDelegateUid': 'd9',
        },
        requestId: 'r1',
        existing: [
          {'status': 'active', 'autoLinked': true, 'approvedRequestId': 'old'},
        ],
      ),
      isNull,
    );
    const ok = {'status': 'pending', 'orgCompanyCheck': 'ok'};
    expect(
      techApprovalPrecheck(request: ok, requestId: 'r1', existing: [null]),
      isNull,
    );
    expect(
      techApprovalPrecheck(
        request: {...ok, 'orgCompanyCheck': 'failed'},
        requestId: 'r1',
        existing: [null],
      ),
      contains('السلسلة'),
    );
    expect(
      techApprovalPrecheck(
        request: ok,
        requestId: 'r1',
        existing: [
          {'status': 'active', 'approvedRequestId': 'r9'},
        ],
      ),
      contains('طلب آخر'),
    );
    expect(
      techApprovalPrecheck(
        request: {...ok, 'status': 'approved'},
        requestId: 'r1',
        existing: [
          {'status': 'active', 'approvedRequestId': 'r1'},
        ],
      ),
      isNull,
    );
    expect(
      techApprovalPrecheck(
        request: {...ok, 'status': 'approved'},
        requestId: 'r1',
        existing: [null],
      ),
      contains('لم يعد'),
    );
    // own_request, like the callable (Grok review 3, point 5).
    expect(
      techApprovalPrecheck(
        request: {...ok, 'supervisorUid': 'ts'},
        requestId: 'r1',
        existing: [null],
        reviewerUid: 'ts',
      ),
      contains('قمت بإنشائه'),
    );
    expect(
      techApprovalPrecheck(
        request: {...ok, 'createdBy': 'ts'},
        requestId: 'r1',
        existing: [null],
        reviewerUid: 'ts',
      ),
      contains('قمت بإنشائه'),
    );
    expect(
      techApprovalPrecheck(
        request: ok,
        requestId: 'ts',
        existing: [null],
        reviewerUid: 'ts',
      ),
      contains('قمت بإنشائه'),
    );
    expect(
      techApprovalPrecheck(
        request: {
          ...ok,
          'requestType': 'add_organization',
          'existingDelegateUid': 'ts',
        },
        requestId: 'r1',
        existing: [null],
        reviewerUid: 'ts',
      ),
      contains('قمت بإنشائه'),
    );
    expect(
      techApprovalPrecheck(
        request: ok,
        requestId: 'r1',
        existing: [null],
        reviewerUid: 'other',
      ),
      isNull,
    );
    // TAS-722: not_required never settles a new_delegate (server's mark on other types only).
    for (final m in ['paymob', 'company_deduction']) {
      expect(
        techApprovalPrecheck(
          request: {...ok, 'paymentMethod': m, 'paymentStatus': 'not_required'},
          requestId: 'r1',
          existing: [null],
        ),
        contains('Paymob'),
      );
      expect(
        techApprovalPrecheck(
          request: {...ok, 'paymentMethod': m, 'paymentStatus': 'waived'},
          requestId: 'r1',
          existing: [null],
        ),
        isNull,
      );
    }
    // Same condition as checkRequestState: only a new_delegate is payment-checked here,
    // and (TAS-780) a type the callable does not approve is refused first, like the server.
    expect(
      techApprovalPrecheck(
        request: {
          ...ok,
          'requestType': 'update_national_id',
          'paymentMethod': 'not_required',
          'paymentStatus': 'not_required',
        },
        requestId: 'r1',
        existing: [null],
      ),
      contains('نوع الطلب'),
    );
    expect(
      techApprovalPrecheck(
        request: {
          ...ok,
          'requestType': 'add_organization',
          'existingDelegateUid': 'd9',
          'paymentMethod': 'free_promotion',
          'paymentStatus': 'not_required',
        },
        requestId: 'r1',
        existing: [null],
      ),
      isNull,
    );
    // Live national ID: active first, then any, then the fallback (= server).
    expect(
      liveNationalIdFrom([
        {'status': 'pending', 'nationalId': '2'},
        {'status': 'active', 'nationalId': '3'},
      ], fallback: '1'),
      '3',
    );
    expect(
      liveNationalIdFrom([
        {'status': 'pending', 'nationalityID': '2'},
      ], fallback: '1'),
      '2',
    );
    expect(liveNationalIdFrom([], fallback: ' 1 '), '1');
  });

  test('isTechSupportReviewer spellings', () {
    expect(isTechSupportReviewer('technicalSupport'), isTrue);
    expect(isTechSupportReviewer('technical_support'), isTrue);
    expect(isTechSupportReviewer('tech-support'), isTrue);
    expect(isTechSupportReviewer('superAdmin'), isFalse);
    expect(isTechSupportReviewer(null), isFalse);
  });

  test('approveDocumentsCallableMessage', () {
    expect(
      approveDocumentsCallableMessage(
        FirebaseFunctionsException(
          code: 'permission-denied',
          message: 'م',
          details: {'reason': 'not_approver'},
        ),
      ),
      'م',
    );
    expect(
      approveDocumentsCallableMessage(
        FirebaseFunctionsException(code: 'internal', message: 'INTERNAL'),
      ),
      contains('حاول مرة أخرى'),
    );
  });

  // TAS-780 (Grok point 3): the type is read like the rules and the server's requestTypeOf,
  // so the precheck takes the callable's decision (checkRequestState) for legacy values.
  test(
    'TAS-780: requestTypeOf and the precheck match the server for odd types',
    () {
      expect(requestTypeOf(const {}), 'new_delegate');
      expect(
        requestTypeOf(const {'requestType': 'new_delegate'}),
        'new_delegate',
      );
      expect(
        requestTypeOf(const {'requestType': ' new_delegate'}),
        ' new_delegate',
      );
      expect(requestTypeOf(const {'requestType': ''}), '');
      expect(requestTypeOf(const {'requestType': null}), '');
      expect(requestTypeOf(const {'requestType': 1}), '');

      const ok = {'status': 'pending', 'orgCompanyCheck': 'ok'};
      String? check(Map<String, dynamic> r) => techApprovalPrecheck(
        request: r,
        requestId: 'r1',
        existing: const [null],
      );
      // missing = new_delegate: goes on (server: ok).
      expect(check(ok), isNull);
      expect(check({...ok, 'requestType': 'new_delegate'}), isNull);
      expect(
        check({
          ...ok,
          'requestType': 'add_organization',
          'existingDelegateUid': 'd9',
        }),
        isNull,
      );
      // null / spaces / other case / not a string: unsupported_request_type on the server.
      for (final t in <Object?>[
        null,
        '',
        ' new_delegate',
        'New_Delegate',
        ' add_organization',
        1,
        'renewal',
      ]) {
        expect(
          check({...ok, 'requestType': t, 'existingDelegateUid': 'd9'}),
          contains('نوع الطلب'),
          reason: '$t',
        );
      }
      // actionType update_national_id is refused too (server trims it).
      expect(
        check({...ok, 'actionType': ' update_national_id'}),
        contains('نوع الطلب'),
      );
      // Before the other checks, like the server (own request is checked after the type).
      expect(
        techApprovalPrecheck(
          request: {
            ...ok,
            'requestType': ' new_delegate',
            'supervisorUid': 'ts',
          },
          requestId: 'r1',
          existing: const [null],
          reviewerUid: 'ts',
        ),
        contains('نوع الطلب'),
      );
    },
  );

  test('TAS-1022: boundDelegateIdOf matches the server boundDelegateId', () {
    String b(Map<String, dynamic> r) => boundDelegateIdOf(
      requestId: 'r1',
      requestType: requestTypeOf(r),
      existingDelegateUid: r['existingDelegateUid']?.toString(),
    );
    expect(
      b({'requestType': 'new_delegate', 'existingDelegateUid': 'd9'}),
      'r1',
    );
    expect(
      b({'requestType': 'add_organization', 'existingDelegateUid': ' d9 '}),
      'd9',
    );
    expect(
      b({'existingDelegateUid': 'd9'}),
      'r1',
    ); // legacy: no requestType = new_delegate
    expect(
      b({'requestType': ' add_organization', 'existingDelegateUid': 'd9'}),
      'r1',
    );
    expect(b({'requestType': 'add_organization'}), '');
    // Parity with the precheck: an own add_organization request is the bound id.
    expect(
      techApprovalPrecheck(
        request: {
          'status': 'pending',
          'orgCompanyCheck': 'ok',
          'requestType': 'add_organization',
          'existingDelegateUid': 'ts',
        },
        requestId: 'r1',
        existing: const [null],
        reviewerUid: 'ts',
      ),
      contains('قمت بإنشائه'),
    );
    // new_delegate with existingDelegateUid == reviewer is not bound to the reviewer.
    expect(
      techApprovalPrecheck(
        request: {
          'status': 'pending',
          'orgCompanyCheck': 'ok',
          'requestType': 'new_delegate',
          'existingDelegateUid': 'ts',
        },
        requestId: 'r1',
        existing: const [null],
        reviewerUid: 'ts',
      ),
      isNull,
    );
  });

  test(
    'TAS-1022: tech support, new_delegate with existingDelegateUid: placeholder and callable on the request id',
    () async {
      final db = FakeFirebaseFirestore();
      final req = {..._req, 'existingDelegateUid': 'dlg-exist'};
      await _seed(db, delegateDoc: false);
      await db.doc('delegate_requests/r1').set(req);
      when(
        () => callable.call<dynamic>(any()),
      ).thenAnswer((_) async => _MockResult());
      final result = await approveAsTech(db, req);
      expect(result.isRight(), isTrue);
      final payload =
          verify(() => callable.call<dynamic>(captureAny())).captured.single
              as Map;
      expect(payload['requestId'], 'r1');
      expect((await db.doc(_path).get()).data()!['status'], 'pending');
      expect(
        (await db
                .doc('organizations/o1/companies/c1/delegates/dlg-exist')
                .get())
            .exists,
        isFalse,
      );
    },
  );

  test(
    'TAS-1022: super-admin, new_delegate with existingDelegateUid: activates the request id doc',
    () async {
      final db = FakeFirebaseFirestore();
      final req = {..._req, 'existingDelegateUid': 'dlg-exist'};
      await _seed(db, delegateDoc: false);
      await db.doc('delegate_requests/r1').set(req);
      final repo = DelegateSubscriptionRepositoryImpl(
        firestore: db,
        storage: _MockStorage(),
        functions: functions,
      );
      final result = await repo.approveSubscriptionRequest(
        request: DelegateSubscriptionRequest.fromMap(req, 'r1'),
        reviewerUid: 'sa',
        reviewerName: 'SA',
        reviewerRole: 'superAdmin',
      );
      expect(result.isRight(), isTrue);
      expect((await db.doc(_path).get()).data()!['status'], 'active');
      expect(
        (await db
                .doc('organizations/o1/companies/c1/delegates/dlg-exist')
                .get())
            .exists,
        isFalse,
      );
      expect((await db.doc('users/r1').get()).exists, isTrue);
      expect((await db.doc('users/dlg-exist').get()).exists, isFalse);
    },
  );

  test(
    'TAS-1022: national-id update and doc re-upload never take the activation path',
    () async {
      for (final extra in <Map<String, dynamic>>[
        {'requestType': 'update_national_id'},
        {'requestType': 'doc_reupload'},
      ]) {
        final db = FakeFirebaseFirestore();
        final req = {..._req, ...extra, 'existingDelegateUid': 'dlg-exist'};
        await _seed(db, delegateDoc: false);
        await db.doc('delegate_requests/r1').set(req);
        final repo = DelegateSubscriptionRepositoryImpl(
          firestore: db,
          storage: _MockStorage(),
          functions: functions,
        );
        final result = await repo.approveSubscriptionRequest(
          request: DelegateSubscriptionRequest.fromMap(req, 'r1'),
          reviewerUid: 'sa',
          reviewerName: 'SA',
          reviewerRole: 'superAdmin',
        );
        expect(result.isLeft(), isTrue, reason: '$extra');
        expect(
          (await db.doc('delegate_requests/r1').get()).data()!['status'],
          'pending',
        );
        expect(
          (await db
                  .doc('organizations/o1/companies/c1/delegates/dlg-exist')
                  .get())
              .exists,
          isFalse,
        );
        expect((await db.doc(_path).get()).exists, isFalse);
      }
      verifyNever(() => functions.httpsCallable(any()));
    },
  );
}

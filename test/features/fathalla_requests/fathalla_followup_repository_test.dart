// TAS-1191: what each request on a delegate at the base chain writes, what a
// second send and a cancel change, and what a failure leaves behind.
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_repository.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fathalla_test_data.dart';

const _co = 'organizations/base/companies/co1';
const _uid = 'seed-fake-d1190';
const _delegate = '$_co/delegates/$_uid';

Object? _plain(Object? v) => switch (v) {
  Timestamp() || FieldValue() => '<ts>',
  Map() => {for (final e in v.entries) e.key: _plain(e.value)},
  List() => [for (final e in v) _plain(e)],
  _ => v,
};

Matcher _fails(String reason) => throwsA(
  isA<SubscriptionSubmitFailure>().having((f) => f.reason, 'reason', reason),
);

void main() {
  late FakeFirebaseFirestore db;
  late FakeFileStore files;
  late List<Map<String, dynamic>> resubmits;
  late List<Map<String, dynamic>> checks;
  Object? resubmitError;
  var resubmitTakes = Duration.zero;
  var intent = const StorageIntentResult.ok();

  FathallaFollowupRepository repo([
    FakeFileStore? store,
    FirebaseFirestore? on,
    Duration timeout = const Duration(seconds: 40),
  ]) => FathallaFollowupRepository(
    commitTimeout: timeout,
    firestore: on ?? db,
    files: files = store ?? FakeFileStore(),
    duplicateCheck: (d) async {
      checks.add(d);
      return const {'duplicate': false};
    },
    resubmit: (d) async {
      resubmits.add(d);
      if (resubmitTakes > Duration.zero) {
        await Future<void>.delayed(resubmitTakes);
      }
      if (resubmitError != null) throw resubmitError!;
    },
    uploadIntent: (_, _) async => intent,
  );

  Future<Map<String, dynamic>?> read(String p) async =>
      (await db.doc(p).get()).data();
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> requests() async =>
      (await db.collection('$_co/requests').get()).docs;
  Future<void> maintenance() =>
      db.doc('system_config/web_portal').set({'maintenance': true});

  /// The request r1 of [action] in [status], pointed at by the delegate.
  Future<FathallaRequest> seed(
    FathallaAction action,
    String status, {
    Map<String, dynamic> extra = const {},
  }) async {
    final data = {
      'uid': 'r1',
      'actionType': action.key,
      'status': status,
      'targetDelegateId': _uid,
      'targetDelegateName': 'أحمد',
      'organizationUID': 'base',
      'companyUID': 'co1',
      'updatedAt': Timestamp.now(),
      ...extra,
    };
    await db.doc('$_co/requests/r1').set(data);
    await db.doc(_delegate).update({
      'latestRequestId': 'r1',
      'pendingAction': action.pendingAction,
    });
    return FathallaRequest('r1', data);
  }

  setUp(() async {
    db = FakeFirebaseFirestore();
    resubmits = [];
    checks = [];
    resubmitError = null;
    resubmitTakes = Duration.zero;
    intent = const StorageIntentResult.ok();
    await db.doc(_co).set({'name': 'Fake Co', 'type': 'Product'});
    final fixture = jsonDecode(
      File('test/fixtures/fathalla_create_request.json').readAsStringSync(),
    );
    // An approved delegate, as the admin's approval leaves it.
    await db.doc(_delegate).set({
      ...Map<String, dynamic>.from(fixture['delegate'] as Map),
      'status': 'active',
      'delegatePublicId': 'F-1',
      'latestRequestId': 'seed-fake-r1190',
      'createdAt': Timestamp.now(),
    });
  });

  FathallaEditBase base(Map<String, dynamic> d) => FathallaEditBase(d);
  Future<FathallaEdit> edit({
    String? phone,
    String? id,
    String? firstName,
    Map<FathallaPaper, FathallaPaperFile> files = const {},
    Map<FathallaPaper, String> codes = const {},
  }) async {
    final opened = base((await read(_delegate))!);
    final i = opened.info;
    return FathallaEdit(
      opened: opened,
      info: FathallaPersonalInfo(
        firstName: firstName ?? i.firstName,
        middleName: i.middleName,
        lastName: i.lastName,
        motherName: i.motherName,
        nationalId: id ?? i.nationalId,
        phone: phone ?? i.phone,
        gender: i.gender,
        city: i.city,
      ),
      files: files,
      codes: codes,
    );
  }

  // suspendRequest$ / activateRequest$ / deleteRequest$ / createNewIdRequest$.
  for (final (action, flag) in [
    (FathallaAction.suspend, 'suspend'),
    (FathallaAction.activate, 'activate'),
    (FathallaAction.delete, 'delete'),
    (FathallaAction.newCard, null),
  ]) {
    test('${action.key}: the website\'s request and delegate flag', () async {
      final before = (await read(_delegate))!;
      await repo().sendAction(
        ctx: fakeContext,
        delegateUid: _uid,
        action: action,
        reason: ' ساب الشغل ',
      );
      final r = (await requests()).single;
      expect(_plain(r.data()), {
        'uid': r.id,
        'actionType': action.key,
        'status': 'pending',
        'targetDelegateId': _uid,
        'targetDelegateName': 'أحمد fake علي',
        'delegatePublicId': 'F-1',
        if (action == FathallaAction.delete) 'reason': 'ساب الشغل',
        'companyUID': 'co1',
        'companyName': 'fake co',
        'organizationUID': 'base',
        'organizationName': 'fathalla fake',
        'requestedBy': 'sup',
        'requestedByName': 'fake supervisor',
        'requestedAt': '<ts>',
        'createdAt': '<ts>',
        'updatedAt': '<ts>',
      });
      expect(_plain(await read(_delegate)), {
        ..._plain(before)! as Map,
        'pendingAction': ?flag,
        'latestRequestId': r.id,
        'updatedAt': '<ts>',
        'updatedBy': 'sup',
      });
    });
  }

  test(
    'lost card: 100, the receipt on staging, the delegate untouched',
    () async {
      final before = await read(_delegate);
      await repo().sendLostCard(
        ctx: fakeContext,
        delegateUid: _uid,
        code: '555',
        receipt: fakeFile('r.pdf'),
        requestId: 'r9',
      );
      final r = (await read('$_co/requests/r9'))!;
      expect(r['actionType'], 'lost_id');
      expect(r['isPrinted'], false);
      expect(r['requestedData'], {
        'lostIdReceiptUrl': 'https://fake/lostIdReceipt',
        'lostIdReceiptAmount': 100,
        'lostIdReceiptCode': '555',
      });
      expect(files.stored.keys.single, startsWith('staging/requests/r9/'));
      expect(await read(_delegate), before);
      expect((await read('used_receipt_codes/555'))!['requestId'], 'r9');
    },
  );

  test(
    'a lost card does not pay with the delegate\'s own old receipt',
    () async {
      await db.doc('used_receipt_codes/11901').set({
        'receiptCode': '11901',
        'requestId': 'old',
        'delegateUID': _uid,
        'status': 'used',
      });
      await expectLater(
        repo().sendLostCard(
          ctx: fakeContext,
          delegateUid: _uid,
          code: '11901',
          receipt: fakeFile('r.pdf'),
          requestId: 'r9',
        ),
        throwsA(isA<SubscriptionSubmitFailure>()),
      );
      expect(await read('$_co/requests/r9'), isNull);
    },
  );

  test('update: only what changed, checked and staged', () async {
    await repo().sendUpdate(
      ctx: fakeContext,
      delegateUid: _uid,
      form: await edit(
        phone: '01000001199',
        files: {
          FathallaPaper.insurance: fakeFile('s1.jpg', second: true),
          FathallaPaper.electronicReceipt: fakeFile('e.jpg'),
        },
        codes: {FathallaPaper.electronicReceipt: '11999'},
      ),
      requestId: 'r9',
    );
    final r = (await read('$_co/requests/r9'))!;
    expect(r['actionType'], 'update');
    expect(r['requestedData'], {
      'phoneNumber': '01000001199',
      'insuranceLetter': {
        'certificateReceipt': 'https://fake/insuranceLetter',
        'isS1': true,
      },
      'electronicPaymentReceipt': {
        'electronicPaymentReceipt': 'https://fake/electronicPaymentReceipt',
        'receiptCode': '11999',
      },
      'oldDocumentUrls': {
        'insuranceLetter': 'https://fake/insuranceLetter',
        'electronicPaymentReceipt': 'https://fake/electronicPaymentReceipt',
      },
      'isDeductedFromCompany': false,
      'paymentAmount': 1000,
      'allReceiptCodes': ['11901', '11999'],
    });
    expect(r['patch'], r['requestedData']);
    expect((r['originalData'] as Map)['phoneNumber'], '01000001190');
    expect(checks.single, {
      'phoneNumber': '01000001199',
      'companyUID': 'co1',
      'excludeDelegateUid': _uid,
    });
    final d = (await read(_delegate))!;
    expect(d['status'], 'active');
    expect(d['hasPendingUpdate'], true);
    expect(d['pendingAction'], 'update');
    expect(d['phoneNumber'], '01000001190', reason: 'changes on approval');
    // The same screen presses send again after a lost answer.
    final earlier = await repo().sendUpdate(
      ctx: fakeContext,
      delegateUid: _uid,
      form: await edit(phone: '01000001199'),
      requestId: 'r9',
    );
    expect(earlier, isTrue, reason: 'so the screen says which one was sent');
    expect(await requests(), hasLength(1));
  });

  test('an update still queued on the phone is not a sent one', () async {
    await db.doc('$_co/requests/r9').set({'status': 'pending'});
    await expectLater(
      repo(null, RefusingFirestore(db, queued: '$_co/requests/r9')).sendUpdate(
        ctx: fakeContext,
        delegateUid: _uid,
        form: await edit(phone: '01000001199'),
        requestId: 'r9',
      ),
      _fails(kFathallaFollowupUnconfirmed),
    );
  });

  group('the delegate changed after the form opened', () {
    test('an update asks only for what the person changed', () async {
      final form = await edit(
        files: {FathallaPaper.personalPhoto: fakeFile('p.jpg')},
        codes: {FathallaPaper.electronicReceipt: '11902'},
      );
      await db.doc(_delegate).update({
        'phoneNumber': '01000001177',
        'documents': [
          for (final d in (await read(_delegate))!['documents'] as List)
            {
              ...d as Map<String, dynamic>,
              if (d['documentKey'] == 'electronicPaymentReceipt')
                'receiptCode': '11977',
            },
        ],
      });
      await repo().sendUpdate(
        ctx: fakeContext,
        delegateUid: _uid,
        form: form,
        requestId: 'r9',
      );
      final asked = (await read('$_co/requests/r9'))!['requestedData'] as Map;
      expect(asked['personalPhoto'], 'https://fake/personalPhoto');
      expect(asked.containsKey('phoneNumber'), isFalse);
      expect(asked.containsKey('electronicPaymentReceipt'), isFalse);
      expect(checks, isEmpty);
      expect(await read('used_receipt_codes/11902'), isNull);
    });

    test('a create sent back keeps the newer details', () async {
      final r = await seed(FathallaAction.create, 'action_required');
      final form = await edit(firstName: 'Omar');
      await db.doc(_delegate).update({'phoneNumber': '01000001177'});
      await repo().resend(ctx: fakeContext, request: r, form: form);
      expect(resubmits.single['firstName'], 'omar');
      expect(resubmits.single['phoneNumber'], '01000001177');
    });

    test('the same change made elsewhere is not sent twice', () async {
      final form = await edit(phone: '01000001199');
      await db.doc(_delegate).update({'phoneNumber': '01000001199'});
      await expectLater(
        repo().sendUpdate(
          ctx: fakeContext,
          delegateUid: _uid,
          form: form,
          requestId: 'r9',
        ),
        _fails(kFathallaNothingNew),
      );
      expect(await requests(), isEmpty);
    });
  });

  test('a slow second send frees the old number when it lands', () async {
    final r = await seed(FathallaAction.create, 'action_required');
    await db.doc('used_receipt_codes/11902').set({
      'receiptCode': '11902',
      'requestId': 'r1',
      'status': 'reserved',
    });
    resubmitTakes = const Duration(milliseconds: 200);
    await expectLater(
      repo(null, null, const Duration(milliseconds: 20)).resend(
        ctx: fakeContext,
        request: r,
        form: await edit(codes: {FathallaPaper.electronicReceipt: '11999'}),
      ),
      _fails(kFathallaFollowupUnconfirmed),
    );
    expect(await read('used_receipt_codes/11902'), isNotNull);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(await read('used_receipt_codes/11902'), isNull);
    expect((await read('used_receipt_codes/11999'))!['requestId'], 'r1');
  });

  for (final (code, kept) in [
    ('failed-precondition', false),
    ('internal', true),
  ]) {
    test(
      'a late $code: the new number is ${kept ? 'kept' : 'freed'}',
      () async {
        final r = await seed(FathallaAction.create, 'action_required');
        resubmitTakes = const Duration(milliseconds: 100);
        resubmitError = FirebaseFunctionsException(code: code, message: 'x');
        await expectLater(
          repo(null, null, const Duration(milliseconds: 20)).resend(
            ctx: fakeContext,
            request: r,
            form: await edit(codes: {FathallaPaper.electronicReceipt: '11999'}),
          ),
          _fails(kFathallaFollowupUnconfirmed),
        );
        await Future<void>.delayed(const Duration(milliseconds: 250));
        expect(await read('used_receipt_codes/11999') != null, kept);
      },
    );
  }

  test('one open request at a time', () async {
    await seed(FathallaAction.suspend, 'action_required');
    await expectLater(
      repo().sendAction(
        ctx: fakeContext,
        delegateUid: _uid,
        action: FathallaAction.delete,
      ),
      _fails(kFathallaOpenRequest),
    );
    expect(await requests(), hasLength(1));
  });

  test('a failed upload gives the code and the files back', () async {
    await expectLater(
      repo(FakeFileStore(failOn: 'electronic')).sendUpdate(
        ctx: fakeContext,
        delegateUid: _uid,
        form: await edit(
          files: {
            FathallaPaper.personalPhoto: fakeFile('p.jpg'),
            FathallaPaper.electronicReceipt: fakeFile('e.jpg'),
          },
          codes: {FathallaPaper.electronicReceipt: '11999'},
        ),
        requestId: 'r9',
      ),
      throwsA(isA<SubscriptionSubmitFailure>()),
    );
    expect(files.stored, isEmpty);
    expect(await read('used_receipt_codes/11999'), isNull);
    expect(await read('$_co/requests/r9'), isNull);
    expect((await read(_delegate))!['pendingAction'], isNull);
  });

  test('a refused upload permission says so and gives the code back', () async {
    intent = const StorageIntentResult.failed(kIntentNoPermission);
    await expectLater(
      repo().sendLostCard(
        ctx: fakeContext,
        delegateUid: _uid,
        code: '555',
        receipt: fakeFile('r.pdf'),
        requestId: 'r9',
      ),
      _fails(kIntentNoPermission),
    );
    expect(await read('used_receipt_codes/555'), isNull);
  });

  test('maintenance refuses a new request, a fix and a cancel', () async {
    final r = await seed(FathallaAction.lostCard, 'action_required');
    await maintenance();
    await expectLater(
      repo().sendAction(
        ctx: fakeContext,
        delegateUid: _uid,
        action: FathallaAction.suspend,
      ),
      _fails(kFathallaMaintenance),
    );
    await expectLater(
      repo().resendLostCard(ctx: fakeContext, request: r, code: '7'),
      _fails(kFathallaMaintenance),
    );
    await expectLater(
      repo().cancel(r, staffUid: 'sup'),
      _fails(kFathallaMaintenance),
    );
    expect((await read('$_co/requests/r1'))!['status'], 'action_required');
  });

  group('a create sent back', () {
    test('goes through the callable with the whole delegate', () async {
      final r = await seed(FathallaAction.create, 'action_required');
      await repo().resend(
        ctx: fakeContext,
        request: r,
        form: await edit(
          firstName: 'Omar',
          files: {FathallaPaper.health: fakeFile('h.jpg', second: true)},
        ),
      );
      final d = resubmits.single;
      expect(
        [d['organizationUID'], d['companyUID'], d['requestUID']],
        ['base', 'co1', 'r1'],
      );
      expect(d['firstName'], 'omar');
      expect(d['paymentAmount'], 1000);
      expect(d['receiptCode'], '11901');
      final docs = {
        for (final x in d['documents'] as List) x['documentKey']: x,
      };
      expect(docs['healthCertificate'], {
        'documentKey': 'healthCertificate',
        'documentURL': 'https://fake/healthCertificate',
        'variant': 'receipt',
      });
      expect(docs['insuranceLetter'], {
        'documentKey': 'insuranceLetter',
        'documentURL': 'https://fake/insuranceLetter',
        'variant': 's1',
      });
      expect(files.stored.keys.single, startsWith('$_delegate/'));
      expect(checks, isEmpty, reason: 'neither the ID nor the mobile changed');
    });

    for (final (name, error, reason) in [
      (
        'no company role in the token',
        FirebaseFunctionsException(code: 'permission-denied', message: 'x'),
        kFathallaNoAccess,
      ),
      (
        'portal maintenance',
        FirebaseFunctionsException(
          code: 'failed-precondition',
          message: 'x',
          details: {'reason': 'portal-maintenance'},
        ),
        kFathallaMaintenance,
      ),
      (
        'decided meanwhile',
        FirebaseFunctionsException(code: 'failed-precondition', message: 'x'),
        kFathallaRequestClosed,
      ),
    ]) {
      test('$name: its own message, nothing left behind', () async {
        final r = await seed(FathallaAction.create, 'action_required');
        resubmitError = error;
        await expectLater(
          repo().resend(
            ctx: fakeContext,
            request: r,
            form: await edit(files: {FathallaPaper.health: fakeFile('h.jpg')}),
          ),
          _fails(reason),
        );
        expect(files.stored, isEmpty);
      });
    }

    test('a lost answer keeps the files: the server may have saved', () async {
      final r = await seed(FathallaAction.create, 'action_required');
      resubmitError = FirebaseFunctionsException(
        code: 'unavailable',
        message: 'x',
      );
      await expectLater(
        repo().resend(
          ctx: fakeContext,
          request: r,
          form: await edit(files: {FathallaPaper.health: fakeFile('h.jpg')}),
        ),
        _fails(kFathallaFollowupUnconfirmed),
      );
      expect(files.stored, hasLength(1));
    });
  });

  test(
    'an update sent back keeps what it asked for and adds the fix',
    () async {
      final r = await seed(
        FathallaAction.update,
        'action_required',
        extra: {
          'rejectionReason': 'الصورة',
          'requestedData': {
            'city': 'القاهرة',
            'personalPhoto': 'https://fake/old-staging',
          },
        },
      );
      await repo().resend(
        ctx: fakeContext,
        request: r,
        form: FathallaEdit(
          opened: await repo().editBaseOf(r),
          info: (await repo().editBaseOf(r)).info,
          files: {FathallaPaper.personalPhoto: fakeFile('p.jpg')},
        ),
      );
      final now = (await read('$_co/requests/r1'))!;
      expect(now['status'], 'pending');
      expect(now['rejectionReason'], isNull);
      final asked = now['requestedData'] as Map;
      expect(asked['city'], 'القاهرة');
      expect(asked['personalPhoto'], 'https://fake/personalPhoto');
    },
  );

  test('a lost card sent back: the new code in, the old one free', () async {
    final r = await seed(
      FathallaAction.lostCard,
      'action_required',
      extra: {
        'rejectionReason': 'الرقم غلط',
        'requestedData': {
          'lostIdReceiptUrl': 'old',
          'lostIdReceiptAmount': 100,
          'lostIdReceiptCode': '5',
        },
      },
    );
    await db.doc('used_receipt_codes/5').set({
      'receiptCode': '5',
      'requestId': 'r1',
      'status': 'reserved',
    });
    await repo().resendLostCard(ctx: fakeContext, request: r, code: '6');
    final now = (await read('$_co/requests/r1'))!;
    expect(now['status'], 'pending');
    expect(now.containsKey('rejectionReason'), isFalse);
    expect((now['requestedData'] as Map)['lostIdReceiptCode'], '6');
    expect((now['requestedData'] as Map)['lostIdReceiptUrl'], 'old');
    expect(await read('used_receipt_codes/5'), isNull);
    expect(await read('used_receipt_codes/6'), isNotNull);
  });

  group('cancel', () {
    test('a create removes its pending delegate and frees its codes', () async {
      final r = await seed(FathallaAction.create, 'pending');
      await db.doc('used_receipt_codes/11901').set({
        'receiptCode': '11901',
        'requestId': 'r1',
        'status': 'reserved',
      });
      await repo().cancel(r, staffUid: 'sup');
      final now = (await read('$_co/requests/r1'))!;
      expect(now['status'], 'cancelled');
      expect(now['ttlAt'], isA<Timestamp>());
      expect(await read(_delegate), isNull);
      expect(await read('used_receipt_codes/11901'), isNull);
    });

    test('any other one leaves the delegate free for a new request', () async {
      final r = await seed(FathallaAction.suspend, 'pending');
      await repo().cancel(r, staffUid: 'sup');
      final d = (await read(_delegate))!;
      expect(d['status'], 'active');
      expect(d['pendingAction'], isNull);
      expect(d['latestRequestId'], isNull);
      await repo().sendAction(
        ctx: fakeContext,
        delegateUid: _uid,
        action: FathallaAction.delete,
      );
    });

    test('a slow one frees the code when it lands', () async {
      final r = await seed(FathallaAction.create, 'pending');
      await db.doc('used_receipt_codes/11901').set({
        'receiptCode': '11901',
        'requestId': 'r1',
        'status': 'reserved',
      });
      await expectLater(
        repo(
          null,
          RefusingFirestore(db, hang: true),
          const Duration(milliseconds: 20),
        ).cancel(r, staffUid: 'sup'),
        _fails(kFathallaFollowupUnconfirmed),
      );
      expect(await read('used_receipt_codes/11901'), isNotNull);
      await Future<void>.delayed(const Duration(milliseconds: 2200));
      expect(await read('used_receipt_codes/11901'), isNull);
    });

    test('is refused once the admin decided', () async {
      final r = await seed(FathallaAction.suspend, 'pending');
      await db.doc('$_co/requests/r1').update({'status': 'approved'});
      await expectLater(
        repo().cancel(r, staffUid: 'sup'),
        _fails(kFathallaRequestClosed),
      );
    });
  });

  test('only the papers form makes a papers delegate', () async {
    final papers = (await read(_delegate))!;
    expect(isFathallaPapersDelegate(papers), isTrue);
    // The general approval writes `documents` too, and the link copies them.
    for (final general in [
      {'registeredVia': 'mobile_app'},
      {'approvedRequestId': 'x'},
      {'autoLinked': true},
    ]) {
      final copy = {...papers, ...general};
      expect(isFathallaPapersDelegate(copy), isFalse, reason: '$general');
      expect(fathallaDelegateActions(copy), isEmpty);
    }
    expect(isFathallaPapersDelegate({'documents': <Object>[]}), isFalse);
    expect(isFathallaPapersDelegate({'uid': 'x'}), isFalse);
    expect(isFathallaPapersDelegate(null), isFalse);
  });

  test('the tab: what waits for the supervisor first, then the newest', () {
    FathallaRequest r(String id, String status, int day) =>
        FathallaRequest(id, {
          'status': status,
          'updatedAt': Timestamp.fromDate(DateTime(2027, 1, day)),
        });
    expect(
      sortFathallaRequests([
        r('a', 'approved', 3),
        r('b', 'action_required', 1),
        r('c', 'pending', 5),
      ]).map((x) => x.id),
      ['b', 'c', 'a'],
    );
  });
}

// TAS-1190: what a send writes, and what it leaves behind when it fails.
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/domain/subscription_submit_failure.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fathalla_test_data.dart';

const _co = 'organizations/base/companies/co1';
const _request = '$_co/requests/seed-fake-r1190';
const _delegate = '$_co/delegates/seed-fake-d1190';

/// Timestamps become `<ts>`.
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
  Map<String, dynamic> duplicate = const {'duplicate': false};
  late List<Map<String, dynamic>> checks;

  FathallaRequestRepository repo([FakeFileStore? store]) =>
      FathallaRequestRepository(
        firestore: db,
        files: files = store ?? FakeFileStore(),
        duplicateCheck: (data) async {
          checks.add(data);
          return duplicate;
        },
      );

  Future<bool> send(FathallaRequestRepository r, {FathallaPapers? papers}) =>
      r.submit(
        ctx: fakeContext,
        info: fakeInfo,
        papers: papers ?? fakePapers(),
        ids: fakeIds,
      );

  Future<bool> exists(String path) async => (await db.doc(path).get()).exists;
  Future<Map<String, dynamic>?> code(String c) async =>
      (await db.doc('used_receipt_codes/$c').get()).data();

  setUp(() async {
    db = FakeFirebaseFirestore();
    checks = [];
    duplicate = const {'duplicate': false};
    await db.doc(_co).set({'name': 'Fake Co', 'type': 'Product'});
  });

  test(
    'writes the same two documents as the website, field by field',
    () async {
      final fixture =
          jsonDecode(
                File(
                  'test/fixtures/fathalla_create_request.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      await send(repo());
      expect(
        _plain((await db.doc(_delegate).get()).data()),
        fixture['delegate'],
      );
      expect(_plain((await db.doc(_request).get()).data()), fixture['request']);
      expect(checks.single, {
        'nationalId': '29901010100000',
        'phoneNumber': '01000001190',
        'companyUID': 'co1',
      });
    },
  );

  test('reserves both codes for the request, from the app', () async {
    await send(repo());
    for (final c in ['11901', '11902']) {
      expect(
        await code(c),
        allOf(
          containsPair('requestId', fakeIds.request),
          containsPair('delegateUID', fakeIds.delegate),
          containsPair('companyUID', 'co1'),
          containsPair('organizationUID', 'base'),
          containsPair('reservedBy', 'sup'),
          containsPair('source', 'app'),
          containsPair('status', 'reserved'),
        ),
      );
    }
  });

  test('files go to the delegate folder with their type', () async {
    await send(repo());
    expect(files.stored, hasLength(6));
    const base = 'organizations/base/companies/co1/delegates/seed-fake-d1190';
    expect(files.stored.keys, everyElement(startsWith('$base/')));
    final types = {
      for (final e in files.stored.entries) e.key.split('/')[6]: e.value,
    };
    expect(types['nationalityId'], 'application/pdf');
    expect(types['personalPhoto'], 'image/jpeg');
    expect(types['insuranceLetter'], 'image/png');
    expect(
      files.stored.keys.singleWhere((p) => p.contains('/insuranceLetter/')),
      contains('/cert_'),
    );
  });

  test('«يخصم من الشركة»: approved receipt without a file or a code', () async {
    await send(
      repo(),
      papers: fakePapers().copyWith(deductedFromCompany: true),
    );
    final d = (await db.doc(_delegate).get()).data()!;
    expect(d['isDeductedFromCompany'], isTrue);
    expect(d.containsKey('receiptCode'), isFalse);
    expect(d['allReceiptCodes'], ['11902']);
    expect((d['documents'] as List)[5], {
      'documentKey': 'paymentReceipt',
      'documentStatus': 'approved',
    });
    expect(await code('11901'), isNull);
  });

  test('a duplicate stops before anything is written', () async {
    duplicate = const {
      'duplicate': true,
      'reason': 'another_company',
      'companyName': 'Other Fake',
    };
    await expectLater(send(repo()), _fails(kSubmitDuplicateOtherCompany));
    expect(await code('11901'), isNull);
    expect(files.stored, isEmpty);
  });

  test('a code of another request stops it and reserves nothing', () async {
    await db.doc('used_receipt_codes/11902').set({
      'requestId': 'someone-else',
      'status': 'reserved',
    });
    await expectLater(send(repo()), _fails(kSubmitReceiptCodeUsed));
    expect(await code('11901'), isNull);
    expect((await code('11902'))!['requestId'], 'someone-else');
    expect(files.stored, isEmpty);
    expect(await exists(_request), isFalse);
  });

  test(
    'checkCodes: taken by another fails, our own reservation passes',
    () async {
      final r = repo();
      await db.doc('used_receipt_codes/11901').set({
        'requestId': fakeIds.request,
      });
      await r.checkCodes(['11901'], fakeIds);
      await db.doc('used_receipt_codes/11902').set({'requestId': 'other'});
      await expectLater(
        r.checkCodes(['11901', '11902'], fakeIds),
        _fails(kSubmitReceiptCodeUsed),
      );
    },
  );

  test('maintenance stops it before a code or a file', () async {
    await db.doc('system_config/web_portal').set({'maintenance': true});
    await expectLater(send(repo()), _fails(kFathallaMaintenance));
    expect(checks, isEmpty);
    expect(await code('11901'), isNull);
    expect(files.stored, isEmpty);
  });

  test('a company that is not in the chain is refused', () async {
    await db.doc(_co).delete();
    await expectLater(send(repo()), _fails(kFathallaCompanyMissing));
    expect(await code('11901'), isNull);
  });

  test('a failed upload gives the codes back and deletes the rest', () async {
    await expectLater(
      send(repo(FakeFileStore(failOn: '/healthCertificate/'))),
      _fails(kFathallaUploadFailed),
    );
    expect(await code('11901'), isNull);
    expect(await code('11902'), isNull);
    expect(files.stored, isEmpty);
    expect(files.deleted, hasLength(5));
    expect(await exists(_delegate), isFalse);
    // The same form can be sent again.
    await send(repo());
    expect(await exists(_request), isTrue);
  });

  test('maintenance that starts mid-way: refused, cleaned, and said', () async {
    final refusing = RefusingFirestore(db);
    files = FakeFileStore(
      onUpload: () =>
          db.doc('system_config/web_portal').set({'maintenance': true}),
    );
    final r = FathallaRequestRepository(
      firestore: refusing,
      files: files,
      duplicateCheck: (_) async => const {'duplicate': false},
    );
    await expectLater(send(r), _fails(kFathallaMaintenance));
    expect(await code('11901'), isNull);
    expect(files.stored, isEmpty);
  });

  test(
    'a commit with no answer keeps codes and files, then a retry finds it',
    () async {
      final hanging = RefusingFirestore(db, hang: true);
      files = FakeFileStore();
      final r = FathallaRequestRepository(
        firestore: hanging,
        files: files,
        duplicateCheck: (_) async => const {'duplicate': false},
        commitTimeout: const Duration(milliseconds: 20),
      );
      await expectLater(send(r), _fails(kFathallaUnconfirmed));
      expect((await code('11901'))!['requestId'], fakeIds.request);
      expect(files.stored, hasLength(6));

      // The queued save lands later; sending again writes nothing new.
      await db.doc(_request).set({'status': 'pending'});
      duplicate = const {'duplicate': true, 'reason': 'same_company'};
      expect(await send(repo()), isTrue, reason: 'says it was sent earlier');
      expect(files.stored, isEmpty);
    },
  );

  test('a save still queued on the phone is not a sent request', () async {
    await db.doc(_request).set({'status': 'pending'});
    final r = FathallaRequestRepository(
      firestore: RefusingFirestore(db, queued: _request),
      files: files = FakeFileStore(),
      duplicateCheck: (_) async => const {'duplicate': false},
    );
    await expectLater(send(r), _fails(kFathallaUnconfirmed));
    expect(files.stored, isEmpty);
  });

  group('clearing the draft', () {
    Future<void> hold() => db.doc('used_receipt_codes/11901').set({
      'requestId': fakeIds.request,
      'status': 'reserved',
    });

    test('gives back the codes of a request that was never saved', () async {
      await hold();
      await repo().discard('base', 'co1', fakeIds);
      await pumpEventQueue();
      expect(await code('11901'), isNull);
    });

    test('a request that arrived keeps its codes', () async {
      await hold();
      await db.doc(_request).set({'status': 'pending'});
      await repo().discard('base', 'co1', fakeIds);
      await pumpEventQueue();
      expect(await code('11901'), isNotNull);
    });

    test('is refused while the request is queued on the phone', () async {
      await hold();
      final r = FathallaRequestRepository(
        firestore: RefusingFirestore(db, queued: _request),
        files: FakeFileStore(),
        duplicateCheck: (_) async => const {'duplicate': false},
      );
      await expectLater(
        r.discard('base', 'co1', fakeIds),
        _fails(kFathallaUnconfirmed),
      );
      await pumpEventQueue();
      expect(await code('11901'), isNotNull);
    });
  });

  test('the price follows the company record, not the screen', () async {
    await db.doc(_co).update({'type': 'Advertising'});
    await send(repo());
    final d = (await db.doc(_delegate).get()).data()!;
    expect(d['paymentAmount'], 600);
    expect(d['companyType'], 'Advertising');
  });

  test('always seven documents, in the website order', () {
    final docs = fathallaDocuments(const FathallaPapers(), {}, Timestamp.now());
    expect(docs.map((d) => d['documentKey']), [
      'personalPhoto',
      'nationalityId',
      'authorizationLetter',
      'insuranceLetter',
      'healthCertificate',
      'paymentReceipt',
      'electronicPaymentReceipt',
    ]);
  });
}

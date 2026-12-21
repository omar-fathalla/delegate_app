// TAS-1007: approving a branch-receipt request from the app leaves its code
// `approved` in used_receipt_codes (also when it has no entry yet), refuses
// the approval when another request holds the code (same as the web), and
// writes the real delegate uid. Fake data only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/utils/receipt_code.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockStorage extends Mock implements FirebaseStorage {}

/// The create of a missing code fails: when [racer] is set, another request
/// reserved the code first; otherwise the rules refused it.
class _CreateFailsFirestore extends FakeFirebaseFirestore {
  _CreateFailsFirestore({this.racer});
  final String? racer;
  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    if (racer != null) {
      await doc('used_receipt_codes/$_code').set({
        'receiptCode': _code,
        'requestId': racer,
        'companyUID': _co,
        'organizationUID': _org,
        'status': 'reserved',
      });
    }
    throw FirebaseException(
      plugin: 'cloud_firestore',
      code: 'permission-denied',
    );
  }
}

const _code = '54321';
const _rid = 'seed-fake-tas1007-r1';
const _co = 'seed-fake-tas1007-co';
const _org = 'seed-fake-tas1007-org';

// TAS-1022: existingDelegateUid binds the approval only on add_organization
// (like the server's boundDelegateId), so a request carrying one is that type
// unless [requestType] says otherwise.
Map<String, dynamic> _reqMap({
  String? existingDelegateUid,
  String? requestType,
}) => {
  'status': 'pending',
  'requestType':
      requestType ??
      (existingDelegateUid != null ? 'add_organization' : 'new_delegate'),
  'supervisorUid': 'seed-fake-tas1007-sup',
  'supervisorName': 'Sup',
  'companyUID': _co,
  'companyName': 'C',
  'organizationUID': _org,
  'organizationName': 'O',
  'firstName': 'Fake',
  'secondName': 'Test',
  'thirdName': 'User',
  'phoneNumber': '0100000000',
  'nationalId': '',
  'profileImageUrl': 'p0',
  'nationalIdFrontUrl': 'f0',
  'nationalIdBackUrl': 'b0',
  'orgCompanyCheck': 'ok',
  'paymentMethod': 'branch_receipt',
  'paymentStatus': 'not_required',
  'receiptCode': _code,
  'existingDelegateUid': ?existingDelegateUid,
};

Future<FakeFirebaseFirestore> _seed({
  Map<String, dynamic>? receiptEntry,
  String? existingDelegateUid,
  String? requestType,
  FakeFirebaseFirestore? into,
}) async {
  final db = into ?? FakeFirebaseFirestore();
  await db.doc('organizations/$_org').set({'name': 'O'});
  await db.doc('organizations/$_org/companies/$_co').set({
    'name': 'C',
    'organizationUID': _org,
  });
  await db
      .doc('delegate_requests/$_rid')
      .set(
        _reqMap(
          existingDelegateUid: existingDelegateUid,
          requestType: requestType,
        ),
      );
  // TAS-1022: an add_organization approval needs the delegate's live, paid
  // copy in the same company (another chain), as in production.
  if (existingDelegateUid != null &&
      (requestType ?? 'add_organization') == 'add_organization') {
    await db
        .doc(
          'organizations/seed-fake-tas1007-org2/companies/$_co/delegates/$existingDelegateUid',
        )
        .set({
          'uid': existingDelegateUid,
          'status': 'active',
          'companyUID': _co,
          'organizationUID': 'seed-fake-tas1007-org2',
          'subscription': {
            'periodCode': SubscriptionCycleHelper.getCycleCode(),
            'paymentStatus': 'paid',
            'amountDue': 150,
          },
        });
  }
  if (receiptEntry != null) {
    await db.doc('used_receipt_codes/$_code').set(receiptEntry);
  }
  return db;
}

Future<Map<String, dynamic>?> _approve(
  FakeFirebaseFirestore db, {
  String? existingDelegateUid,
  String? requestType,
  void Function(dynamic result)? onResult,
}) async {
  final repo = DelegateSubscriptionRepositoryImpl(
    firestore: db,
    storage: _MockStorage(),
  );
  final result = await repo.approveSubscriptionRequest(
    request: DelegateSubscriptionRequest.fromMap(
      _reqMap(
        existingDelegateUid: existingDelegateUid,
        requestType: requestType,
      ),
      _rid,
    ),
    reviewerUid: 'seed-fake-tas1007-admin',
    reviewerName: 'Admin',
  );
  onResult?.call(result);
  return (await db.doc('used_receipt_codes/$_code').get()).data();
}

void main() {
  group('receiptCodeTakenByOther', () {
    test('same request or same delegate is ours, anything else is taken', () {
      expect(
        receiptCodeTakenByOther(null, requestId: 'r1', delegateUid: 'd1'),
        isFalse,
      );
      expect(
        receiptCodeTakenByOther(
          {'requestId': 'r1'},
          requestId: 'r1',
          delegateUid: 'd1',
        ),
        isFalse,
      );
      expect(
        receiptCodeTakenByOther(
          {'requestId': 'r0', 'delegateUID': 'd1'},
          requestId: 'r1',
          delegateUid: 'd1',
        ),
        isFalse,
      );
      expect(
        receiptCodeTakenByOther(
          {'requestId': 'r2'},
          requestId: 'r1',
          delegateUid: 'd1',
        ),
        isTrue,
      );
      expect(
        receiptCodeTakenByOther(
          {'status': 'reserved'},
          requestId: 'r1',
          delegateUid: '',
        ),
        isTrue,
      );
    });
  });

  test('this request\'s reservation becomes approved', () async {
    final db = await _seed(
      receiptEntry: {
        'receiptCode': _code,
        'requestId': _rid,
        'companyUID': _co,
        'organizationUID': _org,
        'status': 'reserved',
      },
    );
    final entry = await _approve(
      db,
      onResult: (r) => expect(r.isRight(), isTrue),
    );
    expect(entry!['status'], 'approved');
    expect(entry['requestId'], _rid);
    expect(entry['approvedBy'], 'Admin');
    expect(entry['delegateUID'], _rid);
    expect(
      (await db.doc('delegate_requests/$_rid').get()).data()!['status'],
      'approved',
    );
  });

  test(
    'a code another request holds refuses the approval and stays as is',
    () async {
      final held = {
        'receiptCode': _code,
        'requestId': 'seed-fake-tas1007-other',
        'companyUID': _co,
        'organizationUID': _org,
        'status': 'reserved',
      };
      final db = await _seed(receiptEntry: held);
      final entry = await _approve(
        db,
        onResult: (r) {
          expect(r.isLeft(), isTrue);
          final f = r.fold((f) => f, (_) => null);
          expect(f, isA<SubscriptionDecisionFailure>());
          expect(
            (f as SubscriptionDecisionFailure).reason,
            SubscriptionDecisionReason.receiptCodeTaken,
          );
          expect(f.message, kReceiptCodeUsedMessage);
        },
      );
      expect(entry, held);
      // Nothing of the approval was written.
      expect(
        (await db.doc('delegate_requests/$_rid').get()).data()!['status'],
        'pending',
      );
      expect(
        (await db
                .doc('organizations/$_org/companies/$_co/delegates/$_rid')
                .get())
            .exists,
        isFalse,
      );
    },
  );

  test('no entry: the code is registered approved for this request', () async {
    final db = await _seed();
    final entry = await _approve(
      db,
      onResult: (r) => expect(r.isRight(), isTrue),
    );
    expect(entry, isNotNull);
    expect(entry!['status'], 'approved');
    expect(entry['requestId'], _rid);
    expect(entry['receiptCode'], _code);
    expect(entry['companyUID'], _co);
    expect(entry['organizationUID'], _org);
    expect(entry['delegateUID'], _rid);
  });

  test(
    'TAS-1022: a new_delegate request with existingDelegateUid writes the request id as delegateUID',
    () async {
      const existing = 'seed-fake-tas1007-delegate';
      final db = await _seed(
        existingDelegateUid: existing,
        requestType: 'new_delegate',
        receiptEntry: {
          'receiptCode': _code,
          'requestId': _rid,
          'companyUID': _co,
          'organizationUID': _org,
          'status': 'reserved',
        },
      );
      final entry = await _approve(
        db,
        existingDelegateUid: existing,
        requestType: 'new_delegate',
        onResult: (r) => expect(r.isRight(), isTrue),
      );
      expect(entry!['status'], 'approved');
      expect(entry['delegateUID'], _rid);
    },
  );

  test(
    'an add_organization request with existingDelegateUid writes that delegate as delegateUID',
    () async {
      const existing = 'seed-fake-tas1007-delegate';
      final db = await _seed(
        existingDelegateUid: existing,
        receiptEntry: {
          'receiptCode': _code,
          'requestId': _rid,
          'companyUID': _co,
          'organizationUID': _org,
          'status': 'reserved',
        },
      );
      final entry = await _approve(
        db,
        existingDelegateUid: existing,
        onResult: (r) => expect(r.isRight(), isTrue),
      );
      expect(entry!['status'], 'approved');
      expect(entry['delegateUID'], existing);
    },
  );

  test(
    'the delegate\'s own approved code (from the web) is not a conflict',
    () async {
      const existing = 'seed-fake-tas1007-delegate';
      final owned = {
        'receiptCode': _code,
        'requestId': 'seed-fake-tas1007-web-req',
        'delegateUID': existing,
        'companyUID': _co,
        'organizationUID': _org,
        'status': 'approved',
      };
      final db = await _seed(
        existingDelegateUid: existing,
        receiptEntry: owned,
      );
      final entry = await _approve(
        db,
        existingDelegateUid: existing,
        onResult: (r) => expect(r.isRight(), isTrue),
      );
      expect(entry, owned);
    },
  );

  test(
    'a code reserved by another request between the check and the create refuses the approval',
    () async {
      final db = await _seed(
        into: _CreateFailsFirestore(racer: 'seed-fake-tas1007-racer'),
      );
      final entry = await _approve(
        db,
        onResult: (r) {
          final f = r.fold((f) => f, (_) => null);
          expect(
            (f as SubscriptionDecisionFailure).reason,
            SubscriptionDecisionReason.receiptCodeTaken,
          );
        },
      );
      expect(entry!['requestId'], 'seed-fake-tas1007-racer');
      expect(entry['status'], 'reserved');
      expect(
        (await db.doc('delegate_requests/$_rid').get()).data()!['status'],
        'pending',
      );
    },
  );

  test(
    'a create the rules refuse is logged and the approval goes on',
    () async {
      final db = await _seed(into: _CreateFailsFirestore());
      final entry = await _approve(
        db,
        onResult: (r) => expect(r.isRight(), isTrue),
      );
      expect(entry, isNull);
      expect(
        (await db.doc('delegate_requests/$_rid').get()).data()!['status'],
        'approved',
      );
    },
  );
}

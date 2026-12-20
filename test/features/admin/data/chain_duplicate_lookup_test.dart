import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:delegate_app/features/admin/data/chain_duplicate_lookup.dart';

void main() {
  test(
    'flags a chain that already has the national id, and a pending request',
    () async {
      final db = FakeFirebaseFirestore();
      await db.doc('organizations/o1/companies/c1/delegates/d1').set({
        'uid': 'd1',
        'nationalId': '20000000000001',
        'companyUID': 'c1',
      });
      await db.doc('delegate_requests/r2').set({
        'status': 'pending',
        'companyUID': 'c1',
        'phoneNumber': '01000000911',
        'organizationUID': 'o2',
        'organizationUIDs': ['o2', 'o3'],
      });

      final found = await findDuplicateChainUids(
        firestore: db,
        companyUID: 'c1',
        nationalId: '20000000000001',
        phoneNumber: '01000000911',
        organizationUIDs: ['o1', 'o2', 'o3', 'o4'],
      );
      expect(found, {'o1', 'o2', 'o3'});

      final lookup = await lookupDuplicateChains(
        firestore: db,
        companyUID: 'c1',
        nationalId: '20000000000001',
        phoneNumber: '01000000911',
        organizationUIDs: ['o1', 'o2', 'o3', 'o4'],
      );
      expect(lookup.duplicateOrgUids, {'o1', 'o2', 'o3'});
      expect(lookup.existingDelegateUid, 'd1');
      expect(lookup.existingDelegateOrganizationUID, 'o1');
    },
  );

  test(
    'phone match with a different national ID is refused and not attached',
    () async {
      final db = FakeFirebaseFirestore();
      await db.doc('organizations/o1/companies/c1/delegates/perf177').set({
        'uid': 'perf177',
        'nationalId': '20000000000177',
        'phoneNumber': '01500000177',
        'companyUID': 'c1',
      });

      expect(
        () => lookupDuplicateChains(
          firestore: db,
          companyUID: 'c1',
          nationalId: '29901010101772',
          phoneNumber: '01500000177',
          organizationUIDs: ['o1', 'o2'],
        ),
        throwsA(
          isA<DuplicateChainLookupException>().having(
            (e) => e.message,
            'message',
            contains('رقم الهاتف مسجّل لمندوب برقم قومي مختلف'),
          ),
        ),
      );

      final same = await lookupDuplicateChains(
        firestore: db,
        companyUID: 'c1',
        nationalId: '20000000000177',
        phoneNumber: '01500000177',
        organizationUIDs: ['o1'],
      );
      expect(same.existingDelegateUid, 'perf177');
      expect(same.duplicateOrgUids, {'o1'});
    },
  );

  group('addDelegateBlockMessage (TAS-700)', () {
    test('a new person is not blocked', () {
      expect(
        addDelegateBlockMessage(
          const DuplicateChainLookup(duplicateOrgUids: {}),
        ),
        isNull,
      );
    });

    test(
      'a pending request in the company blocks with the pending message',
      () {
        expect(
          addDelegateBlockMessage(
            const DuplicateChainLookup(
              duplicateOrgUids: {'o1'},
              pendingOrgUids: {'o1'},
              existingDelegateUid: 'd1',
            ),
          ),
          kDelegateRequestPendingMessage,
        );
      },
    );

    test('a delegate already in the company blocks, no add_organization', () {
      expect(
        addDelegateBlockMessage(
          const DuplicateChainLookup(
            duplicateOrgUids: {'o1'},
            delegateOrgUids: {'o1'},
            existingDelegateUid: 'd1',
          ),
        ),
        kDelegateAlreadyInCompanyMessage,
      );
      // Known identity on another chain only (the old partial-duplicate path).
      expect(
        addDelegateBlockMessage(
          const DuplicateChainLookup(
            duplicateOrgUids: {},
            existingDelegateUid: 'd1',
          ),
        ),
        kDelegateAlreadyInCompanyMessage,
      );
    });
  });

  group('pending request on any chain in the company (TAS-717)', () {
    Future<DuplicateChainLookup> lookup(
      FakeFirebaseFirestore db, {
      String nid = '29901010071700',
      String phone = '01500071700',
    }) => lookupDuplicateChains(
      firestore: db,
      companyUID: 'c1',
      nationalId: nid,
      phoneNumber: phone,
      organizationUIDs: ['o1'],
    );

    test(
      'a pending request on another chain blocks with the pending message',
      () async {
        final db = FakeFirebaseFirestore();
        await db.doc('delegate_requests/r-o2').set({
          'status': 'pending',
          'requestType': 'new_delegate',
          'companyUID': 'c1',
          'nationalId': '29901010071700',
          'organizationUID': 'o2',
          'organizationUIDs': ['o2'],
        });
        final r = await lookup(db);
        expect(r.hasPendingRequestInCompany, isTrue);
        // The per-chain sets keep their meaning: o2 is not a selected chain.
        expect(r.pendingOrgUids, isEmpty);
        expect(r.duplicateOrgUids, isEmpty);
        expect(addDelegateBlockMessage(r), kDelegateRequestPendingMessage);
      },
    );

    test('an old pending request with no chain blocks too', () async {
      final db = FakeFirebaseFirestore();
      await db.doc('delegate_requests/r-old').set({
        'status': 'pending',
        'requestType': 'new_delegate',
        'companyUID': 'c1',
        'phoneNumber': '01500071700',
      });
      final r = await lookup(db);
      expect(r.hasPendingRequestInCompany, isTrue);
      expect(addDelegateBlockMessage(r), kDelegateRequestPendingMessage);
    });

    test('any pending request type blocks, not only new_delegate', () async {
      final db = FakeFirebaseFirestore();
      await db.doc('delegate_requests/r-ren').set({
        'status': 'pending',
        'requestType': 'renewal',
        'companyUID': 'c1',
        'nationalId': '29901010071700',
        'organizationUID': 'o3',
      });
      expect(
        addDelegateBlockMessage(await lookup(db)),
        kDelegateRequestPendingMessage,
      );
    });

    test(
      'a pending delete_delegate request does not block (TAS-750)',
      () async {
        final db = FakeFirebaseFirestore();
        await db.doc('delegate_requests/r-del').set({
          'status': 'pending',
          'requestType': 'delete_delegate',
          'companyUID': 'c1',
          'nationalId': '29901010071700',
          'organizationUID': 'o3',
        });
        final r = await lookup(db);
        expect(r.hasPendingRequestInCompany, isFalse);
        expect(addDelegateBlockMessage(r), isNull);
      },
    );

    test(
      'TAS-780: only an exact delete_delegate is skipped, like the server',
      () async {
        final db = FakeFirebaseFirestore();
        await db.doc('delegate_requests/r-odd').set({
          'status': 'pending',
          'requestType': ' Delete_Delegate',
          'companyUID': 'c1',
          'nationalId': '29901010071700',
          'organizationUID': 'o3',
        });
        // requestHoldsIdentity on the server reads it as another type, so it holds the ID.
        expect(
          addDelegateBlockMessage(await lookup(db)),
          kDelegateRequestPendingMessage,
        );
      },
    );

    test('a request of a deleted delegate does not block (TAS-750)', () async {
      final db = FakeFirebaseFirestore();
      await db.doc('delegate_requests/r-paid').set({
        'status': 'pending',
        'requestType': 'renewal',
        'paymentStatus': 'paid',
        'companyUID': 'c1',
        'nationalId': '29901010071700',
        'organizationUID': 'o1',
        'delegateDeletedAt': DateTime(2026, 12, 7),
      });
      final r = await lookup(db);
      expect(r.hasPendingRequestInCompany, isFalse);
      expect(r.pendingOrgUids, isEmpty);
      expect(addDelegateBlockMessage(r), isNull);
    });

    test('a pending request in another company does not block', () async {
      final db = FakeFirebaseFirestore();
      await db.doc('delegate_requests/r-c2').set({
        'status': 'pending',
        'companyUID': 'c2',
        'nationalId': '29901010071700',
        'organizationUID': 'o2',
      });
      final r = await lookup(db);
      expect(r.hasPendingRequestInCompany, isFalse);
      expect(addDelegateBlockMessage(r), isNull);
    });

    test(
      'approved or rejected requests on another chain do not block',
      () async {
        final db = FakeFirebaseFirestore();
        for (final st in ['approved', 'rejected']) {
          await db.doc('delegate_requests/r-$st').set({
            'status': st,
            'companyUID': 'c1',
            'nationalId': '29901010071700',
            'organizationUID': 'o2',
          });
        }
        final r = await lookup(db);
        expect(r.hasPendingRequestInCompany, isFalse);
        expect(addDelegateBlockMessage(r), isNull);
      },
    );
  });
}

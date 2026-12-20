// TAS-963: «إضافة مندوب» block and duplicate-check messages follow the app
// language. Arabic stays the old repository text character for character.
import 'package:delegate_app/features/admin/data/chain_duplicate_lookup.dart';
import 'package:delegate_app/features/admin/presentation/utils/add_delegate_block_text.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

final _arabic = RegExp('[\u0600-\u06FF]');

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));

  group('addDelegateBlockReason', () {
    test('new person: no reason', () {
      expect(
        addDelegateBlockReason(
          const DuplicateChainLookup(duplicateOrgUids: {}),
        ),
        isNull,
      );
    });

    test('pending request wins over an existing delegate', () {
      const lookup = DuplicateChainLookup(
        duplicateOrgUids: {'o1', 'o2'},
        delegateOrgUids: {'o1'},
        pendingOrgUids: {'o2'},
        existingDelegateUid: 'd1',
      );
      expect(
        addDelegateBlockReason(lookup),
        AddDelegateBlockReason.pendingRequest,
      );
      expect(addDelegateBlockMessage(lookup), kDelegateRequestPendingMessage);
    });

    test('pending request anywhere in the company (TAS-717)', () {
      const lookup = DuplicateChainLookup(
        duplicateOrgUids: {},
        hasPendingRequestInCompany: true,
        existingDelegateUid: 'd1',
      );
      expect(
        addDelegateBlockReason(lookup),
        AddDelegateBlockReason.pendingRequest,
      );
    });

    test('existing delegate only: already in company', () {
      const lookup = DuplicateChainLookup(
        duplicateOrgUids: {},
        existingDelegateUid: 'd1',
      );
      expect(
        addDelegateBlockReason(lookup),
        AddDelegateBlockReason.alreadyInCompany,
      );
      expect(addDelegateBlockMessage(lookup), kDelegateAlreadyInCompanyMessage);
    });
  });

  group('addDelegateBlockText', () {
    test('Arabic is the old constants verbatim', () {
      expect(
        addDelegateBlockText(ar, AddDelegateBlockReason.pendingRequest),
        kDelegateRequestPendingMessage,
      );
      expect(
        addDelegateBlockText(ar, AddDelegateBlockReason.alreadyInCompany),
        kDelegateAlreadyInCompanyMessage,
      );
    });

    for (final reason in AddDelegateBlockReason.values) {
      test('English ${reason.name}: no Arabic letters, not empty', () {
        final text = addDelegateBlockText(en, reason);
        expect(text.trim(), isNotEmpty);
        expect(_arabic.hasMatch(text), isFalse, reason: text);
      });
    }

    test('English texts differ per reason', () {
      expect(
        addDelegateBlockText(en, AddDelegateBlockReason.pendingRequest),
        isNot(
          addDelegateBlockText(en, AddDelegateBlockReason.alreadyInCompany),
        ),
      );
    });
  });

  group('duplicateLookupFailureText', () {
    for (final reason in DuplicateLookupFailure.values) {
      test('Arabic ${reason.name} is the old exception message', () {
        expect(
          duplicateLookupFailureText(ar, reason),
          DuplicateChainLookupException(reason).message,
        );
      });

      test('English ${reason.name}: no Arabic letters, not empty', () {
        final text = duplicateLookupFailureText(en, reason);
        expect(text.trim(), isNotEmpty);
        expect(_arabic.hasMatch(text), isFalse, reason: text);
      });
    }

    test('only a failed query asks for a retry in English', () {
      expect(
        duplicateLookupFailureText(en, DuplicateLookupFailure.lookupFailed),
        contains('Try again'),
      );
      for (final reason in DuplicateLookupFailure.values.skip(1)) {
        expect(
          duplicateLookupFailureText(en, reason),
          isNot(contains('Try again')),
          reason: reason.name,
        );
      }
    });

    test('the old Arabic messages are unchanged (toString too)', () {
      const old = {
        DuplicateLookupFailure.lookupFailed:
            'تعذر التحقق من المندوبين المسجلين. أعد المحاولة.',
        DuplicateLookupFailure.multipleIdentities:
            'تم العثور على أكثر من هوية لنفس المندوب في هذه الشركة. تواصل مع الدعم الفني.',
        DuplicateLookupFailure.phoneWithoutNationalId:
            'رقم الهاتف مسجّل لمندوب دون رقم قومي مؤكد. لا يمكن ربط هذا الطلب بتلك الهوية. راجع الرقم القومي ورقم الهاتف.',
        DuplicateLookupFailure.phoneNationalIdMismatch:
            'رقم الهاتف مسجّل لمندوب برقم قومي مختلف. لا يمكن ربط هذا الطلب بتلك الهوية. راجع الرقم القومي ورقم الهاتف.',
      };
      for (final e in old.entries) {
        expect(DuplicateChainLookupException(e.key).message, e.value);
        expect(DuplicateChainLookupException(e.key).toString(), e.value);
      }
      expect(
        const DuplicateChainLookupException().reason,
        DuplicateLookupFailure.lookupFailed,
      );
    });
  });

  group('lookupDuplicateChains throws the right reason', () {
    Future<DuplicateLookupFailure?> reasonFor(
      FakeFirebaseFirestore db, {
      String nationalId = '29901010101772',
      String phone = '01500000177',
    }) async {
      try {
        await lookupDuplicateChains(
          firestore: db,
          companyUID: 'c1',
          nationalId: nationalId,
          phoneNumber: phone,
          organizationUIDs: ['o1', 'o2'],
        );
        return null;
      } on DuplicateChainLookupException catch (e) {
        return e.reason;
      }
    }

    test('phone on a delegate with a different national ID', () async {
      final db = FakeFirebaseFirestore();
      await db.doc('organizations/o1/companies/c1/delegates/d1').set({
        'uid': 'd1',
        'nationalId': '20000000000177',
        'phoneNumber': '01500000177',
      });
      expect(
        await reasonFor(db),
        DuplicateLookupFailure.phoneNationalIdMismatch,
      );
    });

    test('phone on a delegate without a national ID', () async {
      final db = FakeFirebaseFirestore();
      await db.doc('organizations/o1/companies/c1/delegates/d1').set({
        'uid': 'd1',
        'phoneNumber': '01500000177',
      });
      expect(
        await reasonFor(db),
        DuplicateLookupFailure.phoneWithoutNationalId,
      );
    });

    test('two identities for the same person in the company', () async {
      final db = FakeFirebaseFirestore();
      await db.doc('organizations/o1/companies/c1/delegates/d1').set({
        'uid': 'd1',
        'nationalId': '29901010101772',
      });
      await db.doc('organizations/o2/companies/c1/delegates/d2').set({
        'uid': 'd2',
        'nationalId': '29901010101772',
      });
      expect(
        await reasonFor(db, phone: ''),
        DuplicateLookupFailure.multipleIdentities,
      );
    });
  });
}

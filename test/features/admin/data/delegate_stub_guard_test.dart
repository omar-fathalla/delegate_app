import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('rejection never creates a stub (7 Nov prod stubs)', () {
    test('missing pending doc stays missing', () async {
      final fs = FakeFirebaseFirestore();
      final updated = await markRejectedDelegateDocIfExists(
        firestore: fs,
        organizationUID: 'o1',
        companyUID: 'c1',
        docId: 'r1',
        reason: 'تعديل الصورة',
      );
      expect(updated, isFalse);
      final d = await fs
          .doc('organizations/o1/companies/c1/delegates/r1')
          .get();
      expect(d.exists, isFalse);
    });

    test(
      'existing pending doc is marked rejected, other fields kept',
      () async {
        final fs = FakeFirebaseFirestore();
        await fs.doc('organizations/o1/companies/c1/delegates/r1').set({
          'status': 'pending',
          'firstName': 'أ',
        });
        final updated = await markRejectedDelegateDocIfExists(
          firestore: fs,
          organizationUID: 'o1',
          companyUID: 'c1',
          docId: 'r1',
          reason: 'تعديل الصورة',
        );
        expect(updated, isTrue);
        final d =
            (await fs.doc('organizations/o1/companies/c1/delegates/r1').get())
                .data()!;
        expect(d['status'], 'rejected');
        expect(d['firstName'], 'أ');
      },
    );

    test('empty company: nothing written', () async {
      final fs = FakeFirebaseFirestore();
      expect(
        await markRejectedDelegateDocIfExists(
          firestore: fs,
          organizationUID: 'o1',
          companyUID: '',
          docId: 'r1',
          reason: 'x',
        ),
        isFalse,
      );
    });
  });
}
// TAS-666: delete requests are decided by approveDelegateDeleteRequest
// (see delete_request_decision_test.dart and the functions emulator test).

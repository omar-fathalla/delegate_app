// TAS-1092: company_<co> notifications are penalty summaries for company
// staff (penalty_remote_data_source.dart); a delegate never reads them and
// the rules refuse a delegate token. The app must not send that query for
// a delegate, including one whose role arrives empty and is resolved from
// its delegates doc. HR, accountant and company admin still read it.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/notifications/data/datasources/notification_remote_data_source.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore db;

  setUp(() async {
    db = FakeFirebaseFirestore();
    await db.collection('notifications').doc('company-penalty').set({
      'delegateUid': 'company_co1',
      'title': 'مخالفة',
      'body': 'تفاصيل',
      'type': 'penalty',
      'targetDelegateId': 'd-other',
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
    });
  });

  Future<List<String>> ids(String uid, String? role) async {
    final ds = NotificationRemoteDataSourceImpl(
      firestore: db,
      currentAuthUid: () => uid,
    );
    final list = await ds.getNotifications(uid, 'org1', userRole: role);
    return list.map((n) => n.id).toList();
  }

  test('a delegate with an empty role (resolved from its delegates doc) '
      'does not read company_<co>', () async {
    await db
        .collection('organizations/org1/companies/co1/delegates')
        .doc('d1')
        .set({'uid': 'd1', 'companyUID': 'co1', 'role': 'delegate'});
    expect(await ids('d1', ''), isNot(contains('company-penalty')));
  });

  test('a delegate (role delegate) does not read company_<co>', () async {
    expect(await ids('d1', 'delegate'), isNot(contains('company-penalty')));
  });

  for (final role in ['hr', 'accountant', 'admin']) {
    test('$role of the same company still reads company_<co>', () async {
      await db.collection('users').doc('s-$role').set({
        'role': role,
        'companyUID': 'co1',
      });
      expect(await ids('s-$role', role), contains('company-penalty'));
    });
  }
}

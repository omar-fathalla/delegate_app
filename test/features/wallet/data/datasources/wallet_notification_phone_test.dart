// TAS-968: the wallet deposit notification never carries an empty
// phoneNumber. The rules matched a caller whose users doc had phoneNumber ''
// to any notification with phoneNumber '' (any company); the rules are the
// real fix, this keeps new docs clean.
import 'package:delegate_app/features/wallet/data/datasources/wallet_remote_data_source.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en_US');
  });

  Future<Map<String, dynamic>> allocate(String phone) async {
    final db = FakeFirebaseFirestore();
    final ds = WalletRemoteDataSourceImpl(firestore: db);
    await ds.allocateBalance(
      userId: 'seed-fake-tas968-u1',
      userName: 'Fake User',
      userPhone: phone,
      userRole: 'delegate',
      companyName: 'Fake Co',
      companyUID: 'seed-fake-tas968-co',
      amount: 100,
      periodKey: '2026-12',
      note: '',
      adminUid: 'seed-fake-tas968-admin',
      adminName: 'Fake Admin',
      isInternalOnly: false,
    );
    final notifs = await db.collection('notifications').get();
    expect(notifs.docs, hasLength(1));
    return notifs.docs.single.data();
  }

  test('empty phone: the notification has no phoneNumber field', () async {
    final data = await allocate('');
    expect(data.containsKey('phoneNumber'), isFalse);
    expect(data['delegateUid'], 'seed-fake-tas968-u1');
  });

  test('blank phone: no phoneNumber field either', () async {
    final data = await allocate('   ');
    expect(data.containsKey('phoneNumber'), isFalse);
  });

  test('real phone: phoneNumber is kept as is', () async {
    final data = await allocate('01000009680');
    expect(data['phoneNumber'], '01000009680');
  });
}

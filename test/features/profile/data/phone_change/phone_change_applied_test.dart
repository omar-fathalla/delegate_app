// TAS-1024: after a phone change the session, the saved copy and the saved
// chain copies all carry the new number.
import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/data/phone_change/phone_change_applied.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

DelegateModel _delegate(String uid, String org) => DelegateModel(
      uid: uid,
      firstName: 'أحمد',
      middleName: 'محمد',
      lastName: 'علي',
      fullName: 'أحمد محمد علي',
      nationalityID: '12345678901234',
      motherName: 'منى',
      city: 'القاهرة',
      phoneNumber: '01000092800',
      gender: DelegateGender.male,
      position: DelegatePosition.promoter,
      birthDate: DateTime(1995, 1, 1),
      organizationUID: org,
      organizationName: 'منظمة',
      companyUID: 'comp1',
      companyName: 'شركة',
      status: DelegateStatus.active,
      delegatePublicId: 'DEL-001',
      allReceiptCodes: const [],
      createdAt: DateTime(2024, 1, 1),
      createdBy: 'admin',
      hasPendingUpdate: false,
      isDeductedFromCompany: false,
      isPrinted: false,
      isProfileComplete: true,
      numberOfDocuments: 0,
      paymentAmount: 0,
      version: 1,
      documents: const [],
    );

void main() {
  late AuthLocalDataSourceImpl local;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    local = AuthLocalDataSourceImpl(sharedPreferences: await SharedPreferences.getInstance());
  });
  tearDown(CurrentSession.clear);

  test('session, saved copy and chain copies take the new number', () async {
    final d1 = _delegate('d1', 'org1');
    await local.cacheDelegateData(d1); // «تذكرني» + session
    await local.cacheAllDelegatesData([d1, _delegate('d2', 'org2')]);

    final updated = await applyChangedPhone(local, d1, '01000092802');

    expect(updated.uid, 'd1');
    expect(updated.phoneNumber, '01000092802');
    expect(updated.organizationUID, 'org1');
    expect(CurrentSession.delegate?.phoneNumber, '01000092802');
    expect(local.getCachedDelegateData()?.phoneNumber, '01000092802');
    expect(local.getCachedAllDelegatesData().map((d) => d.phoneNumber),
        ['01000092802', '01000092802']);
    expect(local.getCachedAllDelegatesData().map((d) => d.uid), ['d1', 'd2']);
  });

  test('a saved copy of another person keeps its number', () async {
    final d1 = _delegate('d1', 'org1');
    CurrentSession.set(d1);
    final other = DelegateModel.fromJson(
        {..._delegate('x9', 'org3').toLocalJson(), 'nationalityID': '99999999999999'}, 'x9');
    await local.cacheAllDelegatesData([d1, other]);
    await applyChangedPhone(local, d1, '01000092802');
    final byUid = {for (final d in local.getCachedAllDelegatesData()) d.uid: d.phoneNumber};
    expect(byUid, {'d1': '01000092802', 'x9': '01000092800'});
  });

  test('no saved chain copies stays empty', () async {
    final d1 = _delegate('d1', 'org1');
    CurrentSession.set(d1);
    await applyChangedPhone(local, d1, '01000092802');
    expect(local.getCachedAllDelegatesData(), isEmpty);
    expect(CurrentSession.delegate?.phoneNumber, '01000092802');
  });

  test('delegateWithPhone keeps the other fields', () {
    final d = delegateWithPhone(_delegate('d1', 'org1'), '0500000002');
    expect(d.phoneNumber, '0500000002');
    expect(d.fullName, 'أحمد محمد علي');
    expect(d.nationalityID, '12345678901234');
  });
}

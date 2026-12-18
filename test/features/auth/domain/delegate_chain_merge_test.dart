import 'package:delegate_app/features/auth/domain/delegate_chain_merge.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-681: a refresh that fell back to the phone's Firestore cache (one
/// chain) overwrote the saved list of 10 chains, so «تبديل المنظمة» and the
/// auto chain switch (TAS-245) were gone until the next login.
void main() {
  Delegate copy(String id, String org, {String name = ''}) => Delegate(
        uid: id,
        firstName: 'مندوب',
        middleName: '',
        lastName: 'وهمي',
        fullName: 'مندوب وهمي',
        nationalityID: '',
        motherName: '',
        city: '',
        phoneNumber: '01000000000',
        gender: DelegateGender.female,
        position: DelegatePosition.promoter,
        paymentAmount: 0,
        birthDate: DateTime(1995),
        organizationUID: org,
        organizationName: name.isEmpty ? org : name,
        companyUID: 'co',
        companyName: 'شركة',
        status: DelegateStatus.active,
        delegatePublicId: '',
        allReceiptCodes: const [],
        createdAt: DateTime(2026),
        createdBy: 'seed',
        hasPendingUpdate: false,
        isDeductedFromCompany: false,
        isPrinted: false,
        isProfileComplete: true,
        numberOfDocuments: 0,
        version: 1,
        documents: const [],
        role: UserRole.delegate,
      );

  final three = [copy('d1', 'o1'), copy('d2', 'o2'), copy('d3', 'o3')];
  List<String> orgs(List<Delegate> l) => l.map((d) => d.organizationUID).toList();

  test('(a) the cache fallback returns one chain: the saved three stay', () {
    final merged = mergeDelegateChains(
      cached: three,
      fresh: [copy('d2', 'o2')],
      fromServer: false,
      allowedIds: {'d1', 'd2', 'd3'},
    );
    expect(orgs(merged), ['o1', 'o2', 'o3']);
  });

  test('(b) serverAndCache answered from the cache: never a removal', () {
    final merged = mergeDelegateChains(
      cached: three,
      fresh: [copy('d1', 'o1')],
      fromServer: false,
    );
    expect(orgs(merged), ['o1', 'o2', 'o3']);
  });

  test('(c) the server answers without a chain (removed / suspended): it goes', () {
    final merged = mergeDelegateChains(
      cached: three,
      fresh: [copy('d1', 'o1'), copy('d3', 'o3')],
      fromServer: true,
      allowedIds: {'d1', 'd2', 'd3'},
    );
    expect(orgs(merged), ['o1', 'o3']);
  });

  test('(d) a phone match sign-in did not allow is not added', () {
    final merged = mergeDelegateChains(
      cached: three,
      fresh: [...three, copy('dX', 'oX')],
      fromServer: true,
      allowedIds: {'d1', 'd2', 'd3'},
    );
    expect(orgs(merged), ['o1', 'o2', 'o3']);
  });

  test('a new chain sign-in allowed is added (TAS-272)', () {
    final merged = mergeDelegateChains(
      cached: three,
      fresh: [...three, copy('d4', 'o4')],
      fromServer: true,
      allowedIds: {'d1', 'd2', 'd3', 'd4'},
    );
    expect(orgs(merged), ['o1', 'o2', 'o3', 'o4']);
  });

  test('allow list unknown: nothing new is added, nothing dropped from a cache read', () {
    final merged = mergeDelegateChains(
      cached: three,
      fresh: [copy('d1', 'o1'), copy('d4', 'o4')],
      fromServer: false,
    );
    expect(orgs(merged), ['o1', 'o2', 'o3']);
  });

  test('a known chain takes the fresh copy (new name)', () {
    final merged = mergeDelegateChains(
      cached: three,
      fresh: [copy('d2', 'o2', name: 'اسم جديد')],
      fromServer: false,
    );
    expect(merged[1].organizationName, 'اسم جديد');
  });

  test('nothing read: the cached list stays', () {
    expect(mergeDelegateChains(cached: three, fresh: const [], fromServer: true), three);
  });

  test('never empty out of a non-empty answer', () {
    final merged = mergeDelegateChains(
      cached: three,
      fresh: [copy('dX', 'oX')],
      fromServer: true,
      allowedIds: {'d1'},
    );
    expect(orgs(merged), ['o1', 'o2', 'o3']);
  });

  test('no cached list: the fresh one, limited to the allowed ids', () {
    final merged = mergeDelegateChains(
      cached: const [],
      fresh: [copy('d1', 'o1'), copy('dX', 'oX')],
      fromServer: true,
      allowedIds: {'d1'},
    );
    expect(orgs(merged), ['o1']);
  });
}

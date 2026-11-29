// TAS-484 (user decision 2026-11-29): a marketing account bound to a company
// queries its own company's delegates only (the rules deny the chain-wide
// collection group for it). Chain marketing keeps the whole chain.
import 'package:delegate_app/features/marketing/data/datasources/marketing_remote_data_source.dart';
import 'package:delegate_app/features/marketing/domain/marketing_company_scope.dart';
import 'package:delegate_app/features/marketing_search/data/datasources/marketing_search_remote_datasource.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

const org = 'seed-fake-tas484-org';
const coA = 'seed-fake-tas484-co-a';
const coB = 'seed-fake-tas484-co-b';

DelegateModel user(String role, {String companyUID = ''}) =>
    DelegateModel.fromJson({
      'uid': 'u-$role',
      'fullName': 'fake $role',
      'phoneNumber': '01500000999',
      'organizationUID': org,
      'companyUID': companyUID,
      'role': role,
    }, 'u-$role');

Future<FakeFirebaseFirestore> seed() async {
  final db = FakeFirebaseFirestore();
  for (final (co, tag) in [(coA, 'a'), (coB, 'b')]) {
    await db.doc('organizations/$org/companies/$co').set({'name': 'co-$tag'});
    for (final n in [1, 2]) {
      await db
          .doc('organizations/$org/companies/$co/delegates/del-$tag$n')
          .set({
            'fullName': 'مندوب $tag$n',
            'phoneNumber': '0150000${tag == 'a' ? 1 : 2}00$n',
            'organizationUID': org,
            'companyUID': co,
            'status': 'active',
          });
    }
  }
  return db;
}

void main() {
  group('marketingCompanyScope', () {
    test('company-bound marketing roles stay on their company', () {
      expect(marketingCompanyScope(user('marketing', companyUID: coA)), coA);
      expect(
        marketingCompanyScope(user('marketing_promotion', companyUID: coA)),
        coA,
      );
    });
    test('chain marketing and global staff keep the chain', () {
      expect(marketingCompanyScope(user('marketing')), isNull);
      expect(
        marketingCompanyScope(user('super_admin', companyUID: coA)),
        isNull,
      );
      expect(
        marketingCompanyScope(user('organization_admin', companyUID: coA)),
        isNull,
      );
      expect(marketingCompanyScope(null), isNull);
    });
    test('another company than the own one is blocked', () {
      final t = DelegateQueryTarget.resolve(requested: coB, scope: coA);
      expect(t.blocked, isTrue);
      final own = DelegateQueryTarget.resolve(requested: null, scope: coA);
      expect((own.companyUID, own.blocked), (coA, false));
      final chain = DelegateQueryTarget.resolve(requested: null, scope: null);
      expect((chain.companyUID, chain.blocked), (null, false));
    });
  });

  group('marketing delegates queries (TAS-484)', () {
    test(
      'company-bound getDelegates without a company lists its own only',
      () async {
        final db = await seed();
        final ds = MarketingRemoteDataSourceImpl(
          firestore: db,
          companyScope: () => coA,
        );
        final list = await ds.getDelegates(org, null);
        expect(list.map((d) => d.companyUID).toSet(), {coA});
        expect(list, hasLength(2));
        expect(await ds.getDelegates(org, coB), isEmpty);
      },
    );
    test('chain marketing getDelegates still lists the whole chain', () async {
      final db = await seed();
      final ds = MarketingRemoteDataSourceImpl(firestore: db);
      expect(await ds.getDelegates(org, null), hasLength(4));
    });
    test('company-bound company lists show its own company only', () async {
      final db = await seed();
      final ds = MarketingRemoteDataSourceImpl(
        firestore: db,
        companyScope: () => coA,
      );
      final all = await ds.getCompanies(org);
      expect(all.map((c) => c['uid']), [coA]);
      final page = await ds.getCompaniesPaginated(org);
      expect((page['companies'] as List).map((c) => c['uid']), [coA]);
      expect(page['hasMore'], isFalse);
      final chain = MarketingRemoteDataSourceImpl(firestore: db);
      expect(await chain.getCompanies(org), hasLength(2));
    });
    test(
      'company-bound search by phone and name stays on its company',
      () async {
        final db = await seed();
        final ds = MarketingSearchRemoteDataSourceImpl(
          firestore: db,
          companyScope: () => coA,
        );
        final own = await ds.searchDelegateByPhone(
          organizationUID: org,
          phoneNumber: '01500001001',
        );
        expect(own.items, hasLength(1));
        final sister = await ds.searchDelegateByPhone(
          organizationUID: org,
          phoneNumber: '01500002001',
        );
        expect(sister.items, isEmpty);
        final byName = await ds.searchDelegateByName(
          organizationUID: org,
          name: 'مندوب',
        );
        expect(byName.items.map((d) => d.companyUID).toSet(), {coA});
      },
    );
    test('company-bound company search shows its own company only', () async {
      final db = await seed();
      for (final (co, code) in [(coA, '11'), (coB, '12')]) {
        await db.doc('organizations/$org/companies/$co').update({
          'companyCodeInOrg': code,
        });
      }
      final ds = MarketingSearchRemoteDataSourceImpl(
        firestore: db,
        companyScope: () => coA,
      );
      final r = await ds.searchCompanyByName(
        organizationUID: org,
        companyName: '1',
      );
      expect(r.items.map((c) => c.uid), [coA]);
    });
  });
}

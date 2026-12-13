// TAS-901: the bulk logout of a company covers every chain the company is in,
// reports per chain, never falls back to a default chain, and tells «in force
// but some delegate flags missing» apart from «failed».
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/services/company_bulk_logout.dart';
import 'package:delegate_app/features/admin/presentation/pages/super_admin_session_control_screen.dart'
    show bulkLogoutResultMessage;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

const _orgA = 'seed-fake-tas901-org-a';
const _orgB = 'seed-fake-tas901-org-b';
const _co = 'seed-fake-tas901-co';
const _other = 'seed-fake-tas901-co-other';

Future<FakeFirebaseFirestore> _seed() async {
  final db = FakeFirebaseFirestore();
  Future<void> company(String org, String co, String name) => db
      .doc('organizations/$org/companies/$co')
      .set({'name': name, 'fake': true});
  Future<void> delegate(String org, String co, String id) => db
      .doc('organizations/$org/companies/$co/delegates/$id')
      .set({'companyUID': co, 'organizationUID': org, 'fake': true});

  await company(_orgA, _co, 'Fake Co');
  await company(_orgB, _co, 'Fake Co');
  await company(_orgB, _other, 'Fake Other');
  await delegate(_orgA, _co, 'd1');
  await delegate(_orgA, _co, 'd2');
  await delegate(_orgB, _co, 'd1');
  await delegate(_orgB, _other, 'x1');
  return db;
}

void main() {
  group('CompanyBulkLogout (TAS-901)', () {
    test(
      'a super admin with no chain sees the company once, with both chains',
      () async {
        final db = await _seed();
        final list = await CompanyBulkLogout(
          db,
        ).loadCompanies(callerOrganizationUID: '');
        final co = list.singleWhere((c) => c.companyUID == _co);
        expect(co.organizationUIDs, [_orgA, _orgB]);
        expect(co.name, 'Fake Co');
        expect(list.where((c) => c.companyUID == _co), hasLength(1));
        // A company that is only in another chain shows up too.
        expect(list.map((c) => c.companyUID), contains(_other));
      },
    );

    test('an admin bound to a chain sees and writes that chain only', () async {
      final db = await _seed();
      final bulk = CompanyBulkLogout(db);
      final list = await bulk.loadCompanies(callerOrganizationUID: _orgA);
      expect(list.map((c) => c.companyUID), [_co]);
      expect(list.single.organizationUIDs, [_orgA]);

      final r = await bulk.forceLogout(company: list.single, adminUid: 'sa');
      expect(r.chains.map((c) => c.organizationUID), [_orgA]);
      final b = await db.doc('organizations/$_orgB/companies/$_co').get();
      expect(b.data()!.containsKey('delegatesForceLogoutAt'), isFalse);
    });

    test('the count is every delegate copy the logout will mark', () async {
      final db = await _seed();
      final bulk = CompanyBulkLogout(db);
      final co = (await bulk.loadCompanies(
        callerOrganizationUID: '',
      )).singleWhere((c) => c.companyUID == _co);
      expect(await bulk.countDelegateCopies(co), 3);
    });

    test(
      'logout stamps the company and marks delegates in both chains',
      () async {
        final db = await _seed();
        final bulk = CompanyBulkLogout(db);
        final co = (await bulk.loadCompanies(
          callerOrganizationUID: '',
        )).singleWhere((c) => c.companyUID == _co);
        final r = await bulk.forceLogout(company: co, adminUid: 'sa');

        expect(r.allInForce, isTrue);
        expect(r.markedDelegates, 3);
        for (final org in [_orgA, _orgB]) {
          final c = await db.doc('organizations/$org/companies/$_co').get();
          expect(c.data()!['delegatesForceLogoutAt'], isNotNull, reason: org);
        }
        for (final path in [
          'organizations/$_orgA/companies/$_co/delegates/d1',
          'organizations/$_orgA/companies/$_co/delegates/d2',
          'organizations/$_orgB/companies/$_co/delegates/d1',
        ]) {
          expect(
            (await db.doc(path).get()).data()!['requireReLogin'],
            isTrue,
            reason: path,
          );
        }
        // Another company in the same chain is untouched.
        final x1 = await db
            .doc('organizations/$_orgB/companies/$_other/delegates/x1')
            .get();
        expect(x1.data()!.containsKey('requireReLogin'), isFalse);
        // One audit line per chain.
        final logs = await db.collection('security_audit_logs').get();
        expect(logs.docs.map((d) => d.data()['organizationUID']).toSet(), {
          _orgA,
          _orgB,
        });
      },
    );

    test(
      'a chain without the company doc fails, the other one still works',
      () async {
        final db = await _seed();
        final r = await CompanyBulkLogout(db).forceLogout(
          company: const BulkLogoutCompany(
            companyUID: _co,
            name: 'Fake Co',
            organizationUIDs: [_orgA, 'seed-fake-tas901-org-missing'],
          ),
        );
        expect(r.inForce.map((c) => c.organizationUID), [_orgA]);
        expect(r.failed.map((c) => c.organizationUID), [
          'seed-fake-tas901-org-missing',
        ]);
        expect(r.allInForce, isFalse);
        expect(r.anyInForce, isTrue);
        // No stray company doc was created in the missing chain.
        final stray = await db
            .doc('organizations/seed-fake-tas901-org-missing/companies/$_co')
            .get();
        expect(stray.exists, isFalse);
      },
    );

    test(
      'stamp written but delegate marks failing is «in force», not failed',
      () async {
        final db = await _seed();
        final bulk = CompanyBulkLogout(
          db,
          commitBatch: (_) async => throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'unavailable',
          ),
        );
        final co = (await bulk.loadCompanies(
          callerOrganizationUID: _orgA,
        )).single;
        final r = await bulk.forceLogout(company: co);
        expect(r.chains.single.outcome, ChainLogoutOutcome.stampedPartially);
        expect(r.anyInForce, isTrue);
        final c = await db.doc('organizations/$_orgA/companies/$_co').get();
        expect(c.data()!['delegatesForceLogoutAt'], isNotNull);
        expect(
          bulkLogoutResultMessage('Fake Co', r),
          allOf(contains('الخروج ساري'), isNot(contains('فشل تسجيل'))),
        );
      },
    );

    test('no chains means no writes and a failure message', () async {
      final db = await _seed();
      final r = await CompanyBulkLogout(db).forceLogout(
        company: const BulkLogoutCompany(
          companyUID: _co,
          name: 'Fake Co',
          organizationUIDs: [],
        ),
      );
      expect(r.chains, isEmpty);
      expect(bulkLogoutResultMessage('Fake Co', r), contains('فشل'));
      final logs = await db.collection('security_audit_logs').get();
      expect(logs.docs, isEmpty);
    });

    test('a company with zero delegates is success, not failure', () async {
      final db = FakeFirebaseFirestore();
      await db.doc('organizations/$_orgA/companies/$_co').set({
        'name': 'Empty',
      });
      final bulk = CompanyBulkLogout(db);
      final co = (await bulk.loadCompanies(callerOrganizationUID: '')).single;
      final r = await bulk.forceLogout(company: co);
      expect(r.allInForce, isTrue);
      expect(r.markedDelegates, 0);
      expect(bulkLogoutResultMessage('Empty', r), startsWith('تم'));
    });

    test('orgIdOf only accepts organizations/{org}/companies/{id}', () {
      final db = FakeFirebaseFirestore();
      expect(
        CompanyBulkLogout.orgIdOf(db.doc('organizations/o1/companies/c1')),
        'o1',
      );
      expect(CompanyBulkLogout.orgIdOf(db.doc('rogue/x/companies/c1')), isNull);
    });

    test(
      'a failed chain is named in the message, not shown as its id',
      () async {
        final db = await _seed();
        await db.doc('organizations/$_orgA').set({'name': 'سلسلة أ'});
        final names = await CompanyBulkLogout(db).chainNames([_orgA, _orgB]);
        expect(names, {_orgA: 'سلسلة أ', _orgB: _orgB});
        const r = CompanyForceLogoutResult([
          ChainLogoutResult(
            organizationUID: _orgA,
            outcome: ChainLogoutOutcome.failed,
          ),
          ChainLogoutResult(
            organizationUID: _orgB,
            outcome: ChainLogoutOutcome.done,
            markedDelegates: 1,
          ),
        ]);
        final msg = bulkLogoutResultMessage('Fake Co', r, chainNames: names);
        expect(msg, allOf(contains('سلسلة أ'), isNot(contains(_orgA))));
      },
    );

    test('orgIdOfPath reads the chain of a delegate copy path', () {
      expect(
        CompanyBulkLogout.orgIdOfPath(
          'organizations/o1/companies/c1/delegates/d1',
        ),
        'o1',
      );
      expect(CompanyBulkLogout.orgIdOfPath('delegates/d1'), isNull);
    });
  });
}

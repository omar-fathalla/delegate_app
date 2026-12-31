// TAS-1189: which chains «فتح الله ماركت» and «الشركات العامة» stand for, and
// the one chain a general request is sent on. Fake data only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/data/add_delegate_chains.dart';
import 'package:delegate_app/features/admin/data/base_chain.dart';
import 'package:delegate_app/features/admin/data/company_chains.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

CompanyChainOption _chain(String uid, String name) =>
    CompanyChainOption(uid: uid, name: name, joined: true);

AddDelegateChains _from(List<CompanyChainOption> joined) =>
    AddDelegateChains.from(
      base: const BaseChain(uid: 'base', name: 'Base'),
      joined: joined,
    );

Future<FakeFirebaseFirestore> _db({
  Map<String, dynamic> config = const {
    // Prod shape: every chain is free; the base chain is the first id.
    'freeChainOrgUids': ['base', 'b', 'a', 'c'],
  },
  List<String> joined = const ['base', 'b', 'a'],
}) async {
  final db = FakeFirebaseFirestore();
  await db.doc('config/subscriptions').set(config);
  for (final id in ['base', 'a', 'b', 'c']) {
    await db.doc('organizations/$id').set({'name': 'chain $id'});
    if (joined.contains(id)) {
      await db.doc('organizations/$id/companies/co').set({'name': 'Co'});
    }
  }
  return db;
}

Future<AddDelegateChains> _load(FirebaseFirestore db) =>
    loadAddDelegateChains(firestore: db, companyUID: 'co');

void main() {
  test('base chain id: the explicit id wins, else the first free chain', () {
    expect(
      baseChainIdFromConfig({
        'baseChainOrgUid': ' x ',
        'freeChainOrgUids': ['a'],
      }),
      'x',
    );
    expect(
      baseChainIdFromConfig({
        'baseChainOrgUid': '',
        'freeChainOrgUids': ['', 'a', 'b'],
      }),
      'a',
    );
    expect(baseChainIdFromConfig(null), isNull);
  });

  test('general is every joined chain except the base one, by name', () async {
    final chains = await _load(await _db());
    expect(chains.inBase, isTrue);
    expect(chains.general.map((c) => c.uid), ['a', 'b']);
  });

  test('company outside the base chain, and company with only it', () async {
    final outside = await _load(await _db(joined: ['a']));
    expect(outside.inBase, isFalse);
    expect(outside.hasGeneral, isTrue);
    final only = await _load(await _db(joined: ['base']));
    expect(only.inBase, isTrue);
    expect(only.hasGeneral, isFalse);
    expect(only.registrationChain('base'), isNull);
  });

  test('the request goes on the staff chain, never on the base chain', () {
    final chains = _from([
      _chain('base', 'Base'),
      _chain('b', 'B'),
      _chain('a', 'A'),
    ]);
    expect(chains.registrationChain('b')?.uid, 'b');
    // A supervisor whose own chain is the base one: the first by name.
    expect(chains.registrationChain('base')?.uid, 'a');
    expect(chains.registrationChain('')?.uid, 'a');
  });

  test('no base chain in the config is an error, not «not registered»', () {
    expect(
      () async => _load(await _db(config: const {'freeChainOrgUids': []})),
      throwsA(anything),
    );
  });
}

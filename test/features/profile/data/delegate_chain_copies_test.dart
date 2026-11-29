// TAS-536: the per-chain lookup reads every chain copy in parallel and finds
// exactly the docs the old sequential loops touched.
import 'dart:io';

import 'package:delegate_app/features/profile/data/delegate_chain_copies.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore db;
  String copy(String org, String co, String id) =>
      'organizations/$org/companies/$co/delegates/$id';

  setUp(() async {
    db = FakeFirebaseFirestore();
    for (final org in ['chain-a', 'chain-b', 'chain-c', 'chain-d']) {
      await db.doc('organizations/$org').set({'name': org});
    }
    // Same company in two chains: found.
    await db.doc(copy('chain-a', 'co1', 'd1')).set({'uid': 'd1', 'fake': true});
    // A legacy copy with no `uid` field: found by its doc id.
    await db.doc(copy('chain-b', 'co1', 'd1')).set({'fake': true});
    // Same delegate in another company: not touched.
    await db.doc(copy('chain-c', 'co2', 'd1')).set({'uid': 'd1', 'fake': true});
    // Top-level and branch copies: not touched.
    await db.doc('delegates/d1').set({'uid': 'd1', 'fake': true});
    await db.doc('organizations/chain-d/branches/b1/delegates/d1').set({
      'uid': 'd1',
      'fake': true,
    });
    // chain-d has no copy for co1.
  });

  test(
    'same company in every chain, legacy copies included, nothing else',
    () async {
      final found = await findDelegateChainCopies(
        db,
        companyUID: 'co1',
        uid: 'd1',
      );
      expect(found.map((s) => s.reference.path).toSet(), {
        copy('chain-a', 'co1', 'd1'),
        copy('chain-b', 'co1', 'd1'),
      });
    },
  );

  test('empty company or uid: no reads, no copies', () async {
    expect(
      await findDelegateChainCopies(db, companyUID: '', uid: 'd1'),
      isEmpty,
    );
    expect(
      await findDelegateChainCopies(db, companyUID: 'co1', uid: ' '),
      isEmpty,
    );
  });

  test('no sequential per-chain loop is left in the profile screens', () {
    for (final f in [
      'lib/features/profile/presentation/pages/profile_screen.dart',
      'lib/features/profile/presentation/pages/user_profile_screen.dart',
    ]) {
      final src = File(f).readAsStringSync();
      expect(
        src.contains("collection('organizations').get()"),
        isFalse,
        reason: '$f: use findDelegateChainCopies (TAS-536)',
      );
    }
  });
}

import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/penalties/data/datasources/penalty_remote_data_source.dart';
import 'package:delegate_app/features/penalties/data/models/penalty_rule_model.dart';
import 'package:delegate_app/features/penalties/domain/entities/standard_violation.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockStorage extends Mock implements FirebaseStorage {}

/// TAS-930: penalty_rules come back from Firestore in doc-id order
/// ("standard_1", "standard_10", ... "standard_2"); every list sorts them by
/// the official number, custom rules after. Fake data only.
PenaltyRuleModel _rule(String id, {DateTime? at, String? title}) =>
    PenaltyRuleModel(
      id: id,
      title: title ?? 'بند $id',
      defaultFine: 100,
      createdAt: at ?? DateTime(2026, 12, 13, 19, 12),
      updatedAt: at ?? DateTime(2026, 12, 13, 19, 12),
    );

/// Like tashil-dev on 13 Dec: standard_1..28 without 22, all the same
/// createdAt, in Firestore's textual id order.
List<String> _devIds() => [
  for (var i = 1; i <= 28; i++)
    if (i != 22) 'standard_$i',
]..sort();

void main() {
  group('officialRuleNumber', () {
    test('reads N from standard_N only', () {
      expect(officialRuleNumber('standard_5'), 5);
      expect(officialRuleNumber('standard_28'), 28);
      expect(officialRuleNumber('a3Bc9xYz'), isNull);
      expect(officialRuleNumber('standard_x'), isNull);
      expect(officialRuleNumber('std_5'), isNull);
      expect(officialRuleNumber('standard_05'), isNull);
    });
  });

  group('comparePenaltyRules', () {
    test('textual Firestore order becomes numeric', () {
      final ids = _devIds();
      expect(ids.take(3), ['standard_1', 'standard_10', 'standard_11']);
      final sorted = sortPenaltyRules(ids.map(_rule)).map((r) => r.id).toList();
      expect(sorted.take(5), [
        'standard_1',
        'standard_2',
        'standard_3',
        'standard_4',
        'standard_5',
      ]);
      expect(
        sorted.indexOf('standard_2'),
        lessThan(sorted.indexOf('standard_10')),
      );
      // 22 is missing: 21 then 23.
      expect(sorted.indexOf('standard_23'), sorted.indexOf('standard_21') + 1);
    });

    test(
      'custom rules come after official ones even with digits in the id',
      () {
        final sorted = sortPenaltyRules([
          _rule('k3ab9', at: DateTime(2026, 1, 1)),
          _rule('standard_10'),
          _rule('z1', at: DateTime(2025, 1, 1)),
          _rule('standard_2'),
        ]).map((r) => r.id).toList();
        expect(sorted, ['standard_2', 'standard_10', 'z1', 'k3ab9']);
      },
    );

    test('custom rules with the same createdAt sort by title', () {
      final at = DateTime(2026, 5, 5);
      final sorted = sortPenaltyRules([
        _rule('b', at: at, title: 'ي'),
        _rule('a', at: at, title: 'أ'),
      ]).map((r) => r.id).toList();
      expect(sorted, ['a', 'b']);
    });
  });

  group('penaltyRuleDisplayNumbers', () {
    test('official rules show N, custom ones continue after the highest', () {
      final sorted = sortPenaltyRules([
        ..._devIds().map(_rule),
        _rule('k3ab9', at: DateTime(2026, 12, 14)),
      ]);
      final numbers = penaltyRuleDisplayNumbers(sorted);
      expect(numbers['standard_10'], 10); // "خروج صلاحيات"
      expect(numbers['standard_5'], 5);
      expect(numbers['standard_23'], 23);
      expect(numbers['k3ab9'], 29);
    });
  });

  test(
    'getPenaltyRules returns rules seeded with one createdAt in order',
    () async {
      final firestore = FakeFirebaseFirestore();
      final at = Timestamp.fromDate(DateTime(2026, 12, 13, 19, 12));
      for (final id in _devIds()) {
        await firestore.collection('penalty_rules').doc(id).set({
          'title': 'بند $id',
          'defaultFine': 100,
          'category': 'protocolBreach',
          'createdAt': at,
          'updatedAt': at,
        });
      }
      final ds = PenaltyRemoteDataSourceImpl(
        firestore: firestore,
        storage: _MockStorage(),
        currentUid: () => 'seed-fake-sa',
      );
      final ids = (await ds.getPenaltyRules()).map((r) => r.id).toList();
      expect(ids.take(3), ['standard_1', 'standard_2', 'standard_3']);
      expect(ids.last, 'standard_28');
    },
  );

  test('the sheet and the catalog sort with the shared comparator', () {
    // Both pages read FirebaseFirestore.instance directly, so this guards
    // that they keep using sortPenaltyRules (they listed doc-id order).
    for (final path in [
      'lib/features/penalties/presentation/pages/admin_create_penalty_page.dart',
      'lib/features/penalties/presentation/pages/penalty_rules_catalog_page.dart',
      'lib/features/penalties/presentation/pages/penalty_rules_settings_page.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src, contains('sortPenaltyRules('), reason: path);
    }
    final catalog = File(
      'lib/features/penalties/presentation/pages/penalty_rules_catalog_page.dart',
    ).readAsStringSync();
    expect(catalog, contains('penaltyRuleDisplayNumbers('));
  });

  test('the sheet shows N for standard_N (same number as the catalog)', () {
    final v = StandardViolation.fromRule(_rule('standard_10'), 99);
    expect(v.id, 10);
  });

  test(
    'a custom rule in the sheet takes the catalog number, not id digits',
    () {
      final sorted = sortPenaltyRules([
        ..._devIds().map(_rule),
        _rule('a1', at: DateTime(2026, 12, 14)),
      ]);
      final numbers = penaltyRuleDisplayNumbers(sorted);
      final v = StandardViolation.fromRule(_rule('a1'), numbers['a1']!);
      expect(v.id, 29); // was 1, the same number as standard_1
    },
  );
}

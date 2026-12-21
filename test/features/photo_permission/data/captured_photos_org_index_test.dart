import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-1062: a chain admin lists photos with
/// `collectionGroup('captured_photos').where('organizationUID', ==)`.
/// Single-field indexes are off for collection groups, so Firestore answers
/// FAILED_PRECONDITION without a COLLECTION_GROUP override on the field
/// (checked live on tashil-dev). The emulator does not check indexes, so
/// this test does. Company staff (companyUID) and delegates (delegateUID)
/// already have theirs.
void main() {
  test('captured_photos has collection-group single-field indexes for every '
      'tenant filter the app lists by', () {
    final json =
        jsonDecode(File('firestore.indexes.json').readAsStringSync())
            as Map<String, dynamic>;
    final overrides = (json['fieldOverrides'] as List)
        .cast<Map<String, dynamic>>();

    for (final field in ['organizationUID', 'companyUID', 'delegateUID']) {
      final entry = overrides.where(
        (o) =>
            o['collectionGroup'] == 'captured_photos' &&
            o['fieldPath'] == field,
      );
      expect(entry, hasLength(1), reason: 'no override for $field');
      final groupAsc = (entry.single['indexes'] as List)
          .cast<Map<String, dynamic>>()
          .where(
            (i) =>
                i['queryScope'] == 'COLLECTION_GROUP' &&
                i['order'] == 'ASCENDING',
          );
      expect(
        groupAsc,
        isNotEmpty,
        reason:
            'collectionGroup(captured_photos).where($field) would fail '
            'with FAILED_PRECONDITION (TAS-1062)',
      );
    }
  });
}

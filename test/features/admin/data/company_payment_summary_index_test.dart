import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-839: `CompanyPaymentHistoryRepository.paidSummary` runs
/// `aggregate(count(), sum('amountCents'), sum('refundedAmountCents'))` with
/// equality filters on companyUID, status and periodCode. Firestore refuses a
/// `sum()` aggregation unless one composite index holds the filter fields AND
/// the summed fields; the emulator does not check indexes, so this test does.
void main() {
  test('firestore.indexes.json has the index the paid summary sum() needs', () {
    final file = File('firestore.indexes.json');
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final indexes = (json['indexes'] as List).cast<Map<String, dynamic>>();

    const filters = {'companyUID', 'status', 'periodCode'};
    const summed = {'amountCents', 'refundedAmountCents'};

    final match = indexes.where((i) {
      if (i['collectionGroup'] != 'company_payment_history') return false;
      if (i['queryScope'] != 'COLLECTION') return false;
      final fields = (i['fields'] as List)
          .cast<Map<String, dynamic>>()
          .map((f) => f['fieldPath'] as String)
          .toList();
      // Equality filters first (any order), then the summed fields.
      final head = fields.take(filters.length).toSet();
      final tail = fields.skip(filters.length).toSet();
      return head.containsAll(filters) && tail.containsAll(summed);
    });

    expect(
      match,
      isNotEmpty,
      reason:
          'paidSummary would fail with FAILED_PRECONDITION and the '
          'page would show «تعذّر حساب المدفوع» (TAS-839)',
    );
  });
}

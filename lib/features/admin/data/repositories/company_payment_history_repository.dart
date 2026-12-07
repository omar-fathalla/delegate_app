import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/company_payment_entry.dart';

/// One page of the company's payment history.
class CompanyPaymentPage {
  const CompanyPaymentPage(this.entries, this.cursor, {required this.hasMore});

  final List<CompanyPaymentEntry> entries;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
  final bool hasMore;
}

/// TAS-591: reads `company_payment_history` for one company. Every query
/// filters `companyUID` (the rules refuse anything else). The pages are also
/// filtered again in memory; the period summary is an AggregateQuery, so it
/// relies on the query filter and the rules alone (TAS-635).
class CompanyPaymentHistoryRepository {
  CompanyPaymentHistoryRepository({
    FirebaseFirestore? firestore,
    Future<SharedPreferences> Function()? prefs,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _prefs = prefs ?? SharedPreferences.getInstance;

  static const collection = 'company_payment_history';
  static const pageSize = 30;

  final FirebaseFirestore _db;
  final Future<SharedPreferences> Function() _prefs;

  static String _cacheKey(String companyUID) =>
      'company_payment_history_v1_$companyUID';

  /// Entries the page never shows (an attempt left open and reopened).
  static bool visible(CompanyPaymentEntry e) =>
      e.status != CompanyPaymentStatus.replaced;

  List<CompanyPaymentEntry> _scoped(
    String companyUID,
    Iterable<CompanyPaymentEntry> entries,
  ) => entries.where((e) => e.companyUID == companyUID && visible(e)).toList();

  /// The last first page, for an instant first frame (stale-while-revalidate).
  Future<List<CompanyPaymentEntry>> cachedFirstPage(String companyUID) async {
    if (companyUID.isEmpty) return const [];
    try {
      final raw = (await _prefs()).getString(_cacheKey(companyUID));
      if (raw == null) return const [];
      final list = jsonDecode(raw) as List;
      return _scoped(
        companyUID,
        list.whereType<Map>().map(
          (m) => CompanyPaymentEntry.fromMap(
            (m['id'] ?? '').toString(),
            Map<String, dynamic>.from(m),
          ),
        ),
      );
    } catch (_) {
      return const [];
    }
  }

  Future<CompanyPaymentPage> fetchPage(
    String companyUID, {
    DocumentSnapshot<Map<String, dynamic>>? after,
  }) async {
    if (companyUID.isEmpty) {
      return const CompanyPaymentPage([], null, hasMore: false);
    }
    Query<Map<String, dynamic>> q = _db
        .collection(collection)
        .where('companyUID', isEqualTo: companyUID)
        .orderBy('createdAt', descending: true)
        .limit(pageSize);
    if (after != null) q = q.startAfterDocument(after);
    final snap = await q.get();
    final entries = _scoped(
      companyUID,
      snap.docs.map((d) => CompanyPaymentEntry.fromMap(d.id, d.data())),
    );
    if (after == null) await _writeCache(companyUID, entries);
    return CompanyPaymentPage(
      entries,
      snap.docs.isEmpty ? after : snap.docs.last,
      hasMore: snap.docs.length == pageSize,
    );
  }

  /// Paid total for one period, from its own query (not from loaded pages).
  Future<CompanyPaymentSummary> paidSummary(
    String companyUID,
    String periodCode,
  ) async {
    if (companyUID.isEmpty) {
      return CompanyPaymentSummary(
        periodCode: periodCode,
        paidPiastres: 0,
        paidCount: 0,
      );
    }
    // TAS-614: one AggregateQuery instead of loading every record. The
    // companyUID filter is in the query and the rules refuse any other
    // company, so the totals cannot include another company.
    final agg = await _db
        .collection(collection)
        .where('companyUID', isEqualTo: companyUID)
        .where('status', isEqualTo: 'paid')
        .where('periodCode', isEqualTo: periodCode)
        .aggregate(count(), sum('amountCents'), sum('refundedAmountCents'))
        .get();
    final paid = (agg.getSum('amountCents') ?? 0).round();
    final refunded = (agg.getSum('refundedAmountCents') ?? 0).round();
    final total = paid - refunded < 0 ? 0 : paid - refunded;
    final paidCount = agg.count ?? 0;
    return CompanyPaymentSummary(
      periodCode: periodCode,
      paidPiastres: total,
      paidCount: paidCount,
      refundedPiastres: refunded,
    );
  }

  Future<void> _writeCache(
    String companyUID,
    List<CompanyPaymentEntry> entries,
  ) async {
    try {
      final list = [
        for (final e in entries) {'id': e.id, ...e.toCacheMap()},
      ];
      await (await _prefs()).setString(_cacheKey(companyUID), jsonEncode(list));
    } catch (_) {
      // Cache is a convenience; the live data is already on screen.
    }
  }
}

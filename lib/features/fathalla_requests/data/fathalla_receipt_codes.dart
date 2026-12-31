import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/utils/receipt_code.dart';
import 'package:delegate_app/features/admin/domain/subscription_submit_failure.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// The app side of the shared receipt-code registry (TAS-921), the same steps
/// as the website's receipt-codes.service.ts.
class FathallaReceiptCodes {
  FathallaReceiptCodes(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _ref(String code) =>
      _db.collection('used_receipt_codes').doc(code);

  /// The first of [codes] that another request holds, or null. A failed read
  /// throws: a code that was not checked is never «free».
  Future<String?> findTaken(
    Iterable<String> codes, {
    required String requestId,
  }) async {
    for (final code in codes) {
      final snap = await _ref(
        code,
      ).get(const GetOptions(source: Source.server));
      if (snap.exists && !receiptCodeHeldBy(snap.data(), requestId)) {
        return code;
      }
    }
    return null;
  }

  /// Reserves [codes] for [requestId] in one transaction, all or none. A code
  /// this request already holds (an earlier try) stays its own, and so does
  /// one of [delegateUid], the delegate the request is about.
  /// Throws [receiptCodeUsedFailure] or [receiptCheckFailedFailure].
  Future<void> reserve(
    List<String> codes, {
    required String requestId,
    required Map<String, dynamic> owner,
    String delegateUid = '',
  }) async {
    if (codes.isEmpty) return;
    bool taken(Map<String, dynamic>? data) => receiptCodeTakenByOther(
      data,
      requestId: requestId,
      delegateUid: delegateUid,
    );
    try {
      await _db.runTransaction((tx) async {
        final free = <String>[];
        for (final code in codes) {
          final snap = await tx.get(_ref(code));
          if (!snap.exists) {
            free.add(code);
          } else if (taken(snap.data())) {
            throw receiptCodeUsedFailure;
          }
        }
        for (final code in free) {
          tx.set(_ref(code), {
            'receiptCode': code,
            'requestId': requestId,
            ...owner,
            'source': 'app',
            'status': 'reserved',
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      });
    } on SubscriptionSubmitFailure {
      rethrow;
    } catch (e) {
      debugPrint('TAS-1190 receipt code reservation failed: $e');
      // The rules refuse a set on a code another request took meanwhile. A
      // commit that landed but whose answer was lost is ours.
      try {
        var ours = 0;
        for (final code in codes) {
          final snap = await _ref(
            code,
          ).get(const GetOptions(source: Source.server));
          if (!snap.exists) continue;
          if (taken(snap.data())) {
            throw receiptCodeUsedFailure;
          }
          ours++;
        }
        if (ours == codes.length) return;
      } on SubscriptionSubmitFailure {
        rethrow;
      } catch (_) {
        // Falls through: could not check.
      }
      throw receiptCheckFailedFailure;
    }
  }

  /// Gives back what [requestId] still holds as `reserved`. Never throws.
  Future<void> release(List<String> codes, String requestId) async {
    for (final code in codes) {
      try {
        final data = (await _ref(code).get()).data();
        if (receiptCodeHeldBy(data, requestId) &&
            data?['status'] == 'reserved') {
          await _ref(code).delete();
        }
      } catch (e) {
        debugPrint('TAS-1190 receipt code not released: $e');
      }
    }
  }

  /// Gives back every code [requestId] still holds as `reserved`. Never throws.
  Future<void> releaseAll(String requestId) async {
    try {
      final held = await _db
          .collection('used_receipt_codes')
          .where('requestId', isEqualTo: requestId)
          .get();
      await release([for (final d in held.docs) d.id], requestId);
    } catch (e) {
      debugPrint('TAS-1191 receipt codes not released: $e');
    }
  }
}

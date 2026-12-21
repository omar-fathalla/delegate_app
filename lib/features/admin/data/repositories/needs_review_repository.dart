import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';

/// Why a paid request needs the super admin (TAS-984). Classified on the
/// server (functions/src/needs_review_logic.ts), so the card shows only the
/// decisions the server accepts.
enum NeedsReviewReason {
  paymentAfterReversal('payment_after_reversal'),
  reversed('reversed'),
  duplicatePayment('duplicate_payment'),
  rejectedAfterPaid('rejected_after_paid'),
  coverageHeldElsewhere('coverage_held_elsewhere'),
  delegateDeleted('delegate_deleted'),
  latePaymobEvent('late_paymob_event'),
  applyFailed('apply_failed'),
  autoApproveBlocked('auto_approve_blocked'),
  supersededPayment('superseded_payment'),
  unknown('unknown');

  const NeedsReviewReason(this.wire);
  final String wire;

  static NeedsReviewReason parse(Object? v) => NeedsReviewReason.values
      .firstWhere((r) => r.wire == v, orElse: () => NeedsReviewReason.unknown);
}

/// The two decisions. Neither moves money: «تم الاسترداد» records that the
/// money went back outside the system, «تحويل الرصيد» keeps it as a credit
/// for the company.
enum NeedsReviewAction {
  refunded('refunded'),
  credit('credit');

  const NeedsReviewAction(this.wire);
  final String wire;
}

class NeedsReviewItem {
  const NeedsReviewItem({
    required this.requestId,
    required this.reason,
    required this.actions,
    required this.amountPiastres,
    required this.delegateNames,
    required this.delegateCount,
    required this.companyName,
    required this.organizationName,
    required this.paymentMethod,
    required this.detail,
    required this.detailText,
    required this.updatedAt,
  });

  final String requestId;
  final NeedsReviewReason reason;
  final List<NeedsReviewAction> actions;
  final int amountPiastres;
  final List<String> delegateNames;
  final int delegateCount;
  final String companyName;
  final String organizationName;
  final String paymentMethod;
  final String detail;
  final String detailText;
  final DateTime? updatedAt;

  factory NeedsReviewItem.fromMap(Map<Object?, Object?> m) {
    String s(Object? v) => v is String ? v.trim() : '';
    final rawActions = m['actions'] is List ? m['actions'] as List : const [];
    final ms = m['updatedAtMs'];
    return NeedsReviewItem(
      requestId: s(m['requestId']),
      reason: NeedsReviewReason.parse(m['reason']),
      actions: [
        for (final a in NeedsReviewAction.values)
          if (rawActions.contains(a.wire)) a,
      ],
      amountPiastres: m['amountCents'] is num
          ? (m['amountCents'] as num).round()
          : 0,
      delegateNames: m['delegateNames'] is List
          ? [for (final n in m['delegateNames'] as List) s(n)]
          : const [],
      delegateCount: m['delegateCount'] is num
          ? (m['delegateCount'] as num).toInt()
          : 1,
      companyName: s(m['companyName']),
      organizationName: s(m['organizationName']),
      paymentMethod: s(m['paymentMethod']),
      detail: s(m['detail']),
      detailText: s(m['detailText']),
      updatedAt: ms is num
          ? DateTime.fromMillisecondsSinceEpoch(ms.toInt())
          : null,
    );
  }
}

class NeedsReviewException implements Exception {
  const NeedsReviewException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Reads and decides the queue through the super-admin-only callables.
class NeedsReviewRepository {
  NeedsReviewRepository({FirebaseFunctions? functions})
    : _functionsOverride = functions;

  final FirebaseFunctions? _functionsOverride;
  FirebaseFunctions get _functions =>
      _functionsOverride ??
      FirebaseFunctions.instanceFor(region: 'us-central1');

  Future<List<NeedsReviewItem>> list() async {
    try {
      final r = await _functions
          .httpsCallable(CloudCallableNames.listNeedsReviewRequests)
          .call<Object?>();
      final data = r.data is Map ? r.data as Map : const {};
      final items = data['items'] is List ? data['items'] as List : const [];
      return [
        for (final i in items)
          if (i is Map) NeedsReviewItem.fromMap(i),
      ];
    } on FirebaseFunctionsException catch (e) {
      throw NeedsReviewException((e.message ?? '').trim());
    }
  }

  Future<void> resolve({
    required String requestId,
    required NeedsReviewAction action,
    String note = '',
  }) async {
    try {
      await _functions
          .httpsCallable(CloudCallableNames.resolveNeedsReviewRequest)
          .call({
            'requestId': requestId,
            'action': action.wire,
            'note': note.trim(),
          });
    } on FirebaseFunctionsException catch (e) {
      throw NeedsReviewException((e.message ?? '').trim());
    }
  }
}

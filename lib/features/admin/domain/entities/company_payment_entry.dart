import 'package:cloud_firestore/cloud_firestore.dart';

/// TAS-591: one Paymob checkout attempt in the company's payment history
/// (`company_payment_history/{id}`). Owned by the company, not by whoever
/// paid: every supervisor / HR of the company reads the same records.
enum CompanyPaymentStatus {
  pending,
  paid,
  failed,
  expired,
  rejected,
  cancelled,
  replaced,
  superseded,
  underReview,
  refunded,
  voided,
  unknown;

  static CompanyPaymentStatus parse(Object? raw) {
    final s = (raw ?? '').toString();
    if (s == 'under_review') return CompanyPaymentStatus.underReview;
    return CompanyPaymentStatus.values.firstWhere(
      (v) => v.name == s,
      orElse: () => CompanyPaymentStatus.unknown,
    );
  }

  /// Arabic label shown on the card.
  String get label => switch (this) {
    pending => 'بانتظار الدفع',
    paid => 'مدفوع',
    failed => 'فشل الدفع',
    expired => 'انتهت مهلة الدفع',
    rejected => 'اترفض',
    cancelled => 'اتلغى',
    replaced => 'اتفتح دفع أحدث',
    superseded => 'مدفوع مرتين (هيترجع)',
    underReview => 'اتدفع وتحت المراجعة',
    refunded => 'مسترد',
    voided => 'اتلغت العملية',
    unknown => 'غير معروف',
  };

  /// Filter group on the page.
  CompanyPaymentFilter get group => switch (this) {
    paid || underReview => CompanyPaymentFilter.paid,
    refunded || voided || superseded => CompanyPaymentFilter.refunded,
    failed || expired || rejected || cancelled => CompanyPaymentFilter.failed,
    _ => CompanyPaymentFilter.all,
  };
}

enum CompanyPaymentFilter {
  all('الكل'),
  paid('مدفوع'),
  failed('فشل'),
  refunded('مسترد');

  const CompanyPaymentFilter(this.label);
  final String label;
}

/// Arabic text for a server failure reason.
String companyPaymentFailureText(String reason) => switch (reason) {
  '' => '',
  'payment_failed' => 'الكارت اترفض أو الدفع ماكملش.',
  'amount_mismatch' => 'المبلغ المدفوع مختلف عن المطلوب، والدعم الفني هيراجعه.',
  'currency_mismatch' => 'العملة مختلفة عن الجنيه، والدعم الفني هيراجعه.',
  'refunded' => 'المبلغ اترجع.',
  'voided' => 'العملية اتلغت قبل الخصم.',
  _ => 'الدفع ماكملش، والدعم الفني هيراجعه.',
};

class CompanyPaymentEntry {
  const CompanyPaymentEntry({
    required this.id,
    required this.companyUID,
    required this.status,
    required this.amountPiastres,
    required this.periodCode,
    required this.requestType,
    required this.delegateNames,
    required this.delegateCount,
    required this.initiatedByName,
    required this.createdAt,
    this.paidAt,
    this.refundedAt,
    this.transactionId = '',
    this.failureReason = '',
    this.delegatesSuspended = 0,
    this.refundedPiastres = 0,
  });

  final String id;
  final String companyUID;
  final CompanyPaymentStatus status;

  /// Integer piastres (1 EGP = 100), like Paymob's amount_cents.
  final int amountPiastres;
  final String periodCode;
  final String requestType;
  final List<String> delegateNames;
  final int delegateCount;
  final String initiatedByName;
  final DateTime? createdAt;
  final DateTime? paidAt;
  final DateTime? refundedAt;
  final String transactionId;
  final String failureReason;
  final int delegatesSuspended;

  /// Refunded so far (TAS-614): a partial refund keeps the status `paid`.
  final int refundedPiastres;

  /// Refunded in full by several partial refunds while the status stays
  /// paid (TAS-586 counts one refund at a time; see TAS-636). TAS-635.
  bool get fullyRefundedInParts =>
      refundedPiastres > 0 &&
      amountPiastres > 0 &&
      refundedPiastres >= amountPiastres &&
      (status == CompanyPaymentStatus.paid ||
          status == CompanyPaymentStatus.superseded ||
          status == CompanyPaymentStatus.underReview);

  /// Refunded in part (less than was paid). TAS-635.
  bool get partlyRefunded =>
      refundedPiastres > 0 &&
      refundedPiastres < amountPiastres &&
      (status == CompanyPaymentStatus.paid ||
          status == CompanyPaymentStatus.superseded ||
          status == CompanyPaymentStatus.underReview);

  bool get isNewDelegate => requestType == 'new_delegate';

  /// The date the person cares about: when it was paid, else when it started.
  DateTime? get displayDate => paidAt ?? createdAt;

  static DateTime? _date(Object? v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
    if (v is String) return DateTime.tryParse(v);
    return null;
  }

  factory CompanyPaymentEntry.fromMap(String id, Map<String, dynamic> m) {
    final initiated = m['initiatedBy'];
    final names = m['delegateNames'];
    return CompanyPaymentEntry(
      id: id,
      companyUID: (m['companyUID'] ?? '').toString(),
      status: CompanyPaymentStatus.parse(m['status']),
      amountPiastres: (m['amountCents'] is num)
          ? (m['amountCents'] as num).round()
          : 0,
      periodCode: (m['periodCode'] ?? '').toString(),
      requestType: (m['requestType'] ?? '').toString(),
      delegateNames: names is List
          ? names.map((e) => e.toString()).toList()
          : const [],
      delegateCount: (m['delegateCount'] is num)
          ? (m['delegateCount'] as num).toInt()
          : 0,
      initiatedByName: initiated is Map
          ? (initiated['name'] ?? '').toString()
          : '',
      createdAt: _date(m['createdAt']),
      paidAt: _date(m['paidAt']),
      refundedAt: _date(m['refundedAt']),
      transactionId: (m['paymobTransactionId'] ?? '').toString(),
      failureReason: (m['failureReason'] ?? '').toString(),
      delegatesSuspended: (m['delegatesSuspended'] is num)
          ? (m['delegatesSuspended'] as num).toInt()
          : 0,
      refundedPiastres: (m['refundedAmountCents'] is num)
          ? (m['refundedAmountCents'] as num).round()
          : 0,
    );
  }

  /// JSON-safe map for the local cache (dates as epoch ms). No personal
  /// names (delegates, who paid): they only come from a live, rules-checked
  /// read. The cache is also cleared on logout (TAS-591 review).
  Map<String, dynamic> toCacheMap() => {
    'companyUID': companyUID,
    'status': status.name,
    'amountCents': amountPiastres,
    'periodCode': periodCode,
    'requestType': requestType,
    'delegateCount': delegateCount,
    if (createdAt != null) 'createdAt': createdAt!.millisecondsSinceEpoch,
    if (paidAt != null) 'paidAt': paidAt!.millisecondsSinceEpoch,
    if (refundedAt != null) 'refundedAt': refundedAt!.millisecondsSinceEpoch,
    'paymobTransactionId': transactionId,
    'failureReason': failureReason,
    'delegatesSuspended': delegatesSuspended,
    'refundedAmountCents': refundedPiastres,
  };
}

/// Paid total and count for one period (computed from its own query, never
/// from the loaded pages).
class CompanyPaymentSummary {
  const CompanyPaymentSummary({
    required this.periodCode,
    required this.paidPiastres,
    required this.paidCount,
    this.refundedPiastres = 0,
  });

  final String periodCode;

  /// Paid in the period, minus what was refunded from those payments.
  final int paidPiastres;
  final int paidCount;
  final int refundedPiastres;
}

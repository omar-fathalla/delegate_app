import 'package:equatable/equatable.dart';

/// TAS-711: «يخصم من الشركة». A company's balance since its last collection
/// (`company_billing/{companyUID}`, written by the server only).
class CompanyBalance extends Equatable {
  const CompanyBalance({
    required this.companyUID,
    required this.companyName,
    required this.organizationName,
    required this.balancePiastres,
    required this.delegatesCount,
    required this.cycle,
    required this.totalBilledPiastres,
    required this.totalSettledPiastres,
    this.lastBilledAt,
    this.lastSettledAt,
  });

  final String companyUID;
  final String companyName;
  final String organizationName;
  final int balancePiastres;
  final int delegatesCount;

  /// The billing cycle open now (entries of this cycle are unsettled).
  final int cycle;
  final int totalBilledPiastres;
  final int totalSettledPiastres;
  final DateTime? lastBilledAt;
  final DateTime? lastSettledAt;

  bool get hasBalance => balancePiastres > 0;

  factory CompanyBalance.fromMap(String id, Map<String, dynamic> m) {
    final cycle = _int(m['cycle']);
    return CompanyBalance(
      companyUID: _str(m['companyUID']).isEmpty ? id : _str(m['companyUID']),
      companyName: _str(m['companyName']),
      organizationName: _str(m['organizationName']),
      balancePiastres: _int(m['balanceCents']),
      delegatesCount: _int(m['delegatesCount']),
      cycle: cycle >= 1 ? cycle : 1,
      totalBilledPiastres: _int(m['totalBilledCents']),
      totalSettledPiastres: _int(m['totalSettledCents']),
      lastBilledAt: _date(m['lastBilledAt']),
      lastSettledAt: _date(m['lastSettledAt']),
    );
  }

  @override
  List<Object?> get props => [
    companyUID,
    companyName,
    organizationName,
    balancePiastres,
    delegatesCount,
    cycle,
    totalBilledPiastres,
    totalSettledPiastres,
    lastBilledAt,
    lastSettledAt,
  ];
}

/// One approved delegate-period on the company's account.
class CompanyBillingEntry extends Equatable {
  const CompanyBillingEntry({
    required this.id,
    required this.uid,
    required this.fullName,
    required this.amountPiastres,
    required this.month,
    required this.periodCode,
    required this.requestType,
    required this.cycle,
  });

  final String id;
  final String uid;
  final String fullName;
  final int amountPiastres;

  /// "YYYY-MM", Cairo month of the approval.
  final String month;
  final String periodCode;
  final String requestType;
  final int cycle;

  bool get isRenewal => requestType == 'renewal';

  factory CompanyBillingEntry.fromMap(String id, Map<String, dynamic> m) =>
      CompanyBillingEntry(
        id: id,
        uid: _str(m['uid']),
        fullName: _str(m['fullName']),
        amountPiastres: _int(m['amountCents']),
        month: _str(m['month']),
        periodCode: _str(m['periodCode']),
        requestType: _str(m['requestType']),
        cycle: _int(m['cycle']),
      );

  @override
  List<Object?> get props => [
    id,
    uid,
    fullName,
    amountPiastres,
    month,
    periodCode,
    requestType,
    cycle,
  ];
}

/// One month of the unsettled balance (count and amount).
class CompanyBillingMonth extends Equatable {
  const CompanyBillingMonth({
    required this.month,
    required this.delegates,
    required this.amountPiastres,
  });

  final String month;
  final int delegates;
  final int amountPiastres;

  /// Entries grouped by month, newest first.
  static List<CompanyBillingMonth> group(
    Iterable<CompanyBillingEntry> entries,
  ) {
    final count = <String, int>{};
    final sum = <String, int>{};
    for (final e in entries) {
      count[e.month] = (count[e.month] ?? 0) + 1;
      sum[e.month] = (sum[e.month] ?? 0) + e.amountPiastres;
    }
    final months = count.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final m in months)
        CompanyBillingMonth(
          month: m,
          delegates: count[m]!,
          amountPiastres: sum[m]!,
        ),
    ];
  }

  @override
  List<Object?> get props => [month, delegates, amountPiastres];
}

/// One «تم التحصيل» press.
class CompanySettlement extends Equatable {
  const CompanySettlement({
    required this.id,
    required this.amountPiastres,
    required this.delegatesCount,
    required this.settledByName,
    required this.note,
    this.settledAt,
  });

  final String id;
  final int amountPiastres;
  final int delegatesCount;
  final String settledByName;
  final String note;
  final DateTime? settledAt;

  factory CompanySettlement.fromMap(String id, Map<String, dynamic> m) =>
      CompanySettlement(
        id: id,
        amountPiastres: _int(m['amountCents']),
        delegatesCount: _int(m['delegatesCount']),
        settledByName: _str(m['settledByName']),
        note: _str(m['note']),
        settledAt: _date(m['settledAt']),
      );

  @override
  List<Object?> get props => [
    id,
    amountPiastres,
    delegatesCount,
    settledByName,
    note,
    settledAt,
  ];
}

String _str(Object? v) => v is String ? v.trim() : '';

int _int(Object? v) {
  if (v is int) return v;
  if (v is num) return v.truncate();
  return int.tryParse('${v ?? ''}') ?? 0;
}

DateTime? _date(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v);
  try {
    // Firestore Timestamp without importing cloud_firestore here.
    return (v as dynamic).toDate() as DateTime;
  } catch (_) {
    return null;
  }
}

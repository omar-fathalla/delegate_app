import 'package:delegate_app/features/admin/domain/entities/company_billing.dart';

/// TAS-711: CSV files for «مستحقات الشركات» (opened in Excel, so a UTF-8
/// BOM keeps the Arabic readable). Amounts are in pounds with piastres.

/// A text cell that a spreadsheet would read as a formula (=, +, -, @, tab,
/// CR at the start: a delegate or company name is typed by people) gets a
/// leading apostrophe, so Excel shows it as text (review on 43ffb862,
/// point 3). Numbers are written as they are.
String _cell(Object? v) {
  var text = '${v ?? ''}';
  if (v is String && _formulaStart.hasMatch(text)) text = "'$text";
  return '"${text.replaceAll('"', '""')}"';
}

final _formulaStart = RegExp(r'^[=+\-@\t\r]');

String _pounds(int piastres) => (piastres / 100).toStringAsFixed(2);

String _day(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)}';
}

String _csv(List<String> header, Iterable<List<Object?>> rows) {
  final b = StringBuffer('﻿')..writeln(header.map(_cell).join(','));
  for (final r in rows) {
    b.writeln(r.map(_cell).join(','));
  }
  return b.toString();
}

/// One row per company: what it owes now and its history.
String companyBalancesCsv(List<CompanyBalance> balances) => _csv(
  const [
    'م',
    'الشركة',
    'السلسلة',
    'عدد المناديب من آخر تحصيل',
    'المستحق الآن (ج.م)',
    'إجمالي اللي اتسجّل (ج.م)',
    'إجمالي اللي اتحصّل (ج.م)',
    'آخر تحصيل',
  ],
  [
    for (var i = 0; i < balances.length; i++)
      [
        i + 1,
        balances[i].companyName,
        balances[i].organizationName,
        balances[i].delegatesCount,
        _pounds(balances[i].balancePiastres),
        _pounds(balances[i].totalBilledPiastres),
        _pounds(balances[i].totalSettledPiastres),
        _day(balances[i].lastSettledAt),
      ],
  ],
);

/// One row per delegate still owed by [balance]'s company, then a total.
String companyEntriesCsv(
  CompanyBalance balance,
  List<CompanyBillingEntry> entries,
) {
  final total = entries.fold<int>(0, (s, e) => s + e.amountPiastres);
  return _csv(
    const ['م', 'الشهر', 'المندوب', 'النوع', 'الفترة', 'المبلغ (ج.م)'],
    [
      for (var i = 0; i < entries.length; i++)
        [
          i + 1,
          entries[i].month,
          entries[i].fullName,
          entries[i].isRenewal ? 'تجديد' : 'مندوب جديد',
          entries[i].periodCode,
          _pounds(entries[i].amountPiastres),
        ],
      ['', '', 'الإجمالي (${balance.companyName})', '', '', _pounds(total)],
    ],
  );
}

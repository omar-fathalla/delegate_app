import 'dart:io';

import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:delegate_app/features/admin/data/repositories/company_billing_repository.dart';
import 'package:delegate_app/features/admin/domain/company_billing_csv.dart';
import 'package:delegate_app/features/admin/domain/entities/company_billing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

const _arabicMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// "2027-02" -> "فبراير 2027".
String companyBillingMonthTitle(String month) {
  final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(month);
  if (m == null) return month;
  final i = int.parse(m.group(2)!);
  if (i < 1 || i > 12) return month;
  return '${_arabicMonths[i - 1]} ${Bidi.ltr(m.group(1)!)}';
}

/// Writes [csv] to a temporary file and opens the share sheet.
Future<void> _shareCsv(
  BuildContext context, {
  required String fileName,
  required String csv,
  required String text,
}) async {
  try {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(csv);
    // ignore: deprecated_member_use
    await Share.shareXFiles([XFile(file.path)], text: text);
  } catch (e) {
    if (context.mounted) {
      AppSnackBar.showError(context, 'تعذر تصدير الملف: $e');
    }
  }
}

String _date(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return Bidi.ltr('${l.year}/${two(l.month)}/${two(l.day)}');
}

/// TAS-711: «مستحقات الشركات» (super admin). Every company billed through
/// «يخصم من الشركة»: the balance since its last collection, the monthly
/// breakdown, and «تم التحصيل» which zeroes the balance (it never suspends
/// anyone; the six-month suspension is unchanged).
class CompanyBillingPage extends StatefulWidget {
  const CompanyBillingPage({super.key, this.repository});

  static const String title = 'مستحقات الشركات';

  final CompanyBillingRepository? repository;

  @override
  State<CompanyBillingPage> createState() => _CompanyBillingPageState();
}

class _CompanyBillingPageState extends State<CompanyBillingPage> {
  late final CompanyBillingRepository _repo =
      widget.repository ?? CompanyBillingRepository();
  List<CompanyBalance> _balances = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final r = await _repo.loadBalances();
    if (!mounted) return;
    r.fold(
      (f) => setState(() {
        _loading = false;
        _error = f.message;
      }),
      (list) => setState(() {
        _loading = false;
        _balances = list;
      }),
    );
  }

  Future<void> _openCompany(CompanyBalance b) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CompanyBillingDetailPage(balance: b, repository: _repo),
      ),
    );
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final owed = _balances.fold<int>(0, (s, b) => s + b.balancePiastres);
    final owing = _balances.where((b) => b.hasBalance).length;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(CompanyBillingPage.title),
          actions: [
            IconButton(
              key: const Key('company_billing_export_all'),
              tooltip: 'تصدير كملف إكسل (CSV)',
              icon: const Icon(Symbols.download_rounded),
              onPressed: _loading || _balances.isEmpty
                  ? null
                  : () => _shareCsv(
                      context,
                      fileName: 'company_billing.csv',
                      csv: companyBalancesCsv(_balances),
                      text: CompanyBillingPage.title,
                    ),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            key: const Key('company_billing_list'),
            padding: const EdgeInsetsDirectional.all(TashilSpacing.md),
            children: [
              if (_loading)
                const Padding(
                  padding: EdgeInsetsDirectional.all(TashilSpacing.xl),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                EmptyState(
                  icon: Symbols.error_rounded,
                  title: 'تعذر التحميل',
                  message: _error,
                  action: FilledButton.tonal(
                    onPressed: _load,
                    child: const Text('إعادة المحاولة'),
                  ),
                )
              else if (_balances.isEmpty)
                const EmptyState(
                  icon: Symbols.domain_rounded,
                  title: 'مفيش شركات عليها مستحقات',
                  message:
                      'أول ما السوبر أدمن يعتمد طلب «يخصم من الشركة» الشركة هتظهر هنا.',
                )
              else ...[
                SummaryCard(
                  titleMaxLines: 2,
                  key: const Key('company_billing_total'),
                  icon: Symbols.account_balance_wallet_rounded,
                  title: 'الإجمالي المطلوب من الشركات',
                  subtitle: 'شركات عليها مستحقات: ${Bidi.ltr('$owing')}',
                  trailingValue: Money.format(owed),
                  trailingMuted: owed == 0,
                ),
                for (final b in _balances)
                  SummaryCard(
                    titleMaxLines: 2,
                    key: Key('company_billing_${b.companyUID}'),
                    icon: Symbols.domain_rounded,
                    title: b.companyName.isEmpty ? b.companyUID : b.companyName,
                    subtitle: b.organizationName,
                    trailingValue: Money.format(b.balancePiastres),
                    trailingCaption: b.hasBalance ? 'مطلوب' : 'مفيش مستحقات',
                    trailingMuted: !b.hasBalance,
                    facts: [
                      SummaryFact(
                        label: 'مناديب من آخر تحصيل',
                        value: Bidi.ltr('${b.delegatesCount}'),
                      ),
                      if (b.lastSettledAt != null)
                        SummaryFact(
                          label: 'آخر تحصيل',
                          value: _date(b.lastSettledAt),
                        ),
                    ],
                    onTap: () => _openCompany(b),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One company: the monthly breakdown of its unsettled balance, the
/// delegates behind it, past collections, and «تم التحصيل».
class CompanyBillingDetailPage extends StatefulWidget {
  const CompanyBillingDetailPage({
    super.key,
    required this.balance,
    required this.repository,
  });

  final CompanyBalance balance;
  final CompanyBillingRepository repository;

  @override
  State<CompanyBillingDetailPage> createState() =>
      _CompanyBillingDetailPageState();
}

class _CompanyBillingDetailPageState extends State<CompanyBillingDetailPage> {
  List<CompanyBillingEntry> _entries = const [];
  List<CompanySettlement> _settlements = const [];
  bool _loading = true;
  bool _settling = false;
  String? _error;

  CompanyBalance get _b => widget.balance;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final entries = await widget.repository.loadOpenEntries(_b);
    final settlements = await widget.repository.loadSettlements(_b.companyUID);
    if (!mounted) return;
    setState(() {
      _loading = false;
      entries.fold((f) => _error = f.message, (l) => _entries = l);
      settlements.fold((_) {}, (l) => _settlements = l);
    });
  }

  Future<void> _settle() async {
    final ok = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد التحصيل'),
        content: Text(
          'هتسجّل إن ${_b.companyName} دفعت ${Money.format(_b.balancePiastres)} '
          'عن ${Bidi.ltr('${_b.delegatesCount}')} مندوب. الرصيد هيرجع صفر والعدّ يبدأ من جديد. '
          'مفيش أي مندوب هيتوقف.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            key: const Key('company_billing_confirm_settle'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تم التحصيل'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _settling = true);
    final r = await widget.repository.settle(
      companyUID: _b.companyUID,
      expectedBalancePiastres: _b.balancePiastres,
    );
    if (!mounted) return;
    setState(() => _settling = false);
    r.fold((f) => AppSnackBar.showError(context, f.message), (_) {
      AppSnackBar.showSuccess(context, 'اتسجّل التحصيل ورصيد الشركة رجع صفر.');
      Navigator.pop(context, true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final months = CompanyBillingMonth.group(_entries);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: !_settling,
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              _b.companyName.isEmpty
                  ? CompanyBillingPage.title
                  : _b.companyName,
            ),
            actions: [
              IconButton(
                key: const Key('company_billing_export_company'),
                tooltip: 'تصدير كملف إكسل (CSV)',
                icon: const Icon(Symbols.download_rounded),
                onPressed: _loading || _entries.isEmpty
                    ? null
                    : () => _shareCsv(
                        context,
                        fileName: 'company_billing_${_b.companyUID}.csv',
                        csv: companyEntriesCsv(_b, _entries),
                        text: '${CompanyBillingPage.title}: ${_b.companyName}',
                      ),
              ),
            ],
          ),
          bottomNavigationBar: _b.hasBalance
              ? SafeArea(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(TashilSpacing.md),
                    child: FilledButton.icon(
                      key: const Key('company_billing_settle'),
                      onPressed: _settling ? null : _settle,
                      icon: _settling
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Symbols.price_check_rounded),
                      label: Text(
                        'تم التحصيل (${Money.format(_b.balancePiastres)})',
                      ),
                    ),
                  ),
                )
              : null,
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsetsDirectional.all(TashilSpacing.md),
                  children: [
                    SummaryCard(
                      titleMaxLines: 2,
                      icon: Symbols.account_balance_wallet_rounded,
                      title: 'المطلوب من الشركة',
                      subtitle: _b.organizationName,
                      trailingValue: Money.format(_b.balancePiastres),
                      trailingMuted: !_b.hasBalance,
                      facts: [
                        SummaryFact(
                          label: 'مناديب من آخر تحصيل',
                          value: Bidi.ltr('${_b.delegatesCount}'),
                        ),
                        SummaryFact(
                          label: 'اتحصّل لحد دلوقتي',
                          value: Money.format(_b.totalSettledPiastres),
                        ),
                      ],
                    ),
                    if (_error != null)
                      EmptyState(
                        icon: Symbols.error_rounded,
                        title: 'تعذر التحميل',
                        message: _error,
                      ),
                    if (months.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsetsDirectional.symmetric(
                          vertical: TashilSpacing.sm,
                        ),
                        child: Text('حسب الشهر', style: tt.titleSmall),
                      ),
                      for (final m in months)
                        Card.filled(
                          key: Key('company_billing_month_${m.month}'),
                          child: ExpansionTile(
                            title: Text(companyBillingMonthTitle(m.month)),
                            subtitle: Text(
                              '${Bidi.ltr('${m.delegates}')} مندوب',
                              style: tt.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            trailing: Text(
                              Money.format(m.amountPiastres),
                              style: tt.titleSmall,
                            ),
                            children: [
                              for (final e in _entries.where(
                                (e) => e.month == m.month,
                              ))
                                ListTile(
                                  dense: true,
                                  title: Text(e.fullName),
                                  subtitle: Text(
                                    e.isRenewal ? 'تجديد' : 'مندوب جديد',
                                  ),
                                  trailing: Text(
                                    Money.format(e.amountPiastres),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                    if (_settlements.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsetsDirectional.symmetric(
                          vertical: TashilSpacing.sm,
                        ),
                        child: Text('سجل التحصيل', style: tt.titleSmall),
                      ),
                      for (final s in _settlements)
                        ListTile(
                          leading: const Icon(Symbols.price_check_rounded),
                          title: Text(Money.format(s.amountPiastres)),
                          subtitle: Text(
                            [
                              '${Bidi.ltr('${s.delegatesCount}')} مندوب',
                              if (s.settledAt != null) _date(s.settledAt),
                              if (s.settledByName.isNotEmpty) s.settledByName,
                              if (s.note.isNotEmpty) s.note,
                            ].join(' • '),
                          ),
                        ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

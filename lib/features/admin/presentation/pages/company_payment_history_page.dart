import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/sheets.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/data/repositories/company_payment_history_repository.dart';
import 'package:delegate_app/features/admin/domain/entities/company_payment_entry.dart';
import 'package:material_ui/material_ui.dart';

String _date(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return Bidi.ltr('${l.year}/${two(l.month)}/${two(l.day)}');
}

String _periodText(String code) {
  if (code.isEmpty) return '';
  final m = RegExp(r'^(\d{4})_H([12])$').firstMatch(code);
  if (m == null) return code;
  return m.group(2) == '1'
      ? 'النصف الأول ${Bidi.ltr(m.group(1)!)}'
      : 'النصف الثاني ${Bidi.ltr(m.group(1)!)}';
}

/// TAS-591: «سجل المدفوعات». Every Paymob payment of the company, for any
/// supervisor / HR of that company (the records belong to the company, not
/// to whoever paid).
class CompanyPaymentHistoryPage extends StatefulWidget {
  const CompanyPaymentHistoryPage({
    super.key,
    required this.companyUID,
    this.companyName = '',
    this.repository,
    this.showAppBar = true,
    this.now,
  });

  static const String title = 'سجل المدفوعات';

  final String companyUID;
  final String companyName;
  final CompanyPaymentHistoryRepository? repository;
  final bool showAppBar;

  /// Test hook for the current period.
  final DateTime? now;

  @override
  State<CompanyPaymentHistoryPage> createState() =>
      _CompanyPaymentHistoryPageState();
}

class _CompanyPaymentHistoryPageState extends State<CompanyPaymentHistoryPage> {
  late final CompanyPaymentHistoryRepository _repo =
      widget.repository ?? CompanyPaymentHistoryRepository();
  final List<CompanyPaymentEntry> _entries = [];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _failed = false;
  CompanyPaymentFilter _filter = CompanyPaymentFilter.all;
  CompanyPaymentSummary? _summary;
  bool _summaryFailed = false;

  String get _period =>
      SubscriptionCycleHelper.getCycleCode(widget.now ?? DateTime.now());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cached = await _repo.cachedFirstPage(widget.companyUID);
    if (!mounted) return;
    if (cached.isNotEmpty) {
      setState(() {
        _entries
          ..clear()
          ..addAll(cached);
        _loading = false;
      });
    }
    await _refresh();
  }

  Future<void> _refresh() async {
    // TAS-635: the summary is an AggregateQuery (network only). It is loaded
    // on its own, so a failed summary never hides the list.
    final summaryFuture = _repo
        .paidSummary(widget.companyUID, _period)
        .then<CompanyPaymentSummary?>((s) => s)
        .catchError((Object _) => null);
    try {
      final page = await _repo.fetchPage(widget.companyUID);
      if (!mounted) return;
      setState(() {
        _entries
          ..clear()
          ..addAll(page.entries);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = _entries.isEmpty;
      });
    }
    final summary = await summaryFuture;
    if (!mounted) return;
    setState(() {
      _summary = summary;
      _summaryFailed = summary == null;
    });
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _repo.fetchPage(widget.companyUID, after: _cursor);
      if (!mounted) return;
      setState(() {
        _entries.addAll(page.entries);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
    } catch (_) {
      // Keep what is on screen; the button stays for another try.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  List<CompanyPaymentEntry> get _visible => _filter == CompanyPaymentFilter.all
      ? _entries
      : _entries.where((e) => e.status.group == _filter).toList();

  @override
  Widget build(BuildContext context) {
    final body = RefreshIndicator(onRefresh: _refresh, child: _content());
    if (!widget.showAppBar) return body;
    return Scaffold(
      appBar: AppBar(title: const Text(CompanyPaymentHistoryPage.title)),
      body: body,
    );
  }

  Widget _content() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_failed) {
      return ListView(
        children: [
          EmptyState(
            key: const Key('payment_history_error'),
            icon: Icons.cloud_off_rounded,
            title: 'ماقدرناش نحمّل سجل المدفوعات',
            message: 'اتأكد من النت وجرّب تاني.',
            action: FilledButton.tonal(
              onPressed: _refresh,
              child: const Text('حاول تاني'),
            ),
          ),
        ],
      );
    }
    final visible = _visible;
    return ListView(
      padding: const EdgeInsetsDirectional.all(TashilSpacing.page),
      children: [
        _summaryCard(),
        const SizedBox(height: TashilSpacing.md),
        _filters(),
        const SizedBox(height: TashilSpacing.md),
        if (_entries.isEmpty)
          const EmptyState(
            key: Key('payment_history_empty'),
            icon: Icons.receipt_long_rounded,
            title: 'لسه مفيش عمليات دفع للشركة',
            message: 'أي دفع بـ Paymob للتجديد أو لمندوب جديد هيظهر هنا.',
          )
        else if (visible.isEmpty)
          const EmptyState(
            key: Key('payment_history_filter_empty'),
            icon: Icons.filter_alt_off_rounded,
            title: 'مفيش عمليات بالفلتر ده',
          )
        else
          for (final e in visible) _entryCard(e),
        if (_hasMore)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: TashilSpacing.sm),
            child: Center(
              child: OutlinedButton(
                key: const Key('payment_history_more'),
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(_loadingMore ? 'بيحمّل…' : 'تحميل المزيد'),
              ),
            ),
          ),
      ],
    );
  }

  Widget _summaryCard() {
    final s = _summary;
    return SummaryCard(
      key: const Key('payment_history_summary'),
      icon: Icons.account_balance_wallet_rounded,
      title: widget.companyName.isEmpty ? 'مدفوعات الشركة' : widget.companyName,
      subtitle: 'الفترة الحالية: ${_periodText(_period)}',
      // TAS-635: «—» while the summary is not known (still loading or failed).
      trailingValue: s == null ? '—' : Money.format(s.paidPiastres),
      trailingCaption: _summaryFailed ? 'تعذّر حساب المدفوع' : 'المدفوع',
      trailingMuted: s == null || s.paidPiastres == 0,
      facts: [
        SummaryFact(
          label: 'عمليات مدفوعة',
          value: s == null ? '—' : Bidi.ltr('${s.paidCount}'),
        ),
        if ((s?.refundedPiastres ?? 0) > 0)
          SummaryFact(
            label: 'اترجع منها',
            value: Money.format(s!.refundedPiastres),
          ),
        SummaryFact(
          label: 'كل العمليات المحمّلة',
          value: Bidi.ltr('${_entries.length}'),
        ),
      ],
    );
  }

  Widget _filters() {
    return Wrap(
      spacing: TashilSpacing.sm,
      runSpacing: TashilSpacing.xs,
      children: [
        for (final f in CompanyPaymentFilter.values)
          FilterChip(
            key: Key('payment_history_filter_${f.name}'),
            label: Text(f.label),
            selected: _filter == f,
            onSelected: (_) => setState(() => _filter = f),
          ),
      ],
    );
  }

  Widget _statusLabel(CompanyPaymentStatus s) {
    final cs = Theme.of(context).colorScheme;
    final sem = TashilSemanticColors.of(context);
    final (Color c, Color on) = switch (s) {
      CompanyPaymentStatus.paid => (
        sem.successContainer,
        sem.onSuccessContainer,
      ),
      CompanyPaymentStatus.pending || CompanyPaymentStatus.underReview => (
        sem.warningContainer,
        sem.onWarningContainer,
      ),
      CompanyPaymentStatus.failed || CompanyPaymentStatus.superseded => (
        cs.errorContainer,
        cs.onErrorContainer,
      ),
      _ => (cs.surfaceContainerHighest, cs.onSurfaceVariant),
    };
    return SummaryLabel(s.label, container: c, onContainer: on);
  }

  Widget _entryCard(CompanyPaymentEntry e) {
    final what = e.isNewDelegate ? 'مندوب جديد' : 'تجديد اشتراك';
    return SummaryCard(
      key: Key('payment_history_entry_${e.id}'),
      icon: e.isNewDelegate
          ? Icons.person_add_alt_1_rounded
          : Icons.autorenew_rounded,
      title: '$what • ${_periodText(e.periodCode)}',
      subtitle: [
        _date(e.displayDate),
        if (e.initiatedByName.isNotEmpty) 'بدأها: ${e.initiatedByName}',
      ].join(' • '),
      labels: [_statusLabel(e.status)],
      trailingValue: Money.format(e.amountPiastres),
      trailingMuted: e.status != CompanyPaymentStatus.paid,
      facts: [
        SummaryFact(label: 'المناديب', value: Bidi.ltr('${e.delegateCount}')),
        if (e.partlyRefunded)
          SummaryFact(
            label: 'مسترد جزئياً',
            value: Money.format(e.refundedPiastres),
          ),
        if (e.fullyRefundedInParts)
          SummaryFact(
            label: 'اترجع بالكامل',
            value: Money.format(e.refundedPiastres),
          ),
        if (e.delegatesSuspended > 0)
          SummaryFact(
            label: 'اتوقفوا بعد الاسترداد',
            value: Bidi.ltr('${e.delegatesSuspended}'),
          ),
      ],
      onTap: () => _showDetails(e),
    );
  }

  void _showDetails(CompanyPaymentEntry e) {
    showAdaptiveSheet<void>(
      context: context,
      title: 'تفاصيل الدفع',
      builder: (c) {
        final tt = Theme.of(c).textTheme;
        final cs = Theme.of(c).colorScheme;
        Widget row(String label, String value) => ListTile(
          dense: true,
          title: Text(label, style: tt.bodySmall),
          subtitle: Text(value, style: tt.bodyLarge),
        );
        final reason = companyPaymentFailureText(e.failureReason);
        return Flexible(
          child: ListView(
            key: const Key('payment_history_details'),
            shrinkWrap: true,
            children: [
              row('الحالة', e.status.label),
              row('المبلغ', Money.format(e.amountPiastres)),
              row('الفترة', _periodText(e.periodCode)),
              if (e.createdAt != null) row('بدأ يوم', _date(e.createdAt)),
              if (e.paidAt != null) row('اتدفع يوم', _date(e.paidAt)),
              if (e.refundedPiastres > 0)
                row('المبلغ المسترد', Money.format(e.refundedPiastres)),
              if (e.refundedAt != null) row('اترجع يوم', _date(e.refundedAt)),
              if (e.initiatedByName.isNotEmpty) row('بدأها', e.initiatedByName),
              if (e.transactionId.isNotEmpty)
                row('رقم عملية Paymob', Bidi.ltr(e.transactionId)),
              if (reason.isNotEmpty)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.info_outline_rounded, color: cs.error),
                  title: Text(reason, style: tt.bodyMedium),
                ),
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: TashilSpacing.lg,
                  vertical: TashilSpacing.sm,
                ),
                child: Text(
                  'المناديب (${Bidi.ltr('${e.delegateCount}')})',
                  style: tt.titleSmall,
                ),
              ),
              for (final name in e.delegateNames)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.person_outline_rounded),
                  title: Text(name),
                ),
              if (e.delegateCount > e.delegateNames.length)
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: TashilSpacing.lg,
                  ),
                  child: Text(
                    'و${Bidi.ltr('${e.delegateCount - e.delegateNames.length}')} كمان',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

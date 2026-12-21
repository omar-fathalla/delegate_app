import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/features/admin/data/repositories/needs_review_repository.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

/// TAS-984: loads the «محتاج مراجعة» queue once for the tab and its counter.
class NeedsReviewController extends ChangeNotifier {
  NeedsReviewController(this._repo);

  final NeedsReviewRepository _repo;
  List<NeedsReviewItem> items = const [];
  bool loading = false;
  String? error;
  final Set<String> busy = {};

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      items = await _repo.list();
    } catch (e) {
      error = e is NeedsReviewException ? e.message : '';
    }
    loading = false;
    notifyListeners();
  }

  /// Returns null on success, else the server's message ('' when none).
  Future<String?> resolve(NeedsReviewItem item, NeedsReviewAction a) async {
    busy.add(item.requestId);
    notifyListeners();
    String? failure;
    try {
      await _repo.resolve(requestId: item.requestId, action: a);
      items = [
        for (final i in items)
          if (i.requestId != item.requestId) i,
      ];
    } catch (e) {
      failure = e is NeedsReviewException ? e.message : '';
    }
    busy.remove(item.requestId);
    notifyListeners();
    return failure;
  }
}

String needsReviewReasonText(AppLocalizations l, NeedsReviewReason r) =>
    switch (r) {
      NeedsReviewReason.paymentAfterReversal =>
        l.needsReviewReasonAfterReversal,
      NeedsReviewReason.reversed => l.needsReviewReasonReversed,
      NeedsReviewReason.duplicatePayment => l.needsReviewReasonDuplicate,
      NeedsReviewReason.rejectedAfterPaid => l.needsReviewReasonRejected,
      NeedsReviewReason.coverageHeldElsewhere => l.needsReviewReasonCoverage,
      NeedsReviewReason.delegateDeleted => l.needsReviewReasonDelegateDeleted,
      NeedsReviewReason.latePaymobEvent => l.needsReviewReasonLateEvent,
      NeedsReviewReason.applyFailed => l.needsReviewReasonApplyFailed,
      NeedsReviewReason.autoApproveBlocked => l.needsReviewReasonAutoApprove,
      NeedsReviewReason.supersededPayment => l.needsReviewReasonSuperseded,
      NeedsReviewReason.unknown => l.needsReviewReasonUnknown,
    };

String needsReviewMethodText(AppLocalizations l, String method) =>
    switch (method) {
      'paymob' => l.needsReviewMethodPaymob,
      'instapay' || 'instaPay' => l.needsReviewMethodInstaPay,
      'company_deduction' => l.needsReviewMethodCompanyDeduction,
      _ => method,
    };

class NeedsReviewTab extends StatelessWidget {
  const NeedsReviewTab({super.key, required this.controller});

  final NeedsReviewController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (controller.loading && controller.items.isEmpty) {
          return const Center(child: CircularProgressIndicator.adaptive());
        }
        if (controller.error != null && controller.items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(TashilSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    controller.error!.isNotEmpty
                        ? controller.error!
                        : l.needsReviewLoadError,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: TashilSpacing.md),
                  OutlinedButton.icon(
                    onPressed: controller.load,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(l.retry),
                  ),
                ],
              ),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: controller.load,
          child: controller.items.isEmpty
              ? ListView(
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.all(
                        TashilSpacing.xxl,
                      ),
                      child: Text(
                        l.needsReviewEmpty,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsetsDirectional.all(TashilSpacing.page),
                  itemCount: controller.items.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: TashilSpacing.md),
                  itemBuilder: (context, i) => _NeedsReviewCard(
                    item: controller.items[i],
                    busy: controller.busy.contains(
                      controller.items[i].requestId,
                    ),
                    onAction: (a) => _confirm(context, controller.items[i], a),
                  ),
                ),
        );
      },
    );
  }

  Future<void> _confirm(
    BuildContext context,
    NeedsReviewItem item,
    NeedsReviewAction action,
  ) async {
    final l = AppLocalizations.of(context)!;
    final amount = Money.format(item.amountPiastres);
    final credit = action == NeedsReviewAction.credit;
    final ok = await showTashilDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          credit
              ? l.needsReviewConfirmCreditTitle
              : l.needsReviewConfirmRefundTitle,
        ),
        content: Text(
          credit
              ? l.needsReviewConfirmCreditBody(amount, item.companyName)
              : l.needsReviewConfirmRefundBody(amount),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(l.needsReviewCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(credit ? l.needsReviewCredit : l.needsReviewRefunded),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final failure = await controller.resolve(item, action);
    showTashilSnackBarOn(
      messenger,
      failure == null
          ? l.needsReviewDone
          : (failure.isNotEmpty ? failure : l.needsReviewFailed),
    );
  }
}

class _NeedsReviewCard extends StatelessWidget {
  const _NeedsReviewCard({
    required this.item,
    required this.busy,
    required this.onAction,
  });

  final NeedsReviewItem item;
  final bool busy;
  final ValueChanged<NeedsReviewAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final names = item.delegateNames.isEmpty
        ? l.needsReviewDelegates(item.delegateCount)
        : item.delegateNames.join('، ');
    final where = [
      item.companyName,
      item.organizationName,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Card(
      key: ValueKey('needs-review-${item.requestId}'),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(TashilSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    names,
                    style: theme.textTheme.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: TashilSpacing.sm),
                Text(
                  Money.format(item.amountPiastres),
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            if (where.isNotEmpty) ...[
              const SizedBox(height: TashilSpacing.xs),
              Text(
                where,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: TashilSpacing.sm),
            Row(
              children: [
                Icon(
                  Icons.report_outlined,
                  size: TashilSpacing.lg + TashilSpacing.xs,
                  color: scheme.primary,
                ),
                const SizedBox(width: TashilSpacing.xs),
                Expanded(
                  child: Text(
                    needsReviewReasonText(l, item.reason),
                    style: theme.textTheme.labelLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: TashilSpacing.xs),
            Text(
              [
                if (item.paymentMethod.isNotEmpty)
                  needsReviewMethodText(l, item.paymentMethod),
                if (item.updatedAt != null)
                  Bidi.ltr(
                    DateFormat('yyyy/MM/dd HH:mm').format(item.updatedAt!),
                  ),
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: TashilSpacing.md),
            if (item.actions.isEmpty)
              Text(
                l.needsReviewNoAction,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              Wrap(
                spacing: TashilSpacing.sm,
                runSpacing: TashilSpacing.sm,
                alignment: WrapAlignment.end,
                children: [
                  if (item.actions.contains(NeedsReviewAction.credit))
                    OutlinedButton.icon(
                      key: ValueKey('needs-review-credit-${item.requestId}'),
                      onPressed: busy
                          ? null
                          : () => onAction(NeedsReviewAction.credit),
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                      label: Text(l.needsReviewCredit),
                    ),
                  if (item.actions.contains(NeedsReviewAction.refunded))
                    FilledButton.tonalIcon(
                      key: ValueKey('needs-review-refunded-${item.requestId}'),
                      onPressed: busy
                          ? null
                          : () => onAction(NeedsReviewAction.refunded),
                      icon: const Icon(Icons.undo_rounded),
                      label: Text(l.needsReviewRefunded),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

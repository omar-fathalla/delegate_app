import 'dart:async';

import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/admin/presentation/utils/subscription_decision_failure_text.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Payment-method and amount chips used on the subscription requests card.
class SubscriptionRequestPaymentChips extends StatelessWidget {
  const SubscriptionRequestPaymentChips({
    super.key,
    required this.request,
    this.onReceiptTap,
  });

  final DelegateSubscriptionRequest request;
  final void Function(String title, String url)? onReceiptTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final amount = l10n.dsrAmountEgp(
      SubscriptionCycleHelper.formatEgp(request.fee),
    );
    final paymentStatus = request.localizedPaymentStatusLabel(l10n);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        if (request.paymentMethod == SubscriptionPaymentMethod.freePromotion)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Symbols.history_rounded,
                  size: 13,
                  color: colorScheme.onSurfaceVariant,
                  fill: 0,
                ),
                const SizedBox(width: 4),
                Text(
                  l10n.dsrChipFreePromo,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          )
        else if (request.paymentMethod ==
            SubscriptionPaymentMethod.companyDeduction)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colorScheme.secondaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              l10n.dsrChipCompanyDeduction,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSecondaryContainer,
              ),
            ),
          )
        else if (request.paymentMethod ==
            SubscriptionPaymentMethod.instaPay) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF6B21A8).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: const Color(0xFF9333EA).withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/images/instapay_logo.png',
                  width: 14,
                  height: 14,
                  fit: BoxFit.contain,
                ),
                const SizedBox(width: 4),
                Text(
                  l10n.dsrChipInstaPay,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF9333EA),
                  ),
                ),
              ],
            ),
          ),
          if (request.receiptImageDisplay.isNotEmpty)
            IconButton.filled(
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              tooltip: l10n.dsrInstaPayReceiptTooltip,
              icon: const Icon(Icons.receipt_long_rounded, size: 16),
              onPressed: () => onReceiptTap?.call(
                l10n.dsrInstaPayReceiptOf(request.fullName),
                request.receiptImageDisplay,
              ),
            ),
        ] else if (request.paymentMethod ==
            SubscriptionPaymentMethod.paymob) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Symbols.credit_card_rounded,
                  size: 13,
                  color: colorScheme.onPrimaryContainer,
                  fill: 0,
                ),
                const SizedBox(width: 4),
                Text(
                  l10n.dsrChipPaymob,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$amount (${l10n.dsrMonthsCount(request.remainingMonths)}) • $paymentStatus',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ] else if (request.paymentMethod ==
            SubscriptionPaymentMethod.branchReceipt) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              l10n.dsrChipBranchReceipt,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              l10n.dsrReceiptCode(Bidi.ltr(request.receiptCode ?? '-')),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (request.receiptImageDisplay.isNotEmpty)
            IconButton.filled(
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              tooltip: l10n.dsrViewReceiptTooltip,
              icon: const Icon(Icons.receipt_long_rounded, size: 16),
              onPressed: () => onReceiptTap?.call(
                l10n.dsrReceiptOf(Bidi.ltr(request.receiptCode ?? '-')),
                request.receiptImageDisplay,
              ),
            ),
        ],
        if (request.paymentMethod != SubscriptionPaymentMethod.paymob)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$amount (${l10n.dsrMonthsShort(request.remainingMonths)}) • $paymentStatus',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// Status badge on a subscription request card, including Paymob payment states.
class SubscriptionRequestStatusBadge extends StatelessWidget {
  const SubscriptionRequestStatusBadge({
    super.key,
    required this.request,
    this.isDeleteRequest,
  });

  final DelegateSubscriptionRequest request;
  final bool? isDeleteRequest;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final status = request.status;
    final delete = isDeleteRequest ?? request.requestType == 'delete_delegate';
    final Color bg;
    final Color fg;
    final String label;
    final IconData icon;

    if (delete) {
      switch (status) {
        case SubscriptionRequestStatus.pending:
          bg = Colors.red.withValues(alpha: 0.12);
          fg = Colors.red.shade700;
          label = l10n.dsrBadgePendingDelete;
          icon = Icons.delete_sweep_rounded;
        case SubscriptionRequestStatus.approved:
          bg = Colors.grey.withValues(alpha: 0.14);
          fg = Colors.grey.shade700;
          label = l10n.dsrBadgeDeleted;
          icon = Icons.check_circle_rounded;
        case SubscriptionRequestStatus.rejected:
          bg = colorScheme.error.withValues(alpha: 0.12);
          fg = colorScheme.error;
          label = l10n.dsrBadgeRejected;
          icon = Icons.cancel_rounded;
        case SubscriptionRequestStatus.cancelled:
          bg = Colors.grey.withValues(alpha: 0.14);
          fg = Colors.grey.shade700;
          label = l10n.dsrBadgeCancelled;
          icon = Icons.block_rounded;
        case SubscriptionRequestStatus.expired:
          bg = Colors.orange.withValues(alpha: 0.14);
          fg = Colors.orange.shade800;
          label = l10n.dsrBadgeExpired;
          icon = Icons.timer_off_rounded;
      }
    } else if (request.isAwaitingPaymobPayment) {
      bg = colorScheme.tertiaryContainer;
      fg = colorScheme.onTertiaryContainer;
      label = l10n.dsrBadgeAwaitingPaymob;
      icon = Symbols.hourglass_top_rounded;
    } else if (request.paymentMethod == SubscriptionPaymentMethod.paymob &&
        (request.paymentStatus == SubscriptionPaymentStatus.refunded ||
            request.paymentStatus == SubscriptionPaymentStatus.voided)) {
      // TAS-586: the money came back; the request can be paid again (pending)
      // or needs a new renewal (approved).
      bg = colorScheme.errorContainer;
      fg = colorScheme.onErrorContainer;
      label = request.localizedPaymentStatusLabel(l10n);
      icon = Symbols.undo_rounded;
    } else if (request.paymentMethod == SubscriptionPaymentMethod.paymob &&
        request.paymentStatus == SubscriptionPaymentStatus.failed) {
      bg = colorScheme.errorContainer;
      fg = colorScheme.onErrorContainer;
      label = l10n.dsrBadgePaymentFailed;
      icon = Symbols.error_rounded;
    } else if (request.paymentMethod == SubscriptionPaymentMethod.paymob &&
        request.paymentStatus == SubscriptionPaymentStatus.paid &&
        status == SubscriptionRequestStatus.pending) {
      // TAS-586: a paid Paymob new_delegate is approved by the server; one
      // still pending here is one the server left for review, with its reason.
      // The server writes the block reason in Arabic: shown in Arabic only.
      final blocked = arabicServerTextOr(
        l10n,
        request.autoApproveBlockedText,
        '',
      );
      bg = colorScheme.primaryContainer;
      fg = colorScheme.onPrimaryContainer;
      label = blocked.isEmpty
          ? (request.autoApproveBlockedText?.trim().isNotEmpty == true
                ? l10n.dsrBadgePaidNeedsReviewNoReason
                : l10n.dsrBadgePaidAwaitingApproval)
          : l10n.dsrBadgePaidNeedsReview(blocked);
      icon = Symbols.verified_rounded;
    } else {
      switch (status) {
        case SubscriptionRequestStatus.pending:
          bg = colorScheme.primary.withValues(alpha: 0.12);
          fg = colorScheme.primary;
          label = l10n.dsrBadgePending;
          icon = Icons.hourglass_top_rounded;
        case SubscriptionRequestStatus.approved:
          bg = const Color(0xFF16A34A).withValues(alpha: 0.14);
          fg = const Color(0xFF16A34A);
          label = l10n.dsrBadgeApproved;
          icon = Icons.verified_rounded;
        case SubscriptionRequestStatus.rejected:
          bg = colorScheme.error.withValues(alpha: 0.12);
          fg = colorScheme.error;
          label = l10n.dsrBadgeRejected;
          icon = Icons.cancel_rounded;
        case SubscriptionRequestStatus.cancelled:
          bg = Colors.grey.withValues(alpha: 0.14);
          fg = Colors.grey.shade700;
          label = l10n.dsrBadgeCancelled;
          icon = Icons.block_rounded;
        case SubscriptionRequestStatus.expired:
          bg = Colors.orange.withValues(alpha: 0.14);
          fg = Colors.orange.shade800;
          label = l10n.dsrBadgeExpired;
          icon = Icons.timer_off_rounded;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withValues(alpha: 0.25), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg, fill: 0),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Approve/reject row, or the waiting message, for a pending request.
class SubscriptionRequestPendingActions extends StatelessWidget {
  const SubscriptionRequestPendingActions({
    super.key,
    required this.request,
    required this.role,
    this.viewerOrganizationUID = '',
    this.isWide = false,
    this.onApprove,
    this.onReject,
  });

  final DelegateSubscriptionRequest request;
  final UserRole role;

  /// The signed-in staff's chain (users.organizationUID): a chain admin
  /// decides a delete request only when this chain is in
  /// [DelegateSubscriptionRequest.deleteApproverOrgUids].
  final String viewerOrganizationUID;
  final bool isWide;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  bool get _isStaff =>
      role == UserRole.superAdmin || role == UserRole.technicalSupport;

  /// TAS-666: the chain admin approves or rejects delete requests only, and
  /// only when its chain is one of the request's deleteApproverOrgUids (the
  /// base chain too since TAS-858, when the server listed it). A
  /// request the server trigger has not checked yet (no deleteCheck, e.g.
  /// one sent before the trigger was deployed) keeps the buttons: then
  /// approveDelegateDeleteRequest works the chains out from the copies.
  bool get _isDeleteReviewer =>
      role == UserRole.organizationAdmin &&
      request.requestType == 'delete_delegate' &&
      (!request.deleteChecked ||
          (viewerOrganizationUID.trim().isNotEmpty &&
              request.deleteApproverOrgUids.contains(
                viewerOrganizationUID.trim(),
              )));

  bool get _canDecide => _isStaff || _isDeleteReviewer;

  /// Hide approve while a Paymob new-delegate is unpaid, and for renewals
  /// (those are approved by the Paymob webhook — F9). Reject stays available.
  bool get _byCompany => request.isAwaitingCompanyDeductionApproval;

  /// TAS-711: «يخصم من الشركة» (registration or renewal) is approved by
  /// the super admin only; technical support only rejects or waits.
  bool get _showApprove =>
      _isDeleteReviewer ||
      (_byCompany
          ? role == UserRole.superAdmin
          : _isStaff &&
                !request.isAwaitingPaymobPayment &&
                !request.isRenewalRequest &&
                request.docReuploadApprovable);

  bool get _showReject => _canDecide;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final waitingBanner = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: request.isAwaitingPaymobPayment
            ? colorScheme.tertiaryContainer
            : colorScheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: request.isAwaitingPaymobPayment
              ? colorScheme.tertiary.withValues(alpha: 0.4)
              : colorScheme.primary.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          Icon(
            request.isAwaitingPaymobPayment
                ? Symbols.hourglass_top_rounded
                : Icons.hourglass_top_rounded,
            size: 16,
            color: request.isAwaitingPaymobPayment
                ? colorScheme.onTertiaryContainer
                : colorScheme.primary,
            fill: 0,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              request.isAwaitingPaymobPayment
                  ? l10n.dsrWaitPaymob
                  : _byCompany
                  ? l10n.dsrWaitCompanyDeduction
                  : request.isRenewalRequest
                  ? l10n.dsrWaitRenewal
                  : l10n.dsrWaitReview,
              style: TextStyle(
                fontSize: 11.5,
                color: request.isAwaitingPaymobPayment
                    ? colorScheme.onTertiaryContainer
                    : colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (!_canDecide) {
      return waitingBanner;
    }

    final buttons = Row(
      mainAxisAlignment: isWide
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      children: [
        if (_showApprove) ...[
          Flexible(
            fit: isWide ? FlexFit.loose : FlexFit.tight,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: request.requestType == 'delete_delegate'
                    ? Colors.red.shade700
                    : const Color(0xFF16A34A),
                foregroundColor: Colors.white,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(
                  vertical: 9,
                  horizontal: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: onApprove,
              icon: Icon(
                request.requestType == 'delete_delegate'
                    ? Icons.delete_forever_rounded
                    : Icons.verified_rounded,
                size: 17,
              ),
              label: Text(
                request.requestType == 'delete_delegate'
                    ? l10n.dsrApproveDelete
                    : request.isNationalIdUpdateRequest
                    ? l10n.dsrApproveNid
                    : request.isDocReuploadRequest
                    ? l10n.dsrApproveDocs
                    : _byCompany
                    ? l10n.dsrApproveCompanyDeduction
                    : l10n.dsrApproveActivate,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        if (_showReject)
          Flexible(
            fit: isWide ? FlexFit.loose : FlexFit.tight,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: colorScheme.error,
                side: BorderSide(
                  color: colorScheme.error.withValues(alpha: 0.7),
                ),
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(
                  vertical: 9,
                  horizontal: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: onReject,
              icon: const Icon(Icons.cancel_rounded, size: 17),
              label: Text(
                request.requestType == 'delete_delegate'
                    ? l10n.dsrRejectDelete
                    : request.isNationalIdUpdateRequest
                    ? l10n.dsrRejectNid
                    : request.isDocReuploadRequest
                    ? l10n.dsrRejectDocs
                    : l10n.dsrRejectRequest,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ),
      ],
    );

    if (_showApprove) {
      return buttons;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [waitingBanner, const SizedBox(height: 8), buttons],
    );
  }
}

/// Org chip + company chip + status badge. Chips shrink or wrap so the
/// long «بانتظار الدفع الإلكتروني» badge never overflows the card (F11).
class SubscriptionRequestCardHeader extends StatelessWidget {
  const SubscriptionRequestCardHeader({super.key, required this.request});

  final DelegateSubscriptionRequest request;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Do not wrap this in LayoutBuilder: the live list card
        // (SubscriptionRequestListCard) sits inside IntrinsicHeight for the
        // 3.5px status stripe, and LayoutBuilder cannot return intrinsic
        // dimensions (blank list in debug). Wrap already bounds chip width.
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.corporate_fare_rounded,
                      size: 13,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        request.organizationName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  request.companyName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          fit: FlexFit.loose,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: SubscriptionRequestStatusBadge(request: request),
          ),
        ),
      ],
    );
  }
}

/// Compact card used by tests and screenshots: the same chips, badge, and
/// pending actions the live requests page renders.
class SubscriptionRequestPaymentCard extends StatelessWidget {
  const SubscriptionRequestPaymentCard({
    super.key,
    required this.request,
    required this.role,
    this.viewerOrganizationUID = '',
    this.onApprove,
    this.onReject,
  });

  final DelegateSubscriptionRequest request;
  final UserRole role;
  final String viewerOrganizationUID;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SubscriptionRequestCardHeader(request: request),
            const SizedBox(height: 10),
            Text(
              request.fullName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 10),
            SubscriptionRequestPaymentChips(request: request),
            if (request.status == SubscriptionRequestStatus.pending) ...[
              const SizedBox(height: 12),
              SubscriptionRequestPendingActions(
                request: request,
                role: role,
                viewerOrganizationUID: viewerOrganizationUID,
                onApprove: onApprove,
                onReject: onReject,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// TAS-609: "ادفع الآن" on a request card, for the roles that may pay a
/// company's request on the server (createSubscriptionCheckout
/// RENEWAL_ROLES: company admin / supervisor, HR, organization admin), while
/// [DelegateSubscriptionRequest.canStartPaymobPayment]. Disabled with a
/// progress indicator while [onPay] runs (no double tap).
class RequestPayNowButton extends StatefulWidget {
  const RequestPayNowButton({
    super.key,
    required this.request,
    required this.role,
    required this.onPay,
    this.now = DateTime.now,
  });

  final DelegateSubscriptionRequest request;
  final UserRole role;
  final Future<void> Function() onPay;

  /// The clock (tests move it on).
  final DateTime Function() now;

  static const Set<UserRole> payerRoles = {
    UserRole.admin,
    UserRole.hr,
    UserRole.organizationAdmin,
  };

  /// Shown when it can pay now, or (TAS-616) disabled while a checkout
  /// opened less than an hour ago may still be paid.
  static bool visibleFor(
    DelegateSubscriptionRequest request,
    UserRole role, [
    DateTime? now,
  ]) {
    final t = now ?? DateTime.now();
    return payerRoles.contains(role) &&
        (request.canStartPaymobPaymentAt(t) ||
            request.openCheckoutUntil(t) != null);
  }

  @override
  State<RequestPayNowButton> createState() => _RequestPayNowButtonState();
}

class _RequestPayNowButtonState extends State<RequestPayNowButton> {
  bool _busy = false;

  /// TAS-616 (review point 3): rebuilds when the open checkout's wait ends,
  /// so the button opens by itself at the time it shows.
  Timer? _reopen;

  void _scheduleReopen() {
    _reopen?.cancel();
    _reopen = null;
    final now = widget.now();
    final until = widget.request.openCheckoutUntil(now);
    if (until == null) return;
    _reopen = Timer(until.difference(now) + const Duration(seconds: 1), () {
      if (mounted) setState(_scheduleReopen);
    });
  }

  @override
  void initState() {
    super.initState();
    _scheduleReopen();
  }

  @override
  void didUpdateWidget(covariant RequestPayNowButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleReopen();
  }

  @override
  void dispose() {
    _reopen?.cancel();
    super.dispose();
  }

  Future<void> _pay() async {
    setState(() => _busy = true);
    try {
      await widget.onPay();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.now();
    if (!RequestPayNowButton.visibleFor(widget.request, widget.role, now)) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final openUntil = widget.request.openCheckoutUntil(now);
    final button = FilledButton.tonalIcon(
      key: Key('request_pay_${widget.request.id}'),
      onPressed: (_busy || openUntil != null) ? null : _pay,
      icon: _busy
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.payments_rounded, size: 16),
      label: Text(l10n.dsrPayNow),
    );
    if (openUntil == null) return button;
    final hhmm =
        '${openUntil.hour.toString().padLeft(2, '0')}:${openUntil.minute.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        button,
        const SizedBox(height: 4),
        Text(
          l10n.dsrPayWait(Bidi.ltr(hhmm)),
          key: Key('request_pay_wait_${widget.request.id}'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

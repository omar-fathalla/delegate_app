import 'package:delegate_app/features/admin/presentation/pages/company_billing_page.dart';
import 'package:delegate_app/core/widgets/storage_resolved_image.dart';
import 'package:delegate_app/core/storage/storage_media.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/web/hr_system/delegate_subscription_requests_web.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:intl/intl.dart' hide Bidi, TextDirection;
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/presentation/widgets/subscription_request_status_widgets.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/features/admin/domain/services/subscription_payment_gateway.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_profile_edit_repository.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_profile_edit_access.dart';
import 'package:delegate_app/features/admin/presentation/pages/edit_delegate_profile_screen.dart';
import 'package:delegate_app/features/admin/presentation/utils/subscription_decision_failure_text.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'super_admin_subscription_financial_report_screen.dart';

class DelegateSubscriptionRequestsPage extends StatefulWidget {
  final Delegate currentAdmin;

  /// Web only: the tab to open first. Mobile ignores it.
  final SubscriptionRequestsWebTab initialTab;

  const DelegateSubscriptionRequestsPage({
    super.key,
    required this.currentAdmin,
    this.initialTab = SubscriptionRequestsWebTab.delegates,
  });

  @override
  State<DelegateSubscriptionRequestsPage> createState() =>
      _DelegateSubscriptionRequestsPageState();
}

class _DelegateSubscriptionRequestsPageState
    extends State<DelegateSubscriptionRequestsPage> {
  SubscriptionRequestStatus? _statusFilter = SubscriptionRequestStatus.pending;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _searchQuery = '';
  bool _isSearchFocused = false;

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(() {
      if (mounted) {
        setState(() => _isSearchFocused = _searchFocusNode.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (WebRuntimePolicy.isWeb) {
      return DelegateSubscriptionRequestsWeb(
        currentAdmin: widget.currentAdmin,
        onApprove: _handleApprove,
        onReject: _handleReject,
        initialTab: widget.initialTab,
      );
    }
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final repo = sl<DelegateSubscriptionRepository>();

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          widget.currentAdmin.role == UserRole.admin
              ? l10n.dsrTitleAdmin
              : l10n.dsrTitleStaff,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: colorScheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        actions: [
          if (widget.currentAdmin.role == UserRole.superAdmin)
            IconButton(
              icon: const Icon(Icons.analytics_rounded),
              tooltip: l10n.dsrFinancialReportTooltip,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => SuperAdminSubscriptionFinancialReportScreen(
                      adminDelegate: widget.currentAdmin,
                    ),
                  ),
                );
              },
            ),
          // TAS-711: the companies' «يخصم من الشركة» balances.
          if (widget.currentAdmin.role == UserRole.superAdmin)
            IconButton(
              key: const Key('open_company_billing'),
              icon: const Icon(Icons.account_balance_wallet_rounded),
              tooltip: l10n.dsrCompanyBillingTooltip,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CompanyBillingPage()),
              ),
            ),
        ],
      ),
      body: StreamBuilder<List<DelegateSubscriptionRequest>>(
        stream: repo.getSubscriptionRequestsStream(
          statusFilter: null,
          companyUID:
              (widget.currentAdmin.role == UserRole.superAdmin ||
                  widget.currentAdmin.role == UserRole.technicalSupport ||
                  widget.currentAdmin.role == UserRole.organizationAdmin)
              ? null
              : (widget.currentAdmin.companyUID.isNotEmpty
                    ? widget.currentAdmin.companyUID
                    : null),
          organizationUID:
              widget.currentAdmin.role == UserRole.organizationAdmin
              ? (widget.currentAdmin.organizationUID.isNotEmpty
                    ? widget.currentAdmin.organizationUID
                    : null)
              : null,
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            debugPrint('subscription requests stream failed: ${snapshot.error}');
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 48,
                      color: colorScheme.error,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.dsrLoadError,
                      style: TextStyle(
                        color: colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }

          var allRequests = snapshot.data ?? [];

          // TAS-534: doc_reupload requests are reviewed by the super admin
          // and the technical support only.
          if (widget.currentAdmin.role != UserRole.superAdmin &&
              widget.currentAdmin.role != UserRole.technicalSupport) {
            allRequests =
                allRequests.where((r) => !r.isDocReuploadRequest).toList();
          }

          // Dual-layer company isolation
          if (widget.currentAdmin.role == UserRole.admin &&
              widget.currentAdmin.companyUID.isNotEmpty) {
            allRequests = allRequests
                .where((r) => r.companyUID == widget.currentAdmin.companyUID)
                .toList();
          }

          // Real-time status counts
          final pendingCount = allRequests
              .where((r) => r.status == SubscriptionRequestStatus.pending)
              .length;
          final approvedCount = allRequests
              .where((r) => r.status == SubscriptionRequestStatus.approved)
              .length;
          final rejectedCount = allRequests
              .where((r) => r.status == SubscriptionRequestStatus.rejected)
              .length;
          final totalCount = allRequests.length;

          // Filter by status
          var displayedRequests = allRequests;
          if (_statusFilter != null) {
            displayedRequests = displayedRequests
                .where((r) => r.status == _statusFilter)
                .toList();
          }

          // Filter by search query
          if (_searchQuery.isNotEmpty) {
            displayedRequests = displayedRequests.where((r) {
              return r.fullName.toLowerCase().contains(_searchQuery) ||
                  r.companyName.toLowerCase().contains(_searchQuery) ||
                  r.organizationName.toLowerCase().contains(_searchQuery) ||
                  r.phoneNumber.contains(_searchQuery) ||
                  (r.receiptCode ?? '').toLowerCase().contains(_searchQuery);
            }).toList();
          }

          return Column(
            children: [
              // 1. Search Bar & Status Connected Button Group Toolbar
              _buildToolbar(
                context,
                colorScheme,
                pendingCount,
                approvedCount,
                rejectedCount,
                totalCount,
              ),

              Divider(
                height: 1,
                thickness: 0.8,
                color: colorScheme.outlineVariant.withValues(alpha: 0.25),
              ),

              // 2. Request List or Empty State
              Expanded(
                child: displayedRequests.isEmpty
                    ? _buildEmptyState(context, colorScheme)
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        itemCount: displayedRequests.length,
                        itemBuilder: (context, index) {
                          final request = displayedRequests[index];
                          return SubscriptionRequestListCard(
                            request: request,
                            currentAdmin: widget.currentAdmin,
                            onApprove: () => _handleApprove(request),
                            onReject: () => _handleReject(request),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildToolbar(
    BuildContext context,
    ColorScheme colorScheme,
    int pendingCount,
    int approvedCount,
    int rejectedCount,
    int totalCount,
  ) {
    final isWide = MediaQuery.of(context).size.width >= 768;
    final l10n = AppLocalizations.of(context)!;

    final searchWidget = _buildSearchField(colorScheme);
    final countBadge = _buildSummaryCountBadge(colorScheme, totalCount);

    // TAS-601: the kit's connected ButtonGroup (C-06) for the 4 exclusive
    // status filters; counts in the labels, Western digits.
    final statusGroup = ButtonGroup<SubscriptionRequestStatus?>(
      key: const Key('subscription_requests_status_group'),
      variant: ButtonGroupVariant.connected,
      selected: {_statusFilter},
      onSelectionChanged: (val) => setState(() => _statusFilter = val.first),
      items: [
        ButtonGroupItem<SubscriptionRequestStatus?>(
          value: null,
          label: l10n.dsrFilterAll(Bidi.ltr('$totalCount')),
        ),
        ButtonGroupItem<SubscriptionRequestStatus?>(
          value: SubscriptionRequestStatus.pending,
          label: l10n.dsrFilterPending(Bidi.ltr('$pendingCount')),
        ),
        ButtonGroupItem<SubscriptionRequestStatus?>(
          value: SubscriptionRequestStatus.approved,
          label: l10n.dsrFilterApproved(Bidi.ltr('$approvedCount')),
        ),
        ButtonGroupItem<SubscriptionRequestStatus?>(
          value: SubscriptionRequestStatus.rejected,
          label: l10n.dsrFilterRejected(Bidi.ltr('$rejectedCount')),
        ),
      ],
    );

    // Full labels on phones: the group scrolls sideways instead of
    // squeezing «قيد الانتظار» into a quarter of the width.
    final statusButtonGroup = isWide
        ? statusGroup
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: statusGroup,
          );

    if (isWide) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        child: Row(
          children: [
            Expanded(child: searchWidget),
            const SizedBox(width: 12),
            statusButtonGroup,
            const SizedBox(width: 8),
            countBadge,
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: searchWidget),
              const SizedBox(width: 8),
              countBadge,
            ],
          ),
          const SizedBox(height: 10),
          statusButtonGroup,
        ],
      ),
    );
  }

  Widget _buildSearchField(ColorScheme colorScheme) {
    return AnimatedContainer(
      duration: AppMotionDurations.short3,
      curve: AppMotionCurves.standard,
      height: 44,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _isSearchFocused
              ? colorScheme.primary
              : colorScheme.outlineVariant.withValues(alpha: 0.35),
          width: _isSearchFocused ? 1.5 : 1.0,
        ),
      ),
      child: TextField(
        controller: _searchController,
        focusNode: _searchFocusNode,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w500,
          color: colorScheme.onSurface,
        ),
        decoration: InputDecoration(
          hintText: AppLocalizations.of(context)!.dsrSearchHint,
          hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: _isSearchFocused
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          ),
          suffixIcon: AnimatedSwitcher(
            duration: AppMotionDurations.short3,
            switchInCurve: AppMotionCurves.standardDecelerate,
            switchOutCurve: AppMotionCurves.standardAccelerate,
            child: _searchQuery.isNotEmpty
                ? IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    key: const ValueKey('clear_search_btn'),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : const SizedBox.shrink(key: ValueKey('empty_search_suffix')),
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
        ),
        onChanged: (val) =>
            setState(() => _searchQuery = val.trim().toLowerCase()),
      ),
    );
  }

  Widget _buildSummaryCountBadge(ColorScheme colorScheme, int totalCount) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.how_to_reg_rounded, size: 16, color: colorScheme.primary),
          const SizedBox(width: 6),
          Text(
            AppLocalizations.of(context)!.dsrTotal('$totalCount'),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, ColorScheme colorScheme) {
    final l10n = AppLocalizations.of(context)!;
    IconData icon;
    String title;
    String subtitle;

    if (_searchQuery.isNotEmpty) {
      icon = Icons.search_off_rounded;
      title = l10n.dsrEmptySearchTitle;
      subtitle = l10n.dsrEmptySearchSubtitle;
    } else if (_statusFilter == SubscriptionRequestStatus.pending) {
      icon = Icons.assignment_turned_in_rounded;
      title = l10n.dsrEmptyPendingTitle;
      subtitle = l10n.dsrEmptyPendingSubtitle;
    } else if (_statusFilter == SubscriptionRequestStatus.approved) {
      icon = Icons.verified_user_outlined;
      title = l10n.dsrEmptyApprovedTitle;
      subtitle = l10n.dsrEmptyApprovedSubtitle;
    } else if (_statusFilter == SubscriptionRequestStatus.rejected) {
      icon = Icons.cancel_outlined;
      title = l10n.dsrEmptyRejectedTitle;
      subtitle = l10n.dsrEmptyRejectedSubtitle;
    } else {
      icon = Icons.inbox_rounded;
      title = l10n.dsrEmptyAllTitle;
      subtitle = l10n.dsrEmptyAllSubtitle;
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                shape: BoxShape.circle,
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              child: Icon(icon, size: 38, color: colorScheme.primary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (_searchQuery.isNotEmpty || _statusFilter != null) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  side: BorderSide(color: colorScheme.outlineVariant),
                ),
                onPressed: () {
                  setState(() {
                    _searchController.clear();
                    _searchQuery = '';
                    _statusFilter = null;
                  });
                },
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(
                  l10n.dsrShowAll,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showDecisionFailure(String message, Future<void> Function() retry) {
    if (!mounted) return;
    if (!WebRuntimePolicy.isWeb) {
      AppSnackBar.showError(context, message);
      return;
    }
    showSubscriptionDecisionFailure(context, message, () {
      retry();
    });
  }

  /// TAS-838: a review callable's own error ([DelegateProfileEditIssue.failed])
  /// or a server text, in the app language.
  String _reviewFailureText(DelegateProfileEditException e) {
    final l10n = AppLocalizations.of(context)!;
    if (e.issue != null) return l10n.dsrReviewFailed;
    return arabicServerTextOr(l10n, e.message, l10n.dsrReviewFailed);
  }

  Future<bool?> _handleNationalIdReview(
    DelegateSubscriptionRequest request, {
    required bool approve,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final reasonController = TextEditingController();
    final confirm = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          approve ? l10n.dsrApproveNid : l10n.dsrRejectNid,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              approve
                  ? l10n.dsrNidApproveBody(
                      request.fullName,
                      Bidi.ltr(request.nationalId),
                      Bidi.ltr(request.proposedNationalId),
                    )
                  : l10n.dsrNidRejectBody(
                      request.fullName,
                      Bidi.ltr(request.proposedNationalId),
                    ),
            ),
            if (!approve) ...[
              const SizedBox(height: 10),
              TextField(
                controller: reasonController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: l10n.dsrRejectReasonHint,
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.dsrCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: approve
                  ? TashilSemanticColors.of(context).success
                  : Theme.of(context).colorScheme.error,
            ),
            onPressed: () {
              if (!approve && reasonController.text.trim().isEmpty) {
                AppSnackBar.showError(ctx, l10n.dsrRejectReasonRequired);
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: Text(approve ? l10n.dsrApproveChange : l10n.dsrConfirmReject),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return null;
    final reason = reasonController.text.trim();
    return _submitNationalIdReview(request, approve: approve, reason: reason);
  }

  /// TAS-534: review the documents a supervisor replaced (all at once).
  Future<bool?> _handleDocReuploadReview(
    DelegateSubscriptionRequest request, {
    required bool approve,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final docs = request.localizedDocReuploadLabel(l10n);
    final reasonController = TextEditingController();
    final confirm = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(approve ? l10n.dsrApproveDocs : l10n.dsrRejectDocs),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              approve
                  ? l10n.dsrDocsApproveBody(docs, request.fullName)
                  : l10n.dsrDocsRejectBody(docs, request.fullName),
            ),
            if (!approve) ...[
              const SizedBox(height: TashilSpacing.sm),
              TextField(
                controller: reasonController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: l10n.dsrRejectReasonLabel,
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.dsrCancel),
          ),
          TextButton(
            onPressed: () {
              if (!approve && reasonController.text.trim().isEmpty) {
                AppSnackBar.showError(ctx, l10n.dsrRejectReasonRequired);
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: Text(approve ? l10n.dsrApproveDocs : l10n.dsrRejectDocs),
          ),
        ],
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirm != true || !mounted) return null;
    return _submitDocReuploadReview(request, approve: approve, reason: reason);
  }

  Future<bool> _submitDocReuploadReview(
    DelegateSubscriptionRequest request, {
    required bool approve,
    required String reason,
  }) async {
    try {
      await DelegateProfileEditRepository().reviewDocReuploadRequest(
        requestId: request.id,
        approve: approve,
        rejectionReason: approve ? null : reason,
        lastUploadAt: request.lastUploadAt,
      );
      if (!mounted) return false;
      final l10n = AppLocalizations.of(context)!;
      AppSnackBar.showSuccess(
        context,
        approve ? l10n.dsrDocsApproved : l10n.dsrDocsRejected,
      );
      return true;
    } on DelegateProfileEditException catch (e) {
      if (!mounted) return false;
      _showDecisionFailure(
        _reviewFailureText(e),
        () => _submitDocReuploadReview(request, approve: approve, reason: reason),
      );
      return false;
    } catch (_) {
      if (!mounted) return false;
      _showDecisionFailure(
        AppLocalizations.of(context)!.dsrReviewFailed,
        () => _submitDocReuploadReview(request, approve: approve, reason: reason),
      );
      return false;
    }
  }

  Future<bool> _submitNationalIdReview(
    DelegateSubscriptionRequest request, {
    required bool approve,
    required String reason,
  }) async {
    try {
      await DelegateProfileEditRepository().reviewNationalIdUpdate(
        requestId: request.id,
        approve: approve,
        rejectionReason: approve ? null : reason,
      );
      if (!mounted) return false;
      final l10n = AppLocalizations.of(context)!;
      AppSnackBar.showSuccess(
        context,
        approve ? l10n.dsrNidApproved : l10n.dsrNidRejected,
      );
      return true;
    } on DelegateProfileEditException catch (e) {
      if (!mounted) return false;
      _showDecisionFailure(
        _reviewFailureText(e),
        () =>
            _submitNationalIdReview(request, approve: approve, reason: reason),
      );
      return false;
    } catch (_) {
      if (!mounted) return false;
      _showDecisionFailure(
        AppLocalizations.of(context)!.dsrReviewFailed,
        () =>
            _submitNationalIdReview(request, approve: approve, reason: reason),
      );
      return false;
    }
  }

  Future<bool?> _handleApprove(DelegateSubscriptionRequest request) async {
    if (request.isNationalIdUpdateRequest) {
      return _handleNationalIdReview(request, approve: true);
    }
    if (request.isDocReuploadRequest) {
      return _handleDocReuploadReview(request, approve: true);
    }
    final isDelete = request.requestType == 'delete_delegate';
    final l10n = AppLocalizations.of(context)!;
    final amount = l10n.dsrAmountEgp(
      SubscriptionCycleHelper.formatEgp(request.fee),
    );
    final paymentLine =
        '${l10n.dsrPaymentMethodLine(request.paymentMethod.localizedName(l10n))}'
        '${request.receiptCode != null ? l10n.dsrReceiptCodeSuffix(Bidi.ltr(request.receiptCode!)) : ''}';
    final deleteReason = request.rejectionReason;

    final confirm = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(
              isDelete
                  ? Icons.delete_forever_rounded
                  : Icons.check_circle_rounded,
              color: isDelete
                  ? Theme.of(context).colorScheme.error
                  : TashilSemanticColors.of(context).success,
            ),
            const SizedBox(width: 8),
            Text(
              isDelete ? l10n.dsrDeleteConfirmTitle : l10n.dsrApproveConfirmTitle,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          isDelete
              ? l10n.dsrDeleteConfirmBody(
                      request.fullName,
                      request.supervisorName,
                    ) +
                    (deleteReason?.isNotEmpty == true
                        ? l10n.dsrDeleteReason(deleteReason!)
                        : '')
              : request.isAwaitingCompanyDeductionApproval
              ? l10n.dsrCompanyDeductionConfirmBody(
                  request.isRenewalRequest
                      ? l10n.dsrSubjectRenewal(request.fullName)
                      : l10n.dsrSubjectDelegate(request.fullName),
                  request.companyName,
                  amount,
                  request.subscriptionCycle,
                )
              : request.requestType == 'add_organization'
              ? l10n.dsrAddOrgConfirmBody(
                      request.fullName,
                      request.organizationName,
                    ) +
                    paymentLine
              : l10n.dsrApproveConfirmBody(
                      request.fullName,
                      amount,
                      l10n.dsrMonthsCount(request.remainingMonths),
                      request.localizedPaymentStatusLabel(l10n),
                      request.subscriptionCycle,
                    ) +
                    paymentLine,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.dsrCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: isDelete
                  ? Theme.of(context).colorScheme.error
                  : TashilSemanticColors.of(context).success,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              isDelete
                  ? l10n.dsrConfirmDelete
                  : request.isAwaitingCompanyDeductionApproval
                  ? l10n.dsrApproveCompanyDeduction
                  : l10n.dsrApproveActivate,
            ),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return null;
    return _submitApprove(request, isDelete: isDelete);
  }

  Future<bool> _submitApprove(
    DelegateSubscriptionRequest request, {
    required bool isDelete,
  }) async {
    final repo = sl<DelegateSubscriptionRepository>();
    final result = await repo.approveSubscriptionRequest(
      request: request,
      reviewerUid: widget.currentAdmin.uid,
      reviewerName: widget.currentAdmin.fullName,
      reviewerRole: widget.currentAdmin.role.name,
    );

    if (!mounted) return false;
    final l10n = AppLocalizations.of(context)!;

    final failure = result.fold((f) => f, (_) => null);
    if (failure is ApprovalFollowUpFailure) {
      await _retryApprovalFollowUps(failure);
      return true;
    }
    return result.fold(
      (failure) {
        _showDecisionFailure(
          subscriptionDecisionFailureText(
            l10n,
            failure,
            fallback: isDelete ? l10n.dsrFailDelete : l10n.dsrFailApprove,
          ),
          () => _submitApprove(request, isDelete: isDelete),
        );
        return false;
      },
      (_) {
        AppSnackBar.showSuccess(
          context,
          isDelete
              ? (WebRuntimePolicy.isWeb
                    ? subscriptionDecisionSuccessMessage(request, deleted: true)
                    : l10n.dsrDeletedSuccess(request.fullName))
              : (WebRuntimePolicy.isWeb
                    ? subscriptionDecisionSuccessMessage(
                        request,
                        deleted: false,
                      )
                    : l10n.dsrApprovedSuccess(request.fullName)),
        );
        return true;
      },
    );
  }

  /// The approval committed but the delegate's account record did not; keep
  /// offering a retry of the follow-up writes until they succeed or the
  /// reviewer closes the dialog.
  Future<void> _retryApprovalFollowUps(ApprovalFollowUpFailure failure) async {
    final l10n = AppLocalizations.of(context)!;
    var message = subscriptionDecisionFailureText(
      l10n,
      failure,
      fallback: l10n.dsrFailFollowUpRetry,
    );
    while (mounted) {
      final retry = await showTashilDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.dsrFollowUpTitle),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.dsrClose),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.dsrRetry),
            ),
          ],
        ),
      );
      if (retry != true || !mounted) return;
      final r = await failure.retry();
      if (!mounted) return;
      final f = r.fold((f) => f, (_) => null);
      if (f == null) {
        AppSnackBar.showSuccess(context, l10n.dsrFollowUpDone);
        return;
      }
      message = subscriptionDecisionFailureText(
        l10n,
        f,
        fallback: l10n.dsrFailFollowUpRetry,
      );
    }
  }

  Future<bool?> _handleReject(DelegateSubscriptionRequest request) async {
    if (request.isNationalIdUpdateRequest) {
      return _handleNationalIdReview(request, approve: false);
    }
    if (request.isDocReuploadRequest) {
      return _handleDocReuploadReview(request, approve: false);
    }
    final isDelete = request.requestType == 'delete_delegate';
    final l10n = AppLocalizations.of(context)!;
    final reasonController = TextEditingController();
    final confirm = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(
              Icons.cancel_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: 8),
            Text(
              isDelete ? l10n.dsrRejectDeleteTitle : l10n.dsrRejectRequestTitle,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isDelete
                  ? l10n.dsrRejectDeleteBody(request.fullName)
                  : l10n.dsrRejectRequestBody(request.fullName),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: l10n.dsrRejectReasonHint,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.dsrCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () {
              if (reasonController.text.trim().isEmpty) {
                AppSnackBar.showError(ctx, l10n.dsrRejectReasonRequired);
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: Text(l10n.dsrConfirmReject),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return null;
    final reason = reasonController.text.trim();
    return _submitReject(request, reason: reason, isDelete: isDelete);
  }

  Future<bool> _submitReject(
    DelegateSubscriptionRequest request, {
    required String reason,
    required bool isDelete,
  }) async {
    final repo = sl<DelegateSubscriptionRepository>();
    final result = await repo.rejectSubscriptionRequest(
      request: request,
      reason: reason,
      reviewerUid: widget.currentAdmin.uid,
      reviewerName: widget.currentAdmin.fullName,
    );

    if (!mounted) return false;
    final l10n = AppLocalizations.of(context)!;

    return result.fold(
      (failure) {
        _showDecisionFailure(
          subscriptionDecisionFailureText(
            l10n,
            failure,
            fallback: isDelete ? l10n.dsrFailDeleteReject : l10n.dsrFailReject,
          ),
          () => _submitReject(request, reason: reason, isDelete: isDelete),
        );
        return false;
      },
      (_) {
        AppSnackBar.showSuccess(
          context,
          isDelete
              ? l10n.dsrDeleteRejectedSuccess(request.fullName)
              : l10n.dsrRejectedSuccess,
        );
        return true;
      },
    );
  }
}

/// Live request card on this page, including the IntrinsicHeight + 3.5px
/// status stripe. Tests must pump this widget (not only
/// [SubscriptionRequestPaymentCard]) so LayoutBuilder/intrinsic bugs surface.
class SubscriptionRequestListCard extends StatelessWidget {
  final DelegateSubscriptionRequest request;
  final Delegate currentAdmin;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const SubscriptionRequestListCard({
    required this.request,
    required this.currentAdmin,
    required this.onApprove,
    required this.onReject,
  });

  /// TAS-331: a stored Storage path opens through the Storage rules.
  void _showImageDialog(BuildContext context, String title, String stored) {
    StorageMediaResolver.instance.tryResolve(stored).then((url) {
      if (!context.mounted) return;
      _showResolvedImageDialog(context, title, url ?? stored);
    });
  }

  void _showResolvedImageDialog(
    BuildContext context,
    String title,
    String imageUrl,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: colorScheme.surfaceTint,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                border: Border(
                  bottom: BorderSide(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    tooltip: l10n.dsrClose,
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: InteractiveViewer(
                  child: CachedNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.contain,
                    placeholder: (context, url) => SizedBox(
                      height: 200,
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                    errorWidget: (context, url, error) => SizedBox(
                      height: 140,
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.broken_image_outlined,
                              size: 44,
                              color: colorScheme.error,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              l10n.dsrImageLoadFailed,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isWide = MediaQuery.sizeOf(context).width >= 768;
    final l10n = AppLocalizations.of(context)!;
    // TAS-838: AM/PM in English, ص/م in Arabic; Western digits in both.
    final dateStr = Bidi.ltr(
      (DateFormat('yyyy/MM/dd • hh:mm a', l10n.localeName)
            ..useNativeDigits = false)
          .format(request.createdAt),
    );
    final reviewedBy =
        request.reviewedBy != null ? ' (${request.reviewedBy})' : '';

    final Color statusColor;
    if (request.requestType == 'delete_delegate') {
      switch (request.status) {
        case SubscriptionRequestStatus.pending:
          statusColor = Theme.of(context).colorScheme.error;
          break;
        case SubscriptionRequestStatus.approved:
          statusColor = Theme.of(context).colorScheme.onSurfaceVariant;
          break;
        case SubscriptionRequestStatus.rejected:
          statusColor = colorScheme.error;
          break;
        case SubscriptionRequestStatus.cancelled:
          statusColor = Theme.of(context).colorScheme.onSurfaceVariant;
          break;
        case SubscriptionRequestStatus.expired:
          statusColor = TashilSemanticColors.of(context).warning;
          break;
      }
    } else {
      switch (request.status) {
        case SubscriptionRequestStatus.pending:
          statusColor = colorScheme.primary;
          break;
        case SubscriptionRequestStatus.approved:
          statusColor = TashilSemanticColors.of(context).success;
          break;
        case SubscriptionRequestStatus.rejected:
          statusColor = colorScheme.error;
          break;
        case SubscriptionRequestStatus.cancelled:
          statusColor = Theme.of(context).colorScheme.onSurfaceVariant;
          break;
        case SubscriptionRequestStatus.expired:
          statusColor = TashilSemanticColors.of(context).warning;
          break;
      }
    }

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 3.5px start border stripe for status indication (Single-Seed Standard)
            Container(width: 3.5, color: statusColor),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (request.requestType == 'delete_delegate') ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_forever_rounded,
                              size: 16,
                              color: Theme.of(context).colorScheme.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                l10n.dsrDeleteBanner,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onErrorContainer,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (request.isRenewalRequest) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.tertiaryContainer.withValues(
                            alpha: 0.35,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: colorScheme.tertiary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.autorenew_rounded,
                              size: 16,
                              color: colorScheme.tertiary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                request.localizedRenewalHeadline(l10n),
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.onSurface,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (request.isDocReuploadRequest) ...[
                      Padding(
                        padding: const EdgeInsetsDirectional.only(bottom: TashilSpacing.sm),
                        child: Row(
                          children: [
                            Icon(Icons.assignment_returned_outlined, size: 16, color: colorScheme.primary),
                            const SizedBox(width: TashilSpacing.sm),
                            Expanded(
                              child: Text(
                                l10n.dsrDocReuploadBanner(
                                  request.localizedDocReuploadLabel(l10n),
                                ),
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (request.isNationalIdUpdateRequest) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.secondaryContainer.withValues(
                            alpha: 0.45,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: colorScheme.secondary.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.badge_outlined,
                              size: 16,
                              color: colorScheme.secondary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                l10n.dsrNidBanner(
                                  Bidi.ltr(request.nationalId),
                                  Bidi.ltr(request.proposedNationalId),
                                ),
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.onSurface,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (request.requestType == 'add_organization') ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer.withValues(
                            alpha: 0.35,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: colorScheme.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        width: double.infinity,
                        child: Row(
                          children: [
                            Icon(
                              Icons.add_business_rounded,
                              size: 15,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                l10n.dsrAddOrgBanner(
                                  request.currentOrganizationName?.isNotEmpty ==
                                          true
                                      ? request.currentOrganizationName!
                                      : l10n.dsrCurrentOrg,
                                  request.organizationName,
                                ),
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.primary,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Row 1: Org + company chips + status badge (shrinks/wraps, F11).
                    SubscriptionRequestCardHeader(request: request),
                    const SizedBox(height: 10),

                    // Row 2: Avatar + Delegate info
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => _showImageDialog(
                            context,
                            l10n.dsrProfilePhotoOf(request.fullName),
                            request.profileImageDisplay,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: StorageResolvedImage.wrap(
                              pathOrUrl: request.profileImageDisplay,
                              builder: (context, resolvedUrl) =>
                                  CachedNetworkImage(
                                    imageUrl: resolvedUrl,
                                    width: 50,
                                    height: 50,
                                    fit: BoxFit.cover,
                                    placeholder: (context, url) => Container(
                                      width: 50,
                                      height: 50,
                                      color:
                                          colorScheme.surfaceContainerHighest,
                                      child: Icon(
                                        Icons.person_rounded,
                                        color: colorScheme.outlineVariant,
                                      ),
                                    ),
                                    errorWidget: (context, url, error) =>
                                        Container(
                                          width: 50,
                                          height: 50,
                                          color: colorScheme
                                              .surfaceContainerHighest,
                                          child: Icon(
                                            Icons.person_rounded,
                                            color: colorScheme.outlineVariant,
                                          ),
                                        ),
                                  ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                request.fullName,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Icon(
                                    Icons.phone_rounded,
                                    size: 12,
                                    color: colorScheme.outline,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    request.phoneNumber,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: colorScheme.outline),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(
                                    Icons.badge_rounded,
                                    size: 12,
                                    color: colorScheme.outline,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    request.nationalId,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: colorScheme.outline),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${request.supervisorName} • $dateStr',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: colorScheme.outline),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16),

                    // Row 3: Payment & Cycle info + Document Icon Buttons or Deletion Details
                    if (request.requestType == 'delete_delegate')
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.errorContainer,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    size: 16,
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      request.rejectionReason != null &&
                                              request.rejectionReason!
                                                  .trim()
                                                  .isNotEmpty
                                          ? l10n.dsrDeleteReason(
                                              request.rejectionReason!,
                                            )
                                          : l10n.dsrDeleteNoReason,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onErrorContainer,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (request.nationalIdFrontDisplay.isNotEmpty ||
                              request.nationalIdBackDisplay.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (request.nationalIdFrontDisplay.isNotEmpty)
                                  IconButton.outlined(
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    padding: EdgeInsets.zero,
                                    tooltip: l10n.dsrIdFront,
                                    icon: const Icon(
                                      Icons.badge_outlined,
                                      size: 16,
                                    ),
                                    onPressed: () => _showImageDialog(
                                      context,
                                      l10n.dsrIdFrontOf(request.fullName),
                                      request.nationalIdFrontDisplay,
                                    ),
                                  ),
                                if (request
                                    .nationalIdBackDisplay
                                    .isNotEmpty) ...[
                                  const SizedBox(width: 4),
                                  IconButton.outlined(
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    padding: EdgeInsets.zero,
                                    tooltip: l10n.dsrIdBack,
                                    icon: const Icon(
                                      Icons.flip_rounded,
                                      size: 16,
                                    ),
                                    onPressed: () => _showImageDialog(
                                      context,
                                      l10n.dsrIdBackOf(request.fullName),
                                      request.nationalIdBackDisplay,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      )
                    // TAS-534 review: a doc_reupload request has no payment
                    // (not_required), so its files are shown here, each only
                    // when the request carries it (like the web detail).
                    else if (request.isDocReuploadRequest)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Wrap(
                          spacing: TashilSpacing.xs,
                          runSpacing: TashilSpacing.xs,
                          children: [
                            // (stable key id, tooltip, icon, dialog title, file)
                            for (final doc in [
                              (
                                'front',
                                l10n.dsrIdFront,
                                Icons.badge_outlined,
                                l10n.dsrIdFrontOf(request.fullName),
                                request.nationalIdFrontDisplay,
                              ),
                              (
                                'back',
                                l10n.dsrIdBack,
                                Icons.flip_rounded,
                                l10n.dsrIdBackOf(request.fullName),
                                request.nationalIdBackDisplay,
                              ),
                              (
                                'photo',
                                l10n.dsrProfilePhoto,
                                Icons.person_outline_rounded,
                                l10n.dsrProfilePhotoOf(request.fullName),
                                request.profileImageDisplay,
                              ),
                              (
                                'receipt',
                                l10n.dsrPaymentReceipt,
                                Icons.receipt_long_rounded,
                                l10n.dsrPaymentReceiptOf(request.fullName),
                                request.receiptImageDisplay,
                              ),
                            ])
                              if (doc.$5.trim().isNotEmpty)
                                IconButton.outlined(
                                  key: ValueKey('doc_reupload_${doc.$1}'),
                                  tooltip: doc.$2,
                                  icon: Icon(doc.$3, size: 18),
                                  onPressed: () => _showImageDialog(
                                    context,
                                    doc.$4,
                                    doc.$5,
                                  ),
                                ),
                          ],
                        ),
                      )
                    else
                      Row(
                        children: [
                          // Payment Method & Fee
                          Expanded(
                            child: SubscriptionRequestPaymentChips(
                              request: request,
                              onReceiptTap: (title, url) =>
                                  _showImageDialog(context, title, url),
                            ),
                          ),
                          // Documents viewer buttons (Icon-Only with tooltips)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton.outlined(
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                padding: EdgeInsets.zero,
                                tooltip: l10n.dsrIdFront,
                                icon: const Icon(
                                  Icons.badge_outlined,
                                  size: 16,
                                ),
                                onPressed: () => _showImageDialog(
                                  context,
                                  l10n.dsrIdFrontOf(request.fullName),
                                  request.nationalIdFrontDisplay,
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton.outlined(
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                padding: EdgeInsets.zero,
                                tooltip: l10n.dsrIdBack,
                                icon: const Icon(Icons.flip_rounded, size: 16),
                                onPressed: () => _showImageDialog(
                                  context,
                                  l10n.dsrIdBackOf(request.fullName),
                                  request.nationalIdBackDisplay,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),

                    // Row 4: Action Buttons or Status Message
                    if (request.status ==
                        SubscriptionRequestStatus.pending) ...[
                      const SizedBox(height: 12),
                      SubscriptionRequestPendingActions(
                        request: request,
                        role: currentAdmin.role,
                        viewerOrganizationUID: currentAdmin.organizationUID,
                        isWide: isWide,
                        onApprove: onApprove,
                        onReject: onReject,
                      ),
                      // TAS-609: the company pays (again) from the request card:
                      // the first checkout did not start, failed, expired, or
                      // Paymob refunded it before the approval.
                      if (RequestPayNowButton.visibleFor(request, currentAdmin.role)) ...[
                        const SizedBox(height: 8),
                        RequestPayNowButton(
                          request: request,
                          role: currentAdmin.role,
                          onPay: () => startRequestPayment(context, request.id),
                        ),
                      ],
                      if (canSupervisorEditSubscriptionRequest(
                        request,
                        role: currentAdmin.role,
                        callerCompanyUID: currentAdmin.companyUID,
                      )) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final result = await Navigator.of(context)
                                .push<bool>(
                                  MaterialPageRoute(
                                    builder: (_) => EditDelegateProfileScreen(
                                      supervisor: currentAdmin,
                                      request: request,
                                    ),
                                  ),
                                );
                            if (result == true) {
                              // stream rebuilds the list
                            }
                          },
                          icon: const Icon(Icons.edit_rounded, size: 16),
                          label: Text(l10n.dsrEditRequest),
                        ),
                      ],
                    ] else if (request.status ==
                        SubscriptionRequestStatus.approved) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: request.requestType == 'delete_delegate'
                              ? Theme.of(
                                  context,
                                ).colorScheme.surfaceContainerHigh
                              : TashilSemanticColors.of(
                                  context,
                                ).successContainer,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: request.requestType == 'delete_delegate'
                                ? Theme.of(context).colorScheme.outlineVariant
                                : TashilSemanticColors.of(
                                    context,
                                  ).success.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              request.requestType == 'delete_delegate'
                                  ? Icons.delete_outline_rounded
                                  : Icons.check_circle_rounded,
                              size: 16,
                              color: request.requestType == 'delete_delegate'
                                  ? Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant
                                  : TashilSemanticColors.of(context).success,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                request.requestType == 'delete_delegate'
                                    ? l10n.dsrStatusDeleteDone(reviewedBy)
                                    : request.isNationalIdUpdateRequest
                                    ? l10n.dsrStatusNidApproved(reviewedBy)
                                    : request.isDocReuploadRequest
                                    ? l10n.dsrStatusDocsApproved(reviewedBy)
                                    : l10n.dsrStatusActivated(reviewedBy),
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color:
                                          request.requestType ==
                                              'delete_delegate'
                                          ? Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant
                                          : TashilSemanticColors.of(
                                              context,
                                            ).success,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (request.status ==
                        SubscriptionRequestStatus.rejected) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer.withValues(
                            alpha: 0.4,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colorScheme.error.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.cancel_rounded,
                              size: 16,
                              color: colorScheme.error,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                request.requestType == 'delete_delegate'
                                    ? l10n.dsrStatusDeleteRejected(
                                        request.rejectionReason ??
                                            l10n.dsrNoReason,
                                        reviewedBy,
                                      )
                                    : l10n.dsrStatusRejected(
                                        request.rejectionReason ??
                                            l10n.dsrNoReason,
                                        reviewedBy,
                                      ),
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: colorScheme.onErrorContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// TAS-609: starts the Paymob checkout of a pending new-delegate request (the
/// server quotes the amount) and opens the payment page.
Future<void> startRequestPayment(BuildContext context, String requestId) async {
  final checkout = await sl<SubscriptionPaymentGateway>().startCheckout(requestId: requestId);
  if (!context.mounted) return;
  checkout.fold(
    (f) {
      // TAS-838: the gateway's own Arabic reasons (already paid, checkout in
      // progress, expired…) in Arabic; a fixed text in other languages.
      final l10n = AppLocalizations.of(context)!;
      AppSnackBar.showError(
        context,
        arabicServerTextOr(l10n, f.message, l10n.dsrPaymentStartFailed),
      );
    },
    (c) => launchUrl(c.checkoutUrl, mode: LaunchMode.externalApplication),
  );
}

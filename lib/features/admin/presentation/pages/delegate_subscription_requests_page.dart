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
    final repo = sl<DelegateSubscriptionRepository>();

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          widget.currentAdmin.role == UserRole.admin
              ? 'متابعة اعتمادات وطلبات المناديب'
              : 'طلبات تسجيل واشتراك المناديب',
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
              tooltip: 'التقرير المالي والجرد',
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
              tooltip: CompanyBillingPage.title,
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
                      'حدث خطأ أثناء تحميل الطلبات: ${snapshot.error}',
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
          label: 'الكل ${Bidi.ltr('$totalCount')}',
        ),
        ButtonGroupItem<SubscriptionRequestStatus?>(
          value: SubscriptionRequestStatus.pending,
          label: 'قيد الانتظار ${Bidi.ltr('$pendingCount')}',
        ),
        ButtonGroupItem<SubscriptionRequestStatus?>(
          value: SubscriptionRequestStatus.approved,
          label: 'المعتمدة ${Bidi.ltr('$approvedCount')}',
        ),
        ButtonGroupItem<SubscriptionRequestStatus?>(
          value: SubscriptionRequestStatus.rejected,
          label: 'المرفوضة ${Bidi.ltr('$rejectedCount')}',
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
          hintText: 'البحث باسم المندوب، الشركة، أو الهاتف...',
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
            'الإجمالي: $totalCount',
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
    IconData icon;
    String title;
    String subtitle;

    if (_searchQuery.isNotEmpty) {
      icon = Icons.search_off_rounded;
      title = 'لا توجد نتائج مطابقة للبحث';
      subtitle = 'جرب البحث باسم آخر أو رقم هاتف مختلف';
    } else if (_statusFilter == SubscriptionRequestStatus.pending) {
      icon = Icons.assignment_turned_in_rounded;
      title = 'لا توجد طلبات اشتراك معلقة حالياً';
      subtitle = 'تمت مراجعة واعتماد كافة طلبات المناديب المسجلة بنجاح';
    } else if (_statusFilter == SubscriptionRequestStatus.approved) {
      icon = Icons.verified_user_outlined;
      title = 'لا توجد طلبات معتمدة';
      subtitle = 'لم يتم اعتماد أي طلبات في هذه الدورة حتى الآن';
    } else if (_statusFilter == SubscriptionRequestStatus.rejected) {
      icon = Icons.cancel_outlined;
      title = 'لا توجد طلبات مرفوضة';
      subtitle = 'سجل الطلبات المرفوضة فارغ تماماً';
    } else {
      icon = Icons.inbox_rounded;
      title = 'لا توجد طلبات اشتراك';
      subtitle = 'لم يتم تقديم أي طلبات تسجيل حتى الآن';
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
                  'عرض جميع الطلبات',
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

  Future<bool?> _handleNationalIdReview(
    DelegateSubscriptionRequest request, {
    required bool approve,
  }) async {
    final reasonController = TextEditingController();
    final confirm = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          approve ? 'اعتماد تعديل الرقم القومي' : 'رفض تعديل الرقم القومي',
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
                  ? 'اعتماد تغيير الرقم القومي للمندوب "${request.fullName}" من ${request.nationalId} إلى ${request.proposedNationalId}؟ سيتم التحديث في كل سجلات الشركة بعد التحقق من عدم التكرار.'
                  : 'رفض طلب تعديل الرقم القومي للمندوب "${request.fullName}" (المقترح: ${request.proposedNationalId}).',
            ),
            if (!approve) ...[
              const SizedBox(height: 10),
              TextField(
                controller: reasonController,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'اكتب سبب الرفض هنا...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: approve
                  ? TashilSemanticColors.of(context).success
                  : Theme.of(context).colorScheme.error,
            ),
            onPressed: () {
              if (!approve && reasonController.text.trim().isEmpty) {
                AppSnackBar.showError(ctx, 'يرجى إدخال سبب الرفض');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: Text(approve ? 'اعتماد التعديل' : 'تأكيد الرفض'),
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
    final reasonController = TextEditingController();
    final confirm = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(approve ? 'اعتماد المستندات' : 'رفض المستندات'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              approve
                  ? 'اعتماد ${request.docReuploadLabel} للمندوب "${request.fullName}". لو البطاقة اتغيرت، المندوب هيقدر يدخل تاني.'
                  : 'رفض ${request.docReuploadLabel} للمندوب "${request.fullName}". المشرف يقدر يرفع غيرها.',
            ),
            if (!approve) ...[
              const SizedBox(height: TashilSpacing.sm),
              TextField(
                controller: reasonController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'سبب الرفض',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () {
              if (!approve && reasonController.text.trim().isEmpty) {
                AppSnackBar.showError(ctx, 'يرجى إدخال سبب الرفض');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: Text(approve ? 'اعتماد المستندات' : 'رفض المستندات'),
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
      AppSnackBar.showSuccess(
        context,
        approve ? 'تم اعتماد المستندات.' : 'تم رفض المستندات.',
      );
      return true;
    } on DelegateProfileEditException catch (e) {
      if (!mounted) return false;
      _showDecisionFailure(
        e.message,
        () => _submitDocReuploadReview(request, approve: approve, reason: reason),
      );
      return false;
    } catch (_) {
      if (!mounted) return false;
      _showDecisionFailure(
        'تعذر إتمام المراجعة. حاول مرة أخرى.',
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
      AppSnackBar.showSuccess(
        context,
        approve
            ? 'تم اعتماد الرقم القومي الجديد وتحديثه في كل السلاسل.'
            : 'تم رفض طلب تعديل الرقم القومي.',
      );
      return true;
    } on DelegateProfileEditException catch (e) {
      if (!mounted) return false;
      _showDecisionFailure(
        e.message,
        () =>
            _submitNationalIdReview(request, approve: approve, reason: reason),
      );
      return false;
    } catch (_) {
      if (!mounted) return false;
      _showDecisionFailure(
        'تعذر إتمام المراجعة. حاول مرة أخرى.',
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
              isDelete ? 'تأكيد حذف المندوب نهائياً' : 'تأكيد الاعتماد',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          isDelete
              ? 'هل أنت متأكد من الموافقة على طلب الحذف للمندوب "${request.fullName}" المقدم من المشرف ${request.supervisorName}؟\n\n'
                    '⚠️ تحذير: سيتم حذف المندوب وكافة بياناته وسجلاته نهائياً من قاعدة البيانات والمنظومة، ولا يمكن التراجع عن هذا الإجراء.\n\n'
                    '${request.rejectionReason?.isNotEmpty == true ? "سبب طلب الحذف: ${request.rejectionReason}" : ""}'
              : request.isAwaitingCompanyDeductionApproval
              ? 'اعتماد ${request.isRenewalRequest ? "تجديد ${request.fullName}" : "المندوب \"${request.fullName}\""} بالخصم من حساب الشركة ${request.companyName}؟\n\n'
                    'المبلغ التقريبي ${SubscriptionCycleHelper.formatEgp(request.fee)} ج.م لدورة ${request.subscriptionCycle}، والخادم بيحسب المبلغ النهائي بالتناسب ويضيفه على مستحقات الشركة. المندوب بيتفعّل بعد الاعتماد على طول.'
              : request.requestType == 'add_organization'
              ? 'هل أنت متأكد من الموافقة على ربط المندوب "${request.fullName}" بسلسلة "${request.organizationName}"؟ (بدون رسوم: الاشتراك الواحد يغطي كل السلاسل)\n\n'
                    'طريقة الدفع: ${request.paymentMethod.displayName}${request.receiptCode != null ? " (كود: ${request.receiptCode})" : ""}'
              : 'هل أنت متأكد من اعتماد المندوب "${request.fullName}" وتفعيل اشتراكه بقيمة ${SubscriptionCycleHelper.formatEgp(request.fee)} ج.م (${request.remainingMonths} أشهر، ${request.paymentStatusLabel}) حتى نهاية دورة ${request.subscriptionCycle}؟\n\n'
                    'طريقة الدفع: ${request.paymentMethod.displayName}${request.receiptCode != null ? " (كود: ${request.receiptCode})" : ""}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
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
                  ? 'تأكيد الحذف النهائي'
                  : request.isAwaitingCompanyDeductionApproval
                  ? 'اعتماد الخصم من الشركة'
                  : 'اعتماد وتفعيل',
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

    final failure = result.fold((f) => f, (_) => null);
    if (failure is ApprovalFollowUpFailure) {
      await _retryApprovalFollowUps(failure);
      return true;
    }
    return result.fold(
      (failure) {
        _showDecisionFailure(
          failure.message,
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
                    : 'تم حذف المندوب ${request.fullName} نهائياً من المنظومة بنجاح.')
              : (WebRuntimePolicy.isWeb
                    ? subscriptionDecisionSuccessMessage(
                        request,
                        deleted: false,
                      )
                    : 'تم اعتماد المندوب ${request.fullName} بنجاح وتفعيل حسابه!'),
        );
        return true;
      },
    );
  }

  /// The approval committed but the delegate's account record did not; keep
  /// offering a retry of the follow-up writes until they succeed or the
  /// reviewer closes the dialog.
  Future<void> _retryApprovalFollowUps(ApprovalFollowUpFailure failure) async {
    var message = failure.message;
    while (mounted) {
      final retry = await showTashilDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('إكمال اعتماد المندوب'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إغلاق'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
      if (retry != true || !mounted) return;
      final r = await failure.retry();
      if (!mounted) return;
      final f = r.fold((f) => f, (_) => null);
      if (f == null) {
        AppSnackBar.showSuccess(context, 'تم إكمال بيانات حساب المندوب بنجاح.');
        return;
      }
      message = f.message;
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
              isDelete ? 'رفض طلب حذف المندوب' : 'رفض طلب المندوب',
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
                  ? 'يرجى توضيح سبب رفض طلب حذف المندوب "${request.fullName}":'
                  : 'يرجى توضيح سبب رفض طلب المندوب "${request.fullName}":',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'اكتب سبب الرفض هنا...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () {
              if (reasonController.text.trim().isEmpty) {
                AppSnackBar.showError(ctx, 'يرجى إدخال سبب الرفض');
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('تأكيد الرفض'),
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

    return result.fold(
      (failure) {
        _showDecisionFailure(
          failure.message,
          () => _submitReject(request, reason: reason, isDelete: isDelete),
        );
        return false;
      },
      (_) {
        AppSnackBar.showSuccess(
          context,
          isDelete
              ? 'تم رفض طلب حذف المندوب ${request.fullName}.'
              : 'تم رفض الطلب وإشعار المشرف بالسبب.',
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
                    tooltip: 'إغلاق',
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
                              'فشل تحميل الصورة',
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
    final dateStr = DateFormat(
      'yyyy/MM/dd • hh:mm a',
    ).format(request.createdAt);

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
                                'طلب حذف مندوب نهائياً من المنظومة',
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
                                request.renewalCardHeadline,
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
                                'المشرف غيّر ${request.docReuploadLabel}، ومستنية المراجعة',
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
                                'طلب تعديل الرقم القومي: ${request.nationalId} إلى ${request.proposedNationalId}',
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
                                'طلب ربط بسلسلة إضافية: ${request.currentOrganizationName?.isNotEmpty == true ? request.currentOrganizationName! : "المنظمة الحالية"} ➔ ${request.organizationName}',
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
                            'الصورة الشخصية - ${request.fullName}',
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
                                          ? 'سبب طلب الحذف: ${request.rejectionReason}'
                                          : 'طلب حذف مقدم من المشرف بدون سبب إضافي',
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
                                    tooltip: 'وجه البطاقة',
                                    icon: const Icon(
                                      Icons.badge_outlined,
                                      size: 16,
                                    ),
                                    onPressed: () => _showImageDialog(
                                      context,
                                      'بطاقة الرقم القومي (الوجه) - ${request.fullName}',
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
                                    tooltip: 'ظهر البطاقة',
                                    icon: const Icon(
                                      Icons.flip_rounded,
                                      size: 16,
                                    ),
                                    onPressed: () => _showImageDialog(
                                      context,
                                      'بطاقة الرقم القومي (الظهر) - ${request.fullName}',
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
                            for (final doc in [
                              (
                                'وجه البطاقة',
                                Icons.badge_outlined,
                                'بطاقة الرقم القومي (الوجه)',
                                request.nationalIdFrontDisplay,
                              ),
                              (
                                'ظهر البطاقة',
                                Icons.flip_rounded,
                                'بطاقة الرقم القومي (الظهر)',
                                request.nationalIdBackDisplay,
                              ),
                              (
                                'الصورة الشخصية',
                                Icons.person_outline_rounded,
                                'الصورة الشخصية',
                                request.profileImageDisplay,
                              ),
                              (
                                'إيصال الدفع',
                                Icons.receipt_long_rounded,
                                'إيصال الدفع',
                                request.receiptImageDisplay,
                              ),
                            ])
                              if (doc.$4.trim().isNotEmpty)
                                IconButton.outlined(
                                  key: ValueKey('doc_reupload_${doc.$1}'),
                                  tooltip: doc.$1,
                                  icon: Icon(doc.$2, size: 18),
                                  onPressed: () => _showImageDialog(
                                    context,
                                    '${doc.$3} - ${request.fullName}',
                                    doc.$4,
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
                                tooltip: 'وجه البطاقة',
                                icon: const Icon(
                                  Icons.badge_outlined,
                                  size: 16,
                                ),
                                onPressed: () => _showImageDialog(
                                  context,
                                  'بطاقة الرقم القومي (الوجه) - ${request.fullName}',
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
                                tooltip: 'ظهر البطاقة',
                                icon: const Icon(Icons.flip_rounded, size: 16),
                                onPressed: () => _showImageDialog(
                                  context,
                                  'بطاقة الرقم القومي (الظهر) - ${request.fullName}',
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
                          label: const Text('تعديل بيانات الطلب'),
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
                                    ? 'تم تنفيذ الحذف النهائي للمندوب بنجاح${request.reviewedBy != null ? " (${request.reviewedBy})" : ""}!'
                                    : request.isNationalIdUpdateRequest
                                    ? 'تم اعتماد الرقم القومي الجديد${request.reviewedBy != null ? " (${request.reviewedBy})" : ""}'
                                    : request.isDocReuploadRequest
                                    ? 'تم اعتماد المستندات${request.reviewedBy != null ? " (${request.reviewedBy})" : ""}'
                                    : 'تم اعتماد وتفعيل المندوب بنجاح${request.reviewedBy != null ? " (${request.reviewedBy})" : ""}!',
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
                                    ? 'تم رفض طلب الحذف: ${request.rejectionReason ?? "بدون سبب"}${request.reviewedBy != null ? " (${request.reviewedBy})" : ""}'
                                    : 'تم رفض الطلب: ${request.rejectionReason ?? "بدون سبب"}${request.reviewedBy != null ? " (${request.reviewedBy})" : ""}',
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
    (f) => AppSnackBar.showError(context, f.message),
    (c) => launchUrl(c.checkoutUrl, mode: LaunchMode.externalApplication),
  );
}

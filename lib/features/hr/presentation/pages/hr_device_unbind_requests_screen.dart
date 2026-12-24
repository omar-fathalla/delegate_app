import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart' hide TextDirection;

import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/services/device_binding_service.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:delegate_app/features/hr/domain/device_unbind_requests_scope.dart';
import 'package:delegate_app/features/hr/presentation/device_unbind_labels.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_adaptive_sheet.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_selected_card_colors.dart';
import 'package:delegate_app/features/hr/presentation/widgets/status_count_filter.dart';

import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// شاشة إدارة واعتماد طلبات فك وربط أجهزة المناديب لمسؤولي الموارد البشرية (HR)
class HRDeviceUnbindRequestsScreen extends StatefulWidget {
  final Delegate hrDelegate;
  final bool showAppBar;

  /// Firestore for the requests list. Null uses the default instance; tests
  /// pass a fake one.
  final FirebaseFirestore? firestore;

  /// TAS-1129: false in the supervisor's merged devices screen: the counts
  /// sit on the connected filter group under the search, not on cards.
  final bool showSummaryCards;

  const HRDeviceUnbindRequestsScreen({
    super.key,
    required this.hrDelegate,
    this.showAppBar = true,
    this.showSummaryCards = true,
    this.firestore,
  });

  @override
  State<HRDeviceUnbindRequestsScreen> createState() =>
      _HRDeviceUnbindRequestsScreenState();
}

class _HRDeviceUnbindRequestsScreenState
    extends State<HRDeviceUnbindRequestsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedStatusFilter =
      'pending'; // 'pending', 'approved', 'rejected', 'all'
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // TAS-735: scoped by role (an organization admin without a company used
    // to query `companyUID == ''`, which the rules refuse).
    final scopedQuery = DeviceUnbindRequestsScope.of(widget.hrDelegate).apply(
      (widget.firestore ?? FirebaseFirestore.instance).collection(
        'device_unbind_requests',
      ),
    );
    final Stream<QuerySnapshot<Map<String, dynamic>>>? requestsStream =
        scopedQuery?.snapshots();

    return Scaffold(
      backgroundColor: !widget.showSummaryCards
          ? colorScheme.surface
          : colorScheme.surfaceContainerLowest,
      appBar: widget.showAppBar
          ? AppBar(
              titleSpacing: 0,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AppLocalizations.of(context)!.hrShellDevicesTitle,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    // TAS-735: an organization admin has no company.
                    widget.hrDelegate.companyName.isNotEmpty
                        ? widget.hrDelegate.companyName
                        : widget.hrDelegate.organizationName,
                    style: HrFont.labelSmallOf(
                      context,
                    )?.copyWith(color: colorScheme.onSurfaceVariant),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: 'تحديث',
                  onPressed: () => setState(() {}),
                ),
                const SizedBox(width: 8),
              ],
            )
          : null,
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: requestsStream,
        builder: (context, snapshot) {
          if (requestsStream == null) {
            return Center(
              child: Text(
                'لا توجد طلبات معلقة',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Text(
                'حدث خطأ في تحميل الطلبات: ${snapshot.error}',
                style: TextStyle(color: colorScheme.error),
              ),
            );
          }

          final docs = snapshot.data?.docs ?? [];
          final allRequests = docs.map((d) {
            final data = d.data();
            return {'docId': d.id, ...data};
          }).toList();

          // Sort descending by creation date
          allRequests.sort((a, b) {
            final aTime = a['createdAt'];
            final bTime = b['createdAt'];
            if (aTime is Timestamp && bTime is Timestamp) {
              return bTime.compareTo(aTime);
            }
            return 0;
          });

          final pendingCount = allRequests
              .where((r) => r['status'] == 'pending')
              .length;
          final approvedCount = allRequests
              .where((r) => r['status'] == 'approved')
              .length;
          final rejectedCount = allRequests
              .where((r) => r['status'] == 'rejected')
              .length;

          // Filter by status and search
          final filteredRequests = allRequests.where((req) {
            final status = (req['status'] ?? 'pending').toString();
            if (_selectedStatusFilter != 'all' &&
                status != _selectedStatusFilter) {
              return false;
            }

            if (_searchQuery.isNotEmpty) {
              final q = _searchQuery.toLowerCase();
              final name = (req['delegateName'] ?? '').toString().toLowerCase();
              final phone = (req['delegatePhone'] ?? '')
                  .toString()
                  .toLowerCase();
              final bDev = (req['boundDeviceModel'] ?? '')
                  .toString()
                  .toLowerCase();
              final rDev = (req['requestedDeviceModel'] ?? '')
                  .toString()
                  .toLowerCase();
              if (!name.contains(q) &&
                  !phone.contains(q) &&
                  !bDev.contains(q) &&
                  !rDev.contains(q)) {
                return false;
              }
            }

            return true;
          }).toList();

          return Column(
            children: [
              // ── 1. Status Filter Cards (2x2 Grid on Mobile, 4 columns on Desktop) ──
              if (widget.showSummaryCards)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 768;

                      final pendingCard = _buildFilterCard(
                        statusKey: 'pending',
                        title: 'قيد المراجعة',
                        value: '$pendingCount',
                        subtitle: pendingCount > 0
                            ? 'تحتاج إجراء من الإدارة'
                            : 'لا توجد طلبات معلقة',
                        icon: Icons.hourglass_top_rounded,
                        color: pendingCount > 0
                            ? HrStatusColors.of(context).warning
                            : colorScheme.outline,
                        colorScheme: colorScheme,
                        theme: theme,
                      );

                      final approvedCard = _buildFilterCard(
                        statusKey: 'approved',
                        title: 'المعتمدة',
                        value: '$approvedCount',
                        subtitle: 'تمت الموافقة وفك الربط',
                        icon: Icons.check_circle_rounded,
                        color: HrStatusColors.of(context).success,
                        colorScheme: colorScheme,
                        theme: theme,
                      );

                      final rejectedCard = _buildFilterCard(
                        statusKey: 'rejected',
                        title: 'المرفوضة',
                        value: '$rejectedCount',
                        subtitle: 'تم رفض طلب الفك',
                        icon: Icons.cancel_outlined,
                        color: rejectedCount > 0
                            ? HrStatusColors.of(context).danger
                            : colorScheme.outline,
                        colorScheme: colorScheme,
                        theme: theme,
                      );

                      final allCard = _buildFilterCard(
                        statusKey: 'all',
                        title: 'الكل',
                        value: '${allRequests.length}',
                        subtitle: 'إجمالي الطلبات المسجلة',
                        icon: Icons.devices_rounded,
                        color: colorScheme.primary,
                        colorScheme: colorScheme,
                        theme: theme,
                      );

                      if (isWide) {
                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: pendingCard),
                              const SizedBox(width: 8),
                              Expanded(child: approvedCard),
                              const SizedBox(width: 8),
                              Expanded(child: rejectedCard),
                              const SizedBox(width: 8),
                              Expanded(child: allCard),
                            ],
                          ),
                        );
                      }

                      // Mobile: 2x2 Grid (No horizontal scrolling)
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(child: pendingCard),
                              const SizedBox(width: 8),
                              Expanded(child: approvedCard),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(child: rejectedCard),
                              const SizedBox(width: 8),
                              Expanded(child: allCard),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),

              // ── 2. Unified Search Toolbar ──
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  widget.showSummaryCards ? 4 : 12,
                  16,
                  widget.showSummaryCards ? 12 : 8,
                ),
                child: SizedBox(
                  height: 44,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) =>
                        setState(() => _searchQuery = val.trim()),
                    textAlignVertical: TextAlignVertical.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      hintText: 'بحث باسم المندوب أو الهاتف أو نوع الجهاز...',
                      hintStyle: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.7,
                            ),
                          ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 19,
                        color: colorScheme.primary,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: MaterialLocalizations.of(
                                context,
                              ).clearButtonTooltip,
                              icon: const Icon(Icons.clear_rounded, size: 16),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: colorScheme.surfaceContainerHigh,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 0,
                      ),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(HrRadius.pill),
                        borderSide: BorderSide(
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.35,
                          ),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(HrRadius.pill),
                        borderSide: BorderSide(
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.35,
                          ),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(HrRadius.pill),
                        borderSide: BorderSide(
                          color: colorScheme.primary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              if (widget.showSummaryCards)
                const Divider(height: 1)
              else
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: StatusCountFilter(
                      selected: _selectedStatusFilter,
                      onSelected: (val) =>
                          setState(() => _selectedStatusFilter = val),
                      pending: pendingCount,
                      approved: approvedCount,
                      rejected: rejectedCount,
                      all: allRequests.length,
                    ),
                  ),
                ),

              // ── Requests List ──
              Expanded(
                child: filteredRequests.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.phonelink_lock_rounded,
                              size: 56,
                              color: colorScheme.outline.withValues(alpha: 0.5),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _searchQuery.isNotEmpty
                                  ? 'لا توجد نتائج مطابقة لبحثك'
                                  : 'لا توجد طلبات في هذا التبويب',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        itemCount: filteredRequests.length,
                        itemBuilder: (context, index) {
                          final req = filteredRequests[index];
                          return _buildRequestCard(
                            context,
                            req,
                            theme,
                            colorScheme,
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

  Widget _buildRequestCard(
    BuildContext context,
    Map<String, dynamic> req,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final status = (req['status'] ?? 'pending').toString();
    final name = (req['delegateName'] ?? 'مندوب').toString();
    final phone = (req['delegatePhone'] ?? '').toString();
    final boundDevice = (req['boundDeviceModel'] ?? 'غير محدد').toString();
    final reqDevice = (req['requestedDeviceModel'] ?? 'غير محدد').toString();
    final reason = (req['reason'] ?? '').toString();
    final rejectReason = (req['rejectReason'] ?? '').toString();

    DateTime? reqDate;
    if (req['createdAt'] is Timestamp) {
      reqDate = (req['createdAt'] as Timestamp).toDate();
    } else if (req['createdAt'] != null) {
      reqDate = DateTime.tryParse(req['createdAt'].toString());
    }
    final reqDateStr = reqDate != null
        ? DateFormat('yyyy-MM-dd hh:mm a', 'ar').format(reqDate)
        : '';

    Color statusColor;
    String statusLabel;
    IconData statusIcon;

    if (status == 'approved') {
      statusColor = HrStatusColors.of(context).success;
      statusLabel = 'معتمد';
      statusIcon = Icons.check_circle_rounded;
    } else if (status == 'rejected') {
      statusColor = colorScheme.error;
      statusLabel = 'مرفوض';
      statusIcon = Icons.cancel_rounded;
    } else if (status == 'completed') {
      statusColor = colorScheme.primary;
      statusLabel = 'تم الربط';
      statusIcon = Icons.phonelink_lock_rounded;
    } else if (status == 'cancelled') {
      // TAS-545: closed by the server after a bind (or a deleted delegate):
      // a neutral label, not «قيد المراجعة».
      statusColor = colorScheme.onSurfaceVariant;
      statusLabel = DeviceUnbindLabels.of(context).statusCancelled;
      statusIcon = Icons.do_not_disturb_on_outlined;
    } else {
      statusColor = HrStatusColors.of(context).warning;
      statusLabel = 'قيد المراجعة';
      statusIcon = Icons.hourglass_top_rounded;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HrRadius.card),
        // TAS-603: the status shows in its pill; the border stays neutral.
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      color: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row: Avatar, Name, Phone & Status
            Row(
              children: [
                AppAvatar(fallbackText: name, radius: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (phone.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            phone,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // Status Badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(HrRadius.card),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 13, color: statusColor),
                      const SizedBox(width: 4),
                      Text(
                        statusLabel,
                        style: HrFont.labelSmallOf(context)?.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),

            // Devices Comparison Container
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.35,
                ),
                borderRadius: BorderRadius.circular(HrRadius.card),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 15,
                        color: colorScheme.outline,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'الجهاز الحالي المقترن: ',
                        style: HrFont.labelSmallOf(
                          context,
                        )?.copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                      Expanded(
                        child: Text(
                          boundDevice,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        Icons.phone_android_rounded,
                        size: 15,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'الجهاز الجديد المطلوب: ',
                        style: HrFont.labelSmallOf(
                          context,
                        )?.copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                      Expanded(
                        child: Text(
                          reqDevice,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            if (reason.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.2,
                  ),
                  borderRadius: BorderRadius.circular(HrRadius.chip),
                ),
                child: Text(
                  'سبب الطلب: $reason',
                  style: HrFont.labelSmallOf(
                    context,
                  )?.copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ),
            ],

            if (rejectReason.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(HrRadius.chip),
                  border: Border.all(
                    color: colorScheme.error.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  'سبب الرفض: $rejectReason',
                  style: HrFont.labelSmallOf(context)?.copyWith(
                    color: colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],

            if (reqDateStr.isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  'تاريخ الطلب: $reqDateStr',
                  style: HrFont.labelSmallOf(
                    context,
                  )?.copyWith(color: colorScheme.outline),
                ),
              ),
            ],

            // Action Buttons for Pending Requests
            if (status == 'pending' && WebRuntimePolicy.isWeb) ...[
              // Web (TAS-154): theme buttons at their own width, at the
              // card's end. Mobile keeps the full-width pair below.
              const SizedBox(height: 12),
              _buildWebActions(req),
            ] else if (status == 'pending') ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(HrRadius.chip),
                        ),
                      ),
                      onPressed: () => _rejectRequest(req),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: Text(
                        DeviceUnbindLabels.of(context).reject,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(HrRadius.chip),
                        ),
                      ),
                      onPressed: () => _approveRequest(req),
                      icon: const Icon(Icons.check_circle_rounded, size: 18),
                      label: Text(
                        DeviceUnbindLabels.of(context).approve,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _approveRequest(Map<String, dynamic> requestData) async {
    final requestId = requestData['docId']?.toString() ?? '';
    final delegateUid = requestData['delegateUid']?.toString() ?? '';
    final delegateName = requestData['delegateName']?.toString() ?? 'المندوب';
    final orgId =
        requestData['organizationUID']?.toString() ??
        widget.hrDelegate.organizationUID;
    final compId =
        requestData['companyUID']?.toString() ?? widget.hrDelegate.companyUID;

    // TAS-603: one M3 confirmation (C-27): AlertDialog with text buttons,
    // the confirm named after its result. HR web keeps its adaptive sheet.
    final bool? confirm = WebRuntimePolicy.isWeb
        ? await _confirmApproveWeb(delegateName)
        : await showTashilDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              icon: const Icon(Icons.phonelink_erase_rounded),
              title: Text(DeviceUnbindLabels.of(context).approveTitle),
              content: Text(
                'هل تريد الموافقة على طلب فك ارتباط جهاز "$delegateName"؟\n\n'
                'سيتم إلغاء قفل الجهاز القديم فوراً، وإشعار المندوب ليتمكن من الدخول من جهازه الجديد واعتماده تلقائياً.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(DeviceUnbindLabels.of(context).cancel),
                ),
                TextButton(
                  key: const ValueKey('device_unbind_confirm_approve'),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(DeviceUnbindLabels.of(context).approve),
                ),
              ],
            ),
          );

    if (confirm != true || !mounted) return;

    try {
      await DeviceBindingService.approveUnbindRequest(
        requestId: requestId,
        delegateUid: delegateUid,
        organizationUID: orgId,
        companyUID: compId,
        adminUid: widget.hrDelegate.uid,
        adminName: widget.hrDelegate.fullName.isNotEmpty
            ? widget.hrDelegate.fullName
            : widget.hrDelegate.firstName,
        firestore: widget.firestore,
      );

      if (mounted) {
        showTashilSnackBar(
          context,
          'تمت الموافقة وفك ارتباط جهاز "$delegateName" بنجاح',
        );
      }
    } on UnbindRequestClosedException {
      if (mounted) {
        showTashilSnackBar(
          context,
          DeviceUnbindLabels.of(context).requestClosed,
        );
      }
    } catch (e) {
      if (mounted) {
        showTashilSnackBar(context, 'حدث خطأ أثناء فك الارتباط: $e');
      }
    }
  }

  Future<void> _rejectRequest(Map<String, dynamic> requestData) async {
    final requestId = requestData['docId']?.toString() ?? '';
    final delegateUid = requestData['delegateUid']?.toString() ?? '';
    final delegateName = requestData['delegateName']?.toString() ?? 'المندوب';

    final reasonController = TextEditingController();
    final bool? confirm = WebRuntimePolicy.isWeb
        ? await _confirmRejectWeb(delegateName, reasonController)
        : await showTashilDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              icon: const Icon(Icons.block_rounded),
              title: Text(DeviceUnbindLabels.of(context).rejectTitle),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('هل تريد رفض طلب المندوب "$delegateName"؟'),
                  const SizedBox(height: TashilSpacing.md),
                  TextField(
                    controller: reasonController,
                    decoration: const InputDecoration(
                      labelText: 'سبب الرفض (اختياري)',
                    ),
                    maxLines: 2,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(DeviceUnbindLabels.of(context).cancel),
                ),
                TextButton(
                  key: const ValueKey('device_unbind_confirm_reject'),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(DeviceUnbindLabels.of(context).confirmReject),
                ),
              ],
            ),
          );

    if (confirm != true || !mounted) return;

    try {
      await DeviceBindingService.rejectUnbindRequest(
        requestId: requestId,
        delegateUid: delegateUid,
        adminUid: widget.hrDelegate.uid,
        adminName: widget.hrDelegate.fullName.isNotEmpty
            ? widget.hrDelegate.fullName
            : widget.hrDelegate.firstName,
        reason: reasonController.text.trim(),
        firestore: widget.firestore,
      );

      if (mounted) {
        showTashilSnackBar(
          context,
          'تم رفض طلب فك ارتباط جهاز "$delegateName"',
        );
      }
    } on UnbindRequestClosedException {
      if (mounted) {
        showTashilSnackBar(
          context,
          DeviceUnbindLabels.of(context).requestClosed,
        );
      }
    } catch (e) {
      if (mounted) {
        showTashilSnackBar(context, 'حدث خطأ أثناء رفض الطلب: $e');
      }
    } finally {
      reasonController.dispose();
    }
  }

  /// Approve and reject buttons of a pending request on web (TAS-154):
  /// theme [FilledButton] and [OutlinedButton] at their own width, at the
  /// card's end, with the shared labels (TAS-153).
  Widget _buildWebActions(Map<String, dynamic> req) {
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.end,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('device_unbind_reject'),
            onPressed: () => _rejectRequest(req),
            icon: const Icon(Icons.close_rounded, size: 18),
            label: Text(DeviceUnbindLabels.of(context).reject),
          ),
          FilledButton.icon(
            key: const ValueKey('device_unbind_approve'),
            onPressed: () => _approveRequest(req),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(DeviceUnbindLabels.of(context).approve),
          ),
        ],
      ),
    );
  }

  /// Web approve confirmation in the shared HR dialog (bottom sheet on a
  /// narrow window).
  Future<bool?> _confirmApproveWeb(String delegateName) {
    return showHrAdaptiveSheet<bool>(
      context: context,
      title: DeviceUnbindLabels.of(context).approveTitle,
      builder: (ctx) => Text(
        'هل تريد الموافقة على طلب فك ارتباط جهاز "$delegateName"؟\n\n'
        'سيتم إلغاء قفل الجهاز القديم، وإشعار المندوب ليتمكن من الدخول من جهازه الجديد.',
        style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
          color: Theme.of(ctx).colorScheme.onSurfaceVariant,
          height: 1.5,
        ),
      ),
      actions: (ctx) => [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(DeviceUnbindLabels.of(context).cancel),
        ),
        FilledButton(
          key: const ValueKey('device_unbind_confirm_approve'),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(DeviceUnbindLabels.of(context).approve),
        ),
      ],
    );
  }

  /// Web reject confirmation with an optional reason, in the shared HR
  /// dialog (bottom sheet on a narrow window).
  Future<bool?> _confirmRejectWeb(
    String delegateName,
    TextEditingController reasonController,
  ) {
    return showHrAdaptiveSheet<bool>(
      context: context,
      title: DeviceUnbindLabels.of(context).rejectTitle,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'هل تريد رفض طلب المندوب "$delegateName"؟',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: InputDecoration(
                labelText: 'سبب الرفض (اختياري)',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(HrRadius.card),
                ),
              ),
              maxLines: 2,
            ),
          ],
        );
      },
      actions: (ctx) {
        final colorScheme = Theme.of(ctx).colorScheme;
        return [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(DeviceUnbindLabels.of(context).cancel),
          ),
          FilledButton(
            key: const ValueKey('device_unbind_confirm_reject'),
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(DeviceUnbindLabels.of(context).confirmReject),
          ),
        ];
      },
    );
  }

  Widget _buildFilterCard({
    required String statusKey,
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    required ColorScheme colorScheme,
    required ThemeData theme,
  }) {
    final isSelected = _selectedStatusFilter == statusKey;
    // TAS-154 (web), TAS-603 (mobile): the selected stat card uses the
    // primary container everywhere; a status colour never tints the card.
    final web = HrSelectedCardColors.of(colorScheme);
    final selectedBg = web.background;
    final selectedAccent = web.accent;
    final selectedFg = web.foreground;
    final selectedOnAccent = web.onAccent;

    return InkWell(
      onTap: () {
        setState(() {
          _selectedStatusFilter = statusKey;
        });
      },
      borderRadius: BorderRadius.circular(HrRadius.card),
      child: AnimatedContainer(
        duration: AppMotionDurations.short4,
        curve: AppMotionCurves.standardDefaultEffects,
        decoration: BoxDecoration(
          color: isSelected ? selectedBg : colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(HrRadius.card),
          border: Border.all(
            color: isSelected
                ? selectedAccent
                : colorScheme.outlineVariant.withValues(alpha: 0.35),
            width: isSelected ? 2.0 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: selectedAccent.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w600,
                      color: isSelected
                          ? selectedFg
                          : colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    // TAS-384: icons on cards are primary / onPrimary.
                    color: selectedAccent,
                    borderRadius: BorderRadius.circular(HrRadius.chip),
                  ),
                  child: Icon(
                    isSelected ? Icons.check_rounded : icon,
                    size: 15,
                    color: selectedOnAccent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: isSelected ? selectedFg : colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: HrFont.labelSmallOf(context)?.copyWith(
                color: isSelected
                    ? selectedFg.withValues(alpha: 0.85)
                    : colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

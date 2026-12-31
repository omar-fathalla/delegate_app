import 'package:collection/collection.dart';
import 'package:delegate_app/core/utils/day_label.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/desktop_table.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/features/photo_permission/presentation/widgets/permission_desktop_dialogs.dart';
import 'package:delegate_app/features/photo_permission/presentation/utils/photo_permission_action_text.dart';
import 'package:delegate_app/features/photo_permission/domain/permission_focus.dart';
import 'package:delegate_app/core/widgets/tashil_maestro_dev_semantics.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/core/widgets/branch_name_label.dart';
import 'supervisor_permissions_screen.dart';
import '../widgets/company_name_with_code.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import '../bloc/photo_permission_bloc.dart';
import '../../domain/entities/photo_permission.dart';
import '../../domain/photo_permission_query_scope.dart';
import '../../domain/permission_supervisor_contact.dart';
import '../../domain/entities/photo_permission_departments.dart';
import 'captured_photos_view_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/injection_container.dart' as di;

class MarketingPermissionsScreen extends StatefulWidget {
  final Delegate marketingDelegate;

  /// TAS-584: the request a tapped push is about. The screen opens on the
  /// tab and status filter that hold it, shows it first and outlines it.
  final String? focusPermissionId;

  /// Inside a marketing desktop shell (TAS-1162, TAS-1167): no app bar of its
  /// own, one toolbar row and the permissions in a table.
  final bool desktop;

  /// Each new value shows the pending requests, read again (the manager's
  /// home card opens them).
  final int pendingRequest;

  const MarketingPermissionsScreen({
    super.key,
    required this.marketingDelegate,
    this.focusPermissionId,
    this.desktop = false,
    this.pendingRequest = 0,
  });

  @override
  State<MarketingPermissionsScreen> createState() =>
      _MarketingPermissionsScreenState();
}

class _MarketingPermissionsScreenState extends State<MarketingPermissionsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expandedPermissionIds = {};
  String _selectedStatusFilter = 'active'; // افتراضياً الأذونات النشطة فقط
  Set<String> _selectedDepartments =
      {}; // مجموعة الأقسام المحددة (فارغة = الكل)
  bool _isPinned = false; // هل الفلتر الحالي مثبت كافتراضي
  String _searchQuery = '';
  bool _focusApplied = false;
  // TAS-595: the permission lists _applyFocus has looked in so far.
  List<PhotoPermission>? _focusLastList;
  int _focusListsSeen = 0;

  String? get _focusId {
    final id = widget.focusPermissionId?.trim();
    return (id == null || id.isEmpty) ? null : id;
  }

  /// TAS-584: once the list arrives, move to the tab / status filter that
  /// holds the focused request. A request that is not in the list leaves
  /// the screen on its defaults, without a message.
  ///
  /// TAS-595: the bloc emits the cache first and the network after it, and a
  /// request that was just created is only in the second list. So the focus
  /// stays open until the request is found, until two different lists came
  /// without it (cache + network), or until the person picks a tab or a
  /// filter themselves, by tap or swipe ([_stopFocus]).
  void _applyFocus(List<PhotoPermission> permissions) {
    if (_focusApplied || _focusId == null) return;
    if (!identical(permissions, _focusLastList)) {
      _focusLastList = permissions;
      _focusListsSeen++;
    }
    PhotoPermission? target;
    for (final p in permissions) {
      if (p.uid == _focusId) {
        target = p;
        break;
      }
    }
    if (target == null) {
      if (_focusListsSeen >= 2) _focusApplied = true;
      return;
    }
    _focusApplied = true;
    final bucket = permissionStatusFilter(target, DateTime.now());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        if (_isPromotionUser) {
          _tabController.index = bucket == 'pending' ? 0 : 1;
        }
        if (_canApproveOrReject && bucket != 'pending') {
          _selectedStatusFilter = bucket;
        } else if (_canApproveOrReject && !_isPromotionUser) {
          _selectedStatusFilter = 'pending';
        }
      });
    });
  }

  bool get _isPromotionUser =>
      widget.marketingDelegate.role == UserRole.marketingPromotion ||
      widget.marketingDelegate.role == UserRole.branchesMarketingManager ||
      widget.marketingDelegate.role == UserRole.superAdmin;

  /// The desktop layout has no approve / reject / pause controls, so it is
  /// for the roles that only read: branch marketing (one list) and the
  /// branches marketing manager (pending and ongoing).
  bool get _desktop => widget.desktop && !_canApproveOrReject;

  bool get _isSuperAdmin =>
      widget.marketingDelegate.role == UserRole.superAdmin;
  bool get _isTechnicalSupport =>
      widget.marketingDelegate.role == UserRole.technicalSupport;

  // Mohamed 2026-11-10 22:14: super-admin, technical support, and
  // marketing-promotion (تسويق العروض) may approve, reject, and toggle.
  bool get _canApproveOrReject =>
      widget.marketingDelegate.role == UserRole.technicalSupport ||
      widget.marketingDelegate.role == UserRole.superAdmin ||
      widget.marketingDelegate.role == UserRole.marketingPromotion;

  /// TAS-656: marketing roles do not contact the company supervisor
  /// (card and details use this one check).
  bool get _canContactSupervisor =>
      canContactCompanySupervisor(widget.marketingDelegate.role);

  bool get _canEditDates =>
      widget.marketingDelegate.role == UserRole.marketingPromotion ||
      widget.marketingDelegate.role == UserRole.marketing ||
      widget.marketingDelegate.role == UserRole.organizationAdmin ||
      widget.marketingDelegate.role == UserRole.branchesMarketingManager ||
      widget.marketingDelegate.role == UserRole.technicalSupport ||
      widget.marketingDelegate.role == UserRole.superAdmin;

  /// Marketing-promotion is org-scoped, and company-scoped when the
  /// account has a companyUID. Hide edit/approve actions outside that scope.
  bool _isPermissionInScope(PhotoPermission permission) {
    if (_isSuperAdmin || _isTechnicalSupport) return true;
    final org = widget.marketingDelegate.organizationUID;
    final company = widget.marketingDelegate.companyUID;
    if (org.isEmpty && company.isEmpty) return false;
    if (org.isNotEmpty && permission.organizationUID != org) return false;
    if (company.isNotEmpty && permission.companyUID != company) return false;
    return true;
  }

  bool _canEditDatesFor(PhotoPermission permission) =>
      _canEditDates && _isPermissionInScope(permission);

  /// The pending requests are on screen, not the ongoing permissions.
  bool get _showsPending => _isPromotionUser && _tabController.index == 0;

  /// TAS-595: the person stopped waiting for the focused request.
  void _stopFocus() => _focusApplied = true;

  static bool _isPending(PhotoPermission permission) =>
      permission.status.toLowerCase() == 'pending';

  /// TAS-595: a request still waiting for review can have its dates changed
  /// only by someone who reviews it (marketing-promotion, technical support,
  /// super admin). Chain admin, marketing and branches marketing see it
  /// read-only. The rules are unchanged (UI only).
  bool _canEditDatesNow(PhotoPermission permission) =>
      _canEditDatesFor(permission) &&
      (!_isPending(permission) || _canReview(permission));

  bool _canReview(PhotoPermission permission) =>
      _canApproveOrReject && _isPermissionInScope(permission);

  // Delete is a review action: SA / tech / marketing-promotion, in scope.
  // Hidden for marketing, org-admin, and branches-marketing.
  bool _canDeleteFor(PhotoPermission permission) => _canReview(permission);

  String get _approverText {
    final approverName = widget.marketingDelegate.fullName.isNotEmpty
        ? widget.marketingDelegate.fullName
        : '${widget.marketingDelegate.firstName} ${widget.marketingDelegate.lastName}'
              .trim();
    if (approverName.isNotEmpty) return approverName;
    if (widget.marketingDelegate.role == UserRole.technicalSupport) {
      return kTechSupportApproverText; // stored as is (TAS-906)
    }
    return widget.marketingDelegate.uid;
  }

  Future<void> _openPhone(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri.parse('tel:$cleanPhone');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } catch (_) {}
  }

  Future<void> _openWhatsApp(String phone) async {
    var cleanPhone = phone.replaceAll(RegExp(r'[^\d]'), '');
    if (cleanPhone.startsWith('0')) {
      cleanPhone = '2$cleanPhone';
    }
    final uri = Uri.parse('https://wa.me/$cleanPhone');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Future<void> _loadPinnedDepartments() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'pinned_photo_departments_${widget.marketingDelegate.uid}';
      final pinned = prefs.getStringList(key);
      if (pinned != null && pinned.isNotEmpty) {
        if (mounted) {
          setState(() {
            _selectedDepartments = pinned.toSet();
            _isPinned = true;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _togglePinCurrentFilter() async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'pinned_photo_departments_${widget.marketingDelegate.uid}';
    if (_isPinned) {
      await prefs.remove(key);
      if (mounted) {
        setState(() {
          _isPinned = false;
        });
        showTashilSnackBar(context, AppLocalizations.of(context)!.mppUnpinned);
      }
    } else {
      if (_selectedDepartments.isEmpty) {
        if (mounted) {
          showTashilSnackBar(
            context,
            AppLocalizations.of(context)!.mppPickDepartmentFirst,
          );
        }
        return;
      }
      await prefs.setStringList(key, _selectedDepartments.toList());
      if (mounted) {
        setState(() {
          _isPinned = true;
        });
        showTashilSnackBar(
          context,
          AppLocalizations.of(
            context,
          )!.mppPinnedCount(_selectedDepartments.length),
        );
      }
    }
  }

  Widget _buildConnectedActionGroup({
    required ColorScheme colorScheme,
    required String cancelLabel,
    required VoidCallback onCancel,
    String? primaryLabel,
    IconData? primaryIcon,
    VoidCallback? onPrimary,
    Color? primaryColor,
  }) {
    final activePrimaryColor = primaryColor ?? colorScheme.primary;
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(TashilRadius.extraLarge),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onCancel,
              child: Center(
                child: Text(
                  cancelLabel,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
          if (primaryLabel != null) ...[
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: colorScheme.outlineVariant,
            ),
            Expanded(
              child: InkWell(
                onTap: onPrimary,
                child: Container(
                  color: onPrimary != null
                      ? activePrimaryColor.withValues(alpha: 0.12)
                      : Colors.transparent,
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (primaryIcon != null) ...[
                        Icon(
                          primaryIcon,
                          size: 18,
                          color: onPrimary != null
                              ? activePrimaryColor
                              : colorScheme.onSurface,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          primaryLabel,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: onPrimary != null
                                    ? activePrimaryColor
                                    : colorScheme.onSurface,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showBranchesDialog(
    BuildContext context,
    String companyName,
    List<String> branchNames,
  ) {
    if (_desktop) {
      showPermissionBranchesDialog(
        context,
        companyName: companyName,
        branchNames: branchNames,
      );
      return;
    }
    final isDesktop = MediaQuery.sizeOf(context).width > 768;

    Widget buildContent(BuildContext modalContext) {
      final theme = Theme.of(modalContext);
      final colorScheme = theme.colorScheme;
      return Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          isDesktop ? 20 : 0,
          20,
          20 + MediaQuery.viewInsetsOf(modalContext).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(TashilSpacing.sm),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(TashilRadius.medium),
                  ),
                  child: Icon(
                    Icons.store_rounded,
                    color: colorScheme.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: TashilSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocalizations.of(
                          context,
                        )!.sppApprovedBranches(branchNames.length),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        companyName,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: TashilSpacing.md),
            if (branchNames.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(AppLocalizations.of(context)!.mppNoBranches),
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(modalContext).height * 0.45,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: branchNames.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 1),
                  itemBuilder: (context, index) {
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: TashilSpacing.xs,
                        vertical: 0,
                      ),
                      leading: CircleAvatar(
                        radius: 12,
                        backgroundColor: colorScheme.primaryContainer,
                        child: Text(
                          '${index + 1}',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                              ),
                        ),
                      ),
                      title: BranchNameLabel(
                        branchName: branchNames[index],
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: TashilSpacing.lg),
            _buildConnectedActionGroup(
              colorScheme: colorScheme,
              cancelLabel: AppLocalizations.of(context)!.closeAction,
              onCancel: () => Navigator.pop(modalContext),
            ),
          ],
        ),
      );
    }

    if (isDesktop) {
      showDialog(
        context: context,
        builder: (dialogContext) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TashilRadius.extraLarge),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: buildContent(dialogContext),
          ),
        ),
      );
    } else {
      showM3ModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(TashilRadius.extraLarge),
          ),
        ),
        builder: (sheetContext) => buildContent(sheetContext),
      );
    }
  }

  void _showSupervisorDialog(BuildContext context, PhotoPermission permission) {
    final isDesktop = MediaQuery.sizeOf(context).width > 768;

    // TAS-656: users (company admin only) -> admins/{requestedBy} -> admins,
    // each read on its own; never the company document.
    final supervisorFuture = resolvePermissionSupervisorContact(
      FirebaseFirestore.instance,
      permission,
    );

    Widget buildContent(BuildContext modalContext) {
      final theme = Theme.of(modalContext);
      final colorScheme = theme.colorScheme;
      return Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          isDesktop ? 20 : 0,
          20,
          20 + MediaQuery.viewInsetsOf(modalContext).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.person_rounded,
                    color: colorScheme.primary,
                    size: 28,
                  ),
                ),
                const SizedBox(width: TashilSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocalizations.of(context)!.mppSupervisorDetails,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        permission.companyName,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            FutureBuilder<Map<String, dynamic>?>(
              future: supervisorFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: TashilSpacing.xxl,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const TashilLoadingIndicator(),
                          const SizedBox(height: TashilSpacing.lg),
                          Text(
                            AppLocalizations.of(context)!.mppSupervisorLoading,
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final supervisor = snapshot.data;
                final name =
                    supervisor?['name'] ??
                    AppLocalizations.of(context)!.mppCompanySupervisor;
                final phone = (supervisor?['phone'] ?? '').toString().trim();

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Divider(height: 24),
                    Container(
                      padding: const EdgeInsets.all(TashilSpacing.lg),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(TashilRadius.large),
                        border: Border.all(color: colorScheme.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.badge_rounded,
                                size: 18,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: TashilSpacing.sm),
                              Text(
                                AppLocalizations.of(context)!.mppSupervisorName,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  name,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: TashilSpacing.md),
                          Row(
                            children: [
                              Icon(
                                Icons.phone_rounded,
                                size: 18,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: TashilSpacing.sm),
                              Text(
                                AppLocalizations.of(context)!.mppPhoneNumber,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  phone.isNotEmpty
                                      ? phone
                                      : AppLocalizations.of(
                                          context,
                                        )!.mppPhoneNotRegistered,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: phone.isNotEmpty
                                            ? null
                                            : colorScheme.error,
                                      ),
                                  textDirection: TextDirection.ltr,
                                ),
                              ),
                            ],
                          ),
                          if (permission.department != null &&
                              permission.department!.isNotEmpty) ...[
                            const SizedBox(height: TashilSpacing.md),
                            Row(
                              children: [
                                Icon(
                                  Icons.category_rounded,
                                  size: 18,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(width: TashilSpacing.sm),
                                Text(
                                  AppLocalizations.of(
                                    context,
                                  )!.mppAllowedDepartment,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    photoDepartmentLabel(
                                      AppLocalizations.of(context)!,
                                      permission.department!,
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: colorScheme.primary,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: TashilSpacing.lg),
                    if (phone.isNotEmpty) ...[
                      Row(
                        children: [
                          Expanded(
                            // TAS-956: theme roles, no hand-picked green.
                            child: FilledButton.icon(
                              onPressed: () {
                                Navigator.pop(modalContext);
                                _openPhone(phone);
                              },
                              icon: const Icon(Icons.call_rounded, size: 20),
                              label: Text(
                                AppLocalizations.of(context)!.mppPhoneCall,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            // TAS-956: tonal, no WhatsApp brand hex.
                            child: FilledButton.tonalIcon(
                              onPressed: () {
                                Navigator.pop(modalContext);
                                _openWhatsApp(phone);
                              },
                              icon: const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 20,
                              ),
                              label: Text(
                                AppLocalizations.of(context)!.whatsapp,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(TashilSpacing.md),
                        decoration: BoxDecoration(
                          color: TashilSemanticColors.of(
                            context,
                          ).warningContainer,
                          borderRadius: BorderRadius.circular(
                            TashilRadius.medium,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: TashilSemanticColors.of(
                                context,
                              ).onWarningContainer,
                              size: 20,
                            ),
                            SizedBox(width: TashilSpacing.sm),
                            Expanded(
                              child: Text(
                                AppLocalizations.of(
                                  context,
                                )!.mppNoSupervisorPhone,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: TashilSemanticColors.of(
                                        context,
                                      ).onWarningContainer,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: TashilSpacing.lg),
            _buildConnectedActionGroup(
              colorScheme: colorScheme,
              cancelLabel: AppLocalizations.of(context)!.closeAction,
              onCancel: () => Navigator.pop(modalContext),
            ),
          ],
        ),
      );
    }

    if (isDesktop) {
      showDialog(
        context: context,
        builder: (dialogContext) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TashilRadius.extraLarge),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: buildContent(dialogContext),
          ),
        ),
      );
    } else {
      showM3ModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(TashilRadius.extraLarge),
          ),
        ),
        builder: (sheetContext) => buildContent(sheetContext),
      );
    }
  }

  Widget _buildPresetChip(
    StateSetter setModalState,
    String label,
    int days,
    DateTime startDate,
    DateTime currentEndDate,
    Function(DateTime) onSelect,
  ) {
    final targetDate = startDate.add(Duration(days: days));
    final isSelected =
        currentEndDate.year == targetDate.year &&
        currentEndDate.month == targetDate.month &&
        currentEndDate.day == targetDate.day;

    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) {
        setModalState(() {
          onSelect(targetDate);
        });
      },
    );
  }

  void _showEditDatesDialog(
    BuildContext parentContext,
    PhotoPermission permission,
  ) {
    final bloc = parentContext.read<PhotoPermissionBloc>();
    if (_desktop) {
      showPermissionDatesDialog(parentContext, permission).then((dates) {
        if (dates == null || bloc.isClosed) return;
        bloc.add(
          UpdatePhotoPermissionDatesRequested(
            organizationUID: permission.organizationUID,
            companyUID: permission.companyUID,
            permissionId: permission.uid,
            startDate: dates.start,
            endDate: dates.end,
          ),
        );
      });
      return;
    }
    DateTime tempStart = permission.startDate;
    DateTime tempEnd = permission.endDate;
    final theme = Theme.of(parentContext);
    final colorScheme = theme.colorScheme;
    final dateFormat = DateFormat('yyyy-MM-dd');
    final isDesktop = MediaQuery.sizeOf(parentContext).width > 768;

    Widget buildContent(BuildContext modalContext, StateSetter setModalState) {
      final diffDays = tempEnd.difference(tempStart).inDays;
      final isInvalid = tempEnd.isBefore(tempStart);

      return Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          isDesktop ? 20 : 0,
          20,
          20 + MediaQuery.viewInsetsOf(modalContext).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(TashilSpacing.sm),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(TashilRadius.medium),
                    ),
                    child: Icon(
                      Icons.edit_calendar_rounded,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: TashilSpacing.md),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context)!.mppEditDurationTitle,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: TashilSpacing.md),
              Text(
                AppLocalizations.of(
                  context,
                )!.mppCompanyLabel(permission.companyName),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (permission.department != null &&
                  permission.department!.isNotEmpty) ...[
                const SizedBox(height: TashilSpacing.xs),
                Text(
                  AppLocalizations.of(context)!.departmentLabel(
                    photoDepartmentLabel(
                      AppLocalizations.of(context)!,
                      permission.department!,
                    ),
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
              ],
              const SizedBox(height: TashilSpacing.lg),
              // كرت اختيار تاريخ البداية
              InkWell(
                borderRadius: BorderRadius.circular(TashilRadius.medium),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: modalContext,
                    initialDate: tempStart,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) {
                    setModalState(() {
                      tempStart = picked;
                      if (tempEnd.isBefore(tempStart)) {
                        tempEnd = tempStart.add(const Duration(days: 30));
                      }
                    });
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: TashilSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: colorScheme.outlineVariant),
                    borderRadius: BorderRadius.circular(TashilRadius.medium),
                    color: colorScheme.surfaceContainerLow,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocalizations.of(context)!.mppStartDate,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: TashilSpacing.xs),
                          Text(
                            dateFormat.format(tempStart),
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 20,
                        color: colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: TashilSpacing.md),
              // كرت اختيار تاريخ النهاية
              InkWell(
                borderRadius: BorderRadius.circular(TashilRadius.medium),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: modalContext,
                    initialDate: tempEnd.isBefore(tempStart)
                        ? tempStart
                        : tempEnd,
                    firstDate: tempStart,
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) {
                    setModalState(() {
                      tempEnd = picked;
                    });
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: TashilSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: colorScheme.outlineVariant),
                    borderRadius: BorderRadius.circular(TashilRadius.medium),
                    color: colorScheme.surfaceContainerLow,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocalizations.of(context)!.mppEndDate,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: TashilSpacing.xs),
                          Text(
                            dateFormat.format(tempEnd),
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      Icon(
                        Icons.event_available_rounded,
                        size: 20,
                        color: colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // اختصارات المدد الشائعة
              Text(
                AppLocalizations.of(context)!.mppQuickDurations,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildPresetChip(
                      setModalState,
                      AppLocalizations.of(context)!.mppDaysCount(30),
                      30,
                      tempStart,
                      tempEnd,
                      (d) => tempEnd = d,
                    ),
                    const SizedBox(width: 6),
                    _buildPresetChip(
                      setModalState,
                      AppLocalizations.of(context)!.mppDaysCount(60),
                      60,
                      tempStart,
                      tempEnd,
                      (d) => tempEnd = d,
                    ),
                    const SizedBox(width: 6),
                    _buildPresetChip(
                      setModalState,
                      AppLocalizations.of(context)!.mppDaysCount(90),
                      90,
                      tempStart,
                      tempEnd,
                      (d) => tempEnd = d,
                    ),
                    const SizedBox(width: 6),
                    _buildPresetChip(
                      setModalState,
                      AppLocalizations.of(context)!.mppSixMonths,
                      180,
                      tempStart,
                      tempEnd,
                      (d) => tempEnd = d,
                    ),
                    const SizedBox(width: 6),
                    _buildPresetChip(
                      setModalState,
                      AppLocalizations.of(context)!.mppOneYear,
                      365,
                      tempStart,
                      tempEnd,
                      (d) => tempEnd = d,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // كرت عرض ملخص المدة المحتسبة
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isInvalid
                      ? colorScheme.errorContainer
                      : colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(TashilRadius.medium),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isInvalid
                          ? AppLocalizations.of(context)!.mppEndBeforeStart
                          : AppLocalizations.of(context)!.mppTotalDays,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isInvalid
                            ? colorScheme.error
                            : colorScheme.primary,
                      ),
                    ),
                    if (!isInvalid)
                      Text(
                        AppLocalizations.of(context)!.mppDaysCount(diffDays),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _buildConnectedActionGroup(
                colorScheme: colorScheme,
                cancelLabel: AppLocalizations.of(context)!.cancel,
                onCancel: () => Navigator.pop(modalContext),
                primaryLabel: AppLocalizations.of(context)!.mppSaveDuration,
                primaryIcon: Icons.check_rounded,
                onPrimary: isInvalid
                    ? null
                    : () {
                        Navigator.pop(modalContext);
                        bloc.add(
                          UpdatePhotoPermissionDatesRequested(
                            organizationUID: permission.organizationUID,
                            companyUID: permission.companyUID,
                            permissionId: permission.uid,
                            startDate: tempStart,
                            endDate: tempEnd,
                          ),
                        );
                      },
              ),
            ],
          ),
        ),
      );
    }

    if (isDesktop) {
      showDialog(
        context: parentContext,
        builder: (dialogContext) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TashilRadius.extraLarge),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: StatefulBuilder(
              builder: (context, setModalState) =>
                  buildContent(dialogContext, setModalState),
            ),
          ),
        ),
      );
    } else {
      showM3ModalBottomSheet(
        context: parentContext,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(TashilRadius.extraLarge),
          ),
        ),
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, setModalState) =>
              buildContent(sheetContext, setModalState),
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this)
      // TAS-595: a tab change by tap or by swipe ends the wait for the
      // focused request. _applyFocus locks before it moves the tab itself.
      ..addListener(_stopFocus);
    _loadPinnedDepartments();
    _loadData();
  }

  @override
  void didUpdateWidget(MarketingPermissionsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pendingRequest != widget.pendingRequest) {
      _tabController.index = 0;
      _loadData();
    }
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_stopFocus)
      ..dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _toggleExpandPermission(String id) {
    setState(() {
      if (_expandedPermissionIds.contains(id)) {
        _expandedPermissionIds.remove(id);
      } else {
        _expandedPermissionIds.add(id);
      }
    });
  }

  PhotoPermissionQueryScope get _queryScope =>
      PhotoPermissionQueryScope.forRole(
        role: widget.marketingDelegate.role,
        organizationUID: widget.marketingDelegate.organizationUID,
        companyUID: widget.marketingDelegate.companyUID,
      );

  void _loadData() {
    final scope = _queryScope;
    if (!scope.shouldQuery) {
      setState(() {});
      return;
    }
    context.read<PhotoPermissionBloc>().add(
      LoadPermissionsRequested(
        organizationUID: scope.organizationUID,
        companyUID: scope.companyUID,
      ),
    );
  }

  Future<void> _confirmDeletePermission(
    BuildContext context,
    PhotoPermission permission,
  ) async {
    final isDesktop = MediaQuery.sizeOf(context).width > 768;
    final colorScheme = Theme.of(context).colorScheme;

    Widget buildContent(BuildContext modalContext) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          isDesktop ? 20 : 0,
          20,
          20 + MediaQuery.viewInsetsOf(modalContext).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: colorScheme.error,
                  size: 28,
                ),
                const SizedBox(width: TashilSpacing.sm),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.sppDeleteTitle,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: TashilSpacing.md),
            Text(
              AppLocalizations.of(
                context,
              )!.mppDeleteQuestion(permission.companyName),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: TashilSpacing.md),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(TashilRadius.medium),
                border: Border.all(color: colorScheme.error),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: colorScheme.error,
                  ),
                  const SizedBox(width: TashilSpacing.sm),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context)!.mppDeleteWarning,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: colorScheme.error),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _buildConnectedActionGroup(
              colorScheme: colorScheme,
              cancelLabel: AppLocalizations.of(context)!.cancel,
              onCancel: () => Navigator.pop(modalContext, false),
              primaryLabel: AppLocalizations.of(context)!.sppDeleteForever,
              primaryIcon: Icons.delete_forever_rounded,
              primaryColor: colorScheme.error,
              onPrimary: () => Navigator.pop(modalContext, true),
            ),
          ],
        ),
      );
    }

    final bool? confirmed;
    if (isDesktop) {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TashilRadius.extraLarge),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: buildContent(dialogContext),
          ),
        ),
      );
    } else {
      confirmed = await showM3ModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(TashilRadius.extraLarge),
          ),
        ),
        builder: (sheetContext) => buildContent(sheetContext),
      );
    }

    if (confirmed == true && context.mounted) {
      context.read<PhotoPermissionBloc>().add(
        DeletePhotoPermissionRequested(
          organizationUID: permission.organizationUID,
          companyUID: permission.companyUID,
          permissionId: permission.uid,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_desktop) return _buildPermissions(theme);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          !_canApproveOrReject
              ? AppLocalizations.of(context)!.mppActiveTitle
              : AppLocalizations.of(context)!.mppManageTitle,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: AppLocalizations.of(context)!.mppRefresh,
            onPressed: _loadData,
          ),
        ],
        bottom: _isPromotionUser
            ? TabBar(
                controller: _tabController,
                indicatorColor: colorScheme.primary,
                labelColor: colorScheme.primary,
                unselectedLabelColor: colorScheme.onSurfaceVariant,
                tabs: [
                  Tab(
                    icon: const Icon(Icons.pending_actions_rounded),
                    text: AppLocalizations.of(context)!.mppTabPending,
                  ),
                  Tab(
                    icon: const Icon(Icons.verified_rounded),
                    text: AppLocalizations.of(context)!.mppTabOngoing,
                  ),
                ],
              )
            : null,
      ),
      body: _buildPermissions(theme),
    );
  }

  Widget _buildPermissions(ThemeData theme) {
    return BlocConsumer<PhotoPermissionBloc, PhotoPermissionState>(
      buildWhen: (previous, current) =>
          current is PhotoPermissionsLoaded ||
          current is OngoingPermissionsLoaded ||
          current is PhotoPermissionError ||
          (current is PhotoPermissionLoading &&
              previous is! PhotoPermissionsLoaded &&
              previous is! OngoingPermissionsLoaded &&
              previous is! PhotoPermissionError),
      listener: (context, state) {
        if (state is PermissionActionSuccess) {
          showTashilSnackBar(
            context,
            photoPermissionActionText(
              AppLocalizations.of(context)!,
              state.result,
            ),
          );
          _loadData();
        } else if (state is PhotoPermissionActionSuccess) {
          showTashilSnackBar(
            context,
            photoPermissionActionText(
              AppLocalizations.of(context)!,
              state.result,
            ),
          );
          _loadData();
        } else if (state is PhotoPermissionError ||
            state is PhotoPermissionActionFailure) {
          final message = state is PhotoPermissionError
              ? state.message
              : photoPermissionActionFailureText(
                  AppLocalizations.of(context)!,
                  state as PhotoPermissionActionFailure,
                );
          showTashilSnackBar(context, message);
        }
      },
      builder: (context, state) {
        if (!_isPromotionUser) {
          return _buildOngoingTab(context, state, theme);
        }
        if (_desktop) {
          return ListenableBuilder(
            listenable: _tabController,
            builder: (context, _) => _showsPending
                ? _buildPendingReviewTab(context, state, theme)
                : _buildOngoingTab(context, state, theme),
          );
        }
        return TabBarView(
          controller: _tabController,
          children: [
            _buildPendingReviewTab(context, state, theme),
            _buildOngoingTab(context, state, theme),
          ],
        );
      },
    );
  }

  Future<void> _saveDepartmentFilter(Set<String> selected, bool pinned) async {
    setState(() {
      _selectedDepartments = selected;
      _isPinned = pinned;
    });
    final prefs = await SharedPreferences.getInstance();
    final key = 'pinned_photo_departments_${widget.marketingDelegate.uid}';
    if (pinned && selected.isNotEmpty) {
      await prefs.setStringList(key, selected.toList());
    } else {
      await prefs.remove(key);
      if (mounted) setState(() => _isPinned = false);
    }
  }

  void _showPinnedMessage(
    BuildContext context,
    Set<String> selected,
    bool pinned,
  ) {
    if (!pinned || selected.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    showTashilSnackBar(
      context,
      selected.length == 1
          ? l10n.mppPinnedOne(photoDepartmentLabel(l10n, selected.first))
          : l10n.mppPinnedMany(l10n.departmentsCount(selected.length)),
    );
  }

  Future<void> _showDepartmentFilterPicker(
    BuildContext context,
    ThemeData theme,
  ) async {
    if (_desktop) {
      final picked = await showPermissionDepartmentsDialog(
        context,
        selected: _selectedDepartments,
        pinned: _isPinned,
      );
      if (picked == null || !mounted) return;
      await _saveDepartmentFilter(picked.departments, picked.pinned);
      if (context.mounted) {
        _showPinnedMessage(context, picked.departments, picked.pinned);
      }
      return;
    }
    final colorScheme = theme.colorScheme;
    final isDesktop = MediaQuery.sizeOf(context).width > 768;

    Set<String> tempSelected = Set<String>.from(_selectedDepartments);
    bool tempPinned = _isPinned;

    Widget buildPickerContent(
      BuildContext modalContext,
      StateSetter setSheetState,
    ) {
      final isAll = tempSelected.isEmpty;
      return Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          isDesktop ? 20 : 0,
          20,
          24 + MediaQuery.viewInsetsOf(modalContext).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row
              Row(
                children: [
                  Icon(
                    Icons.tune_rounded,
                    color: colorScheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: TashilSpacing.sm),
                  Text(
                    AppLocalizations.of(context)!.mppFilterSheetTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  if (tempSelected.isNotEmpty)
                    TextButton.icon(
                      onPressed: () {
                        setSheetState(() => tempSelected.clear());
                      },
                      icon: const Icon(Icons.clear_all_rounded, size: 16),
                      label: Text(
                        AppLocalizations.of(context)!.mppAllDepartments,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: TashilSpacing.xs),
              Text(
                AppLocalizations.of(context)!.mppFilterSheetHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: TashilSpacing.lg),

              // Wrap of FilterChips for all 10 departments
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: Text(
                      AppLocalizations.of(context)!.mppAllDepartments,
                    ),
                    avatar: isAll
                        ? const Icon(Icons.check_circle_rounded, size: 16)
                        : const Icon(Icons.apps_rounded, size: 16),
                    selected: isAll,
                    onSelected: (val) {
                      setSheetState(() => tempSelected.clear());
                    },
                  ),
                  ...kPhotoPermissionDepartments.map((dept) {
                    final isSelected = tempSelected.contains(dept);
                    return FilterChip(
                      label: Text(
                        photoDepartmentLabel(
                          AppLocalizations.of(context)!,
                          dept,
                        ),
                      ),
                      selected: isSelected,
                      onSelected: (val) {
                        setSheetState(() {
                          if (val) {
                            tempSelected.add(dept);
                          } else {
                            tempSelected.remove(dept);
                          }
                        });
                      },
                    );
                  }),
                ],
              ),
              const SizedBox(height: 18),

              // Pin toggle card inside the selector
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: TashilSpacing.sm,
                ),
                decoration: BoxDecoration(
                  // TAS-956: pinned is a state, not a warning: tertiary.
                  color: tempPinned
                      ? colorScheme.tertiaryContainer
                      : colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(TashilRadius.large),
                  border: Border.all(
                    color: tempPinned
                        ? colorScheme.tertiary
                        : colorScheme.outlineVariant,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.push_pin_rounded,
                      size: 20,
                      color: tempPinned
                          ? colorScheme.onTertiaryContainer
                          : colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tempPinned
                                ? AppLocalizations.of(context)!.mppPinOn
                                : AppLocalizations.of(context)!.mppPinAsDefault,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: tempPinned
                                      ? colorScheme.onTertiaryContainer
                                      : colorScheme.onSurface,
                                ),
                          ),
                          Text(
                            tempSelected.isEmpty
                                ? AppLocalizations.of(context)!.mppPinAllHint
                                : AppLocalizations.of(context)!.mppPinSaveHint(
                                    AppLocalizations.of(
                                      context,
                                    )!.departmentsCount(tempSelected.length),
                                  ),
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: tempPinned,
                      activeTrackColor: colorScheme.tertiary,
                      thumbColor: WidgetStateProperty.resolveWith((states) {
                        if (states.contains(WidgetState.selected)) {
                          return colorScheme.onTertiary;
                        }
                        return null;
                      }),
                      onChanged: (val) {
                        setSheetState(() => tempPinned = val);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: TashilSpacing.lg),

              // Connected Action Button Group
              _buildConnectedActionGroup(
                colorScheme: colorScheme,
                cancelLabel: AppLocalizations.of(context)!.cancel,
                onCancel: () => Navigator.pop(modalContext),
                primaryLabel: tempSelected.isEmpty
                    ? AppLocalizations.of(context)!.mppShowAllDepartments
                    : AppLocalizations.of(context)!.mppApply(
                        AppLocalizations.of(
                          context,
                        )!.departmentsCount(tempSelected.length),
                      ),
                primaryIcon: Icons.check_rounded,
                primaryColor: colorScheme.primary,
                onPrimary: () async {
                  await _saveDepartmentFilter(tempSelected, tempPinned);
                  if (modalContext.mounted) {
                    Navigator.pop(modalContext);
                  }
                  if (context.mounted) {
                    _showPinnedMessage(context, tempSelected, tempPinned);
                  }
                },
              ),
            ],
          ),
        ),
      );
    }

    if (isDesktop) {
      await showDialog(
        context: context,
        builder: (dialogCtx) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TashilRadius.extraLarge),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: StatefulBuilder(
              builder: (ctx, setSheetState) =>
                  buildPickerContent(dialogCtx, setSheetState),
            ),
          ),
        ),
      );
    } else {
      await showM3ModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(TashilRadius.extraLarge),
          ),
        ),
        builder: (sheetCtx) => StatefulBuilder(
          builder: (ctx, setSheetState) =>
              buildPickerContent(sheetCtx, setSheetState),
        ),
      );
    }
  }

  Widget _buildDepartmentDropdownToolbar(ThemeData theme) {
    final isSelectedAll = _selectedDepartments.isEmpty;
    final l10n = AppLocalizations.of(context)!;
    final String currentLabel;
    if (isSelectedAll) {
      currentLabel = l10n.mppAllDepartments;
    } else if (_selectedDepartments.length == 1) {
      // TAS-906: the stored Arabic value stays the filter; only the label
      // follows the app language.
      currentLabel = photoDepartmentLabel(l10n, _selectedDepartments.first);
    } else if (_selectedDepartments.length == 2) {
      currentLabel = _selectedDepartments
          .map((d) => photoDepartmentLabel(l10n, d))
          .join(' + ');
    } else {
      currentLabel = AppLocalizations.of(
        context,
      )!.departmentsCount(_selectedDepartments.length); // TAS-404
    }

    // TAS-392: the department filter is a FilterChip that opens the picker,
    // and pinning is a toggle icon button (no amber, no hand-made pills).
    final chip = FilterChip(
      key: const Key('permissions_department_filter'),
      avatar: const Icon(Icons.category_rounded),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              currentLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const Icon(Icons.arrow_drop_down_rounded),
        ],
      ),
      selected: !isSelectedAll,
      showCheckmark: false,
      onSelected: (_) => _showDepartmentFilterPicker(context, theme),
    );
    final pin = IconButton(
      key: const Key('permissions_pin_filter'),
      isSelected: _isPinned,
      icon: const Icon(Icons.push_pin_outlined),
      selectedIcon: const Icon(Icons.push_pin_rounded),
      tooltip: _isPinned ? l10n.mppUnpinFilter : l10n.mppPinFilter,
      onPressed: _togglePinCurrentFilter,
    );
    if (_desktop) {
      return DesktopToolbar(
        leading: [
          if (_isPromotionUser)
            ButtonGroup<int>(
              key: const Key('permissions_desktop_tabs'),
              variant: ButtonGroupVariant.connected,
              selected: {_tabController.index},
              onSelectionChanged: (tab) => _tabController.index = tab.single,
              items: [
                ButtonGroupItem(value: 0, label: l10n.mppTabPending),
                ButtonGroupItem(value: 1, label: l10n.mppTabOngoing),
              ],
            ),
          if (!_showsPending) SizedBox(width: 360, child: _searchBar()),
          chip,
          pin,
        ],
        actions: [
          IconButton(
            key: const Key('permissions_desktop_refresh'),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: l10n.mppRefresh,
            onPressed: _loadData,
          ),
        ],
      );
    }
    return Row(
      children: [
        Flexible(child: chip),
        const Spacer(),
        pin,
      ],
    );
  }

  // شريط البحث المعتمد وفق معايير Material 3
  Widget _searchBar() => SearchBar(
    controller: _searchController,
    hintText: AppLocalizations.of(context)!.mppSearchHint,
    leading: const Icon(Icons.search_rounded),
    trailing: [
      if (_searchQuery.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.clear_rounded, size: 20),
          tooltip: AppLocalizations.of(context)!.mppClearSearch,
          onPressed: () {
            // TAS-403: drop the focus too, or the keyboard comes
            // back when the next dialog or sheet closes.
            FocusManager.instance.primaryFocus?.unfocus();
            _searchController.clear();
            setState(() => _searchQuery = '');
          },
        ),
    ],
    elevation: const WidgetStatePropertyAll(0),
    // TAS-403: a tap anywhere else ends the search focus first.
    onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    onChanged: (val) => setState(() => _searchQuery = val),
  );

  Widget _buildPendingReviewTab(
    BuildContext context,
    PhotoPermissionState state,
    ThemeData theme,
  ) {
    if (state is PhotoPermissionLoading) {
      return Center(
        child: _desktop
            ? const DelayedLoadingIndicator()
            : const TashilLoadingIndicator(),
      );
    }

    if (state is PhotoPermissionError || !_queryScope.shouldQuery) {
      return _buildPermissionsLoadError(
        Theme.of(context),
        state is PhotoPermissionError
            ? state.message
            : AppLocalizations.of(context)!.mppNoScope,
      );
    }

    if (state is PhotoPermissionsLoaded) {
      _applyFocus(state.permissions);
      // فلترة الطلبات المعلقة فقط
      var pendingPermissions = state.permissions.where(_isPending).toList();

      // فلترة حسب مجموعة الأقسام المحددة
      if (_selectedDepartments.isNotEmpty) {
        pendingPermissions = pendingPermissions
            .where(
              (p) =>
                  p.uid == _focusId ||
                  (p.department != null &&
                      _selectedDepartments.contains(p.department)),
            )
            .toList();
      }
      pendingPermissions = focusPermissionFirst(pendingPermissions, _focusId);
      final l10n = AppLocalizations.of(context)!;
      final emptyText = _selectedDepartments.isNotEmpty
          ? l10n.mppNoPendingInDepartments
          : l10n.mppNoPending;
      if (_desktop) {
        return _buildDesktopList(theme, pendingPermissions, emptyText);
      }

      return Column(
        children: [
          // شريط فلترة الأقسام وخاصية التثبيت
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TashilSpacing.lg,
              TashilSpacing.md,
              TashilSpacing.lg,
              6,
            ),
            child: _buildDepartmentDropdownToolbar(theme),
          ),
          const Divider(height: 1),
          Expanded(
            child: pendingPermissions.isEmpty
                ? _buildEmptyState(theme, emptyText)
                : ListView.builder(
                    padding: const EdgeInsets.all(TashilSpacing.lg),
                    itemCount: pendingPermissions.length,
                    itemBuilder: (context, index) {
                      final permission = pendingPermissions[index];
                      return _buildPendingCard(context, permission, theme);
                    },
                  ),
          ),
        ],
      );
    }

    return Center(child: Text(AppLocalizations.of(context)!.mppLoadingData));
  }

  Widget _buildOngoingTab(
    BuildContext context,
    PhotoPermissionState state,
    ThemeData theme,
  ) {
    if (state is PhotoPermissionLoading) {
      return Center(
        child: _desktop
            ? const DelayedLoadingIndicator()
            : const TashilLoadingIndicator(),
      );
    }

    if (state is PhotoPermissionError || !_queryScope.shouldQuery) {
      return _buildPermissionsLoadError(
        Theme.of(context),
        state is PhotoPermissionError
            ? state.message
            : AppLocalizations.of(context)!.mppNoScope,
      );
    }

    if (state is OngoingPermissionsLoaded || state is PhotoPermissionsLoaded) {
      final permissions = state is OngoingPermissionsLoaded
          ? state.permissions
          : (state as PhotoPermissionsLoaded).permissions;
      _applyFocus(permissions);

      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);

      final activeList = permissions
          .where(
            (p) =>
                p.status.toLowerCase() == 'approved' &&
                p.isSupervisorEnabled != false &&
                !p.startDate.isAfter(todayEnd) &&
                !p.endDate.isBefore(todayStart),
          )
          .toList();

      final pendingList = permissions
          .where((p) => p.status.toLowerCase() == 'pending')
          .toList();

      final expiredList = permissions
          .where(
            (p) =>
                p.status.toLowerCase() == 'rejected' ||
                p.endDate.isBefore(todayStart) ||
                p.isSupervisorEnabled == false,
          )
          .toList();

      List<PhotoPermission> filtered = [];
      if (!_canApproveOrReject) {
        // مستخدم التسويق ليس له أحقية سوى في رؤية الأذونات النشطة فقط
        filtered = activeList;
      } else if (_selectedStatusFilter == 'active') {
        filtered = activeList;
      } else if (_selectedStatusFilter == 'pending') {
        filtered = pendingList;
      } else if (_selectedStatusFilter == 'expired') {
        filtered = expiredList;
      } else {
        filtered = permissions; // 'all'
      }

      // تصفية حسب مجموعة الأقسام المحددة
      if (_selectedDepartments.isNotEmpty) {
        filtered = filtered
            .where(
              (p) =>
                  p.uid == _focusId ||
                  (p.department != null &&
                      _selectedDepartments.contains(p.department)),
            )
            .toList();
      }

      // تصفية نتائج البحث باسم الشركة أو كود الشركة أو اسم الفرع أو القسم
      if (_searchQuery.trim().isNotEmpty) {
        final query = _searchQuery.trim().toLowerCase();
        filtered = filtered.where((p) {
          final matchName = p.companyName.toLowerCase().contains(query);
          final matchCode =
              p.companyCode != null && p.companyCode.toString().contains(query);
          final matchBranch = p.branchNames.any(
            (b) => b.toLowerCase().contains(query),
          );
          final dept = p.department;
          final matchDept =
              dept != null &&
              (dept.toLowerCase().contains(query) ||
                  photoDepartmentLabel(
                    AppLocalizations.of(context)!,
                    dept,
                  ).toLowerCase().contains(query));
          return matchName || matchCode || matchBranch || matchDept;
        }).toList();
      }
      // TAS-584: the request a push opened the screen on is always shown,
      // first: a chain admin (no pending tab, active list only) gets the new
      // pending request too, read-only (_canReview is false for them).
      final focusId = _focusId;
      if (focusId != null && !filtered.any((p) => p.uid == focusId)) {
        final focused = permissions.where((p) => p.uid == focusId);
        if (focused.isNotEmpty) filtered = [focused.first, ...filtered];
      }
      filtered = focusPermissionFirst(filtered, focusId);

      final l10n = AppLocalizations.of(context)!;
      final String emptyText;
      if (_searchQuery.isNotEmpty) {
        emptyText = l10n.mppNoSearchResults(_searchQuery);
      } else if (_selectedDepartments.isNotEmpty) {
        emptyText = l10n.mppNoPermissionsInDepartments;
      } else if (!_canApproveOrReject) {
        emptyText = l10n.mppNoActivePermissions;
      } else {
        emptyText = l10n.mppNoPermissions;
      }
      if (_desktop) return _buildDesktopList(theme, filtered, emptyText);

      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TashilSpacing.lg,
              TashilSpacing.md,
              TashilSpacing.lg,
              6,
            ),
            child: _searchBar(),
          ),

          // فلاتر الحالة (تظهر فقط لمن له صلاحية الاعتماد والإدارة - أما موظف التسويق فيرى النشطة فقط بدون فلتر)
          if (_canApproveOrReject)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                TashilSpacing.lg,
                TashilSpacing.xs,
                TashilSpacing.lg,
                TashilSpacing.xs,
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    // TAS-956: FilterChip with theme defaults (the old choice chip is
                    // not an M3 variant); one status at a time.
                    for (final (key, label) in [
                      (
                        'all',
                        AppLocalizations.of(
                          context,
                        )!.sppFilterAll(permissions.length),
                      ),
                      (
                        'active',
                        AppLocalizations.of(
                          context,
                        )!.sppFilterActive(activeList.length),
                      ),
                      (
                        'pending',
                        AppLocalizations.of(
                          context,
                        )!.sppFilterPending(pendingList.length),
                      ),
                      (
                        'expired',
                        AppLocalizations.of(
                          context,
                        )!.mppFilterExpiredRejected(expiredList.length),
                      ),
                    ])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: TashilSpacing.sm,
                        ),
                        child: FilterChip(
                          label: Text(label),
                          selected: _selectedStatusFilter == key,
                          onSelected: (val) {
                            if (val) {
                              setState(() {
                                _stopFocus();
                                _selectedStatusFilter = key;
                              });
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),

          // شريط فلترة الأقسام وخاصية التثبيت
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TashilSpacing.lg,
              TashilSpacing.xs,
              TashilSpacing.lg,
              6,
            ),
            child: _buildDepartmentDropdownToolbar(theme),
          ),

          Expanded(
            child: filtered.isEmpty
                ? _buildEmptyState(theme, emptyText)
                : ListView.builder(
                    padding: const EdgeInsets.all(TashilSpacing.lg),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final permission = filtered[index];
                      return _buildOngoingCard(context, permission, theme);
                    },
                  ),
          ),
        ],
      );
    }

    return Center(child: Text(AppLocalizations.of(context)!.mppLoadingOngoing));
  }

  Widget _buildDesktopList(
    ThemeData theme,
    List<PhotoPermission> permissions,
    String emptyText,
  ) => DesktopContent(
    maxWidth: DesktopContent.tableWidth,
    builder: (context, margin, width) {
      final table = DesktopTable.fits(context, width);
      final tableColumns = _tableColumns(AppLocalizations.of(context)!);
      final columns = desktopCardColumns(context, width);
      final rows = permissions.slices(columns).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: margin),
            child: _buildDepartmentDropdownToolbar(theme),
          ),
          Expanded(
            child: rows.isEmpty
                ? _buildEmptyState(theme, emptyText)
                : ListView.builder(
                    key: const Key('permissions_desktop_list'),
                    padding: EdgeInsetsDirectional.fromSTEB(
                      margin,
                      0,
                      margin,
                      TashilSpacing.xl,
                    ),
                    itemCount: table ? permissions.length + 1 : rows.length,
                    itemBuilder: (context, i) => !table
                        ? desktopCardRow([
                            for (final p in rows[i])
                              _buildOngoingCard(context, p, theme),
                          ], columns: columns)
                        : i == 0
                        ? DesktopTableHeader(columns: tableColumns)
                        : _permissionRow(
                            permissions[i - 1],
                            tableColumns,
                            last: i == permissions.length,
                          ),
                  ),
          ),
        ],
      );
    },
  );

  Widget _buildEmptyState(ThemeData theme, String text) {
    if (_desktop) {
      return Center(
        child: EmptyState(icon: Icons.inbox_rounded, title: text),
      );
    }
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.inbox_rounded,
            size: 64,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: TashilSpacing.lg),
          Text(
            text,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingCard(
    BuildContext context,
    PhotoPermission permission,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final dateFormat = DateFormat('yyyy-MM-dd');
    final daysCount = permission.endDate
        .difference(permission.startDate)
        .inDays;
    final isExpanded = _expandedPermissionIds.contains(permission.uid);

    return Card(
      margin: const EdgeInsets.only(bottom: TashilSpacing.md),
      color: colorScheme.surfaceContainerLow,
      elevation: isExpanded ? 2.5 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TashilRadius.large),
        side: permission.uid == _focusId
            ? BorderSide(color: colorScheme.primary, width: 2)
            : BorderSide(
                color: isExpanded
                    ? colorScheme.primary
                    : colorScheme.outlineVariant,
                width: isExpanded ? 1.2 : 1.0,
              ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _toggleExpandPermission(permission.uid),
        borderRadius: BorderRadius.circular(TashilRadius.large),
        child: Padding(
          padding: const EdgeInsets.all(TashilSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // السطر الرئيسي: اسم الشركة والكود على اليمين وشارة الحالة مع سهم التوسيع على اليسار
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: CompanyNameWithCode(
                      organizationUID: permission.organizationUID.isNotEmpty
                          ? permission.organizationUID
                          : widget.marketingDelegate.organizationUID,
                      companyUID: permission.companyUID,
                      companyName: permission.companyName,
                      companyCode: permission.companyCode,
                      twoLines: true,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      codeStyle: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(
                            fontWeight: FontWeight.w500,
                            color: colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                  const SizedBox(width: TashilSpacing.sm),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: TashilSpacing.sm,
                          vertical: TashilSpacing.xs,
                        ),
                        // TAS-956: pending = warning container pair.
                        decoration: BoxDecoration(
                          color: TashilSemanticColors.of(
                            context,
                          ).warningContainer,
                          borderRadius: BorderRadius.circular(
                            TashilRadius.small,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 13,
                              color: TashilSemanticColors.of(
                                context,
                              ).onWarningContainer,
                            ),
                            SizedBox(width: TashilSpacing.xs),
                            Text(
                              AppLocalizations.of(
                                context,
                              )!.mppStatusAwaitingApproval,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: TashilSemanticColors.of(
                                      context,
                                    ).onWarningContainer,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: TashilSpacing.xs),
                      AnimatedRotation(
                        turns: isExpanded ? 0.5 : 0.0,
                        duration: AppMotionDurations.short4,
                        curve: AppMotionCurves.emphasized,
                        child: Icon(
                          Icons.expand_more_rounded,
                          color: colorScheme.onSurfaceVariant,
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              // السطر الثاني: القسم على اليمين وشيبس "بواسطة" على أقصى الشمال
              if ((permission.department != null &&
                      permission.department!.isNotEmpty) ||
                  (permission.approvedBy != null &&
                      permission.approvedBy!.trim().isNotEmpty)) ...[
                const SizedBox(height: TashilSpacing.sm),
                Row(
                  children: [
                    if (permission.department != null &&
                        permission.department!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(
                            TashilRadius.small,
                          ),
                          border: Border.all(color: colorScheme.primary),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.category_rounded,
                              size: 11,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: TashilSpacing.xs),
                            Text(
                              AppLocalizations.of(context)!.departmentLabel(
                                photoDepartmentLabel(
                                  AppLocalizations.of(context)!,
                                  permission.department!,
                                ),
                              ),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    const Spacer(),
                    if (permission.approvedBy != null &&
                        permission.approvedBy!.trim().isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: TashilSpacing.sm,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          borderRadius: BorderRadius.circular(
                            TashilRadius.small,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: colorScheme.primary,
                              blurRadius: 3,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.person_rounded,
                              size: 11,
                              color: colorScheme.onPrimary,
                            ),
                            const SizedBox(width: TashilSpacing.xs),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.sizeOf(context).width * 0.48,
                              ),
                              child: ApproverNameText(
                                approvedBy: permission.approvedBy!,
                                organizationUID:
                                    permission.organizationUID.isNotEmpty
                                    ? permission.organizationUID
                                    : widget.marketingDelegate.organizationUID,
                                companyUID: permission.companyUID,
                                currentUserUid: widget.marketingDelegate.uid,
                                currentUserName:
                                    widget.marketingDelegate.fullName,
                                prefix: '',
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: colorScheme.onPrimary,
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],

              // التفاصيل المنسدلة عند النقر عبر M3 Motion
              AnimatedCrossFade(
                firstChild: const SizedBox(width: double.infinity, height: 0),
                secondChild: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(height: 18),
                    // سطر التواريخ وتعديل المدة
                    InkWell(
                      onTap: _canEditDatesNow(permission)
                          ? () => _showEditDatesDialog(context, permission)
                          : null,
                      borderRadius: BorderRadius.circular(TashilRadius.small),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Icon(
                              Icons.date_range_rounded,
                              size: 16,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              AppLocalizations.of(context)!.sppDateRange(
                                dateFormat.format(permission.startDate),
                                dateFormat.format(permission.endDate),
                              ),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '(${AppLocalizations.of(context)!.mppDaysCount(daysCount)})',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            if (_canEditDatesNow(permission)) ...[
                              const Spacer(),
                              Icon(
                                Icons.edit_calendar_rounded,
                                size: 16,
                                color: colorScheme.primary,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: TashilSpacing.sm),
                    // زر الفروع المعتمدة المدمج
                    InkWell(
                      onTap: () => _showBranchesDialog(
                        context,
                        permission.companyName,
                        permission.branchNames,
                      ),
                      borderRadius: BorderRadius.circular(TashilRadius.small),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(
                            TashilRadius.small,
                          ),
                          border: Border.all(color: colorScheme.outlineVariant),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.store_rounded,
                              size: 15,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              AppLocalizations.of(
                                context,
                              )!.mppRequestedBranches(
                                permission.branchNames.length,
                              ),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                            ),
                            const SizedBox(width: TashilSpacing.xs),
                            Icon(
                              Icons.visibility_rounded,
                              size: 14,
                              color: colorScheme.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 18),
                    // صف أزرار الموافقة والرفض والتواصل
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            if (_canContactSupervisor)
                              IconButton.filled(
                                onPressed: () =>
                                    _showSupervisorDialog(context, permission),
                                icon: const Icon(
                                  Icons.phone_in_talk_rounded,
                                  size: 20,
                                ),
                                tooltip: AppLocalizations.of(
                                  context,
                                )!.mppContactSupervisor,
                                style: IconButton.styleFrom(
                                  padding: const EdgeInsets.all(
                                    TashilSpacing.sm,
                                  ),
                                  minimumSize: const Size(36, 36),
                                ),
                              ),
                            if (_canDeleteFor(permission)) ...[
                              if (_canContactSupervisor)
                                const SizedBox(width: 6),
                              IconButton.filled(
                                onPressed: () => _confirmDeletePermission(
                                  context,
                                  permission,
                                ),
                                tooltip: AppLocalizations.of(
                                  context,
                                )!.sppDeleteTooltip,
                                icon: const Icon(
                                  Icons.delete_forever_rounded,
                                  size: 20,
                                ),
                                style: IconButton.styleFrom(
                                  padding: const EdgeInsets.all(
                                    TashilSpacing.sm,
                                  ),
                                  minimumSize: const Size(36, 36),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (_canReview(permission))
                          Row(
                            children: [
                              OutlinedButton.icon(
                                onPressed: () {
                                  context.read<PhotoPermissionBloc>().add(
                                    ApprovePermissionRequested(
                                      organizationUID:
                                          permission.organizationUID,
                                      companyUID: permission.companyUID,
                                      permissionId: permission.uid,
                                      status: 'rejected',
                                      approvedBy: _approverText,
                                    ),
                                  );
                                },
                                style: OutlinedButton.styleFrom(
                                  // Destructive action: error outline.
                                  foregroundColor: colorScheme.error,
                                  side: BorderSide(color: colorScheme.error),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: TashilSpacing.md,
                                    vertical: TashilSpacing.sm,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      TashilRadius.small,
                                    ),
                                  ),
                                ),
                                icon: const Icon(Icons.close_rounded, size: 16),
                                // TAS-956: no textTheme style here, so the label
                                // takes the button's foreground (onSuccess /
                                // error) instead of onSurface.
                                label: Text(
                                  AppLocalizations.of(context)!.rejectAction,
                                ),
                              ),
                              const SizedBox(width: TashilSpacing.sm),
                              FilledButton.icon(
                                onPressed: () {
                                  context.read<PhotoPermissionBloc>().add(
                                    ApprovePermissionRequested(
                                      organizationUID:
                                          permission.organizationUID,
                                      companyUID: permission.companyUID,
                                      permissionId: permission.uid,
                                      status: 'approved',
                                      approvedBy: _approverText,
                                    ),
                                  );
                                },
                                // TAS-956: approve = success roles.
                                style: FilledButton.styleFrom(
                                  backgroundColor: TashilSemanticColors.of(
                                    context,
                                  ).success,
                                  foregroundColor: TashilSemanticColors.of(
                                    context,
                                  ).onSuccess,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: TashilSpacing.md,
                                    vertical: TashilSpacing.sm,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      TashilRadius.small,
                                    ),
                                  ),
                                ),
                                icon: const Icon(Icons.check_rounded, size: 16),
                                // TAS-956: no textTheme style here, so the label
                                // takes the button's foreground (onSuccess /
                                // error) instead of onSurface.
                                label: Text(
                                  AppLocalizations.of(context)!.approveAction,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
                crossFadeState: isExpanded
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                duration: AppMotionDurations.medium2,
                reverseDuration: AppMotionDurations.short4,
                firstCurve: AppMotionCurves.emphasizedAccelerate,
                secondCurve: AppMotionCurves.emphasizedDecelerate,
                sizeCurve: AppMotionCurves.emphasized,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// TAS-392: one flat card per permission (no expand step): company and
  /// status on top, the facts as icon + text, actions at the bottom.
  Widget _buildOngoingCard(
    BuildContext context,
    PhotoPermission permission,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    // TAS-906: dates follow the app language (was fixed to Arabic).
    final dateFormat = dayLabelFormat(context, [
      permission.startDate,
      permission.endDate,
    ]);
    final daysCount = permission.endDate
        .difference(permission.startDate)
        .inDays;
    final orgUid = permission.organizationUID.isNotEmpty
        ? permission.organizationUID
        : widget.marketingDelegate.organizationUID;
    final canEditDates = _canEditDatesNow(permission);
    final canDelete = _canDeleteFor(permission);
    final isPendingReview = _isPending(permission) && _canReview(permission);

    Widget fact(IconData icon, Widget child) => Padding(
      padding: const EdgeInsetsDirectional.only(top: TashilSpacing.xs),
      child: Row(
        children: [
          Icon(icon, size: 18, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: TashilSpacing.sm),
          Expanded(child: child),
        ],
      ),
    );
    final factStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );

    return Card.filled(
      key: ValueKey('permission_card_${permission.uid}'),
      margin: const EdgeInsetsDirectional.only(bottom: TashilSpacing.sm),
      // TAS-584: outline the request a push opened the screen on.
      shape: permission.uid == _focusId
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(TashilRadius.large),
              side: BorderSide(color: colorScheme.primary, width: 2),
            )
          : null,
      clipBehavior: Clip.antiAlias,
      // TAS-400: keep the branch link and buttons as their own semantics
      // nodes (a Card merges its children by default, so TalkBack and
      // Maestro could not reach «N فروع»).
      semanticContainer: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          TashilSpacing.lg,
          TashilSpacing.lg,
          TashilSpacing.md,
          TashilSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(TashilRadius.medium),
                  ),
                  child: Icon(
                    Icons.photo_camera_rounded,
                    color: colorScheme.onPrimary,
                  ),
                ),
                const SizedBox(width: TashilSpacing.md),
                Expanded(
                  child: CompanyNameWithCode(
                    organizationUID: orgUid,
                    companyUID: permission.companyUID,
                    companyName: permission.companyName,
                    companyCode: permission.companyCode,
                    twoLines: true,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    codeStyle: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: TashilSpacing.sm),
                _buildStatusBadge(permission),
              ],
            ),
            const SizedBox(height: TashilSpacing.sm),
            fact(
              Icons.date_range_rounded,
              Text(
                l10n.mppCardDates(
                  dateFormat.format(permission.startDate),
                  dateFormat.format(permission.endDate),
                  l10n.mppDaysCount(daysCount),
                ),
                style: factStyle,
              ),
            ),
            fact(
              Icons.storefront_rounded,
              Align(
                alignment: AlignmentDirectional.centerStart,
                // TAS-552: ids (dev only) on the buttons of each permission, so
                // Maestro taps the journey's permission, not the newest one;
                // label = the visible text.
                child: _branchesLink(permission),
              ),
            ),
            if (permission.department != null &&
                permission.department!.isNotEmpty)
              fact(
                Icons.category_rounded,
                Text(
                  l10n.departmentLabel(
                    photoDepartmentLabel(l10n, permission.department!),
                  ),
                  style: factStyle,
                ),
              ),
            if (permission.approvedBy != null &&
                permission.approvedBy!.trim().isNotEmpty)
              fact(
                Icons.verified_user_rounded,
                ApproverNameText(
                  approvedBy: permission.approvedBy!,
                  organizationUID: orgUid,
                  companyUID: permission.companyUID,
                  currentUserUid: widget.marketingDelegate.uid,
                  currentUserName: widget.marketingDelegate.fullName,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: factStyle,
                ),
              ),
            if (permission.status.toLowerCase() == 'approved' &&
                _canReview(permission))
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.mppSupervisorEnabled,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Switch(
                    value: permission.isSupervisorEnabled,
                    onChanged: (val) async {
                      final bloc = context.read<PhotoPermissionBloc>();
                      // TAS-990: turning a permission off stops the
                      // delegates' photos, so it is confirmed first.
                      // Turning it on needs no question.
                      if (!val && !await _confirmPause(context, permission)) {
                        return;
                      }
                      bloc.add(
                        TogglePermissionRequested(
                          organizationUID: permission.organizationUID,
                          companyUID: permission.companyUID,
                          permissionId: permission.uid,
                          isEnabled: val,
                        ),
                      );
                    },
                  ),
                ],
              ),
            const SizedBox(height: TashilSpacing.sm),
            Row(
              children: [
                if (isPendingReview) ...[
                  TextButton(
                    onPressed: () {
                      context.read<PhotoPermissionBloc>().add(
                        ApprovePermissionRequested(
                          organizationUID: permission.organizationUID,
                          companyUID: permission.companyUID,
                          permissionId: permission.uid,
                          status: 'rejected',
                          approvedBy: _approverText,
                        ),
                      );
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: colorScheme.error,
                    ),
                    child: Text(l10n.mppReject),
                  ),
                  const SizedBox(width: TashilSpacing.sm),
                  FilledButton(
                    onPressed: () {
                      context.read<PhotoPermissionBloc>().add(
                        ApprovePermissionRequested(
                          organizationUID: permission.organizationUID,
                          companyUID: permission.companyUID,
                          permissionId: permission.uid,
                          status: 'approved',
                          approvedBy: _approverText,
                        ),
                      );
                    },
                    child: Text(l10n.mppApproveAction),
                  ),
                ] else if (!_isPending(permission))
                  // TAS-595: a pending request has no field photos yet.
                  _photosButton(permission),
                const Spacer(),
                if (_canContactSupervisor) _callSupervisorButton(permission),
                if (canEditDates || canDelete || isPendingReview)
                  _permissionMenu(permission),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _branchesLink(PhotoPermission permission) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return tashilMaestroDevSemantics(
      identifier: 'permission_branches_${permission.uid}',
      label: permission.branchNames.length == 1
          ? permission.branchNames.first
          : l10n.mppBranchesCount(permission.branchNames.length),
      button: true,
      child: InkWell(
        onTap: () => _showBranchesDialog(
          context,
          permission.companyName,
          permission.branchNames,
        ),
        // F-19: a 48dp target, the text alone is 21dp high.
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: kMinInteractiveDimension,
            minWidth: kMinInteractiveDimension,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              permission.branchNames.length == 1
                  ? permission.branchNames.first
                  : l10n.mppBranchesCount(permission.branchNames.length),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.primary,
                decoration: TextDecoration.underline,
                decorationColor: colorScheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _photosButton(PhotoPermission permission) {
    final l10n = AppLocalizations.of(context)!;
    return tashilMaestroDevSemantics(
      identifier: 'permission_photos_${permission.uid}',
      label: l10n.mppFieldPhotos,
      button: true,
      child: FilledButton.tonalIcon(
        key: ValueKey('permission_photos_${permission.uid}'),
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (routeContext) => BlocProvider(
                create: (_) => di.sl<PhotoPermissionBloc>(),
                child: CapturedPhotosViewScreen(
                  photoPermission: permission,
                  // TAS-402: branch marketing may not delete field photos.
                  canDeletePhotos:
                      widget.marketingDelegate.role != UserRole.marketing,
                ),
              ),
            ),
          );
        },
        icon: const Icon(Icons.collections_rounded),
        label: Text(l10n.mppFieldPhotos),
      ),
    );
  }

  Widget _callSupervisorButton(PhotoPermission permission) {
    final l10n = AppLocalizations.of(context)!;
    return tashilMaestroDevSemantics(
      identifier: 'permission_call_${permission.uid}',
      label: l10n.mppContactSupervisor,
      button: true,
      child: IconButton.filled(
        key: ValueKey('permission_call_${permission.uid}'),
        onPressed: () => _showSupervisorDialog(context, permission),
        icon: const Icon(Icons.phone_in_talk_rounded),
        tooltip: l10n.mppContactSupervisor,
      ),
    );
  }

  bool _hasMenu(PhotoPermission permission) =>
      _canEditDatesNow(permission) ||
      _canDeleteFor(permission) ||
      (_isPending(permission) && _canReview(permission));

  Widget _permissionMenu(PhotoPermission permission) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final canEditDates = _canEditDatesNow(permission);
    final canDelete = _canDeleteFor(permission);
    final isPendingReview = _isPending(permission) && _canReview(permission);
    return MenuAnchor(
      menuChildren: [
        if (isPendingReview)
          MenuItemButton(
            leadingIcon: const Icon(Icons.collections_rounded),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (routeContext) => BlocProvider(
                    create: (_) => di.sl<PhotoPermissionBloc>(),
                    child: CapturedPhotosViewScreen(
                      photoPermission: permission,
                      // TAS-402: branch marketing may not delete field photos.
                      canDeletePhotos:
                          widget.marketingDelegate.role != UserRole.marketing,
                    ),
                  ),
                ),
              );
            },
            child: Text(l10n.mppFieldPhotos),
          ),
        if (canEditDates)
          MenuItemButton(
            leadingIcon: const Icon(Icons.edit_calendar_rounded),
            onPressed: () => _showEditDatesDialog(context, permission),
            child: Text(l10n.mppEditDuration),
          ),
        if (canDelete)
          MenuItemButton(
            leadingIcon: Icon(
              Icons.delete_outline_rounded,
              color: colorScheme.error,
            ),
            onPressed: () => _confirmDeletePermission(context, permission),
            child: Text(
              l10n.mppDeletePermission,
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(color: colorScheme.error),
            ),
          ),
      ],
      builder: (context, controller, _) => tashilMaestroDevSemantics(
        identifier: 'permission_menu_${permission.uid}',
        label: l10n.mppPermissionOptions,
        button: true,
        child: IconButton(
          key: ValueKey('permission_menu_${permission.uid}'),
          icon: const Icon(Icons.more_vert_rounded),
          tooltip: l10n.mppPermissionOptions,
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
        ),
      ),
    );
  }

  /// TAS-1166: the permissions as a table on a wide desktop page. The
  /// reviewers' decisions and the supervisor switch are not in it: nobody
  /// with them has this page (see [_buildDesktopList]).
  List<DesktopTableColumn> _tableColumns(AppLocalizations l10n) => [
    DesktopTableColumn(l10n.companyLabel, flex: 5),
    DesktopTableColumn(l10n.hrTabsColStatus, flex: 3),
    DesktopTableColumn(l10n.attDurationLabel, flex: 5),
    DesktopTableColumn(l10n.branches, flex: 3),
    DesktopTableColumn(l10n.sapDepartmentColumn, flex: 3),
    // A request nobody approved yet has no approver, photos or date change.
    if (!_showsPending) ...[
      DesktopTableColumn(l10n.tableApprovedBy, flex: 4, showFrom: 1000),
      DesktopTableColumn(
        l10n.ltColActions,
        width: _canContactSupervisor ? 300 : 248,
      ),
    ],
  ];

  Widget _permissionRow(
    PhotoPermission permission,
    List<DesktopTableColumn> columns, {
    required bool last,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final dates = dayLabelFormat(context, [
      permission.startDate,
      permission.endDate,
    ]);
    final orgUid = permission.organizationUID.isNotEmpty
        ? permission.organizationUID
        : widget.marketingDelegate.organizationUID;
    final department = permission.department ?? '';
    final approver = permission.approvedBy?.trim() ?? '';
    return DesktopTableRow(
      key: ValueKey('permission_row_${permission.uid}'),
      columns: columns,
      last: last,
      selected: permission.uid == _focusId,
      cells: [
        CompanyNameWithCode(
          organizationUID: orgUid,
          companyUID: permission.companyUID,
          companyName: permission.companyName,
          companyCode: permission.companyCode,
          style: theme.textTheme.titleSmall,
          codeStyle: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
        _buildStatusBadge(permission),
        DesktopTableText(
          l10n.tableDateRange(
            dates.format(permission.startDate),
            dates.format(permission.endDate),
          ),
          detail: l10n.mppDaysCount(
            permission.endDate.difference(permission.startDate).inDays,
          ),
        ),
        _branchesLink(permission),
        if (department.isEmpty)
          DesktopTableText('—', color: muted)
        else
          DesktopTableText(photoDepartmentLabel(l10n, department)),
        if (!_showsPending) ...[
          if (approver.isEmpty)
            DesktopTableText('—', color: muted)
          else
            ApproverNameText(
              approvedBy: approver,
              organizationUID: orgUid,
              companyUID: permission.companyUID,
              currentUserUid: widget.marketingDelegate.uid,
              currentUserName: widget.marketingDelegate.fullName,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: theme.textTheme.bodyMedium,
            ),
          Row(
            spacing: TashilSpacing.xs,
            children: [
              // TAS-595: a pending request has no field photos yet.
              if (!_isPending(permission))
                Flexible(child: _photosButton(permission)),
              if (_canContactSupervisor) _callSupervisorButton(permission),
              if (_hasMenu(permission)) _permissionMenu(permission),
            ],
          ),
        ],
      ],
    );
  }

  /// TAS-990: asks before the supervisor switch turns a permission off.
  Future<bool> _confirmPause(
    BuildContext context,
    PhotoPermission permission,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showTashilDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.mppPauseTitle),
        content: Text(l10n.mppPauseBody(permission.companyName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(l10n.mppPauseConfirm),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  /// Compact status pill (TAS-392): container role + its on colour, no
  /// border. TAS-956: pending = warning, active = success; rejected and
  /// expired are values, not errors, so they stay neutral.
  Widget _buildStatusBadge(PhotoPermission permission) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final status = permission.status.toLowerCase();
    final l10n = AppLocalizations.of(context)!;
    final semantic = TashilSemanticColors.of(context);

    final (String label, Color bg, Color fg) = switch (status) {
      'pending' => (
        l10n.mppStatusAwaitingApproval,
        semantic.warningContainer,
        semantic.onWarningContainer,
      ),
      'rejected' => (
        l10n.sppStatusRejected,
        colorScheme.surfaceContainerHighest,
        colorScheme.onSurfaceVariant,
      ),
      _ when permission.endDate.isBefore(todayStart) => (
        l10n.mppStatusExpired,
        colorScheme.surfaceContainerHighest,
        colorScheme.onSurfaceVariant,
      ),
      _ when !permission.isSupervisorEnabled => (
        l10n.mppStatusPaused,
        colorScheme.surfaceContainerHighest,
        colorScheme.onSurfaceVariant,
      ),
      _ => (
        l10n.mppStatusActive,
        semantic.successContainer,
        semantic.onSuccessContainer,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: TashilSpacing.sm,
        vertical: TashilSpacing.xs / 2,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(TashilRadius.full),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildPermissionsLoadError(ThemeData theme, String message) {
    if (_desktop) {
      return Center(
        child: EmptyState(
          icon: Icons.error_outline_rounded,
          title: message,
          action: FilledButton.tonalIcon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(AppLocalizations.of(context)!.retry),
          ),
        ),
      );
    }
    final colorScheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(TashilSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 40,
              color: colorScheme.error,
            ),
            const SizedBox(height: TashilSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: TashilSpacing.lg),
            FilledButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(AppLocalizations.of(context)!.retry),
            ),
          ],
        ),
      ),
    );
  }
}

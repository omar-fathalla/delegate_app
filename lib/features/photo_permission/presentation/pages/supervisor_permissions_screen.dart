import 'package:delegate_app/features/photo_permission/presentation/utils/photo_permission_action_text.dart';
import 'package:delegate_app/features/photo_permission/domain/permission_focus.dart';
import 'package:delegate_app/features/photo_permission/presentation/utils/photo_permission_error_text.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import '../widgets/company_name_with_code.dart';
import '../bloc/photo_permission_bloc.dart';
import '../../domain/entities/photo_permission.dart';
import '../../domain/entities/photo_permission_departments.dart';
import '../widgets/photo_request_branches.dart';
import 'captured_photos_view_screen.dart';
import 'monthly_photo_report_screen.dart';
import 'delegate_camera_capture_screen.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/injection_container.dart' as di;

import 'package:delegate_app/core/design/widgets/snackbars.dart';

/// The company's permissions, for a view that draws them its own way (the
/// company supervisor's «نظام الصور», TAS-1130).
class PhotoPermissionsViewData {
  const PhotoPermissionsViewData({
    required this.isLoading,
    required this.errorMessage,
    required this.permissions,
    required this.onRefresh,
  });

  final bool isLoading;
  final String? errorMessage;
  final List<PhotoPermission> permissions;
  final Future<void> Function() onRefresh;
}

/// The «request photo permission» sheet over the [PhotoPermissionBloc] of
/// [context].
void showSupervisorPhotoRequestSheet(
  BuildContext context,
  Delegate supervisor,
) {
  // TAS-961: colour, shape and drag handle from the sheet theme.
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => BlocProvider.value(
      value: context.read<PhotoPermissionBloc>(),
      child: SupervisorPhotoRequestSheet(
        supervisorDelegate: supervisor,
        parentContext: context,
      ),
    ),
  );
}

class SupervisorPermissionsScreen extends StatefulWidget {
  final Delegate supervisorDelegate;
  final bool showAppBar;

  /// TAS-584: the request a tapped push is about; shown first and outlined.
  final String? focusPermissionId;

  /// Draws the list only, inside another page: no app bar, no button. That
  /// page owns the bloc and has already asked it to load.
  final Widget Function(BuildContext, PhotoPermissionsViewData)? viewBuilder;

  const SupervisorPermissionsScreen({
    super.key,
    required this.supervisorDelegate,
    this.showAppBar = true,
    this.focusPermissionId,
    this.viewBuilder,
  });

  @override
  State<SupervisorPermissionsScreen> createState() =>
      _SupervisorPermissionsScreenState();
}

class _SupervisorPermissionsScreenState
    extends State<SupervisorPermissionsScreen> {
  /// TAS-730: text follows the app language.
  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  String _selectedFilter =
      'all'; // Options: 'all', 'active', 'pending', 'expired'

  @override
  void initState() {
    super.initState();
    if (widget.viewBuilder == null) _loadData();
  }

  void _loadData() {
    context.read<PhotoPermissionBloc>().add(
      LoadPermissionsRequested(
        organizationUID: widget.supervisorDelegate.organizationUID,
        companyUID: widget.supervisorDelegate.companyUID,
      ),
    );
  }

  bool get _isSuperAdmin =>
      widget.supervisorDelegate.role == UserRole.superAdmin;

  Future<void> _confirmDeletePermission(
    BuildContext context,
    PhotoPermission permission,
  ) async {
    // TAS-604 (m3-kit C-27): AlertDialog via showTashilDialog, text buttons,
    // the confirm named after its result.
    final confirmed = await showTashilDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_forever_rounded),
        title: Text(_l10n.sppDeleteTitle),
        content: Text(_l10n.sppDeleteBody(permission.companyName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_l10n.sppDeleteForever),
          ),
        ],
      ),
    );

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

    final viewBuilder = widget.viewBuilder;
    if (viewBuilder != null) return _buildBody(theme, viewBuilder);

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(
                _l10n.photoPermissions2,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.photo_library_rounded),
                  tooltip: _l10n.sppMonthlyArchiveTooltip,
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BlocProvider(
                          create: (_) => di.sl<PhotoPermissionBloc>(),
                          child: MonthlyPhotoReportScreen(
                            delegate: widget.supervisorDelegate,
                            showAppBar: true,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                IconButton(
                  tooltip: AppLocalizations.of(context)!.refreshAction,
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: _loadData,
                ),
              ],
            )
          : null,
      body: _buildBody(theme, null),
      floatingActionButton:
          widget.supervisorDelegate.role == UserRole.organizationAdmin
          ? null
          : FloatingActionButton.extended(
              heroTag: 'supervisor_permissions_fab',
              onPressed: () => _showCreateRequestSheet(context),
              label: Text(_l10n.sppRequestPermission),
              icon: const Icon(Icons.add_a_photo_rounded),
            ),
    );
  }

  /// The last loaded list, for [SupervisorPermissionsScreen.viewBuilder]:
  /// the counts stay while it loads again.
  List<PhotoPermission> _shown = const [];

  Widget _buildBody(
    ThemeData theme,
    Widget Function(BuildContext, PhotoPermissionsViewData)? viewBuilder,
  ) {
    final colorScheme = theme.colorScheme;
    return BlocConsumer<PhotoPermissionBloc, PhotoPermissionState>(
      // TAS-932: a refused duplicate request is a snackbar plus a reload,
      // not a load failure: keep the list instead of the error view.
      // TAS-1065: an action's result is a snackbar over the list.
      // TAS-978: a request on its way or refused (offline) keeps the list
      // too: no spinner, no error view, only the snackbar.
      buildWhen: (_, state) =>
          !(state is PhotoPermissionError && state.alreadyExists) &&
          state is! PhotoPermissionRequestInProgress &&
          state is! PhotoPermissionActionFailure &&
          state is! PhotoPermissionActionSuccess,
      listener: (context, state) {
        if (state is PermissionActionSuccess) {
          showTashilSnackBar(
            context,
            photoPermissionActionText(_l10n, state.result),
          );
          _loadData();
        } else if (state is PhotoPermissionActionSuccess) {
          showTashilSnackBar(
            context,
            photoPermissionActionText(_l10n, state.result),
          );
          _loadData();
        } else if (state is PhotoPermissionActionFailure) {
          showTashilSnackBar(
            context,
            photoPermissionActionFailureText(_l10n, state),
          );
        } else if (state is PhotoPermissionError) {
          showTashilSnackBar(
            context,
            photoPermissionErrorText(state, existsText: _l10n.sppAlreadyActive),
          );
          // TAS-856: a refused duplicate is not a load failure: bring the
          // list (with the existing permission) back under the snackbar.
          if (state.alreadyExists) _loadData();
        }
      },
      builder: (context, state) {
        if (viewBuilder != null) {
          if (state is PhotoPermissionsLoaded) _shown = state.permissions;
          return viewBuilder(
            context,
            PhotoPermissionsViewData(
              isLoading:
                  state is! PhotoPermissionsLoaded &&
                  state is! PhotoPermissionError,
              errorMessage: state is PhotoPermissionError
                  ? photoPermissionErrorText(
                      state,
                      existsText: _l10n.sppAlreadyActive,
                    )
                  : null,
              permissions: _shown,
              onRefresh: () async => _loadData(),
            ),
          );
        }

        if (state is PhotoPermissionLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (state is PhotoPermissionsLoaded) {
          final permissions = state.permissions;
          if (permissions.isEmpty) {
            return RefreshIndicator(
              onRefresh: () async => _loadData(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.7,
                    child: _buildEmptyState(theme),
                  ),
                ],
              ),
            );
          }

          final now = DateTime.now();
          final todayStart = DateTime(now.year, now.month, now.day);

          final activeList = permissions
              .where(
                (p) =>
                    p.status.toLowerCase() == 'approved' &&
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
                    p.endDate.isBefore(todayStart),
              )
              .toList();

          List<PhotoPermission> filteredList;
          switch (_selectedFilter) {
            case 'active':
              filteredList = activeList;
              break;
            case 'pending':
              filteredList = pendingList;
              break;
            case 'expired':
              filteredList = expiredList;
              break;
            case 'all':
            default:
              filteredList = permissions;
              break;
          }
          // TAS-584: the request a push opened the screen on comes first.
          filteredList = focusPermissionFirst(
            filteredList,
            widget.focusPermissionId,
          );

          return Column(
            children: [
              // Quick Action: Supervisor Photo Actions Banner (Camera Capture + Monthly Archive)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                padding: const EdgeInsets.all(14),
                // TAS-604: one flat container role, no gradient or alpha border.
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(TashilRadius.medium),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: colorScheme.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.camera_enhance_rounded,
                            color: colorScheme.onPrimary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _l10n.sppHeaderTitle,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.onPrimaryContainer,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _l10n.sppHeaderSubtitle,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: colorScheme.onPrimaryContainer
                                          .withValues(alpha: 0.8),
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (widget.supervisorDelegate.role !=
                            UserRole.organizationAdmin) ...[
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => BlocProvider(
                                      create: (_) =>
                                          di.sl<PhotoPermissionBloc>(),
                                      child: DelegateCameraCaptureScreen(
                                        delegate: widget.supervisorDelegate,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.camera_alt_rounded,
                                size: 18,
                              ),
                              label: Text(
                                _l10n.sppTakePhoto,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => BlocProvider(
                                    create: (_) => di.sl<PhotoPermissionBloc>(),
                                    child: MonthlyPhotoReportScreen(
                                      delegate: widget.supervisorDelegate,
                                      showAppBar: true,
                                    ),
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.photo_library_rounded,
                              size: 18,
                            ),
                            label: Text(
                              _l10n.sppMonthlyArchive,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Filter Bar
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                color: colorScheme.surface,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip(
                        'all',
                        _l10n.sppFilterAll(permissions.length),
                        theme,
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'active',
                        _l10n.sppFilterActive(activeList.length),
                        theme,
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'pending',
                        _l10n.sppFilterPending(pendingList.length),
                        theme,
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'expired',
                        _l10n.sppFilterExpired(expiredList.length),
                        theme,
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async => _loadData(),
                  child: filteredList.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.5,
                              child: _buildEmptyFilteredState(theme),
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(16),
                          itemCount: filteredList.length,
                          itemBuilder: (context, index) {
                            return _buildPermissionCard(
                              context,
                              filteredList[index],
                              theme,
                            );
                          },
                        ),
                ),
              ),
            ],
          );
        }

        if (state is PhotoPermissionError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 48,
                    color: colorScheme.error,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    // TAS-856: never the raw «exists» code.
                    photoPermissionErrorText(
                      state,
                      existsText: _l10n.sppAlreadyActive,
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colorScheme.error),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.tonal(
                    onPressed: _loadData,
                    child: Text(_l10n.retry),
                  ),
                ],
              ),
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async => _loadData(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(
                height: MediaQuery.of(context).size.height * 0.7,
                child: Center(child: Text(_l10n.sppPullToLoad)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterChip(String key, String label, ThemeData theme) {
    final isSelected = _selectedFilter == key;

    // TAS-604: filters are FilterChip with theme colours (m3-kit C-11).
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _selectedFilter = key;
          });
        }
      },
    );
  }

  Widget _buildEmptyFilteredState(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.filter_alt_off_rounded,
            size: 64,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 12),
          Text(
            _l10n.sppNoMatch,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme) {
    // TAS-856: side padding and centred text, so a long line never starts
    // at the screen edge.
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: TashilSpacing.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.no_photography_rounded,
              size: 80,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              _l10n.sppEmptyTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (widget.supervisorDelegate.role !=
                UserRole.organizationAdmin) ...[
              const SizedBox(height: 8),
              Text(
                _l10n.sppEmptyMessage,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.7,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionCard(
    BuildContext context,
    PhotoPermission permission,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final dateFormat = DateFormat('yyyy-MM-dd');
    final isApproved = permission.status == 'approved';
    final daysCount = permission.endDate
        .difference(permission.startDate)
        .inDays;

    // TAS-604: the status is a small pill in its container role pair.
    final semantic = TashilSemanticColors.of(context);
    final (
      String statusText,
      Color statusBg,
      Color statusFg,
    ) = switch (permission.status) {
      'approved' => (
        _l10n.sppStatusApproved,
        semantic.successContainer,
        semantic.onSuccessContainer,
      ),
      'rejected' => (
        _l10n.sppStatusRejected,
        colorScheme.errorContainer,
        colorScheme.onErrorContainer,
      ),
      _ => (
        _l10n.sppStatusPending,
        semantic.warningContainer,
        semantic.onWarningContainer,
      ),
    };

    final isFocused = permission.uid == widget.focusPermissionId;
    return Card(
      key: isFocused ? const ValueKey('focused_permission_card') : null,
      margin: const EdgeInsets.only(bottom: 16),
      color: colorScheme.surfaceContainerHigh,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TashilRadius.medium),
        side: isFocused
            ? BorderSide(color: colorScheme.primary, width: 2)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        key: ValueKey(permission.uid),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CompanyNameWithCode(
                    organizationUID: permission.organizationUID.isNotEmpty
                        ? permission.organizationUID
                        : widget.supervisorDelegate.organizationUID,
                    companyUID: permission.companyUID,
                    companyName: permission.companyName,
                    companyCode: permission.companyCode,
                    twoLines: true,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    codeStyle: HrFont.labelSmallOf(context)?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.75,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SummaryLabel(
                          statusText,
                          container: statusBg,
                          onContainer: statusFg,
                        ),
                        if (isApproved &&
                            (widget.supervisorDelegate.role ==
                                    UserRole.superAdmin ||
                                widget.supervisorDelegate.role ==
                                    UserRole.technicalSupport ||
                                widget.supervisorDelegate.role ==
                                    UserRole.marketingPromotion)) ...[
                          const SizedBox(width: 6),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                permission.isSupervisorEnabled
                                    ? _l10n.sppEnabled
                                    : _l10n.sppDisabled,
                                style: HrFont.labelSmallOf(context)?.copyWith(
                                  color: permission.isSupervisorEnabled
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Transform.scale(
                                scale: 0.75,
                                child: Switch(
                                  value: permission.isSupervisorEnabled,
                                  onChanged: (val) {
                                    context.read<PhotoPermissionBloc>().add(
                                      TogglePermissionRequested(
                                        organizationUID:
                                            permission.organizationUID,
                                        companyUID: permission.companyUID,
                                        permissionId: permission.uid,
                                        isEnabled: val,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                    if (permission.approvedBy != null &&
                        permission.approvedBy!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.42,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              permission.status == 'approved'
                                  ? Icons.verified_user_rounded
                                  : Icons.person_outline_rounded,
                              size: 13,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: ApproverNameText(
                                approvedBy: permission.approvedBy!,
                                organizationUID:
                                    widget.supervisorDelegate.organizationUID,
                                companyUID: permission.companyUID,
                                currentUserUid: widget.supervisorDelegate.uid,
                                currentUserName:
                                    widget.supervisorDelegate.fullName,
                                prefix: '',
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _l10n.sppAllowedPeriod(daysCount),
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.calendar_today_rounded,
                  size: 16,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  _l10n.sppDateRange(
                    dateFormat.format(permission.startDate),
                    dateFormat.format(permission.endDate),
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            if (permission.department != null &&
                permission.department!.isNotEmpty) ...[
              const SizedBox(height: 8),
              // Read-only value: icon + text, not a chip (TAS-384).
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.category_rounded,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: TashilSpacing.sm),
                  Text(
                    _l10n.sppDepartment(
                      photoDepartmentLabel(_l10n, permission.department!),
                    ),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            ExpandableBranchText(
              branchNames: permission.branchNames,
              status: permission.status,
            ),
            if (isApproved || _isSuperAdmin) ...[
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (_isSuperAdmin)
                    IconButton.filled(
                      onPressed: () =>
                          _confirmDeletePermission(context, permission),
                      tooltip: _l10n.sppDeleteTooltip,
                      icon: const Icon(Icons.delete_forever_rounded, size: 20),
                    )
                  else
                    Text(
                      _l10n.sppActions,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  if (isApproved)
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (widget.supervisorDelegate.role ==
                                  UserRole.admin ||
                              widget.supervisorDelegate.role ==
                                  UserRole.delegate)
                            FilledButton.tonalIcon(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    // TAS-613: the new route is not under this
                                    // page's provider. A new bloc, not .value:
                                    // the capture screen loads its own list into
                                    // it, which would change the list behind.
                                    builder: (_) => BlocProvider(
                                      create: (_) =>
                                          di.sl<PhotoPermissionBloc>(),
                                      child: DelegateCameraCaptureScreen(
                                        delegate: widget.supervisorDelegate,
                                        initialPermission: permission,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.photo_camera_rounded,
                                size: 16,
                              ),
                              label: Text(
                                _l10n.sppTakePhoto,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 0,
                                ),
                              ),
                            ),
                          TextButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (routeContext) => BlocProvider(
                                    create: (_) => di.sl<PhotoPermissionBloc>(),
                                    child: CapturedPhotosViewScreen(
                                      photoPermission: permission,
                                    ),
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.collections_rounded,
                              size: 16,
                            ),
                            label: Text(
                              _l10n.sppViewPhotos,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ],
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

  void _showCreateRequestSheet(BuildContext context) {
    if (widget.supervisorDelegate.role == UserRole.organizationAdmin) return;
    // TAS-932: no check on the loaded list here. The list is a one-time
    // snapshot of the company's permissions and may be stale (a request
    // refused meanwhile still shows as pending), so requestPhotoPermission
    // decides: it checks the company across chains in a transaction, and an
    // `already-exists` answer shows the message and reloads the list.
    showSupervisorPhotoRequestSheet(context, widget.supervisorDelegate);
  }
}

/// The supervisor's «request photo permission» sheet. TAS-758: the
/// branches are the supervisor's own chain only ([PhotoRequestBranches]),
/// and the text follows the app language.
class SupervisorPhotoRequestSheet extends StatefulWidget {
  final Delegate supervisorDelegate;
  final BuildContext parentContext;

  /// Tests pass the chain's branches; the app reads Firestore.
  final PhotoRequestBranchesLoad? loadBranches;

  const SupervisorPhotoRequestSheet({
    super.key,
    required this.supervisorDelegate,
    required this.parentContext,
    this.loadBranches,
  });

  @override
  State<SupervisorPhotoRequestSheet> createState() =>
      _SupervisorPhotoRequestSheetState();
}

class _SupervisorPhotoRequestSheetState
    extends State<SupervisorPhotoRequestSheet> {
  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  late DateTime _startDate;
  late DateTime _endDate;
  String? _selectedDepartment;

  @override
  void initState() {
    super.initState();
    _startDate = DateTime.now();
    _endDate = DateTime.now().add(const Duration(days: 30));
    _selectedDepartment = kDefaultPhotoPermissionDepartment.storedValue;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final media = MediaQuery.of(context);

    // TAS-961: the modal sheet draws the surface, shape and drag handle.
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: EdgeInsets.only(
          top: 0,
          left: 24,
          right: 24,
          bottom: media.viewInsets.bottom + 24,
        ),
        child: PhotoRequestBranches(
          organizationUID: widget.supervisorDelegate.organizationUID,
          load: widget.loadBranches,
          builder: (context, branchesState, retryBranches) {
            final branches = branchesState.branches;
            final isLoadingBranches = branchesState.loading;
            final chainName = widget.supervisorDelegate.organizationName.trim();

            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      // TAS-856: a long title wraps instead of pushing the
                      // close button off screen.
                      Expanded(
                        child: Text(
                          _l10n.hrTabsSendNewPhotoRequest,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).closeButtonTooltip,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const Divider(),
                  const SizedBox(height: 12),
                  // كارت اختيار القسم للتصوير
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: 0.5,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.category_rounded,
                              color: colorScheme.primary,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _l10n.hrTabsDepartmentToPhotograph,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: _selectedDepartment,
                          hint: Text(_l10n.photoReqDepartmentHint),
                          isExpanded: true,
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            filled: true,
                            fillColor: colorScheme.surface,
                          ),
                          items: PhotoPermissionDepartment.values.map((dept) {
                            return DropdownMenuItem<String>(
                              value: dept.storedValue,
                              child: Text(
                                dept.label(_l10n),
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setState(() {
                              _selectedDepartment = val;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // كارت توضيح مدة الإذن تلقائياً لمدة شهر
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(
                        alpha: 0.25,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colorScheme.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.timer_rounded,
                                    color: colorScheme.primary,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      _l10n.hrTabsPermissionDuration,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _l10n.hrTabsOneMonth,
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        color: colorScheme.onPrimary,
                                        fontWeight: FontWeight.bold,
                                      ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today_rounded,
                              size: 16,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _l10n.photoReqStartDateToday(
                                  DateFormat('yyyy-MM-dd').format(_startDate),
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.event_available_rounded,
                              size: 16,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _l10n.photoReqEndDateAuto(
                                  DateFormat('yyyy-MM-dd').format(_endDate),
                                ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // كارت توضيح سريان الإذن على جميع فروع المؤسسة تلقائياً
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colorScheme.secondaryContainer.withValues(
                        alpha: 0.25,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colorScheme.secondary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.store_rounded,
                                    color: colorScheme.secondary,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      _l10n.hrTabsBranchScope,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isLoadingBranches)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            else if (!branchesState.failed)
                              // TAS-856: the count only, so it always shows.
                              // Not after a failed load: that is not «no
                              // branches» (the error line says why).
                              PhotoRequestBranchCountChip(
                                count: branches.length,
                                borderRadius: TashilRadius.extraLarge,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          chainName.isNotEmpty
                              ? _l10n.photoReqAppliesChainBranches(chainName)
                              : _l10n.hrTabsPermissionAppliesAllBranches,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        // TAS-856: the branch names under the count.
                        if (branchesState.canSubmit) ...[
                          const SizedBox(height: 8),
                          ExpandableBranchText(
                            branchNames: branches
                                .map((b) => b.branchName)
                                .toList(),
                            status: 'pending',
                          ),
                        ],
                        PhotoRequestBranchesProblem(
                          state: branchesState,
                          retry: retryBranches,
                          failedText: _l10n.photoReqBranchesLoadFailed,
                          emptyText: _l10n.photoReqNoBranches,
                          retryLabel: _l10n.retry,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  PhotoRequestSubmitButton(
                    borderRadius: TashilRadius.medium,
                    onPressed: !branchesState.canSubmit
                        ? null
                        : () {
                            widget.parentContext
                                .read<PhotoPermissionBloc>()
                                .add(
                                  RequestPermissionRequested(
                                    organizationUID: widget
                                        .supervisorDelegate
                                        .organizationUID,
                                    companyUID:
                                        widget.supervisorDelegate.companyUID,
                                    companyName:
                                        widget.supervisorDelegate.companyName,
                                    companyCode: null,
                                    branchIds: branches
                                        .map((b) => b.id)
                                        .toList(),
                                    branchNames: branches
                                        .map((b) => b.branchName)
                                        .toList(),
                                    startDate: _startDate,
                                    endDate: _endDate,
                                    requestedBy: widget.supervisorDelegate.uid,
                                    department: _selectedDepartment,
                                  ),
                                );
                            Navigator.pop(context);
                          },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class ExpandableBranchText extends StatefulWidget {
  final List<String> branchNames;

  /// The permission's status (TAS-856): a request that is not approved
  /// (pending, rejected…) lists the *requested* branches; approved, and null
  /// (the old behaviour), the approved ones.
  final String? status;

  const ExpandableBranchText({
    super.key,
    required this.branchNames,
    this.status,
  });

  /// Anything but approved is a request, the same split as the card's
  /// status badge; null keeps the old «approved» text.
  bool get _isRequest {
    final s = status?.toLowerCase().trim();
    return s != null && s != 'approved';
  }

  @override
  State<ExpandableBranchText> createState() => _ExpandableBranchTextState();
}

class _ExpandableBranchTextState extends State<ExpandableBranchText> {
  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final text = widget.branchNames
        .map(BranchDisplayCache.instance.displayName)
        .join(_l10n.listSeparator);

    final hasBranches = widget.branchNames.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: hasBranches
              ? () {
                  setState(() {
                    _isExpanded = !_isExpanded;
                  });
                }
              : null,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.35,
              ),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.store_rounded,
                  size: 15,
                  color: hasBranches
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    hasBranches
                        ? (widget._isRequest
                              ? _l10n.sppRequestedBranches(
                                  widget.branchNames.length,
                                )
                              : _l10n.sppApprovedBranches(
                                  widget.branchNames.length,
                                ))
                        : (widget._isRequest
                              ? _l10n.sppNoRequestedBranches
                              : _l10n.sppNoApprovedBranches),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: hasBranches
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (hasBranches) ...[
                  const SizedBox(width: 8),
                  Text(
                    _isExpanded ? _l10n.sppShowLess : _l10n.sppShowMore,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 3),
                  AnimatedRotation(
                    turns: _isExpanded ? 0.5 : 0.0,
                    duration: AppMotionDurations.short4,
                    curve: AppMotionCurves.emphasized,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: _isExpanded
              ? AppMotionDurations.medium1
              : AppMotionDurations.short4,
          curve: _isExpanded
              ? AppMotionCurves.emphasizedDecelerate
              : AppMotionCurves.emphasizedAccelerate,
          alignment: Alignment.topCenter,
          child: _isExpanded && hasBranches
              ? Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.2,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    text,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// `approvedBy` written for a tech-support account with no name
/// (`MarketingPermissionsScreen._approverText`). Stored data: stays Arabic.
const String kTechSupportApproverText = 'الدعم الفني';

class ApproverNameText extends StatefulWidget {
  final String approvedBy;
  final TextStyle? style;
  final String prefix;
  final String? organizationUID;
  final String? companyUID;
  final String? currentUserUid;
  final String? currentUserName;
  final TextOverflow? overflow;
  final int? maxLines;

  const ApproverNameText({
    super.key,
    required this.approvedBy,
    this.style,
    this.prefix = '',
    this.organizationUID,
    this.companyUID,
    this.currentUserUid,
    this.currentUserName,
    this.overflow,
    this.maxLines,
  });

  static final Map<String, String> _userNameCache = {};

  @override
  State<ApproverNameText> createState() => _ApproverNameTextState();
}

class _ApproverNameTextState extends State<ApproverNameText> {
  String? _resolvedName;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _resolveName();
  }

  @override
  void didUpdateWidget(covariant ApproverNameText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.approvedBy != widget.approvedBy) {
      _resolveName();
    }
  }

  bool _isLikelyUid(String text) {
    final trimmed = text.trim();
    return !trimmed.contains(' ') &&
        RegExp(r'^[a-zA-Z0-9_-]{15,45}$').hasMatch(trimmed);
  }

  Future<void> _resolveName() async {
    final text = widget.approvedBy.trim();
    if (text.isEmpty) {
      if (mounted) {
        setState(() {
          _resolvedName = '';
          _isLoading = false;
        });
      }
      return;
    }

    if (!_isLikelyUid(text)) {
      if (mounted) {
        setState(() {
          _resolvedName = text;
          _isLoading = false;
        });
      }
      return;
    }

    if (ApproverNameText._userNameCache.containsKey(text)) {
      if (mounted) {
        setState(() {
          _resolvedName = ApproverNameText._userNameCache[text];
          _isLoading = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isLoading = true;
      });
    }

    try {
      final firestore = FirebaseFirestore.instance;

      if (widget.currentUserUid != null && text == widget.currentUserUid) {
        if (widget.currentUserName != null &&
            widget.currentUserName!.isNotEmpty) {
          ApproverNameText._userNameCache[text] = widget.currentUserName!;
          if (mounted) {
            setState(() {
              _resolvedName = widget.currentUserName!;
              _isLoading = false;
            });
          }
          return;
        }
      }

      if (widget.organizationUID != null) {
        // Try specific company first if provided
        if (widget.companyUID != null) {
          final delegateDoc = await firestore
              .collection('organizations')
              .doc(widget.organizationUID)
              .collection('companies')
              .doc(widget.companyUID)
              .collection('delegates')
              .doc(text)
              .get();

          if (delegateDoc.exists && delegateDoc.data() != null) {
            final data = delegateDoc.data()!;
            final nameResult = _extractName(data);
            if (nameResult.isNotEmpty) {
              _setResolvedName(text, nameResult);
              return;
            }
          }
        }

        // Search all companies in organization
        final companies = await firestore
            .collection('organizations')
            .doc(widget.organizationUID)
            .collection('companies')
            .get();

        for (var company in companies.docs) {
          if (widget.companyUID != null && company.id == widget.companyUID)
            continue; // Already checked

          final delegateDoc = await firestore
              .collection('organizations')
              .doc(widget.organizationUID)
              .collection('companies')
              .doc(company.id)
              .collection('delegates')
              .doc(text)
              .get();

          if (delegateDoc.exists && delegateDoc.data() != null) {
            final data = delegateDoc.data()!;
            final nameResult = _extractName(data);
            if (nameResult.isNotEmpty) {
              _setResolvedName(text, nameResult);
              return;
            }
          }
        }
      }
      final userDoc = await firestore.collection('users').doc(text).get();
      if (userDoc.exists && userDoc.data() != null) {
        final data = userDoc.data()!;
        final nameResult = _extractName(data);

        if (nameResult.isNotEmpty) {
          _setResolvedName(text, nameResult);
          return;
        }
      }

      final groupQuery = await firestore
          .collectionGroup('users')
          .where('uid', isEqualTo: text)
          .limit(1)
          .get();

      if (groupQuery.docs.isNotEmpty) {
        final data = groupQuery.docs.first.data();
        final nameResult = _extractName(data);
        if (nameResult.isNotEmpty) {
          _setResolvedName(text, nameResult);
          return;
        }
      }

      final delegatesQuery = await firestore
          .collectionGroup('delegates')
          .where('uid', isEqualTo: text)
          .limit(1)
          .get();

      if (delegatesQuery.docs.isNotEmpty) {
        final data = delegatesQuery.docs.first.data();
        final nameResult = _extractName(data);
        if (nameResult.isNotEmpty) {
          _setResolvedName(text, nameResult);
          return;
        }
      }
    } catch (e) {
      debugPrint('Error resolving name: $e');
    }

    // An id the viewer cannot read (a chain admin, for a company supervisor)
    // shows as «Chain administration», never the raw uid.
    ApproverNameText._userNameCache[text] = '';
    if (mounted) {
      setState(() {
        _resolvedName = '';
        _isLoading = false;
      });
    }
  }

  String _extractName(Map<String, dynamic> data) {
    final fullName = data['fullName']?.toString() ?? '';
    final displayName = data['displayName']?.toString() ?? '';
    final firstName = data['firstName']?.toString() ?? '';
    final lastName = data['lastName']?.toString() ?? '';
    final name = data['name']?.toString() ?? '';

    if (fullName.trim().isNotEmpty) return fullName.trim();
    if (displayName.trim().isNotEmpty) return displayName.trim();
    final combined = '$firstName $lastName'.trim();
    if (combined.isNotEmpty) return combined;
    if (name.trim().isNotEmpty) return name.trim();
    return '';
  }

  void _setResolvedName(String text, String nameResult) {
    ApproverNameText._userNameCache[text] = nameResult;
    if (mounted) {
      setState(() {
        _resolvedName = nameResult;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Text(
        '${widget.prefix}...',
        style: widget.style,
        overflow: widget.overflow,
        maxLines: widget.maxLines,
      );
    }

    final name = _resolvedName ?? widget.approvedBy;
    final l10n = AppLocalizations.of(context)!;
    // TAS-906: an unnamed tech-support approval is stored as the Arabic
    // «الدعم الفني» (kept in Firestore); outside Arabic it is shown
    // translated. Arabic shows the stored text as before.
    final displayName = name.trim().isEmpty
        ? l10n.approverChainAdministration
        : (name.trim() == kTechSupportApproverText &&
              Localizations.localeOf(context).languageCode != 'ar')
        ? l10n.roleTechSupport
        : name;
    return Text(
      '${widget.prefix}$displayName',
      style: widget.style,
      overflow: widget.overflow,
      maxLines: widget.maxLines,
    );
  }
}

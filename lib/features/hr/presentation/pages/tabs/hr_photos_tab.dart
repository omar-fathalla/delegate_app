import 'package:material_ui/material_ui.dart';
import 'dart:math' as math;
import 'package:delegate_app/features/photo_permission/presentation/utils/photo_permission_error_text.dart';
import 'package:delegate_app/features/photo_permission/presentation/utils/photo_permission_action_text.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/l10n/locale_code.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'package:delegate_app/core/widgets/branch_name_label.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import 'package:delegate_app/core/services/photo_cache_manager.dart';
import 'package:delegate_app/core/widgets/app_photo_image.dart';
import 'package:delegate_app/core/widgets/tashil_button_group.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/captured_photo.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission_departments.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/captured_photos_view_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/monthly_photo_report_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/widgets/photo_request_branches.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_adaptive_sheet.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_empty_state.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_inner_page.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_toolbar_line.dart';

import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart'
    show photoListOrgScope;

/// The two views of the «الصور» page.
enum HrPhotosView { photos, permissions }

/// Lets the web HR shell switch an open «الصور» page to one of its views.
///
/// TAS-149: photo permissions live only inside «الصور». Old entry points of
/// the retired «أذونات التصوير» page call [show] with
/// [HrPhotosView.permissions]. Every call notifies, even when the same view
/// is requested twice.
class HrPhotosViewController extends ChangeNotifier {
  HrPhotosView? _requested;

  /// Last requested view, read by a page that mounts after the request.
  HrPhotosView? get requested => _requested;

  void show(HrPhotosView view) {
    _requested = view;
    notifyListeners();
  }
}

/// Text and icons over a photo: dark-mode roles in both themes.
ColorScheme hrOverPhotoScheme(BuildContext context) {
  final base = Theme.of(context);
  return base.brightness == Brightness.dark
      ? base.colorScheme
      : HRPhotosTabState._darkScheme;
}

/// The photos, their filters and actions, for a view that draws them its own
/// way (the company supervisor's «نظام الصور», TAS-1130).
class HrPhotosViewData {
  const HrPhotosViewData({
    required this.isLoading,
    required this.errorMessage,
    required this.onRefresh,
    required this.photos,
    required this.branches,
    required this.branch,
    required this.onBranchChanged,
    required this.delegates,
    required this.delegate,
    required this.onDelegateChanged,
    required this.onOpen,
  });

  final bool isLoading;
  final String? errorMessage;
  final Future<void> Function() onRefresh;

  /// After the branch and delegate filters.
  final List<CapturedPhoto> photos;
  final List<String> branches;

  /// Null = all.
  final String? branch;
  final ValueChanged<String?> onBranchChanged;
  final List<String> delegates;
  final String? delegate;
  final ValueChanged<String?> onDelegateChanged;
  final ValueChanged<CapturedPhoto> onOpen;

  bool get isFiltered => branch != null || delegate != null;
}

class HRPhotosTab extends StatefulWidget {
  final Delegate hrDelegate;

  /// View shown first. A pending [viewController] request wins.
  final HrPhotosView initialView;

  /// Web shell only: switches the view while the page stays mounted.
  final HrPhotosViewController? viewController;

  /// Draws the photos only, without this tab's header and second view.
  final Widget Function(BuildContext, HrPhotosViewData)? viewBuilder;

  const HRPhotosTab({
    super.key,
    required this.hrDelegate,
    this.initialView = HrPhotosView.photos,
    this.viewController,
    this.viewBuilder,
  });

  @override
  State<HRPhotosTab> createState() => HRPhotosTabState();
}

class HRPhotosTabState extends State<HRPhotosTab> {
  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  int _selectedView = 0; // 0 = الصور الميدانية, 1 = أذونات التصوير
  final TextEditingController _searchController = TextEditingController();

  /// Last loaded permissions, for the web toolbar filter counts.
  List<PhotoPermission> _cachedPermissions = [];

  // Filters for View 0 (الصور الميدانية)
  String _selectedBranch = 'all';
  String _selectedDelegate = 'all';

  // Filters for View 1 (أذونات التصوير)
  String _selectedPermissionFilter = 'all'; // all, active, pending, expired

  late PhotoPermissionBloc _photoBloc;
  List<CapturedPhoto> _cachedPhotos = [];

  @override
  void initState() {
    super.initState();
    _photoBloc = di.sl<PhotoPermissionBloc>();
    final view = widget.viewController?.requested ?? widget.initialView;
    _selectedView = view == HrPhotosView.permissions ? 1 : 0;
    widget.viewController?.addListener(_onViewRequested);
    _refreshData();
  }

  @override
  void didUpdateWidget(covariant HRPhotosTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewController != widget.viewController) {
      oldWidget.viewController?.removeListener(_onViewRequested);
      widget.viewController?.addListener(_onViewRequested);
    }
  }

  void _onViewRequested() {
    final view = widget.viewController?.requested;
    if (!mounted || view == null) return;
    _selectView(view == HrPhotosView.permissions ? 1 : 0);
  }

  /// Switches between the photos and permissions views and reloads.
  void _selectView(int view) {
    if (view == _selectedView) return;
    setState(() {
      _selectedView = view;
      _selectedBranch = 'all';
      _selectedDelegate = 'all';
      _selectedPermissionFilter = 'all';
      _searchController.clear();
    });
    _refreshData();
  }

  @override
  void dispose() {
    widget.viewController?.removeListener(_onViewRequested);
    _searchController.dispose();
    _photoBloc.close();
    super.dispose();
  }

  /// Exposes refresh capability to parent screen AppBar or header controls
  void refreshData() {
    _refreshData();
  }

  void _refreshData() {
    if (_selectedView == 0) {
      _photoBloc.add(
        // TAS-1062: a chain admin has no companyUID; without its
        // organizationUID the query had no tenant filter and the rules
        // refused the list (permission-denied). Same scope as the monthly
        // report: global staff list across chains, latest 200.
        LoadCompanyCapturedPhotosRequested(
          companyUID: widget.hrDelegate.companyUID,
          organizationUID: photoListOrgScope(
            widget.hrDelegate.role,
            widget.hrDelegate.organizationUID,
          ),
          limit: widget.hrDelegate.companyUID.isEmpty ? 200 : null,
        ),
      );
    } else {
      _photoBloc.add(
        LoadPermissionsRequested(
          organizationUID: widget.hrDelegate.organizationUID,
          companyUID: widget.hrDelegate.companyUID,
        ),
      );
    }
  }

  void _showCreateRequestSheet(BuildContext context) {
    // TAS-932: no check on the loaded list here. The list is a one-time
    // snapshot of the company's permissions and may be stale (a request
    // refused meanwhile still shows as pending), so requestPhotoPermission
    // decides: it checks the company across chains in a transaction, and an
    // `already-exists` answer shows the message and reloads the list.

    // TAS-150: the web opens the request as a dialog (a bottom sheet on a
    // narrow window). Mobile keeps its own bottom sheet below.
    if (WebRuntimePolicy.isWeb) {
      showHrAdaptiveSheet<void>(
        context: context,
        title: _l10n.hrTabsRequestPhotoPermission,
        dialogWidth: 640,
        scrollBody: false,
        builder: (sheetContext) => BlocProvider.value(
          value: _photoBloc,
          child: HrPhotoRequestSheet(
            hrDelegate: widget.hrDelegate,
            photoBloc: _photoBloc,
            framed: true,
          ),
        ),
      );
      return;
    }

    // TAS-961: colour, shape and drag handle from the sheet theme.
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (modalContext) {
        return BlocProvider.value(
          value: _photoBloc,
          child: HrPhotoRequestSheet(
            hrDelegate: widget.hrDelegate,
            photoBloc: _photoBloc,
          ),
        );
      },
    );
  }

  Future<void> _confirmDeletePhoto(CapturedPhoto photo) async {
    // TAS-604 (m3-kit C-27): showTashilDialog, text buttons.
    final confirmed = await showTashilDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_forever_rounded),
        title: Text(_l10n.hrTabsConfirmDeletePhoto),
        content: Text(
          _l10n.hrTabsDeletePhotoBody(
            photo.delegateName,
            BranchDisplayCache.instance.displayName(photo.branchName),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_l10n.deletePermanently),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      _photoBloc.add(
        DeleteCapturedPhotoRequested(
          photoId: photo.uid,
          organizationUID: photo.organizationUID.isNotEmpty
              ? photo.organizationUID
              : widget.hrDelegate.organizationUID,
          companyUID: photo.companyUID.isNotEmpty
              ? photo.companyUID
              : widget.hrDelegate.companyUID,
          permissionId: photo.permissionId,
          photoUrl: photo.photoUrl,
        ),
      );
    }
  }

  Future<void> _confirmCancelPermission(PhotoPermission permission) async {
    final confirmed = await showTashilDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_l10n.hrTabsCancelPhotoRequestTitle),
        content: Text(_l10n.hrTabsCancelPhotoRequestBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_l10n.hrTabsGoBack),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_l10n.hrTabsConfirmCancel),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      _photoBloc.add(
        DeletePhotoPermissionRequested(
          organizationUID: permission.organizationUID,
          companyUID: permission.companyUID,
          permissionId: permission.uid,
        ),
      );
    }
  }

  /// Text and icons over a photo use the dark theme's roles (TAS-352
  /// pattern), so they stay light on the scrim in light mode too.
  /// Built once: the grid asks for it on every thumbnail.
  static final ColorScheme _darkScheme = AppTheme.darkTheme().colorScheme;

  ColorScheme _overPhotoScheme(BuildContext context) =>
      hrOverPhotoScheme(context);

  void _openPhotoDetail(CapturedPhoto photo) {
    showDialog(
      context: context,
      barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.87),
      builder: (dialogContext) {
        bool isSaving = false;
        bool saveSuccess = false;
        String? statusText;

        return StatefulBuilder(
          builder: (dialogContentContext, setDialogState) {
            final colorScheme = Theme.of(dialogContentContext).colorScheme;
            final onPhoto = _overPhotoScheme(dialogContentContext);

            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Top Action Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        photo.delegateName.isNotEmpty
                            ? photo.delegateName
                            : _l10n.hrTabsFieldPhotoPreview,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: onPhoto.onSurface,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      IconButton(
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).closeButtonTooltip,
                        icon: Icon(
                          Icons.close_rounded,
                          color: onPhoto.onSurface,
                          size: 28,
                        ),
                        onPressed: () => Navigator.pop(dialogContext),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Interactive Image Viewer
                  Flexible(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(HrRadius.card),
                      child: InteractiveViewer(
                        panEnabled: true,
                        minScale: 0.5,
                        maxScale: 4.0,
                        child: AppPhotoImage(
                          photoUrl: photo.photoUrl,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Metadata Info Card
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: onPhoto.scrim.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(HrRadius.card),
                      border: Border.all(color: onPhoto.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.storefront_rounded,
                              size: 16,
                              color: onPhoto.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              photo.branchName.isNotEmpty
                                  ? BranchDisplayCache.instance.displayName(
                                      photo.branchName,
                                    )
                                  : _l10n.hrTabsBranchUnspecified,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: onPhoto.onSurface,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            const Spacer(),
                            Icon(
                              Icons.schedule_rounded,
                              size: 14,
                              color: onPhoto.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              DateFormat(
                                'yyyy/MM/dd - hh:mm a',
                                Localizations.localeOf(context).languageCode,
                              ).format(photo.capturedAt),
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: onPhoto.onSurfaceVariant),
                            ),
                          ],
                        ),
                        if (photo.comment.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            _l10n.hrTabsNotes(photo.comment),
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: onPhoto.onSurface),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Action Buttons (Delete & Save to Phone)
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(dialogContext);
                          _confirmDeletePhoto(photo);
                        },
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: colorScheme.error,
                          size: 18,
                        ),
                        label: Text(
                          _l10n.deletePhoto,
                          style: TextStyle(
                            color: colorScheme.error,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: colorScheme.error),
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 16,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(HrRadius.card),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: isSaving
                              ? null
                              : () async {
                                  setDialogState(() {
                                    isSaving = true;
                                    statusText = null;
                                  });
                                  try {
                                    final success =
                                        await PhotoCacheManager.savePhotoToGallery(
                                          context,
                                          photoUrl: photo.photoUrl,
                                        );
                                    if (dialogContentContext.mounted) {
                                      setDialogState(() {
                                        isSaving = false;
                                        saveSuccess = success;
                                        statusText = success
                                            ? AppLocalizations.of(
                                                dialogContentContext,
                                              )!.hrTabsPhotoSavedToPhone
                                            : AppLocalizations.of(
                                                dialogContentContext,
                                              )!.hrTabsGrantPhotosAccess;
                                      });
                                    }
                                  } catch (e) {
                                    if (dialogContentContext.mounted) {
                                      setDialogState(() {
                                        isSaving = false;
                                        saveSuccess = false;
                                        statusText = AppLocalizations.of(
                                          dialogContentContext,
                                        )!.hrTabsPhotoSaveFailed('$e');
                                      });
                                    }
                                  }
                                },
                          icon: isSaving
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  saveSuccess
                                      ? Icons.check_circle_rounded
                                      : Icons.download_rounded,
                                  size: 18,
                                ),
                          label: Text(
                            isSaving
                                ? _l10n.hrTabsSavingPhoto
                                : saveSuccess
                                ? _l10n.hrTabsSavedToPhone
                                : _l10n.savePhoto,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: saveSuccess
                                ? colorScheme.primary
                                : null,
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 16,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                HrRadius.card,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (statusText != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: saveSuccess
                            ? colorScheme.primaryContainer
                            : colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(HrRadius.chip),
                      ),
                      child: Text(
                        statusText!,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: saveSuccess
                                  ? colorScheme.onPrimaryContainer
                                  : colorScheme.onErrorContainer,
                              fontWeight: FontWeight.bold,
                            ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return BlocProvider.value(
      value: _photoBloc,
      child: BlocConsumer<PhotoPermissionBloc, PhotoPermissionState>(
        // TAS-932: a refused duplicate request is a snackbar plus a reload,
        // not a load failure: keep the list instead of the error view.
        // TAS-1065: an action's result (success or failure) is a snackbar
        // over the list, never a rebuild that drops it.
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
            _refreshData();
          } else if (state is PhotoPermissionActionSuccess) {
            showTashilSnackBar(
              context,
              // TAS-1065: for HR a deleted permission is a cancelled request.
              state.result == PhotoPermissionActionResult.permissionDeleted
                  ? _l10n.ppActionRequestCanceled
                  : photoPermissionActionText(_l10n, state.result),
            );
            _refreshData();
          } else if (state is PhotoPermissionActionFailure) {
            showTashilSnackBar(
              context,
              state.action == PhotoPermissionActionResult.permissionDeleted
                  ? _l10n.ppActionRequestCancelFailed
                  : photoPermissionActionFailureText(_l10n, state),
            );
          } else if (state is PhotoPermissionError) {
            showTashilSnackBar(
              context,
              photoPermissionErrorText(
                state,
                existsText: _l10n.hrTabsPhotoPermissionExists,
              ),
            );
            // TAS-856: a refused duplicate is not a load failure: bring the
            // list (with the existing permission) back under the snackbar.
            if (state.alreadyExists) _refreshData();
          }
        },
        builder: (context, state) {
          if (state is CapturedPhotosLoaded) {
            _cachedPhotos = state.photos;
          }
          if (state is PhotoPermissionsLoaded) {
            _cachedPermissions = state.permissions;
          }

          final currentPhotos = (state is CapturedPhotosLoaded)
              ? state.photos
              : _cachedPhotos;

          final uniqueBranches = <String>{};
          final uniqueDelegates = <String>{};
          final branchCounts = <String, int>{};
          final delegateCounts = <String, int>{};

          for (final p in currentPhotos) {
            if (p.branchName.trim().isNotEmpty) {
              final b = p.branchName.trim();
              uniqueBranches.add(b);
              branchCounts[b] = (branchCounts[b] ?? 0) + 1;
            }
            if (p.delegateName.trim().isNotEmpty) {
              final d = p.delegateName.trim();
              uniqueDelegates.add(d);
              delegateCounts[d] = (delegateCounts[d] ?? 0) + 1;
            }
          }
          final sortedBranches = uniqueBranches.toList()..sort();
          final sortedDelegates = uniqueDelegates.toList()..sort();

          final viewBuilder = widget.viewBuilder;
          if (viewBuilder != null) {
            return viewBuilder(
              context,
              HrPhotosViewData(
                isLoading:
                    state is! CapturedPhotosLoaded &&
                    state is! PhotoPermissionError,
                errorMessage: state is PhotoPermissionError
                    ? photoPermissionErrorText(
                        state,
                        existsText: _l10n.hrTabsPhotoPermissionExists,
                      )
                    : null,
                onRefresh: () async => _refreshData(),
                photos: _filterPhotos(currentPhotos),
                branches: sortedBranches,
                branch: _selectedBranch == 'all' ? null : _selectedBranch,
                onBranchChanged: (v) =>
                    setState(() => _selectedBranch = v ?? 'all'),
                delegates: sortedDelegates,
                delegate: _selectedDelegate == 'all' ? null : _selectedDelegate,
                onDelegateChanged: (v) =>
                    setState(() => _selectedDelegate = v ?? 'all'),
                onOpen: _openPhotoDetail,
              ),
            );
          }

          return Column(
            children: [
              // ── Top Header with M3 2-Row Control Bar ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.shadow.withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: WebRuntimePolicy.isWeb
                    ? _buildWebToolbar(
                        colorScheme: colorScheme,
                        sortedBranches: sortedBranches,
                        branchCounts: branchCounts,
                        sortedDelegates: sortedDelegates,
                        delegateCounts: delegateCounts,
                        totalPhotos: currentPhotos.length,
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final isDesktop = constraints.maxWidth >= 768;

                          final actionButtonsGroup = _buildM3ActionButtonsGroup(
                            colorScheme,
                            height: 40,
                          );

                          final buttonGroup = TashilConnectedButtonGroup<int>(
                            isScrollable: false,
                            height: 36,
                            itemPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                            ),
                            selectedValue: _selectedView,
                            items: [
                              TashilConnectedButtonItem(
                                value: 0,
                                label: _l10n.hrTabsFieldPhotos,
                                icon: Icons.photo_library_rounded,
                              ),
                              TashilConnectedButtonItem(
                                value: 1,
                                label: _l10n.hrTabsPhotoPermissions,
                                icon: Icons.verified_rounded,
                              ),
                            ],
                            onSelected: (val) {
                              setState(() {
                                _selectedView = val;
                                _selectedBranch = 'all';
                                _selectedDelegate = 'all';
                                _selectedPermissionFilter = 'all';
                                _searchController.clear();
                              });
                              _refreshData();
                            },
                          );

                          final branchDropdown = _buildM3BranchDropdown(
                            sortedBranches: sortedBranches,
                            branchCounts: branchCounts,
                            colorScheme: colorScheme,
                            totalPhotos: currentPhotos.length,
                            height: 40,
                          );

                          final delegateDropdown = _buildM3DelegateDropdown(
                            sortedDelegates: sortedDelegates,
                            delegateCounts: delegateCounts,
                            colorScheme: colorScheme,
                            totalPhotos: currentPhotos.length,
                            height: 36,
                          );

                          Widget scrollable(Widget child) =>
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: child,
                              );
                          Widget wrapLine(Widget group, Widget dropdown) =>
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  spacing: TashilSpacing.md,
                                  runSpacing: TashilSpacing.sm,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    scrollable(group),
                                    SizedBox(width: 240, child: dropdown),
                                  ],
                                ),
                              );

                          if (_selectedView == 0) {
                            // TAB 0: الصور الميدانية
                            // Row 1: طلب إذن تصوير + التقرير الشهري مع جميع الفروع
                            // Row 2: الصور الميدانية + أذونات التصوير مع جميع المناديب
                            if (isDesktop) {
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // TAS-950: a dropdown that does not fit next to
                                  // its group goes under it; a group wider than the
                                  // header scrolls sideways.
                                  wrapLine(actionButtonsGroup, branchDropdown),
                                  const SizedBox(height: TashilSpacing.sm),
                                  wrapLine(buttonGroup, delegateDropdown),
                                ],
                              );
                            }

                            // TAS-970 / TAS-1013: phone or narrow tablet. The
                            // group keeps its width (scrolls sideways if wider
                            // than the header) and the dropdown fills the rest
                            // of the line while that is at least 160dp; with
                            // less room it takes a full line under the group.
                            Widget narrowLine(
                              Key key,
                              Widget group,
                              Widget dropdown,
                            ) => HrToolbarLine(
                              key: key,
                              spacing: TashilSpacing.sm,
                              filtersFill: true,
                              lead: scrollable(group),
                              filters: dropdown,
                              trailing: const SizedBox.shrink(),
                            );
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                narrowLine(
                                  const ValueKey('hr_photos_app_branch_line'),
                                  actionButtonsGroup,
                                  branchDropdown,
                                ),
                                const SizedBox(height: TashilSpacing.sm),
                                narrowLine(
                                  const ValueKey('hr_photos_app_delegate_line'),
                                  buttonGroup,
                                  delegateDropdown,
                                ),
                              ],
                            );
                          } else {
                            // TAB 1: أذونات التصوير
                            // TAS-950: the two groups sit at both ends when they
                            // fit, and the buttons drop to a second line at the
                            // end when not (same as the web toolbar).
                            if (isDesktop) {
                              return HrToolbarLine(
                                minFiltersWidth: 0,
                                lead: scrollable(buttonGroup),
                                filters: const SizedBox.shrink(),
                                trailing: scrollable(actionButtonsGroup),
                              );
                            }

                            // Narrow phone with large text: scroll sideways
                            // instead of running past the edge.
                            Widget line(Widget child) => Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: scrollable(child),
                            );
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                line(actionButtonsGroup),
                                const SizedBox(height: TashilSpacing.sm),
                                line(buttonGroup),
                              ],
                            );
                          }
                        },
                      ),
              ),

              // ── Content View ──
              Expanded(
                child: Builder(
                  builder: (context) {
                    if (state is PhotoPermissionLoading) {
                      return const Center(child: CircularProgressIndicator());
                    } else if (state is PhotoPermissionError) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 48,
                              color: colorScheme.error,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              // TAS-856: never the raw «exists» code.
                              photoPermissionErrorText(
                                state,
                                existsText: _l10n.hrTabsPhotoPermissionExists,
                              ),
                              style: TextStyle(color: colorScheme.error),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.tonal(
                              onPressed: _refreshData,
                              child: Text(_l10n.retry),
                            ),
                          ],
                        ),
                      );
                    } else if (_selectedView == 0 &&
                        state is CapturedPhotosLoaded) {
                      return _buildCapturedPhotosGrid(
                        state.photos,
                        theme,
                        colorScheme,
                      );
                    } else if (_selectedView == 1 &&
                        state is PhotoPermissionsLoaded) {
                      return _buildPermissionsList(
                        state.permissions,
                        theme,
                        colorScheme,
                      );
                    }

                    return const SizedBox.shrink();
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────────────────────
  // TAB 0: الصور الميدانية مع فلترة الفروع والمناديب والمكتبة
  // ─────────────────────────────────────────────────────────
  List<CapturedPhoto> _filterPhotos(List<CapturedPhoto> photos) => photos.where(
    (p) {
      if (_selectedBranch != 'all' && p.branchName.trim() != _selectedBranch) {
        return false;
      }
      if (_selectedDelegate != 'all' &&
          p.delegateName.trim() != _selectedDelegate) {
        return false;
      }
      return true;
    },
  ).toList();

  Widget _buildCapturedPhotosGrid(
    List<CapturedPhoto> photos,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final filtered = _filterPhotos(photos);

    if (filtered.isEmpty && WebRuntimePolicy.isWeb) {
      final isFiltered = _selectedBranch != 'all' || _selectedDelegate != 'all';
      return HrEmptyState(
        key: const ValueKey('hr_photos_empty'),
        icon: Icons.photo_library_outlined,
        title: photos.isEmpty
            ? _l10n.hrTabsNoFieldPhotos
            : _l10n.hrTabsNoPhotosMatchFilter,
        message: photos.isEmpty ? _l10n.hrTabsFieldPhotosEmptyMessage : null,
        action: isFiltered
            ? TextButton(
                onPressed: () => setState(() {
                  _selectedBranch = 'all';
                  _selectedDelegate = 'all';
                }),
                child: Text(_l10n.hrTabsShowAll),
              )
            : null,
      );
    }

    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.photo_library_outlined,
              size: 56,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              photos.isEmpty
                  ? _l10n.hrTabsNoFieldPhotosYet
                  : _l10n.hrTabsNoFieldPhotosMatchFilter,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (_selectedBranch != 'all' || _selectedDelegate != 'all') ...[
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: () {
                  setState(() {
                    _selectedBranch = 'all';
                    _selectedDelegate = 'all';
                  });
                },
                child: Text(_l10n.hrTabsClearFiltersShowAll),
              ),
            ],
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async => _refreshData(),
      child: GridView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 260,
          childAspectRatio: 0.78,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: filtered.length,
        itemBuilder: (context, index) {
          final photo = filtered[index];
          final onPhoto = _overPhotoScheme(context);
          return InkWell(
            onTap: () => _openPhotoDetail(photo),
            borderRadius: BorderRadius.circular(HrRadius.card),
            child: Card(
              elevation: 0,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(HrRadius.card),
                side: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppPhotoImage(
                    photoUrl: photo.photoUrl,
                    isThumbnail: true,
                    fit: BoxFit.cover,
                  ),
                  // Gradient Overlay
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            onPhoto.scrim.withValues(alpha: 0.25),
                            Colors.transparent,
                            onPhoto.scrim.withValues(alpha: 0.8),
                          ],
                          stops: const [0.0, 0.4, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // Bottom Info
                  Positioned(
                    bottom: 8,
                    left: 8,
                    right: 8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          photo.delegateName.isNotEmpty
                              ? photo.delegateName
                              : _l10n.delegateRole,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: onPhoto.onSurface,
                                fontWeight: FontWeight.bold,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              Icons.storefront_rounded,
                              size: 12,
                              color: onPhoto.primary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: BranchNameLabel(
                                branchName: photo.branchName,
                                style: HrFont.labelSmallOf(
                                  context,
                                )?.copyWith(color: onPhoto.onSurfaceVariant),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          DateFormat(
                            'MM/dd - hh:mm a',
                            localeCodeOf(context),
                          ).format(photo.capturedAt),
                          style: HrFont.labelSmallOf(
                            context,
                          )?.copyWith(color: onPhoto.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── M3 Connected Action Button Group (طلب إذن تصوير + التقرير الشهري) ──
  Widget _buildM3ActionButtonsGroup(
    ColorScheme colorScheme, {
    double height = 40,
  }) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(height / 2),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // طلب إذن تصوير (Primary Action)
          Material(
            color: colorScheme.primary,
            child: InkWell(
              onTap: () => _showCreateRequestSheet(context),
              hoverColor: colorScheme.onPrimary.withValues(alpha: 0.12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.add_a_photo_rounded,
                      size: 15,
                      color: colorScheme.onPrimary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _l10n.hrTabsRequestPhotoPermission,
                      style: HrFont.labelSmallOf(context)?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Subtle vertical divider between the two buttons
          Container(
            width: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          // التقرير الشهري (Secondary Tonal Action)
          Material(
            color: colorScheme.surfaceContainerHigh,
            child: InkWell(
              onTap: _openMonthlyReport,
              hoverColor: colorScheme.primary.withValues(alpha: 0.08),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.calendar_month_rounded,
                      size: 15,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _l10n.hrTabsMonthlyReport,
                      style: HrFont.labelSmallOf(context)?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Opens «التقرير الشهري».
  ///
  /// TAS-150: inside the wide web shell it is an inner page (breadcrumb,
  /// sidebar kept, wide content width) without its own app bar. Without a
  /// shell host (mobile, narrow web) [pushHrInnerPage] pushes it full screen
  /// with its app bar, as before. In the shell an inline refresh button
  /// replaces the app bar's refresh action.
  void _openMonthlyReport() {
    pushHrInnerPage<void>(
      context,
      title: _l10n.hrTabsMonthlyReport,
      maxWidth: HrInnerPageWidth.wide,
      builder: (_, inShell) => BlocProvider(
        create: (_) => di.sl<PhotoPermissionBloc>(),
        child: MonthlyPhotoReportScreen(
          delegate: widget.hrDelegate,
          showAppBar: !inShell,
          showInlineRefresh: inShell,
        ),
      ),
    );
  }

  /// Active, pending and expired (or rejected) permissions.
  ({
    List<PhotoPermission> active,
    List<PhotoPermission> pending,
    List<PhotoPermission> expired,
  })
  _permissionBuckets(List<PhotoPermission> permissions) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    return (
      active: permissions.where((p) {
        return p.status.toLowerCase() == 'approved' &&
            !p.endDate.isBefore(todayStart);
      }).toList(),
      pending: permissions.where((p) {
        return p.status.toLowerCase() == 'pending';
      }).toList(),
      expired: permissions.where((p) {
        final isApproved = p.status.toLowerCase() == 'approved';
        return (isApproved && p.endDate.isBefore(todayStart)) ||
            p.status.toLowerCase() == 'rejected';
      }).toList(),
    );
  }

  /// Web toolbar (TAS-149, TAS-150): one line, same order on both views.
  ///
  /// View switch at the start, the filters of the current view in the
  /// middle, and the two page actions («التقرير الشهري», then the one
  /// «طلب إذن تصوير» button) pinned at the end so nothing moves when the
  /// view changes.
  Widget _buildWebToolbar({
    required ColorScheme colorScheme,
    required List<String> sortedBranches,
    required Map<String, int> branchCounts,
    required List<String> sortedDelegates,
    required Map<String, int> delegateCounts,
    required int totalPhotos,
  }) {
    const filterWidth = 220.0;
    const controlHeight = 40.0;

    final viewSwitch = TashilConnectedButtonGroup<int>(
      key: const ValueKey('hr_photos_view_switch'),
      isScrollable: false,
      height: controlHeight,
      itemPadding: const EdgeInsets.symmetric(horizontal: 12),
      selectedValue: _selectedView,
      items: [
        TashilConnectedButtonItem(
          value: 0,
          label: _l10n.hrTabsFieldPhotos,
          icon: Icons.photo_library_rounded,
        ),
        TashilConnectedButtonItem(
          value: 1,
          label: _l10n.hrTabsPhotoPermissions,
          icon: Icons.verified_rounded,
        ),
      ],
      onSelected: _selectView,
    );

    final List<Widget> filters;
    if (_selectedView == 0) {
      filters = [
        SizedBox(
          width: filterWidth,
          child: _buildM3BranchDropdown(
            sortedBranches: sortedBranches,
            branchCounts: branchCounts,
            colorScheme: colorScheme,
            totalPhotos: totalPhotos,
            height: controlHeight,
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: filterWidth,
          child: _buildM3DelegateDropdown(
            sortedDelegates: sortedDelegates,
            delegateCounts: delegateCounts,
            colorScheme: colorScheme,
            totalPhotos: totalPhotos,
            height: controlHeight,
          ),
        ),
      ];
    } else {
      final buckets = _permissionBuckets(_cachedPermissions);
      filters = [
        TashilConnectedButtonGroup<String>(
          key: const ValueKey('hr_photos_permission_filter'),
          height: controlHeight,
          isScrollable: false,
          selectedValue: _selectedPermissionFilter,
          items: [
            TashilConnectedButtonItem(
              value: 'all',
              label: _l10n.hrTabsAllCount(_cachedPermissions.length),
              icon: Icons.filter_list_rounded,
            ),
            TashilConnectedButtonItem(
              value: 'active',
              label: _l10n.hrTabsActivePluralCount(buckets.active.length),
              icon: Icons.check_circle_outline_rounded,
            ),
            TashilConnectedButtonItem(
              value: 'pending',
              label: _l10n.hrTabsPendingCount(buckets.pending.length),
              icon: Icons.hourglass_top_rounded,
            ),
            TashilConnectedButtonItem(
              value: 'expired',
              label: _l10n.hrTabsExpiredCount(buckets.expired.length),
              icon: Icons.event_busy_rounded,
            ),
          ],
          onSelected: (val) => setState(() => _selectedPermissionFilter = val),
        ),
      ];
    }

    // TAS-950: one line (view switch and filters at the start, the two
    // buttons at the end) when the toolbar's own width has room for it;
    // otherwise the buttons drop to a second line at the end. The width is
    // the toolbar's, not the window's, so the shell's sidebar counts.
    return HrToolbarLine(
      key: const ValueKey('hr_photos_toolbar'),
      lead: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: viewSwitch,
      ),
      filters: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(mainAxisSize: MainAxisSize.min, children: filters),
      ),
      trailing: Wrap(
        spacing: TashilSpacing.sm,
        runSpacing: TashilSpacing.sm,
        alignment: WrapAlignment.end,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('hr_photos_monthly_report'),
            onPressed: _openMonthlyReport,
            icon: const Icon(Icons.calendar_month_rounded, size: 18),
            label: Text(_l10n.hrTabsMonthlyReport),
          ),
          FilledButton.icon(
            key: const ValueKey('hr_photos_request_permission'),
            onPressed: () => _showCreateRequestSheet(context),
            icon: const Icon(Icons.add_a_photo_rounded, size: 18),
            label: Text(_l10n.hrTabsRequestPhotoPermission),
          ),
        ],
      ),
    );
  }

  // ── M3 Branch Filter Dropdown ──
  Widget _buildM3BranchDropdown({
    required List<String> sortedBranches,
    required Map<String, int> branchCounts,
    required ColorScheme colorScheme,
    required int totalPhotos,
    double height = 40,
  }) {
    final isFiltered = _selectedBranch != 'all';
    final currentLabel = isFiltered ? _selectedBranch : _l10n.hrTabsAllBranches;

    return LayoutBuilder(
      builder: (context, menuConstraints) {
        final menuWidth = menuConstraints.maxWidth.clamp(180.0, 320.0);
        return SizedBox(
          height: height,
          child: PopupMenuButton<String>(
            tooltip: _l10n.hrTabsFilterByBranch,
            offset: Offset(0, height + 4),
            constraints: BoxConstraints(minWidth: menuWidth, maxWidth: 320),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(HrRadius.card),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                width: 1,
              ),
            ),
            color: colorScheme.surfaceContainerHigh,
            elevation: 3,
            onSelected: (val) => setState(() => _selectedBranch = val),
            itemBuilder: (context) {
              return [
                _buildM3MenuItem(
                  value: 'all',
                  label: _l10n.hrTabsAllBranches,
                  count: totalPhotos,
                  icon: Icons.storefront_rounded,
                  isSelected: !isFiltered,
                  colorScheme: colorScheme,
                  accentColor: !isFiltered ? colorScheme.primary : null,
                ),
                ...sortedBranches.map((b) {
                  final isSelected = _selectedBranch == b;
                  return _buildM3MenuItem(
                    value: b,
                    label: BranchDisplayCache.instance.displayName(b),
                    count: branchCounts[b],
                    icon: Icons.storefront_outlined,
                    isSelected: isSelected,
                    colorScheme: colorScheme,
                    accentColor: isSelected ? colorScheme.primary : null,
                  );
                }),
              ];
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(height / 2),
                border: Border.all(
                  color: isFiltered
                      ? colorScheme.primary
                      : colorScheme.outlineVariant.withValues(alpha: 0.35),
                  width: isFiltered ? 1.4 : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.storefront_rounded,
                    size: 16,
                    color: isFiltered
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      currentLabel,
                      style: HrFont.labelSmallOf(context)?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: isFiltered
                            ? colorScheme.primary
                            : colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ── M3 Delegate Filter Dropdown ──
  Widget _buildM3DelegateDropdown({
    required List<String> sortedDelegates,
    required Map<String, int> delegateCounts,
    required ColorScheme colorScheme,
    required int totalPhotos,
    double height = 36,
  }) {
    final isFiltered = _selectedDelegate != 'all';
    final currentLabel = isFiltered ? _selectedDelegate : _l10n.allDelegates;

    return LayoutBuilder(
      builder: (context, menuConstraints) {
        final menuWidth = menuConstraints.maxWidth.clamp(180.0, 320.0);
        return SizedBox(
          height: height,
          child: PopupMenuButton<String>(
            tooltip: _l10n.hrTabsFilterByDelegate,
            offset: Offset(0, height + 4),
            constraints: BoxConstraints(minWidth: menuWidth, maxWidth: 320),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(HrRadius.card),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                width: 1,
              ),
            ),
            color: colorScheme.surfaceContainerHigh,
            elevation: 3,
            onSelected: (val) => setState(() => _selectedDelegate = val),
            itemBuilder: (context) {
              return [
                _buildM3MenuItem(
                  value: 'all',
                  label: _l10n.allDelegates,
                  count: totalPhotos,
                  icon: Icons.person_rounded,
                  isSelected: !isFiltered,
                  colorScheme: colorScheme,
                  accentColor: !isFiltered ? colorScheme.primary : null,
                ),
                ...sortedDelegates.map((d) {
                  final isSelected = _selectedDelegate == d;
                  return _buildM3MenuItem(
                    value: d,
                    label: d,
                    count: delegateCounts[d],
                    icon: Icons.person_outline_rounded,
                    isSelected: isSelected,
                    colorScheme: colorScheme,
                    accentColor: isSelected ? colorScheme.primary : null,
                  );
                }),
              ];
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(height / 2),
                border: Border.all(
                  color: isFiltered
                      ? colorScheme.primary
                      : colorScheme.outlineVariant.withValues(alpha: 0.35),
                  width: isFiltered ? 1.4 : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.person_rounded,
                    size: 16,
                    color: isFiltered
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      currentLabel,
                      style: HrFont.labelSmallOf(context)?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: isFiltered
                            ? colorScheme.primary
                            : colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ── M3 Menu Item with Counter Pill and Checkmark ──
  PopupMenuItem<String> _buildM3MenuItem({
    required String value,
    required String label,
    required int? count,
    required IconData icon,
    required bool isSelected,
    required ColorScheme colorScheme,
    Color? accentColor,
  }) {
    final effectiveColor =
        accentColor ??
        (isSelected ? colorScheme.primary : colorScheme.onSurface);

    return PopupMenuItem<String>(
      value: value,
      height: 40,
      child: Row(
        children: [
          Icon(icon, size: 18, color: effectiveColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? colorScheme.primary : colorScheme.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (count != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.primary.withValues(alpha: 0.15)
                    : colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(HrRadius.chip),
              ),
              child: Text(
                '$count',
                style: HrFont.labelSmallOf(context)?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (isSelected)
            Icon(Icons.check_rounded, size: 18, color: colorScheme.primary),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────
  // TAB 1: أذونات التصوير مع الفلترة حسب الحالة وتفاصيل الإذن
  // ─────────────────────────────────────────────────────────
  Widget _buildPermissionsList(
    List<PhotoPermission> permissions,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final buckets = _permissionBuckets(permissions);
    final activeList = buckets.active;
    final pendingList = buckets.pending;
    final expiredList = buckets.expired;

    // Filter by selected tab chip
    List<PhotoPermission> baseList = permissions;
    if (_selectedPermissionFilter == 'active') {
      baseList = activeList;
    } else if (_selectedPermissionFilter == 'pending') {
      baseList = pendingList;
    } else if (_selectedPermissionFilter == 'expired') {
      baseList = expiredList;
    }

    final filtered = baseList;

    // TAS-149: on the web the status filter sits in the page toolbar, and
    // the one request button is the toolbar's, so the empty state has no
    // button of its own.
    if (WebRuntimePolicy.isWeb) {
      if (filtered.isEmpty) {
        return HrEmptyState(
          key: const ValueKey('hr_photos_permissions_empty'),
          icon: Icons.assignment_outlined,
          title: permissions.isEmpty
              ? _l10n.hrTabsNoPhotoPermissions
              : _l10n.hrTabsNoPermissionsMatchFilter,
          message: permissions.isEmpty
              ? _l10n.hrTabsPermissionsEmptyMessage
              : null,
          action: permissions.isEmpty
              ? null
              : TextButton(
                  onPressed: () =>
                      setState(() => _selectedPermissionFilter = 'all'),
                  child: Text(_l10n.hrTabsShowAll),
                ),
        );
      }
      return _buildPermissionsGrid(filtered, theme, colorScheme);
    }

    return Column(
      children: [
        // Filter Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            border: Border(
              bottom: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                width: 1.0,
              ),
            ),
          ),
          child: Column(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final isDesktop = constraints.maxWidth >= 768;

                  final filterGroup = TashilConnectedButtonGroup<String>(
                    height: 40,
                    isScrollable: false,
                    selectedValue: _selectedPermissionFilter,
                    items: [
                      TashilConnectedButtonItem(
                        value: 'all',
                        label: _l10n.hrTabsAllCount(permissions.length),
                        icon: Icons.filter_list_rounded,
                      ),
                      TashilConnectedButtonItem(
                        value: 'active',
                        label: _l10n.hrTabsActivePluralCount(activeList.length),
                        icon: Icons.check_circle_outline_rounded,
                      ),
                      TashilConnectedButtonItem(
                        value: 'pending',
                        label: _l10n.hrTabsPendingCount(pendingList.length),
                        icon: Icons.hourglass_top_rounded,
                      ),
                      TashilConnectedButtonItem(
                        value: 'expired',
                        label: _l10n.hrTabsExpiredCount(expiredList.length),
                        icon: Icons.event_busy_rounded,
                      ),
                    ],
                    onSelected: (val) {
                      setState(() => _selectedPermissionFilter = val);
                    },
                  );

                  // TAS-950: large text on a tablet scrolls sideways
                  // instead of running past the edge.
                  if (isDesktop) {
                    return Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: filterGroup,
                      ),
                    );
                  }

                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: filterGroup,
                  );
                },
              ),

              // Summary & Clear Filters Bar
              if (_selectedPermissionFilter != 'all') ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _l10n.hrTabsResultsShown(
                        filtered.length,
                        permissions.length,
                      ),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        setState(() {
                          _selectedPermissionFilter = 'all';
                        });
                      },
                      child: Text(
                        _l10n.hrTabsClearFilters,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colorScheme.error,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),

        // List Content
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.assignment_outlined,
                        size: 56,
                        color: colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        permissions.isEmpty
                            ? _l10n.hrTabsNoCompanyPermissions
                            : _l10n.hrTabsNoPermissionsMatchSelectedFilter,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => _showCreateRequestSheet(context),
                        icon: const Icon(Icons.add_a_photo_rounded, size: 18),
                        label: Text(_l10n.hrTabsSendNewPhotoRequest),
                      ),
                    ],
                  ),
                )
              : _buildPermissionsGrid(filtered, theme, colorScheme),
        ),
      ],
    );
  }

  /// Permission cards: a grid on wide layouts, a list on narrow ones.
  Widget _buildPermissionsGrid(
    List<PhotoPermission> filtered,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    return RefreshIndicator(
      onRefresh: () async => _refreshData(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth > 750) {
            // TAS-942: rows of cards that take their content's height (the
            // old grid gave every card width / 1.85, so the buttons and an
            // expanded branch list ran past the card edge). Same column count
            // as the old SliverGridDelegateWithMaxCrossAxisExtent(550).
            final columns = permissionGridColumns(constraints.maxWidth);
            final rowCount = (filtered.length / columns).ceil();
            return ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              itemCount: rowCount,
              separatorBuilder: (context, index) =>
                  const SizedBox(height: TashilSpacing.md),
              itemBuilder: (context, row) => IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var col = 0; col < columns; col++) ...[
                      if (col > 0) const SizedBox(width: TashilSpacing.md),
                      Expanded(
                        child: row * columns + col < filtered.length
                            ? _buildPermissionCard(
                                filtered[row * columns + col],
                                theme,
                                colorScheme,
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            itemCount: filtered.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) =>
                _buildPermissionCard(filtered[index], theme, colorScheme),
          );
        },
      ),
    );
  }

  Widget _buildPermissionCard(
    PhotoPermission perm,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final isApproved = perm.status.toLowerCase() == 'approved';
    final isPending = perm.status.toLowerCase() == 'pending';
    final isExpired = isApproved && perm.endDate.isBefore(todayStart);
    final isActive = isApproved && !perm.endDate.isBefore(todayStart);

    final daysCount = perm.endDate.difference(perm.startDate).inDays;

    return Card(
      elevation: 0,
      // TAS-942: nothing drawn past the card edge onto the next card.
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HrRadius.card),
        // TAS-604: one card style; the status is the pill only.
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top Row: Icon + Company/Branch + Status Badge
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  // TAS-384: icons on cards are primary / onPrimary.
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(HrRadius.chip),
                  ),
                  child: Icon(
                    isActive
                        ? Icons.verified_rounded
                        : isPending
                        ? Icons.hourglass_top_rounded
                        : Icons.assignment_outlined,
                    color: colorScheme.onPrimary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        perm.companyName.isNotEmpty
                            ? perm.companyName
                            : _l10n.hrTabsPhotoPermission,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _l10n.hrTabsAuthorizedPeriod(
                          daysCount,
                          DateFormat('yyyy/MM/dd').format(perm.startDate),
                          DateFormat('yyyy/MM/dd').format(perm.endDate),
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (isActive
                                ? HrStatusColors.of(context).success
                                : isPending
                                ? HrStatusColors.of(context).warning
                                : isExpired
                                ? HrStatusColors.of(context).danger
                                : colorScheme.outline)
                            .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(HrRadius.button),
                  ),
                  child: Text(
                    isActive
                        ? _l10n.hrTabsActiveAuthorized
                        : isPending
                        ? _l10n.statusPendingReview
                        : isExpired
                        ? _l10n.hrTabsExpired
                        : _l10n.rejectedStatus,
                    style: HrFont.labelSmallOf(context)?.copyWith(
                      color: isActive
                          ? HrStatusColors.of(context).success
                          : isPending
                          ? HrStatusColors.of(context).warning
                          : isExpired
                          ? HrStatusColors.of(context).danger
                          : colorScheme.outline,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),

            // Department Chip
            if (perm.department != null && perm.department!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(HrRadius.chip),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.category_rounded,
                      size: 14,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _l10n.hrTabsDepartment(
                        photoDepartmentLabel(_l10n, perm.department!),
                      ),
                      style: HrFont.labelSmallOf(context)?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Branches
            const SizedBox(height: 8),
            // TAS-856: a pending or rejected request lists the requested
            // branches, not «approved» ones.
            Text(
              // Same split as the status badge: only approved says approved.
              !isApproved
                  ? _l10n.hrTabsRequestedBranches(perm.branchNames.length)
                  : _l10n.hrTabsApprovedBranches(perm.branchNames.length),
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            // TAS-942 review: keyed, so «show more» stays with its permission
            // when the filter or the column count moves the cards.
            _HRBranchNamesList(
              key: ValueKey('hr_perm_branches_${perm.uid}'),
              branchNames: perm.branchNames,
            ),

            const SizedBox(height: 12),
            const Divider(height: 16),

            // Action Buttons. TAS-942: a full-width Wrap at the end edge, so
            // on a narrow card (two columns at ~800px, or Arabic with both
            // buttons) the main button goes to its own line, still at the end,
            // instead of running past the card edge.
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: TashilSpacing.sm,
                runSpacing: TashilSpacing.xs,
                children: [
                  // TAS-972: only the requester may cancel (the rules allow
                  // its own pending request only); older requests whose
                  // requestedBy is not this user show no button that would fail.
                  if (isPending && perm.requestedBy == widget.hrDelegate.uid)
                    TextButton.icon(
                      onPressed: () => _confirmCancelPermission(perm),
                      icon: Icon(
                        Icons.cancel_outlined,
                        size: 16,
                        color: colorScheme.error,
                      ),
                      label: Text(
                        _l10n.hrTabsCancelRequest,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: colorScheme.error,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(HrRadius.card),
                      ),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              CapturedPhotosViewScreen(photoPermission: perm),
                        ),
                      );
                    },
                    icon: const Icon(Icons.collections_rounded, size: 16),
                    label: Text(
                      _l10n.hrTabsViewPermissionPhotos,
                      style: Theme.of(
                        context,
                      ).textTheme.labelMedium?.copyWith(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────
// ويدجت عرض أسماء الفروع مع خاصية الطي/التوسيع
// ─────────────────────────────────────────────────────────
class _HRBranchNamesList extends StatefulWidget {
  final List<String> branchNames;

  const _HRBranchNamesList({super.key, required this.branchNames});

  @override
  State<_HRBranchNamesList> createState() => _HRBranchNamesListState();
}

class _HRBranchNamesListState extends State<_HRBranchNamesList> {
  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = widget.branchNames.isEmpty
        ? _l10n.hrTabsAllCompanyBranches
        : widget.branchNames
              .map(BranchDisplayCache.instance.displayName)
              .join(_l10n.hrTabsListSeparator);

    return GestureDetector(
      onTap: () {
        setState(() {
          _isExpanded = !_isExpanded;
        });
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: theme.textTheme.bodySmall,
            maxLines: _isExpanded ? null : 2,
            overflow: _isExpanded
                ? TextOverflow.visible
                : TextOverflow.ellipsis,
          ),
          if (text.length > 60 || widget.branchNames.length > 3) ...[
            const SizedBox(height: 2),
            Text(
              // No unicode arrows in labels (m3-kit icons rule).
              _isExpanded
                  ? _l10n.hrTabsShowLess
                  : _l10n.hrTabsShowMoreBranches(widget.branchNames.length),
              style: HrFont.labelSmallOf(context)?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────
// شيت إرسال طلب إذن تصوير جديد لمسؤولي الموارد البشرية
// ─────────────────────────────────────────────────────────
/// TAS-758: the branches are the HR person's own chain only
/// ([PhotoRequestBranches]); it used to send every root branch.
class HrPhotoRequestSheet extends StatefulWidget {
  final Delegate hrDelegate;
  final PhotoPermissionBloc photoBloc;

  /// True inside [showHrAdaptiveSheet] on the web: no own title row,
  /// background or padding.
  final bool framed;

  /// Tests pass the chain's branches; the app reads Firestore.
  final PhotoRequestBranchesLoad? loadBranches;

  const HrPhotoRequestSheet({
    super.key,
    required this.hrDelegate,
    required this.photoBloc,
    this.framed = false,
    this.loadBranches,
  });

  @override
  State<HrPhotoRequestSheet> createState() => _HrPhotoRequestSheetState();
}

class _HrPhotoRequestSheetState extends State<HrPhotoRequestSheet> {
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

    // Web dialog: [HrSheetFrame] draws the title, close button and padding,
    // so the sheet chrome below turns into a plain pass-through.
    final framed = widget.framed;
    // TAS-961: the modal sheet draws the surface, shape and drag handle
    // (theme), so this stays transparent in both hosts.
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: framed
            ? EdgeInsets.zero
            : EdgeInsets.only(
                top: 0,
                left: 24,
                right: 24,
                bottom: media.viewInsets.bottom + 24,
              ),
        child: PhotoRequestBranches(
          organizationUID: widget.hrDelegate.organizationUID,
          load: widget.loadBranches,
          builder: (context, branchesState, retryBranches) {
            final branches = branchesState.branches;
            final isLoadingBranches = branchesState.loading;
            final chainName = widget.hrDelegate.organizationName.trim();

            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!framed) ...[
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
                  ],

                  // القسم المطلوب للتصوير
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(HrRadius.card),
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
                          isExpanded: true,
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                HrRadius.card,
                              ),
                            ),
                            filled: true,
                            fillColor: colorScheme.surface,
                          ),
                          items: PhotoPermissionDepartment.values.map((dept) {
                            return DropdownMenuItem<String>(
                              value: dept.storedValue,
                              child: Text(
                                dept.label(_l10n),
                                style: Theme.of(context).textTheme.bodyMedium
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

                  // كارت مدة الإذن (30 يوم)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(
                        alpha: 0.25,
                      ),
                      borderRadius: BorderRadius.circular(HrRadius.card),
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
                                  borderRadius: BorderRadius.circular(
                                    HrRadius.button,
                                  ),
                                ),
                                child: Text(
                                  _l10n.hrTabsOneMonth,
                                  style: Theme.of(context).textTheme.bodyMedium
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
                                _l10n.hrTabsStartDate(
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
                                _l10n.hrTabsEndDate(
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

                  // كارت نطاق الفروع
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colorScheme.secondaryContainer.withValues(
                        alpha: 0.25,
                      ),
                      borderRadius: BorderRadius.circular(HrRadius.card),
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
                              // TAS-856: the count only, so it always shows
                              // (same chip as the supervisor sheet); not
                              // after a failed load.
                              PhotoRequestBranchCountChip(
                                count: branches.length,
                                borderRadius: HrRadius.button,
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

                  // زر الإرسال (TAS-856: same button as the supervisor sheet)
                  PhotoRequestSubmitButton(
                    borderRadius: HrRadius.card,
                    icon: const Icon(Icons.send_rounded, size: 18),
                    onPressed: !branchesState.canSubmit
                        ? null
                        : () {
                            widget.photoBloc.add(
                              RequestPermissionRequested(
                                organizationUID:
                                    widget.hrDelegate.organizationUID,
                                companyUID: widget.hrDelegate.companyUID,
                                companyName: widget.hrDelegate.companyName,
                                companyCode: null,
                                branchIds: branches.map((b) => b.id).toList(),
                                branchNames: branches
                                    .map((b) => b.branchName)
                                    .toList(),
                                startDate: _startDate,
                                endDate: _endDate,
                                requestedBy: widget.hrDelegate.uid,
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

/// TAS-942: columns of the wide permission list, the same count the old
/// `SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 550,
/// crossAxisSpacing: 12)` gave inside the 16px side padding.
@visibleForTesting
int permissionGridColumns(double maxWidth) {
  final usable = maxWidth - 32;
  return math.max(1, (usable / (550 + 12)).ceil());
}

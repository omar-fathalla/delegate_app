import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_list_parts.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_merged_tabs.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_photo_permissions_view.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_photos_view.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_photos_tab.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/permission_focus.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/captured_photos_view_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/delegate_camera_capture_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/monthly_photo_report_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/supervisor_permissions_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1130: the company supervisor's «نظام الصور»: the field photos and the
/// photo permissions, one tab each.
class SupervisorPhotosScreen extends StatefulWidget {
  const SupervisorPhotosScreen({
    super.key,
    required this.delegate,
    this.initialTab = photosTab,
    this.focusPermissionId,
  });

  static const int photosTab = 0;
  static const int permissionsTab = 1;

  final Delegate delegate;
  final int initialTab;

  /// TAS-584: opened from a push on one request.
  final String? focusPermissionId;

  @override
  State<SupervisorPhotosScreen> createState() => _SupervisorPhotosScreenState();
}

class _SupervisorPhotosScreenState extends State<SupervisorPhotosScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 2,
    initialIndex: widget.initialTab,
    vsync: this,
  );
  late int _index = widget.initialTab;
  final GlobalKey<HRPhotosTabState> _photosKey = GlobalKey();

  /// Here, not in the tab: the pending count shows before the tab is opened.
  late final PhotoPermissionBloc _permissions = di.sl<PhotoPermissionBloc>();
  final ValueNotifier<int> _pending = ValueNotifier(0);

  late final List<Widget> _pages = [
    KeepAliveTab(
      child: HRPhotosTab(
        key: _photosKey,
        hrDelegate: widget.delegate,
        viewBuilder: (context, data) => SupervisorBranchNames(
          builder: (_) => SupervisorPhotosView(data: data),
        ),
      ),
    ),
    KeepAliveTab(
      child: SupervisorPermissionsScreen(
        supervisorDelegate: widget.delegate,
        viewBuilder: (context, data) => SupervisorBranchNames(
          builder: (_) => SupervisorPhotoPermissionsView(
            supervisor: widget.delegate,
            data: data,
            focusPermissionId: widget.focusPermissionId,
            onTakePhoto: _takePhoto,
            onViewPhotos: (p) =>
                _pushWithBloc(CapturedPhotosViewScreen(photoPermission: p)),
          ),
        ),
      ),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (_index != _tabs.index) setState(() => _index = _tabs.index);
    });
    _loadPermissions();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _permissions.close();
    _pending.dispose();
    super.dispose();
  }

  void _loadPermissions() => _permissions.add(
    LoadPermissionsRequested(
      organizationUID: widget.delegate.organizationUID,
      companyUID: widget.delegate.companyUID,
    ),
  );

  void _refresh() => _index == SupervisorPhotosScreen.photosTab
      ? _photosKey.currentState?.refreshData()
      : _loadPermissions();

  /// TAS-613: a new bloc for each route, never this page's: the opened
  /// screen loads its own list into it.
  Future<void> _pushWithBloc(Widget screen) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider(
        create: (_) => di.sl<PhotoPermissionBloc>(),
        child: screen,
      ),
    ),
  );

  Future<void> _takePhoto([PhotoPermission? permission]) async {
    await _pushWithBloc(
      DelegateCameraCaptureScreen(
        delegate: widget.delegate,
        initialPermission: permission,
      ),
    );
    if (mounted) _photosKey.currentState?.refreshData();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final onPhotos = _index == SupervisorPhotosScreen.photosTab;
    return BlocProvider.value(
      value: _permissions,
      child: BlocListener<PhotoPermissionBloc, PhotoPermissionState>(
        listener: (context, state) {
          if (state is! PhotoPermissionsLoaded) return;
          final now = DateTime.now();
          _pending.value = state.permissions
              .where((p) => permissionStatusFilter(p, now) == 'pending')
              .length;
        },
        child: Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.supervisorPhotosTitle,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (widget.delegate.companyName.isNotEmpty)
                  Text(
                    widget.delegate.companyName,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
            actions: [
              IconButton(
                key: const Key('supervisor_photos_archive'),
                icon: const Icon(Icons.calendar_month_outlined),
                tooltip: l10n.sppMonthlyArchiveTooltip,
                onPressed: () => _pushWithBloc(
                  MonthlyPhotoReportScreen(
                    delegate: widget.delegate,
                    showAppBar: true,
                  ),
                ),
              ),
              IconButton(
                key: const Key('supervisor_photos_refresh'),
                icon: const Icon(Icons.refresh_rounded),
                tooltip: l10n.refreshAction,
                onPressed: _refresh,
              ),
            ],
            bottom: TabBar(
              key: const Key('supervisor_photos_tabs'),
              isScrollable: supervisorTabsScroll(context),
              labelPadding: const EdgeInsets.symmetric(
                horizontal: TashilSpacing.sm,
              ),
              controller: _tabs,
              tabs: [
                SupervisorCountTab(label: l10n.adfSummaryPhotos),
                SupervisorCountTab(
                  label: l10n.supervisorTabPhotoPermissions,
                  count: _pending,
                ),
              ],
            ),
          ),
          body: TabBarView(controller: _tabs, children: _pages),
          floatingActionButton: onPhotos
              ? FloatingActionButton.extended(
                  key: const ValueKey('supervisor_photos_take'),
                  heroTag: 'supervisor_photos_fab',
                  onPressed: _takePhoto,
                  icon: const Icon(Icons.photo_camera_rounded),
                  label: Text(l10n.sppTakePhoto),
                )
              : Builder(
                  key: const ValueKey('supervisor_photos_request'),
                  builder: (context) => FloatingActionButton.extended(
                    heroTag: 'supervisor_photos_fab',
                    onPressed: () => showSupervisorPhotoRequestSheet(
                      context,
                      widget.delegate,
                    ),
                    icon: const Icon(Icons.add_a_photo_rounded),
                    label: Text(l10n.sppRequestPermission),
                  ),
                ),
        ),
      ),
    );
  }
}

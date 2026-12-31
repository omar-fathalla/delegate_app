import 'package:delegate_app/core/l10n/full_day_date.dart';
import 'package:delegate_app/core/l10n/short_time.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/layout.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'dart:async';
import 'package:delegate_app/core/l10n/display_names.dart';
import 'package:delegate_app/core/services/branches_session_cache.dart';
import 'package:delegate_app/core/services/firestore_client_health.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart' hide Bidi, TextDirection;
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/widgets/pull_to_refresh.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:delegate_app/features/marketing/presentation/bloc/marketing_bloc.dart';
import 'package:delegate_app/features/marketing/data/services/branch_preference_service.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/attendance/presentation/pages/attendance_screen.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:delegate_app/core/widgets/app_loading_indicator.dart';
import 'package:delegate_app/core/utils/file_download_helper.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/features/marketing/data/models/floor_verification_model.dart';
import 'package:delegate_app/features/marketing/data/services/floor_verification_service.dart';
import 'package:delegate_app/features/marketing/presentation/widgets/branch_desktop_list.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/features/marketing/data/datasources/marketing_remote_data_source.dart';
import 'package:delegate_app/features/marketing/data/services/real_test_metrics.dart';

/// الشاشة الرئيسية للفروع - تعرض جميع الفروع المفضلة في نفس الصفحة
class BranchHomeScreen extends StatelessWidget {
  final Delegate marketingUser;
  final bool showAppBar;

  /// False while this screen sits in a hidden tab of a shell's
  /// IndexedStack. The live listener is stopped then, so check-ins at the
  /// favorite branches don't trigger full reloads nobody sees; showing the
  /// tab again reloads once and re-subscribes (TAS-231, from PR #188).
  final bool isActive;

  /// Set by the marketing shell on a desktop browser only (TAS-1161): the
  /// branches and the open branch side by side, and which one is open.
  /// Null (the app, narrow windows, other shells) keeps the phone layout.
  final DesktopBranchSelection? desktopBranch;

  const BranchHomeScreen({
    super.key,
    required this.marketingUser,
    this.showAppBar = false,
    this.isActive = true,
    this.desktopBranch,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final bloc = di.sl<MarketingBloc>();
        // Single fetch path: preferences listener loads attendance once.
        // Favorites collapse defaults are applied in the view when prefs load.
        bloc.add(LoadBranchPreferences(userId: marketingUser.uid));
        return bloc;
      },
      child: _BranchHomeView(
        marketingUser: marketingUser,
        showAppBar: showAppBar,
        isActive: isActive,
        desktopBranch: desktopBranch,
      ),
    );
  }
}

class _BranchHomeView extends StatefulWidget {
  final Delegate marketingUser;
  final bool showAppBar;
  final bool isActive;
  final DesktopBranchSelection? desktopBranch;

  const _BranchHomeView({
    required this.marketingUser,
    this.showAppBar = false,
    this.isActive = true,
    this.desktopBranch,
  });

  @override
  State<_BranchHomeView> createState() => _BranchHomeViewState();
}

class _BranchHomeViewState extends State<_BranchHomeView>
    with WidgetsBindingObserver {
  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  bool get _isDesktop => widget.desktopBranch != null;

  List<String> _favoriteBranches = [];
  bool _prefsLoaded = false;
  DateTime _selectedDate = DateTime.now();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  /// Set of collapsed branch names. When favorites >= 5, all but the active
  /// (or first) branch start collapsed; expand on tap (lazy card build).
  final Set<String> _collapsedBranches = {};
  bool _didApplyDefaultCollapse = false;

  /// Cache of last loaded state to prevent full-screen blinking during incremental loads
  AllBranchesAttendanceLoaded? _lastLoadedState;

  /// Floor verification service for 0ms local cache and background cloud sync
  late final FloorVerificationService _floorService;

  /// Map of delegateId -> FloorVerificationItem for the selected date
  Map<String, FloorVerificationItem> _floorVerifications = {};

  /// Filter state per branch: 'all' | 'remaining' | 'verified' | 'missing'
  final Map<String, String> _branchFilter = {};

  /// Periodic timer for auto-refresh heartbeat (every 30s)
  /// Live updates (TAS-260): a Firestore listener on today's attendance for
  /// the favorite branches replaces the old 30-second polling timer. It only
  /// costs reads when a record changes, and it is stopped while the app is in
  /// the background.
  StreamSubscription<void>? _liveSub;
  Timer? _liveDebounce;

  /// App lifecycle listener to sync immediately upon app resume
  AppLifecycleListener? _lifecycleListener;

  /// Timestamp of the last successful sync with server
  DateTime? _lastSyncTime;

  /// TAS-403: the add-branch FAB hides while the keyboard is open. Read from
  /// the window, because the Scaffold body's MediaQuery has the keyboard
  /// inset removed.
  bool _keyboardOpen = false;

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final open = View.of(context).viewInsets.bottom > 0;
    if (open != _keyboardOpen) setState(() => _keyboardOpen = open);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listenToDesktopBranch(null);
    try {
      _floorService = di.sl<FloorVerificationService>();
      final prefService = di.sl<BranchPreferenceService>();
      final favorites = prefService.getFavoriteBranches(
        widget.marketingUser.uid,
      );
      _favoriteBranches = favorites;
      _prefsLoaded = true;
      _applyDefaultCollapseIfNeeded(favorites);
      _floorVerifications = _floorService.getLocalVerifications(_selectedDate);
      _syncFloorVerificationsFromCloud();

      _watchLive();

      // Stop listening in the background; revalidate and listen again on resume.
      _lifecycleListener = AppLifecycleListener(
        onHide: _stopLive,
        onResume: () {
          // A hidden tab catches up when it is shown again (didUpdateWidget).
          if (!widget.isActive) return;
          if (mounted && _favoriteBranches.isNotEmpty) {
            _loadAllBranches(context, _favoriteBranches, forceRefresh: true);
            _syncFloorVerificationsFromCloud();
          }
          _watchLive();
        },
      );
    } catch (e, st) {
      debugPrint(
        'BranchHomeScreen: initState branch prefs/load failed: $e\n$st',
      );
    }
  }

  @override
  void didUpdateWidget(covariant _BranchHomeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _listenToDesktopBranch(oldWidget.desktopBranch);
    if (oldWidget.isActive == widget.isActive) return;
    if (!widget.isActive) {
      _stopLive();
      return;
    }
    // Shown again: catch up on what changed while hidden, then listen.
    if (_favoriteBranches.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.isActive || _favoriteBranches.isEmpty) return;
        _loadAllBranches(context, _favoriteBranches, forceRefresh: true);
        _syncFloorVerificationsFromCloud();
      });
    }
    _watchLive();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.desktopBranch?.removeListener(_onDesktopBranch);
    _stopLive();
    _lifecycleListener?.dispose();
    _searchController.dispose();
    super.dispose();
  }

  int _todayRequests = 0;

  void _listenToDesktopBranch(DesktopBranchSelection? old) {
    final now = widget.desktopBranch;
    if (old == now) return;
    old?.removeListener(_onDesktopBranch);
    now?.addListener(_onDesktopBranch);
    _todayRequests = now?.todayRequests ?? 0;
  }

  /// Opened from the desktop home: show today, with no search or filter.
  void _onDesktopBranch() {
    final requests = widget.desktopBranch!.todayRequests;
    if (requests == _todayRequests) return;
    _todayRequests = requests;
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _branchFilter.clear();
    });
    if (!DateUtils.isSameDay(_selectedDate, DateTime.now())) {
      _changeDate(DateTime.now());
    }
  }

  void _stopLive() {
    _liveDebounce?.cancel();
    _liveDebounce = null;
    _liveSub?.cancel();
    _liveSub = null;
  }

  /// (Re)starts the attendance listener for the current favorites and date.
  /// Disabled during REAL_TEST_METRICS so cold/warm measurements stay clean.
  void _watchLive() {
    _stopLive();
    if (!widget.isActive) return;
    if (RealTestMetrics.enabled || _favoriteBranches.isEmpty) return;
    if (!di.sl.isRegistered<MarketingRemoteDataSource>()) return;
    _liveSub = di
        .sl<MarketingRemoteDataSource>()
        .watchTodayAttendanceChanges(
          branchNames: _favoriteBranches,
          organizationId: widget.marketingUser.organizationUID,
          date: _selectedDate,
        )
        .listen((_) {
          // Several check-ins in a burst become one reload.
          _liveDebounce?.cancel();
          _liveDebounce = Timer(const Duration(seconds: 3), () {
            if (!mounted || _favoriteBranches.isEmpty) return;
            _loadAllBranches(context, _favoriteBranches, forceRefresh: true);
            _syncFloorVerificationsFromCloud();
          });
        });
  }

  Future<void> _syncFloorVerificationsFromCloud() async {
    if (_favoriteBranches.isEmpty) return;
    final date = _selectedDate;
    try {
      final cloudData = await _floorService.fetchCloudVerifications(
        date: date,
        branchNames: _favoriteBranches,
      );
      // Another day may have been picked while this one loaded.
      if (mounted && date == _selectedDate) {
        setState(() {
          _floorVerifications = cloudData;
        });
      }
    } catch (_) {}
  }

  void _toggleFloorVerification(
    Map<String, dynamic> record, [
    String? fallbackBranch,
  ]) {
    final delegateId = record['delegateId'] as String? ?? '';
    final branchName = (record['branchName'] as String? ?? fallbackBranch ?? '')
        .trim();
    if (delegateId.isEmpty || branchName.isEmpty) return;

    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final currentItem = _floorVerifications[delegateId];

    if (currentItem != null && currentItem.isVerified) {
      // Toggle OFF -> unverified
      HapticFeedback.lightImpact();
      _floorService.removeVerification(
        dateStr: dateStr,
        branchName: branchName,
        delegateId: delegateId,
      );
      setState(() {
        _floorVerifications.remove(delegateId);
      });
    } else {
      // Toggle ON -> verified (متواجد بالصالة)
      HapticFeedback.mediumImpact();
      final item = FloorVerificationItem(
        delegateId: delegateId,
        branchName: branchName,
        date: dateStr,
        status: 'verified',
        timestamp: DateTime.now(),
        verifiedBy: widget.marketingUser.uid,
        verifierName: floorCheckVerifierName(widget.marketingUser),
      );
      _floorService.saveVerification(item: item);
      setState(() {
        _floorVerifications[delegateId] = item;
      });
    }
  }

  void _showFloorVerificationDialog(
    BuildContext context,
    Map<String, dynamic> record, [
    String? fallbackBranch,
  ]) {
    final delegateId = record['delegateId'] as String? ?? '';
    final branchName = (record['branchName'] as String? ?? fallbackBranch ?? '')
        .trim();
    final fullName = record['fullName'] as String? ?? _l10n.mktTheDelegate;
    if (delegateId.isEmpty || branchName.isEmpty) return;

    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final currentItem = _floorVerifications[delegateId];

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bCtx) {
        final theme = Theme.of(bCtx);
        final cs = theme.colorScheme;
        final semantic = TashilSemanticColors.of(bCtx);

        return SafeArea(
          child: Padding(
            // TAS-623: one drag handle, from the theme (showDragHandle).
            padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _l10n.mktFloorStatusTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  fullName,
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 16),

                // Option 1: متواجد بالصالة (تم التأكد)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(TashilRadius.medium),
                    side: BorderSide(
                      color: currentItem?.isVerified == true
                          ? semantic.success
                          : cs.outlineVariant,
                      width: currentItem?.isVerified == true ? 1.5 : 1,
                    ),
                  ),
                  tileColor: currentItem?.isVerified == true
                      ? semantic.successContainer
                      : cs.surfaceContainerLow,
                  leading: Icon(
                    Icons.check_circle_rounded,
                    color: semantic.success,
                    size: 26,
                  ),
                  title: Text(
                    _l10n.mktFloorPresentVerified,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: currentItem?.isVerified == true
                          ? semantic.onSuccessContainer
                          : cs.onSurface,
                    ),
                  ),
                  subtitle: Text(
                    _l10n.mktFloorPresentHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  trailing: currentItem?.isVerified == true
                      ? Icon(Icons.done_rounded, color: semantic.success)
                      : null,
                  onTap: () {
                    Navigator.pop(bCtx);
                    HapticFeedback.mediumImpact();
                    final item = FloorVerificationItem(
                      delegateId: delegateId,
                      branchName: branchName,
                      date: dateStr,
                      status: 'verified',
                      timestamp: DateTime.now(),
                      verifiedBy: widget.marketingUser.uid,
                      verifierName: floorCheckVerifierName(
                        widget.marketingUser,
                      ),
                    );
                    _floorService.saveVerification(item: item);
                    setState(() {
                      _floorVerifications[delegateId] = item;
                    });
                  },
                ),
                const SizedBox(height: 10),

                // Option 2: غير متواجد بالصالة (غائب عن الستاند)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(TashilRadius.medium),
                    side: BorderSide(
                      color: currentItem?.isMissing == true
                          ? cs.error
                          : cs.outlineVariant,
                      width: currentItem?.isMissing == true ? 1.5 : 1,
                    ),
                  ),
                  tileColor: currentItem?.isMissing == true
                      ? cs.errorContainer
                      : cs.surfaceContainerLow,
                  leading: Icon(
                    Icons.cancel_rounded,
                    color: cs.error,
                    size: 26,
                  ),
                  title: Text(
                    _l10n.mktFloorMissing,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: currentItem?.isMissing == true
                          ? cs.onErrorContainer
                          : cs.onSurface,
                    ),
                  ),
                  subtitle: Text(
                    _l10n.mktFloorMissingHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  trailing: currentItem?.isMissing == true
                      ? Icon(Icons.done_rounded, color: cs.error)
                      : null,
                  onTap: () {
                    Navigator.pop(bCtx);
                    HapticFeedback.heavyImpact();
                    final item = FloorVerificationItem(
                      delegateId: delegateId,
                      branchName: branchName,
                      date: dateStr,
                      status: 'missing',
                      timestamp: DateTime.now(),
                      verifiedBy: widget.marketingUser.uid,
                      verifierName: floorCheckVerifierName(
                        widget.marketingUser,
                      ),
                    );
                    _floorService.saveVerification(item: item);
                    setState(() {
                      _floorVerifications[delegateId] = item;
                    });
                  },
                ),

                if (currentItem != null) ...[
                  const SizedBox(height: 10),
                  // Option 3: إلغاء التحديد
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(TashilRadius.medium),
                      side: BorderSide(color: cs.outlineVariant),
                    ),
                    leading: Icon(
                      Icons.restart_alt_rounded,
                      color: cs.onSurfaceVariant,
                      size: 24,
                    ),
                    title: Text(
                      _l10n.mktFloorReset,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(bCtx);
                      HapticFeedback.lightImpact();
                      _floorService.removeVerification(
                        dateStr: dateStr,
                        branchName: branchName,
                        delegateId: delegateId,
                      );
                      setState(() {
                        _floorVerifications.remove(delegateId);
                      });
                    },
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  void _applyDefaultCollapseIfNeeded(List<String> favorites) {
    if (_didApplyDefaultCollapse) return;
    if (favorites.length < 5) return;
    _didApplyDefaultCollapse = true;
    final active = di.sl<BranchPreferenceService>().getActiveBranch(
      widget.marketingUser.uid,
    );
    final keepOpen =
        (active != null && active.isNotEmpty && favorites.contains(active))
        ? active
        : favorites.first;
    _collapsedBranches
      ..clear()
      ..addAll(favorites.where((b) => b != keepOpen));
  }

  void _toggleBranchExpansion(String branchName) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_collapsedBranches.contains(branchName)) {
        _collapsedBranches.remove(branchName);
      } else {
        _collapsedBranches.add(branchName);
      }
    });
  }

  void _collapseAll(List<String> branches) {
    HapticFeedback.lightImpact();
    setState(() {
      _collapsedBranches.addAll(branches);
    });
  }

  void _expandAll() {
    HapticFeedback.lightImpact();
    setState(() {
      _collapsedBranches.clear();
    });
  }

  void _loadAllBranches(
    BuildContext context,
    List<String> favorites, {
    bool forceRefresh = false,
  }) {
    if (favorites.isEmpty) return;
    context.read<MarketingBloc>().add(
      LoadAllFavoriteBranchesAttendance(
        favoriteBranches: favorites,
        organizationId: widget.marketingUser.organizationUID.isNotEmpty
            ? widget.marketingUser.organizationUID
            : 'PiioBFgxaHAeuRdjlDgj',
        date: _selectedDate,
        forceRefresh: forceRefresh,
      ),
    );
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2025),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && picked != _selectedDate) {
      if (!mounted) return;
      _changeDate(picked);
    }
  }

  void _changeDate(DateTime date) {
    setState(() {
      _selectedDate = date;
      _floorVerifications = _floorService.getLocalVerifications(date);
    });
    _loadAllBranches(context, _favoriteBranches, forceRefresh: true);
    _syncFloorVerificationsFromCloud();
    _watchLive();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return BlocConsumer<MarketingBloc, MarketingState>(
      listenWhen: (prev, curr) =>
          curr is BranchPreferencesLoaded ||
          curr is AllBranchesAttendanceLoaded ||
          curr is AllBranchesAttendanceError ||
          curr is AllBranchesAttendanceLoading,
      listener: (context, state) {
        if (state is AllBranchesAttendanceLoaded) {
          _lastSyncTime = DateTime.now();
        }
        if (state is BranchPreferencesLoaded) {
          final favorites = state.favoriteBranches;
          setState(() {
            _favoriteBranches = favorites;
            _prefsLoaded = true;
            _applyDefaultCollapseIfNeeded(favorites);
          });
          if (favorites.isEmpty) {
            // لا توجد فروع → افتح المنتقي
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _showBranchPicker(context);
            });
          } else {
            // حمّل بيانات كل الفروع دفعة واحدة
            _loadAllBranches(context, favorites);
          }
          _watchLive();
        }
      },
      buildWhen: (prev, curr) =>
          curr is BranchPreferencesLoaded ||
          curr is AllBranchesAttendanceLoading ||
          curr is AllBranchesAttendanceLoaded ||
          curr is AllBranchesAttendanceError,
      builder: (context, state) {
        if (!_prefsLoaded) {
          return const Center(child: TashilLoadingIndicator());
        }

        Widget body;

        if (_favoriteBranches.isEmpty) {
          body = _buildEmptyState(context, colorScheme);
        } else if (state is AllBranchesAttendanceLoaded) {
          _lastLoadedState = state;
          body = _buildAllBranches(context, state, colorScheme);
        } else if (state is AllBranchesAttendanceLoading) {
          if (_lastLoadedState != null && _lastLoadedState!.data.isNotEmpty) {
            body = _buildAllBranches(context, _lastLoadedState!, colorScheme);
          } else {
            body = _buildLoadingSkeletons(colorScheme);
          }
        } else if (state is AllBranchesAttendanceError) {
          if (_lastLoadedState != null && _lastLoadedState!.data.isNotEmpty) {
            body = _buildAllBranches(context, _lastLoadedState!, colorScheme);
          } else {
            body = _buildError(context, state.message, colorScheme);
          }
        } else if (_lastLoadedState != null &&
            _lastLoadedState!.data.isNotEmpty) {
          body = _buildAllBranches(
            context,
            _lastLoadedState!.copyWith(favoriteBranches: _favoriteBranches),
            colorScheme,
          );
        } else {
          body = _buildLoadingSkeletons(colorScheme);
        }

        // TAS-820: inside a shell (AdminMainScreen / MarketingMainScreen)
        // the FAB is drawn on the shell's Scaffold through ShellFab, so a
        // snackbar that stays until closed (TAS-593) floats above it. On its
        // own: the route with an app bar (branch_attendance, never in a
        // shell) uses its own Scaffold's FAB, and the bare screen (no
        // Scaffold) keeps the FAB in a Stack as before.
        final shellHosted = ShellFabHost.maybeOf(context) != null;
        final fab = _addBranchFab();
        final Widget content = widget.showAppBar || shellHosted
            ? body
            : Stack(
                children: [
                  body,
                  PositionedDirectional(bottom: 16, end: 16, child: fab),
                ],
              );

        if (widget.showAppBar) {
          return Scaffold(
            backgroundColor: colorScheme.surfaceContainerLowest,
            appBar: AppBar(
              backgroundColor: colorScheme.surfaceContainer,
              elevation: 0,
              shape: Border(
                bottom: BorderSide(color: colorScheme.outlineVariant, width: 1),
              ),
              title: Text(
                _l10n.mktBranchAttendanceTitle,
                style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
              ),
              centerTitle: false,
              actions: [
                if (_favoriteBranches.length > 1)
                  IconButton(
                    icon: Icon(
                      _collapsedBranches.length >= _favoriteBranches.length
                          ? Icons.unfold_more_rounded
                          : Icons.unfold_less_rounded,
                    ),
                    tooltip:
                        _collapsedBranches.length >= _favoriteBranches.length
                        ? _l10n.mktExpandAll
                        : _l10n.mktCollapseAll,
                    onPressed: () {
                      if (_collapsedBranches.length >=
                          _favoriteBranches.length) {
                        _expandAll();
                      } else {
                        _collapseAll(_favoriteBranches);
                      }
                    },
                  ),
                IconButton(
                  icon: const Icon(Icons.calendar_month_rounded),
                  tooltip: _l10n.mktChangeDate,
                  onPressed: _selectDate,
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: _l10n.mktRefresh,
                  onPressed: () => _loadAllBranches(
                    context,
                    _favoriteBranches,
                    forceRefresh: true,
                  ),
                ),
              ],
            ),
            body: content,
            floatingActionButton: fab,
          );
        }

        return ShellFab(
          fab: shellHosted && !_isDesktop ? fab : null,
          child: content,
        );
      },
    );
  }

  // ─── FAB: إضافة فرع ─────────────────────────────────────────────────────
  // TAS-403: hidden while the keyboard is open, so it never sits on the row
  // actions («فحص»، اتصال، الضغطة الطويلة على الحالة). The 100dp gap at the
  // end of the list keeps the last row clear of it once the keyboard closes.
  // TAS-820: built with this State's context (below the screen's
  // BlocProvider), never a context of where it is drawn: on the shell it
  // sits outside the BlocProvider, so context.read<MarketingBloc>() there
  // would throw ProviderNotFound.
  Widget _addBranchFab() {
    final keyboardOpen = _keyboardOpen;
    return IgnorePointer(
      ignoring: keyboardOpen,
      child: AnimatedScale(
        key: const Key('branch_home_add_fab_scale'),
        scale: keyboardOpen ? 0 : 1,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : (keyboardOpen
                  ? AppMotionDurations.short3
                  : AppMotionDurations.short4),
        curve: keyboardOpen
            ? AppMotionCurves.emphasizedAccelerate
            : AppMotionCurves.emphasizedDecelerate,
        child: FloatingActionButton.extended(
          key: const Key('branch_home_add_fab'),
          heroTag: null,
          onPressed: () => _showBranchPicker(context),
          icon: const Icon(Icons.add_location_alt_rounded),
          label: Text(_l10n.marketingAddBranch),
          elevation: 3,
        ),
      ),
    );
  }

  // ─── Empty State ─────────────────────────────────────────────────────────
  Widget _buildEmptyState(BuildContext context, ColorScheme colorScheme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.store_mall_directory_rounded,
              size: 56,
              color: colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            _l10n.mktNoBranchesYet,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _l10n.mktAddBranchesHint,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _showBranchPicker(context),
            icon: const Icon(Icons.add_location_alt_rounded),
            label: Text(_l10n.marketingAddBranch),
          ),
        ],
      ),
    );
  }

  // ─── Loading Skeletons ────────────────────────────────────────────────────
  Widget _buildLoadingSkeletons(ColorScheme colorScheme) {
    final list = ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _favoriteBranches.length,
      itemBuilder: (_, index) => _BranchSectionSkeleton(
        branchName: _favoriteBranches[index],
        colorScheme: colorScheme,
      ),
    );
    if (!_isDesktop) return list;
    return PaneLayout(
      first: list,
      placeholder: const SizedBox.shrink(),
      resizable: false,
    );
  }

  // ─── Error ──────────────────────────────────────────────────────────────
  Widget _buildError(
    BuildContext context,
    String message,
    ColorScheme colorScheme,
  ) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline_rounded, size: 56, color: colorScheme.error),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: () => _loadAllBranches(context, _favoriteBranches),
            child: Text(_l10n.retry),
          ),
        ],
      ),
    );
  }

  // ─── Pieces shared by the phone and the desktop layout (TAS-1161) ────────
  Widget _dateButton() => FilledButton.tonalIcon(
    key: const Key('branch_home_date'),
    onPressed: _selectDate,
    icon: const Icon(Icons.calendar_month_rounded),
    label: Text(
      fullDayDate(
        _selectedDate,
        Localizations.localeOf(context).languageCode,
        withYear: false,
      ),
    ),
  );

  Widget _delegateSearchBar() => SearchBar(
    key: const Key('branch_home_search'),
    controller: _searchController,
    hintText: _l10n.mktSearchDelegateOrCompany,
    leading: const Icon(Icons.search_rounded),
    elevation: const WidgetStatePropertyAll(0),
    trailing: [
      if (_searchQuery.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.close_rounded),
          tooltip: _l10n.mktClearSearch,
          onPressed: () {
            // TAS-403: drop the focus too, or the keyboard comes
            // back when the next dialog or sheet closes.
            FocusManager.instance.primaryFocus?.unfocus();
            _searchController.clear();
            setState(() => _searchQuery = '');
          },
        ),
    ],
    // TAS-403: a tap anywhere else (a row button that opens a
    // dialog, a long press) ends the search focus first.
    onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    onChanged: (val) => setState(() => _searchQuery = val.trim()),
  );

  /// Counts of one branch and its rows after the search and the filter.
  ({
    int totalCount,
    int presentCount,
    int checkedOutCount,
    int verifiedCount,
    int missingCount,
    int remainingCount,
    String currentFilter,
    List<Map<String, dynamic>> displayRecords,
  })
  _branchView(String branchName, List<Map<String, dynamic>> records) {
    final query = _searchQuery.toLowerCase();
    final totalCount = records.length;
    final presentCount = records.where((r) => r['checkOutTime'] == null).length;
    final checkedOutCount = totalCount - presentCount;

    // Floor Verification Stats
    final verifiedCount = records
        .where((r) => _floorVerifications[r['delegateId']]?.isVerified == true)
        .length;
    final missingCount = records
        .where((r) => _floorVerifications[r['delegateId']]?.isMissing == true)
        .length;
    final remainingCount = totalCount - verifiedCount - missingCount;

    // Filter by branch floor status
    final currentFilter = _branchFilter[branchName] ?? 'all';
    final searchFilteredRecords = query.isEmpty
        ? records
        : records.where((r) {
            final name = (r['fullName'] as String? ?? '').toLowerCase();
            final company = (r['companyName'] as String? ?? '').toLowerCase();
            final phone = (r['phoneNumber'] as String? ?? '').toLowerCase();
            return name.contains(query) ||
                company.contains(query) ||
                phone.contains(query);
          }).toList();

    final displayRecords = searchFilteredRecords.where((r) {
      final dId = r['delegateId'] as String? ?? '';
      final vItem = _floorVerifications[dId];
      if (currentFilter == 'not_checked_out') {
        return r['checkOutTime'] == null;
      } else if (currentFilter == 'checked_out') {
        return r['checkOutTime'] != null;
      } else if (currentFilter == 'remaining') {
        return vItem == null || (!vItem.isVerified && !vItem.isMissing);
      } else if (currentFilter == 'verified') {
        return vItem?.isVerified == true;
      } else if (currentFilter == 'missing') {
        return vItem?.isMissing == true;
      }
      return true;
    }).toList();

    return (
      totalCount: totalCount,
      presentCount: presentCount,
      checkedOutCount: checkedOutCount,
      verifiedCount: verifiedCount,
      missingCount: missingCount,
      remainingCount: remainingCount,
      currentFilter: currentFilter,
      displayRecords: displayRecords,
    );
  }

  Widget _branchMenu(
    String branchName,
    List<Map<String, dynamic>> records,
    String currentFilter,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.table_chart_rounded),
          onPressed: () => _showExportExcelModal(
            context,
            preselectedBranch: branchName,
            branchRecords: {branchName: records},
            initialOnlyNotCheckedOut: currentFilter == 'not_checked_out',
          ),
          child: Text(_l10n.mktExportBranchSheet),
        ),
        MenuItemButton(
          leadingIcon: Icon(
            Icons.delete_outline_rounded,
            color: colorScheme.error,
          ),
          style: MenuItemButton.styleFrom(foregroundColor: colorScheme.error),
          onPressed: () => _confirmRemoveBranch(context, branchName),
          child: Text(_l10n.mktRemoveBranchFromList),
        ),
      ],
      builder: (context, controller, _) => IconButton(
        key: ValueKey('branch_menu_$branchName'),
        icon: const Icon(Icons.more_vert_rounded),
        tooltip: _l10n.mktBranchOptions,
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }

  List<Widget> _floorFilterChips(
    String branchName, {
    required int totalCount,
    required int presentCount,
    required int checkedOutCount,
    required int verifiedCount,
    required int missingCount,
    required int remainingCount,
    required String currentFilter,
  }) => [
    for (final (key, label, count, show) in [
      ('all', _l10n.mktFilterAll, totalCount, true),
      ('not_checked_out', _l10n.mktFilterNotCheckedOut, presentCount, true),
      ('remaining', _l10n.mktFilterRemaining, remainingCount, true),
      ('verified', _l10n.mktFilterChecked, verifiedCount, true),
      (
        'missing',
        _l10n.mktFilterMissing,
        missingCount,
        missingCount > 0 || currentFilter == 'missing',
      ),
      (
        'checked_out',
        _l10n.mktFilterCheckedOut,
        checkedOutCount,
        checkedOutCount > 0 || currentFilter == 'checked_out',
      ),
    ])
      if (show)
        _buildFloorFilterChip(
          key: ValueKey('floor_filter_${branchName}_$key'),
          label: label,
          count: count,
          isSelected: currentFilter == key,
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _branchFilter[branchName] = key);
          },
        ),
  ];

  // ─── Desktop browser: branches beside the open branch (TAS-1161) ─────────
  Widget _buildDesktopBranches(
    AllBranchesAttendanceLoaded state,
    DesktopBranchSelection selection,
  ) {
    return ValueListenableBuilder<String?>(
      valueListenable: selection,
      builder: (context, wanted, _) {
        final branches = state.favoriteBranches;
        if (branches.isEmpty) return const SizedBox.shrink();
        final selected = branches.contains(wanted) ? wanted! : branches.first;
        return PaneLayout(
          resizable: false,
          first: BranchDesktopList(
            selected: selected,
            status: _desktopStatus(state.isEnriching),
            onSelect: (name) => selection.value = name,
            onAdd: () => _showBranchPicker(this.context),
            onRefresh: () {
              _loadAllBranches(
                this.context,
                _favoriteBranches,
                forceRefresh: true,
              );
              _syncFloorVerificationsFromCloud();
            },
            items: [
              for (final name in branches)
                () {
                  final records = state.data[name] ?? const [];
                  final view = _branchView(name, records);
                  return BranchDesktopItem(
                    name: name,
                    summary: view.totalCount == 0
                        ? _l10n.mktNoAttendance
                        : _l10n.mktBranchSummary(
                            view.presentCount,
                            view.checkedOutCount,
                            view.verifiedCount,
                            view.totalCount,
                          ),
                    progress: view.totalCount == 0
                        ? 0
                        : view.verifiedCount / view.totalCount,
                    menu: _branchMenu(name, records, view.currentFilter),
                  );
                }(),
            ],
          ),
          second: _buildDesktopBranch(
            selected,
            state.data[selected] ?? const [],
            isLoading: state.isBranchLoading(selected),
          ),
        );
      },
    );
  }

  Widget? _desktopStatus(bool isEnriching) {
    final sync = _lastSyncTime;
    if (!isEnriching && sync == null) return null;
    final theme = Theme.of(context);
    final time = sync == null ? '' : shortTime(context, sync);
    final text = Text(
      isEnriching ? _l10n.mktLoadingNamesPhotos : time,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    if (isEnriching) return text;
    return Tooltip(
      message: _l10n.mktLastSyncAt(shortTime(context, sync!, seconds: true)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_done_rounded,
            size: 16,
            color: TashilSemanticColors.of(context).success,
          ),
          const SizedBox(width: TashilSpacing.xs),
          Flexible(child: text),
        ],
      ),
    );
  }

  Widget _buildDesktopBranch(
    String branchName,
    List<Map<String, dynamic>> records, {
    required bool isLoading,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final view = _branchView(branchName, records);
    final rows = view.displayRecords;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        // One line per delegate when the columns fit, else the phone row.
        final wide = constraints.maxWidth >= 640 * scale;
        // An open rail in a small window leaves about 240dp for this pane.
        final stacked = constraints.maxWidth < 320 * scale;
        final date = Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _dateButton(),
            if (!DateUtils.isSameDay(_selectedDate, DateTime.now()))
              TextButton(
                onPressed: () => _changeDate(DateTime.now()),
                child: Text(_l10n.today),
              ),
          ],
        );
        final toolbar = constraints.maxWidth >= 480 * scale
            ? Row(
                children: [
                  Expanded(child: _delegateSearchBar()),
                  const SizedBox(width: TashilSpacing.md),
                  date,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _delegateSearchBar(),
                  const SizedBox(height: TashilSpacing.sm),
                  date,
                ],
              );

        final Widget body;
        if (records.isEmpty) {
          body = SingleChildScrollView(
            child: Card.filled(
              margin: EdgeInsets.zero,
              child: isLoading
                  ? _buildBranchLoadingCard(colorScheme)
                  : _buildEmptyBranchPlaceholder('', colorScheme),
            ),
          );
        } else if (rows.isEmpty) {
          body = SingleChildScrollView(
            child: Card.filled(
              margin: EdgeInsets.zero,
              child: _searchQuery.isNotEmpty
                  ? _buildEmptyBranchPlaceholder(_searchQuery, colorScheme)
                  : _buildEmptyFilterPlaceholder(
                      context,
                      branchName,
                      view.currentFilter,
                      view.verifiedCount,
                      view.missingCount,
                      view.totalCount,
                      colorScheme,
                    ),
            ),
          );
        } else {
          const corner = Radius.circular(TashilRadius.medium);
          body = ListView.builder(
            key: ValueKey('branch_desktop_rows_$branchName'),
            padding: const EdgeInsets.only(bottom: TashilSpacing.lg),
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final isLast = i == rows.length - 1;
              return Card.filled(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(
                    top: i == 0 ? corner : Radius.zero,
                    bottom: isLast ? corner : Radius.zero,
                  ),
                ),
                child: Column(
                  children: [
                    _buildDelegateRow(
                      context,
                      rows[i],
                      colorScheme,
                      branchName,
                      wide,
                      stacked,
                    ),
                    if (!isLast)
                      const Divider(
                        height: 1,
                        indent: 72,
                        endIndent: TashilSpacing.lg,
                      ),
                  ],
                ),
              );
            },
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: TashilSpacing.sm),
              child: toolbar,
            ),
            if (records.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: TashilSpacing.md),
                child: Wrap(
                  spacing: TashilSpacing.sm,
                  runSpacing: TashilSpacing.sm,
                  children: _floorFilterChips(
                    branchName,
                    totalCount: view.totalCount,
                    presentCount: view.presentCount,
                    checkedOutCount: view.checkedOutCount,
                    verifiedCount: view.verifiedCount,
                    missingCount: view.missingCount,
                    remainingCount: view.remainingCount,
                    currentFilter: view.currentFilter,
                  ),
                ),
              ),
            Expanded(child: body),
          ],
        );
      },
    );
  }

  // ─── All Branches Sections ───────────────────────────────────────────────
  Widget _buildAllBranches(
    BuildContext context,
    AllBranchesAttendanceLoaded state,
    ColorScheme colorScheme,
  ) {
    final desktopBranch = widget.desktopBranch;
    if (desktopBranch != null) {
      return _buildDesktopBranches(state, desktopBranch);
    }
    return PullToRefresh(
      onRefresh: () async {
        _loadAllBranches(context, _favoriteBranches, forceRefresh: true);
        await _syncFloorVerificationsFromCloud();
      },
      child: CustomScrollView(
        slivers: [
          if (state.isEnriching)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
                child: Row(
                  children: [
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _l10n.mktLoadingNamesPhotos,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // ─── التاريخ وآخر مزامنة (TAS-392) ───────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                TashilSpacing.lg,
                TashilSpacing.md,
                TashilSpacing.lg,
                TashilSpacing.xs,
              ),
              child: Row(
                children: [
                  _dateButton(),
                  if (!DateUtils.isSameDay(_selectedDate, DateTime.now())) ...[
                    const SizedBox(width: TashilSpacing.xs),
                    TextButton(
                      onPressed: () {
                        setState(() => _selectedDate = DateTime.now());
                        _loadAllBranches(
                          context,
                          _favoriteBranches,
                          forceRefresh: true,
                        );
                      },
                      child: Text(_l10n.today),
                    ),
                  ],
                  const Spacer(),
                  if (_lastSyncTime != null)
                    Tooltip(
                      message: _l10n.mktLastSyncAt(
                        shortTime(context, _lastSyncTime!, seconds: true),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.cloud_done_rounded,
                            size: 18,
                            color: TashilSemanticColors.of(context).success,
                          ),
                          const SizedBox(width: TashilSpacing.xs),
                          Text(
                            shortTime(context, _lastSyncTime!),
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),

          // ─── شريط البحث عن مندوب أو شركة ────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                TashilSpacing.lg,
                TashilSpacing.sm,
                TashilSpacing.lg,
                TashilSpacing.xs,
              ),
              child: _delegateSearchBar(),
            ),
          ),

          // ─── شريط التحكم بالفروع (إذا كان هناك أكثر من فرع) ──────────────
          if (state.favoriteBranches.length > 1)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 2, 16, 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.store_mall_directory_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    // TAS-848: the label gives way to the expand button.
                    Expanded(
                      child: Text(
                        _l10n.mktFollowedBranches(
                          state.favoriteBranches.length,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: TashilSpacing.sm),
                    InkWell(
                      borderRadius: BorderRadius.circular(TashilRadius.small),
                      onTap: () {
                        if (_collapsedBranches.length >=
                            state.favoriteBranches.length) {
                          _expandAll();
                        } else {
                          _collapseAll(state.favoriteBranches);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _collapsedBranches.length >=
                                      state.favoriteBranches.length
                                  ? Icons.unfold_more_rounded
                                  : Icons.unfold_less_rounded,
                              size: 16,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _collapsedBranches.length >=
                                      state.favoriteBranches.length
                                  ? _l10n.mktExpandAll
                                  : _l10n.mktCollapseAll,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ─── قسم لكل فرع (header sliver + virtualized rows when expanded) ──
          for (final branchName in state.favoriteBranches)
            ..._buildBranchSlivers(
              context,
              branchName,
              state.data[branchName] ?? [],
              colorScheme,
              isBranchLoading: state.isBranchLoading(branchName),
            ),

          // مسافة أسفل الصفحة
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
    );
  }

  // ─── Branch Section (Header + virtualized Delegate Cards) ─────────────────
  List<Widget> _buildBranchSlivers(
    BuildContext context,
    String branchName,
    List<Map<String, dynamic>> records,
    ColorScheme colorScheme, {
    bool isBranchLoading = false,
  }) {
    final query = _searchQuery.toLowerCase();
    final isExpanded = !_collapsedBranches.contains(branchName);
    final (
      :totalCount,
      :presentCount,
      :checkedOutCount,
      :verifiedCount,
      :missingCount,
      :remainingCount,
      :currentFilter,
      :displayRecords,
    ) = _branchView(
      branchName,
      records,
    );

    final slivers = <Widget>[];

    Widget branchHeader() {
      final theme = Theme.of(context);
      final radius = isExpanded
          ? const BorderRadius.vertical(
              top: Radius.circular(TashilRadius.large),
            )
          : BorderRadius.circular(TashilRadius.large);
      return Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          TashilSpacing.lg,
          TashilSpacing.md,
          TashilSpacing.lg,
          isExpanded ? 0 : TashilSpacing.sm,
        ),
        child: Material(
          key: ValueKey('branch_header_$branchName'),
          color: colorScheme.surfaceContainerHigh,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _toggleBranchExpansion(branchName),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                TashilSpacing.lg,
                TashilSpacing.md,
                TashilSpacing.xs,
                TashilSpacing.md,
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      borderRadius: BorderRadius.circular(TashilRadius.medium),
                    ),
                    child: Icon(
                      Icons.storefront_rounded,
                      color: colorScheme.onPrimary,
                    ),
                  ),
                  const SizedBox(width: TashilSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          branchName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          totalCount == 0
                              ? _l10n.mktNoAttendance
                              : _l10n.mktBranchSummary(
                                  presentCount,
                                  checkedOutCount,
                                  verifiedCount,
                                  totalCount,
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _branchMenu(branchName, records, currentFilter),
                  AnimatedRotation(
                    turns: isExpanded ? 0.5 : 0.0,
                    duration: AppMotionDurations.short4,
                    curve: AppMotionCurves.emphasized,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: TashilSpacing.sm),
                ],
              ),
            ),
          ),
        ),
      );
    }

    slivers.add(SliverToBoxAdapter(child: branchHeader()));

    if (!isExpanded) {
      return slivers;
    }

    if (isBranchLoading && records.isEmpty) {
      slivers.add(
        SliverToBoxAdapter(child: _buildBranchLoadingCard(colorScheme)),
      );
      return slivers;
    }
    if (records.isEmpty) {
      slivers.add(
        SliverToBoxAdapter(
          child: _buildEmptyBranchPlaceholder(query, colorScheme),
        ),
      );
      return slivers;
    }

    // Filter/progress chrome (not virtualized — small).
    slivers.add(
      SliverToBoxAdapter(
        child: _buildDelegatesContainer(
          context,
          branchName,
          records,
          displayRecords,
          colorScheme,
          verifiedCount: verifiedCount,
          missingCount: missingCount,
          remainingCount: remainingCount,
          presentCount: presentCount,
          checkedOutCount: checkedOutCount,
          currentFilter: currentFilter,
          rowsOnly: false,
          chromeOnly: true,
        ),
      ),
    );

    if (displayRecords.isEmpty) {
      slivers.add(
        SliverToBoxAdapter(
          child: Container(
            margin: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              border: Border(
                left: BorderSide(color: colorScheme.outlineVariant),
                right: BorderSide(color: colorScheme.outlineVariant),
                bottom: BorderSide(color: colorScheme.outlineVariant),
              ),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(16),
              ),
            ),
            child: _buildEmptyFilterPlaceholder(
              context,
              branchName,
              currentFilter,
              verifiedCount,
              missingCount,
              totalCount,
              colorScheme,
            ),
          ),
        ),
      );
      return slivers;
    }

    slivers.add(
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final record = displayRecords[index];
            final isLast = index == displayRecords.length - 1;
            final delegateId = record['delegateId'] as String? ?? '$index';
            return KeyedSubtree(
              key: ValueKey('delegate_${branchName}_$delegateId'),
              child: Container(
                margin: EdgeInsetsDirectional.fromSTEB(
                  16,
                  0,
                  16,
                  isLast ? 8 : 0,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  border: Border(
                    left: BorderSide(color: colorScheme.outlineVariant),
                    right: BorderSide(color: colorScheme.outlineVariant),
                    bottom: isLast
                        ? BorderSide(color: colorScheme.outlineVariant)
                        : BorderSide.none,
                  ),
                  borderRadius: isLast
                      ? const BorderRadius.vertical(bottom: Radius.circular(16))
                      : BorderRadius.zero,
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildDelegateRow(context, record, colorScheme, branchName),
                    if (!isLast)
                      Divider(
                        height: 1,
                        color: colorScheme.outlineVariant,
                        indent: 68,
                      ),
                  ],
                ),
              ),
            );
          },
          childCount: displayRecords.length,
          addAutomaticKeepAlives: false,
          addRepaintBoundaries: true,
        ),
      ),
    );
    return slivers;
  }

  Widget _buildBranchLoadingCard(ColorScheme colorScheme) {
    return Container(
      // On desktop the card around it draws the surface (TAS-1161).
      margin: _isDesktop
          ? EdgeInsets.zero
          : const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: _isDesktop
          ? null
          : BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(4),
                bottom: Radius.circular(16),
              ),
            ),
      child: Center(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              _l10n.mktLoadingBranchData,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyBranchPlaceholder(String query, ColorScheme colorScheme) {
    return Container(
      // On desktop the card around it draws the surface (TAS-1161).
      margin: _isDesktop
          ? EdgeInsets.zero
          : const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: _isDesktop
          ? null
          : BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(4),
                bottom: Radius.circular(16),
              ),
            ),
      child: Column(
        children: [
          Icon(
            query.isNotEmpty
                ? Icons.search_off_rounded
                : Icons.people_outline_rounded,
            color: colorScheme.outlineVariant,
            size: 36,
          ),
          const SizedBox(height: 8),
          Text(
            query.isNotEmpty
                ? _l10n.mktNoDelegateMatchesSearch
                : _l10n.mktNoAttendanceToday,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDelegatesContainer(
    BuildContext context,
    String branchName,
    List<Map<String, dynamic>> allRecords,
    List<Map<String, dynamic>> displayRecords,
    ColorScheme colorScheme, {
    required int verifiedCount,
    required int missingCount,
    required int remainingCount,
    required int presentCount,
    required int checkedOutCount,
    required String currentFilter,
    bool chromeOnly = false,
    bool rowsOnly = false,
  }) {
    final totalCount = allRecords.length;
    final verifiedPercent = totalCount > 0 ? (verifiedCount / totalCount) : 0.0;

    return Container(
      margin: EdgeInsetsDirectional.fromSTEB(16, 0, 16, chromeOnly ? 0 : 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.vertical(
          top: const Radius.circular(4),
          bottom: Radius.circular(chromeOnly ? 0 : 16),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ─── المرور على المناديب والفلاتر (TAS-392) ───
          if (totalCount > 0)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                TashilSpacing.lg,
                TashilSpacing.md,
                TashilSpacing.lg,
                TashilSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      // TAS-848: the title gives way, the counter keeps
                      // its width.
                      Expanded(
                        child: Text(
                          _l10n.mktFloorRounds,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: TashilSpacing.sm),
                      Text(
                        _l10n.mktCheckedOfTotal(
                          verifiedCount,
                          totalCount,
                          Bidi.ltr('${(verifiedPercent * 100).toInt()}%'),
                        ),
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: verifiedCount == totalCount
                              ? TashilSemanticColors.of(context).success
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: TashilSpacing.sm),
                  LinearProgressIndicator(
                    value: verifiedPercent,
                    color: verifiedCount == totalCount
                        ? TashilSemanticColors.of(context).success
                        : null,
                  ),
                  const SizedBox(height: TashilSpacing.sm),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final chip in _floorFilterChips(
                          branchName,
                          totalCount: totalCount,
                          presentCount: presentCount,
                          checkedOutCount: checkedOutCount,
                          verifiedCount: verifiedCount,
                          missingCount: missingCount,
                          remainingCount: remainingCount,
                          currentFilter: currentFilter,
                        ))
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              end: TashilSpacing.sm,
                            ),
                            child: chip,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          // Rows are virtualized via SliverList in _buildBranchSlivers when
          // chromeOnly is true (default for the >=5 favorites collapse path).
          if (!chromeOnly) ...[
            if (displayRecords.isEmpty)
              _buildEmptyFilterPlaceholder(
                context,
                branchName,
                currentFilter,
                verifiedCount,
                missingCount,
                totalCount,
                colorScheme,
              )
            else
              ...displayRecords.asMap().entries.map((entry) {
                final isLast = entry.key == displayRecords.length - 1;
                return Column(
                  children: [
                    _buildDelegateRow(
                      context,
                      entry.value,
                      colorScheme,
                      branchName,
                    ),
                    if (!isLast)
                      Divider(
                        height: 1,
                        color: colorScheme.outlineVariant,
                        indent: 68,
                      ),
                  ],
                );
              }),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyFilterPlaceholder(
    BuildContext context,
    String branchName,
    String filter,
    int verifiedCount,
    int missingCount,
    int totalCount,
    ColorScheme colorScheme,
  ) {
    if (filter == 'remaining' && totalCount > 0) {
      final semantic = TashilSemanticColors.of(context);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: semantic.successContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.task_alt_rounded,
                size: 38,
                color: semantic.onSuccessContainer,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _l10n.mktAllChecked,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: semantic.success,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${_l10n.mktCheckedDelegates(verifiedCount)}${missingCount > 0 ? _l10n.mktMissingSuffix(missingCount) : ''}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              onPressed: () {
                HapticFeedback.lightImpact();
                setState(() {
                  _branchFilter[branchName] = 'all';
                });
              },
              icon: const Icon(Icons.people_outline_rounded, size: 18),
              label: Text(_l10n.mktShowAllDelegates),
            ),
          ],
        ),
      );
    }

    String msg = _l10n.mktEmptyNoMatch;
    IconData icon = Icons.info_outline_rounded;
    if (filter == 'not_checked_out') {
      msg = _l10n.mktEmptyAllCheckedOut;
      icon = Icons.check_circle_outline_rounded;
    } else if (filter == 'checked_out') {
      msg = _l10n.mktEmptyNoneCheckedOut;
      icon = Icons.access_time_rounded;
    } else if (filter == 'verified') {
      msg = _l10n.mktEmptyNoneChecked;
      icon = Icons.check_circle_outline_rounded;
    } else if (filter == 'missing') {
      msg = _l10n.mktEmptyNoneMissing;
      icon = Icons.check_circle_outline_rounded;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Column(
        children: [
          Icon(icon, size: 36, color: colorScheme.outlineVariant),
          const SizedBox(height: 8),
          Text(
            msg,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              setState(() {
                _branchFilter[branchName] = 'all';
              });
            },
            child: Text(_l10n.mktShowAll),
          ),
        ],
      ),
    );
  }

  Widget _buildFloorFilterChip({
    required Key key,
    required String label,
    required int count,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return FilterChip(
      key: key,
      label: Text('$label ${Bidi.ltr('$count')}'),
      selected: isSelected,
      onSelected: (_) => onTap(),
    );
  }

  // ─── Delegate Row ─────────────────────────────────────────────────────────
  Widget _buildDelegateRow(
    BuildContext context,
    Map<String, dynamic> record,
    ColorScheme colorScheme, [
    String? branchName,
    bool wide = false,
    bool stacked = false,
  ]) {
    final theme = Theme.of(context);
    final semantic = TashilSemanticColors.of(context);
    final String rawName = (record['fullName'] as String?)?.trim() ?? '';
    final bool incomplete = record['profileIncomplete'] == true;
    final String fullName = rawName.isNotEmpty
        ? rawName
        : (incomplete ? '…' : _l10n.mktDelegateFallback);
    final String companyName = record['companyName'] as String? ?? '';
    final String? imageUrl =
        record['personalPhotoURL'] as String? ?? record['imageUrl'] as String?;
    final checkIn = record['checkInTime'] as Timestamp?;
    final checkOut = record['checkOutTime'] as Timestamp?;
    final bool hasCheckOut = checkOut != null;

    final checkInStr = checkIn != null
        ? shortTime(context, checkIn.toDate())
        : '--:--';
    final checkOutStr = checkOut != null
        ? shortTime(context, checkOut.toDate())
        : '--:--';

    final hasPhoto = imageUrl != null && imageUrl.isNotEmpty;

    final delegateId = record['delegateId'] as String? ?? '';
    final vItem = _floorVerifications[delegateId];
    final isVerified = vItem?.isVerified == true;
    final isMissing = vItem?.isMissing == true;

    Widget time(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: TashilSpacing.xs),
        Text(
          text,
          style: theme.textTheme.labelMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );

    final avatar = GestureDetector(
      onTap: hasPhoto
          ? () => _showImagePreview(context, imageUrl, fullName, companyName)
          : null,
      child: AppAvatar(
        imageUrl: hasPhoto ? imageUrl : null,
        fallbackText: fullName,
        radius: 22,
        backgroundColor: hasCheckOut
            ? colorScheme.surfaceContainerHighest
            : colorScheme.primaryContainer,
        foregroundColor: hasCheckOut
            ? colorScheme.onSurfaceVariant
            : colorScheme.onPrimaryContainer,
      ),
    );
    final name = Text(
      fullName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    );
    // Status: a compact label, never a tinted row.
    final status = Text(
      hasCheckOut ? _l10n.mktFilterCheckedOut : _l10n.mktPresent,
      style: theme.textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: hasCheckOut ? colorScheme.onSurfaceVariant : colorScheme.primary,
      ),
    );
    final company = Text(
      companyName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: colorScheme.onSurfaceVariant,
      ),
    );
    Widget checkedAt(FloorVerificationItem vItem) => Text(
      isVerified
          ? _l10n.mktCheckedAt(shortTime(context, vItem.timestamp))
          : _l10n.mktMissingAt(shortTime(context, vItem.timestamp)),
      style: theme.textTheme.labelMedium?.copyWith(
        color: isVerified
            ? semantic.success
            : (isMissing ? colorScheme.error : colorScheme.onSurfaceVariant),
      ),
    );
    final checkButton = _buildFloorVerificationButton(
      context,
      record,
      vItem,
      colorScheme,
      branchName,
    );

    if (wide) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      Widget column(double width, Widget child) => SizedBox(
        width: width * scale,
        child: Align(alignment: AlignmentDirectional.centerStart, child: child),
      );
      return InkWell(
        onTap: () => _openAttendanceHistory(context, record),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: TashilSpacing.lg,
            vertical: TashilSpacing.md,
          ),
          child: Row(
            children: [
              avatar,
              const SizedBox(width: TashilSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    name,
                    if (companyName.isNotEmpty) company,
                    if (vItem != null) checkedAt(vItem),
                  ],
                ),
              ),
              column(88, time(Icons.login_rounded, checkInStr)),
              column(88, time(Icons.logout_rounded, checkOutStr)),
              column(72, status),
              SizedBox(
                width: 132 * scale,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: checkButton,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return InkWell(
      onTap: () => _openAttendanceHistory(context, record),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          TashilSpacing.lg,
          TashilSpacing.md,
          TashilSpacing.md,
          TashilSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            avatar,
            const SizedBox(width: TashilSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: name),
                      const SizedBox(width: TashilSpacing.sm),
                      status,
                    ],
                  ),
                  if (companyName.isNotEmpty) company,
                  const SizedBox(height: TashilSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: TashilSpacing.md,
                          runSpacing: TashilSpacing.xs,
                          children: [
                            time(Icons.login_rounded, checkInStr),
                            time(Icons.logout_rounded, checkOutStr),
                            if (vItem != null) checkedAt(vItem),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (stacked) checkButton,
                ],
              ),
            ),
            if (!stacked) ...[
              const SizedBox(width: TashilSpacing.sm),
              checkButton,
            ],
          ],
        ),
      ),
    );
  }

  /// Floor check toggle: a FilterChip (tap = present, long press = options).
  Widget _buildFloorVerificationButton(
    BuildContext context,
    Map<String, dynamic> record,
    FloorVerificationItem? vItem,
    ColorScheme colorScheme, [
    String? branchName,
  ]) {
    final isVerified = vItem?.isVerified == true;
    final isMissing = vItem?.isMissing == true;
    final label = isVerified
        ? _l10n.mktCheckDone
        : (isMissing ? _l10n.mktFilterMissing : _l10n.mktCheck);

    return Tooltip(
      message: isVerified ? _l10n.mktTapToUndo : _l10n.mktTapToConfirm,
      child: GestureDetector(
        onLongPress: () =>
            _showFloorVerificationDialog(context, record, branchName),
        child: FilterChip(
          key: ValueKey('floor_check_${record['delegateId']}'),
          avatar: isMissing
              ? Icon(Icons.cancel_rounded, color: colorScheme.error)
              : null,
          label: Text(label),
          selected: isVerified,
          onSelected: (_) => _toggleFloorVerification(record, branchName),
        ),
      ),
    );
  }

  // ─── Open Attendance History ───────────────────────────────────────────────
  void _openAttendanceHistory(
    BuildContext context,
    Map<String, dynamic> record,
  ) {
    final delegateData = record['delegateData'] as Map<String, dynamic>?;
    final delegateId = record['delegateId'] as String? ?? '';
    if (delegateId.isEmpty) {
      showTashilSnackBar(context, _l10n.mktNoDelegateData);
      return;
    }
    try {
      final safeData = Map<String, dynamic>.from(delegateData ?? {});
      safeData.putIfAbsent('uid', () => delegateId);
      safeData.putIfAbsent('fullName', () => record['fullName'] ?? 'مندوب');
      safeData.putIfAbsent('phoneNumber', () => record['phoneNumber'] ?? '');
      safeData.putIfAbsent('companyName', () => record['companyName'] ?? '');
      safeData.putIfAbsent('companyUID', () => record['companyUID'] ?? '');
      final effectiveOrg = widget.marketingUser.organizationUID.isNotEmpty
          ? widget.marketingUser.organizationUID
          : (record['organizationId'] as String? ?? 'PiioBFgxaHAeuRdjlDgj');
      safeData['organizationUID'] = effectiveOrg;
      safeData.putIfAbsent('status', () => 'Active');
      safeData.putIfAbsent('role', () => 'delegate');

      final delegate = DelegateModel.fromJson(safeData, delegateId);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AttendanceScreen(delegate: delegate, viewOnly: true),
        ),
      );
    } catch (_) {
      showTashilSnackBar(context, _l10n.mktCannotOpenAttendance);
    }
  }

  // ─── Image Preview (تكبير الصورة) ──────────────────────────────────────────
  void _showImagePreview(
    BuildContext context,
    String imageUrl,
    String name,
    String company,
  ) {
    // TAS-958: a photo viewer is dark in both themes, like TAS-810's
    // CapturedPhotoFullScreenViewer: the dark theme's roles over the photo,
    // not black / white constants.
    showDialog(
      context: context,
      barrierColor: BranchPhotoPreviewDialog.darkThemeFor(
        Theme.of(context),
      ).colorScheme.scrim.withValues(alpha: 0.87),
      builder: (ctx) => BranchPhotoPreviewDialog(
        name: name,
        company: company,
        imageUrl: imageUrl,
      ),
    );
  }

  // ─── Branch Picker ─────────────────────────────────────────────────────────
  void _showBranchPicker(BuildContext context) {
    final bloc = context.read<MarketingBloc>();
    BranchPickerBottomSheet picker({bool inDialog = false}) =>
        BranchPickerBottomSheet(
          userId: widget.marketingUser.uid,
          organizationId: widget.marketingUser.organizationUID,
          userRole: widget.marketingUser.role,
          currentFavorites: _favoriteBranches,
          inDialog: inDialog,
          onBranchSelected: (branchName) {
            setState(() {
              _collapsedBranches.remove(branchName);
            });
            widget.desktopBranch?.value = branchName;
            bloc.add(
              AddFavoriteBranch(
                userId: widget.marketingUser.uid,
                branchName: branchName,
              ),
            );
          },
        );

    if (_isDesktop) {
      showTashilDialog<void>(
        context: context,
        builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 480,
            height: 640,
            child: picker(inDialog: true),
          ),
        ),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => picker(),
    );
  }

  // ─── Remove Branch ─────────────────────────────────────────────────────────
  // TAS-1038: an M3 confirm dialog (C-27) on every width. The old hand-built
  // sheet painted the confirm label and icon in `error` on an `error` fill,
  // so the button looked empty. The action only takes the branch off the
  // person's followed list, so it is named «إزالة», not «حذف».
  Future<void> _confirmRemoveBranch(
    BuildContext context,
    String branchName,
  ) async {
    final bloc = context.read<MarketingBloc>();
    final colorScheme = Theme.of(context).colorScheme;
    final ok = await showTashilDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        icon: Icon(Icons.playlist_remove_rounded, color: colorScheme.error),
        title: Text(_l10n.mktRemoveBranchTitle),
        content: Text(_l10n.mktRemoveBranchConfirm(branchName)),
        actions: [
          TextButton(
            key: const ValueKey('branchHome.cancelRemoveBranch'),
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text(_l10n.cancel),
          ),
          TextButton(
            key: const ValueKey('branchHome.confirmRemoveBranch'),
            style: TextButton.styleFrom(foregroundColor: colorScheme.error),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(_l10n.mktRemoveBranchAction),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _collapsedBranches.remove(branchName));
    bloc.add(
      RemoveFavoriteBranch(
        userId: widget.marketingUser.uid,
        branchName: branchName,
      ),
    );
  }

  // ─── Export Attendance to Excel Modal ──────────────────────────────────────
  Future<void> _showExportExcelModal(
    BuildContext context, {
    String? preselectedBranch,
    Map<String, List<Map<String, dynamic>>>? branchRecords,
    bool initialOnlyNotCheckedOut = false,
  }) async {
    final colorScheme = Theme.of(context).colorScheme;
    final isDesktop = MediaQuery.sizeOf(context).width > 768;

    // CSV/search must use enriched data — wait briefly if first-paint still enriching.
    if (_lastLoadedState?.isEnriching == true) {
      final bloc = context.read<MarketingBloc>();
      final completer = Completer<void>();
      late final StreamSubscription sub;
      sub = bloc.stream.listen((s) {
        if (s is AllBranchesAttendanceLoaded && !s.isEnriching) {
          _lastLoadedState = s;
          if (!completer.isCompleted) completer.complete();
          sub.cancel();
        }
      });
      try {
        await completer.future.timeout(const Duration(seconds: 8));
      } catch (_) {
        await sub.cancel();
      }
      if (!context.mounted) return;
    }

    final targetBranchRecords = branchRecords ?? (_lastLoadedState?.data ?? {});
    final branches = preselectedBranch != null
        ? [preselectedBranch]
        : (targetBranchRecords.isNotEmpty
              ? targetBranchRecords.keys.toList()
              : _favoriteBranches);

    if (branches.isEmpty) {
      showTashilSnackBar(context, _l10n.mktNoBranchesToExport);
      return;
    }

    if (isDesktop) {
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) => Dialog(
          backgroundColor: colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TashilRadius.extraLarge),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: _ExportExcelBottomSheet(
              selectedDate: _selectedDate,
              branches: branches,
              branchRecords: targetBranchRecords,
              preselectedBranch: preselectedBranch,
              initialOnlyNotCheckedOut: initialOnlyNotCheckedOut,
              floorVerifications: _floorVerifications,
              isDesktop: true,
            ),
          ),
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetCtx) => _ExportExcelBottomSheet(
          selectedDate: _selectedDate,
          branches: branches,
          branchRecords: targetBranchRecords,
          preselectedBranch: preselectedBranch,
          initialOnlyNotCheckedOut: initialOnlyNotCheckedOut,
          floorVerifications: _floorVerifications,
          isDesktop: false,
        ),
      );
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Skeleton loading card
// ─────────────────────────────────────────────────────────────────────────────
class _BranchSectionSkeleton extends StatelessWidget {
  final String branchName;
  final ColorScheme colorScheme;
  const _BranchSectionSkeleton({
    required this.branchName,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header skeleton
        Container(
          margin: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 0),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.location_on_rounded,
                color: colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 10),
              // TAS-848: a long branch name ends with an ellipsis instead of
              // pushing the spinner off the header.
              Expanded(
                child: Text(
                  branchName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: TashilSpacing.sm),
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
        // Body skeleton
        Container(
          margin: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
          height: 80,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLow,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(16),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Branch Picker Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────
class BranchPickerBottomSheet extends StatefulWidget {
  final String userId;
  final String organizationId;
  final UserRole? userRole;
  final List<String> currentFavorites;
  final void Function(String branchName) onBranchSelected;

  /// In a dialog on a desktop browser (TAS-1161): the full height and a
  /// close button instead of a draggable sheet.
  final bool inDialog;

  const BranchPickerBottomSheet({
    super.key,
    required this.userId,
    required this.organizationId,
    this.userRole,
    required this.currentFavorites,
    required this.onBranchSelected,
    this.inDialog = false,
  });

  @override
  State<BranchPickerBottomSheet> createState() =>
      _BranchPickerBottomSheetState();
}

class _BranchPickerBottomSheetState extends State<BranchPickerBottomSheet> {
  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _allBranches = [];
  List<Map<String, dynamic>> _filtered = [];
  List<Map<String, String>> _organizations = [];
  String? _selectedOrgUID;
  bool _loading = true;

  /// TAS-916: set when the Firestore web client died; the reload message is
  /// resolved in `build` like [_loadFailed].
  bool _clientDead = false;

  /// Set when loading failed with a generic error. The text is resolved in
  /// `build`, because `_loadData` may throw synchronously from `initState`,
  /// where `AppLocalizations.of` must not be read.
  bool _loadFailed = false;

  bool get isSuperAdminOrTechSupport {
    final r = widget.userRole;
    if (r == null) return false;
    return r == UserRole.superAdmin ||
        r == UserRole.technicalSupport ||
        r.name.toLowerCase().contains('super') ||
        r.name.toLowerCase().contains('technical');
  }

  /// TAS-270: regular users are locked to their own organization (legacy
  /// fallback to Fathalla Market only when the user has none).
  String get _lockedOrgUID {
    final org = widget.organizationId.trim();
    return (org.isEmpty || org == 'all') ? 'PiioBFgxaHAeuRdjlDgj' : org;
  }

  /// Display name of the locked organization in the app language (TAS-881).
  String get _lockedOrgName {
    final found = _organizations.firstWhere(
      (o) => o['uid'] == _lockedOrgUID,
      orElse: () => {'name': _fallbackOrgName(_lockedOrgUID)},
    );
    final name = localizeChainName(found['name'] ?? '', _l10n);
    return name.isNotEmpty ? name : _l10n.marketingLockedChainFallback;
  }

  static String _fallbackOrgName(String orgUID) =>
      orgUID == 'PiioBFgxaHAeuRdjlDgj' ? 'fathalla market' : '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final firestore = di.sl<FirebaseFirestore>();

      // 1. Fetch organizations (all for Super Admin / Tech Support, only the
      // user's own one otherwise).
      final List<Map<String, String>> orgs = [];
      void addOrg(String docId, Map<String, dynamic> d) {
        final name = (d['name'] ?? d['organizationName'] ?? d['title'] ?? '')
            .toString()
            .trim();
        final uid = (d['uid'] ?? d['organizationUID'] ?? docId)
            .toString()
            .trim();
        if (name.isNotEmpty) {
          orgs.add({'uid': uid.isNotEmpty ? uid : docId, 'name': name});
        }
      }

      try {
        if (isSuperAdminOrTechSupport) {
          final orgSnapshot = await firestore.collection('organizations').get();
          for (final doc in orgSnapshot.docs) {
            addOrg(doc.id, doc.data());
          }
        } else {
          final doc = await firestore
              .collection('organizations')
              .doc(_lockedOrgUID)
              .get();
          addOrg(doc.id, doc.data() ?? const <String, dynamic>{});
        }
      } catch (e, st) {
        debugPrint('BranchPicker: organizations fetch failed: $e\n$st');
      }

      // Ensure Fathalla Market exists and is placed at the top as default
      final hasFathalla = orgs.any(
        (o) =>
            (o['name'] ?? '').toLowerCase().contains('fathalla') ||
            o['uid'] == 'PiioBFgxaHAeuRdjlDgj',
      );
      if (!hasFathalla) {
        orgs.insert(0, {
          'uid': 'PiioBFgxaHAeuRdjlDgj',
          'name': 'fathalla market',
        });
      } else {
        final fIndex = orgs.indexWhere(
          (o) =>
              (o['name'] ?? '').toLowerCase().contains('fathalla') ||
              o['uid'] == 'PiioBFgxaHAeuRdjlDgj',
        );
        if (fIndex > 0) {
          final item = orgs.removeAt(fIndex);
          orgs.insert(0, item);
        }
      }

      _selectedOrgUID = orgs.first['uid'];

      // 2. Fetch all branches
      // Reuse the once-per-session branches list (shared with getBranches)
      // instead of a second full-collection get.
      final branchDocs = await BranchesSessionCache.load(firestore);
      final docs = branchDocs
          .map((d) {
            final data = d.data();
            final name =
                (data['branchName'] as String?) ??
                (data['name'] as String?) ??
                (data['title'] as String?) ??
                '';
            return {
              'id': d.id,
              'branchName': name,
              'organizationUID':
                  (data['organizationUID'] ??
                          data['organizationId'] ??
                          data['orgId'] ??
                          '')
                      .toString()
                      .trim(),
              'organizationName':
                  (data['organizationName'] ??
                          data['orgName'] ??
                          data['organization_name'] ??
                          '')
                      .toString()
                      .trim(),
            };
          })
          .where((b) => (b['branchName'] as String).isNotEmpty)
          .toList();

      docs.sort(
        (a, b) => (a['branchName'] ?? '').compareTo(b['branchName'] ?? ''),
      );

      if (mounted) {
        setState(() {
          _organizations = orgs;
          _allBranches = docs;
          _loading = false;
          _applyFilter();
        });
      }
    } catch (e, st) {
      debugPrint('AddBranchPicker: failed to load branches: $e\n$st');
      // TAS-916: report() is true on web only, where a page reload exists.
      final clientDead = FirestoreClientHealth.report(e);
      if (mounted) {
        setState(() {
          if (clientDead) {
            _clientDead = true;
          } else {
            _loadFailed = true;
          }
          _loading = false;
        });
      }
    }
  }

  bool _matchesOrg(
    Map<String, dynamic> branch,
    String targetOrgUID,
    String targetOrgName,
  ) {
    final bOrgUID = (branch['organizationUID'] ?? '').toString().trim();
    final bOrgName = (branch['organizationName'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    final bName = (branch['branchName'] ?? '').toString().trim().toLowerCase();
    final tOrgName = targetOrgName.trim().toLowerCase();

    // 1. Direct UID match
    if (targetOrgUID.isNotEmpty &&
        bOrgUID.isNotEmpty &&
        bOrgUID == targetOrgUID) {
      return true;
    }

    // 2. Direct Name match
    if (tOrgName.isNotEmpty && bOrgName.isNotEmpty && bOrgName == tOrgName) {
      return true;
    }

    // 3. Name contains or branchName contains org name
    if (tOrgName.isNotEmpty && bName.contains(tOrgName)) {
      return true;
    }

    // 4. If target is Fathalla Market:
    if (tOrgName.contains('fathalla') ||
        targetOrgUID == 'PiioBFgxaHAeuRdjlDgj') {
      if (bOrgUID.isEmpty && bOrgName.isEmpty) {
        final isOtherOrg =
            bName.contains('جملة') ||
            bName.contains('زهران') ||
            bName.contains('كارفور') ||
            bName.contains('بيت الجملة');
        if (!isOtherOrg) return true;
      }
    }

    // 5. If target is Gomla Market:
    if (tOrgName.contains('جملة') ||
        tOrgName.contains('gomla') ||
        targetOrgUID == '5DE6702w6hFwycJfZyqM') {
      if (bName.contains('جملة') ||
          bOrgName.contains('جملة') ||
          bOrgUID == '5DE6702w6hFwycJfZyqM') {
        return true;
      }
    }

    // 6. If target is Zahran Market:
    if (tOrgName.contains('زهران') ||
        tOrgName.contains('zahran') ||
        targetOrgUID == 'bKmvQOGNjYnfkzuGWq55') {
      if (bName.contains('زهران') ||
          bOrgName.contains('زهران') ||
          bOrgUID == 'bKmvQOGNjYnfkzuGWq55') {
        return true;
      }
    }

    // 7. If target is Carrefour:
    if (tOrgName.contains('كارفور') ||
        tOrgName.contains('carrefour') ||
        targetOrgUID == 'TjdANTbys7alTSahTyb7') {
      if (bName.contains('كارفور') ||
          bOrgName.contains('كارفور') ||
          bOrgUID == 'TjdANTbys7alTSahTyb7') {
        return true;
      }
    }

    // 8. If target is Beit El Gomla:
    if (tOrgName.contains('بيت الجملة') ||
        targetOrgUID == 'tLU900K8StXVFcn6AgDn') {
      if (bName.contains('بيت الجملة') ||
          bOrgName.contains('بيت الجملة') ||
          bOrgUID == 'tLU900K8StXVFcn6AgDn') {
        return true;
      }
    }

    return false;
  }

  void _applyFilter() {
    final q = _searchController.text.trim().toLowerCase();

    String targetOrgName = 'fathalla market';
    String targetOrgUID = 'PiioBFgxaHAeuRdjlDgj';

    if (isSuperAdminOrTechSupport) {
      if (_selectedOrgUID != null) {
        targetOrgUID = _selectedOrgUID!;
        final found = _organizations.firstWhere(
          (o) => o['uid'] == _selectedOrgUID,
          orElse: () => {'uid': targetOrgUID, 'name': 'fathalla market'},
        );
        targetOrgName = found['name'] ?? 'fathalla market';
      }
    } else {
      // For all regular users: strictly locked to their own organization.
      targetOrgUID = _lockedOrgUID;
      targetOrgName =
          _organizations.firstWhere(
            (o) => o['uid'] == targetOrgUID,
            orElse: () => {'name': _fallbackOrgName(targetOrgUID)},
          )['name'] ??
          '';
    }

    final orgBranches = _allBranches.where((b) {
      return _matchesOrg(b, targetOrgUID, targetOrgName);
    }).toList();

    _filtered = q.isEmpty
        ? orgBranches
        : orgBranches.where((b) {
            final name = (b['branchName'] as String? ?? '').toLowerCase();
            return name.contains(q);
          }).toList();
  }

  void _onSearch(String query) {
    setState(() {
      _applyFilter();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (widget.inDialog) {
      return Padding(
        padding: const EdgeInsets.only(top: TashilSpacing.lg),
        child: _buildContent(context, colorScheme, null),
      );
    }
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.70,
      maxChildSize: 0.94,
      minChildSize: 0.45,
      builder: (context, scrollController) =>
          _buildContent(context, colorScheme, scrollController),
    );
  }

  Widget _buildContent(
    BuildContext context,
    ColorScheme colorScheme,
    ScrollController? scrollController,
  ) {
    return Column(
      children: [
        // TAS-623: one drag handle, from the theme (showDragHandle).
        // Header Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Icon(Icons.add_location_alt_rounded, color: colorScheme.primary),
              const SizedBox(width: 8),
              // TAS-1166: the title and the chain name share the room, so a
              // narrow window or a long chain name does not overflow.
              Expanded(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _l10n.marketingAddBranch,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (!isSuperAdminOrTechSupport)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(
                            TashilRadius.medium,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.business_rounded,
                              size: 14,
                              color: colorScheme.onPrimaryContainer,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                _lockedOrgName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.onPrimaryContainer,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.inDialog) const CloseButton(),
            ],
          ),
        ),

        // For Super Admin and Technical Support: Dropdown Menu for Organizations
        if (isSuperAdminOrTechSupport && _organizations.isNotEmpty) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<String>(
              key: ValueKey('branch_picker_org_$_selectedOrgUID'),
              initialValue: _selectedOrgUID,
              isExpanded: true,
              dropdownColor: colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(TashilRadius.large),
              decoration: InputDecoration(
                labelText: _l10n.mktChooseChain,
                labelStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w500,
                ),
                prefixIcon: Icon(
                  Icons.corporate_fare_rounded,
                  color: colorScheme.primary,
                  size: 20,
                ),
                filled: true,
                fillColor: colorScheme.surfaceContainerHighest,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(TashilRadius.large),
                  borderSide: BorderSide(color: colorScheme.outlineVariant),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(TashilRadius.large),
                  borderSide: BorderSide(color: colorScheme.outlineVariant),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(TashilRadius.large),
                  borderSide: BorderSide(
                    color: colorScheme.primary,
                    width: 1.5,
                  ),
                ),
              ),
              items: _organizations.map((org) {
                final isSelected = org['uid'] == _selectedOrgUID;
                return DropdownMenuItem<String>(
                  value: org['uid'],
                  child: Row(
                    children: [
                      Icon(
                        Icons.business_rounded,
                        size: 18,
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        localizeChainName(
                          org['name']!,
                          AppLocalizations.of(context),
                        ),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (uid) {
                if (uid != null && uid != _selectedOrgUID) {
                  setState(() {
                    _selectedOrgUID = uid;
                    _applyFilter();
                  });
                }
              },
            ),
          ),
        ],

        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearch,
            decoration: InputDecoration(
              hintText: _l10n.mktSearchBranch,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      tooltip: _l10n.mktClearSearch,
                      onPressed: () {
                        _searchController.clear();
                        _onSearch('');
                      },
                    )
                  : null,
              filled: true,
              fillColor: colorScheme.surfaceContainerHighest,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(TashilRadius.large),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Divider(height: 1),
        Expanded(
          child: _loading
              ? const Center(child: TashilLoadingIndicator())
              : _clientDead || _loadFailed
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 48,
                        color: colorScheme.error,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _clientDead
                            ? _l10n.firestoreReloadMessage
                            : _l10n.mktLoadBranchesFailed,
                      ),
                      // TAS-916: a dead web client fails every retry
                      // until the page reloads, so offer the reload.
                      if (_clientDead)
                        TextButton(
                          onPressed: FirestoreClientHealth.reloadPage,
                          child: Text(_l10n.firestoreReloadButton),
                        )
                      else
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _loading = true;
                              _loadFailed = false;
                            });
                            _loadData();
                          },
                          child: Text(_l10n.retry),
                        ),
                    ],
                  ),
                )
              : _filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.all(24.0),
                    child: Text(
                      _l10n.mktNoBranchesForChain,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  controller: scrollController,
                  itemCount: _filtered.length,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  itemBuilder: (context, index) {
                    final branch = _filtered[index];
                    // The raw name is data (favourites compare and store
                    // it), so its fallback stays the stored Arabic value;
                    // only the shown label follows the app language.
                    final rawName = branch['branchName'] as String?;
                    final name = rawName ?? 'فرع';
                    final shownName = rawName ?? _l10n.mktBranchFallback;
                    final isAlreadyAdded = widget.currentFavorites.contains(
                      name,
                    );

                    return ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isAlreadyAdded
                              ? colorScheme.primaryContainer
                              : colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(
                            TashilRadius.medium,
                          ),
                        ),
                        child: Icon(
                          Icons.store_rounded,
                          color: isAlreadyAdded
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.onSurfaceVariant,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        shownName,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontWeight: isAlreadyAdded
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      trailing: isAlreadyAdded
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _l10n.mktAdded,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: colorScheme.primary),
                                ),
                              ],
                            )
                          : null,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          TashilRadius.medium,
                        ),
                      ),
                      onTap: isAlreadyAdded
                          ? null
                          : () {
                              Navigator.pop(context);
                              widget.onBranchSelected(name);
                            },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Export Attendance to Excel Modal Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────
class _ExportExcelBottomSheet extends StatefulWidget {
  final DateTime selectedDate;
  final List<String> branches;
  final Map<String, List<Map<String, dynamic>>> branchRecords;
  final String? preselectedBranch;
  final bool initialOnlyNotCheckedOut;
  final Map<String, FloorVerificationItem> floorVerifications;
  final bool isDesktop;

  const _ExportExcelBottomSheet({
    required this.selectedDate,
    required this.branches,
    required this.branchRecords,
    this.preselectedBranch,
    this.initialOnlyNotCheckedOut = false,
    required this.floorVerifications,
    required this.isDesktop,
  });

  @override
  State<_ExportExcelBottomSheet> createState() =>
      _ExportExcelBottomSheetState();
}

class _ExportExcelBottomSheetState extends State<_ExportExcelBottomSheet> {
  late String? _selectedBranch;
  late bool _onlyNotCheckedOut;
  bool _isExporting = false;

  // TAS-912: the sheet follows the app language. What _handleExport writes
  // into the CSV (header, file name, share text) stays Arabic (TAS-854).
  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  @override
  void initState() {
    super.initState();
    _selectedBranch = widget.preselectedBranch;
    _onlyNotCheckedOut = widget.initialOnlyNotCheckedOut;
  }

  List<Map<String, dynamic>> _getTargetRecords() {
    final List<Map<String, dynamic>> result = [];
    if (_selectedBranch != null) {
      final list = widget.branchRecords[_selectedBranch] ?? [];
      for (final r in list) {
        final withBranch = Map<String, dynamic>.from(r);
        withBranch['branchName'] ??= _selectedBranch;
        result.add(withBranch);
      }
    } else {
      widget.branchRecords.forEach((bName, list) {
        for (final r in list) {
          final withBranch = Map<String, dynamic>.from(r);
          withBranch['branchName'] ??= bName;
          result.add(withBranch);
        }
      });
    }

    if (_onlyNotCheckedOut) {
      return result.where((r) => r['checkOutTime'] == null).toList();
    }
    return result;
  }

  int _getPresentCount() {
    int count = 0;
    if (_selectedBranch != null) {
      final list = widget.branchRecords[_selectedBranch] ?? [];
      count += list.where((r) => r['checkOutTime'] == null).length;
    } else {
      widget.branchRecords.forEach((_, list) {
        count += list.where((r) => r['checkOutTime'] == null).length;
      });
    }
    return count;
  }

  int _getTotalCount() {
    int count = 0;
    if (_selectedBranch != null) {
      count = (widget.branchRecords[_selectedBranch] ?? []).length;
    } else {
      widget.branchRecords.forEach((_, list) {
        count += list.length;
      });
    }
    return count;
  }

  Future<void> _handleExport() async {
    if (_isExporting) return;
    final records = _getTargetRecords();
    if (records.isEmpty) {
      showTashilSnackBar(context, _l10n.mktExportNoRecords);
      return;
    }

    setState(() => _isExporting = true);

    try {
      final buffer = StringBuffer();
      // UTF-8 BOM for Arabic support in Microsoft Excel
      buffer.write('\uFEFF');

      final dayName = DateFormat('EEEE', 'ar').format(widget.selectedDate);
      final dateStr = DateFormat(
        'yyyy-MM-dd',
        'en',
      ).format(widget.selectedDate);
      final branchTitle = _selectedBranch ?? 'جميع الفروع المتابعة';
      final filterTitle = _onlyNotCheckedOut
          ? 'المناديب الذين لم ينصرفوا فقط'
          : 'كشف الحضور الكامل';

      // Header metadata
      buffer.writeln('كشف متابعة حضور الفروع');
      buffer.writeln('الفرع:,"$branchTitle"');
      buffer.writeln('اليوم:,"$dayName"');
      buffer.writeln('التاريخ:,"$dateStr"');
      buffer.writeln('نوع الكشف:,"$filterTitle"');
      buffer.writeln('إجمالي المناديب:,"${records.length}"');
      buffer.writeln('');

      // Columns requested by user:
      // اسم الشركة, اسم المندوب, اليوم, رقم التليفون + التفاصيل الميدانية
      buffer.writeln(
        'م,اسم الشركة,اسم المندوب,اليوم,التاريخ,رقم التليفون,الفرع,وقت الحضور,وقت الانصراف,حالة الانصراف,التحقق الميداني بالصالة',
      );

      for (var i = 0; i < records.length; i++) {
        final r = records[i];
        final companyName = (r['companyName'] as String? ?? 'غير محدد')
            .replaceAll('"', '""');
        final fullName = (r['fullName'] as String? ?? 'مندوب').replaceAll(
          '"',
          '""',
        );
        final rawPhone = (r['phoneNumber'] as String? ?? '').replaceAll(
          '"',
          '""',
        );
        // Prepend tab so Excel strictly preserves leading zero
        final phone = rawPhone.isNotEmpty ? '\t$rawPhone' : 'غير مسجل';
        final branch = (r['branchName'] as String? ?? branchTitle).replaceAll(
          '"',
          '""',
        );

        final checkIn = r['checkInTime'] as Timestamp?;
        final checkOut = r['checkOutTime'] as Timestamp?;

        final checkInStr = checkIn != null
            ? DateFormat('hh:mm a', 'ar').format(checkIn.toDate())
            : 'لم يسجل';
        final checkOutStr = checkOut != null
            ? DateFormat('hh:mm a', 'ar').format(checkOut.toDate())
            : 'لم يسجل انصراف';
        final statusStr = checkOut != null ? 'منصرف' : 'حاضر (لم ينصرف)';

        final dId = r['delegateId'] as String? ?? '';
        final vItem = widget.floorVerifications[dId];
        final floorStr = vItem?.isVerified == true
            ? 'تم التحقق بالصالة'
            : (vItem?.isMissing == true ? 'غير متواجد' : 'لم يتم المرور');

        buffer.writeln(
          '${i + 1},"$companyName","$fullName","$dayName","$dateStr","$phone","$branch","$checkInStr","$checkOutStr","$statusStr","$floorStr"',
        );
      }

      final safeBranch = branchTitle
          .replaceAll(RegExp(r'[\/\\?%*:|"<> ]'), '_')
          .trim();
      final suffix = _onlyNotCheckedOut ? '_لم_ينصرفوا' : '_كامل';
      final fileName = 'كشف_حضور_$safeBranch${suffix}_$dateStr.csv';

      await FileDownloadHelper.downloadString(
        content: buffer.toString(),
        fileName: fileName,
        mimeType: 'text/csv;charset=utf-8',
        shareText: 'كشف حضور $branchTitle - $dayName $dateStr',
      );

      if (mounted) {
        Navigator.of(context).pop();
        // The Arabic file name is isolated, so its date and `.csv` keep
        // their order inside the English sentence.
        showTashilSnackBar(
          context,
          _l10n.mktExportSuccess(Bidi.auto(fileName)),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isExporting = false);
        showTashilSnackBar(context, _l10n.mktExportFailed('$e'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final presentCount = _getPresentCount();
    final totalCount = _getTotalCount();
    // TAS-958: Excel / full sheet = success, «not checked out» = warning,
    // from TashilSemanticColors (no hex).
    final semantic = TashilSemanticColors.of(context);

    // TAS-625: on the mobile sheet the colour, shape and drag handle come
    // from the sheet theme.
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        20,
        widget.isDesktop ? 20 : 0,
        20,
        widget.isDesktop ? 20 : (20 + MediaQuery.of(context).viewInsets.bottom),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Title & Icon Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: semantic.successContainer,
                  borderRadius: BorderRadius.circular(TashilRadius.medium),
                ),
                child: Icon(
                  Icons.table_chart_rounded,
                  color: semantic.onSuccessContainer,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _l10n.mktExportSheetTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      fullDayDate(
                        widget.selectedDate,
                        Localizations.localeOf(context).languageCode,
                      ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Branch selection dropdown (if multiple branches and not preselected)
          if (widget.preselectedBranch == null &&
              widget.branches.length > 1) ...[
            Text(
              _l10n.mktExportTargetBranch,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(TashilRadius.medium),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  value: _selectedBranch,
                  isExpanded: true,
                  icon: const Icon(Icons.expand_more_rounded),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        _l10n.mktExportAllBranches(widget.branches.length),
                      ),
                    ),
                    ...widget.branches.map(
                      (b) =>
                          DropdownMenuItem<String?>(value: b, child: Text(b)),
                    ),
                  ],
                  onChanged: (val) {
                    setState(() {
                      _selectedBranch = val;
                    });
                  },
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],

          Text(
            _l10n.mktExportScope,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),

          // Option 1: المناديب الذين لم ينصرفوا فقط (الأولوية لطلب المستخدم)
          InkWell(
            borderRadius: BorderRadius.circular(TashilRadius.large),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _onlyNotCheckedOut = true);
            },
            child: AnimatedContainer(
              duration: AppMotionDurations.short3,
              curve: AppMotionCurves.standard,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _onlyNotCheckedOut
                    ? colorScheme.surfaceContainerHigh
                    : colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(TashilRadius.large),
                border: Border.all(
                  color: _onlyNotCheckedOut
                      ? semantic.warning
                      : colorScheme.outlineVariant,
                  width: _onlyNotCheckedOut ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: semantic.warningContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.pending_actions_rounded,
                      color: semantic.onWarningContainer,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LayoutBuilder(
                          builder: (context, rowConstraints) {
                            final rowWidth = rowConstraints.maxWidth;
                            return Row(
                              children: [
                                // TAS-848: the title shrinks (2 lines, then
                                // ellipsis). TAS-912: the count chip keeps its
                                // width up to 40% of the row, then wraps.
                                Expanded(
                                  child: Text(
                                    _l10n.mktExportNotCheckedOutTitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                const SizedBox(width: TashilSpacing.sm),
                                // TAS-912: the chip never takes more than 40% of
                                // the row; a long count («999 delegates» at x2.0)
                                // wraps inside it instead of overflowing.
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: rowWidth * 0.4,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: semantic.warningContainer,
                                      borderRadius: BorderRadius.circular(
                                        TashilRadius.medium,
                                      ),
                                    ),
                                    child: Text(
                                      _l10n.mktExportPresentCount(presentCount),
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(
                                            color: semantic.onWarningContainer,
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _l10n.mktExportNotCheckedOutBody,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _onlyNotCheckedOut
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: _onlyNotCheckedOut
                        ? semantic.warning
                        : colorScheme.outlineVariant,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Option 2: كشف الحضور الكامل
          InkWell(
            borderRadius: BorderRadius.circular(TashilRadius.large),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _onlyNotCheckedOut = false);
            },
            child: AnimatedContainer(
              duration: AppMotionDurations.short3,
              curve: AppMotionCurves.standard,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: !_onlyNotCheckedOut
                    ? colorScheme.surfaceContainerHigh
                    : colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(TashilRadius.large),
                border: Border.all(
                  color: !_onlyNotCheckedOut
                      ? semantic.success
                      : colorScheme.outlineVariant,
                  width: !_onlyNotCheckedOut ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: semantic.successContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.groups_rounded,
                      color: semantic.onSuccessContainer,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LayoutBuilder(
                          builder: (context, rowConstraints) {
                            final rowWidth = rowConstraints.maxWidth;
                            return Row(
                              children: [
                                // TAS-848: the title shrinks (2 lines, then
                                // ellipsis). TAS-912: the count chip keeps its
                                // width up to 40% of the row, then wraps.
                                Expanded(
                                  child: Text(
                                    _l10n.mktExportFullTitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                const SizedBox(width: TashilSpacing.sm),
                                // TAS-912: the chip never takes more than 40% of
                                // the row; a long count («999 delegates» at x2.0)
                                // wraps inside it instead of overflowing.
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: rowWidth * 0.4,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: semantic.successContainer,
                                      borderRadius: BorderRadius.circular(
                                        TashilRadius.medium,
                                      ),
                                    ),
                                    child: Text(
                                      _l10n.mktExportDelegateCount(totalCount),
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(
                                            color: semantic.onSuccessContainer,
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _l10n.mktExportFullBody,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    !_onlyNotCheckedOut
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: !_onlyNotCheckedOut
                        ? semantic.success
                        : colorScheme.outlineVariant,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Connected Action Button Group
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(TashilRadius.extraLarge),
              border: Border.all(color: colorScheme.outlineVariant, width: 1.0),
            ),
            child: Row(
              children: [
                // زر التصدير
                Expanded(
                  child: InkWell(
                    // TAS-912: start/end, so the ripple follows LTR too.
                    borderRadius: BorderRadiusDirectional.horizontal(
                      start: const Radius.circular(24),
                    ).resolve(Directionality.of(context)),
                    onTap: _isExporting ? null : _handleExport,
                    child: Center(
                      child: _isExporting
                          ? AppLoadingIndicator(
                              size: 20,
                              color: semantic.success,
                            )
                          // TAS-912: shrinks to fit instead of overflowing
                          // with a large font («Export Excel» at x2.0).
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.file_download_rounded,
                                    size: 18,
                                    color: semantic.success,
                                  ),
                                  const SizedBox(width: TashilSpacing.sm),
                                  Text(
                                    _l10n.mktExportButton,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: semantic.success,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ),

                // Vertical Divider
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  indent: 8,
                  endIndent: 8,
                  color: colorScheme.outlineVariant,
                ),

                // زر الإلغاء
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadiusDirectional.horizontal(
                      end: const Radius.circular(24),
                    ).resolve(Directionality.of(context)),
                    onTap: _isExporting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Center(
                      child: Text(
                        _l10n.cancel,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The name written to `floor_checks.verifierName` by «Check» (TAS-998).
/// «مشرف الصالة» is a stored data value, not UI text: a staff account with
/// no name writes it instead of a made-up «Admin».
String floorCheckVerifierName(Delegate marketingUser) {
  final name = marketingUser.fullName;
  return name.trim().isNotEmpty ? name : 'مشرف الصالة';
}

/// Builds the Excel export sheet on its own, for layout tests (TAS-848).
@visibleForTesting
Widget exportExcelSheetForTest({
  required DateTime selectedDate,
  required Map<String, List<Map<String, dynamic>>> branchRecords,
  String? preselectedBranch,
  bool onlyNotCheckedOut = false,
}) => _ExportExcelBottomSheet(
  selectedDate: selectedDate,
  branches: branchRecords.keys.toList(),
  branchRecords: branchRecords,
  preselectedBranch: preselectedBranch,
  initialOnlyNotCheckedOut: onlyNotCheckedOut,
  floorVerifications: const {},
  isDesktop: false,
);

/// Builds the loading skeleton of one branch, for layout tests (TAS-848).
@visibleForTesting
Widget branchSectionSkeletonForTest({
  required String branchName,
  required ColorScheme colorScheme,
}) => _BranchSectionSkeleton(branchName: branchName, colorScheme: colorScheme);

/// TAS-958: the enlarged staff photo on the branch home. Dark in both themes,
/// the same pattern as TAS-810's `CapturedPhotoFullScreenViewer`: it wraps
/// itself in the app's dark theme and uses `scrim` / `onSurface` roles over
/// the photo instead of black / white constants.
class BranchPhotoPreviewDialog extends StatelessWidget {
  const BranchPhotoPreviewDialog({
    super.key,
    required this.name,
    required this.company,
    required this.imageUrl,
    this.image,
  });

  final String name;
  final String company;
  final String imageUrl;

  /// Replaces the network image (tests and previews).
  final Widget? image;

  static final ThemeData _darkTheme = AppTheme.darkTheme();

  /// The theme the viewer paints with: the current one when it is already
  /// dark, otherwise the app's dark theme.
  static ThemeData darkThemeFor(ThemeData base) =>
      base.brightness == Brightness.dark ? base : _darkTheme;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: darkThemeFor(Theme.of(context)),
      child: Builder(builder: _buildDialog),
    );
  }

  Widget _buildDialog(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: TashilSpacing.lg,
        vertical: TashilSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header with name & close button
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(
              TashilSpacing.lg,
              TashilSpacing.sm,
              TashilSpacing.sm,
              TashilSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(TashilRadius.large),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (company.isNotEmpty)
                        Text(
                          company,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('branch_photo_preview_close'),
                  icon: const Icon(Icons.close_rounded),
                  color: scheme.onSurface,
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          // Image Container with InteractiveViewer (pinch & zoom)
          Flexible(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(TashilRadius.large),
              ),
              child: Container(
                color: scheme.scrim,
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.65,
                  maxWidth: double.infinity,
                ),
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child:
                      image ??
                      CachedNetworkImage(
                        imageUrl: imageUrl,
                        fit: BoxFit.contain,
                        placeholder: (context, url) => loadingPlaceholder(),
                        errorWidget: (context, url, error) =>
                            errorPlaceholder(context, l10n.mktCannotShowImage),
                      ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Shown while the photo loads (contained: it sits on the photo area).
  static Widget loadingPlaceholder() => const Center(
    child: Padding(
      padding: EdgeInsets.all(TashilSpacing.xxl),
      child: TashilLoadingIndicator(contained: true),
    ),
  );

  /// Shown when the photo cannot load.
  static Widget errorPlaceholder(BuildContext context, String message) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(TashilSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: TashilSpacing.sm,
          children: [
            Icon(
              Icons.broken_image_rounded,
              color: scheme.onSurfaceVariant,
              size: 48,
            ),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

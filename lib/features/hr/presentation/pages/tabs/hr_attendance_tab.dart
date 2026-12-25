import 'package:delegate_app/features/attendance/data/attendance_read_window.dart';
import 'package:delegate_app/features/attendance/domain/attendance_auto_close.dart';
import 'package:delegate_app/features/attendance/domain/attendance_day_logs.dart';
import 'package:delegate_app/features/attendance/domain/attendance_session_pairing.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'package:delegate_app/core/services/crashlytics_service.dart';
import 'package:delegate_app/core/services/branches_session_cache.dart';
import 'package:delegate_app/core/widgets/branch_name_label.dart';
import 'package:delegate_app/core/utils/file_download_helper.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/core/widgets/tashil_button_group.dart';
import 'package:delegate_app/core/widgets/tashil_icon_button.dart';
import 'package:delegate_app/core/attendance/attendance_branch_resolve.dart';
import 'package:delegate_app/features/admin/data/models/branch_model.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_company_delegates.dart';
import 'package:delegate_app/features/admin/presentation/pages/anti_fraud_audit_screen.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/data/attendance_viewer_scope.dart';
import 'package:delegate_app/features/hr/data/hr_day_audit_logs.dart';
import 'package:delegate_app/features/hr/data/hr_day_scope.dart';
import 'package:delegate_app/features/hr/domain/attendance_integrity.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_delegate_attendance_detail_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:delegate_app/features/hr/presentation/latest_load_gate.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_selected_card_colors.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_table.dart';

import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// Model representing a delegate's attendance record on a specific date for HR

/// TAS-819: one day's built records and the branch names seen in them.
typedef _HrDayLoad = ({
  List<HRAttendanceRecord> records,
  Set<String> branchNames,
});

/// TAS-852: a day load that stops with a message shown as is (no scope, a
/// failed read that would make the day look clean).
class _HrDayMessage implements Exception {
  final String text;
  const _HrDayMessage(this.text);
  @override
  String toString() => text;
}

class HRAttendanceRecord {
  final Delegate delegate;
  final DateTime? checkInTime;
  final DateTime? checkOutTime;
  final String? branchName;
  final double? latitude;
  final double? longitude;
  final String? deviceInfo;
  final String? deviceUuid;
  final double? distanceMeters;
  final bool? isInsideGeofence;
  final bool isMockLocation;
  final bool isVpnUsed;
  final bool hasSecurityViolation;
  final String? violationReason;
  final int trustScore; // 0 to 100
  final String
  integrityStatus; // 'trusted' (🟢), 'warning' (🟡), 'violation' (🔴), 'none'
  final String? ipAddress;
  final String? ipIsp;
  final bool isOnApprovedLeave;
  final String? leaveReason;
  final String? leaveType;
  final bool isAutoCheckOut;
  final String? autoCheckOutReason;

  /// TAS-362: forgotten session, zero hours until HR sets the check-out.
  final bool isMissingCheckOut;

  const HRAttendanceRecord({
    required this.delegate,
    this.checkInTime,
    this.checkOutTime,
    this.branchName,
    this.latitude,
    this.longitude,
    this.deviceInfo,
    this.deviceUuid,
    this.distanceMeters,
    this.isInsideGeofence,
    this.isMockLocation = false,
    this.isVpnUsed = false,
    this.hasSecurityViolation = false,
    this.violationReason,
    this.trustScore = 100,
    this.integrityStatus = 'none',
    this.ipAddress,
    this.ipIsp,
    this.isOnApprovedLeave = false,
    this.leaveReason,
    this.leaveType,
    this.isAutoCheckOut = false,
    this.autoCheckOutReason,
    this.isMissingCheckOut = false,
  });

  bool get isPresent =>
      checkInTime != null &&
      checkOutTime == null &&
      !isAutoCheckOut &&
      !isMissingCheckOut;
  bool get isDeparted =>
      checkInTime != null &&
      (checkOutTime != null || isAutoCheckOut || isMissingCheckOut);
  bool get isAbsent => checkInTime == null;
  bool get isOnLeave => isAbsent && isOnApprovedLeave;

  String get formattedLeaveType => formattedLeaveTypeIn();

  /// The leave type label; [l10n] gives the language (TAS-731), Arabic
  /// without it.
  String formattedLeaveTypeIn([AppLocalizations? l10n]) {
    if (l10n != null) {
      switch (leaveType) {
        case 'annual':
          return l10n.leaveAnnual;
        case 'sick':
          return l10n.leaveSick;
        case 'emergency':
          return l10n.leaveEmergency;
        case 'delay':
          return l10n.excuseLate;
        case 'absence':
          return l10n.hrAttExcuseAbsence;
        default:
          return l10n.hrAttLeaveApproved;
      }
    }
    switch (leaveType) {
      case 'annual':
        return 'إجازة اعتيادية';
      case 'sick':
        return 'إجازة مرضية';
      case 'emergency':
        return 'إجازة عارضة';
      case 'delay':
        return 'عذر تأخير';
      case 'absence':
        return 'عذر غياب';
      default:
        return 'إجازة معتمدة';
    }
  }

  /// صافي مدة العمل المحسوبة
  Duration? get duration => durationAt(DateTime.now());

  @visibleForTesting
  Duration? durationAt(DateTime now, {DateTime? ruleFrom}) {
    if (checkInTime == null) return null;
    if (isMissingCheckOut) return Duration.zero;
    if (checkOutTime != null) {
      return checkOutTime!.difference(checkInTime!);
    }
    if (isAutoCheckOut) {
      return kAttendanceAutoCloseAfter;
    }
    // إذا كان المندوب على رأس العمل ولم ينصرف بعد (TAS-530: حتى بعد نص الليل
    // من تاريخ القاعدة)
    if (MissingCheckOutRule.isRunning(
      checkIn: checkInTime!,
      now: now,
      ruleFrom: ruleFrom,
    )) {
      return now.difference(checkInTime!);
    }
    return null;
  }

  /// صياغة نصية مفهومة لصافي ساعات العمل
  String get formattedDuration => formattedDurationAt(DateTime.now());

  /// [formattedDuration] in the language of [l10n] (TAS-731).
  String formattedDurationIn(AppLocalizations l10n) =>
      formattedDurationAt(DateTime.now(), l10n: l10n);

  @visibleForTesting
  String formattedDurationAt(
    DateTime now, {
    DateTime? ruleFrom,
    AppLocalizations? l10n,
  }) {
    if (checkInTime == null) return '-';
    if (isMissingCheckOut) {
      return l10n?.hrAttCheckOutNotRecorded ?? 'انصراف غير مسجل';
    }
    if (checkOutTime == null && !isAutoCheckOut) {
      final isRunning = MissingCheckOutRule.isRunning(
        checkIn: checkInTime!,
        now: now,
        ruleFrom: ruleFrom,
      );
      if (isRunning) {
        final d = now.difference(checkInTime!);
        final hours = d.inHours;
        final minutes = d.inMinutes.remainder(60);
        if (hours > 0 && minutes > 0) {
          return l10n?.hrAttDurationHm(hours, minutes) ??
              '$hours س و $minutes د';
        } else if (hours > 0) {
          return l10n?.hrAttDurationH(hours) ?? '$hours س';
        } else {
          return l10n?.hrAttDurationM(minutes) ?? '$minutes د';
        }
      }
      return l10n?.hrAttNoCheckOut ?? 'لم يسجل انصراف';
    }
    final effectiveOut =
        checkOutTime ?? checkInTime!.add(kAttendanceAutoCloseAfter);
    final d = effectiveOut.difference(checkInTime!);
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    if (hours > 0 && minutes > 0) {
      return l10n?.hrAttDurationHm(hours, minutes) ?? '$hours س و $minutes د';
    } else if (hours > 0) {
      return l10n?.hrAttDurationHours(hours) ?? '$hours ساعة';
    } else {
      return l10n?.hrAttDurationMinutes(minutes) ?? '$minutes دقيقة';
    }
  }

  /// مستوى الأمان ومطابقة النطاق الجغرافي للصيدلية/الفرع
  /// Returns: 'safe' (داخل النطاق/آمن), 'warning' (خارج النطاق/تحذير), 'violation' (مخالفة احتيال), 'unknown' (غير محدد)
  String get safetyLevel {
    if (checkInTime == null) return 'unknown';
    if (isMockLocation || hasSecurityViolation) return 'violation';
    if (isInsideGeofence == true &&
        (distanceMeters == null || distanceMeters! <= 50)) {
      return 'safe';
    }
    if (isInsideGeofence == false ||
        (distanceMeters != null && distanceMeters! > 50)) {
      return 'warning';
    }
    return 'safe';
  }
}

/// Read-only snapshot of the attendance tab's existing data and filters.
class HRAttendanceViewData {
  final bool isLoading;
  final String? errorMessage;
  final DateTime selectedDate;
  final bool isToday;
  final String
  statusFilter; // 'all','present','departed','absent','violation','leave'
  final String selectedChain; // 'all' or chain
  final String selectedBranch; // 'all' or branch
  final Set<String> chains;
  final Set<String> branches;
  final List<HRAttendanceRecord> records; // already filtered
  final TextEditingController searchController;
  final VoidCallback onSearchChanged;
  final ValueChanged<DateTime> onDateChanged;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<String> onChainChanged;
  final ValueChanged<String> onBranchChanged;
  final Future<void> Function() onRefresh;

  /// Every company delegate's record for [selectedDate], before filters.
  final List<HRAttendanceRecord> allRecords;
  final Map<String, Branch> branchesByName;

  /// TAS-974: the day [allRecords] were loaded for. It lags [selectedDate]
  /// while a new day loads; null before the first load.
  final DateTime? recordsDay;

  /// Reloads delegates, branches and attendance and clears [errorMessage].
  final Future<void> Function()? onReload;

  /// [allRecords] of the selected chain and branch: what the status counts
  /// are made of (TAS-1130).
  final List<HRAttendanceRecord> scopedRecords;

  /// The tab's own exports and record actions, for a view that shows them
  /// (the company supervisor's «سجل الحضور», TAS-1130).
  final VoidCallback? onExportDaily;
  final VoidCallback? onExportMonthly;
  final ValueChanged<HRAttendanceRecord>? onSecurityDetails;
  final ValueChanged<HRAttendanceRecord>? onInspectGeofence;
  final ValueChanged<HRAttendanceRecord>? onOpenMap;
  final ValueChanged<HRAttendanceRecord>? onCall;
  final ValueChanged<HRAttendanceRecord>? onWhatsApp;

  const HRAttendanceViewData({
    required this.isLoading,
    required this.errorMessage,
    required this.selectedDate,
    required this.isToday,
    required this.statusFilter,
    required this.selectedChain,
    required this.selectedBranch,
    required this.chains,
    required this.branches,
    required this.records,
    required this.searchController,
    required this.onSearchChanged,
    required this.onDateChanged,
    required this.onStatusChanged,
    required this.onChainChanged,
    required this.onBranchChanged,
    required this.onRefresh,
    this.allRecords = const [],
    this.branchesByName = const {},
    this.recordsDay,
    this.onReload,
    this.scopedRecords = const [],
    this.onExportDaily,
    this.onExportMonthly,
    this.onSecurityDetails,
    this.onInspectGeofence,
    this.onOpenMap,
    this.onCall,
    this.onWhatsApp,
  });
}

/// Cards view grid (TAS-147). Above [kHrAttendanceCardsGridMinWidth] the
/// cards sit in a grid with a fixed column count; below it they stack in a
/// list (mobile keeps its list).
const double kHrAttendanceCardsGridMinWidth = 750;

/// Narrowest a card may get in the grid before a column is dropped.
const double kHrAttendanceCardMinWidth = 360;

/// Fixed card height in the grid.
const double kHrAttendanceCardHeight = 235;

/// Gap between grid cells, both ways.
const double kHrAttendanceCardsGridSpacing = 12;

/// Horizontal padding around the grid.
const double kHrAttendanceCardsGridPadding = 16;

/// Most columns the cards grid uses on very wide screens.
const int kHrAttendanceCardsMaxColumns = 4;

/// Column count for the cards grid in [contentWidth] (width inside the
/// grid padding): as many columns of at least [kHrAttendanceCardMinWidth]
/// as fit, between 1 and [kHrAttendanceCardsMaxColumns].
int hrAttendanceCardColumns(double contentWidth) {
  final fit =
      ((contentWidth + kHrAttendanceCardsGridSpacing) /
              (kHrAttendanceCardMinWidth + kHrAttendanceCardsGridSpacing))
          .floor();
  return fit.clamp(1, kHrAttendanceCardsMaxColumns);
}

class HRAttendanceTab extends StatefulWidget {
  final Delegate hrDelegate;
  final ValueChanged<int>? onNavigateToTab;

  /// Optional read-only view hook (web-only desktop table). When null
  /// (mobile), the tab renders exactly as before.
  final Widget Function(BuildContext context, HRAttendanceViewData data)?
  viewBuilder;

  const HRAttendanceTab({
    super.key,
    required this.hrDelegate,
    this.onNavigateToTab,
    this.viewBuilder,
  });

  /// Tests only: replaces the signed-in viewer's scope lookup
  /// (`users/{auth.uid}` + claims), so the tab can be pumped without Firebase.
  @visibleForTesting
  static Future<AttendanceViewerScope> Function()? debugViewerScopeOverride;

  @override
  State<HRAttendanceTab> createState() => _HRAttendanceTabState();
}

/// TAS-800: display text of an [AttendanceIntegrity] reason.
String? _integrityReasonText(AttendanceIntegrity r, AppLocalizations l10n) {
  final meters = r.meters?.toStringAsFixed(0) ?? '—';
  switch (r.reason) {
    case IntegrityReason.none:
      return null;
    case IntegrityReason.fakeGpsLog:
      return r.storedTitle ?? l10n.hrAttReasonFakeGpsApp;
    case IntegrityReason.mockCheckIn:
      return l10n.hrAttReasonMockLocation;
    case IntegrityReason.vpn:
      return l10n.hrAttReasonVpn;
    case IntegrityReason.unauthorizedDevice:
      return l10n.hrAttReasonUnauthorizedDevice;
    case IntegrityReason.farAway:
      return l10n.hrAttReasonFarAway(meters);
    case IntegrityReason.outsideRadius:
      return l10n.hrAttReasonOutsideRadius(meters, r.radius ?? 100);
    case IntegrityReason.outsideGeofence:
      return l10n.hrAttReasonOutsideGeofence;
    case IntegrityReason.geofenceBreach:
      return l10n.hrAttReasonGeofenceBreach(meters);
    case IntegrityReason.insideClean:
      return l10n.hrAttReasonInsideClean(meters);
    case IntegrityReason.clean:
      return l10n.hrAttReasonClean;
  }
}

class _HRAttendanceTabState extends State<HRAttendanceTab> {
  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  /// «الأحد، 7 ديسمبر» in Arabic, "Sunday, 7 December" in English.
  String _dayLabel(DateTime day) {
    final lang = _l10n.localeName;
    return DateFormat(
      lang == 'ar' ? 'EEEE، d MMMM' : 'EEEE, d MMMM',
      lang,
    ).format(day);
  }

  DateTime _selectedDate = DateTime.now();
  final TextEditingController _searchController = TextEditingController();
  ScrollController? _horizontalTableScrollController;
  ScrollController? _verticalTableScrollController;

  ScrollController get _hScrollCtrl =>
      _horizontalTableScrollController ??= ScrollController();

  ScrollController get _vScrollCtrl =>
      _verticalTableScrollController ??= ScrollController();

  String _statusFilter =
      'all'; // 'all', 'present', 'departed', 'absent', 'violation', 'leave'
  String _selectedChain = 'all';
  String _selectedBranch = 'all';
  bool _isTableView =
      true; // Table view is the primary default per user specification

  bool _isLoading = true;

  /// TAS-830: the delegates' load error and the day's load error are kept
  /// apart, so a later successful day clears its own error only.
  final HrAttendanceErrors _errors = HrAttendanceErrors();

  /// A load failure kept raw, so its text is localized at build time (the
  /// first load can fail synchronously inside initState).
  Object? _loadError;
  String? get _errorText =>
      _errors.text ??
      (_loadError == null ? null : _l10n.hrAttLoadError('$_loadError'));

  List<Delegate> _companyDelegates = [];
  Map<String, Branch> _branchesByName = {};
  List<HRAttendanceRecord> _records = [];

  /// TAS-819: the day [_records] belong to (the export and the check-in
  /// label use it, not [_selectedDate], which moves before the new day's
  /// records arrive). Null before the first load.
  DateTime? _recordsDay;

  /// TAS-819: only the newest day load writes its result.
  final LatestLoadGate _dayLoads = LatestLoadGate();

  /// TAS-940: generation of [_loadInitialData] (a newer reload wins).
  int _initialLoads = 0;

  /// TAS-852: the signed-in viewer's scope, cached per Auth uid.
  String? _viewerScopeUid;
  AttendanceViewerScope? _viewerScope;

  /// The viewer's scope from `users/{auth.uid}` + token claims, the source
  /// the rules read (TAS-852 review). Not from [HRAttendanceTab.hrDelegate].
  Future<AttendanceViewerScope> _resolveViewerScope() async {
    final override = HRAttendanceTab.debugViewerScopeOverride;
    if (override != null) return override();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return AttendanceViewerScope.denied;
    if (_viewerScopeUid == user.uid && _viewerScope != null) {
      return _viewerScope!;
    }
    final scope = await resolveHrDayViewerScope(
      readClaims: () async =>
          (await user.getIdTokenResult()).claims ?? const {},
      readUserDoc: () async =>
          (await FirebaseFirestore.instance
                  .collection('users')
                  .doc(user.uid)
                  .get())
              .data(),
    );
    if (scope != AttendanceViewerScope.denied) {
      _viewerScopeUid = user.uid;
      _viewerScope = scope;
    }
    return scope;
  }

  Set<String> _availableBranches = {};
  Set<String> _availableChains = {};

  Set<String> get _cascadingAvailableBranches {
    if (_selectedChain == 'all') {
      return _availableBranches;
    }
    final matchingBranches = <String>{};
    for (final bName in _availableBranches) {
      final branchObj = _branchesByName[bName.trim().toLowerCase()];
      if (branchObj != null && branchObj.organizationName != null) {
        if (branchObj.organizationName!.trim() == _selectedChain.trim()) {
          matchingBranches.add(bName);
          continue;
        }
      }
      final hasRecordInChain = _records.any(
        (r) =>
            r.branchName == bName &&
            (r.delegate.organizationName == _selectedChain ||
                r.delegate.allOrganizationNames.contains(_selectedChain)),
      );
      if (hasRecordInChain) {
        matchingBranches.add(bName);
      }
    }
    return matchingBranches;
  }

  void _populateAvailableChains() {
    final Set<String> chains = {};
    // 1. From HR / Supervisor delegate
    for (final org in widget.hrDelegate.allOrganizationNames) {
      if (org.trim().isNotEmpty) chains.add(org.trim());
    }
    if (widget.hrDelegate.organizationName.trim().isNotEmpty) {
      chains.add(widget.hrDelegate.organizationName.trim());
    }
    // 2. From company delegates (e.g. Omar Ahmed Fathalla in 'جملة ماركت' and 'fathalla market')
    for (final d in _companyDelegates) {
      if (d.organizationName.trim().isNotEmpty) {
        chains.add(d.organizationName.trim());
      }
      for (final org in d.allOrganizationNames) {
        if (org.trim().isNotEmpty) {
          chains.add(org.trim());
        }
      }
    }
    // 3. From attendance records
    for (final r in _records) {
      if (r.delegate.organizationName.trim().isNotEmpty) {
        chains.add(r.delegate.organizationName.trim());
      }
      for (final org in r.delegate.allOrganizationNames) {
        if (org.trim().isNotEmpty) {
          chains.add(org.trim());
        }
      }
    }
    _availableChains = chains;
  }

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _horizontalTableScrollController?.dispose();
    _verticalTableScrollController?.dispose();
    super.dispose();
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  Future<void> _loadInitialData() async {
    // TAS-819 review: a reload makes any running day load stale at once
    // (its own day load takes the newest ticket later).
    _dayLoads.begin();
    // TAS-940 review: its own counter, so a day load started meanwhile (a
    // date arrow, a refresh) never cancels the branches/delegates load.
    final initialLoad = ++_initialLoads;
    setState(() {
      _isLoading = true;
      _errors.reload();
      _loadError = null;
    });

    // TAS-940: a viewer with no company or chain (a super admin from «HR
    // System») gets no day query anyway, so stop here with the message. The
    // delegates read below has no scope for them and scans every chain and
    // company one by one: on the web the spinner stayed for 50s+ before the
    // message, and every open paid for that scan. Only that case stops here:
    // «denied» (also a session not restored yet) keeps the old path.
    HrDayQueryPlan? plan;
    try {
      plan = hrDayQueryPlan(await _resolveViewerScope());
    } catch (_) {
      // Claims read failed: the day load below retries it and shows the
      // retry message (unchanged path).
    }
    if (!mounted || initialLoad != _initialLoads) return;
    if (plan?.blocked == HrDayBlockReason.pickCompanyOrChain) {
      final l10n = _l10n;
      setState(() {
        _populateAvailableChains();
        // TAS-830 split the tab's error: «pick a scope» blocks the whole
        // load like a delegates error, so only a reload clears it.
        _errors.delegatesError = l10n.hrAttPickCompanyOrChain;
        _isLoading = false;
      });
      return;
    }
    return _loadDelegatesAndDay();
  }

  /// Branches, the company's delegates, then the selected day.
  Future<void> _loadDelegatesAndDay() async {
    try {
      // 1. Load branches to calculate geofence distances accurately.
      // TAS-259: the full list is needed (name/substring/nearest-500m
      // matching), but it is read once per session and shared with the
      // display cache and the detail screen instead of on every open.
      final branchDocs = await BranchesSessionCache.load(
        FirebaseFirestore.instance,
      );
      BranchDisplayCache.instance.registerDocs(branchDocs);
      final Map<String, Branch> branchesMap = {};
      for (final doc in branchDocs) {
        final b = BranchModel.fromFirestore(doc);
        registerBranchInLookupMap(branchesMap, b);
      }
      _branchesByName = branchesMap;

      // 2. Load company delegates across all organizations where the company has delegates
      final delegatesResult = await di.sl<GetCompanyDelegates>()(
        GetCompanyDelegatesParams(
          organizationUID: widget.hrDelegate.companyUID.isNotEmpty
              ? ''
              : widget.hrDelegate.organizationUID,
          companyUID: widget.hrDelegate.companyUID,
        ),
      );

      delegatesResult.fold(
        (failure) {
          _errors.delegatesError = failure.message;
        },
        (page) {
          _companyDelegates = page.delegates;
        },
      );

      _populateAvailableChains();

      await _fetchAttendanceForSelectedDate();
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e; // built in build(): may run before initState ends
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _fetchAttendanceForSelectedDate() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errors.dayLoadStarted();
    });
    final l10n = _l10n;
    // TAS-819: the day is fixed when the load starts; a newer load (another
    // day, a refresh, a reload) makes this one stale, so it never writes
    // its records, its error, or the end of the spinner.
    final day = _selectedDate;
    await _dayLoads.run<_HrDayLoad>(
      isMounted: () => mounted,
      load: (stale) => _loadDay(day, l10n, stale),
      apply: (r) => setState(() {
        _records = r.records;
        _recordsDay = day;
        _availableBranches = r.branchNames;
        _populateAvailableChains();
        _errors.dayLoaded();
        _isLoading = false;
      }),
      fail: (e) => setState(() {
        _errors.dayError = switch (e) {
          _HrDayMessage(:final text) => text,
          NetworkFailure() => l10n.hrAttViewerCheckFailed,
          _ => l10n.hrAttRefreshError('$e'),
        };
        _isLoading = false;
      }),
    );
  }

  /// Reads and builds [day]'s records. Returns null as soon as [stale] says
  /// a newer load started (TAS-819).
  Future<_HrDayLoad?> _loadDay(
    DateTime day,
    AppLocalizations l10n,
    bool Function() stale,
  ) async {
    // TAS-362: start date of the «forgotten session = zero» rule.
    await MissingCheckOutRule.ensureLoaded(FirebaseFirestore.instance);
    if (stale()) return null;

    // TAS-852: every query carries the filter the rules prove for the
    // signed-in viewer (company → companyId/companyUID, chain →
    // organizationId/organizationUID). A chain admin has no companyUID, so
    // the old `companyId == ''` query was refused. No scope, no query.
    final plan = hrDayQueryPlan(await _resolveViewerScope());
    if (stale()) return null;
    switch (plan.blocked) {
      case HrDayBlockReason.pickCompanyOrChain:
        throw _HrDayMessage(l10n.hrAttPickCompanyOrChain);
      case HrDayBlockReason.denied:
        throw _HrDayMessage(l10n.hrAttViewerDenied);
      case null:
        break;
    }

    // Query attendance logs for this company or chain
    // TAS-1124: only the days logsForDay looks at, not the whole history.
    final query = AttendanceReadWindow.day(day).applyTo(
      FirebaseFirestore.instance
          .collection(kAttendanceCollection)
          .where(plan.attendanceField, isEqualTo: plan.value),
    );

    final snapshot = await query.get();
    if (stale()) return null;

    // Query security_audit_logs for this company to cross-reference anti-fraud violations
    // TAS-800: keep each log's time, a geofence breach only counts inside
    // the attendance window.
    // TAS-803: only the selected day is read (companyUID + timestamp
    // range); the whole-company read is only a fallback while the index
    // is not ready, and it is reported as a non-fatal.
    Map<String, List<DatedAuditLog>> auditLogsByDelegate = {};
    try {
      auditLogsByDelegate = await loadHrDayAuditLogs(
        firestore: FirebaseFirestore.instance,
        scopeField: plan.scopeField,
        scopeValue: plan.value,
        day: day,
      );
    } catch (e, st) {
      // Both the day query and the fallback failed: never silent. TAS-852:
      // a day without its fraud alerts would look clean, so the screen
      // says so instead of showing it.
      debugPrint('HR: Error loading security audit logs: $e');
      CrashlyticsService.recordError(
        e,
        st,
        reason: 'TAS-803 security_audit_logs read failed',
      ).ignore();
      if (stale()) return null;
      throw _HrDayMessage(l10n.hrAttAuditLoadError);
    }
    if (stale()) return null;

    // Query approved leave requests for this company to cross-reference approved absences
    final Map<String, Map<String, dynamic>> activeLeavesByDelegate = {};
    try {
      final leaveQuery = FirebaseFirestore.instance
          .collection('leave_requests')
          .where(plan.scopeField, isEqualTo: plan.value)
          .where('status', isEqualTo: 'approved');

      final leaveSnapshot = await leaveQuery.get();

      // Map active approved leaves for the selected date by delegate UID
      final selectedCal = DateTime(day.year, day.month, day.day);
      for (final doc in leaveSnapshot.docs) {
        final data = doc.data();
        final startTs = data['startDate'];
        final endTs = data['endDate'];
        if (startTs is Timestamp) {
          final start = startTs.toDate();
          final end = endTs is Timestamp ? endTs.toDate() : start;
          final startCal = DateTime(start.year, start.month, start.day);
          final endCal = DateTime(end.year, end.month, end.day, 23, 59, 59);
          if (!selectedCal.isBefore(startCal) && !selectedCal.isAfter(endCal)) {
            final delId = (data['delegateUid'] ?? data['delegateUID'] ?? '')
                .toString();
            if (delId.isNotEmpty) {
              activeLeavesByDelegate[delId] = data;
            }
          }
        }
      }
    } catch (e, st) {
      // TAS-852: approved leaves missing would count as absences; say so.
      debugPrint('HR: Error loading leave requests: $e');
      CrashlyticsService.recordError(
        e,
        st,
        reason: 'TAS-852 leave_requests read failed',
      ).ignore();
      if (stale()) return null;
      throw _HrDayMessage(l10n.hrAttLeavesLoadError);
    }
    if (stale()) return null;

    // Group logs by delegate ID
    final Map<String, List<Map<String, dynamic>>> logsByDelegate = {};
    final Set<String> branchNames = {};

    // TAS-576: keep every log of the delegate, then pick the selected
    // day's logs with logsForDay (a session still running from the day
    // before counts today, a check-out after midnight stays on its day).
    final Map<String, List<Map<String, dynamic>>> allLogsByDelegate = {};
    for (final doc in snapshot.docs) {
      final data = doc.data();
      final delegateId = (data['delegateId'] ?? data['userId'] ?? '')
          .toString();
      if (delegateId.isNotEmpty) {
        allLogsByDelegate.putIfAbsent(delegateId, () => []).add({
          ...data,
          kAttendanceDocIdKey: doc.id,
        }); // TAS-574
      }
    }
    final nowForDay = DateTime.now();
    allLogsByDelegate.forEach((delegateId, all) {
      final dayLogs = logsForDay(all, day, nowForDay);
      if (dayLogs.isEmpty) return;
      logsByDelegate[delegateId] = dayLogs;
      for (final log in dayLogs) {
        final bName = (log['branchName'] ?? '').toString().trim();
        if (bName.isNotEmpty) branchNames.add(bName);
      }
    });

    // Build attendance records for each delegate
    final List<HRAttendanceRecord> list = [];

    for (final d in _companyDelegates) {
      final logs = logsByDelegate[d.uid] ?? [];
      final auditLogs = auditLogsByDelegate[d.uid] ?? [];
      final leaveData = activeLeavesByDelegate[d.uid];
      final isOnLeave = leaveData != null;
      final leaveReason = leaveData?['reason']?.toString();
      final leaveType =
          leaveData?['type']?.toString() ?? leaveData?['leaveType']?.toString();
      DateTime? checkIn;
      DateTime? checkOut;
      String? branch;
      double? lat;
      double? lng;
      String? device;
      String? deviceUuid;
      String? ipAddress;
      String? ipIsp;
      bool isMockLocation = false;
      bool isVpnUsed = false;
      bool isAutoCheckOut = false;
      String? autoCheckOutReason;

      for (final log in logs) {
        final type = (log['type'] ?? '').toString();
        final ts = log['timestamp'];
        DateTime? logTime;
        if (ts is Timestamp) logTime = ts.toDate();

        if (type == 'check_in') {
          if (checkIn == null ||
              (logTime != null && logTime.isBefore(checkIn))) {
            checkIn = logTime;
            branch = log['branchName']?.toString();
            device = log['deviceInfo']?.toString();
            deviceUuid =
                log['deviceUuid']?.toString() ??
                log['uuid']?.toString() ??
                log['deviceId']?.toString();
            ipAddress = log['ipAddress']?.toString() ?? log['ip']?.toString();
            ipIsp = log['isp']?.toString() ?? log['networkIsp']?.toString();

            if (log['isMockLocation'] == true ||
                log['isMocked'] == true ||
                log['mockLocation'] == true) {
              isMockLocation = true;
            }
            if (log['isVpnUsed'] == true ||
                log['isVpn'] == true ||
                log['vpn'] == true) {
              isVpnUsed = true;
            }

            final loc = log['location'];
            if (loc is GeoPoint) {
              lat = loc.latitude;
              lng = loc.longitude;
            } else if (loc is Map) {
              lat =
                  (loc['latitude'] as num?)?.toDouble() ??
                  (loc['lat'] as num?)?.toDouble() ??
                  double.tryParse(loc['latitude']?.toString() ?? '') ??
                  double.tryParse(loc['lat']?.toString() ?? '');
              lng =
                  (loc['longitude'] as num?)?.toDouble() ??
                  (loc['lng'] as num?)?.toDouble() ??
                  double.tryParse(loc['longitude']?.toString() ?? '') ??
                  double.tryParse(loc['lng']?.toString() ?? '');
            }
            lat ??=
                (log['latitude'] as num?)?.toDouble() ??
                (log['lat'] as num?)?.toDouble() ??
                double.tryParse(log['latitude']?.toString() ?? '');
            lng ??=
                (log['longitude'] as num?)?.toDouble() ??
                (log['lng'] as num?)?.toDouble() ??
                double.tryParse(log['longitude']?.toString() ?? '');
          }
        } else if (type == 'check_out') {
          if (checkOut == null ||
              (logTime != null && logTime.isAfter(checkOut))) {
            checkOut = logTime;
            if (log['isAutoCheckOut'] == true) {
              isAutoCheckOut = true;
              autoCheckOutReason = log['autoCheckOutReason']?.toString();
            }
          }
        }
      }

      // TAS-362: from the rule date, a forgotten session counts zero until
      // HR sets the check-out.
      // TAS-574: per session, so a day where HR fixed one session and
      // another is still forgotten keeps showing «انصراف غير مسجل».
      final bool isMissingCheckOut =
          checkIn != null &&
          pairAttendanceSessions(
            logs,
          ).any((session) => session.isUnpaid(DateTime.now()));
      if (isMissingCheckOut) {
        checkOut = null;
        isAutoCheckOut = false;
      }

      // قاعدة الإغلاق التلقائي: إغلاق الانصراف ديناميكياً إذا انقضت الوردية (11.5 ساعة) أو كان تاريخاً سابقاً
      // TAS-530: a session still running (from the rule date, even across
      // midnight) is never closed here.
      if (checkIn != null &&
          checkOut == null &&
          !isMissingCheckOut &&
          !MissingCheckOutRule.isRunning(
            checkIn: checkIn,
            now: DateTime.now(),
          )) {
        final now = DateTime.now();
        final isPastDate = day.isBefore(DateTime(now.year, now.month, now.day));
        final isElapsedAutoClose =
            now.difference(checkIn) >= kAttendanceAutoCloseAfter;

        if (isPastDate || isElapsedAutoClose) {
          checkOut = checkIn.add(kAttendanceAutoCloseAfter);
          isAutoCheckOut = true;
          autoCheckOutReason = kAttendanceAutoCloseReasonAr;
        }
      }

      // Fallback scan across all logs of the day if coordinates weren't in the earliest check-in
      if (lat == null || lng == null) {
        for (final log in logs) {
          final loc = log['location'];
          if (loc is GeoPoint) {
            lat ??= loc.latitude;
            lng ??= loc.longitude;
          } else if (loc is Map) {
            lat ??=
                (loc['latitude'] as num?)?.toDouble() ??
                (loc['lat'] as num?)?.toDouble() ??
                double.tryParse(loc['latitude']?.toString() ?? '');
            lng ??=
                (loc['longitude'] as num?)?.toDouble() ??
                (loc['lng'] as num?)?.toDouble() ??
                double.tryParse(loc['longitude']?.toString() ?? '');
          }
          lat ??=
              (log['latitude'] as num?)?.toDouble() ??
              (log['lat'] as num?)?.toDouble() ??
              double.tryParse(log['latitude']?.toString() ?? '');
          lng ??=
              (log['longitude'] as num?)?.toDouble() ??
              (log['lng'] as num?)?.toDouble() ??
              double.tryParse(log['longitude']?.toString() ?? '');
          if (lat != null && lng != null) break;
        }
      }

      // Fallback branch name from any log of the day if not present in check-in
      if (branch == null || branch.isEmpty) {
        for (final log in logs) {
          final b = log['branchName']?.toString().trim();
          if (b != null && b.isNotEmpty) {
            branch = b;
            break;
          }
        }
      }

      // Calculate anti-fraud geofence status
      double? distance;
      bool? isInside;
      Branch? matchedBranch;

      if (lat != null && lng != null) {
        final checkInLog = logs.cast<Map<String, dynamic>?>().firstWhere(
          (l) => (l?['type'] ?? '') == 'check_in',
          orElse: () => null,
        );
        if (checkInLog != null) {
          matchedBranch = lookupBranchForAttendanceLog(
            branchesByName: _branchesByName,
            log: checkInLog,
            fallbackBranchName: branch,
          );
        } else if (branch != null && branch.trim().isNotEmpty) {
          matchedBranch = lookupBranchForAttendanceLog(
            branchesByName: _branchesByName,
            log: {'branchName': branch},
          );
        }

        // If still not matched by branch name, find the closest branch within 500m
        if (matchedBranch == null && _branchesByName.isNotEmpty) {
          double minDistance = double.infinity;
          Branch? closest;
          for (final b in _branchesByName.values) {
            if (b.latitude != 0.0 && b.longitude != 0.0) {
              final dMeters = Geolocator.distanceBetween(
                lat,
                lng,
                b.latitude,
                b.longitude,
              );
              if (dMeters < minDistance) {
                minDistance = dMeters;
                closest = b;
              }
            }
          }
          if (closest != null && minDistance <= 500.0) {
            matchedBranch = closest;
          }
        }

        if (matchedBranch != null &&
            matchedBranch.latitude != 0.0 &&
            matchedBranch.longitude != 0.0) {
          distance = Geolocator.distanceBetween(
            lat,
            lng,
            matchedBranch.latitude,
            matchedBranch.longitude,
          );
          isInside = distance <= matchedBranch.geofenceRadius;
        }
      }

      // Evaluate Anti-Fraud & Integrity Score (TAS-800: only a real
      // spoofed location is «Fake GPS»; other audit kinds are warnings).
      final integrity = evaluateAttendanceIntegrity(
        checkIn: checkIn,
        // TAS-808: one window per session; a session with no real
        // check-out runs until the next check-in.
        shifts: shiftWindowsFromLogs(logs),
        auditLogs: auditLogs,
        isMockLocation: isMockLocation,
        isVpnUsed: isVpnUsed,
        isInsideGeofence: isInside,
        distanceMeters: distance,
        geofenceRadius: matchedBranch?.geofenceRadius,
      );
      final evidence = integrity.evidenceLog;
      if (evidence != null) {
        device ??= evidence['deviceModel']?.toString();
        ipAddress ??= evidence['ipAddress']?.toString();
        ipIsp ??= evidence['ipIsp']?.toString();
      }
      final bool hasSecurityViolation = integrity.hasFakeGps;
      final int trustScore = integrity.trustScore;
      final String integrityStatus = integrity.status;
      final String? violationReason = _integrityReasonText(integrity, l10n);

      list.add(
        HRAttendanceRecord(
          delegate: d,
          checkInTime: checkIn,
          checkOutTime: checkOut,
          branchName: branch,
          latitude: lat,
          longitude: lng,
          deviceInfo: device,
          deviceUuid: deviceUuid,
          distanceMeters: distance,
          isInsideGeofence: isInside,
          isMockLocation: isMockLocation,
          isVpnUsed: isVpnUsed,
          hasSecurityViolation: hasSecurityViolation,
          violationReason: violationReason,
          trustScore: trustScore,
          integrityStatus: integrityStatus,
          ipAddress: ipAddress,
          ipIsp: ipIsp,
          isOnApprovedLeave: isOnLeave,
          leaveReason: leaveReason,
          leaveType: leaveType,
          isAutoCheckOut: isAutoCheckOut,
          autoCheckOutReason: autoCheckOutReason,
          isMissingCheckOut: isMissingCheckOut,
        ),
      );
    }

    // Sort: Present first, then Departed, then on approved leave, then Absent
    list.sort((a, b) {
      if (a.isPresent && !b.isPresent) return -1;
      if (!a.isPresent && b.isPresent) return 1;
      if (a.isDeparted && !b.isDeparted) return -1;
      if (!a.isDeparted && b.isDeparted) return 1;
      if (a.isOnLeave && !b.isOnLeave) return -1;
      if (!a.isOnLeave && b.isOnLeave) return 1;
      return a.delegate.fullName.compareTo(b.delegate.fullName);
    });

    return (records: list, branchNames: branchNames);
  }

  /// Same state/filters as the mobile UI; setters mirror its existing
  /// handlers exactly (date changes refetch; chain resets an invalid branch).
  HRAttendanceViewData _viewData() => HRAttendanceViewData(
    isLoading: _isLoading,
    errorMessage: _errorText,
    selectedDate: _selectedDate,
    recordsDay: _recordsDay,
    isToday: _isSameDay(_selectedDate, DateTime.now()),
    statusFilter: _statusFilter,
    selectedChain: _selectedChain,
    selectedBranch: _selectedBranch,
    chains: _availableChains,
    branches: _cascadingAvailableBranches,
    records: _filteredRecords,
    searchController: _searchController,
    onSearchChanged: () => setState(() {}),
    onDateChanged: (d) {
      setState(() => _selectedDate = d);
      _fetchAttendanceForSelectedDate();
    },
    onStatusChanged: (v) => setState(() => _statusFilter = v),
    onChainChanged: (val) {
      setState(() {
        _selectedChain = val;
        if (_selectedBranch != 'all') {
          final validBranches = _cascadingAvailableBranches;
          if (!validBranches.contains(_selectedBranch)) {
            _selectedBranch = 'all';
          }
        }
      });
    },
    onBranchChanged: (val) => setState(() => _selectedBranch = val),
    onRefresh: _fetchAttendanceForSelectedDate,
    allRecords: _records,
    branchesByName: _branchesByName,
    onReload: _loadInitialData,
    scopedRecords: _scopedRecords,
    onExportDaily: _exportDailyToExcel,
    onExportMonthly: _exportMonthlyConsolidatedToExcel,
    onSecurityDetails: (r) => _showTrustScoreDialog(context, r),
    onInspectGeofence: (r) => _showGeofenceInspectionDialog(context, r),
    onOpenMap: (r) => _openGoogleMaps(r.latitude!, r.longitude!),
    onCall: (r) => _callPhone(r.delegate.phoneNumber),
    onWhatsApp: (r) => _openWhatsApp(r.delegate.phoneNumber),
  );

  /// The records of the selected chain and branch, for the status counts.
  List<HRAttendanceRecord> get _scopedRecords => _records.where((record) {
    if (_selectedChain != 'all') {
      final matchesOrg =
          record.delegate.organizationName == _selectedChain ||
          record.delegate.allOrganizationNames.contains(_selectedChain);
      final branchObj =
          _branchesByName[(record.branchName ?? '').trim().toLowerCase()];
      final matchesBranchOrg = branchObj?.organizationName == _selectedChain;
      if (!matchesOrg && !matchesBranchOrg) return false;
    }
    if (_selectedBranch != 'all' && record.branchName != _selectedBranch) {
      return false;
    }
    return true;
  }).toList();

  List<HRAttendanceRecord> get _filteredRecords {
    final query = _searchController.text.trim().toLowerCase();
    return _records.where((record) {
      // 1. Search Query
      if (query.isNotEmpty) {
        final matchesName = record.delegate.fullName.toLowerCase().contains(
          query,
        );
        final matchesPhone = record.delegate.phoneNumber.contains(query);
        final matchesBranch =
            record.branchName?.toLowerCase().contains(query) ?? false;
        if (!matchesName && !matchesPhone && !matchesBranch) return false;
      }

      // 2. Status Filter
      if (_statusFilter == 'present' && !record.isPresent) return false;
      if (_statusFilter == 'departed' && !record.isDeparted) return false;
      if (_statusFilter == 'leave' && !record.isOnLeave) return false;
      if (_statusFilter == 'absent' && (!record.isAbsent || record.isOnLeave))
        return false;
      if (_statusFilter == 'violation' &&
          record.integrityStatus != 'violation') {
        return false;
      }
      if (_statusFilter == 'warning' && record.integrityStatus != 'warning') {
        return false;
      }

      // 3. Chain Filter (السلسلة)
      if (_selectedChain != 'all') {
        final matchesOrg =
            record.delegate.organizationName == _selectedChain ||
            record.delegate.allOrganizationNames.contains(_selectedChain);
        final branchObj =
            _branchesByName[(record.branchName ?? '').trim().toLowerCase()];
        final matchesBranchOrg = branchObj?.organizationName == _selectedChain;
        if (!matchesOrg && !matchesBranchOrg) return false;
      }

      // 4. Branch Filter (الفرع)
      if (_selectedBranch != 'all' && record.branchName != _selectedBranch) {
        return false;
      }

      return true;
    }).toList();
  }

  // ── 1. تصدير كشف الحضور اليومي إلى Excel ──
  Future<void> _exportDailyToExcel() async {
    final filtered = _filteredRecords;
    if (filtered.isEmpty) {
      showTashilSnackBar(context, _l10n.hrAttNoRecordsToExport);
      return;
    }

    final l10n = _l10n;
    try {
      final recordsDay = _recordsDay ?? _selectedDate;
      final dateStr = DateFormat('yyyy-MM-dd').format(recordsDay);
      final csvHeader = '\uFEFF${l10n.hrAttDailyCsvHeader}\n';

      final csvRows = filtered
          .map((r) {
            final name = r.delegate.fullName.replaceAll(',', ' ');
            final phone = r.delegate.phoneNumber;
            // TAS-576: a session carried over from the day before shows its date.
            final checkIn = r.checkInTime != null
                ? DateFormat(
                    sameDay(r.checkInTime!, recordsDay)
                        ? 'HH:mm:ss'
                        : 'yyyy-MM-dd HH:mm:ss',
                  ).format(r.checkInTime!)
                : l10n.hrAttNotRecorded;
            final checkOut = r.checkOutTime != null
                ? DateFormat('HH:mm:ss').format(r.checkOutTime!)
                : l10n.hrAttNotCheckedOut;
            final duration = r.formattedDurationIn(l10n).replaceAll(',', ' ');
            final branch = (r.branchName ?? l10n.unspecifiedBranch).replaceAll(
              ',',
              ' ',
            );

            final trustScoreStr = '${r.trustScore}%';
            String integrityStatusStr = l10n.hrAttNotRecorded;
            if (r.integrityStatus == 'trusted') {
              integrityStatusStr = l10n.hrAttIntegrityTrusted;
            } else if (r.integrityStatus == 'warning') {
              integrityStatusStr = l10n.hrAttIntegrityWarning;
            } else if (r.integrityStatus == 'violation') {
              integrityStatusStr = l10n.hrAttIntegrityViolation;
            }

            final fakeGpsStr = (r.isMockLocation || r.hasSecurityViolation)
                ? l10n.hrAttFakeGpsDetected
                : l10n.hrAttClean;
            final vpnStr = r.isVpnUsed
                ? l10n.hrAttVpnDetected
                : l10n.hrAttClean;

            String geofence = l10n.hrAttNotAvailable;
            if (r.isInsideGeofence == true) {
              geofence = l10n.hrAttInsideZone;
            } else if (r.isInsideGeofence == false) {
              geofence = l10n.hrAttOutsideZone;
            }

            final distance = r.distanceMeters != null
                ? l10n.hrAttMetersShort(r.distanceMeters!.toStringAsFixed(1))
                : '-';

            String status = l10n.hrAttAbsent;
            if (r.isPresent) {
              status = l10n.hrAttPresentNow;
            } else if (r.isDeparted) {
              status = l10n.hrAttDeparted;
            } else if (r.isOnLeave) {
              status = l10n.hrAttOnLeaveType(r.formattedLeaveTypeIn(l10n));
            }

            final device = (r.deviceInfo ?? '-').replaceAll(',', ' ');
            final uuid = (r.deviceUuid ?? r.delegate.boundDeviceId ?? '-')
                .replaceAll(',', ' ');

            return '$name,$phone,$dateStr,$checkIn,$checkOut,$duration,$branch,$trustScoreStr,$integrityStatusStr,$fakeGpsStr,$vpnStr,$geofence,$distance,$status,$device,$uuid';
          })
          .join('\n');

      final csvContent = '$csvHeader$csvRows';
      final nowStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final fileName = 'hr_attendance_daily_${dateStr}_$nowStr.csv';

      await FileDownloadHelper.downloadString(
        content: csvContent,
        fileName: fileName,
        mimeType: 'text/csv;charset=utf-8',
        shareText: l10n.hrAttDailyShareText(
          widget.hrDelegate.companyName,
          dateStr,
        ),
      );

      if (mounted) {
        showTashilSnackBar(context, l10n.hrAttDailyExported);
      }
    } catch (e) {
      if (mounted) {
        showTashilSnackBar(context, l10n.hrAttDailyExportFailed('$e'));
      }
    }
  }

  // ── 2. تصدير التقرير الشهري التجميعي للشركة إلى Excel ──
  Future<void> _exportMonthlyConsolidatedToExcel() async {
    final l10n = _l10n;
    try {
      showTashilSnackBar(context, l10n.hrAttMonthlyPreparing);

      final monthStart = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        1,
        0,
        0,
        0,
      );
      final nextMonth = DateTime(
        _selectedDate.year,
        _selectedDate.month + 1,
        1,
      );
      final monthEnd = nextMonth.subtract(const Duration(seconds: 1));

      // جلب جميع سجلات الحضور الخاصة بشركة الـ HR خلال الشهر
      final query = await AttendanceReadWindow.month(monthStart)
          .applyTo(
            FirebaseFirestore.instance
                .collection(kAttendanceCollection)
                .where('companyId', isEqualTo: widget.hrDelegate.companyUID),
          )
          .get();

      // خريطة تجميع إحصائيات كل مندوب
      final Map<String, Map<String, dynamic>> delegateStats = {};

      for (final d in _companyDelegates) {
        delegateStats[d.uid] = {
          'delegate': d,
          'attendedDates': <String>{},
          'departedDates': <String>{},
          'totalMinutes': 0,
          'geofenceViolations': 0,
          'insideGeofenceCount': 0,
        };
      }

      final Map<String, Map<String, List<Map<String, dynamic>>>>
      logsByDelegateAndDate = {};

      for (final doc in query.docs) {
        final data = doc.data();
        final ts = data['timestamp'];
        if (ts is Timestamp) {
          final date = ts.toDate();
          if (date.isBefore(monthStart) || date.isAfter(monthEnd)) {
            continue;
          }
          final delegateId = (data['delegateId'] ?? data['userId'] ?? '')
              .toString();
          if (delegateId.isEmpty || !delegateStats.containsKey(delegateId)) {
            continue;
          }

          final dateKey = DateFormat('yyyy-MM-dd').format(date);
          logsByDelegateAndDate
              .putIfAbsent(delegateId, () => {})
              .putIfAbsent(dateKey, () => [])
              .add(data);
        }
      }

      // حساب الساعات اليومية والمخالفات لكل مندوب
      for (final entry in logsByDelegateAndDate.entries) {
        final delegateId = entry.key;
        final datesMap = entry.value;
        final stats = delegateStats[delegateId]!;

        for (final dateEntry in datesMap.entries) {
          final dateKey = dateEntry.key;
          final logs = dateEntry.value;

          DateTime? inTime;
          DateTime? outTime;
          double? lat;
          double? lng;
          String? bName;

          for (final log in logs) {
            final type = (log['type'] ?? '').toString();
            final ts = log['timestamp'];
            DateTime? t;
            if (ts is Timestamp) t = ts.toDate();

            if (type == 'check_in') {
              if (inTime == null || (t != null && t.isBefore(inTime))) {
                inTime = t;
                bName = log['branchName']?.toString();
                final loc = log['location'];
                if (loc is Map) {
                  lat = (loc['latitude'] as num?)?.toDouble();
                  lng = (loc['longitude'] as num?)?.toDouble();
                }
              }
            } else if (type == 'check_out') {
              if (outTime == null || (t != null && t.isAfter(outTime))) {
                outTime = t;
              }
            }
          }

          if (inTime != null) {
            (stats['attendedDates'] as Set<String>).add(dateKey);

            if (outTime != null) {
              (stats['departedDates'] as Set<String>).add(dateKey);
              final diff = outTime.difference(inTime).inMinutes;
              if (diff > 0) {
                stats['totalMinutes'] = (stats['totalMinutes'] as int) + diff;
              }
            }

            // التحقق من النطاق الجغرافي
            if (lat != null && lng != null && bName != null) {
              final matched = _branchesByName[bName.toLowerCase().trim()];
              if (matched != null && matched.latitude != 0.0) {
                final dMeters = Geolocator.distanceBetween(
                  lat,
                  lng,
                  matched.latitude,
                  matched.longitude,
                );
                if (dMeters <= matched.geofenceRadius) {
                  stats['insideGeofenceCount'] =
                      (stats['insideGeofenceCount'] as int) + 1;
                } else {
                  stats['geofenceViolations'] =
                      (stats['geofenceViolations'] as int) + 1;
                }
              }
            }
          }
        }
      }

      final now = DateTime.now();
      final isCurrentMonth =
          _selectedDate.year == now.year && _selectedDate.month == now.month;
      final activeDaysInMonth = isCurrentMonth
          ? now.day
          : nextMonth.subtract(const Duration(days: 1)).day;

      final monthStr = DateFormat('yyyy-MM').format(_selectedDate);
      final csvHeader = '\uFEFF${l10n.hrAttMonthlyCsvHeader}\n';

      final csvRows = delegateStats.values
          .map((s) {
            final d = s['delegate'] as Delegate;
            final name = d.fullName.replaceAll(',', ' ');
            final phone = d.phoneNumber;
            final pos = l10n.hrAttDelegatePromoter;
            final attendedCount = (s['attendedDates'] as Set<String>).length;
            final departedCount = (s['departedDates'] as Set<String>).length;
            final absentCount = (activeDaysInMonth - attendedCount).clamp(
              0,
              activeDaysInMonth,
            );
            final missedCheckouts = (attendedCount - departedCount).clamp(
              0,
              attendedCount,
            );

            final totalMinutes = s['totalMinutes'] as int;
            final totalHours = totalMinutes ~/ 60;
            final remMinutes = totalMinutes % 60;
            final totalDurationStr = l10n.hrAttDurationHm(
              totalHours,
              remMinutes,
            );

            final avgHoursPerDay = attendedCount > 0
                ? (totalMinutes / (attendedCount * 60)).toStringAsFixed(1)
                : '0.0';

            final insideCount = s['insideGeofenceCount'] as int;
            final violations = s['geofenceViolations'] as int;

            return '$name,$phone,$pos,$monthStr,$attendedCount,$absentCount,$totalDurationStr,$avgHoursPerDay,$insideCount,$violations,$missedCheckouts';
          })
          .join('\n');

      final csvContent = '$csvHeader$csvRows';
      final nowStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final fileName = 'hr_monthly_consolidated_${monthStr}_$nowStr.csv';

      await FileDownloadHelper.downloadString(
        content: csvContent,
        fileName: fileName,
        mimeType: 'text/csv;charset=utf-8',
        shareText: l10n.hrAttMonthlyShareText(
          widget.hrDelegate.companyName,
          monthStr,
        ),
      );

      if (mounted) {
        showTashilSnackBar(context, l10n.hrAttMonthlyExported);
      }
    } catch (e) {
      if (mounted) {
        showTashilSnackBar(context, l10n.hrAttMonthlyExportFailed('$e'));
      }
    }
  }

  /// شارة مؤشر النزاهة الرقمية ومكافحة الاحتيال بجانب اسم المندوب
  Widget _buildSecurityBadge(
    HRAttendanceRecord record,
    ColorScheme colorScheme,
  ) {
    if (record.checkInTime == null) return const SizedBox.shrink();

    final status = record.integrityStatus;
    Color color;
    IconData icon;
    String label;
    String tooltipMsg;

    if (status == 'violation') {
      color = HrStatusColors.of(context).danger;
      icon = Icons.gpp_bad_rounded;
      label = _l10n.hrAttBadgeViolation(record.trustScore);
      tooltipMsg = _l10n.hrAttBadgeViolationTooltip(
        record.trustScore,
        record.violationReason ?? 'Fake GPS',
      );
    } else if (status == 'warning') {
      color = HrStatusColors.of(context).warning;
      icon = Icons.warning_amber_rounded;
      label = _l10n.hrAttBadgeWarning(record.trustScore);
      tooltipMsg = _l10n.hrAttBadgeWarningTooltip(
        record.trustScore,
        record.violationReason ?? _l10n.hrAttOutsideSafeZone,
      );
    } else {
      color = HrStatusColors.of(context).success;
      icon = Icons.verified_user_rounded;
      label = _l10n.hrAttBadgeTrusted;
      tooltipMsg = _l10n.hrAttBadgeTrustedTooltip;
    }

    return Tooltip(
      message: tooltipMsg,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(HrRadius.chip),
          onTap: () => _showTrustScoreDialog(context, record),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(HrRadius.chip),
              border: Border.all(color: color.withValues(alpha: 0.4), width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 11, color: color),
                const SizedBox(width: 3.5),
                Text(
                  label,
                  style: HrFont.labelSmallOf(
                    context,
                  )?.copyWith(fontWeight: FontWeight.bold, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// نافذة منبثقة تفاعلية لعرض تفاصيل الفحص الأمني ومؤشر النزاهة الرقمية
  void _showTrustScoreDialog(BuildContext context, HRAttendanceRecord record) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    Color statusColor;
    String statusTitle;
    String statusSubtitle;
    IconData statusIcon;

    if (record.integrityStatus == 'violation') {
      statusColor = HrStatusColors.of(context).danger;
      statusTitle = _l10n.hrAttTrustViolationTitle;
      statusSubtitle = _l10n.hrAttTrustViolationSubtitle;
      statusIcon = Icons.gpp_bad_rounded;
    } else if (record.integrityStatus == 'warning') {
      statusColor = HrStatusColors.of(context).warning;
      statusTitle = _l10n.hrAttTrustWarningTitle;
      statusSubtitle = _l10n.hrAttTrustWarningSubtitle;
      statusIcon = Icons.warning_amber_rounded;
    } else {
      statusColor = HrStatusColors.of(context).success;
      statusTitle = _l10n.hrAttTrustTrustedTitle;
      statusSubtitle = _l10n.hrAttTrustTrustedSubtitle;
      statusIcon = Icons.verified_user_rounded;
    }

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(HrRadius.pill),
          ),
          backgroundColor: colorScheme.surface,
          contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(statusIcon, color: statusColor, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _l10n.hrAttTrustDialogTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _l10n.hrAttDelegateName(record.delegate.fullName),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Trust Score Hero Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          statusColor.withValues(alpha: isDark ? 0.25 : 0.12),
                          statusColor.withValues(alpha: isDark ? 0.10 : 0.04),
                        ],
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                      ),
                      borderRadius: BorderRadius.circular(HrRadius.card),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        // Circular percentage score
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                            border: Border.all(color: statusColor, width: 2.5),
                          ),
                          child: Center(
                            child: Text(
                              '${record.trustScore}%',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    color: statusColor,
                                  ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                statusTitle,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: statusColor,
                                    ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                record.violationReason ?? statusSubtitle,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurface,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),
                  Text(
                    _l10n.hrAttSecurityCheckDetails,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 2. Security Audit Metrics List
                  _buildAuditMetricRow(
                    icon: (record.isMockLocation || record.hasSecurityViolation)
                        ? Icons.location_off_rounded
                        : Icons.verified_user_rounded,
                    iconColor:
                        (record.isMockLocation || record.hasSecurityViolation)
                        ? HrStatusColors.of(context).danger
                        : HrStatusColors.of(context).success,
                    title: _l10n.hrAttFakeGpsAppsTitle,
                    value:
                        (record.isMockLocation || record.hasSecurityViolation)
                        ? _l10n.hrAttFakeGpsDetectedWarn
                        : _l10n.hrAttFakeGpsClean,
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  const SizedBox(height: 8),

                  _buildAuditMetricRow(
                    icon: record.isVpnUsed
                        ? Icons.vpn_lock_rounded
                        : Icons.shield_outlined,
                    iconColor: record.isVpnUsed
                        ? HrStatusColors.of(context).warning
                        : HrStatusColors.of(context).success,
                    title: _l10n.hrAttVpnTitle,
                    value: record.isVpnUsed
                        ? _l10n.hrAttVpnDetectedWarn
                        : _l10n.hrAttVpnClean,
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  const SizedBox(height: 8),

                  _buildAuditMetricRow(
                    icon: Icons.store_rounded,
                    iconColor:
                        (record.distanceMeters != null &&
                            record.distanceMeters! <= 50)
                        ? HrStatusColors.of(context).success
                        : HrStatusColors.of(context).warning,
                    title: _l10n.hrAttDistanceTitle,
                    value: record.distanceMeters != null
                        ? _l10n.hrAttDistanceMetersWithZone(
                            record.distanceMeters!.toStringAsFixed(1),
                            record.distanceMeters! <= 50
                                ? _l10n.hrAttPreciseZone
                                : _l10n.hrAttOutsidePreciseZone,
                          )
                        : _l10n.hrAttNotAvailableF,
                    subtitle: _l10n.hrAttTargetBranchSubtitle(
                      BranchDisplayCache.instance.displayName(
                        record.branchName,
                        fallback: _l10n.unspecifiedBranch,
                      ),
                    ),
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  const SizedBox(height: 8),

                  _buildAuditMetricRow(
                    icon: Icons.phone_android_rounded,
                    iconColor: colorScheme.primary,
                    title: _l10n.hrAttDeviceUuidTitle,
                    value: record.deviceInfo ?? _l10n.hrAttUnknown,
                    subtitle:
                        'UUID: ${record.deviceUuid ?? record.delegate.boundDeviceId ?? _l10n.hrAttNotRegistered}',
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  const SizedBox(height: 8),

                  _buildAuditMetricRow(
                    icon: Icons.network_check_rounded,
                    iconColor: colorScheme.secondary,
                    title: _l10n.hrAttNetworkTitle,
                    value: record.ipAddress?.isNotEmpty == true
                        ? record.ipAddress!
                        : _l10n.hrAttLocalConnection,
                    subtitle: record.ipIsp?.isNotEmpty == true
                        ? _l10n.hrAttIsp(record.ipIsp!)
                        : null,
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  const SizedBox(height: 8),

                  _buildAuditMetricRow(
                    icon: Icons.access_time_rounded,
                    iconColor: colorScheme.outline,
                    title: _l10n.hrAttExactCheckInTime,
                    value: record.checkInTime != null
                        ? DateFormat(
                            'yyyy-MM-dd | hh:mm:ss a',
                            _l10n.localeName,
                          ).format(record.checkInTime!)
                        : _l10n.hrAttNoCheckIn,
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                ],
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(_l10n.closeAction),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(HrRadius.card),
                ),
              ),
              icon: const Icon(Icons.security_rounded, size: 18),
              label: Text(_l10n.hrAttAntiFraudCenter),
              onPressed: () {
                Navigator.pop(dialogCtx);
                if (widget.onNavigateToTab != null) {
                  widget.onNavigateToTab!(5);
                } else {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AntiFraudAuditScreen(
                        delegate: widget.hrDelegate,
                        showAppBar: true,
                        initialTab: 'violations',
                      ),
                    ),
                  );
                }
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildAuditMetricRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String value,
    String? subtitle,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(HrRadius.card),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(HrRadius.chip),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openGoogleMaps(double lat, double lng) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _callPhone(String phone) async {
    if (phone.isEmpty) return;
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _openWhatsApp(String phone) async {
    if (phone.isEmpty) return;
    var cleanPhone = phone.replaceAll(RegExp(r'\D'), '');
    if (cleanPhone.startsWith('0')) {
      cleanPhone = '20${cleanPhone.substring(1)}';
    }
    final uri = Uri.parse('https://wa.me/$cleanPhone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _openGoogleMapsDirections(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&origin=$lat1,$lng1&destination=$lat2,$lng2',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showGeofenceInspectionDialog(
    BuildContext context,
    HRAttendanceRecord record,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final branchName = record.branchName;
    Branch? matchedBranch;
    if (branchName != null && branchName.trim().isNotEmpty) {
      final cleanName = branchName.trim().toLowerCase();
      matchedBranch = _branchesByName[cleanName];
      if (matchedBranch == null) {
        for (final entry in _branchesByName.entries) {
          if (entry.key.contains(cleanName) || cleanName.contains(entry.key)) {
            matchedBranch = entry.value;
            break;
          }
        }
      }
    }

    if (matchedBranch == null &&
        record.latitude != null &&
        record.longitude != null &&
        _branchesByName.isNotEmpty) {
      double minD = double.infinity;
      Branch? closest;
      for (final b in _branchesByName.values) {
        if (b.latitude != 0.0 && b.longitude != 0.0) {
          final d = Geolocator.distanceBetween(
            record.latitude!,
            record.longitude!,
            b.latitude,
            b.longitude,
          );
          if (d < minD) {
            minD = d;
            closest = b;
          }
        }
      }
      if (closest != null && minD <= 500.0) {
        matchedBranch = closest;
      }
    }

    final Color statusColor;
    final IconData statusIcon;
    final String statusTitle;
    final String statusSubtitle;

    if (record.isInsideGeofence == true) {
      statusColor = HrStatusColors.of(context).success;
      statusIcon = Icons.verified_user_rounded;
      statusTitle = _l10n.hrAttGeoInsideTitle;
      statusSubtitle = _l10n.hrAttGeoInsideBody(
        record.distanceMeters?.toStringAsFixed(1) ?? '—',
        matchedBranch?.geofenceRadius.toInt() ?? 100,
      );
    } else if (record.isInsideGeofence == false) {
      statusColor = HrStatusColors.of(context).danger;
      statusIcon = Icons.warning_amber_rounded;
      statusTitle = _l10n.hrAttGeoOutsideTitle;
      statusSubtitle = _l10n.hrAttGeoOutsideBody(
        record.distanceMeters?.toStringAsFixed(1) ?? '—',
        matchedBranch?.geofenceRadius.toInt() ?? 100,
      );
    } else if (record.latitude != null && record.longitude != null) {
      statusColor = colorScheme.primary;
      statusIcon = Icons.location_on_rounded;
      statusTitle = _l10n.hrAttGeoCoordsTitle;
      statusSubtitle = _l10n.hrAttGeoCoordsBody;
    } else {
      statusColor = colorScheme.outline;
      statusIcon = Icons.location_off_outlined;
      statusTitle = _l10n.hrAttGeoNoCoordsTitle;
      statusSubtitle = record.checkInTime != null
          ? _l10n.hrAttGeoNoCoordsCheckedIn
          : _l10n.hrAttGeoNotCheckedIn;
    }

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(HrRadius.pill),
          ),
          backgroundColor: colorScheme.surface,
          contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(statusIcon, color: statusColor, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _l10n.hrAttGeoDialogTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _l10n.hrAttDelegateName(record.delegate.fullName),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Status Banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          statusColor.withValues(alpha: isDark ? 0.25 : 0.12),
                          statusColor.withValues(alpha: isDark ? 0.10 : 0.04),
                        ],
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                      ),
                      borderRadius: BorderRadius.circular(HrRadius.card),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          statusTitle,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          statusSubtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurface,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),
                  Text(
                    _l10n.hrAttGeoDetails,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Branch Info
                  _buildAuditMetricRow(
                    icon: Icons.store_rounded,
                    iconColor: colorScheme.primary,
                    title: _l10n.hrAttTargetBranch,
                    value: BranchDisplayCache.instance.displayName(
                      branchName,
                      fallback: _l10n.unspecifiedBranch,
                    ),
                    subtitle:
                        (matchedBranch != null && matchedBranch.latitude != 0.0)
                        ? _l10n.hrAttBranchCoords(
                            matchedBranch.latitude.toStringAsFixed(6),
                            matchedBranch.longitude.toStringAsFixed(6),
                            matchedBranch.geofenceRadius.toInt(),
                          )
                        : _l10n.hrAttNoBranchCoords,
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  const SizedBox(height: 8),

                  // Delegate Location Info
                  _buildAuditMetricRow(
                    icon: Icons.my_location_rounded,
                    iconColor: record.latitude != null
                        ? colorScheme.secondary
                        : colorScheme.outline,
                    title: _l10n.hrAttDelegateLocationTitle,
                    value: (record.latitude != null && record.longitude != null)
                        ? '${record.latitude!.toStringAsFixed(6)}, ${record.longitude!.toStringAsFixed(6)}'
                        : _l10n.hrAttNotAvailable,
                    subtitle: record.distanceMeters != null
                        ? _l10n.hrAttDistanceFromBranch(
                            record.distanceMeters!.toStringAsFixed(1),
                          )
                        : null,
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  const SizedBox(height: 8),

                  // Check In Time
                  _buildAuditMetricRow(
                    icon: Icons.access_time_rounded,
                    iconColor: colorScheme.outline,
                    title: _l10n.hrAttCheckInTimeTitle,
                    value: record.checkInTime != null
                        ? DateFormat(
                            'yyyy-MM-dd | hh:mm:ss a',
                            _l10n.localeName,
                          ).format(record.checkInTime!)
                        : _l10n.hrAttNoCheckIn,
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  const SizedBox(height: 8),

                  // Device Info
                  _buildAuditMetricRow(
                    icon: Icons.phone_android_rounded,
                    iconColor: colorScheme.onSurfaceVariant,
                    title: _l10n.hrAttDeviceInfo,
                    value: record.deviceInfo ?? _l10n.hrAttUnknown,
                    subtitle: record.deviceUuid != null
                        ? _l10n.hrAttDeviceId(record.deviceUuid!)
                        : null,
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                ],
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(_l10n.closeAction),
            ),
            if (record.latitude != null &&
                record.longitude != null &&
                matchedBranch != null &&
                matchedBranch.latitude != 0.0)
              OutlinedButton.icon(
                icon: const Icon(Icons.directions_rounded, size: 18),
                label: Text(_l10n.hrAttWalkingRoute),
                onPressed: () {
                  _openGoogleMapsDirections(
                    record.latitude!,
                    record.longitude!,
                    matchedBranch!.latitude,
                    matchedBranch.longitude,
                  );
                },
              ),
            if (record.latitude != null && record.longitude != null)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(HrRadius.card),
                  ),
                ),
                icon: const Icon(Icons.map_rounded, size: 18),
                label: Text(_l10n.hrAttViewOnGoogleMaps),
                onPressed: () {
                  _openGoogleMaps(record.latitude!, record.longitude!);
                },
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewBuilder = widget.viewBuilder;
    if (viewBuilder != null) return viewBuilder(context, _viewData());
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final screenWidth = MediaQuery.of(context).size.width;
    final isWideScreen = screenWidth >= 900;
    final isDesktop = screenWidth >= 1050;

    // Base records scoped to selected Chain and Branch for the KPI counts
    final baseRecords = _scopedRecords;

    final totalCount = baseRecords.length;
    final presentCount = baseRecords.where((r) => r.isPresent).length;
    final departedCount = baseRecords.where((r) => r.isDeparted).length;
    final absentCount = baseRecords
        .where((r) => r.isAbsent && !r.isOnLeave)
        .length;
    final onLeaveCount = baseRecords.where((r) => r.isOnLeave).length;
    final violationCount = baseRecords
        .where((r) => r.integrityStatus == 'violation')
        .length;

    final isToday = _isSameDay(_selectedDate, DateTime.now());
    final filtered = _filteredRecords;

    return RefreshIndicator(
      onRefresh: _fetchAttendanceForSelectedDate,
      child: Column(
        children: [
          // ── Top Header Section (KPI Cards + Date Card) ──
          if (isWideScreen) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildKpiCard(
                      title: _l10n.hrAttTotal,
                      count: totalCount,
                      icon: Icons.people_alt_rounded,
                      color: colorScheme.primary,
                      theme: theme,
                      isSelected: _statusFilter == 'all',
                      onTap: () => setState(() => _statusFilter = 'all'),
                      isWide: true,
                      flex: 2,
                    ),
                    const SizedBox(width: 8),
                    _buildKpiCard(
                      title: _l10n.hrAttPresentNow,
                      count: presentCount,
                      icon: Icons.check_circle_rounded,
                      color: HrStatusColors.of(context).success,
                      theme: theme,
                      isSelected: _statusFilter == 'present',
                      onTap: () => setState(() => _statusFilter = 'present'),
                      isWide: true,
                      flex: 2,
                    ),
                    const SizedBox(width: 8),
                    _buildKpiCard(
                      title: _l10n.hrAttDeparted,
                      count: departedCount,
                      icon: Icons.timelapse_rounded,
                      color: HrStatusColors.of(context).info,
                      theme: theme,
                      isSelected: _statusFilter == 'departed',
                      onTap: () => setState(() => _statusFilter = 'departed'),
                      isWide: true,
                      flex: 2,
                    ),
                    if (onLeaveCount > 0) ...[
                      const SizedBox(width: 8),
                      _buildKpiCard(
                        title: _l10n.hrAttLeaveApproved,
                        count: onLeaveCount,
                        icon: Icons.event_available_rounded,
                        color: HrStatusColors.of(context).info,
                        theme: theme,
                        isSelected: _statusFilter == 'leave',
                        onTap: () => setState(() => _statusFilter = 'leave'),
                        isWide: true,
                        flex: 2,
                      ),
                    ],
                    const SizedBox(width: 8),
                    _buildKpiCard(
                      title: _l10n.hrAttNotAttended,
                      count: absentCount,
                      icon: Icons.cancel_outlined,
                      color: colorScheme.outline,
                      theme: theme,
                      isSelected: _statusFilter == 'absent',
                      onTap: () => setState(() => _statusFilter = 'absent'),
                      isWide: true,
                      flex: 2,
                    ),
                    if (violationCount > 0) ...[
                      const SizedBox(width: 8),
                      _buildKpiCard(
                        title: _l10n.hrAttSecurityViolations,
                        count: violationCount,
                        icon: Icons.gpp_bad_rounded,
                        color: HrStatusColors.of(context).danger,
                        theme: theme,
                        isSelected: _statusFilter == 'violation',
                        onTap: () =>
                            setState(() => _statusFilter = 'violation'),
                        isWide: true,
                        flex: 2,
                      ),
                    ],
                    const SizedBox(width: 8),
                    // Date Card (Formatted identically to KPI Cards)
                    _buildDateCard(
                      theme,
                      colorScheme,
                      isToday,
                      isWide: true,
                      flex: 3,
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            // ── Mobile Header & Controls (Reorganized per User Flow) ──

            // 1. Sleek Compact Date Header Bar (شريط ترويسة التاريخ المدمج النحيف)
            _buildMobileDateHeaderBar(theme, colorScheme, isToday),

            // 2. The Interactive KPI Cards in Row (الأربع/خمس كروت تفاعلية للفلترة)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Row(
                children: [
                  _buildKpiCard(
                    title: _l10n.hrAttTotal,
                    count: totalCount,
                    icon: Icons.people_alt_rounded,
                    color: colorScheme.primary,
                    theme: theme,
                    isSelected: _statusFilter == 'all',
                    onTap: () => setState(() => _statusFilter = 'all'),
                    isWide: false,
                  ),
                  const SizedBox(width: 6),
                  _buildKpiCard(
                    title: _l10n.hrAttPresentNow,
                    count: presentCount,
                    icon: Icons.check_circle_rounded,
                    color: HrStatusColors.of(context).success,
                    theme: theme,
                    isSelected: _statusFilter == 'present',
                    onTap: () => setState(() => _statusFilter = 'present'),
                    isWide: false,
                  ),
                  const SizedBox(width: 6),
                  _buildKpiCard(
                    title: _l10n.hrAttDeparted,
                    count: departedCount,
                    icon: Icons.timelapse_rounded,
                    color: HrStatusColors.of(context).info,
                    theme: theme,
                    isSelected: _statusFilter == 'departed',
                    onTap: () => setState(() => _statusFilter = 'departed'),
                    isWide: false,
                  ),
                  if (onLeaveCount > 0) ...[
                    const SizedBox(width: 6),
                    _buildKpiCard(
                      title: _l10n.hrAttLeaves,
                      count: onLeaveCount,
                      icon: Icons.event_available_rounded,
                      color: HrStatusColors.of(context).info,
                      theme: theme,
                      isSelected: _statusFilter == 'leave',
                      onTap: () => setState(() => _statusFilter = 'leave'),
                      isWide: false,
                    ),
                  ],
                  const SizedBox(width: 6),
                  _buildKpiCard(
                    title: _l10n.hrAttNotAttended,
                    count: absentCount,
                    icon: Icons.cancel_outlined,
                    color: colorScheme.outline,
                    theme: theme,
                    isSelected: _statusFilter == 'absent',
                    onTap: () => setState(() => _statusFilter = 'absent'),
                    isWide: false,
                  ),
                  if (violationCount > 0) ...[
                    const SizedBox(width: 6),
                    _buildKpiCard(
                      title: _l10n.hrAttViolations,
                      count: violationCount,
                      icon: Icons.gpp_bad_rounded,
                      color: HrStatusColors.of(context).danger,
                      theme: theme,
                      isSelected: _statusFilter == 'violation',
                      onTap: () => setState(() => _statusFilter = 'violation'),
                      isWide: false,
                    ),
                  ],
                ],
              ),
            ),
          ],

          // ── Search, Chain, Branch & Controls ──
          if (isDesktop) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  SizedBox(width: 260, child: _buildSearchBar(colorScheme)),
                  if (_availableChains.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    _buildChainSelector(theme, colorScheme),
                  ],
                  if (_availableBranches.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    _buildBranchSelector(theme, colorScheme),
                  ],
                  const Spacer(),
                  _buildExportMenuButton(colorScheme, isWide: true),
                  const SizedBox(width: 8),
                  _buildViewModeToggle(colorScheme),
                ],
              ),
            ),
          ] else ...[
            // Mobile Controls:
            // Row 1: Chain & Branch Selectors (side by side, 50% width each)
            if (_availableChains.isNotEmpty || _availableBranches.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    if (_availableChains.isNotEmpty)
                      Expanded(
                        child: _buildChainSelector(
                          theme,
                          colorScheme,
                          isFullWidth: true,
                        ),
                      ),
                    if (_availableChains.isNotEmpty &&
                        _availableBranches.isNotEmpty)
                      const SizedBox(width: 8),
                    if (_availableBranches.isNotEmpty)
                      Expanded(
                        child: _buildBranchSelector(
                          theme,
                          colorScheme,
                          isFullWidth: true,
                        ),
                      ),
                  ],
                ),
              ),

            // Row 2: Search Bar + View Mode Toggle + Export Button (Single Row)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  Expanded(child: _buildSearchBar(colorScheme)),
                  const SizedBox(width: 8),
                  _buildViewModeToggle(colorScheme),
                  const SizedBox(width: 8),
                  _buildExportMenuButton(colorScheme, isWide: false),
                ],
              ),
            ),
          ],

          const Divider(height: 1),

          // ── Attendance List ──
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorText != null
                ? Center(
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
                          _errorText!,
                          style: TextStyle(color: colorScheme.error),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.tonal(
                          onPressed: _loadInitialData,
                          child: Text(_l10n.retry),
                        ),
                      ],
                    ),
                  )
                : filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.event_busy_rounded,
                          size: 56,
                          color: colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _l10n.hrAttNoMatchingRecords,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )
                : _isTableView
                ? _buildTableView(filtered, theme, colorScheme)
                : LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >
                          kHrAttendanceCardsGridMinWidth) {
                        // Fixed column count from the width so
                        // every cell has the same width and the
                        // rows line up (TAS-147).
                        final columns = hrAttendanceCardColumns(
                          constraints.maxWidth -
                              2 * kHrAttendanceCardsGridPadding,
                        );
                        return GridView.builder(
                          key: const Key('hr_attendance_cards_grid'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: kHrAttendanceCardsGridPadding,
                            vertical: 12,
                          ),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                mainAxisExtent: kHrAttendanceCardHeight,
                                crossAxisSpacing: kHrAttendanceCardsGridSpacing,
                                mainAxisSpacing: kHrAttendanceCardsGridSpacing,
                              ),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            return _buildAttendanceCard(
                              filtered[index],
                              theme,
                              colorScheme,
                            );
                          },
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        itemCount: filtered.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          return _buildAttendanceCard(
                            filtered[index],
                            theme,
                            colorScheme,
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// Attendance table on the shared HR table (TAS-115): 12px card, 56px
  /// header, 64px rows, status chips; scrolls sideways when narrow.
  Widget _buildTableView(
    List<HRAttendanceRecord> records,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: HrTableCard(
        key: const Key('hr_attendance_table'),
        minWidth: kHrAttendanceTableMinWidth,
        horizontalController: _hScrollCtrl,
        builder: (context, width) => Column(
          children: [
            HrTableHeader(
              columns: hrAttendanceTableColumnsOf(_l10n),
              keyPrefix: 'hr_attendance_header_',
            ),
            Expanded(
              child: ListView.separated(
                controller: _vScrollCtrl,
                itemCount: records.length,
                separatorBuilder: (context, index) => const HrTableDivider(),
                itemBuilder: (context, index) {
                  final record = records[index];
                  return _HRAttendanceTableRowItem(
                    key: ValueKey('row_${record.delegate.uid}_$index'),
                    record: record,
                    theme: theme,
                    colorScheme: colorScheme,
                    branchesByName: _branchesByName,
                    hrDelegate: widget.hrDelegate,
                    selectedDate: _recordsDay ?? _selectedDate,
                    securityBadgeBuilder: _buildSecurityBadge,
                    onCallPhone: _callPhone,
                    onOpenWhatsApp: _openWhatsApp,
                    onOpenGoogleMaps: _openGoogleMaps,
                    onInspectGeofence: (rec) =>
                        _showGeofenceInspectionDialog(context, rec),
                    onTap: () {
                      openHrDelegateAttendanceDetail(
                        context,
                        delegate: record.delegate,
                        initialMonth: _selectedDate,
                        branchesByName: _branchesByName,
                        hrDelegate: widget.hrDelegate,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiCard({
    required String title,
    required int count,
    required IconData icon,
    required Color color,
    required ThemeData theme,
    required bool isSelected,
    required VoidCallback onTap,
    bool isWide = false,
    int flex = 2,
  }) {
    final colorScheme = theme.colorScheme;
    // TAS-185 (web) and TAS-602 (mobile): the selected card uses the primary
    // container on every platform; a status colour never tints the card, it
    // stays on the number only (zero is neutral). The icon is primary /
    // onPrimary like every icon on a card (TAS-384).
    final selected = HrSelectedCardColors.of(colorScheme);
    final selectedBg = selected.background;
    final selectedAccent = selected.accent;
    final selectedFg = selected.foreground;
    final valueColor = count == 0 ? colorScheme.onSurfaceVariant : color;
    return Expanded(
      flex: flex,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(HrRadius.card),
          child: AnimatedContainer(
            duration: AppMotionDurations.short3, // 150ms M3 Token
            curve: AppMotionCurves.standard,
            height: isWide ? 74 : 64,
            padding: EdgeInsets.symmetric(
              vertical: isWide ? 8 : 4,
              horizontal: isWide ? 8 : 4,
            ),
            decoration: BoxDecoration(
              color: isSelected ? selectedBg : colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(HrRadius.card),
              border: Border.all(
                color: isSelected
                    ? selectedAccent
                    : colorScheme.surfaceContainerHigh,
                width: isSelected ? 2.0 : 1.0,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3.5),
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        icon,
                        size: isWide ? 13 : 11,
                        color: colorScheme.onPrimary,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _kpiLabelStyle(theme, isWide)?.copyWith(
                          color: isSelected
                              ? selectedFg
                              : colorScheme.onSurfaceVariant,
                          fontWeight: isSelected
                              ? FontWeight.w900
                              : FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    '$count',
                    style:
                        (isWide
                                ? theme.textTheme.titleLarge
                                : theme.textTheme.titleMedium)
                            ?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: valueColor,
                            ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileDateHeaderBar(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isToday,
  ) {
    final dateStr = _dayLabel(_selectedDate);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(HrRadius.card),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          // السهم الأيمن: اليوم السابق في RTL
          InkWell(
            onTap: () {
              setState(() {
                _selectedDate = _selectedDate.subtract(const Duration(days: 1));
              });
              _fetchAttendanceForSelectedDate();
            },
            borderRadius: BorderRadius.circular(HrRadius.chip),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: colorScheme.onSurfaceVariant,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),

          const Spacer(),

          // نص وأيقونة التاريخ التفاعلية
          InkWell(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _selectedDate,
                firstDate: DateTime(2023),
                lastDate: DateTime.now().add(const Duration(days: 7)),
              );
              if (picked != null && !_isSameDay(picked, _selectedDate)) {
                setState(() => _selectedDate = picked);
                _fetchAttendanceForSelectedDate();
              }
            },
            borderRadius: BorderRadius.circular(HrRadius.chip),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_month_rounded,
                    size: 16,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    dateStr,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.expand_more_rounded,
                    size: 16,
                    color: colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),

          if (!isToday) ...[
            const SizedBox(width: 6),
            InkWell(
              onTap: () {
                setState(() => _selectedDate = DateTime.now());
                _fetchAttendanceForSelectedDate();
              },
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _l10n.today,
                  style: HrFont.labelSmallOf(context)?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ),
          ],

          const Spacer(),

          // السهم الأيسر: اليوم التالي في RTL
          InkWell(
            onTap: isToday
                ? null
                : () {
                    setState(() {
                      _selectedDate = _selectedDate.add(
                        const Duration(days: 1),
                      );
                    });
                    _fetchAttendanceForSelectedDate();
                  },
            borderRadius: BorderRadius.circular(HrRadius.chip),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.chevron_left_rounded,
                size: 22,
                color: isToday
                    ? colorScheme.outlineVariant.withValues(alpha: 0.35)
                    : colorScheme.onSurfaceVariant,
                textDirection: TextDirection.ltr,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Title size of the date card and the KPI cards (TAS-163): never below
  /// 12 on the web; mobile keeps M3 labelSmall on narrow screens.
  static TextStyle? _kpiLabelStyle(ThemeData theme, bool isWide) =>
      isWide || WebRuntimePolicy.isWeb
      ? theme.textTheme.labelMedium
      : theme.textTheme.labelSmall;

  Widget _buildDateCard(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isToday, {
    bool isWide = true,
    int flex = 3,
    bool isFullWidth = false,
  }) {
    final dateStr = _dayLabel(_selectedDate);

    final cardContent = Container(
      height: isWide ? 74 : 64,
      padding: EdgeInsets.symmetric(
        vertical: isWide ? 8 : 4,
        horizontal: isWide ? 8 : 4,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(HrRadius.card),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
          width: 1.0,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Top: Icon + Title + Quick 'اليوم' badge
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(3.5),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.calendar_month_rounded,
                  size: isWide ? 13 : 11,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                _l10n.dateField,
                style: _kpiLabelStyle(theme, isWide)?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (!isToday) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: () {
                    setState(() => _selectedDate = DateTime.now());
                    _fetchAttendanceForSelectedDate();
                  },
                  borderRadius: BorderRadius.circular(HrRadius.chip),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(HrRadius.chip),
                    ),
                    child: Text(
                      _l10n.today,
                      style: HrFont.labelSmallOf(context)?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 3),

          // Bottom: Navigation Chevrons + Clickable Date text
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Chevron Previous Day (Right chevron in RTL)
              InkWell(
                onTap: () {
                  setState(() {
                    _selectedDate = _selectedDate.subtract(
                      const Duration(days: 1),
                    );
                  });
                  _fetchAttendanceForSelectedDate();
                },
                borderRadius: BorderRadius.circular(HrRadius.chip),
                child: Padding(
                  padding: const EdgeInsets.all(1.5),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: isWide ? 20 : 18,
                    color: colorScheme.onSurfaceVariant,
                    textDirection: TextDirection.ltr,
                  ),
                ),
              ),
              const SizedBox(width: 2),

              // Date Text (Tap to open DatePicker)
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(HrRadius.chip),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  child: Tooltip(
                    message: _l10n.hrAttPickAnotherDate,
                    child: Text(
                      dateStr,
                      // Was 14 / 12 (TAS-602 review): titleSmall / labelMedium.
                      style:
                          (isWide
                                  ? theme.textTheme.titleSmall
                                  : theme.textTheme.labelMedium)
                              ?.copyWith(
                                fontWeight: FontWeight.w900,
                                color: colorScheme.primary,
                              ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),

              // Chevron Next Day (Left chevron in RTL)
              InkWell(
                onTap: isToday
                    ? null
                    : () {
                        setState(() {
                          _selectedDate = _selectedDate.add(
                            const Duration(days: 1),
                          );
                        });
                        _fetchAttendanceForSelectedDate();
                      },
                borderRadius: BorderRadius.circular(HrRadius.chip),
                child: Padding(
                  padding: const EdgeInsets.all(1.5),
                  child: Icon(
                    Icons.chevron_left_rounded,
                    size: isWide ? 20 : 18,
                    color: isToday
                        ? colorScheme.outlineVariant.withValues(alpha: 0.4)
                        : colorScheme.onSurfaceVariant,
                    textDirection: TextDirection.ltr,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    // The whole card opens the date picker (TAS-147): it reads as one
    // control, and clicks beside the small date text used to do nothing.
    // The chevrons and «اليوم» keep their own taps.
    final tappable = Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('hr_attendance_date_card'),
        onTap: _pickDate,
        borderRadius: BorderRadius.circular(HrRadius.card),
        child: cardContent,
      ),
    );

    if (isFullWidth) {
      return tappable;
    }
    return Expanded(flex: flex, child: tappable);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime.now().add(const Duration(days: 7)),
    );
    if (!mounted) return;
    if (picked != null && !_isSameDay(picked, _selectedDate)) {
      setState(() => _selectedDate = picked);
      _fetchAttendanceForSelectedDate();
    }
  }

  Widget _buildSearchBar(ColorScheme colorScheme) {
    return SizedBox(
      height: 44,
      child: SearchBar(
        controller: _searchController,
        constraints: const BoxConstraints(minHeight: 44, maxHeight: 44),
        hintText: _l10n.hrAttSearchHint,
        hintStyle: WidgetStateProperty.all(
          Theme.of(context).textTheme.labelMedium?.copyWith(
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
            fontWeight: FontWeight.normal,
          ),
        ),
        textStyle: WidgetStateProperty.all(
          Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: colorScheme.onSurface),
        ),
        elevation: WidgetStateProperty.all(0),
        backgroundColor: WidgetStateProperty.all(
          colorScheme.surfaceContainerHigh,
        ),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(HrRadius.pill),
            side: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
        ),
        leading: Icon(
          Icons.search_rounded,
          size: 19,
          color: colorScheme.primary,
        ),
        trailing: _searchController.text.isNotEmpty
            ? [
                TashilIconButton.close(
                  size: 26,
                  iconSize: 14,
                  onPressed: () {
                    _searchController.clear();
                    setState(() {});
                  },
                ),
              ]
            : null,
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(horizontal: 12),
        ),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _buildChainSelector(
    ThemeData theme,
    ColorScheme colorScheme, {
    bool isFullWidth = false,
  }) {
    final isSelectedAll = _selectedChain == 'all';
    final displayText = isSelectedAll ? _l10n.hrAttAllChains : _selectedChain;

    return PopupMenuButton<String>(
      tooltip: _l10n.hrAttFilterByChain,
      borderRadius: BorderRadius.circular(HrRadius.pill),
      offset: const Offset(0, 48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HrRadius.card),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      color: colorScheme.surfaceContainerHigh,
      elevation: 3,
      onSelected: (val) {
        setState(() {
          _selectedChain = val;
          if (_selectedBranch != 'all') {
            final validBranches = _cascadingAvailableBranches;
            if (!validBranches.contains(_selectedBranch)) {
              _selectedBranch = 'all';
            }
          }
        });
      },
      itemBuilder: (context) {
        return [
          PopupMenuItem<String>(
            value: 'all',
            child: Row(
              children: [
                Icon(
                  isSelectedAll
                      ? Icons.check_circle_rounded
                      : Icons.apartment_outlined,
                  size: 18,
                  color: isSelectedAll
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Text(
                  _l10n.hrAttAllChains,
                  style: TextStyle(
                    fontWeight: isSelectedAll
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: isSelectedAll
                        ? colorScheme.primary
                        : colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          ..._availableChains.map((chain) {
            final isSelected = _selectedChain == chain;
            return PopupMenuItem<String>(
              value: chain,
              child: Row(
                children: [
                  Icon(
                    isSelected
                        ? Icons.check_circle_rounded
                        : Icons.apartment_rounded,
                    size: 18,
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      chain,
                      style: TextStyle(
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          }),
        ];
      },
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(HrRadius.pill),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: isFullWidth ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: isFullWidth
              ? MainAxisAlignment.spaceBetween
              : MainAxisAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.apartment_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isFullWidth ? 95 : 140),
                  child: Text(
                    displayText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBranchSelector(
    ThemeData theme,
    ColorScheme colorScheme, {
    bool isFullWidth = false,
  }) {
    final isSelectedAll = _selectedBranch == 'all';
    final displayText = isSelectedAll
        ? _l10n.hrAttAllBranches
        : BranchDisplayCache.instance.displayName(_selectedBranch);

    return PopupMenuButton<String>(
      tooltip: _l10n.filterByBranch,
      borderRadius: BorderRadius.circular(HrRadius.pill),
      offset: const Offset(0, 48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HrRadius.card),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      color: colorScheme.surfaceContainerHigh,
      elevation: 3,
      onSelected: (val) {
        setState(() => _selectedBranch = val);
      },
      itemBuilder: (context) {
        final branchesToShow = _cascadingAvailableBranches;
        return [
          PopupMenuItem<String>(
            value: 'all',
            child: Row(
              children: [
                Icon(
                  isSelectedAll
                      ? Icons.check_circle_rounded
                      : Icons.storefront_outlined,
                  size: 18,
                  color: isSelectedAll
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Text(
                  _l10n.hrAttAllBranches,
                  style: TextStyle(
                    fontWeight: isSelectedAll
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: isSelectedAll
                        ? colorScheme.primary
                        : colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          ...branchesToShow.map((b) {
            final isSelected = _selectedBranch == b;
            return PopupMenuItem<String>(
              value: b,
              child: Row(
                children: [
                  Icon(
                    isSelected
                        ? Icons.check_circle_rounded
                        : Icons.storefront_rounded,
                    size: 18,
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      BranchDisplayCache.instance.displayName(b),
                      style: TextStyle(
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          }),
        ];
      },
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(HrRadius.pill),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: isFullWidth ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: isFullWidth
              ? MainAxisAlignment.spaceBetween
              : MainAxisAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.storefront_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isFullWidth ? 95 : 140),
                  child: Text(
                    displayText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExportMenuButton(
    ColorScheme colorScheme, {
    bool isWide = false,
  }) {
    return _ExportMenuButton(
      colorScheme: colorScheme,
      isWide: isWide,
      selectedDate: _selectedDate,
      dailyDate: _recordsDay ?? _selectedDate,
      onExportDaily: _exportDailyToExcel,
      onExportMonthly: _exportMonthlyConsolidatedToExcel,
    );
  }

  Widget _buildViewModeToggle(ColorScheme colorScheme) {
    return TashilConnectedButtonGroup<bool>(
      height: 44,
      selectedValue: _isTableView,
      onSelected: (val) {
        setState(() => _isTableView = val);
      },
      items: [
        TashilConnectedButtonItem<bool>(
          value: true,
          label: _l10n.hrAttViewTable,
          icon: Icons.table_chart_rounded,
        ),
        TashilConnectedButtonItem<bool>(
          value: false,
          label: _l10n.hrAttViewCards,
          icon: Icons.grid_view_rounded,
        ),
      ],
    );
  }

  Widget _buildAttendanceCard(
    HRAttendanceRecord record,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final isPresent = record.isPresent;
    final isDeparted = record.isDeparted;

    Color statusColor;
    String statusText;
    IconData statusIcon;

    if (isPresent) {
      statusColor = HrStatusColors.of(context).success;
      statusText = _l10n.hrAttPresentNow;
      statusIcon = Icons.check_circle_rounded;
    } else if (isDeparted) {
      if (record.isAutoCheckOut) {
        statusColor = HrStatusColors.of(context).warning;
        statusText = _l10n.hrAttCheckedOutAuto;
        statusIcon = Icons.auto_mode_rounded;
      } else {
        // Approved 21 Nov 2026: a normal check-out is calm (info), not a
        // warning. Auto check-out stays a warning.
        statusColor = HrStatusColors.of(context).info;
        // TAS-1078: «انصرف اليوم» only when the open day is today.
        statusText = hrAttendanceStatus(
          record,
          _l10n,
          _isSameDay(_selectedDate, DateTime.now()),
        ).label;
        statusIcon = Icons.timelapse_rounded;
      }
    } else if (record.isOnLeave) {
      statusColor = HrStatusColors.of(context).info;
      statusText = record.formattedLeaveTypeIn(_l10n);
      statusIcon = Icons.event_available_rounded;
    } else {
      statusColor = colorScheme.outline;
      statusText = _l10n.hrAttStatusNoCheckIn;
      statusIcon = Icons.schedule_rounded;
    }

    final posName = _l10n.hrAttDelegatePromoter;

    // TAS-602: one card style for every delegate; the status lives in the
    // pill only, never in the card's border or fill (m3-kit).
    return Card.filled(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HrRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Delegate Top Header & Status ──
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AppAvatar(
                  imageUrl: record.delegate.personalPhotoUrl,
                  fallbackText: record.delegate.fullName,
                  radius: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.delegate.fullName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '\u202A${record.delegate.phoneNumber}\u202C • $posName',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (record.checkInTime != null) ...[
                            const SizedBox(width: 6),
                            _buildSecurityBadge(record, colorScheme),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                // Status Badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(HrRadius.card),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 13, color: statusColor),
                      const SizedBox(width: 5),
                      Text(
                        statusText,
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

            // ── Attendance Times & Branch ──
            if (record.checkInTime != null || record.branchName != null) ...[
              Row(
                children: [
                  // Branch
                  if (record.branchName != null) ...[
                    Icon(
                      Icons.storefront_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: BranchNameLabel(
                        branchName: record.branchName,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],

                  // Check-in Time
                  if (record.checkInTime != null) ...[
                    Icon(
                      Icons.login_rounded,
                      size: 15,
                      color: HrStatusColors.of(context).success,
                    ),
                    const SizedBox(width: 4),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        checkInLabelForDay(
                          record.checkInTime!,
                          _recordsDay ?? _selectedDate,
                          _l10n,
                        ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: HrStatusColors.of(context).success,
                        ),
                      ),
                    ),
                  ],

                  // Check-out Time
                  if (record.checkOutTime != null) ...[
                    const SizedBox(width: 12),
                    Icon(
                      record.isAutoCheckOut
                          ? Icons.auto_mode_rounded
                          : Icons.logout_rounded,
                      size: 15,
                      color: HrStatusColors.of(context).warning,
                    ),
                    const SizedBox(width: 4),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        DateFormat(
                          'hh:mm a',
                          _l10n.localeName,
                        ).format(record.checkOutTime!),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: HrStatusColors.of(context).warning,
                        ),
                      ),
                    ),
                    if (record.isAutoCheckOut) ...[
                      const SizedBox(width: 6),
                      Tooltip(
                        message: _l10n.hrAttAutoClosedTooltip,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: HrStatusColors.of(context).warningContainer,
                            borderRadius: BorderRadius.circular(
                              TashilRadius.small,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.auto_mode_rounded,
                                size: 12,
                                color: HrStatusColors.of(
                                  context,
                                ).onWarningContainer,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                _l10n.hrAttAutoCloseBadge,
                                style: HrFont.labelSmallOf(context)?.copyWith(
                                  color: HrStatusColors.of(
                                    context,
                                  ).onWarningContainer,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
              if (record.checkInTime != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      record.isDeparted
                          ? Icons.timelapse_rounded
                          : Icons.play_arrow_rounded,
                      size: 15,
                      color: record.isDeparted
                          ? colorScheme.secondary
                          : HrStatusColors.of(context).success,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _l10n.hrAttNetHoursLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      record.formattedDurationIn(_l10n),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: record.isDeparted
                            ? colorScheme.secondary
                            : HrStatusColors.of(context).success,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
            ],

            // ── Anti-Fraud Geofence & Device Details ──
            if (record.latitude != null && record.longitude != null) ...[
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _showGeofenceInspectionDialog(context, record),
                  borderRadius: BorderRadius.circular(HrRadius.chip),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: (record.isInsideGeofence == true)
                          ? HrStatusColors.of(
                              context,
                            ).success.withValues(alpha: 0.08)
                          : (record.isInsideGeofence == false)
                          ? HrStatusColors.of(
                              context,
                            ).danger.withValues(alpha: 0.08)
                          : colorScheme.surfaceContainerHighest.withValues(
                              alpha: 0.5,
                            ),
                      borderRadius: BorderRadius.circular(HrRadius.chip),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          record.isInsideGeofence == true
                              ? Icons.verified_user_rounded
                              : record.isInsideGeofence == false
                              ? Icons.warning_amber_rounded
                              : Icons.location_on_outlined,
                          size: 16,
                          color: record.isInsideGeofence == true
                              ? HrStatusColors.of(context).success
                              : record.isInsideGeofence == false
                              ? HrStatusColors.of(context).danger
                              : colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            record.isInsideGeofence == true
                                ? _l10n.hrAttCardGeoInside(
                                    record.distanceMeters!.toStringAsFixed(0),
                                  )
                                : record.isInsideGeofence == false
                                ? _l10n.hrAttCardGeoOutside(
                                    record.distanceMeters!.toStringAsFixed(0),
                                  )
                                : _l10n.hrAttCheckInCoordsRecorded,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: record.isInsideGeofence == true
                                      ? HrStatusColors.of(context).success
                                      : record.isInsideGeofence == false
                                      ? HrStatusColors.of(context).danger
                                      : colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                        // Map Icon Button
                        TashilIconButton.standard(
                          icon: Icons.map_outlined,
                          tooltip: _l10n.hrAttShowCoordsOnMap,
                          size: 28,
                          iconSize: 16,
                          onPressed: () => _openGoogleMaps(
                            record.latitude!,
                            record.longitude!,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],

            // ── Device Info & Actions Row ──
            Row(
              children: [
                if (record.deviceInfo != null &&
                    record.deviceInfo!.trim().isNotEmpty) ...[
                  Icon(
                    Icons.smartphone_rounded,
                    size: 14,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      record.deviceInfo!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ] else
                  const Spacer(),

                // Action: Phone Call
                if (record.delegate.phoneNumber.isNotEmpty) ...[
                  TashilIconButton.filled(
                    icon: Icons.call_outlined,
                    tooltip: _l10n.hrAttCallDelegate,
                    size: 34,
                    iconSize: 17,
                    onPressed: () => _callPhone(record.delegate.phoneNumber),
                  ),
                  const SizedBox(width: 6),
                  TashilIconButton.filled(
                    icon: Icons.chat_outlined,
                    tooltip: _l10n.hrAttWhatsAppMessage,
                    size: 34,
                    iconSize: 17,
                    onPressed: () => _openWhatsApp(record.delegate.phoneNumber),
                  ),
                  const SizedBox(width: 6),
                ],

                // Action: View Monthly History
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(HrRadius.card),
                    ),
                  ),
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: Text(_l10n.hrAttMonthlyLog),
                  onPressed: () {
                    openHrDelegateAttendanceDetail(
                      context,
                      delegate: record.delegate,
                      initialMonth: _selectedDate,
                      branchesByName: _branchesByName,
                      hrDelegate: widget.hrDelegate,
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Below this width the attendance table scrolls sideways.
const double kHrAttendanceTableMinWidth = 1260;

/// Attendance table columns (TAS-115). Header and rows share them.
/// Arabic titles double as the header keys in tests; the table shows
/// [hrAttendanceTableColumnsOf] (TAS-731).
const List<HrTableColumn> hrAttendanceTableColumns = [
  HrTableColumn('المندوب', 19),
  HrTableColumn('الحالة', 10, center: true),
  HrTableColumn('الفرع', 14),
  HrTableColumn('الحضور • الانصراف • الساعات', 29, center: true),
  HrTableColumn('النطاق الجغرافي', 16),
  HrTableColumn('الإجراءات', 12, center: true),
];

/// [hrAttendanceTableColumns] with titles in the language of [l10n].
List<HrTableColumn> hrAttendanceTableColumnsOf(AppLocalizations l10n) => [
  HrTableColumn(l10n.delegateField, 19),
  HrTableColumn(l10n.hrAttColStatus, 10, center: true),
  HrTableColumn(l10n.branchField, 14),
  HrTableColumn(l10n.hrAttColTimes, 29, center: true),
  HrTableColumn(l10n.hrAttColGeofence, 16),
  HrTableColumn(l10n.hrAttColActions, 12, center: true),
];

/// Status chip label, tone and icon for an attendance record.
///
/// [l10n] gives the language (TAS-731); without it the label stays Arabic.
/// [isToday] is false when the open day is not today: a normal check-out then
/// reads «انصرف» instead of «انصرف اليوم» (TAS-1078).
({String label, HrStatusTone tone, IconData icon}) hrAttendanceStatus(
  HRAttendanceRecord record, [
  AppLocalizations? l10n,
  bool isToday = true,
]) {
  if (record.isPresent) {
    return (
      label: l10n?.hrAttPresentNow ?? 'حاضر الآن',
      tone: HrStatusTone.success,
      icon: Icons.check_circle_rounded,
    );
  }
  if (record.isDeparted) {
    return record.isAutoCheckOut
        ? (
            label: l10n?.hrAttCheckedOutAuto ?? 'انصرف (تلقائي)',
            tone: HrStatusTone.warning,
            icon: Icons.auto_mode_rounded,
          )
        : (
            label: isToday
                ? (l10n?.hrAttCheckedOutToday ?? 'انصرف اليوم')
                : (l10n?.hrAttDeparted ?? 'انصرف'),
            tone: HrStatusTone.info,
            icon: Icons.timelapse_rounded,
          );
  }
  if (record.isOnLeave) {
    return (
      label: record.formattedLeaveTypeIn(l10n),
      tone: HrStatusTone.info,
      icon: Icons.event_available_rounded,
    );
  }
  return (
    label: l10n?.hrAttStatusNoCheckIn ?? 'لم يسجل',
    tone: HrStatusTone.neutral,
    icon: Icons.schedule_rounded,
  );
}

class _HRAttendanceTableRowItem extends StatefulWidget {
  final HRAttendanceRecord record;
  final ThemeData theme;
  final ColorScheme colorScheme;
  final Map<String, Branch> branchesByName;
  final Delegate hrDelegate;
  final DateTime selectedDate;
  final Widget Function(HRAttendanceRecord, ColorScheme) securityBadgeBuilder;
  final void Function(String) onCallPhone;
  final void Function(String) onOpenWhatsApp;
  final void Function(double, double) onOpenGoogleMaps;
  final void Function(HRAttendanceRecord) onInspectGeofence;
  final VoidCallback onTap;

  const _HRAttendanceTableRowItem({
    super.key,
    required this.record,
    required this.theme,
    required this.colorScheme,
    required this.branchesByName,
    required this.hrDelegate,
    required this.selectedDate,
    required this.securityBadgeBuilder,
    required this.onCallPhone,
    required this.onOpenWhatsApp,
    required this.onOpenGoogleMaps,
    required this.onInspectGeofence,
    required this.onTap,
  });

  @override
  State<_HRAttendanceTableRowItem> createState() =>
      _HRAttendanceTableRowItemState();
}

class _HRAttendanceTableRowItemState extends State<_HRAttendanceTableRowItem> {
  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  @override
  Widget build(BuildContext context) {
    final l10n = _l10n;
    final record = widget.record;
    final theme = widget.theme;
    final colorScheme = widget.colorScheme;
    final statusColors = HrStatusColors.of(context);
    final isPresent = record.isPresent;
    final now = DateTime.now();
    final sel = widget.selectedDate;
    final status = hrAttendanceStatus(
      record,
      l10n,
      sel.year == now.year && sel.month == now.month && sel.day == now.day,
    );
    final hasLocation = record.latitude != null && record.longitude != null;

    final checkInStr = record.checkInTime != null
        ? checkInLabelForDay(record.checkInTime!, widget.selectedDate, l10n)
        : '—';

    final checkOutStr = record.checkOutTime != null
        ? DateFormat('hh:mm a', l10n.localeName).format(record.checkOutTime!)
        : '—';

    // 1. Delegate: avatar + name, security badge under it.
    final delegateCell = Row(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            AppAvatar(
              imageUrl: record.delegate.personalPhotoUrl,
              fallbackText: record.delegate.fullName,
              radius: 20,
            ),
            if (isPresent)
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: statusColors.success,
                    shape: BoxShape.circle,
                    border: Border.all(color: colorScheme.surface, width: 2),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                record.delegate.fullName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (record.checkInTime != null) ...[
                const SizedBox(height: 4),
                widget.securityBadgeBuilder(record, colorScheme),
              ],
            ],
          ),
        ),
      ],
    );

    // 2. Status chip with icon and semantic color.
    final statusCell = HrStatusChip(
      key: Key('hr_attendance_status_${record.delegate.uid}'),
      label: status.label,
      tone: status.tone,
      icon: status.icon,
    );

    // 3. Branch.
    final branchCell = Tooltip(
      message: record.branchName ?? l10n.unspecifiedBranch,
      child: BranchNameLabel(
        branchName: record.branchName,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurface,
        ),
      ),
    );

    // 4. Check-in, check-out and hours.
    final timesCell = _buildTimeHoursGroup(
      record,
      theme,
      colorScheme,
      checkInStr,
      checkOutStr,
    );

    // 5. Geofence and distance, tap to inspect, map button.
    final geoColor = record.isInsideGeofence == true
        ? statusColors.success
        : record.isInsideGeofence == false
        ? statusColors.danger
        : hasLocation
        ? colorScheme.primary
        : colorScheme.onSurfaceVariant;
    final geofenceCell = Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(HrRadius.chip),
        onTap: () => widget.onInspectGeofence(record),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            children: [
              Icon(
                record.isInsideGeofence == true
                    ? Icons.verified_user_rounded
                    : record.isInsideGeofence == false
                    ? Icons.warning_amber_rounded
                    : hasLocation
                    ? Icons.location_on_outlined
                    : Icons.location_off_outlined,
                size: 18,
                color: geoColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Tooltip(
                  message: l10n.hrAttGeoDetailsTooltip,
                  child: Text(
                    record.isInsideGeofence == true
                        ? l10n.hrAttInsideZoneDist(
                            record.distanceMeters!.toStringAsFixed(0),
                          )
                        : record.isInsideGeofence == false
                        ? l10n.hrAttOutsideZoneDist(
                            record.distanceMeters!.toStringAsFixed(0),
                          )
                        : hasLocation
                        ? l10n.hrAttLocationRecorded
                        : (record.checkInTime != null
                              ? l10n.unspecifiedBranch
                              : l10n.hrAttNotRecorded),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: geoColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (hasLocation)
                TashilIconButton.standard(
                  icon: Icons.map_outlined,
                  tooltip: _l10n.hrAttShowCoordsOnMap,
                  size: 32,
                  iconSize: 18,
                  onPressed: () => widget.onOpenGoogleMaps(
                    record.latitude!,
                    record.longitude!,
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    // 6. Actions: call, WhatsApp, monthly record.
    Widget action({
      required IconData icon,
      required String tooltip,
      required Color color,
      required VoidCallback onPressed,
    }) => IconButton(
      icon: Icon(icon),
      iconSize: 18,
      color: color,
      tooltip: tooltip,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      onPressed: onPressed,
    );
    final actionsCell = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (record.delegate.phoneNumber.isNotEmpty) ...[
            action(
              icon: Icons.call_outlined,
              tooltip: l10n.hrAttPhoneCall,
              color: colorScheme.onSurfaceVariant,
              onPressed: () => widget.onCallPhone(record.delegate.phoneNumber),
            ),
            action(
              icon: Icons.chat_outlined,
              tooltip: l10n.hrAttWhatsAppChat,
              color: colorScheme.onSurfaceVariant,
              onPressed: () =>
                  widget.onOpenWhatsApp(record.delegate.phoneNumber),
            ),
          ],
          action(
            icon: Icons.history_rounded,
            tooltip: l10n.hrAttMonthlyLog,
            color: colorScheme.onSurfaceVariant,
            onPressed: widget.onTap,
          ),
        ],
      ),
    );

    return HrTableRow(
      key: Key('hr_attendance_row_${record.delegate.uid}'),
      columns: hrAttendanceTableColumnsOf(l10n),
      cells: [
        delegateCell,
        statusCell,
        branchCell,
        timesCell,
        geofenceCell,
        actionsCell,
      ],
      onTap: widget.onTap,
    );
  }

  Widget _buildTimeHoursGroup(
    HRAttendanceRecord record,
    ThemeData theme,
    ColorScheme colorScheme,
    String checkInStr,
    String checkOutStr,
  ) {
    if (record.checkInTime == null) {
      return Center(
        child: Text(
          '—',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: colorScheme.outlineVariant,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    }

    final isPresent = record.isPresent;
    final isDeparted = record.isDeparted;

    final status = HrStatusColors.of(context);
    final durationColor = isPresent
        ? HrStatusColors.of(context).success
        : (isDeparted
              ? HrStatusColors.of(context).warning
              : colorScheme.onSurfaceVariant);

    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(HrRadius.chip),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
            width: 1,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 1. الحضور (Check-in)
              Tooltip(
                message: _l10n.hrAttCheckInTimeTooltip(checkInStr),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.login_rounded,
                      size: 13,
                      color: HrStatusColors.of(context).success,
                    ),
                    const SizedBox(width: 4),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        checkInStr,
                        style: HrFont.labelSmallOf(context)?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: HrStatusColors.of(context).success,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // الفاصل بين الحضور والانصراف
              Container(
                height: 16,
                width: 1,
                margin: const EdgeInsets.symmetric(horizontal: 5),
                color: colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),

              // 2. الانصراف (Check-out)
              Tooltip(
                message: record.isAutoCheckOut
                    ? _l10n.hrAttAutoClosedTooltipWithTime(checkOutStr)
                    : (record.checkOutTime != null
                          ? _l10n.hrAttCheckOutTimeTooltip(checkOutStr)
                          : _l10n.hrAttNoCheckOutYet),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      record.isAutoCheckOut
                          ? Icons.auto_mode_rounded
                          : Icons.logout_rounded,
                      size: 13,
                      color: record.isAutoCheckOut
                          ? status.warning
                          : (record.checkOutTime != null
                                ? HrStatusColors.of(context).warning
                                : colorScheme.outlineVariant),
                    ),
                    const SizedBox(width: 4),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        checkOutStr,
                        style: HrFont.labelSmallOf(context)?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: record.isAutoCheckOut
                              ? status.warning
                              : (record.checkOutTime != null
                                    ? HrStatusColors.of(context).warning
                                    : colorScheme.outlineVariant),
                        ),
                      ),
                    ),
                    if (record.isAutoCheckOut) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: status.warningContainer,
                          borderRadius: BorderRadius.circular(HrRadius.chip),
                          border: Border.all(
                            color: status.warning.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          _l10n.hrAttAutoBadge,
                          style: HrFont.labelSmallOf(context)?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: status.onWarningContainer,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // الفاصل بين الانصراف وصافي الساعات
              Container(
                height: 16,
                width: 1,
                margin: const EdgeInsets.symmetric(horizontal: 5),
                color: colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),

              // 3. صافي الساعات (Working Hours)
              Tooltip(
                message: isPresent
                    ? _l10n.hrAttNetWorkingHours(
                        record.formattedDurationIn(_l10n),
                      )
                    : _l10n.hrAttTotalWorkingHours(
                        record.formattedDurationIn(_l10n),
                      ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: durationColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(HrRadius.chip),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isPresent
                            ? Icons.play_arrow_rounded
                            : Icons.timer_outlined,
                        size: 13,
                        color: durationColor,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        record.formattedDurationIn(_l10n),
                        style: HrFont.labelSmallOf(context)?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: durationColor,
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
    );
  }
}

class _ExportMenuButton extends StatefulWidget {
  final ColorScheme colorScheme;
  final bool isWide;
  final DateTime selectedDate;

  /// TAS-819: the day of the records the daily sheet exports.
  final DateTime dailyDate;
  final VoidCallback onExportDaily;
  final VoidCallback onExportMonthly;

  const _ExportMenuButton({
    required this.colorScheme,
    required this.isWide,
    required this.selectedDate,
    required this.dailyDate,
    required this.onExportDaily,
    required this.onExportMonthly,
  });

  @override
  State<_ExportMenuButton> createState() => _ExportMenuButtonState();
}

class _ExportMenuButtonState extends State<_ExportMenuButton> {
  bool _isHovered = false;

  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  @override
  Widget build(BuildContext context) {
    final colorScheme = widget.colorScheme;
    final isWide = widget.isWide;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: PopupMenuButton<String>(
        tooltip: _l10n.hrAttExportOptions,
        borderRadius: BorderRadius.circular(HrRadius.pill),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HrRadius.card),
        ),
        constraints: const BoxConstraints(minWidth: 220, maxWidth: 280),
        elevation: 4,
        onSelected: (val) {
          if (val == 'daily') {
            widget.onExportDaily();
          } else if (val == 'monthly') {
            widget.onExportMonthly();
          }
        },
        itemBuilder: (ctx) => [
          PopupMenuItem<String>(
            value: 'daily',
            child: Row(
              children: [
                Icon(Icons.today_rounded, color: colorScheme.primary, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _l10n.hrAttDailySheet,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        DateFormat('yyyy-MM-dd').format(widget.dailyDate),
                        style: HrFont.labelSmallOf(
                          context,
                        )?.copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            value: 'monthly',
            child: Row(
              children: [
                Icon(
                  Icons.calendar_month_rounded,
                  color: HrStatusColors.of(context).success,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _l10n.hrAttMonthlyReport,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        DateFormat(
                          'MMMM yyyy',
                          _l10n.localeName,
                        ).format(widget.selectedDate),
                        style: HrFont.labelSmallOf(
                          context,
                        )?.copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        child: AnimatedContainer(
          duration: AppMotionDurations.short3,
          curve: AppMotionCurves.standard,
          height: 44,
          padding: isWide ? const EdgeInsets.symmetric(horizontal: 14) : null,
          width: isWide ? null : 44,
          decoration: BoxDecoration(
            color: _isHovered
                ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.75)
                : colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(HrRadius.pill),
            border: Border.all(
              color: _isHovered
                  ? colorScheme.primary.withValues(alpha: 0.45)
                  : colorScheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: isWide
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.arrow_downward_rounded,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Excel',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.expand_more_rounded,
                      size: 18,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ],
                )
              : Center(
                  child: Icon(
                    Icons.arrow_downward_rounded,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                ),
        ),
      ),
    );
  }
}

/// The attendance tab's two error sources (TAS-830). The delegates' load
/// error stays until the next full reload; the day's load error is cleared
/// when another day starts loading or loads.
@visibleForTesting
class HrAttendanceErrors {
  /// Loading the company's delegates failed (only [reload] clears it).
  String? delegatesError;

  /// Loading the selected day failed.
  String? dayError;

  /// The message the tab shows, or null.
  String? get text => delegatesError ?? dayError;

  /// Retry / first load: everything is loaded again.
  void reload() {
    delegatesError = null;
    dayError = null;
  }

  void dayLoadStarted() => dayError = null;

  void dayLoaded() => dayError = null;
}

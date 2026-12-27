import 'dart:io';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/features/hr/domain/device_unbind_requests_scope.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart' hide Bidi, TextDirection;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/features/admin/data/fraud_log_queries.dart';
import 'package:delegate_app/features/admin/presentation/utils/anti_fraud_audit_display.dart';
import 'package:delegate_app/core/services/branches_session_cache.dart';
import 'package:delegate_app/core/services/device_binding_service.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/hr/presentation/device_unbind_labels.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_create_penalty_page.dart';

import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

class _CompanyContact {
  final String name;
  final String phone;
  final String role;
  final String? branch;

  _CompanyContact({
    required this.name,
    required this.phone,
    required this.role,
    this.branch,
  });
}

/// One part of [AntiFraudAuditScreen] shown on its own (TAS-1129).
enum AntiFraudSection { violations, devices }

/// شاشة رصد وتدقيق الأمان ومكافحة برامج الـ Fake Location وتزييف الموقع (Anti-Fraud & Mock Location Audit)
class AntiFraudAuditScreen extends StatefulWidget {
  final Delegate delegate;
  final bool showAppBar;
  final String initialTab;

  /// HR web shell layout (TAS-153, TAS-154): the page shows the fraud log
  /// only, because device unbind requests live on the «فك الأجهزة» page,
  /// and the search filters as the user types without a separate button.
  /// Admin roles and mobile keep the default layout.
  final bool hrWebLayout;

  /// Firestore for the audit log and unbind request streams. Null uses the
  /// default instance;
  /// tests pass a fake one.
  final FirebaseFirestore? firestore;

  /// TAS-1129: only this part, as a tab of the supervisor's devices screen:
  /// no title, no section switcher, counts on the filters, search as you
  /// type. Null keeps the whole screen (every other role).
  final AntiFraudSection? section;

  /// With [section]: gets the export of the shown logs, or null when there is
  /// nothing to export, so the host screen can draw the button.
  final ValueNotifier<VoidCallback?>? exportAction;

  /// The clock that decides «today»; tests pass a fixed one.
  final DateTime Function() now;

  const AntiFraudAuditScreen({
    super.key,
    required this.delegate,
    this.showAppBar = false,
    this.initialTab = 'violations',
    this.hrWebLayout = false,
    this.section,
    this.exportAction,
    this.firestore,
    this.now = DateTime.now,
  });

  @override
  State<AntiFraudAuditScreen> createState() => _AntiFraudAuditScreenState();
}

class _AntiFraudAuditScreenState extends State<AntiFraudAuditScreen> {
  /// TAS-775: every label on this screen follows the app language.
  AppLocalizations get _t => AppLocalizations.of(context)!;

  /// Display label of a resolved branch ([kUnknownAuditBranch] stays the
  /// internal value; only the label is translated).
  String _branchLabel(String branch) => auditBranchLabel(branch, _t);

  /// Display label of a stored `actionType`.
  String _actionLabel(String action) => auditActionLabel(action, _t);

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _deviceSearchController = TextEditingController();
  String _searchQuery = '';
  String _deviceSearchQuery = '';

  /// TAS-1144: the chosen period. A preset is worked out again on each build,
  /// so «today» moves on at midnight; only a custom one keeps its dates.
  late FraudLogPeriodKind _periodKind;
  FraudLogPeriod? _customPeriod;

  /// Every attempt ever recorded, counted on the server; null until known.
  int? _totalAttempts;

  /// The log whose delegate's full history is being read for a penalty.
  String? _penaltyLoadingFor;
  String _selectedBranchFilter = 'all'; // all, or specific detected branch name
  late String _currentTab; // violations, devices
  String _deviceStatusFilter = 'requests'; // requests, locked, unbound, all
  int? _cachedTotalDelegatesCount;
  int? _cachedLockedCount;
  int? _cachedUnboundCount;
  List<Map<String, dynamic>>? _cachedDelegatesList;
  bool _isLoadingDelegates = false;
  List<Map<String, dynamic>> _branchesList = [];
  Map<String, String> _companiesMap = {};
  final Map<String, List<_CompanyContact>> _companyContactsCache = {};
  bool _isExporting = false;
  List<Map<String, dynamic>> _currentFilteredLogs = [];

  /// Listeners created once per query scope and reused across rebuilds
  /// (TAS-231, from PR #188). Calling `.snapshots()` inside `build()` gave
  /// StreamBuilder a new stream on every setState (filter chips, search,
  /// keystrokes on HR web), which re-subscribed and re-read the whole result
  /// set each time.
  final Map<String, Stream<QuerySnapshot>> _memoStreams = {};

  Stream<QuerySnapshot> _memoStream(String slot, Query query) {
    final key =
        '$slot|$_isCompanyScoped|$_isOrgScoped|'
        '${widget.delegate.companyUID}|${widget.delegate.organizationUID}';
    return _memoStreams[key] ??= query.snapshots();
  }

  FraudLogPeriod get _period => switch (_periodKind) {
    FraudLogPeriodKind.today => FraudLogPeriod.today(widget.now()),
    FraudLogPeriodKind.last7Days => FraudLogPeriod.last7Days(widget.now()),
    FraudLogPeriodKind.last30Days => FraudLogPeriod.last30Days(widget.now()),
    FraudLogPeriodKind.custom => _customPeriod!,
  };

  FraudLogQueries get _queries => FraudLogQueries(
    widget.firestore ?? FirebaseFirestore.instance,
    companyUID: _isCompanyScoped ? widget.delegate.companyUID : null,
    organizationUID: !_isCompanyScoped && _isOrgScoped
        ? widget.delegate.organizationUID
        : null,
  );

  String _periodLabel(FraudLogPeriod period) {
    String day(DateTime d) => DateFormat('d/M/yyyy', 'en').format(d);
    return switch (period.kind) {
      FraudLogPeriodKind.today => _t.afPeriodToday,
      FraudLogPeriodKind.last7Days => _t.afPeriodLast7,
      FraudLogPeriodKind.last30Days => _t.afPeriodLast30,
      FraudLogPeriodKind.custom =>
        period.days == 1
            ? Bidi.ltr(day(period.start))
            : _t.afPeriodRange(
                Bidi.ltr(day(period.start)),
                Bidi.ltr(day(period.lastDay)),
              ),
    };
  }

  Future<void> _choosePeriod(FraudLogPeriodKind kind) async {
    if (kind != FraudLogPeriodKind.custom) {
      setState(() {
        _dropPeriodStreams();
        _periodKind = kind;
      });
      return;
    }
    final now = widget.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year, now.month, now.day),
      helpText: _t.afPeriodPickerHelp(fraudLogMaxDays),
    );
    if (range == null || !mounted) return;
    final period = FraudLogPeriod.custom(range.start, range.end);
    if (period.days > fraudLogMaxDays) {
      showTashilSnackBar(context, _t.afPeriodTooLong(fraudLogMaxDays));
      return;
    }
    setState(() {
      _dropPeriodStreams();
      _customPeriod = period;
      _periodKind = FraudLogPeriodKind.custom;
    });
  }

  void _dropPeriodStreams() =>
      _memoStreams.removeWhere((key, _) => key.startsWith('audit|'));

  /// Drops the open listeners, so a read that failed is really tried again.
  void _refresh() {
    setState(_memoStreams.clear);
    _loadTotal();
  }

  Future<void> _loadTotal() async {
    int? total;
    try {
      total = await _queries.countAll();
    } catch (e) {
      debugPrint('TAS-1144 fraud log count failed: $e');
    }
    if (mounted) setState(() => _totalAttempts = total);
  }

  bool get _sectioned => widget.section != null;

  /// Filters while typing, with no separate search button.
  bool get _liveSearch => widget.hrWebLayout || _sectioned;

  void _exportCurrent() => _exportToCSV(_currentFilteredLogs);

  /// After the frame: the host listens, and this runs inside build.
  void _publishExport() {
    final target = widget.exportAction;
    if (target == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      target.value = (_isExporting || _currentFilteredLogs.isEmpty)
          ? null
          : _exportCurrent;
    });
  }

  bool get _isCompanyScoped =>
      widget.delegate.companyUID.isNotEmpty &&
      widget.delegate.role != UserRole.superAdmin &&
      widget.delegate.role != UserRole.technicalSupport &&
      widget.delegate.role != UserRole.organizationAdmin;

  /// TAS-57: fraud logs are append-only for company and org staff; only
  /// super admin and technical support may delete one (the rules agree).
  bool get _canDeleteLogs =>
      widget.delegate.role == UserRole.superAdmin ||
      widget.delegate.role == UserRole.technicalSupport;

  bool get _isOrgScoped =>
      widget.delegate.organizationUID.isNotEmpty &&
      widget.delegate.role != UserRole.superAdmin &&
      widget.delegate.role != UserRole.technicalSupport;

  String get _cachedDevicePrefix => _isCompanyScoped
      ? 'cached_device_${widget.delegate.companyUID}_'
      : 'cached_device_';

  @override
  void initState() {
    super.initState();
    _currentTab =
        widget.hrWebLayout || widget.section == AntiFraudSection.violations
        ? 'violations'
        : widget.initialTab;
    if (_sectioned) _deviceStatusFilter = 'all';
    // Every company together writes over 1,600 logs a day.
    _periodKind = _isCompanyScoped || _isOrgScoped
        ? FraudLogPeriodKind.last7Days
        : FraudLogPeriodKind.today;
    if (widget.section != AntiFraudSection.devices) _loadTotal();
    _loadBranches();
    _loadCompanies();
    // The device binding section is hidden in the HR web layout, so its
    // delegate list is not needed there.
    if (!widget.hrWebLayout && widget.section != AntiFraudSection.violations) {
      _loadCachedDeviceCounts();
      // TAS-1144: every delegate of the viewer's scope, for the devices view
      // only (the tab reads them when it is opened). Read together with the
      // log it held the first page back by many seconds.
      if (_sectioned || _currentTab == 'devices') _fetchDelegatesIfNeeded();
    }
  }

  Future<void> _loadCachedDeviceCounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final total = prefs.getInt('${_cachedDevicePrefix}total_delegates');
      final locked = prefs.getInt('${_cachedDevicePrefix}locked_count');
      final unbound = prefs.getInt('${_cachedDevicePrefix}unbound_count');
      if (mounted && (total != null || locked != null || unbound != null)) {
        setState(() {
          _cachedTotalDelegatesCount = total;
          _cachedLockedCount = locked;
          _cachedUnboundCount = unbound;
        });
      }
    } catch (e) {
      debugPrint('Error loading cached device counts: $e');
    }
  }

  Future<void> _fetchDelegatesIfNeeded({bool forceRefresh = false}) async {
    if (!forceRefresh && (_cachedDelegatesList != null || _isLoadingDelegates))
      return;
    if (mounted) setState(() => _isLoadingDelegates = true);

    try {
      final db = widget.firestore ?? FirebaseFirestore.instance;
      final List<Map<String, dynamic>> rawList = [];

      if (_isCompanyScoped && widget.delegate.organizationUID.isNotEmpty) {
        // Query direct path for the company's delegates (instant & strictly scoped)
        final snap = await db
            .collection('organizations')
            .doc(widget.delegate.organizationUID)
            .collection('companies')
            .doc(widget.delegate.companyUID)
            .collection('delegates')
            .get();

        for (final d in snap.docs) {
          rawList.add({
            'docId': d.id,
            'docPath': d.reference.path,
            ...d.data(),
          });
        }
      } else {
        Query query = db.collectionGroup('delegates');
        if (_isCompanyScoped) {
          query = query.where(
            'companyUID',
            isEqualTo: widget.delegate.companyUID,
          );
        } else if (_isOrgScoped) {
          query = query.where(
            'organizationUID',
            isEqualTo: widget.delegate.organizationUID,
          );
        }

        final snapshot = await query.get();
        for (final d in snapshot.docs) {
          rawList.add({
            'docId': d.id,
            'docPath': d.reference.path,
            ...d.data() as Map<String, dynamic>,
          });
        }
      }

      final filteredRaw = rawList.where((d) {
        final role = d['role']?.toString().toLowerCase() ?? '';
        final isExcludedRole =
            role == 'admin' ||
            role == 'super-admin' ||
            role == 'superadmin' ||
            role == 'super_admin' ||
            role == 'technicalsupport' ||
            role == 'technical_support';
        if (isExcludedRole) return false;

        if (_isCompanyScoped) {
          final cId = (d['companyUID'] ?? '').toString().trim();
          if (cId.isNotEmpty && cId != widget.delegate.companyUID) {
            return false;
          }
        }
        return true;
      }).toList();

      // Deduplicate delegates across subcollections if same delegate appears in multiple records
      final Map<String, Map<String, dynamic>> uniqueMap = {};
      for (final d in filteredRaw) {
        final key = (d['uid'] != null && d['uid'].toString().isNotEmpty)
            ? d['uid'].toString()
            : (d['phoneNumber'] != null &&
                  d['phoneNumber'].toString().isNotEmpty)
            ? d['phoneNumber'].toString()
            : d['docId'].toString();
        if (!uniqueMap.containsKey(key)) {
          uniqueMap[key] = d;
        } else {
          final existingBound =
              uniqueMap[key]!['boundDeviceId']?.toString().trim() ?? '';
          final newBound = d['boundDeviceId']?.toString().trim() ?? '';
          if (existingBound.isEmpty && newBound.isNotEmpty) {
            uniqueMap[key] = d;
          }
        }
      }
      final delegatesList = uniqueMap.values.toList();

      int locked = 0;
      int unbound = 0;
      for (final item in delegatesList) {
        final boundId = item['boundDeviceId']?.toString().trim() ?? '';
        if (boundId.isNotEmpty) {
          locked++;
        } else {
          unbound++;
        }
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        '${_cachedDevicePrefix}total_delegates',
        delegatesList.length,
      );
      await prefs.setInt('${_cachedDevicePrefix}locked_count', locked);
      await prefs.setInt('${_cachedDevicePrefix}unbound_count', unbound);

      if (mounted) {
        setState(() {
          _cachedDelegatesList = delegatesList;
          _cachedTotalDelegatesCount = delegatesList.length;
          _cachedLockedCount = locked;
          _cachedUnboundCount = unbound;
          _isLoadingDelegates = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading delegates: $e');
      if (mounted) {
        setState(() => _isLoadingDelegates = false);
      }
    }
  }

  Future<void> _loadBranches() async {
    try {
      // TAS-231: shared once-per-session branches list instead of a full
      // collection read every time the screen opens.
      final docs = await BranchesSessionCache.load(
        widget.firestore ?? FirebaseFirestore.instance,
      );
      final list = docs.map((d) {
        final data = d.data();
        final name =
            (data['branchName'] as String?) ??
            (data['name'] as String?) ??
            (data['title'] as String?) ??
            d.id;
        double? lat;
        double? lng;
        if (data['location'] is Map) {
          lat = (data['location']['latitude'] as num?)?.toDouble();
          lng = (data['location']['longitude'] as num?)?.toDouble();
        } else if (data['latitude'] != null && data['longitude'] != null) {
          lat = (data['latitude'] as num?)?.toDouble();
          lng = (data['longitude'] as num?)?.toDouble();
        }
        return {'id': d.id, 'name': name, 'latitude': lat, 'longitude': lng};
      }).toList();

      if (mounted) {
        setState(() {
          _branchesList = list;
        });
      }
    } catch (e, st) {
      debugPrint('AntiFraudAudit: failed to load branches: $e\n$st');
    }
  }

  // TAS-79: display-only. This used to write the guessed branch back to the
  // security_audit_logs doc the moment the row was shown (no click), so just
  // opening the screen rewrote evidence in production, with whatever the
  // viewer's permissions allowed. The name is now only resolved for display.
  String _resolveBranchName(Map<String, dynamic> item) =>
      resolveAuditBranchName(item, _branchesList);

  Future<void> _loadCompanies() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collectionGroup('companies')
          .get();
      final map = <String, String>{};
      for (final doc in snap.docs) {
        final data = doc.data();
        final name =
            (data['name'] as String?)?.trim() ??
            (data['companyName'] as String?)?.trim() ??
            '';
        if (name.isNotEmpty) {
          map[doc.id] = name;
        }
      }
      if (mounted) {
        setState(() {
          _companiesMap = map;
        });
      }
    } catch (_) {}
  }

  // TAS-79: display-only (it used to rewrite companyName on open).
  String _resolveCompanyName(Map<String, dynamic> item) =>
      resolveAuditCompanyName(item, _companiesMap);

  @override
  void dispose() {
    _searchController.dispose();
    _deviceSearchController.dispose();
    super.dispose();
  }

  Future<void> _makePhoneCall(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'\s+'), '');
    final uri = Uri.parse('tel:$cleanPhone');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } catch (_) {}
  }

  Future<void> _openWhatsApp(String phone) async {
    String cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanPhone.startsWith('0')) {
      cleanPhone = '2$cleanPhone';
    }
    final uri = Uri.parse('https://wa.me/$cleanPhone');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  int _getDistinctFraudDays(
    Map<String, dynamic> data,
    Map<String, Set<String>> daysMap,
  ) {
    final uid = (data['delegateUid'] ?? '').toString().trim();
    if (uid.isNotEmpty && daysMap.containsKey('uid:$uid')) {
      return daysMap['uid:$uid']!.length;
    }
    final phone = (data['delegatePhone'] ?? '').toString().trim();
    if (phone.isNotEmpty && daysMap.containsKey('phone:$phone')) {
      return daysMap['phone:$phone']!.length;
    }
    final name = (data['delegateName'] ?? '').toString().trim();
    if (name.isNotEmpty && daysMap.containsKey('name:$name')) {
      return daysMap['name:$name']!.length;
    }
    return 1;
  }

  Widget _buildFraudDaysChip({
    required ColorScheme colorScheme,
    required int daysCount,
    required bool isArabic,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: _t.afFraudDaysInPeriod(daysCount),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: colorScheme.error,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: colorScheme.error.withValues(alpha: 0.35),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              '$daysCount',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onError,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }

  Future<List<_CompanyContact>> _fetchCompanyContacts(
    Map<String, dynamic> auditData,
  ) async {
    final compId = (auditData['companyUID'] ?? '').toString().trim();
    final compName = _resolveCompanyName(auditData).trim();
    final orgId = (auditData['organizationUID'] ?? '').toString().trim();
    final delegateUid = (auditData['delegateUid'] ?? '').toString().trim();

    final cacheKey = compId.isNotEmpty ? compId : compName;
    if (cacheKey.isNotEmpty && _companyContactsCache.containsKey(cacheKey)) {
      return _companyContactsCache[cacheKey]!;
    }

    final t = _t;
    final List<_CompanyContact> contacts = [];
    final Set<String> seenPhones = {};

    void addContact({
      required String name,
      required String phone,
      required String role,
      String? branch,
    }) {
      final clean = phone.replaceAll(RegExp(r'\s+'), '').trim();
      if (clean.isEmpty || clean.length < 7) return;

      final digits = clean.replaceAll(RegExp(r'[^0-9]'), '');
      final normalized = digits.startsWith('20')
          ? digits.substring(2)
          : (digits.startsWith('0') ? digits.substring(1) : digits);

      if (seenPhones.contains(normalized)) return;
      seenPhones.add(normalized);

      contacts.add(
        _CompanyContact(
          name: name.isNotEmpty
              ? name
              : (compName.isNotEmpty
                    ? t.afContactOfficial(compName)
                    : t.afCompanySupervisor),
          phone: clean,
          role: role,
          branch: branch,
        ),
      );
    }

    final firestore = FirebaseFirestore.instance;

    // 1. Check direct supervisor from delegate's user document
    if (delegateUid.isNotEmpty) {
      try {
        final delDoc = await firestore
            .collection('users')
            .doc(delegateUid)
            .get();
        if (delDoc.exists) {
          final dData = delDoc.data()!;
          final supPhone =
              (dData['supervisorPhone'] ?? dData['supervisor_phone'])
                  ?.toString();
          final supName = (dData['supervisorName'] ?? dData['supervisor_name'])
              ?.toString();
          final supUid = (dData['supervisorUid'] ?? dData['supervisor_uid'])
              ?.toString();

          if (supPhone != null && supPhone.trim().isNotEmpty) {
            addContact(
              name: supName?.trim().isNotEmpty == true
                  ? supName!.trim()
                  : t.afDirectSupervisorOfDelegate,
              phone: supPhone,
              role: t.afDirectSupervisorOfDelegate,
            );
          }

          if (supUid != null && supUid.trim().isNotEmpty) {
            try {
              final supUserDoc = await firestore
                  .collection('users')
                  .doc(supUid.trim())
                  .get();
              if (supUserDoc.exists) {
                final suData = supUserDoc.data()!;
                final sPhone = (suData['phoneNumber'] ?? suData['phone'])
                    ?.toString();
                final sName =
                    (suData['fullName'] ??
                            '${suData['firstName'] ?? ''} ${suData['lastName'] ?? ''}')
                        .toString()
                        .trim();
                if (sPhone != null && sPhone.isNotEmpty) {
                  addContact(
                    name: sName.isNotEmpty ? sName : t.afDirectSupervisor,
                    phone: sPhone,
                    role: t.afDirectSupervisorOfDelegate,
                  );
                }
              }
            } catch (_) {}
          }
        }
      } catch (_) {}
    }

    // 2. Query users collection by companyUID or companyName for supervisors & company admins
    try {
      QuerySnapshot<Map<String, dynamic>>? usersSnap;
      if (compId.isNotEmpty) {
        usersSnap = await firestore
            .collection('users')
            .where('companyUID', isEqualTo: compId)
            .get();
      }
      // TAS-73: no users-by-companyName fallback (a name is not a tenant,
      // and the rules deny that list).

      if (usersSnap != null && usersSnap.docs.isNotEmpty) {
        for (final doc in usersSnap.docs) {
          final uData = doc.data();
          final role = (uData['role'] as String?)?.trim().toLowerCase() ?? '';
          final position =
              (uData['position'] as String?)?.trim().toLowerCase() ?? '';
          final phone = (uData['phoneNumber'] ?? uData['phone'] ?? '')
              .toString();

          if (phone.isEmpty) continue;

          final isSupervisor =
              role.contains('supervisor') ||
              role == 'companysupervisor' ||
              role == 'company-supervisor' ||
              position.contains('مشرف') ||
              position.contains('supervisor');

          final isAdmin =
              role.contains('admin') ||
              role == 'company-admin' ||
              role == 'company_admin' ||
              position.contains('مدير') ||
              position.contains('مسؤول') ||
              position.contains('admin');

          if (isSupervisor || isAdmin) {
            final name =
                (uData['fullName'] ??
                        '${uData['firstName'] ?? ''} ${uData['lastName'] ?? ''}')
                    .toString()
                    .trim();
            final branch = (uData['branchName'] ?? uData['branch'])?.toString();
            final roleTitle = isSupervisor
                ? t.afCompanySupervisor
                : t.afCompanyAdmin;

            addContact(
              name: name.isNotEmpty ? name : roleTitle,
              phone: phone,
              role: roleTitle,
              branch: branch,
            );
          }
        }
      }
    } catch (_) {}

    // 3. Check Company Document (both nested and root)
    try {
      Map<String, dynamic>? cData;
      if (orgId.isNotEmpty && compId.isNotEmpty) {
        final compDoc = await firestore
            .collection('organizations')
            .doc(orgId)
            .collection('companies')
            .doc(compId)
            .get();
        if (compDoc.exists) cData = compDoc.data();
      }

      if (cData == null && compId.isNotEmpty) {
        final rootDoc = await firestore
            .collection('companies')
            .doc(compId)
            .get();
        if (rootDoc.exists) cData = rootDoc.data();
      }

      if (cData != null) {
        // TAS-524: 'phone' here is a legacy company-doc value. The move
        // script clears it from the chain's company doc only; a root
        // companies/{id} doc (read above) keeps it (see otherWithAny).
        final cPhone =
            (cData['supervisorPhone'] ??
                    cData['phone'] ??
                    cData['phoneNumber'] ??
                    cData['telephone'] ??
                    cData['mobile'])
                ?.toString();
        final cContact =
            (cData['supervisorName'] ??
                    cData['contactPerson'] ??
                    cData['contactName'] ??
                    cData['managerName'] ??
                    cData['name'])
                ?.toString();

        if (cPhone != null && cPhone.isNotEmpty) {
          addContact(
            name: cContact?.isNotEmpty == true
                ? cContact!
                : t.afCompanySupervisor,
            phone: cPhone,
            role: t.afCompanySupervisor,
          );
        }
      }
    } catch (_) {}

    // 4. Check nested delegates subcollection for supervisors
    if (orgId.isNotEmpty && compId.isNotEmpty) {
      try {
        final delegatesSnap = await firestore
            .collection('organizations')
            .doc(orgId)
            .collection('companies')
            .doc(compId)
            .collection('delegates')
            .where('role', isEqualTo: 'companySupervisor')
            .get();

        for (final doc in delegatesSnap.docs) {
          final dData = doc.data();
          final phone =
              (dData['phoneNumber'] ?? dData['phone'])?.toString() ?? '';
          final name =
              (dData['fullName'] ??
                      '${dData['firstName'] ?? ''} ${dData['lastName'] ?? ''}')
                  .toString()
                  .trim();
          if (phone.isNotEmpty) {
            addContact(
              name: name.isNotEmpty ? name : t.afCompanySupervisor,
              phone: phone,
              role: t.afCompanySupervisor,
            );
          }
        }
      } catch (_) {}
    }

    if (cacheKey.isNotEmpty && contacts.isNotEmpty) {
      _companyContactsCache[cacheKey] = contacts;
    }

    return contacts;
  }

  void _showCompanySupervisorsSheet(
    BuildContext context,
    String companyName,
    List<_CompanyContact> contacts,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (bottomSheetContext) {
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(bottomSheetContext).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // TAS-625: the drag handle comes from the sheet theme.
                // Sheet Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.supervisor_account_rounded,
                          color: colorScheme.onPrimaryContainer,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _t.afContactsSheetTitle,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              companyName.isNotEmpty
                                  ? _t.afContactsSheetCompany(
                                      companyName,
                                      contacts.length,
                                    )
                                  : _t.afContactsSheetCount(contacts.length),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        tooltip: _t.afClose,
                        onPressed: () => Navigator.of(bottomSheetContext).pop(),
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1),

                // List of Supervisors / Contacts
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    itemCount: contacts.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 8),
                    itemBuilder: (ctx, index) {
                      final contact = contacts[index];
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            // Avatar
                            CircleAvatar(
                              backgroundColor: colorScheme.secondaryContainer,
                              foregroundColor: colorScheme.onSecondaryContainer,
                              radius: 20,
                              child: Text(
                                contact.name.trim().isNotEmpty
                                    ? contact.name.trim().characters.first
                                    : _t.afContactAvatarFallback,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),

                            // Info
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    contact.name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colorScheme
                                              .surfaceContainerHighest,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          contact.role,
                                          style: HrFont.labelSmallOf(context)
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                color: colorScheme.primary,
                                              ),
                                        ),
                                      ),
                                      if (contact.branch != null &&
                                          contact.branch!.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            contact.branch!,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    contact.phone,
                                    textDirection: ui.TextDirection.ltr,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w500,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),

                            // Action buttons: Direct Call and WhatsApp
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton.filled(
                                  icon: const Icon(
                                    Icons.phone_rounded,
                                    size: 19,
                                  ),
                                  tooltip: _t.afCall,
                                  onPressed: () {
                                    Navigator.of(bottomSheetContext).pop();
                                    _makePhoneCall(contact.phone);
                                  },
                                ),
                                const SizedBox(width: 6),
                                IconButton.filled(
                                  icon: const Icon(
                                    Icons.chat_rounded,
                                    size: 19,
                                  ),
                                  tooltip: _t.afWhatsApp,
                                  onPressed: () {
                                    Navigator.of(bottomSheetContext).pop();
                                    _openWhatsApp(contact.phone);
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleCompanyCall(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final companyName = _resolveCompanyName(data);
    final t = _t;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Center(
        child: Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(width: 16),
                Text(
                  t.afFetchingContacts,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    List<_CompanyContact> contacts = [];
    try {
      contacts = await _fetchCompanyContacts(data);
    } catch (_) {}

    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }

    if (!context.mounted) return;

    if (contacts.isEmpty) {
      final delegatePhone = (data['delegatePhone'] ?? '').toString().trim();
      final hasPhone = delegatePhone.isNotEmpty;
      showTashilSnackBar(
        context,
        companyName.isNotEmpty
            ? t.afNoContactsForCompany(companyName)
            : t.afNoContacts,
        actionLabel: hasPhone ? t.afCallDelegate : null,
        onAction: hasPhone ? () => _makePhoneCall(delegatePhone) : null,
      );
      return;
    }

    if (contacts.length == 1) {
      final contact = contacts.first;
      showTashilSnackBar(
        context,
        t.afCallingSupervisor(contact.name, contact.phone),
      );
      _makePhoneCall(contact.phone);
      return;
    }

    _showCompanySupervisorsSheet(context, companyName, contacts);
  }

  Future<void> _openLocationOnMap(double lat, double lng) async {
    final googleMapsUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    try {
      if (await canLaunchUrl(googleMapsUri)) {
        await launchUrl(googleMapsUri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(googleMapsUri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      try {
        await launchUrl(googleMapsUri);
      } catch (_) {}
    }
  }

  Future<void> _exportToCSV(List<Map<String, dynamic>> logs) async {
    // TAS-775: the CSV follows the app language (headers, values, share text).
    final t = _t;
    if (logs.isEmpty) {
      if (mounted) {
        showTashilSnackBar(context, t.afNoLogsToExport);
      }
      return;
    }

    setState(() => _isExporting = true);

    try {
      // Helper function to escape CSV cell contents
      String escapeCsv(dynamic value) {
        if (value == null) return '""';
        final str = value.toString().replaceAll('"', '""');
        return '"$str"';
      }

      // UTF-8 BOM (\uFEFF) ensures Excel properly displays Arabic characters
      final buffer = StringBuffer();
      buffer.write('\uFEFF');

      // CSV Header Row
      buffer.writeln(
        [
          t.afCsvIndex,
          t.afCsvDelegateName,
          t.afCsvPhone,
          t.afCsvDevice,
          t.afCsvCompany,
          t.afCsvBranch,
          t.afCsvAttemptTime,
          t.afCsvCoords,
          t.afCsvLat,
          t.afCsvLng,
          t.afCsvMapLink,
          t.afCsvNetwork,
          t.afCsvIp,
          t.afCsvActionType,
          t.afCsvStatus,
        ].map(escapeCsv).join(','),
      );

      // CSV Data Rows
      for (int i = 0; i < logs.length; i++) {
        final data = logs[i];
        final index = (i + 1).toString();
        final delegateName =
            data['delegateName']?.toString() ?? t.afUnspecified;
        final delegatePhone = data['delegatePhone']?.toString() ?? '';
        final deviceModel = data['deviceModel']?.toString() ?? t.afUnknown;
        final companyName = _resolveCompanyName(data);
        final branchName = auditBranchLabel(_resolveBranchName(data), t);

        // Attempt Timestamp
        final ts = (data['timestamp'] as Timestamp?)?.toDate();
        final realTs = data['realTimestamp'] != null
            ? DateTime.tryParse(data['realTimestamp'].toString())
            : (data['createdAt'] != null
                  ? DateTime.tryParse(data['createdAt'].toString())
                  : null);
        final effectiveDate = ts ?? realTs;
        final dateStr = effectiveDate != null
            ? DateFormat('yyyy-MM-dd  hh:mm a').format(effectiveDate)
            : t.afUnspecified;

        // Coordinates & Map Link
        final lat = (data['latitude'] as num?)?.toDouble();
        final lng = (data['longitude'] as num?)?.toDouble();
        final coordsStr = (lat != null && lng != null)
            ? '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'
            : '';
        final latStr = lat != null ? lat.toStringAsFixed(6) : '';
        final lngStr = lng != null ? lng.toStringAsFixed(6) : '';
        final mapUrl = (lat != null && lng != null)
            ? 'https://www.google.com/maps/search/?api=1&query=$lat,$lng'
            : '';

        final networkLocation = data['networkLocation']?.toString() ?? '';
        final ipCity = data['ipCity']?.toString() ?? '';
        final ipIsp = data['ipIsp']?.toString() ?? '';
        final fullNetLoc = networkLocation.isNotEmpty
            ? networkLocation
            : (ipCity.isNotEmpty ? '$ipCity ($ipIsp)' : '');
        final ipAddress = data['ipAddress']?.toString() ?? '';
        final actionType = auditActionLabel(
          data['actionType']?.toString() ?? 'تسجيل حضور/انصراف',
          t,
        );
        final status = t.afCsvStatusBlocked;

        buffer.writeln(
          [
            index,
            delegateName,
            delegatePhone,
            deviceModel,
            companyName,
            branchName,
            dateStr,
            coordsStr,
            latStr,
            lngStr,
            mapUrl,
            fullNetLoc,
            ipAddress,
            actionType,
            status,
          ].map(escapeCsv).join(','),
        );
      }

      final directory = await getTemporaryDirectory();
      final nowStr = DateFormat('yyyy_MM_dd_HHmm').format(DateTime.now());
      final file = File('${directory.path}/fake_gps_audit_$nowStr.csv');
      await file.writeAsString(buffer.toString());

      if (mounted) {
        // ignore: deprecated_member_use
        await Share.shareXFiles([
          XFile(file.path),
        ], text: t.afCsvShareText(nowStr));
      }
    } catch (e) {
      if (mounted) {
        showTashilSnackBar(context, t.afExportError('$e'));
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _resetDelegateDevice(
    BuildContext context,
    String delegateUid,
    String delegateName, {
    String? orgId,
    String? compId,
  }) async {
    final colorScheme = Theme.of(context).colorScheme;
    final t = _t;
    if (delegateUid.trim().isEmpty) {
      if (context.mounted) {
        showTashilSnackBar(context, t.afDelegateIdMissing);
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(
              Icons.phonelink_erase_rounded,
              color: colorScheme.primary,
              size: 28,
            ),
            const SizedBox(width: 8),
            Text(
              t.afUnbindDeviceTitle,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.afUnbindDeviceConfirm(delegateName)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: colorScheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t.afUnbindDeviceInfo,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t.afCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.afConfirmUnbind),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await DeviceBindingService.resetDelegateDeviceBinding(
          delegateUid: delegateUid,
          organizationUID: orgId,
          companyUID: compId,
          adminUid: widget.delegate.uid,
        );

        if (_cachedDelegatesList != null) {
          final index = _cachedDelegatesList!.indexWhere(
            (d) => d['uid'] == delegateUid || d['docId'] == delegateUid,
          );
          if (index != -1) {
            final oldBound =
                _cachedDelegatesList![index]['boundDeviceId']
                    ?.toString()
                    .trim() ??
                '';
            _cachedDelegatesList![index]['boundDeviceId'] = '';
            _cachedDelegatesList![index]['boundDeviceModel'] = '';
            _cachedDelegatesList![index]['boundDeviceBrand'] = '';
            _cachedDelegatesList![index]['boundDeviceLockedAt'] = null;
            if (oldBound.isNotEmpty) {
              final currentLocked = _cachedLockedCount ?? 0;
              final currentUnbound = _cachedUnboundCount ?? 0;
              final newLocked = (currentLocked - 1).clamp(0, 999999);
              final newUnbound = currentUnbound + 1;
              if (mounted) {
                setState(() {
                  _cachedLockedCount = newLocked;
                  _cachedUnboundCount = newUnbound;
                });
              }
              SharedPreferences.getInstance().then((prefs) {
                prefs.setInt('cached_device_locked_count', newLocked);
                prefs.setInt('cached_device_unbound_count', newUnbound);
              }).ignore();
            }
          }
        }

        if (context.mounted) {
          showTashilSnackBar(context, t.afUnbindDeviceDone(delegateName));
        }
      } catch (e) {
        if (context.mounted) {
          showTashilSnackBar(context, t.afUnbindDeviceError('$e'));
        }
      }
    }
  }

  Future<void> _deleteAuditLog(
    BuildContext context,
    String docId,
    String delegateName,
  ) async {
    final t = _t;
    if (docId.trim().isEmpty) {
      if (context.mounted) {
        showTashilSnackBar(context, t.afLogIdMissing);
      }
      return;
    }

    // TAS-605 (m3-kit C-27): showTashilDialog, text buttons.
    final confirmed = await showTashilDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.delete_forever_rounded),
        title: Text(t.afDeleteLogTitle),
        content: Text(t.afDeleteLogConfirm(delegateName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t.afCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.afConfirmDelete),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await FirebaseFirestore.instance
            .collection('security_audit_logs')
            .doc(docId)
            .delete();
        if (context.mounted) {
          showTashilSnackBar(context, t.afDeleteLogDone);
          _loadTotal();
        }
      } catch (e) {
        if (context.mounted) {
          showTashilSnackBar(context, t.afDeleteLogError('$e'));
        }
      }
    }
  }

  /// Null when the delegate is unknown or the read failed.
  Future<int?> _allFraudDays(Map<String, dynamic> data) async {
    final uid = (data['delegateUid'] ?? '').toString().trim();
    if (uid.isEmpty) return null;
    try {
      final days = await _queries.delegateFraudDays(
        uid,
        phone: (data['delegatePhone'] ?? '').toString().trim(),
      );
      return days > 0 ? days : null;
    } catch (e) {
      debugPrint('TAS-1144 delegate fraud days failed: $e');
      return null;
    }
  }

  Widget _penaltyIcon(Map<String, dynamic> data, double size) =>
      _penaltyLoadingFor != null &&
          _penaltyLoadingFor == data['docId']?.toString()
      ? SizedBox.square(
          dimension: size,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Theme.of(context).colorScheme.onPrimary,
          ),
        )
      : Icon(Icons.gavel_rounded, size: size);

  /// The number of days in a penalty is the delegate's whole history, not the
  /// shown period (TAS-1144). If it cannot be read, the text names the period
  /// [distinctDaysCount] was counted in.
  Future<void> _createPenaltyForDelegate(
    BuildContext context,
    Map<String, dynamic> data, {
    int distinctDaysCount = 1,
  }) async {
    if (_penaltyLoadingFor != null) return;
    final periodLabel = _periodLabel(_period);
    setState(() => _penaltyLoadingFor = data['docId']?.toString() ?? '');
    final allDays = await _allFraudDays(data);
    if (!mounted) return;
    setState(() => _penaltyLoadingFor = null);
    if (!context.mounted) return;

    final companyUid = data['companyUID']?.toString() ?? '';
    final companyName = _resolveCompanyName(data);
    final delegateUid = data['delegateUid']?.toString() ?? '';
    final delegateName = data['delegateName']?.toString() ?? '';
    final resolvedBranchName = _resolveBranchName(data);
    String resolvedBranchUid = data['branchUID']?.toString() ?? '';
    if (resolvedBranchUid.isEmpty &&
        resolvedBranchName != kUnknownAuditBranch) {
      final match = _branchesList.firstWhere(
        (b) => b['name'] == resolvedBranchName,
        orElse: () => {'id': ''},
      );
      resolvedBranchUid = (match['id'] as String?) ?? '';
    }
    final t = _t;
    final deviceModel =
        data['deviceModel']?.toString() ?? t.afUnspecifiedDevice;
    final actionType = _actionLabel(
      data['actionType']?.toString() ?? 'تسجيل الحضور/الانصراف',
    );

    final networkLocation = data['networkLocation']?.toString() ?? '';

    final ts = (data['timestamp'] as Timestamp?)?.toDate();
    final realTs = data['realTimestamp'] != null
        ? DateTime.tryParse(data['realTimestamp'].toString())
        : (data['createdAt'] != null
              ? DateTime.tryParse(data['createdAt'].toString())
              : null);
    final effectiveRealDate = ts ?? realTs;
    final realDateStr = effectiveRealDate != null
        ? DateFormat('yyyy-MM-dd  hh:mm a').format(effectiveRealDate)
        : '';

    final daysSummary = t.afDaysCount(allDays ?? distinctDaysCount);

    final incidentBuffer = StringBuffer();
    incidentBuffer.write(t.afIncidentDetected(deviceModel));
    if (actionType.isNotEmpty) {
      incidentBuffer.write(t.afIncidentDuring(actionType));
    }
    if (resolvedBranchName.isNotEmpty &&
        resolvedBranchName != kUnknownAuditBranch) {
      incidentBuffer.write(
        t.afIncidentAtBranch(_branchLabel(resolvedBranchName)),
      );
    }
    if (realDateStr.isNotEmpty) {
      incidentBuffer.write(t.afIncidentOnDate(realDateStr));
    }
    if (networkLocation.isNotEmpty) {
      incidentBuffer.write(t.afIncidentNetwork(networkLocation));
    }
    incidentBuffer.write(
      allDays != null
          ? t.afIncidentDays(daysSummary)
          : t.afIncidentDaysInPeriod(daysSummary, periodLabel),
    );
    incidentBuffer.write(t.afIncidentEnd);

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider(
          create: (_) => di.sl<PenaltyBloc>(),
          child: AdminCreatePenaltyPage(
            adminDelegate: widget.delegate,
            initialCompanyId: companyUid.isNotEmpty ? companyUid : null,
            initialCompanyName: companyName.isNotEmpty ? companyName : null,
            initialDelegateId: delegateUid.isNotEmpty ? delegateUid : null,
            initialDelegateName: delegateName.isNotEmpty ? delegateName : null,
            initialBranchId: resolvedBranchUid.isNotEmpty
                ? resolvedBranchUid
                : null,
            initialBranchName: resolvedBranchName != kUnknownAuditBranch
                ? resolvedBranchName
                : null,
            initialViolationId:
                28, // بند تزييف موقع الحضور والانصراف (Fake GPS) - 200 جنيه
            initialIncidentDetails: incidentBuffer.toString(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    if (widget.section == AntiFraudSection.devices) {
      return RefreshIndicator(
        onRefresh: () => _fetchDelegatesIfNeeded(forceRefresh: true),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: _buildDeviceBindingSection(colorScheme, isArabic),
        ),
      );
    }

    final period = _period;

    // HR web searches as the user types, so every keystroke rebuilds the
    // page. One stream per scope (also on mobile): a new one would drop back
    // to the spinner, take the focus from the search field and re-read logs.
    final Stream<QuerySnapshot> auditStream = _memoStream(
      'audit|${period.start}|${period.next}',
      _queries.inPeriod(period),
    );

    final body = StreamBuilder<QuerySnapshot>(
      stream: auditStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        // Never «no attempts» for a read that failed. The devices tab has its
        // own data, so it stays reachable.
        if (snapshot.hasError && _currentTab != 'devices') {
          _currentFilteredLogs = [];
          _publishExport();
          return ListView(
            padding: const EdgeInsets.all(TashilSpacing.lg),
            children: [
              if (!_sectioned && !widget.hrWebLayout)
                _buildTabSwitcherCard(
                  colorScheme,
                  isArabic,
                  isHorizontal: true,
                ),
              EmptyState(
                icon: Icons.cloud_off_rounded,
                title: _t.afLoadError,
                action: FilledButton(
                  onPressed: _refresh,
                  child: Text(_t.retry),
                ),
              ),
            ],
          );
        }

        final docs = snapshot.data?.docs ?? [];
        final allLogs = docs.map((d) {
          final data = d.data() as Map<String, dynamic>;
          return {'docId': d.id, ...data};
        }).toList();

        // 1. Strict double-enforcement of Company / Org isolation in memory
        if (_isCompanyScoped) {
          allLogs.removeWhere((item) {
            final compId = (item['companyUID'] ?? '').toString().trim();
            final compName = _resolveCompanyName(item).trim();
            if (compId.isNotEmpty && compId != widget.delegate.companyUID) {
              return true;
            }
            if (compId.isEmpty &&
                compName.isNotEmpty &&
                compName != widget.delegate.companyName.trim()) {
              return true;
            }
            return false;
          });
        } else if (_isOrgScoped) {
          allLogs.removeWhere((item) {
            final orgId = (item['organizationUID'] ?? '').toString().trim();
            return orgId.isNotEmpty && orgId != widget.delegate.organizationUID;
          });
        }
        // TAS-732: staff actions share the collection; they are not fraud
        // attempts, so they are neither listed nor counted here.
        allLogs.removeWhere(isStaffActionAuditLog);

        // 2. Sort by timestamp descending in memory (0ms)
        allLogs.sort((a, b) {
          final aTs =
              (a['timestamp'] as Timestamp?)?.toDate() ??
              DateTime.tryParse(a['realTimestamp']?.toString() ?? '') ??
              (a['createdAt'] != null
                  ? DateTime.tryParse(a['createdAt'].toString())
                  : null) ??
              DateTime(2000);
          final bTs =
              (b['timestamp'] as Timestamp?)?.toDate() ??
              DateTime.tryParse(b['realTimestamp']?.toString() ?? '') ??
              (b['createdAt'] != null
                  ? DateTime.tryParse(b['createdAt'].toString())
                  : null) ??
              DateTime(2000);
          return bTs.compareTo(aTs);
        });

        // Calculate distinct calendar days of fraud attempts per delegate
        final Map<String, Set<String>> delegateDistinctDaysMap = {};
        for (final item in allLogs) {
          final ts = (item['timestamp'] as Timestamp?)?.toDate();
          final realTs = item['realTimestamp'] != null
              ? DateTime.tryParse(item['realTimestamp'].toString())
              : (item['createdAt'] != null
                    ? DateTime.tryParse(item['createdAt'].toString())
                    : null);
          final effectiveDate = ts ?? realTs;
          if (effectiveDate == null) continue;

          final dayString = DateFormat('yyyy-MM-dd').format(effectiveDate);
          final uid = (item['delegateUid'] ?? '').toString().trim();
          final phone = (item['delegatePhone'] ?? '').toString().trim();
          final name = (item['delegateName'] ?? '').toString().trim();

          final keys = <String>{};
          if (uid.isNotEmpty) keys.add('uid:$uid');
          if (phone.isNotEmpty) keys.add('phone:$phone');
          if (name.isNotEmpty) keys.add('name:$name');
          if (keys.isEmpty) continue;

          Set<String>? sharedDaysSet;
          final connectedKeys = <String>{...keys};

          for (final k in keys) {
            if (delegateDistinctDaysMap.containsKey(k)) {
              if (sharedDaysSet == null) {
                sharedDaysSet = delegateDistinctDaysMap[k];
              } else {
                sharedDaysSet.addAll(delegateDistinctDaysMap[k]!);
              }
            }
          }

          sharedDaysSet ??= <String>{};
          sharedDaysSet.add(dayString);

          // Link all keys pointing to this delegate's set
          for (final entry in delegateDistinctDaysMap.entries) {
            if (identical(entry.value, sharedDaysSet)) {
              connectedKeys.add(entry.key);
            }
          }

          for (final k in connectedKeys) {
            delegateDistinctDaysMap[k] = sharedDaysSet;
          }
        }

        // Calculate summary metrics
        final now = widget.now();
        int todayAttempts = 0;
        final Set<String> uniqueDelegates = {};
        final Set<String> uniqueDevices = {};

        // Extract unique detected branch names from allLogs
        final Set<String> detectedBranchesSet = {};
        for (final item in allLogs) {
          final ts = (item['timestamp'] as Timestamp?)?.toDate();
          if (ts != null &&
              ts.year == now.year &&
              ts.month == now.month &&
              ts.day == now.day) {
            todayAttempts++;
          }
          final uid = item['delegateUid']?.toString() ?? '';
          if (uid.isNotEmpty) uniqueDelegates.add(uid);

          final dev = item['deviceModel']?.toString() ?? '';
          if (dev.isNotEmpty && dev != 'Unknown Device') uniqueDevices.add(dev);

          final bName = _resolveBranchName(item).trim();
          if (bName.isNotEmpty && bName != kUnknownAuditBranch) {
            detectedBranchesSet.add(bName);
          }
        }
        final detectedBranches = detectedBranchesSet.toList()..sort();

        // Apply filters
        final filteredLogs = allLogs.where((item) {
          // 1. Detected Branch filter
          if (_selectedBranchFilter != 'all') {
            final itemBranch = _resolveBranchName(item).trim();
            if (itemBranch != _selectedBranchFilter) {
              return false;
            }
          }

          // 2. Search query filter
          if (_searchQuery.isNotEmpty) {
            final q = _searchQuery.toLowerCase();
            final name = (item['delegateName'] ?? '').toString().toLowerCase();
            final phone = (item['delegatePhone'] ?? '')
                .toString()
                .toLowerCase();
            final comp = _resolveCompanyName(item).toLowerCase();
            final branch = _resolveBranchName(item).toLowerCase();
            final dev = (item['deviceModel'] ?? '').toString().toLowerCase();

            if (!name.contains(q) &&
                !phone.contains(q) &&
                !comp.contains(q) &&
                !branch.contains(q) &&
                !dev.contains(q)) {
              return false;
            }
          }

          return true;
        }).toList();

        _currentFilteredLogs = filteredLogs;
        _publishExport();

        final totalText = _totalAttempts?.toString() ?? '—';
        // Today's number is known only when the period reaches today.
        final todayText = period.contains(now) ? '$todayAttempts' : '—';

        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (!widget.showAppBar && !_sectioned)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _t.afTitle,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              if (widget.delegate.companyName.isNotEmpty)
                                Text(
                                  widget.delegate.companyName,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh_rounded),
                          tooltip: _t.afRefresh,
                          onPressed: _refresh,
                        ),
                        IconButton(
                          icon: _isExporting
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colorScheme.primary,
                                  ),
                                )
                              : const Icon(Icons.file_download_outlined),
                          tooltip: _t.afExportExcel,
                          onPressed:
                              (_isExporting || _currentFilteredLogs.isEmpty)
                              ? null
                              : () => _exportToCSV(_currentFilteredLogs),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_currentTab == 'devices') ...[
                SliverToBoxAdapter(
                  child: _buildDeviceBindingSection(colorScheme, isArabic),
                ),
              ] else ...[
                // 1. Header Metrics (3/4) & Tab Switcher Card (1/4)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isDesktop = constraints.maxWidth >= 768;
                        if (_sectioned) {
                          return _buildCompactStats([
                            (_t.supervisorStatAttempts, totalText),
                            (_t.afStatToday, todayText),
                            (_t.afStatDelegates, '${uniqueDelegates.length}'),
                            (_t.afStatDevices, '${uniqueDevices.length}'),
                          ]);
                        }
                        final metricsWidget = _buildHeaderMetrics(
                          colorScheme: colorScheme,
                          totalAttempts: totalText,
                          todayAttempts: todayText,
                          isTodayHighlighted:
                              period.contains(now) && todayAttempts > 0,
                          uniqueDelegatesCount: uniqueDelegates.length,
                          uniqueDevicesCount: uniqueDevices.length,
                          isArabic: isArabic,
                        );

                        // HR web: no section switcher, the metrics take
                        // the full width.
                        if (widget.hrWebLayout) return metricsWidget;

                        if (isDesktop) {
                          return IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(flex: 3, child: metricsWidget),
                                const SizedBox(width: 12),
                                Expanded(
                                  flex: 1,
                                  child: _buildTabSwitcherCard(
                                    colorScheme,
                                    isArabic,
                                    violationsCount: _totalAttempts,
                                  ),
                                ),
                              ],
                            ),
                          );
                        } else {
                          return Column(
                            children: [
                              _buildTabSwitcherCard(
                                colorScheme,
                                isArabic,
                                violationsCount: _totalAttempts,
                                isHorizontal: true,
                              ),
                              const SizedBox(height: 10),
                              metricsWidget,
                            ],
                          );
                        }
                      },
                    ),
                  ),
                ),

                // 2. Single-Row Filter Toolbar & Results Header
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Single-Row Filter Toolbar (Desktop: 1 row, Mobile: 2 rows)
                        _buildFilterToolbar(
                          colorScheme: colorScheme,
                          isArabic: isArabic,
                          allLogs: allLogs,
                          filteredLogs: filteredLogs,
                          detectedBranches: detectedBranches,
                          period: period,
                        ),
                        const SizedBox(height: TashilSpacing.sm),
                        Text(
                          _t.afPeriodNote(_periodLabel(period)),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),

                        if (_searchQuery.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: colorScheme.outlineVariant,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.filter_alt_rounded,
                                  size: 16,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    _t.afSearchResults(
                                      _searchQuery,
                                      filteredLogs.length,
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: colorScheme.onSurface,
                                        ),
                                  ),
                                ),
                                InkWell(
                                  onTap: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _t.afClear,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: colorScheme.error,
                                            ),
                                      ),
                                      const SizedBox(width: 2),
                                      Icon(
                                        Icons.close_rounded,
                                        size: 14,
                                        color: colorScheme.error,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 10),

                        // Section Title with Detected Violations Count
                        if (!_sectioned)
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.shield_outlined,
                                  size: 15,
                                  color: colorScheme.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _t.afDetectedViolations(filteredLogs.length),
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),

                // 4. List of Violation Cards
                if (filteredLogs.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.verified_user_rounded,
                              size: 64,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _t.afLogClean,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _t.afLogCleanBody,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else ...[
                  if (MediaQuery.sizeOf(context).width >= 850)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: _buildTableHeader(colorScheme, isArabic),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final item = filteredLogs[index];
                        return _buildViolationCard(
                          context: context,
                          colorScheme: colorScheme,
                          data: item,
                          isArabic: isArabic,
                          distinctDaysCount: _getDistinctFraudDays(
                            item,
                            delegateDistinctDaysMap,
                          ),
                        );
                      }, childCount: filteredLogs.length),
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );

    if (widget.showAppBar) {
      return Scaffold(
        backgroundColor: colorScheme.surfaceContainerLowest,
        appBar: AppBar(
          backgroundColor: colorScheme.surfaceContainer,
          elevation: 0,
          scrolledUnderElevation: 2.0,
          shape: Border(
            bottom: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.35),
              width: 0.8,
            ),
          ),
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _t.afTitle,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (widget.delegate.companyName.isNotEmpty)
                Text(
                  widget.delegate.companyName,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: _t.afRefresh,
              onPressed: _refresh,
            ),
            IconButton(
              icon: _isExporting
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.primary,
                      ),
                    )
                  : const Icon(Icons.file_download_outlined),
              tooltip: _t.afExportExcel,
              onPressed: (_isExporting || _currentFilteredLogs.isEmpty)
                  ? null
                  : () => _exportToCSV(_currentFilteredLogs),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: body,
      );
    }

    return body;
  }

  /// TAS-1129: the four numbers on one card (they are values, not actions).
  Widget _buildCompactStats(List<(String, String)> stats) {
    final theme = Theme.of(context);
    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(TashilSpacing.md),
        child: Row(
          children: [
            for (final (label, value) in stats)
              Expanded(
                child: Column(
                  children: [
                    Text(Bidi.ltr(value), style: theme.textTheme.titleLarge),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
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

  Widget _buildHeaderMetrics({
    required ColorScheme colorScheme,
    required String totalAttempts,
    required String todayAttempts,
    required bool isTodayHighlighted,
    required int uniqueDelegatesCount,
    required int uniqueDevicesCount,
    required bool isArabic,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.security_rounded,
                  color: colorScheme.onErrorContainer,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _t.afMonitorTitle,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _t.afMonitorSubtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
            height: 1,
          ),
          const SizedBox(height: 12),

          // Stat row
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildStatBox(
                  colorScheme: colorScheme,
                  title: _t.afStatTotal,
                  value: totalAttempts,
                  icon: Icons.gavel_rounded,
                ),
                const SizedBox(width: 8),
                _buildStatBox(
                  colorScheme: colorScheme,
                  title: _t.afStatToday,
                  value: todayAttempts,
                  icon: Icons.today_rounded,
                  isHighlight: isTodayHighlighted,
                ),
                const SizedBox(width: 8),
                _buildStatBox(
                  colorScheme: colorScheme,
                  title: _t.afStatDelegates,
                  value: '$uniqueDelegatesCount',
                  icon: Icons.people_outline_rounded,
                ),
                const SizedBox(width: 8),
                _buildStatBox(
                  colorScheme: colorScheme,
                  title: _t.afStatDevices,
                  value: '$uniqueDevicesCount',
                  icon: Icons.phone_android_rounded,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatBox({
    required ColorScheme colorScheme,
    required String title,
    required String value,
    required IconData icon,
    bool isHighlight = false,
    Color? highlightColor,
    Color? onHighlightColor,
    VoidCallback? onTap,
  }) {
    final bg = isHighlight
        ? (highlightColor ?? colorScheme.primaryContainer)
        : colorScheme.surfaceContainerHighest.withValues(alpha: 0.4);
    final fg = isHighlight
        ? (onHighlightColor ?? colorScheme.onPrimaryContainer)
        : colorScheme.onSurface;
    final border = isHighlight
        ? ((highlightColor ?? colorScheme.primary).withValues(alpha: 0.35))
        : colorScheme.outlineVariant.withValues(alpha: 0.4);

    Widget box = Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: fg,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: HrFont.labelSmallOf(context)?.copyWith(
              color: isHighlight
                  ? fg.withValues(alpha: 0.85)
                  : colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );

    if (onTap != null) {
      box = InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: box,
      );
    }

    return Expanded(child: box);
  }

  Widget _buildTableHeader(ColorScheme colorScheme, bool isArabic) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 23,
            child: _buildHeaderCell(
              icon: Icons.person_off_rounded,
              label: _t.afColDelegate,
              colorScheme: colorScheme,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 18,
            child: _buildHeaderCell(
              icon: Icons.storefront_rounded,
              label: _t.afColBranch,
              colorScheme: colorScheme,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 19,
            child: _buildHeaderCell(
              icon: Icons.phone_android_rounded,
              label: _t.afColDevice,
              colorScheme: colorScheme,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 22,
            child: _buildHeaderCell(
              icon: Icons.security_rounded,
              label: _t.afColAttempt,
              colorScheme: colorScheme,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 18,
            child: _buildHeaderCell(
              icon: Icons.tune_rounded,
              label: _t.afColActions,
              colorScheme: colorScheme,
              alignment: AlignmentDirectional.centerEnd,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderCell({
    required IconData icon,
    required String label,
    required ColorScheme colorScheme,
    AlignmentDirectional alignment = AlignmentDirectional.centerStart,
  }) {
    return Align(
      alignment: alignment,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colorScheme.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViolationCard({
    required BuildContext context,
    required ColorScheme colorScheme,
    required Map<String, dynamic> data,
    required bool isArabic,
    required int distinctDaysCount,
  }) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 850) {
      return _buildWideViolationRow(
        context: context,
        colorScheme: colorScheme,
        data: data,
        isArabic: isArabic,
        distinctDaysCount: distinctDaysCount,
      );
    }
    return _buildMobileViolationCard(
      context: context,
      colorScheme: colorScheme,
      data: data,
      isArabic: isArabic,
      distinctDaysCount: distinctDaysCount,
    );
  }

  Widget _buildWideViolationRow({
    required BuildContext context,
    required ColorScheme colorScheme,
    required Map<String, dynamic> data,
    required bool isArabic,
    required int distinctDaysCount,
  }) {
    final docId =
        (data['docId'] != null && data['docId'].toString().trim().isNotEmpty)
        ? data['docId'].toString().trim()
        : (data['id']?.toString().trim() ?? '');
    final delegateName =
        data['delegateName']?.toString() ?? _t.afUnspecifiedDelegate;
    final delegatePhone = data['delegatePhone']?.toString() ?? '';
    final companyName = _resolveCompanyName(data);
    final branchName = _branchLabel(_resolveBranchName(data));
    final deviceModel = data['deviceModel']?.toString() ?? _t.afUnknownDevice;
    final actionType = _actionLabel(data['actionType']?.toString() ?? '');
    final networkLocation = data['networkLocation']?.toString() ?? '';
    final ipAddress = data['ipAddress']?.toString() ?? '';
    final ipCity = data['ipCity']?.toString() ?? '';
    final ipIsp = data['ipIsp']?.toString() ?? '';

    // Coordinates
    final lat = (data['latitude'] as num?)?.toDouble();
    final lng = (data['longitude'] as num?)?.toDouble();

    // Actual attempt timestamp
    final ts = (data['timestamp'] as Timestamp?)?.toDate();
    final realTs = data['realTimestamp'] != null
        ? DateTime.tryParse(data['realTimestamp'].toString())
        : (data['createdAt'] != null
              ? DateTime.tryParse(data['createdAt'].toString())
              : null);
    final effectiveRealDate = ts ?? realTs;
    final realDateStr = effectiveRealDate != null
        ? DateFormat('yyyy-MM-dd  hh:mm a').format(effectiveRealDate)
        : _t.afUnspecified;

    final isApple =
        deviceModel.toLowerCase().contains('iphone') ||
        deviceModel.toLowerCase().contains('ipad') ||
        deviceModel.toLowerCase().contains('ios');

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // 1. Delegate & Days (flex: 23)
            Expanded(
              flex: 23,
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: colorScheme.primary,
                    foregroundColor: colorScheme.onPrimary,
                    radius: 17,
                    child: const Icon(Icons.person_off_rounded, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                delegateName,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(fontWeight: FontWeight.bold),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _buildFraudDaysChip(
                              colorScheme: colorScheme,
                              daysCount: distinctDaysCount,
                              isArabic: isArabic,
                              onTap: () {
                                ScaffoldMessenger.of(
                                  context,
                                ).hideCurrentSnackBar();
                                showTashilSnackBar(
                                  context,
                                  _t.afFraudDaysInPeriod(distinctDaysCount),
                                );
                              },
                            ),
                          ],
                        ),
                        if (delegatePhone.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            delegatePhone,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            // 2. Branch & Company (flex: 18)
            Expanded(
              flex: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.storefront_rounded,
                        size: 14,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          branchName,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colorScheme.onSurface,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (companyName.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.business_rounded,
                          size: 13,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            companyName,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),

            // 3. Device & Network (flex: 19)
            Expanded(
              flex: 19,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isApple
                            ? Icons.phone_iphone_rounded
                            : Icons.phone_android_rounded,
                        size: 14,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          deviceModel,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.wifi_tethering_rounded,
                        size: 13,
                        color: colorScheme.outline,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          networkLocation.isNotEmpty
                              ? networkLocation
                              : (ipCity.isNotEmpty
                                    ? '$ipCity ($ipIsp)'
                                    : (ipAddress.isNotEmpty
                                          ? 'IP: $ipAddress'
                                          : (actionType.isNotEmpty
                                                ? actionType
                                                : '-'))),
                          style: HrFont.labelSmallOf(
                            context,
                          )?.copyWith(color: colorScheme.onSurfaceVariant),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            // 4. Incident & Coordinates (flex: 22)
            Expanded(
              flex: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 13,
                        color: colorScheme.error,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          realDateStr,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: colorScheme.error.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          _t.afBlocked,
                          style: HrFont.labelSmallOf(context)?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  if (lat != null && lng != null)
                    InkWell(
                      onTap: () => _openLocationOnMap(lat, lng),
                      borderRadius: BorderRadius.circular(4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.location_on_rounded,
                            size: 13,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.primary,
                                  decoration: TextDecoration.underline,
                                  decorationColor: colorScheme.primary
                                      .withValues(alpha: 0.5),
                                ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.open_in_new_rounded,
                            size: 11,
                            color: colorScheme.primary,
                          ),
                        ],
                      ),
                    )
                  else if (actionType.isNotEmpty)
                    Text(
                      _t.afOperation(actionType),
                      style: HrFont.labelSmallOf(
                        context,
                      )?.copyWith(color: colorScheme.onSurfaceVariant),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            // 5. Actions (flex: 18)
            Expanded(
              flex: 18,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (lat != null && lng != null)
                        IconButton.filled(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(Icons.map_rounded, size: 15),
                          tooltip: _t.afViewOnMap,
                          onPressed: () => _openLocationOnMap(lat, lng),
                        ),
                      const SizedBox(width: 4),
                      IconButton.filled(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        icon: const Icon(Icons.phone_rounded, size: 15),
                        tooltip: _t.afCallCompanySupervisor(
                          companyName.isNotEmpty
                              ? companyName
                              : _t.afTheCompany,
                        ),
                        onPressed: () => _handleCompanyCall(context, data),
                      ),
                      if (delegatePhone.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        IconButton.filled(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(Icons.chat_rounded, size: 15),
                          tooltip: _t.afWhatsAppDelegate,
                          onPressed: () => _openWhatsApp(delegatePhone),
                        ),
                      ],
                      const SizedBox(width: 4),
                      IconButton.filled(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        icon: _penaltyIcon(data, 15),
                        tooltip: _t.afIssuePenalty,
                        onPressed: () => _createPenaltyForDelegate(
                          context,
                          data,
                          distinctDaysCount: distinctDaysCount,
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filled(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        icon: const Icon(
                          Icons.phonelink_erase_rounded,
                          size: 15,
                        ),
                        tooltip: _t.afUnbindDelegateDevice,
                        onPressed: () => _resetDelegateDevice(
                          context,
                          data['delegateUid']?.toString() ?? '',
                          delegateName,
                          orgId: data['organizationUID']?.toString(),
                          compId: data['companyUID']?.toString(),
                        ),
                      ),
                      if (_canDeleteLogs) ...[
                        const SizedBox(width: 4),
                        IconButton.filled(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 17,
                          ),
                          tooltip: _t.afDeleteLog,
                          onPressed: () =>
                              _deleteAuditLog(context, docId, delegateName),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileViolationCard({
    required BuildContext context,
    required ColorScheme colorScheme,
    required Map<String, dynamic> data,
    required bool isArabic,
    required int distinctDaysCount,
  }) {
    final docId =
        (data['docId'] != null && data['docId'].toString().trim().isNotEmpty)
        ? data['docId'].toString().trim()
        : (data['id']?.toString().trim() ?? '');
    final delegateName =
        data['delegateName']?.toString() ?? _t.afUnspecifiedDelegate;
    final delegatePhone = data['delegatePhone']?.toString() ?? '';
    final companyName = _resolveCompanyName(data);
    final branchName = _branchLabel(_resolveBranchName(data));
    final deviceModel = data['deviceModel']?.toString() ?? _t.afUnknownDevice;
    final actionType = _actionLabel(data['actionType']?.toString() ?? '');
    final networkLocation = data['networkLocation']?.toString() ?? '';
    final ipAddress = data['ipAddress']?.toString() ?? '';
    final ipCity = data['ipCity']?.toString() ?? '';
    final ipIsp = data['ipIsp']?.toString() ?? '';

    // Coordinates
    final lat = (data['latitude'] as num?)?.toDouble();
    final lng = (data['longitude'] as num?)?.toDouble();

    // Actual attempt timestamp
    final ts = (data['timestamp'] as Timestamp?)?.toDate();
    final realTs = data['realTimestamp'] != null
        ? DateTime.tryParse(data['realTimestamp'].toString())
        : (data['createdAt'] != null
              ? DateTime.tryParse(data['createdAt'].toString())
              : null);
    final effectiveRealDate = ts ?? realTs;
    final realDateStr = effectiveRealDate != null
        ? DateFormat('yyyy-MM-dd  hh:mm a').format(effectiveRealDate)
        : _t.afUnspecified;

    final isApple =
        deviceModel.toLowerCase().contains('iphone') ||
        deviceModel.toLowerCase().contains('ipad') ||
        deviceModel.toLowerCase().contains('ios');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Delegate Name & Avatar with Distinct Days Counter Chip
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  radius: 20,
                  child: const Icon(Icons.person_off_rounded, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              delegateName,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildFraudDaysChip(
                            colorScheme: colorScheme,
                            daysCount: distinctDaysCount,
                            isArabic: isArabic,
                            onTap: () {
                              ScaffoldMessenger.of(
                                context,
                              ).hideCurrentSnackBar();
                              showTashilSnackBar(
                                context,
                                _t.afFraudDaysInPeriod(distinctDaysCount),
                              );
                            },
                          ),
                        ],
                      ),
                      if (delegatePhone.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          delegatePhone,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),
            Divider(
              height: 1,
              color: colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 10),

            // Device Info Chip (Device Fingerprint)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.4,
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isApple
                        ? Icons.phone_iphone_rounded
                        : Icons.phone_android_rounded,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _t.afDeviceUsed(deviceModel),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Branch & Company Tags Row
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                // Branch Tag
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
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
                        Icons.storefront_rounded,
                        size: 15,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _t.afBranchLabel(branchName),
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurface,
                            ),
                      ),
                    ],
                  ),
                ),

                // Company Tag
                if (companyName.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: 0.5,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.business_rounded,
                          size: 15,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _t.afCompanyLabel(companyName),
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurface,
                              ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 10),

            // Incident Details Box
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                children: [
                  // Attempt Timestamp Row
                  Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _t.afAttemptTimeLabel,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurface,
                            ),
                      ),
                      Expanded(
                        child: Text(
                          realDateStr,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: colorScheme.error.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          _t.afBlocked,
                          style: HrFont.labelSmallOf(context)?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (lat != null && lng != null) ...[
                    const SizedBox(height: 6),
                    Divider(
                      height: 1,
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                    const SizedBox(height: 4),
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        onTap: () => _openLocationOnMap(lat, lng),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 2,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.location_on_rounded,
                                size: 16,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _t.afCoordsLabel,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.onSurface,
                                    ),
                              ),
                              Expanded(
                                child: Text(
                                  '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: colorScheme.primary,
                                        decoration: TextDecoration.underline,
                                        decorationColor: colorScheme.primary
                                            .withValues(alpha: 0.5),
                                      ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.3,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.map_rounded,
                                      size: 12,
                                      color: colorScheme.onPrimaryContainer,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      _t.afShowOnMap,
                                      style: HrFont.labelSmallOf(context)
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color:
                                                colorScheme.onPrimaryContainer,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (networkLocation.isNotEmpty ||
                      ipAddress.isNotEmpty ||
                      ipCity.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Divider(
                      height: 1,
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.wifi_tethering_rounded,
                          size: 16,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _t.afNetworkLabel,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                        ),
                        Expanded(
                          child: Text(
                            networkLocation.isNotEmpty
                                ? networkLocation
                                : (ipCity.isNotEmpty
                                      ? '$ipCity ($ipIsp)'
                                      : 'IP: $ipAddress'),
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (actionType.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Divider(
                      height: 1,
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.event_note_rounded,
                          size: 16,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _t.afActionTypeLabel,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                        ),
                        // TAS-775: long action labels wrap instead of
                        // overflowing a phone-width card.
                        Expanded(
                          child: Text(
                            actionType,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.onSurface,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Action Buttons Bar (Responsive & Icon-First)
            Row(
              children: [
                if (lat != null && lng != null)
                  IconButton.filled(
                    icon: const Icon(Icons.map_rounded, size: 18),
                    tooltip: _t.afViewOnMap,
                    onPressed: () => _openLocationOnMap(lat, lng),
                  ),
                const SizedBox(width: 6),
                IconButton.filled(
                  icon: const Icon(Icons.phone_rounded, size: 18),
                  tooltip: _t.afCallCompanySupervisor(
                    companyName.isNotEmpty ? companyName : _t.afTheCompany,
                  ),
                  onPressed: () => _handleCompanyCall(context, data),
                ),
                if (delegatePhone.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  IconButton.filled(
                    icon: const Icon(Icons.chat_rounded, size: 18),
                    tooltip: _t.afWhatsAppDelegate,
                    onPressed: () => _openWhatsApp(delegatePhone),
                  ),
                ],
                const SizedBox(width: 6),
                IconButton.filled(
                  icon: _penaltyIcon(data, 18),
                  tooltip: _t.afIssuePenalty,
                  onPressed: () => _createPenaltyForDelegate(
                    context,
                    data,
                    distinctDaysCount: distinctDaysCount,
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  icon: const Icon(Icons.phonelink_erase_rounded, size: 18),
                  tooltip: _t.afUnbindDelegateDevice,
                  onPressed: () => _resetDelegateDevice(
                    context,
                    data['delegateUid']?.toString() ?? '',
                    delegateName,
                    orgId: data['organizationUID']?.toString(),
                    compId: data['companyUID']?.toString(),
                  ),
                ),
                const Spacer(),
                if (_canDeleteLogs)
                  IconButton.filled(
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    tooltip: _t.afDeleteLog,
                    onPressed: () =>
                        _deleteAuditLog(context, docId, delegateName),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabSwitcherCard(
    ColorScheme colorScheme,
    bool isArabic, {
    int? violationsCount,
    int? pendingRequestsCount,
    bool isHorizontal = false,
  }) {
    if (isHorizontal) {
      return Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: _buildTabCardItem(
                title: _t.afTabViolations,
                icon: Icons.security_rounded,
                isSelected: _currentTab == 'violations',
                count: violationsCount,
                colorScheme: colorScheme,
                onTap: () {
                  if (_currentTab != 'violations') {
                    setState(() => _currentTab = 'violations');
                  }
                },
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _buildTabCardItem(
                title: _t.afTabDevices,
                icon: Icons.phonelink_lock_rounded,
                isSelected: _currentTab == 'devices',
                count: pendingRequestsCount,
                isWarningBadge: (pendingRequestsCount ?? 0) > 0,
                colorScheme: colorScheme,
                onTap: () {
                  if (_currentTab != 'devices') {
                    setState(() => _currentTab = 'devices');
                    _fetchDelegatesIfNeeded();
                  }
                },
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withValues(alpha: 0.6),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.layers_rounded,
                  color: colorScheme.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _t.afSectionsTitle,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _t.afSectionsSubtitle,
                      style: HrFont.labelSmallOf(
                        context,
                      )?.copyWith(color: colorScheme.onSurfaceVariant),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            height: 1,
          ),
          const Spacer(),
          // Tab 1: Fraud Violations
          _buildTabCardItem(
            title: _t.afTabViolations,
            icon: Icons.security_rounded,
            isSelected: _currentTab == 'violations',
            count: violationsCount,
            colorScheme: colorScheme,
            onTap: () {
              if (_currentTab != 'violations') {
                setState(() => _currentTab = 'violations');
              }
            },
          ),
          const SizedBox(height: 6),
          // Tab 2: Device Binding
          _buildTabCardItem(
            title: _t.afTabDevices,
            icon: Icons.phonelink_lock_rounded,
            isSelected: _currentTab == 'devices',
            count: pendingRequestsCount,
            isWarningBadge: (pendingRequestsCount ?? 0) > 0,
            colorScheme: colorScheme,
            onTap: () {
              if (_currentTab != 'devices') {
                setState(() => _currentTab = 'devices');
                _fetchDelegatesIfNeeded();
              }
            },
          ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildTabCardItem({
    required String title,
    required IconData icon,
    required bool isSelected,
    required ColorScheme colorScheme,
    required VoidCallback onTap,
    int? count,
    bool isWarningBadge = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        hoverColor: colorScheme.primary.withValues(alpha: 0.08),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? colorScheme.primary
                : colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.outlineVariant.withValues(alpha: 0.5),
              width: isSelected ? 1.2 : 0.8,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: colorScheme.primary.withValues(alpha: 0.25),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? colorScheme.onPrimary : colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected
                        ? colorScheme.onPrimary
                        : colorScheme.onSurface,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (count != null && count > 0) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (isWarningBadge
                              ? colorScheme.error
                              : colorScheme.onPrimary.withValues(alpha: 0.25))
                        : (isWarningBadge
                              ? colorScheme.errorContainer
                              : colorScheme.primaryContainer),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: HrFont.labelSmallOf(context)?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isSelected
                          ? colorScheme.onPrimary
                          : (isWarningBadge
                                ? colorScheme.onErrorContainer
                                : colorScheme.onPrimaryContainer),
                    ),
                  ),
                ),
              ],
              if (isSelected && (count == null || count == 0)) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: colorScheme.onPrimary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterToolbar({
    required ColorScheme colorScheme,
    required bool isArabic,
    required List<Map<String, dynamic>> allLogs,
    required List<Map<String, dynamic>> filteredLogs,
    required List<String> detectedBranches,
    required FraudLogPeriod period,
  }) {
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.15;
    // 1. Search text field
    final searchField = SizedBox(
      height: 44,
      child: TextField(
        controller: _searchController,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: colorScheme.onSurface),
        textInputAction: TextInputAction.search,
        // HR web filters as the user types (TAS-154).
        onChanged: _liveSearch
            ? (val) => setState(() => _searchQuery = val.trim())
            : null,
        onSubmitted: (val) {
          setState(() => _searchQuery = val.trim());
        },
        decoration: InputDecoration(
          hintText: _t.afSearchHint,
          hintStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w400,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 19,
            color: colorScheme.primary,
          ),
          suffixIcon:
              _searchController.text.isNotEmpty || _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear_rounded, size: 16),
                  tooltip: _t.afClearSearch,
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
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
          ),
        ),
      ),
    );

    // 2. Search action button
    final searchButton = SizedBox(
      width: 44,
      height: 44,
      child: IconButton.filled(
        onPressed: () {
          setState(() => _searchQuery = _searchController.text.trim());
          FocusScope.of(context).unfocus();
        },
        icon: const Icon(Icons.search_rounded, size: 19),
        tooltip: _t.afRunSearch,
        style: IconButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          padding: EdgeInsets.zero,
        ),
      ),
    );

    // 3. Branch Filter Dropdown (M3 via PopupMenuButton)
    final branchDropdown = PopupMenuButton<String>(
      tooltip: _t.afFilterBranches,
      initialValue:
          (detectedBranches.contains(_selectedBranchFilter) ||
              _selectedBranchFilter == 'all')
          ? _selectedBranchFilter
          : 'all',
      color: colorScheme.surfaceContainerHigh,
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      onSelected: (val) {
        setState(() => _selectedBranchFilter = val);
      },
      itemBuilder: (context) {
        return [
          PopupMenuItem<String>(
            value: 'all',
            child: Row(
              children: [
                Icon(
                  Icons.storefront_rounded,
                  size: 18,
                  color: _selectedBranchFilter == 'all'
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t.afAllDetectedBranches,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: _selectedBranchFilter == 'all'
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: _selectedBranchFilter == 'all'
                          ? colorScheme.primary
                          : colorScheme.onSurface,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${allLogs.length}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (_selectedBranchFilter == 'all') ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: colorScheme.primary,
                  ),
                ],
              ],
            ),
          ),
          ...detectedBranches.map((branchName) {
            final branchLogsCount = allLogs
                .where((l) => _resolveBranchName(l).trim() == branchName)
                .length;
            final isSelected = _selectedBranchFilter == branchName;
            return PopupMenuItem<String>(
              value: branchName,
              child: Row(
                children: [
                  Icon(
                    Icons.location_on_rounded,
                    size: 18,
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _branchLabel(branchName),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.onSurface,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$branchLogsCount',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (isSelected) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                  ],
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
          color: colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: _selectedBranchFilter != 'all'
                ? colorScheme.primary
                : colorScheme.outlineVariant.withValues(alpha: 0.35),
            width: _selectedBranchFilter != 'all' ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(
              Icons.storefront_rounded,
              size: 18,
              color: _selectedBranchFilter != 'all'
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _selectedBranchFilter == 'all'
                    ? _t.afAllBranchesCount(allLogs.length)
                    : '${_branchLabel(_selectedBranchFilter)} (${allLogs.where((l) => _resolveBranchName(l).trim() == _selectedBranchFilter).length})',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: _selectedBranchFilter != 'all'
                      ? colorScheme.primary
                      : colorScheme.onSurface,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.expand_more_rounded,
              size: 18,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );

    // 4. TAS-1144: the period that is read (same look as the branch filter).
    final periodDropdown = PopupMenuButton<FraudLogPeriodKind>(
      key: const Key('fraud_log_period'),
      tooltip: _t.afPeriodTooltip,
      initialValue: period.kind,
      color: colorScheme.surfaceContainerHigh,
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      onSelected: _choosePeriod,
      itemBuilder: (context) => [
        for (final (kind, label) in [
          (FraudLogPeriodKind.today, _t.afPeriodToday),
          (FraudLogPeriodKind.last7Days, _t.afPeriodLast7),
          (FraudLogPeriodKind.last30Days, _t.afPeriodLast30),
          (FraudLogPeriodKind.custom, _t.afPeriodCustom),
        ])
          PopupMenuItem(value: kind, child: Text(label)),
      ],
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.date_range_rounded,
              size: 18,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _periodLabel(period),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.expand_more_rounded,
              size: 18,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 768;
        if (isDesktop) {
          return Row(
            children: [
              Expanded(child: searchField),
              if (!widget.hrWebLayout) ...[
                const SizedBox(width: 8),
                searchButton,
              ],
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 180, maxWidth: 280),
                child: branchDropdown,
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 180, maxWidth: 240),
                child: periodDropdown,
              ),
            ],
          );
        } else {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: searchField),
                  if (!_liveSearch) ...[const SizedBox(width: 8), searchButton],
                ],
              ),
              const SizedBox(height: 8),
              if (_sectioned)
                Flex(
                  direction: largeText ? Axis.vertical : Axis.horizontal,
                  spacing: TashilSpacing.sm,
                  crossAxisAlignment: largeText
                      ? CrossAxisAlignment.stretch
                      : CrossAxisAlignment.center,
                  children: [
                    if (largeText)
                      periodDropdown
                    else
                      Expanded(child: periodDropdown),
                    if (largeText)
                      branchDropdown
                    else
                      Expanded(child: branchDropdown),
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(flex: 11, child: branchDropdown),
                    const SizedBox(width: 8),
                    Expanded(flex: 10, child: periodDropdown),
                  ],
                ),
            ],
          );
        }
      },
    );
  }

  Widget _buildDeviceBindingSection(ColorScheme colorScheme, bool isArabic) {
    // TAS-738: by `scopeKeys`, so a request of a delegate in several chains
    // shows for every one of them (same scope as the requests screen).
    final col = (widget.firestore ?? FirebaseFirestore.instance).collection(
      deviceUnbindRequestsCollection,
    );
    final scope = DeviceUnbindRequestsScope.of(widget.delegate);
    Query requestsQuery = col;
    if (scope.hasScope) {
      requestsQuery = scope.apply(col)!;
    } else if (_isCompanyScoped) {
      requestsQuery = DeviceUnbindRequestsScope.company(
        widget.delegate.companyUID,
      ).apply(col)!;
    } else if (_isOrgScoped) {
      requestsQuery = col.where(
        DeviceUnbindRequestsScope.field,
        arrayContains: DeviceUnbindRequestsScope.orgKey(
          widget.delegate.organizationUID,
        ),
      );
    }

    return StreamBuilder<QuerySnapshot>(
      stream: _memoStream('unbind', requestsQuery),
      builder: (context, requestsSnapshot) {
        if (requestsSnapshot.connectionState == ConnectionState.waiting &&
            !requestsSnapshot.hasData) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ),
          );
        }

        // Process unbind requests
        final reqDocs = requestsSnapshot.data?.docs ?? [];
        final allRequests = reqDocs.map((d) {
          final data = d.data() as Map<String, dynamic>;
          return {'docId': d.id, ...data};
        }).toList();

        if (_isCompanyScoped) {
          allRequests.removeWhere((r) {
            final cId = (r['companyUID'] ?? '').toString().trim();
            return cId.isNotEmpty && cId != widget.delegate.companyUID;
          });
        } else if (_isOrgScoped) {
          allRequests.removeWhere((r) {
            final oId = (r['organizationUID'] ?? '').toString().trim();
            return oId.isNotEmpty && oId != widget.delegate.organizationUID;
          });
        }

        allRequests.sort((a, b) {
          final aTime = a['createdAt'];
          final bTime = b['createdAt'];
          if (aTime is Timestamp && bTime is Timestamp) {
            return bTime.compareTo(aTime);
          }
          return 0;
        });

        final pendingRequests = allRequests
            .where((r) => r['status'] == 'pending')
            .toList();

        final isRequestsView = _deviceStatusFilter == 'requests';

        // Filter requests when on requests view
        final filteredRequests = pendingRequests.where((req) {
          if (_deviceSearchQuery.isNotEmpty) {
            final q = _deviceSearchQuery.toLowerCase();
            final name = (req['delegateName'] ?? '').toString().toLowerCase();
            final phone = (req['delegatePhone'] ?? '').toString().toLowerCase();
            final comp = (req['companyName'] ?? '').toString().toLowerCase();
            final bDev = (req['boundDeviceModel'] ?? '')
                .toString()
                .toLowerCase();
            final rDev = (req['requestedDeviceModel'] ?? '')
                .toString()
                .toLowerCase();

            if (!name.contains(q) &&
                !phone.contains(q) &&
                !comp.contains(q) &&
                !bDev.contains(q) &&
                !rDev.contains(q)) {
              return false;
            }
          }
          return true;
        }).toList();

        // Lazy load delegates if user switched to delegates view and not yet loaded
        if (!isRequestsView &&
            _cachedDelegatesList == null &&
            !_isLoadingDelegates) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _fetchDelegatesIfNeeded();
          });
        }

        // Filter delegates if loaded
        final delegatesList = _cachedDelegatesList ?? [];
        final filteredDelegates = delegatesList.where((d) {
          final boundId = d['boundDeviceId']?.toString().trim() ?? '';
          if (_deviceStatusFilter == 'locked' && boundId.isEmpty) return false;
          if (_deviceStatusFilter == 'unbound' && boundId.isNotEmpty)
            return false;

          if (_deviceSearchQuery.isNotEmpty) {
            final q = _deviceSearchQuery.toLowerCase();
            final name = (d['fullName'] ?? d['firstName'] ?? '')
                .toString()
                .toLowerCase();
            final phone = (d['phoneNumber'] ?? '').toString().toLowerCase();
            final comp = (d['companyName'] ?? '').toString().toLowerCase();
            final dev = (d['boundDeviceModel'] ?? '').toString().toLowerCase();

            if (!name.contains(q) &&
                !phone.contains(q) &&
                !comp.contains(q) &&
                !dev.contains(q)) {
              return false;
            }
          }
          return true;
        }).toList();

        final currentCount = isRequestsView
            ? filteredRequests.length
            : filteredDelegates.length;

        final totalDelegatesStr = _cachedTotalDelegatesCount != null
            ? '$_cachedTotalDelegatesCount'
            : (_isLoadingDelegates ? '...' : '—');
        final lockedStr = _cachedLockedCount != null
            ? '$_cachedLockedCount'
            : (_isLoadingDelegates ? '...' : '—');
        final unboundStr = _cachedUnboundCount != null
            ? '$_cachedUnboundCount'
            : (_isLoadingDelegates ? '...' : '—');

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Device Binding Header Banner (3/4) & Tab Switcher Card (1/4)
              if (!_sectioned)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isDesktop = constraints.maxWidth >= 768;
                    final deviceBanner = Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.6,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: colorScheme.primaryContainer,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.phonelink_lock_rounded,
                                  color: colorScheme.onPrimaryContainer,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _t.afBindingTitle,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            color: colorScheme.onSurface,
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _t.afBindingSubtitle,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildStatBox(
                                  colorScheme: colorScheme,
                                  title: _t.afStatDelegates,
                                  value: totalDelegatesStr,
                                  icon: Icons.people_outline_rounded,
                                  isHighlight: _deviceStatusFilter == 'all',
                                  onTap: () {
                                    setState(() {
                                      _deviceStatusFilter = 'all';
                                      _deviceSearchQuery = '';
                                      _deviceSearchController.clear();
                                    });
                                    if (_cachedDelegatesList == null) {
                                      _fetchDelegatesIfNeeded();
                                    }
                                  },
                                ),
                                const SizedBox(width: 6),
                                _buildStatBox(
                                  colorScheme: colorScheme,
                                  title: _t.afStatBound,
                                  value: lockedStr,
                                  icon: Icons.lock_rounded,
                                  isHighlight: _deviceStatusFilter == 'locked',
                                  onTap: () {
                                    setState(() {
                                      _deviceStatusFilter = 'locked';
                                      _deviceSearchQuery = '';
                                      _deviceSearchController.clear();
                                    });
                                    if (_cachedDelegatesList == null) {
                                      _fetchDelegatesIfNeeded();
                                    }
                                  },
                                ),
                                const SizedBox(width: 6),
                                _buildStatBox(
                                  colorScheme: colorScheme,
                                  title: _t.afStatAvailable,
                                  value: unboundStr,
                                  icon: Icons.lock_open_rounded,
                                  isHighlight: _deviceStatusFilter == 'unbound',
                                  onTap: () {
                                    setState(() {
                                      _deviceStatusFilter = 'unbound';
                                      _deviceSearchQuery = '';
                                      _deviceSearchController.clear();
                                    });
                                    if (_cachedDelegatesList == null) {
                                      _fetchDelegatesIfNeeded();
                                    }
                                  },
                                ),
                                const SizedBox(width: 6),
                                _buildStatBox(
                                  colorScheme: colorScheme,
                                  title: _t.afStatUnbindRequests,
                                  value: '${pendingRequests.length}',
                                  icon: Icons.phonelink_erase_rounded,
                                  isHighlight: isRequestsView,
                                  highlightColor: pendingRequests.isNotEmpty
                                      ? colorScheme.errorContainer
                                      : colorScheme.primaryContainer,
                                  onHighlightColor: pendingRequests.isNotEmpty
                                      ? colorScheme.onErrorContainer
                                      : colorScheme.onPrimaryContainer,
                                  onTap: () => setState(() {
                                    _deviceStatusFilter = 'requests';
                                    _deviceSearchQuery = '';
                                    _deviceSearchController.clear();
                                  }),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );

                    if (isDesktop) {
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 3, child: deviceBanner),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 1,
                              child: _buildTabSwitcherCard(
                                colorScheme,
                                isArabic,
                                pendingRequestsCount: pendingRequests.length,
                              ),
                            ),
                          ],
                        ),
                      );
                    } else {
                      return Column(
                        children: [
                          _buildTabSwitcherCard(
                            colorScheme,
                            isArabic,
                            pendingRequestsCount: pendingRequests.length,
                            isHorizontal: true,
                          ),
                          const SizedBox(height: 10),
                          deviceBanner,
                        ],
                      );
                    }
                  },
                ),

              if (!_sectioned) const SizedBox(height: 12),

              // 2. Search Bar with Light/Smaller Hint Style
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: TextField(
                        controller: _deviceSearchController,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                        textInputAction: TextInputAction.search,
                        onChanged: _liveSearch
                            ? (val) => setState(
                                () => _deviceSearchQuery = val.trim(),
                              )
                            : null,
                        onSubmitted: (val) {
                          setState(() => _deviceSearchQuery = val.trim());
                        },
                        decoration: InputDecoration(
                          hintText: isRequestsView
                              ? _t.afDeviceSearchHintRequests
                              : _t.afDeviceSearchHintAll,
                          hintStyle: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontWeight: FontWeight.w300,
                                color: colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: colorScheme.primary,
                          ),
                          suffixIcon:
                              _deviceSearchController.text.isNotEmpty ||
                                  _deviceSearchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.clear_rounded,
                                    size: 16,
                                  ),
                                  tooltip: _t.afClearSearch,
                                  onPressed: () {
                                    _deviceSearchController.clear();
                                    setState(() => _deviceSearchQuery = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: colorScheme.surfaceContainerHigh,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 0,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide(
                              color: colorScheme.outlineVariant.withValues(
                                alpha: 0.35,
                              ),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide(
                              color: colorScheme.primary,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (!_liveSearch) const SizedBox(width: 8),
                  if (!_liveSearch)
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: IconButton.filled(
                        onPressed: () {
                          setState(
                            () => _deviceSearchQuery = _deviceSearchController
                                .text
                                .trim(),
                          );
                          FocusScope.of(context).unfocus();
                        },
                        icon: const Icon(Icons.search_rounded, size: 19),
                        tooltip: _t.afSearch,
                        style: IconButton.styleFrom(
                          backgroundColor: colorScheme.primary,
                          foregroundColor: colorScheme.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                ],
              ),
              if (_deviceSearchQuery.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.filter_alt_rounded,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          isRequestsView
                              ? _t.afDeviceSearchResultsRequests(
                                  _deviceSearchQuery,
                                  currentCount,
                                )
                              : _t.afDeviceSearchResultsDelegates(
                                  _deviceSearchQuery,
                                  currentCount,
                                ),
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          _deviceSearchController.clear();
                          setState(() => _deviceSearchQuery = '');
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _t.afClear,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.error,
                                  ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: colorScheme.error,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 10),

              // 3. Dropdown Menu Filter
              if (_sectioned)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ButtonGroup<String>(
                    variant: ButtonGroupVariant.connected,
                    selected: {_deviceStatusFilter},
                    onSelectionChanged: (v) =>
                        setState(() => _deviceStatusFilter = v.first),
                    items: [
                      ButtonGroupItem(
                        value: 'all',
                        label: _t.filterAllCount(Bidi.ltr(totalDelegatesStr)),
                      ),
                      ButtonGroupItem(
                        value: 'locked',
                        label: _t.filterBoundCount(Bidi.ltr(lockedStr)),
                      ),
                      ButtonGroupItem(
                        value: 'unbound',
                        label: _t.filterUnboundCount(Bidi.ltr(unboundStr)),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isRequestsView && pendingRequests.isNotEmpty
                          ? colorScheme.error.withValues(alpha: 0.5)
                          : colorScheme.outlineVariant.withValues(alpha: 0.4),
                      width: isRequestsView && pendingRequests.isNotEmpty
                          ? 1.5
                          : 1.0,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _deviceStatusFilter,
                      isExpanded: true,
                      borderRadius: BorderRadius.circular(14),
                      icon: Icon(
                        Icons.arrow_drop_down_rounded,
                        color: isRequestsView && pendingRequests.isNotEmpty
                            ? colorScheme.error
                            : colorScheme.primary,
                        size: 28,
                      ),
                      items: [
                        DropdownMenuItem<String>(
                          value: 'requests',
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: pendingRequests.isNotEmpty
                                      ? colorScheme.errorContainer
                                      : colorScheme.primaryContainer.withValues(
                                          alpha: 0.5,
                                        ),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.phonelink_erase_rounded,
                                  size: 16,
                                  color: pendingRequests.isNotEmpty
                                      ? colorScheme.onErrorContainer
                                      : colorScheme.primary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _t.afUnbindRequestsCount(
                                    pendingRequests.length,
                                  ),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight: isRequestsView
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                        color:
                                            isRequestsView &&
                                                pendingRequests.isNotEmpty
                                            ? colorScheme.error
                                            : colorScheme.onSurface,
                                      ),
                                ),
                              ),
                              if (pendingRequests.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.error,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    _t.afPendingCount(pendingRequests.length),
                                    style: HrFont.labelSmallOf(context)
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: colorScheme.onError,
                                        ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        DropdownMenuItem<String>(
                          value: 'locked',
                          child: Row(
                            children: [
                              Icon(
                                Icons.lock_rounded,
                                size: 18,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _cachedLockedCount != null
                                      ? _t.afBoundDevicesCount(
                                          _cachedLockedCount!,
                                        )
                                      : _t.afBoundDevices,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight:
                                            _deviceStatusFilter == 'locked'
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        DropdownMenuItem<String>(
                          value: 'unbound',
                          child: Row(
                            children: [
                              Icon(
                                Icons.lock_open_rounded,
                                size: 18,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _cachedUnboundCount != null
                                      ? _t.afAvailableDevicesCount(
                                          _cachedUnboundCount!,
                                        )
                                      : _t.afAvailableDevices,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight:
                                            _deviceStatusFilter == 'unbound'
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        DropdownMenuItem<String>(
                          value: 'all',
                          child: Row(
                            children: [
                              Icon(
                                Icons.people_outline_rounded,
                                size: 18,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _cachedTotalDelegatesCount != null
                                      ? _t.afAllDelegatesDevicesCount(
                                          _cachedTotalDelegatesCount!,
                                        )
                                      : _t.afAllDelegatesDevices,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight: _deviceStatusFilter == 'all'
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _deviceStatusFilter = val;
                            _deviceSearchQuery = '';
                            _deviceSearchController.clear();
                          });
                          if (val != 'requests' &&
                              _cachedDelegatesList == null) {
                            _fetchDelegatesIfNeeded();
                          }
                        }
                      },
                    ),
                  ),
                ),

              const SizedBox(height: 12),

              // 4. Section Content
              if (isRequestsView) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _t.afUnbindRequestsUnderReview(filteredRequests.length),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (pendingRequests.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _t.afNeedsAction,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onErrorContainer,
                              ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (filteredRequests.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        children: [
                          Icon(
                            pendingRequests.isEmpty
                                ? Icons.task_alt_rounded
                                : Icons.search_off_rounded,
                            size: 48,
                            color: pendingRequests.isEmpty
                                ? colorScheme.primary
                                : colorScheme.outlineVariant,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            pendingRequests.isEmpty
                                ? _t.afNoPendingUnbind
                                : _t.afNoMatchingUnbind,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.onSurface,
                                ),
                          ),
                          if (pendingRequests.isEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              _t.afAllDevicesRegular,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.tonalIcon(
                              onPressed: () {
                                setState(() {
                                  _deviceStatusFilter = 'all';
                                });
                                _fetchDelegatesIfNeeded();
                              },
                              icon: const Icon(
                                Icons.people_outline_rounded,
                                size: 18,
                              ),
                              label: Text(_t.afBrowseAllDelegates),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filteredRequests.length,
                    itemBuilder: (context, index) {
                      final req = filteredRequests[index];
                      return _buildUnbindRequestCard(
                        context,
                        colorScheme,
                        req,
                        isArabic,
                      );
                    },
                  ),
              ] else ...[
                if (_isLoadingDelegates)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(36),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 14),
                          Text(
                            _t.afLoadingDevices,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_cachedDelegatesList == null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        children: [
                          Icon(
                            Icons.cloud_download_outlined,
                            size: 48,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _t.afTapToLoadDevices,
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.tonalIcon(
                            onPressed: () =>
                                _fetchDelegatesIfNeeded(forceRefresh: true),
                            icon: const Icon(Icons.download_rounded),
                            label: Text(_t.afLoadNow),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _t.afDelegatesListCount(filteredDelegates.length),
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                      if (!_sectioned)
                        IconButton(
                          onPressed: () =>
                              _fetchDelegatesIfNeeded(forceRefresh: true),
                          icon: const Icon(Icons.refresh_rounded, size: 20),
                          tooltip: _t.afRefreshDelegates,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (filteredDelegates.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          children: [
                            Icon(
                              Icons.person_search_rounded,
                              size: 48,
                              color: colorScheme.outlineVariant,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _t.afNoMatchingDelegates,
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filteredDelegates.length,
                      itemBuilder: (context, index) {
                        final item = filteredDelegates[index];
                        return _buildDelegateDeviceCard(
                          context,
                          colorScheme,
                          item,
                        );
                      },
                    ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildUnbindRequestCard(
    BuildContext context,
    ColorScheme colorScheme,
    Map<String, dynamic> req,
    bool isArabic,
  ) {
    final name = (req['delegateName'] ?? _t.afDelegate).toString();
    final phone = (req['delegatePhone'] ?? '').toString();
    final company = (req['companyName'] ?? '').toString();
    final boundDevice = (req['boundDeviceModel'] ?? _t.afUnspecified)
        .toString();
    final reqDevice = (req['requestedDeviceModel'] ?? _t.afUnspecified)
        .toString();
    final reason = (req['reason'] ?? '').toString();

    DateTime? reqDate;
    if (req['createdAt'] is Timestamp) {
      reqDate = (req['createdAt'] as Timestamp).toDate();
    } else if (req['createdAt'] != null) {
      reqDate = DateTime.tryParse(req['createdAt'].toString());
    }
    final reqDateStr = reqDate != null
        ? DateFormat('yyyy-MM-dd hh:mm a').format(reqDate)
        : '';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1.5,
      // TAS-605: one card style; the request state shows in its label.
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Delegate Info Header
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  radius: 20,
                  child: const Icon(Icons.phonelink_erase_rounded, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (phone.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        Text(
                          phone,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
                if (company.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      company,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Divider(
              height: 1,
              color: colorScheme.outlineVariant.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 10),

            // Devices Comparison Box
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.phone_locked_rounded,
                        size: 16,
                        color: colorScheme.error,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _t.afBoundNow,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          boundDevice,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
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
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _t.afRequestedDevice,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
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
                    alpha: 0.4,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _t.afReason(reason),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],

            if (reqDateStr.isNotEmpty) ...[
              const SizedBox(height: 6),
              Align(
                alignment: isArabic
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                child: Text(
                  _t.afRequestDate(reqDateStr),
                  style: HrFont.labelSmallOf(
                    context,
                  )?.copyWith(color: colorScheme.outline),
                ),
              ),
            ],

            const SizedBox(height: 12),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => _rejectUnbindRequest(req),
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
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => _approveUnbindRequest(req),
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
        ),
      ),
    );
  }

  Future<void> _approveUnbindRequest(Map<String, dynamic> requestData) async {
    final requestId = requestData['docId']?.toString() ?? '';
    final delegateUid = requestData['delegateUid']?.toString() ?? '';
    final delegateName =
        requestData['delegateName']?.toString() ?? _t.afTheDelegate;
    final orgId =
        requestData['organizationUID']?.toString() ??
        widget.delegate.organizationUID;
    final compId = requestData['companyUID']?.toString();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              color: Theme.of(ctx).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              DeviceUnbindLabels.of(context).approveTitle,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(_t.afApproveUnbindBody(delegateName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t.afCancel),
          ),
          TextButton(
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
        adminUid: widget.delegate.uid,
        adminName: widget.delegate.fullName.isNotEmpty
            ? widget.delegate.fullName
            : widget.delegate.firstName,
        firestore: widget.firestore,
      );

      if (_cachedDelegatesList != null) {
        final index = _cachedDelegatesList!.indexWhere(
          (d) => d['uid'] == delegateUid || d['docId'] == delegateUid,
        );
        if (index != -1) {
          final oldBound =
              _cachedDelegatesList![index]['boundDeviceId']
                  ?.toString()
                  .trim() ??
              '';
          _cachedDelegatesList![index]['boundDeviceId'] = '';
          _cachedDelegatesList![index]['boundDeviceModel'] = '';
          _cachedDelegatesList![index]['boundDeviceBrand'] = '';
          _cachedDelegatesList![index]['boundDeviceLockedAt'] = null;
          if (oldBound.isNotEmpty) {
            final currentLocked = _cachedLockedCount ?? 0;
            final currentUnbound = _cachedUnboundCount ?? 0;
            final newLocked = (currentLocked - 1).clamp(0, 999999);
            final newUnbound = currentUnbound + 1;
            if (mounted) {
              setState(() {
                _cachedLockedCount = newLocked;
                _cachedUnboundCount = newUnbound;
              });
            }
            SharedPreferences.getInstance().then((prefs) {
              prefs.setInt('cached_device_locked_count', newLocked);
              prefs.setInt('cached_device_unbound_count', newUnbound);
            }).ignore();
          }
        }
      }

      if (mounted) {
        showTashilSnackBar(context, _t.afApproveUnbindDone(delegateName));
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
        showTashilSnackBar(context, _t.afApproveUnbindError('$e'));
      }
    }
  }

  Future<void> _rejectUnbindRequest(Map<String, dynamic> requestData) async {
    final requestId = requestData['docId']?.toString() ?? '';
    final delegateUid = requestData['delegateUid']?.toString() ?? '';
    final delegateName =
        requestData['delegateName']?.toString() ?? _t.afTheDelegate;
    final reasonController = TextEditingController();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.cancel_outlined, color: Theme.of(ctx).colorScheme.error),
            const SizedBox(width: 8),
            Text(
              DeviceUnbindLabels.of(context).rejectTitle,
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
            Text(_t.afRejectUnbindBody(delegateName)),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: InputDecoration(
                labelText: _t.afRejectReasonLabel,
                hintText: _t.afRejectReasonHint,
                border: const OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t.afCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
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
        adminUid: widget.delegate.uid,
        adminName: widget.delegate.fullName.isNotEmpty
            ? widget.delegate.fullName
            : widget.delegate.firstName,
        reason: reasonController.text.trim().isNotEmpty
            ? reasonController.text.trim()
            : null,
        firestore: widget.firestore,
      );

      if (mounted) {
        showTashilSnackBar(context, _t.afRejectUnbindDone(delegateName));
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
        showTashilSnackBar(context, _t.afRejectUnbindError('$e'));
      }
    }
  }

  Widget _buildDelegateDeviceCard(
    BuildContext context,
    ColorScheme colorScheme,
    Map<String, dynamic> delegateData,
  ) {
    final name =
        (delegateData['fullName'] ?? delegateData['firstName'] ?? _t.afDelegate)
            .toString();
    final phone = (delegateData['phoneNumber'] ?? '').toString();
    final company = (delegateData['companyName'] ?? '').toString();
    final boundDeviceModel =
        (delegateData['boundDeviceModel'] as String?)?.trim() ?? '';
    final boundDeviceId =
        (delegateData['boundDeviceId'] as String?)?.trim() ?? '';
    final isLocked = boundDeviceId.isNotEmpty;
    final delegateUid =
        delegateData['docId']?.toString() ??
        delegateData['uid']?.toString() ??
        '';
    final orgId = delegateData['organizationUID']?.toString();
    final compId = delegateData['companyUID']?.toString();

    DateTime? boundAt;
    if (delegateData['deviceBoundAt'] is Timestamp) {
      boundAt = (delegateData['deviceBoundAt'] as Timestamp).toDate();
    } else if (delegateData['deviceBoundAt'] != null) {
      boundAt = DateTime.tryParse(delegateData['deviceBoundAt'].toString());
    }

    final boundDateStr = boundAt != null
        ? DateFormat('yyyy-MM-dd hh:mm a').format(boundAt)
        : '';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  // TAS-664: primary in both states (TAS-384); the icon tells
                  // locked from unlocked.
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  radius: 18,
                  child: Icon(
                    isLocked
                        ? Icons.phonelink_lock_rounded
                        : Icons.phonelink_setup_rounded,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (phone.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        Text(
                          phone,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
                if (company.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      company,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Divider(
              height: 1,
              color: colorScheme.outlineVariant.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 8),
            if (isLocked) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.phone_android_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _t.afBoundDevice(boundDeviceModel),
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.onSurface,
                                ),
                          ),
                          if (boundDateStr.isNotEmpty)
                            Text(
                              _t.afBoundDate(boundDateStr),
                              style: HrFont.labelSmallOf(
                                context,
                              )?.copyWith(color: colorScheme.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                    IconButton.filled(
                      onPressed: () => _resetDelegateDevice(
                        context,
                        delegateUid,
                        name,
                        orgId: orgId,
                        compId: compId,
                      ),
                      icon: const Icon(Icons.phonelink_erase_rounded, size: 18),
                      tooltip: _t.afUnbindDeviceTitle,
                    ),
                  ],
                ),
              ),
            ] else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.lock_open_rounded,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _t.afAvailableToBind,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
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
    );
  }
}

import 'package:delegate_app/features/attendance/domain/attendance_auto_close.dart';
import 'package:delegate_app/features/attendance/domain/missing_check_out_rule.dart';
import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'package:delegate_app/core/services/branches_session_cache.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/attendance/data/attendance_viewer_scope.dart';
import 'package:delegate_app/features/hr/data/hr_day_scope.dart';
import 'package:delegate_app/core/widgets/branch_name_label.dart';
import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/utils/file_download_helper.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/core/widgets/tashil_icon_button.dart';
import 'package:delegate_app/core/attendance/attendance_branch_resolve.dart';
import 'package:delegate_app/features/admin/data/models/branch_model.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_attendance_adjustments_screen.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';
import 'package:delegate_app/features/hr/presentation/hr_shell_nav.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_empty_state.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_inner_page.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_manual_attendance.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/web/hr_system/hr_shell_link.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// Arabic texts for callers without a BuildContext (tests, old getters).
AppLocalizations _arabicL10n() => lookupAppLocalizations(const Locale('ar'));

/// Model representing a single attendance session for a delegate
class DelegateAttendanceSession {
  final String id;
  final DateTime checkInTime;
  final DateTime? checkOutTime;
  final String branchName;
  final String? deviceInfo;
  final double? latitude;
  final double? longitude;
  final double? distanceMeters;
  final bool? isInsideGeofence;
  final String? checkOutDeviceInfo;
  final double? checkOutLatitude;
  final double? checkOutLongitude;
  final String? checkOutDocId;
  final bool isManuallyAdjusted;
  final String? lastAdjustedBy;
  final DateTime? lastAdjustedAt;
  final String? adjustmentReason;
  final bool isAutoCheckOut;
  final String? autoCheckOutReason;

  /// Server verdict (TAS-361): the check-out was made outside the branch
  /// (radius + 50 m). Written by the attendance trigger, never by the app.
  final bool checkOutOutsideBranch;
  final double? checkOutDistanceMeters;

  /// TAS-362: a forgotten session (no real check-out) counts zero hours
  /// until HR sets the check-out. Shown as «انصراف مش متسجل».
  final bool isMissingCheckOut;

  /// TAS-363: check-in / check-out saved on the phone without network and
  /// sent later. A flag for HR review only: the hours already count.
  final OfflineAttendanceFlag offline;

  /// TAS-445: the QR verdict needs HR review (tooltip text), or null.
  final String? qrReview;

  /// TAS-395: a full session HR added by hand (hrAddManualAttendance).
  final bool isManualEntry;

  const DelegateAttendanceSession({
    required this.id,
    required this.checkInTime,
    this.checkOutTime,
    required this.branchName,
    this.deviceInfo,
    this.latitude,
    this.longitude,
    this.distanceMeters,
    this.isInsideGeofence,
    this.checkOutDeviceInfo,
    this.checkOutLatitude,
    this.checkOutLongitude,
    this.checkOutDocId,
    this.isManuallyAdjusted = false,
    this.lastAdjustedBy,
    this.lastAdjustedAt,
    this.adjustmentReason,
    this.isAutoCheckOut = false,
    this.autoCheckOutReason,
    this.checkOutOutsideBranch = false,
    this.checkOutDistanceMeters,
    this.isMissingCheckOut = false,
    this.offline = OfflineAttendanceFlag.none,
    this.qrReview,
    this.isManualEntry = false,
  });

  /// Duration worked in this session (if check-out exists)
  Duration? get duration {
    if (isMissingCheckOut) return Duration.zero;
    if (checkOutTime == null) return null;
    return checkOutTime!.difference(checkInTime);
  }

  /// Whether the session is currently ongoing (no check-out yet and within
  /// the 11.5 h shift). TAS-530: from the rule date this holds across
  /// midnight too (`MissingCheckOutRule.isRunning`).
  bool get isOngoing => isOngoingAt(DateTime.now());

  @visibleForTesting
  bool isOngoingAt(DateTime now, {DateTime? ruleFrom}) {
    if (isAutoCheckOut || isMissingCheckOut) return false;
    return MissingCheckOutRule.isRunning(
      checkIn: checkInTime,
      checkOut: checkOutTime,
      now: now,
      ruleFrom: ruleFrom,
    );
  }

  /// Formatted duration string e.g. "8 س و 15 د"
  /// Arabic; screens use [formattedDurationOf] with the app language.
  String get formattedDuration => formattedDurationOf(_arabicL10n());

  String formattedDurationOf(AppLocalizations l10n) {
    if (isMissingCheckOut) return l10n.hrDetailMissingCheckOut;
    final d = duration;
    if (d == null) {
      return isOngoing ? l10n.hrDetailWorkingNow : l10n.hrDetailNotRecorded;
    }
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    if (hours > 0 && minutes > 0) {
      return l10n.hrDetailDurationHm(hours, minutes);
    } else if (hours > 0) {
      return l10n.hrDetailDurationHours(hours);
    } else {
      return l10n.hrDetailDurationMinutes(minutes);
    }
  }
}

/// Comprehensive HR Delegate Attendance Detail Screen
/// Displays full monthly check-in/check-out history, visited branches,
/// monthly analytics KPIs, month-by-month navigation, and export to CSV.
class HRDelegateAttendanceDetailScreen extends StatefulWidget {
  final Delegate delegate;
  final DateTime? initialMonth;
  final Map<String, Branch>? branchesByName;
  final Delegate? hrDelegate;

  /// True inside the web HR shell (TAS-145): the breadcrumb carries the
  /// title and the back button, so the page draws no app bar and shows its
  /// actions in a toolbar instead.
  final bool inShell;

  const HRDelegateAttendanceDetailScreen({
    super.key,
    required this.delegate,
    this.initialMonth,
    this.branchesByName,
    this.hrDelegate,
    this.inShell = false,
  });

  /// Tests swap in a fake Firestore for the reads.
  @visibleForTesting
  static FirebaseFirestore Function()? debugFirestore;

  /// Tests set the signed-in viewer's scope (TAS-980) instead of Auth.
  @visibleForTesting
  static Future<AttendanceViewerScope> Function()? debugViewerScope;

  @override
  State<HRDelegateAttendanceDetailScreen> createState() =>
      _HRDelegateAttendanceDetailScreenState();
}

/// Opens «سجل الحضور والانصراف التفصيلي» for [delegate] (TAS-145).
///
/// Inside the wide web HR shell it is an inner page with the breadcrumb
/// «current page › delegate name»; elsewhere (mobile, narrow web) it is
/// pushed full screen with its own app bar, as before.
Future<void> openHrDelegateAttendanceDetail(
  BuildContext context, {
  required Delegate delegate,
  DateTime? initialMonth,
  Map<String, Branch>? branchesByName,
  Delegate? hrDelegate,
}) {
  return pushHrInnerPage<void>(
    context,
    title: delegate.fullName,
    maxWidth: HrInnerPageWidth.wide,
    // Web address `/hr/<tab>/delegate/<id>` (TAS-190): the id only.
    urlPath: delegate.uid.trim().isEmpty
        ? null
        : hrDelegateDetailUrlPath(delegate.uid),
    builder: (_, inShell) => HRDelegateAttendanceDetailScreen(
      delegate: delegate,
      initialMonth: initialMonth,
      branchesByName: branchesByName,
      hrDelegate: hrDelegate,
      inShell: inShell,
    ),
  );
}

/// Title of the detail page when the delegate of its URL cannot be shown,
/// in Arabic (the page itself shows `attendanceLog` in the app language).
const String kHrDelegateDetailMissingTitle = 'سجل الحضور';

/// Opens the attendance detail of the delegate [delegateId] named by a web
/// URL (`/hr/<tab>/delegate/<id>`, TAS-190): a direct visit, a reload or the
/// browser forward button.
///
/// The delegate is read from Firestore and must be in [hrDelegate]'s
/// company. A missing id, a delegate of another company or a failed read
/// opens the same address with an [HrEmptyState] instead. [shouldOpen] is
/// asked after the read: false (the URL moved on meanwhile) opens nothing.
Future<void> openHrDelegateAttendanceDetailById(
  BuildContext context, {
  required String delegateId,
  required Delegate hrDelegate,
  bool Function()? shouldOpen,
}) async {
  final delegate = await loadHrDelegateForDetailUrl(
    firestore:
        HRDelegateAttendanceDetailScreen.debugFirestore?.call() ??
        FirebaseFirestore.instance,
    delegateId: delegateId,
    hrDelegate: hrDelegate,
  );
  if (!context.mounted || !(shouldOpen?.call() ?? true)) return;
  if (delegate != null) {
    return openHrDelegateAttendanceDetail(
      context,
      delegate: delegate,
      hrDelegate: hrDelegate,
    );
  }
  return pushHrInnerPage<void>(
    context,
    title: AppLocalizations.of(context)!.attendanceLog,
    maxWidth: HrInnerPageWidth.wide,
    urlPath: hrDelegateDetailUrlPath(delegateId),
    builder: (_, inShell) => _HrDelegateDetailMissing(inShell: inShell),
  );
}

/// The delegate of a detail URL (TAS-190), or null when there is no such
/// delegate in [hrDelegate]'s company (or chain) or the read fails.
///
/// Reads the company's delegate directory
/// (`organizations/{org}/companies/{company}/delegates/{id}`) first, then the
/// `users/{id}` profile, which must carry the same `companyUID`. A chain
/// account with no company (chain admin, TAS-980) gets the profile when it
/// is in its chain (`organizationUID` or `organizationUIDs`). With neither a
/// company nor a chain nothing is shown.
Future<Delegate?> loadHrDelegateForDetailUrl({
  required FirebaseFirestore firestore,
  required String delegateId,
  required Delegate hrDelegate,
}) async {
  final companyUID = hrDelegate.companyUID.trim();
  final id = delegateId.trim();
  final org = hrDelegate.organizationUID.trim();
  if (id.isEmpty) return null;
  if (companyUID.isEmpty) {
    if (org.isEmpty || org == 'all') return null;
    try {
      final doc = await firestore.collection('users').doc(id).get();
      final data = doc.data();
      if (doc.exists && data != null) {
        final orgs = <String>{
          data['organizationUID']?.toString().trim() ?? '',
          if (data['organizationUIDs'] is List)
            for (final o in data['organizationUIDs'] as List)
              o.toString().trim(),
        };
        if (orgs.contains(org)) {
          return DelegateModel.fromJson({
            ...Map<String, dynamic>.from(data),
            'organizationUID': org,
          }, id);
        }
      }
    } catch (_) {
      // The rules refuse users/{id} when the delegate's main chain is
      // another one (linked to this chain by organizationUIDs only, TAS-991):
      // fall back to the delegate's copy in this chain below.
    }
    return _chainDelegateCopy(firestore: firestore, delegateId: id, org: org);
  }
  if (org.isNotEmpty && org != 'all') {
    try {
      final doc = await firestore
          .collection('organizations')
          .doc(org)
          .collection('companies')
          .doc(companyUID)
          .collection('delegates')
          .doc(id)
          .get();
      final data = doc.data();
      if (doc.exists && data != null) {
        final fields = Map<String, dynamic>.from(data);
        final docCompany = fields['companyUID']?.toString().trim() ?? '';
        if (docCompany.isNotEmpty && docCompany != companyUID) return null;
        if (fields['organizationUID']?.toString().isEmpty ?? true) {
          fields['organizationUID'] = org;
        }
        fields['companyUID'] = companyUID;
        return DelegateModel.fromJson(fields, doc.id);
      }
    } catch (_) {
      // Fall back to the profile below.
    }
  }
  try {
    final doc = await firestore.collection('users').doc(id).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    if (data['companyUID']?.toString().trim() != companyUID) return null;
    return DelegateModel.fromJson(Map<String, dynamic>.from(data), doc.id);
  } catch (_) {
    // Another company's profile is denied by the rules: same empty state.
    return null;
  }
}

/// TAS-991: the delegate's copy in the chain admin's chain
/// (`organizations/{org}/companies/{c}/delegates/{id}`), read through
/// `collectionGroup('delegates')` with `organizationUID == org` and
/// `uid == id`, which `cgDelegateStaffReadOk` proves for a chain admin. The
/// copy under `organizations/$org/companies/` wins over other paths the
/// group also covers, in a stable order (by path), so a reload shows the same
/// one. Built with the requested [delegateId] and this chain, so the screen's
/// branches and a manual edit stay in the admin's chain. Null when there is
/// no such copy (e.g. a copy without `uid`) or the read fails.
Future<Delegate?> _chainDelegateCopy({
  required FirebaseFirestore firestore,
  required String delegateId,
  required String org,
}) async {
  try {
    final snap = await firestore
        .collectionGroup('delegates')
        .where('organizationUID', isEqualTo: org)
        .where('uid', isEqualTo: delegateId)
        .limit(5)
        .get();
    if (snap.docs.isEmpty) return null;
    final nested = 'organizations/$org/companies/';
    final docs = [...snap.docs]
      ..sort((a, b) {
        final an = a.reference.path.startsWith(nested) ? 0 : 1;
        final bn = b.reference.path.startsWith(nested) ? 0 : 1;
        return an != bn
            ? an.compareTo(bn)
            : a.reference.path.compareTo(b.reference.path);
      });
    return DelegateModel.fromJson({
      ...docs.first.data(),
      'organizationUID': org,
    }, delegateId);
  } catch (_) {
    return null;
  }
}

class _HrDelegateDetailMissing extends StatelessWidget {
  const _HrDelegateDetailMissing({required this.inShell});

  final bool inShell;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final body = HrEmptyState(
      key: const ValueKey('hr_delegate_detail_missing'),
      icon: Icons.person_off_outlined,
      title: l10n.hrDetailDelegateNotFound,
      message: l10n.hrDetailDelegateNotFoundMessage,
    );
    if (inShell) return body;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.attendanceLog)),
      body: body,
    );
  }
}

/// One `attendance_logs` equality filter of the detail screen (TAS-980).
typedef HrDetailAttendanceFilter = ({String field, String value});

/// The filters the detail screen sends for the signed-in [scope] (TAS-980).
///
/// Firestore checks a query against the rules before it runs, so a query on
/// `delegateId`/`userId` alone is rejected with permission-denied even when
/// every matching log is the viewer's. Each filter makes it provable:
/// - company staff: `companyId == their company` (TAS-120);
/// - chain staff with no company (chain admin): `organizationId == chain`
///   and, for older logs, `organizationUID == chain` (`staffAttendanceTenantOk`
///   accepts both; `canReadOrgAdminAttendanceByOrgId` needs organizationId);
/// - super admin / technical support: the delegate's company as before, or
///   no filter when the delegate has none (the rules allow them);
/// - `self` / `denied`: null, nothing is read.
@visibleForTesting
List<HrDetailAttendanceFilter>? hrDetailAttendanceFilters(
  AttendanceViewerScope scope, {
  required String delegateCompanyId,
}) {
  final plan = hrDayQueryPlan(scope);
  if (!plan.isBlocked) {
    if (plan.attendanceField == 'organizationId') {
      return [
        (field: 'organizationId', value: plan.value),
        (field: 'organizationUID', value: plan.value),
      ];
    }
    return [(field: plan.attendanceField, value: plan.value)];
  }
  if (scope.kind == AttendanceViewerScopeKind.global) {
    final co = delegateCompanyId.trim();
    return co.isEmpty ? const [] : [(field: 'companyId', value: co)];
  }
  return null;
}

/// Reads a delegate's attendance logs with the viewer's [filters]
/// ([hrDetailAttendanceFilters]). Returns the merged docs (by id) from the
/// `delegateId` and legacy `userId` queries of every filter. An empty
/// [filters] list sends unfiltered queries (global staff only). A refused
/// `organizationUID` query (older logs only) is skipped, so it never hides
/// the sessions the `organizationId` query did read (TAS-980 review).
@visibleForTesting
Future<Map<String, Map<String, dynamic>>> fetchDelegateAttendanceDocs({
  required FirebaseFirestore firestore,
  required List<String> identifiers,
  required List<HrDetailAttendanceFilter> filters,
}) async {
  final ids = identifiers.take(30).toList();
  if (ids.isEmpty) return {};
  final Query<Map<String, dynamic>> all = firestore.collection(
    kAttendanceCollection,
  );
  Future<QuerySnapshot<Map<String, dynamic>>?> read(
    Query<Map<String, dynamic>> q, {
    required bool optional,
  }) async {
    try {
      return await q.get();
    } on FirebaseException catch (e) {
      if (optional && e.code == 'permission-denied') return null;
      rethrow;
    }
  }

  final scoped = filters.isEmpty
      ? [(query: all, optional: false)]
      : [
          for (final f in filters)
            (
              query: all.where(f.field, isEqualTo: f.value),
              optional: f.field == 'organizationUID',
            ),
        ];
  final results = await Future.wait([
    for (final s in scoped) ...[
      read(s.query.where('delegateId', whereIn: ids), optional: s.optional),
      // Legacy logs keyed by userId.
      read(s.query.where('userId', whereIn: ids), optional: s.optional),
    ],
  ]);
  return {
    for (final snap in results)
      if (snap != null)
        for (final doc in snap.docs) doc.id: doc.data(),
  };
}

/// The server's check-out verdict for a session (TAS-361 attendance trigger):
/// stamped on the check-in record (`checkOutOutsideBranch`,
/// `checkOutVerifiedDistanceMeters`) or on a `type == check_out` record
/// (`checkOutOutsideBranch`, `verifiedDistanceMeters`). Records the trigger has
/// not seen (older than the trigger) are never flagged.
@visibleForTesting
({bool outside, double? distanceMeters}) serverCheckOutVerdict(
  Map<String, dynamic> checkIn,
  Map<String, dynamic>? checkOut,
) {
  if (checkIn['checkOutOutsideBranch'] == true) {
    return (
      outside: true,
      distanceMeters: (checkIn['checkOutVerifiedDistanceMeters'] as num?)
          ?.toDouble(),
    );
  }
  if (checkOut != null && checkOut['checkOutOutsideBranch'] == true) {
    return (
      outside: true,
      distanceMeters: (checkOut['verifiedDistanceMeters'] as num?)?.toDouble(),
    );
  }
  return (outside: false, distanceMeters: null);
}

/// The server's check-in distance (TAS-361), when the trigger computed one.
@visibleForTesting
({double distanceMeters, bool inside})? serverCheckInVerdict(
  Map<String, dynamic> checkIn,
) {
  final d = checkIn['verifiedDistanceMeters'];
  final inside = checkIn['verifiedInsideBranch'];
  if (checkIn['verifiedReason'] != 'ok' || d is! num || inside is! bool) {
    return null;
  }
  return (distanceMeters: d.toDouble(), inside: inside);
}

/// TAS-363: what the server wrote on an offline record.
class OfflineAttendanceFlag {
  const OfflineAttendanceFlag({
    this.checkIn = false,
    this.checkOut = false,
    this.checkInUntrusted = false,
    this.checkOutUntrusted = false,
    this.checkInIssue,
    this.checkOutIssue,
    this.adjusted = false,
  });

  static const none = OfflineAttendanceFlag();

  final bool checkIn;
  final bool checkOut;

  /// The phone's time of this event could not be trusted (restart, no
  /// sync, out of the limits): it counts from when it reached the server.
  final bool checkInUntrusted;
  final bool checkOutUntrusted;

  /// TAS-445: why the server did not trust the time (`offlineTimeIssue`),
  /// only when the record was written by the server (`source == "server"`,
  /// server-only since TAS-444). Null when unknown or not verifiable.
  final String? checkInIssue;
  final String? checkOutIssue;

  /// HR changed the time afterwards (`isManuallyAdjusted`).
  final bool adjusted;

  bool get timeUntrusted => checkInUntrusted || checkOutUntrusted;

  bool get any => checkIn || checkOut;
}

/// The server's `offlineTimeIssue` values (decideOfflineTime) as texts.
final Map<String, String Function(AppLocalizations)> kOfflineTimeIssueText = {
  'device_untrusted': (l) => l.hrDetailIssueDeviceUntrusted,
  'no_captured_time': (l) => l.hrDetailIssueNoCapturedTime,
  'in_future': (l) => l.hrDetailIssueInFuture,
  'too_old': (l) => l.hrDetailIssueTooOld,
  'before_last_sync': (l) => l.hrDetailIssueBeforeLastSync,
  'before_last_session': (l) => l.hrDetailIssueBeforeLastSession,
};

/// The issue of one record, only when the server wrote that record.
String? _serverIssue(Map<String, dynamic>? record, String field) {
  if (record == null || record['source'] != 'server') return null;
  final v = record[field];
  return v is String && v.isNotEmpty ? v : null;
}

/// Reads the offline flags of a session from its check-in and check-out
/// records (`offlineCheckIn`, `offlineCheckOut`, `timeTrusted`,
/// `checkOutTimeTrusted`, `offlineTimeIssue`, `checkOutOfflineTimeIssue`).
/// The check-out's values come from the check-in record (written there by
/// delegateCheckOut) or from the check-out record linked to this session.
@visibleForTesting
OfflineAttendanceFlag offlineAttendanceFlag(
  Map<String, dynamic> checkIn,
  Map<String, dynamic>? checkOut,
) {
  final inOffline = checkIn['offlineCheckIn'] == true;
  final outOffline =
      checkIn['offlineCheckOut'] == true ||
      checkOut?['offlineCheckOut'] == true;
  final inUntrusted = inOffline && checkIn['timeTrusted'] == false;
  final outUntrusted =
      outOffline &&
      (checkIn['checkOutTimeTrusted'] == false ||
          checkOut?['timeTrusted'] == false);
  return OfflineAttendanceFlag(
    checkIn: inOffline,
    checkOut: outOffline,
    checkInUntrusted: inUntrusted,
    checkOutUntrusted: outUntrusted,
    checkInIssue: inUntrusted
        ? _serverIssue(checkIn, 'offlineTimeIssue')
        : null,
    checkOutIssue: outUntrusted
        ? (_serverIssue(checkIn, 'checkOutOfflineTimeIssue') ??
              _serverIssue(checkOut, 'offlineTimeIssue'))
        : null,
    adjusted:
        checkIn['isManuallyAdjusted'] == true ||
        checkOut?['isManuallyAdjusted'] == true,
  );
}

/// The tooltip of the offline label: one line per offline event with its
/// own state and reason. It says where the time came from, never how long
/// the session is (HR may have changed the time since).
@visibleForTesting
String offlineAttendanceTooltip(
  OfflineAttendanceFlag f, [
  AppLocalizations? l10n,
]) {
  final l = l10n ?? _arabicL10n();
  // After an HR adjustment the original source of the time is history.
  final basis = f.adjusted ? l.hrDetailBasisAdjusted : l.hrDetailBasis;
  String line(String what, bool untrusted, String? issue) {
    if (!untrusted) {
      return l.hrDetailOfflineTrustedLine(what, basis);
    }
    final why = issue == null ? null : kOfflineTimeIssueText[issue]?.call(l);
    final reason = why == null ? '' : l.hrDetailOfflineReason(why);
    return l.hrDetailOfflineUntrustedLine(what, reason, basis);
  }

  return [
    if (f.checkIn)
      line(l.hrDetailCheckInWord, f.checkInUntrusted, f.checkInIssue),
    if (f.checkOut)
      line(l.hrDetailCheckOutWord, f.checkOutUntrusted, f.checkOutIssue),
    if (f.adjusted) l.hrDetailOfflineAdjusted,
    if (f.timeUntrusted && !f.adjusted) l.hrDetailOfflineCanEdit,
  ].join('\n');
}

/// TAS-445: the server's QR verdict (`qrCheck`, server-only since TAS-372)
/// as a note for HR review, or null when there is nothing to look at.
/// `signed` / `legacy` / `none` are normal. A missing field or a non-text
/// value proves nothing. Any other text is shown as unknown, never as a
/// failed QR.
@visibleForTesting
String? qrReviewNote(Map<String, dynamic> checkIn, [AppLocalizations? l10n]) {
  final l = l10n ?? _arabicL10n();
  final v = checkIn['qrCheck'];
  if (v is! String || v.isEmpty) return null;
  switch (v) {
    case 'signed':
    case 'legacy':
    case 'none':
      return null;
    case 'none_on_qr_branch':
      return l.hrDetailQrNoneOnQrBranch;
    case 'none_offline_qr_mode':
      // TAS-458: an offline check-in without a QR in a QR-mode chain.
      return l.hrDetailQrNoneOfflineQrMode;
    case 'signed_stale':
      return l.hrDetailQrSignedStale;
    case 'qr_old_offline':
      return l.hrDetailQrOldOffline;
    case 'qr_invalid_offline':
      return l.hrDetailQrInvalidOffline;
    default:
      return l.hrDetailQrUnknown;
  }
}

/// Label «بدون إنترنت» on a session for HR to look at (warning role, not an
/// error). It never blocks pay.
class AttendanceOfflineLabel extends StatelessWidget {
  const AttendanceOfflineLabel({super.key, required this.flag});

  final OfflineAttendanceFlag flag;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final what = flag.checkIn && flag.checkOut
        ? l10n.hrDetailOfflineBoth
        : (flag.checkIn ? l10n.hrDetailOfflineIn : l10n.hrDetailOfflineOut);
    final label = flag.timeUntrusted
        ? l10n.hrDetailTimeUnconfirmed(what)
        : what;
    return HrAttendanceWarningLabel(
      icon: Icons.cloud_off_rounded,
      label: label,
      tooltip: offlineAttendanceTooltip(flag, l10n),
    );
  }
}

/// Compact label on a session: the check-out was outside the branch.
/// A value for HR to look at, not an error (warning role).
class AttendanceOutsideCheckOutLabel extends StatelessWidget {
  const AttendanceOutsideCheckOutLabel({super.key, this.distanceMeters});

  final double? distanceMeters;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final meters = distanceMeters == null
        ? ''
        : l10n.hrDetailMetersSuffix(distanceMeters!.round());
    return HrAttendanceWarningLabel(
      icon: Icons.wrong_location_rounded,
      label: l10n.hrDetailOutsideCheckOut(meters),
      tooltip: l10n.hrDetailOutsideCheckOutTooltip,
    );
  }
}

/// TAS-445: «QR للمراجعة» on a session whose QR verdict needs a look.
class AttendanceQrReviewLabel extends StatelessWidget {
  const AttendanceQrReviewLabel({super.key, required this.note});

  final String note;

  @override
  Widget build(BuildContext context) {
    return HrAttendanceWarningLabel(
      icon: Icons.qr_code_rounded,
      label: AppLocalizations.of(context)!.hrDetailQrReview,
      tooltip: note,
    );
  }
}

/// Warning label (icon + text) on a session for HR. TAS-443: the text wraps
/// inside the narrow «الحالة» column of the desktop table (about 100dp at
/// 840dp) instead of overflowing, and is never cut: «(الوقت غير مؤكد)» is
/// the part HR needs, so no maxLines and no ellipsis.
@visibleForTesting
class HrAttendanceWarningLabel extends StatelessWidget {
  const HrAttendanceWarningLabel({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
  });

  final IconData icon;
  final String label;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final status = HrStatusColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 9,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: status.warningContainer,
          borderRadius: BorderRadius.circular(HrRadius.card),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: status.onWarningContainer),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                softWrap: true,
                style: HrFont.labelSmallOf(context)?.copyWith(
                  color: status.onWarningContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clear Arabic message for a failed attendance load. Never shows the raw
/// Firebase text (TAS-120).
@visibleForTesting
String hrAttendanceLoadErrorMessage(Object error, [AppLocalizations? l10n]) {
  final l = l10n ?? _arabicL10n();
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return l.hrDetailErrPermission;
      case 'unavailable':
      case 'deadline-exceeded':
        return l.hrDetailErrNetwork;
    }
  }
  // TAS-980: the viewer's claims could not be read (offline).
  if (error is NetworkFailure) return l.hrDetailErrNetwork;
  return l.hrDetailErrGeneric;
}

class _HRDelegateAttendanceDetailScreenState
    extends State<HRDelegateAttendanceDetailScreen> {
  late DateTime _selectedMonth;
  bool _isLoading = true;

  /// The failed load, turned into a message in the app language at build.
  Object? _loadError;

  List<DelegateAttendanceSession> _allSessions = [];
  Map<String, Branch> _branchesByName = {};
  String _selectedBranchFilter = 'all';
  String _selectedStatusFilter = 'all'; // 'all', 'completed', 'incomplete'

  // Layout-only: scroll state for the collapsing delegate header.
  final ScrollController _scrollController = ScrollController();
  bool _headerShrunk = false; // header card scaled down slightly
  bool _showCompactHeader =
      false; // header scrolled away -> photo + name in AppBar

  void _onScroll() {
    final o = _scrollController.hasClients ? _scrollController.offset : 0.0;
    final shrunk = o > 24;
    final compact = o > 150;
    if (shrunk != _headerShrunk || compact != _showCompactHeader) {
      setState(() {
        _headerShrunk = shrunk;
        _showCompactHeader = compact;
      });
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    final init = widget.initialMonth ?? DateTime.now();
    _selectedMonth = DateTime(init.year, init.month, 1);
    if (widget.branchesByName != null) {
      _branchesByName = Map.from(widget.branchesByName!);
    }
    _loadBranchesAndAttendance();
  }

  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  /// Language code for dates shown to the user.
  String get _lang => Localizations.localeOf(context).languageCode;

  FirebaseFirestore get _db =>
      HRDelegateAttendanceDetailScreen.debugFirestore?.call() ??
      FirebaseFirestore.instance;

  /// TAS-980: the signed-in viewer's scope from `users/{auth.uid}` + token
  /// claims (the source the rules read, as in TAS-852), not from
  /// [HRDelegateAttendanceDetailScreen.hrDelegate].
  /// Cached per Auth uid, as in the attendance tab (TAS-980 review).
  String? _viewerScopeUid;
  AttendanceViewerScope? _viewerScope;

  Future<AttendanceViewerScope> _resolveViewerScope() async {
    final override = HRDelegateAttendanceDetailScreen.debugViewerScope;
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
          (await _db.collection('users').doc(user.uid).get()).data(),
    );
    if (scope != AttendanceViewerScope.denied) {
      _viewerScopeUid = user.uid;
      _viewerScope = scope;
    }
    return scope;
  }

  void _showLoadError(Object e) {
    debugPrint('HRDelegateAttendanceDetailScreen load failed: $e');
    if (!mounted) return;
    setState(() {
      _loadError = e;
      _isLoading = false;
    });
  }

  Future<void> _refreshLogs() async {
    try {
      await _fetchDelegateLogs();
    } catch (e) {
      _showLoadError(e);
    }
  }

  Future<void> _loadBranchesAndAttendance() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      // 1. Load branches if not provided
      if (_branchesByName.isEmpty) {
        // TAS-259: shared once-per-session list (the HR tab usually
        // loaded it already), not a fresh full-collection read per open.
        final branchDocs = await BranchesSessionCache.load(_db);
        final Map<String, Branch> bMap = {};
        for (final doc in branchDocs) {
          final b = BranchModel.fromFirestore(doc);
          registerBranchInLookupMap(bMap, b);
        }
        _branchesByName = bMap;
      }

      // 2. Fetch all attendance logs for this delegate across all history
      await _fetchDelegateLogs();
    } catch (e) {
      _showLoadError(e);
    }
  }

  Future<void> _fetchDelegateLogs() async {
    final Set<String> identifiers = {widget.delegate.uid};
    if (widget.delegate.nationalityID.trim().isNotEmpty) {
      identifiers.add(widget.delegate.nationalityID.trim());
    }
    final rawPhone = widget.delegate.phoneNumber.trim();
    if (rawPhone.isNotEmpty) {
      identifiers.add(rawPhone);
      final clean = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
      if (clean.isNotEmpty) identifiers.add(clean);
    }

    // TAS-362: start date of the «forgotten session = zero» rule.
    await MissingCheckOutRule.ensureLoaded(_db);

    // Scoped to the viewer (TAS-980), merged and deduplicated by doc ID.
    final filters = hrDetailAttendanceFilters(
      await _resolveViewerScope(),
      delegateCompanyId: widget.delegate.companyUID,
    );
    if (filters == null) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'TAS-980: no attendance scope for this account',
      );
    }
    final rawDocs = await fetchDelegateAttendanceDocs(
      firestore: _db,
      identifiers: identifiers.toList(),
      filters: filters,
    );
    if (!mounted) return;
    final l10n = _l10n;

    // Separate check-ins and check-outs
    final Map<String, MapEntry<String, Map<String, dynamic>>>
    checkOutsByRelatedId = {};
    final List<MapEntry<String, Map<String, dynamic>>> unassignedCheckOuts = [];
    final List<MapEntry<String, Map<String, dynamic>>> checkIns = [];

    rawDocs.forEach((id, data) {
      final type = (data['type'] ?? '').toString();
      if (type == 'check_out') {
        final relId = data['relatedCheckInId']?.toString();
        if (relId != null && relId.isNotEmpty) {
          checkOutsByRelatedId[relId] = MapEntry(id, data);
        } else {
          unassignedCheckOuts.add(MapEntry(id, data));
        }
      } else {
        checkIns.add(MapEntry(id, data));
      }
    });

    final List<DelegateAttendanceSession> sessions = [];

    for (final entry in checkIns) {
      final checkInId = entry.key;
      final checkInData = entry.value;

      DateTime checkInTime = DateTime.now();
      final ts = checkInData['timestamp'];
      if (ts is Timestamp) {
        checkInTime = ts.toDate();
      }

      final branchName = (checkInData['branchName'] ?? 'غير محدد')
          .toString()
          .trim();
      final deviceInfo = checkInData['deviceInfo']?.toString();

      double? inLat;
      double? inLng;
      final loc = checkInData['location'];
      if (loc is GeoPoint) {
        inLat = loc.latitude;
        inLng = loc.longitude;
      } else if (loc is Map) {
        inLat =
            (loc['latitude'] as num?)?.toDouble() ??
            (loc['lat'] as num?)?.toDouble() ??
            double.tryParse(loc['latitude']?.toString() ?? '');
        inLng =
            (loc['longitude'] as num?)?.toDouble() ??
            (loc['lng'] as num?)?.toDouble() ??
            double.tryParse(loc['longitude']?.toString() ?? '');
      }
      inLat ??=
          (checkInData['latitude'] as num?)?.toDouble() ??
          (checkInData['lat'] as num?)?.toDouble();
      inLng ??=
          (checkInData['longitude'] as num?)?.toDouble() ??
          (checkInData['lng'] as num?)?.toDouble();

      // Check for related checkout (prefer denormalized fields on check-in — fix2)
      String? checkOutDocId = checkInData['checkOutDocId']?.toString();
      Map<String, dynamic>? checkOutData;

      final relatedOut = checkOutsByRelatedId[checkInId];
      if (relatedOut != null) {
        checkOutDocId = relatedOut.key;
        checkOutData = relatedOut.value;
      } else if (checkOutDocId != null &&
          checkOutDocId.isNotEmpty &&
          checkOutsByRelatedId.values.any((e) => e.key == checkOutDocId)) {
        // rare: id known on check-in but not keyed by relatedCheckInId
        for (final entry in checkOutsByRelatedId.values) {
          if (entry.key == checkOutDocId) {
            checkOutData = entry.value;
            break;
          }
        }
      } else if (unassignedCheckOuts.isNotEmpty) {
        // If not linked by relatedCheckInId, match chronologically by day
        for (int i = 0; i < unassignedCheckOuts.length; i++) {
          final outEntry = unassignedCheckOuts[i];
          final outTs = outEntry.value['timestamp'];
          if (outTs is Timestamp) {
            final outTime = outTs.toDate();
            if (outTime.year == checkInTime.year &&
                outTime.month == checkInTime.month &&
                outTime.day == checkInTime.day &&
                outTime.isAfter(checkInTime)) {
              checkOutDocId = outEntry.key;
              checkOutData = outEntry.value;
              unassignedCheckOuts.removeAt(i);
              break;
            }
          }
        }
      }

      DateTime? checkOutTime;
      String? outDeviceInfo;
      double? outLat;
      double? outLng;

      // Denormalized checkOutTime on the check-in doc (fix2).
      final stampedOut = checkInData['checkOutTime'];
      if (stampedOut is Timestamp) {
        checkOutTime = stampedOut.toDate();
      }
      final stampedLoc = checkInData['checkOutLocation'];
      if (stampedLoc is Map) {
        outLat = (stampedLoc['latitude'] as num?)?.toDouble();
        outLng = (stampedLoc['longitude'] as num?)?.toDouble();
      }

      if (checkOutData != null) {
        final outTs = checkOutData['timestamp'];
        if (outTs is Timestamp) {
          checkOutTime = outTs.toDate();
        }
        outDeviceInfo = checkOutData['deviceInfo']?.toString();
        final outLoc = checkOutData['location'];
        if (outLoc is GeoPoint) {
          outLat = outLoc.latitude;
          outLng = outLoc.longitude;
        } else if (outLoc is Map) {
          outLat =
              (outLoc['latitude'] as num?)?.toDouble() ??
              (outLoc['lat'] as num?)?.toDouble() ??
              double.tryParse(outLoc['latitude']?.toString() ?? '');
          outLng =
              (outLoc['longitude'] as num?)?.toDouble() ??
              (outLoc['lng'] as num?)?.toDouble() ??
              double.tryParse(outLoc['longitude']?.toString() ?? '');
        }
        outLat ??=
            (checkOutData['latitude'] as num?)?.toDouble() ??
            (checkOutData['lat'] as num?)?.toDouble();
        outLng ??=
            (checkOutData['longitude'] as num?)?.toDouble() ??
            (checkOutData['lng'] as num?)?.toDouble();
      }

      bool isAutoCheckOut =
          checkOutData?['isAutoCheckOut'] == true ||
          checkInData['isAutoCheckOut'] == true;
      String? autoCheckOutReason =
          checkOutData?['autoCheckOutReason']?.toString() ??
          checkInData['autoCheckOutReason']?.toString();

      // TAS-362: from the rule date, a forgotten session counts zero until
      // HR sets the check-out (no +11.5 h, and no «past day» shortcut).
      final bool isMissingCheckOut = MissingCheckOutRule.isUnpaid(
        checkIn: checkInTime,
        checkOut: checkOutTime,
        flagged: MissingCheckOutRule.flaggedIn([checkInData, checkOutData]),
        manuallyAdjusted: MissingCheckOutRule.adjustedIn([
          checkInData,
          checkOutData,
        ]),
        now: DateTime.now(),
      );
      if (isMissingCheckOut) {
        checkOutTime = null;
        isAutoCheckOut = false;
      }

      // قاعدة الإغلاق التلقائي: إغلاق الانصراف ديناميكياً إذا انقضت الوردية (11.5 ساعة) أو كان تاريخاً سابقاً
      // TAS-530: a session still running (from the rule date, even across
      // midnight) is never closed here.
      final now = DateTime.now();
      if (checkOutTime == null &&
          !isMissingCheckOut &&
          !MissingCheckOutRule.isRunning(checkIn: checkInTime, now: now)) {
        final isPastDay = checkInTime.isBefore(
          DateTime(now.year, now.month, now.day),
        );
        final isElapsedAutoClose =
            now.difference(checkInTime) >= kAttendanceAutoCloseAfter;
        if (isPastDay || isElapsedAutoClose) {
          checkOutTime = checkInTime.add(kAttendanceAutoCloseAfter);
          isAutoCheckOut = true;
          autoCheckOutReason = kAttendanceAutoCloseReasonAr;
        }
      }

      // Calculate distance to branch: the server's verdict when the trigger
      // computed one (TAS-361), else the old client-side estimate.
      double? distance;
      bool? isInside;
      final serverIn = serverCheckInVerdict(checkInData);
      final serverOut = serverCheckOutVerdict(checkInData, checkOutData);

      if (serverIn != null) {
        distance = serverIn.distanceMeters;
        isInside = serverIn.inside;
      } else if (inLat != null && inLng != null && branchName != 'غير محدد') {
        final matchedBranch = lookupBranchForAttendanceLog(
          branchesByName: _branchesByName,
          log: checkInData,
          fallbackBranchName: branchName,
        );
        if (matchedBranch != null &&
            matchedBranch.latitude != 0.0 &&
            matchedBranch.longitude != 0.0) {
          distance = Geolocator.distanceBetween(
            inLat,
            inLng,
            matchedBranch.latitude,
            matchedBranch.longitude,
          );
          isInside = distance <= (matchedBranch.geofenceRadius + 20.0);
        }
      }

      // Check if session was manually adjusted by HR
      final bool isManuallyAdjusted =
          (checkInData['isManuallyAdjusted'] == true) ||
          (checkOutData != null && checkOutData['isManuallyAdjusted'] == true);
      final String? lastAdjustedBy =
          checkInData['lastAdjustedBy']?.toString() ??
          checkOutData?['lastAdjustedBy']?.toString();
      DateTime? lastAdjustedAt;
      final adjTs =
          checkInData['lastAdjustedAt'] ?? checkOutData?['lastAdjustedAt'];
      if (adjTs is Timestamp) {
        lastAdjustedAt = adjTs.toDate();
      }
      final String? adjustmentReason =
          checkInData['adjustmentReason']?.toString() ??
          checkOutData?['adjustmentReason']?.toString();

      sessions.add(
        DelegateAttendanceSession(
          id: checkInId,
          checkInTime: checkInTime,
          checkOutTime: checkOutTime,
          branchName: branchName,
          deviceInfo: deviceInfo,
          latitude: inLat,
          longitude: inLng,
          distanceMeters: distance,
          isInsideGeofence: isInside,
          checkOutDeviceInfo: outDeviceInfo,
          checkOutLatitude: outLat,
          checkOutLongitude: outLng,
          checkOutDocId: checkOutDocId,
          isManuallyAdjusted: isManuallyAdjusted,
          lastAdjustedBy: lastAdjustedBy,
          lastAdjustedAt: lastAdjustedAt,
          adjustmentReason: adjustmentReason,
          isAutoCheckOut: isAutoCheckOut,
          autoCheckOutReason: autoCheckOutReason,
          checkOutOutsideBranch: serverOut.outside,
          checkOutDistanceMeters: serverOut.distanceMeters,
          isMissingCheckOut: isMissingCheckOut,
          offline: offlineAttendanceFlag(checkInData, checkOutData),
          qrReview: qrReviewNote(checkInData, l10n),
          isManualEntry: checkInData['isManualEntry'] == true,
        ),
      );
    }

    // Sort descending by check-in time
    sessions.sort((a, b) => b.checkInTime.compareTo(a.checkInTime));

    if (mounted) {
      setState(() {
        _allSessions = sessions;
        _isLoading = false;
      });
    }
  }

  // --- Filtering Sessions for the Selected Month ---
  List<DelegateAttendanceSession> get _monthlySessions {
    return _allSessions.where((s) {
      return s.checkInTime.year == _selectedMonth.year &&
          s.checkInTime.month == _selectedMonth.month;
    }).toList();
  }

  List<DelegateAttendanceSession> get _filteredMonthlySessions {
    return _monthlySessions.where((s) {
      // Branch filter
      if (_selectedBranchFilter != 'all') {
        if (s.branchName.toLowerCase().trim() !=
            _selectedBranchFilter.toLowerCase().trim()) {
          return false;
        }
      }
      // Status filter
      if (_selectedStatusFilter == 'completed') {
        if (s.checkOutTime == null) return false;
      } else if (_selectedStatusFilter == 'incomplete') {
        if (s.checkOutTime != null) return false;
      }
      return true;
    }).toList();
  }

  Set<String> get _branchesInCurrentMonth {
    final set = <String>{};
    for (final s in _monthlySessions) {
      if (s.branchName.isNotEmpty && s.branchName != 'غير محدد') {
        set.add(s.branchName);
      }
    }
    return set;
  }

  // --- Monthly Analytics KPIs ---
  int get _uniquePresentDaysCount {
    final days = <String>{};
    for (final s in _monthlySessions) {
      days.add(
        '${s.checkInTime.year}-${s.checkInTime.month}-${s.checkInTime.day}',
      );
    }
    return days.length;
  }

  int get _completedCheckOutsCount {
    return _monthlySessions.where((s) => s.checkOutTime != null).length;
  }

  Duration get _totalMonthlyWorkedDuration {
    var totalSeconds = 0;
    for (final s in _monthlySessions) {
      final d = s.duration;
      if (d != null) {
        totalSeconds += d.inSeconds;
      }
    }
    return Duration(seconds: totalSeconds);
  }

  String get _formattedTotalWorkedHours {
    final d = _totalMonthlyWorkedDuration;
    final hours = d.inHours;
    final mins = d.inMinutes.remainder(60);
    return _l10n.hrDetailTotalHours(hours, mins);
  }

  String get _formattedTotalWorkedHoursShort {
    final d = _totalMonthlyWorkedDuration;
    return _l10n.hrDetailTotalHoursShort(d.inHours, d.inMinutes.remainder(60));
  }

  String get _averageDailyHoursValue {
    final days = _uniquePresentDaysCount;
    if (days == 0) return '0.0';
    final totalHours = _totalMonthlyWorkedDuration.inMinutes / 60.0;
    return (totalHours / days).toStringAsFixed(1);
  }

  String get _formattedAverageDailyHours =>
      _l10n.hrDetailAvgPerDay(_averageDailyHoursValue);

  // --- Month Navigation Actions ---
  void _goToPreviousMonth() {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month - 1,
        1,
      );
      _selectedBranchFilter = 'all';
    });
  }

  void _goToNextMonth() {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + 1,
        1,
      );
      _selectedBranchFilter = 'all';
    });
  }

  void _goToCurrentMonth() {
    final now = DateTime.now();
    setState(() {
      _selectedMonth = DateTime(now.year, now.month, 1);
      _selectedBranchFilter = 'all';
    });
  }

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _selectedMonth.year == now.year && _selectedMonth.month == now.month;
  }

  Future<void> _exportMonthlyReportToCSV() async {
    final sessions = _filteredMonthlySessions;
    if (sessions.isEmpty) {
      showTashilSnackBar(context, _l10n.hrDetailNoRecordsToExport);
      return;
    }

    final monthStr = DateFormat('yyyy_MM', 'en').format(_selectedMonth);
    final safeName = widget.delegate.fullName
        .replaceAll(RegExp(r'[\/\\?%*:|"<> ]'), '_')
        .trim();
    final l10n = _l10n;
    final lang = _lang;
    final fileName = l10n.hrDetailCsvFileName(safeName, monthStr);

    final buffer = StringBuffer();
    // UTF-8 BOM for Arabic support in Microsoft Excel
    buffer.write('\uFEFF');

    // Header metadata
    buffer.writeln(l10n.hrDetailCsvTitle);
    buffer.writeln('${l10n.hrDetailCsvDelegate},"${widget.delegate.fullName}"');
    buffer.writeln('${l10n.hrDetailCsvPhone},"${widget.delegate.phoneNumber}"');
    buffer.writeln(
      '${l10n.hrDetailCsvNationalId},"${widget.delegate.nationalityID}"',
    );
    buffer.writeln(
      '${l10n.hrDetailCsvMonth},"${DateFormat('MMMM yyyy', lang).format(_selectedMonth)}"',
    );
    buffer.writeln('${l10n.hrDetailCsvPresentDays},$_uniquePresentDaysCount');
    buffer.writeln(
      '${l10n.hrDetailCsvTotalHours},"$_formattedTotalWorkedHours"',
    );
    buffer.writeln(
      '${l10n.hrDetailCsvAvgHours},"$_formattedAverageDailyHours"',
    );
    buffer.writeln('');

    // Table Headers
    buffer.writeln(l10n.hrDetailCsvHeader);

    for (final s in sessions) {
      final dateStr = DateFormat('yyyy-MM-dd', 'en').format(s.checkInTime);
      final dayStr = DateFormat('EEEE', lang).format(s.checkInTime);
      final branchStr = s.branchName;
      final checkInStr = DateFormat('hh:mm a', lang).format(s.checkInTime);
      final checkOutStr = s.checkOutTime != null
          ? (s.isAutoCheckOut
                ? l10n.hrDetailAutoClosedSuffix(
                    DateFormat('hh:mm a', lang).format(s.checkOutTime!),
                  )
                : DateFormat('hh:mm a', lang).format(s.checkOutTime!))
          : l10n.hrDetailNoCheckOut;
      final durationStr = s.formattedDurationOf(l10n);
      final statusStr = s.isAutoCheckOut
          ? l10n.hrDetailStatusCompletedAuto
          : (s.checkOutTime != null
                ? l10n.hrDetailStatusCompleted
                : (s.isOngoing
                      ? l10n.hrDetailStatusPresentNow
                      : l10n.hrDetailStatusIncomplete));
      final deviceStr = s.deviceInfo ?? l10n.hrDetailNotRecorded;
      final distanceStr = s.distanceMeters != null
          ? l10n.hrDetailDistance(
              s.distanceMeters!.round(),
              s.isInsideGeofence == true
                  ? l10n.hrDetailInsideRange
                  : l10n.hrDetailOutsideRange,
            )
          : l10n.unspecifiedBranch;

      buffer.writeln(
        '"$dateStr","$dayStr","$branchStr","$checkInStr","$checkOutStr","$durationStr","$statusStr","$deviceStr","$distanceStr"',
      );
    }

    await FileDownloadHelper.downloadString(
      content: buffer.toString(),
      fileName: fileName,
      mimeType: 'text/csv;charset=utf-8',
      shareText: l10n.hrDetailCsvShareText(
        widget.delegate.fullName,
        DateFormat('MMMM yyyy', lang).format(_selectedMonth),
      ),
    );

    if (mounted) {
      showTashilSnackBar(context, _l10n.hrDetailExportSuccess(fileName));
    }
  }

  Future<void> _makePhoneCall(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$clean');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openWhatsApp(String phone) async {
    var clean = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.startsWith('0')) {
      clean = '20${clean.substring(1)}';
    } else if (!clean.startsWith('20')) {
      clean = '20$clean';
    }
    final uri = Uri.parse('https://wa.me/$clean');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showSessionDetailsDialog(DelegateAttendanceSession session) {
    final isWide = MediaQuery.of(context).size.width > 768;

    if (!isWide) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        barrierColor: Theme.of(
          context,
        ).colorScheme.scrim.withValues(alpha: 0.54),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(HrRadius.pill),
          ),
        ),
        builder: (ctx) => _SessionDetailsSheet(
          session: session,
          delegate: widget.delegate,
          isBottomSheet: true,
          onEdit: () => _showEditAttendanceDialog(session),
        ),
      );
    } else {
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(HrRadius.pill),
          ),
          backgroundColor: Theme.of(context).colorScheme.surface,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
            child: _SessionDetailsSheet(
              session: session,
              delegate: widget.delegate,
              isBottomSheet: false,
              onEdit: () => _showEditAttendanceDialog(session),
            ),
          ),
        ),
      );
    }
  }

  void _showEditAttendanceDialog(DelegateAttendanceSession session) {
    final isWide = MediaQuery.of(context).size.width > 768;

    if (!isWide) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        barrierColor: Theme.of(
          context,
        ).colorScheme.scrim.withValues(alpha: 0.54),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(HrRadius.pill),
          ),
        ),
        builder: (ctx) => _EditAttendanceSheet(
          session: session,
          delegate: widget.delegate,
          hrDelegate: widget.hrDelegate,
          isBottomSheet: true,
          onSave:
              ({
                required newInTime,
                required newOutTime,
                required hasCheckOut,
                required reason,
                required notes,
              }) => _executeAttendanceAdjustment(
                session: session,
                newInTime: newInTime,
                newOutTime: newOutTime,
                hasCheckOut: hasCheckOut,
                reason: reason,
                notes: notes,
              ),
        ),
      );
    } else {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(HrRadius.pill),
          ),
          backgroundColor: Theme.of(context).colorScheme.surface,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
            child: _EditAttendanceSheet(
              session: session,
              delegate: widget.delegate,
              hrDelegate: widget.hrDelegate,
              isBottomSheet: false,
              onSave:
                  ({
                    required newInTime,
                    required newOutTime,
                    required hasCheckOut,
                    required reason,
                    required notes,
                  }) => _executeAttendanceAdjustment(
                    session: session,
                    newInTime: newInTime,
                    newOutTime: newOutTime,
                    hasCheckOut: hasCheckOut,
                    reason: reason,
                    notes: notes,
                  ),
            ),
          ),
        ),
      );
    }
  }

  Future<void> _executeAttendanceAdjustment({
    required DelegateAttendanceSession session,
    required DateTime newInTime,
    required DateTime? newOutTime,
    required bool hasCheckOut,
    required String reason,
    required String notes,
  }) async {
    final batch = FirebaseFirestore.instance.batch();
    final String hrName = widget.hrDelegate?.fullName.isNotEmpty == true
        ? widget.hrDelegate!.fullName
        : 'مسؤول الموارد البشرية';
    final String hrUid = widget.hrDelegate?.uid ?? 'HR';
    final String companyUID = widget.delegate.companyUID.isNotEmpty
        ? widget.delegate.companyUID
        : (widget.hrDelegate?.companyUID ?? '');
    final String orgUID = widget.delegate.organizationUID;

    // 1. Update Check-In Doc in attendance_logs
    final checkInRef = FirebaseFirestore.instance
        .collection(kAttendanceCollection)
        .doc(session.id);

    final String delegateDisplayName = widget.delegate.fullName.trim();
    final String delegatePhone = widget.delegate.phoneNumber.trim();
    final String delegateCompany = widget.delegate.companyName.trim();
    final String? delegatePhoto = widget.delegate.personalPhotoForCopy;

    batch.update(checkInRef, {
      'timestamp': Timestamp.fromDate(newInTime),
      'isManuallyAdjusted': true,
      'lastAdjustedBy': hrName,
      'lastAdjustedAt': FieldValue.serverTimestamp(),
      'adjustmentReason': reason,
      if (notes.isNotEmpty) 'adjustmentNotes': notes,
      // Denormalize checkout onto check-in (fix2) when HR sets/adjusts out time.
      if (hasCheckOut && newOutTime != null)
        'checkOutTime': Timestamp.fromDate(newOutTime),
      // TAS-362: a check-out set by HR resolves a forgotten session, so it
      // counts again (the flags would keep it at zero).
      if (hasCheckOut && newOutTime != null) ...{
        'missingCheckOut': FieldValue.delete(),
        'isAutoCheckOut': FieldValue.delete(),
        'autoCheckOutReason': FieldValue.delete(),
        if (session.isMissingCheckOut) ...{
          'missingCheckOutResolvedBy': hrName,
          'missingCheckOutResolvedAt': FieldValue.serverTimestamp(),
        },
      },
      if (!hasCheckOut) 'checkOutTime': FieldValue.delete(),
      // Fix3: backfill display fields from HR-known delegate profile when possible.
      if (delegateDisplayName.isNotEmpty) 'delegateName': delegateDisplayName,
      if (delegatePhone.isNotEmpty) 'phoneNumber': delegatePhone,
      if (delegateCompany.isNotEmpty) 'companyName': delegateCompany,
      if (delegatePhoto != null && delegatePhoto.trim().isNotEmpty)
        'personalPhotoURL': delegatePhoto.trim(),
    });

    // 2. Handle Check-Out Doc in attendance_logs
    String checkOutDocId = session.checkOutDocId ?? '';
    final bool isNewCheckOutCreated =
        (session.checkOutDocId == null || session.checkOutDocId!.isEmpty) &&
        hasCheckOut &&
        newOutTime != null;

    if (hasCheckOut && newOutTime != null) {
      if (isNewCheckOutCreated) {
        final newOutRef = FirebaseFirestore.instance
            .collection(kAttendanceCollection)
            .doc();
        checkOutDocId = newOutRef.id;
        batch.set(newOutRef, {
          'delegateId': widget.delegate.uid,
          'userId': widget.delegate.uid,
          'companyId': companyUID,
          'organizationId': orgUID,
          'timestamp': Timestamp.fromDate(newOutTime),
          'type': 'check_out',
          'relatedCheckInId': session.id,
          'branchName': session.branchName,
          'deviceInfo': 'تسجيل يدوي بواسطة الموارد البشرية',
          if (session.latitude != null && session.longitude != null)
            'location': {
              'latitude': session.latitude,
              'longitude': session.longitude,
            },
          'isManuallyAdjusted': true,
          'lastAdjustedBy': hrName,
          'lastAdjustedAt': FieldValue.serverTimestamp(),
          'adjustmentReason': reason,
          if (notes.isNotEmpty) 'adjustmentNotes': notes,
        });
      } else {
        final outRef = FirebaseFirestore.instance
            .collection(kAttendanceCollection)
            .doc(checkOutDocId);
        batch.update(outRef, {
          'timestamp': Timestamp.fromDate(newOutTime),
          // TAS-362: no longer an automatic close.
          'isAutoCheckOut': FieldValue.delete(),
          'autoCheckOutReason': FieldValue.delete(),
          'isManuallyAdjusted': true,
          'lastAdjustedBy': hrName,
          'lastAdjustedAt': FieldValue.serverTimestamp(),
          'adjustmentReason': reason,
          if (notes.isNotEmpty) 'adjustmentNotes': notes,
        });
      }
    }

    // Keep checkOutDocId denormalized on the check-in for marketing/HR (fix2).
    if (hasCheckOut && newOutTime != null && checkOutDocId.isNotEmpty) {
      batch.update(checkInRef, {'checkOutDocId': checkOutDocId});
    }

    // 3. Create Audit Record in attendance_adjustment_logs
    final auditRef = FirebaseFirestore.instance
        .collection(kAttendanceAdjustmentLogsCollection)
        .doc();

    final bool wasCheckInModified = newInTime != session.checkInTime;
    final bool wasCheckOutModified =
        (session.checkOutTime == null && hasCheckOut) ||
        (session.checkOutTime != null &&
            (!hasCheckOut || newOutTime != session.checkOutTime));

    final int? origDurationMins = session.duration?.inMinutes;
    final int? newDurationMins = hasCheckOut && newOutTime != null
        ? newOutTime.difference(newInTime).inMinutes
        : null;

    batch.set(auditRef, {
      'companyUID': companyUID,
      'organizationUID': orgUID,
      'delegateUID': widget.delegate.uid,
      'delegateName': widget.delegate.fullName,
      'delegatePhotoUrl': widget.delegate.personalPhotoForCopy,
      'delegatePhone': widget.delegate.phoneNumber,
      'delegateRole': widget.delegate.role.name,
      'branchName': session.branchName,
      'attendanceSessionId': session.id,
      'checkInDocId': session.id,
      'checkOutDocId': checkOutDocId,
      'sessionDate': Timestamp.fromDate(
        DateTime(
          session.checkInTime.year,
          session.checkInTime.month,
          session.checkInTime.day,
        ),
      ),
      'originalCheckInTime': Timestamp.fromDate(session.checkInTime),
      'newCheckInTime': Timestamp.fromDate(newInTime),
      'wasCheckInModified': wasCheckInModified,
      'originalCheckOutTime': session.checkOutTime != null
          ? Timestamp.fromDate(session.checkOutTime!)
          : null,
      'newCheckOutTime': hasCheckOut && newOutTime != null
          ? Timestamp.fromDate(newOutTime)
          : null,
      'wasCheckOutModified': wasCheckOutModified,
      'isNewCheckOutCreated': isNewCheckOutCreated,
      'originalDurationMinutes': origDurationMins,
      'newDurationMinutes': newDurationMins,
      'adjustedByUID': hrUid,
      'adjustedByName': hrName,
      'adjustedByRole': 'HR',
      'reason': reason,
      'notes': notes.isNotEmpty ? notes : null,
      'adjustedAt': FieldValue.serverTimestamp(),
    });

    // 4. Send In-App Notification to Delegate
    final notifRef = FirebaseFirestore.instance
        .collection('notifications')
        .doc();
    final dateStr = DateFormat('yyyy/MM/dd', 'ar').format(session.checkInTime);
    batch.set(notifRef, {
      'delegateUid': widget.delegate.uid,
      // TAS-968: no phoneNumber when empty ('' matched other users' '').
      if (widget.delegate.phoneNumber.trim().isNotEmpty)
        'phoneNumber': widget.delegate.phoneNumber,
      'companyUID': companyUID,
      'organizationId': orgUID,
      'title': 'تعديل إداري في سجل الحضور والانصراف',
      'body':
          'قامت إدارة الموارد البشرية بتعديل توقيت جلسة حضورك في فرع "${BranchDisplayCache.instance.displayName(session.branchName)}" بتاريخ $dateStr. السبب: $reason.',
      'type': 'attendance_adjusted',
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': hrUid,
      'senderName': hrName,
    });

    // 5. Commit batch atomically
    await batch.commit();

    // 6. Reload attendance data
    await _fetchDelegateLogs();

    if (mounted) {
      showTashilSnackBar(context, _l10n.hrDetailAdjustSuccess);
    }
  }

  void _navigateToAdjustments() {
    // Web shell (TAS-146): one «سجل تعديلات الحضور» page, the sidebar tab,
    // filtered to this delegate. Mobile keeps the full-screen push.
    if (widget.inShell && HrShellLink.canOpenAdjustments) {
      HrShellLink.openAdjustmentsFor(
        delegateUID: widget.delegate.uid,
        delegateName: widget.delegate.fullName,
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HRAttendanceAdjustmentsScreen(
          hrDelegate: widget.hrDelegate ?? widget.delegate,
          initialDelegateUID: widget.delegate.uid,
          showAppBar: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isWide = MediaQuery.of(context).size.width > 768;

    final body = _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _loadError != null
        ? HrEmptyState(
            key: const Key('hr_attendance_detail_error'),
            icon: Icons.error_outline_rounded,
            title: _l10n.hrDetailLoadErrorTitle,
            message: hrAttendanceLoadErrorMessage(_loadError!, _l10n),
            action: FilledButton.tonal(
              onPressed: _loadBranchesAndAttendance,
              child: Text(_l10n.retry),
            ),
          )
        : RefreshIndicator(
            onRefresh: _refreshLogs,
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.symmetric(
                horizontal: isWide ? 24 : 12,
                vertical: 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Delegate Profile Card
                  AnimatedScale(
                    scale: _headerShrunk ? 0.96 : 1.0,
                    duration: const Duration(milliseconds: 200),
                    child: AnimatedOpacity(
                      opacity: _showCompactHeader ? 0.4 : 1.0,
                      duration: const Duration(milliseconds: 200),
                      child: _buildDelegateProfileHeader(colorScheme, isWide),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. Month Selector Navigation Bar
                  _buildMonthSelectorBar(colorScheme, isWide),
                  const SizedBox(height: 16),

                  // 3. Monthly Analytics KPI Cards
                  _buildMonthlyKpiCards(colorScheme, isWide),
                  const SizedBox(height: 20),

                  // 4. Filter & Search Controls
                  _buildFilterBar(colorScheme, isWide),
                  const SizedBox(height: 16),

                  // 5. Attendance History Table / Cards
                  _buildHistorySection(colorScheme, isWide),
                ],
              ),
            ),
          );

    if (widget.inShell) {
      return Scaffold(
        backgroundColor: colorScheme.surfaceContainerLowest,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildShellToolbar(),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        titleSpacing: 0,
        title: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: _showCompactHeader
              ? Row(
                  key: const ValueKey('compact'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppAvatar(
                      imageUrl: widget.delegate.personalPhotoUrl,
                      fallbackText: widget.delegate.fullName,
                      radius: 16,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        widget.delegate.fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                )
              : KeyedSubtree(
                  key: const ValueKey('full'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isWide
                            ? _l10n.hrDetailTitleWide
                            : _l10n.hrDetailTitleNarrow,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        widget.delegate.fullName,
                        style: HrFont.labelSmallOf(context)?.copyWith(
                          fontWeight: FontWeight.normal,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
        ),
        centerTitle: false,
        actions: [
          if (mayAddManualAttendance(widget.hrDelegate))
            IconButton(
              key: const Key('hr_attendance_add_manual'),
              tooltip: AppLocalizations.of(context)!.hrAttManualTitle,
              onPressed: _addManualAttendance,
              icon: const Icon(Icons.edit_calendar_rounded),
            ),
          IconButton(
            tooltip: _l10n.hrDetailAdminEditsLog,
            onPressed: _navigateToAdjustments,
            icon: const Icon(Icons.history_edu_rounded),
          ),
          IconButton(
            tooltip: _l10n.hrDetailExportCsvTooltip,
            onPressed: _exportMonthlyReportToCSV,
            icon: const Icon(Icons.download_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: body,
    );
  }

  /// TAS-395: the delegate's chain branches, once each, for the form.
  List<Branch> get _delegateBranches {
    final org = widget.delegate.organizationUID.trim();
    final byId = <String, Branch>{};
    for (final b in _branchesByName.values) {
      if (org.isNotEmpty && (b.organizationUID ?? '') != org) continue;
      byId[b.id] = b;
    }
    return byId.values.toList()
      ..sort((a, b) => a.branchName.compareTo(b.branchName));
  }

  /// TAS-395: HR adds a full session (server callable), then reloads.
  Future<void> _addManualAttendance() async {
    final added = await showHrManualAttendanceDialog(
      context,
      delegate: widget.delegate,
      branches: _delegateBranches,
    );
    if (!added || !mounted) return;
    showTashilSnackBar(context, AppLocalizations.of(context)!.hrAttManualAdded);
    await _refreshLogs();
  }

  /// Actions of the page inside the web shell, where there is no app bar.
  Widget _buildShellToolbar() {
    return Padding(
      key: const Key('hr_attendance_detail_toolbar'),
      padding: const EdgeInsetsDirectional.fromSTEB(24, 4, 24, 0),
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 8,
        children: [
          if (mayAddManualAttendance(widget.hrDelegate))
            FilledButton.tonalIcon(
              key: const Key('hr_attendance_add_manual'),
              onPressed: _addManualAttendance,
              icon: const Icon(Icons.edit_calendar_rounded, size: 18),
              label: Text(AppLocalizations.of(context)!.hrAttManualTitle),
            ),
          OutlinedButton.icon(
            key: const Key('hr_attendance_detail_open_edits'),
            onPressed: _navigateToAdjustments,
            icon: const Icon(Icons.history_edu_rounded, size: 18),
            label: Text(_l10n.hrDetailAttendanceEdits),
          ),
          OutlinedButton.icon(
            key: const Key('hr_attendance_detail_export'),
            onPressed: _exportMonthlyReportToCSV,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(_l10n.hrDetailExportMonthly),
          ),
        ],
      ),
    );
  }

  // --- 1. Delegate Profile Header ---
  Widget _buildDelegateProfileHeader(ColorScheme colorScheme, bool isWide) {
    final textTheme = Theme.of(context).textTheme;
    final infoLines = <Widget>[
      _buildInfoBadge(Icons.phone_rounded, widget.delegate.phoneNumber),
      _buildInfoBadge(Icons.badge_outlined, widget.delegate.nationalityID),
      if (widget.delegate.companyName.isNotEmpty)
        _buildInfoBadge(Icons.apartment_rounded, widget.delegate.companyName),
      if (widget.delegate.boundDeviceModel != null &&
          widget.delegate.boundDeviceModel!.isNotEmpty)
        _buildInfoBadge(
          Icons.smartphone_rounded,
          widget.delegate.boundDeviceModel!,
        ),
    ];
    return Card(
      elevation: 0,
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HrRadius.card),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(isWide ? 20 : 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Start side (right in RTL): name + data lines.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.delegate.fullName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (isWide)
                    Wrap(spacing: 16, runSpacing: 4, children: infoLines)
                  else
                    ...infoLines.map(
                      (w) => Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: w,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // End side (left in RTL): avatar, then actions, then role badge.
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppAvatar(
                  imageUrl: widget.delegate.personalPhotoUrl,
                  fallbackText: widget.delegate.fullName,
                  radius: isWide ? 32 : 28,
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TashilIconButton.filled(
                      icon: Icons.call_rounded,
                      size: isWide ? 36 : 32,
                      iconSize: isWide ? 18 : 16,
                      tooltip: _l10n.hrDetailCallDelegate,
                      onPressed: () =>
                          _makePhoneCall(widget.delegate.phoneNumber),
                    ),
                    const SizedBox(width: 6),
                    TashilIconButton.filled(
                      icon: Icons.chat_bubble_outline_rounded,
                      size: isWide ? 36 : 32,
                      iconSize: isWide ? 18 : 16,
                      tooltip: _l10n.hrDetailWhatsApp,
                      onPressed: () =>
                          _openWhatsApp(widget.delegate.phoneNumber),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(HrRadius.chip),
                  ),
                  child: Text(
                    widget.delegate.role == UserRole.delegate
                        ? _l10n.hrDetailRoleDelegatePromoter
                        : _l10n.supervisor,
                    style: HrFont.labelSmallOf(context)?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onPrimaryContainer,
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

  Widget _buildInfoBadge(IconData icon, String text) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  // --- 2. Month Selector Navigation Bar ---
  Widget _buildMonthSelectorBar(ColorScheme colorScheme, bool isWide) {
    final monthDisplay = DateFormat('MMMM yyyy', _lang).format(_selectedMonth);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 16 : 8,
        vertical: isWide ? 10 : 6,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(HrRadius.card),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.shadow.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Previous month (start side = right in RTL)
          if (isWide)
            FilledButton.tonalIcon(
              onPressed: _goToPreviousMonth,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(HrRadius.card),
                ),
              ),
              icon: const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                textDirection: TextDirection.ltr,
              ),
              label: Text(_l10n.previousMonth),
            )
          else
            IconButton.filledTonal(
              tooltip: _l10n.previousMonth,
              onPressed: _goToPreviousMonth,
              icon: const Icon(
                Icons.chevron_right_rounded,
                textDirection: TextDirection.ltr,
              ),
            ),

          // Current displayed month (+ jump to current month)
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.calendar_month_rounded,
                  color: colorScheme.primary,
                  size: isWide ? 22 : 20,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      monthDisplay,
                      maxLines: 1,
                      // Was 18 / 15 (TAS-602 review): the nearest M3 roles.
                      style:
                          (isWide
                                  ? Theme.of(context).textTheme.titleMedium
                                  : Theme.of(context).textTheme.titleSmall)
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                    ),
                  ),
                ),
                if (!_isCurrentMonth) ...[
                  const SizedBox(width: 4),
                  if (isWide)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.today_rounded, size: 16),
                      label: Text(
                        _l10n.currentMonth,
                        style: HrFont.labelSmallOf(context)?.copyWith(),
                      ),
                      onPressed: _goToCurrentMonth,
                    )
                  else
                    IconButton(
                      tooltip: _l10n.currentMonth,
                      visualDensity: VisualDensity.compact,
                      color: colorScheme.primary,
                      onPressed: _goToCurrentMonth,
                      icon: const Icon(Icons.today_rounded, size: 20),
                    ),
                ],
              ],
            ),
          ),

          // Next month (end side = left in RTL)
          if (isWide)
            FilledButton.tonalIcon(
              onPressed: _goToNextMonth,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(HrRadius.card),
                ),
              ),
              label: Text(_l10n.nextMonth),
              icon: const Icon(
                Icons.chevron_left_rounded,
                size: 18,
                textDirection: TextDirection.ltr,
              ),
            )
          else
            IconButton.filledTonal(
              tooltip: _l10n.nextMonth,
              onPressed: _goToNextMonth,
              icon: const Icon(
                Icons.chevron_left_rounded,
                textDirection: TextDirection.ltr,
              ),
            ),
        ],
      ),
    );
  }

  // --- 3. Monthly Analytics KPI Cards (No horizontal scroll, 2x2 responsive grid on mobile) ---
  Widget _buildMonthlyKpiCards(ColorScheme colorScheme, bool isWide) {
    final l10n = _l10n;
    final kpis = [
      _KpiItem(
        title: l10n.hrDetailKpiPresentDays,
        value: l10n.hrDetailDaysCount(_uniquePresentDaysCount),
        subtitle: l10n.hrDetailKpiThisMonth,
        icon: Icons.how_to_reg_rounded,
        color: HrStatusColors.of(context).success,
      ),
      _KpiItem(
        title: l10n.hrDetailKpiCheckOuts,
        value: l10n.hrDetailTimesCount(_completedCheckOutsCount),
        subtitle: l10n.hrDetailKpiCompletedSessions,
        icon: Icons.logout_rounded,
        color: HrStatusColors.of(context).info,
      ),
      _KpiItem(
        title: l10n.hrDetailKpiTotalHours,
        value: _formattedTotalWorkedHoursShort,
        subtitle: l10n.hrDetailKpiActualWork,
        icon: Icons.access_time_filled_rounded,
        color: colorScheme.primary,
      ),
      _KpiItem(
        title: l10n.hrDetailKpiAvgHours,
        value: l10n.hrDetailAvgPerDayShort(_averageDailyHoursValue),
        subtitle: l10n.hrDetailKpiPerWorkDay,
        icon: Icons.speed_rounded,
        color: Theme.of(context).colorScheme.tertiary,
      ),
      _KpiItem(
        title: l10n.hrDetailKpiVisitedBranches,
        value: l10n.hrDetailBranchesCount(_branchesInCurrentMonth.length),
        subtitle: _branchesInCurrentMonth.isEmpty
            ? l10n.hrDetailNoBranches
            : _branchesInCurrentMonth
                  .take(2)
                  .map((b) => BranchDisplayCache.instance.displayName(b))
                  .join(', '),
        icon: Icons.store_rounded,
        color: Theme.of(context).colorScheme.primary,
      ),
    ];

    // One compact single-line row with the four stats (phone and wide).
    return Column(
      children: [
        _buildCompactStatsRow(kpis.take(4).toList(), colorScheme),
        if (_branchesInCurrentMonth.isNotEmpty) ...[
          const SizedBox(height: 8),
          Card.outlined(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(HrRadius.card),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            child: ExpansionTile(
              initiallyExpanded: false,
              dense: true,
              visualDensity: VisualDensity.compact,
              tilePadding: const EdgeInsets.symmetric(horizontal: 12),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              shape: const Border(),
              collapsedShape: const Border(),
              leading: Icon(
                Icons.storefront_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(
                l10n.hrDetailVisitedBranchesCount(
                  _branchesInCurrentMonth.length,
                ),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              children: [
                for (int i = 0; i < _branchesInCurrentMonth.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(
                          Icons.store_rounded,
                          size: 16,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: BranchNameLabel(
                            branchName: _branchesInCurrentMonth.elementAt(i),
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        _buildChainChip(
                          _branchesInCurrentMonth.elementAt(i),
                          colorScheme,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Small chip with the branch's chain (organization) name; hidden if unknown.
  Widget _buildChainChip(
    String branchName,
    ColorScheme colorScheme, {
    EdgeInsetsGeometry margin = const EdgeInsetsDirectional.only(start: 8),
  }) {
    return ValueListenableBuilder<int>(
      valueListenable: BranchDisplayCache.instance.version,
      builder: (context, _, child) {
        final chain = BranchDisplayCache.instance.organizationNameFor(
          branchName,
        );
        if (chain.isEmpty) return const SizedBox.shrink();
        return Container(
          margin: margin,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          constraints: const BoxConstraints(maxWidth: 120),
          decoration: BoxDecoration(
            color: colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(HrRadius.chip),
          ),
          child: Text(
            chain,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colorScheme.onSecondaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      },
    );
  }

  Widget _buildCompactStatsRow(List<_KpiItem> items, ColorScheme colorScheme) {
    final textTheme = Theme.of(context).textTheme;
    return Card.outlined(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HrRadius.card),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          children: [
            for (int i = 0; i < items.length; i++) ...[
              if (i > 0)
                SizedBox(
                  height: 28,
                  child: VerticalDivider(
                    width: 8,
                    color: colorScheme.outlineVariant,
                  ),
                ),
              Expanded(
                child: Tooltip(
                  message: '${items[i].title}: ${items[i].value}',
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(items[i].icon, size: 14, color: items[i].color),
                          const SizedBox(width: 3),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                items[i].value,
                                maxLines: 1,
                                style: textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        items[i].title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: HrFont.labelSmallOf(context)?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // --- 4. Filter Bar (Single Row: Branch Dropdown + Status Button Group + Compact Count Badge) ---
  /// Month sessions narrowed by the selected branch only (used for status counts).
  List<DelegateAttendanceSession> get _branchFilteredMonthlySessions {
    if (_selectedBranchFilter == 'all') return _monthlySessions;
    final sel = _selectedBranchFilter.toLowerCase().trim();
    return _monthlySessions
        .where((s) => s.branchName.toLowerCase().trim() == sel)
        .toList();
  }

  Widget _buildFilterBar(ColorScheme colorScheme, bool isWide) {
    final branches = ['all', ..._branchesInCurrentMonth];
    if (!isWide) {
      // Phone: branch chip on its own line, the three status chips on a second line.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildBranchFilterControl(branches, colorScheme),
          const SizedBox(height: 8),
          _buildStatusFilterControl(colorScheme),
        ],
      );
    }
    // Wide: one horizontally scrollable row.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: _buildBranchFilterControl(branches, colorScheme),
          ),
          const SizedBox(width: 8),
          _buildStatusFilterControl(colorScheme),
        ],
      ),
    );
  }

  Widget _buildBranchFilterControl(
    List<String> branches,
    ColorScheme colorScheme,
  ) {
    final selectedBranch = branches.contains(_selectedBranchFilter)
        ? _selectedBranchFilter
        : 'all';
    final label = selectedBranch == 'all'
        ? _l10n.hrDetailAllBranchesCount(_branchesInCurrentMonth.length)
        : BranchDisplayCache.instance.displayName(selectedBranch);

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(HrRadius.pill),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          width: 1.0,
        ),
      ),
      child: PopupMenuButton<String>(
        tooltip: _l10n.filterByBranch,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HrRadius.card),
        ),
        initialValue: selectedBranch,
        onSelected: (val) {
          setState(() => _selectedBranchFilter = val);
        },
        itemBuilder: (ctx) => branches.map((b) {
          final isSelected = b == selectedBranch;
          return PopupMenuItem<String>(
            value: b,
            child: Row(
              children: [
                Icon(
                  b == 'all' ? Icons.storefront_rounded : Icons.store_rounded,
                  size: 18,
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    b == 'all'
                        ? _l10n.hrDetailAllBranchesCount(
                            _branchesInCurrentMonth.length,
                          )
                        : BranchDisplayCache.instance.displayName(b),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w500,
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.onSurface,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isSelected) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                ],
              ],
            ),
          );
        }).toList(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.storefront_rounded,
                size: 16,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 17,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusFilterControl(ColorScheme colorScheme) {
    final base = _branchFilteredMonthlySessions;
    final completed = base.where((s) => s.checkOutTime != null).length;
    // Red only for truly unfinished sessions (present-now is not an error).
    final hasAlert = base.any(_isIncompleteSession);
    final options = <(String, String, int)>[
      ('all', _l10n.all, base.length),
      ('completed', _l10n.hrDetailStatusCompleted, completed),
      ('incomplete', _l10n.hrDetailStatusIncomplete, base.length - completed),
    ];
    // Wrap, not Row: on a 360 px phone with a wide fallback font the three
    // chips do not fit on one line (TAS-187). In the wide layout the parent
    // scrolls horizontally, so they still stay on one line there.
    return Wrap(
      key: const Key('hr_attendance_status_filter'),
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (value, label, count) in options)
          FilterChip(
            // No checkmark: the count badge already marks the chip and the
            // three chips must stay on one line at 360 px (TAS-187).
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            selected: _selectedStatusFilter == value,
            onSelected: (_) => setState(() => _selectedStatusFilter = value),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                Badge(
                  label: Text('$count'),
                  textStyle: HrFont.labelSmallOf(context),
                  backgroundColor: value == 'incomplete' && hasAlert
                      ? colorScheme.error
                      : colorScheme.primary,
                  textColor: value == 'incomplete' && hasAlert
                      ? colorScheme.onError
                      : colorScheme.onPrimary,
                ),
              ],
            ),
          ),
      ],
    );
  }

  // --- 5. Attendance History Section (Table View on Mobile & Web) ---
  Widget _buildHistorySection(ColorScheme colorScheme, bool isWide) {
    final sessions = _filteredMonthlySessions;

    if (sessions.isEmpty) {
      return Card(
        elevation: 0,
        color: colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(HrRadius.card),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.event_busy_rounded,
                size: 56,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
              ),
              const SizedBox(height: 16),
              Text(
                _l10n.hrDetailNoRecordsForMonth(
                  DateFormat('MMMM yyyy', _lang).format(_selectedMonth),
                ),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _l10n.hrDetailNoRecordsHint,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return _buildAttendanceTable(sessions, colorScheme);
  }

  // Desktop & Mobile Table Column Flex Constants (Guaranteed 1:1 Header/Row Synchronization)
  static const int _colFlexDate = 15; // التاريخ واليوم
  static const int _colFlexBranch = 20; // الفرع
  static const int _colFlexInTime = 14; // تسجيل الحضور
  static const int _colFlexOutTime = 18; // تسجيل الانصراف
  static const int _colFlexDuration = 13; // مدة العمل
  static const int _colFlexStatus = 15; // الحالة
  static const int _colFlexActions = 10; // الإجراءات

  // Table View (Responsive on Mobile with Smooth Horizontal Scroll & Direct on Desktop)
  Widget _buildAttendanceTable(
    List<DelegateAttendanceSession> sessions,
    ColorScheme colorScheme,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 840) {
          return _buildAttendanceDayCards(sessions, colorScheme);
        }
        return _buildAttendanceTableView(sessions, colorScheme);
      },
    );
  }

  // Compact/medium widths (<840dp): one Material 3 card per session instead of the wide table.
  Widget _buildAttendanceDayCards(
    List<DelegateAttendanceSession> sessions,
    ColorScheme colorScheme,
  ) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: sessions.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, index) =>
          _buildAttendanceDayCard(sessions[index], colorScheme),
    );
  }

  Widget _buildAttendanceDayCard(
    DelegateAttendanceSession s,
    ColorScheme colorScheme,
  ) {
    final dateStr = DateFormat('yyyy/MM/dd', 'en').format(s.checkInTime);
    final l10n = _l10n;
    final dayStr = DateFormat('EEEE', _lang).format(s.checkInTime);
    final inTimeStr = DateFormat('hh:mm a', _lang).format(s.checkInTime);
    final outTimeStr = s.checkOutTime != null
        ? DateFormat('hh:mm a', _lang).format(s.checkOutTime!)
        : '-';
    final outColor = s.isAutoCheckOut
        ? Theme.of(context).colorScheme.onSecondaryContainer
        : (s.checkOutTime != null
              ? HrStatusColors.of(context).info
              : colorScheme.onSurfaceVariant);
    final outIconColor = s.isAutoCheckOut
        ? Theme.of(context).colorScheme.onSecondaryContainer
        : (s.checkOutTime != null
              ? HrStatusColors.of(context).info
              : colorScheme.error.withValues(alpha: 0.6));

    Widget metric(
      IconData icon,
      Color iconColor,
      String label,
      String value,
      Color valueColor,
    ) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: HrFont.labelSmallOf(
                context,
              )?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(icon, size: 15, color: iconColor),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: valueColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // TAS-602: an unfinished session is shown by its status pills only; the
    // card itself keeps the one card style of the screen (m3-kit).
    return Card.outlined(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HrRadius.card),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: KeyedSubtree(
        child: InkWell(
          onTap: () => _showSessionDetailsDialog(s),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Date + weekday, status and actions
                Row(
                  children: [
                    Icon(
                      Icons.calendar_today_rounded,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    // TAS-678: on a 360 px phone with a wider font the date
                    // moves under the weekday instead of overflowing the row.
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            dayStr,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            dateStr,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    TashilIconButton.filled(
                      icon: Icons.edit_calendar_rounded,
                      size: 32,
                      iconSize: 16,
                      tooltip: _l10n.hrDetailEditSessionTime,
                      onPressed: () => _showEditAttendanceDialog(s),
                    ),
                    const SizedBox(width: 4),
                    TashilIconButton.filled(
                      icon: Icons.info_outline_rounded,
                      size: 32,
                      iconSize: 16,
                      tooltip: _l10n.hrDetailViewSessionDetails,
                      onPressed: () => _showSessionDetailsDialog(s),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Branch (full name, up to 2 lines, address underneath)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.storefront_rounded,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: BranchNameLabel(
                        branchName: s.branchName,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    _buildChainChip(s.branchName, colorScheme),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _buildStatusBadge(s, colorScheme),
                      if (s.checkOutOutsideBranch)
                        AttendanceOutsideCheckOutLabel(
                          key: Key('hr_attendance_outside_checkout_${s.id}'),
                          distanceMeters: s.checkOutDistanceMeters,
                        ),
                      if (s.offline.any)
                        AttendanceOfflineLabel(
                          key: Key('hr_attendance_offline_${s.id}'),
                          flag: s.offline,
                        ),
                      if (s.qrReview != null)
                        AttendanceQrReviewLabel(
                          key: Key('hr_attendance_qr_${s.id}'),
                          note: s.qrReview!,
                        ),
                      if (s.isManualEntry)
                        AttendanceManualLabel(
                          key: Key('hr_attendance_manual_${s.id}'),
                          reason: s.adjustmentReason,
                        ),
                    ],
                  ),
                ),
                const Divider(height: 20),
                // Check-in / check-out / duration
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      metric(
                        Icons.login_rounded,
                        HrStatusColors.of(context).success,
                        l10n.hrDetailCheckInWord,
                        inTimeStr,
                        HrStatusColors.of(context).success,
                      ),
                      metric(
                        s.isAutoCheckOut
                            ? Icons.auto_mode_rounded
                            : Icons.logout_rounded,
                        outIconColor,
                        s.isAutoCheckOut
                            ? l10n.hrDetailCheckOutAuto
                            : l10n.hrDetailCheckOutWord,
                        outTimeStr,
                        outColor,
                      ),
                      metric(
                        Icons.schedule_rounded,
                        colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                        l10n.hrDetailWorkDuration,
                        s.formattedDurationOf(l10n),
                        colorScheme.onSurface,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Expanded widths (>=840dp): table with flexible, wrapping branch column.
  Widget _buildAttendanceTableView(
    List<DelegateAttendanceSession> sessions,
    ColorScheme colorScheme,
  ) {
    return Card(
      elevation: 0,
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HrRadius.card),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const double minTableWidth = 840.0;
          final bool needsScroll = constraints.maxWidth < minTableWidth;
          final double tableWidth = needsScroll
              ? minTableWidth
              : constraints.maxWidth;

          Widget tableContent = SizedBox(
            width: tableWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Table Header
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  color: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  child: Row(
                    children: [
                      _buildHeaderCell(
                        _l10n.hrDetailColDateDay,
                        flex: _colFlexDate,
                      ),
                      _buildHeaderCell(
                        _l10n.attBranchLabel,
                        flex: _colFlexBranch,
                      ),
                      _buildHeaderCell(_l10n.checkIn2, flex: _colFlexInTime),
                      _buildHeaderCell(_l10n.checkOut2, flex: _colFlexOutTime),
                      _buildHeaderCell(
                        _l10n.hrDetailWorkDuration,
                        flex: _colFlexDuration,
                      ),
                      _buildHeaderCell(
                        _l10n.hrDetailColStatus,
                        flex: _colFlexStatus,
                      ),
                      _buildHeaderCell(
                        _l10n.hrDetailColActions,
                        flex: _colFlexActions,
                        alignment: AlignmentDirectional.center,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, thickness: 1),

                // Table Rows
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: sessions.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                  ),
                  itemBuilder: (ctx, index) {
                    final s = sessions[index];
                    final isEven = index % 2 == 0;
                    final dateStr = DateFormat(
                      'yyyy/MM/dd',
                      'en',
                    ).format(s.checkInTime);
                    final dayStr = DateFormat(
                      'EEEE',
                      _lang,
                    ).format(s.checkInTime);
                    final inTimeStr = DateFormat(
                      'hh:mm a',
                      _lang,
                    ).format(s.checkInTime);
                    final outTimeStr = s.checkOutTime != null
                        ? DateFormat('hh:mm a', _lang).format(s.checkOutTime!)
                        : '-';

                    final bool isAlert = _isIncompleteSession(s);
                    return Material(
                      color: isAlert
                          ? colorScheme.errorContainer.withValues(alpha: 0.18)
                          : (isEven
                                ? colorScheme.surface
                                : colorScheme.surfaceContainerHighest
                                      .withValues(alpha: 0.15)),
                      shape: isAlert
                          ? BorderDirectional(
                              start: BorderSide(
                                color: colorScheme.error,
                                width: 4,
                              ),
                            )
                          : null,
                      child: InkWell(
                        onTap: () => _showSessionDetailsDialog(s),
                        hoverColor: colorScheme.primary.withValues(alpha: 0.04),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              // 1. Date & Day
                              Expanded(
                                flex: _colFlexDate,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 12,
                                  ),
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          dayStr,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          dateStr,
                                          style: HrFont.labelSmallOf(context)
                                              ?.copyWith(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                              // 2. Branch
                              Expanded(
                                flex: _colFlexBranch,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 12,
                                  ),
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.storefront_rounded,
                                          size: 16,
                                          color: colorScheme.primary,
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              _buildChainChip(
                                                s.branchName,
                                                colorScheme,
                                                margin: const EdgeInsets.only(
                                                  bottom: 2,
                                                ),
                                              ),
                                              BranchNameLabel(
                                                branchName: s.branchName,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                              // 3. Check-in Time
                              Expanded(
                                flex: _colFlexInTime,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 12,
                                  ),
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.login_rounded,
                                          size: 16,
                                          color: HrStatusColors.of(
                                            context,
                                          ).success,
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            inTimeStr,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  color: HrStatusColors.of(
                                                    context,
                                                  ).success,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                              // 4. Check-out Time (Wrapped with generous flex to eliminate overflow, clear non-orange colors)
                              Expanded(
                                flex: _colFlexOutTime,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 12,
                                  ),
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 6,
                                      runSpacing: 3,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              s.isAutoCheckOut
                                                  ? Icons.auto_mode_rounded
                                                  : Icons.logout_rounded,
                                              size: 16,
                                              color: s.isAutoCheckOut
                                                  ? Theme.of(context)
                                                        .colorScheme
                                                        .onSecondaryContainer
                                                  : (s.checkOutTime != null
                                                        ? HrStatusColors.of(
                                                            context,
                                                          ).info
                                                        : colorScheme.error
                                                              .withValues(
                                                                alpha: 0.6,
                                                              )),
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              outTimeStr,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                    color: s.isAutoCheckOut
                                                        ? Theme.of(context)
                                                              .colorScheme
                                                              .onSecondaryContainer
                                                        : (s.checkOutTime !=
                                                                  null
                                                              ? HrStatusColors.of(
                                                                  context,
                                                                ).info
                                                              : colorScheme
                                                                    .onSurfaceVariant),
                                                  ),
                                            ),
                                          ],
                                        ),
                                        if (s.isAutoCheckOut)
                                          Tooltip(
                                            message:
                                                _l10n.hrDetailAutoClosedTooltip,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 5.5,
                                                    vertical: 1.5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .secondaryContainer,
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                border: Border.all(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .secondaryContainer,
                                                ),
                                              ),
                                              child: Text(
                                                _l10n.hrDetailAutoBadge,
                                                style:
                                                    HrFont.labelSmallOf(
                                                      context,
                                                    )?.copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSecondaryContainer,
                                                    ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                              // 5. Work Duration
                              Expanded(
                                flex: _colFlexDuration,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 12,
                                  ),
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.schedule_rounded,
                                          size: 15,
                                          color: colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.7),
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            s.formattedDurationOf(_l10n),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  color: colorScheme.onSurface,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                              // 6. Status Badge
                              Expanded(
                                flex: _colFlexStatus,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 12,
                                  ),
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        _buildStatusBadge(s, colorScheme),
                                        if (s.checkOutOutsideBranch)
                                          AttendanceOutsideCheckOutLabel(
                                            key: Key(
                                              'hr_attendance_outside_checkout_${s.id}',
                                            ),
                                            distanceMeters:
                                                s.checkOutDistanceMeters,
                                          ),
                                        if (s.offline.any)
                                          AttendanceOfflineLabel(
                                            key: Key(
                                              'hr_attendance_offline_${s.id}',
                                            ),
                                            flag: s.offline,
                                          ),
                                        if (s.qrReview != null)
                                          AttendanceQrReviewLabel(
                                            key: Key(
                                              'hr_attendance_qr_${s.id}',
                                            ),
                                            note: s.qrReview!,
                                          ),
                                        if (s.isManualEntry)
                                          AttendanceManualLabel(
                                            key: Key(
                                              'hr_attendance_manual_${s.id}',
                                            ),
                                            reason: s.adjustmentReason,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                              // 7. Actions (Edit & Details)
                              Expanded(
                                flex: _colFlexActions,
                                child: Align(
                                  alignment: AlignmentDirectional.center,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TashilIconButton(
                                        icon: Icons.edit_calendar_rounded,
                                        size: 32,
                                        iconSize: 16,
                                        tooltip: _l10n.hrDetailEditSessionTime,
                                        onPressed: () =>
                                            _showEditAttendanceDialog(s),
                                      ),
                                      const SizedBox(width: 4),
                                      TashilIconButton(
                                        icon: Icons.info_outline_rounded,
                                        size: 32,
                                        iconSize: 16,
                                        tooltip:
                                            _l10n.hrDetailViewSessionDetails,
                                        onPressed: () =>
                                            _showSessionDetailsDialog(s),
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
                  },
                ),
              ],
            ),
          );

          if (needsScroll) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: tableContent,
            );
          }
          return tableContent;
        },
      ),
    );
  }

  Widget _buildHeaderCell(
    String text, {
    required int flex,
    AlignmentDirectional alignment = AlignmentDirectional.centerStart,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 12),
        child: Align(
          alignment: alignment,
          child: Text(
            text,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  /// No check-out recorded and not currently checked in (unfinished session).
  bool _isIncompleteSession(DelegateAttendanceSession s) =>
      s.checkOutTime == null && !s.isAutoCheckOut && !s.isOngoing;

  Widget _buildStatusBadge(
    DelegateAttendanceSession s,
    ColorScheme colorScheme,
  ) {
    final bool isCompleted = s.checkOutTime != null;
    final bool isOngoing = s.isOngoing;

    final Color bgColor;
    final Color borderColor;
    final Color textColor;
    final IconData icon;
    final String label;

    final status = HrStatusColors.of(context);
    final isWeb = WebRuntimePolicy.isWeb;

    if (s.isMissingCheckOut) {
      // TAS-362: zero hours until HR sets the check-out (warning, not error).
      bgColor = status.warningContainer;
      borderColor = status.warning.withValues(alpha: 0.5);
      textColor = status.onWarningContainer;
      icon = Icons.schedule_rounded;
      label = _l10n.hrDetailStatusMissingZero;
    } else if (isWeb && s.isAutoCheckOut) {
      // Web, approved status colors: auto check-out = warning.
      bgColor = status.warningContainer;
      borderColor = status.warning.withValues(alpha: 0.5);
      textColor = status.onWarningContainer;
      icon = Icons.auto_mode_rounded;
      label = _l10n.hrDetailStatusCompletedAuto;
    } else if (isWeb && isCompleted) {
      // Web, approved status colors: normal check-out = info.
      bgColor = status.infoContainer;
      borderColor = status.info.withValues(alpha: 0.5);
      textColor = status.onInfoContainer;
      icon = Icons.check_circle_rounded;
      label = _l10n.hrDetailStatusCheckedOut;
    } else if (isWeb && isOngoing) {
      // Web, approved status colors: present = success.
      bgColor = status.successContainer;
      borderColor = status.success.withValues(alpha: 0.5);
      textColor = status.onSuccessContainer;
      icon = Icons.timelapse_rounded;
      label = _l10n.hrDetailStatusPresentNow;
    } else if (s.isAutoCheckOut) {
      // Closed by the system: counted as complete, shown neutral (not an error).
      bgColor = colorScheme.secondaryContainer;
      borderColor = colorScheme.outlineVariant;
      textColor = colorScheme.onSecondaryContainer;
      icon = Icons.auto_mode_rounded;
      label = _l10n.hrDetailStatusCompletedAuto;
    } else if (isCompleted) {
      bgColor = HrStatusColors.of(context).successContainer;
      borderColor = HrStatusColors.of(context).successContainer;
      textColor = HrStatusColors.of(context).success;
      icon = Icons.check_circle_rounded;
      label = _l10n.hrDetailStatusCheckedOut;
    } else if (isOngoing) {
      bgColor = colorScheme.primaryContainer;
      borderColor = colorScheme.primary.withValues(alpha: 0.4);
      textColor = colorScheme.onPrimaryContainer;
      icon = Icons.timelapse_rounded;
      label = _l10n.hrDetailStatusPresentNow;
    } else {
      bgColor = colorScheme.errorContainer;
      borderColor = colorScheme.error.withValues(alpha: 0.5);
      textColor = colorScheme.onErrorContainer;
      icon = Icons.warning_amber_rounded;
      label = _l10n.hrDetailStatusIncompleteNoCheckOut;
    }

    final badgeWidget = Tooltip(
      key: Key('hr_attendance_status_badge_${s.id}'),
      message: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(HrRadius.card),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: textColor),
            const SizedBox(width: 5),
            // Shrinks with an ellipsis in a narrow column or with a wider font
            // instead of overflowing (TAS-184).
            Flexible(
              child: Text(
                label,
                key: const Key('hr_attendance_status_badge_label'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HrFont.labelSmallOf(
                  context,
                )?.copyWith(fontWeight: FontWeight.bold, color: textColor),
              ),
            ),
          ],
        ),
      ),
    );

    if (!s.isManuallyAdjusted) {
      return badgeWidget;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        badgeWidget,
        const SizedBox(height: 3),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: isWeb
                ? colorScheme.surfaceContainerHigh
                : Theme.of(context).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(HrRadius.chip),
            border: Border.all(
              color: isWeb
                  ? colorScheme.outlineVariant
                  : Theme.of(context).colorScheme.outlineVariant,
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.edit_note_rounded,
                size: 11,
                color: isWeb
                    ? colorScheme.onSurfaceVariant
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  _l10n.hrDetailAdjustedByAdmin,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HrFont.labelSmallOf(context)?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isWeb
                        ? colorScheme.onSurfaceVariant
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KpiItem {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _KpiItem({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });
}

// ============================================================================
// Modern Material 3 Attendance Time Adjustment Bottom Sheet / Dialog
// ============================================================================
class _EditAttendanceSheet extends StatefulWidget {
  final DelegateAttendanceSession session;
  final Delegate delegate;
  final Delegate? hrDelegate;
  final bool isBottomSheet;
  final Future<void> Function({
    required DateTime newInTime,
    required DateTime? newOutTime,
    required bool hasCheckOut,
    required String reason,
    required String notes,
  })
  onSave;

  const _EditAttendanceSheet({
    required this.session,
    required this.delegate,
    this.hrDelegate,
    required this.isBottomSheet,
    required this.onSave,
  });

  @override
  State<_EditAttendanceSheet> createState() => _EditAttendanceSheetState();
}

class _EditAttendanceSheetState extends State<_EditAttendanceSheet> {
  static const List<String> _adjustmentReasons = [
    'نسيان تسجيل الانصراف من قِبل المندوب',
    'عطل في هاتف المندوب أو نفاد البطارية',
    'مشكلة تقنية في تطبيق المندوب أو الاتصال',
    'توجيه إداري بتمديد أو تعديل فترة العمل',
    'إذن مسبق وموافق عليه من المشرف الميداني',
    'تصحيح توقيت الحضور (حضور مبكر/متأخر معتمد)',
    'أخرى (يرجى التوضيح في الملاحظات الإدارية)',
  ];

  late TimeOfDay _selectedCheckInTime;
  late bool _hasCheckOut;
  late TimeOfDay _selectedCheckOutTime;
  late String _selectedReason;
  final TextEditingController _notesController = TextEditingController();
  bool _isSaving = false;
  String? _localValidationError;

  @override
  void initState() {
    super.initState();
    _selectedCheckInTime = TimeOfDay.fromDateTime(widget.session.checkInTime);
    _hasCheckOut = widget.session.checkOutTime != null;
    _selectedCheckOutTime = widget.session.checkOutTime != null
        ? TimeOfDay.fromDateTime(widget.session.checkOutTime!)
        : const TimeOfDay(hour: 17, minute: 0);
    _selectedReason = _adjustmentReasons.first;
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  String _formatTime(TimeOfDay t) {
    final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final m = t.minute.toString().padLeft(2, '0');
    final period = t.period == DayPeriod.am
        ? _l10n.hrDetailAm
        : _l10n.hrDetailPm;
    return '$h:$m $period';
  }

  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  /// The reason in the app language. The stored value stays the Arabic
  /// text of [_adjustmentReasons] (audit log, notification, filters).
  String _reasonLabel(String reason) {
    final l10n = _l10n;
    switch (_adjustmentReasons.indexOf(reason)) {
      case 0:
        return l10n.hrDetailReasonForgot;
      case 1:
        return l10n.hrDetailReasonPhone;
      case 2:
        return l10n.hrDetailReasonTech;
      case 3:
        return l10n.hrDetailReasonDirective;
      case 4:
        return l10n.hrDetailReasonPriorPermission;
      case 5:
        return l10n.hrDetailReasonCorrection;
      case 6:
        return l10n.hrDetailReasonOther;
    }
    return reason;
  }

  IconData _getReasonIcon(String reason) {
    if (reason.contains('نسيان')) return Icons.timer_off_rounded;
    if (reason.contains('عطل') || reason.contains('البطارية'))
      return Icons.battery_alert_rounded;
    if (reason.contains('مشكلة تقنية') || reason.contains('الاتصال')) {
      return Icons.phonelink_erase_rounded;
    }
    if (reason.contains('توجيه إداري'))
      return Icons.assignment_turned_in_rounded;
    if (reason.contains('إذن مسبق')) return Icons.verified_user_rounded;
    if (reason.contains('تصحيح توقيت')) return Icons.edit_calendar_rounded;
    return Icons.more_horiz_rounded;
  }

  Future<void> _handleSave() async {
    final newInDateTime = DateTime(
      widget.session.checkInTime.year,
      widget.session.checkInTime.month,
      widget.session.checkInTime.day,
      _selectedCheckInTime.hour,
      _selectedCheckInTime.minute,
    );

    final newOutDateTime = _hasCheckOut
        ? DateTime(
            widget.session.checkInTime.year,
            widget.session.checkInTime.month,
            widget.session.checkInTime.day,
            _selectedCheckOutTime.hour,
            _selectedCheckOutTime.minute,
          )
        : null;

    final bool checkInChanged = newInDateTime != widget.session.checkInTime;
    final bool checkOutChanged =
        (widget.session.checkOutTime == null && _hasCheckOut) ||
        (widget.session.checkOutTime != null &&
            (!_hasCheckOut || newOutDateTime != widget.session.checkOutTime));

    if (!checkInChanged && !checkOutChanged) {
      setState(() {
        _localValidationError = _l10n.hrDetailNoTimeChange;
      });
      return;
    }

    if (_selectedReason.startsWith('أخرى') &&
        _notesController.text.trim().isEmpty) {
      setState(() {
        _localValidationError = _l10n.hrDetailNotesRequiredForOther;
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _localValidationError = null;
    });

    try {
      await widget.onSave(
        newInTime: newInDateTime,
        newOutTime: newOutDateTime,
        hasCheckOut: _hasCheckOut,
        reason: _selectedReason,
        notes: _notesController.text.trim(),
      );
      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _localValidationError = _l10n.hrDetailSaveError('$e');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = _l10n;
    final lang = Localizations.localeOf(context).languageCode;
    final dateStr = DateFormat(
      lang == 'ar' ? 'EEEE، d MMMM yyyy' : 'EEEE, d MMMM yyyy',
      lang,
    ).format(widget.session.checkInTime);
    final mediaQuery = MediaQuery.of(context);

    final newInDateTime = DateTime(
      widget.session.checkInTime.year,
      widget.session.checkInTime.month,
      widget.session.checkInTime.day,
      _selectedCheckInTime.hour,
      _selectedCheckInTime.minute,
    );

    final newOutDateTime = _hasCheckOut
        ? DateTime(
            widget.session.checkInTime.year,
            widget.session.checkInTime.month,
            widget.session.checkInTime.day,
            _selectedCheckOutTime.hour,
            _selectedCheckOutTime.minute,
          )
        : null;

    final bool isNegativeDuration =
        _hasCheckOut &&
        newOutDateTime != null &&
        (newOutDateTime.isBefore(newInDateTime) ||
            newOutDateTime.isAtSameMomentAs(newInDateTime));

    final Duration? newDuration =
        _hasCheckOut && !isNegativeDuration && newOutDateTime != null
        ? newOutDateTime.difference(newInDateTime)
        : null;

    String? durationDiffText;
    Color? durationDiffColor;
    if (newDuration != null) {
      final oldDurationMins = widget.session.duration?.inMinutes ?? 0;
      final newDurationMins = newDuration.inMinutes;
      final diffMins = newDurationMins - oldDurationMins;
      if (diffMins != 0) {
        final isPositive = diffMins > 0;
        final absMins = diffMins.abs();
        final h = absMins ~/ 60;
        final m = absMins % 60;
        final formattedDiff = h > 0
            ? (m > 0
                  ? l10n.hrDetailDurationHm(h, m)
                  : l10n.hrDetailDiffHours(h))
            : l10n.hrDetailDurationMinutes(m);
        durationDiffText = '${isPositive ? "+" : "-"}$formattedDiff';
        durationDiffColor = isPositive
            ? HrStatusColors.of(context).success
            : HrStatusColors.of(context).danger;
      } else {
        durationDiffText = l10n.hrDetailNoDurationChange;
        durationDiffColor = colorScheme.onSurfaceVariant;
      }
    }

    final bool canSave = !_isSaving && !isNegativeDuration;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. TAS-625: on the mobile sheet the drag handle comes from the theme.

        // 2. Header
        Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            widget.isBottomSheet ? 0 : 8,
            16,
            10,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(HrRadius.chip),
                ),
                child: Icon(
                  Icons.edit_calendar_rounded,
                  color: colorScheme.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.hrDetailEditDialogTitle,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${widget.delegate.fullName} • $dateStr',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                tooltip: l10n.closeAction,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // 3. Scrollable Body
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Branch Banner
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.4,
                    ),
                    borderRadius: BorderRadius.circular(HrRadius.card),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.storefront_rounded,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: BranchNameLabel(
                          branchName: widget.session.branchName,
                          prefix: l10n.hrDetailBranchPrefix,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Time Adjustment Section (Cohesive Dual Connected Cards)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(HrRadius.card),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Section Header with Checkout Toggle
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 18,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                l10n.hrDetailSetTimes,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _hasCheckOut
                                    ? l10n.checkOut2
                                    : l10n.hrDetailWithoutCheckOut,
                                style: HrFont.labelSmallOf(context)?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: _hasCheckOut
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Switch.adaptive(
                                value: _hasCheckOut,
                                activeTrackColor: colorScheme.primary
                                    .withValues(alpha: 0.5),
                                activeThumbColor: colorScheme.primary,
                                onChanged: _isSaving
                                    ? null
                                    : (val) {
                                        setState(() {
                                          _hasCheckOut = val;
                                          _localValidationError = null;
                                        });
                                      },
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Symmetrical Connected Dual-Tile Box (Button group style)
                      Container(
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(HrRadius.card),
                          border: Border.all(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.4,
                            ),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Row(
                          children: [
                            // 1. Check-in Time Tile
                            Expanded(
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: _isSaving
                                      ? null
                                      : () async {
                                          final picked = await showTimePicker(
                                            context: context,
                                            initialTime: _selectedCheckInTime,
                                          );
                                          if (picked != null) {
                                            setState(() {
                                              _selectedCheckInTime = picked;
                                              _localValidationError = null;
                                            });
                                          }
                                        },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 8,
                                    ),
                                    child: Column(
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.login_rounded,
                                              size: 15,
                                              color: HrStatusColors.of(
                                                context,
                                              ).success,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              l10n.hrDetailCheckInTime,
                                              style:
                                                  HrFont.labelSmallOf(
                                                    context,
                                                  )?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                    color: HrStatusColors.of(
                                                      context,
                                                    ).success,
                                                  ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: HrStatusColors.of(
                                              context,
                                            ).successContainer,
                                            borderRadius: BorderRadius.circular(
                                              HrRadius.chip,
                                            ),
                                            border: Border.all(
                                              color: HrStatusColors.of(
                                                context,
                                              ).successContainer,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.access_time_rounded,
                                                size: 14,
                                                color: HrStatusColors.of(
                                                  context,
                                                ).success,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _formatTime(
                                                  _selectedCheckInTime,
                                                ),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: HrStatusColors.of(
                                                        context,
                                                      ).success,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          l10n.hrDetailTapToEdit,
                                          style: HrFont.labelSmallOf(context)
                                              ?.copyWith(
                                                color:
                                                    HrStatusColors.of(context)
                                                        .success
                                                        .withValues(alpha: 0.8),
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Vertical Divider
                            Container(
                              width: 1,
                              height: 64,
                              color: colorScheme.outlineVariant.withValues(
                                alpha: 0.4,
                              ),
                            ),

                            // 2. Check-out Time Tile
                            Expanded(
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: (!_hasCheckOut || _isSaving)
                                      ? null
                                      : () async {
                                          final picked = await showTimePicker(
                                            context: context,
                                            initialTime: _selectedCheckOutTime,
                                          );
                                          if (picked != null) {
                                            setState(() {
                                              _selectedCheckOutTime = picked;
                                              _localValidationError = null;
                                            });
                                          }
                                        },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 8,
                                    ),
                                    child: Column(
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.logout_rounded,
                                              size: 15,
                                              color: _hasCheckOut
                                                  ? HrStatusColors.of(
                                                      context,
                                                    ).info
                                                  : colorScheme
                                                        .onSurfaceVariant,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              l10n.hrDetailCheckOutTime,
                                              style:
                                                  HrFont.labelSmallOf(
                                                    context,
                                                  )?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                    color: _hasCheckOut
                                                        ? HrStatusColors.of(
                                                            context,
                                                          ).info
                                                        : colorScheme
                                                              .onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _hasCheckOut
                                                ? HrStatusColors.of(
                                                    context,
                                                  ).infoContainer
                                                : colorScheme
                                                      .surfaceContainerHighest
                                                      .withValues(alpha: 0.4),
                                            borderRadius: BorderRadius.circular(
                                              HrRadius.chip,
                                            ),
                                            border: Border.all(
                                              color: _hasCheckOut
                                                  ? HrStatusColors.of(
                                                      context,
                                                    ).infoContainer
                                                  : colorScheme.outlineVariant
                                                        .withValues(
                                                          alpha: 0.25,
                                                        ),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.access_time_rounded,
                                                size: 14,
                                                color: _hasCheckOut
                                                    ? HrStatusColors.of(
                                                        context,
                                                      ).info
                                                    : colorScheme
                                                          .onSurfaceVariant,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _hasCheckOut
                                                    ? _formatTime(
                                                        _selectedCheckOutTime,
                                                      )
                                                    : l10n.hrDetailNotRecorded,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: _hasCheckOut
                                                          ? HrStatusColors.of(
                                                              context,
                                                            ).info
                                                          : colorScheme
                                                                .onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _hasCheckOut
                                              ? l10n.hrDetailTapToEdit
                                              : l10n.hrDetailEnableFromSwitch,
                                          style: HrFont.labelSmallOf(context)
                                              ?.copyWith(
                                                color: _hasCheckOut
                                                    ? HrStatusColors.of(
                                                        context,
                                                      ).info
                                                    : colorScheme
                                                          .onSurfaceVariant
                                                          .withValues(
                                                            alpha: 0.7,
                                                          ),
                                              ),
                                        ),
                                      ],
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
                ),
                const SizedBox(height: 12),

                // Duration Comparison Preview
                if (isNegativeDuration)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: HrStatusColors.of(context).dangerContainer,
                      borderRadius: BorderRadius.circular(HrRadius.card),
                      border: Border.all(
                        color: HrStatusColors.of(context).dangerContainer,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: HrStatusColors.of(context).danger,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.hrDetailCheckOutBeforeCheckIn,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: HrStatusColors.of(context).danger,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (_hasCheckOut && newDuration != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(
                        alpha: 0.25,
                      ),
                      borderRadius: BorderRadius.circular(HrRadius.card),
                      border: Border.all(
                        color: colorScheme.primary.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.timelapse_rounded,
                          size: 20,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    l10n.hrDetailNewDuration,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                  Text(
                                    l10n.hrDetailDurationHm(
                                      newDuration.inHours,
                                      newDuration.inMinutes.remainder(60),
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: colorScheme.primary,
                                        ),
                                  ),
                                ],
                              ),
                              if (durationDiffText != null)
                                Text(
                                  l10n.hrDetailDiffFromPrevious(
                                    durationDiffText,
                                    widget.session.formattedDurationOf(l10n),
                                  ),
                                  style: HrFont.labelSmallOf(context)?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: durationDiffColor,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),

                // Reason Dropdown (Material 3 Animated Popup Menu)
                Text(
                  l10n.hrDetailReasonLabel,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(HrRadius.card),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                  child: PopupMenuButton<String>(
                    tooltip: l10n.hrDetailSelectReason,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(HrRadius.card),
                    ),
                    elevation: 4,
                    color: colorScheme.surfaceContainerHigh,
                    initialValue: _selectedReason,
                    onSelected: _isSaving
                        ? null
                        : (val) {
                            setState(() {
                              _selectedReason = val;
                              _localValidationError = null;
                            });
                          },
                    itemBuilder: (ctx) => _adjustmentReasons.map((r) {
                      final isSelected = r == _selectedReason;
                      return PopupMenuItem<String>(
                        value: r,
                        child: Row(
                          children: [
                            Icon(
                              _getReasonIcon(r),
                              size: 18,
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _reasonLabel(r),
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: isSelected
                                          ? colorScheme.primary
                                          : colorScheme.onSurface,
                                    ),
                              ),
                            ),
                            if (isSelected) ...[
                              const SizedBox(width: 6),
                              Icon(
                                Icons.check_rounded,
                                size: 18,
                                color: colorScheme.primary,
                              ),
                            ],
                          ],
                        ),
                      );
                    }).toList(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Icon(
                            _getReasonIcon(_selectedReason),
                            size: 18,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _reasonLabel(_selectedReason),
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: colorScheme.onSurface,
                                  ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 20,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Additional Notes (Optional)
                Text(
                  l10n.hrDetailNotesLabel,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _notesController,
                  enabled: !_isSaving,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: l10n.hrDetailNotesHint,
                    hintStyle: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(
                          color: colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.6,
                          ),
                        ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(HrRadius.card),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),

                if (_localValidationError != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(HrRadius.chip),
                      border: Border.all(
                        color: colorScheme.error.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _localValidationError!,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: colorScheme.error,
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
          ),
        ),

        // 4. Pinned Bottom Action Button Group (Connected Dual Buttons)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Container(
            height: 48,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(HrRadius.pill),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                width: 1.2,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Row(
              children: [
                // Cancel Button (إلغاء)
                Expanded(
                  flex: 2,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _isSaving ? null : () => Navigator.pop(context),
                      child: Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              l10n.cancel,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Vertical Divider
                Container(
                  width: 1.2,
                  height: 28,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                ),

                // Save Button (حفظ التعديل)
                Expanded(
                  flex: 3,
                  child: Material(
                    color: canSave
                        ? colorScheme.primary
                        : colorScheme.onSurface.withValues(alpha: 0.12),
                    child: InkWell(
                      onTap: canSave ? _handleSave : null,
                      child: Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_isSaving)
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary,
                                ),
                              )
                            else
                              Icon(
                                Icons.check_rounded,
                                size: 18,
                                color: canSave
                                    ? colorScheme.onPrimary
                                    : colorScheme.onSurface.withValues(
                                        alpha: 0.38,
                                      ),
                              ),
                            const SizedBox(width: 6),
                            Text(
                              _isSaving
                                  ? l10n.hrDetailSaving
                                  : l10n.hrDetailSaveEdit,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: canSave
                                        ? colorScheme.onPrimary
                                        : colorScheme.onSurface.withValues(
                                            alpha: 0.38,
                                          ),
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    if (widget.isBottomSheet) {
      final double sheetHeight = mediaQuery.size.height * 0.82;
      return SizedBox(
        height: sheetHeight,
        child: Padding(
          padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
          child: content,
        ),
      );
    }

    return content;
  }
}

// ============================================================================
// Modern Material 3 Attendance Session Details Bottom Sheet / Dialog
// ============================================================================
class _SessionDetailsSheet extends StatelessWidget {
  final DelegateAttendanceSession session;
  final Delegate delegate;
  final bool isBottomSheet;
  final VoidCallback onEdit;

  const _SessionDetailsSheet({
    required this.session,
    required this.delegate,
    required this.isBottomSheet,
    required this.onEdit,
  });

  Widget _buildDetailRow(
    BuildContext context,
    IconData icon,
    String label,
    String value, {
    Color? valueColor,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: valueColor ?? colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;
    final dateStr = DateFormat(
      lang == 'ar' ? 'EEEE، d MMMM yyyy' : 'EEEE, d MMMM yyyy',
      lang,
    ).format(session.checkInTime);
    final inTimeStr = DateFormat(
      'hh:mm:ss a',
      lang,
    ).format(session.checkInTime);
    final outTimeStr = session.checkOutTime != null
        ? (session.isAutoCheckOut
              ? l10n.hrDetailAutoClosedSuffix(
                  DateFormat('hh:mm:ss a', lang).format(session.checkOutTime!),
                )
              : DateFormat('hh:mm:ss a', lang).format(session.checkOutTime!))
        : l10n.hrDetailNoCheckOutRecorded;

    final mediaQuery = MediaQuery.of(context);

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. TAS-625: on the mobile sheet the drag handle comes from the theme.

        // 2. Header
        Padding(
          padding: EdgeInsets.fromLTRB(16, isBottomSheet ? 0 : 8, 16, 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: colorScheme.primaryContainer,
                child: Icon(
                  Icons.info_outline_rounded,
                  color: colorScheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.hrDetailSessionDetailsTitle,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${delegate.fullName} • $dateStr',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                tooltip: l10n.closeAction,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // 3. Scrollable Body
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (session.isAutoCheckOut) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(HrRadius.card),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.secondaryContainer,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.auto_mode_rounded,
                              size: 18,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSecondaryContainer,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              l10n.hrDetailAutoClosedTitle,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSecondaryContainer,
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          session.autoCheckOutReason ??
                              l10n.hrDetailAutoClosedBody,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSecondaryContainer,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (session.isManuallyAdjusted) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(HrRadius.card),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.edit_note_rounded,
                              size: 18,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              l10n.hrDetailAdjustedTitle,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n.hrDetailAdjustedBy(
                            session.lastAdjustedBy ?? l10n.hrDetailHrManagement,
                          ),
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                        if (session.adjustmentReason != null &&
                            session.adjustmentReason!.isNotEmpty)
                          Text(
                            l10n.hrDetailAdjustReason(
                              session.adjustmentReason!,
                            ),
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                          ),
                        if (session.lastAdjustedAt != null)
                          Text(
                            l10n.hrDetailAdjustDate(
                              DateFormat(
                                'yyyy/MM/dd hh:mm a',
                                lang,
                              ).format(session.lastAdjustedAt!),
                            ),
                            style: HrFont.labelSmallOf(context)?.copyWith(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                _buildDetailRow(
                  context,
                  Icons.store_rounded,
                  l10n.attBranchLabel,
                  BranchDisplayCache.instance.displayName(session.branchName),
                ),
                const Divider(height: 16),
                _buildDetailRow(
                  context,
                  Icons.login_rounded,
                  l10n.hrDetailExactCheckInTime,
                  inTimeStr,
                  valueColor: HrStatusColors.of(context).success,
                ),
                if (session.latitude != null && session.longitude != null)
                  _buildDetailRow(
                    context,
                    Icons.location_on_outlined,
                    l10n.hrDetailCheckInCoords,
                    '${session.latitude!.toStringAsFixed(6)}, ${session.longitude!.toStringAsFixed(6)}',
                  ),
                if (session.deviceInfo != null)
                  _buildDetailRow(
                    context,
                    Icons.smartphone_rounded,
                    l10n.hrDetailCheckInDevice,
                    session.deviceInfo!,
                  ),
                const Divider(height: 16),
                _buildDetailRow(
                  context,
                  Icons.logout_rounded,
                  l10n.hrDetailExactCheckOutTime,
                  outTimeStr,
                  valueColor: session.checkOutTime != null
                      ? HrStatusColors.of(context).info
                      : colorScheme.error,
                ),
                if (session.checkOutLatitude != null &&
                    session.checkOutLongitude != null)
                  _buildDetailRow(
                    context,
                    Icons.location_on_outlined,
                    l10n.hrDetailCheckOutCoords,
                    '${session.checkOutLatitude!.toStringAsFixed(6)}, ${session.checkOutLongitude!.toStringAsFixed(6)}',
                  ),
                if (session.checkOutDeviceInfo != null)
                  _buildDetailRow(
                    context,
                    Icons.smartphone_rounded,
                    l10n.hrDetailCheckOutDevice,
                    session.checkOutDeviceInfo!,
                  ),
                const Divider(height: 16),
                _buildDetailRow(
                  context,
                  Icons.timer_outlined,
                  l10n.hrDetailTotalWorkDuration,
                  session.formattedDurationOf(l10n),
                  valueColor: colorScheme.primary,
                ),
                if (session.distanceMeters != null)
                  _buildDetailRow(
                    context,
                    Icons.radar_rounded,
                    l10n.hrDetailDistanceFromBranch,
                    l10n.hrDetailDistanceMetersValue(
                      session.distanceMeters!.round(),
                      session.isInsideGeofence == true
                          ? l10n.hrDetailInsideGeofence
                          : l10n.hrDetailOutsideGeofence,
                    ),
                    valueColor: session.isInsideGeofence == true
                        ? HrStatusColors.of(context).success
                        : HrStatusColors.of(context).danger,
                  ),
              ],
            ),
          ),
        ),

        // 4. Pinned Bottom Action Button Group (Connected Dual Buttons)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Container(
            height: 48,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(HrRadius.pill),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                width: 1.2,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Row(
              children: [
                // Close Button (إغلاق)
                Expanded(
                  flex: 2,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => Navigator.pop(context),
                      child: Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              l10n.closeAction,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Vertical Divider
                Container(
                  width: 1.2,
                  height: 28,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                ),

                // Edit Time Button (تعديل التوقيت)
                Expanded(
                  flex: 3,
                  child: Material(
                    color: colorScheme.primary,
                    child: InkWell(
                      onTap: () {
                        Navigator.pop(context);
                        onEdit();
                      },
                      child: Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.edit_calendar_rounded,
                              size: 18,
                              color: colorScheme.onPrimary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              l10n.hrDetailEditTime,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.onPrimary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    if (isBottomSheet) {
      final double sheetHeight = mediaQuery.size.height * 0.78;
      return SizedBox(height: sheetHeight, child: content);
    }

    return content;
  }
}

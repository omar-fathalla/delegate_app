import 'package:delegate_app/core/widgets/branch_name_label.dart'
    show kUnspecifiedBranchPlaceholder;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:geolocator/geolocator.dart';

/// Display helpers for the anti-fraud audit screen (TAS-79).
///
/// They only *read* the log item and never write back: the screen used to
/// "repair" `branchName` / `branchUID` / `companyName` on the
/// security_audit_logs doc as soon as a row was rendered, so opening the
/// screen rewrote audit evidence. Any data repair must be an explicit admin
/// action or a server script, not a side effect of viewing.

/// Internal "unknown branch" sentinel (TAS-775): stored in old logs and
/// returned by [resolveAuditBranchName]. Code compares against it, so it
/// stays Arabic; only [auditBranchLabel] translates it for display.
const String kUnknownAuditBranch = kUnspecifiedBranchPlaceholder;

/// Arabic `actionType` / `branchName` values the app writes to
/// `security_audit_logs` (TAS-775), mapped to their display label. The
/// stored data is never changed; a value outside this map is shown as
/// stored. Arabic labels equal the stored text, letter for letter.
String? _knownAuditValueLabel(String value, AppLocalizations l10n) {
  switch (value) {
    // security_audit_service.dart, home_screen.dart
    case 'تسجيل حضور/انصراف':
      return l10n.afActionCheckInOut;
    // old fallback of this screen
    case 'تسجيل الحضور/الانصراف':
      return l10n.afActionCheckInOutAlt;
    // attendance_screen.dart
    case 'تسجيل حضور':
      return l10n.afActionCheckIn;
    case 'تسجيل انصراف':
      return l10n.afActionCheckOut;
    case 'فحص النطاق الجغرافي':
      return l10n.afActionGeofenceCheck;
    case 'تحديد الفرع تلقائياً':
      return l10n.afActionAutoBranch;
    // device_binding_service.dart
    case 'محاولة تسجيل دخول من جهاز غير مصرح به':
      return l10n.afActionUnauthorizedDeviceLogin;
    case 'محاولة تبديل جهاز':
      return l10n.afBranchDeviceSwitchAttempt;
    // session_management_service.dart
    case 'إنهاء جلسة مندوب (فردي)':
      return l10n.afActionEndDelegateSession;
    case 'إنهاء جلسات شركة كاملة (جماعي)':
      return l10n.afActionEndCompanySessions;
    case 'خروج طارئ عام لجميع المناديب (Global Reset)':
      return l10n.afActionGlobalReset;
  }
  return null;
}

/// Display label of a stored audit `actionType`: the translation of a known
/// value, or the value itself.
String auditActionLabel(String value, AppLocalizations l10n) =>
    _knownAuditValueLabel(value.trim(), l10n) ?? value;

/// Display label of a resolved branch name: [kUnknownAuditBranch] and the
/// known stored placeholders are translated, a real branch name is shown
/// as is.
String auditBranchLabel(String value, AppLocalizations l10n) {
  final v = value.trim();
  if (v == kUnknownAuditBranch) return l10n.afUnspecified;
  return _knownAuditValueLabel(v, l10n) ?? value;
}

/// The branch to show for an audit log [item]:
/// 1. its stored `branchName` (unless it is the "unknown" placeholder),
/// 2. the name of the branch whose id is `branchUID`,
/// 3. the closest branch to the item's `latitude` / `longitude`,
/// 4. [kUnknownAuditBranch].
///
/// [branches] entries carry `id`, `name`, `latitude`, `longitude`.
/// [distance] is injectable for tests (defaults to Geolocator).
String resolveAuditBranchName(
  Map<String, dynamic> item,
  List<Map<String, dynamic>> branches, {
  double Function(double lat1, double lng1, double lat2, double lng2)? distance,
}) {
  final directBranch = (item['branchName'] as String?)?.trim() ?? '';
  if (directBranch.isNotEmpty && directBranch != kUnknownAuditBranch) {
    return directBranch;
  }

  final branchUid = (item['branchUID'] as String?)?.trim() ?? '';
  if (branchUid.isNotEmpty) {
    for (final b in branches) {
      if (b['id'] == branchUid) {
        final name = (b['name'] as String?)?.trim() ?? '';
        if (name.isNotEmpty) return name;
      }
    }
  }

  final lat = (item['latitude'] as num?)?.toDouble();
  final lng = (item['longitude'] as num?)?.toDouble();
  if (lat != null && lng != null) {
    final measure = distance ?? Geolocator.distanceBetween;
    var best = double.infinity;
    var bestName = '';
    for (final b in branches) {
      final bLat = (b['latitude'] as num?)?.toDouble();
      final bLng = (b['longitude'] as num?)?.toDouble();
      final name = (b['name'] as String?)?.trim() ?? '';
      if (bLat == null || bLng == null || name.isEmpty) continue;
      final d = measure(lat, lng, bLat, bLng);
      if (d < best) {
        best = d;
        bestName = name;
      }
    }
    if (bestName.isNotEmpty) return bestName;
  }

  return kUnknownAuditBranch;
}

/// The official company name for [item] from [companiesById] (doc id →
/// name), falling back to the name stored on the item.
String resolveAuditCompanyName(
  Map<String, dynamic> item,
  Map<String, String> companiesById,
) {
  final compUid = (item['companyUID'] as String?)?.trim() ?? '';
  final official = companiesById[compUid];
  if (compUid.isNotEmpty && official != null && official.isNotEmpty) {
    return official;
  }
  return (item['companyName'] as String?)?.trim() ?? '';
}

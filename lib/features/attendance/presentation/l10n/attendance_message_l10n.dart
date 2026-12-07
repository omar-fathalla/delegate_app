import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';

/// TAS-729: check-in / check-out messages come from the data layer and from
/// the `delegateCheckIn` / `delegateCheckOut` callables as Arabic text
/// (`attendance_action_messages.dart`, `functions/src/attendance_callables_logic.ts`
/// MESSAGES). The screen passes them through here before showing them, so a
/// delegate who uses the app in English reads English.
///
/// Arabic stays byte-identical (the Arabic ARB values are the same text).
/// A message this file does not know is returned unchanged.
String localizeAttendanceMessage(String message, AppLocalizations l10n) {
  final m = message.trim();
  if (m.isEmpty) return message;
  final ar = lookupAppLocalizations(const Locale('ar'));

  final exact = <String, String>{
    ar.attMsgCheckInOffline: l10n.attMsgCheckInOffline,
    ar.attMsgCheckOutOffline: l10n.attMsgCheckOutOffline,
    ar.attMsgCheckInUnknown: l10n.attMsgCheckInUnknown,
    ar.attMsgCheckOutUnknown: l10n.attMsgCheckOutUnknown,
    ar.attMsgAlreadyCheckedOut: l10n.attMsgAlreadyCheckedOut,
    ar.attMsgOfflineBranchUnknown: l10n.attMsgOfflineBranchUnknown,
    ar.attMsgOfflineOpenSession: l10n.attMsgOfflineOpenSession,
    ar.attMsgOfflineSyncRetry: l10n.attMsgOfflineSyncRetry,
    ar.attSrvNotDelegate: l10n.attSrvNotDelegate,
    ar.attSrvBadRequest: l10n.attSrvBadRequest,
    ar.attSrvNoBranch: l10n.attSrvNoBranch,
    ar.attSrvBranchNotFound: l10n.attSrvBranchNotFound,
    ar.attSrvBranchWithoutLocation: l10n.attSrvBranchWithoutLocation,
    ar.attSrvBranchOtherChain: l10n.attSrvBranchOtherChain,
    ar.attSrvNotMember: l10n.attSrvNotMember,
    ar.attSrvNoPosition: l10n.attSrvNoPosition,
    ar.attSrvOutsideBranch: l10n.attSrvOutsideBranch,
    ar.attSrvOpenSessionSameBranch: l10n.attSrvOpenSessionSameBranch,
    ar.attSrvOpenSessionOtherBranch: l10n.attSrvOpenSessionOtherBranch,
    ar.attSrvSameBranchToday: l10n.attSrvSameBranchToday,
    ar.attSrvRecordNotFound: l10n.attSrvRecordNotFound,
    ar.attSrvNotOwner: l10n.attSrvNotOwner,
    ar.attSrvAlreadyCheckedOut: l10n.attSrvAlreadyCheckedOut,
    ar.attSrvQrInvalid: l10n.attSrvQrInvalid,
    ar.attSrvQrOld: l10n.attSrvQrOld,
    ar.attSrvQrMissing: l10n.attSrvQrMissing,
    ar.attSrvGenericFailure: l10n.attSrvGenericFailure,
    ar.attCliAlreadyCheckedInHere: l10n.attCliAlreadyCheckedInHere,
    ar.attCliBranchNotFound: l10n.attCliBranchNotFound,
    ar.attCliSameBranchSameDay: l10n.attCliSameBranchSameDay,
    ar.attCliCheckInFailed: l10n.attCliCheckInFailed,
    ar.attCliCheckOutFailed: l10n.attCliCheckOutFailed,
    ar.attCliCheckInUnexpected: l10n.attCliCheckInUnexpected,
    ar.attCliCheckOutUnexpected: l10n.attCliCheckOutUnexpected,
    ar.attCliRecordNotFound: l10n.attCliRecordNotFound,
    ar.attCliTimeout: l10n.attCliTimeout,
    ar.attCliNoInternet: l10n.attCliNoInternet,
    ar.attCliLoadHistoryFailed: l10n.attCliLoadHistoryFailed,
  };
  final hit = exact[m];
  if (hit != null) return hit;

  RegExpMatch? match;

  match = RegExp(
    r'^إنت برّه نطاق الفرع \((\d+) متر\)\. المسموح (\d+) متر\.$',
  ).firstMatch(m);
  if (match != null) {
    return l10n.attSrvOutsideBranchDistance(match[1]!, match[2]!);
  }

  match = RegExp(
    r'^أنت خارج نطاق الفرع \((\d+) متر\)\. النطاق المسموح: (\d+) متر لـ(.+)\.$',
  ).firstMatch(m);
  if (match != null) {
    final action = match[3] == ar.attCliActionCheckOut
        ? l10n.attCliActionCheckOut
        : l10n.attCliActionCheckIn;
    return l10n.attCliOutsideZone(match[1]!, match[2]!, action);
  }

  match = RegExp(
    r'^لديك تسجيل حضور نشط في فرع (.+)\. يرجى تسجيل الانصراف أولاً\.$',
  ).firstMatch(m);
  if (match != null) {
    final branch = match[1] == ar.attCliOtherBranch
        ? l10n.attCliOtherBranch
        : match[1]!;
    return l10n.attCliActiveSessionAt(branch);
  }

  match = RegExp(
    r'^بيانات إحداثيات الفرع \((.+)\) غير مكتملة في النظام\. يرجى إبلاغ الإدارة\.$',
  ).firstMatch(m);
  if (match != null) return l10n.attCliBranchCoordsMissing(match[1]!);

  match = RegExp(
    r'^الحضور اتحفظ على الموبايل: مفيش نت دلوقتي، فحفظنا حضورك الساعة (.+)، وهيتبعت',
  ).firstMatch(m);
  if (match != null) return l10n.attMsgOfflineCheckInSaved(match[1]!);

  match = RegExp(
    r'^الانصراف اتحفظ على الموبايل: مفيش نت دلوقتي، فحفظنا انصرافك الساعة (.+)، وهيتبعت',
  ).firstMatch(m);
  if (match != null) return l10n.attMsgOfflineCheckOutSaved(match[1]!);

  match = RegExp(
    r'^حضور اتحفظ من غير نت ماتسجلش: (.+)$',
    dotAll: true,
  ).firstMatch(m);
  if (match != null) {
    return l10n.attMsgOfflineRecordRejected(
      localizeAttendanceMessage(match[1]!, l10n),
    );
  }

  return message;
}

/// [localizeAttendanceMessage] with the [context]'s localizations.
String attendanceMessageOf(BuildContext context, String message) {
  final l10n = AppLocalizations.of(context);
  return l10n == null ? message : localizeAttendanceMessage(message, l10n);
}

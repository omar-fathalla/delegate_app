import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:flutter/foundation.dart';

/// Asks the [ensureStorageUploadIntent] callable to bind
/// `storage_upload_intents/{folderId}` to the folder's owning company
/// before a staff upload to `delegate_documents/{folderId}`.
///
/// The callable verifies an existing request or delegate, or reserves a
/// new folder for the caller's company. Clients no longer read-or-create
/// the intent (a get of a missing doc was permission-denied, and a client
/// create could claim another company's folder).
Future<String?> ensureStorageUploadIntent({
  required String folderId,
  required String companyUID,
  String? purpose,
  String? organizationId,
  String? taskId,
  FirebaseFunctions? functions,
}) async {
  final reason = await ensureStorageUploadIntentReason(
    folderId: folderId,
    companyUID: companyUID,
    purpose: purpose,
    organizationId: organizationId,
    taskId: taskId,
    functions: functions,
  );
  return reason == null ? null : storageUploadIntentArabicText(reason);
}

/// Intent failure reasons from [ensureStorageUploadIntentReason] (TAS-882).
/// The screen turns them into the app language; [ensureStorageUploadIntent]
/// keeps the Arabic text for its other callers.
const kIntentFolderRequired = 'intent_folder_required';
const kIntentCompanyRequired = 'intent_company_required';
const kIntentOtherCompany = 'intent_other_company';
const kIntentSignIn = 'intent_sign_in';
const kIntentTaskNotAllowed = 'intent_task_not_allowed';
const kIntentNoPermission = 'intent_no_permission';
const kIntentFailed = 'intent_failed';

/// TAS-903: the callable could not be reached (no internet, timeout,
/// `unavailable`, `deadline-exceeded`). An ordinary condition, so it never
/// gets a problem number.
const kIntentNetwork = 'intent_network';

/// TAS-903: the outcome of [ensureStorageUploadIntentResult]. [reason] is
/// null when the intent is ready, else one of the `kIntent*` codes.
/// [problemCode] is set only for an unknown failure ([kIntentFailed]) that
/// went to Crashlytics, so the screen can show the number.
@immutable
class StorageIntentResult {
  const StorageIntentResult.ok() : reason = null, problemCode = null;
  const StorageIntentResult.failed(String this.reason, {this.problemCode});

  final String? reason;
  final String? problemCode;

  bool get isOk => reason == null;
}

/// TAS-903: thrown by uploads that cannot return a result (task images), so
/// the screen can still tell the reason apart.
class StorageIntentException implements Exception {
  const StorageIntentException(this.reason, {this.problemCode});

  final String reason;
  final String? problemCode;

  @override
  String toString() => 'StorageIntentException($reason)';
}

/// Same call as [ensureStorageUploadIntent], but a failure is a reason code
/// (one of the `kIntent*` constants), not text, so the caller can show it in
/// the app language (TAS-882). Null when the intent is ready. [where] names
/// the caller in logs. Unknown failures are not reported from here (no
/// number to show): see [ensureStorageUploadIntentResult] (TAS-903).
Future<String?> ensureStorageUploadIntentReason({
  required String folderId,
  required String companyUID,
  String? purpose,
  String? organizationId,
  String? taskId,
  FirebaseFunctions? functions,
  String? where,
}) async => (await ensureStorageUploadIntentResult(
  folderId: folderId,
  companyUID: companyUID,
  purpose: purpose,
  organizationId: organizationId,
  taskId: taskId,
  functions: functions,
  where: where,
  // A reason alone cannot carry a problem number, so nothing is reported
  // here (a number nobody sees cannot be traced). Callers that can show it
  // use [ensureStorageUploadIntentResult].
  report: _noReport,
)).reason;

String _noReport(Object error, StackTrace stack, String where) => '';

/// TAS-903: the full outcome. Network failures become [kIntentNetwork] with
/// no problem number; only an unknown failure ([kIntentFailed]) is sent to
/// Crashlytics under `storageIntent:<where>` and carries its number.
Future<StorageIntentResult> ensureStorageUploadIntentResult({
  required String folderId,
  required String companyUID,
  String? purpose,
  String? organizationId,
  String? taskId,
  FirebaseFunctions? functions,
  String? where,
  @visibleForTesting
  String Function(Object error, StackTrace stack, String where)? report,
}) async {
  final id = folderId.trim();
  final company = companyUID.trim();
  if (id.isEmpty) {
    return const StorageIntentResult.failed(kIntentFolderRequired);
  }
  if (company.isEmpty) {
    return const StorageIntentResult.failed(kIntentCompanyRequired);
  }
  StorageIntentResult unknown(Object e, StackTrace st) {
    final kind = (where ?? '').trim().isNotEmpty
        ? where!.trim()
        : ((purpose ?? '').trim().isNotEmpty ? purpose!.trim() : 'unknown');
    final code = (report ?? reportProblemCode)(e, st, 'storageIntent:$kind');
    return StorageIntentResult.failed(
      kIntentFailed,
      problemCode: code.isEmpty ? null : code,
    );
  }

  try {
    final callable =
        (functions ?? FirebaseFunctions.instanceFor(region: 'us-central1'))
            .httpsCallable('ensureStorageUploadIntent');
    final payload = <String, dynamic>{'folderId': id, 'companyUID': company};
    final kind = purpose?.trim() ?? '';
    if (kind.isNotEmpty) payload['purpose'] = kind;
    final org = organizationId?.trim() ?? '';
    if (org.isNotEmpty) payload['organizationId'] = org;
    final task = taskId?.trim() ?? '';
    if (task.isNotEmpty) payload['taskId'] = task;
    await callable.call(payload);
    return const StorageIntentResult.ok();
  } on FirebaseFunctionsException catch (e, st) {
    final reason = _intentErrorReason(e);
    if (reason == kIntentFailed) return unknown(e, st);
    return StorageIntentResult.failed(reason);
  } catch (e, st) {
    if (_isNetworkError(e)) {
      return const StorageIntentResult.failed(kIntentNetwork);
    }
    return unknown(e, st);
  }
}

/// No internet or a timeout, without importing `dart:io` (web build):
/// `SocketException` (and its private subclasses) and http's
/// `ClientException` are matched on their text.
bool _isNetworkError(Object e) {
  if (e is TimeoutException) return true;
  final text = e.toString();
  return text.contains('SocketException') || text.contains('ClientException');
}

final _offlineText = RegExp(
  r'network|offline|internet|connection (?:refused|reset|closed|abort)|'
  r'timed out|unable to resolve host|failed host lookup|no address associated',
  caseSensitive: false,
);

bool _looksOffline(String text) => _offlineText.hasMatch(text);

String _intentErrorReason(FirebaseFunctionsException e) {
  final reason =
      (e.details is Map ? (e.details as Map)['reason'] : null)?.toString() ??
      e.message ??
      e.code;
  switch (reason) {
    case 'folder_other_company':
    case 'company_mismatch':
      return kIntentOtherCompany;
    case 'sign_in_required':
    case 'unauthenticated':
      return kIntentSignIn;
    case 'not_assigned':
    case 'task_cancelled':
    case 'org_mismatch':
    case 'task_required':
    case 'task_not_found':
      return kIntentTaskNotAllowed;
    case 'caller_not_staff':
    case 'caller_no_company':
      return kIntentNoPermission;
    case 'company_required':
      return kIntentCompanyRequired;
    case 'folder_id_required':
      return kIntentFolderRequired;
    default:
      // An expired session is «sign in», not «no permission» (TAS-903).
      if (e.code == 'unauthenticated') return kIntentSignIn;
      if (e.code == 'permission-denied') return kIntentNoPermission;
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
        return kIntentNetwork;
      }
      // Offline on iOS / Android can arrive as `internal` with the platform's
      // network message.
      if (e.code == 'internal' && _looksOffline('${e.message} ${e.details}')) {
        return kIntentNetwork;
      }
      return kIntentFailed;
  }
}

/// The Arabic text [ensureStorageUploadIntent] has always returned for an
/// intent [reason] (its callers show it as is).
String storageUploadIntentArabicText(String reason) {
  switch (reason) {
    case kIntentFolderRequired:
      return 'تعذر تحديد مجلد المستندات.';
    case kIntentCompanyRequired:
      return 'اختر الشركة أولاً ثم أعد المحاولة.';
    case kIntentOtherCompany:
      return 'لا يمكن رفع المستندات لمجلد يخص شركة أخرى.';
    case kIntentSignIn:
      return 'يجب تسجيل الدخول أولاً.';
    case kIntentTaskNotAllowed:
      return 'لا يمكن إرفاق إثبات لهذه المهمة.';
    case kIntentNoPermission:
      return 'ليس لديك صلاحية رفع مستندات لهذا المجلد.';
    case kIntentNetwork:
      return 'تعذر الاتصال. اتأكد من النت وجرّب تاني.';
    default:
      return 'تعذر تجهيز مجلد المستندات. أعد المحاولة.';
  }
}

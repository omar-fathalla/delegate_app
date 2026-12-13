import 'package:cloud_functions/cloud_functions.dart';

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

/// Same call as [ensureStorageUploadIntent], but a failure is a reason code
/// (one of the `kIntent*` constants), not text, so the caller can show it in
/// the app language (TAS-882). Null when the intent is ready.
Future<String?> ensureStorageUploadIntentReason({
  required String folderId,
  required String companyUID,
  String? purpose,
  String? organizationId,
  String? taskId,
  FirebaseFunctions? functions,
}) async {
  final id = folderId.trim();
  final company = companyUID.trim();
  if (id.isEmpty) return kIntentFolderRequired;
  if (company.isEmpty) return kIntentCompanyRequired;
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
    return null;
  } on FirebaseFunctionsException catch (e) {
    return _intentErrorReason(e);
  } catch (_) {
    return kIntentFailed;
  }
}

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
      if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
        return kIntentNoPermission;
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
    default:
      return 'تعذر تجهيز مجلد المستندات. أعد المحاولة.';
  }
}

import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:delegate_app/core/utils/receipt_code.dart';
import 'package:delegate_app/features/admin/data/company_chain_registration.dart';
import 'package:delegate_app/features/admin/domain/services/delegate_duplicate.dart';

/// TAS-917: why `submitSubscriptionRequest` refused a request. The screen
/// turns the code into app-language text (`subscriptionSubmitFailureText`);
/// the Arabic [SubscriptionSubmitFailure.message] stays as before.
///
/// | reason | when |
/// |---|---|
/// | [kSubmitDuplicateSameCompany] | the ID or phone is already a delegate here |
/// | [kSubmitDuplicateOtherCompany] | registered in another company ({company}) |
/// | [kSubmitDuplicatePhoneSameCompany] | the mobile is another delegate's here (TAS-1143) |
/// | [kSubmitDuplicatePhoneOtherCompany] | the mobile is used in another company ({company}) |
/// | [kSubmitOrgAdminNoCompany] | a chain admin tried to register directly |
/// | [kSubmitNationalIdFormat] | the server refused the national ID format |
/// | [kSubmitNoCompany] | no company (empty companyUID) |
/// | [kSubmitRateLimited] | too many duplicate checks |
/// | [kSubmitDuplicateCheckFailed] | the duplicate check failed otherwise |
/// | [kSubmitReceiptCodeLength] | the branch receipt code is not 5 digits |
/// | [kSubmitReceiptImageMissing] | no branch receipt photo |
/// | [kSubmitInstaPayImageMissing] | no InstaPay receipt photo |
/// | [kSubmitReceiptCheckFailed] | the receipt code check failed |
/// | [kSubmitReceiptCodeUsed] | the receipt code is taken (also a race at save) |
/// | [kSubmitChainUnavailable] | a requested chain is missing or hidden |
/// | [kSubmitSaveDenied] | the save was refused (`permission-denied`), {code} |
/// | [kSubmitSaveNetwork] | the save could not reach the server, {code} |
/// | [kSubmitSaveFailed] | the save failed otherwise, {code} |
/// | [kSubmitNetwork] | an unexpected network error, no problem number |
/// | [kSubmitUnknown] | anything else: a problem number, never `$e` |
const kSubmitDuplicateSameCompany = 'duplicate_same_company';
const kSubmitDuplicateOtherCompany = 'duplicate_other_company';
const kSubmitDuplicatePhoneSameCompany = 'duplicate_phone_same_company';
const kSubmitDuplicatePhoneOtherCompany = 'duplicate_phone_other_company';
const kSubmitOrgAdminNoCompany = 'org_admin_no_company';
const kSubmitNationalIdFormat = 'national_id_format';
const kSubmitNoCompany = 'no_company';
const kSubmitRateLimited = 'rate_limited';
const kSubmitDuplicateCheckFailed = 'duplicate_check_failed';
const kSubmitReceiptCodeLength = 'receipt_code_length';
const kSubmitReceiptImageMissing = 'receipt_image_missing';
const kSubmitInstaPayImageMissing = 'instapay_image_missing';
const kSubmitReceiptCheckFailed = 'receipt_check_failed';
const kSubmitReceiptCodeUsed = 'receipt_code_used';
const kSubmitChainUnavailable = 'chain_unavailable';
const kSubmitSaveDenied = 'save_denied';
const kSubmitSaveNetwork = 'save_network';
const kSubmitSaveFailed = 'save_failed';
const kSubmitNetwork = 'network';
const kSubmitUnknown = 'unknown';

/// The Arabic texts as the repository returned them before TAS-917.
const kSubmitNoCompanyMessage = 'اختر الشركة أولاً ثم أعد المحاولة.';
const kSubmitReceiptCodeLengthMessage =
    'كود الإيصال الخماسي مطلوب ويجب أن يتكون من 5 أرقام بالضبط.';
const kSubmitReceiptImageMissingMessage =
    'يرجى إرفاق صورة الإيصال الإلكتروني الصادر من تسويق الفرع.';
const kSubmitInstaPayImageMissingMessage =
    'يرجى إرفاق صورة إيصال التحويل أو إشعار الدفع من تطبيق انستاباي.';

SubscriptionSubmitFailure submitFailure(String reason, String message) =>
    SubscriptionSubmitFailure(message, reason: reason);

const receiptCodeUsedFailure = SubscriptionSubmitFailure(
  kReceiptCodeUsedMessage,
  reason: kSubmitReceiptCodeUsed,
);

const receiptCheckFailedFailure = SubscriptionSubmitFailure(
  kReceiptCodeCheckFailedMessage,
  reason: kSubmitReceiptCheckFailed,
);

const chainUnavailableFailure = SubscriptionSubmitFailure(
  kRequestChainUnavailableMessage,
  reason: kSubmitChainUnavailable,
);

/// A duplicate found by `checkDelegateDuplicate`, or null when none.
SubscriptionSubmitFailure? duplicateFailure(DelegateDuplicateResult result) {
  final message = result.message();
  if (message == null) return null;
  final other = result.reason == 'another_company';
  final name = (result.companyName ?? '').trim();
  return SubscriptionSubmitFailure(
    message,
    reason: switch ((other, result.isPhone)) {
      (true, true) => kSubmitDuplicatePhoneOtherCompany,
      (true, false) => kSubmitDuplicateOtherCompany,
      (false, true) => kSubmitDuplicatePhoneSameCompany,
      (false, false) => kSubmitDuplicateSameCompany,
    },
    companyName: other && name.isNotEmpty ? name : null,
  );
}

/// The duplicate check itself failed (the callable's `e.message` carries
/// the server reason, as before).
SubscriptionSubmitFailure duplicateCheckFailure(FirebaseFunctionsException e) {
  final code = e.code;
  final message = (e.message ?? '').toLowerCase();
  if (code == 'failed-precondition' &&
      message.contains('org-admin-no-company')) {
    // Matches the web: org-admins review requests; company staff register
    // delegates. Do not silently allow an org-admin to register.
    return submitFailure(
      kSubmitOrgAdminNoCompany,
      'مسؤول السلسلة لا يسجّل المندوب مباشرة. سجّل المندوب من حساب مشرف أو أدمن الشركة.',
    );
  }
  if (code == 'invalid-argument' && message.contains('nationalid-format')) {
    return submitFailure(
      kSubmitNationalIdFormat,
      'الرقم القومي مش صحيح. راجعه من البطاقة.',
    );
  }
  if (code == 'invalid-argument' && message.contains('companyuid')) {
    return submitFailure(kSubmitNoCompany, kSubmitNoCompanyMessage);
  }
  if (code == 'resource-exhausted') {
    return submitFailure(
      kSubmitRateLimited,
      'تم تجاوز عدد محاولات التحقق. حاول مرة أخرى بعد قليل.',
    );
  }
  return submitFailure(
    kSubmitDuplicateCheckFailed,
    'تعذر التحقق من تسجيل المندوب. حاول مرة أخرى.',
  );
}

/// The request batch (request + receipt code + placeholders) failed as a
/// whole (TAS-509). [message] is `submitRequestBatchErrorMessage(error)`.
SubscriptionSubmitFailure submitBatchFailure(Object error, String message) {
  if (error is FirebaseException) {
    final code = error.code;
    final reason = code == 'permission-denied'
        ? kSubmitSaveDenied
        : (code == 'unavailable' || code == 'deadline-exceeded')
        ? kSubmitSaveNetwork
        : kSubmitSaveFailed;
    return SubscriptionSubmitFailure(
      message,
      reason: reason,
      code: code.isEmpty ? null : code,
    );
  }
  return SubscriptionSubmitFailure(message, reason: kSubmitSaveFailed);
}

const _networkCodes = {
  'unavailable',
  'deadline-exceeded',
  'network-request-failed',
};

/// Anything unexpected: a network error says so; anything else is reported
/// and shown as a problem number, never the raw exception text (TAS-917).
SubscriptionSubmitFailure unexpectedSubmitFailure(Object error, StackTrace st) {
  final network =
      error is SocketException ||
      error is TimeoutException ||
      (error is FirebaseException && _networkCodes.contains(error.code)) ||
      (error is FirebaseFunctionsException &&
          _networkCodes.contains(error.code));
  if (network) {
    return const SubscriptionSubmitFailure(
      'تعذر الاتصال. اتأكد من النت وجرّب تاني.',
      reason: kSubmitNetwork,
    );
  }
  final problem = reportProblemCode(error, st, 'subscription:submit');
  return SubscriptionSubmitFailure(
    'حصلت مشكلة. جرّب تاني، ولو فضلت كلّم الدعم وقولّه الرقم $problem',
    reason: kSubmitUnknown,
    problemCode: problem,
  );
}

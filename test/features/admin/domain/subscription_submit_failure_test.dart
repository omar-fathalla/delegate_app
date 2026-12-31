import 'dart:async';
import 'dart:io';

// TAS-917: every refusal of `submitSubscriptionRequest` carries a reason the
// add-delegate screen shows in the app language. Arabic is the text the
// repository returned before; English has no Arabic letter; an unexpected
// error shows a problem number, never the raw exception.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/utils/receipt_code.dart';
import 'package:delegate_app/features/admin/data/company_chain_registration.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:delegate_app/features/admin/domain/services/delegate_duplicate.dart';
import 'package:delegate_app/features/admin/domain/subscription_submit_failure.dart';
import 'package:delegate_app/features/admin/presentation/utils/storage_intent_failure_text.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));
final _arabic = RegExp(r'[؀-ۿ]');

FirebaseFunctionsException _fx(String code, [String? message]) =>
    FirebaseFunctionsException(code: code, message: message ?? code);

FirebaseException _fe(String code) =>
    FirebaseException(plugin: 'cloud_firestore', code: code);

/// Every failure the repository can return before the request is saved,
/// with the Arabic text it returned before TAS-917.
final Map<String, (SubscriptionSubmitFailure, String)> _cases = {
  'same company': (
    duplicateFailure(const DelegateDuplicateResult(duplicate: true))!,
    'يوجد مندوب بهذا الرقم القومي أو رقم الهاتف مسجل بالفعل في هذه الشركة.',
  ),
  'other company, named': (
    duplicateFailure(
      const DelegateDuplicateResult(
        duplicate: true,
        reason: 'another_company',
        companyName: 'Fake Beta Co',
      ),
    )!,
    'مسجل بالفعل في شركة: Fake Beta Co. يرجى حذفه منها أولاً.',
  ),
  'other company, no name': (
    duplicateFailure(
      const DelegateDuplicateResult(duplicate: true, reason: 'another_company'),
    )!,
    'مسجل بالفعل في شركة أخرى. يرجى حذفه منها أولاً.',
  ),
  // TAS-1143: the server says the mobile is the taken value.
  'phone, same company': (
    duplicateFailure(
      const DelegateDuplicateResult(duplicate: true, field: 'phoneNumber'),
    )!,
    'رقم الموبايل مسجل بالفعل لمندوب آخر في هذه الشركة.',
  ),
  'phone, other company, named': (
    duplicateFailure(
      DelegateDuplicateResult.fromMap(const {
        'duplicate': true,
        'reason': 'another_company',
        'companyName': 'Fake Beta Co',
        'field': 'phoneNumber',
      }),
    )!,
    'رقم الموبايل مسجل بالفعل في شركة: Fake Beta Co.',
  ),
  'phone, other company, no name': (
    duplicateFailure(
      const DelegateDuplicateResult(
        duplicate: true,
        reason: 'another_company',
        field: 'phoneNumber',
      ),
    )!,
    'رقم الموبايل مسجل بالفعل في شركة أخرى.',
  ),
  'org admin': (
    duplicateCheckFailure(_fx('failed-precondition', 'org-admin-no-company')),
    'مسؤول السلسلة لا يسجّل المندوب مباشرة. سجّل المندوب من حساب مشرف أو أدمن الشركة.',
  ),
  'national id format': (
    duplicateCheckFailure(_fx('invalid-argument', 'nationalId-format')),
    'الرقم القومي مش صحيح. راجعه من البطاقة.',
  ),
  'no company (callable)': (
    duplicateCheckFailure(_fx('invalid-argument', 'companyUID required')),
    'اختر الشركة أولاً ثم أعد المحاولة.',
  ),
  'rate limited': (
    duplicateCheckFailure(_fx('resource-exhausted')),
    'تم تجاوز عدد محاولات التحقق. حاول مرة أخرى بعد قليل.',
  ),
  'duplicate check failed': (
    duplicateCheckFailure(_fx('internal')),
    'تعذر التحقق من تسجيل المندوب. حاول مرة أخرى.',
  ),
  'receipt code length': (
    submitFailure(kSubmitReceiptCodeLength, kSubmitReceiptCodeLengthMessage),
    'كود الإيصال الخماسي مطلوب ويجب أن يتكون من 5 أرقام بالضبط.',
  ),
  'receipt image missing': (
    submitFailure(
      kSubmitReceiptImageMissing,
      kSubmitReceiptImageMissingMessage,
    ),
    'يرجى إرفاق صورة الإيصال الإلكتروني الصادر من تسويق الفرع.',
  ),
  'instapay image missing': (
    submitFailure(
      kSubmitInstaPayImageMissing,
      kSubmitInstaPayImageMissingMessage,
    ),
    'يرجى إرفاق صورة إيصال التحويل أو إشعار الدفع من تطبيق انستاباي.',
  ),
  'receipt check failed': (
    receiptCheckFailedFailure,
    kReceiptCodeCheckFailedMessage,
  ),
  'receipt code used': (receiptCodeUsedFailure, kReceiptCodeUsedMessage),
  'no company (repository)': (
    submitFailure(kSubmitNoCompany, kSubmitNoCompanyMessage),
    'اختر الشركة أولاً ثم أعد المحاولة.',
  ),
  'chain unavailable': (
    chainUnavailableFailure,
    kRequestChainUnavailableMessage,
  ),
  'save denied': (
    submitBatchFailure(
      _fe('permission-denied'),
      submitRequestBatchErrorMessage(_fe('permission-denied')),
    ),
    submitRequestBatchErrorMessage(_fe('permission-denied')),
  ),
  'save offline': (
    submitBatchFailure(
      _fe('unavailable'),
      submitRequestBatchErrorMessage(_fe('unavailable')),
    ),
    submitRequestBatchErrorMessage(_fe('unavailable')),
  ),
  'save failed with code': (
    submitBatchFailure(
      _fe('aborted'),
      submitRequestBatchErrorMessage(_fe('aborted')),
    ),
    submitRequestBatchErrorMessage(_fe('aborted')),
  ),
  'save failed, not Firestore': (
    submitBatchFailure(
      Exception('x'),
      submitRequestBatchErrorMessage(Exception('x')),
    ),
    submitRequestBatchErrorMessage(Exception('x')),
  ),
};

void main() {
  for (final entry in _cases.entries) {
    final (failure, oldArabic) = entry.value;
    test('${entry.key}: Arabic unchanged, English clean', () {
      expect(failure.message, oldArabic, reason: 'message kept');
      expect(subscriptionFailureText(_ar, failure), oldArabic);
      final en = subscriptionFailureText(_en, failure);
      expect(en, isNot(matches(_arabic)), reason: en);
      expect(en, isNotEmpty);
    });
  }

  test('placeholders: company name and Firestore code', () {
    expect(
      subscriptionFailureText(_en, _cases['other company, named']!.$1),
      contains('Fake Beta Co'),
    );
    expect(
      subscriptionFailureText(_en, _cases['save denied']!.$1),
      contains('(permission-denied)'),
    );
    expect(
      subscriptionFailureText(_en, _cases['save failed with code']!.$1),
      contains('(aborted)'),
    );
  });

  test('not a duplicate: no failure', () {
    expect(
      duplicateFailure(const DelegateDuplicateResult(duplicate: false)),
      isNull,
    );
  });

  test('unexpected error: a problem number, never the raw text', () {
    final f = unexpectedSubmitFailure(
      Exception('boom at /data/user/0/secret/path'),
      StackTrace.current,
    );
    expect(f.reason, kSubmitUnknown);
    expect(f.problemCode, isNotEmpty);
    for (final text in [
      f.message,
      subscriptionFailureText(_en, f),
      subscriptionFailureText(_ar, f),
    ]) {
      expect(text, contains(f.problemCode!));
      expect(text, isNot(contains('boom')));
      expect(text, isNot(contains('/data')));
    }
    expect(subscriptionFailureText(_en, f), isNot(matches(_arabic)));
  });

  test('unexpected network error: says so, no problem number', () {
    final f = unexpectedSubmitFailure(_fe('unavailable'), StackTrace.current);
    expect(f.reason, kSubmitNetwork);
    expect(f.problemCode, isNull);
    expect(subscriptionFailureText(_en, f), _en.uploadIntentErrNetwork);
    expect(subscriptionFailureText(_ar, f), _ar.uploadIntentErrNetwork);
  });

  test('a socket or timeout error counts as network', () {
    for (final e in [
      const SocketException('offline'),
      TimeoutException('slow'),
    ]) {
      expect(
        unexpectedSubmitFailure(e, StackTrace.current).reason,
        kSubmitNetwork,
      );
    }
  });

  test('a save error with an empty code: same text in both forms', () {
    final f = submitBatchFailure(
      _fe(''),
      submitRequestBatchErrorMessage(_fe('')),
    );
    expect(f.code, isNull);
    expect(subscriptionFailureText(_en, f), _en.subFailSaveFailed);
  });

  test('an unknown reason falls back to its own message', () {
    const f = SubscriptionSubmitFailure('رسالة', reason: 'future_reason');
    expect(subscriptionFailureText(_en, f), 'رسالة');
  });

  test('every failure is still a ServerFailure for old callers', () {
    final Either<Failure, String> r = Left(receiptCodeUsedFailure);
    expect(r.fold((f) => f is ServerFailure, (_) => false), isTrue);
  });
}

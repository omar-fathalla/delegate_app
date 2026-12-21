// TAS-838: approve / reject failures of a subscription request carry a
// reason code; the screen shows them in the app language and never shows
// the raw exception. Fake data only.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/utils/receipt_code.dart';
import 'package:delegate_app/features/admin/data/company_chain_registration.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/admin/presentation/utils/subscription_decision_failure_text.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockStorage extends Mock implements FirebaseStorage {}

class _MockFunctions extends Mock implements FirebaseFunctions {}

class _MockCallable extends Mock implements HttpsCallable {}

final _en = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));
final _arabic = RegExp('[؀-ۿ]');

DelegateSubscriptionRequest _req(Map<String, dynamic> over) =>
    DelegateSubscriptionRequest.fromMap({
      'status': 'pending',
      'requestType': 'new_delegate',
      'fullName': 'Fake Delegate',
      'supervisorUid': 'seed-fake-tas838-sup',
      'companyUID': 'seed-fake-tas838-co',
      'organizationUID': 'seed-fake-tas838-org',
      'paymentMethod': 'paymob',
      'paymentStatus': 'paid',
      'createdAt': DateTime(2026, 12, 10).toIso8601String(),
      ...over,
    }, 'seed-fake-tas838-r1');

void main() {
  group('subscriptionDecisionFailureText', () {
    const reasons = <String, String Function(AppLocalizations)>{
      SubscriptionDecisionReason.renewalAutoApproved: _renewal,
      SubscriptionDecisionReason.paymentNotSettled: _unpaid,
      SubscriptionDecisionReason.chainUnavailable: _chain,
      SubscriptionDecisionReason.addOrgNeedsSubscription: _addOrg,
      SubscriptionDecisionReason.registerCompanyDenied: _register,
      SubscriptionDecisionReason.approvalDenied: _denied,
      SubscriptionDecisionReason.addOrgStaleId: _stale,
      SubscriptionDecisionReason.followUpRetryFailed: _followUpRetry,
      SubscriptionDecisionReason.approveFailed: _approve,
      SubscriptionDecisionReason.rejectFailed: _reject,
      SubscriptionDecisionReason.companyDeductionFailed: _deduction,
      SubscriptionDecisionReason.deleteFailed: _delete,
      SubscriptionDecisionReason.deleteRejectFailed: _deleteReject,
      SubscriptionDecisionReason.receiptCodeTaken: _receiptTaken,
      SubscriptionDecisionReason.receiptCheckFailed: _receiptCheck,
    };

    test('every reason code has its own text in both languages', () {
      for (final MapEntry(key: reason, value: key) in reasons.entries) {
        final f = SubscriptionDecisionFailure('نص عربي', reason);
        final en = subscriptionDecisionFailureText(_en, f, fallback: 'X');
        final ar = subscriptionDecisionFailureText(_ar, f, fallback: 'X');
        expect(en, key(_en), reason: reason);
        expect(en, isNot(matches(_arabic)), reason: reason);
        expect(ar, key(_ar), reason: reason);
        expect(ar, isNot('X'), reason: reason);
      }
    });

    test('the Arabic texts are the ones the repository keeps', () {
      expect(_ar.dsrFailChainUnavailable, kRequestChainUnavailableMessage);
      expect(_ar.dsrFailApprovalDenied, approvalBatchDeniedMessage);
      expect(_ar.dsrFailAddOrgStaleId, addOrgStaleIdDeniedMessage);
      expect(_ar.subFailReceiptCodeUsed, kReceiptCodeUsedMessage);
      expect(_ar.subFailReceiptCheckFailed, kReceiptCodeCheckFailedMessage);
    });

    test('a server text: as is in Arabic, the fallback in English', () {
      const f = SubscriptionDecisionFailure(
        'المندوب ده مش في سلسلتك.',
        SubscriptionDecisionReason.serverMessage,
      );
      expect(
        subscriptionDecisionFailureText(_ar, f, fallback: 'X'),
        'المندوب ده مش في سلسلتك.',
      );
      expect(
        subscriptionDecisionFailureText(_en, f, fallback: _en.dsrFailApprove),
        _en.dsrFailApprove,
      );
      // Any other failure (and an empty text) gets the fallback.
      expect(
        subscriptionDecisionFailureText(
          _ar,
          const ServerFailure(''),
          fallback: _ar.dsrFailReject,
        ),
        _ar.dsrFailReject,
      );
    });

    test('the follow-up failure has its own text', () {
      final f = ApprovalFollowUpFailure(
        'تم اعتماد الطلب وتفعيل المندوب، لكن تعذّر إكمال بيانات حسابه. اضغط "إعادة المحاولة".',
        retry: () async => throw UnimplementedError(),
      );
      expect(
        subscriptionDecisionFailureText(_en, f, fallback: 'X'),
        _en.dsrFailFollowUp,
      );
      expect(subscriptionDecisionFailureText(_ar, f, fallback: 'X'), f.message);
    });
  });

  group('repository failures carry a reason and no raw error', () {
    late FakeFirebaseFirestore db;
    late _MockFunctions functions;
    late _MockCallable callable;
    late DelegateSubscriptionRepositoryImpl repo;

    setUpAll(() => registerFallbackValue(<String, dynamic>{}));

    setUp(() {
      db = FakeFirebaseFirestore();
      functions = _MockFunctions();
      callable = _MockCallable();
      when(
        () => functions.httpsCallable(
          CloudCallableNames.approveDelegateDeleteRequest,
        ),
      ).thenReturn(callable);
      repo = DelegateSubscriptionRepositoryImpl(
        firestore: db,
        storage: _MockStorage(),
        functions: functions,
      );
    });

    Future<SubscriptionDecisionFailure> approve(
      DelegateSubscriptionRequest r,
    ) async {
      final result = await repo.approveSubscriptionRequest(
        request: r,
        reviewerUid: 'seed-fake-tas838-sa',
        reviewerName: 'Fake Admin',
      );
      return result.fold((f) => f as SubscriptionDecisionFailure, (_) {
        throw StateError('expected a failure');
      });
    }

    test('renewal and unpaid new delegate', () async {
      expect(
        (await approve(_req({'requestType': 'renewal'}))).reason,
        SubscriptionDecisionReason.renewalAutoApproved,
      );
      expect(
        (await approve(_req({'paymentStatus': 'pending'}))).reason,
        SubscriptionDecisionReason.paymentNotSettled,
      );
    });

    test(
      'reject of a missing request: rejectFailed, no exception text',
      () async {
        final result = await repo.rejectSubscriptionRequest(
          request: _req({}),
          reason: 'Bad photo',
          reviewerUid: 'seed-fake-tas838-sa',
          reviewerName: 'Fake Admin',
        );
        final f = result.fold((f) => f as SubscriptionDecisionFailure, (_) {
          throw StateError('expected a failure');
        });
        expect(f.reason, SubscriptionDecisionReason.rejectFailed);
        expect(f.message, 'فشل رفض الطلب. حاول مرة أخرى.');
      },
    );

    test('delete callable crash: deleteFailed, no exception text', () async {
      when(
        () => callable.call<dynamic>(any()),
      ).thenThrow(StateError('socket closed: secret-path/abc'));
      final f = await approve(_req({'requestType': 'delete_delegate'}));
      expect(f.reason, SubscriptionDecisionReason.deleteFailed);
      expect(f.message, isNot(contains('socket')));
    });

    test('delete callable refusal keeps the server text', () async {
      when(() => callable.call<dynamic>(any())).thenThrow(
        FirebaseFunctionsException(
          code: 'permission-denied',
          message: 'المندوب ده مش في سلسلتك.',
          details: {'reason': 'org_not_approver'},
        ),
      );
      final f = await approve(_req({'requestType': 'delete_delegate'}));
      expect(f.reason, SubscriptionDecisionReason.serverMessage);
      expect(f.message, 'المندوب ده مش في سلسلتك.');
    });
  });
}

String _renewal(AppLocalizations l) => l.dsrFailRenewalAuto;
String _unpaid(AppLocalizations l) => l.dsrFailPaymentNotSettled;
String _chain(AppLocalizations l) => l.dsrFailChainUnavailable;
String _addOrg(AppLocalizations l) => l.dsrFailAddOrgNeedsSubscription;
String _register(AppLocalizations l) => l.dsrFailRegisterCompanyDenied;
String _denied(AppLocalizations l) => l.dsrFailApprovalDenied;
String _stale(AppLocalizations l) => l.dsrFailAddOrgStaleId;
String _followUpRetry(AppLocalizations l) => l.dsrFailFollowUpRetry;
String _approve(AppLocalizations l) => l.dsrFailApprove;
String _reject(AppLocalizations l) => l.dsrFailReject;
String _deduction(AppLocalizations l) => l.dsrFailCompanyDeduction;
String _delete(AppLocalizations l) => l.dsrFailDelete;
String _deleteReject(AppLocalizations l) => l.dsrFailDeleteReject;
String _receiptTaken(AppLocalizations l) => l.subFailReceiptCodeUsed;
String _receiptCheck(AppLocalizations l) => l.subFailReceiptCheckFailed;

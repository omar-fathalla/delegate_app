import 'dart:io';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

abstract class DelegateSubscriptionRepository {
  /// Submits a new delegate subscription request with file uploads
  Future<Either<Failure, String>> submitSubscriptionRequest({
    required String supervisorUid,
    required String supervisorName,
    required String supervisorPhone,
    required String companyUID,
    required String companyName,
    required String organizationUID,
    required String organizationName,
    List<String> organizationUIDs = const [],
    List<String> organizationNames = const [],
    List<String> skippedDuplicateOrgUIDs = const [],
    bool baseChainExcluded = false,
    required String firstName,
    required String secondName,
    required String thirdName,
    required String phoneNumber,
    required String nationalId,
    required File profileImage,
    required File nationalIdFront,
    required File nationalIdBack,
    required SubscriptionPaymentMethod paymentMethod,
    String? receiptCode,
    File? receiptImage,
    double? fee,
    int? remainingMonths,
  });

  /// Loads a live company delegate so remaining chains can be attached
  /// to the existing identity (no new fee, no new uid).
  Future<Either<Failure, Delegate>> loadCompanyDelegate({
    required String companyUID,
    required String organizationUID,
    required String uid,
  });

  /// Submits a request by a company supervisor to delete a non-Fathalla delegate
  Future<Either<Failure, String>> submitDeleteDelegateRequest({
    required String supervisorUid,
    required String supervisorName,
    required String supervisorPhone,
    required Delegate delegate,
    required String reason,
  });

  /// Checks whether a 5-digit receipt code is already used in the same
  /// company (the company is the tenant; any chain/organization under it).
  Future<Either<Failure, bool>> isReceiptCodeUsed(
    String receiptCode, {
    required String companyUID,
  });

  /// Streams subscription requests filtered by status or organization/company.
  ///
  /// [limit] caps how many documents the listener reads (TAS-260). Only pass
  /// it where the caller shows a bounded view (e.g. a pending-count badge);
  /// screens that list or total every request must leave it null.
  Stream<List<DelegateSubscriptionRequest>> getSubscriptionRequestsStream({
    SubscriptionRequestStatus? statusFilter,
    String? organizationUID,
    String? companyUID,
    int? limit,
  });

  /// Approves a subscription request, creating/activating the delegate
  Future<Either<Failure, void>> approveSubscriptionRequest({
    required DelegateSubscriptionRequest request,
    required String reviewerUid,
    required String reviewerName,
    String? reviewerRole,
  });

  /// Rejects a subscription request with a stated reason
  Future<Either<Failure, void>> rejectSubscriptionRequest({
    required DelegateSubscriptionRequest request,
    required String reason,
    required String reviewerUid,
    required String reviewerName,
  });
}

/// The approval batch committed, but a follow-up write (profile merge or
/// users/{uid}) failed. [retry] re-runs only those idempotent writes.
class ApprovalFollowUpFailure extends Failure {
  const ApprovalFollowUpFailure(super.message, {required this.retry});
  final Future<Either<Failure, void>> Function() retry;
}

/// TAS-838: why approving or rejecting a subscription request failed, so the
/// screen shows it in the app language (`subscriptionDecisionFailureText`).
/// [message] keeps the Arabic text, without the raw exception (that goes to
/// the log only).
abstract final class SubscriptionDecisionReason {
  static const renewalAutoApproved = 'renewal_auto_approved';
  static const paymentNotSettled = 'payment_not_settled';
  static const chainUnavailable = 'chain_unavailable';
  static const addOrgNeedsSubscription = 'add_org_needs_subscription';
  static const registerCompanyDenied = 'register_company_denied';
  static const approvalDenied = 'approval_denied';
  static const addOrgStaleId = 'add_org_stale_id';
  static const followUpRetryFailed = 'follow_up_retry_failed';
  static const approveFailed = 'approve_failed';
  static const rejectFailed = 'reject_failed';
  static const companyDeductionFailed = 'company_deduction_failed';
  static const deleteFailed = 'delete_failed';
  static const deleteRejectFailed = 'delete_reject_failed';

  /// TAS-1007: the request's receipt code is held by another request or
  /// delegate (the web refuses the same approval), or could not be checked.
  static const receiptCodeTaken = 'receipt_code_taken';
  static const receiptCheckFailed = 'receipt_check_failed';

  /// [SubscriptionDecisionFailure.message] is the server's own text (Arabic).
  static const serverMessage = 'server_message';
}

class SubscriptionDecisionFailure extends ServerFailure {
  const SubscriptionDecisionFailure(super.message, this.reason);

  /// One of [SubscriptionDecisionReason].
  final String reason;

  @override
  List<Object> get props => [message, reason];
}

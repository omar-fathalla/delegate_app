/// Callable function names (us-central1, mobile-notifications codebase).
abstract final class CloudCallableNames {
  static const listGlobalNotifyStaff = 'listGlobalNotifyStaff';
  static const checkDelegateDuplicate = 'checkDelegateDuplicate';
  static const sendStaffNotification = 'sendStaffNotification';
  static const approveDelegateDocuments = 'approveDelegateDocuments';

  /// TAS-1187: the map of a branch for the stamp on a photo.
  static const getBranchStampMap = 'getBranchStampMap';

  /// TAS-711: the super admin approves a «يخصم من الشركة» request (bills
  /// the company) and records a collection («تم التحصيل»).
  static const approveCompanyDeductionRequest =
      'approveCompanyDeductionRequest';
  static const settleCompanyBalance = 'settleCompanyBalance';

  /// TAS-984: the super admin's «محتاج مراجعة» queue (paid requests with
  /// needsReview) and its decision {requestId, action: refunded | credit}.
  static const listNeedsReviewRequests = 'listNeedsReviewRequests';
  static const resolveNeedsReviewRequest = 'resolveNeedsReviewRequest';

  /// TAS-727: {freeChainOnly}: is the company only in free chains (its new
  /// delegates are free)?
  static const getCompanySubscriptionTerms = 'getCompanySubscriptionTerms';

  /// TAS-666: {requestId, approve, reason}: the super admin, technical
  /// support or the delegate's chain admin decides a delete_delegate request.
  static const approveDelegateDeleteRequest = 'approveDelegateDeleteRequest';

  /// TAS-807: {orgId, compId, delegateId, reason?}: the super admin signs a
  /// delegate out of every chain. Returns {updated, skipped, matched}.
  static const forceLogoutDelegatePerson = 'forceLogoutDelegatePerson';
}

/// Callable function names (us-central1, mobile-notifications codebase).
abstract final class CloudCallableNames {
  static const listGlobalNotifyStaff = 'listGlobalNotifyStaff';
  static const checkDelegateDuplicate = 'checkDelegateDuplicate';
  static const sendStaffNotification = 'sendStaffNotification';
  static const approveDelegateDocuments = 'approveDelegateDocuments';

  /// TAS-711: the super admin approves a «يخصم من الشركة» request (bills
  /// the company) and records a collection («تم التحصيل»).
  static const approveCompanyDeductionRequest = 'approveCompanyDeductionRequest';
  static const settleCompanyBalance = 'settleCompanyBalance';
}
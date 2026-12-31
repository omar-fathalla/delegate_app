import 'package:delegate_app/core/utils/request_type.dart';
import 'package:delegate_app/features/admin/domain/entities/chain_selection.dart';
import 'package:delegate_app/core/storage/storage_media.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:equatable/equatable.dart';

List<String> _stringList(dynamic raw) {
  if (raw is! List) return const [];
  return [
    for (final e in raw) e.toString().trim(),
  ].where((e) => e.isNotEmpty).toList();
}

String _trimmed(Object? v) => v is String ? v.trim() : '';

/// TAS-534: a supervisor replaced a delegate's document; only the super
/// admin and the technical support review it (callable reviewDocReuploadRequest).
const kRequestTypeDocReupload = 'doc_reupload';

String docReuploadDocLabel(String key) => switch (key) {
  'nationalityId' => 'البطاقة',
  'personalPhoto' => 'الصورة الشخصية',
  'paymentReceipt' => 'إيصال الدفع',
  _ => key,
};

/// TAS-838: [docReuploadDocLabel] in the app language. The Arabic texts are
/// the same as [docReuploadDocLabel] (kept for the web and older code).
String localizedDocReuploadDocLabel(AppLocalizations l10n, String key) =>
    switch (key) {
      'nationalityId' => l10n.dsrDocIdCard,
      'personalPhoto' => l10n.dsrDocPersonalPhoto,
      'paymentReceipt' => l10n.dsrDocPaymentReceipt,
      _ => key,
    };

/// TAS-534 (user decision 2026-11-29): company and chain admins cannot review
/// a `doc_reupload` request, so it is not counted in their pending badges nor
/// listed for them.
bool shownToScopedStaff(Map<String, dynamic> data) =>
    data['requestType'] != kRequestTypeDocReupload;

enum SubscriptionPaymentMethod {
  companyDeduction,
  instaPay,
  branchReceipt,
  freePromotion,

  /// Online payment through Paymob (the only paid method from 2027).
  paymob,

  /// No charge: e.g. adding a chain (one subscription covers all chains).
  notRequired,

  /// TAS-727: the company is only in free chains (e.g. the base chain).
  /// The server (verifyFreeChainRequest) checks it and waives or rejects.
  freeChain,
}

extension SubscriptionPaymentMethodX on SubscriptionPaymentMethod {
  String get displayName {
    switch (this) {
      case SubscriptionPaymentMethod.companyDeduction:
        return 'خصم من حساب الشركة';
      case SubscriptionPaymentMethod.instaPay:
        return 'تحويل عبر انستاباي (InstaPay)';
      case SubscriptionPaymentMethod.branchReceipt:
        return 'إيصال إلكتروني من تسويق الفرع';
      case SubscriptionPaymentMethod.freePromotion:
        return 'مجاني (سجل 2026)';
      case SubscriptionPaymentMethod.paymob:
        return 'دفع إلكتروني (Paymob)';
      case SubscriptionPaymentMethod.notRequired:
        return 'بدون رسوم (مشمول في اشتراك المندوب)';
      case SubscriptionPaymentMethod.freeChain:
        return 'مجاني (السلسلة الأساسية)';
    }
  }

  String get shortName {
    switch (this) {
      case SubscriptionPaymentMethod.companyDeduction:
        return 'خصم شركة';
      case SubscriptionPaymentMethod.instaPay:
        return 'انستاباي';
      case SubscriptionPaymentMethod.branchReceipt:
        return 'إيصال إلكتروني';
      case SubscriptionPaymentMethod.freePromotion:
        return 'مجاني (سجل 2026)';
      case SubscriptionPaymentMethod.paymob:
        return 'Paymob';
      case SubscriptionPaymentMethod.notRequired:
        return 'بدون رسوم';
      case SubscriptionPaymentMethod.freeChain:
        return 'مجاني (سلسلة)';
    }
  }
}

/// TAS-838: [SubscriptionPaymentMethodX.displayName] in the app language.
/// The Arabic getters stay as they are for the web and the notifications.
extension SubscriptionPaymentMethodL10n on SubscriptionPaymentMethod {
  String localizedName(AppLocalizations l10n) => switch (this) {
    SubscriptionPaymentMethod.companyDeduction => l10n.dsrPmCompanyDeduction,
    SubscriptionPaymentMethod.instaPay => l10n.dsrPmInstaPay,
    SubscriptionPaymentMethod.branchReceipt => l10n.dsrPmBranchReceipt,
    SubscriptionPaymentMethod.freePromotion => l10n.dsrPmFreePromotion,
    SubscriptionPaymentMethod.paymob => l10n.dsrPmPaymob,
    SubscriptionPaymentMethod.notRequired => l10n.dsrPmNotRequired,
    SubscriptionPaymentMethod.freeChain => l10n.dsrPmFreeChain,
  };
}

enum SubscriptionRequestStatus {
  pending,
  approved,
  rejected,
  cancelled,
  expired,
}

/// Payment state of a request. Only the server (verified Paymob webhook)
/// may set [paid]; firestore.rules deny it from clients.
/// TAS-586: [refunded] / [voided] are set by the server when Paymob returns
/// the money of a paid request (the delegates are suspended, the coverage is
/// released). Never settled.
enum SubscriptionPaymentStatus {
  pending,
  paid,
  failed,
  waived,
  notRequired,
  expired,
  refunded,
  voided,
}

extension SubscriptionPaymentStatusX on SubscriptionPaymentStatus {
  String get wire => switch (this) {
    SubscriptionPaymentStatus.pending => 'pending',
    SubscriptionPaymentStatus.paid => 'paid',
    SubscriptionPaymentStatus.failed => 'failed',
    SubscriptionPaymentStatus.waived => 'waived',
    SubscriptionPaymentStatus.notRequired => 'not_required',
    SubscriptionPaymentStatus.expired => 'expired',
    SubscriptionPaymentStatus.refunded => 'refunded',
    SubscriptionPaymentStatus.voided => 'voided',
  };

  String get arabicLabel => switch (this) {
    SubscriptionPaymentStatus.pending => 'بانتظار الدفع',
    SubscriptionPaymentStatus.paid => 'مدفوع',
    SubscriptionPaymentStatus.failed => 'فشل الدفع',
    SubscriptionPaymentStatus.waived => 'مجاني (سجل 2026)',
    SubscriptionPaymentStatus.notRequired => 'بدون رسوم',
    SubscriptionPaymentStatus.expired => 'منتهية',
    SubscriptionPaymentStatus.refunded => 'تم استرداد الدفع',
    SubscriptionPaymentStatus.voided => 'تم إلغاء الدفع',
  };

  /// TAS-838: [arabicLabel] in the app language (same Arabic text).
  String localizedLabel(AppLocalizations l10n) => switch (this) {
    SubscriptionPaymentStatus.pending => l10n.dsrPsPending,
    SubscriptionPaymentStatus.paid => l10n.dsrPsPaid,
    SubscriptionPaymentStatus.failed => l10n.dsrPsFailed,
    SubscriptionPaymentStatus.waived => l10n.dsrPsWaived,
    SubscriptionPaymentStatus.notRequired => l10n.dsrPsNotRequired,
    SubscriptionPaymentStatus.expired => l10n.dsrPsExpired,
    SubscriptionPaymentStatus.refunded => l10n.dsrPsRefunded,
    SubscriptionPaymentStatus.voided => l10n.dsrPsVoided,
  };

  static SubscriptionPaymentStatus parse(
    dynamic v, {
    SubscriptionPaymentStatus fallback = SubscriptionPaymentStatus.pending,
  }) {
    switch (v?.toString().trim()) {
      case 'paid':
        return SubscriptionPaymentStatus.paid;
      case 'failed':
        return SubscriptionPaymentStatus.failed;
      case 'waived':
        return SubscriptionPaymentStatus.waived;
      case 'not_required':
        return SubscriptionPaymentStatus.notRequired;
      case 'pending':
        return SubscriptionPaymentStatus.pending;
      case 'expired':
        return SubscriptionPaymentStatus.expired;
      case 'refunded':
        return SubscriptionPaymentStatus.refunded;
      case 'voided':
        return SubscriptionPaymentStatus.voided;
      default:
        return fallback;
    }
  }
}

/// One delegate inside a (multi-delegate) renewal request.
class RenewalItem extends Equatable {
  final String uid;
  final String fullName;
  final double fee;

  const RenewalItem({
    required this.uid,
    required this.fullName,
    required this.fee,
  });

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'fullName': fullName,
    'fee': fee,
  };

  factory RenewalItem.fromMap(Map<String, dynamic> m) => RenewalItem(
    uid: (m['uid'] ?? '').toString(),
    fullName: (m['fullName'] ?? '').toString(),
    fee: (m['fee'] as num?)?.toDouble() ?? 0.0,
  );

  @override
  List<Object?> get props => [uid, fullName, fee];
}

const String kRequestTypeNewDelegate = 'new_delegate';
const String kRequestTypeAddOrganization = 'add_organization';
const String kRequestTypeDeleteDelegate = 'delete_delegate';
const String kRequestTypeRenewal = 'renewal';

class DelegateSubscriptionRequest extends Equatable {
  final String id;
  final String supervisorUid;
  final String supervisorName;
  final String supervisorPhone;
  final String companyUID;
  final String companyName;
  final String organizationUID;
  final String organizationName;

  /// All selected chains (legacy docs may omit this; use [resolvedOrganizationUIDs]).
  final List<String> organizationUIDs;
  final List<String> organizationNames;

  /// Chains the client skipped because the person was already registered there.
  final List<String> skippedDuplicateOrgUIDs;

  /// TAS-1189: «الشركات العامة»: the delegate never gets a copy in the base
  /// chain (approval and auto-link).
  final bool baseChainExcluded;
  final String firstName;
  final String secondName;
  final String thirdName;
  final String fullName;
  final String phoneNumber;
  final String nationalId;
  final String proposedNationalId;

  /// TAS-534: documents a `doc_reupload` request waits on
  /// (`nationalityId`, `personalPhoto`, `paymentReceipt`).
  final List<String> docKeys;

  /// TAS-534 review: ISO time of the last file added to a `doc_reupload`
  /// request. Sent back on review so a newer, unseen file is not approved.
  final String lastUploadAt;
  final String profileImageUrl;
  final String nationalIdFrontUrl;
  final String nationalIdBackUrl;
  final SubscriptionPaymentMethod paymentMethod;
  final String? receiptCode;
  final String? receiptImageUrl;

  /// TAS-331: Storage object paths next to the URL fields above
  /// (`profileImagePath`, `nationalIdFrontPath`, `nationalIdBackPath`,
  /// `receiptImagePath`). Empty on requests written before this change.
  final String profileImagePath;
  final String nationalIdFrontPath;
  final String nationalIdBackPath;
  final String receiptImagePath;
  final String subscriptionCycle;
  final DateTime cycleStartDate;
  final DateTime cycleEndDate;
  final double fee;
  final int remainingMonths;
  final SubscriptionRequestStatus status;
  final String requestType;
  final String? existingDelegateUid;
  final String? currentOrganizationName;
  final String? rejectionReason;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final DateTime createdAt;
  final SubscriptionPaymentStatus paymentStatus;
  final List<String> coveredDelegateUids;
  final List<RenewalItem> items;

  /// TAS-666: the chains whose admin may decide this delete_delegate request.
  /// Written by the server only (onDeleteDelegateRequestCreated /
  /// approveDelegateDeleteRequest), so it is read here and never written.
  final List<String> deleteApproverOrgUids;

  /// True once the server trigger checked the request (deleteCheck set), so
  /// [deleteApproverOrgUids] is meaningful. Older requests have neither.
  final bool deleteChecked;
  final String? paymobTransactionId;
  final String? paymentError;

  /// TAS-609: when the last Paymob checkout of this request was opened.
  final DateTime? paymobCheckoutAt;

  /// TAS-586: why the server's Paymob auto-approval stopped (Arabic), so
  /// staff see it on the paid request it left pending for review.
  final String? autoApproveBlockedText;

  const DelegateSubscriptionRequest({
    required this.id,
    required this.supervisorUid,
    required this.supervisorName,
    required this.supervisorPhone,
    required this.companyUID,
    required this.companyName,
    required this.organizationUID,
    required this.organizationName,
    this.organizationUIDs = const [],
    this.organizationNames = const [],
    this.skippedDuplicateOrgUIDs = const [],
    this.baseChainExcluded = false,
    required this.firstName,
    required this.secondName,
    required this.thirdName,
    required this.fullName,
    required this.phoneNumber,
    required this.nationalId,
    this.proposedNationalId = '',
    this.docKeys = const [],
    this.lastUploadAt = '',
    required this.profileImageUrl,
    required this.nationalIdFrontUrl,
    required this.nationalIdBackUrl,
    required this.paymentMethod,
    this.receiptCode,
    this.receiptImageUrl,
    this.profileImagePath = '',
    this.nationalIdFrontPath = '',
    this.nationalIdBackPath = '',
    this.receiptImagePath = '',
    required this.subscriptionCycle,
    required this.cycleStartDate,
    required this.cycleEndDate,
    this.fee = 500.0,
    this.remainingMonths = 6,
    this.status = SubscriptionRequestStatus.pending,
    this.requestType = 'new_delegate',
    this.existingDelegateUid,
    this.deleteApproverOrgUids = const [],
    this.deleteChecked = false,
    this.currentOrganizationName,
    this.rejectionReason,
    this.reviewedBy,
    this.reviewedAt,
    required this.createdAt,
    this.paymentStatus = SubscriptionPaymentStatus.pending,
    this.coveredDelegateUids = const [],
    this.items = const [],
    this.paymobTransactionId,
    this.paymentError,
    this.paymobCheckoutAt,
    this.autoApproveBlockedText,
  });

  /// Amount this request charges (server re-computes it before Paymob).
  double get amountDue => fee;
  String get periodCode => subscriptionCycle;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'supervisorUid': supervisorUid,
      'supervisorName': supervisorName,
      'supervisorPhone': supervisorPhone,
      'companyUID': companyUID,
      'companyName': companyName,
      'organizationUID': organizationUID,
      'organizationName': organizationName,
      if (resolvedOrganizationUIDs.isNotEmpty)
        'organizationUIDs': resolvedOrganizationUIDs,
      if (organizationNames.isNotEmpty) 'organizationNames': organizationNames,
      if (skippedDuplicateOrgUIDs.isNotEmpty)
        'skippedDuplicateOrgUIDs': skippedDuplicateOrgUIDs,
      if (baseChainExcluded) 'baseChainExcluded': true,
      'firstName': firstName,
      'secondName': secondName,
      'thirdName': thirdName,
      'fullName': fullName,
      'phoneNumber': phoneNumber,
      'nationalId': nationalId,
      'proposedNationalId': proposedNationalId,
      if (docKeys.isNotEmpty) 'docKeys': docKeys,
      if (lastUploadAt.isNotEmpty) 'lastUploadAt': lastUploadAt,
      'profileImageUrl': profileImageUrl,
      'nationalIdFrontUrl': nationalIdFrontUrl,
      'nationalIdBackUrl': nationalIdBackUrl,
      'paymentMethod': switch (paymentMethod) {
        SubscriptionPaymentMethod.companyDeduction => 'company_deduction',
        SubscriptionPaymentMethod.instaPay => 'instapay',
        SubscriptionPaymentMethod.branchReceipt => 'branch_receipt',
        SubscriptionPaymentMethod.freePromotion => 'free_promotion',
        SubscriptionPaymentMethod.paymob => 'paymob',
        SubscriptionPaymentMethod.notRequired => 'not_required',
        SubscriptionPaymentMethod.freeChain => 'free_chain',
      },
      'receiptCode': receiptCode,
      'receiptImageUrl': receiptImageUrl,
      if (profileImagePath.isNotEmpty) 'profileImagePath': profileImagePath,
      if (nationalIdFrontPath.isNotEmpty)
        'nationalIdFrontPath': nationalIdFrontPath,
      if (nationalIdBackPath.isNotEmpty)
        'nationalIdBackPath': nationalIdBackPath,
      if (receiptImagePath.isNotEmpty) 'receiptImagePath': receiptImagePath,
      'subscriptionCycle': subscriptionCycle,
      'cycleStartDate': cycleStartDate.toIso8601String(),
      'cycleEndDate': cycleEndDate.toIso8601String(),
      'fee': fee,
      'remainingMonths': remainingMonths,
      'status': status.name,
      'requestType': requestType,
      'existingDelegateUid': existingDelegateUid,
      'currentOrganizationName': currentOrganizationName,
      'rejectionReason': rejectionReason,
      'reviewedBy': reviewedBy,
      'reviewedAt': reviewedAt?.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
      // Subscription fields read by the server (functions/src/subscription_*.ts).
      'periodCode': subscriptionCycle,
      'amountDue': fee,
      'paymentStatus': paymentStatus.wire,
      if (coveredDelegateUids.isNotEmpty)
        'coveredDelegateUids': coveredDelegateUids,
      if (items.isNotEmpty) 'items': items.map((i) => i.toMap()).toList(),
    };
  }

  factory DelegateSubscriptionRequest.fromMap(
    Map<String, dynamic> map,
    String docId,
  ) {
    SubscriptionPaymentMethod parsePaymentMethod(dynamic val) {
      if (val == 'company_deduction')
        return SubscriptionPaymentMethod.companyDeduction;
      if (val == 'instapay' || val == 'insta_pay')
        return SubscriptionPaymentMethod.instaPay;
      if (val == 'free_promotion' || val == 'free')
        return SubscriptionPaymentMethod.freePromotion;
      if (val == 'paymob') return SubscriptionPaymentMethod.paymob;
      if (val == 'not_required') return SubscriptionPaymentMethod.notRequired;
      if (val == 'free_chain') return SubscriptionPaymentMethod.freeChain;
      return SubscriptionPaymentMethod.branchReceipt;
    }

    SubscriptionRequestStatus parseStatus(dynamic val) {
      if (val == 'approved') return SubscriptionRequestStatus.approved;
      if (val == 'rejected') return SubscriptionRequestStatus.rejected;
      if (val == 'cancelled') return SubscriptionRequestStatus.cancelled;
      if (val == 'expired') return SubscriptionRequestStatus.expired;
      // action_required is still an open request; show it with the pending queue.
      return SubscriptionRequestStatus.pending;
    }

    DateTime parseDate(dynamic val) {
      if (val == null) return DateTime.now();
      if (val is DateTime) return val;
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      try {
        return (val as dynamic).toDate();
      } catch (_) {
        return DateTime.now();
      }
    }

    return DelegateSubscriptionRequest(
      id: docId.isNotEmpty ? docId : (map['id'] ?? ''),
      supervisorUid: map['supervisorUid'] ?? '',
      supervisorName: map['supervisorName'] ?? '',
      supervisorPhone: map['supervisorPhone'] ?? '',
      companyUID: map['companyUID'] ?? '',
      companyName: map['companyName'] ?? '',
      organizationUID: map['organizationUID'] ?? '',
      organizationName: map['organizationName'] ?? '',
      organizationUIDs: _stringList(map['organizationUIDs']),
      organizationNames: _stringList(map['organizationNames']),
      skippedDuplicateOrgUIDs: _stringList(map['skippedDuplicateOrgUIDs']),
      baseChainExcluded: map['baseChainExcluded'] == true,
      firstName: map['firstName'] ?? '',
      secondName: map['secondName'] ?? '',
      thirdName: map['thirdName'] ?? '',
      fullName:
          map['fullName'] ??
          '${map['firstName'] ?? ''} ${map['secondName'] ?? ''} ${map['thirdName'] ?? ''}'
              .trim(),
      phoneNumber: map['phoneNumber'] ?? '',
      nationalId: map['nationalId'] ?? '',
      proposedNationalId: map['proposedNationalId'] ?? '',
      docKeys: _stringList(map['docKeys']),
      lastUploadAt: _trimmed(map['lastUploadAt']),
      profileImageUrl: map['profileImageUrl'] ?? '',
      nationalIdFrontUrl: map['nationalIdFrontUrl'] ?? '',
      nationalIdBackUrl: map['nationalIdBackUrl'] ?? '',
      paymentMethod: parsePaymentMethod(map['paymentMethod']),
      receiptCode: map['receiptCode'],
      receiptImageUrl: map['receiptImageUrl'],
      profileImagePath: _trimmed(map['profileImagePath']),
      nationalIdFrontPath: _trimmed(map['nationalIdFrontPath']),
      nationalIdBackPath: _trimmed(map['nationalIdBackPath']),
      receiptImagePath: _trimmed(map['receiptImagePath']),
      subscriptionCycle: map['subscriptionCycle'] ?? '',
      cycleStartDate: parseDate(map['cycleStartDate']),
      cycleEndDate: parseDate(map['cycleEndDate']),
      fee: (map['fee'] as num?)?.toDouble() ?? 500.0,
      remainingMonths: (map['remainingMonths'] as num?)?.toInt() ?? 6,
      status: parseStatus(map['status']),
      // TAS-780: like the rules (null / a number no longer become new_delegate or throw).
      requestType: requestTypeOf(map),
      existingDelegateUid: map['existingDelegateUid'] as String?,
      deleteApproverOrgUids: _stringList(map['deleteApproverOrgUids']),
      deleteChecked: map['deleteCheck'] != null,
      currentOrganizationName: map['currentOrganizationName'] as String?,
      rejectionReason: map['rejectionReason'],
      reviewedBy: map['reviewedBy'],
      // TAS-726: renewals are written in UTC; show event times in local time.
      reviewedAt: map['reviewedAt'] != null
          ? parseDate(map['reviewedAt']).toLocal()
          : null,
      createdAt: parseDate(map['createdAt']).toLocal(),
      // Legacy requests have no paymentStatus: they were free (2026) or settled manually.
      paymentStatus: SubscriptionPaymentStatusX.parse(
        map['paymentStatus'],
        fallback: SubscriptionPaymentStatus.waived,
      ),
      coveredDelegateUids:
          (map['coveredDelegateUids'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      items:
          (map['items'] as List?)
              ?.whereType<Map>()
              .map((e) => RenewalItem.fromMap(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
      paymobTransactionId: (map['paymob'] is Map)
          ? (map['paymob']['transactionId'])?.toString()
          : null,
      paymentError: map['paymentError'] as String?,
      paymobCheckoutAt: _checkoutAt(map['paymobCheckout']),
      autoApproveBlockedText: (map['autoApproveBlockedText'] as String?)
          ?.trim(),
    );
  }

  DelegateSubscriptionRequest copyWith({
    String? id,
    String? supervisorUid,
    String? supervisorName,
    String? supervisorPhone,
    String? companyUID,
    String? companyName,
    String? organizationUID,
    String? organizationName,
    List<String>? organizationUIDs,
    List<String>? organizationNames,
    List<String>? skippedDuplicateOrgUIDs,
    bool? baseChainExcluded,
    String? firstName,
    String? secondName,
    String? thirdName,
    String? fullName,
    String? phoneNumber,
    String? nationalId,
    String? proposedNationalId,
    List<String>? docKeys,
    String? lastUploadAt,
    String? profileImageUrl,
    String? nationalIdFrontUrl,
    String? nationalIdBackUrl,
    SubscriptionPaymentMethod? paymentMethod,
    String? receiptCode,
    String? receiptImageUrl,
    String? profileImagePath,
    String? nationalIdFrontPath,
    String? nationalIdBackPath,
    String? receiptImagePath,
    String? subscriptionCycle,
    DateTime? cycleStartDate,
    DateTime? cycleEndDate,
    double? fee,
    int? remainingMonths,
    SubscriptionRequestStatus? status,
    String? requestType,
    String? existingDelegateUid,
    String? currentOrganizationName,
    String? rejectionReason,
    String? reviewedBy,
    DateTime? reviewedAt,
    DateTime? createdAt,
    SubscriptionPaymentStatus? paymentStatus,
    List<String>? coveredDelegateUids,
    List<RenewalItem>? items,
  }) {
    return DelegateSubscriptionRequest(
      id: id ?? this.id,
      supervisorUid: supervisorUid ?? this.supervisorUid,
      supervisorName: supervisorName ?? this.supervisorName,
      supervisorPhone: supervisorPhone ?? this.supervisorPhone,
      companyUID: companyUID ?? this.companyUID,
      companyName: companyName ?? this.companyName,
      organizationUID: organizationUID ?? this.organizationUID,
      organizationName: organizationName ?? this.organizationName,
      organizationUIDs: organizationUIDs ?? this.organizationUIDs,
      organizationNames: organizationNames ?? this.organizationNames,
      skippedDuplicateOrgUIDs:
          skippedDuplicateOrgUIDs ?? this.skippedDuplicateOrgUIDs,
      baseChainExcluded: baseChainExcluded ?? this.baseChainExcluded,
      firstName: firstName ?? this.firstName,
      secondName: secondName ?? this.secondName,
      thirdName: thirdName ?? this.thirdName,
      fullName: fullName ?? this.fullName,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      nationalId: nationalId ?? this.nationalId,
      proposedNationalId: proposedNationalId ?? this.proposedNationalId,
      docKeys: docKeys ?? this.docKeys,
      lastUploadAt: lastUploadAt ?? this.lastUploadAt,
      profileImageUrl: profileImageUrl ?? this.profileImageUrl,
      nationalIdFrontUrl: nationalIdFrontUrl ?? this.nationalIdFrontUrl,
      nationalIdBackUrl: nationalIdBackUrl ?? this.nationalIdBackUrl,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      receiptCode: receiptCode ?? this.receiptCode,
      receiptImageUrl: receiptImageUrl ?? this.receiptImageUrl,
      profileImagePath: profileImagePath ?? this.profileImagePath,
      nationalIdFrontPath: nationalIdFrontPath ?? this.nationalIdFrontPath,
      nationalIdBackPath: nationalIdBackPath ?? this.nationalIdBackPath,
      receiptImagePath: receiptImagePath ?? this.receiptImagePath,
      subscriptionCycle: subscriptionCycle ?? this.subscriptionCycle,
      cycleStartDate: cycleStartDate ?? this.cycleStartDate,
      cycleEndDate: cycleEndDate ?? this.cycleEndDate,
      fee: fee ?? this.fee,
      remainingMonths: remainingMonths ?? this.remainingMonths,
      status: status ?? this.status,
      requestType: requestType ?? this.requestType,
      existingDelegateUid: existingDelegateUid ?? this.existingDelegateUid,
      deleteApproverOrgUids: deleteApproverOrgUids,
      deleteChecked: deleteChecked,
      currentOrganizationName:
          currentOrganizationName ?? this.currentOrganizationName,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      reviewedBy: reviewedBy ?? this.reviewedBy,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      createdAt: createdAt ?? this.createdAt,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      coveredDelegateUids: coveredDelegateUids ?? this.coveredDelegateUids,
      items: items ?? this.items,
      paymobTransactionId: paymobTransactionId,
      paymentError: paymentError,
      paymobCheckoutAt: paymobCheckoutAt,
      autoApproveBlockedText: autoApproveBlockedText,
    );
  }

  List<String> get resolvedOrganizationUIDs => resolveOrganizationUIDs(
    organizationUID: organizationUID,
    organizationUIDs: organizationUIDs,
  );

  String nameForOrganization(String uid) {
    final i = organizationUIDs.indexOf(uid);
    if (i >= 0 &&
        i < organizationNames.length &&
        organizationNames[i].trim().isNotEmpty) {
      return organizationNames[i].trim();
    }
    if (uid == organizationUID && organizationName.trim().isNotEmpty) {
      return organizationName.trim();
    }
    return uid;
  }

  bool get isDeleteRequest => requestType == 'delete_delegate';
  bool get isAddOrganizationRequest => requestType == 'add_organization';
  bool get isNewDelegateRequest => requestType == 'new_delegate';
  bool get isRenewalRequest => requestType == kRequestTypeRenewal;
  bool get isNationalIdUpdateRequest => requestType == 'update_national_id';
  bool get isDocReuploadRequest => requestType == kRequestTypeDocReupload;

  /// Arabic names of the documents a `doc_reupload` request waits on.
  String get docReuploadLabel =>
      docKeys.isEmpty ? 'مستندات' : docKeys.map(docReuploadDocLabel).join(' و');

  /// TAS-744: payment state as shown on the card. A request waived because the
  /// company belongs to the free (base) chain says so, not «سجل 2026».
  String get paymentStatusLabel =>
      paymentStatus == SubscriptionPaymentStatus.waived &&
          paymentMethod == SubscriptionPaymentMethod.freeChain
      ? SubscriptionPaymentMethod.freeChain.displayName
      : paymentStatus.arabicLabel;

  /// TAS-726: header line of a renewal card. «يُعتمد تلقائياً بعد الدفع» is
  /// only true for a Paymob renewal still waiting for its payment; a
  /// «يخصم من الشركة» renewal waits for the super admin instead. Neutral
  /// wording: technical support sees the same card and cannot approve it.
  String get renewalCardHeadline {
    final head = 'طلب تجديد (${items.length} مندوب)';
    if (isAwaitingCompanyDeductionApproval) {
      return '$head • يخصم من الشركة • بانتظار موافقة السوبر أدمن';
    }
    if (isAwaitingPaymobPayment &&
        status == SubscriptionRequestStatus.pending) {
      return '$head • $paymentStatusLabel • يُعتمد تلقائياً بعد الدفع';
    }
    return '$head • $paymentStatusLabel';
  }

  /// TAS-838: [docReuploadLabel] in the app language.
  String localizedDocReuploadLabel(AppLocalizations l10n) => docKeys.isEmpty
      ? l10n.dsrDocsGeneric
      : docKeys
            .map((k) => localizedDocReuploadDocLabel(l10n, k))
            .reduce(l10n.dsrDocsJoinPair);

  /// TAS-838: [paymentStatusLabel] in the app language.
  String localizedPaymentStatusLabel(AppLocalizations l10n) =>
      paymentStatus == SubscriptionPaymentStatus.waived &&
          paymentMethod == SubscriptionPaymentMethod.freeChain
      ? SubscriptionPaymentMethod.freeChain.localizedName(l10n)
      : paymentStatus.localizedLabel(l10n);

  /// TAS-838: [renewalCardHeadline] in the app language (same Arabic text).
  String localizedRenewalHeadline(AppLocalizations l10n) {
    final head = l10n.dsrRenewalHead(items.length);
    if (isAwaitingCompanyDeductionApproval) {
      return '$head • ${l10n.dsrRenewalCompanyDeductionTail}';
    }
    final payment = localizedPaymentStatusLabel(l10n);
    if (isAwaitingPaymobPayment &&
        status == SubscriptionRequestStatus.pending) {
      return '$head • $payment • ${l10n.dsrRenewalAutoTail}';
    }
    return '$head • $payment';
  }

  /// Staff may activate a new delegate only when the subscription is settled.
  bool get isPaymentSettled =>
      paymentStatus == SubscriptionPaymentStatus.paid ||
      paymentStatus == SubscriptionPaymentStatus.waived ||
      paymentStatus == SubscriptionPaymentStatus.notRequired;

  /// TAS-609: the company may (re)start the Paymob payment of a new delegate
  /// still waiting for approval: never paid, failed, expired, or refunded /
  /// voided before the approval (the server quotes it again).
  bool get canStartPaymobPayment => canStartPaymobPaymentAt(DateTime.now());

  /// Grok review 6 point 3: not while a checkout opened less than an hour
  /// ago may still be paid (its page can be open): a second checkout would
  /// charge twice. The server expires it after its TTL, then this is true.
  bool canStartPaymobPaymentAt(DateTime now) =>
      openCheckoutUntil(now) == null && _paymobPayable;

  /// How long the server keeps a Paymob checkout payable
  /// (`DEFAULT_CHECKOUT_TTL_MINUTES` in functions/src/subscription_logic.ts):
  /// change both together.
  static const Duration paymobCheckoutTtl = Duration(minutes: 60);

  /// TAS-616: until when a checkout opened less than an hour ago may still be
  /// paid (the pay-now button waits until then), or null.
  DateTime? openCheckoutUntil(DateTime now) {
    if (!_paymobPayable || paymentStatus != SubscriptionPaymentStatus.pending)
      return null;
    final at = paymobCheckoutAt;
    if (at == null) return null;
    final until = at.add(paymobCheckoutTtl);
    return now.isBefore(until) ? until : null;
  }

  bool get _paymobPayable =>
      isNewDelegateRequest &&
      paymentMethod == SubscriptionPaymentMethod.paymob &&
      status == SubscriptionRequestStatus.pending &&
      const {
        SubscriptionPaymentStatus.pending,
        SubscriptionPaymentStatus.failed,
        SubscriptionPaymentStatus.expired,
        SubscriptionPaymentStatus.refunded,
        SubscriptionPaymentStatus.voided,
      }.contains(paymentStatus);

  /// New Paymob registration still waiting for the payment confirmation.
  /// TAS-711: a «يخصم من الشركة» registration or renewal waiting for the
  /// super admin (approveCompanyDeductionRequest bills the company).
  bool get isAwaitingCompanyDeductionApproval =>
      paymentMethod == SubscriptionPaymentMethod.companyDeduction &&
      status == SubscriptionRequestStatus.pending &&
      !isPaymentSettled &&
      (isNewDelegateRequest || isRenewalRequest);

  bool get isAwaitingPaymobPayment =>
      paymentMethod == SubscriptionPaymentMethod.paymob &&
      paymentStatus == SubscriptionPaymentStatus.pending;

  /// Path-or-URL values to display (path first, see
  /// [StorageMediaRef.pickFresh]). Never write these back to Firestore.
  String get profileImageDisplay =>
      StorageMediaRef.pickFresh(path: profileImagePath, url: profileImageUrl);
  String get nationalIdFrontDisplay => StorageMediaRef.pickFresh(
    path: nationalIdFrontPath,
    url: nationalIdFrontUrl,
  );
  String get nationalIdBackDisplay => StorageMediaRef.pickFresh(
    path: nationalIdBackPath,
    url: nationalIdBackUrl,
  );
  String get receiptImageDisplay =>
      StorageMediaRef.pickFresh(path: receiptImagePath, url: receiptImageUrl);

  /// TAS-534 review (1): a doc_reupload request carries the uploaded file's
  /// URL/path. Without any (requests opened before that change), approving
  /// would approve a file nobody saw, so the approve button is hidden.
  bool get hasDocReuploadImages =>
      nationalIdFrontDisplay.trim().isNotEmpty ||
      nationalIdBackDisplay.trim().isNotEmpty ||
      profileImageDisplay.trim().isNotEmpty ||
      receiptImageDisplay.trim().isNotEmpty;

  /// Approve is offered only when the reviewer can see what is approved.
  bool get docReuploadApprovable =>
      !isDocReuploadRequest || hasDocReuploadImages;

  @override
  List<Object?> get props => [
    id,
    supervisorUid,
    companyUID,
    organizationUID,
    organizationUIDs,
    skippedDuplicateOrgUIDs,
    baseChainExcluded,
    phoneNumber,
    nationalId,
    proposedNationalId,
    docKeys,
    lastUploadAt,
    paymentMethod,
    receiptCode,
    subscriptionCycle,
    fee,
    remainingMonths,
    status,
    requestType,
    existingDelegateUid,
    deleteApproverOrgUids,
    deleteChecked,
    currentOrganizationName,
    createdAt,
    paymentStatus,
    coveredDelegateUids,
    items,
  ];
}

/// `paymobCheckout.createdAt` (Firestore Timestamp or ISO string), or null.
DateTime? _checkoutAt(dynamic checkout) {
  if (checkout is! Map) return null;
  final v = checkout['createdAt'];
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v);
  try {
    return (v as dynamic).toDate() as DateTime;
  } catch (_) {
    return null;
  }
}

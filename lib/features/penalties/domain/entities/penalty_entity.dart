import 'package:delegate_app/core/storage/storage_media.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:equatable/equatable.dart';

enum ViolationCategory {
  unauthorizedPhotography,
  dataMissing,
  theft,
  protocolBreach,

  /// TAS-827: late arrival. Stored as `LATE_ARRIVAL`.
  lateArrival,
  other;

  String get displayName {
    switch (this) {
      case ViolationCategory.unauthorizedPhotography:
        return 'تصوير بدون إذن رسمي';
      case ViolationCategory.dataMissing:
        return 'عدم تفعيل خصائص / بيانات ناقصة';
      case ViolationCategory.theft:
        return 'سرقة / تلفيات';
      case ViolationCategory.protocolBreach:
        return 'مخالفة تعليمات الفرع';
      case ViolationCategory.lateArrival:
        return 'تأخير عن الحضور';
      case ViolationCategory.other:
        return 'أخرى';
    }
  }

  static ViolationCategory fromString(String category) {
    switch (category.toUpperCase()) {
      case 'UNAUTHORIZED_PHOTOGRAPHY':
        return ViolationCategory.unauthorizedPhotography;
      case 'DATA_MISSING':
        return ViolationCategory.dataMissing;
      case 'THEFT':
        return ViolationCategory.theft;
      case 'PROTOCOL_BREACH':
        return ViolationCategory.protocolBreach;
      case 'LATE_ARRIVAL':
        return ViolationCategory.lateArrival;
      default:
        return ViolationCategory.other;
    }
  }

  String toFirestoreString() {
    switch (this) {
      case ViolationCategory.unauthorizedPhotography:
        return 'UNAUTHORIZED_PHOTOGRAPHY';
      case ViolationCategory.dataMissing:
        return 'DATA_MISSING';
      case ViolationCategory.theft:
        return 'THEFT';
      case ViolationCategory.protocolBreach:
        return 'PROTOCOL_BREACH';
      case ViolationCategory.lateArrival:
        return 'LATE_ARRIVAL';
      case ViolationCategory.other:
        return 'OTHER';
    }
  }

  /// TAS-827: the value to write back for [category] when the document was
  /// read with [raw]. A stored value this app version does not know (a type
  /// added later) is read as [ViolationCategory.other]; if the category is
  /// still `other` on save, the original value is written back unchanged
  /// instead of overwriting it with `OTHER`.
  static String storedValue(ViolationCategory category, String? raw) {
    final r = raw?.trim() ?? '';
    if (category == ViolationCategory.other &&
        r.isNotEmpty &&
        r.toUpperCase() != 'OTHER' &&
        fromString(r) == ViolationCategory.other) {
      return r;
    }
    return category.toFirestoreString();
  }
}

enum PenaltyStatus {
  pendingBranchesMarketing,
  rejectedByBranchesMarketing,
  pendingGeneralManager,
  rejectedByGeneralManager,
  issued,
  acknowledged,
  deducted,
  disputed,
  cancelled;

  /// Arabic only: notification text and search use it. The card labels
  /// come from [PenaltyStatusL10n] (`penaltyStatusLabel*` in the ARB files);
  /// keep the Arabic ARB texts equal to these (TAS-836,
  /// `penalty_status_l10n_test.dart`).
  String get displayName {
    switch (this) {
      case PenaltyStatus.pendingBranchesMarketing:
        return 'بانتظار موافقة مدير تسويق الفروع';
      case PenaltyStatus.rejectedByBranchesMarketing:
        return 'مرفوضة من مدير تسويق الفروع';
      case PenaltyStatus.pendingGeneralManager:
        return 'بانتظار موافقة المدير العام';
      case PenaltyStatus.rejectedByGeneralManager:
        return 'مرفوضة من المدير العام';
      case PenaltyStatus.issued:
        return 'محررة وموافق عليها';
      case PenaltyStatus.acknowledged:
        return 'تم الإشعار';
      case PenaltyStatus.deducted:
        return 'تم الخصم';
      case PenaltyStatus.disputed:
        return 'قيد الاعتراض';
      case PenaltyStatus.cancelled:
        return 'ملغاة';
    }
  }

  static PenaltyStatus fromString(String status) {
    switch (status.toUpperCase()) {
      case 'PENDING_BRANCHES_MARKETING':
        return PenaltyStatus.pendingBranchesMarketing;
      case 'REJECTED_BRANCHES_MARKETING':
        return PenaltyStatus.rejectedByBranchesMarketing;
      case 'PENDING_GENERAL_MANAGER':
        return PenaltyStatus.pendingGeneralManager;
      case 'REJECTED_GENERAL_MANAGER':
        return PenaltyStatus.rejectedByGeneralManager;
      case 'ISSUED':
        return PenaltyStatus.issued;
      case 'ACKNOWLEDGED':
        return PenaltyStatus.acknowledged;
      case 'DEDUCTED':
        return PenaltyStatus.deducted;
      case 'DISPUTED':
        return PenaltyStatus.disputed;
      case 'CANCELLED':
        return PenaltyStatus.cancelled;
      default:
        return PenaltyStatus.pendingBranchesMarketing;
    }
  }

  String toFirestoreString() {
    switch (this) {
      case PenaltyStatus.pendingBranchesMarketing:
        return 'PENDING_BRANCHES_MARKETING';
      case PenaltyStatus.rejectedByBranchesMarketing:
        return 'REJECTED_BRANCHES_MARKETING';
      case PenaltyStatus.pendingGeneralManager:
        return 'PENDING_GENERAL_MANAGER';
      case PenaltyStatus.rejectedByGeneralManager:
        return 'REJECTED_GENERAL_MANAGER';
      case PenaltyStatus.issued:
        return 'ISSUED';
      case PenaltyStatus.acknowledged:
        return 'ACKNOWLEDGED';
      case PenaltyStatus.deducted:
        return 'DEDUCTED';
      case PenaltyStatus.disputed:
        return 'DISPUTED';
      case PenaltyStatus.cancelled:
        return 'CANCELLED';
    }
  }
}

class EvidenceFile extends Equatable {
  /// TAS-42: the Storage object path for new uploads, or the download URL
  /// of older documents. Display it through [StorageMediaResolver].
  final String fileUrl;
  final String fileType; // IMAGE, PDF, DOC
  final String fileName;

  /// Download URL also written as `fileUrl` next to `filePath`, for app
  /// versions that only read the URL (see [LegacyStorageUrls]).
  final String? legacyUrl;

  const EvidenceFile({
    required this.fileUrl,
    required this.fileType,
    required this.fileName,
    this.legacyUrl,
  });

  @override
  List<Object?> get props => [fileUrl, fileType, fileName];

  Map<String, dynamic> toJson() {
    if (StorageMediaRef.isStoragePath(fileUrl)) {
      final legacy = legacyUrl?.trim() ?? '';
      return {
        'filePath': fileUrl,
        if (legacy.isNotEmpty) 'fileUrl': legacy,
        'fileType': fileType,
        'fileName': fileName,
      };
    }
    return {'fileUrl': fileUrl, 'fileType': fileType, 'fileName': fileName};
  }

  factory EvidenceFile.fromJson(Map<String, dynamic> json) {
    final path = json['filePath'];
    final hasPath = path is String && path.trim().isNotEmpty;
    return EvidenceFile(
      fileUrl: StorageMediaRef.pick(path: path, url: json['fileUrl']),
      fileType: json['fileType'] ?? 'IMAGE',
      fileName: json['fileName'] ?? '',
      legacyUrl: hasPath ? json['fileUrl'] as String? : null,
    );
  }
}

class PenaltyEntity extends Equatable {
  final String penaltyId;
  final String companyId;
  final String companyName;

  /// TAS-73: the company's organization, so org-admin and org-level
  /// marketing can list penalties by `organizationId`. Null on old docs.
  final String? organizationId;
  final String? branchId;
  final String? branchName;
  final String createdById;
  final String createdByName;
  final String? createdByPhone;
  final String title;
  final ViolationCategory category;

  /// TAS-827: the `category` value as stored, so an unknown (newer) type is
  /// written back unchanged ([ViolationCategory.storedValue]). Null on new
  /// penalties. Not part of equality: it only matters when saving.
  final String? categoryRaw;
  final String incidentDescription;
  final double fineAmount;
  final String currency;
  final PenaltyStatus status;
  final List<EvidenceFile> evidenceFiles;
  final String? branchesMarketingApprovedBy;
  final DateTime? branchesMarketingApprovedAt;
  final String? generalManagerApprovedBy;
  final DateTime? generalManagerApprovedAt;
  final String? rejectionReason;
  final String? targetDelegateId;
  final String? targetDelegateName;
  final bool isRepeated;
  final bool isConfidential;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// TAS-365: when the penalty reached ISSUED (server-stamped). The dispute
  /// window ([disputeWindowDays]) counts from it.
  final DateTime? issuedAt;

  /// TAS-365: the delegate's dispute, and the decision on it.
  final String? disputeReason;
  final DateTime? disputedAt;

  /// `upheld` (back to ISSUED, deducted in [deductionMonth]) or `cancelled`.
  final String? disputeResolution;
  final String? disputeResolutionReason;
  final String? disputeResolvedByName;

  /// TAS-365: payroll month ("YYYY-MM") of a penalty upheld after a dispute.
  final String? deductionMonth;

  const PenaltyEntity({
    required this.penaltyId,
    required this.companyId,
    required this.companyName,
    this.organizationId,
    this.branchId,
    this.branchName,
    required this.createdById,
    required this.createdByName,
    this.createdByPhone,
    required this.title,
    required this.category,
    this.categoryRaw,
    required this.incidentDescription,
    required this.fineAmount,
    this.currency = 'EGP',
    this.status = PenaltyStatus.pendingBranchesMarketing,
    this.evidenceFiles = const [],
    this.branchesMarketingApprovedBy,
    this.branchesMarketingApprovedAt,
    this.generalManagerApprovedBy,
    this.generalManagerApprovedAt,
    this.rejectionReason,
    this.targetDelegateId,
    this.targetDelegateName,
    this.isRepeated = false,
    this.isConfidential = false,
    required this.createdAt,
    required this.updatedAt,
    this.issuedAt,
    this.disputeReason,
    this.disputedAt,
    this.disputeResolution,
    this.disputeResolutionReason,
    this.disputeResolvedByName,
    this.deductionMonth,
  });

  /// The same penalty with these evidence files. Every other field is kept:
  /// listing them by hand at the call site once dropped [isConfidential]
  /// (TAS-1164).
  PenaltyEntity withEvidence(List<EvidenceFile> files, {DateTime? updatedAt}) =>
      PenaltyEntity(
        penaltyId: penaltyId,
        companyId: companyId,
        companyName: companyName,
        organizationId: organizationId,
        branchId: branchId,
        branchName: branchName,
        createdById: createdById,
        createdByName: createdByName,
        createdByPhone: createdByPhone,
        title: title,
        category: category,
        categoryRaw: categoryRaw,
        incidentDescription: incidentDescription,
        fineAmount: fineAmount,
        currency: currency,
        status: status,
        evidenceFiles: files,
        branchesMarketingApprovedBy: branchesMarketingApprovedBy,
        branchesMarketingApprovedAt: branchesMarketingApprovedAt,
        generalManagerApprovedBy: generalManagerApprovedBy,
        generalManagerApprovedAt: generalManagerApprovedAt,
        rejectionReason: rejectionReason,
        targetDelegateId: targetDelegateId,
        targetDelegateName: targetDelegateName,
        isRepeated: isRepeated,
        isConfidential: isConfidential,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        issuedAt: issuedAt,
        disputeReason: disputeReason,
        disputedAt: disputedAt,
        disputeResolution: disputeResolution,
        disputeResolutionReason: disputeResolutionReason,
        disputeResolvedByName: disputeResolvedByName,
        deductionMonth: deductionMonth,
      );

  /// TAS-365 (user decision 2026-11-27): the delegate may dispute within 3
  /// days of issue. Same number as DISPUTE_WINDOW_DAYS in the functions.
  static const int disputeWindowDays = 3;

  /// When the dispute window started: issuedAt, else the final approval,
  /// else creation (old docs). Same order as the server.
  DateTime get disputeWindowStart =>
      issuedAt ?? generalManagerApprovedAt ?? createdAt;

  /// The delegate already disputed this penalty once.
  bool get wasDisputed =>
      status == PenaltyStatus.disputed ||
      disputedAt != null ||
      (disputeResolution ?? '').isNotEmpty;

  /// The delegate can still dispute (the server checks again).
  bool canDisputeAt(DateTime now) =>
      (status == PenaltyStatus.issued ||
          status == PenaltyStatus.acknowledged) &&
      !wasDisputed &&
      now.isBefore(
        disputeWindowStart.add(const Duration(days: disputeWindowDays)),
      );

  @override
  List<Object?> get props => [
    penaltyId,
    companyId,
    companyName,
    organizationId,
    branchId,
    branchName,
    createdById,
    createdByName,
    createdByPhone,
    title,
    category,
    incidentDescription,
    fineAmount,
    currency,
    status,
    evidenceFiles,
    branchesMarketingApprovedBy,
    branchesMarketingApprovedAt,
    generalManagerApprovedBy,
    generalManagerApprovedAt,
    rejectionReason,
    targetDelegateId,
    targetDelegateName,
    isRepeated,
    isConfidential,
    createdAt,
    updatedAt,
    issuedAt,
    disputeReason,
    disputedAt,
    disputeResolution,
    disputeResolutionReason,
    disputeResolvedByName,
    deductionMonth,
  ];
}

/// Localized label for UI. [ViolationCategory.displayName] stays Arabic
/// because it is also used for search matching.
extension ViolationCategoryL10n on ViolationCategory {
  String localizedName(AppLocalizations l10n) {
    switch (this) {
      case ViolationCategory.unauthorizedPhotography:
        return l10n.catUnauthorizedPhoto;
      case ViolationCategory.dataMissing:
        return l10n.catDataMissing;
      case ViolationCategory.theft:
        return l10n.catTheftDamage;
      case ViolationCategory.protocolBreach:
        return l10n.catBranchRules;
      case ViolationCategory.lateArrival:
        return l10n.catLateArrival;
      case ViolationCategory.other:
        return l10n.catOther;
    }
  }
}

/// TAS-836: localized label for UI. [PenaltyStatus.displayName] stays Arabic
/// because the notification text and search use it. The Arabic labels are
/// the same text as [PenaltyStatus.displayName].
extension PenaltyStatusL10n on PenaltyStatus {
  String localizedName(AppLocalizations l10n) {
    switch (this) {
      case PenaltyStatus.pendingBranchesMarketing:
        return l10n.penaltyStatusLabelPendingBranchesMarketing;
      case PenaltyStatus.rejectedByBranchesMarketing:
        return l10n.penaltyStatusLabelRejectedByBranchesMarketing;
      case PenaltyStatus.pendingGeneralManager:
        return l10n.penaltyStatusLabelPendingGeneralManager;
      case PenaltyStatus.rejectedByGeneralManager:
        return l10n.penaltyStatusLabelRejectedByGeneralManager;
      case PenaltyStatus.issued:
        return l10n.penaltyStatusLabelIssued;
      case PenaltyStatus.acknowledged:
        return l10n.penaltyStatusLabelAcknowledged;
      case PenaltyStatus.deducted:
        return l10n.penaltyStatusLabelDeducted;
      case PenaltyStatus.disputed:
        return l10n.penaltyStatusLabelDisputed;
      case PenaltyStatus.cancelled:
        return l10n.penaltyStatusLabelCancelled;
    }
  }
}

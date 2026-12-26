import 'package:equatable/equatable.dart';

import '../../../../core/storage/storage_media.dart';

enum DelegateGender { male, female }

enum DelegatePosition { supervisor, promoter }

enum DelegateStatus { pending, approved, suspended, rejected, active }

enum DocumentKey {
  personalPhoto,
  nationalityId,
  authorizationLetter,
  insuranceLetter,
  healthCertificate,
  paymentReceipt,
  electronicPaymentReceipt,
}

enum DocumentStatus { pending, approved, rejected, notProvided }

enum UserRole {
  delegate,
  admin,
  superAdmin,
  marketing,
  marketingPromotion,
  organizationAdmin,
  technicalSupport,
  branchesMarketingManager,
  accountant,
  hr,
}

class Delegate extends Equatable {
  final String uid;
  final String firstName;
  final String middleName;
  final String lastName;
  final String fullName;
  final String nationalityID;
  final String motherName;
  final String city;
  final String phoneNumber;
  final DelegateGender gender;
  final DelegatePosition position;

  /// Null when the profile has no birth date (e.g. delegates added from the
  /// company web after TAS-898). Never fall back to "today" (TAS-899).
  final DateTime? birthDate;
  final String organizationUID;
  final String organizationName;
  final String companyUID;
  final String companyName;
  final DelegateStatus status;
  final String? statusReason;
  final String delegatePublicId;
  final List<String> allReceiptCodes;
  final DateTime createdAt;
  final String createdBy;
  final bool hasPendingUpdate;
  final bool isDeductedFromCompany;
  final bool isPrinted;
  final bool isProfileComplete;
  final String? latestRequestId;
  final int numberOfDocuments;
  final num paymentAmount;
  final String? receiptCode;
  final DateTime? updatedAt;
  final String? updatedBy;
  final int version;
  final List<DelegateDocument> documents;
  final UserRole role;
  final String? email;
  final String? boundDeviceId;
  final String? boundDeviceModel;
  final DateTime? deviceBoundAt;
  final bool isDeviceLocked;
  final String? supervisorName;
  final String? supervisorPhone;
  final String? supervisorUid;
  final List<String> allOrganizationNames;
  final String? originOrganizationName;
  final String? originOrganizationUID;
  final bool isExternal;
  final String? registeredVia;
  final bool isAnnualLeaveEnabled;
  final int annualLeaveQuota;

  const Delegate({
    required this.uid,
    required this.firstName,
    required this.middleName,
    required this.lastName,
    required this.fullName,
    required this.nationalityID,
    required this.motherName,
    required this.city,
    required this.phoneNumber,
    required this.gender,
    required this.position,
    required this.birthDate,
    required this.organizationUID,
    required this.organizationName,
    required this.companyUID,
    required this.companyName,
    required this.status,
    this.statusReason,
    required this.delegatePublicId,
    required this.allReceiptCodes,
    required this.createdAt,
    required this.createdBy,
    required this.hasPendingUpdate,
    required this.isDeductedFromCompany,
    required this.isPrinted,
    required this.isProfileComplete,
    this.latestRequestId,
    required this.numberOfDocuments,
    required this.paymentAmount,
    this.receiptCode,
    this.updatedAt,
    this.updatedBy,
    required this.version,
    required this.documents,
    this.role = UserRole.delegate,
    this.email,
    this.boundDeviceId,
    this.boundDeviceModel,
    this.deviceBoundAt,
    this.isDeviceLocked = false,
    this.supervisorName,
    this.supervisorPhone,
    this.supervisorUid,
    this.allOrganizationNames = const [],
    this.originOrganizationName,
    this.originOrganizationUID,
    this.isExternal = false,
    this.registeredVia,
    this.isAnnualLeaveEnabled = false,
    this.annualLeaveQuota = 21,
  });

  @override
  List<Object?> get props => [
    uid,
    firstName,
    middleName,
    lastName,
    fullName,
    nationalityID,
    motherName,
    city,
    phoneNumber,
    gender,
    position,
    birthDate,
    organizationUID,
    organizationName,
    companyUID,
    companyName,
    status,
    statusReason,
    delegatePublicId,
    allReceiptCodes,
    createdAt,
    createdBy,
    hasPendingUpdate,
    isDeductedFromCompany,
    isPrinted,
    isProfileComplete,
    latestRequestId,
    numberOfDocuments,
    paymentAmount,
    receiptCode,
    updatedAt,
    updatedBy,
    version,
    documents,
    role,
    email,
    boundDeviceId,
    boundDeviceModel,
    deviceBoundAt,
    isDeviceLocked,
    supervisorName,
    supervisorPhone,
    supervisorUid,
    allOrganizationNames,
    originOrganizationName,
    originOrganizationUID,
    isExternal,
    registeredVia,
    isAnnualLeaveEnabled,
    annualLeaveQuota,
  ];

  String? get personalPhotoUrl {
    try {
      final doc = documents.firstWhere(
        (d) =>
            d.documentKey == DocumentKey.personalPhoto &&
            d.displayUrl.isNotEmpty,
      );
      return doc.displayUrl;
    } catch (_) {
      return null;
    }
  }

  /// TAS-331: the photo value to copy into another document (attendance,
  /// requests): the legacy URL while one is stored, else the path. Copies
  /// keep working on app versions that only read URLs.
  String? get personalPhotoForCopy {
    for (final d in documents) {
      if (d.documentKey != DocumentKey.personalPhoto) continue;
      final url = d.documentURL.trim();
      final fresh = d.displayUrl;
      if (fresh.isEmpty) continue;
      return StorageMediaRef.isRemoteUrl(fresh) || url.isEmpty ? fresh : url;
    }
    return null;
  }
}

class DelegateDocument extends Equatable {
  final DocumentKey documentKey;
  final DocumentStatus documentStatus;
  final String documentURL;
  final String? rejectionReason;
  final DateTime? reviewedAt;
  final String? reviewedBy;
  final DateTime? uploadedAt;
  final String? receiptCode;
  final String? secondaryURL;

  /// TAS-331: Storage object paths written next to [documentURL] /
  /// [secondaryURL] (`documentPath` / `secondaryPath`). Display with
  /// [displayUrl] / [secondaryDisplayUrl], never the raw URL fields.
  final String? documentPath;
  final String? secondaryPath;

  const DelegateDocument({
    required this.documentKey,
    required this.documentStatus,
    required this.documentURL,
    this.rejectionReason,
    this.reviewedAt,
    this.reviewedBy,
    this.uploadedAt,
    this.receiptCode,
    this.secondaryURL,
    this.documentPath,
    this.secondaryPath,
  });

  /// Path or URL to show (path first, a newer URL wins over a stale path).
  String get displayUrl =>
      StorageMediaRef.pickFresh(path: documentPath, url: documentURL);

  /// Same for the second image (national ID back, S1 receipt...).
  String get secondaryDisplayUrl =>
      StorageMediaRef.pickFresh(path: secondaryPath, url: secondaryURL);

  @override
  List<Object?> get props => [
    documentKey,
    documentStatus,
    documentURL,
    rejectionReason,
    reviewedAt,
    reviewedBy,
    uploadedAt,
    receiptCode,
    secondaryURL,
    documentPath,
    secondaryPath,
  ];
}

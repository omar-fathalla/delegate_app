import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';

/// Who sends the request and where it goes.
class FathallaRequestContext {
  const FathallaRequestContext({
    required this.organizationUID,
    required this.organizationName,
    required this.companyUID,
    required this.companyName,
    required this.companyType,
    required this.staffUid,
    required this.staffName,
  });

  final String organizationUID;
  final String organizationName;
  final String companyUID;
  final String companyName;
  final String? companyType;
  final String staffUid;
  final String staffName;
}

/// The `documents` list: always the seven papers in order (the website's
/// delegate-file-uploader.service.ts). [urls]: download URL per uploaded paper.
List<Map<String, dynamic>> fathallaDocuments(
  FathallaPapers papers,
  Map<FathallaPaper, String> urls,
  Timestamp now,
) => [
  for (final p in FathallaPaper.values)
    {
      'documentKey': p.key,
      'documentStatus': urls[p] != null
          ? 'pending'
          : p == FathallaPaper.paymentReceipt && papers.deductedFromCompany
          ? 'approved'
          : 'not_provided',
      if (urls[p] case final url?) ...{
        'documentURL': url,
        'uploadedAt': now,
        if (p.hasVariant)
          'variant': papers.files[p]!.secondOption
              ? p.variants.$2
              : p.variants.$1,
      },
      'receiptCode': ?papers.codeOf(p),
    },
];

/// The two documents of a «create» request, field by field the same as the
/// website's `newDelegateRequest$`, so the base chain's admin reviews both the
/// same way. One difference: no `delegatePublicId`. The website gets it from
/// a callable supervisors may not call; the server gives the delegate a code
/// when it becomes active (enforceSingleDelegatePublicId), and one who already
/// has a code keeps it. [existing]: TAS-1193, see [kFathallaExistingDelegate].
({Map<String, dynamic> delegate, Map<String, dynamic> request})
fathallaCreateDocs({
  required FathallaRequestContext ctx,
  required FathallaPersonalInfo info,
  required FathallaPapers papers,
  required Map<FathallaPaper, String> urls,
  required String delegateUid,
  required String requestUid,
  required Timestamp now,
  bool existing = false,
}) {
  final documents = fathallaDocuments(papers, urls, now);
  final receiptCode = papers.codeOf(FathallaPaper.paymentReceipt);
  final org = fathallaName(ctx.organizationName);
  final company = fathallaName(ctx.companyName);
  final stamp = FieldValue.serverTimestamp();
  return (
    delegate: {
      'uid': delegateUid,
      'status': 'pending',
      'statusReason': 'create',
      'hasPendingUpdate': false,
      'version': 0,
      'firstName': fathallaName(info.firstName),
      'middleName': fathallaName(info.middleName),
      'lastName': fathallaName(info.lastName),
      'fullName': info.fullName,
      'motherName': fathallaName(info.motherName),
      'nationalityID': info.cleanNationalId,
      'phoneNumber': info.cleanPhone,
      'gender': info.gender,
      'city': info.city,
      'position': 'Promoter',
      'documents': documents,
      'isProfileComplete': false,
      'paymentAmount': fathallaDelegatePrice(ctx.companyType),
      'isDeductedFromCompany': papers.deductedFromCompany,
      'receiptCode': ?receiptCode,
      'numberOfDocuments': documents
          .where((d) => d['documentStatus'] != 'not_provided')
          .length,
      'allReceiptCodes': papers.codes,
      'companyType': ?ctx.companyType,
      'organizationUID': ctx.organizationUID,
      'organizationName': org,
      'companyUID': ctx.companyUID,
      'companyName': company,
      'createdBy': ctx.staffUid,
      'updatedBy': ctx.staffUid,
      'createdAt': stamp,
      'updatedAt': stamp,
      'isPrinted': false,
      'latestRequestId': requestUid,
      if (existing) kFathallaExistingDelegate: true,
    },
    request: {
      'uid': requestUid,
      'actionType': 'create',
      'status': 'pending',
      'targetDelegateId': delegateUid,
      'targetDelegateName': info.fullName,
      'companyUID': ctx.companyUID,
      'companyName': company,
      'organizationUID': ctx.organizationUID,
      'organizationName': org,
      'requestedBy': ctx.staffUid,
      'requestedByName': fathallaName(ctx.staffName),
      'requestedAt': stamp,
      'createdAt': stamp,
      'updatedAt': stamp,
    },
  );
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';

/// TAS-1191: the documents of every request on a delegate that is already in
/// the base chain, field by field the same as the website's
/// delegate-request.service.ts.

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

/// The fields all requests share; [delegate] is the base-chain copy.
Map<String, dynamic> fathallaRequestHeader({
  required FathallaRequestContext ctx,
  required String requestUid,
  required FathallaAction action,
  required String delegateUid,
  required Map<String, dynamic> delegate,
}) {
  final stamp = FieldValue.serverTimestamp();
  return {
    'uid': requestUid,
    'actionType': action.key,
    'status': 'pending',
    'targetDelegateId': delegateUid,
    'targetDelegateName': fathallaName(_text(delegate['fullName'])),
    'delegatePublicId': ?_text(delegate['delegatePublicId']),
    'companyUID': ctx.companyUID,
    'companyName': fathallaName(
      _text(delegate['companyName']) ?? ctx.companyName,
    ),
    'organizationUID': ctx.organizationUID,
    'organizationName': fathallaName(
      _text(delegate['organizationName']) ?? ctx.organizationName,
    ),
    'requestedBy': ctx.staffUid,
    'requestedByName': fathallaName(ctx.staffName),
    'requestedAt': stamp,
    'createdAt': stamp,
    'updatedAt': stamp,
  };
}

/// What an open request writes on the delegate, never its status.
Map<String, dynamic> fathallaDelegateFlag({
  required FathallaAction action,
  required String requestUid,
  required String staffUid,
}) => {
  'pendingAction': ?action.pendingAction,
  if (action == FathallaAction.update) 'hasPendingUpdate': true,
  'latestRequestId': requestUid,
  'updatedAt': FieldValue.serverTimestamp(),
  'updatedBy': staffUid,
};

/// The changed details, names lower-cased like the website.
Map<String, dynamic> fathallaChangedInfo(
  FathallaEditBase base,
  FathallaPersonalInfo info,
) {
  final next = {
    'firstName': fathallaName(info.firstName),
    'middleName': fathallaName(info.middleName),
    'lastName': fathallaName(info.lastName),
    'motherName': fathallaName(info.motherName),
    'nationalityID': info.cleanNationalId,
    'phoneNumber': info.cleanPhone,
    'gender': info.gender,
    'city': info.city,
  };
  final was = base.info;
  final old = {
    'firstName': fathallaName(was.firstName),
    'middleName': fathallaName(was.middleName),
    'lastName': fathallaName(was.lastName),
    'motherName': fathallaName(was.motherName),
    'nationalityID': was.cleanNationalId,
    'phoneNumber': was.cleanPhone,
    'gender': was.gender,
    'city': was.city,
  };
  return {
    for (final e in next.entries)
      if (e.value != old[e.key]) e.key: e.value,
  };
}

/// The receipt numbers that differ from the stored ones.
Map<FathallaPaper, String> fathallaChangedCodes(
  FathallaEditBase base,
  FathallaEdit edit,
) => {
  for (final MapEntry(key: p, value: c) in edit.codes.entries)
    if (c != base.code(p)) p: c,
};

/// [edit] on top of [fresh], the delegate as it is on the server now: a field
/// or a number the person did not touch takes the value of [fresh], so an old
/// form never asks to put an older value back.
FathallaEdit fathallaEditOnto(FathallaEdit edit, FathallaEditBase fresh) {
  final mine = fathallaChangedInfo(edit.opened, edit.info);
  final typed = edit.info;
  final now = fresh.info;
  String pick(String key, String a, String b) => mine.containsKey(key) ? a : b;
  return FathallaEdit(
    opened: fresh,
    info: FathallaPersonalInfo(
      firstName: pick('firstName', typed.firstName, now.firstName),
      middleName: pick('middleName', typed.middleName, now.middleName),
      lastName: pick('lastName', typed.lastName, now.lastName),
      motherName: pick('motherName', typed.motherName, now.motherName),
      nationalId: pick('nationalityID', typed.nationalId, now.nationalId),
      phone: pick('phoneNumber', typed.phone, now.phone),
      gender: pick('gender', typed.gender, now.gender),
      city: pick('city', typed.city, now.city),
    ),
    files: edit.files,
    codes: {
      for (final MapEntry(key: p, value: c) in edit.codes.entries)
        if (c != cleanReceiptCode(edit.opened.code(p))) p: c,
    },
  );
}

bool fathallaHasChanges(FathallaEditBase base, FathallaEdit edit) =>
    edit.files.isNotEmpty ||
    fathallaChangedInfo(base, edit.info).isNotEmpty ||
    fathallaChangedCodes(base, edit).isNotEmpty;

/// `requestedData` of an update: only what changes. [urls]: the new files on
/// staging. On a request sent back, what it already asked for stays.
Map<String, dynamic> fathallaRequestedData({
  required FathallaEditBase base,
  required FathallaEdit edit,
  required Map<FathallaPaper, String> urls,
}) {
  final codes = fathallaChangedCodes(base, edit);
  final info = fathallaChangedInfo(base, edit.info);
  final papers = <String, dynamic>{};
  for (final p in FathallaPaper.values) {
    final url = urls[p];
    if (url == null && codes[p] == null) continue;
    papers[p.key] = switch (p) {
      // The receipts carry their number; without a new file the server keeps
      // the stored one.
      FathallaPaper.paymentReceipt || FathallaPaper.electronicReceipt => {
        ...switch (base.requested[p.key]) {
          final Map m => Map<String, dynamic>.from(m),
          _ => const <String, dynamic>{},
        },
        p.key: ?url,
        'receiptCode': ?(codes[p] ?? _text(base.code(p))),
      },
      _ when p.hasVariant && edit.files[p]!.secondOption => {
        'certificateReceipt': url,
        p == FathallaPaper.insurance ? 'isS1' : 'isHolder': true,
      },
      _ => url,
    };
  }
  final merged = <String, dynamic>{
    ...base.requested,
    ...info,
    'receiptCode': ?codes[FathallaPaper.paymentReceipt],
    ...papers,
  };
  if (base.requested.isNotEmpty &&
      ['firstName', 'middleName', 'lastName'].any(info.containsKey)) {
    merged['fullName'] = edit.info.fullName;
  }
  final old = <String, dynamic>{
    if (base.requested['oldDocumentUrls'] case final Map m)
      ...Map<String, dynamic>.from(m),
    for (final p in urls.keys)
      p.key:
          ?(_text(base.documents[p.key]?['documentURL']) ??
          _text(base.documents[p.key]?['documentPath'])),
  };
  if (old.isNotEmpty) merged['oldDocumentUrls'] = old;
  if (urls.isNotEmpty || codes.isNotEmpty) {
    merged['isDeductedFromCompany'] = base.deductedFromCompany;
    final amount = base.delegate['paymentAmount'];
    if (amount is num) merged['paymentAmount'] = amount;
  }
  final all = fathallaAllCodes(base, merged);
  if (all.isNotEmpty) merged['allReceiptCodes'] = all;
  return merged;
}

/// Every receipt number of the delegate once [requested] is applied.
List<String> fathallaAllCodes(
  FathallaEditBase base,
  Map<String, dynamic> requested,
) => {
  ?_text(requested['receiptCode'] ?? base.delegate['receiptCode']),
  for (final MapEntry(key: key, value: doc) in base.documents.entries)
    ?_text(
      requested.containsKey(key)
          ? (requested[key] is Map ? requested[key]['receiptCode'] : null)
          : doc['receiptCode'],
    ),
}.toList();

/// The snapshot the admin compares the update with.
Map<String, dynamic> fathallaOriginalData(Map<String, dynamic> d) => {
  for (final k in [
    'firstName', 'middleName', 'lastName', 'fullName', 'motherName', //
    'nationalityID', 'phoneNumber', 'gender', 'city', 'position',
    'birthDate', 'paymentAmount', 'receiptCode', 'status',
  ])
    k: ?d[k],
  'isDeductedFromCompany': d['isDeductedFromCompany'] ?? false,
  'statusReason': _text(d['statusReason']),
  'documents': [
    for (final doc in fathallaStoredDocuments(d))
      {
        'documentKey': doc['documentKey'],
        for (final k in [
          'documentURL', 'secondaryURL', 'documentPath', 'secondaryPath', //
          'receiptCode',
        ])
          k: ?_text(doc[k]),
      },
  ],
};

/// The input of `resubmitCreateRequest`: the whole delegate again, with the
/// new files in place of the old ones. A document whose file did not change
/// goes back as it is, `variant` included: the server drops it otherwise.
Map<String, dynamic> fathallaResubmitInput({
  required FathallaRequest request,
  required FathallaEditBase base,
  required FathallaEdit edit,
  required Map<FathallaPaper, String> urls,
}) {
  final info = edit.info;
  final birth = base.delegate['birthDate'];
  final amount = base.delegate['paymentAmount'];
  return {
    'organizationUID': request.organizationUID,
    'companyUID': request.companyUID,
    'requestUID': request.id,
    'firstName': fathallaName(info.firstName),
    'middleName': fathallaName(info.middleName),
    'lastName': fathallaName(info.lastName),
    'motherName': fathallaName(info.motherName),
    'nationalityID': info.cleanNationalId,
    'phoneNumber': info.cleanPhone,
    'gender': info.gender,
    'city': info.city,
    'position': 'Promoter',
    if (birth is Timestamp) 'birthDateMs': birth.millisecondsSinceEpoch,
    'paymentAmount': amount is num ? amount : null,
    'receiptCode': base.deductedFromCompany
        ? ''
        : edit.codes[FathallaPaper.paymentReceipt] ??
              base.code(FathallaPaper.paymentReceipt),
    'documents': [
      for (final p in FathallaPaper.values)
        if (urls[p] case final url?)
          {
            'documentKey': p.key,
            'documentURL': url,
            'receiptCode': ?(edit.codes[p] ?? _text(base.code(p))),
            if (p.hasVariant)
              'variant': edit.files[p]!.secondOption
                  ? p.variants.$2
                  : p.variants.$1,
          }
        else if (base.documents[p.key] case final doc?)
          {
            'documentKey': p.key,
            for (final k in [
              'documentURL', 'secondaryURL', 'documentPath', //
              'secondaryPath', 'receiptCode', 'variant',
            ])
              k: ?_text(doc[k]),
            'receiptCode': ?edit.codes[p],
          },
    ],
  };
}

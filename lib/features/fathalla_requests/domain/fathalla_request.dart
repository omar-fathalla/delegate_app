import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';

/// TAS-1191: the requests a company sends to the base chain's admin, with the
/// website's `actionType` spelling.
enum FathallaAction {
  create('create'),
  update('update'),
  suspend('suspend'),
  activate('activate'),
  delete('delete'),
  newCard('new_id'),
  lostCard('lost_id');

  const FathallaAction(this.key);
  final String key;

  /// The delegate's `pendingAction` while the request is open; the two card
  /// requests leave the delegate as it is.
  String? get pendingAction => switch (this) {
    update || suspend || activate || delete => key,
    _ => null,
  };

  /// «عدّل وابعت تاني» exists for these.
  bool get canBeFixed => this == create || this == update || this == lostCard;
}

enum FathallaRequestStatus {
  pending('pending'),
  actionRequired('action_required'),
  approved('approved'),
  rejected('rejected'),
  cancelled('cancelled');

  const FathallaRequestStatus(this.key);
  final String key;

  bool get isOpen => this == pending || this == actionRequired;
}

/// The lost-card replacement always costs this much.
const kFathallaLostCardFee = 100;

String _s(Object? v) => v is String ? v.trim() : '';

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};

/// One stored document of the website's `documents` list.
List<Map<String, dynamic>> fathallaStoredDocuments(
  Map<String, dynamic>? delegate,
) {
  final list = delegate?['documents'];
  return [
    if (list is List)
      for (final d in list)
        if (d is Map && _s(d['documentKey']).isNotEmpty)
          Map<String, dynamic>.from(d),
  ];
}

/// Whether [delegate] (its base-chain copy) was sent through the papers form.
/// The general approval writes a `documents` list too, and the automatic link
/// copies it, so the list alone is not enough: a copy the app's own
/// registration made says so, and keeps the general requests.
bool isFathallaPapersDelegate(Map<String, dynamic>? delegate) =>
    fathallaStoredDocuments(delegate).isNotEmpty &&
    delegate!['autoLinked'] != true &&
    _s(delegate['registeredVia']).isEmpty &&
    _s(delegate['approvedRequestId']).isEmpty;

/// TAS-1193: written on the base-chain copy of a delegate who already worked in
/// the company's other chains when the papers were sent, with the same uid.
/// Such a delegate has two kinds of requests (the base chain's and the general
/// ones), and one ID and mobile for all the copies.
const kFathallaExistingDelegate = 'existingDelegate';

bool isFathallaExistingDelegate(Map<String, dynamic>? delegate) =>
    delegate?[kFathallaExistingDelegate] == true;

/// The papers form filled from a delegate's copy in another chain, which may
/// have the app's own field names.
FathallaPersonalInfo fathallaInfoOfGeneral(Map<String, dynamic> d) {
  String first(List<String> keys) => keys
      .map((k) => _s(d[k]))
      .firstWhere((v) => v.isNotEmpty, orElse: () => '');
  final city = first(['city']);
  return FathallaPersonalInfo(
    firstName: first(['firstName']),
    middleName: first(['middleName', 'secondName']),
    lastName: first(['lastName', 'thirdName']),
    motherName: first(['motherName']),
    nationalId: first(['nationalityID', 'nationalId']),
    phone: first(['phoneNumber', 'phone']),
    gender: first(['gender']).toLowerCase() == 'female' ? 'Female' : 'Male',
    city: kFathallaCities.contains(city) ? city : '',
  );
}

/// How long the base chain's clean-up after a removed copy is given before the
/// same uid is sent again: it deletes the papers and the requests of the uid,
/// new ones too (onDeleteDelegate on the website).
const kFathallaCleanUpTime = Duration(minutes: 10);

/// What the delegate's base-chain copy allows, as on the website.
List<FathallaAction> fathallaDelegateActions(Map<String, dynamic>? delegate) {
  if (!isFathallaPapersDelegate(delegate)) return const [];
  return switch (_s(delegate!['status']).toLowerCase()) {
    'active' => [
      FathallaAction.update,
      if (delegate['isPrinted'] != true) FathallaAction.newCard,
      FathallaAction.lostCard,
      FathallaAction.suspend,
      FathallaAction.delete,
    ],
    'suspended' => const [
      FathallaAction.update,
      FathallaAction.activate,
      FathallaAction.delete,
    ],
    'pending' => const [FathallaAction.delete],
    _ => const [FathallaAction.update, FathallaAction.delete],
  };
}

class FathallaRequest {
  FathallaRequest(this.id, this.data);

  final String id;
  final Map<String, dynamic> data;

  /// Null for a type or a status this app version does not know.
  late final FathallaAction? action = FathallaAction.values
      .where((a) => a.key == _s(data['actionType']))
      .firstOrNull;
  late final FathallaRequestStatus? status = FathallaRequestStatus.values
      .where((s) => s.key == _s(data['status']))
      .firstOrNull;

  String get organizationUID => _s(data['organizationUID']);
  String get companyUID => _s(data['companyUID']);
  String get delegateUid => _s(data['targetDelegateId']);
  String get delegateName => _s(data['targetDelegateName']);
  String get delegatePublicId => _s(data['delegatePublicId']);
  Map<String, dynamic> get requestedData => _map(data['requestedData']);

  bool get isOpen => status?.isOpen ?? false;
  bool get needsFix =>
      status == FathallaRequestStatus.actionRequired &&
      (action?.canBeFixed ?? false);

  DateTime? get updatedAt {
    final t = data['updatedAt'] ?? data['createdAt'];
    return t is Timestamp ? t.toDate() : null;
  }

  /// Whether this request took the delegate's base-chain copy away less than
  /// [kFathallaCleanUpTime] before [now]. The clean-up removes the closed
  /// requests itself, all but an approved delete.
  bool removedCopyJustNow(DateTime now) {
    final removed = switch (status) {
      FathallaRequestStatus.approved => action == FathallaAction.delete,
      FathallaRequestStatus.rejected ||
      FathallaRequestStatus.cancelled => action == FathallaAction.create,
      _ => false,
    };
    if (!removed) return false;
    final times = [
      for (final k in ['updatedAt', 'reviewedAt'])
        if (data[k] case final Timestamp t) t.toDate(),
    ];
    // No time yet: it was written this moment.
    return times.isEmpty ||
        times.any((t) => now.difference(t) < kFathallaCleanUpTime);
  }

  /// The papers the admin refused, with the reason (may be empty).
  late final Map<FathallaPaper, String> rejectedPapers = {
    if (_map(data['review'])['documents'] case final List docs)
      for (final d in docs)
        if (d is Map && d['status'] == 'rejected')
          for (final p in FathallaPaper.values)
            if (p.key == d['documentKey']) p: _s(d['reason']),
  };

  /// The admin's words: the general reason, else the reasons of the papers.
  String get reason {
    final general = _s(data['rejectionReason']);
    if (general.isNotEmpty) return general;
    return rejectedPapers.values.where((r) => r.isNotEmpty).toSet().join('، ');
  }

  /// [query] in the name or the delegate's code.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return q.isEmpty ||
        delegateName.toLowerCase().contains(q) ||
        delegatePublicId.toLowerCase().contains(q);
  }
}

/// The order of the tab: what waits for the supervisor first, then newest.
List<FathallaRequest> sortFathallaRequests(Iterable<FathallaRequest> all) {
  final epoch = DateTime(2000);
  return all.toList()..sort((a, b) {
    int first(FathallaRequest r) =>
        r.status == FathallaRequestStatus.actionRequired ? 0 : 1;
    final byState = first(a).compareTo(first(b));
    return byState != 0
        ? byState
        // A write still on its way has no server time yet: it is the newest.
        : (b.updatedAt ?? (b.isOpen ? DateTime(9999) : epoch)).compareTo(
            a.updatedAt ?? (a.isOpen ? DateTime(9999) : epoch),
          );
  });
}

/// What the edit screen changes on a delegate that is already in the base
/// chain, or on a request sent back for changes.
class FathallaEdit {
  const FathallaEdit({
    required this.opened,
    required this.info,
    this.files = const {},
    this.codes = const {},
  });

  /// What the form was filled from. The delegate may have changed on the
  /// server since then; only what differs from this is the person's edit.
  final FathallaEditBase opened;

  /// All the details as they are on the form, changed or not.
  final FathallaPersonalInfo info;

  /// New files only.
  final Map<FathallaPaper, FathallaPaperFile> files;

  /// The clean receipt numbers on the form, changed or not.
  final Map<FathallaPaper, String> codes;
}

/// The delegate as the edit screen opens it: the stored copy, with what an
/// open update request already asked for on top.
class FathallaEditBase {
  FathallaEditBase(this.delegate, [this.requested = const {}]);

  final Map<String, dynamic> delegate;
  final Map<String, dynamic> requested;

  late final Map<String, Map<String, dynamic>> documents = {
    for (final d in fathallaStoredDocuments(delegate)) _s(d['documentKey']): d,
  };

  bool get deductedFromCompany => delegate['isDeductedFromCompany'] == true;

  String field(String key) => _s(requested[key] ?? delegate[key]);

  /// The website keeps an app-written phone in `phone` too.
  FathallaPersonalInfo get info => FathallaPersonalInfo(
    firstName: field('firstName'),
    middleName: field('middleName'),
    lastName: field('lastName'),
    motherName: field('motherName'),
    nationalId: field('nationalityID'),
    phone: field('phoneNumber'),
    gender: field('gender') == 'Female' ? 'Female' : 'Male',
    city: field('city'),
  );

  bool hasFile(FathallaPaper p) {
    final asked = requested[p.key];
    if (asked is String && asked.isNotEmpty) return true;
    if (asked is Map &&
        [
          'certificateReceipt',
          'paymentReceipt',
          'electronicPaymentReceipt',
        ].any((k) => _s(asked[k]).isNotEmpty)) {
      return true;
    }
    final d = documents[p.key];
    return d != null &&
        [
          'documentURL',
          'documentPath',
          'secondaryURL',
          'secondaryPath',
        ].any((k) => _s(d[k]).isNotEmpty);
  }

  /// The number on a receipt, or an empty text.
  String code(FathallaPaper p) {
    if (!p.hasCode) return '';
    final asked = requested[p.key];
    if (asked is Map && _s(asked['receiptCode']).isNotEmpty) {
      return _s(asked['receiptCode']);
    }
    if (p == FathallaPaper.paymentReceipt) {
      final main = field('receiptCode');
      if (main.isNotEmpty) return main;
    }
    return _s(documents[p.key]?['receiptCode']);
  }
}

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:image_picker/image_picker.dart' show XFile;

/// Fake data only (TAS-1190). Matches test/fixtures/fathalla_create_request.json.
const fakeIds = FathallaRequestIds(
  request: 'seed-fake-r1190',
  delegate: 'seed-fake-d1190',
);

const fakeInfo = FathallaPersonalInfo(
  firstName: ' أحمد ',
  middleName: 'Fake',
  lastName: 'علي',
  motherName: 'منى إبراهيم',
  nationalId: '٢٩٩٠١٠١٠١٠٠٠٠٠',
  phone: '01000001190',
  city: 'الإسكندرية',
);

const fakeContext = FathallaRequestContext(
  organizationUID: 'base',
  organizationName: 'Fathalla Fake',
  companyUID: 'co1',
  companyName: 'Fake Co',
  companyType: 'Product',
  staffUid: 'sup',
  staffName: 'Fake Supervisor',
);

final fakeSupervisor = Delegate(
  uid: 'sup',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Supervisor',
  fullName: 'Fake Supervisor',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'other',
  organizationName: 'Fake Org',
  companyUID: 'co1',
  companyName: 'Fake Co',
  status: DelegateStatus.approved,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'test',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.admin,
);

FathallaPaperFile fakeFile(String name, {bool second = false}) =>
    FathallaPaperFile(
      file: XFile.fromData(Uint8List.fromList([1, 2, 3]), name: name),
      name: name,
      secondOption: second,
    );

FathallaPapers fakePapers() => FathallaPapers(
  files: {
    FathallaPaper.personalPhoto: fakeFile('photo.jpg'),
    FathallaPaper.nationalId: fakeFile('id.pdf'),
    FathallaPaper.insurance: fakeFile('s1.png', second: true),
    FathallaPaper.health: fakeFile('health.jpg'),
    FathallaPaper.paymentReceipt: fakeFile('pay.jpg'),
    FathallaPaper.electronicReceipt: fakeFile('epay.jpg'),
  },
  receiptCode: '١١٩٠١',
  electronicCode: '11902',
);

class FakeFileStore implements FathallaFileStore {
  FakeFileStore({this.failOn, this.onUpload});

  /// A part of the path whose upload fails.
  final String? failOn;
  final Future<void> Function()? onUpload;
  final stored = <String, String>{};
  final deleted = <String>[];

  @override
  Future<String> upload(String path, Uint8List bytes, String type) async {
    await onUpload?.call();
    if (failOn != null && path.contains(failOn!)) throw StateError('offline');
    stored[path] = type;
    // staging/requests/{id}/{key}/… or …/delegates/{uid}/{key}/…
    return 'https://fake/${path.split('/')[path.startsWith('staging/') ? 3 : 6]}';
  }

  @override
  Future<void> delete(String path) async {
    stored.remove(path);
    deleted.add(path);
  }
}

/// Everything goes to [_db]; a batch is refused like the rules do, or hangs
/// like a phone that lost its connection.
class RefusingFirestore extends Fake implements FirebaseFirestore {
  RefusingFirestore(this._db, {this.hang = false, this.queued});

  final FakeFirebaseFirestore _db;
  final bool hang;

  /// The path of a document that only this phone has so far.
  final String? queued;

  @override
  DocumentReference<Map<String, dynamic>> doc(String path) =>
      queued != null && queued!.startsWith(path)
      ? _QueuedRef(_db.doc(path), queued!)
      : _db.doc(path);

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _db.collection(path);

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> handler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) => _db.runTransaction(handler);

  @override
  WriteBatch batch() => _RefusingBatch(hang);
}

class _RefusingBatch extends Fake implements WriteBatch {
  _RefusingBatch(this.hang);

  final bool hang;

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {}

  @override
  void update<T>(DocumentReference<T> document, T data) {}

  @override
  void delete(DocumentReference document) {}

  @override
  Future<void> commit() => hang
      ? Future<void>.delayed(const Duration(seconds: 2))
      : Future.error(
          FirebaseException(plugin: 'firestore', code: 'permission-denied'),
        );
}

// ignore: subtype_of_sealed_class
class _QueuedRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _QueuedRef(this._ref, this._queued);

  final DocumentReference<Map<String, dynamic>> _ref;
  final String _queued;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _QueuedCollection(_ref.collection(path), _queued);

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async {
    final snap = await _ref.get();
    return _ref.path == _queued ? _QueuedSnapshot() : snap;
  }
}

// ignore: subtype_of_sealed_class
class _QueuedCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _QueuedCollection(this._collection, this._queued);

  final CollectionReference<Map<String, dynamic>> _collection;
  final String _queued;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _QueuedRef(_collection.doc(path), _queued);
}

// ignore: subtype_of_sealed_class
class _QueuedSnapshot extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  @override
  bool get exists => true;

  @override
  SnapshotMetadata get metadata => _QueuedMetadata();
}

class _QueuedMetadata extends Fake implements SnapshotMetadata {
  @override
  bool get hasPendingWrites => true;
}

/// Everything goes to [db]; the transaction that writes a request goes through
/// [onRequest] (the one before it reserves the receipt codes). Counts batches.
class RacingFirestore extends Fake implements FirebaseFirestore {
  RacingFirestore(this.db, this.onRequest);

  final FakeFirebaseFirestore db;

  /// Gets the real run; what it throws or never answers is the outcome.
  Future<void> Function(Future<void> Function() run) onRequest;
  int transactions = 0;
  int batches = 0;

  @override
  DocumentReference<Map<String, dynamic>> doc(String path) => db.doc(path);

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      db.collection(path);

  @override
  Query<Map<String, dynamic>> collectionGroup(String path) =>
      db.collectionGroup(path);

  @override
  WriteBatch batch() {
    batches++;
    return db.batch();
  }

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> handler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    transactions++;
    if (transactions.isOdd) return db.runTransaction(handler);
    late T result;
    await onRequest(() async => result = await db.runTransaction(handler));
    return result;
  }
}

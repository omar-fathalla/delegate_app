import 'dart:typed_data';

import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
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

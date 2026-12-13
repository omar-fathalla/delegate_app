import 'dart:async';
import 'dart:io';

import 'package:delegate_app/core/storage/storage_media.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/services/sync_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockStorage extends Mock implements FirebaseStorage {}

class _MockRef extends Mock implements Reference {}

class _MockMeta extends Mock implements FullMetadata {}

/// TAS-554 review (minor 1): two tries of the same photo running at once in
/// one isolate share one upload instead of uploading the object twice.
void main() {
  setUpAll(() {
    registerFallbackValue(File('fallback.jpg'));
    registerFallbackValue(SettableMetadata());
  });
  setUp(() => LegacyStorageUrls.debugOverride = false);
  tearDown(() => LegacyStorageUrls.debugOverride = null);

  test(
    'same photo id at the same time: one upload, both get the result',
    () async {
      final storage = _MockStorage();
      final root = _MockRef();
      final ref = _MockRef();
      final meta = _MockMeta();
      final gate = Completer<FullMetadata>();
      var metadataReads = 0;
      when(() => storage.ref()).thenReturn(root);
      when(() => root.child(any())).thenReturn(ref);
      when(
        () => ref.fullPath,
      ).thenReturn('organizations/o/companies/c/permissions/p/photo_d_x.jpg');
      when(() => meta.customMetadata).thenReturn({'delegateUid': 'd'});
      when(() => meta.size).thenReturn(10);
      when(() => ref.getMetadata()).thenAnswer((_) {
        metadataReads++;
        return gate.future;
      });
      final db = FakeFirebaseFirestore();
      final ds = PhotoPermissionRemoteDataSourceImpl(
        firestore: db,
        storage: storage,
      );

      Future<dynamic> send() => ds.uploadPhoto(
        organizationUID: 'o',
        companyUID: 'c',
        permissionId: 'p',
        branchId: 'b',
        branchName: 'B',
        delegateUID: 'd',
        delegateName: 'D',
        imageFile: File('x.jpg'),
        comment: '',
        latitude: 0,
        longitude: 0,
        capturedAt: DateTime.utc(2026, 11, 29, 21),
        timeTrusted: true,
        watermarkFailed: false,
        photoId: 'x',
      );

      final first = send();
      final second = send();
      expect(PhotoPermissionRemoteDataSourceImpl.inFlightCount, 1);
      gate.complete(meta);
      final results = await Future.wait([first, second]);
      expect(metadataReads, 1, reason: 'the second try joined the first');
      expect(identical(results[0], results[1]), isTrue);
      expect(
        PhotoPermissionRemoteDataSourceImpl.inFlightCount,
        0,
        reason: 'cleared when done',
      );
      final docs = await db
          .collection(
            'organizations/o/companies/c/photo_permissions/p/captured_photos',
          )
          .get();
      expect(docs.docs.map((d) => d.id), ['x']);
    },
  );

  // TAS-641: the whole chain. A stuck "already uploaded?" read ends the try
  // (canceled, not counted), the photo id is free again, and the next try
  // finds the object and only writes the doc (no second upload).
  test('stuck metadata read ends the try; the next try starts over', () async {
    PhotoPermissionRemoteDataSourceImpl.metadataCap = const Duration(
      milliseconds: 30,
    );
    addTearDown(
      () => PhotoPermissionRemoteDataSourceImpl.metadataCap = kPhotoMetadataCap,
    );
    final storage = _MockStorage();
    final root = _MockRef();
    final ref = _MockRef();
    final meta = _MockMeta();
    when(() => storage.ref()).thenReturn(root);
    when(() => root.child(any())).thenReturn(ref);
    when(
      () => ref.fullPath,
    ).thenReturn('organizations/o/companies/c/permissions/p/photo_d_y.jpg');
    when(() => meta.customMetadata).thenReturn({'delegateUid': 'd'});
    when(() => meta.size).thenReturn(10);
    when(
      () => ref.getMetadata(),
    ).thenAnswer((_) => Completer<FullMetadata>().future);
    final db = FakeFirebaseFirestore();
    final ds = PhotoPermissionRemoteDataSourceImpl(
      firestore: db,
      storage: storage,
    );
    Future<dynamic> send() => ds.uploadPhoto(
      organizationUID: 'o',
      companyUID: 'c',
      permissionId: 'p',
      branchId: 'b',
      branchName: 'B',
      delegateUID: 'd',
      delegateName: 'D',
      imageFile: File('y.jpg'),
      comment: '',
      latitude: 0,
      longitude: 0,
      capturedAt: DateTime.utc(2026, 11, 30, 3),
      timeTrusted: true,
      watermarkFailed: false,
      photoId: 'y',
    );

    await expectLater(
      send(),
      throwsA(
        isA<CodedServerFailure>().having((f) => f.code, 'code', 'canceled'),
      ),
    );
    expect(
      PhotoPermissionRemoteDataSourceImpl.inFlightCount,
      0,
      reason: 'the id is free again',
    );
    expect(
      photoSyncErrorCounts(const CodedServerFailure('m', 'canceled')),
      isFalse,
    );

    // The object did reach Storage: the next try sees it and writes the doc only.
    when(() => ref.getMetadata()).thenAnswer((_) async => meta);
    await send();
    verifyNever(() => ref.putFile(any(), any()));
    final docs = await db
        .collection(
          'organizations/o/companies/c/photo_permissions/p/captured_photos',
        )
        .get();
    expect(docs.docs.map((d) => d.id), ['y']);
  });
}

import 'dart:async';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-554: one fixed id per photo, so a retry never makes a second Storage
/// object or a second captured_photos doc.
void main() {
  // storage.rules nameOwnedBySelf: photo_<uid>_<token>, no `_` in the token.
  final ownedName = RegExp(r'^photo_del-1_[^_]+\.jpg$');

  test('new ids are uuid v4, unique, and have no underscore', () {
    final ids = List.generate(50, (_) => newCapturedPhotoId());
    expect(ids.toSet(), hasLength(50));
    for (final id in ids) {
      expect(
        id,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(id.contains('_'), isFalse);
    }
  });

  test('the file name is the same on every try and matches storage.rules', () {
    final id = newCapturedPhotoId();
    final a = capturedPhotoFileName('del-1', id);
    expect(a, capturedPhotoFileName('del-1', id));
    expect(a, matches(ownedName));
  });

  group('capturedPhotoAlreadyWritten', () {
    late FakeFirebaseFirestore db;
    const path = 'organizations/o/companies/c/permissions/p/photo_del-1_x.jpg';

    setUp(() => db = FakeFirebaseFirestore());

    DocumentRefT ref() => db.collection('captured_photos').doc('x');

    test(
      'true when an earlier try wrote this photo (same delegate, same object)',
      () async {
        await ref().set({'delegateUID': 'del-1', 'photoPath': path});
        expect(
          await capturedPhotoAlreadyWritten(
            ref(),
            delegateUID: 'del-1',
            photoPath: path,
          ),
          isTrue,
        );
      },
    );

    test('false when the doc does not exist', () async {
      expect(
        await capturedPhotoAlreadyWritten(
          ref(),
          delegateUID: 'del-1',
          photoPath: path,
        ),
        isFalse,
      );
    });

    test('false when a colleague owns a doc with that id', () async {
      await ref().set({'delegateUID': 'del-2', 'photoPath': path});
      expect(
        await capturedPhotoAlreadyWritten(
          ref(),
          delegateUID: 'del-1',
          photoPath: path,
        ),
        isFalse,
      );
    });

    test('false when the doc points at another object', () async {
      await ref().set({'delegateUID': 'del-1', 'photoPath': '$path.other'});
      expect(
        await capturedPhotoAlreadyWritten(
          ref(),
          delegateUID: 'del-1',
          photoPath: path,
        ),
        isFalse,
      );
    });
  });

  // TAS-554 review: a retry must not upload the object again (a new upload
  // gives it a new download token and breaks the photoUrl already written).
  group('capturedPhotoObjectUploaded', () {
    late _MockRef ref;
    _MockMeta meta(Map<String, String>? custom, int size) {
      final m = _MockMeta();
      when(() => m.customMetadata).thenReturn(custom);
      when(() => m.size).thenReturn(size);
      return m;
    }

    setUp(() => ref = _MockRef());

    test('own object already there: true (no second upload)', () async {
      final m = meta({'delegateUid': 'del-1', 'userId': 'del-1'}, 1200);
      when(() => ref.getMetadata()).thenAnswer((_) async => m);
      expect(await capturedPhotoObjectUploaded(ref, 'del-1'), isTrue);
    });

    test('object of another delegate, or empty: false', () async {
      final other = meta({'delegateUid': 'del-2'}, 1200);
      when(() => ref.getMetadata()).thenAnswer((_) async => other);
      expect(await capturedPhotoObjectUploaded(ref, 'del-1'), isFalse);
      final empty = meta({'delegateUid': 'del-1'}, 0);
      when(() => ref.getMetadata()).thenAnswer((_) async => empty);
      expect(await capturedPhotoObjectUploaded(ref, 'del-1'), isFalse);
    });

    test(
      'object-not-found (first try) or unauthorized: false, upload as usual',
      () async {
        when(() => ref.getMetadata()).thenThrow(
          FirebaseException(
            plugin: 'firebase_storage',
            code: 'object-not-found',
          ),
        );
        expect(await capturedPhotoObjectUploaded(ref, 'del-1'), isFalse);
        when(() => ref.getMetadata()).thenThrow(
          FirebaseException(plugin: 'firebase_storage', code: 'unauthorized'),
        );
        expect(await capturedPhotoObjectUploaded(ref, 'del-1'), isFalse);
      },
    );

    // TAS-641 review: a read that may hide an existing object ends the try
    // (canceled, not counted) instead of uploading over it.
    Matcher canceled() => throwsA(
      isA<FirebaseException>().having((e) => e.code, 'code', 'canceled'),
    );

    test('network error on the read: canceled, not "not there"', () async {
      for (final code in ['retry-limit-exceeded', 'unknown']) {
        when(
          () => ref.getMetadata(),
        ).thenThrow(FirebaseException(plugin: 'firebase_storage', code: code));
        await expectLater(
          capturedPhotoObjectUploaded(ref, 'del-1'),
          canceled(),
        );
      }
    });

    test('a read that never answers: canceled after the cap', () async {
      when(
        () => ref.getMetadata(),
      ).thenAnswer((_) => Completer<FullMetadata>().future);
      await expectLater(
        capturedPhotoObjectUploaded(
          ref,
          'del-1',
          metadataCap: const Duration(milliseconds: 20),
        ),
        canceled(),
      );
    });
  });
}

class _MockRef extends Mock implements Reference {}

class _MockMeta extends Mock implements FullMetadata {}

typedef DocumentRefT = DocumentReference<Map<String, dynamic>>;

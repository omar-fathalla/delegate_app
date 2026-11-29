import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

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
}

typedef DocumentRefT = DocumentReference<Map<String, dynamic>>;

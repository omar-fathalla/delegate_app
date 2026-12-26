import 'dart:typed_data';

import 'package:delegate_app/features/admin/data/repositories/delegate_profile_edit_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

void main() {
  group('stripCallableErrorSuffix', () {
    test('strips a raw [409] suffix (LOW)', () {
      expect(
        stripCallableErrorSuffix(
          'رقم الموبايل مسجل بالفعل في شركة أخرى. يرجى حذفه منها أولاً. [409]',
        ),
        'رقم الموبايل مسجل بالفعل في شركة أخرى. يرجى حذفه منها أولاً.',
      );
    });

    test('strips a trailing [already-exists] suffix', () {
      expect(stripCallableErrorSuffix('مكرر [already-exists]'), 'مكرر');
    });

    test('leaves a clean message unchanged', () {
      expect(stripCallableErrorSuffix('تعذر التحقق'), 'تعذر التحقق');
    });
  });

  group('saveDelegateProfileEdit H-1', () {
    test('saves name and phone when an image upload fails', () async {
      var editedName = '';
      var editedPhone = '';
      var photoUrl = 'set';
      final result = await saveDelegateProfileEdit(
        upload: ({required delegateUid, required kind, required file}) async {
          throw DelegateProfileEditException('storage down');
        },
        edit:
            ({
              String? fullName,
              String? phoneNumber,
              String? personalPhotoPath,
              String? nationalIdFrontPath,
              String? nationalIdBackPath,
            }) async {
              editedName = fullName ?? '';
              editedPhone = phoneNumber ?? '';
              photoUrl = personalPhotoPath ?? '';
            },
        delegateUid: 'd1',
        fullName: 'أحمد علي',
        phoneNumber: '01000000022',
        personalPhoto: XFile.fromData(
          Uint8List.fromList([1, 2, 3]),
          name: 'p.jpg',
        ),
      );
      expect(result.saved, isTrue);
      expect(result.imagesFailed, isTrue);
      expect(editedName, 'أحمد علي');
      expect(editedPhone, '01000000022');
      expect(photoUrl, isEmpty);
      expect(result.message, contains('تم حفظ الاسم ورقم الموبايل'));
    });

    test(
      'does not call edit when only images were picked and all uploads fail',
      () async {
        var editCalled = false;
        try {
          await saveDelegateProfileEdit(
            upload:
                ({required delegateUid, required kind, required file}) async {
                  throw DelegateProfileEditException('no web File');
                },
            edit:
                ({
                  String? fullName,
                  String? phoneNumber,
                  String? personalPhotoPath,
                  String? nationalIdFrontPath,
                  String? nationalIdBackPath,
                }) async {
                  editCalled = true;
                },
            delegateUid: 'd1',
            personalPhoto: XFile.fromData(
              Uint8List.fromList([1, 2, 3]),
              name: 'p.jpg',
            ),
          );
          fail('expected throw');
        } on DelegateProfileEditException catch (e) {
          expect(e.message, 'no web File');
          expect(editCalled, isFalse);
        }
      },
    );

    test('uploads with the provided XFile and then edits URLs', () async {
      final kinds = <String>[];
      String? savedPhoto;
      final file = XFile.fromData(Uint8List.fromList([9, 8, 7]), name: 'p.jpg');
      final result = await saveDelegateProfileEdit(
        upload: ({required delegateUid, required kind, required file}) async {
          kinds.add(kind);
          expect(delegateUid, 'd1');
          expect(await file.readAsBytes(), [9, 8, 7]);
          return 'https://firebasestorage.googleapis.com/v0/b/tashil-dev.appspot.com/o/$kind';
        },
        edit:
            ({
              String? fullName,
              String? phoneNumber,
              String? personalPhotoPath,
              String? nationalIdFrontPath,
              String? nationalIdBackPath,
            }) async {
              savedPhoto = personalPhotoPath;
            },
        delegateUid: 'd1',
        personalPhoto: file,
      );
      expect(kinds, ['profile']);
      expect(savedPhoto, contains('profile'));
      expect(result.saved, isTrue);
      expect(result.imagesFailed, isFalse);
    });
  });

  // TAS-754: the screen shows its own texts in the app language, so every
  // text this file writes carries an issue code, and server texts do not.
  group('issue codes (TAS-754)', () {
    Future<void> noEdit({
      String? fullName,
      String? phoneNumber,
      String? personalPhotoPath,
      String? nationalIdFrontPath,
      String? nationalIdBackPath,
    }) async {}

    test(
      'a successful save has no Arabic message the screen would show',
      () async {
        final result = await saveDelegateProfileEdit(
          upload:
              ({required delegateUid, required kind, required file}) async =>
                  'p',
          edit: noEdit,
          delegateUid: 'd1',
          fullName: 'Maria Santos',
        );
        expect(result.saved, isTrue);
        expect(result.issue, isNull);
        final shown = delegateProfileEditText(
          issue: result.issue,
          message: null,
          fallback: 'Delegate changes saved in all chains.',
          imageUnreadable: 'x',
          imagesFailed: 'x',
          noChanges: 'x',
          textSavedImagesFailed: 'x',
        );
        expect(shown, 'Delegate changes saved in all chains.');
      },
    );

    test(
      'name saved and photo failed is tagged textSavedImagesFailed',
      () async {
        final result = await saveDelegateProfileEdit(
          upload: ({required delegateUid, required kind, required file}) async {
            throw StateError('network');
          },
          edit: noEdit,
          delegateUid: 'd1',
          fullName: 'Maria Santos',
          personalPhoto: XFile.fromData(
            Uint8List.fromList([1, 2, 3]),
            name: 'p.jpg',
          ),
        );
        expect(result.imagesFailed, isTrue);
        expect(result.issue, DelegateProfileEditIssue.textSavedImagesFailed);
      },
    );

    test(
      'only photos and the upload failed: imagesFailed code is thrown',
      () async {
        await expectLater(
          saveDelegateProfileEdit(
            upload:
                ({required delegateUid, required kind, required file}) async {
                  throw StateError('network');
                },
            edit: noEdit,
            delegateUid: 'd1',
            idFront: XFile.fromData(Uint8List.fromList([1]), name: 'f.jpg'),
          ),
          throwsA(
            isA<DelegateProfileEditException>().having(
              (e) => e.issue,
              'issue',
              DelegateProfileEditIssue.imagesFailed,
            ),
          ),
        );
      },
    );

    test('an unreadable photo keeps its own code through the save', () async {
      await expectLater(
        saveDelegateProfileEdit(
          upload: ({required delegateUid, required kind, required file}) async {
            throw DelegateProfileEditException(
              'تعذر قراءة الصورة.',
              issue: DelegateProfileEditIssue.imageUnreadable,
            );
          },
          edit: noEdit,
          delegateUid: 'd1',
          personalPhoto: XFile.fromData(Uint8List(0), name: 'p.jpg'),
        ),
        throwsA(
          isA<DelegateProfileEditException>().having(
            (e) => e.issue,
            'issue',
            DelegateProfileEditIssue.imageUnreadable,
          ),
        ),
      );
    });

    test('nothing changed is tagged noChanges', () async {
      await expectLater(
        saveDelegateProfileEdit(
          upload:
              ({required delegateUid, required kind, required file}) async =>
                  'p',
          edit: noEdit,
          delegateUid: 'd1',
        ),
        throwsA(
          isA<DelegateProfileEditException>().having(
            (e) => e.issue,
            'issue',
            DelegateProfileEditIssue.noChanges,
          ),
        ),
      );
    });

    String text(DelegateProfileEditIssue? issue, String? message) =>
        delegateProfileEditText(
          issue: issue,
          message: message,
          fallback: 'FALLBACK',
          imageUnreadable: 'UNREADABLE',
          imagesFailed: 'IMAGES',
          noChanges: 'NOCHANGE',
          textSavedImagesFailed: 'TEXT_SAVED',
        );

    test(
      'each code maps to its app-language text, never the Arabic message',
      () {
        const arabic = 'نص عربي';
        expect(
          text(DelegateProfileEditIssue.imageUnreadable, arabic),
          'UNREADABLE',
        );
        expect(text(DelegateProfileEditIssue.imagesFailed, arabic), 'IMAGES');
        expect(text(DelegateProfileEditIssue.noChanges, arabic), 'NOCHANGE');
        expect(
          text(DelegateProfileEditIssue.textSavedImagesFailed, arabic),
          'TEXT_SAVED',
        );
        expect(text(DelegateProfileEditIssue.failed, arabic), 'FALLBACK');
      },
    );

    test('a server text with no code is shown as is, empty falls back', () {
      expect(text(null, 'Delegate is suspended'), 'Delegate is suspended');
      expect(text(null, '  '), 'FALLBACK');
      expect(text(null, null), 'FALLBACK');
    });
  });
}

// TAS-903: one helper turns every storage upload intent reason into the app
// language for the profile edit, the subscription request, task images and
// the document replace path. Arabic keeps the texts the old callers showed;
// English has no Arabic letter and never the raw code.
import 'dart:io';

import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:delegate_app/features/admin/presentation/utils/storage_intent_failure_text.dart';
import 'package:delegate_app/features/profile/data/datasources/supervisor_delegate_doc_reupload_remote.dart';
import 'package:delegate_app/features/profile/presentation/utils/supervisor_doc_failure_text.dart';
import 'package:delegate_app/features/tasks/data/services/task_image_storage.dart';
import 'package:delegate_app/features/tasks/presentation/widgets/task_image_widgets.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));
final _arabic = RegExp(r'[؀-ۿ]');

const _reasons = [
  kIntentFolderRequired,
  kIntentCompanyRequired,
  kIntentOtherCompany,
  kIntentSignIn,
  kIntentTaskNotAllowed,
  kIntentNoPermission,
  kIntentNetwork,
  kIntentFailed,
];

void main() {
  for (final reason in _reasons) {
    test('$reason: Arabic as the old callers showed, English clean', () {
      expect(
        storageIntentFailureText(_ar, reason),
        storageUploadIntentArabicText(reason),
      );
      final en = storageIntentFailureText(_en, reason);
      expect(_arabic.hasMatch(en), isFalse, reason: en);
      expect(en, isNot(contains(reason)));
      expect(isStorageIntentReason(reason), isTrue);
    });
  }

  test('an unknown failure with a number shows the number', () {
    expect(
      storageIntentFailureText(_en, kIntentFailed, problemCode: 'ABC234'),
      contains('ABC234'),
    );
    expect(
      storageIntentFailureText(_ar, kIntentFailed, problemCode: 'ABC234'),
      contains('ABC234'),
    );
  });

  test('subscription: an intent failure follows the language', () {
    const f = StorageIntentFailure('نص عربي', reason: kIntentOtherCompany);
    expect(
      subscriptionFailureText(_en, f),
      "You can't upload documents to a folder that belongs to another company.",
    );
    // Other failures keep their message (TAS-917 covers those).
    expect(subscriptionFailureText(_en, const ServerFailure('x')), 'x');
  });

  test('document replace: a network intent reason has its own text', () {
    expect(
      supervisorDocFailureText(
        _en,
        SupervisorDocReuploadException(kIntentNetwork),
      ),
      _en.uploadIntentErrNetwork,
    );
  });

  test('document replace: an unknown intent failure shows its number', () {
    expect(
      supervisorDocFailureText(
        _en,
        SupervisorDocReuploadException(kIntentFailed, problemCode: 'ABC234'),
      ),
      contains('ABC234'),
    );
  });

  group('task images', () {
    test('the failure line says why the intent was refused', () {
      expect(taskImageFailureText(_en, null), _en.taskImageUploadFailed);
      expect(
        taskImageFailureText(
          _en,
          const StorageIntentException(kIntentTaskNotAllowed),
        ),
        _en.uploadIntentErrTaskNotAllowed,
      );
      expect(
        taskImageFailureText(_en, const StorageIntentException(kIntentFailed)),
        _en.taskImageUploadFailed,
      );
      expect(
        taskImageFailureText(
          _en,
          const StorageIntentException(kIntentFailed, problemCode: 'ABC234'),
        ),
        contains('ABC234'),
      );
    });

    test('upload still throws, now with the reason', () async {
      final auth = MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'seed-fake-tas903-del'),
      );
      final storage = TaskImageStorage(
        auth: auth,
        ensureIntent:
            ({
              required folderId,
              required companyUID,
              purpose,
              organizationId,
              taskId,
              functions,
            }) async => kIntentTaskNotAllowed,
      );
      await expectLater(
        storage.upload(
          companyId: 'seed-fake-tas903-co',
          file: File('unused.jpg'),
        ),
        throwsA(
          isA<StorageIntentException>().having(
            (e) => e.reason,
            'reason',
            kIntentTaskNotAllowed,
          ),
        ),
      );
    });
  });
}

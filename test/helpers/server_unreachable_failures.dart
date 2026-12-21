import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/core/l10n/app_language.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-1093: test helpers for the «server not reached» failure, built by the
/// real data-layer code so a screen test fails if that code goes back to a
/// fixed Arabic text.

/// The failure `throwFirestoreFailure` throws for Firestore [code]
/// (`unavailable`, `network-request-failed`, `deadline-exceeded`).
Failure firestoreUnreachableFailure([String code = 'unavailable']) {
  try {
    throwFirestoreFailure(
      FirebaseException(plugin: 'cloud_firestore', code: code),
      'فشل في جلب البيانات.',
    );
  } on Failure catch (f) {
    return f;
  }
}

/// The failure `throwTimeoutFailure()` throws.
Failure clientTimeoutFailure() {
  try {
    throwTimeoutFailure();
  } on Failure catch (f) {
    return f;
  }
}

/// Sets the app language the data layer uses, as `LocaleProvider` does
/// when the user picks it, and puts Arabic back after the test.
void useAppLanguage(String code) {
  appLanguageCode = code;
  addTearDown(() => appLanguageCode = 'ar');
}

/// Arabic letters, for «no Arabic in English» checks.
final arabicLetters = RegExp('[\u0600-\u06FF]');

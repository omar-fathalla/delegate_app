import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/l10n/app_language.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Shown on permission-denied when this phone has no Firebase sign-in, so the
/// request went out unauthenticated (TAS-286, TAS-289). Delegate wording: a
/// delegate signs in with the national ID and logs out from the menu.
const kSessionLostPermissionMessage =
    'جلستك على هذا الجهاز انتهت. سجّل الخروج من القائمة وادخل برقم الموبايل والرقم القومي.';

/// TAS-581: staff sign in with a password, and where «تسجيل الخروج» sits
/// depends on the role (menu or settings), so the text names neither.
const kStaffSessionLostPermissionMessage =
    'جلستك على هذا الجهاز انتهت. سجّل الخروج وادخل برقم الموبايل وكلمة المرور.';

/// TAS-581: when the signed-in role is unknown.
const kNeutralSessionLostPermissionMessage =
    'جلستك على هذا الجهاز انتهت. سجّل الخروج وادخل من جديد.';

/// The role of the user signed in for this run of the app. A seam for tests.
UserRole? Function() firestoreSessionRole = () => CurrentSession.delegate?.role;

/// The «session lost» text for [role] (TAS-581).
String sessionLostPermissionMessage(UserRole? role) {
  if (role == null) return kNeutralSessionLostPermissionMessage;
  if (role == UserRole.delegate) return kSessionLostPermissionMessage;
  return kStaffSessionLostPermissionMessage;
}

/// Whether a Firebase user is signed in. A seam for tests.
bool Function() firestoreHasAuthUser = _defaultHasAuthUser;

bool _defaultHasAuthUser() {
  try {
    return FirebaseAuth.instance.currentUser != null;
  } catch (_) {
    // Firebase not initialised (tests): keep the old message.
    return true;
  }
}

/// Codes [throwFirestoreFailure] turns into their own message. Anything
/// else falls to the generic `[رمز الخطأ: …]` text, which attendance
/// replaces with a problem number (TAS-451). Keep in step with the branches
/// below; a test checks each code here has its own message.
const kFirestoreCodesWithMessage = {
  'permission-denied',
  ...kFirestoreUnreachableCodes,
};

/// Codes that mean the server was not reached, so nothing was read or
/// written. Callers that can fall back to an offline path (the branch check
/// before check-in, TAS-895) test against this one list.
const kFirestoreUnreachableCodes = {
  'unavailable',
  'network-request-failed',
  'deadline-exceeded',
};

/// The message [throwFirestoreFailure] shows for a code in
/// [kFirestoreUnreachableCodes], or null for any other code.
///
/// TAS-1093: in the app language ([appLanguageCode]), so every screen that
/// shows `failure.message` reads English in English. The Arabic is the same
/// text as before, character for character (`app_ar.arb`).
String? firestoreUnreachableMessage(String code) {
  final reason = firestoreUnreachableReason(code);
  if (reason == null) return null;
  final l10n = appLanguageL10n();
  return switch (reason) {
    ServerUnreachableReason.network => l10n.serverUnreachableNetwork,
    ServerUnreachableReason.deadline => l10n.serverUnreachableDeadline,
    ServerUnreachableReason.timeout => l10n.serverUnreachableTimeout,
  };
}

/// TAS-978: the [ServerUnreachableReason] for a code in
/// [kFirestoreUnreachableCodes], or null for any other code.
ServerUnreachableReason? firestoreUnreachableReason(String code) =>
    switch (code) {
      'unavailable' ||
      'network-request-failed' => ServerUnreachableReason.network,
      'deadline-exceeded' => ServerUnreachableReason.deadline,
      _ => null,
    };

/// Handles Firestore-related exceptions and throws the appropriate [ServerFailure].
///
/// Call this in a catch clause to convert [FirebaseException] and
/// [TimeoutException] into domain [ServerFailure] objects.
///
/// Example:
/// ```dart
/// } on FirebaseException catch (e) {
///   throwFirestoreFailure(e, 'فشل في تسجيل الحضور.');
/// } on TimeoutException {
///   throwTimeoutFailure();
/// } catch (_) {
///   throwUnexpectedFailure('حدث خطأ غير متوقع.');
/// }
/// ```
Never throwFirestoreFailure(FirebaseException e, String message) {
  if (e.code == 'permission-denied') {
    if (!firestoreHasAuthUser()) {
      throw ServerFailure(sessionLostPermissionMessage(firestoreSessionRole()));
    }
    throw CodedServerFailure('$message (خطأ في الصلاحيات)', e.code);
  }
  final unreachable = firestoreUnreachableMessage(e.code);
  if (unreachable != null) {
    // TAS-978: same Arabic text, plus the reason for screens to translate.
    throw ServerUnreachableFailure(
      unreachable,
      reason: firestoreUnreachableReason(e.code)!,
    );
  }
  final codeDetails = e.code.isNotEmpty ? ' [رمز الخطأ: ${e.code}]' : '';
  // TAS-554: the code travels with the failure (photo queue retry limit).
  throw CodedServerFailure('$message$codeDetails', e.code);
}

/// TAS-1093: with no [message], the text is in the app language
/// (`serverUnreachableTimeout`).
Never throwTimeoutFailure([String? message]) {
  throw ServerUnreachableFailure(
    message ?? appLanguageL10n().serverUnreachableTimeout,
    reason: ServerUnreachableReason.timeout,
  );
}

Never throwUnexpectedFailure([String message = 'حدث خطأ غير متوقع.']) {
  throw ServerFailure(message);
}

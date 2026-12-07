import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final denied = FirebaseException(
    plugin: 'cloud_firestore',
    code: 'permission-denied',
  );

  tearDown(() {
    firestoreHasAuthUser = () => true;
    firestoreSessionRole = () => null;
  });

  // TAS-581: the text follows the signed-in role.
  for (final (role, expected) in [
    (UserRole.delegate, kSessionLostPermissionMessage),
    (UserRole.admin, kStaffSessionLostPermissionMessage),
    (UserRole.hr, kStaffSessionLostPermissionMessage),
    (UserRole.branchesMarketingManager, kStaffSessionLostPermissionMessage),
    (null, kNeutralSessionLostPermissionMessage),
  ]) {
    test('session lost text for role $role (TAS-581)', () {
      firestoreHasAuthUser = () => false;
      firestoreSessionRole = () => role;
      expect(
        () => throwFirestoreFailure(denied, 'فشل.'),
        throwsA(
          isA<ServerFailure>().having((f) => f.message, 'message', expected),
        ),
      );
    });
  }

  test('only the delegate text mentions the national ID (TAS-581)', () {
    expect(kSessionLostPermissionMessage, contains('الرقم القومي'));
    expect(kStaffSessionLostPermissionMessage, isNot(contains('الرقم القومي')));
    expect(kStaffSessionLostPermissionMessage, contains('كلمة المرور'));
    expect(kStaffSessionLostPermissionMessage, isNot(contains('القائمة')));
    expect(
      kNeutralSessionLostPermissionMessage,
      isNot(contains('الرقم القومي')),
    );
  });

  test('permission-denied without a Firebase user asks to sign in again '
      '(TAS-289)', () {
    firestoreHasAuthUser = () => false;
    firestoreSessionRole = () => UserRole.delegate;
    expect(
      () => throwFirestoreFailure(denied, 'فشل في تسجيل الحضور.'),
      throwsA(
        isA<ServerFailure>().having(
          (f) => f.message,
          'message',
          kSessionLostPermissionMessage,
        ),
      ),
    );
  });

  test('permission-denied with a Firebase user keeps the old message', () {
    firestoreHasAuthUser = () => true;
    expect(
      () => throwFirestoreFailure(denied, 'فشل في تسجيل الحضور.'),
      throwsA(
        isA<ServerFailure>().having(
          (f) => f.message,
          'message',
          'فشل في تسجيل الحضور. (خطأ في الصلاحيات)',
        ),
      ),
    );
  });
}

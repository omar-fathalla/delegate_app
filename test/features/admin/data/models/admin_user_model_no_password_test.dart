import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/admin/data/datasources/admin_remote_data_source.dart';
import 'package:delegate_app/features/admin/data/models/admin_user_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AdminUserModel.toMap never writes a password', () {
    final m = AdminUserModel(
      uid: 'u',
      phoneNumber: '01000000000',
      email: 'a@b.c',
      displayName: 'A',
      role: 'hr',
      createdAt: DateTime(2026),
      createdBy: 'sa',
      temporaryPassword: 'should-not-be-written',
    ).toMap();
    for (final k in ['password', 'temporaryPassword', 'tempPassword']) {
      expect(m.containsKey(k), isFalse, reason: k);
    }
  });

  test('fromFirestore does not load a stored legacy password', () async {
    final db = FakeFirebaseFirestore();
    await db.doc('users/x').set({'role': 'hr', 'password': 'legacy'});
    final m = AdminUserModel.fromFirestore(await db.doc('users/x').get());
    expect(m.temporaryPassword, isEmpty);
  });

  test('createStaffUser reasons map to Arabic messages', () {
    String msg(String reason) =>
        AdminRemoteDataSourceImpl.staffCreateErrorMessage(
          FirebaseFunctionsException(
            code: 'x',
            message: reason,
            details: {'reason': reason},
          ),
        );
    expect(msg('phone_taken'), 'هذا الرقم مسجل من قبل');
    expect(msg('email_taken'), 'هذا الإيميل مسجل من قبل');
    expect(msg('role_not_allowed'), 'ليس لديك صلاحية لإنشاء هذا الحساب.');
    expect(msg('other'), 'فشل في إنشاء حساب الأدمن. [other]');
  });

  // TAS-709: every reason the server can return for createStaffUser gets its
  // own message; only an unknown one falls to the generic text, with its code.
  group('TAS-709 createStaffUser reasons', () {
    String msg({String code = 'failed-precondition', Object? details}) =>
        AdminRemoteDataSourceImpl.staffCreateErrorMessage(
          FirebaseFunctionsException(
            code: code,
            message: 'm',
            details: details,
          ),
        );
    const generic = AdminRemoteDataSourceImpl.kStaffCreateGenericMessage;

    // Reasons createStaffUser / decideStaffCreate / scopeBlockReason return
    // (functions/src/staff_accounts.ts, staff_accounts_logic.ts on dev).
    const serverReasons = [
      'phone_taken',
      'email_taken',
      'invalid_email',
      'invalid_phone',
      'invalid_name',
      'rate_limited',
      'role_not_allowed',
      'out_of_scope',
      'caller_not_allowed',
      'super_admin_not_creatable',
      'not_staff_role',
      'company_required',
      'org_not_found',
      'company_not_found',
      'scope_not_found',
      'scope_deleting',
      'staff_create_disabled',
      'caller_not_staff',
      'caller_inactive',
      'sign_in_required',
    ];

    for (final r in serverReasons) {
      test('$r has its own message', () {
        final m = msg(details: {'reason': r});
        expect(m.startsWith(generic), isFalse, reason: m);
        expect(m, isNot(contains(r)));
      });
    }

    test('staff_create_disabled says the server switched it off', () {
      expect(
        msg(details: {'reason': 'staff_create_disabled'}),
        contains('متوقف حالياً من الخادم'),
      );
    });

    test('company_required asks for the company', () {
      expect(msg(details: {'reason': 'company_required'}), contains('الشركة'));
    });

    test('unknown reason keeps the generic text with the reason', () {
      expect(
        msg(code: 'internal', details: {'reason': 'unavailable'}),
        '$generic [unavailable]',
      );
    });

    test('no reason falls back to the error code', () {
      expect(msg(code: 'not-found'), '$generic [not-found]');
    });

    test('no reason and no code is the plain generic text', () {
      expect(msg(code: ''), generic);
    });
  });
}

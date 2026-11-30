import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-509: the add-delegate submit batch fails as a whole, so the message
// names no chain and never shows the raw English exception text.
void main() {
  FirebaseException fe(String code) => FirebaseException(
        plugin: 'cloud_firestore',
        code: code,
        message: 'Missing or insufficient permissions.',
      );

  test('permission-denied: support hint and code, no English text', () {
    final m = submitRequestBatchErrorMessage(fe('permission-denied'));
    expect(m, startsWith('تعذر إرسال طلب التسجيل'));
    expect(m, contains('الدعم الفني'));
    expect(m, contains('(permission-denied)'));
    expect(m, isNot(contains('Missing')));
    expect(m, isNot(contains('السلاسل')));
  });

  test('unavailable / deadline-exceeded: connection hint and code', () {
    for (final code in ['unavailable', 'deadline-exceeded']) {
      final m = submitRequestBatchErrorMessage(fe(code));
      expect(m, contains('الاتصال بالإنترنت'));
      expect(m, contains('($code)'));
    }
  });

  test('other Firestore code: generic message with the code', () {
    final m = submitRequestBatchErrorMessage(fe('aborted'));
    expect(m, 'تعذر إرسال طلب التسجيل. حاول مرة أخرى. (aborted)');
  });

  test('non-Firestore error: generic message without the raw exception', () {
    final m = submitRequestBatchErrorMessage(Exception('raw boom'));
    expect(m, 'تعذر إرسال طلب التسجيل. حاول مرة أخرى.');
    expect(m, isNot(contains('boom')));
  });
}

import 'package:delegate_app/core/utils/receipt_code.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-921: one spelling of a receipt code for the registry.
void main() {
  test('trims and turns Arabic digits into Latin ones', () {
    expect(normalizeReceiptCode(' ٠١٢٣٤ '), '01234');
    expect(normalizeReceiptCode('۵۶۷۸۹'), '56789');
    expect(normalizeReceiptCode('12a٣'), '12a3');
  });

  test('keeps leading zeros: 00123 is not 123', () {
    expect(normalizeReceiptCode('00123'), '00123');
    expect(normalizeReceiptCode('00123'), isNot(normalizeReceiptCode('123')));
  });

  test('refuses an empty code or one that cannot be a document id', () {
    expect(normalizeReceiptCode(null), isNull);
    expect(normalizeReceiptCode('   '), isNull);
    expect(normalizeReceiptCode('12/34'), isNull);
  });

  test('the message is the user wording', () {
    expect(
      kReceiptCodeUsedMessage,
      'الرقم ده مستخدم قبل كده، برجاء التواصل مع الإدارة',
    );
  });
}

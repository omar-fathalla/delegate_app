/// TAS-921: a receipt code is used once in the whole system.
///
/// `used_receipt_codes/{code}` is the one registry (web, app and functions).
/// Every client writes the code through [normalizeReceiptCode] so the same
/// receipt never gets two spellings.
library;

/// Shown when a code is already in the registry (user wording, 13 Dec 2026).
const String kReceiptCodeUsedMessage =
    'الرقم ده مستخدم قبل كده، برجاء التواصل مع الإدارة';

/// Shown when the registry could not be read: the request stops instead of
/// going through unchecked.
const String kReceiptCodeCheckFailedMessage =
    'تعذر التحقق من رقم الإيصال، حاول تاني';

const String _arabicIndic = '٠١٢٣٤٥٦٧٨٩';
const String _easternArabic = '۰۱۲۳۴۵۶۷۸۹';

/// Trims the code and turns Arabic digits into Latin ones. Returns null for
/// an empty code or one with `/` (it cannot be a document id). Leading zeros
/// stay: `00123` and `123` are two codes.
String? normalizeReceiptCode(String? raw) {
  if (raw == null) return null;
  final buffer = StringBuffer();
  for (final rune in raw.trim().runes) {
    final ch = String.fromCharCode(rune);
    final a = _arabicIndic.indexOf(ch);
    final e = _easternArabic.indexOf(ch);
    buffer.write(a >= 0 ? '$a' : (e >= 0 ? '$e' : ch));
  }
  final code = buffer.toString();
  if (code.isEmpty || code.contains('/')) return null;
  return code;
}

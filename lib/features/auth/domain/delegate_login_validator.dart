/// Phone and national-ID checks shared by the delegate login form.
///
/// Kept free of localization so unit tests can cover the rules directly.
/// Staff passwords that contain letters are accepted by [validateLoginSecret]
/// so admin and other role logins can still be submitted from the same form.
const _englishDigits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
const _arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
const _persianDigits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];

String _swapDigits(String value) {
  var normalized = value;
  for (var i = 0; i < _englishDigits.length; i++) {
    normalized = normalized.replaceAll(_arabicDigits[i], _englishDigits[i]);
    normalized = normalized.replaceAll(_persianDigits[i], _englishDigits[i]);
  }
  return normalized;
}

/// Normalizes Egyptian mobiles to `01xxxxxxxxx` and UAE mobiles to
/// `05xxxxxxxx` (TAS-112). Other numbers come back digits-only.
String normalizeEgyptianPhone(String phone) {
  var normalized = _swapDigits(phone.trim()).replaceAll(RegExp(r'[^\d+]'), '');

  if (normalized.startsWith('+20')) {
    normalized = '0${normalized.substring(3)}';
  } else if (normalized.startsWith('+2')) {
    normalized = normalized.substring(2);
  } else if (normalized.startsWith('0020')) {
    normalized = '0${normalized.substring(4)}';
  } else if (normalized.startsWith('002')) {
    normalized = normalized.substring(3);
  }

  if (normalized.length == 10 && RegExp(r'^1[0125]').hasMatch(normalized)) {
    normalized = '0$normalized';
  }

  // TAS-112 (user decision 2026-11-24): UAE mobiles are accepted too and
  // stored as 05xxxxxxxx, the same shape as the server's normalizePhone.
  if (normalized.startsWith('+971')) {
    normalized = '0${normalized.substring(4)}';
  } else if (normalized.startsWith('00971')) {
    normalized = '0${normalized.substring(5)}';
  } else if (normalized.startsWith('971') && normalized.length == 12) {
    normalized = '0${normalized.substring(3)}';
  } else if (normalized.length == 9 && normalized.startsWith('5')) {
    normalized = '0$normalized';
  }

  return normalized;
}

final _egyptianMobile = RegExp(r'^01[0125]\d{8}$');
final _uaeMobile = RegExp(r'^05\d{8}$');

/// Egyptian `01[0125]xxxxxxxx` or UAE `05xxxxxxxx` after normalizing.
bool isDelegateMobile(String phone) {
  final local = normalizeEgyptianPhone(phone);
  return _egyptianMobile.hasMatch(local) || _uaeMobile.hasMatch(local);
}

/// Egyptian or UAE mobile in E.164 (`+20` / `+971` plus the number without
/// the trunk 0).
///
/// `01211857725` becomes `+201211857725`. Returns null when [phone] is not
/// an Egyptian mobile, so OTP is not sent to an unparsed number.
String? egyptianPhoneToE164(String phone) {
  final local = normalizeEgyptianPhone(phone);
  if (_egyptianMobile.hasMatch(local)) return '+20${local.substring(1)}';
  // TAS-112: UAE mobile, `0501234567` becomes `+971501234567`.
  if (_uaeMobile.hasMatch(local)) return '+971${local.substring(1)}';
  return null;
}

/// Variants stored on existing delegate documents for the same mobile number.
List<String> egyptianPhoneVariants(String normalizedPhone) {
  final variants = <String>{normalizedPhone};
  if (normalizedPhone.startsWith('0') && normalizedPhone.length == 11) {
    final withoutZero = normalizedPhone.substring(1);
    variants.add(withoutZero);
    variants.add('20$withoutZero');
    variants.add('+20$withoutZero');
    variants.add('0020$withoutZero');
    variants.add('+2$normalizedPhone');
    variants.add('002$normalizedPhone');
  }
  if (_uaeMobile.hasMatch(normalizedPhone)) {
    final rest = normalizedPhone.substring(1);
    variants.add(rest);
    variants.add('971$rest');
    variants.add('+971$rest');
    variants.add('00971$rest');
  }
  return variants.toList();
}

String normalizeNationalId(String value) {
  return _swapDigits(value.trim()).replaceAll(RegExp(r'[\s-]'), '');
}

final _egyptianNationalId = RegExp(r'^\d{14}$');
// TAS-724: Emirates ID, written `784-YYYY-NNNNNNN-C`, is 15 digits starting
// with the UAE country code 784.
final _emiratesId = RegExp(r'^784\d{12}$');

/// Longest delegate ID in digits (Emirates ID), for input length limits.
const delegateIdMaxDigits = 15;

/// Digits expected for the ID being typed: 15 once it starts with 784
/// (Emirates ID), else 14 (Egyptian national ID).
int delegateIdDisplayLength(String value) =>
    normalizeNationalId(value).startsWith('784') ? delegateIdMaxDigits : 14;

/// True for an Egyptian national ID (14 digits) or an Emirates ID
/// (15 digits starting with 784), after [normalizeNationalId].
bool isValidDelegateId(String value) {
  final normalized = normalizeNationalId(value);
  return _egyptianNationalId.hasMatch(normalized) ||
      _emiratesId.hasMatch(normalized);
}

/// TAS-1143: an ID that can exist, for a new delegate or a changed ID only
/// (the same rule as the server's `isPlausibleNewNationalId`): an Egyptian ID
/// starts with the century (2 = 19xx, 3 = 20xx) and a real birth date that
/// has passed, so an ID typed backwards is refused. Login never uses this:
/// delegates already stored with such an ID must still get in.
bool isPlausibleNewDelegateId(String value, {DateTime? now}) {
  final id = normalizeNationalId(value);
  if (_emiratesId.hasMatch(id)) return true;
  if (!RegExp(r'^[23]\d{13}$').hasMatch(id)) return false;
  final year = (id[0] == '2' ? 1900 : 2000) + int.parse(id.substring(1, 3));
  final month = int.parse(id.substring(3, 5));
  final day = int.parse(id.substring(5, 7));
  final born = DateTime.utc(year, month, day);
  // DateTime rolls 30 February over to March: the parts must stay the same.
  return born.year == year &&
      born.month == month &&
      born.day == day &&
      !born.isAfter((now ?? DateTime.now()).toUtc());
}

String? validateLoginPhone(
  String? value, {
  required String emptyMessage,
  required String invalidMessage,
}) {
  if (value == null || value.trim().isEmpty) return emptyMessage;
  if (!isDelegateMobile(value)) return invalidMessage;
  return null;
}

String? validateLoginSecret(
  String? value, {
  required String emptyMessage,
  required String invalidMessage,
}) {
  if (value == null || value.trim().isEmpty) return emptyMessage;
  final normalized = normalizeNationalId(value);
  if (normalized.isEmpty) return emptyMessage;
  final digitsOnly = RegExp(r'^\d+$').hasMatch(normalized);
  // Delegate IDs are Egyptian (14 digits) or Emirates (15, starting 784).
  // A non-numeric value is a staff password submitted from the same field
  // and is checked server-side.
  if (digitsOnly && !isValidDelegateId(normalized)) return invalidMessage;
  if (!digitsOnly && normalized.length < 4) return invalidMessage;
  return null;
}

/// Delegate mode: an Egyptian national ID (14 digits) or an Emirates ID
/// (15 digits starting with 784).
String? validateDelegateNationalId(
  String? value, {
  required String emptyMessage,
  required String invalidMessage,
}) {
  if (value == null || value.trim().isEmpty) return emptyMessage;
  final normalized = normalizeNationalId(value);
  if (normalized.isEmpty) return emptyMessage;
  if (!isValidDelegateId(normalized)) return invalidMessage;
  return null;
}

/// Staff mode: any characters are allowed, including all-digit passwords.
/// Firebase Auth checks the password, so only emptiness is rejected here.
String? validateStaffPassword(String? value, {required String emptyMessage}) {
  if (value == null || value.isEmpty || value.trim().isEmpty) {
    return emptyMessage;
  }
  return null;
}

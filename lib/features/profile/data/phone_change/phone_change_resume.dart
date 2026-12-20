// TAS-967: a phone change whose server confirm failed after the new number
// reached the delegate's Auth user (network, sheet closed) is finished from
// the profile screen: the server decides (it checks the request, the TTL
// window and that staff did not change the number), the app only asks.
import 'package:delegate_app/features/auth/domain/delegate_login_validator.dart';
import 'package:delegate_app/features/profile/data/phone_change/delegate_phone_change_api.dart';

/// Runs [confirm], and once more after [delay] on a network-type failure
/// (anything but a server reason the UI knows).
Future<T> retryPhoneChangeConfirm<T>(
  Future<T> Function() confirm, {
  Duration delay = const Duration(seconds: 2),
}) async {
  try {
    return await confirm();
  } on PhoneChangeException catch (e) {
    if (e.failure != PhoneChangeFailure.other) rethrow;
  } catch (_) {
    // Network or platform error: retry below.
  }
  await Future<void>.delayed(delay);
  return confirm();
}

/// True when the Auth number is set and differs from the profile's. Also
/// true after a staff edit (Auth keeps the old number): the server then
/// answers no_request, which [resumePendingPhoneChange] ignores.
bool phoneChangeNeedsResume({String? authPhone, String? profilePhone}) {
  final auth = authPhone?.trim() ?? '';
  final profile = profilePhone?.trim() ?? '';
  if (auth.isEmpty || profile.isEmpty) return false;
  return normalizeEgyptianPhone(auth) != normalizeEgyptianPhone(profile);
}

/// The stored new number (01xxxxxxxxx) when the server finished a pending
/// change, otherwise null. Never throws and never shows an error: no request,
/// an unproven number or an expired one are the normal answers here.
Future<String?> resumePendingPhoneChange({
  required String? authPhone,
  required String? profilePhone,
  required Future<String> Function() confirm,
  Duration retryDelay = const Duration(seconds: 2),
}) async {
  if (!phoneChangeNeedsResume(
    authPhone: authPhone,
    profilePhone: profilePhone,
  )) {
    return null;
  }
  try {
    return await retryPhoneChangeConfirm(confirm, delay: retryDelay);
  } catch (_) {
    return null;
  }
}

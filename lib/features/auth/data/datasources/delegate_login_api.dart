import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:delegate_app/features/auth/domain/delegate_otp_config.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;

class DelegateLoginResponse {
  final String token;
  final List<String> delegateIds;

  const DelegateLoginResponse({required this.token, required this.delegateIds});
}

class DelegateLoginException implements Exception {
  final String reason;
  final String? message;

  /// TAS-367: extra server details (e.g. the supervisor to call on a device
  /// mismatch). Empty when the server sent none.
  final Map<String, dynamic> details;

  const DelegateLoginException(
    this.reason, [
    this.message,
    this.details = const {},
  ]);

  @override
  String toString() => 'DelegateLoginException($reason)';
}

abstract class DelegateLoginApi {
  Future<DelegateLoginResponse> login({
    required String phone,
    required String nationalId,
    required String deviceId,
    String deviceModel = '',
    // TAS-261: the old Android Build.ID, so the server can move an old binding.
    String legacyDeviceId = '',
  });
}

/// Profile returned by `staffPhoneLookup`.
///
/// TAS-314: signed out, the callable returns the email only (everything else
/// is empty here). Signed in as the account owner, it returns the full
/// profile. [isComplete] tells the two apart.
class StaffPhoneProfile {
  final String uid;
  final String email;
  final String role;
  final String displayName;
  final String phoneNumber;
  final String organizationUID;
  final String organizationName;
  final String companyUID;
  final String companyName;

  const StaffPhoneProfile({
    required this.email,
    this.uid = '',
    this.role = '',
    this.displayName = '',
    this.phoneNumber = '',
    this.organizationUID = '',
    this.organizationName = '',
    this.companyUID = '',
    this.companyName = '',
  });

  /// False for the signed-out (email-only) answer.
  bool get isComplete => uid.isNotEmpty && role.isNotEmpty;
}

class StaffPhoneLookupException implements Exception {
  /// `not_found` means the phone is not a staff account.
  /// `retry` (TAS-507) means the lookup failed: «فيه مشكلة عندنا».
  /// TAS-655: `no_network` / `slow_network` come from the phone's own
  /// connection. There is no fallback to the users query any more (the rules
  /// deny it and it only replaced the right message with a wrong one).
  final String reason;

  const StaffPhoneLookupException(this.reason);

  @override
  String toString() => 'StaffPhoneLookupException($reason)';
}

abstract class StaffPhoneLookupApi {
  /// Returns null when the phone is not a staff account.
  Future<StaffPhoneProfile?> lookup(String phone);
}

class FirebaseStaffPhoneLookupApi implements StaffPhoneLookupApi {
  final FirebaseFunctions functions;
  final AuthTokenCheck authTokenCheck;

  FirebaseStaffPhoneLookupApi(
    this.functions, {
    this.authTokenCheck = authTokenStillValid,
  });

  @override
  Future<StaffPhoneProfile?> lookup(String phone) async {
    try {
      final callable = functions.httpsCallable('staffPhoneLookup');
      final result = await callable.call({'phone': phone});
      final raw = result.data;
      if (raw is! Map) {
        // TAS-655: never silent; no phone or email in the log.
        debugPrint('staffPhoneLookup: answer is ${raw.runtimeType}, not a map');
        throw const StaffPhoneLookupException('retry');
      }
      final data = Map<String, dynamic>.from(raw);
      final email = data['email'];
      if (email is! String || !email.contains('@')) {
        debugPrint(
          'staffPhoneLookup: answer without a usable email '
          '(keys: ${data.keys.join(',')})',
        );
        throw const StaffPhoneLookupException('retry');
      }
      String text(String key) {
        final value = data[key];
        return value is String ? value : '';
      }

      // TAS-314: uid and role come back only to the signed-in owner.
      return StaffPhoneProfile(
        uid: text('uid'),
        email: email,
        role: text('role'),
        displayName: text('displayName'),
        phoneNumber: text('phoneNumber'),
        organizationUID: text('organizationUID'),
        organizationName: text('organizationName'),
        companyUID: text('companyUID'),
        companyName: text('companyName'),
      );
    } on FirebaseFunctionsException catch (error) {
      var reason = staffLookupErrorReason(error.code, error.details);
      // TAS-1035: a broken session is not App Check; keep «try again».
      if (reason == 'app_check' && !await authTokenCheck()) reason = 'retry';
      if (reason == 'not_found') return null;
      // TAS-655: the code and the server reason, never the phone or email.
      final details = error.details;
      debugPrint(
        'staffPhoneLookup: ${error.code} '
        '(reason: ${details is Map ? details['reason'] : null}) -> $reason',
      );
      throw StaffPhoneLookupException(reason);
    } on StaffPhoneLookupException {
      rethrow;
    } on TimeoutException {
      debugPrint('staffPhoneLookup: timeout');
      throw const StaffPhoneLookupException('slow_network');
    } catch (error) {
      debugPrint('staffPhoneLookup: ${error.runtimeType}');
      throw const StaffPhoneLookupException('retry');
    }
  }
}

/// TAS-1035: firebase-functions answers both a refused App Check token and a
/// refused Firebase Auth ID token with `unauthenticated` and no details. A
/// reasonless one is App Check only when no ID token was sent (signed out)
/// or the ID token still refreshes. Returns false when the session itself is
/// broken, so the caller keeps its old «try again» answer.
typedef AuthTokenCheck = Future<bool> Function();

Future<bool> authTokenStillValid() async {
  final User? user;
  try {
    user = FirebaseAuth.instance.currentUser;
  } catch (_) {
    return true; // Firebase not set up: no ID token was sent.
  }
  if (user == null) return true;
  try {
    await user.getIdToken(true);
    return true;
  } catch (_) {
    return false;
  }
}

/// TAS-1035: fallback Arabic text for the `app_check` code (App Check
/// rejected the call). The screens show `l10n.appCheckRejected` instead.
const appCheckRejectedMessage =
    'النسخة دي من التطبيق أو الجهاز ده مش متأكد منه. حدّث التطبيق من المتجر، '
    'ولو المشكلة فضلت كلّم الدعم الفني.';

/// Maps a staffPhoneLookup error to a [StaffPhoneLookupException] reason
/// (`not_found` means "no staff account", the caller returns null).
@visibleForTesting
String staffLookupErrorReason(String code, Object? details) {
  final detailed = details is Map ? details['reason'] : null;
  if (detailed == 'not_found') return 'not_found';
  if (detailed == 'rate_limited') return 'rate_limited';
  if (detailed == 'invalid_phone' || detailed == 'missing_phone') {
    return 'invalid_phone';
  }
  // TAS-507: the callable is deployed and a lookup failed on the server.
  // Ask to retry; never fall back to the users query (rules deny it).
  if (detailed == 'unavailable') return 'retry';
  // TAS-1035: staffPhoneLookup never throws `unauthenticated` itself, so one
  // without a reason is firebase-functions refusing the App Check token.
  if (detailed == null && code == 'unauthenticated') return 'app_check';
  // TAS-655: no reason from the server. The callable is live on tashil-dev
  // and prod, so these come from the phone's own connection or the client;
  // the same messages as the delegate login (`_reasonFor`).
  if (code == 'unavailable') return 'no_network';
  if (code == 'deadline-exceeded') return 'slow_network';
  return 'retry';
}

/// TAS-541: the Auth uid scheme this build asks `delegateLoginV2` for.
/// `null` = legacy (uid == delegate doc id). Kept legacy for this store
/// release until the PR B functions (`setDelegateHold`...) are on prod;
/// set back to 'dlg' after that.
const String? delegateUidScheme = null;

class FirebaseDelegateLoginApi implements DelegateLoginApi {
  final FirebaseFunctions functions;
  final AuthTokenCheck authTokenCheck;

  FirebaseDelegateLoginApi(
    this.functions, {
    this.authTokenCheck = authTokenStillValid,
  });

  @override
  Future<DelegateLoginResponse> login({
    required String phone,
    required String nationalId,
    required String deviceId,
    String deviceModel = '',
    String legacyDeviceId = '',
  }) async {
    try {
      final callable = functions.httpsCallable('delegateLoginV2');
      final result = await callable.call({
        'phone': phone,
        'nationalId': nationalId,
        'deviceId': deviceId,
        if (deviceModel.isNotEmpty) 'deviceModel': deviceModel,
        if (legacyDeviceId.isNotEmpty) 'legacyDeviceId': legacyDeviceId,
        // TAS-896: this build runs the phone step after login, so the server
        // links the phone and opens the OTP session first.
        if (DelegateOtpConfig.enabled) 'otpStep': true,
        // TAS-541: this build reads its delegate id from the claims
        // (DelegateIdentity), so the server may give it the dlg_<hash> uid.
        // Builds without this field keep uid == delegate doc id.
        if (delegateUidScheme != null) 'uidScheme': delegateUidScheme,
      });
      final raw = result.data;
      if (raw is! Map) {
        throw const DelegateLoginException('unavailable');
      }
      final data = Map<String, dynamic>.from(raw);
      final token = data['token'];
      final ids = data['delegateIds'];
      if (token is! String || token.isEmpty || ids is! List) {
        throw const DelegateLoginException('unavailable');
      }
      return DelegateLoginResponse(
        token: token,
        delegateIds: ids
            .map((id) => id.toString())
            .where((id) => id.isNotEmpty)
            .toList(),
      );
    } on FirebaseFunctionsException catch (error) {
      final raw = error.details;
      var reason = _reasonFor(error);
      // TAS-1035: a broken session is not App Check; keep «try again».
      if (reason == 'app_check' && !await authTokenCheck()) {
        reason = 'unavailable';
      }
      throw DelegateLoginException(
        reason,
        error.message,
        raw is Map ? Map<String, dynamic>.from(raw) : const {},
      );
    }
  }

  String _reasonFor(FirebaseFunctionsException error) {
    final details = error.details;
    final detailed = details is Map ? details['reason'] : null;
    if (detailed is String && detailed.isNotEmpty) {
      if (detailed == 'device_mismatch') return 'device_mismatch';
      if (detailed == 'missing_device' || detailed == 'invalid_device') {
        return 'invalid_device';
      }
      if (detailed == 'not_found') return 'not_found';
      if (detailed == 'bad_credentials') return 'bad_credentials';
      if (detailed == 'account_inactive') return 'account_inactive';
      // TAS-373: the ID card was replaced and waits for the admin review.
      if (detailed == 'id_under_review') return 'id_under_review';
      if (detailed == 'rate_limited') return 'rate_limited';
      // TAS-896: the phone step could not be prepared on the server.
      if (detailed == 'phone_linked_elsewhere') return 'phone_linked_elsewhere';
      if (detailed == 'otp_phone_unavailable') return 'otp_phone_unavailable';
      if (detailed == 'missing_phone' || detailed == 'invalid_phone') {
        return 'invalid_phone';
      }
      if (detailed == 'missing_national_id' ||
          detailed == 'invalid_national_id' ||
          detailed == 'missing_fields') {
        return 'invalid_national_id';
      }
    }

    switch (error.code) {
      case 'unauthenticated':
        // TAS-1035: our server always sends a reason with `unauthenticated`
        // (bad_credentials, handled above). Without one it is the
        // firebase-functions refusal: App Check rejected the request.
        return detailed == null ? 'app_check' : 'bad_credentials';
      case 'not-found':
        return 'not_found';
      case 'permission-denied':
        return 'account_inactive';
      case 'resource-exhausted':
        return 'rate_limited';
      case 'invalid-argument':
        return 'invalid_national_id';
      // TAS-449: the phone could not reach the server (no data / Wi-Fi) or
      // it was too slow: say so instead of «try again later».
      case 'unavailable':
        return 'no_network';
      case 'deadline-exceeded':
        return 'slow_network';
      default:
        return 'unavailable';
    }
  }
}

/// Confirms that the signed-in custom-token user linked a matching phone.
abstract class ConfirmDelegateOtpApi {
  Future<void> confirm();
}

class ConfirmDelegateOtpException implements Exception {
  final String reason;

  const ConfirmDelegateOtpException(this.reason);

  @override
  String toString() => 'ConfirmDelegateOtpException($reason)';
}

class FirebaseConfirmDelegateOtpApi implements ConfirmDelegateOtpApi {
  final FirebaseFunctions functions;

  FirebaseConfirmDelegateOtpApi(this.functions);

  @override
  Future<void> confirm() async {
    try {
      final callable = functions.httpsCallable('confirmDelegateOtp');
      final result = await callable.call(<String, dynamic>{});
      final raw = result.data;
      if (raw is! Map) {
        throw const ConfirmDelegateOtpException('unavailable');
      }
      final data = Map<String, dynamic>.from(raw);
      if (data['ok'] != true) {
        throw const ConfirmDelegateOtpException('unavailable');
      }
    } on FirebaseFunctionsException catch (error) {
      throw ConfirmDelegateOtpException(_reasonFor(error));
    }
  }

  String _reasonFor(FirebaseFunctionsException error) {
    final details = error.details;
    final detailed = details is Map ? details['reason'] : null;
    if (detailed is String && detailed.isNotEmpty) {
      switch (detailed) {
        case 'phone_not_linked':
        case 'phone_mismatch':
        case 'not_delegate':
        case 'not_signed_in':
        // TAS-896: no open OTP session for this phone sign-in.
        case 'otp_session_missing':
        case 'stale_phone_auth':
          return detailed;
        default:
          break;
      }
    }
    switch (error.code) {
      case 'unauthenticated':
        return 'not_signed_in';
      case 'failed-precondition':
        return 'phone_not_linked';
      case 'permission-denied':
        return 'phone_mismatch';
      case 'not-found':
      case 'unimplemented':
      case 'unavailable':
      case 'internal':
        return 'unavailable';
      default:
        return 'unavailable';
    }
  }
}

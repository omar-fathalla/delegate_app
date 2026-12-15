import 'dart:async';

import 'package:delegate_app/features/auth/data/datasources/delegate_login_api.dart';
import 'package:delegate_app/features/auth/domain/delegate_otp_config.dart';
import 'package:delegate_app/features/auth/domain/phone_otp.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class FirebaseDelegatePhoneOtpClient implements DelegatePhoneOtpClient {
  final FirebaseAuth auth;
  final ConfirmDelegateOtpApi? confirmOtpApi;

  FirebaseDelegatePhoneOtpClient(this.auth, {this.confirmOtpApi});

  bool _linked = false;
  Future<void>? _linking;

  @override
  Future<void> sendCode({
    required String e164Phone,
    int? forceResendingToken,
    required void Function(OtpCodeDispatch sent) onCodeSent,
    required void Function() onAutoVerified,
    required void Function(PhoneOtpLinkException error) onFailed,
    void Function()? onAutoRetrievalTimeout,
  }) {
    final completer = Completer<void>();
    var manualEntryReady = false;
    var autoVerified = false;
    // TAS-897: set when a Firebase callback starts handling this send, so a
    // late error from the verifyPhoneNumber future cannot add a second
    // outcome (for example while instant verification is still linking).
    var callbackStarted = false;

    void finish() {
      if (!completer.isCompleted) completer.complete();
    }

    void showManualEntry(String verificationId, int? resendToken) {
      if (autoVerified || manualEntryReady) return;
      manualEntryReady = true;
      onCodeSent(
        OtpCodeDispatch(
          verificationId: verificationId,
          resendToken: resendToken,
        ),
      );
      finish();
    }

    // verificationCompleted is instant verification on both platforms.
    // The PhoneAuthCredential is linked with the same `_link` method a typed
    // code uses (`linkWithCredential`, or `reauthenticateWithCredential` when
    // this user already has a phone provider). It never calls
    // `signInWithCredential`, so the delegate custom-token uid stays put.
    //
    // Android: Play Services instant verification, or SMS Retriever when the
    // SMS contains this build's app hash. See SmartAuthSmsRetriever.
    //
    // iOS: a silent APNs push (APNs is set up on tashil-dev since TAS-334).
    // When the push does not arrive (simulator, Background App Refresh off,
    // slow network), Firebase falls back to a reCAPTCHA web page that
    // returns to the app on the APP_URL_SCHEME URL. That URL belongs to the
    // Firebase plugin, not the router: `FlutterDeepLinkingEnabled` is false
    // in ios/Runner/Info.plist (TAS-1014), so GoRouter never shows «page not
    // found» for it.
    //
    // `codeAutoRetrievalTimeout` is not a failure. Android stops waiting for
    // the SMS, and iOS stops waiting for the silent push. The typed / QuickType
    // field stays available.
    final verifying = auth.verifyPhoneNumber(
      phoneNumber: otpTargetPhone(auth.currentUser?.phoneNumber, e164Phone),
      timeout: DelegateOtpConfig.resendCooldown,
      forceResendingToken: forceResendingToken,
      verificationCompleted: (credential) async {
        callbackStarted = true;
        try {
          await _link(credential);
          autoVerified = true;
          onAutoVerified();
        } on PhoneOtpLinkException catch (error) {
          onFailed(error);
        } catch (_) {
          onFailed(
            const PhoneOtpLinkException(
              PhoneOtpLinkFailure.other,
              phoneOtpGenericMessage,
            ),
          );
        }
        finish();
      },
      verificationFailed: (exception) {
        callbackStarted = true;
        onFailed(phoneOtpExceptionForCode(exception.code));
        finish();
      },
      codeSent: (verificationId, resendToken) {
        callbackStarted = true;
        showManualEntry(verificationId, resendToken);
      },
      codeAutoRetrievalTimeout: (verificationId) {
        callbackStarted = true;
        onAutoRetrievalTimeout?.call();
        showManualEntry(verificationId, forceResendingToken);
        finish();
      },
    );
    // TAS-897: verifyPhoneNumber itself can fail before any callback ends
    // this send; without this the screen would spin forever. Once a callback
    // has started, it reports the outcome itself.
    unawaited(
      verifying.catchError((Object error) {
        if (completer.isCompleted || callbackStarted) return;
        debugPrint('verifyPhoneNumber failed: $error');
        onFailed(
          const PhoneOtpLinkException(
            PhoneOtpLinkFailure.other,
            phoneOtpGenericMessage,
          ),
        );
        finish();
      }),
    );

    return completer.future;
  }

  @override
  Future<void> confirmCode({
    required String verificationId,
    required String smsCode,
  }) {
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode.trim(),
    );
    return _link(credential);
  }

  /// One link at a time. A second caller (autofill racing instant
  /// verification) waits and does not send the credential again after the
  /// first link is accepted.
  Future<void> _link(PhoneAuthCredential credential) async {
    if (_linked) return;
    final pending = _linking;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {}
      if (_linked) return;
    }

    final run = _linkOnce(credential);
    _linking = run;
    try {
      await run;
      _linked = true;
    } finally {
      if (identical(_linking, run)) _linking = null;
    }
  }

  Future<void> _linkOnce(PhoneAuthCredential credential) async {
    final user = auth.currentUser;
    if (user == null) {
      throw const PhoneOtpLinkException(
        PhoneOtpLinkFailure.notSignedIn,
        phoneOtpNotSignedInMessage,
      );
    }

    // TAS-896: delegateLoginV2 linked the login phone on this user (sign-up
    // is disabled, so the code can only go to a number a user holds). Prove
    // possession with a phone sign-in on the same uid; the fresh ID token
    // (sign_in_provider phone) is what confirmDelegateOtp checks.
    if (linkedPhoneOf(user.phoneNumber) != null) {
      try {
        await user.reauthenticateWithCredential(credential);
        // The callable must carry the phone sign-in's token, not a cached one.
        await user.getIdToken(true);
      } on FirebaseAuthException catch (again) {
        throw _linkFailure(again.code, user);
      }
      await _confirmServerPossession();
      return;
    }

    try {
      await user.linkWithCredential(credential);
    } on FirebaseAuthException catch (error) {
      if (actionForLinkError(error.code) == PhoneOtpLinkAction.reauthenticate) {
        try {
          await user.reauthenticateWithCredential(credential);
        } on FirebaseAuthException catch (again) {
          throw _linkFailure(again.code, user);
        }
      } else {
        throw _linkFailure(error.code, user);
      }
    }

    await _confirmServerPossession();
  }

  /// Asks Cloud Functions to set otp_verified after a real phone link, then
  /// refreshes the ID token so Firestore rules see the claim. When the server
  /// is not enforcing OTP (no otp_required claim) a missing callable is
  /// ignored so local OTP UI still works before deploy.
  Future<void> _confirmServerPossession() async {
    final user = auth.currentUser;
    if (user == null) {
      throw const PhoneOtpLinkException(
        PhoneOtpLinkFailure.notSignedIn,
        phoneOtpNotSignedInMessage,
      );
    }

    final api = confirmOtpApi;
    if (api == null) {
      await user.getIdToken(true);
      return;
    }

    IdTokenResult token;
    try {
      token = await user.getIdTokenResult();
    } catch (_) {
      token = await user.getIdTokenResult(true);
    }
    final otpRequired = token.claims?['otp_required'] == true;

    try {
      await api.confirm();
      await user.getIdToken(true);
    } on ConfirmDelegateOtpException catch (error) {
      if (!otpRequired && error.reason == 'unavailable') {
        return;
      }
      // TAS-746: the screen words the error from the failure kind, so the
      // server reason must map to the matching kind, not only the message.
      final failure = failureForConfirmReason(error.reason);
      throw PhoneOtpLinkException(failure, messageForPhoneOtpFailure(failure));
    } catch (_) {
      if (!otpRequired) return;
      throw const PhoneOtpLinkException(
        PhoneOtpLinkFailure.other,
        phoneOtpGenericMessage,
      );
    }
  }
}

/// TAS-541: the uid is read only for `credential-already-in-use`, the one
/// code whose meaning depends on the session (dlg_ or not).
PhoneOtpLinkException _linkFailure(String code, User user) =>
    phoneOtpExceptionForCode(
      code,
      uid: code == 'credential-already-in-use' ? user.uid : null,
    );

/// Failure kind for a `confirmDelegateOtp` reason (TAS-746).
PhoneOtpLinkFailure failureForConfirmReason(String reason) {
  switch (reason) {
    case 'phone_mismatch':
      return PhoneOtpLinkFailure.credentialAlreadyInUse;
    case 'not_signed_in':
    // TAS-896: the login's OTP session is gone (used or 10 minutes old):
    // only a new sign-in opens another one.
    case 'otp_session_missing':
    case 'stale_phone_auth':
      return PhoneOtpLinkFailure.notSignedIn;
    default:
      return PhoneOtpLinkFailure.other;
  }
}

/// TAS-896: the linked phone on the signed-in user, or null.
@visibleForTesting
String? linkedPhoneOf(String? phoneNumber) {
  final phone = phoneNumber?.trim() ?? '';
  return phone.isEmpty ? null : phone;
}

/// TAS-896: the number the code goes to. The server linked the login phone
/// on the user (the same E.164 rules as [egyptianPhoneToE164]); when it did,
/// send to exactly that number, so the code never goes to a number no user
/// holds (17085 with sign-up disabled).
@visibleForTesting
String otpTargetPhone(String? linkedPhone, String typedE164) =>
    linkedPhoneOf(linkedPhone) ?? typedE164;

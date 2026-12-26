// TAS-112: sends the OTP to the NEW number and puts it on the delegate's
// Auth user. A user that already has a phone (login OTP) gets it replaced
// with updatePhoneNumber; otherwise the phone is linked. It never signs in
// with the phone credential, so the delegate custom-token uid stays.
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// How one [PhoneChangeOtpClient.sendCode] ended (TAS-928).
enum PhoneChangeSendResult {
  /// A code is on its way (or the auto-retrieval timed out with an id).
  sent,

  /// The send failed; `onFailed` has the reason. No new code was sent.
  failed,

  /// Android verified the number instantly and the phone is on the user.
  verified,
}

class PhoneChangeOtpClient {
  PhoneChangeOtpClient(this.auth, {this.probeAuth});

  final FirebaseAuth auth;

  /// TAS-1005: when set, the code is sent and proved on this second app's
  /// Auth (the server's probe user), not on the delegate's own user.
  final Future<FirebaseAuth> Function()? probeAuth;
  FirebaseAuth? _probe;
  String? _probeIdToken;

  /// TAS-1005: the probe user's ID token after a successful code, for
  /// confirmDelegatePhoneChange. Null on the old path.
  String? get probeIdToken => _probeIdToken;

  /// TAS-1005: this client proves the number on the probe user.
  bool get usesProbe => probeAuth != null;
  // TAS-928: kept across sends on purpose. When a resend fails no new SMS
  // went out, so the code the delegate has is still the one of the last
  // send that reached codeSent.
  String? _verificationId;
  int? _resendToken;

  // TAS-929: the phone goes on the user once. A later instant verification
  // (e.g. the first send's auto-retrieval finishing after a resend) or one
  // that races a typed code is ignored instead of linking / confirming twice.
  Future<void>? _applyInFlight;
  bool _cancelled = false;

  // TAS-928: «applied» is tied to the number. After an `expired` confirm the
  // sheet goes back to the form with the same client; a send to another
  // number must put that number on Auth, not skip it because the old one
  // was applied.
  String? _appliedPhone;
  String? _currentPhone;
  bool get _applied => _appliedPhone != null && _appliedPhone == _currentPhone;

  /// TAS-928: the number of the last send is already on the user. The sheet
  /// then turns «إعادة الإرسال» off (a new SMS would never be used).
  bool get isApplied => _applied;

  /// TAS-929: the sheet was closed. Callbacks that arrive later do nothing,
  /// so a late auto-retrieval cannot put the number on Auth without the
  /// server confirm.
  void cancel() => _cancelled = true;

  /// Completes when this send ends: the code was sent, the send failed
  /// (after [onFailed]), or the number was verified instantly (after the
  /// phone is on the user and [onAutoVerified] ran).
  Future<PhoneChangeSendResult> sendCode({
    required String e164Phone,
    bool resend = false,
    required void Function() onAutoVerified,
    required void Function(String code) onFailed,
  }) {
    final done = Completer<PhoneChangeSendResult>();
    var callbackStarted = false;
    if (e164Phone != _currentPhone) {
      // TAS-928: a new number; the old send's id and resend token are not
      // for it.
      _currentPhone = e164Phone;
      _verificationId = null;
      _resendToken = null;
    }
    // A callback of an older send to another number does nothing.
    bool stale() => e164Phone != _currentPhone;
    void finish(PhoneChangeSendResult result) {
      if (!done.isCompleted) done.complete(result);
    }

    void fail(String code) {
      if (!_cancelled) onFailed(code);
      finish(PhoneChangeSendResult.failed);
    }

    // TAS-1005: the probe app's Auth when this client uses one.
    final getAuth = probeAuth;
    final target = getAuth == null ? Future.value(auth) : getAuth();
    final verifying = target.then((a) {
      if (getAuth != null) _probe = a;
      return a.verifyPhoneNumber(
        phoneNumber: e164Phone,
        forceResendingToken: resend ? _resendToken : null,
        verificationCompleted: (credential) async {
          callbackStarted = true;
          // A typed code may be applying: wait for it. If it failed, this
          // credential (already verified by Android) is still used.
          // No await when nothing runs, so the next apply starts in this turn.
          if (_applyInFlight != null) await _waitForApply();
          if (_cancelled || stale()) {
            finish(PhoneChangeSendResult.sent);
            return;
          }
          if (_applied) {
            // Already on the user: no second link; the sheet's single-flight
            // confirm decides whether the server still needs a call.
            onAutoVerified();
            finish(PhoneChangeSendResult.verified);
            return;
          }
          try {
            await _applyOnce(credential, e164Phone);
            if (stale()) {
              // A send to another number started while this one was applying:
              // the pending request is not this number, so no server confirm.
              finish(PhoneChangeSendResult.sent);
              return;
            }
            // Even if the sheet closed meanwhile: the phone is on Auth now (or,
            // on the probe app, its token is kept and the server moves the
            // number), so the server confirm must still run (the sheet does it
            // without UI).
            onAutoVerified();
            finish(PhoneChangeSendResult.verified);
          } on FirebaseAuthException catch (e) {
            fail(e.code);
          } catch (_) {
            fail('unknown');
          }
        },
        verificationFailed: (e) {
          callbackStarted = true;
          if (stale()) {
            finish(PhoneChangeSendResult.failed);
            return;
          }
          fail(e.code);
        },
        codeSent: (verificationId, resendToken) {
          callbackStarted = true;
          if (!stale()) {
            _verificationId = verificationId;
            _resendToken = resendToken;
          }
          finish(PhoneChangeSendResult.sent);
        },
        codeAutoRetrievalTimeout: (verificationId) {
          callbackStarted = true;
          if (!stale()) _verificationId ??= verificationId;
          finish(PhoneChangeSendResult.sent);
        },
      );
    });
    // TAS-919 (same guard as TAS-897 in firebase_phone_otp.dart):
    // verifyPhoneNumber itself can fail before any callback ends this send;
    // without this the sheet would stay busy forever. Once a callback has
    // started, it reports the outcome itself.
    unawaited(
      verifying.catchError((Object error) {
        if (done.isCompleted || callbackStarted) return;
        debugPrint('verifyPhoneNumber failed: $error');
        fail(error is FirebaseAuthException ? error.code : 'unknown');
      }),
    );
    return done.future;
  }

  /// Throws [FirebaseAuthException] (e.g. invalid-verification-code).
  Future<void> confirmCode(String smsCode) async {
    // TAS-929: an instant verification may be applying or already put the
    // phone on the user; then the typed code is not applied again.
    // No await when nothing runs, so the next apply starts in this turn.
    if (_applyInFlight != null) await _waitForApply();
    if (_applied) return;
    final id = _verificationId;
    if (id == null) {
      throw FirebaseAuthException(code: 'missing-verification-id');
    }
    await _applyOnce(
      PhoneAuthProvider.credential(verificationId: id, smsCode: smsCode.trim()),
      _currentPhone,
    );
  }

  Future<void> _waitForApply() async {
    while (_applyInFlight != null) {
      try {
        await _applyInFlight;
      } catch (_) {
        // The caller that started it reports the error.
      }
    }
  }

  Future<void> _applyOnce(PhoneAuthCredential credential, String? phone) async {
    final running = _apply(credential);
    _applyInFlight = running;
    try {
      await running;
      _appliedPhone = phone;
    } finally {
      if (identical(_applyInFlight, running)) _applyInFlight = null;
    }
  }

  Future<void> _apply(PhoneAuthCredential credential) async {
    final probe = _probe;
    if (probe != null) {
      // TAS-1005: sign in to the probe user on the second app, keep its ID
      // token for the server, and sign that app out at once.
      final signedIn = await probe.signInWithCredential(credential);
      try {
        final token = await signedIn.user?.getIdToken();
        if (token == null || token.isEmpty) {
          throw FirebaseAuthException(code: 'user-not-found');
        }
        _probeIdToken = token;
      } finally {
        await probe.signOut();
      }
      return;
    }
    final user = auth.currentUser;
    if (user == null) throw FirebaseAuthException(code: 'user-not-found');
    final hasPhone = user.providerData.any(
      (p) => p.providerId == PhoneAuthProvider.PROVIDER_ID,
    );
    if (hasPhone) {
      await user.updatePhoneNumber(credential);
    } else {
      await user.linkWithCredential(credential);
    }
  }
}

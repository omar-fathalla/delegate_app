import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/auth/domain/invite_signup.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// TAS-1207: the calls of the invite sign-up page (docs/PHONE_INVITES.md).
class InviteSignupApi {
  const InviteSignupApi();

  /// Someone is signed in (a guest session does not count).
  /// The link may be what started the app, so this waits for Firebase to
  /// restore the saved user (TAS-287).
  Future<bool> hasSession() async {
    final auth = FirebaseAuth.instance;
    final user =
        auth.currentUser ??
        await auth.authStateChanges().first.timeout(
          const Duration(seconds: 3),
          onTimeout: () => null,
        );
    return user != null && !user.isAnonymous;
  }

  Future<SignupInvite?> load(String inviteId) async {
    final snap = await FirebaseFirestore.instance
        .collection('invites')
        .doc(inviteId)
        .get(const GetOptions(source: Source.server));
    final data = snap.data();
    if (data == null) return null;
    return SignupInvite.fromMap(inviteId, data);
  }

  /// Sends the code; returns the channel it went by.
  Future<String> sendCode(String inviteId) async {
    final d = await _call('requestInviteCode', {'inviteId': inviteId});
    return d['channel'] as String? ?? '';
  }

  /// Makes the account and claims the invite. The session it needs for that is
  /// closed again: the supervisor then signs in on the login page, which loads
  /// the profile, the role and the device like every other login.
  Future<void> register(
    SignupInvite invite, {
    required String name,
    required String password,
    String code = '',
  }) async {
    final d = await _call('registerInvitedAdmin', {
      'inviteId': invite.id,
      'displayName': name,
      'password': password,
      if (invite.byPhone) 'code': code,
    });
    final auth = FirebaseAuth.instance;
    try {
      await auth.signInWithEmailAndPassword(
        email: d['loginEmail'] as String? ?? invite.email,
        password: password,
      );
      await _call('claimInvite', {'inviteId': invite.id, 'displayName': name});
    } on FirebaseAuthException catch (e) {
      throw InviteSignupException(
        e.code == 'network-request-failed' ? 'network' : 'sign_in_failed',
      );
    } finally {
      await auth.signOut();
    }
  }

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, dynamic> data,
  ) async {
    try {
      final result = await FirebaseFunctions.instanceFor(
        region: 'us-central1',
      ).httpsCallable(name).call<Map<Object?, Object?>>(data);
      return Map<String, dynamic>.from(result.data);
    } on FirebaseFunctionsException catch (e) {
      final details = e.details;
      final reason = details is Map ? details['reason'] : null;
      throw InviteSignupException(
        reason is String
            ? reason
            : e.code == 'unavailable' || e.code == 'deadline-exceeded'
            ? 'network'
            : 'generic',
      );
    }
  }
}

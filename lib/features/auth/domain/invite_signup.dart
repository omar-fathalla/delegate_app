// TAS-1192 / TAS-1207: a company supervisor opens the invite link in the app.
import 'package:delegate_app/core/config/app_env.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// Remote Config switch of the in-app sign-up. Off by default: the link then
/// opens the same web page inside the app.
abstract final class InviteAppSignupConfig {
  static const String remoteKey = 'invite_app_signup_enabled';
  static const Duration _wait = Duration(seconds: 5);

  /// Test override.
  @visibleForTesting
  static bool? pinned;

  /// The link may be what started the app, so this waits for a fetch. Any
  /// failure, or a key that was never published, is off.
  static Future<bool> isEnabled() async {
    final override = pinned;
    if (override != null) return override;
    final FirebaseRemoteConfig remote;
    try {
      remote = FirebaseRemoteConfig.instance;
      await remote.fetchAndActivate().timeout(_wait).catchError((_) => false);
      return remote.getBool(remoteKey);
    } catch (_) {
      return false;
    }
  }
}

/// The admin website that owns the invite links.
abstract final class InviteLinks {
  static const String path = '/finish-signup';
  static const String host = AppEnv.isDev
      ? 'tashil-admin-dev.web.app'
      : 'tashil.sw-point.com';

  static Uri signup(String inviteId) =>
      Uri.https(host, path, {if (inviteId.isNotEmpty) 'inviteId': inviteId});
  static final Uri phoneReset = Uri.https(host, '/phone-reset');
}

/// The server makes an email on this domain for an account invited by phone
/// (functions/src/phone_invite_logic.ts). Never show it.
bool isInternalLoginEmail(String? email) =>
    (email ?? '').trim().toLowerCase().endsWith('@phone.tashil.invalid');

/// The email to show: empty for an account without one.
String shownEmail(Object? email) =>
    email is String && !isInternalLoginEmail(email) ? email.trim() : '';

/// What the page needs from `invites/{id}`.
class SignupInvite {
  const SignupInvite({
    required this.id,
    required this.channel,
    required this.role,
    required this.phone,
    required this.email,
    required this.company,
    required this.pending,
  });

  factory SignupInvite.fromMap(
    String id,
    Map<String, dynamic> d, {
    required DateTime now,
    DateTime? expiresAt,
  }) {
    String s(String key) => d[key] is String ? (d[key] as String).trim() : '';
    return SignupInvite(
      id: id,
      channel: s('channel'),
      role: s('roleToAssign'),
      phone: s('phoneNumber'),
      email: s('email'),
      company: s('companyName'),
      pending:
          s('status') == 'pending' &&
          expiresAt != null &&
          expiresAt.isAfter(now),
    );
  }

  final String id, channel, role, phone, email, company;
  final bool pending;

  /// WhatsApp / SMS: the account needs a code sent to the phone.
  bool get byPhone => channel == 'sms' || channel == 'whatsapp';

  /// A chain admin works on the website, and an invite without a channel is
  /// an old email one: both keep the web page.
  bool get inApp =>
      role == 'company-admin' &&
      phone.isNotEmpty &&
      (byPhone || (channel == 'email' && email.isNotEmpty));
}

/// A refusal, with the server's reason (`code_wrong`, `invite_expired`, ...).
class InviteSignupException implements Exception {
  const InviteSignupException(this.reason);
  final String reason;

  /// A retry can never fix these.
  bool get isFinal => const {
    'invite_already_claimed',
    'invite_not_pending',
    'invite_expired',
    'invite_not_found',
    'invite_invalid',
    'scope_deleting',
    'scope_not_found',
  }.contains(reason);

  @override
  String toString() => 'InviteSignupException($reason)';
}

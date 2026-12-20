part of 'auth_bloc.dart';

abstract class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object> get props => [];
}

class LoginRequested extends AuthEvent {
  final String phoneNumber;
  final String password;
  final bool rememberMe;
  final LoginMode mode;

  const LoginRequested({
    required this.phoneNumber,
    required this.password,
    this.rememberMe = false,
    this.mode = LoginMode.auto,
  });

  @override
  List<Object> get props => [phoneNumber, password, rememberMe, mode];
}

class CheckAutoLoginRequested extends AuthEvent {}

/// TAS-831: the signed-in user's own data changed (profile photo, name,
/// email, phone). Replaces the user in [AuthAuthenticated] without a new
/// auto-login, which needs the saved copy and signed out a user who did not
/// choose «تذكرني». Without [delegate], the in-memory session is used.
class AuthDelegateUpdated extends AuthEvent {
  const AuthDelegateUpdated([this.delegate]);

  final Delegate? delegate;

  @override
  List<Object> get props => [?delegate];
}

/// Splash «تسجيل الدخول»: abandon any in-flight auto-login, clear the local
/// session and cache (no device unbind), then go to login.
class AutoLoginCancelled extends AuthEvent {
  const AutoLoginCancelled();
}

class AnonymousSessionDetected extends AuthEvent {
  const AnonymousSessionDetected();
}

class LogoutRequested extends AuthEvent {
  final String? userId;

  const LogoutRequested({this.userId});

  @override
  List<Object> get props => [userId ?? ''];
}

class PhoneOtpVerified extends AuthEvent {
  const PhoneOtpVerified();
}

class PhoneOtpCancelled extends AuthEvent {
  const PhoneOtpCancelled();
}

/// The TOTP code of [AuthMfaRequired] was accepted (TAS-207).
class MfaVerified extends AuthEvent {
  const MfaVerified();
}

/// The user left the TOTP step; back to the password form (TAS-207).
class MfaCancelled extends AuthEvent {
  const MfaCancelled();
}

class OrganizationSelected extends AuthEvent {
  final Delegate delegate;
  final bool rememberMe;

  const OrganizationSelected({
    required this.delegate,
    required this.rememberMe,
  });

  @override
  List<Object> get props => [delegate, rememberMe];
}

/// TAS-583: Firebase Auth lost its user while the app was signed in.
class SessionLostDetected extends AuthEvent {
  const SessionLostDetected();
}

/// TAS-1037: the server reports the watched delegate doc as deleted.
class DelegateDocMissingDetected extends AuthEvent {
  const DelegateDocMissingDetected(this.delegate);

  final Delegate delegate;

  @override
  List<Object> get props => [delegate];
}

class HeldSessionDetected extends AuthEvent {
  const HeldSessionDetected({this.message, this.messageKind});

  final String? message;
  final DelegateMessage? messageKind;

  @override
  List<Object> get props => [message ?? '', messageKind?.name ?? ''];
}

part of 'auth_bloc.dart';

abstract class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object> get props => [];
}

class AuthInitial extends AuthState {}

class AuthLoading extends AuthState {}

class AuthPhoneOtpRequired extends AuthState {
  final List<Delegate> delegates;
  final bool rememberMe;
  final String e164Phone;

  const AuthPhoneOtpRequired({
    required this.delegates,
    required this.rememberMe,
    required this.e164Phone,
  });

  @override
  List<Object> get props => [delegates, rememberMe, e164Phone];
}

/// TAS-207: the staff password was right and the account has TOTP
/// two-step verification. The screen asks for the code, calls
/// [challenge].resolve, then sends [MfaVerified].
class AuthMfaRequired extends AuthState {
  final MfaRequiredFailure challenge;
  final bool rememberMe;

  const AuthMfaRequired({required this.challenge, required this.rememberMe});

  @override
  List<Object> get props => [challenge, rememberMe];
}

class AuthOrganizationSelectionRequired extends AuthState {
  final List<Delegate> delegates;
  final bool rememberMe;

  const AuthOrganizationSelectionRequired({
    required this.delegates,
    required this.rememberMe,
  });

  @override
  List<Object> get props => [delegates, rememberMe];
}

class AuthAuthenticated extends AuthState {
  final Delegate delegate;

  /// TAS-1040: the session just moved to [delegate], a live chain copy,
  /// because the copy it was on was deleted while the app was open. The
  /// app goes to that copy's home (screens hold the old copy).
  final bool rebound;

  const AuthAuthenticated({required this.delegate, this.rebound = false});

  @override
  List<Object> get props => [delegate, rebound];
}

class AuthUnauthenticated extends AuthState {
  final String? message;

  /// The delegate message to show instead of [message] (TAS-449), with
  /// [detail] (the administration's own reason for a forced sign-out).
  final DelegateMessage? messageKind;
  final String? detail;

  /// Set when the user confirmed logout. Listeners use this to go to `/login`
  /// once, without treating it as a restored anonymous session.
  final bool fromLogout;

  const AuthUnauthenticated({
    this.message,
    this.fromLogout = false,
    this.messageKind,
    this.detail,
  });

  @override
  List<Object> get props => [
    message ?? '',
    fromLogout,
    messageKind?.name ?? '',
    detail ?? '',
  ];
}

class AuthError extends AuthState {
  final String message;
  final String? code;

  /// TAS-457: set for `device_mismatch` (who to call, since when).
  final DeviceMismatchFailure? deviceMismatch;

  const AuthError({required this.message, this.code, this.deviceMismatch});

  @override
  List<Object> get props => [message, code ?? '', deviceMismatch ?? ''];
}

class AuthDeviceMismatchState extends AuthState {
  final Delegate delegate;
  final String? boundDeviceModel;
  final String? currentDeviceModel;
  final String message;

  const AuthDeviceMismatchState({
    required this.delegate,
    this.boundDeviceModel,
    this.currentDeviceModel,
    required this.message,
  });

  @override
  List<Object> get props => [
    delegate,
    boundDeviceModel ?? '',
    currentDeviceModel ?? '',
    message,
  ];
}

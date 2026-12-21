import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:delegate_app/core/config/debug_stall.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/usecases/usecase.dart';
import 'package:delegate_app/core/services/device_binding_service.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/auth/domain/delegate_login_validator.dart';
import 'package:delegate_app/features/auth/domain/delegate_otp_config.dart';
import 'package:delegate_app/features/auth/domain/mfa_required_failure.dart';
import 'package:delegate_app/core/services/firestore_session_subscriptions.dart';
import 'package:delegate_app/features/auth/domain/usecases/login.dart';
import 'package:delegate_app/features/auth/domain/usecases/check_auto_login.dart';
import 'package:delegate_app/features/auth/domain/usecases/logout.dart';
import 'package:delegate_app/features/auth/domain/usecases/cache_delegate.dart';
import 'package:delegate_app/features/auth/domain/usecases/cache_all_delegates.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';

part 'auth_event.dart';
part 'auth_state.dart';

/// TAS-1040: starts the live status listener on a delegate's chain copy
/// (test seam; the app uses [SessionManagementService.watchDelegateStatus]).
typedef DelegateStatusWatch =
    void Function({
      required Delegate delegate,
      required void Function(String reason, DelegateMessage kind) onHeld,
      void Function()? onMissing,
    });

void _watchDelegateStatus({
  required Delegate delegate,
  required void Function(String reason, DelegateMessage kind) onHeld,
  void Function()? onMissing,
}) {
  SessionManagementService.watchDelegateStatus(
    delegate: delegate,
    onHeld: onHeld,
    onMissing: onMissing,
  );
}

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  /// Shown when a leftover anonymous Firebase session is signed out.
  static const freshSignInMessage =
      'انتهت جلسة الدخول السابقة. يرجى تسجيل الدخول من جديد.\n'
      'Your previous session has ended. Please sign in again.';

  /// Shown when a cached delegate has no Firebase sign-in on this phone,
  /// e.g. after Android restored the app data on a new phone (TAS-287).
  static const sessionLostMessage =
      'انتهت جلستك على هذا الجهاز. سجّل الدخول برقم الموبايل والرقم القومي.\n'
      'Your session on this phone has ended. Please sign in again.';

  /// TAS-581: the same for a staff account, which signs in with a password.
  static const staffSessionLostMessage =
      'انتهت جلستك على هذا الجهاز. سجّل الدخول برقم الموبايل وكلمة المرور.\n'
      'Your session on this phone has ended. Please sign in again.';

  /// The «session lost» text for [role] (TAS-581).
  static String sessionLostMessageFor(UserRole role) =>
      role == UserRole.delegate ? sessionLostMessage : staffSessionLostMessage;

  final Login loginUseCase;
  final CheckAutoLogin checkAutoLoginUseCase;
  final Logout logoutUseCase;
  final CacheDelegate cacheDelegateUseCase;
  final CacheAllDelegates cacheAllDelegatesUseCase;
  final bool Function()? isAnonymousSession;
  final Future<void> Function()? signOutAuth;
  final Stream<bool>? anonymousSessionRestored;

  /// TAS-583: whether Firebase Auth has a user, distinct. A null user while
  /// signed in means the session is gone (revoked, disabled, deleted).
  final Stream<bool>? authUserPresent;

  /// Time to let Firebase settle before acting on a lost user (a re-sign-in,
  /// e.g. changing the password, may pass through null). Tests set zero.
  static Duration sessionLostGrace = const Duration(seconds: 2);

  /// Resolves whether Firebase Auth has a signed-in user on this device.
  /// Null skips the check (older tests). Wired to FirebaseAuth in DI.
  final Future<bool> Function()? hasAuthUser;

  /// TAS-1037: forces an ID token refresh and says whether the server
  /// refused it (refresh token revoked, user disabled or deleted). Network
  /// errors are false. Null skips the check (older tests). Wired to
  /// [SessionManagementService.authTokenRevoked] in DI.
  final Future<bool> Function()? authTokenRevoked;

  /// TAS-1037: after the server reports the delegate's doc gone, the full
  /// session check runs after each of these waits until one says invalid.
  /// The first wait lets a delete-then-recreate (autoLink) settle; the
  /// later ones give `onDelegateLinkDeleted` time to revoke the session
  /// (about 6 s after the delete on tashil-dev). Tests set zero waits.
  static List<Duration> missingDocRechecks = const [
    Duration(seconds: 3),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  /// Test seams; default to the real services.
  final Future<SessionVerificationResult> Function(Delegate delegate)
  sessionCheck;
  final Future<DeviceVerificationResult> Function(Delegate delegate)
  deviceCheck;

  /// TAS-1040: saves the chain copy the session moved to, without creating
  /// a saved copy for a user who skipped «تذكرني» (`RefreshCachedDelegate`
  /// in DI). Null skips the save (older tests).
  final Future<void> Function(Delegate delegate)? refreshCachedDelegate;

  /// TAS-946: on every [AuthUnauthenticated], drops the in-memory chain list
  /// and a saved one no remembered user owns
  /// (`AuthLocalDataSource.forgetUnsavedAllDelegates` in DI). Null skips it
  /// (older tests).
  final void Function()? forgetUnsavedAllDelegates;

  /// TAS-1040: the live status listener (test seam).
  final DelegateStatusWatch watchDelegate;

  StreamSubscription<bool>? _anonymousAuthSub;
  StreamSubscription<bool>? _authUserSub;
  StreamSubscription<Delegate>? _sessionCopySub;

  /// True after the user confirms logout, until the next successful sign-in.
  /// Blocks cache restore and the anonymous-session handler from navigating
  /// again or signing the user back in.
  bool _explicitLogout = false;

  /// Bumped per auto-login run and on cancel; a run whose generation is stale
  /// must not log out or emit.
  int _autoLoginGen = 0;

  AuthBloc({
    required this.loginUseCase,
    required this.checkAutoLoginUseCase,
    required this.logoutUseCase,
    required this.cacheDelegateUseCase,
    required this.cacheAllDelegatesUseCase,
    this.isAnonymousSession,
    this.signOutAuth,
    this.anonymousSessionRestored,
    this.authUserPresent,
    this.hasAuthUser,
    this.authTokenRevoked,
    this.refreshCachedDelegate,
    this.forgetUnsavedAllDelegates,
    Future<SessionVerificationResult> Function(Delegate delegate)? sessionCheck,
    Future<DeviceVerificationResult> Function(Delegate delegate)? deviceCheck,
    DelegateStatusWatch? watchDelegate,
    Stream<Delegate>? sessionCopyChanges,
  }) : watchDelegate = watchDelegate ?? _watchDelegateStatus,
       sessionCheck =
           sessionCheck ??
           ((d) => SessionManagementService.checkSessionStatus(delegate: d)),
       deviceCheck =
           deviceCheck ??
           ((d) => DeviceBindingService.verifyOrBindDevice(delegate: d)),
       super(AuthInitial()) {
    on<LoginRequested>(_onLoginRequested);
    // restartable: a Retry while a check is in flight cancels the old
    // handler (its emits become no-ops) and runs a fresh one.
    on<CheckAutoLoginRequested>(_onCheckAutoLogin, transformer: restartable());
    on<AuthDelegateUpdated>(_onDelegateUpdated);
    on<AutoLoginCancelled>(_onAutoLoginCancelled);
    on<LogoutRequested>(_onLogoutRequested);
    on<OrganizationSelected>(_onOrganizationSelected);
    on<AnonymousSessionDetected>(_onAnonymousSessionDetected);
    on<HeldSessionDetected>(_onHeldSessionDetected);
    on<SessionLostDetected>(_onSessionLostDetected);
    on<DelegateDocMissingDetected>(
      _onDelegateDocMissing,
      transformer: droppable(),
    );
    on<PhoneOtpVerified>(_onPhoneOtpVerified);
    on<PhoneOtpCancelled>(_onPhoneOtpCancelled);
    on<MfaVerified>(_onMfaVerified);
    on<MfaCancelled>(_onMfaCancelled);

    final restored = anonymousSessionRestored;
    if (restored != null) {
      _anonymousAuthSub = restored.listen((isAnonymous) {
        if (isAnonymous) add(const AnonymousSessionDetected());
      }, onError: (_) {});
    }
    final present = authUserPresent;
    if (present != null) {
      _authUserSub = present.listen((hasUser) {
        if (!hasUser && !isClosed) add(const SessionLostDetected());
      }, onError: (_) {});
    }
    // TAS-1040: a chain switch (by hand, by location, or its undo) moves
    // CurrentSession; the signed-in state and the live listener follow.
    _sessionCopySub = (sessionCopyChanges ?? CurrentSession.changes).listen((
      copy,
    ) {
      final current = state;
      if (isClosed || _explicitLogout || current is! AuthAuthenticated) {
        return;
      }
      if (_sameCopy(current.delegate, copy)) return;
      add(AuthDelegateUpdated(copy));
    }, onError: (_) {});
  }

  static bool _sameCopy(Delegate a, Delegate b) =>
      SessionManagementService.delegateDocPath(a) ==
      SessionManagementService.delegateDocPath(b);

  void _startHoldWatch(Delegate delegate) {
    if (delegate.role != UserRole.delegate) {
      // TAS-1040: a switch to a copy that is not watched (another role)
      // must not leave the old delegate copy's listener running.
      FirestoreSessionSubscriptions.instance
          .cancel(SessionManagementService.delegateHoldWatchKey)
          .ignore();
      return;
    }
    try {
      watchDelegate(
        delegate: delegate,
        onHeld: (reason, kind) {
          if (isClosed) return;
          add(HeldSessionDetected(message: reason, messageKind: kind));
        },
        onMissing: () {
          if (isClosed) return;
          add(DelegateDocMissingDetected(delegate));
        },
      );
    } catch (_) {}
  }

  Future<void> _onHeldSessionDetected(
    HeldSessionDetected event,
    Emitter<AuthState> emit,
  ) async {
    if (state is AuthUnauthenticated) return;
    _explicitLogout = true;
    try {
      await FirestoreSessionSubscriptions.instance.cancelAll();
    } catch (_) {}
    emit(
      AuthUnauthenticated(
        message: event.message ?? SessionManagementService.heldSessionMessage,
        fromLogout: true,
        messageKind: event.messageKind ?? DelegateMessage.accountStopped,
      ),
    );
    try {
      await logoutUseCase(const LogoutParams());
    } catch (_) {}
    try {
      await signOutAuth?.call();
    } catch (_) {}
  }

  /// TAS-1037: the server says the watched delegate doc is gone. Never sign
  /// out on that alone (another chain copy, a move, a delete-then-recreate):
  /// run the full session check again after each [missingDocRechecks]
  /// wait. It reads the doc from the server, then the person's other live
  /// copies, then asks the server whether the session was revoked. Only an
  /// invalid result signs out, with that result's message.
  Future<void> _onDelegateDocMissing(
    DelegateDocMissingDetected event,
    Emitter<AuthState> emit,
  ) async {
    // TAS-1040: a switch to another copy while re-checking ends the
    // re-check; the new copy has its own listener.
    bool stillOnDeletedCopy() {
      final current = state;
      return current is AuthAuthenticated &&
          !_explicitLogout &&
          _sameCopy(current.delegate, event.delegate);
    }

    for (final wait in missingDocRechecks) {
      if (!stillOnDeletedCopy()) return;
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      if (!stillOnDeletedCopy()) return;
      final SessionVerificationResult result;
      try {
        result = await sessionCheck(event.delegate);
      } catch (_) {
        continue;
      }
      if (result.isValid) {
        final copy = result.liveCopy;
        if (copy == null) continue;
        // TAS-1040: the own copy is gone but a live copy in the same
        // company passed the checks: move the session there.
        final current = state;
        if (current is! AuthAuthenticated || !stillOnDeletedCopy()) return;
        if (!isSameSignedInPerson(current.delegate, copy)) return;
        // The same device check a cold start on that copy runs. A mismatch
        // does not sign out here (the copy's mirror may lag); the session
        // stays and the next cold start decides, as it would anyway.
        try {
          if ((await deviceCheck(copy)).isMismatched) return;
        } catch (_) {
          return;
        }
        if (!stillOnDeletedCopy()) return;
        emit(AuthAuthenticated(delegate: copy, rebound: true));
        _startHoldWatch(copy);
        try {
          await refreshCachedDelegate?.call(copy);
        } catch (_) {}
        return;
      }
      if (!stillOnDeletedCopy()) return;
      _explicitLogout = true;
      try {
        await FirestoreSessionSubscriptions.instance.cancelAll();
      } catch (_) {}
      emit(
        AuthUnauthenticated(
          message: result.reason,
          fromLogout: true,
          messageKind: result.messageKind,
          detail: result.adminReason,
        ),
      );
      try {
        await logoutUseCase(const LogoutParams());
      } catch (_) {}
      try {
        await signOutAuth?.call();
      } catch (_) {}
      return;
    }
  }

  /// TAS-583: the Firebase user went away while signed in. Only a signed-in
  /// state reacts (login, OTP, MFA, auto-login and explicit logout pass
  /// through null on purpose), after a short grace and a second check.
  Future<void> _onSessionLostDetected(
    SessionLostDetected event,
    Emitter<AuthState> emit,
  ) async {
    if (state is! AuthAuthenticated || _explicitLogout) return;
    if (sessionLostGrace > Duration.zero) {
      await Future<void>.delayed(sessionLostGrace);
    }
    final current = state;
    if (current is! AuthAuthenticated || _explicitLogout) return;
    final check = hasAuthUser;
    if (check == null || await check()) return;
    if (state is! AuthAuthenticated || _explicitLogout) return;
    _explicitLogout = true;
    try {
      await FirestoreSessionSubscriptions.instance.cancelAll();
    } catch (_) {}
    emit(
      AuthUnauthenticated(
        message: sessionLostMessageFor(current.delegate.role),
        fromLogout: true,
      ),
    );
    // The token docs cannot be deleted without a user (rules need
    // signedIn()); the reads are guarded and deleteToken still drops this
    // device's FCM token, so the old account's pushes stop arriving.
    try {
      await logoutUseCase(LogoutParams(userId: current.delegate.uid));
    } catch (_) {}
  }

  /// TAS-831: only a running session takes the update, and only for the
  /// same person (see [isSameSignedInPerson]). TAS-1040: another chain copy
  /// (a switch) moves the live status listener to that copy.
  void _onDelegateUpdated(AuthDelegateUpdated event, Emitter<AuthState> emit) {
    final current = state;
    final next = event.delegate ?? CurrentSession.delegate;
    if (current is! AuthAuthenticated || next == null) return;
    if (!isSameSignedInPerson(current.delegate, next)) return;
    final moved = !_sameCopy(current.delegate, next);
    emit(AuthAuthenticated(delegate: next));
    if (moved) _startHoldWatch(next);
  }

  /// TAS-548: keep the signed-in user in memory for this run, whether or
  /// not «تذكرني» saved it (the marketing company scope reads it).
  @override
  void onChange(Change<AuthState> change) {
    super.onChange(change);
    final next = change.nextState;
    if (next is AuthAuthenticated) {
      CurrentSession.set(next.delegate);
    } else if (next is AuthUnauthenticated) {
      CurrentSession.clear();
      // TAS-946: also cleans a list an older build saved without «تذكرني»
      // (auto-login found no saved user, so no logout ran).
      try {
        forgetUnsavedAllDelegates?.call();
      } catch (_) {}
    }
  }

  @override
  Future<void> close() {
    _anonymousAuthSub?.cancel();
    _authUserSub?.cancel();
    _sessionCopySub?.cancel();
    return super.close();
  }

  Future<void> _onLoginRequested(
    LoginRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    final result = await loginUseCase(
      LoginParams(
        phoneNumber: event.phoneNumber,
        password: event.password,
        rememberMe: event.rememberMe,
        mode: event.mode,
      ),
    );

    await result.fold(
      (failure) async {
        if (failure is MfaRequiredFailure &&
            failure.pendingDelegates.isNotEmpty) {
          emit(
            AuthMfaRequired(challenge: failure, rememberMe: event.rememberMe),
          );
          return;
        }
        emit(
          AuthError(
            message: failure.message,
            code: failure is AuthFailure ? failure.code : null,
            deviceMismatch: failure is DeviceMismatchFailure ? failure : null,
          ),
        );
      },
      (delegates) async {
        _explicitLogout = false;
        await cacheAllDelegatesUseCase(delegates);

        if (delegateLoginNeedsPhoneOtp(delegates)) {
          final e164 = egyptianPhoneToE164(event.phoneNumber);
          if (e164 == null) {
            await _signOutIncompleteSession();
            emit(
              const AuthError(
                message: 'تعذر إرسال رمز التحقق لهذا الرقم.',
                code: 'invalid_phone',
              ),
            );
            return;
          }
          emit(
            AuthPhoneOtpRequired(
              delegates: delegates,
              rememberMe: event.rememberMe,
              e164Phone: e164,
            ),
          );
          return;
        }

        await _continueAfterCredentials(
          delegates: delegates,
          rememberMe: event.rememberMe,
          emit: emit,
        );
      },
    );
  }

  Future<void> _onPhoneOtpVerified(
    PhoneOtpVerified event,
    Emitter<AuthState> emit,
  ) async {
    final pending = state;
    if (pending is! AuthPhoneOtpRequired) return;
    await _continueAfterCredentials(
      delegates: pending.delegates,
      rememberMe: pending.rememberMe,
      emit: emit,
    );
  }

  Future<void> _onPhoneOtpCancelled(
    PhoneOtpCancelled event,
    Emitter<AuthState> emit,
  ) async {
    await _signOutIncompleteSession();
    emit(const AuthUnauthenticated(fromLogout: true));
  }

  Future<void> _onMfaVerified(
    MfaVerified event,
    Emitter<AuthState> emit,
  ) async {
    final pending = state;
    if (pending is! AuthMfaRequired) return;
    final pendingDelegates = pending.challenge.pendingDelegates;
    // TAS-314: the pending profile may be the email-only placeholder; now
    // that the user is signed in, load the full profile.
    final resolved = await loginUseCase.resolveSignedInStaff(
      pendingDelegates.first.phoneNumber,
      pendingDelegates,
    );
    final delegates = resolved.fold((_) => null, (d) => d);
    if (delegates == null) {
      await _signOutIncompleteSession();
      final failure = resolved.fold((f) => f, (_) => null);
      emit(
        AuthError(
          message: failure?.message ?? '',
          code: failure is AuthFailure ? failure.code : null,
        ),
      );
      return;
    }
    _explicitLogout = false;
    await cacheAllDelegatesUseCase(delegates);
    await _continueAfterCredentials(
      delegates: delegates,
      rememberMe: pending.rememberMe,
      emit: emit,
    );
  }

  Future<void> _onMfaCancelled(
    MfaCancelled event,
    Emitter<AuthState> emit,
  ) async {
    if (state is! AuthMfaRequired) return;
    await _signOutIncompleteSession();
    emit(const AuthUnauthenticated(fromLogout: true));
  }

  Future<void> _signOutIncompleteSession() async {
    _explicitLogout = true;
    try {
      await logoutUseCase(const LogoutParams());
    } catch (_) {}
  }

  Future<void> _continueAfterCredentials({
    required List<Delegate> delegates,
    required bool rememberMe,
    required Emitter<AuthState> emit,
  }) async {
    final uniqueOrgs = <String, List<Delegate>>{};
    for (final d in delegates) {
      final orgKey = d.organizationUID.isNotEmpty
          ? d.organizationUID
          : d.organizationName;
      uniqueOrgs.putIfAbsent(orgKey, () => []).add(d);
    }

    if (uniqueOrgs.length <= 1) {
      final orgDelegates = uniqueOrgs.isNotEmpty
          ? uniqueOrgs.values.first
          : delegates;
      final delegate = orgDelegates.firstWhere(
        (d) =>
            d.status == DelegateStatus.approved ||
            d.status == DelegateStatus.active,
        orElse: () => orgDelegates.first,
      );

      if (rememberMe) {
        await cacheDelegateUseCase(delegate);
      }

      final device = await deviceCheck(delegate);
      if (device.isMismatched) {
        emit(
          AuthDeviceMismatchState(
            delegate: delegate,
            boundDeviceModel: device.boundDeviceModel,
            currentDeviceModel: device.currentDeviceModel,
            message: device.message ?? 'هذا الحساب مقترن بجهاز آخر',
          ),
        );
        return;
      }

      SessionManagementService.clearReLoginFlag(
        delegateUid: delegate.uid,
        organizationUID: delegate.organizationUID,
        companyUID: delegate.companyUID,
      ).ignore();

      emit(AuthAuthenticated(delegate: delegate));
      _startHoldWatch(delegate);
      return;
    }

    final distinctDelegates = uniqueOrgs.values.map((orgDelegates) {
      return orgDelegates.firstWhere(
        (d) =>
            d.status == DelegateStatus.approved ||
            d.status == DelegateStatus.active,
        orElse: () => orgDelegates.first,
      );
    }).toList();

    emit(
      AuthOrganizationSelectionRequired(
        delegates: distinctDelegates,
        rememberMe: rememberMe,
      ),
    );
  }

  Future<void> _onAnonymousSessionDetected(
    AnonymousSessionDetected event,
    Emitter<AuthState> emit,
  ) async {
    if (_explicitLogout) return;
    await _signOutAnonymousSession(emit);
  }

  Future<void> _signOutAnonymousSession(Emitter<AuthState> emit) async {
    final stillAnonymous = isAnonymousSession?.call() == true;
    if (!stillAnonymous && state is AuthAuthenticated) return;

    if (stillAnonymous) {
      try {
        await signOutAuth?.call();
      } catch (_) {}
    }
    try {
      await logoutUseCase(const LogoutParams());
    } catch (_) {}

    final current = state;
    if (current is AuthUnauthenticated &&
        current.message == freshSignInMessage) {
      return;
    }
    emit(const AuthUnauthenticated(message: freshSignInMessage));
  }

  Future<void> _onCheckAutoLogin(
    CheckAutoLoginRequested event,
    Emitter<AuthState> emit,
  ) async {
    if (_explicitLogout) {
      emit(const AuthUnauthenticated(fromLogout: true));
      return;
    }
    final gen = ++_autoLoginGen;
    emit(AuthLoading());
    if (isAnonymousSession?.call() == true) {
      await _signOutAnonymousSession(emit);
      return;
    }
    if (debugStallActive) {
      // DEV-only (?debugStall=1): hang auto-login so the splash stall UI can
      // be exercised. Compiled out of prod (AppEnv.isDev is const false).
      await Completer<void>().future;
    }
    Delegate? cached;
    final _AutoLoginDecision decision;
    try {
      decision = await _resolveAutoLogin(
        (d) => cached = d,
        gen,
      ).timeout(autoLoginTimeout);
    } on TimeoutException {
      if (gen != _autoLoginGen) return;
      // Network hang: never log out or unbind on a timeout. Keep the cached
      // session if we have one; otherwise send the user to login.
      final d = cached;
      if (d != null && _delegateSessionBlockedOnWeb(d)) {
        try {
          await logoutUseCase(const LogoutParams());
        } catch (_) {}
        emit(
          const AuthUnauthenticated(
            message: WebRuntimePolicy.delegateLoginWebMessage,
          ),
        );
        return;
      }
      emit(
        d != null
            ? AuthAuthenticated(delegate: d)
            : const AuthUnauthenticated(),
      );
      if (d != null) _startHoldWatch(d);
      return;
    }
    if (gen != _autoLoginGen) return;
    if (decision.logout) {
      await logoutUseCase(const LogoutParams());
    }
    emit(decision.state);
    final authed = decision.state;
    if (authed is AuthAuthenticated) {
      _startHoldWatch(authed.delegate);
      // TAS-1040: the saved copy was deleted; remember the live one.
      if (decision.rebound) {
        try {
          await refreshCachedDelegate?.call(authed.delegate);
        } catch (_) {}
      }
    }
  }

  Future<void> _onAutoLoginCancelled(
    AutoLoginCancelled event,
    Emitter<AuthState> emit,
  ) async {
    _autoLoginGen++; // any in-flight auto-login result is now ignored
    try {
      await logoutUseCase(const LogoutParams());
    } catch (_) {}
    emit(const AuthUnauthenticated());
  }

  /// Overall cap on auto-login (cache read + session check + device check).
  static Duration autoLoginTimeout = const Duration(seconds: 10);

  /// Computes the auto-login outcome without emitting or logging out, so a
  /// late result after [autoLoginTimeout] has no side effects.
  Future<_AutoLoginDecision> _resolveAutoLogin(
    void Function(Delegate) onCached,
    int gen,
  ) async {
    final result = await checkAutoLoginUseCase(NoParams());
    final delegate = result.fold((_) => null, (d) => d);
    if (delegate == null) {
      // TAS-1073: nothing remembered («تذكرني» off) but Firebase still has a
      // user from the last run: close it, so the next sign-in starts a new
      // session and nothing keeps acting as the person who chose not to be
      // remembered. Not on a cache read failure (Left): that proves nothing.
      final check = hasAuthUser;
      final cacheReadOk = result.isRight();
      if (cacheReadOk && check != null) {
        bool signedIn;
        try {
          signedIn = await check();
        } catch (_) {
          signedIn = false;
        }
        if (signedIn) {
          return const _AutoLoginDecision(AuthUnauthenticated(), logout: true);
        }
      }
      return const _AutoLoginDecision(AuthUnauthenticated());
    }
    // A cached delegate session must not land on /home in the web build.
    // Device binding is bypassed on web, so reject the role here and sign out.
    if (_delegateSessionBlockedOnWeb(delegate)) {
      return const _AutoLoginDecision(
        AuthUnauthenticated(message: WebRuntimePolicy.delegateLoginWebMessage),
        logout: true,
      );
    }
    onCached(delegate);

    // 0. A cached session with no Firebase user can read nothing and every
    // write is permission-denied (TAS-286). Send them to sign in again.
    // TAS-300: staff too (a company supervisor hit «خطأ في الصلاحيات» on
    // photo permissions with an empty list): every staff account signs in to
    // Firebase with email + password, so a missing user is a lost session.
    final check = hasAuthUser;
    if (check != null && !await check()) {
      return _AutoLoginDecision(
        AuthUnauthenticated(message: sessionLostMessageFor(delegate.role)),
        logout: true,
      );
    }

    // TAS-1037: the session checks read with the current ID token, which
    // stays valid up to an hour after the server revoked the session (e.g.
    // the delegate was deleted from every chain). A forced refresh, run
    // next to the checks, says it now; network errors keep the session.
    final revoked = delegate.role == UserRole.delegate
        ? authTokenRevoked?.call().then((v) => v, onError: (_) => false)
        : null;

    // 1. فحص إبطال الجلسة أو الخروج الإجباري من الإدارة
    final session = await sessionCheck(delegate);
    if (!session.isValid) {
      return _AutoLoginDecision(
        AuthUnauthenticated(
          message: session.reason,
          messageKind: session.messageKind,
          detail: session.adminReason,
        ),
        logout: true,
      );
    }

    if (revoked != null && await revoked) {
      return _AutoLoginDecision(
        AuthUnauthenticated(message: sessionLostMessageFor(delegate.role)),
        logout: true,
      );
    }

    // TAS-1040: the saved copy was deleted, but a live copy in the same
    // company (another chain) passed the checks: start on that copy.
    final liveCopy = session.liveCopy;
    final active = liveCopy != null && isSameSignedInPerson(delegate, liveCopy)
        ? liveCopy
        : delegate;
    final rebound = !identical(active, delegate);

    // 2. فحص بصمة الجهاز للتسجيل التلقائي
    // A stale (timed-out, cancelled or restarted) run must not touch the
    // device binding.
    if (gen != _autoLoginGen) {
      return _AutoLoginDecision(
        AuthAuthenticated(delegate: active),
        rebound: rebound,
      );
    }
    final device = await deviceCheck(active);
    if (device.isMismatched) {
      return _AutoLoginDecision(
        AuthDeviceMismatchState(
          delegate: active,
          boundDeviceModel: device.boundDeviceModel,
          currentDeviceModel: device.currentDeviceModel,
          message: device.message ?? 'هذا الحساب مقترن بجهاز آخر',
        ),
        logout: true,
      );
    }

    return _AutoLoginDecision(
      AuthAuthenticated(delegate: active),
      rebound: rebound,
    );
  }

  Future<void> _onLogoutRequested(
    LogoutRequested event,
    Emitter<AuthState> emit,
  ) async {
    _explicitLogout = true;
    // Emit first so widgets stop rendering signed-in streams, cancel
    // registered Firestore listeners *before* signOut (M31 ce97cb3:
    // leave_requests + users/{uid} were still denied ~3s after logout
    // when we relied on dispose alone), then drop the FCM token while
    // still signed in, then signOut.
    emit(const AuthUnauthenticated(fromLogout: true));
    try {
      await FirestoreSessionSubscriptions.instance.cancelAll();
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 400));
    try {
      await logoutUseCase(LogoutParams(userId: event.userId));
    } catch (_) {}
  }

  Future<void> _onOrganizationSelected(
    OrganizationSelected event,
    Emitter<AuthState> emit,
  ) async {
    final delegate = event.delegate;
    // التحقق من بصمة الجهاز عند اختيار المنظمة
    final device = await deviceCheck(delegate);
    if (device.isMismatched) {
      emit(
        AuthDeviceMismatchState(
          delegate: delegate,
          boundDeviceModel: device.boundDeviceModel,
          currentDeviceModel: device.currentDeviceModel,
          message: device.message ?? 'هذا الحساب مقترن بجهاز آخر',
        ),
      );
      return;
    }

    if (event.rememberMe) {
      await cacheDelegateUseCase(delegate);
    }

    // تصفير علامة الخروج الإجباري فور اختيار المنظمة
    SessionManagementService.clearReLoginFlag(
      delegateUid: delegate.uid,
      organizationUID: delegate.organizationUID,
      companyUID: delegate.companyUID,
    ).ignore();

    emit(AuthAuthenticated(delegate: delegate));
    _startHoldWatch(delegate);
  }
}

bool _delegateSessionBlockedOnWeb(Delegate delegate) =>
    WebRuntimePolicy.isWeb && delegate.role == UserRole.delegate;

class _AutoLoginDecision {
  final AuthState state;
  final bool logout;

  /// TAS-1040: [state] is on a live copy, not the saved (deleted) one.
  final bool rebound;
  const _AutoLoginDecision(
    this.state, {
    this.logout = false,
    this.rebound = false,
  });
}

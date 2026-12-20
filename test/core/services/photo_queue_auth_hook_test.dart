import 'package:delegate_app/core/services/photo_queue_auth_hook.dart';
import 'package:delegate_app/core/services/sync_manager.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockSync extends Mock implements SyncManager {}

class _FakeDelegate extends Fake implements Delegate {
  @override
  List<Object?> get props => const ['d1'];
}

/// TAS-594: the app's AuthBloc listener tells the photo queue about sign-in.
/// The listener hears every state, so each path that emits AuthAuthenticated
/// (login, organization choice, auto-login and its timeout path; see
/// auth_bloc_test.dart and auth_bloc_autologin_timeout_test.dart) reaches
/// onSignedIn, and the states where Firebase already has a user but the app
/// does not count the delegate as signed in never do.
void main() {
  late _MockSync sync;
  late bool exists;
  late int created;

  setUp(() {
    sync = _MockSync();
    exists = true;
    created = 0;
    when(() => sync.onSignedIn()).thenAnswer((_) async {});
  });

  void hear(AuthState state, {bool isWeb = false}) => photoQueueOnAuthState(
    state,
    syncManager: () {
      created++;
      return sync;
    },
    syncManagerExists: () => exists,
    isWeb: isWeb,
  );

  test('AuthAuthenticated -> onSignedIn', () {
    hear(AuthAuthenticated(delegate: _FakeDelegate()));
    verify(() => sync.onSignedIn()).called(1);
    verifyNever(() => sync.onSignedOut());
  });

  test(
    'device mismatch, organization choice, loading, error: no sync, the last delegate is forgotten',
    () {
      for (final state in <AuthState>[
        AuthInitial(),
        AuthLoading(),
        AuthDeviceMismatchState(
          delegate: _FakeDelegate(),
          message: 'bound to another device',
        ),
        AuthOrganizationSelectionRequired(
          delegates: [_FakeDelegate()],
          rememberMe: false,
        ),
        const AuthError(message: 'x'),
      ]) {
        hear(state);
      }
      verifyNever(() => sync.onSignedIn());
      verifyNever(() => sync.onSignedOut());
      // TAS-594 review: e.g. auto-login's device mismatch signs Firebase out
      // without AuthUnauthenticated.
      verify(() => sync.forgetSignedIn()).called(5);
    },
  );

  test('before any sign-in, those states do not create the SyncManager', () {
    exists = false;
    hear(AuthLoading());
    hear(
      AuthDeviceMismatchState(
        delegate: _FakeDelegate(),
        message: 'bound to another device',
      ),
    );
    expect(created, 0, reason: 'the queue is not even opened');
    verifyNever(() => sync.forgetSignedIn());
  });

  test('AuthUnauthenticated -> onSignedOut', () {
    hear(const AuthUnauthenticated(fromLogout: true));
    verify(() => sync.onSignedOut()).called(1);
    verifyNever(() => sync.onSignedIn());
  });

  test('signed-out start does not create the SyncManager', () {
    exists = false;
    hear(const AuthUnauthenticated());
    expect(created, 0);
    verifyNever(() => sync.onSignedOut());
  });

  test('web (admin / HR): nothing', () {
    hear(AuthAuthenticated(delegate: _FakeDelegate()), isWeb: true);
    hear(const AuthUnauthenticated(fromLogout: true), isWeb: true);
    expect(created, 0);
    verifyNever(() => sync.onSignedIn());
    verifyNever(() => sync.onSignedOut());
  });
}

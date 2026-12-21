// TAS-871: a failed force sign-out says why. The server's details.reason
// decides first, then the error code; only a real network failure says
// «check the internet».
import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/core/services/session_management_service.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';

FirebaseFunctionsException _err(String code, [Object? details]) =>
    FirebaseFunctionsException(
      code: code,
      message: 'free SDK text',
      details: details,
    );

void main() {
  group('forceLogoutFailureOf', () {
    final cases = <String, (FirebaseFunctionsException, ForceLogoutFailure)>{
      'not-found + delegate_not_found': (
        _err('not-found', {'reason': 'delegate_not_found'}),
        ForceLogoutFailure.delegateNotFound,
      ),
      'not-found without reason (callable not deployed)': (
        _err('not-found'),
        ForceLogoutFailure.serviceMissing,
      ),
      'permission-denied + not_allowed': (
        _err('permission-denied', {'reason': 'not_allowed'}),
        ForceLogoutFailure.notAllowed,
      ),
      'permission-denied without reason': (
        _err('permission-denied'),
        ForceLogoutFailure.notAllowed,
      ),
      'unauthenticated + sign_in_required': (
        _err('unauthenticated', {'reason': 'sign_in_required'}),
        ForceLogoutFailure.signInRequired,
      ),
      'unauthenticated without reason': (
        _err('unauthenticated'),
        ForceLogoutFailure.signInRequired,
      ),
      'invalid-argument + invalid_target': (
        _err('invalid-argument', {'reason': 'invalid_target'}),
        ForceLogoutFailure.invalidTarget,
      ),
      'invalid-argument without reason': (
        _err('invalid-argument'),
        ForceLogoutFailure.invalidTarget,
      ),
      'internal + reason unavailable (server failed)': (
        _err('internal', {'reason': 'unavailable', 'updated': 1, 'skipped': 2}),
        ForceLogoutFailure.serverRetry,
      ),
      'code unavailable without reason (network)': (
        _err('unavailable'),
        ForceLogoutFailure.network,
      ),
      'native UNAVAILABLE without reason (network)': (
        _err('UNAVAILABLE'),
        ForceLogoutFailure.network,
      ),
      'deadline-exceeded without reason (network)': (
        _err('deadline-exceeded'),
        ForceLogoutFailure.network,
      ),
      'native NOT_FOUND without reason': (
        _err('NOT_FOUND'),
        ForceLogoutFailure.serviceMissing,
      ),
      'internal without reason': (_err('internal'), ForceLogoutFailure.unknown),
      'unknown server reason': (
        _err('not-found', {'reason': 'something_new'}),
        ForceLogoutFailure.unknown,
      ),
      'details not a Map': (
        _err('internal', 'text'),
        ForceLogoutFailure.unknown,
      ),
      'empty reason falls back to the code': (
        _err('permission-denied', {'reason': '  '}),
        ForceLogoutFailure.notAllowed,
      ),
    };
    cases.forEach((name, c) {
      test(name, () => expect(forceLogoutFailureOf(c.$1), c.$2));
    });

    test('an error that is not a callable error is unknown, not network', () {
      expect(
        forceLogoutFailureOf(PlatformException(code: 'unavailable')),
        ForceLogoutFailure.unknown,
      );
      expect(forceLogoutFailureOf(StateError('x')), ForceLogoutFailure.unknown);
    });

    test('a ForceLogoutPersonException keeps its failure', () {
      expect(
        forceLogoutFailureOf(
          const ForceLogoutPersonException(ForceLogoutFailure.serverRetry),
        ),
        ForceLogoutFailure.serverRetry,
      );
    });
  });

  group('forceLogoutDelegatePerson with missing data', () {
    for (final (uid, comp) in [('', 'c1'), ('d1', '')]) {
      test(
        'uid="$uid" company="$comp" throws invalidTarget before any call',
        () async {
          await expectLater(
            SessionManagementService.forceLogoutDelegatePerson(
              delegateUid: uid,
              organizationUID: 'o1',
              companyUID: comp,
            ),
            throwsA(
              isA<ForceLogoutPersonException>().having(
                (e) => e.failure,
                'failure',
                ForceLogoutFailure.invalidTarget,
              ),
            ),
          );
        },
      );
    }
  });

  test('success still reads ForceLogoutPersonResult as before', () {
    final r = ForceLogoutPersonResult.fromData({
      'updated': 2,
      'skipped': 0,
      'matched': true,
    });
    expect(r.updated, 2);
    expect(r.singleCopyOnly, isFalse);
  });
}

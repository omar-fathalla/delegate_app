import 'package:delegate_app/features/auth/data/datasources/delegate_login_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('staffLookupErrorReason', () {
    test('TAS-507: internal with reason unavailable means try again', () {
      expect(
        staffLookupErrorReason('internal', {'reason': 'unavailable'}),
        'retry',
      );
    });

    test('a callable that is not deployed still falls back', () {
      for (final code in [
        'not-found',
        'unimplemented',
        'unavailable',
        'internal',
      ]) {
        expect(staffLookupErrorReason(code, null), 'unavailable', reason: code);
      }
    });

    test('known reasons keep their meaning', () {
      expect(
        staffLookupErrorReason('not-found', {'reason': 'not_found'}),
        'not_found',
      );
      expect(
        staffLookupErrorReason('resource-exhausted', {
          'reason': 'rate_limited',
        }),
        'rate_limited',
      );
      expect(
        staffLookupErrorReason('invalid-argument', {'reason': 'invalid_phone'}),
        'invalid_phone',
      );
      expect(
        staffLookupErrorReason('invalid-argument', {'reason': 'missing_phone'}),
        'invalid_phone',
      );
    });
  });
}

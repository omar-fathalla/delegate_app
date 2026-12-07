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

    // TAS-655: no code means "not deployed" any more; nothing falls back
    // to the users query.
    test('a code without a reason never means fall back', () {
      expect(staffLookupErrorReason('unavailable', null), 'no_network');
      expect(staffLookupErrorReason('deadline-exceeded', null), 'slow_network');
      for (final code in ['not-found', 'unimplemented', 'internal', 'unknown']) {
        expect(staffLookupErrorReason(code, null), 'retry', reason: code);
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

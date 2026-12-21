import 'package:flutter_test/flutter_test.dart';
import 'package:delegate_app/core/utils/request_type.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';

// TAS-780: one reading of delegate_requests.requestType in the app, the same as the rules
// (get('requestType', 'new_delegate')) and functions/src/request_type.ts.
void main() {
  test(
    'requestTypeOf: missing -> new_delegate, a String as is, else empty',
    () {
      expect(requestTypeOf(const {}), 'new_delegate');
      for (final t in ['new_delegate', 'renewal', ' new_delegate', '', 'X']) {
        expect(requestTypeOf({'requestType': t}), t);
      }
      for (final t in <Object?>[
        null,
        1,
        true,
        const ['new_delegate'],
      ]) {
        expect(requestTypeOf({'requestType': t}), '', reason: '$t');
      }
    },
  );

  test(
    'DelegateSubscriptionRequest.fromMap reads the type the same way (no throw on a number)',
    () {
      expect(
        DelegateSubscriptionRequest.fromMap(const {}, 'a').requestType,
        'new_delegate',
      );
      expect(
        DelegateSubscriptionRequest.fromMap(const {
          'requestType': 'renewal',
        }, 'b').requestType,
        'renewal',
      );
      expect(
        DelegateSubscriptionRequest.fromMap(const {
          'requestType': null,
        }, 'c').requestType,
        '',
      );
      expect(
        DelegateSubscriptionRequest.fromMap(const {
          'requestType': 7,
        }, 'd').requestType,
        '',
      );
    },
  );
}

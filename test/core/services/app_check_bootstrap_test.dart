import 'package:delegate_app/core/services/app_check_bootstrap.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TAS-16 / TAS-418 App Check provider choice', () {
    test('prod release build uses the real attestation providers', () {
      expect(
        appCheckUsesDebugProvider(isDev: false, releaseMode: true),
        isFalse,
      );
      expect(
        appCheckUsesDebugProvider(
          isDev: false,
          releaseMode: true,
          realProviderOnDev: true,
        ),
        isFalse,
      );
    });

    test('dev release uses the debug provider unless the flag is on', () {
      expect(
        appCheckUsesDebugProvider(
          isDev: true,
          releaseMode: true,
          realProviderOnDev: false,
        ),
        isTrue,
      );
      expect(
        appCheckUsesDebugProvider(
          isDev: true,
          releaseMode: true,
          realProviderOnDev: true,
        ),
        isFalse,
      );
    });

    test('non-release builds always use the debug provider, flag or not', () {
      for (final isDev in [true, false]) {
        for (final flag in [true, false]) {
          expect(
            appCheckUsesDebugProvider(
              isDev: isDev,
              releaseMode: false,
              realProviderOnDev: flag,
            ),
            isTrue,
            reason: 'isDev=$isDev flag=$flag',
          );
        }
      }
    });

    test('the flag is off by default (no dart-define in tests)', () {
      expect(appCheckUsesDebugProvider(isDev: true, releaseMode: true), isTrue);
    });
  });
}

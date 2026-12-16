import 'package:delegate_app/core/config/app_env.dart';
import 'package:delegate_app/core/services/app_check_bootstrap.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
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

  group('TAS-1031 fixed tashil-dev debug token', () {
    const token = 'test-token-not-a-real-one';

    test('dev build on the debug provider sends the define', () {
      expect(
        appCheckDebugToken(usesDebugProvider: true, isDev: true, token: token),
        token,
      );
    });

    test('surrounding spaces from the local file are trimmed', () {
      expect(
        appCheckDebugToken(
          usesDebugProvider: true,
          isDev: true,
          token: '  $token\n',
        ),
        token,
      );
    });

    test('an empty or absent define gives null (SDK random token)', () {
      for (final value in ['', '   ']) {
        expect(
          appCheckDebugToken(
            usesDebugProvider: true,
            isDev: true,
            token: value,
          ),
          isNull,
          reason: 'token="$value"',
        );
      }
    });

    test('no define in the test run means no token', () {
      expect(appCheckDebugToken(usesDebugProvider: true, isDev: true), isNull);
    });

    test('prod release (real providers) never gets the token', () {
      final debug = appCheckUsesDebugProvider(isDev: false, releaseMode: true);
      expect(
        appCheckDebugToken(
          usesDebugProvider: debug,
          isDev: false,
          token: token,
        ),
        isNull,
      );
    });

    test('prod flavor in debug mode uses the debug provider but no token', () {
      final debug = appCheckUsesDebugProvider(isDev: false, releaseMode: false);
      expect(debug, isTrue);
      expect(
        appCheckDebugToken(
          usesDebugProvider: debug,
          isDev: false,
          token: token,
        ),
        isNull,
      );
    });

    test('dev release with APP_CHECK_REAL_PROVIDER=true gets no token', () {
      final debug = appCheckUsesDebugProvider(
        isDev: true,
        releaseMode: true,
        realProviderOnDev: true,
      );
      expect(debug, isFalse);
      expect(
        appCheckDebugToken(usesDebugProvider: debug, isDev: true, token: token),
        isNull,
      );
    });

    test('dev release on the debug provider gets the token', () {
      final debug = appCheckUsesDebugProvider(isDev: true, releaseMode: true);
      expect(
        appCheckDebugToken(usesDebugProvider: debug, isDev: true, token: token),
        token,
      );
    });
  });

  group('TAS-1032 HR web App Check provider', () {
    const token = 'test-token-not-a-real-one';

    test(
      'dev release web uses reCAPTCHA Enterprise with the tashil-dev key',
      () {
        final p = appCheckWebProvider(releaseMode: true, isDev: true);
        expect(p, isA<ReCaptchaEnterpriseProvider>());
        expect(p.siteKey, AppEnv.devAppCheckWebSiteKey);
      },
    );

    test('prod release web uses reCAPTCHA Enterprise with the prod key', () {
      final p = appCheckWebProvider(releaseMode: true, isDev: false);
      expect(p, isA<ReCaptchaEnterpriseProvider>());
      expect(p.siteKey, AppEnv.prodAppCheckWebSiteKey);
    });

    test('release web never uses the debug provider, even with a token', () {
      for (final isDev in [true, false]) {
        expect(
          appCheckWebProvider(releaseMode: true, isDev: isDev, token: token),
          isNot(isA<WebDebugProvider>()),
          reason: 'isDev=$isDev',
        );
      }
    });

    test('the two projects never share a key', () {
      expect(
        AppEnv.appCheckWebSiteKeyFor(isDev: true),
        isNot(AppEnv.appCheckWebSiteKeyFor(isDev: false)),
      );
      expect(AppEnv.devAppCheckWebSiteKey, isNotEmpty);
      expect(AppEnv.prodAppCheckWebSiteKey, isNotEmpty);
    });

    test(
      'dev non-release web uses the debug provider with the fixed token',
      () {
        final p = appCheckWebProvider(
          releaseMode: false,
          isDev: true,
          token: token,
        );
        expect(p, isA<WebDebugProvider>());
        expect((p as WebDebugProvider).debugToken, token);
      },
    );

    test('dev non-release web without the define: SDK random token', () {
      final p = appCheckWebProvider(releaseMode: false, isDev: true, token: '');
      expect(p, isA<WebDebugProvider>());
      expect((p as WebDebugProvider).debugToken, isNull);
    });

    test(
      'prod non-release web keeps reCAPTCHA Enterprise (no debug token)',
      () {
        final p = appCheckWebProvider(
          releaseMode: false,
          isDev: false,
          token: token,
        );
        expect(p, isA<ReCaptchaEnterpriseProvider>());
        expect(p.siteKey, AppEnv.prodAppCheckWebSiteKey);
      },
    );
  });
}

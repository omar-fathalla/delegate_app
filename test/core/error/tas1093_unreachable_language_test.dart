// TAS-1093: the «server not reached» failure thrown by the data layer is in
// the app language, so every screen that shows `failure.message` reads
// English in English. Arabic stays the exact old text (tests and Maestro
// journeys match it). `LocaleProvider` feeds the language.
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:delegate_app/core/l10n/app_language.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/server_unreachable_failures.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  const arNetwork =
      'لا يوجد اتصال بالإنترنت أو الخادم غير متاح مؤقتاً. يرجى التحقق من الشبكة.';
  const arDeadline =
      'استغرق الاتصال بالخادم وقتاً أطول من المعتاد. يرجى التحقق من جودة الشبكة وإعادة المحاولة.';
  const arTimeout = 'انتهت مهلة الاتصال بالخادم. يرجى التحقق من الإنترنت.';

  group('Arabic (default)', () {
    test('the three texts are the old Arabic, character for character', () {
      expect(firestoreUnreachableFailure('unavailable').message, arNetwork);
      expect(
        firestoreUnreachableFailure('network-request-failed').message,
        arNetwork,
      );
      expect(
        firestoreUnreachableFailure('deadline-exceeded').message,
        arDeadline,
      );
      expect(clientTimeoutFailure().message, arTimeout);
    });
  });

  group('English', () {
    setUp(() => useAppLanguage('en'));

    test('unavailable / network-request-failed are English', () {
      for (final code in ['unavailable', 'network-request-failed']) {
        final f = firestoreUnreachableFailure(code);
        expect(f.message, en.serverUnreachableNetwork, reason: code);
        expect(arabicLetters.hasMatch(f.message), isFalse, reason: code);
        expect(
          (f as ServerUnreachableFailure).reason,
          ServerUnreachableReason.network,
        );
      }
    });

    test('deadline-exceeded is English', () {
      final f = firestoreUnreachableFailure('deadline-exceeded');
      expect(f.message, en.serverUnreachableDeadline);
      expect(
        (f as ServerUnreachableFailure).reason,
        ServerUnreachableReason.deadline,
      );
    });

    test('a client timeout is English', () {
      final f = clientTimeoutFailure();
      expect(f.message, en.serverUnreachableTimeout);
      expect(
        (f as ServerUnreachableFailure).reason,
        ServerUnreachableReason.timeout,
      );
    });

    test('a caller message for a timeout is kept as given', () {
      expect(
        () => throwTimeoutFailure('custom'),
        throwsA(
          isA<ServerUnreachableFailure>().having(
            (f) => f.message,
            'message',
            'custom',
          ),
        ),
      );
    });

    test('other codes are unchanged (caller text + error code)', () {
      expect(firestoreUnreachableMessage('not-found'), isNull);
      expect(
        firestoreUnreachableFailure('not-found').message,
        'فشل في جلب البيانات. [رمز الخطأ: not-found]',
      );
    });
  });

  group('LocaleProvider keeps the data-layer language in step', () {
    tearDown(() => appLanguageCode = 'ar');

    test('setLocale / toggleLocale update it', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = LocaleProvider(await SharedPreferences.getInstance());
      expect(appLanguageCode, 'ar');

      provider.setLocale(const Locale('en'));
      expect(appLanguageCode, 'en');
      expect(
        firestoreUnreachableFailure().message,
        en.serverUnreachableNetwork,
      );

      provider.toggleLocale();
      expect(appLanguageCode, 'ar');
      expect(firestoreUnreachableFailure().message, arNetwork);
    });

    test('a saved English choice is applied at start', () async {
      SharedPreferences.setMockInitialValues({
        LocaleProvider.localeKey: 'en',
        LocaleProvider.localeExplicitKey: true,
      });
      LocaleProvider(await SharedPreferences.getInstance());
      expect(appLanguageCode, 'en');
    });
  });
}

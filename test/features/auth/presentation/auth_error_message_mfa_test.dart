// TAS-746: `mfa_unsupported` is raised while resolving the staff sign-in,
// before the TOTP form, so the login screens translate it here.
import 'package:delegate_app/features/auth/data/datasources/totp_mfa.dart';
import 'package:delegate_app/features/auth/presentation/auth_error_message.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mfa_unsupported follows the app language', () {
    final en = AppLocalizationsEn();
    final ar = AppLocalizationsAr();
    expect(
      localizedAuthError(
        en,
        message: mfaUnsupportedMessage,
        code: mfaUnsupportedCode,
      ),
      en.mfaUnsupported,
    );
    expect(en.mfaUnsupported, isNot(mfaUnsupportedMessage));
    expect(
      localizedAuthError(
        ar,
        message: mfaUnsupportedMessage,
        code: mfaUnsupportedCode,
      ),
      mfaUnsupportedMessage,
    );
  });
}

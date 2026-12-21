import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/features/auth/data/datasources/delegate_login_api.dart'
    show appCheckRejectedMessage;
import 'package:delegate_app/features/auth/presentation/auth_error_message.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // TAS-682: the two field codes have their own words, not the default.
  for (final locale in const [Locale('ar'), Locale('en')]) {
    test(
      'localizedAuthError knows the TAS-682 codes (${locale.languageCode})',
      () async {
        final l = await AppLocalizations.delegate.load(locale);
        String text(String code) =>
            localizedAuthError(l, message: 'fallback', code: code);
        expect(
          text('delegate_wrong_phone'),
          delegateMessageLine(l, DelegateMessage.wrongPhone),
        );
        expect(
          text('delegate_wrong_national_id'),
          delegateMessageLine(l, DelegateMessage.wrongNationalId),
        );
        expect(text('delegate_wrong_phone'), isNot('fallback'));
        expect(
          text('delegate_wrong_phone'),
          isNot(text('delegate_wrong_national_id')),
        );
        expect(text('delegate_wrong_phone'), isNot(l.invalidLoginCredentials));
      },
    );
  }

  // TAS-896: the phone step of the delegate login could not be prepared.
  for (final locale in const [Locale('ar'), Locale('en')]) {
    test(
      'localizedAuthError knows the TAS-896 codes (${locale.languageCode})',
      () async {
        final l = await AppLocalizations.delegate.load(locale);
        String text(String code) =>
            localizedAuthError(l, message: 'fallback', code: code);
        expect(text('phone_linked_elsewhere'), l.loginOtpPhoneLinkedElsewhere);
        expect(text('otp_phone_unavailable'), l.loginOtpPhoneUnavailable);
        expect(
          text('phone_linked_elsewhere'),
          isNot(text('otp_phone_unavailable')),
        );
      },
    );
  }

  // TAS-1035: an App Check refusal has its own words, different from wrong
  // data, from «try again» and from the fallback message.
  for (final locale in const [Locale('ar'), Locale('en')]) {
    test(
      'localizedAuthError knows app_check (${locale.languageCode})',
      () async {
        final l = await AppLocalizations.delegate.load(locale);
        String text(String code) =>
            localizedAuthError(l, message: 'fallback', code: code);
        expect(text('app_check'), l.appCheckRejected);
        expect(text('app_check'), isNot('fallback'));
        expect(text('app_check'), isNot(text('invalid_credentials')));
        expect(text('app_check'), isNot(text('unavailable')));
      },
    );
  }

  // TAS-1035: the data-layer fallback text is the Arabic ARB text.
  test('appCheckRejectedMessage matches the Arabic ARB text', () async {
    final l = await AppLocalizations.delegate.load(const Locale('ar'));
    expect(appCheckRejectedMessage, l.appCheckRejected);
  });
}

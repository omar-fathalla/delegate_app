// TAS-207: the TOTP code step shown after a staff password on an account
// with two-step verification. TAS-746: it follows the app language.
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/auth/data/datasources/totp_mfa.dart';
import 'package:delegate_app/features/auth/presentation/widgets/totp_code_form.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/l10n/app_localizations_en.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {Locale locale = const Locale('ar')}) => MaterialApp(
  locale: locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: child,
);

final _ar = AppLocalizationsAr();
final _en = AppLocalizationsEn();

void main() {
  test('isValidTotpCode accepts exactly six digits', () {
    expect(isValidTotpCode('123456'), isTrue);
    expect(isValidTotpCode(' 123456 '), isTrue);
    expect(isValidTotpCode('12345'), isFalse);
    expect(isValidTotpCode('1234567'), isFalse);
    expect(isValidTotpCode('12a456'), isFalse);
  });

  testWidgets('renders the code step with Arabic copy', (tester) async {
    await tester.pumpWidget(
      _host(
        TotpLoginView(
          onSubmit: (_) async {},
          onVerified: () {},
          onCancel: () {},
        ),
      ),
    );

    expect(find.text('التحقق بخطوتين'), findsOneWidget);
    expect(find.text(_ar.totpCodeHint), findsOneWidget);
    expect(find.text('إلغاء'), findsOneWidget);
    expect(find.text('تأكيد'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text(_ar.totpCodeHint))),
      TextDirection.rtl,
    );
    expect(find.byKey(const ValueKey('totp_code_input')), findsOneWidget);
    expect(find.byKey(const ValueKey('totp_confirm')), findsOneWidget);
    expect(find.byKey(const ValueKey('totp_cancel')), findsOneWidget);
  });

  testWidgets('a short code is refused without calling the resolver', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      _host(
        TotpLoginView(
          onSubmit: (_) async => calls++,
          onVerified: () {},
          onCancel: () {},
        ),
      ),
    );

    await tester.enterText(find.byType(EditableText), '123');
    await tester.tap(find.byKey(const ValueKey('totp_confirm')));
    await tester.pump();

    expect(calls, 0);
    expect(find.text(_ar.totpCodeLengthError), findsOneWidget);
  });

  testWidgets('six digits call the resolver, then onVerified', (tester) async {
    final codes = <String>[];
    var verified = 0;
    await tester.pumpWidget(
      _host(
        TotpLoginView(
          onSubmit: (code) async => codes.add(code),
          onVerified: () => verified++,
          onCancel: () {},
        ),
      ),
    );

    // Six digits auto-submit, like the delegate phone step.
    await tester.enterText(find.byType(EditableText), '654321');
    await tester.pumpAndSettle();

    expect(codes, ['654321']);
    expect(verified, 1);
  });

  testWidgets('a wrong code shows the error and allows a retry', (
    tester,
  ) async {
    final codes = <String>[];
    var verified = 0;
    await tester.pumpWidget(
      _host(
        TotpLoginView(
          onSubmit: (code) async {
            codes.add(code);
            if (code != '111111') {
              throw const AuthFailure(
                'رمز التحقق غير صحيح',
                'invalid_mfa_code',
              );
            }
          },
          onVerified: () => verified++,
          onCancel: () {},
        ),
      ),
    );

    await tester.enterText(find.byType(EditableText), '000000');
    await tester.pumpAndSettle();
    expect(find.text(_ar.totpInvalidCode), findsOneWidget);
    expect(verified, 0);

    await tester.enterText(find.byType(EditableText), '111111');
    await tester.pumpAndSettle();
    expect(codes, ['000000', '111111']);
    expect(verified, 1);
    expect(find.byKey(const ValueKey('totp_code_error')), findsNothing);
  });

  testWidgets('cancel calls onCancel', (tester) async {
    var cancelled = 0;
    await tester.pumpWidget(
      _host(
        TotpLoginView(
          onSubmit: (_) async {},
          onVerified: () {},
          onCancel: () => cancelled++,
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('totp_cancel')));
    await tester.pump();

    expect(cancelled, 1);
  });

  testWidgets('showTotpCodeSheet returns true once the code is accepted', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showTotpCodeSheet(
                  context,
                  onSubmit: (_) async {},
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(TotpCodeForm), findsOneWidget);

    await tester.enterText(find.byType(EditableText), '123456');
    await tester.pumpAndSettle();

    expect(result, isTrue);
    expect(find.byType(TotpCodeForm), findsNothing);
  });

  group('TAS-746 English', () {
    testWidgets('the login step is LTR with English copy', (tester) async {
      await tester.pumpWidget(
        _host(
          TotpLoginView(
            onSubmit: (_) async {},
            onVerified: () {},
            onCancel: () {},
          ),
          locale: const Locale('en'),
        ),
      );

      expect(find.text('Two-step verification'), findsOneWidget);
      expect(find.text(_en.totpCodeHint), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Confirm'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text(_en.totpCodeHint))),
        TextDirection.ltr,
      );
      // The code row is LTR in both languages.
      expect(
        Directionality.of(tester.element(find.byType(EditableText))),
        TextDirection.ltr,
      );
      expect(find.textContaining(RegExp('[؀-ۿ]')), findsNothing);
    });

    testWidgets('a short code shows the English length error', (tester) async {
      await tester.pumpWidget(
        _host(
          TotpLoginView(
            onSubmit: (_) async {},
            onVerified: () {},
            onCancel: () {},
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.enterText(find.byType(EditableText), '12');
      await tester.tap(find.byKey(const ValueKey('totp_confirm')));
      await tester.pump();
      expect(find.text(_en.totpCodeLengthError), findsOneWidget);
    });

    final cases = <String, String Function(AppLocalizations)>{
      'invalid_mfa_code': (l) => l.totpInvalidCode,
      'mfa_session_expired': (l) => l.totpSessionExpired,
      'requires_recent_login': (l) => l.totpRecentLogin,
      'mfa_failed': (l) => l.totpGenericError,
    };
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final l10n = locale.languageCode == 'en' ? _en : _ar;
      cases.forEach((code, text) {
        testWidgets('$code is shown in ${locale.languageCode}', (tester) async {
          await tester.pumpWidget(
            _host(
              TotpLoginView(
                onSubmit: (_) async =>
                    throw AuthFailure(totpGenericMessage, code),
                onVerified: () {},
                onCancel: () {},
              ),
              locale: locale,
            ),
          );
          await tester.enterText(find.byType(EditableText), '000000');
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<Text>(find.byKey(const ValueKey('totp_code_error')))
                .data,
            text(l10n),
          );
        });
      });
    }

    for (final withSubtitle in [false, true]) {
      for (final locale in const [Locale('en'), Locale('ar')]) {
        testWidgets(
          'showTotpCodeSheet subtitle=$withSubtitle in ${locale.languageCode}',
          (tester) async {
            final l10n = locale.languageCode == 'en' ? _en : _ar;
            await tester.pumpWidget(
              _host(
                Builder(
                  builder: (context) => Scaffold(
                    body: TextButton(
                      onPressed: () => showTotpCodeSheet(
                        context,
                        subtitle: withSubtitle ? 'custom subtitle' : null,
                        onSubmit: (_) async {},
                      ),
                      child: const Text('open'),
                    ),
                  ),
                ),
                locale: locale,
              ),
            );
            await tester.tap(find.text('open'));
            await tester.pumpAndSettle();

            final subtitle = withSubtitle
                ? 'custom subtitle'
                : l10n.totpCodeHint;
            expect(find.text(subtitle), findsOneWidget);
            expect(find.text(l10n.twoStepTitle), findsOneWidget);
            expect(
              Directionality.of(tester.element(find.text(subtitle))),
              locale.languageCode == 'en'
                  ? TextDirection.ltr
                  : TextDirection.rtl,
            );
          },
        );
      }
    }
  });
}

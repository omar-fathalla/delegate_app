// TAS-207: «التحقق بخطوتين» in the profile is for super admins only, and
// the sheet enrolls TOTP through an injected client (no Firebase here).
import 'package:delegate_app/core/services/sensitive_clipboard.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/auth/data/datasources/totp_mfa.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/presentation/widgets/totp_enrollment_sheet.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/l10n/app_localizations_en.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

class _FakeEnrollment implements TotpEnrollmentClient {
  _FakeEnrollment({
    this.enrolled = false,
    this.startError,
    this.emailVerified = true,
    this.sendError,
  });

  bool enrolled;
  bool emailVerified;
  final Failure? startError;
  final Failure? sendError;
  final finished = <String>[];
  int verificationEmails = 0;
  int starts = 0;

  @override
  Future<bool> isEnrolled() async => enrolled;

  @override
  Future<bool> isEmailVerified() async => emailVerified;

  @override
  Future<void> sendEmailVerification() async {
    final error = sendError;
    if (error != null) throw error;
    verificationEmails++;
  }

  @override
  Future<TotpEnrollmentStart> start() async {
    starts++;
    final error = startError;
    if (error != null) throw error;
    return const TotpEnrollmentStart(
      secretKey: 'JBSWY3DPEHPK3PXP',
      qrCodeUrl:
          'otpauth://totp/Tashil:super@example.com?secret=JBSWY3DPEHPK3PXP&issuer=Tashil',
    );
  }

  @override
  Future<void> finish(String code) async {
    finished.add(code);
    if (code != '123456') {
      throw const AuthFailure(totpInvalidCodeMessage, 'invalid_mfa_code');
    }
    enrolled = true;
  }
}

Widget _host(Widget child, {Locale locale = const Locale('ar')}) => MaterialApp(
  locale: locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

final _ar = AppLocalizationsAr();
final _en = AppLocalizationsEn();

void main() {
  group('canEnrollTwoStep', () {
    test('super admin only', () {
      expect(canEnrollTwoStep(UserRole.superAdmin, null), isTrue);
      expect(canEnrollTwoStep(null, 'super-admin'), isTrue);
      expect(canEnrollTwoStep(null, 'super_admin'), isTrue);
      expect(
        canEnrollTwoStep(UserRole.technicalSupport, 'technical_support'),
        isFalse,
      );
      expect(
        canEnrollTwoStep(UserRole.organizationAdmin, 'organization_admin'),
        isFalse,
      );
      expect(canEnrollTwoStep(UserRole.admin, 'company_admin'), isFalse);
      expect(canEnrollTwoStep(UserRole.hr, 'hr'), isFalse);
      expect(canEnrollTwoStep(UserRole.delegate, null), isFalse);
      expect(canEnrollTwoStep(null, null), isFalse);
    });
  });

  testWidgets('the entry is shown for a super admin', (tester) async {
    await tester.pumpWidget(
      _host(
        TwoStepVerificationButton(
          role: UserRole.superAdmin,
          clientFactory: _FakeEnrollment.new,
        ),
      ),
    );
    expect(
      find.byKey(const ValueKey('two_step_verification_button')),
      findsOneWidget,
    );
    expect(find.text(_ar.twoStepTitle), findsOneWidget);
  });

  for (final role in [
    UserRole.technicalSupport,
    UserRole.organizationAdmin,
    UserRole.admin,
    UserRole.hr,
    UserRole.delegate,
  ]) {
    testWidgets('the entry is hidden for ${role.name}', (tester) async {
      await tester.pumpWidget(
        _host(TwoStepVerificationButton(role: role, rawRole: role.name)),
      );
      expect(
        find.byKey(const ValueKey('two_step_verification_button')),
        findsNothing,
      );
    });
  }

  testWidgets('enrolls: QR + secret, wrong code then right code', (
    tester,
  ) async {
    final client = _FakeEnrollment();
    await tester.pumpWidget(
      _host(
        TwoStepVerificationButton(
          role: UserRole.superAdmin,
          clientFactory: () => client,
        ),
      ),
    );

    await tester.tap(
      find.byKey(const ValueKey('two_step_verification_button')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('JBSWY3DPEHPK3PXP'), findsOneWidget);
    expect(find.byKey(const ValueKey('totp_copy_secret')), findsOneWidget);

    await tester.enterText(find.byType(EditableText).last, '000000');
    await tester.pumpAndSettle();
    expect(find.text(_ar.totpInvalidCode), findsOneWidget);

    await tester.enterText(find.byType(EditableText).last, '123456');
    await tester.pumpAndSettle();
    expect(client.finished, ['000000', '123456']);
    expect(client.enrolled, isTrue);
    expect(find.byKey(const ValueKey('totp_enrolled_message')), findsOneWidget);
  });

  // TAS-637: the copy feedback stays inside the real sheet (opened from
  // the profile entry): no snackbar on the page under the barrier.
  group('copy the secret from the real sheet', () {
    late List<String> copied;

    Future<void> openSheet(WidgetTester tester) async {
      copied = <String>[];
      // TAS-829: on Android (the test default) the secret goes through the
      // sensitive channel; Clipboard.setData must not see it.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            fail('the TOTP secret must use the sensitive clipboard');
          }
          return null;
        },
      );
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SensitiveClipboard.channel,
        (call) async {
          copied.add((call.arguments as Map)['text'] as String);
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SensitiveClipboard.channel,
          null,
        );
      });
      await tester.pumpWidget(
        _host(
          TwoStepVerificationButton(
            role: UserRole.superAdmin,
            clientFactory: _FakeEnrollment.new,
          ),
        ),
      );
      await tester.tap(
        find.byKey(const ValueKey('two_step_verification_button')),
      );
      await tester.pumpAndSettle();
    }

    Finder copyIcon(IconData icon) => find.descendant(
      of: find.byKey(const ValueKey('totp_copy_secret')),
      matching: find.byIcon(icon),
    );

    testWidgets('check icon for 2 s, no SnackBar, secret not announced', (
      tester,
    ) async {
      await openSheet(tester);

      await tester.tap(find.byKey(const ValueKey('totp_copy_secret')));
      await tester.pump();

      expect(copied, ['JBSWY3DPEHPK3PXP']);
      // TAS-829: no SelectableText, so the system «Copy» cannot bypass it.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('totp_secret')),
          matching: find.byType(EditableText),
        ),
        findsNothing,
      );
      expect(find.byType(SelectableText), findsNothing);
      expect(copyIcon(Icons.check_rounded), findsOneWidget);
      expect(find.byTooltip('تم النسخ'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      final said = tester.takeAnnouncements().map((a) => a.message).toList();
      expect(said, ['تم نسخ المفتاح']);

      await tester.pump(const Duration(seconds: 2));
      expect(copyIcon(Icons.copy_rounded), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('closing the sheet before 2 s throws nothing', (tester) async {
      await openSheet(tester);

      await tester.tap(find.byKey(const ValueKey('totp_copy_secret')));
      await tester.pump();
      expect(copyIcon(Icons.check_rounded), findsOneWidget);

      final cancel = find.byKey(const ValueKey('totp_cancel'));
      await tester.ensureVisible(cancel);
      await tester.pump();
      expect(copyIcon(Icons.check_rounded), findsOneWidget);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('totp_copy_secret')), findsNothing);

      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  testWidgets('an enrolled account sees the enabled state, no QR', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        TotpEnrollmentPanel(
          client: _FakeEnrollment(enrolled: true),
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('التحقق بخطوتين مفعّل على حسابك.'), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
  });

  testWidgets('requires-recent-login shows a clear message', (tester) async {
    await tester.pumpWidget(
      _host(
        TotpEnrollmentPanel(
          client: _FakeEnrollment(
            startError: AuthFailure(
              totpErrorMessage('requires-recent-login'),
              'requires_recent_login',
            ),
          ),
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(_ar.totpRecentLogin), findsOneWidget);
    expect(find.byKey(const ValueKey('totp_enroll_retry')), findsOneWidget);
  });

  group('TAS-746 English', () {
    final arabic = find.textContaining(RegExp('[؀-ۿ]'));

    testWidgets('setup step is LTR, English, and the confirm says Turn on', (
      tester,
    ) async {
      final client = _FakeEnrollment();
      await tester.pumpWidget(
        _host(
          TotpEnrollmentPanel(client: client, onClose: () {}),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_en.twoStepTitle), findsOneWidget);
      expect(find.text(_en.totpEnrollScanStep), findsOneWidget);
      expect(
        find.text(_en.totpEnrollCodeStep(_en.totpCodeHint)),
        findsOneWidget,
      );
      expect(find.text('Turn on'), findsOneWidget);
      expect(find.byTooltip('Copy key'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text(_en.totpEnrollScanStep))),
        TextDirection.ltr,
      );
      expect(arabic, findsNothing);

      // Wrong code: the confirm error is English too.
      await tester.enterText(find.byType(EditableText).last, '000000');
      await tester.pumpAndSettle();
      expect(find.text(_en.totpInvalidCode), findsOneWidget);
      expect(arabic, findsNothing);

      await tester.enterText(find.byType(EditableText).last, '123456');
      await tester.pumpAndSettle();
      expect(find.text(_en.totpEnrollDone), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
    });

    testWidgets('a start() failure is shown in English', (tester) async {
      await tester.pumpWidget(
        _host(
          TotpEnrollmentPanel(
            client: _FakeEnrollment(
              startError: AuthFailure(
                totpErrorMessage('requires-recent-login'),
                'requires_recent_login',
              ),
            ),
            onClose: () {},
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_en.totpRecentLogin), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      expect(find.text(_en.retry), findsOneWidget);
      expect(arabic, findsNothing);
    });

    testWidgets('an enrolled account sees the English enabled state', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          TotpEnrollmentPanel(
            client: _FakeEnrollment(enrolled: true),
            onClose: () {},
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_en.totpEnrollAlreadyOn), findsOneWidget);
      expect(arabic, findsNothing);
    });
  });

  // TAS-1054: an unverified email used to end in «check your internet».
  group('TAS-1054 unverified email', () {
    test('unverified-email maps to its own message and code', () {
      expect(totpErrorMessage('unverified-email'), totpUnverifiedEmailMessage);
      expect(totpErrorCode('unverified-email'), totpUnverifiedEmailCode);
      expect(totpErrorMessage('unverified-email'), isNot(totpGenericMessage));
    });

    testWidgets('checks the email first, sends the link, then enrolls', (
      tester,
    ) async {
      final client = _FakeEnrollment(emailVerified: false);
      await tester.pumpWidget(
        _host(TotpEnrollmentPanel(client: client, onClose: () {})),
      );
      await tester.pumpAndSettle();

      expect(find.text(_ar.totpEmailUnverified), findsOneWidget);
      expect(find.text(_ar.totpGenericError), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
      expect(client.starts, 0, reason: 'no TOTP secret before the email');

      await tester.tap(find.byKey(const ValueKey('totp_send_verification')));
      await tester.pumpAndSettle();
      expect(client.verificationEmails, 1);
      expect(find.text(_ar.totpVerificationEmailSent), findsOneWidget);

      // Still unverified: «I've verified it» keeps the same step.
      await tester.tap(find.text(_ar.totpEmailVerifiedRetry));
      await tester.pumpAndSettle();
      expect(find.text(_ar.totpEmailUnverified), findsOneWidget);
      expect(client.starts, 0);

      client.emailVerified = true;
      await tester.tap(find.text(_ar.totpEmailVerifiedRetry));
      await tester.pumpAndSettle();
      expect(client.starts, 1);
      expect(find.byType(QrImageView), findsOneWidget);
    });

    testWidgets('unverified-email from start() shows the same step', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          TotpEnrollmentPanel(
            client: _FakeEnrollment(
              startError: AuthFailure(
                totpErrorMessage('unverified-email'),
                totpErrorCode('unverified-email'),
              ),
            ),
            onClose: () {},
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_en.totpEmailUnverified), findsOneWidget);
      expect(find.text(_en.totpSendVerificationEmail), findsOneWidget);
      expect(find.text(_en.totpGenericError), findsNothing);
    });

    testWidgets('a failed send shows its own error', (tester) async {
      await tester.pumpWidget(
        _host(
          TotpEnrollmentPanel(
            client: _FakeEnrollment(
              emailVerified: false,
              sendError: const AuthFailure(
                totpVerificationEmailFailedMessage,
                'verification_email_throttled',
              ),
            ),
            onClose: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('totp_send_verification')));
      await tester.pumpAndSettle();

      expect(find.text(_ar.totpVerificationEmailFailed), findsOneWidget);
      expect(find.text(_ar.totpVerificationEmailSent), findsNothing);
    });
  });
}

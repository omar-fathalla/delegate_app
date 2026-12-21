import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pinput/pinput.dart';
import 'package:delegate_app/features/auth/domain/phone_otp.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/auth/presentation/pages/delegate_phone_otp_view.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/l10n/app_localizations_en.dart';

class MockAuthBloc extends Mock implements AuthBloc {}

class _ScriptedSmsRetriever implements SmsRetriever {
  _ScriptedSmsRetriever(this.codes);

  final List<String?> codes;
  int listens = 0;
  int disposeCount = 0;

  @override
  bool get listenForMultipleSms => false;

  @override
  Future<String?> getSmsCode() async {
    final index = listens++;
    if (index >= codes.length) return null;
    return codes[index];
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
  }
}

class _FakeOtpClient implements DelegatePhoneOtpClient {
  _FakeOtpClient({
    this.autoVerify = false,
    this.confirmError,
    this.signalTimeout = false,
    this.sendError,
  });

  final bool autoVerify;
  final PhoneOtpLinkException? sendError;
  final bool signalTimeout;
  PhoneOtpLinkException? confirmError;
  int? lastResendToken;
  int sendCount = 0;
  String? confirmedCode;

  @override
  Future<void> sendCode({
    required String e164Phone,
    int? forceResendingToken,
    required void Function(OtpCodeDispatch sent) onCodeSent,
    required void Function() onAutoVerified,
    required void Function(PhoneOtpLinkException error) onFailed,
    void Function()? onAutoRetrievalTimeout,
  }) async {
    sendCount += 1;
    lastResendToken = forceResendingToken;
    if (autoVerify) {
      onAutoVerified();
      return;
    }
    final error = sendError;
    if (error != null) {
      onFailed(error);
      return;
    }
    onCodeSent(
      const OtpCodeDispatch(verificationId: 'verification-1', resendToken: 4),
    );
    if (signalTimeout) onAutoRetrievalTimeout?.call();
  }

  @override
  Future<void> confirmCode({
    required String verificationId,
    required String smsCode,
  }) async {
    confirmedCode = smsCode;
    final error = confirmError;
    if (error != null) throw error;
  }
}

/// One scripted [DelegatePhoneOtpClient.sendCode] call (TAS-897).
typedef _SendStep =
    Future<void> Function({
      required void Function(OtpCodeDispatch sent) onCodeSent,
      required void Function(PhoneOtpLinkException error) onFailed,
    });

/// Runs one [_SendStep] per send, in order; the last one repeats.
class _ScriptedOtpClient implements DelegatePhoneOtpClient {
  _ScriptedOtpClient(this.steps);

  final List<_SendStep> steps;
  final List<int?> resendTokens = [];
  String? confirmedCode;
  final List<String> confirmedIds = [];
  final List<void Function()?> timeouts = [];
  PhoneOtpLinkException? confirmError;

  int get sendCount => resendTokens.length;

  @override
  Future<void> sendCode({
    required String e164Phone,
    int? forceResendingToken,
    required void Function(OtpCodeDispatch sent) onCodeSent,
    required void Function() onAutoVerified,
    required void Function(PhoneOtpLinkException error) onFailed,
    void Function()? onAutoRetrievalTimeout,
  }) {
    final index = resendTokens.length;
    resendTokens.add(forceResendingToken);
    timeouts.add(onAutoRetrievalTimeout);
    final step = steps[index < steps.length ? index : steps.length - 1];
    return step(onCodeSent: onCodeSent, onFailed: onFailed);
  }

  @override
  Future<void> confirmCode({
    required String verificationId,
    required String smsCode,
  }) async {
    confirmedCode = smsCode;
    confirmedIds.add(verificationId);
    final error = confirmError;
    if (error != null) throw error;
  }
}

const _otherFailure = PhoneOtpLinkException(
  PhoneOtpLinkFailure.other,
  'arabic fallback',
);

Future<void> _failWith({
  required void Function(OtpCodeDispatch sent) onCodeSent,
  required void Function(PhoneOtpLinkException error) onFailed,
}) async => onFailed(_otherFailure);

Future<void> _throwOnSend({
  required void Function(OtpCodeDispatch sent) onCodeSent,
  required void Function(PhoneOtpLinkException error) onFailed,
}) async => throw StateError('verifyPhoneNumber failed');

Future<void> _codeSent({
  required void Function(OtpCodeDispatch sent) onCodeSent,
  required void Function(PhoneOtpLinkException error) onFailed,
}) async => onCodeSent(
  const OtpCodeDispatch(verificationId: 'verification-2', resendToken: 9),
);

_SendStep _codeSentThenFailed(PhoneOtpLinkFailure failure) =>
    ({required onCodeSent, required onFailed}) async {
      onCodeSent(
        const OtpCodeDispatch(verificationId: 'verification-3', resendToken: 7),
      );
      onFailed(PhoneOtpLinkException(failure, 'arabic fallback'));
    };

void main() {
  late MockAuthBloc bloc;

  setUpAll(() {
    registerFallbackValue(const PhoneOtpVerified());
  });

  setUp(() {
    bloc = MockAuthBloc();
    when(() => bloc.stream).thenAnswer((_) => const Stream.empty());
    when(() => bloc.state).thenReturn(AuthInitial());
  });

  Widget host(
    DelegatePhoneOtpClient client, {
    Locale locale = const Locale('ar'),
    SmsRetriever? smsRetriever,
  }) {
    return MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: BlocProvider<AuthBloc>.value(
        value: bloc,
        child: DelegatePhoneOtpView(
          phoneE164: '+201211857725',
          client: client,
          smsRetriever: smsRetriever ?? _ScriptedSmsRetriever(const []),
        ),
      ),
    );
  }

  Future<void> expectPhoneOnItsOwnLtrLine(
    WidgetTester tester,
    Locale locale,
  ) async {
    final english = locale.languageCode == 'en';
    final sentence = english
        ? AppLocalizationsEn().phoneOtpSentTo
        : AppLocalizationsAr().phoneOtpSentTo;
    const phone = '+201211857725';

    expect(find.text(sentence), findsOneWidget);
    expect(find.text(phone), findsOneWidget);
    expect(find.text('$sentence $phone'), findsNothing);

    final phoneDirection = tester.widget<Directionality>(
      find
          .ancestor(of: find.text(phone), matching: find.byType(Directionality))
          .first,
    );
    expect(phoneDirection.textDirection, TextDirection.ltr);

    // TAS-746: the sentence follows the app language.
    expect(
      Directionality.of(tester.element(find.text(sentence))),
      english ? TextDirection.ltr : TextDirection.rtl,
    );

    final sentenceBox = tester.getRect(find.text(sentence));
    final phoneBox = tester.getRect(find.text(phone));
    expect(phoneBox.top, greaterThan(sentenceBox.bottom - 1));
    expect(phoneBox.center.dx, closeTo(sentenceBox.center.dx, 1));
  }

  testWidgets('shows an Arabic prompt and confirms the typed code', (
    tester,
  ) async {
    final client = _FakeOtpClient();
    await tester.pumpWidget(host(client));
    await tester.pump();
    await tester.pump();

    expect(find.text('تأكيد رقم الجوال'), findsOneWidget);
    expect(find.text('أدخل رمز التحقق المرسل إلى'), findsOneWidget);
    expect(find.text('+201211857725'), findsOneWidget);
    expect(find.textContaining('إعادة الإرسال بعد'), findsOneWidget);

    await tester.enterText(find.byType(EditableText), '654321');
    await tester.tap(find.text('تأكيد'));
    await tester.pump();

    expect(client.confirmedCode, '654321');
    verify(() => bloc.add(const PhoneOtpVerified())).called(1);
  });

  testWidgets(
    'shows the E.164 number left-to-right on its own line in Arabic and English',
    (tester) async {
      for (final locale in const [Locale('ar'), Locale('en')]) {
        final client = _FakeOtpClient();
        await tester.pumpWidget(host(client, locale: locale));
        await tester.pump();
        await tester.pump();

        await expectPhoneOnItsOwnLtrLine(tester, locale);
      }
    },
  );

  testWidgets(
    'shows the Arabic error for a rejected code and does not continue',
    (tester) async {
      final client = _FakeOtpClient(
        confirmError: const PhoneOtpLinkException(
          PhoneOtpLinkFailure.invalidCode,
          phoneOtpInvalidCodeMessage,
        ),
      );
      await tester.pumpWidget(host(client));
      await tester.pump();
      await tester.pump();

      await tester.enterText(find.byType(EditableText), '000000');
      await tester.tap(find.text('تأكيد'));
      await tester.pump();

      expect(
        find.text(AppLocalizationsAr().phoneOtpInvalidCode),
        findsOneWidget,
      );
      verifyNever(() => bloc.add(const PhoneOtpVerified()));
    },
  );

  testWidgets('explains when the phone is already linked to another account', (
    tester,
  ) async {
    final client = _FakeOtpClient(
      confirmError: const PhoneOtpLinkException(
        PhoneOtpLinkFailure.credentialAlreadyInUse,
        phoneOtpAlreadyInUseMessage,
      ),
    );
    await tester.pumpWidget(host(client));
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byType(EditableText), '111111');
    await tester.tap(find.text('تأكيد'));
    await tester.pump();

    expect(
      find.text(AppLocalizationsAr().phoneOtpAlreadyInUse),
      findsOneWidget,
    );
    verifyNever(() => bloc.add(const PhoneOtpVerified()));
  });

  testWidgets('lets the user resend after the cooldown and keeps the token', (
    tester,
  ) async {
    final client = _FakeOtpClient();
    await tester.pumpWidget(host(client));
    await tester.pump();
    await tester.pump();

    expect(
      tester
          .widget<TextButton>(
            find.widgetWithText(TextButton, 'إعادة الإرسال بعد 60 ثانية'),
          )
          .onPressed,
      isNull,
    );

    await tester.pump(const Duration(seconds: 60));

    await tester.tap(find.text('إعادة إرسال الرمز'));
    await tester.pump();

    expect(client.sendCount, 2);
    expect(client.lastResendToken, 4);
  });

  testWidgets('finishes when Android retrieves the code automatically', (
    tester,
  ) async {
    final client = _FakeOtpClient(autoVerify: true);
    await tester.pumpWidget(host(client));
    await tester.pump();
    await tester.pump();

    verify(() => bloc.add(const PhoneOtpVerified())).called(1);
    expect(client.confirmedCode, isNull);
  });

  testWidgets('cancel signs the incomplete session out', (tester) async {
    final client = _FakeOtpClient();
    await tester.pumpWidget(host(client));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('إلغاء'));
    await tester.pump();

    verify(() => bloc.add(const PhoneOtpCancelled())).called(1);
  });

  testWidgets('offers the iOS one-time-code hint and a 6-digit Pinput', (
    tester,
  ) async {
    final client = _FakeOtpClient();
    await tester.pumpWidget(host(client));
    await tester.pump();

    final pin = tester.widget<Pinput>(find.byType(Pinput));
    expect(pin.length, 6);
    expect(pin.autofillHints, contains(AutofillHints.oneTimeCode));
    expect(pin.smsRetriever, isNotNull);
  });

  testWidgets(
    'submits when the code fills the field, without tapping confirm',
    (tester) async {
      final client = _FakeOtpClient();
      await tester.pumpWidget(host(client));
      await tester.pump();
      await tester.pump();

      await tester.enterText(find.byType(EditableText), '246810');
      await tester.pump();

      expect(client.confirmedCode, '246810');
      verify(() => bloc.add(const PhoneOtpVerified())).called(1);
    },
  );

  testWidgets('Android SMS Retriever fills every box and verifies the code', (
    tester,
  ) async {
    final client = _FakeOtpClient();
    final retriever = _ScriptedSmsRetriever(['135790']);
    await tester.pumpWidget(host(client, smsRetriever: retriever));
    await tester.pump();
    await tester.pump();

    expect(retriever.listens, greaterThan(0));
    expect(client.confirmedCode, '135790');
    verify(() => bloc.add(const PhoneOtpVerified())).called(1);
  });

  testWidgets('cancels the SMS listener when the screen is disposed', (
    tester,
  ) async {
    final retriever = _ScriptedSmsRetriever(const [null]);
    await tester.pumpWidget(host(_FakeOtpClient(), smsRetriever: retriever));
    await tester.pump();

    await tester.pumpWidget(const SizedBox.shrink());

    expect(retriever.disposeCount, greaterThan(0));
  });

  testWidgets('auto-retrieval timeout leaves manual entry working', (
    tester,
  ) async {
    final client = _FakeOtpClient(signalTimeout: true);
    await tester.pumpWidget(host(client));
    await tester.pump();
    await tester.pump();

    expect(find.byType(EditableText), findsOneWidget);
    expect(find.text(phoneOtpSendFailedMessage), findsNothing);

    await tester.enterText(find.byType(EditableText), '112233');
    await tester.pump();

    expect(client.confirmedCode, '112233');
    verify(() => bloc.add(const PhoneOtpVerified())).called(1);
  });

  group('TAS-746 follows the app language', () {
    final en = AppLocalizationsEn();
    final ar = AppLocalizationsAr();

    testWidgets('English: LTR screen, English copy, no Arabic', (tester) async {
      final client = _FakeOtpClient();
      await tester.pumpWidget(host(client, locale: const Locale('en')));
      await tester.pump();
      await tester.pump();

      expect(find.text(en.phoneOtpTitle), findsOneWidget);
      expect(find.text('Resend in 60 seconds'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Confirm'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text(en.phoneOtpTitle))),
        TextDirection.ltr,
      );
      expect(find.textContaining(RegExp('[؀-ۿ]')), findsNothing);

      await tester.pump(const Duration(seconds: 59));
      expect(find.text('Resend in 1 second'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(en.phoneOtpResend), findsOneWidget);
    });

    testWidgets('Arabic: RTL screen with Arabic copy', (tester) async {
      await tester.pumpWidget(host(_FakeOtpClient()));
      await tester.pump();
      await tester.pump();
      expect(
        Directionality.of(tester.element(find.text(ar.phoneOtpTitle))),
        TextDirection.rtl,
      );
      await tester.pump(const Duration(seconds: 58));
      expect(find.text('إعادة الإرسال بعد ثانيتين'), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('ar')]) {
      testWidgets(
        'the first digit goes in the leftmost box (${locale.languageCode})',
        (tester) async {
          await tester.pumpWidget(host(_FakeOtpClient(), locale: locale));
          await tester.pump();
          await tester.pump();

          expect(
            Directionality.of(tester.element(find.byType(EditableText))),
            TextDirection.ltr,
          );
          await tester.enterText(find.byType(EditableText), '12');
          await tester.pump();
          final one = tester.getCenter(find.text('1'));
          final two = tester.getCenter(find.text('2'));
          expect(one.dx, lessThan(two.dx));
          // The row stays centred on the card.
          final pin = tester.getRect(find.byType(Pinput));
          final card = tester.getRect(
            find.text(
              locale.languageCode == 'en' ? en.phoneOtpTitle : ar.phoneOtpTitle,
            ),
          );
          expect(pin.center.dx, closeTo(card.center.dx, 1));
        },
      );

      final l10n = locale.languageCode == 'en' ? en : ar;
      final confirmCases = <PhoneOtpLinkFailure, String>{
        PhoneOtpLinkFailure.invalidCode: l10n.phoneOtpInvalidCode,
        PhoneOtpLinkFailure.expired: l10n.phoneOtpExpired,
        PhoneOtpLinkFailure.credentialAlreadyInUse: l10n.phoneOtpAlreadyInUse,
        PhoneOtpLinkFailure.notSignedIn: l10n.phoneOtpNotSignedIn,
        PhoneOtpLinkFailure.other: l10n.phoneOtpGeneric,
      };
      confirmCases.forEach((failure, text) {
        testWidgets('confirm ${failure.name} in ${locale.languageCode}', (
          tester,
        ) async {
          final client = _FakeOtpClient(
            confirmError: PhoneOtpLinkException(failure, 'arabic fallback'),
          );
          await tester.pumpWidget(host(client, locale: locale));
          await tester.pump();
          await tester.pump();
          await tester.enterText(find.byType(EditableText), '000000');
          await tester.pump();
          expect(
            tester
                .widget<Text>(find.byKey(const ValueKey('phone_otp_error')))
                .data,
            text,
          );
        });
      });

      testWidgets('send failure in ${locale.languageCode}', (tester) async {
        final client = _FakeOtpClient(
          sendError: const PhoneOtpLinkException(
            PhoneOtpLinkFailure.other,
            'arabic fallback',
          ),
        );
        await tester.pumpWidget(host(client, locale: locale));
        await tester.pump();
        await tester.pump();
        expect(find.text(l10n.phoneOtpSendFailed), findsOneWidget);
      });

      testWidgets('short code shows enter-code in ${locale.languageCode}', (
        tester,
      ) async {
        await tester.pumpWidget(host(_FakeOtpClient(), locale: locale));
        await tester.pump();
        await tester.pump();
        await tester.enterText(find.byType(EditableText), '12');
        await tester.tap(find.text(l10n.otpConfirm));
        await tester.pump();
        expect(find.text(l10n.phoneOtpEnterCode), findsOneWidget);
      });
    }
  });

  group('TAS-897 a failed send can be retried', () {
    final ar = AppLocalizationsAr();
    final en = AppLocalizationsEn();

    TextButton resendButton(WidgetTester tester) => tester.widget<TextButton>(
      find.ancestor(
        of: find.byIcon(Icons.refresh_rounded),
        matching: find.byWidgetPredicate((w) => w is TextButton),
      ),
    );

    String? shownError(WidgetTester tester) {
      final finder = find.byKey(const ValueKey('phone_otp_error'));
      if (finder.evaluate().isEmpty) return null;
      return tester.widget<Text>(finder).data;
    }

    final failures = <String, _SendStep>{
      'onFailed': _failWith,
      'a thrown error': _throwOnSend,
    };
    failures.forEach((name, failedSend) {
      testWidgets('after $name: resend opens in 10 s, typing keeps the '
          'message, the second send confirms', (tester) async {
        final client = _ScriptedOtpClient([failedSend, _codeSent]);
        await tester.pumpWidget(host(client));
        await tester.pump();
        await tester.pump();

        expect(shownError(tester), ar.phoneOtpSendFailed);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(resendButton(tester).onPressed, isNull);
        expect(find.text(ar.phoneOtpResendIn(10)), findsOneWidget);

        await tester.pump(const Duration(seconds: 9));
        expect(resendButton(tester).onPressed, isNull);
        await tester.pump(const Duration(seconds: 1));
        expect(resendButton(tester).onPressed, isNotNull);

        // Typing does not hide the send error or lock resend.
        await tester.enterText(find.byType(EditableText), '123');
        await tester.pump();
        expect(shownError(tester), ar.phoneOtpSendFailed);
        expect(resendButton(tester).onPressed, isNotNull);

        // A full code with nothing sent is not kept in silence: the message
        // stays, and neither completion nor Done confirms anything.
        await tester.enterText(find.byType(EditableText), '123456');
        await tester.pump();
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(client.confirmedCode, isNull);
        expect(shownError(tester), ar.phoneOtpSendFailed);

        await tester.tap(find.text(ar.phoneOtpResend));
        await tester.pump();
        await tester.pump();

        expect(client.sendCount, 2);
        expect(client.resendTokens.last, isNull);
        expect(shownError(tester), isNull);
        expect(find.text(ar.phoneOtpResendIn(60)), findsOneWidget);

        await tester.enterText(find.byType(EditableText), '654321');
        await tester.pump();
        expect(client.confirmedCode, '654321');
        verify(() => bloc.add(const PhoneOtpVerified())).called(1);
      });
    });

    testWidgets('confirm and cancel colours come from the button, so a '
        'disabled confirm looks disabled', (tester) async {
      await tester.pumpWidget(host(_ScriptedOtpClient([_failWith])));
      await tester.pump();
      await tester.pump();

      final confirm = find.widgetWithText(TextButton, ar.otpConfirm);
      expect(tester.widget<TextButton>(confirm).onPressed, isNull);
      final primary = Theme.of(tester.element(confirm)).colorScheme.primary;
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text(ar.otpConfirm),
      );
      expect(paragraph.text.style?.color, isNot(primary));
    });

    testWidgets('resend: the old message stays next to the spinner, and a '
        'code typed before codeSent is confirmed after it', (tester) async {
      final release = Completer<void>();
      final client = _ScriptedOtpClient([
        _failWith,
        ({required onCodeSent, required onFailed}) async {
          await release.future;
          onCodeSent(const OtpCodeDispatch(verificationId: 'verification-4'));
        },
      ]);
      await tester.pumpWidget(host(client));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));

      await tester.tap(find.text(ar.phoneOtpResend));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(shownError(tester), ar.phoneOtpSendFailed);

      await tester.enterText(find.byType(EditableText), '777888');
      await tester.pump();
      expect(client.confirmedCode, isNull);

      release.complete();
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(shownError(tester), isNull);
      expect(client.confirmedCode, '777888');
      verify(() => bloc.add(const PhoneOtpVerified())).called(1);
    });

    for (final locale in const [Locale('ar'), Locale('en')]) {
      final l10n = locale.languageCode == 'en' ? en : ar;
      final cases = <PhoneOtpLinkFailure, String>{
        PhoneOtpLinkFailure.credentialAlreadyInUse: l10n.phoneOtpAlreadyInUse,
        PhoneOtpLinkFailure.other: l10n.phoneOtpGeneric,
      };
      cases.forEach((failure, text) {
        testWidgets('a failed auto-link after codeSent (${failure.name}, '
            '${locale.languageCode}) keeps the 60 s cooldown and clears on '
            'typing', (tester) async {
          final client = _ScriptedOtpClient([_codeSentThenFailed(failure)]);
          await tester.pumpWidget(host(client, locale: locale));
          await tester.pump();
          await tester.pump();

          expect(shownError(tester), text);
          expect(shownError(tester), isNot(l10n.phoneOtpSendFailed));
          expect(find.text(l10n.phoneOtpResendIn(60)), findsOneWidget);
          await tester.pump(const Duration(seconds: 10));
          expect(resendButton(tester).onPressed, isNull);

          await tester.enterText(find.byType(EditableText), '1');
          await tester.pump();
          expect(shownError(tester), isNull);
        });
      });
    }

    testWidgets('after a failed resend, a wrong earlier code shows the confirm '
        'error, and the send error comes back on typing', (tester) async {
      final client = _ScriptedOtpClient([_codeSent, _failWith])
        ..confirmError = const PhoneOtpLinkException(
          PhoneOtpLinkFailure.invalidCode,
          'arabic fallback',
        );
      await tester.pumpWidget(host(client));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 60));

      await tester.tap(find.text(ar.phoneOtpResend));
      await tester.pump();
      await tester.pump();
      expect(shownError(tester), ar.phoneOtpSendFailed);

      // The first code is still valid; its result must show.
      await tester.enterText(find.byType(EditableText), '000000');
      await tester.pump();
      expect(client.confirmedCode, '000000');
      expect(shownError(tester), ar.phoneOtpInvalidCode);

      await tester.enterText(find.byType(EditableText), '0');
      await tester.pump();
      expect(shownError(tester), ar.phoneOtpSendFailed);
    });

    // TAS-920: during a resend the old verificationId is still set. A code
    // entered before the new codeSent must be confirmed on the NEW id.
    for (final how in const ['typed', 'submitted', 'retriever']) {
      testWidgets('resend after codeSent: a $how code before the new codeSent '
          'is confirmed on the new id', (tester) async {
        final release = Completer<void>();
        final client = _ScriptedOtpClient([
          _codeSent,
          ({required onCodeSent, required onFailed}) async {
            await release.future;
            onCodeSent(const OtpCodeDispatch(verificationId: 'verification-4'));
          },
        ]);
        await tester.pumpWidget(
          host(
            client,
            // The second listen starts with the resend's new Pinput.
            smsRetriever: how == 'retriever'
                ? _ScriptedSmsRetriever(const [null, '777888'])
                : null,
          ),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(seconds: 60));

        await tester.tap(find.text(ar.phoneOtpResend));
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        if (how != 'retriever') {
          await tester.enterText(find.byType(EditableText), '777888');
        }
        if (how == 'submitted') {
          await tester.testTextInput.receiveAction(TextInputAction.done);
        }
        await tester.pump();
        await tester.pump();
        expect(client.confirmedIds, isEmpty);

        release.complete();
        await tester.pump();
        await tester.pump();
        await tester.pump();

        expect(client.confirmedIds, ['verification-4']);
        expect(client.confirmedCode, '777888');
        verify(() => bloc.add(const PhoneOtpVerified())).called(1);
      });
    }

    testWidgets('an old send\'s auto-retrieval timeout does not end the '
        'resend, so a new code still waits for the new id', (tester) async {
      final release = Completer<void>();
      final client = _ScriptedOtpClient([
        _codeSent,
        ({required onCodeSent, required onFailed}) async {
          await release.future;
          onCodeSent(const OtpCodeDispatch(verificationId: 'verification-4'));
        },
      ]);
      await tester.pumpWidget(host(client));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 60));
      await tester.tap(find.text(ar.phoneOtpResend));
      await tester.pump();

      client.timeouts.first!();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.enterText(find.byType(EditableText), '777888');
      await tester.pump();
      expect(client.confirmedIds, isEmpty);
      release.complete();
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(client.confirmedIds, ['verification-4']);
    });

    testWidgets(
      'a held code that the user edits is not confirmed at codeSent',
      (tester) async {
        final release = Completer<void>();
        final client = _ScriptedOtpClient([
          _codeSent,
          ({required onCodeSent, required onFailed}) async {
            await release.future;
            onCodeSent(const OtpCodeDispatch(verificationId: 'verification-4'));
          },
        ]);
        await tester.pumpWidget(host(client));
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(seconds: 60));
        await tester.tap(find.text(ar.phoneOtpResend));
        await tester.pump();

        await tester.enterText(find.byType(EditableText), '777889');
        await tester.pump();
        await tester.enterText(find.byType(EditableText), '77788');
        await tester.pump();
        release.complete();
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expect(client.confirmedIds, isEmpty);
      },
    );

    testWidgets('a code entered during a resend that then fails stays for '
        '«تأكيد» on the old id', (tester) async {
      final release = Completer<void>();
      final client = _ScriptedOtpClient([
        _codeSent,
        ({required onCodeSent, required onFailed}) async {
          await release.future;
          onFailed(_otherFailure);
        },
      ]);
      await tester.pumpWidget(host(client));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 60));

      await tester.tap(find.text(ar.phoneOtpResend));
      await tester.pump();
      await tester.enterText(find.byType(EditableText), '123456');
      await tester.pump();
      release.complete();
      await tester.pump();
      await tester.pump();
      expect(client.confirmedIds, isEmpty);
      expect(shownError(tester), ar.phoneOtpSendFailed);

      await tester.tap(find.text(ar.otpConfirm));
      await tester.pump();
      await tester.pump();
      expect(client.confirmedIds, ['verification-2']);
      expect(client.confirmedCode, '123456');
    });

    testWidgets('an expired session after codeSent opens resend at once', (
      tester,
    ) async {
      final client = _ScriptedOtpClient([
        _codeSentThenFailed(PhoneOtpLinkFailure.expired),
      ]);
      await tester.pumpWidget(host(client));
      await tester.pump();
      await tester.pump();

      expect(shownError(tester), ar.phoneOtpExpired);
      expect(resendButton(tester).onPressed, isNotNull);
    });
  });
}

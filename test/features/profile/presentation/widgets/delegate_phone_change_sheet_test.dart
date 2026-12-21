// TAS-112: the delegate phone change sheet: form -> code -> confirm.
import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/data/phone_change/delegate_phone_change_api.dart';
import 'package:delegate_app/features/profile/data/phone_change/phone_change_otp_client.dart';
import 'package:delegate_app/features/profile/presentation/widgets/delegate_phone_change_sheet.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

class _MockAuth extends Mock implements FirebaseAuth {}

class _MockUser extends Mock implements User {}

class _FakeCredential extends Fake implements PhoneAuthCredential {}

class _FakeUserCredential extends Fake implements UserCredential {}

class _FakeOtp implements PhoneChangeOtp {
  String? sentTo;
  String? confirmed;
  String? failWith;
  String? sendFailWith;
  bool autoVerify = false;
  bool cancelled = false;
  @override
  bool isApplied = false;
  final sends = <bool>[];
  @override
  Future<PhoneChangeSendResult> sendCode({
    required String e164Phone,
    bool resend = false,
    required void Function() onAutoVerified,
    required void Function(String code) onFailed,
  }) async {
    sentTo = e164Phone;
    sends.add(resend);
    if (sendFailWith != null) {
      onFailed(sendFailWith!);
      return PhoneChangeSendResult.failed;
    }
    if (autoVerify) {
      isApplied = true;
      onAutoVerified();
      return PhoneChangeSendResult.verified;
    }
    return PhoneChangeSendResult.sent;
  }

  @override
  Future<void> confirmCode(String smsCode) async {
    if (failWith != null) throw FirebaseAuthException(code: failWith!);
    confirmed = smsCode;
    isApplied = true;
  }

  @override
  void cancel() => cancelled = true;
}

Future<void> _openAndFill(
  WidgetTester tester, {
  String phone = '01000000002',
}) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const Key('phone_change_new_phone')),
    phone,
  );
  await tester.enterText(
    find.byKey(const Key('phone_change_national_id')),
    '29001010000001',
  );
}

String _codeText(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const Key('phone_change_code')))
    .controller!
    .text;

bool _primaryEnabled(WidgetTester tester) =>
    tester
        .widget<InkWell>(find.byKey(const Key('phone_change_primary')))
        .onTap !=
    null;

Widget _host(Widget sheet, void Function(Object?) onResult) => MaterialApp(
  locale: const Locale('ar'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () async {
            final r = await showModalBottomSheet<String>(
              context: context,
              isScrollControlled: true,
              builder: (_) => sheet,
            );
            onResult(r);
          },
          child: const Text('open'),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('sends the code to the new number and confirms', (tester) async {
    final calls = <String>[];
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        calls.add(name);
        if (name == 'requestDelegatePhoneChange')
          return {'e164': '+201000000002'};
        return {'phoneNumber': '01000000002'};
      },
    );
    final otp = _FakeOtp();
    Object? result;
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (r) => result = r,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('phone_change_new_phone')),
      '01000000002',
    );
    await tester.enterText(
      find.byKey(const Key('phone_change_national_id')),
      '29001010000001',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(otp.sentTo, '+201000000002');
    expect(find.byKey(const Key('phone_change_code')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('phone_change_code')),
      '123456',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(otp.confirmed, '123456');
    expect(calls, ['requestDelegatePhoneChange', 'confirmDelegatePhoneChange']);
    expect(result, '01000000002');
  });

  testWidgets('shows the server reason and stays on the form', (tester) async {
    final api = DelegatePhoneChangeApi(
      call: (name, data) async =>
          throw const PhoneChangeException(PhoneChangeFailure.phoneTaken),
    );
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(
          api: api,
          otp: _FakeOtp(),
          refreshToken: () async {},
        ),
        (_) {},
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('phone_change_new_phone')),
      '01000000002',
    );
    await tester.enterText(
      find.byKey(const Key('phone_change_national_id')),
      '29001010000001',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('phone_change_error')), findsOneWidget);
    expect(find.text('الرقم ده مستخدم في حساب تاني.'), findsOneWidget);
    expect(find.byKey(const Key('phone_change_code')), findsNothing);
  });

  testWidgets('a wrong code shows the wrong-code message', (tester) async {
    final api = DelegatePhoneChangeApi(
      call: (name, data) async => {'e164': '+201000000002'},
    );
    final otp = _FakeOtp()..failWith = 'invalid-verification-code';
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (_) {},
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('phone_change_new_phone')),
      '01000000002',
    );
    await tester.enterText(
      find.byKey(const Key('phone_change_national_id')),
      '29001010000001',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('phone_change_code')),
      '000000',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(find.text('الكود غلط. اتأكد منه وجرّب تاني.'), findsOneWidget);
  });

  // TAS-919 + TAS-928: a send that fails must not leave the sheet busy, and
  // a failed FIRST send stays on the form (the number can be fixed). Sending
  // again with the same number + ID does not call the server again.
  testWidgets('a failed first send stays on the form and retries without a '
      'second server request', (tester) async {
    final calls = <String>[];
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        calls.add(name);
        return {'e164': '+201000000002'};
      },
    );
    final otp = _FakeOtp()..sendFailWith = 'too-many-requests';
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (_) {},
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('محاولات كتير النهارده. جرّب بكرة.'), findsOneWidget);
    expect(find.byKey(const Key('phone_change_new_phone')), findsOneWidget);
    expect(find.byKey(const Key('phone_change_code')), findsNothing);
    expect(otp.sends, [false]);

    otp.sendFailWith = null;
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(otp.sends, [false, false]);
    expect(calls, ['requestDelegatePhoneChange']);
    expect(find.byKey(const Key('phone_change_error')), findsNothing);
    expect(find.byKey(const Key('phone_change_code')), findsOneWidget);
  });

  testWidgets('a changed number after a failed send asks the server again', (
    tester,
  ) async {
    final requested = <String>[];
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        requested.add(data['newPhone'] as String);
        return {'e164': '+2${data['newPhone']}'};
      },
    );
    final otp = _FakeOtp()..sendFailWith = 'invalid-phone-number';
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (_) {},
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('phone_change_new_phone')), findsOneWidget);

    otp.sendFailWith = null;
    await tester.enterText(
      find.byKey(const Key('phone_change_new_phone')),
      '01000000003',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(requested, ['01000000002', '01000000003']);
    expect(otp.sentTo, '+201000000003');
  });

  testWidgets('a failed resend stays on the code step and can resend', (
    tester,
  ) async {
    final calls = <String>[];
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        calls.add(name);
        return {'e164': '+201000000002'};
      },
    );
    final otp = _FakeOtp();
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (_) {},
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();

    otp.sendFailWith = 'too-many-requests';
    await tester.tap(find.text('إعادة إرسال الكود'));
    await tester.pumpAndSettle();
    expect(find.text('محاولات كتير النهارده. جرّب بكرة.'), findsOneWidget);
    expect(find.byKey(const Key('phone_change_code')), findsOneWidget);

    otp.sendFailWith = null;
    await tester.tap(find.text('إعادة إرسال الكود'));
    await tester.pumpAndSettle();
    expect(otp.sends, [false, true, true]);
    expect(calls, ['requestDelegatePhoneChange']);
    expect(find.byKey(const Key('phone_change_error')), findsNothing);
  });

  // TAS-929: instant verification and a tapped «تأكيد» share one server
  // confirm, and the buttons are off while it runs.
  testWidgets('instant verification confirms once and blocks the buttons', (
    tester,
  ) async {
    final confirm = Completer<Map<String, dynamic>>();
    var confirms = 0;
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        if (name == 'requestDelegatePhoneChange')
          return {'e164': '+201000000002'};
        confirms++;
        return confirm.future;
      },
    );
    final otp = _FakeOtp()..autoVerify = true;
    Object? result;
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (r) => result = r,
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pump();
    await tester.pump();

    expect(confirms, 1);
    expect(_primaryEnabled(tester), isFalse);
    await tester.tap(
      find.byKey(const Key('phone_change_primary')),
      warnIfMissed: false,
    );
    // TAS-928: the number is on Auth, so the secondary button is «إلغاء»
    // (off while the confirm runs), not «إعادة الإرسال».
    expect(find.text('إعادة إرسال الكود'), findsNothing);
    await tester.tap(find.text('إلغاء'), warnIfMissed: false);
    await tester.pump();
    expect(confirms, 1);
    expect(otp.sends, [false]);
    expect(result, isNull);

    confirm.complete({'phoneNumber': '01000000002'});
    await tester.pumpAndSettle();
    expect(confirms, 1);
    expect(result, '01000000002');
  });

  testWidgets('a failed confirm after instant verification shows the reason, '
      'ends busy and «تأكيد» retries', (tester) async {
    var confirms = 0;
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        if (name == 'requestDelegatePhoneChange')
          return {'e164': '+201000000002'};
        confirms++;
        if (confirms == 1) throw StateError('network');
        return {'phoneNumber': '01000000002'};
      },
    );
    final otp = _FakeOtp()..autoVerify = true;
    Object? result;
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (r) => result = r,
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();

    expect(confirms, 1);
    expect(find.byKey(const Key('phone_change_error')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(_primaryEnabled(tester), isTrue);

    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(confirms, 2);
    expect(result, '01000000002');
  });

  testWidgets('an expired request sends the delegate back to the form and the '
      'next send asks the server again', (tester) async {
    final calls = <String>[];
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        calls.add(name);
        if (name == 'requestDelegatePhoneChange')
          return {'e164': '+201000000002'};
        throw const PhoneChangeException(PhoneChangeFailure.expired);
      },
    );
    final otp = _FakeOtp();
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (_) {},
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('phone_change_code')),
      '123456',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('phone_change_new_phone')), findsOneWidget);
    expect(find.byKey(const Key('phone_change_error')), findsOneWidget);

    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(calls, [
      'requestDelegatePhoneChange',
      'confirmDelegatePhoneChange',
      'requestDelegatePhoneChange',
    ]);
  });

  // TAS-928 (Grok round 3): once the number is on Auth only the server
  // confirm is left, so «إعادة الإرسال» is off (a new SMS would be wasted).
  testWidgets('after the number is applied a failed confirm turns resend into '
      'إلغاء and «تأكيد» retries', (tester) async {
    var confirms = 0;
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        if (name == 'requestDelegatePhoneChange')
          return {'e164': '+201000000002'};
        confirms++;
        if (confirms == 1) throw StateError('network');
        return {'phoneNumber': '01000000002'};
      },
    );
    final otp = _FakeOtp();
    Object? result;
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (r) => result = r,
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('phone_change_code')),
      '123456',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('phone_change_error')), findsOneWidget);

    expect(
      find.text('إعادة إرسال الكود'),
      findsNothing,
      reason: 'resend is off once the number is applied',
    );
    expect(
      find.text('إلغاء'),
      findsOneWidget,
      reason: 'the delegate can still leave',
    );
    expect(otp.sends, [false]);

    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(confirms, 2);
    expect(result, '01000000002');
  });

  // TAS-928 (Grok round 3), with the real OTP client: A goes on Auth, the
  // server says expired, the delegate types another number B. B must be put
  // on Auth (not skipped as «already applied») and the confirm must finish.
  testWidgets('expired after A was applied, then a new number B confirms with '
      'B on Auth', (tester) async {
    registerFallbackValue(_FakeCredential());
    registerFallbackValue(Duration.zero);
    void completed(PhoneAuthCredential _) {}
    void failed(FirebaseAuthException _) {}
    void sent(String _, int? _) {}
    void timeout(String _) {}
    registerFallbackValue(completed);
    registerFallbackValue(failed);
    registerFallbackValue(sent);
    registerFallbackValue(timeout);
    final auth = _MockAuth();
    final user = _MockUser();
    final linked = <String?>[];
    when(() => auth.currentUser).thenReturn(user);
    when(() => user.providerData).thenReturn(const []);
    when(() => user.linkWithCredential(any())).thenAnswer((inv) async {
      linked.add(
        (inv.positionalArguments.first as PhoneAuthCredential).verificationId,
      );
      return _FakeUserCredential();
    });
    var sendNo = 0;
    when(
      () => auth.verifyPhoneNumber(
        phoneNumber: any(named: 'phoneNumber'),
        timeout: any(named: 'timeout'),
        forceResendingToken: any(named: 'forceResendingToken'),
        verificationCompleted: any(named: 'verificationCompleted'),
        verificationFailed: any(named: 'verificationFailed'),
        codeSent: any(named: 'codeSent'),
        codeAutoRetrievalTimeout: any(named: 'codeAutoRetrievalTimeout'),
      ),
    ).thenAnswer((inv) async {
      sendNo++;
      final sent = inv.namedArguments[#codeSent] as PhoneCodeSent;
      sent(sendNo == 1 ? 'id-a' : 'id-b', sendNo);
    });

    var confirms = 0;
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        if (name == 'requestDelegatePhoneChange') {
          return {
            'e164': '+20${(data as Map)['newPhone'].toString().substring(1)}',
          };
        }
        confirms++;
        if (confirms == 1)
          throw const PhoneChangeException(PhoneChangeFailure.expired);
        // The server checks that Auth has the pending number (B).
        if (linked.last != 'id-b') {
          throw const PhoneChangeException(PhoneChangeFailure.notVerified);
        }
        return {'phoneNumber': '01000000003'};
      },
    );
    Object? result;
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(
          api: api,
          otp: FirebasePhoneChangeOtp(PhoneChangeOtpClient(auth)),
          refreshToken: () async {},
        ),
        (r) => result = r,
      ),
    );
    await _openAndFill(tester, phone: '01000000002');
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('phone_change_code')),
      '111111',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('phone_change_new_phone')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('phone_change_new_phone')),
      '01000000003',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    // TAS-1025: the code typed for A is gone (enterText below would hide it).
    expect(_codeText(tester), isEmpty);
    await tester.enterText(
      find.byKey(const Key('phone_change_code')),
      '222222',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();

    expect(linked, ['id-a', 'id-b']);
    expect(find.byKey(const Key('phone_change_error')), findsNothing);
    expect(result, '01000000003');
  });

  testWidgets('an instant verification after the sheet closed still confirms '
      'on the server', (tester) async {
    final calls = <String>[];
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        calls.add(name);
        if (name == 'requestDelegatePhoneChange')
          return {'e164': '+201000000002'};
        return {'phoneNumber': '01000000002'};
      },
    );
    final otp = _LateOtp();
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (_) {},
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    Navigator.of(
      tester.element(find.byKey(const Key('phone_change_code'))),
    ).pop();
    await tester.pumpAndSettle();

    otp.autoVerified!();
    await tester.pumpAndSettle();
    expect(calls, ['requestDelegatePhoneChange', 'confirmDelegatePhoneChange']);
  });

  testWidgets('a confirm after the sheet closed puts the number on the '
      'session and saved copies (TAS-1024)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final local = AuthLocalDataSourceImpl(
      sharedPreferences: await SharedPreferences.getInstance(),
    );
    final me = DelegateModel.fromJson({
      'uid': 'd1',
      'phoneNumber': '01000000001',
      'nationalityID': '29001010000001',
    }, 'd1');
    CurrentSession.set(me);
    addTearDown(CurrentSession.clear);
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        if (name == 'requestDelegatePhoneChange')
          return {'e164': '+201000000002'};
        return {'phoneNumber': '01000000002'};
      },
    );
    final otp = _LateOtp();
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(
          api: api,
          otp: otp,
          refreshToken: () async {},
          localData: () => local,
        ),
        (_) {},
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    Navigator.of(
      tester.element(find.byKey(const Key('phone_change_code'))),
    ).pop();
    await tester.pumpAndSettle();

    otp.autoVerified!();
    await tester.pumpAndSettle();
    expect(CurrentSession.delegate?.phoneNumber, '01000000002');
  });

  testWidgets('closing the sheet cancels the OTP client', (tester) async {
    final api = DelegatePhoneChangeApi(
      call: (name, data) async => {'e164': '+201000000002'},
    );
    final otp = _FakeOtp();
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (_) {},
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(otp.cancelled, isFalse);

    Navigator.of(
      tester.element(find.byKey(const Key('phone_change_code'))),
    ).pop();
    await tester.pumpAndSettle();
    expect(otp.cancelled, isTrue);
  });

  testWidgets('picking the UAE sends a 05 number', (tester) async {
    Map<String, dynamic>? sent;
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        sent = data;
        return {'e164': '+971501234567'};
      },
    );
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(
          api: api,
          otp: _FakeOtp(),
          refreshToken: () async {},
        ),
        (_) {},
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('+20'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('phone_country_picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('phone_country_uae')));
    await tester.pumpAndSettle();
    expect(find.text('+971'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('phone_change_new_phone')),
      '501234567',
    );
    await tester.enterText(
      find.byKey(const Key('phone_change_national_id')),
      '29001010000001',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(sent?['newPhone'], '0501234567');
  });

  // TAS-355: the form step's secondary button says «إلغاء» (l10n.cancel),
  // not MaterialLocalizations' «الإلغاء».
  testWidgets('the cancel button says إلغاء', (tester) async {
    final api = DelegatePhoneChangeApi(call: (name, data) async => {});
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(
          api: api,
          otp: _FakeOtp(),
          refreshToken: () async {},
        ),
        (_) {},
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('إلغاء'), findsOneWidget);
    expect(find.text('الإلغاء'), findsNothing);
  });

  // TAS-746: digits start on the left in Arabic and English.
  testWidgets('phone, ID and code fields are LTR and left-aligned', (
    tester,
  ) async {
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        if (name == 'requestDelegatePhoneChange')
          return {'e164': '+201000000002'};
        return {'phoneNumber': '01000000002'};
      },
    );
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(
          api: api,
          otp: _FakeOtp(),
          refreshToken: () async {},
        ),
        (_) {},
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    void expectLeftLtr(String key) {
      final field = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(EditableText),
        ),
      );
      expect(field.textDirection, TextDirection.ltr, reason: key);
      expect(field.textAlign, TextAlign.left, reason: key);
    }

    expectLeftLtr('phone_change_new_phone');
    expectLeftLtr('phone_change_national_id');

    await tester.enterText(
      find.byKey(const Key('phone_change_new_phone')),
      '01000000002',
    );
    await tester.enterText(
      find.byKey(const Key('phone_change_national_id')),
      '29001010000001',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expectLeftLtr('phone_change_code');
  });

  // TAS-1024: a refresh keeps the custom token's old phones claim, so the
  // sheet asks for a fresh session and signs in with it.
  Future<void> confirmFlow(
    WidgetTester tester,
    DelegatePhoneChangeSheet sheet,
    void Function(Object?) onResult,
  ) async {
    await tester.pumpWidget(_host(sheet, onResult));
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('phone_change_code')),
      '123456',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
  }

  testWidgets('asks for a new session and signs in with its token', (
    tester,
  ) async {
    Map<String, dynamic>? confirmData;
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        if (name == 'requestDelegatePhoneChange')
          return {'e164': '+201000000002'};
        confirmData = data;
        return {'phoneNumber': '01000000002', 'sessionToken': 'tok-1'};
      },
    );
    final renewed = <String>[];
    var refreshed = 0;
    Object? result;
    await confirmFlow(
      tester,
      DelegatePhoneChangeSheet(
        api: api,
        otp: _FakeOtp(),
        refreshToken: () async => refreshed++,
        renewSession: (t) async => renewed.add(t),
      ),
      (r) => result = r,
    );
    expect(confirmData?['renewSession'], true);
    expect(renewed, ['tok-1']);
    expect(refreshed, 0);
    expect(result, '01000000002');
  });

  testWidgets('without a session token, or when signing in with it fails, '
      'it refreshes the token and still closes with the new number', (
    tester,
  ) async {
    for (final withToken in [false, true]) {
      final api = DelegatePhoneChangeApi(
        call: (name, data) async {
          if (name == 'requestDelegatePhoneChange')
            return {'e164': '+201000000002'};
          return {
            'phoneNumber': '01000000002',
            if (withToken) 'sessionToken': 'tok-1',
          };
        },
      );
      var refreshed = 0;
      Object? result;
      await confirmFlow(
        tester,
        DelegatePhoneChangeSheet(
          key: ValueKey(withToken),
          api: api,
          otp: _FakeOtp(),
          refreshToken: () async => refreshed++,
          renewSession: (_) async => throw Exception('sign-in failed'),
        ),
        (r) => result = r,
      );
      expect(refreshed, 1, reason: 'withToken=$withToken');
      expect(result, '01000000002', reason: 'withToken=$withToken');
    }
  });

  testWidgets(
    'TAS-1036: revoked and the new session failed: tells the delegate '
    'to sign in again; revoked with a new session: no message',
    (tester) async {
      for (final renewFails in [true, false]) {
        final api = DelegatePhoneChangeApi(
          call: (name, data) async {
            if (name == 'requestDelegatePhoneChange')
              return {'e164': '+201000000002'};
            return {
              'phoneNumber': '01000000002',
              'sessionToken': 'tok',
              'revoked': true,
            };
          },
        );
        await confirmFlow(
          tester,
          DelegatePhoneChangeSheet(
            key: ValueKey(renewFails),
            api: api,
            otp: _FakeOtp(),
            refreshToken: () async {},
            renewSession: (_) async {
              if (renewFails) throw Exception('sign-in failed');
            },
          ),
          (_) {},
        );
        expect(
          find.textContaining('هتخرج دلوقتي، ادخل تاني بالرقم الجديد'),
          renewFails ? findsOneWidget : findsNothing,
          reason: 'renewFails=$renewFails',
        );
        ScaffoldMessenger.of(
          tester.element(find.text('open')),
        ).removeCurrentSnackBar();
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets('no_profile shows the sign-in-again message', (tester) async {
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        throw FirebaseFunctionsException(
          message: 'x',
          code: 'failed-precondition',
          details: {'reason': 'no_profile'},
        );
      },
    );
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(
          api: api,
          otp: _FakeOtp(),
          refreshToken: () async {},
        ),
        (_) {},
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('اخرج وادخل تاني بالرقم الجديد'),
      findsOneWidget,
    );
  });

  // TAS-1025: after `expired` the sheet goes back to the form; the code step
  // for the next number starts with an empty code field.
  testWidgets('expired, then a new number: the code field is empty', (
    tester,
  ) async {
    var confirms = 0;
    final api = DelegatePhoneChangeApi(
      call: (name, data) async {
        if (name == 'requestDelegatePhoneChange') {
          return {
            'e164': '+20${(data as Map)['newPhone'].toString().substring(1)}',
          };
        }
        confirms++;
        if (confirms == 1)
          throw const PhoneChangeException(PhoneChangeFailure.expired);
        return {'phoneNumber': '01000000003'};
      },
    );
    final otp = _FakeOtp();
    Object? result;
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (r) => result = r,
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('phone_change_code')),
      '111111',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('phone_change_new_phone')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('phone_change_new_phone')),
      '01000000003',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(otp.sentTo, '+201000000003');
    expect(_codeText(tester), isEmpty);

    await tester.enterText(
      find.byKey(const Key('phone_change_code')),
      '222222',
    );
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    expect(otp.confirmed, '222222');
    expect(result, '01000000003');
  });

  // TAS-1025 (Grok note 2): a resent SMS carries a new code too.
  testWidgets('a resend clears the typed code', (tester) async {
    final api = DelegatePhoneChangeApi(
      call: (name, data) async => {'e164': '+201000000002'},
    );
    final otp = _FakeOtp();
    await tester.pumpWidget(
      _host(
        DelegatePhoneChangeSheet(api: api, otp: otp, refreshToken: () async {}),
        (_) {},
      ),
    );
    await _openAndFill(tester);
    await tester.tap(find.byKey(const Key('phone_change_primary')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('phone_change_code')),
      '111111',
    );
    await tester.tap(find.text('إعادة إرسال الكود'));
    await tester.pumpAndSettle();
    expect(otp.sends, [false, true]);
    expect(_codeText(tester), isEmpty);
  });
}

/// Keeps onAutoVerified so a test can fire it after the sheet closed.
class _LateOtp extends _FakeOtp {
  void Function()? autoVerified;
  @override
  Future<PhoneChangeSendResult> sendCode({
    required String e164Phone,
    bool resend = false,
    required void Function() onAutoVerified,
    required void Function(String code) onFailed,
  }) async {
    autoVerified = onAutoVerified;
    return PhoneChangeSendResult.sent;
  }
}

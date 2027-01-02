import 'package:delegate_app/features/auth/data/invite_signup_api.dart';
import 'package:delegate_app/features/auth/domain/invite_signup.dart';
import 'package:delegate_app/features/auth/presentation/pages/invite_signup_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

SignupInvite _invite({
  String channel = 'sms',
  String role = 'company-admin',
  String email = '',
  String status = 'pending',
}) => SignupInvite.fromMap('inv1', {
  'channel': channel,
  'roleToAssign': role,
  'phoneNumber': '01011920001',
  'email': email,
  'companyName': 'شركة أ',
  'status': status,
});

class _Api extends InviteSignupApi {
  _Api(this.invite, {this.signedIn = false});
  final SignupInvite? invite;
  final bool signedIn;
  Object? registerError;
  int codes = 0;
  final registered = <String>[];

  @override
  Future<bool> hasSession() async => signedIn;
  @override
  Future<SignupInvite?> load(String inviteId) async => invite;
  @override
  Future<String> sendCode(String inviteId) async {
    codes++;
    return 'sms';
  }

  @override
  Future<void> register(
    SignupInvite invite, {
    required String name,
    required String password,
    String code = '',
  }) async {
    final error = registerError;
    if (error != null) throw error;
    registered.add('$name|$password|$code');
  }
}

Future<List<Uri>> _pump(
  WidgetTester tester,
  _Api api, {
  bool enabled = true,
}) async {
  final opened = <Uri>[];
  final router = GoRouter(
    initialLocation: '/finish-signup?inviteId=inv1',
    routes: [
      GoRoute(
        path: '/finish-signup',
        builder: (_, state) => InviteSignupScreen(
          inviteId: state.uri.queryParameters['inviteId'] ?? '',
          api: api,
          isEnabled: () async => enabled,
          openWeb: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      ),
      GoRoute(path: '/', builder: (_, _) => const Text('HOME')),
      GoRoute(path: '/login', builder: (_, _) => const Text('LOGIN')),
    ],
  );
  await tester.pumpWidget(
    MaterialApp.router(
      routerConfig: router,
      locale: const Locale('ar'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _fill(
  WidgetTester tester, {
  String? code = '123456',
  String confirm = 'Passw0rd!x',
}) async {
  if (code != null) {
    await tester.enterText(find.byKey(const Key('invite_code')), code);
  }
  await tester.enterText(find.byKey(const Key('invite_name')), 'مشرف وهمي');
  await tester.enterText(
    find.byKey(const Key('invite_password')),
    'Passw0rd!x',
  );
  await tester.enterText(find.byKey(const Key('invite_confirm')), confirm);
}

void main() {
  testWidgets('a phone invite: code, name, password twice, then the login', (
    tester,
  ) async {
    final api = _Api(_invite());
    final opened = await _pump(tester, api);
    expect(opened, isEmpty);
    expect(find.text('01011920001'), findsOneWidget);
    await _tap(tester, 'invite_send_code');
    expect(api.codes, 1);
    await _fill(tester);
    await _tap(tester, 'invite_save');
    expect(api.registered, ['مشرف وهمي|Passw0rd!x|123456']);
    expect(find.byKey(const Key('invite_signup_done')), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('LOGIN'), findsOneWidget);
  });

  testWidgets('an email supervisor invite asks for no code', (tester) async {
    final api = _Api(_invite(channel: 'email', email: 'a@tashil-dev.test'));
    await _pump(tester, api);
    expect(find.byKey(const Key('invite_send_code')), findsNothing);
    await _fill(tester, code: null);
    await _tap(tester, 'invite_save');
    expect(api.registered, ['مشرف وهمي|Passw0rd!x|']);
  });

  testWidgets('nothing is sent with two different passwords or no code', (
    tester,
  ) async {
    final api = _Api(_invite());
    await _pump(tester, api);
    await _fill(tester, confirm: 'other-one');
    await _tap(tester, 'invite_save');
    await _fill(tester, code: '12');
    await _tap(tester, 'invite_save');
    expect(api.registered, isEmpty);
  });

  testWidgets('a wrong code keeps the form, a used invite does not', (
    tester,
  ) async {
    final api = _Api(_invite())
      ..registerError = const InviteSignupException('code_wrong');
    await _pump(tester, api);
    await _fill(tester);
    await _tap(tester, 'invite_save');
    expect(find.text('الكود غلط.'), findsOneWidget);
    api.registerError = const InviteSignupException('invite_already_claimed');
    await _tap(tester, 'invite_save');
    expect(find.byKey(const Key('invite_save')), findsNothing);
    expect(find.text('الدعوة دي اتستخدمت قبل كده.'), findsOneWidget);
  });

  testWidgets('a cancelled invite shows no form and leads back to the app', (
    tester,
  ) async {
    await _pump(tester, _Api(_invite(status: 'canceled')));
    expect(find.byKey(const Key('invite_save')), findsNothing);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });

  group('the web page opens instead', () {
    final page = Uri.parse(
      'https://tashil-admin-dev.web.app/finish-signup?inviteId=inv1',
    );
    testWidgets('with the switch off', (tester) async {
      expect(await _pump(tester, _Api(_invite()), enabled: false), [page]);
    });
    testWidgets('for a chain admin', (tester) async {
      final invite = _invite(
        channel: 'email',
        role: 'org-admin',
        email: 'a@tashil-dev.test',
      );
      expect(await _pump(tester, _Api(invite)), [page]);
    });
    testWidgets('for an old invite without a channel', (tester) async {
      final invite = _invite(channel: '', email: 'a@tashil-dev.test');
      expect(await _pump(tester, _Api(invite)), [page]);
    });
    testWidgets('while someone is signed in', (tester) async {
      expect(await _pump(tester, _Api(_invite(), signedIn: true)), [page]);
    });
  });

  test('the switch is off when Remote Config cannot be read', () async {
    expect(await InviteAppSignupConfig.isEnabled(), isFalse);
  });

  test('the internal email is never shown', () {
    expect(shownEmail('inv-0a@phone.tashil.invalid'), '');
    expect(shownEmail(' a@b.test '), 'a@b.test');
    expect(shownEmail(null), '');
  });
}

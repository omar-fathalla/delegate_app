// TAS-483: a failed save in the profile's edit sheet (name / email / phone)
// shows its message on the field inside the sheet. Before, the snackbar went
// to the screen under the modal and the person saw nothing.
import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/profile/data/staff_contact_api.dart';
import 'package:delegate_app/features/profile/presentation/pages/user_profile_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthBloc extends Mock implements AuthBloc {}

class _FakeStaffContactApi implements StaffContactApi {
  _FakeStaffContactApi(this.results);

  /// One entry per call: a String is returned, anything else is thrown.
  final List<Object> results;
  final List<String> calls = [];

  @override
  Future<String> updatePhone(String phone) async {
    calls.add(phone);
    final next = results[calls.length - 1];
    if (next is String) return next;
    throw next;
  }

  @override
  Future<void> syncEmail() async {}
}

FirebaseFunctionsException _phoneTaken() => FirebaseFunctionsException(
  code: 'already-exists',
  message: 'This number belongs to another account.',
  details: {'reason': 'phone_taken'},
);

void main() {
  late MockAuthBloc bloc;

  setUpAll(() => registerFallbackValue(CheckAutoLoginRequested()));

  setUp(() {
    bloc = MockAuthBloc();
    when(() => bloc.stream).thenAnswer((_) => const Stream.empty());
    when(() => bloc.state).thenReturn(AuthInitial());
  });

  Future<void> openSheet(
    WidgetTester tester,
    _FakeStaffContactApi api, {
    String fieldType = 'phone',
    String initialValue = '01000000001',
    Future<void> Function(String email)? requestEmailChange,
  }) async {
    // About the M31's width, so a long message would wrap.
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    // AuthBloc above the app, as in main.dart: the sheet is its own route.
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: bloc,
        child: MaterialApp(
          // The app theme (Cairo, M3 type scale), as on the device.
          theme: AppTheme.lightTheme(),
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => EditInfoBottomSheet(
                      fieldType: fieldType,
                      initialValue: initialValue,
                      staffContactApi: api,
                      requestEmailChange: requestEmailChange,
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(EditInfoBottomSheet), findsOneWidget);
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'phone_taken shows inside the open sheet, then clears on typing',
    (tester) async {
      final api = _FakeStaffContactApi([_phoneTaken()]);
      await openSheet(tester, api);

      await tester.enterText(find.byType(TextFormField), '01000000007');
      await save(tester);

      expect(api.calls, ['01000000007']);
      expect(find.byType(EditInfoBottomSheet), findsOneWidget);
      final message = find.descendant(
        of: find.byType(EditInfoBottomSheet),
        matching: find.text('الرقم ده مسجل على حساب تاني.'),
      );
      expect(message, findsOneWidget);
      // Not a hidden snackbar under the modal.
      expect(find.byType(SnackBar), findsNothing);

      await tester.enterText(find.byType(TextFormField), '0100000000');
      await tester.pump();
      expect(find.text('الرقم ده مسجل على حساب تاني.'), findsNothing);
    },
  );

  testWidgets(
    'an unexpected error shows its full support number, not cut off',
    (tester) async {
      final api = _FakeStaffContactApi([StateError('boom')]);
      await openSheet(tester, api);

      await save(tester);

      final message = find.textContaining('قولّه الرقم');
      expect(message, findsOneWidget);
      final text = tester.widget<Text>(message).data!;
      expect(text, matches(RegExp(r'قولّه الرقم [A-Z2-9]{6}$')));
      final paragraph = tester.renderObject<RenderParagraph>(message);
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(find.byType(EditInfoBottomSheet), findsOneWidget);
    },
  );

  testWidgets(
    'retry with the same value after an error calls the server again',
    (tester) async {
      final api = _FakeStaffContactApi([
        FirebaseFunctionsException(code: 'unavailable', message: 'x'),
        _phoneTaken(),
      ]);
      await openSheet(tester, api);

      await save(tester);
      expect(find.text('مفيش اتصال بالسيرفر، جرّب تاني.'), findsOneWidget);

      await save(tester);
      expect(api.calls, hasLength(2));
      expect(find.text('مفيش اتصال بالسيرفر، جرّب تاني.'), findsNothing);
      expect(find.text('الرقم ده مسجل على حساب تاني.'), findsOneWidget);
    },
  );

  testWidgets('success closes the sheet and shows the snackbar', (
    tester,
  ) async {
    final api = _FakeStaffContactApi(['01012345678']);
    await openSheet(tester, api);

    await tester.enterText(find.byType(TextFormField), '01012345678');
    await save(tester);

    expect(find.byType(EditInfoBottomSheet), findsNothing);
    expect(find.text('تم تحديث رقم الجوال'), findsOneWidget);
    // TAS-831: no auto-login (it signed out a user without «تذكرني»).
    verify(() => bloc.add(any(that: isA<AuthDelegateUpdated>()))).called(1);
    verifyNever(() => bloc.add(any(that: isA<CheckAutoLoginRequested>())));
  });

  group('email (TAS-510)', () {
    Future<void> Function(String) failingWith(
      String code,
      List<String> calls,
    ) => (email) async {
      calls.add(email);
      throw FirebaseAuthException(code: code);
    };

    testWidgets(
      'requires-recent-login shows "sign in again" inside the open sheet',
      (tester) async {
        final calls = <String>[];
        await openSheet(
          tester,
          _FakeStaffContactApi([]),
          fieldType: 'email',
          initialValue: 'old@tashil-dev.test',
          requestEmailChange: failingWith('requires-recent-login', calls),
        );
        await tester.enterText(
          find.byType(TextFormField),
          'new@tashil-dev.test',
        );
        await save(tester);

        expect(calls, ['new@tashil-dev.test']);
        expect(find.byType(EditInfoBottomSheet), findsOneWidget);
        expect(
          find.text('لأمان حسابك، اخرج وادخل من جديد، وبعدين جرّب تاني.'),
          findsOneWidget,
        );
        expect(find.textContaining('قولّه الرقم'), findsNothing);

        await tester.enterText(
          find.byType(TextFormField),
          'new2@tashil-dev.test',
        );
        await tester.pump();
        expect(
          find.text('لأمان حسابك، اخرج وادخل من جديد، وبعدين جرّب تاني.'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'network-request-failed shows the no-connection text, no problem number',
      (tester) async {
        await openSheet(
          tester,
          _FakeStaffContactApi([]),
          fieldType: 'email',
          initialValue: 'old@tashil-dev.test',
          requestEmailChange: failingWith('network-request-failed', []),
        );
        await tester.enterText(
          find.byType(TextFormField),
          'new@tashil-dev.test',
        );
        await save(tester);

        expect(find.text('مفيش اتصال بالسيرفر، جرّب تاني.'), findsOneWidget);
        expect(find.textContaining('قولّه الرقم'), findsNothing);
      },
    );

    testWidgets('an unknown Auth code still gets a problem number', (
      tester,
    ) async {
      await openSheet(
        tester,
        _FakeStaffContactApi([]),
        fieldType: 'email',
        initialValue: 'old@tashil-dev.test',
        requestEmailChange: failingWith('internal-error', []),
      );
      await tester.enterText(find.byType(TextFormField), 'new@tashil-dev.test');
      await save(tester);

      expect(find.textContaining('قولّه الرقم'), findsOneWidget);
    });

    testWidgets('success closes the sheet and does not promise a link', (
      tester,
    ) async {
      final calls = <String>[];
      await openSheet(
        tester,
        _FakeStaffContactApi([]),
        fieldType: 'email',
        initialValue: 'old@tashil-dev.test',
        requestEmailChange: (email) async => calls.add(email),
      );
      await tester.enterText(find.byType(TextFormField), 'new@tashil-dev.test');
      await save(tester);

      expect(calls, ['new@tashil-dev.test']);
      expect(find.byType(EditInfoBottomSheet), findsNothing);
      expect(
        find.text(
          'لو الإيميل ده مش مستعمل في حساب تاني، هيوصلك عليه رابط تأكيد. الإيميل هيتغيّر بعد ما تفتح الرابط.',
        ),
        findsOneWidget,
      );
    });
  });
}

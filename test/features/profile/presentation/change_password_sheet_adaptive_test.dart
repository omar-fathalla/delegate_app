import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/profile/presentation/pages/user_profile_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

/// TAS-158: the change-password sheet opens as a dialog on wide web windows
/// and stays a bottom sheet on mobile. Submit is never reached with valid
/// input, so Firebase Auth is not touched.
void main() {
  tearDown(WebRuntimePolicy.debugReset);

  Future<void> open(
    WidgetTester tester, {
    required bool web,
    Future<bool> Function(String current, String next)? action,
  }) async {
    WebRuntimePolicy.debugIsWebOverride = web;
    // The mobile header row overflows a phone width with the test font
    // (Ahem), so the mobile case uses a wider view; the platform, not the
    // width, picks the bottom sheet there.
    tester.view.physicalSize = web
        ? const Size(1440, 900)
        : const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showUserChangePasswordSheet(
                  context,
                  changePasswordAction: action,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('wide web opens a dialog with the buttons in its footer', (
    tester,
  ) async {
    await open(tester, web: true);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(TextFormField), findsNWidgets(3));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('hr_sheet_actions')),
        matching: find.byKey(const ValueKey('change_password_submit')),
      ),
      findsOneWidget,
    );

    // Validation still runs from the footer button.
    await tester.tap(find.byKey(const ValueKey('change_password_submit')));
    await tester.pumpAndSettle();
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.text(l10n.enterCurrentPassword), findsOneWidget);
    expect(find.byType(Dialog), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('change_password_cancel')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('mobile still opens the bottom sheet', (tester) async {
    await open(tester, web: false);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(TextFormField), findsNWidgets(3));
    expect(find.byKey(const ValueKey('hr_sheet_actions')), findsNothing);
  });

  group('a failed change shows its message inside (TAS-505)', () {
    Future<void> fill(WidgetTester tester) async {
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'old-secret');
      await tester.enterText(fields.at(1), 'new-secret');
      await tester.enterText(fields.at(2), 'new-secret');
    }

    Future<void> submit(WidgetTester tester, {required bool web}) async {
      await tester.tap(
        web
            ? find.byKey(const ValueKey('change_password_submit'))
            : find.widgetWithText(FilledButton, 'Save'),
      );
      await tester.pumpAndSettle();
    }

    for (final web in [false, true]) {
      final where = web ? 'the web dialog' : 'the bottom sheet';

      testWidgets(
        'wrong current password: on the field, in $where, cleared on typing',
        (tester) async {
          final calls = <String>[];
          await open(
            tester,
            web: web,
            action: (current, next) async {
              calls.add('$current>$next');
              throw FirebaseAuthException(code: 'invalid-credential');
            },
          );
          await fill(tester);
          await submit(tester, web: web);

          final l10n = await AppLocalizations.delegate.load(const Locale('en'));
          expect(calls, ['old-secret>new-secret']);
          expect(find.byType(web ? Dialog : BottomSheet), findsOneWidget);
          expect(find.text(l10n.changePasswordWrongCurrent), findsOneWidget);
          expect(find.byType(SnackBar), findsNothing);

          await tester.enterText(
            find.byType(TextFormField).at(0),
            'old-secret-2',
          );
          await tester.pump();
          expect(find.text(l10n.changePasswordWrongCurrent), findsNothing);

          // Retry after the error reaches the action again.
          await submit(tester, web: web);
          expect(calls, hasLength(2));
        },
      );

      testWidgets(
        'an unknown failure shows the full problem number under the fields in $where',
        (tester) async {
          await open(
            tester,
            web: web,
            action: (_, _) async => throw StateError('boom'),
          );
          await fill(tester);
          await submit(tester, web: web);

          final error = find.byKey(const ValueKey('change_password_error'));
          expect(error, findsOneWidget);
          expect(
            tester.widget<Text>(error).data,
            matches(RegExp(r'[A-Z2-9]{6}$')),
          );
          expect(find.byType(web ? Dialog : BottomSheet), findsOneWidget);
        },
      );
    }

    testWidgets('a cancelled two-step code shows no error', (tester) async {
      await open(tester, web: false, action: (_, _) async => false);
      await fill(tester);
      await submit(tester, web: false);

      expect(find.byKey(const ValueKey('change_password_error')), findsNothing);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('success closes the sheet', (tester) async {
      await open(tester, web: false, action: (_, _) async => true);
      await fill(tester);
      await submit(tester, web: false);

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text(l10n.passwordChanged), findsOneWidget);
    });

    testWidgets(
      'a new password of spaces around 5 letters is refused before sending',
      (tester) async {
        var called = false;
        await open(tester, web: false, action: (_, _) async => called = true);
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'old-secret');
        await tester.enterText(fields.at(1), '  abcde ');
        await tester.enterText(fields.at(2), '  abcde ');
        await submit(tester, web: false);

        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        expect(called, isFalse);
        expect(find.text(l10n.passwordMin6), findsOneWidget);
      },
    );
  });
}

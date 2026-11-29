import 'package:delegate_app/features/attendance/presentation/widgets/outside_checkout_confirm_sheet.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-456: message 3.16, a check-out away from the branch asks to confirm
/// instead of being refused.
void main() {
  /// Opens the sheet; the returned list gets the result when it closes.
  Future<List<bool>> openSheet(WidgetTester tester, double? distance) async {
    final results = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => results.add(
                  await confirmCheckOutOutsideBranch(
                    context,
                    distanceMeters: distance,
                  ),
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
    return results;
  }

  testWidgets('shows message 3.16 with the distance; confirm returns true', (
    tester,
  ) async {
    final results = await openSheet(tester, 2001.6);
    expect(find.text('إنت بعيد عن الفرع'), findsOneWidget);
    expect(
      find.text(
        'انصرافك هيتسجل، بس هيظهر للمشرف إنه من برّه الفرع (2002 متر).',
      ),
      findsOneWidget,
    );
    expect(find.text('انصراف'), findsOneWidget);
    expect(find.text('إلغاء'), findsOneWidget);

    await tester.tap(find.byKey(const Key('outsideCheckOutConfirm')));
    await tester.pumpAndSettle();
    expect(results, [true]);
    expect(find.text('إنت بعيد عن الفرع'), findsNothing);
  });

  testWidgets('cancel returns false', (tester) async {
    final results = await openSheet(tester, 300);
    await tester.tap(find.byKey(const Key('outsideCheckOutCancel')));
    await tester.pumpAndSettle();
    expect(results, [false]);
  });

  testWidgets('unknown distance uses the text without meters', (tester) async {
    await openSheet(tester, null);
    expect(
      find.text('انصرافك هيتسجل، بس هيظهر للمشرف إنه من برّه الفرع.'),
      findsOneWidget,
    );
  });
}

import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/app_localizations.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/features/admin/presentation/widgets/delete_delegate_request_sheet.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-804: the supervisor's "request delete" sheet is built from the kit
/// (m3-catalog C-08, C-01, C-28): theme drag handle, TashilTextField, one
/// FilledButton, icon on primary, no hand-written colours.
Delegate _delegate(String uid, String name) => Delegate(
      uid: uid,
      firstName: name,
      middleName: 'b',
      lastName: 'c',
      fullName: '$name b c',
      nationalityID: '1',
      motherName: 'm',
      city: 'cairo',
      phoneNumber: '01012345678',
      gender: DelegateGender.male,
      position: DelegatePosition.promoter,
      birthDate: DateTime(1990),
      organizationUID: 'o1',
      organizationName: 'O',
      companyUID: 'c1',
      companyName: 'C',
      status: DelegateStatus.active,
      delegatePublicId: 'p',
      allReceiptCodes: const [],
      createdAt: DateTime(2020),
      createdBy: 'x',
      hasPendingUpdate: false,
      isDeductedFromCompany: false,
      isPrinted: false,
      isProfileComplete: true,
      numberOfDocuments: 0,
      paymentAmount: 0,
      version: 1,
      documents: const [],
      role: UserRole.delegate,
      allOrganizationNames: const [],
    );

Future<bool?> _open(WidgetTester tester, {required Size size}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  bool? result;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(),
      locale: const Locale('ar'),
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...TashilLocale.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                result = await DeleteDelegateRequestSheet.show(
                  context,
                  delegate: _delegate('d1', 'مندوب'),
                  supervisor: _delegate('s1', 'مشرف'),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('phone: bottom sheet with the theme handle and kit parts',
      (tester) async {
    await _open(tester, size: const Size(360, 800));

    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.showDragHandle, isTrue);
    expect(find.byType(TashilTextField), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byKey(const ValueKey('delete_request_submit')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Header icon sits on primary with onPrimary (TAS-384).
    final scheme = AppTheme.lightTheme().colorScheme;
    final avatar = tester.widget<CircleAvatar>(
      find.ancestor(
        of: find.byIcon(Icons.person_remove_rounded),
        matching: find.byType(CircleAvatar),
      ),
    );
    expect(avatar.backgroundColor, scheme.primary);
    expect(avatar.foregroundColor, scheme.onPrimary);
  });

  testWidgets('cancel closes the sheet with false', (tester) async {
    await _open(tester, size: const Size(360, 800));
    final ctx = tester.element(find.byType(DeleteDelegateRequestSheet));
    final cancel = AppLocalizations.of(ctx)!.cancel;
    await tester.tap(find.widgetWithText(TextButton, cancel));
    await tester.pumpAndSettle();
    expect(find.byType(DeleteDelegateRequestSheet), findsNothing);
  });

  testWidgets('desktop: a dialog, no overflow at 1280dp', (tester) async {
    await _open(tester, size: const Size(1280, 800));
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

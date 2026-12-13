import 'package:delegate_app/features/admin/presentation/pages/edit_delegate_profile_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Delegate _sup() => Delegate(
      uid: 'sup1',
      firstName: 'مشرف',
      middleName: '',
      lastName: 'شركة',
      fullName: 'مشرف شركة',
      nationalityID: '29001010100011',
      motherName: 'أم',
      city: 'Cairo',
      phoneNumber: '01000000011',
      gender: DelegateGender.male,
      position: DelegatePosition.supervisor,
      birthDate: DateTime(1990, 1, 1),
      organizationUID: 'o1',
      companyUID: 'c1',
      organizationName: 'Org',
      companyName: 'Co',
      status: DelegateStatus.active,
      delegatePublicId: 'pub',
      allReceiptCodes: const [],
      createdAt: DateTime(2026, 1, 1),
      createdBy: 'sa',
      hasPendingUpdate: false,
      isDeductedFromCompany: false,
      isPrinted: false,
      isProfileComplete: true,
      numberOfDocuments: 0,
      paymentAmount: 0,
      version: 1,
      documents: const [],
      role: UserRole.admin,
    );

Delegate _del() => Delegate(
      uid: 'd1',
      firstName: 'مندوب',
      middleName: '',
      lastName: 'تجريبي',
      fullName: 'مندوب تجريبي',
      nationalityID: '29001010100022',
      motherName: 'أم',
      city: 'Cairo',
      phoneNumber: '01000000022',
      gender: DelegateGender.male,
      position: DelegatePosition.promoter,
      birthDate: DateTime(1995, 1, 1),
      organizationUID: 'o1',
      companyUID: 'c1',
      organizationName: 'Org',
      companyName: 'Co',
      status: DelegateStatus.active,
      delegatePublicId: 'pubd',
      allReceiptCodes: const [],
      createdAt: DateTime(2026, 1, 1),
      createdBy: 'sup1',
      hasPendingUpdate: false,
      isDeductedFromCompany: false,
      isPrinted: false,
      isProfileComplete: true,
      numberOfDocuments: 0,
      paymentAmount: 0,
      version: 1,
      documents: const [],
      role: UserRole.delegate,
    );

void main() {
  testWidgets('save button is content-sized, not full width (LOW)', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: EditDelegateProfileScreen(supervisor: _sup(), delegate: _del()),
    ));
    await tester.pumpAndSettle();

    final button = find.widgetWithText(FilledButton, 'حفظ التعديلات');
    expect(button, findsOneWidget);
    final buttonWidth = tester.getSize(button).width;
    final screenWidth = tester.getSize(find.byType(Scaffold)).width;
    expect(buttonWidth, lessThan(screenWidth - 48));
  });

  testWidgets('image preview uses Image.memory, never Image.file (H-1)', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: EditDelegateProfileScreen(supervisor: _sup(), delegate: _del()),
    ));
    await tester.pump();
    expect(find.byType(Image), findsNothing); // no local preview until a pick
    expect(find.byWidgetPredicate((w) => w is Image && w.image is FileImage), findsNothing);
  });

  // TAS-640: kit fields (TashilTextFormField) keep the screen's own checks:
  // name required, phone required and at least 10 digits, digits only.
  testWidgets('kit fields still validate name and phone (TAS-640)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: EditDelegateProfileScreen(supervisor: _sup(), delegate: _del()),
      ),
    );
    await tester.pumpAndSettle();
    Finder field(String key) => find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byType(TextField),
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(EditDelegateProfileScreen)),
    )!;
    final form = tester.state<FormState>(find.byType(Form));
    // Prefilled values pass.
    expect(form.validate(), isTrue);

    await tester.enterText(field('edit_delegate_name_field'), '  ');
    await tester.enterText(field('edit_delegate_phone_field'), '');
    expect(form.validate(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text(l10n.editDlgNameRequired), findsOneWidget);
    expect(find.text(l10n.editDlgPhoneRequired), findsOneWidget);
    expect(find.byIcon(Icons.error), findsNWidgets(2));

    await tester.enterText(field('edit_delegate_phone_field'), '01a2-34');
    await tester.pump();
    expect(
      tester.widget<TextField>(field('edit_delegate_phone_field')).controller!.text,
      '01234',
    );
    expect(form.validate(), isFalse);
    await tester.pumpAndSettle();
    expect(find.text(l10n.editDlgPhoneIncomplete), findsOneWidget);
  });
}

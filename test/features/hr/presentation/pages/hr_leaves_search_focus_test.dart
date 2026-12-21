import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_leaves_and_excuses_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';

final _hr = Delegate(
  uid: 'hr-1',
  firstName: 'Fake',
  middleName: '',
  lastName: 'HR',
  fullName: 'Fake HR',
  nationalityID: '0',
  motherName: '',
  city: 'Cairo',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1995),
  organizationUID: 'org-1',
  organizationName: 'Org',
  companyUID: 'co-1',
  companyName: 'Company',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'test',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.hr,
);

/// TAS-670 (as TAS-403): the leaves search field must not keep its focus
/// once the supervisor moves on, or Flutter hands the focus back when a
/// sheet or dialog closes and the keyboard reopens over the bottom tabs
/// (Samsung keyboard on the M31).
void main() {
  const search = ValueKey('hr_leaves_search');
  const manage = ValueKey('hr_leaves_manage_balances');

  tearDown(WebRuntimePolicy.debugReset);

  Future<void> pump(WidgetTester tester) async {
    WebRuntimePolicy.debugIsWebOverride = false;
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HRLeavesAndExcusesScreen(
            hrDelegate: _hr,
            showAppBar: false,
            firestore: FakeFirebaseFirestore(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool searchHasFocus(WidgetTester tester) => tester
      .widget<EditableText>(
        find.descendant(
          of: find.byKey(search),
          matching: find.byType(EditableText),
        ),
      )
      .focusNode
      .hasFocus;

  testWidgets('a sheet opened after a search does not give the focus back', (
    tester,
  ) async {
    await pump(tester);
    await tester.enterText(find.byKey(search), 'Maestro TAS-414');
    await tester.pump();
    expect(searchHasFocus(tester), isTrue);

    await tester.tap(find.byKey(manage));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await tester.pumpAndSettle();

    expect(searchHasFocus(tester), isFalse);
    expect(find.text('Maestro TAS-414'), findsOneWidget);
  });

  testWidgets('clearing the search drops the focus', (tester) async {
    await pump(tester);
    await tester.enterText(find.byKey(search), 'Maestro TAS-414');
    await tester.pump();
    expect(searchHasFocus(tester), isTrue);

    await tester.tap(find.byIcon(Icons.clear_rounded));
    await tester.pumpAndSettle();

    expect(searchHasFocus(tester), isFalse);
    expect(find.text('Maestro TAS-414'), findsNothing);
  });
}

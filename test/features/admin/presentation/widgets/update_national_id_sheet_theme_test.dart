// TAS-961: the national ID request sheet used to open with a transparent
// background and draw its own surface card, so the theme drag handle sat
// above the card on the scrim. It now takes colour, shape and handle from
// the sheet theme, and the Dialog on desktop keeps the Dialog surface.
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/admin/presentation/widgets/update_national_id_request_sheet.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Delegate _sup() => Delegate(
  uid: 'seed-fake-sup',
  firstName: 'مشرف',
  middleName: '',
  lastName: 'وهمي',
  fullName: 'مشرف وهمي',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000902',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-org',
  organizationName: 'Fake Org',
  companyUID: 'seed-fake-co',
  companyName: 'شركة وهمية',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  version: 1,
  documents: const [],
  role: UserRole.delegate,
);

void main() {
  for (final desktop in [false, true]) {
    testWidgets('national ID request ${desktop ? 'dialog' : 'sheet'} '
        'takes its surface from the host (TAS-961)', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = desktop
          ? const Size(1200, 900)
          : const Size(400, 900);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ar'),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => UpdateNationalIdRequestSheet.show(
                  context,
                  supervisor: _sup(),
                  currentNationalId: '29001010101010',
                  companyUID: 'seed-fake-co',
                  delegateName: 'مندوب وهمي',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final sheet = find.byType(UpdateNationalIdRequestSheet);
      expect(sheet, findsOneWidget);
      // No surface of its own: every Material inside the sheet is
      // transparent, so the host (theme sheet or Dialog) shows through.
      final own = tester
          .widgetList<Material>(
            find.descendant(of: sheet, matching: find.byType(Material)),
          )
          .where((m) => m.type == MaterialType.canvas && m.color != null);
      expect(own, isEmpty);
      if (desktop) {
        expect(find.byType(Dialog), findsOneWidget);
      } else {
        final bottomSheet = tester.widget<BottomSheet>(
          find.byType(BottomSheet),
        );
        // The route passes the theme colour down; before TAS-961 it was
        // Colors.transparent.
        expect(bottomSheet.backgroundColor, isNotNull);
        expect(
          bottomSheet.backgroundColor!.a,
          1.0,
          reason: 'opaque theme colour',
        );
        expect(bottomSheet.showDragHandle, isNot(false));
        expect(
          find.ancestor(of: sheet, matching: find.byType(BottomSheet)),
          findsOneWidget,
        );
      }
    });
  }
}

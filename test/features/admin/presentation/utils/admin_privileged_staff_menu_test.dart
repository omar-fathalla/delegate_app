import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:delegate_app/features/admin/presentation/utils/admin_privileged_staff_menu.dart';
import 'package:delegate_app/features/admin/presentation/widgets/admin_header.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

void main() {
  group('privilegedStaffMenuIncludesManageDelegates', () {
    test('super admin and technical support see manage delegates', () {
      expect(
        privilegedStaffMenuIncludesManageDelegates(UserRole.superAdmin),
        isTrue,
      );
      expect(
        privilegedStaffMenuIncludesManageDelegates(UserRole.technicalSupport),
        isTrue,
      );
    });

    test('company admin does not see privileged manage delegates entry', () {
      expect(
        privilegedStaffMenuIncludesManageDelegates(UserRole.admin),
        isFalse,
      );
      expect(
        privilegedStaffMenuIncludesManageDelegates(UserRole.delegate),
        isFalse,
      );
    });
  });

  for (final (locale, text) in const [
    (Locale('ar'), 'المناديب — تعديل وإيقاف'),
    (Locale('en'), 'Delegates — edit and suspend'),
  ]) {
    testWidgets('header popup shows "$text" when included in menu', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              appBar: AdminHeader(
                menuItems: [
                  PopupMenuItem<String>(
                    value: manageDelegatesMenuValue,
                    child: Text(
                      AppLocalizations.of(context)!.adminMenuManageDelegates,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.menu_rounded));
      await tester.pumpAndSettle();
      // TAS-953: the Arabic text stays exactly the same (Maestro taps it).
      expect(find.text(text), findsOneWidget);
    });
  }
}

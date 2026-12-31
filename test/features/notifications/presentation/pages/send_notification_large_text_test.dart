import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/notifications/presentation/pages/send_notification_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Manager extends Mock implements Delegate {}

/// TAS-1176: the live preview header ran out of its box with large text, and
/// the quick templates were cut in the browser because of their emoji.
void main() {
  for (final (width, scale) in [
    (1200.0, 1.0),
    (1200.0, 1.5),
    (1200.0, 2.0),
    (920.0, 2.0),
    (360.0, 2.0),
  ]) {
    testWidgets('compose at $width x$scale fits', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final manager = _Manager();
      when(() => manager.role).thenReturn(UserRole.branchesMarketingManager);
      when(() => manager.organizationUID).thenReturn('org');
      when(() => manager.organizationName).thenReturn('Org');
      when(() => manager.companyUID).thenReturn('');
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: Scaffold(
              body: SendNotificationScreen(
                senderDelegate: manager,
                showAppBar: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(ActionChip, 'صيانة مجدولة'), findsOneWidget);
      expect(
        find.widgetWithText(ActionChip, 'تعميم إداري عام'),
        findsOneWidget,
      );
    });
  }
}

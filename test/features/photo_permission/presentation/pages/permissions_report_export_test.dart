// TAS-1166: the photo permissions report exports through FileDownloadHelper,
// which works in a browser too (it used a temporary folder, phone only).
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/desktop_table.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/utils/file_download_helper.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/super_admin_permissions_report_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Bloc extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _Delegate extends Mock implements Delegate {}

void main() {
  tearDown(() => FileDownloadHelper.debugDownloadStringOverride = null);

  Future<void> pump(
    WidgetTester tester,
    Locale locale, {
    bool desktop = false,
    double textScale = 1,
    PhotoPermissionState? state,
  }) async {
    final now = DateTime(2026, 12, 30);
    final bloc = _Bloc();
    whenListen(
      bloc,
      const Stream<PhotoPermissionState>.empty(),
      initialState:
          state ??
          PhotoPermissionsLoaded(
            permissions: [
              PhotoPermission(
                uid: 'p1',
                organizationUID: 'org',
                companyUID: 'co',
                companyName: 'Alpha, Foods',
                companyCode: 7,
                branchIds: const ['b'],
                branchNames: const ['b'],
                startDate: now,
                endDate: now,
                status: 'approved',
                requestedBy: 'd',
                createdAt: now,
                updatedAt: now,
                isSupervisorEnabled: true,
                department: 'x',
              ),
            ],
          ),
    );
    final manager = _Delegate();
    when(() => manager.role).thenReturn(UserRole.branchesMarketingManager);
    when(() => manager.organizationUID).thenReturn('org');
    when(() => manager.companyUID).thenReturn('');

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider<PhotoPermissionBloc>.value(
          value: bloc,
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: Material(
              child: SuperAdminPermissionsReportScreen(
                delegate: manager,
                desktop: desktop,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<String> export(
    WidgetTester tester,
    Locale locale,
    String button,
  ) async {
    (String, String)? saved;
    FileDownloadHelper.debugDownloadStringOverride =
        ({required content, required fileName, shareText}) async =>
            saved = (fileName, content);

    await pump(tester, locale);
    await tester.tap(find.byTooltip(button));
    await tester.pump();

    expect(saved?.$1, 'photo_permissions_billing.csv');
    return saved!.$2;
  }

  testWidgets('export saves one row per company', (tester) async {
    final csv = await export(tester, const Locale('ar'), 'تصدير Excel');
    expect(csv, contains('اسم الشركة,كود الشركة,قيمة الاشتراك الشهري'));
    expect(csv.split('\n').last, 'Alpha  Foods,7,500');
  });

  // TAS-1173: the content was Arabic in English mode.
  testWidgets('no Arabic is left in English', (tester) async {
    final csv = await export(tester, const Locale('en'), 'Export to Excel');
    final arabic = RegExp(r'[\u0600-\u06FF]');
    expect(csv, isNot(contains(arabic)));
    expect(find.text('Total deduction'), findsOneWidget);
    expect(find.textContaining(arabic), findsNothing);
  });

  // TAS-1174: the design-system layout.
  for (final (size, scale, table) in [
    (const Size(1440, 900), 1.0, true),
    (const Size(1100, 800), 1.0, true),
    (const Size(1440, 900), 2.0, false),
    (const Size(840, 700), 1.0, false),
  ]) {
    testWidgets('desktop $size x$scale: table $table', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, const Locale('ar'), desktop: true, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(
        find.byType(DesktopTableRow),
        table ? findsOneWidget : findsNothing,
      );
      expect(find.widgetWithText(FilledButton, 'تصدير Excel'), findsOneWidget);
      expect(find.byType(DataTable), findsNothing);
    });
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('phone 360 x$scale: a card per company', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, const Locale('ar'), textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.text('تقرير أذونات التصوير المالي'), findsOneWidget);
      // The total is never cut: «500…» reads as another amount.
      for (final value in tester.widgetList<Text>(
        find.byKey(const Key('summary_card_trailing_value')),
      )) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byWidget(value),
            matching: find.byType(RichText),
          ),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
      }
      await tester.scrollUntilVisible(find.text('Alpha, Foods'), 100);
      expect(find.byType(DesktopTableRow), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('nothing to bill: no export button', (tester) async {
    await pump(
      tester,
      const Locale('ar'),
      desktop: true,
      state: const PhotoPermissionsLoaded(permissions: []),
    );
    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.byKey(const Key('permissions_report_export')), findsNothing);
  });

  testWidgets('a failed load offers a retry', (tester) async {
    await pump(
      tester,
      const Locale('ar'),
      state: const PhotoPermissionError(message: 'x'),
    );
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });
}

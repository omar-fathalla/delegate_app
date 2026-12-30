// TAS-1166: the photo permissions report exports through FileDownloadHelper,
// which works in a browser too (it used a temporary folder, phone only).
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/utils/file_download_helper.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/super_admin_permissions_report_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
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

  Future<String> export(
    WidgetTester tester,
    Locale locale,
    String button,
  ) async {
    final now = DateTime(2026, 12, 30);
    final bloc = _Bloc();
    whenListen(
      bloc,
      const Stream<PhotoPermissionState>.empty(),
      initialState: PhotoPermissionsLoaded(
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

    (String, String)? saved;
    FileDownloadHelper.debugDownloadStringOverride =
        ({required content, required fileName, shareText}) async =>
            saved = (fileName, content);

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
          child: SuperAdminPermissionsReportScreen(delegate: manager),
        ),
      ),
    );
    await tester.pump();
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
}

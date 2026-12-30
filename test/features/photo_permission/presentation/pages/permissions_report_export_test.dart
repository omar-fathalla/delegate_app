// TAS-1166: the photo permissions report exports through FileDownloadHelper,
// which works in a browser too (it used a temporary folder, phone only).
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/utils/file_download_helper.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/super_admin_permissions_report_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Bloc extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _Delegate extends Mock implements Delegate {}

void main() {
  tearDown(() => FileDownloadHelper.debugDownloadStringOverride = null);

  testWidgets('export saves one row per company', (tester) async {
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
        home: BlocProvider<PhotoPermissionBloc>.value(
          value: bloc,
          child: SuperAdminPermissionsReportScreen(delegate: manager),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('تصدير Excel'));
    await tester.pump();

    expect(saved?.$1, 'photo_permissions_billing.csv');
    expect(saved?.$2.split('\n').last, 'Alpha  Foods,7,500');
  });
}

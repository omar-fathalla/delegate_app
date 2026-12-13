// TAS-940: a viewer with no company or chain (super admin from «HR System»)
// sees «Pick a company or a chain…» at once, and the tab never runs the
// unscoped delegates scan (every chain and company, one by one) first.
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/domain/repositories/admin_repository.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_company_delegates.dart';
import 'package:delegate_app/features/attendance/data/attendance_viewer_scope.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_attendance_tab.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

class _CountingGetCompanyDelegates extends Fake implements GetCompanyDelegates {
  final calls = <GetCompanyDelegatesParams>[];

  @override
  Future<Either<Failure, CompanyDelegatesResult>> call(
    GetCompanyDelegatesParams params,
  ) async {
    calls.add(params);
    return const Left(ServerFailure('not used'));
  }
}

Delegate _superAdmin() => Delegate(
  uid: 'sa1',
  firstName: 'Super',
  middleName: '',
  lastName: 'Admin',
  fullName: 'Super Admin',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: '',
  organizationName: '',
  companyUID: '',
  companyName: '',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2024),
  createdBy: 'system',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.superAdmin,
);

void main() {
  late _CountingGetCompanyDelegates getDelegates;

  setUp(() {
    getDelegates = _CountingGetCompanyDelegates();
    di.sl.allowReassignment = true;
    di.sl.registerFactory<GetCompanyDelegates>(() => getDelegates);
  });

  tearDown(() {
    HRAttendanceTab.debugViewerScopeOverride = null;
    if (di.sl.isRegistered<GetCompanyDelegates>()) {
      di.sl.unregister<GetCompanyDelegates>();
    }
  });

  Future<AppLocalizations> pumpTab(
    WidgetTester tester,
    AttendanceViewerScope scope, {
    Locale locale = const Locale('en'),
  }) async {
    HRAttendanceTab.debugViewerScopeOverride = () async => scope;
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: Scaffold(body: HRAttendanceTab(hrDelegate: _superAdmin())),
      ),
    );
    await tester.pump();
    await tester.pump();
    return AppLocalizations.of(tester.element(find.byType(HRAttendanceTab)))!;
  }

  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets(
      'super admin with no company or chain: message at once, no delegates '
      'scan (${locale.languageCode})',
      (tester) async {
        final l10n = await pumpTab(
          tester,
          AttendanceViewerScope.global,
          locale: locale,
        );

        expect(find.text(l10n.hrAttPickCompanyOrChain), findsOneWidget);
        expect(getDelegates.calls, isEmpty);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  // No Firebase app in these tests, so the branches read right after the
  // gate fails: «Couldn't load the data» shows the load went past the gate.
  for (final (name, scope) in const [
    ('a company scope', AttendanceViewerScope.company('comp1')),
    ('a chain scope', AttendanceViewerScope.organization('org1')),
    // A session not restored yet also resolves to denied: never stop early
    // on it (TAS-940 review), the day load decides as before.
    ('a denied scope', AttendanceViewerScope.denied),
  ]) {
    testWidgets('$name is not stopped by the gate: the load goes on', (
      tester,
    ) async {
      final l10n = await pumpTab(tester, scope);

      expect(find.text(l10n.hrAttPickCompanyOrChain), findsNothing);
      expect(find.text(l10n.hrAttViewerDenied), findsNothing);
      expect(
        find.textContaining(l10n.hrAttLoadError('').trim()),
        findsOneWidget,
      );
    });
  }
}

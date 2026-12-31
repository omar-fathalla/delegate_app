// TAS-1177, TAS-1178, TAS-1179, TAS-1183: what a branch marketing account and the
// branches marketing manager see of other companies, chains and secrets.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_create_penalty_page.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_penalties_list_page.dart';
import 'package:delegate_app/features/penalties/presentation/pages/company_penalties_settings_page.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_visibility.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PenaltyBloc extends MockBloc<PenaltyEvent, PenaltyState>
    implements PenaltyBloc {}

Delegate _user(UserRole role, {String company = ''}) => Delegate(
  uid: 'seed-fake-d',
  firstName: 'رانيا',
  middleName: '',
  lastName: 'تسويق',
  fullName: 'رانيا تسويق',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.female,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1995),
  organizationUID: 'org-a',
  organizationName: 'سلسلة أ',
  companyUID: company,
  companyName: '',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2024),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

void main() {
  late FakeFirebaseFirestore db;
  late _PenaltyBloc bloc;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = FakeFirebaseFirestore();
    for (final (org, branch) in [('org-a', 'فرع أ'), ('org-b', 'فرع ب')]) {
      await db.collection('branches').add({
        'branchName': branch,
        'organizationUID': org,
      });
    }
    for (final (id, name) in [('co-1', 'ألفا'), ('co-2', 'بيتا')]) {
      await db.doc('organizations/org-a/companies/$id').set({'name': name});
    }
    await db.doc('companies/root-co').set({'name': 'شركة من برّه'});
    bloc = _PenaltyBloc();
    whenListen(
      bloc,
      const Stream<PenaltyState>.empty(),
      initialState: const PenaltyLoadedState(
        penalties: [],
        totalFineAmount: 0,
        deductedAmount: 0,
      ),
    );
  });

  Future<void> open(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        home: Scaffold(
          body: BlocProvider<PenaltyBloc>.value(value: bloc, child: page),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the branch filter lists this chain only', (tester) async {
    await open(
      tester,
      CompanyPenaltiesSettingsPage(
        delegate: _user(UserRole.branchesMarketingManager),
        desktop: true,
        firestore: db,
      ),
    );
    await tester.tap(find.text('جميع الفروع (عرض شامل)').first);
    await tester.pumpAndSettle();
    expect(find.text('فرع أ'), findsOneWidget);
    expect(find.text('فرع ب'), findsNothing);
  });

  // TAS-1183: the staff page has its own loader.
  for (final (role, seesOther) in [
    (UserRole.hr, false),
    (UserRole.admin, false),
    (UserRole.organizationAdmin, false),
    (UserRole.superAdmin, true),
    (UserRole.technicalSupport, true),
  ]) {
    testWidgets('staff page as ${role.name}: other chains shown = $seesOther', (
      tester,
    ) async {
      await open(
        tester,
        AdminPenaltiesListPage(
          adminDelegate: _user(role, company: 'co-1'),
          firestore: db,
        ),
      );
      await tester.tap(find.text('جميع الفروع (الكل)').first);
      await tester.pumpAndSettle();
      expect(find.text('فرع أ'), findsOneWidget);
      expect(find.text('فرع ب'), seesOther ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('a company account records on its own company only', (
    tester,
  ) async {
    await open(
      tester,
      AdminCreatePenaltyPage(
        adminDelegate: _user(UserRole.marketing, company: 'co-2'),
        firestore: db,
      ),
    );
    expect(find.text('بيتا'), findsOneWidget);
    await tester.tap(find.text('بيتا'));
    await tester.pumpAndSettle();
    expect(find.text('ألفا'), findsNothing);
    expect(find.text('شركة من برّه'), findsNothing);
  });

  testWidgets('with several companies none is picked for the person', (
    tester,
  ) async {
    await open(
      tester,
      AdminCreatePenaltyPage(
        adminDelegate: _user(UserRole.marketing),
        firestore: db,
      ),
    );
    expect(find.text('ألفا'), findsNothing);
    expect(find.text('بيتا'), findsNothing);
  });

  test('a confidential penalty is hidden from both marketing roles', () {
    PenaltyEntity penalty({required bool secret}) => PenaltyEntity(
      penaltyId: 'p',
      companyId: 'co-1',
      companyName: 'ألفا',
      title: 't',
      incidentDescription: '',
      category: ViolationCategory.protocolBreach,
      fineAmount: 100,
      status: PenaltyStatus.pendingBranchesMarketing,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      createdById: 'x',
      createdByName: 'x',
      isConfidential: secret,
    );
    for (final (role, sees) in [
      (UserRole.branchesMarketingManager, false),
      (UserRole.marketing, false),
      (UserRole.superAdmin, true),
      (UserRole.organizationAdmin, true),
    ]) {
      expect(canViewPenalty(penalty(secret: true), _user(role)), sees);
      expect(canViewPenalty(penalty(secret: false), _user(role)), isTrue);
    }
    final own = _user(UserRole.admin, company: 'co-1');
    expect(canViewPenalty(penalty(secret: true), own), isTrue);
    final other = _user(UserRole.admin, company: 'co-2');
    expect(canViewPenalty(penalty(secret: true), other), isFalse);
  });
}

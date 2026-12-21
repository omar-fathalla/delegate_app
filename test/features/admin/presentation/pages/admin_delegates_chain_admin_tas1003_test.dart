// TAS-1003: the chain admin's «المناديب» entry and list scope.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_event.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_state.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_delegates_screen.dart';
import 'package:delegate_app/features/admin/presentation/utils/admin_privileged_staff_menu.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:firebase_core/firebase_core.dart';
// Transitive test helper of firebase_core (fake Firebase app, no network).
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _FakeBloc extends MockBloc<AdminDelegatesEvent, AdminDelegatesState>
    implements AdminDelegatesBloc {}

Delegate _person({
  required String uid,
  required UserRole role,
  String org = 'seed-fake-hr-org',
  String co = '',
  DelegatePosition position = DelegatePosition.promoter,
}) => Delegate(
  uid: uid,
  firstName: 'Fake',
  middleName: '',
  lastName: uid,
  fullName: 'Fake $uid',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000001003',
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1990),
  organizationUID: org,
  organizationName: 'Fake Test Organization',
  companyUID: co,
  companyName: co.isEmpty ? '' : 'Fake Company Alpha',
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
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

void main() {
  group('chainAdminMenuIncludesDelegates', () {
    test('a chain admin with a chain gets the entry', () {
      expect(
        chainAdminMenuIncludesDelegates(
          _person(uid: 'oa', role: UserRole.organizationAdmin),
        ),
        isTrue,
      );
    });

    test('a chain admin with no chain gets no entry', () {
      expect(
        chainAdminMenuIncludesDelegates(
          _person(uid: 'oa', role: UserRole.organizationAdmin, org: ''),
        ),
        isFalse,
      );
    });

    test('no other role gets this entry', () {
      for (final role in UserRole.values) {
        if (role == UserRole.organizationAdmin) continue;
        expect(
          chainAdminMenuIncludesDelegates(_person(uid: 'x', role: role)),
          isFalse,
          reason: '$role',
        );
      }
    });

    test('the super admin / support entry is unchanged', () {
      expect(
        privilegedStaffMenuIncludesManageDelegates(UserRole.organizationAdmin),
        isFalse,
      );
    });
  });

  group('loadCompanyDelegatesFor (TAS-1003 isolation)', () {
    test('a chain admin with a company stays in their chain', () {
      final e = loadCompanyDelegatesFor(
        _person(
          uid: 'oa',
          role: UserRole.organizationAdmin,
          co: 'seed-fake-co-alpha',
        ),
      );
      // Before TAS-1003 organizationUID was '' here: that company in every
      // chain.
      expect(e.organizationUID, 'seed-fake-hr-org');
      expect(e.companyUID, 'seed-fake-co-alpha');
    });

    test('a chain admin without a company lists their whole chain', () {
      final e = loadCompanyDelegatesFor(
        _person(uid: 'oa', role: UserRole.organizationAdmin),
      );
      expect(e.organizationUID, 'seed-fake-hr-org');
      expect(e.companyUID, '');
    });

    test('a company supervisor is unchanged', () {
      final e = loadCompanyDelegatesFor(
        _person(uid: 'sup', role: UserRole.admin, co: 'seed-fake-co-alpha'),
      );
      expect(e.organizationUID, '');
      expect(e.companyUID, 'seed-fake-co-alpha');
    });
  });

  group('AdminDelegatesScreen for a chain admin', () {
    late _FakeBloc bloc;

    setUpAll(() async {
      setupFirebaseCoreMocks();
      await Firebase.initializeApp();
      registerFallbackValue(
        const LoadCompanyDelegates(organizationUID: '', companyUID: ''),
      );
    });

    void useDelegates(List<Delegate> delegates) {
      bloc = _FakeBloc();
      whenListen(
        bloc,
        const Stream<AdminDelegatesState>.empty(),
        initialState: AdminDelegatesLoaded(delegates: delegates),
      );
      if (sl.isRegistered<AdminDelegatesBloc>()) {
        sl.unregister<AdminDelegatesBloc>();
      }
      sl.registerFactory<AdminDelegatesBloc>(() => bloc);
    }

    Future<void> pump(WidgetTester t, Delegate admin) async {
      t.view.physicalSize = const Size(400, 1200);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AdminDelegatesScreen(adminDelegate: admin),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
    }

    final delegates = [
      _person(uid: 'seed-fake-tas1003-d1', role: UserRole.delegate),
      _person(uid: 'seed-fake-tas1003-d2', role: UserRole.delegate),
    ];

    testWidgets('no «إضافة مندوب» and no chain filter', (t) async {
      useDelegates(delegates);
      await pump(t, _person(uid: 'oa', role: UserRole.organizationAdmin));
      expect(find.byType(SummaryCard), findsNWidgets(2));
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(DropdownMenu<String>), findsNothing);
    });

    testWidgets('a company supervisor still has both', (t) async {
      useDelegates(delegates);
      await pump(
        t,
        _person(
          uid: 'sup',
          role: UserRole.admin,
          co: 'seed-fake-co-alpha',
          position: DelegatePosition.supervisor,
        ),
      );
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.byType(DropdownMenu<String>), findsOneWidget);
    });

    testWidgets('a chain admin with no chain loads nothing', (t) async {
      useDelegates(delegates);
      await pump(
        t,
        _person(uid: 'oa', role: UserRole.organizationAdmin, org: ''),
      );
      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.byType(SummaryCard), findsNothing);
      verifyNever(() => bloc.add(any()));
    });
  });
}

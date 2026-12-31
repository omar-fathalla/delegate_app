// TAS-601 review (TAS-642 guard): the delegates screen sends its first load
// with the supervisor's own chain (preferOrganizationUID), so a later merge
// that brings back an inline LoadCompanyDelegates(...) without it fails here.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_event.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_state.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_delegates_screen.dart';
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

Delegate _supervisor({UserRole role = UserRole.admin}) => Delegate(
  uid: 'seed-fake-supervisor-alpha',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Supervisor',
  fullName: 'Fake Company Supervisor alpha',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000005',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-hr-org',
  organizationName: 'Fake Test Organization',
  companyUID: 'seed-fake-co-alpha',
  companyName: 'Fake Company Alpha',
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
  late _FakeBloc bloc;

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    registerFallbackValue(
      const LoadCompanyDelegates(organizationUID: '', companyUID: ''),
    );
  });

  setUp(() {
    bloc = _FakeBloc();
    whenListen(
      bloc,
      const Stream<AdminDelegatesState>.empty(),
      initialState: AdminDelegatesLoading(),
    );
    if (sl.isRegistered<AdminDelegatesBloc>())
      sl.unregister<AdminDelegatesBloc>();
    sl.registerFactory<AdminDelegatesBloc>(() => bloc);
  });

  testWidgets('first load keeps the supervisor chain (preferOrganizationUID)', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AdminDelegatesScreen(adminDelegate: _supervisor()),
      ),
    );
    await t.pump();
    final events = verify(() => bloc.add(captureAny())).captured;
    final load = events.whereType<LoadCompanyDelegates>().first;
    expect(load.preferOrganizationUID, 'seed-fake-hr-org');
    expect(load.companyUID, 'seed-fake-co-alpha');
    expect(load.organizationUID, '');
    expect(load, loadCompanyDelegatesFor(_supervisor()));
  });

  // TAS-1189: the HR tab loads with the same event.
  test('HR staff load the company in every chain', () {
    final load = loadCompanyDelegatesFor(_supervisor(role: UserRole.hr));
    expect(load.organizationUID, '');
    expect(load.companyUID, 'seed-fake-co-alpha');
    expect(load.preferOrganizationUID, 'seed-fake-hr-org');
  });
}

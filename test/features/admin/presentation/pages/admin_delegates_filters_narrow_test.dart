// TAS-816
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

Delegate _person({
  required String uid,
  required String fullName,
  required UserRole role,
  required DelegatePosition position,
}) => Delegate(
  uid: uid,
  firstName: fullName.split(' ').first,
  middleName: '',
  lastName: fullName.split(' ').last,
  fullName: fullName,
  nationalityID: '784199012345678',
  motherName: '',
  city: '',
  phoneNumber: '0501234567',
  gender: DelegateGender.male,
  position: position,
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

final _supervisor = _person(
  uid: 'seed-fake-supervisor-alpha',
  fullName: 'Khalid Rahman',
  role: UserRole.admin,
  position: DelegatePosition.supervisor,
);

/// TAS-816: on the M31 (360dp, system text 110%) the selected «جميع السلاسل
/// (22)» was 1.8px wider than its dropdown and overflowed. The selected
/// chain and status values now shrink with an ellipsis.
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
      initialState: AdminDelegatesLoaded(
        delegates: [
          for (var i = 0; i < 22; i++)
            _person(
              uid: 'seed-fake-tas816-del-$i',
              fullName: 'Fake Delegate $i',
              role: UserRole.delegate,
              position: DelegatePosition.promoter,
            ),
        ],
      ),
    );
    if (sl.isRegistered<AdminDelegatesBloc>()) {
      sl.unregister<AdminDelegatesBloc>();
    }
    sl.registerFactory<AdminDelegatesBloc>(() => bloc);
  });

  for (final scale in [1.1, 1.3, 2.0]) {
    testWidgets('360dp, text x$scale: the filters do not overflow', (t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: AdminDelegatesScreen(adminDelegate: _supervisor),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('جميع السلاسل (22)'), findsWidgets);
      // TAS-640: status chips under the chain menu, with counts.
      expect(find.text('نشط (22)'), findsOneWidget);
      final errors = <Object>[];
      Object? e;
      while ((e = t.takeException()) != null) {
        errors.add(e!);
      }
      expect(errors, isEmpty);
    });
  }
}

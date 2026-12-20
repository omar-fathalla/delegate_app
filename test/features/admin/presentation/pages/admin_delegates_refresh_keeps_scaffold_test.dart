// TAS-894: the super admin opens «المناديب» as its own route (not inside the
// AdminMainScreen shell), so the screen's Scaffold is the only one there.
// A refresh after an edit / suspend cleared the cache and the bloc went to
// Loading, which drew a bare skeleton with no Scaffold: search, filters and
// the FAB went away, and a snackbar shown meanwhile waited until the load
// ended (25-60 s with 339 delegates).
//
// Real AdminDelegatesBloc with a fake use case whose reload never ends.
import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:delegate_app/features/admin/domain/repositories/admin_repository.dart';
import 'package:delegate_app/features/admin/domain/usecases/get_company_delegates.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_bloc.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_delegates_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:firebase_core/firebase_core.dart';
// Transitive test helper of firebase_core (fake Firebase app, no network).
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockGetCompanyDelegates extends Mock implements GetCompanyDelegates {}

class _FakeParams extends Fake implements GetCompanyDelegatesParams {}

Delegate _person(String uid, String name, UserRole role) => Delegate(
  uid: uid,
  firstName: name.split(' ').first,
  middleName: '',
  lastName: name.split(' ').last,
  fullName: name,
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000894',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: null,
  organizationUID: 'seed-fake-tas894-org',
  organizationName: 'Fake Chain TAS-894',
  companyUID: '',
  companyName: '',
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

final _superAdmin = _person(
  'seed-fake-tas894-sa',
  'Fake SuperAdmin',
  UserRole.superAdmin,
);
final _delegates = [
  _person('seed-fake-tas894-d1', 'Fake Delegate One', UserRole.delegate),
];

void main() {
  late _MockGetCompanyDelegates useCase;

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    registerFallbackValue(_FakeParams());
  });

  setUp(() {
    AdminDelegatesBloc.clearCache();
    useCase = _MockGetCompanyDelegates();
    if (sl.isRegistered<AdminDelegatesBloc>()) {
      sl.unregister<AdminDelegatesBloc>();
    }
    sl.registerFactory<AdminDelegatesBloc>(
      () => AdminDelegatesBloc(getCompanyDelegates: useCase),
    );
  });

  tearDown(AdminDelegatesBloc.clearCache);

  /// The screen pushed as its own route, like `manage_delegates` in
  /// AdminMainScreen (no ShellFabHost above it).
  Future<void> pumpAsOwnRoute(WidgetTester t) async {
    t.view.physicalSize = const Size(400, 1000);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        AdminDelegatesScreen(adminDelegate: _superAdmin),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byType(ShellFabHost), findsNothing);
  }

  void expectScreenChrome() {
    expect(find.byType(SearchBar), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byKey(const Key('admin_delegates_requests_link')), findsOne);
  }

  testWidgets(
    'a refresh keeps the list, search, filters and FAB, and a snackbar shows '
    'at once while the reload runs',
    (t) async {
      final reload = Completer<Either<Failure, CompanyDelegatesResult>>();
      var calls = 0;
      when(() => useCase(any())).thenAnswer((_) {
        calls++;
        return calls == 1
            ? Future.value(Right(CompanyDelegatesResult(delegates: _delegates)))
            : reload.future;
      });
      await pumpAsOwnRoute(t);
      expect(find.text('Fake Delegate One'), findsOneWidget);

      // What the card does after an edit / suspend / penalty.
      final screen = t.element(find.byType(AdminDelegatesView));
      AdminDelegatesBloc.clearCache();
      screen.read<AdminDelegatesBloc>().add(
        loadCompanyDelegatesFor(_superAdmin),
      );
      showTashilSnackBar(screen, 'TAS-894 done');
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));

      expect(calls, 2);
      expect(reload.isCompleted, isFalse);
      expect(find.text('TAS-894 done'), findsOneWidget);
      expectScreenChrome();
      expect(find.text('Fake Delegate One'), findsOneWidget);
      expect(find.byKey(const Key('admin_delegates_skeleton')), findsNothing);
      expect(
        find.byKey(const Key('admin_delegates_refreshing')),
        findsOneWidget,
      );

      reload.complete(Right(CompanyDelegatesResult(delegates: _delegates)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('admin_delegates_refreshing')), findsNothing);
    },
  );

  testWidgets(
    'the first load draws the skeleton inside the screen Scaffold (search, '
    'filters and FAB stay), so a snackbar has a Scaffold',
    (t) async {
      final first = Completer<Either<Failure, CompanyDelegatesResult>>();
      when(() => useCase(any())).thenAnswer((_) => first.future);
      t.view.physicalSize = const Size(400, 1000);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AdminDelegatesScreen(adminDelegate: _superAdmin),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));

      expect(find.byKey(const Key('admin_delegates_skeleton')), findsOneWidget);
      expectScreenChrome();
      showTashilSnackBar(
        t.element(find.byType(AdminDelegatesView)),
        'TAS-894 while loading',
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('TAS-894 while loading'), findsOneWidget);

      first.complete(Right(CompanyDelegatesResult(delegates: _delegates)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('admin_delegates_skeleton')), findsNothing);
      expect(find.text('Fake Delegate One'), findsOneWidget);
    },
  );
}

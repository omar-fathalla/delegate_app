import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/presentation/bloc/branch_bloc.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/photo_permission_failures.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/supervisor_permissions_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/server_unreachable_failures.dart';

/// TAS-978: on the supervisor «photo permissions» screen a request that
/// fails offline is a snackbar over the list, in the app language: the
/// list stays (no spinner, no error view). A refused duplicate still shows
/// its snackbar and reloads the list (TAS-856 / TAS-932).
class _MockBloc extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakeEvent extends Fake implements PhotoPermissionEvent {}

class _MockBranchBloc extends MockBloc<BranchEvent, BranchState>
    implements BranchBloc {}

class _FakeBranchEvent extends Fake implements BranchEvent {}

const _arabicNetwork =
    'لا يوجد اتصال بالإنترنت أو الخادم غير متاح مؤقتاً. يرجى التحقق من الشبكة.';

Delegate _supervisor() => Delegate(
  uid: 'seed-fake-tas905-sup',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Supervisor',
  fullName: 'Fake Supervisor',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01500000000',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: 'Org',
  companyUID: 'co-a',
  companyName: 'Co Alpha',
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
  version: 1,
  documents: const [],
  role: UserRole.admin,
);

PhotoPermission _p(String id, String company, {String status = 'pending'}) {
  final now = DateTime.now();
  return PhotoPermission(
    uid: id,
    organizationUID: 'org',
    companyUID: 'co-$id',
    companyName: company,
    companyCode: 7,
    branchIds: const ['br1'],
    branchNames: const ['Fake Branch'],
    startDate: now.subtract(const Duration(days: 1)),
    endDate: now.add(const Duration(days: 1)),
    status: status,
    requestedBy: 'seed-fake-d',
    createdAt: now,
    updatedAt: now,
    isSupervisorEnabled: true,
  );
}

void main() {
  late _MockBloc bloc;
  late StreamController<PhotoPermissionState> states;

  setUpAll(() {
    registerFallbackValue(_FakeEvent());
    registerFallbackValue(_FakeBranchEvent());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    bloc = _MockBloc();
    states = StreamController<PhotoPermissionState>.broadcast();
    whenListen(
      bloc,
      states.stream,
      initialState: PhotoPermissionsLoaded(
        permissions: [
          _p('a', 'Co Alpha', status: 'approved'),
          _p('b', 'Co Beta'),
        ],
      ),
    );
  });

  tearDown(() => states.close());

  Future<void> pump(WidgetTester t, Locale locale) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final branches = _MockBranchBloc();
    when(() => branches.state).thenReturn(BranchInitial());
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: MultiBlocProvider(
          providers: [
            BlocProvider<PhotoPermissionBloc>.value(value: bloc),
            BlocProvider<BranchBloc>.value(value: branches),
          ],
          child: SupervisorPermissionsScreen(supervisorDelegate: _supervisor()),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Co Alpha'), findsWidgets);
  }

  Future<void> emit(WidgetTester t, PhotoPermissionState s) async {
    states.add(s);
    await t.pump();
    await t.pump();
  }

  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets(
      '${locale.languageCode}: offline request keeps the list, snackbar only',
      (t) async {
        await pump(t, locale);
        final l10n = lookupAppLocalizations(locale);

        await emit(t, PhotoPermissionRequestInProgress());
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.textContaining('Co Alpha'), findsWidgets);

        await emit(
          t,
          const PhotoPermissionActionFailure(
            message: _arabicNetwork,
            action: PhotoPermissionActionResult.requested,
            unreachable: ServerUnreachableReason.network,
          ),
        );

        expect(find.textContaining('Co Alpha'), findsWidgets);
        expect(find.textContaining('Co Beta'), findsWidgets);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text(l10n.retry), findsNothing);
        expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
        final expected = locale.languageCode == 'en'
            ? 'No internet connection, or the server is temporarily '
                  'unavailable. Check your network.'
            : _arabicNetwork;
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.text(expected),
          ),
          findsOneWidget,
        );
        // Shown once: the snackbar, not an error view repeating it.
        expect(find.text(expected), findsOneWidget);
        if (locale.languageCode == 'en') {
          expect(find.text(_arabicNetwork), findsNothing);
        }
      },
    );
  }

  testWidgets('already exists: snackbar and a reload (TAS-856)', (t) async {
    await pump(t, const Locale('en'));
    clearInteractions(bloc);
    await emit(t, PhotoPermissionRequestInProgress());
    await emit(
      t,
      const PhotoPermissionError(
        message: kPhotoPermissionExistsCode,
        alreadyExists: true,
      ),
    );
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text(l10n.sppAlreadyActive),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Co Alpha'), findsWidgets);
    expect(find.text(l10n.retry), findsNothing);
    verify(
      () => bloc.add(any(that: isA<LoadPermissionsRequested>())),
    ).called(1);
  });
  // TAS-1093: a PhotoPermissionError carries the data layer's «server not
  // reached» text (the bloc emits `failure.message`), in the app language.
  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets(
      '${locale.languageCode}: offline PhotoPermissionError text (TAS-1093)',
      (t) async {
        if (locale.languageCode == 'en') useAppLanguage('en');
        await pump(t, locale);
        await emit(
          t,
          PhotoPermissionError(
            message: firestoreUnreachableFailure('deadline-exceeded').message,
          ),
        );
        const arabic =
            'استغرق الاتصال بالخادم وقتاً أطول من المعتاد. يرجى التحقق من '
            'جودة الشبكة وإعادة المحاولة.';
        if (locale.languageCode == 'en') {
          expect(
            find.text(
              'The server took longer than usual to respond. Check your '
              'network and try again.',
            ),
            findsWidgets,
          );
          expect(find.text(arabic), findsNothing);
        } else {
          expect(find.text(arabic), findsWidgets);
        }
      },
    );
  }
}

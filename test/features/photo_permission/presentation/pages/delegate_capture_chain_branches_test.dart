import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/delegate_camera_capture_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-758: the capture screen reads the chain's branches the same way the
/// request sheets do (nested + root, by chain id), so a permission that
/// still lists another chain's branches shows only this chain's, and a
/// permission without branch ids falls back to the nested zones too. The
/// department shows in the app language. Fake data only.
class _MockPhotoBloc
    extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakePhotoEvent extends Fake implements PhotoPermissionEvent {}

Delegate _user({
  UserRole role = UserRole.delegate,
  DelegatePosition position = DelegatePosition.promoter,
}) => Delegate(
  uid: 'seed-fake-u',
  firstName: 'مستخدم',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مستخدم تجريبي',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1995),
  organizationUID: 'seed-fake-org',
  organizationName: 'منظمة تجريبية',
  // Empty: the header's company-code lookup skips Firestore in tests.
  companyUID: 'seed-fake-co',
  companyName: 'شركة تجريبية',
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

PhotoPermission _perm(Map<String, String> branches, {String? department}) =>
    PhotoPermission(
      uid: 'seed-fake-pp',
      organizationUID: 'seed-fake-org',
      companyUID: 'seed-fake-co',
      companyName: 'شركة تجريبية',
      branchIds: branches.keys.toList(),
      branchNames: branches.values.toList(),
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 30),
      status: 'approved',
      requestedBy: 'seed',
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
      isSupervisorEnabled: false,
      department: department,
    );

Branch _b(String id, String name) => Branch(
  id: id,
  branchName: name,
  latitude: 0,
  longitude: 0,
  geofenceRadius: 300,
  organizationUID: 'seed-fake-org',
);

void main() {
  setUpAll(() => registerFallbackValue(_FakePhotoEvent()));

  Future<void> pump(
    WidgetTester t,
    PhotoPermission perm, {
    ChainBranches chain = const ChainBranches([]),
  }) async {
    final bloc = _MockPhotoBloc();
    whenListen(
      bloc,
      const Stream<PhotoPermissionState>.empty(),
      initialState: OngoingPermissionsLoaded(permissions: [perm]),
    );
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: BlocProvider<PhotoPermissionBloc>.value(
          value: bloc,
          child: DelegateCameraCaptureScreen(
            delegate: _user(),
            loadBranches: (org) async {
              expect(org, 'seed-fake-org');
              return chain;
            },
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();
  }

  testWidgets('other chains\' branches on an old permission are hidden', (
    t,
  ) async {
    await pump(
      t,
      _perm({
        'z1': 'T3 Arrivals Hall',
        'leak1': 'Fake Branch Alpha',
        'leak2': 'فرع تجريبي DEV',
      }),
      chain: ChainBranches([
        _b('z1', 'T3 Arrivals Hall'),
        _b('z2', 'T3 Departures'),
      ]),
    );
    // Only z1 is left, so it is picked by itself.
    expect(find.byKey(const Key('capture_first_photo')), findsOneWidget);
    expect(find.text('T3 Arrivals Hall'), findsWidgets);
    expect(find.text('Fake Branch Alpha'), findsNothing);
    expect(find.text('فرع تجريبي DEV'), findsNothing);
  });

  testWidgets('a foreign branch id with a chain branch\'s name is hidden', (
    t,
  ) async {
    // TAS-758: with the chain list loaded, a branch is matched by id only;
    // «leak9» belongs to another chain even though its name looks like z1.
    await pump(
      t,
      _perm({'z2': 'T3 Departures', 'leak9': 't3 arrivals hall'}),
      chain: ChainBranches([
        _b('z1', 'T3 Arrivals Hall'),
        _b('z2', 'T3 Departures'),
      ]),
    );
    // Only z2 is left, so it is picked by itself.
    expect(find.byKey(const Key('capture_first_photo')), findsOneWidget);
    expect(find.text('t3 arrivals hall'), findsNothing);
    expect(find.text('T3 Arrivals Hall'), findsNothing);
  });

  testWidgets('only foreign branch ids: no branch, not the whole chain', (
    t,
  ) async {
    await pump(
      t,
      _perm({'leak9': 'T3 Arrivals Hall'}),
      chain: ChainBranches([
        _b('z1', 'T3 Arrivals Hall'),
        _b('z2', 'T3 Departures'),
      ]),
    );
    expect(find.byKey(const Key('capture_no_branches')), findsOneWidget);
    expect(find.byKey(const Key('capture_first_photo')), findsNothing);
  });

  testWidgets('no branch ids: the chain\'s nested zones are offered', (
    t,
  ) async {
    await pump(
      t,
      _perm(const {}),
      chain: ChainBranches([
        _b('z1', 'T3 Arrivals Hall'),
        _b('z2', 'T3 Departures'),
      ]),
    );
    expect(
      find.byKey(const Key('capture_choose_branch_first')),
      findsOneWidget,
    );
  });

  testWidgets('a partial load never drops the permission\'s branches', (
    t,
  ) async {
    await pump(
      t,
      _perm({'z1': 'T3 Arrivals Hall', 'z9': 'T3 Root Gate'}),
      chain: ChainBranches([_b('z1', 'T3 Arrivals Hall')], partial: true),
    );
    // Both stay, so the delegate still has to pick one.
    expect(
      find.byKey(const Key('capture_choose_branch_first')),
      findsOneWidget,
    );
  });

  testWidgets('the department shows in the app language', (t) async {
    await pump(
      t,
      _perm({'z1': 'T3 Arrivals Hall'}, department: 'معلبات'),
      chain: ChainBranches([_b('z1', 'T3 Arrivals Hall')]),
    );
    expect(find.text('Department: Canned food'), findsOneWidget);
  });
}

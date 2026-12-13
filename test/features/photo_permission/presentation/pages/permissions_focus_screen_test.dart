import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/delegate_camera_capture_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/marketing_permissions_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/supervisor_permissions_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/widgets/photo_request_branches.dart';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:delegate_app/features/admin/presentation/bloc/branch_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TAS-584: opened from a push on one request, the marketing permissions
/// screen moves to the tab / status filter holding it, shows it first and
/// outlines it; a request that is not in the list leaves the defaults.
class _MockBloc extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakeEvent extends Fake implements PhotoPermissionEvent {}

class _MockBranchBloc extends MockBloc<BranchEvent, BranchState>
    implements BranchBloc {}

class _FakeBranchEvent extends Fake implements BranchEvent {}

Delegate _viewer(UserRole role) => Delegate(
  uid: 'seed-fake-mkt',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Marketing',
  fullName: 'Fake Marketing',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01500000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: 'Org',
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
  version: 1,
  documents: const [],
  role: role,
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
  setUpAll(() {
    registerFallbackValue(_FakeEvent());
    registerFallbackValue(_FakeBranchEvent());
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(
    WidgetTester t, {
    required List<PhotoPermission> permissions,
    String? focus,
    UserRole role = UserRole.marketingPromotion,
  }) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final bloc = _MockBloc();
    when(
      () => bloc.state,
    ).thenReturn(PhotoPermissionsLoaded(permissions: permissions));
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: BlocProvider<PhotoPermissionBloc>.value(
          value: bloc,
          child: MarketingPermissionsScreen(
            marketingDelegate: _viewer(role),
            focusPermissionId: focus,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  TabController tabs(WidgetTester t) =>
      t.widget<TabBar>(find.byType(TabBar)).controller!;

  /// The company names in the visible list, top to bottom.
  List<String> order(WidgetTester t, List<String> names) {
    final found = <String, double>{};
    for (final n in names) {
      final f = find.textContaining(n).hitTestable();
      if (f.evaluate().isNotEmpty) found[n] = t.getTopLeft(f.first).dy;
    }
    final sorted = found.keys.toList()
      ..sort((a, b) => found[a]!.compareTo(found[b]!));
    return sorted;
  }

  testWidgets('a pending request opens the pending tab, first', (t) async {
    await pump(
      t,
      permissions: [_p('a', 'Co Alpha'), _p('b', 'Co Beta')],
      focus: 'b',
    );
    expect(tabs(t).index, 0);
    expect(order(t, ['Co Alpha', 'Co Beta']).first, 'Co Beta');
  });

  testWidgets('an approved request opens the ongoing tab, first', (t) async {
    await pump(
      t,
      permissions: [
        _p('a', 'Co Alpha', status: 'approved'),
        _p('b', 'Co Beta', status: 'approved'),
        _p('c', 'Co Gamma'),
      ],
      focus: 'b',
    );
    expect(tabs(t).index, 1);
    expect(order(t, ['Co Alpha', 'Co Beta']).first, 'Co Beta');
    final card = t.widget<Card>(
      find.byKey(const ValueKey('permission_card_b')),
    );
    final side = (card.shape! as RoundedRectangleBorder).side;
    expect(side.width, 2);
  });

  testWidgets('a request not in the list leaves the defaults', (t) async {
    await pump(
      t,
      permissions: [_p('a', 'Co Alpha'), _p('b', 'Co Beta')],
      focus: 'zz',
    );
    expect(tabs(t).index, 0);
    expect(order(t, ['Co Alpha', 'Co Beta']).first, 'Co Alpha');
  });

  testWidgets('technical support: a pending request selects «pending»', (
    t,
  ) async {
    await pump(
      t,
      role: UserRole.technicalSupport,
      permissions: [
        _p('a', 'Co Alpha', status: 'approved'),
        _p('b', 'Co Beta'),
      ],
      focus: 'b',
    );
    // No tabs for technical support; the status filter shows the request.
    expect(find.byType(TabBar), findsNothing);
    expect(find.textContaining('Co Beta').hitTestable(), findsWidgets);
    expect(find.textContaining('Co Alpha').hitTestable(), findsNothing);
  });

  testWidgets('chain admin: a pending request is shown first, read-only', (
    t,
  ) async {
    // A chain admin has no pending tab and sees active requests only, but
    // the new-request push opens the screen on a pending one.
    await pump(
      t,
      role: UserRole.organizationAdmin,
      permissions: [
        _p('a', 'Co Alpha', status: 'approved'),
        _p('b', 'Co Beta'),
      ],
      focus: 'b',
    );
    expect(find.byType(TabBar), findsNothing);
    expect(order(t, ['Co Alpha', 'Co Beta']).first, 'Co Beta');
    final card = t.widget<Card>(
      find.byKey(const ValueKey('permission_card_b')),
    );
    expect((card.shape! as RoundedRectangleBorder).side.width, 2);
    // No approve / reject for a chain admin.
    expect(find.text('موافقة'), findsNothing);
    expect(find.text('رفض'), findsNothing);
  });

  testWidgets('chain admin without a focus: active requests only', (t) async {
    await pump(
      t,
      role: UserRole.organizationAdmin,
      permissions: [
        _p('a', 'Co Alpha', status: 'approved'),
        _p('b', 'Co Beta'),
      ],
    );
    expect(find.textContaining('Co Alpha').hitTestable(), findsWidgets);
    expect(find.textContaining('Co Beta').hitTestable(), findsNothing);
  });

  group('TAS-595: pending request, edit dates', () {
    final menu = find.byKey(const ValueKey('permission_menu_b'));

    testWidgets('chain admin: no edit dates, no field photos', (t) async {
      await pump(
        t,
        role: UserRole.organizationAdmin,
        permissions: [
          _p('a', 'Co Alpha', status: 'approved'),
          _p('b', 'Co Beta'),
        ],
        focus: 'b',
      );
      // Nothing to do on it from the menu: no menu at all.
      expect(menu, findsNothing);
      expect(find.text('تعديل المدة'), findsNothing);
      expect(find.byKey(const ValueKey('permission_photos_b')), findsNothing);
      // The approved request keeps both.
      expect(find.byKey(const ValueKey('permission_photos_a')), findsOneWidget);
      expect(find.byKey(const ValueKey('permission_menu_a')), findsOneWidget);
      // The chain admin still contacts the company supervisor.
      expect(find.byKey(const ValueKey('permission_call_b')), findsOneWidget);
    });

    testWidgets('branches marketing: pending card has no edit dates', (
      t,
    ) async {
      await pump(
        t,
        role: UserRole.branchesMarketingManager,
        permissions: [_p('b', 'Co Beta')],
        focus: 'b',
      );
      expect(tabs(t).index, 0);
      expect(find.byIcon(Icons.edit_calendar_rounded), findsNothing);
    });

    testWidgets('marketing promotion still edits a pending request', (t) async {
      await pump(t, permissions: [_p('b', 'Co Beta')], focus: 'b');
      expect(find.byIcon(Icons.edit_calendar_rounded), findsWidgets);
    });

    testWidgets('super admin: menu on a pending request has edit dates', (
      t,
    ) async {
      await pump(
        t,
        role: UserRole.superAdmin,
        permissions: [_p('b', 'Co Beta')],
        focus: 'b',
      );
      // Super admin sees the pending tab first; the ongoing card of the
      // request is on the second tab.
      tabs(t).index = 1;
      await t.pumpAndSettle();
      await t.tap(menu);
      await t.pumpAndSettle();
      expect(find.text('تعديل المدة'), findsOneWidget);
    });
  });

  testWidgets('TAS-595: «Pending» in any case shows in the pending tab', (
    t,
  ) async {
    await pump(t, permissions: [_p('a', 'Co Alpha', status: 'Pending')]);
    expect(tabs(t).index, 0);
    expect(find.textContaining('Co Alpha').hitTestable(), findsWidgets);
  });

  group('TAS-595: focus after cache then network', () {
    Future<void> pumpStream(
      WidgetTester t,
      _MockBloc bloc, {
      UserRole role = UserRole.marketingPromotion,
    }) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: BlocProvider<PhotoPermissionBloc>.value(
            value: bloc,
            child: MarketingPermissionsScreen(
              marketingDelegate: _viewer(role),
              focusPermissionId: 'b',
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('the request comes with the network: the tab moves', (t) async {
      final bloc = _MockBloc();
      final network = StreamController<PhotoPermissionState>();
      addTearDown(network.close);
      whenListen(
        bloc,
        network.stream,
        initialState: PhotoPermissionsLoaded(
          permissions: [_p('a', 'Co Alpha', status: 'approved')],
        ),
      );
      await pumpStream(t, bloc);
      expect(tabs(t).index, 0);

      network.add(
        PhotoPermissionsLoaded(
          permissions: [
            _p('a', 'Co Alpha', status: 'approved'),
            _p('b', 'Co Beta', status: 'approved'),
          ],
        ),
      );
      await t.pumpAndSettle();
      expect(tabs(t).index, 1);
    });

    testWidgets('technical support: «pending» once the network has it', (
      t,
    ) async {
      final bloc = _MockBloc();
      final network = StreamController<PhotoPermissionState>();
      addTearDown(network.close);
      whenListen(
        bloc,
        network.stream,
        initialState: PhotoPermissionsLoaded(
          permissions: [_p('a', 'Co Alpha', status: 'approved')],
        ),
      );
      await pumpStream(t, bloc, role: UserRole.technicalSupport);
      expect(find.textContaining('Co Alpha').hitTestable(), findsWidgets);

      network.add(
        PhotoPermissionsLoaded(
          permissions: [
            _p('a', 'Co Alpha', status: 'approved'),
            _p('b', 'Co Beta'),
          ],
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Co Beta').hitTestable(), findsWidgets);
      expect(find.textContaining('Co Alpha').hitTestable(), findsNothing);
    });

    testWidgets('a tab picked by hand is kept', (t) async {
      final bloc = _MockBloc();
      final network = StreamController<PhotoPermissionState>();
      addTearDown(network.close);
      whenListen(
        bloc,
        network.stream,
        initialState: PhotoPermissionsLoaded(
          permissions: [_p('a', 'Co Alpha', status: 'approved')],
        ),
      );
      await pumpStream(t, bloc);
      await t.tap(find.byType(Tab).at(1));
      await t.pumpAndSettle();
      expect(tabs(t).index, 1);

      // The network brings a pending request: the screen does not jump.
      network.add(
        PhotoPermissionsLoaded(
          permissions: [
            _p('a', 'Co Alpha', status: 'approved'),
            _p('b', 'Co Beta'),
          ],
        ),
      );
      await t.pumpAndSettle();
      expect(tabs(t).index, 1);
    });

    testWidgets('a tab picked by swipe is kept', (t) async {
      final bloc = _MockBloc();
      final network = StreamController<PhotoPermissionState>();
      addTearDown(network.close);
      whenListen(
        bloc,
        network.stream,
        initialState: PhotoPermissionsLoaded(
          permissions: [_p('a', 'Co Alpha', status: 'approved')],
        ),
      );
      await pumpStream(t, bloc);
      // Swipe the TabBarView to the second tab (RTL: content moves right).
      await t.fling(find.byType(TabBarView), const Offset(600, 0), 2000);
      await t.pumpAndSettle();
      expect(tabs(t).index, 1);

      network.add(
        PhotoPermissionsLoaded(
          permissions: [
            _p('a', 'Co Alpha', status: 'approved'),
            _p('b', 'Co Beta'),
          ],
        ),
      );
      await t.pumpAndSettle();
      expect(tabs(t).index, 1);
    });

    testWidgets('not in the cache nor the network: no later jump', (t) async {
      final bloc = _MockBloc();
      final network = StreamController<PhotoPermissionState>();
      addTearDown(network.close);
      whenListen(
        bloc,
        network.stream,
        initialState: PhotoPermissionsLoaded(
          permissions: [_p('a', 'Co Alpha', status: 'approved')],
        ),
      );
      await pumpStream(t, bloc);
      network.add(
        PhotoPermissionsLoaded(
          permissions: [_p('a', 'Co Alpha', status: 'approved')],
        ),
      );
      await t.pumpAndSettle();
      // A third list (a later live update) with the request: focus is over.
      network.add(
        PhotoPermissionsLoaded(
          permissions: [
            _p('a', 'Co Alpha', status: 'approved'),
            _p('b', 'Co Beta', status: 'approved'),
          ],
        ),
      );
      await t.pumpAndSettle();
      expect(tabs(t).index, 0);
    });
  });

  group('supervisor list (company admin)', () {
    Future<void> pumpSupervisor(
      WidgetTester t,
      String? focus, {
      Locale locale = const Locale('ar'),
      UserRole role = UserRole.admin,
    }) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final bloc = _MockBloc();
      when(() => bloc.state).thenReturn(
        PhotoPermissionsLoaded(
          permissions: [
            _p('a', 'Co Alpha', status: 'approved'),
            _p('b', 'Co Beta'),
          ],
        ),
      );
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
            child: SupervisorPermissionsScreen(
              supervisorDelegate: _viewer(role),
              focusPermissionId: focus,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets(
      'TAS-932: a pending request in the loaded list does not block a new '
      'one (the server decides)',
      (t) async {
        // The list holds a pending and an active approved request (it may be
        // stale: refused meanwhile). The sheet opens and
        // requestPhotoPermission answers already-exists if it is real.
        PhotoRequestBranches.debugLoadOverride = (_) async =>
            const ChainBranches([]);
        addTearDown(() => PhotoRequestBranches.debugLoadOverride = null);
        await pumpSupervisor(t, null);
        final l10n = lookupAppLocalizations(const Locale('ar'));
        await t.tap(find.text(l10n.sppRequestPermission));
        await t.pumpAndSettle();
        expect(find.byType(SupervisorPhotoRequestSheet), findsOneWidget);
        expect(find.text(l10n.sppAlreadyActive), findsNothing);
      },
    );

    testWidgets('the pending request is first and outlined', (t) async {
      await pumpSupervisor(t, 'b');
      expect(order(t, ['Co Alpha', 'Co Beta']).first, 'Co Beta');
      final card = t.widget<Card>(
        find.byKey(const ValueKey('focused_permission_card')),
      );
      expect((card.shape! as RoundedRectangleBorder).side.width, 2);
    });

    testWidgets(
      'TAS-613: the card «التقاط صورة» opens the capture screen on it',
      (t) async {
        // The capture route gets its own bloc from di (not the list's).
        final captureBloc = _MockBloc();
        whenListen(
          captureBloc,
          const Stream<PhotoPermissionState>.empty(),
          initialState: OngoingPermissionsLoaded(
            permissions: [_p('a', 'Co Alpha', status: 'approved')],
          ),
        );
        if (di.sl.isRegistered<PhotoPermissionBloc>()) {
          di.sl.unregister<PhotoPermissionBloc>();
        }
        di.sl.registerFactory<PhotoPermissionBloc>(() => captureBloc);
        addTearDown(() => di.sl.unregister<PhotoPermissionBloc>());

        await pumpSupervisor(t, 'a');
        final cardButton = find.descendant(
          of: find.byKey(const ValueKey('focused_permission_card')),
          matching: find.text('التقاط صورة'),
        );
        await t.ensureVisible(cardButton);
        await t.tap(cardButton);
        await t.pumpAndSettle();

        expect(t.takeException(), isNull);
        expect(find.byType(DelegateCameraCaptureScreen), findsOneWidget);
        expect(DelegateCameraCaptureScreen.topSnapshot()?.permissionId, 'a');

        Navigator.of(t.element(find.byType(DelegateCameraCaptureScreen))).pop();
        await t.pumpAndSettle();
        expect(find.byType(DelegateCameraCaptureScreen), findsNothing);
        expect(DelegateCameraCaptureScreen.topSnapshot(), isNull);
      },
    );

    // TAS-730: the supervisor list follows the app language; only the
    // fake data (company and branch names) is left as typed.
    testWidgets('English: no Arabic letter on the supervisor list', (t) async {
      await pumpSupervisor(
        t,
        null,
        locale: const Locale('en'),
        role: UserRole.superAdmin,
      );
      expect(find.text('Photo permissions'), findsOneWidget);
      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Approved branches (1)'), findsWidgets);
      // TAS-856: the pending request («b») lists its *requested* branches.
      expect(find.text('Requested branches (1)'), findsWidgets);
      final arabic = RegExp('[\u0600-\u06FF]');
      final texts = [
        for (final r in t.widgetList<RichText>(find.byType(RichText)))
          r.text.toPlainText(),
        for (final tip in t.widgetList<Tooltip>(find.byType(Tooltip)))
          ?tip.message,
      ].where(arabic.hasMatch).toList();
      expect(texts, isEmpty, reason: 'Arabic left in English: $texts');

      // The delete confirm (super admin only).
      await t.tap(find.byTooltip('Delete permission permanently').first);
      await t.pumpAndSettle();
      expect(find.text('Delete photo permission?'), findsOneWidget);
      expect(find.text('Delete permanently'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
    });

    testWidgets('without a focus the order is unchanged', (t) async {
      await pumpSupervisor(t, null);
      expect(order(t, ['Co Alpha', 'Co Beta']).first, 'Co Alpha');
      expect(
        find.byKey(const ValueKey('focused_permission_card')),
        findsNothing,
      );
    });
  });
}

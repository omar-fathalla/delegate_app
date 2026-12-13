// TAS-758: a photo permission request covers the requester's own chain
// only: nested (`organizations/{org}/branches`) and root branches of that
// chain, by chain id, never another chain's branch whose chain name is
// empty, and never «all branches» after a failed load.
import 'package:bloc_test/bloc_test.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_photos_tab.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission_departments.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/supervisor_permissions_screen.dart';
import 'package:delegate_app/features/photo_permission/presentation/widgets/photo_request_branches.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockPhotoBloc
    extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakePhotoEvent extends Fake implements PhotoPermissionEvent {}

/// Firestore whose `organizations` reads fail; the rest is [inner].
class _NestedFailsDb extends Fake implements FirebaseFirestore {
  _NestedFailsDb(this.inner);
  final FirebaseFirestore inner;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    if (path == 'organizations') throw FirebaseException(plugin: 'test');
    return inner.collection(path);
  }
}

/// Firestore whose every read fails.
class _AllFailsDb extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      throw FirebaseException(plugin: 'test');
}

Delegate _person(UserRole role, {String org = 'seed-fake-t3'}) => Delegate(
  uid: 'seed-fake-sup',
  firstName: 'Khalid',
  middleName: '',
  lastName: 'Rahman',
  fullName: 'Khalid Rahman',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01500000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: org,
  organizationName: 'Terminal 3',
  companyUID: 'seed-fake-serco',
  companyName: 'Serco',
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

Branch _b(String id, String name) => Branch(
  id: id,
  branchName: name,
  latitude: 0,
  longitude: 0,
  geofenceRadius: 300,
  organizationUID: 'seed-fake-t3',
);

Future<void> _seedLeak(FirebaseFirestore db) async {
  // The demo chain keeps its zones nested only.
  await db.doc('organizations/seed-fake-t3/branches/z1').set({
    'branchName': 'T3 Arrivals Hall',
  });
  await db.doc('organizations/seed-fake-t3/branches/z2').set({
    'branchName': 'T3 Departures',
  });
  // Another chain's root branch with an empty chain name: the old name
  // filter matched it for every chain.
  await db.doc('branches/leak').set({
    'branchName': 'Fake Branch Alpha',
    'organizationUID': 'seed-fake-other',
    'organizationName': '',
  });
  await db.doc('branches/noorg').set({
    'branchName': 'فرع تجريبي DEV',
    'organizationName': '',
  });
}

void main() {
  group('ChainBranchesLoader for a photo request', () {
    test('nested branches only: the chain zones, no other chain', () async {
      final db = FakeFirebaseFirestore();
      await _seedLeak(db);
      final result = await ChainBranchesLoader(db).load('seed-fake-t3');
      expect(result.failed, isFalse);
      expect(result.partial, isFalse);
      expect(result.branches.map((b) => b.id).toSet(), {'z1', 'z2'});
    });

    test('nested + root of the same chain are merged', () async {
      final db = FakeFirebaseFirestore();
      await _seedLeak(db);
      await db.doc('branches/r1').set({
        'branchName': 'T3 Root Gate',
        'organizationUID': 'seed-fake-t3',
        'latitude': 25.2,
        'longitude': 55.3,
      });
      final result = await ChainBranchesLoader(db).load('seed-fake-t3');
      expect(result.branches.map((b) => b.id).toSet(), {'z1', 'z2', 'r1'});
    });

    test('one failed read keeps the other and is marked partial', () async {
      final fake = FakeFirebaseFirestore();
      await _seedLeak(fake);
      await fake.doc('branches/r1').set({
        'branchName': 'T3 Root Gate',
        'organizationUID': 'seed-fake-t3',
      });
      final result = await ChainBranchesLoader(
        _NestedFailsDb(fake),
      ).load('seed-fake-t3');
      expect(result.failed, isFalse);
      expect(result.partial, isTrue);
      expect(result.branches.map((b) => b.id).toList(), ['r1']);
    });

    test('both reads failing is a failure, not «no branches»', () async {
      final result = await ChainBranchesLoader(_AllFailsDb()).load('x');
      expect(result.failed, isTrue);
      expect(result.branches, isEmpty);
    });
  });

  group('departments (TAS-758)', () {
    test('saved values stay the legacy text; General comes first', () {
      expect(kPhotoPermissionDepartments.first, 'عام');
      expect(kPhotoPermissionDepartments, contains('معلبات'));
      expect(
        kDefaultPhotoPermissionDepartment,
        PhotoPermissionDepartment.general,
      );
    });

    testWidgets('labels follow the app language; unknown text as is', (
      tester,
    ) async {
      late AppLocalizations en;
      late AppLocalizations ar;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (c) {
              en = AppLocalizations.of(c)!;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (c) {
              ar = AppLocalizations.of(c)!;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pump();
      expect(photoDepartmentLabel(en, 'معلبات'), 'Canned food');
      expect(photoDepartmentLabel(en, 'عام'), 'General');
      expect(photoDepartmentLabel(en, 'canned'), 'Canned food');
      expect(photoDepartmentLabel(ar, 'معلبات'), 'معلبات');
      expect(photoDepartmentLabel(en, 'Arrivals Hall'), 'Arrivals Hall');
      expect(photoDepartmentLabel(ar, 'Arrivals Hall'), 'Arrivals Hall');
    });
  });

  group('request sheets', () {
    late _MockPhotoBloc bloc;

    setUpAll(() => registerFallbackValue(_FakePhotoEvent()));

    setUp(() {
      bloc = _MockPhotoBloc();
      whenListen(
        bloc,
        const Stream<PhotoPermissionState>.empty(),
        initialState: PhotoPermissionInitial(),
      );
    });

    Future<void> pumpSheet(
      WidgetTester tester, {
      required bool hr,
      required PhotoRequestBranchesLoad load,
      Locale locale = const Locale('en'),
    }) async {
      // The test font draws every glyph 1em wide: a wide view keeps the
      // rows on screen.
      tester.view.physicalSize = const Size(2400, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BlocProvider<PhotoPermissionBloc>.value(
            value: bloc,
            child: Scaffold(
              body: Builder(
                builder: (context) => hr
                    ? HrPhotoRequestSheet(
                        hrDelegate: _person(UserRole.hr),
                        photoBloc: bloc,
                        loadBranches: load,
                      )
                    : SupervisorPhotoRequestSheet(
                        supervisorDelegate: _person(UserRole.hr),
                        parentContext: context,
                        loadBranches: load,
                      ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    FilledButton submit(WidgetTester tester) => tester.widget<FilledButton>(
      find.byKey(const ValueKey('photo_request_submit')),
    );

    for (final hr in [false, true]) {
      final who = hr ? 'HR' : 'supervisor';

      testWidgets('$who: sends the chain branches only, General by default', (
        tester,
      ) async {
        String? askedFor;
        await pumpSheet(
          tester,
          hr: hr,
          load: (org) async {
            askedFor = org;
            return ChainBranches([
              _b('z2', 'T3 Departures'),
              _b('z1', 'T3 Arrivals Hall'),
            ]);
          },
        );
        expect(askedFor, 'seed-fake-t3');
        expect(find.text('2 branches'), findsOneWidget);
        expect(find.text('General'), findsOneWidget);
        // English mode: no Arabic text left in the sheet.
        expect(find.textContaining(RegExp('[؀-ۿ]')), findsNothing);
        expect(submit(tester).onPressed, isNotNull);

        await tester.tap(find.byKey(const ValueKey('photo_request_submit')));
        await tester.pump();
        final sent =
            verify(() => bloc.add(captureAny())).captured.single
                as RequestPermissionRequested;
        expect(sent.organizationUID, 'seed-fake-t3');
        expect(sent.branchIds, ['z1', 'z2']);
        expect(sent.branchNames, ['T3 Arrivals Hall', 'T3 Departures']);
        expect(sent.department, 'عام');
      });

      testWidgets('$who: no branches → no request', (tester) async {
        await pumpSheet(
          tester,
          hr: hr,
          load: (_) async => const ChainBranches([]),
        );
        expect(submit(tester).onPressed, isNull);
        expect(
          find.text(
            "This chain has no branches yet, so a request can't be sent.",
          ),
          findsOneWidget,
        );
      });

      testWidgets('$who: failed load → no request, retry loads again', (
        tester,
      ) async {
        var calls = 0;
        await pumpSheet(
          tester,
          hr: hr,
          load: (_) async {
            calls++;
            return calls == 1
                ? const ChainBranches([], failed: true)
                : ChainBranches([_b('z1', 'T3 Arrivals Hall')]);
          },
        );
        expect(submit(tester).onPressed, isNull);
        expect(
          find.byKey(const ValueKey('photo_request_branches_problem')),
          findsOneWidget,
        );
        // TAS-856: a failed load is not «0 branches».
        expect(
          find.byKey(const ValueKey('photo_request_branch_count')),
          findsNothing,
        );

        await tester.tap(
          find.byKey(const ValueKey('photo_request_branches_retry')),
        );
        await tester.pump();
        await tester.pump();
        expect(calls, 2);
        expect(submit(tester).onPressed, isNotNull);
        expect(find.text('1 branch'), findsOneWidget);
      });

      testWidgets('$who: partial load → no request, retry shown (TAS-758)', (
        tester,
      ) async {
        // One of the two reads failed: the list may miss chain branches,
        // so it must not be sent as the whole chain.
        var calls = 0;
        await pumpSheet(
          tester,
          hr: hr,
          load: (_) async {
            calls++;
            return calls == 1
                ? ChainBranches([_b('z1', 'T3 Arrivals Hall')], partial: true)
                : ChainBranches([
                    _b('z1', 'T3 Arrivals Hall'),
                    _b('z2', 'T3 Departures'),
                  ]);
          },
        );
        expect(submit(tester).onPressed, isNull);
        expect(
          find.byKey(const ValueKey('photo_request_branches_problem')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('photo_request_branches_retry')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('photo_request_branches_retry')),
        );
        await tester.pump();
        await tester.pump();
        expect(calls, 2);
        expect(submit(tester).onPressed, isNotNull);
        expect(find.text('2 branches'), findsOneWidget);
        verifyNever(() => bloc.add(any()));
      });
    }

    testWidgets('a person with no chain id never sends «all branches»', (
      tester,
    ) async {
      var called = false;
      await tester.pumpWidget(
        MaterialApp(
          home: PhotoRequestBranches(
            organizationUID: ' ',
            load: (_) async {
              called = true;
              return ChainBranches([_b('z1', 'x')]);
            },
            builder: (_, s, _) => Text('${s.failed}/${s.canSubmit}'),
          ),
        ),
      );
      await tester.pump();
      expect(called, isFalse);
      expect(find.text('true/false'), findsOneWidget);
    });

    testWidgets('Arabic mode keeps the Arabic texts', (tester) async {
      await pumpSheet(
        tester,
        hr: false,
        locale: const Locale('ar'),
        load: (_) async => ChainBranches([_b('z1', 'T3 Arrivals Hall')]),
      );
      expect(find.text('إرسال طلب إذن تصوير جديد'), findsOneWidget);
      expect(find.text('فرع واحد'), findsOneWidget);
      expect(find.text('عام'), findsOneWidget);
    });
  });
}

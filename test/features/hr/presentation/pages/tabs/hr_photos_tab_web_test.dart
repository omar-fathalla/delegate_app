// TAS-149 / TAS-150: the «الصور» page on the web HR shell.
//
// * One-line toolbar in the same order on both views, with the one
//   «طلب إذن تصوير» button.
// * The permissions empty state has no button of its own.
// * «طلب إذن تصوير» opens a dialog on the web, a bottom sheet on mobile.
// * «التقرير الشهري» opens as an inner page of the shell without its own
//   app bar.
// * The shell can switch the page to its permissions view.
// * TAS-950: the toolbar and the app header never overflow.
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/admin/presentation/bloc/branch_bloc.dart';
import 'package:delegate_app/features/hr/presentation/hr_shell_nav.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_photos_tab.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_empty_state.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_inner_page.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_toolbar_line.dart';
import 'package:delegate_app/features/photo_permission/domain/photo_permission_failures.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/monthly_photo_report_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

class _MockPhotoBloc
    extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _MockBranchBloc extends MockBloc<BranchEvent, BranchState>
    implements BranchBloc {}

class _FakePhotoEvent extends Fake implements PhotoPermissionEvent {}

class _FakeBranchEvent extends Fake implements BranchEvent {}

Delegate _hr() => Delegate(
  uid: 'seed-fake-hr',
  firstName: 'موظف',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'موظف تجريبي',
  nationalityID: '29501010101234',
  motherName: '',
  city: 'القاهرة',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1995, 1, 1),
  organizationUID: 'seed-fake-org',
  organizationName: 'منظمة تجريبية',
  companyUID: 'seed-fake-co-alpha',
  companyName: 'شركة تجريبية',
  status: DelegateStatus.active,
  delegatePublicId: 'seed-fake-hr-pub',
  allReceiptCodes: const [],
  createdAt: DateTime(2024, 1, 1),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.hr,
);

void main() {
  late _MockPhotoBloc photoBloc;
  late StreamController<PhotoPermissionState> states;

  setUpAll(() {
    registerFallbackValue(_FakePhotoEvent());
    registerFallbackValue(_FakeBranchEvent());
  });

  setUp(() {
    photoBloc = _MockPhotoBloc();
    states = StreamController<PhotoPermissionState>.broadcast();
    whenListen(
      photoBloc,
      states.stream,
      initialState: PhotoPermissionInitial(),
    );
    when(() => photoBloc.close()).thenAnswer((_) async {});

    final branchBloc = _MockBranchBloc();
    when(() => branchBloc.state).thenReturn(const BranchLoaded(branches: []));
    when(() => branchBloc.stream).thenAnswer((_) => const Stream.empty());
    when(() => branchBloc.close()).thenAnswer((_) async {});

    if (di.sl.isRegistered<PhotoPermissionBloc>()) {
      di.sl.unregister<PhotoPermissionBloc>();
    }
    if (di.sl.isRegistered<BranchBloc>()) di.sl.unregister<BranchBloc>();
    di.sl.registerFactory<PhotoPermissionBloc>(() => photoBloc);
    di.sl.registerFactory<BranchBloc>(() => branchBloc);
  });

  tearDown(() async {
    WebRuntimePolicy.debugReset();
    await states.close();
    if (di.sl.isRegistered<PhotoPermissionBloc>()) {
      di.sl.unregister<PhotoPermissionBloc>();
    }
    if (di.sl.isRegistered<BranchBloc>()) di.sl.unregister<BranchBloc>();
  });

  /// Pumps the page at 1440x900. With [inShell] it sits in a nested
  /// navigator under an [HrInnerPageHost], like the wide web shell.
  Future<void> pumpPage(
    WidgetTester tester, {
    bool web = true,
    bool inShell = false,
    HrPhotosView initialView = HrPhotosView.photos,
    HrPhotosViewController? controller,
    Size size = const Size(1440, 900),
    Locale locale = const Locale('ar'),
    double textScale = 1,
  }) async {
    WebRuntimePolicy.debugIsWebOverride = web;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final page = HRPhotosTab(
      hrDelegate: _hr(),
      initialView: initialView,
      viewController: controller,
    );
    final navKey = GlobalKey<NavigatorState>();
    final body = inShell
        ? HrInnerPageHost(
            navigatorKey: navKey,
            parentTitle: 'الصور',
            child: Navigator(
              key: navKey,
              onGenerateRoute: (_) =>
                  MaterialPageRoute(builder: (_) => Scaffold(body: page)),
            ),
          )
        : Scaffold(body: page);

    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: body,
      ),
    );
    await tester.pump();
  }

  Future<void> showPermissions(WidgetTester tester) async {
    states.add(const PhotoPermissionsLoaded(permissions: []));
    // One pump delivers the state, the next one rebuilds with it.
    await tester.pump();
    await tester.pump();
  }

  group('web toolbar', () {
    testWidgets('one line, same order and place on both views', (tester) async {
      await pumpPage(tester);
      states.add(const CapturedPhotosLoaded(photos: []));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('hr_photos_empty')), findsOneWidget);

      final toolbar = find.byKey(const ValueKey('hr_photos_toolbar'));
      expect(toolbar, findsOneWidget);
      expect(tester.getSize(toolbar).height, lessThanOrEqualTo(48));

      Offset at(String key) => tester.getCenter(find.byKey(ValueKey(key)));
      final switchAt = at('hr_photos_view_switch');
      final reportAt = at('hr_photos_monthly_report');
      final requestAt = at('hr_photos_request_permission');
      // RTL: the view switch starts the line, the request button ends it.
      expect(switchAt.dx, greaterThan(reportAt.dx));
      expect(reportAt.dx, greaterThan(requestAt.dx));
      expect(switchAt.dy, reportAt.dy);
      expect(reportAt.dy, requestAt.dy);

      await tester.tap(find.text('أذونات التصوير'));
      await tester.pump();
      await showPermissions(tester);

      expect(
        find.byKey(const ValueKey('hr_photos_permission_filter')),
        findsOneWidget,
      );
      expect(at('hr_photos_view_switch'), switchAt);
      expect(at('hr_photos_monthly_report'), reportAt);
      expect(at('hr_photos_request_permission'), requestAt);
      expect(tester.getSize(toolbar).height, lessThanOrEqualTo(48));
    });

    // TAS-950: the toolbar never overflows; it is one line when there is
    // room and drops the two buttons to a second line when there is not.
    for (final inShell in const [false, true]) {
      for (final width in const [800.0, 1024.0, 1100.0, 1280.0, 1440.0]) {
        for (final locale in const [Locale('ar'), Locale('en')]) {
          for (final view in HrPhotosView.values) {
            testWidgets(
              'fits: ${inShell ? 'shell' : 'page'} ${width.toInt()}px '
              '${locale.languageCode} ${view.name}',
              (tester) async {
                await pumpPage(
                  tester,
                  inShell: inShell,
                  initialView: view,
                  size: Size(width, 900),
                  locale: locale,
                );
                if (view == HrPhotosView.permissions) {
                  await showPermissions(tester);
                } else {
                  states.add(const CapturedPhotosLoaded(photos: []));
                  await tester.pump();
                  await tester.pump();
                }
                expect(tester.takeException(), isNull);
                final toolbar = find.byKey(const ValueKey('hr_photos_toolbar'));
                expect(toolbar, findsOneWidget);
                final oneLine = tester
                    .renderObject<RenderHrToolbarLine>(toolbar)
                    .isOneLine;
                // One line at 1440 (the test font is wider than Cairo, so
                // narrower windows may take two lines here).
                if (width >= 1440) expect(oneLine, isTrue);
                expect(
                  tester.getSize(toolbar).height,
                  lessThanOrEqualTo(oneLine ? 48 : 48 + 8 + 48),
                );
                // Both buttons stay inside the toolbar and the window.
                final bar = tester.getRect(toolbar);
                for (final key in const [
                  'hr_photos_monthly_report',
                  'hr_photos_request_permission',
                  'hr_photos_view_switch',
                ]) {
                  final r = tester.getRect(find.byKey(ValueKey(key)));
                  expect(r.left, greaterThanOrEqualTo(bar.left - 0.5));
                  expect(r.right, lessThanOrEqualTo(bar.right + 0.5));
                }
              },
            );
          }
        }
      }
    }

    // TAS-950: the app (not web) header on a tablet and on a narrow phone
    // with large text does not run past the edge either.
    for (final (width, scale) in const [
      (768.0, 1.0),
      (800.0, 1.0),
      (800.0, 1.5),
      (1024.0, 1.0),
      (1024.0, 2.0),
      (360.0, 1.0),
      (360.0, 1.3),
      (360.0, 2.0),
      (500.0, 2.0),
    ]) {
      for (final locale in const [Locale('ar'), Locale('en')]) {
        // TAS-970: the photos view on a narrow phone with large text too.
        for (final view in HrPhotosView.values) {
          testWidgets('app header fits: ${width.toInt()}px x$scale '
              '${locale.languageCode} ${view.name}', (tester) async {
            await pumpPage(
              tester,
              web: false,
              initialView: view,
              size: Size(width, 900),
              locale: locale,
              textScale: scale,
            );
            if (view == HrPhotosView.permissions) {
              await showPermissions(tester);
            } else {
              states.add(const CapturedPhotosLoaded(photos: []));
              await tester.pump();
              await tester.pump();
            }
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    // TAS-970 / TAS-1013: on a phone or a narrow tablet (content below
    // 768dp) with large text the branch filter is never squeezed: it keeps
    // at least 160dp next to the buttons or takes its own full line, and
    // its label shows.
    for (final (width, scale) in const [
      (360.0, 1.3),
      (360.0, 2.0),
      (500.0, 2.0),
      (700.0, 2.0),
    ]) {
      for (final locale in const [Locale('ar'), Locale('en')]) {
        testWidgets('branch filter keeps its room: ${width.toInt()}px x$scale '
            '${locale.languageCode}', (tester) async {
          await pumpPage(
            tester,
            web: false,
            size: Size(width, 900),
            locale: locale,
            textScale: scale,
          );
          states.add(const CapturedPhotosLoaded(photos: []));
          await tester.pump();
          await tester.pump();
          expect(tester.takeException(), isNull);

          final l10n = lookupAppLocalizations(locale);
          final filter = find.byTooltip(l10n.hrTabsFilterByBranch);
          expect(filter, findsOneWidget);
          final box = tester.getRect(filter);
          expect(box.width, greaterThanOrEqualTo(160));
          final line = tester.getRect(
            find.byKey(const ValueKey('hr_photos_app_branch_line')),
          );
          expect(box.left, greaterThanOrEqualTo(line.left - 0.5));
          expect(box.right, lessThanOrEqualTo(line.right + 0.5));
          final label = find.descendant(
            of: filter,
            matching: find.text(l10n.hrTabsAllBranches),
          );
          expect(label, findsOneWidget);
          expect(tester.getSize(label).width, greaterThan(0));
        });
      }
    }

    testWidgets('mobile keeps its own two-row header', (tester) async {
      await pumpPage(tester, web: false);
      expect(find.byKey(const ValueKey('hr_photos_toolbar')), findsNothing);
      expect(find.text('طلب إذن تصوير'), findsOneWidget);
      expect(find.text('التقرير الشهري'), findsOneWidget);
    });
  });

  // TAS-856 (PR 2): the server's «already has a permission» refusal shows
  // the HR text, never the raw code.
  testWidgets('an existing permission shows hrTabsPhotoPermissionExists', (
    tester,
  ) async {
    await pumpPage(tester, initialView: HrPhotosView.permissions);
    states.add(
      const PhotoPermissionError(
        message: kPhotoPermissionExistsCode,
        alreadyExists: true,
      ),
    );
    await tester.pump();
    await tester.pump();
    final l10n = lookupAppLocalizations(const Locale('ar'));
    // TAS-932: the snackbar only; the list stays (no error view) while it
    // reloads.
    expect(find.text(l10n.hrTabsPhotoPermissionExists), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text(l10n.hrTabsPhotoPermissionExists),
      ),
      findsOneWidget,
    );
    expect(find.text(kPhotoPermissionExistsCode), findsNothing);
  });

  // TAS-856: a pending or rejected request lists the requested branches;
  // only an approved one says «approved».
  group('permission card branch label (TAS-856)', () {
    PhotoPermission perm(String id, String status, List<String> names) {
      final now = DateTime.now();
      return PhotoPermission(
        uid: id,
        organizationUID: 'seed-fake-org',
        companyUID: 'seed-fake-co-alpha',
        companyName: 'شركة تجريبية',
        branchIds: [for (var i = 0; i < names.length; i++) 'b$i'],
        branchNames: names,
        startDate: now,
        endDate: now.add(const Duration(days: 30)),
        status: status,
        requestedBy: 'seed-fake-hr',
        createdAt: now,
        updatedAt: now,
        isSupervisorEnabled: status == 'approved',
      );
    }

    for (final (status, names, label) in [
      ('pending', ['فرع 1', 'فرع 2'], 'الفروع المطلوبة (2):'),
      ('pending', <String>[], 'الفروع المطلوبة (0):'),
      ('rejected', ['فرع 1'], 'الفروع المطلوبة (1):'),
      ('approved', ['فرع 1'], 'الفروع المعتمدة (1):'),
    ]) {
      testWidgets('$status with ${names.length} branches: $label', (
        tester,
      ) async {
        // The test font draws every glyph 1em wide: a wide view keeps the
        // card's action row on screen.
        await pumpPage(
          tester,
          initialView: HrPhotosView.permissions,
          size: const Size(2600, 1400),
        );
        states.add(
          PhotoPermissionsLoaded(permissions: [perm('p1', status, names)]),
        );
        await tester.pump();
        await tester.pump();
        expect(find.text(label), findsOneWidget);
        if (status != 'approved') {
          expect(find.textContaining('الفروع المعتمدة'), findsNothing);
        }
      });
    }
  });

  group('permissions view (TAS-149)', () {
    testWidgets('one request button and the shared empty state', (
      tester,
    ) async {
      await pumpPage(tester, initialView: HrPhotosView.permissions);
      await showPermissions(tester);

      expect(
        find.byKey(const ValueKey('hr_photos_permissions_empty')),
        findsOneWidget,
      );
      expect(find.byType(HrEmptyState), findsOneWidget);
      expect(find.text('لا توجد أذونات تصوير'), findsOneWidget);
      // The toolbar button is the only request entry point.
      expect(find.text('طلب إذن تصوير'), findsOneWidget);
      expect(find.text('إرسال طلب إذن تصوير جديد'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(
        find.descendant(
          of: find.byType(HrEmptyState),
          matching: find.byType(FilledButton),
        ),
        findsNothing,
      );
    });

    testWidgets('the shell switches the page to the permissions view', (
      tester,
    ) async {
      final controller = HrPhotosViewController();
      addTearDown(controller.dispose);
      await pumpPage(tester, controller: controller);
      clearInteractions(photoBloc);

      controller.show(HrPhotosView.permissions);
      await tester.pump();
      verify(
        () => photoBloc.add(any(that: isA<LoadPermissionsRequested>())),
      ).called(1);
      await showPermissions(tester);
      expect(
        find.byKey(const ValueKey('hr_photos_permission_filter')),
        findsOneWidget,
      );
    });

    testWidgets('a request made before the page mounts is honoured', (
      tester,
    ) async {
      final controller = HrPhotosViewController()
        ..show(HrPhotosView.permissions);
      addTearDown(controller.dispose);
      await pumpPage(tester, controller: controller);
      verify(
        () => photoBloc.add(any(that: isA<LoadPermissionsRequested>())),
      ).called(1);
    });

    test('the retired permissions slot resolves to «الصور»', () {
      expect(hrShellResolveTab(kHrTabPhotoPermissions), kHrTabPhotos);
      expect(hrShellResolveTab(kHrTabPhotos), kHrTabPhotos);
      expect(hrShellItemById(kHrRetiredPhotoPermissionsId), isNull);
    });
  });

  group('request and report (TAS-150)', () {
    testWidgets('the report has no inline refresh outside the shell', (
      tester,
    ) async {
      await pumpPage(tester, web: false);

      await tester.tap(find.text('التقرير الشهري'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final report = tester.widget<MonthlyPhotoReportScreen>(
        find.byType(MonthlyPhotoReportScreen),
      );
      expect(report.showAppBar, isTrue);
      expect(report.showInlineRefresh, isFalse);
      expect(
        find.byKey(const ValueKey('monthly_report_inline_refresh')),
        findsNothing,
      );
    });

    testWidgets('«طلب إذن تصوير» opens a dialog on the web', (tester) async {
      await pumpPage(tester, initialView: HrPhotosView.permissions);
      await showPermissions(tester);

      await tester.tap(
        find.byKey(const ValueKey('hr_photos_request_permission')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('hr_sheet_title'))).data,
        'طلب إذن تصوير',
      );
      expect(find.text('القسم المطلوب للتصوير:'), findsOneWidget);
    });

    testWidgets('both buttons still work on the second line (TAS-950)', (
      tester,
    ) async {
      await pumpPage(
        tester,
        inShell: true,
        initialView: HrPhotosView.permissions,
        size: const Size(640, 900),
      );
      await showPermissions(tester);
      final toolbar = find.byKey(const ValueKey('hr_photos_toolbar'));
      expect(
        tester.renderObject<RenderHrToolbarLine>(toolbar).isOneLine,
        isFalse,
      );
      await tester.tap(
        find.byKey(const ValueKey('hr_photos_request_permission')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      await tester.tap(find.byKey(const ValueKey('hr_photos_monthly_report')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MonthlyPhotoReportScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('«طلب إذن تصوير» stays a bottom sheet on mobile', (
      tester,
    ) async {
      await pumpPage(tester, web: false, initialView: HrPhotosView.permissions);
      await showPermissions(tester);

      await tester.tap(find.text('طلب إذن تصوير'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('إرسال طلب إذن تصوير جديد'), findsWidgets);
    });

    testWidgets('«التقرير الشهري» is a wide inner page without an app bar', (
      tester,
    ) async {
      await pumpPage(tester, inShell: true);

      await tester.tap(find.byKey(const ValueKey('hr_photos_monthly_report')));
      // The report shows an endless loading animation; do not settle.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(HrInnerPage), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('hr_inner_page_title')))
            .data,
        'التقرير الشهري',
      );
      expect(
        tester.widget<HrInnerPage>(find.byType(HrInnerPage)).maxWidth,
        HrInnerPageWidth.wide,
      );
      final report = tester.widget<MonthlyPhotoReportScreen>(
        find.byType(MonthlyPhotoReportScreen),
      );
      expect(report.showAppBar, isFalse);
      expect(report.showInlineRefresh, isTrue);

      // The inline refresh reloads the company photos, like the old app
      // bar action.
      final refresh = find.byKey(
        const ValueKey('monthly_report_inline_refresh'),
      );
      expect(refresh, findsOneWidget);
      expect(tester.widget<IconButton>(refresh).tooltip, 'تحديث');
      clearInteractions(photoBloc);
      await tester.tap(refresh);
      await tester.pump();
      verify(() => photoBloc.add(any())).called(greaterThanOrEqualTo(1));
      expect(
        find.descendant(
          of: find.byType(MonthlyPhotoReportScreen),
          matching: find.byType(AppBar),
        ),
        findsNothing,
      );
    });
  });

  // TAS-942: the permission cards on the wide layout take their content's
  // height, so the buttons and an expanded branch list stay inside the card.
  group('permission cards fit their content (TAS-942)', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    PhotoPermission perm(
      String id,
      String status,
      int branches, {
      int ago = 0,
    }) => PhotoPermission(
      uid: id,
      organizationUID: 'seed-fake-org',
      companyUID: 'seed-fake-co-alpha',
      companyName: 'شركة تجريبية',
      branchIds: [for (var i = 0; i < branches; i++) 'b$i'],
      branchNames: [
        for (var i = 0; i < branches; i++) 'فرع تجريبي رقم ${i + 1} - المعادي',
      ],
      startDate: today.subtract(Duration(days: ago)),
      endDate: today.add(Duration(days: 30 - ago)),
      status: status,
      requestedBy: 'seed-fake-hr',
      createdAt: today.subtract(Duration(days: ago + 1)),
      updatedAt: today.subtract(Duration(days: ago)),
      isSupervisorEnabled: true,
      department: 'قسم التجربة',
    );
    final permissions = [
      perm('p-pending', 'pending', 12),
      perm('p-rejected', 'rejected', 2),
      perm('p-active', 'approved', 5, ago: 3),
      perm('p-active-2', 'approved', 1, ago: 1),
    ];

    void expectEverythingInsideItsCard(WidgetTester tester) {
      final cards = find.descendant(
        of: find.byType(HRPhotosTab),
        matching: find.byType(Card),
      );
      expect(cards, findsNWidgets(permissions.length));
      for (final card in cards.evaluate()) {
        final cardRect = tester.getRect(find.byWidget(card.widget));
        final inside = find.descendant(
          of: find.byWidget(card.widget),
          matching: find.byWidgetPredicate(
            (w) => w is Text || w is ButtonStyleButton,
          ),
        );
        for (final e in inside.evaluate()) {
          final r = tester.getRect(find.byWidget(e.widget).first);
          expect(
            r.bottom,
            lessThanOrEqualTo(cardRect.bottom + 0.5),
            reason: '${e.widget} runs past the bottom of its card',
          );
          expect(
            r.left >= cardRect.left - 0.5 && r.right <= cardRect.right + 0.5,
            isTrue,
            reason: '${e.widget} runs past the side of its card',
          );
        }
      }
    }

    for (final width in const [800.0, 1100.0, 1440.0]) {
      for (final locale in const [Locale('ar'), Locale('en')]) {
        testWidgets('${width.toInt()}px ${locale.languageCode}', (
          tester,
        ) async {
          await pumpPage(
            tester,
            initialView: HrPhotosView.permissions,
            size: Size(width, 1600),
            locale: locale,
          );
          states.add(PhotoPermissionsLoaded(permissions: permissions));
          await tester.pump();
          await tester.pump();

          // The toolbar fits at every width since TAS-950.
          expect(tester.takeException(), isNull);
          expectEverythingInsideItsCard(tester);

          // «view photos» sits at the end edge of every card, and a pending
          // card's «cancel» sits right before it (or stacked at the end).
          final l10nNow = AppLocalizations.of(
            tester.element(find.byType(HRPhotosTab)),
          )!;
          final rtl = locale.languageCode == 'ar';
          for (final card
              in find
                  .descendant(
                    of: find.byType(HRPhotosTab),
                    matching: find.byType(Card),
                  )
                  .evaluate()) {
            final cardRect = tester.getRect(find.byWidget(card.widget));
            final view = find.descendant(
              of: find.byWidget(card.widget),
              matching: find.text(l10nNow.hrTabsViewPermissionPhotos),
            );
            final viewRect = tester.getRect(
              find.ancestor(of: view, matching: find.byType(FilledButton)),
            );
            final endGap = rtl
                ? viewRect.left - cardRect.left
                : cardRect.right - viewRect.right;
            expect(endGap, lessThan(24), reason: 'view photos not at the end');
            final cancel = find.descendant(
              of: find.byWidget(card.widget),
              matching: find.text(l10nNow.hrTabsCancelRequest),
            );
            if (cancel.evaluate().isNotEmpty) {
              final cancelRect = tester.getRect(
                find.ancestor(of: cancel, matching: find.byType(TextButton)),
              );
              // Same line: right before «view photos»; stacked: at the end.
              final sameLine =
                  (cancelRect.center.dy - viewRect.center.dy).abs() < 1;
              final cancelEndGap = rtl
                  ? cancelRect.left -
                        (sameLine ? viewRect.right : cardRect.left)
                  : (sameLine ? viewRect.left : cardRect.right) -
                        cancelRect.right;
              expect(cancelEndGap, lessThan(24), reason: 'cancel not at end');
            }
          }

          // «show more» on the 12-branch card makes it taller, still inside.
          final l10n = AppLocalizations.of(
            tester.element(find.byType(HRPhotosTab)),
          )!;
          final more = find.text(l10n.hrTabsShowMoreBranches(12));
          expect(more, findsOneWidget);
          await tester.tap(more);
          await tester.pump();
          expect(tester.takeException(), isNull);
          expectEverythingInsideItsCard(tester);
        });
      }
    }

    // TAS-972: the rules let the requester cancel its own pending request
    // only, so «cancel» shows on the HR's own pending request and not on one
    // requested by someone else (older requests before TAS-910).
    testWidgets(
      'cancel shows only on the HR\'s own pending request (TAS-972)',
      (tester) async {
        await pumpPage(
          tester,
          initialView: HrPhotosView.permissions,
          size: const Size(1440, 1600),
          locale: const Locale('en'),
        );
        final other = PhotoPermission(
          uid: 'p-pending-other',
          organizationUID: 'seed-fake-org',
          companyUID: 'seed-fake-co-alpha',
          companyName: 'Fake Co',
          branchIds: const ['b0'],
          branchNames: const ['Fake Branch'],
          startDate: today,
          endDate: today.add(const Duration(days: 30)),
          status: 'pending',
          requestedBy: 'seed-fake-someone-else',
          createdAt: today,
          updatedAt: today,
          isSupervisorEnabled: true,
        );
        states.add(PhotoPermissionsLoaded(permissions: [other]));
        await tester.pump();
        await tester.pump();
        final l10nNow = AppLocalizations.of(
          tester.element(find.byType(HRPhotosTab)),
        )!;
        expect(find.text(l10nNow.hrTabsCancelRequest), findsNothing);

        states.add(
          PhotoPermissionsLoaded(
            permissions: [perm('p-pending', 'pending', 1)],
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(find.text(l10nNow.hrTabsCancelRequest), findsOneWidget);
      },
    );

    // TAS-1065: a failed cancel is a snackbar in the app language over the
    // list, not an error view that replaces it; a done cancel says the
    // request was cancelled.
    for (final locale in const [Locale('en'), Locale('ar')]) {
      testWidgets(
        'a failed cancel keeps the list, snackbar in ${locale.languageCode} '
        '(TAS-1065)',
        (tester) async {
          await pumpPage(
            tester,
            initialView: HrPhotosView.permissions,
            size: const Size(1440, 1600),
            locale: locale,
          );
          states.add(
            PhotoPermissionsLoaded(
              permissions: [perm('p-pending', 'pending', 1)],
            ),
          );
          await tester.pump();
          await tester.pump();
          final l10n = AppLocalizations.of(
            tester.element(find.byType(HRPhotosTab)),
          )!;
          await tester.tap(find.text(l10n.hrTabsCancelRequest));
          await tester.pumpAndSettle();
          await tester.tap(find.text(l10n.hrTabsConfirmCancel));
          await tester.pumpAndSettle();
          verify(
            () =>
                photoBloc.add(any(that: isA<DeletePhotoPermissionRequested>())),
          ).called(1);

          states.add(
            const PhotoPermissionActionFailure(
              message: 'فشل في حذف إذن التصوير.',
              action: PhotoPermissionActionResult.permissionDeleted,
            ),
          );
          await tester.pump();
          await tester.pump();
          expect(find.text(l10n.ppActionRequestCancelFailed), findsOneWidget);
          expect(find.text('فشل في حذف إذن التصوير.'), findsNothing);
          // The list is still there, no error view with «retry».
          expect(find.text(l10n.hrTabsCancelRequest), findsOneWidget);
          expect(find.text(l10n.retry), findsNothing);
          if (locale.languageCode == 'en') {
            final arabic = RegExp('[\u0600-\u06FF]');
            expect(arabic.hasMatch(l10n.ppActionRequestCancelFailed), isFalse);
          }

          states.add(
            const PhotoPermissionActionSuccess(
              result: PhotoPermissionActionResult.permissionDeleted,
            ),
          );
          await tester.pump();
          await tester.pump();
          expect(find.text(l10n.ppActionRequestCanceled), findsOneWidget);
          expect(find.text(l10n.ppActionPermissionDeleted), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }

    test('same column count as the old 550px grid', () {
      expect(permissionGridColumns(800), 2);
      expect(permissionGridColumns(1100), 2);
      expect(permissionGridColumns(1440), 3);
      expect(permissionGridColumns(2000), 4);
    });
  });

  // TAS-978: a request refused offline is a snackbar over the list in the
  // app language: no spinner, no error view; already-exists still reloads.
  group('request offline keeps the list (TAS-978)', () {
    PhotoPermission perm() {
      final now = DateTime.now();
      return PhotoPermission(
        uid: 'p1',
        organizationUID: 'seed-fake-org',
        companyUID: 'seed-fake-co-alpha',
        companyName: 'Fake Co Alpha',
        branchIds: const ['b1'],
        branchNames: const ['Fake Branch'],
        startDate: now,
        endDate: now.add(const Duration(days: 30)),
        status: 'pending',
        requestedBy: 'seed-fake-hr',
        createdAt: now,
        updatedAt: now,
        isSupervisorEnabled: false,
      );
    }

    Future<void> pumpList(WidgetTester tester, Locale locale) async {
      await pumpPage(
        tester,
        initialView: HrPhotosView.permissions,
        size: const Size(2600, 1400),
        locale: locale,
      );
      states.add(PhotoPermissionsLoaded(permissions: [perm()]));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Fake Co Alpha'), findsWidgets);
    }

    for (final locale in const [Locale('en'), Locale('ar')]) {
      testWidgets('${locale.languageCode}: network failure, list stays', (
        tester,
      ) async {
        await pumpList(tester, locale);
        final l10n = lookupAppLocalizations(locale);

        states.add(PhotoPermissionRequestInProgress());
        await tester.pump();
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.textContaining('Fake Co Alpha'), findsWidgets);

        states.add(
          const PhotoPermissionActionFailure(
            message:
                'لا يوجد اتصال بالإنترنت أو الخادم غير متاح مؤقتاً. يرجى التحقق من الشبكة.',
            action: PhotoPermissionActionResult.requested,
            unreachable: ServerUnreachableReason.network,
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(find.textContaining('Fake Co Alpha'), findsWidgets);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text(l10n.retry), findsNothing);
        expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
        final snack = find.descendant(
          of: find.byType(SnackBar),
          matching: find.text(l10n.serverUnreachableNetwork),
        );
        expect(snack, findsOneWidget);
        // Only the snackbar shows the text (no error view repeating it).
        expect(find.text(l10n.serverUnreachableNetwork), findsOneWidget);
        if (locale.languageCode == 'en') {
          expect(
            RegExp('[\u0600-\u06FF]').hasMatch(l10n.serverUnreachableNetwork),
            isFalse,
          );
        } else {
          expect(
            l10n.serverUnreachableNetwork,
            'لا يوجد اتصال بالإنترنت أو الخادم غير متاح مؤقتاً. يرجى التحقق من الشبكة.',
          );
        }
      });
    }

    testWidgets('already exists: snackbar and a reload of the list', (
      tester,
    ) async {
      await pumpList(tester, const Locale('ar'));
      clearInteractions(photoBloc);
      states.add(PhotoPermissionRequestInProgress());
      states.add(
        const PhotoPermissionError(
          message: kPhotoPermissionExistsCode,
          alreadyExists: true,
        ),
      );
      await tester.pump();
      await tester.pump();
      final l10n = lookupAppLocalizations(const Locale('ar'));
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text(l10n.hrTabsPhotoPermissionExists),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Fake Co Alpha'), findsWidgets);
      verify(
        () => photoBloc.add(any(that: isA<LoadPermissionsRequested>())),
      ).called(1);
    });
  });
}

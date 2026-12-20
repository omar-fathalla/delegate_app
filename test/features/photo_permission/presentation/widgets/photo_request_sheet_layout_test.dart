// TAS-856: the photo permission request sheets (supervisor and HR) on a
// 360dp phone in English with a long chain name and large text: the title
// wraps and the close button stays, the branch count always shows (the
// chain name moved to the line under it), the supervisor sheet lists the
// branch names, and the submit button is short, centred and in onPrimary.
// Also the branch label on the cards follows the permission status, and the
// «request sent» text no longer names the marketing team.
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_photos_tab.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/supervisor_permissions_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _MockPhotoBloc
    extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

const _longChain = 'TAS-758 Test Chain (dev) Duty Free Arrivals and Departures';

Delegate _person(UserRole role) => Delegate(
  uid: 'seed-fake-tas758-sup',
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
  organizationUID: 'seed-fake-t3',
  organizationName: _longChain,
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

/// Real fonts, so widths are what a phone draws (the test font is 1em per
/// glyph).
Future<void> _fonts() async {
  final cairo = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/fonts/Cairo/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo/Cairo-Bold.ttf'));
  await cairo.load();
  final mi = FontLoader('MaterialIcons')
    ..addFont(
      Future.value(
        ByteData.sublistView(
          File(
            '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytesSync(),
        ),
      ),
    );
  await mi.load();
}

void main() {
  late _MockPhotoBloc bloc;

  setUpAll(_fonts);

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
    double textScale = 2.0,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final t = AppTheme.lightTheme();
    Future<ChainBranches> load(String _) async => ChainBranches([
      _b('z1', 'T3 Arrivals Hall'),
      _b('z2', 'T3 Departures'),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        theme: t.copyWith(textTheme: t.textTheme.apply(fontFamily: 'Cairo')),
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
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
                      supervisorDelegate: _person(UserRole.admin),
                      parentContext: context,
                      loadBranches: load,
                    ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  void expectOnScreen(WidgetTester tester, Finder f, String what) {
    expect(f, findsOneWidget, reason: what);
    final r = tester.getRect(f);
    expect(r.left >= 0 && r.right <= 360, isTrue, reason: '$what at $r');
  }

  int lineCount(WidgetTester tester, Finder text) {
    final p = tester.renderObject<RenderParagraph>(text);
    final painter = TextPainter(
      text: p.text,
      textDirection: p.textDirection,
      textScaler: p.textScaler,
    )..layout(maxWidth: p.size.width);
    return painter.computeLineMetrics().length;
  }

  for (final hr in [false, true]) {
    final who = hr ? 'HR' : 'supervisor';

    testWidgets('$who sheet, 360dp, English, text 200%: no overflow, count '
        'and close button show, button one line in onPrimary', (tester) async {
      await pumpSheet(tester, hr: hr);
      expect(tester.takeException(), isNull);

      // The count, not the chain name, is in the chip.
      expectOnScreen(
        tester,
        find.byKey(const ValueKey('photo_request_branch_count')),
        'count chip',
      );
      expect(find.text('2 branches'), findsOneWidget);
      expect(find.textContaining('$_longChain branches'), findsNothing);

      if (!hr) {
        expectOnScreen(tester, find.byTooltip('Close'), 'close button');
        // The branch names are listed under the count.
        await tester.tap(find.text('Requested branches (2)'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('T3 Arrivals Hall, T3 Departures'), findsOneWidget);
      }

      final label = find.descendant(
        of: find.byKey(const ValueKey('photo_request_submit')),
        matching: find.text('Submit for approval'),
      );
      expectOnScreen(tester, label, 'submit label');
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('photo_request_submit')),
            )
            .onPressed,
        isNotNull,
      );
      expect(lineCount(tester, label), 1);
      final p = tester.renderObject<RenderParagraph>(label);
      final scheme = Theme.of(tester.element(label)).colorScheme;
      expect(p.text.style?.color, scheme.onPrimary);
      expect(p.textAlign, TextAlign.center);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$who sheet in Arabic keeps the Arabic texts', (tester) async {
      await pumpSheet(tester, hr: hr, locale: const Locale('ar'));
      expect(find.text('فرعين'), findsOneWidget);
      expect(find.text('إرسال الطلب للاعتماد'), findsOneWidget);
    });
  }

  group('ExpandableBranchText follows the permission status', () {
    Future<void> pump(
      WidgetTester tester,
      List<String> names, {
      String? status,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ExpandableBranchText(branchNames: names, status: status),
          ),
        ),
      );
    }

    testWidgets('no status keeps «Approved» (old callers)', (tester) async {
      await pump(tester, ['A', 'B']);
      expect(find.text('Approved branches (2)'), findsOneWidget);
    });
    testWidgets('approved', (tester) async {
      await pump(tester, ['A'], status: 'approved');
      expect(find.text('Approved branches (1)'), findsOneWidget);
    });
    for (final s in [
      'pending',
      'Pending',
      'rejected',
      ' rejected ',
      'cancelled',
    ]) {
      testWidgets(s, (tester) async {
        await pump(tester, ['A', 'B'], status: s);
        expect(find.text('Requested branches (2)'), findsOneWidget);
        expect(find.textContaining('Approved'), findsNothing);
      });
    }
    testWidgets('pending with no branches', (tester) async {
      await pump(tester, const [], status: 'pending');
      expect(find.text('No requested branches'), findsOneWidget);
    });
    testWidgets('approved with no branches', (tester) async {
      await pump(tester, const [], status: 'approved');
      expect(find.text('No approved branches'), findsOneWidget);
    });
  });

  test('«request sent» no longer names the marketing team', () {
    final en = lookupAppLocalizations(const Locale('en')).photoReqSent;
    final ar = lookupAppLocalizations(const Locale('ar')).photoReqSent;
    expect(en.toLowerCase(), isNot(contains('marketing')));
    expect(ar, isNot(contains('التسويق')));
    expect(en, 'Your photo permission request was sent for approval.');
    expect(ar, 'اتبعت طلب إذن التصوير للموافقة');
  });
}

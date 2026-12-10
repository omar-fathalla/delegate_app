// TAS-397: «الفرع مكانه غلط؟». Typed geofence refusal, the delegate's
// report (branch picked by the delegate, nearest only a suggestion), the
// snackbar action in both refusal paths, and the reviewer screen by role.
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_server_api.dart';
import 'package:delegate_app/features/branch_reports/data/branch_location_report_repository.dart';
import 'package:delegate_app/features/branch_reports/domain/branch_location_report.dart';
import 'package:delegate_app/features/branch_reports/presentation/branch_location_reports_screen.dart';
import 'package:delegate_app/features/branch_reports/presentation/report_branch_location_sheet.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

const _org = 'seed-fake-tas397-org';
const _co = 'seed-fake-tas397-co';

Delegate _person(
  String uid, {
  UserRole role = UserRole.delegate,
  String company = _co,
  DelegatePosition position = DelegatePosition.promoter,
}) => Delegate(
  uid: uid,
  firstName: 'تجربة',
  middleName: '',
  lastName: uid,
  fullName: 'تجربة $uid',
  nationalityID: '__phone_auth__:0100000$uid',
  motherName: '',
  city: 'القاهرة',
  phoneNumber: '0100000$uid',
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1995),
  organizationUID: _org,
  organizationName: 'سلسلة تجريبية',
  companyUID: company,
  companyName: 'شركة تجريبية',
  status: DelegateStatus.active,
  delegatePublicId: 'DEL-$uid',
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

// Branch A is stored 4.2 km away (its position is wrong, as in TAS-343);
// branch B is stored close to the delegate, but it is not where they stand.
const _branchA = Branch(
  id: 'br-a',
  branchName: 'فرع أ',
  latitude: 30.0800,
  longitude: 31.2357,
  geofenceRadius: 100,
  organizationUID: _org,
);
const _branchB = Branch(
  id: 'br-b',
  branchName: 'فرع ب',
  latitude: 30.0446,
  longitude: 31.2360,
  geofenceRadius: 100,
  organizationUID: _org,
);
const _at = ReportPosition(lat: 30.0444, lng: 31.2357, accuracy: 12);

// Arabic by default, as the app ships; `en` for the TAS-769 checks.
Widget _app(Widget child, {Locale locale = const Locale('ar')}) => MaterialApp(
  locale: locale,
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

/// A repository whose submit always fails with [error].
class _FailingRepository extends BranchLocationReportRepository {
  _FailingRepository(this.error) : super(firestore: FakeFirebaseFirestore());
  final BranchReportError error;
  @override
  Future<void> submit(NewBranchLocationReport r) async =>
      throw BranchReportException(error);
}

void main() {
  group('GeofenceOutsideFailure', () {
    test('is still a ServerFailure with the same message', () {
      const f = GeofenceOutsideFailure('أنت خارج نطاق الفرع (300 متر).');
      expect(f, isA<ServerFailure>());
      expect(f.message, 'أنت خارج نطاق الفرع (300 متر).');
    });

    test('the server refusal outside_branch maps to it; others do not', () {
      final e = attendanceServerError('failed-precondition', {
        'reason': 'outside_branch',
        'message': 'إنت برّه نطاق الفرع (420 متر). المسموح 150 متر.',
        'distanceMeters': 420,
        'allowedMeters': 150,
      }, null);
      expect(e, isA<GeofenceOutsideFailure>());
      final g = e as GeofenceOutsideFailure;
      expect(g.distanceMeters, 420);
      expect(g.allowedMeters, 150);
      expect(g.message, contains('420'));

      final other = attendanceServerError('failed-precondition', {
        'reason': 'same_branch_today',
        'message': 'سجّلت حضور هنا النهارده.',
      }, null);
      expect(other, isA<ServerFailure>());
      expect(other, isNot(isA<GeofenceOutsideFailure>()));
    });
  });

  group('report model', () {
    test(
      'id is {delegateId}_{branchId}; only the delegate fields, status open',
      () {
        final r = buildBranchReport(
          delegate: _person('d1'),
          branch: _branchA,
          at: _at,
          note: '  أنا جوه الفرع  ',
        );
        expect(r.id, 'd1_br-a');
        final f = r.toFields();
        expect(f['status'], 'open');
        expect(f['companyUID'], _co);
        expect(f['organizationUID'], _org);
        expect(f['note'], 'أنا جوه الفرع');
        expect(f['distanceMeters'], greaterThan(3500));
        expect(
          f.keys.toSet().difference({
            'delegateId',
            'delegateName',
            'companyUID',
            'organizationUID',
            'branchId',
            'branchName',
            'branchLat',
            'branchLng',
            'branchRadius',
            'lat',
            'lng',
            'accuracy',
            'isMocked',
            'distanceMeters',
            'note',
            'status',
          }),
          isEmpty,
        );
      },
    );

    test('the suggestion is listed first, then by distance', () {
      final ordered = orderBranchesForReport(
        [_branchA, _branchB],
        _at,
        suggestedBranchId: 'br-a',
      );
      expect(ordered.map((b) => b.id), ['br-a', 'br-b']);
      expect(
        orderBranchesForReport([_branchA, _branchB], _at).map((b) => b.id),
        ['br-b', 'br-a'],
      );
    });

    test('reviewers by role: company supervisor yes, HR and delegates no', () {
      expect(
        BranchReportViewer.of(_person('s', role: UserRole.admin)),
        BranchReportViewer.companySupervisor,
      );
      expect(
        BranchReportViewer.of(_person('o', role: UserRole.organizationAdmin)),
        BranchReportViewer.chainAdmin,
      );
      expect(
        BranchReportViewer.of(_person('a', role: UserRole.superAdmin)),
        BranchReportViewer.superAdmin,
      );
      expect(
        BranchReportViewer.of(_person('t', role: UserRole.technicalSupport)),
        BranchReportViewer.globalStaff,
      );
      expect(
        BranchReportViewer.of(_person('h', role: UserRole.hr)),
        BranchReportViewer.none,
      );
      expect(
        BranchReportViewer.of(
          _person('ds', position: DelegatePosition.supervisor),
        ),
        BranchReportViewer.none,
        reason: 'a delegate with position supervisor reviews nothing',
      );
    });
  });

  group('the delegate picks the branch', () {
    testWidgets('nearest is only a suggestion; the chosen branch is sent', (
      tester,
    ) async {
      final db = FakeFirebaseFirestore();
      await tester.pumpWidget(
        _app(
          ReportBranchLocationSheet(
            delegate: _person('d1'),
            branches: const [_branchA, _branchB],
            at: _at,
            suggestedBranchId: 'br-b',
            repository: BranchLocationReportRepository(firestore: db),
          ),
        ),
      );
      expect(find.textContaining('الأقرب ليك'), findsOneWidget);

      // Nothing chosen yet: no report.
      await tester.tap(find.byKey(const ValueKey('branch_report_send')));
      await tester.pump();
      expect(find.text('اختار الفرع الأول'), findsOneWidget);
      expect(
        (await db.collection(kBranchLocationReportsCollection).get()).size,
        0,
      );

      // The delegate stands in A (stored far away), not the suggested B.
      await tester.tap(find.byKey(const ValueKey('branch_report_option_br-a')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('branch_report_send')));
      await tester.pumpAndSettle();

      final doc = await db
          .collection(kBranchLocationReportsCollection)
          .doc('d1_br-a')
          .get();
      expect(doc.exists, isTrue);
      expect(doc.get('branchId'), 'br-a');
      expect(doc.get('status'), 'open');
      // The branch itself is untouched (no branch write anywhere).
      expect((await db.collection('branches').get()).size, 0);
    });
  });

  group('«الفرع مكانه غلط؟» on the refusal snackbar', () {
    testWidgets('with a report target the action shows and opens it', (
      tester,
    ) async {
      var opened = 0;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (c) => TextButton(
              onPressed: () => showGeofenceRefusalSnackBar(
                c,
                'أنت خارج نطاق الفرع (4200 متر).',
                onReport: () => opened++,
              ),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pump();
      // Let the snackbar finish sliding in before tapping its action.
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('الفرع مكانه غلط؟'), findsOneWidget);
      await tester.tap(find.text('الفرع مكانه غلط؟'));
      await tester.pump();
      expect(opened, 1);
    });

    testWidgets('without one (staff, view only) the plain message stays', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (c) => TextButton(
              onPressed: () =>
                  showGeofenceRefusalSnackBar(c, 'أنت خارج نطاق الفرع.'),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pump();
      expect(find.text('أنت خارج نطاق الفرع.'), findsOneWidget);
      expect(find.text('الفرع مكانه غلط؟'), findsNothing);
    });

    test('both refusal paths of the attendance screen use it', () {
      final src = File(
        'lib/features/attendance/presentation/pages/attendance_screen.dart',
      ).readAsStringSync();
      // The screen's own geofence block and the bloc's AttendanceError.
      expect(
        RegExp(r'_showOutsideGeofence\(parentContext, message\)').hasMatch(src),
        isTrue,
      );
      expect(
        RegExp(
          r'state\.outsideGeofence[\s\S]{0,80}_showOutsideGeofence',
        ).hasMatch(src),
        isTrue,
      );
      expect(src, contains('showGeofenceRefusalSnackBar('));
    });
  });

  group('the report flow follows the app language (TAS-769)', () {
    // Every text of the sheet, per language. Arabic is the text the sheet
    // had before TAS-769, letter for letter.
    const texts = {
      'ar': (
        action: 'الفرع مكانه غلط؟',
        intro:
            'اختار الفرع اللي إنت واقف فيه دلوقتي. المشرف هيراجع البلاغ، '
            'ومكان الفرع مش هيتغير غير بعد ما يتراجع.',
        mocked: 'موقعك جاي من برنامج تغيير مكان، والمشرف هيشوف ده.',
        nearest: 'الأقرب ليك',
        km: 'كم',
        meters: 'متر',
        distanceTail: 'حسب السيستم',
        noteLabel: 'ملاحظة (اختياري)',
        noteHint: 'مثلاً: أنا واقف قدام باب الفرع',
        send: 'ابعت البلاغ',
        choose: 'اختار الفرع الأول',
        sent: 'البلاغ اتبعت للمشرف',
        alreadyOpen: 'عندك بلاغ مفتوح عن الفرع ده. استنى رد المشرف.',
        failed: 'البلاغ ماتبعتش. اتأكد من النت وجرّب تاني.',
      ),
      'en': (
        action: 'Wrong branch location?',
        intro:
            "Choose the branch you're standing in now. Your supervisor will "
            "review the report, and the branch location won't change until "
            "it's reviewed.",
        mocked:
            'Your location comes from a location-changing app, and your '
            'supervisor will see that.',
        nearest: 'Nearest to you',
        km: 'km',
        meters: 'm',
        distanceTail: 'away, per the system',
        noteLabel: 'Note (optional)',
        noteHint: "e.g. I'm standing at the branch entrance",
        send: 'Send report',
        choose: 'Choose the branch first',
        sent: 'Report sent to your supervisor',
        alreadyOpen:
            'You already have an open report for this branch. Wait for '
            "your supervisor's reply.",
        failed:
            "The report wasn't sent. Check your internet connection and try "
            'again.',
      ),
    };

    for (final lang in texts.keys) {
      final t = texts[lang]!;
      final locale = Locale(lang);

      testWidgets('[$lang] snackbar action, sheet, distance and sent', (
        tester,
      ) async {
        // The sheet opens at half the screen: tall enough for all of it.
        tester.view.physicalSize = const Size(800, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final db = FakeFirebaseFirestore();
        await tester.pumpWidget(
          _app(
            Builder(
              builder: (c) => TextButton(
                onPressed: () => showGeofenceRefusalSnackBar(
                  c,
                  'refused',
                  onReport: () => showReportBranchLocationSheet(
                    context: c,
                    delegate: _person('d1'),
                    branches: const [_branchA, _branchB],
                    at: const ReportPosition(
                      lat: 30.0444,
                      lng: 31.2357,
                      isMocked: true,
                    ),
                    suggestedBranchId: 'br-b',
                    repository: BranchLocationReportRepository(firestore: db),
                  ),
                ),
                child: const Text('go'),
              ),
            ),
            locale: locale,
          ),
        );
        await tester.tap(find.text('go'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(t.action), findsOneWidget);
        await tester.tap(find.text(t.action));
        await tester.pumpAndSettle();

        // Title (same words as the action), intro, mocked warning.
        expect(find.text(t.action), findsWidgets);
        expect(find.text(t.intro), findsOneWidget);
        expect(find.text(t.mocked), findsOneWidget);
        // A is ~4 km away, B a few metres: both units, both in the line.
        final subtitles = tester
            .widgetList<RadioListTile<String>>(
              find.byType(RadioListTile<String>),
            )
            .map((r) => (r.subtitle! as Text).data!)
            .toList();
        expect(subtitles, hasLength(2));
        expect(subtitles[0], startsWith('${t.nearest} · '));
        expect(subtitles[0], contains(' ${t.meters}'));
        expect(subtitles[1], contains(' ${t.km}'));
        for (final s in subtitles) {
          expect(s, contains(t.distanceTail));
          // The number stays left to right inside the line.
          expect(s, contains('\u2066'));
        }
        expect(find.text(t.noteLabel), findsOneWidget);
        expect(find.text(t.send), findsOneWidget);
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.decoration!.hintText, t.noteHint);

        await tester.tap(find.byKey(const ValueKey('branch_report_send')));
        await tester.pump();
        expect(find.text(t.choose), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('branch_report_option_br-a')),
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('branch_report_send')));
        await tester.pumpAndSettle();
        expect(find.text(t.sent), findsOneWidget);
      });

      for (final error in BranchReportError.values) {
        testWidgets('[$lang] the ${error.name} error is shown in $lang', (
          tester,
        ) async {
          await tester.pumpWidget(
            _app(
              ReportBranchLocationSheet(
                delegate: _person('d1'),
                branches: const [_branchA],
                at: _at,
                repository: _FailingRepository(error),
              ),
              locale: locale,
            ),
          );
          await tester.tap(
            find.byKey(const ValueKey('branch_report_option_br-a')),
          );
          await tester.pump();
          await tester.tap(find.byKey(const ValueKey('branch_report_send')));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<Text>(find.byKey(const ValueKey('branch_report_error')))
                .data,
            switch (error) {
              BranchReportError.alreadyOpen => t.alreadyOpen,
              BranchReportError.failed => t.failed,
            },
          );
        });
      }
    }
  });

  group('reviewer screen', () {
    Future<FakeFirebaseFirestore> seeded(String status) async {
      final db = FakeFirebaseFirestore();
      await db.collection(kBranchLocationReportsCollection).doc('d1_br-a').set({
        ...buildBranchReport(
          delegate: _person('d1'),
          branch: _branchA,
          at: _at,
        ).toFields(),
        'status': status,
        'createdAt': DateTime(2026, 11, 28, 9),
      });
      return db;
    }

    testWidgets('company supervisor forwards an open report', (tester) async {
      final db = await seeded('open');
      final sup = _person('sup', role: UserRole.admin);
      await tester.pumpWidget(
        _app(
          BranchLocationReportsScreen(
            viewer: sup,
            showAppBar: false,
            repository: BranchLocationReportRepository(firestore: db),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('فرع أ'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('branch_report_forward_d1_br-a')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(BranchReportsScreenTexts.forward).last);
      await tester.pumpAndSettle();
      final doc = await db
          .collection(kBranchLocationReportsCollection)
          .doc('d1_br-a')
          .get();
      expect(doc.get('status'), 'forwarded');
      expect(doc.get('reviewedBy'), 'sup');
    });

    testWidgets('rejecting needs a reason', (tester) async {
      final db = await seeded('open');
      await tester.pumpWidget(
        _app(
          BranchLocationReportsScreen(
            viewer: _person('sup', role: UserRole.admin),
            showAppBar: false,
            repository: BranchLocationReportRepository(firestore: db),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('branch_report_reject_d1_br-a')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('branch_report_reject_confirm')),
      );
      await tester.pump();
      expect(
        find.text(BranchReportsScreenTexts.rejectReasonRequired),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('branch_report_reject_reason')),
        'مكان الفرع صح',
      );
      await tester.tap(
        find.byKey(const ValueKey('branch_report_reject_confirm')),
      );
      await tester.pumpAndSettle();
      final doc = await db
          .collection(kBranchLocationReportsCollection)
          .doc('d1_br-a')
          .get();
      expect(doc.get('status'), 'rejected');
      expect(doc.get('rejectReason'), 'مكان الفرع صح');
    });

    testWidgets(
      'super admin (TAS-428) sees an open report of any company and forwards it',
      (tester) async {
        final db = await seeded('open');
        await tester.pumpWidget(
          _app(
            BranchLocationReportsScreen(
              viewer: _person('sa', role: UserRole.superAdmin, company: ''),
              showAppBar: false,
              repository: BranchLocationReportRepository(firestore: db),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('فرع أ'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('branch_report_reject_d1_br-a')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('branch_report_forward_d1_br-a')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(BranchReportsScreenTexts.forward).last);
        await tester.pumpAndSettle();
        final doc = await db
            .collection(kBranchLocationReportsCollection)
            .doc('d1_br-a')
            .get();
        expect(doc.get('status'), 'forwarded');
        expect(doc.get('reviewedBy'), 'sa');
        // Still listed (forwarded), now with the close actions.
        expect(
          find.byKey(const ValueKey('branch_report_fixed_d1_br-a')),
          findsOneWidget,
        );
      },
    );

    testWidgets('technical support sees no open report (forwarded only)', (
      tester,
    ) async {
      final db = await seeded('open');
      await tester.pumpWidget(
        _app(
          BranchLocationReportsScreen(
            viewer: _person('ts', role: UserRole.technicalSupport, company: ''),
            showAppBar: false,
            repository: BranchLocationReportRepository(firestore: db),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('فرع أ'), findsNothing);
    });

    testWidgets('chain admin closes a forwarded report as fixed', (
      tester,
    ) async {
      final db = await seeded('forwarded');
      await tester.pumpWidget(
        _app(
          BranchLocationReportsScreen(
            viewer: _person(
              'oa',
              role: UserRole.organizationAdmin,
              company: '',
            ),
            showAppBar: false,
            repository: BranchLocationReportRepository(firestore: db),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('branch_report_forward_d1_br-a')),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const ValueKey('branch_report_fixed_d1_br-a')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(BranchReportsScreenTexts.fixed).last);
      await tester.pumpAndSettle();
      final doc = await db
          .collection(kBranchLocationReportsCollection)
          .doc('d1_br-a')
          .get();
      expect(doc.get('status'), 'fixed');
      expect(doc.get('fixedBy'), 'oa');
    });

    testWidgets('another company\'s supervisor sees nothing; HR is refused', (
      tester,
    ) async {
      final db = await seeded('open');
      await tester.pumpWidget(
        _app(
          BranchLocationReportsScreen(
            viewer: _person('sup2', role: UserRole.admin, company: 'other-co'),
            showAppBar: false,
            repository: BranchLocationReportRepository(firestore: db),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('فرع أ'), findsNothing);
      expect(
        find.text(BranchReportsScreenTexts.emptySupervisor),
        findsOneWidget,
      );

      await tester.pumpWidget(
        _app(
          BranchLocationReportsScreen(
            viewer: _person('hr', role: UserRole.hr),
            showAppBar: false,
            repository: BranchLocationReportRepository(firestore: db),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(BranchReportsScreenTexts.noPermission), findsOneWidget);
    });
  });
}

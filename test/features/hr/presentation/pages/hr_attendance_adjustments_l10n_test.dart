// TAS-955: the attendance adjustments log shows a missing branch (null, ''
// or the stored «غير محدد» placeholder) in the app language, in the table,
// the mobile list, the details dialog, the CSV and the search. A missing
// delegate / admin name follows the app language too. Stored values are
// never changed. Fake data only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/widgets/branch_name_label.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_attendance_adjustments_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));

final _hr = Delegate(
  uid: 'fake-tas955-hr',
  firstName: 'Fake',
  middleName: '',
  lastName: 'HR',
  fullName: 'Fake HR',
  nationalityID: '29000000000955',
  motherName: '',
  city: 'Cairo',
  phoneNumber: '01000000955',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: 'o-fake',
  organizationName: 'Fake Chain',
  companyUID: 'co-tas955',
  companyName: 'Fake Company',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'test',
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

/// Three adjustments without a real branch: field missing, '' and the
/// stored Arabic placeholder.
Future<FakeFirebaseFirestore> _store() async {
  final fs = FakeFirebaseFirestore();
  final logs = fs.collection(kAttendanceAdjustmentLogsCollection);
  Map<String, dynamic> doc(String name, int day) {
    final at = Timestamp.fromDate(DateTime(2026, 11, day, 10));
    return {
      'companyUID': 'co-tas955',
      'delegateUID': 'fake-tas955-$day',
      'delegateName': name,
      'adjustedByName': 'Fake HR',
      'sessionDate': at,
      'originalCheckInTime': at,
      'newCheckInTime': at,
      'adjustedAt': at,
      'reason': 'Fake reason',
    };
  }

  await logs.doc('tas955-null').set(doc('Fake Delegate Null', 1));
  await logs.doc('tas955-empty').set({
    ...doc('Fake Delegate Empty', 2),
    'branchName': '',
  });
  await logs.doc('tas955-placeholder').set({
    ...doc('Fake Delegate Placeholder', 3),
    'branchName': kUnspecifiedBranchPlaceholder,
  });
  return fs;
}

AttendanceAdjustmentRecord _record({
  String branchName = '',
  String delegateName = 'Fake Delegate',
  String adjustedByName = 'Fake HR',
}) {
  final at = DateTime(2026, 11, 2, 10);
  return AttendanceAdjustmentRecord(
    id: 'r',
    companyUID: 'co-tas955',
    organizationUID: 'o-fake',
    delegateUID: 'd',
    delegateName: delegateName,
    delegatePhone: '01000000001',
    delegateRole: 'delegate',
    branchName: branchName,
    attendanceSessionId: 's',
    sessionDate: at,
    originalCheckInTime: at,
    newCheckInTime: at,
    wasCheckInModified: true,
    wasCheckOutModified: false,
    isNewCheckOutCreated: false,
    adjustedByUID: 'hr',
    adjustedByName: adjustedByName,
    adjustedByRole: 'HR',
    reason: 'Fake reason',
    adjustedAt: at,
  );
}

Future<void> _pump(WidgetTester t, Locale locale, Size size) async {
  WebRuntimePolicy.debugIsWebOverride = true;
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final fs = await _store();
  HRAttendanceAdjustmentsScreen.debugFirestore = () => fs;
  await t.pumpWidget(
    MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: HRAttendanceAdjustmentsScreen(hrDelegate: _hr, showAppBar: false),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });

  tearDown(() {
    HRAttendanceAdjustmentsScreen.debugFirestore = null;
    WebRuntimePolicy.debugReset();
  });

  group('branchDisplayText', () {
    test('empty, blank and the placeholder show the localized text', () {
      for (final raw in [null, '', '   ', kUnspecifiedBranchPlaceholder]) {
        expect(branchDisplayText(_en, raw), 'Unspecified', reason: '$raw');
        expect(branchDisplayText(_ar, raw), 'غير محدد', reason: '$raw');
      }
    });

    test('a real branch name is returned as stored', () {
      expect(branchDisplayText(_en, 'فرع مدينة نصر'), 'فرع مدينة نصر');
      expect(branchDisplayText(_ar, 'Fake Branch'), 'Fake Branch');
    });
  });

  group('AttendanceAdjustmentRecord', () {
    test(
      'fromFirestore keeps the stored values (no Arabic defaults)',
      () async {
        final fs = await _store();
        final snap = await fs
            .collection(kAttendanceAdjustmentLogsCollection)
            .doc('tas955-null')
            .get();
        final r = AttendanceAdjustmentRecord.fromFirestore(snap);
        expect(r.branchName, '');
        expect(r.branchText(_en), 'Unspecified');

        await fs
            .collection(kAttendanceAdjustmentLogsCollection)
            .doc('bare')
            .set({'companyUID': 'co-tas955'});
        final bare = AttendanceAdjustmentRecord.fromFirestore(
          await fs
              .collection(kAttendanceAdjustmentLogsCollection)
              .doc('bare')
              .get(),
        );
        expect(bare.delegateName, '');
        expect(bare.adjustedByName, '');
        expect(bare.delegateNameText(_en), 'Unknown');
        expect(bare.delegateNameText(_ar), 'غير معروف');
        expect(bare.adjustedByNameText(_en), 'HR officer');
        expect(bare.adjustedByNameText(_ar), 'مسؤول الموارد البشرية');
      },
    );

    test('search «Unspecified» finds every record without a branch', () {
      for (final raw in ['', kUnspecifiedBranchPlaceholder]) {
        final r = _record(branchName: raw);
        expect(r.matchesSearch('Unspecified', _en), isTrue, reason: raw);
        expect(r.matchesSearch('unspecified', _en), isTrue, reason: raw);
        expect(r.matchesSearch('غير محدد', _ar), isTrue, reason: raw);
      }
      final real = _record(branchName: 'Fake Branch');
      expect(real.matchesSearch('Unspecified', _en), isFalse);
      expect(real.matchesSearch('fake branch', _en), isTrue);
      // The stored placeholder still matches its raw Arabic in English.
      expect(
        _record(
          branchName: kUnspecifiedBranchPlaceholder,
        ).matchesSearch('غير محدد', _en),
        isTrue,
      );
    });

    test('CSV writes the branch, delegate and admin in the app language', () {
      final records = [
        _record(branchName: ''),
        _record(branchName: kUnspecifiedBranchPlaceholder),
        _record(
          branchName: 'Fake Branch',
          delegateName: '',
          adjustedByName: '',
        ),
      ];
      String csv(AppLocalizations l10n, String lang) =>
          buildAttendanceAdjustmentsCsv(
            records: records,
            l10n: l10n,
            languageCode: lang,
            companyName: 'Fake Company',
            now: DateTime(2026, 12, 20, 9),
          );

      final en = csv(_en, 'en');
      final enRows = en.trim().split('\n').skip(6).toList();
      expect(enRows, hasLength(3));
      expect(enRows[0], contains(',"Unspecified",'));
      expect(enRows[1], contains(',"Unspecified",'));
      expect(enRows[2], contains(',"Fake Branch",'));
      expect(enRows[2], contains('"2026/11/02","Unknown",'));
      expect(enRows[2], contains(',"HR officer",'));
      expect(RegExp(r'[\u0600-\u06FF]').hasMatch(en), isFalse);

      final ar = csv(_ar, 'ar');
      final arRows = ar.trim().split('\n').skip(6).toList();
      expect(arRows[0], contains(',"غير محدد",'));
      expect(arRows[1], contains(',"غير محدد",'));
      expect(arRows[2], contains('"2026/11/02","غير معروف",'));
      expect(arRows[2], contains(',"مسؤول الموارد البشرية",'));
    });
  });

  group('screen', () {
    for (final (locale, unspecified) in [
      (const Locale('en'), 'Unspecified'),
      (const Locale('ar'), 'غير محدد'),
    ]) {
      final lang = locale.languageCode;

      testWidgets('$lang desktop table and details dialog', (t) async {
        // Wide enough for the test font in the English time cells.
        await _pump(t, locale, const Size(1920, 1080));
        expect(find.text('Fake Delegate Null'), findsOneWidget);
        // The table's branch cell for all three records.
        expect(find.text(unspecified), findsNWidgets(3));
        if (lang == 'en') {
          expect(find.text(kUnspecifiedBranchPlaceholder), findsNothing);
        }

        final details = lang == 'en'
            ? _en.hrLeaveAdjViewDetails
            : _ar.hrLeaveAdjViewDetails;
        await t.tap(find.byTooltip(details).first);
        await t.pumpAndSettle();
        final dialog = find.byType(Dialog);
        expect(dialog, findsOneWidget);
        expect(
          find.descendant(
            of: dialog,
            matching: find.textContaining('• $unspecified'),
          ),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
      });

      testWidgets('$lang mobile list', (t) async {
        await _pump(t, locale, const Size(400, 2400));
        expect(find.textContaining('$unspecified •'), findsNWidgets(3));
        if (lang == 'en') {
          expect(
            find.textContaining(kUnspecifiedBranchPlaceholder),
            findsNothing,
          );
        }
        await t.tap(find.text('Fake Delegate Placeholder'));
        await t.pumpAndSettle();
        expect(
          find.text('Fake Delegate Placeholder • $unspecified'),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
      });
    }
  });
}

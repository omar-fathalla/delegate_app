// TAS-120: «سجل الحضور التفصيلي» must query attendance scoped to the HR
// user's company (the rules reject an unscoped delegateId/userId query for
// company staff), and a failed load shows a clear Arabic message, never the
// raw Firebase text. Fake data only.
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/attendance/data/attendance_viewer_scope.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_delegate_attendance_detail_screen.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_empty_state.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Delegate _person(
  String uid,
  String company, {
  UserRole role = UserRole.delegate,
}) => Delegate(
  uid: uid,
  firstName: 'تجريبي',
  middleName: '',
  lastName: '',
  fullName: 'مندوب تجريبي',
  nationalityID: '29000000000099',
  motherName: '',
  city: 'القاهرة',
  phoneNumber: '01000000099',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1995),
  organizationUID: 'o-fake',
  organizationName: 'سلسلة تجريبية',
  companyUID: company,
  companyName: 'شركة تجريبية',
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
  role: role,
);

/// Every read fails the way the rules reject an unprovable query.
class _DeniedFirestore extends FakeFirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Missing or insufficient permissions.',
      );
}

/// `organizationUID` queries are refused at `get()`, like the rules do;
/// the rest are real (TAS-980 review).
class _LegacyDeniedFirestore extends FakeFirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _LegacyDeniedCollection(super.collection(path));

  CollectionReference<Map<String, dynamic>> real(String path) =>
      super.collection(path);
}

class _LegacyDeniedCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _LegacyDeniedCollection(this._inner);
  final CollectionReference<Map<String, dynamic>> _inner;

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => field == 'organizationUID'
      ? _DeniedQuery()
      : _inner.where(field, isEqualTo: isEqualTo);
}

class _DeniedQuery extends Fake implements Query<Map<String, dynamic>> {
  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => this;

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      Future.error(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    // Real glyph widths (the default test font is much wider for Arabic).
    final cairo = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo/Cairo-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Cairo/Cairo-Bold.ttf'));
    await cairo.load();
  });

  setUp(() {
    // TAS-980: the screen reads the signed-in viewer's scope; HR of co-alpha
    // unless a test says otherwise.
    HRDelegateAttendanceDetailScreen.debugViewerScope = () async =>
        const AttendanceViewerScope.company('co-alpha');
  });

  tearDown(() {
    HRDelegateAttendanceDetailScreen.debugFirestore = null;
    HRDelegateAttendanceDetailScreen.debugViewerScope = null;
    WebRuntimePolicy.debugReset();
  });

  test(
    'query is scoped to the HR company (delegateId and legacy userId)',
    () async {
      final fs = FakeFirebaseFirestore();
      final logs = fs.collection(kAttendanceCollection);
      await logs.doc('own-in').set({
        'delegateId': 'fake-d1',
        'companyId': 'co-alpha',
        'type': 'check_in',
      });
      await logs.doc('own-legacy').set({
        'userId': '01000000099',
        'companyId': 'co-alpha',
        'type': 'check_in',
      });
      await logs.doc('other-company').set({
        'delegateId': 'fake-d1',
        'companyId': 'co-beta',
        'type': 'check_in',
      });

      final docs = await fetchDelegateAttendanceDocs(
        firestore: fs,
        identifiers: const ['fake-d1', '01000000099'],
        filters: const [(field: 'companyId', value: 'co-alpha')],
      );
      expect(docs.keys.toSet(), {'own-in', 'own-legacy'});
    },
  );

  group('TAS-980: filters come from the viewer scope', () {
    test('company staff: companyId of their company', () {
      expect(
        hrDetailAttendanceFilters(
          const AttendanceViewerScope.company('co-alpha'),
          delegateCompanyId: 'co-beta',
        ),
        [(field: 'companyId', value: 'co-alpha')],
      );
    });

    test('chain admin with no company: organizationId and organizationUID', () {
      expect(
        hrDetailAttendanceFilters(
          const AttendanceViewerScope.organization('o-fake'),
          delegateCompanyId: 'co-alpha',
        ),
        [
          (field: 'organizationId', value: 'o-fake'),
          (field: 'organizationUID', value: 'o-fake'),
        ],
      );
    });

    test('global staff: the delegate company, or no filter', () {
      expect(
        hrDetailAttendanceFilters(
          AttendanceViewerScope.global,
          delegateCompanyId: ' co-alpha ',
        ),
        [(field: 'companyId', value: 'co-alpha')],
      );
      expect(
        hrDetailAttendanceFilters(
          AttendanceViewerScope.global,
          delegateCompanyId: '',
        ),
        isEmpty,
      );
    });

    test('denied, self or an empty company/chain: no query', () {
      for (final scope in [
        AttendanceViewerScope.denied,
        AttendanceViewerScope.self,
        const AttendanceViewerScope.company(' '),
        const AttendanceViewerScope.organization(''),
      ]) {
        expect(
          hrDetailAttendanceFilters(scope, delegateCompanyId: 'co-alpha'),
          isNull,
          reason: '$scope',
        );
      }
    });

    test('chain filters read new and legacy logs of the chain only', () async {
      final fs = FakeFirebaseFirestore();
      final logs = fs.collection(kAttendanceCollection);
      await logs.doc('new').set({
        'delegateId': 'fake-d1',
        'organizationId': 'o-fake',
        'companyId': 'co-alpha',
      });
      await logs.doc('legacy-org-uid').set({
        'userId': '01000000099',
        'organizationUID': 'o-fake',
      });
      await logs.doc('other-chain').set({
        'delegateId': 'fake-d1',
        'organizationId': 'o-other',
      });
      final docs = await fetchDelegateAttendanceDocs(
        firestore: fs,
        identifiers: const ['fake-d1', '01000000099'],
        filters: hrDetailAttendanceFilters(
          const AttendanceViewerScope.organization('o-fake'),
          delegateCompanyId: 'co-alpha',
        )!,
      );
      expect(docs.keys.toSet(), {'new', 'legacy-org-uid'});
    });
  });

  test(
    'TAS-980 review: a refused organizationUID query keeps the others',
    () async {
      final fs = _LegacyDeniedFirestore();
      await fs.real(kAttendanceCollection).doc('new').set({
        'delegateId': 'fake-d1',
        'organizationId': 'o-fake',
      });
      final docs = await fetchDelegateAttendanceDocs(
        firestore: fs,
        identifiers: const ['fake-d1'],
        filters: const [
          (field: 'organizationId', value: 'o-fake'),
          (field: 'organizationUID', value: 'o-fake'),
        ],
      );
      expect(docs.keys.toSet(), {'new'});
    },
  );

  test('TAS-980 review: a claims failure shows the network message', () {
    expect(
      hrAttendanceLoadErrorMessage(const NetworkFailure('claims')),
      hrAttendanceLoadErrorMessage(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
      ),
    );
  });

  test('permission-denied becomes a clear Arabic message', () {
    final msg = hrAttendanceLoadErrorMessage(
      FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Missing or insufficient permissions.',
      ),
    );
    expect(msg, 'ليس لديك صلاحية لعرض سجل حضور هذا المندوب.');
    expect(msg, isNot(contains('permission')));
    expect(
      hrAttendanceLoadErrorMessage(Exception('boom')),
      isNot(contains('boom')),
    );
  });

  testWidgets('web: a denied load shows HrEmptyState, not the Firebase text', (
    t,
  ) async {
    WebRuntimePolicy.debugIsWebOverride = true;
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    HRDelegateAttendanceDetailScreen.debugFirestore = () => _DeniedFirestore();

    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        theme: ThemeData(fontFamily: 'Cairo'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HRDelegateAttendanceDetailScreen(
            delegate: _person('fake-d1', 'co-alpha'),
            hrDelegate: _person('fake-hr', 'co-alpha', role: UserRole.hr),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.byKey(const Key('hr_attendance_detail_error')), findsOneWidget);
    expect(find.byType(HrEmptyState), findsOneWidget);
    expect(find.text('تعذر تحميل سجل الحضور'), findsOneWidget);
    expect(
      find.text('ليس لديك صلاحية لعرض سجل حضور هذا المندوب.'),
      findsOneWidget,
    );
    expect(find.textContaining('permission'), findsNothing);
    expect(find.textContaining('cloud_firestore'), findsNothing);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });

  testWidgets('web: a scoped load shows the HR company sessions', (t) async {
    WebRuntimePolicy.debugIsWebOverride = true;
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final fs = FakeFirebaseFirestore();
    final now = DateTime.now();
    await fs.collection(kAttendanceCollection).doc('in-1').set({
      'delegateId': 'fake-d1',
      'companyId': 'co-alpha',
      'type': 'check_in',
      'timestamp': Timestamp.fromDate(DateTime(now.year, now.month, 1, 9)),
      'branchName': 'فرع تجريبي',
    });
    await fs.collection(kAttendanceCollection).doc('out-1').set({
      'delegateId': 'fake-d1',
      'companyId': 'co-alpha',
      'type': 'check_out',
      'relatedCheckInId': 'in-1',
      'timestamp': Timestamp.fromDate(DateTime(now.year, now.month, 1, 17)),
      'branchName': 'فرع تجريبي',
    });
    HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;

    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        theme: ThemeData(fontFamily: 'Cairo'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HRDelegateAttendanceDetailScreen(
            delegate: _person('fake-d1', 'co-alpha'),
            hrDelegate: _person('fake-hr', 'co-alpha', role: UserRole.hr),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hr_attendance_detail_error')), findsNothing);
    expect(find.textContaining('فرع تجريبي'), findsWidgets);
  });

  testWidgets('TAS-980: a chain admin with no company sees the sessions', (
    t,
  ) async {
    WebRuntimePolicy.debugIsWebOverride = true;
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final fs = FakeFirebaseFirestore();
    final now = DateTime.now();
    await fs.collection(kAttendanceCollection).doc('in-1').set({
      'delegateId': 'fake-d1',
      'companyId': 'co-alpha',
      'organizationId': 'o-fake',
      'type': 'check_in',
      'timestamp': Timestamp.fromDate(DateTime(now.year, now.month, 1, 9)),
      'branchName': 'فرع السلسلة',
    });
    HRDelegateAttendanceDetailScreen.debugFirestore = () => fs;
    HRDelegateAttendanceDetailScreen.debugViewerScope = () async =>
        const AttendanceViewerScope.organization('o-fake');

    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        theme: ThemeData(fontFamily: 'Cairo'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HRDelegateAttendanceDetailScreen(
            delegate: _person('fake-d1', 'co-alpha'),
            hrDelegate: _person('fake-oa', '', role: UserRole.admin),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hr_attendance_detail_error')), findsNothing);
    expect(find.textContaining('فرع السلسلة'), findsWidgets);
  });

  testWidgets('TAS-980: an account with no scope sends no query', (t) async {
    WebRuntimePolicy.debugIsWebOverride = true;
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    HRDelegateAttendanceDetailScreen.debugFirestore = () =>
        FakeFirebaseFirestore();
    HRDelegateAttendanceDetailScreen.debugViewerScope = () async =>
        AttendanceViewerScope.denied;

    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ar'),
        theme: ThemeData(fontFamily: 'Cairo'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HRDelegateAttendanceDetailScreen(
            delegate: _person('fake-d1', 'co-alpha'),
            hrDelegate: _person('fake-x', ''),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hr_attendance_detail_error')), findsOneWidget);
    expect(
      find.text('ليس لديك صلاحية لعرض سجل حضور هذا المندوب.'),
      findsOneWidget,
    );
  });
}

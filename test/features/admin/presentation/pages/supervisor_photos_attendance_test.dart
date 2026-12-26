// TAS-1130: the company supervisor's «نظام الصور» and «سجل الحضور».
// Fake data only.
import 'package:bloc_test/bloc_test.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'package:delegate_app/core/time/cairo_clock.dart';
import 'package:delegate_app/features/admin/presentation/pages/supervisor_photos_screen.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_adjustments_view.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_attendance_view.dart';
import 'package:delegate_app/features/hr/data/attendance_regularization.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_attendance_adjustments_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_attendance_tab.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_regularization_panel.dart';
import 'package:delegate_app/core/constants.dart'
    show kAttendanceAdjustmentLogsCollection;
import 'package:delegate_app/features/photo_permission/domain/entities/captured_photo.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart' hide any;
import 'package:shared_preferences/shared_preferences.dart';

class _MockPhotoBloc
    extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakeApi extends Fake implements AttendanceRegularizationApi {
  _FakeApi(this.items);
  final List<AttendanceRegularizationRequest> items;
  final reviews = <String>[];

  @override
  Stream<List<AttendanceRegularizationRequest>> watchCompany(String c) =>
      Stream.value(items);

  @override
  Future<void> review(
    String id, {
    required bool approve,
    String note = '',
  }) async => reviews.add('$id:$approve');
}

Delegate _person(
  String uid,
  String name, {
  UserRole role = UserRole.delegate,
}) => Delegate(
  uid: uid,
  firstName: name,
  middleName: '',
  lastName: '',
  fullName: name,
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000001130',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: 'org-1130',
  organizationName: 'Fake Org',
  companyUID: 'co-1130',
  companyName: 'Fake Co 1130',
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

final _supervisor = _person(
  'seed-fake-tas1130-sup',
  'مشرف تجريبي',
  role: UserRole.admin,
);

CapturedPhoto _photo(String id, String who, String branch, DateTime at) =>
    CapturedPhoto(
      uid: id,
      organizationUID: 'org-1130',
      companyUID: 'co-1130',
      permissionId: 'p',
      branchId: branch,
      branchName: branch,
      delegateUID: who,
      delegateName: who,
      photoUrl: '',
      comment: '',
      latitude: 0,
      longitude: 0,
      capturedAt: at,
    );

PhotoPermission _permission(
  String id,
  String status, {
  int endsIn = 3,
  List<String> branches = const ['فرع المعادي'],
}) {
  final today = DateUtils.dateOnly(DateTime.now());
  return PhotoPermission(
    uid: id,
    organizationUID: 'org-1130',
    companyUID: 'co-1130',
    companyName: 'Fake Co 1130',
    branchIds: branches,
    branchNames: branches,
    startDate: today.add(Duration(days: endsIn - 7)),
    endDate: today.add(Duration(days: endsIn)),
    status: status,
    requestedBy: 'x',
    createdAt: today,
    updatedAt: today,
    isSupervisorEnabled: true,
  );
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester t,
  Widget home, {
  double width = 412,
  double textScale = 1,
  Locale locale = const Locale('ar'),
}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );
  await _settle(t);
}

/// Phone sizes every screen must fit without an overflow (the test config
/// loads the app's own font).
const _sizes = [(360.0, 1.0), (412.0, 1.0), (360.0, 1.5)];

void main() {
  setUpAll(CairoClock.ensureInitialized);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WebRuntimePolicy.debugIsWebOverride = false;
    sl.allowReassignment = true;
  });
  tearDown(WebRuntimePolicy.debugReset);

  group('نظام الصور', () {
    late List<_MockPhotoBloc> blocs;

    Future<void> pump(
      WidgetTester t, {
      int tab = 0,
      double width = 412,
      double textScale = 1,
      String? focus,
      Locale locale = const Locale('ar'),
    }) async {
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));
      blocs = [];
      sl.registerFactory<PhotoPermissionBloc>(() {
        final b = _MockPhotoBloc();
        // The screen creates its permissions bloc first, then the photos tab.
        final state = blocs.isEmpty
            ? PhotoPermissionsLoaded(
                permissions: [
                  _permission(
                    'active',
                    'approved',
                    branches: const ['فرع المعادي', 'فرع الدقي', 'فرع الزمالك'],
                  ),
                  _permission('waiting', 'pending'),
                  _permission('ended', 'approved', endsIn: -20),
                  _permission('refused', 'rejected', endsIn: -20),
                ],
              )
            : CapturedPhotosLoaded(
                photos: [
                  _photo('1', 'محمد علي حسن عبد الرحمن', 'فرع المعادي', now),
                  _photo('2', 'كريم عادل', 'فرع الدقي', now),
                  _photo('3', 'كريم عادل', 'فرع المعادي', yesterday),
                ],
              );
        whenListen(
          b,
          Stream.value(state),
          initialState: PhotoPermissionInitial(),
        );
        when(b.close).thenAnswer((_) async {});
        blocs.add(b);
        return b;
      });
      addTearDown(() => sl.unregister<PhotoPermissionBloc>());
      await _pump(
        t,
        SupervisorPhotosScreen(
          delegate: _supervisor,
          initialTab: tab,
          focusPermissionId: focus,
        ),
        width: width,
        textScale: textScale,
        locale: locale,
      );
    }

    testWidgets('photos by day, the pending count before opening its tab', (
      t,
    ) async {
      await pump(t);
      expect(find.text('نظام الصور'), findsOneWidget);
      expect(find.text('صورتان'), findsOneWidget);
      expect(find.text('صورة واحدة'), findsOneWidget);
      expect(find.byType(Badge), findsOneWidget);
      expect(
        find.byKey(const ValueKey('supervisor_photos_take')),
        findsOneWidget,
      );

      await t.tap(find.byKey(const Key('supervisor_photos_branch')));
      await _settle(t);
      await t.tap(find.widgetWithText(MenuItemButton, 'فرع الدقي'));
      await _settle(t);
      expect(find.byKey(const ValueKey('supervisor_photo_2')), findsOneWidget);
      expect(find.byKey(const ValueKey('supervisor_photo_1')), findsNothing);
    });

    testWidgets('permissions: counts, filter and actions per state', (t) async {
      await pump(t, tab: SupervisorPhotosScreen.permissionsTab);
      double top(String id) =>
          t.getTopLeft(find.byKey(ValueKey('supervisor_permission_$id'))).dy;
      expect(top('active'), lessThan(top('waiting')));
      // All four filters are inside a 412dp phone, nothing cut at the edge.
      expect(
        t.getRect(find.byKey(const Key('supervisor_filter_expired'))).left,
        greaterThanOrEqualTo(0),
      );
      expect(
        find.byKey(const ValueKey('supervisor_photos_request')),
        findsOneWidget,
      );
      expect(find.text('3 فروع'), findsOneWidget);
      expect(
        find.byKey(const Key('supervisor_permission_take_active')),
        findsOneWidget,
      );
      await t.tap(find.byKey(const Key('supervisor_filter_expired')));
      await _settle(t);
      expect(find.text('منتهي'), findsOneWidget);
      expect(find.text('مرفوض'), findsOneWidget);
      expect(
        find.byKey(const Key('supervisor_permission_photos_ended')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('supervisor_permission_take_ended')),
        findsNothing,
      );
    });

    testWidgets('the branches of a permission open from its card', (t) async {
      await pump(t, tab: SupervisorPhotosScreen.permissionsTab);
      await t.tap(find.text('3 فروع'));
      await _settle(t);
      expect(find.text('فرع الزمالك'), findsOneWidget);
    });

    testWidgets('a tab label with its count is never cut at 360dp', (t) async {
      await pump(t, width: 360);
      final label = t.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byKey(const Key('supervisor_photos_tabs')),
          matching: find.text('أذونات الصور'),
        ),
      );
      expect(label.didExceedMaxLines, isFalse);
      expect(label.size.width, label.getMaxIntrinsicWidth(double.infinity));
    });

    testWidgets('branch names turn Arabic when the branches load late', (
      t,
    ) async {
      addTearDown(BranchDisplayCache.instance.debugReset);
      await pump(t, tab: 1);
      expect(find.text('اسم محدث'), findsNothing);
      BranchDisplayCache.instance.registerFromMap({
        'branchName': 'فرع المعادي',
        'displayNameAr': 'اسم محدث',
      });
      BranchDisplayCache.instance.version.value++;
      await _settle(t);
      expect(find.text('اسم محدث'), findsWidgets);
    });

    testWidgets('a push on one request shows it first (TAS-584)', (t) async {
      await pump(
        t,
        tab: SupervisorPhotosScreen.permissionsTab,
        focus: 'waiting',
      );
      final focused = find.byKey(const ValueKey('focused_permission_card'));
      expect(
        t.getTopLeft(focused).dy,
        lessThan(
          t
              .getTopLeft(
                find.byKey(const ValueKey('supervisor_permission_active')),
              )
              .dy,
        ),
      );
    });

    for (final (width, scale) in _sizes) {
      for (final tab in [0, 1]) {
        for (final lang in ['ar', 'en']) {
          testWidgets('fits: tab $tab, ${width}dp, text $scale, $lang', (
            t,
          ) async {
            await pump(
              t,
              tab: tab,
              width: width,
              textScale: scale,
              locale: Locale(lang),
            );
            expect(t.takeException(), isNull);
          });
        }
      }
    }
  });

  group('سجل الحضور', () {
    final today = DateTime.now();
    DateTime at(int h, int m) =>
        DateTime(today.year, today.month, today.day, h, m);
    final records = [
      HRAttendanceRecord(
        delegate: _person('a', 'محمد علي حسن'),
        checkInTime: at(0, 4),
        branchName: 'فرع المعادي',
        latitude: 30,
        longitude: 31,
      ),
      HRAttendanceRecord(
        delegate: _person('b', 'كريم عادل فؤاد'),
        checkInTime: at(0, 1),
        checkOutTime: at(0, 3),
        branchName: 'فرع مدينة نصر',
        integrityStatus: 'violation',
        trustScore: 20,
      ),
      HRAttendanceRecord(delegate: _person('c', 'محمود سعيد إبراهيم')),
    ];

    HRAttendanceViewData data({
      bool isToday = true,
      List<HRAttendanceRecord>? only,
      ValueChanged<String>? onStatus,
      ValueChanged<DateTime>? onDate,
      ValueChanged<HRAttendanceRecord>? onCall,
      VoidCallback? onExportDaily,
    }) => HRAttendanceViewData(
      isLoading: false,
      errorMessage: null,
      selectedDate: today,
      isToday: isToday,
      statusFilter: 'all',
      selectedChain: 'all',
      selectedBranch: 'all',
      chains: const {'Fake Org'},
      branches: const {'فرع المعادي', 'فرع مدينة نصر'},
      records: only ?? records,
      scopedRecords: only ?? records,
      searchController: TextEditingController(),
      onSearchChanged: () {},
      onDateChanged: onDate ?? (_) {},
      onStatusChanged: onStatus ?? (_) {},
      onChainChanged: (_) {},
      onBranchChanged: (_) {},
      onRefresh: () async {},
      onExportDaily: onExportDaily,
      onCall: onCall,
    );

    Widget attendance(HRAttendanceViewData d) => Scaffold(
      body: SupervisorAttendanceView(supervisor: _supervisor, data: d),
    );

    IconButton button(WidgetTester t, String key) =>
        t.widget<IconButton>(find.byKey(Key(key)));

    testWidgets('counts, a card per delegate, no future day from today', (
      t,
    ) async {
      String? status;
      DateTime? date;
      await _pump(
        t,
        attendance(data(onStatus: (v) => status = v, onDate: (d) => date = d)),
      );
      expect(find.textContaining('الكل'), findsOneWidget);
      expect(find.text('حاضر الآن'), findsOneWidget);
      expect(find.text('لم يحضر'), findsOneWidget);
      // Two records have times, the absent one has no facts.
      expect(find.text('المدة'), findsNWidgets(2));
      expect(find.text('20% مخالفة'), findsOneWidget);

      await t.tap(find.byKey(const Key('supervisor_filter_absent')));
      expect(status, 'absent');
      expect(button(t, 'supervisor_attendance_next_day').onPressed, isNull);
      await t.tap(find.byKey(const Key('supervisor_attendance_previous_day')));
      expect(date, DateTime(today.year, today.month, today.day - 1));
    });

    testWidgets('long times and durations are never cut at 360dp', (t) async {
      final l10n = lookupAppLocalizations(const Locale('ar'));
      final yesterday = today.subtract(const Duration(days: 1));
      await _pump(
        t,
        attendance(
          data(
            only: [
              HRAttendanceRecord(
                delegate: _person('n', 'وردية ليل'),
                checkInTime: yesterday,
              ),
              HRAttendanceRecord(
                delegate: _person('m', 'انصراف ناقص'),
                checkInTime: at(0, 1),
                isMissingCheckOut: true,
              ),
            ],
          ),
        ),
        width: 360,
      );
      for (final f in [
        find.textContaining('من الأمس'),
        find.text(l10n.hrAttCheckOutNotRecorded),
      ]) {
        expect(f, findsOneWidget);
        expect(t.renderObject<RenderParagraph>(f).didExceedMaxLines, isFalse);
      }
    });

    testWidgets('a past day has «اليوم» and the next day', (t) async {
      await _pump(t, attendance(data(isToday: false)));
      expect(
        find.byKey(const Key('supervisor_attendance_today')),
        findsOneWidget,
      );
      expect(button(t, 'supervisor_attendance_next_day').onPressed, isNotNull);
    });

    testWidgets('a card opens the delegate actions; export has both sheets', (
      t,
    ) async {
      HRAttendanceRecord? called;
      var exported = false;
      await _pump(
        t,
        attendance(
          data(onCall: (r) => called = r, onExportDaily: () => exported = true),
        ),
      );
      await t.tap(find.text('محمد علي حسن'));
      await _settle(t);
      expect(find.text('عرض الإحداثيات على الخريطة'), findsOneWidget);
      expect(find.text('الفحص الأمني للتسجيل'), findsOneWidget);
      await t.ensureVisible(find.text('اتصال بالمندوب'));
      await t.tap(find.text('اتصال بالمندوب'));
      await _settle(t);
      expect(called?.delegate.uid, 'a');

      await t.tap(find.byKey(const Key('supervisor_attendance_export')));
      await _settle(t);
      expect(find.text('تقرير شهري'), findsOneWidget);
      await t.tap(find.text('كشف يومي'));
      await _settle(t);
      expect(exported, isTrue);
    });

    testWidgets('chain and branch are inside the filter sheet', (t) async {
      await _pump(t, attendance(data()));
      expect(find.byType(DropdownMenu<String>), findsNothing);
      await t.tap(find.byKey(const Key('supervisor_attendance_filter')));
      await _settle(t);
      expect(find.byType(DropdownMenu<String>), findsNWidgets(2));
    });

    AttendanceRegularizationRequest request(
      String id,
      String who,
      RegularizationStatus status,
    ) => AttendanceRegularizationRequest(
      id: id,
      companyUID: 'co-1130',
      organizationUID: 'org-1130',
      delegateUID: id,
      delegateName: who,
      status: status,
      day: '2026-12-20',
      zone: 'Africa/Cairo',
      requestedCheckIn: DateTime.utc(2026, 12, 20, 7),
      requestedCheckOut: DateTime.utc(2026, 12, 20, 15),
      originalCheckIn: DateTime.utc(2026, 12, 20, 7, 40),
      reason: 'نسيت أسجل الانصراف',
    );

    Widget requests(_FakeApi api) => Scaffold(
      body: HrRegularizationPanel(
        hrDelegate: _supervisor,
        api: api,
        supervisorLayout: true,
      ),
    );

    testWidgets('correction requests: search, filter, approve', (t) async {
      final api = _FakeApi([
        request('1', 'أحمد سمير', RegularizationStatus.pending),
        request('2', 'منى خالد', RegularizationStatus.pending),
        request('3', 'سارة فؤاد', RegularizationStatus.rejected),
      ]);
      await _pump(t, requests(api));
      expect(find.text('سارة فؤاد'), findsNothing);
      await t.enterText(find.byType(TextField), 'منى');
      await _settle(t);
      expect(find.text('أحمد سمير'), findsNothing);
      await t.tap(find.byKey(const Key('reg_approve_2')));
      await _settle(t);
      // The approve step may ask first; its confirm is the last button.
      if (api.reviews.isEmpty) {
        await t.tap(find.byType(TextButton).last);
        await _settle(t);
      }
      expect(api.reviews, ['2:true']);
    });

    Future<Widget> log() async {
      final db = FakeFirebaseFirestore();
      HRAttendanceAdjustmentsScreen.debugFirestore = () => db;
      addTearDown(() => HRAttendanceAdjustmentsScreen.debugFirestore = null);
      for (final (co, who, day) in [
        ('co-1130', 'أحمد سمير', today),
        ('co-1130', 'منى خالد', DateTime(today.year - 1)),
        ('co-other', 'شركة تانية', today),
      ]) {
        await db.collection(kAttendanceAdjustmentLogsCollection).add({
          'companyUID': co,
          'delegateUID': who,
          'delegateName': who,
          'branchName': 'فرع المعادي',
          'reason': 'نسيان التسجيل',
          'adjustedByName': 'مشرف تجريبي',
          'sessionDate': Timestamp.fromDate(day),
          'adjustedAt': Timestamp.fromDate(day),
          'originalCheckInTime': Timestamp.fromDate(day),
          'newCheckInTime': Timestamp.fromDate(day),
          'newCheckOutTime': Timestamp.fromDate(
            day.add(const Duration(hours: 8)),
          ),
          'originalDurationMinutes': 0,
          'newDurationMinutes': 480,
        });
      }
      return Scaffold(
        body: HRAttendanceAdjustmentsScreen(
          hrDelegate: _supervisor,
          showAppBar: false,
          viewBuilder: (context, data) => SupervisorAdjustmentsView(data: data),
        ),
      );
    }

    testWidgets('log: own company only, search and period filter', (t) async {
      await _pump(t, await log());
      expect(find.text('أحمد سمير'), findsOneWidget);
      expect(find.text('منى خالد'), findsOneWidget);
      expect(find.text('شركة تانية'), findsNothing);
      await t.tap(find.byKey(const Key('supervisor_filter_today')));
      await _settle(t);
      expect(find.text('منى خالد'), findsNothing);
      await t.enterText(find.byType(TextField), 'لا يوجد');
      await _settle(t);
      expect(find.text('أحمد سمير'), findsNothing);
      // The totals are the company's, whatever the filters.
      expect(
        find.descendant(
          of: find.byKey(const Key('supervisor_adjustments_totals')),
          matching: find.textContaining('2'),
        ),
        findsNWidgets(2),
      );
    });

    for (final (width, scale) in _sizes) {
      for (final lang in ['ar', 'en']) {
        testWidgets('fits: ${width}dp, text $scale, $lang', (t) async {
          for (final screen in [
            attendance(data(isToday: false)),
            requests(
              _FakeApi([
                request(
                  '1',
                  'أحمد سمير حسن عبد الرحمن',
                  RegularizationStatus.pending,
                ),
              ]),
            ),
            await log(),
          ]) {
            await _pump(
              t,
              screen,
              width: width,
              textScale: scale,
              locale: Locale(lang),
            );
            expect(t.takeException(), isNull);
          }
        });
      }
    }
  });
}

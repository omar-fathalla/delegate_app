import 'dart:async';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/features/consent/employee_consent_service.dart';

import 'package:material_symbols_icons/symbols.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance_sync_outcome.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';
import 'package:delegate_app/features/attendance/domain/geofence_helpers.dart';
import 'package:delegate_app/features/attendance/domain/entities/attendance_pagination_result.dart';
import 'package:delegate_app/features/attendance/domain/repositories/attendance_repository.dart';
import 'package:delegate_app/features/attendance/domain/usecases/check_in.dart';
import 'package:delegate_app/features/attendance/domain/usecases/check_out.dart';
import 'package:delegate_app/features/attendance/domain/usecases/get_history.dart';
import 'package:delegate_app/features/attendance/domain/usecases/get_history_paginated.dart';
import 'package:delegate_app/features/attendance/domain/usecases/get_history_for_month.dart';
import 'package:delegate_app/features/attendance/domain/monthly_attendance_stats.dart';
import 'package:delegate_app/features/attendance/domain/usecases/sync_attendance.dart';
import 'package:delegate_app/features/attendance/presentation/bloc/attendance_bloc.dart';
import 'package:delegate_app/features/attendance/presentation/pages/attendance_screen.dart';
import 'package:delegate_app/features/attendance/presentation/tracking_resume.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart'; // Import Delegate
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:delegate_app/core/l10n/full_day_date.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

import '../../../../helpers/server_unreachable_failures.dart';

/// TAS-832: noon of today's date. Sessions built from it stay on today and in
/// this month at any hour, unlike "now - x hours", which falls in the previous
/// day (or month) when CI runs just after midnight UTC.
DateTime _todayAtNoon() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 12);
}

class MockAttendanceRepository implements AttendanceRepository {
  @override
  @override
  Future<Either<Failure, Attendance>> checkIn(
    String userId,
    double lat,
    double long, {
    required String companyId,
    required String organizationId,
    required String deviceInfo,
    String? branchName,
    String? branchId,
    String? branchOrganizationUID,
    String? delegateName,
    String? phoneNumber,
    String? companyName,
    String? personalPhotoURL,
    Map<String, dynamic>? qrProof,
  }) async {
    return Right(
      Attendance(
        id: '1',
        userId: userId,
        organizationId: organizationId,
        checkInTime: DateTime.now(),
        checkOutTime: null,
      ),
    );
  }

  @override
  Future<Either<Failure, Attendance>> checkOut(
    String attendanceId,
    double lat,
    double long, {
    required String userId,
    required String organizationId,
  }) async {
    final closed = Attendance(
      id: attendanceId,
      userId: 'user1',
      organizationId: organizationId,
      checkInTime: DateTime.now().subtract(const Duration(hours: 1)),
      checkOutTime: DateTime.now(),
    );
    // TAS-720: the server's history shows the shift closed after check-out.
    mockPaginatedItems = [
      for (final a in mockPaginatedItems) a.id == attendanceId ? closed : a,
    ];
    return Right(closed);
  }

  List<Attendance> mockPaginatedItems = const [];

  /// TAS-689: make the month / history load fail (e.g. permission-denied).
  Failure? monthFailure;
  Failure? historyFailure;

  /// When set, the paginated history returns only the newest [pageLimit]
  /// sessions (simulates the first page before any scroll).
  int? pageLimit;

  /// TAS-1146: what the paged history says about reaching the end, how often
  /// it was read, and sessions only the paged history has (a new check-in, or
  /// one still waiting on the phone).
  bool pagedReachedMax = true;
  int pagedCalls = 0;
  List<Attendance>? pagedItems;

  /// TAS-720: when set, the paginated history waits for it, so the screen
  /// builds the check-out states before the fresh history arrives.
  Completer<void>? historyGate;

  @override
  Future<Either<Failure, List<Attendance>>> getHistoryForMonth(
    String userId, {
    required DateTime month,
    String? nationalityID,
    String? phoneNumber,
  }) async {
    if (monthFailure != null) return Left(monthFailure!);
    return Right(
      mockPaginatedItems
          .where(
            (a) =>
                a.checkInTime.year == month.year &&
                a.checkInTime.month == month.month,
          )
          .toList(),
    );
  }

  @override
  Future<Either<Failure, List<Attendance>>> getHistory(
    String userId,
    String organizationId, {
    String? nationalityID,
    String? phoneNumber,
  }) async {
    final filtered = organizationId.isEmpty
        ? mockPaginatedItems
        : mockPaginatedItems
              .where((a) => a.organizationId == organizationId)
              .toList();
    return Right(filtered);
  }

  @override
  Future<Either<Failure, AttendancePaginationResult>> getHistoryPaginated(
    String userId,
    String organizationId, {
    int limit = 20,
    String? nationalityID,
    String? phoneNumber,
    dynamic lastDoc,
  }) async {
    if (historyFailure != null) return Left(historyFailure!);
    if (historyGate != null) await historyGate!.future;
    pagedCalls++;
    if (pagedItems != null) {
      return Right(
        AttendancePaginationResult(
          items: pagedItems!,
          // Ends after 50 reads, so a screen that keeps asking fails the test
          // instead of hanging it.
          hasReachedMax: pagedReachedMax || pagedCalls > 50,
          lastDoc: null,
        ),
      );
    }
    final filtered = organizationId.isEmpty
        ? mockPaginatedItems
        : mockPaginatedItems
              .where((a) => a.organizationId == organizationId)
              .toList();
    if (pageLimit != null && filtered.length > pageLimit!) {
      final sorted = [...filtered]
        ..sort((a, b) => b.checkInTime.compareTo(a.checkInTime));
      return Right(
        AttendancePaginationResult(
          items: sorted.take(pageLimit!).toList(),
          // Reported as the end so the screen doesn't auto-load more; the
          // month summary must still see all sessions via the month query.
          hasReachedMax: true,
          lastDoc: null,
        ),
      );
    }
    return Right(
      AttendancePaginationResult(
        items: filtered,
        hasReachedMax: true,
        lastDoc: null,
      ),
    );
  }

  @override
  Future<Either<Failure, Attendance?>> findActiveAttendance(
    String userId,
    String organizationId,
  ) async {
    return const Right(null);
  }

  @override
  Future<Either<Failure, AttendanceSyncOutcome>> syncPendingAttendance({
    String? userId,
  }) async {
    return const Right(AttendanceSyncOutcome.nothing);
  }

  @override
  Future<Either<Failure, void>> saveBranch({
    required String branchName,
    required double latitude,
    required double longitude,
    required double geofenceRadius,
    String? branchId,
    String? organizationUID,
  }) async {
    return const Right(null);
  }
}

/// TAS-720: counts the screen's starts and stops of live tracking.
class FakeAttendanceTracking implements AttendanceTracking {
  FakeAttendanceTracking({this.isTracking = false});

  @override
  bool isTracking;
  int startCount = 0;
  int stopCount = 0;
  DateTime? lastShiftCheckInTime;

  @override
  void start({required String delegateId, DateTime? shiftCheckInTime}) {
    startCount++;
    lastShiftCheckInTime = shiftCheckInTime;
    isTracking = true;
  }

  @override
  void stop() {
    stopCount++;
    isTracking = false;
  }
}

void main() {
  late MockAttendanceRepository mockAttendanceRepository;

  setUp(() {
    AttendanceBloc.clearCache();
    mockAttendanceRepository = MockAttendanceRepository();
    sl.allowReassignment = true;

    // Register Use Cases with Mock Repository
    sl.registerFactory(() => CheckIn(mockAttendanceRepository));
    sl.registerFactory(() => CheckOut(mockAttendanceRepository));
    sl.registerFactory(() => GetHistory(mockAttendanceRepository));
    sl.registerFactory(() => GetHistoryPaginated(mockAttendanceRepository));
    sl.registerFactory(() => GetHistoryForMonth(mockAttendanceRepository));
    sl.registerFactory(() => SyncAttendance(mockAttendanceRepository));

    // Register Bloc
    sl.registerFactory(
      () => AttendanceBloc(
        checkIn: sl(),
        checkOut: sl(),
        getHistory: sl(),
        getHistoryPaginated: sl(),
        syncAttendance: sl(),
      ),
    );
  });

  tearDown(() {
    sl.reset();
  });

  // Create tDelegate instead of tUser
  final tDelegate = Delegate(
    uid: '1',
    firstName: 'Test',
    middleName: 'User',
    lastName: 'Name',
    fullName: 'Test User Name',
    nationalityID: '1234567890',
    motherName: 'Mother Name',
    city: 'City',
    phoneNumber: '1234567890',
    gender: DelegateGender.male,
    position: DelegatePosition.promoter,
    birthDate: DateTime(1990, 1, 1),
    organizationUID: 'org1',
    organizationName: 'Org Name',
    companyUID: 'comp1',
    companyName: 'Comp Name',
    status: DelegateStatus.active,
    delegatePublicId: 'DEL-123',
    allReceiptCodes: const [],
    createdAt: DateTime.now(),
    createdBy: 'admin',
    hasPendingUpdate: false,
    isDeductedFromCompany: false,
    isPrinted: false,
    isProfileComplete: true,
    numberOfDocuments: 0,
    paymentAmount: 0,
    version: 1,
    documents: const [],
  );

  testWidgets('AttendanceScreen has accessible icon buttons', (
    WidgetTester tester,
  ) async {
    // Pass delegate instead of user
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AttendanceScreen(delegate: tDelegate),
      ),
    );
    await tester.pumpAndSettle();

    // Pump for the 2 second delay in BlocProvider create + 1 second in listener
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // Verify Previous Month Button
    final prevButtonFinder = find.widgetWithIcon(
      IconButton,
      Symbols.chevron_left_rounded,
    );
    expect(prevButtonFinder, findsOneWidget);

    // Verify Next Month Button
    final nextButtonFinder = find.widgetWithIcon(
      IconButton,
      Symbols.chevron_right_rounded,
    );
    expect(nextButtonFinder, findsOneWidget);
  });

  testWidgets(
    'AttendanceScreen renders distinct chain chips and strips redundant chain prefixes from branch names',
    (WidgetTester tester) async {
      // TAS-832: noon of today, so "now - 6 h" stays in this month even on
      // the 1st before 06:00 (the screen only lists the current month).
      final now = _todayAtNoon();
      final items = [
        Attendance(
          id: 'att1',
          userId: '1',
          organizationId: '5DE6702w6hFwycJfZyqM',
          branchName: 'جملة ماركت - جناكليس',
          checkInTime: now.subtract(const Duration(hours: 2)),
          checkOutTime: now.subtract(const Duration(hours: 1)),
        ),
        Attendance(
          id: 'att2',
          userId: '1',
          organizationId: '5DE6702w6hFwycJfZyqM',
          branchName: 'جملة ماركت - سان ستيفانو',
          checkInTime: now.subtract(const Duration(hours: 4)),
          checkOutTime: now.subtract(const Duration(hours: 3)),
        ),
        Attendance(
          id: 'att3',
          userId: '1',
          organizationId: 'PiioBFgxaHAeuRdjlDgj',
          branchName: 'City Square',
          checkInTime: now.subtract(const Duration(hours: 6)),
          checkOutTime: now.subtract(const Duration(hours: 5)),
        ),
      ];

      mockAttendanceRepository.mockPaginatedItems = items;

      final multiChainDelegate = Delegate(
        uid: '1',
        firstName: 'Test',
        middleName: 'User',
        lastName: 'Name',
        fullName: 'Test User Name',
        nationalityID: '1234567890',
        motherName: 'Mother Name',
        city: 'City',
        phoneNumber: '1234567890',
        gender: DelegateGender.male,
        position: DelegatePosition.promoter,
        birthDate: DateTime(1990, 1, 1),
        organizationUID: 'PiioBFgxaHAeuRdjlDgj',
        organizationName: 'fathalla market',
        allOrganizationNames: const ['fathalla market', 'جملة ماركت'],
        companyUID: 'comp1',
        companyName: 'Comp Name',
        status: DelegateStatus.active,
        delegatePublicId: 'DEL-123',
        allReceiptCodes: const [],
        createdAt: DateTime.now(),
        createdBy: 'admin',
        hasPendingUpdate: false,
        isDeductedFromCompany: false,
        isPrinted: false,
        isProfileComplete: true,
        numberOfDocuments: 0,
        paymentAmount: 0,
        version: 1,
        documents: const [],
      );

      await tester.binding.setSurfaceSize(const Size(800, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AttendanceScreen(delegate: multiChainDelegate, viewOnly: false),
        ),
      );
      await tester.pumpAndSettle();
      // viewOnly:false schedules SyncRequested + follow-up HistoryRequested
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      // Clean branch names without redundant 'جملة ماركت - ' prefix
      expect(find.text('جناكليس'), findsOneWidget);
      expect(find.text('سان ستيفانو'), findsOneWidget);
      expect(find.text('City Square'), findsOneWidget);

      // TAS-387: month progress bar, and the duration as hh:mm (each fake
      // session lasts exactly one hour).
      expect(
        find.byKey(const Key('attendance_month_progress')),
        findsOneWidget,
      );
      expect(find.textContaining('01:00'), findsWidgets);

      // TAS-387: chain then branch filter, as two DropdownMenus.
      expect(find.byKey(const Key('attendance_chain_menu')), findsOneWidget);
      expect(find.byType(DropdownMenu<String>), findsNWidgets(2));

      // Normalized Arabic chain chips ('فتح الله ماركت' and 'جملة ماركت')
      // The session card shows «· chain» next to the branch (TAS-387).
      expect(find.textContaining('فتح الله ماركت'), findsWidgets);
      expect(find.textContaining('جملة ماركت'), findsWidgets);

      // Tap 'فتح الله ماركت' filter tab in the chain filter bar
      // TAS-387: choose the chain from the chain DropdownMenu.
      await tester.tap(find.byKey(const Key('attendance_chain_menu')));
      await tester.pumpAndSettle();
      // TAS-681: the count next to a chain is days, written as days
      // («· 0» read as «not added»).
      final allLabel = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(MenuItemButton),
              matching: find.textContaining('كل السلاسل · '),
            ),
          )
          .first
          .data!;
      expect(allLabel, matches(RegExp(r'كل السلاسل · .*(يوم|أيام)')));
      await tester.tap(
        find
            .descendant(
              of: find.byType(MenuItemButton),
              matching: find.textContaining('فتح الله ماركت'),
            )
            .last,
      );
      await tester.pumpAndSettle();

      expect(find.text('City Square'), findsOneWidget);
      expect(find.text('جناكليس'), findsNothing);
      expect(find.text('سان ستيفانو'), findsNothing);

      // Tap 'جملة ماركت' filter tab in the chain filter bar
      // TAS-387: choose the chain from the chain DropdownMenu.
      await tester.tap(find.byKey(const Key('attendance_chain_menu')));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(MenuItemButton),
              matching: find.textContaining('جملة ماركت'),
            )
            .last,
      );
      await tester.pumpAndSettle();

      expect(find.text('جناكليس'), findsOneWidget);
      expect(find.text('سان ستيفانو'), findsOneWidget);
      expect(find.text('City Square'), findsNothing);

      // Tap 'كل السلاسل' to show all chains again
      // TAS-387: choose the chain from the chain DropdownMenu.
      await tester.tap(find.byKey(const Key('attendance_chain_menu')));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(MenuItemButton),
              matching: find.textContaining('كل السلاسل'),
            )
            .last,
      );
      await tester.pumpAndSettle();

      expect(find.text('جناكليس'), findsOneWidget);
      expect(find.text('سان ستيفانو'), findsOneWidget);
      expect(find.text('City Square'), findsOneWidget);

      // TAS-352 (C-04): the check-in FAB shrinks while the list scrolls down
      // and comes back on scroll up.
      bool extended() => tester
          .widget<FloatingActionButton>(find.byKey(const Key('attendanceFab')))
          .isExtended;
      await tester.binding.setSurfaceSize(const Size(400, 600));
      await tester.pumpAndSettle();
      expect(extended(), isTrue);
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pump();
      expect(extended(), isFalse);
      await tester.drag(find.byType(ListView), const Offset(0, 200));
      await tester.pump();
      expect(extended(), isTrue);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'AttendanceScreen preserves cross-chain records after SyncRequested reload cycle',
    (WidgetTester tester) async {
      // TAS-387: the chain and branch menus are stacked now, so the list
      // starts lower; a tall view keeps every session built.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final now = _todayAtNoon(); // TAS-832: see the chain chips test.
      mockAttendanceRepository.mockPaginatedItems = [
        Attendance(
          id: 'att1',
          userId: '1',
          organizationId: '5DE6702w6hFwycJfZyqM',
          branchName: 'جملة ماركت - جناكليس',
          checkInTime: now.subtract(const Duration(hours: 2)),
          checkOutTime: now.subtract(const Duration(hours: 1)),
        ),
        Attendance(
          id: 'att3',
          userId: '1',
          organizationId: 'PiioBFgxaHAeuRdjlDgj',
          branchName: 'City Square',
          checkInTime: now.subtract(const Duration(hours: 6)),
          checkOutTime: now.subtract(const Duration(hours: 5)),
        ),
      ];

      final multiChainDelegate = Delegate(
        uid: '1',
        firstName: 'Test',
        middleName: 'User',
        lastName: 'Name',
        fullName: 'Test User Name',
        nationalityID: '1234567890',
        motherName: 'Mother Name',
        city: 'City',
        phoneNumber: '1234567890',
        gender: DelegateGender.male,
        position: DelegatePosition.promoter,
        birthDate: DateTime(1990, 1, 1),
        organizationUID: 'PiioBFgxaHAeuRdjlDgj',
        organizationName: 'fathalla market',
        allOrganizationNames: const ['fathalla market', 'جملة ماركت'],
        companyUID: 'comp1',
        companyName: 'Comp Name',
        status: DelegateStatus.active,
        delegatePublicId: 'DEL-123',
        allReceiptCodes: const [],
        createdAt: DateTime.now(),
        createdBy: 'admin',
        hasPendingUpdate: false,
        isDeductedFromCompany: false,
        isPrinted: false,
        isProfileComplete: true,
        numberOfDocuments: 0,
        paymentAmount: 0,
        version: 1,
        documents: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AttendanceScreen(delegate: multiChainDelegate, viewOnly: false),
        ),
      );
      await tester.pumpAndSettle();

      // Advance 2s for SyncRequested; the bloc then reads the history again
      // itself (TAS-628)
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('جناكليس'), findsOneWidget);
      expect(find.text('City Square'), findsOneWidget);
    },
  );

  testWidgets(
    'Month summary uses the whole month, not the first history page (>20 sessions)',
    (WidgetTester tester) async {
      final now = DateTime.now();
      final prevMonth = DateTime(now.year, now.month - 1);
      final daysInPrev = DateTime(prevMonth.year, prevMonth.month + 1, 0).day;
      final sessionDays = daysInPrev < 25 ? daysInPrev : 25;
      final items = [
        for (var d = 1; d <= sessionDays; d++)
          Attendance(
            id: 'm$d',
            userId: '1',
            organizationId: 'org1',
            branchName: 'Branch',
            checkInTime: DateTime(prevMonth.year, prevMonth.month, d, 11),
            checkOutTime: DateTime(prevMonth.year, prevMonth.month, d, 17),
          ),
      ];
      mockAttendanceRepository.mockPaginatedItems = items;
      mockAttendanceRepository.pageLimit = 20;

      final oldDelegate = Delegate(
        uid: '1',
        firstName: 'Test',
        middleName: 'User',
        lastName: 'Name',
        fullName: 'Test User Name',
        nationalityID: '1234567890',
        motherName: 'Mother Name',
        city: 'City',
        phoneNumber: '1234567890',
        gender: DelegateGender.male,
        position: DelegatePosition.promoter,
        birthDate: DateTime(1990, 1, 1),
        organizationUID: 'org1',
        organizationName: 'Org Name',
        companyUID: 'comp1',
        companyName: 'Comp Name',
        status: DelegateStatus.active,
        delegatePublicId: 'DEL-123',
        allReceiptCodes: const [],
        createdAt: DateTime(2020, 1, 1),
        createdBy: 'admin',
        hasPendingUpdate: false,
        isDeductedFromCompany: false,
        isPrinted: false,
        isProfileComplete: true,
        numberOfDocuments: 0,
        paymentAmount: 0,
        version: 1,
        documents: const [],
      ); // Same shared calculation the home summary uses.
      final expected = MonthlyAttendanceStats.compute(
        sessions: items,
        month: prevMonth,
        now: now,
        createdAt: oldDelegate.createdAt,
      );
      expect(expected.presentDays, sessionDays);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AttendanceScreen(delegate: oldDelegate, viewOnly: true),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(seconds: 3));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      await tester.tap(
        find.widgetWithIcon(IconButton, Symbols.chevron_left_rounded),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(seconds: 1));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byKey(ValueKey(expected.presentDays)), findsWidgets);
      expect(find.byKey(ValueKey(expected.absentDays)), findsWidgets);
      // The first page alone (20 sessions) would have given a lower count.
      expect(find.byKey(const ValueKey(20)), findsNothing);
    },
  );

  // TAS-1146: the day list is the month, not the pages that happened to load.
  group('past month day list (TAS-1146)', () {
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month - 1);

    Attendance session(
      String id,
      DateTime at, {
      bool open = false,
      bool synced = true,
      String org = 'org1',
      String branch = 'Branch',
    }) => Attendance(
      id: id,
      userId: '1',
      organizationId: org,
      branchName: branch,
      checkInTime: at,
      checkOutTime: open ? null : at.add(const Duration(hours: 2)),
      isSynced: synced,
    );

    Future<void> pumpFor(WidgetTester tester) async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(seconds: 3));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> open(WidgetTester tester, {bool viewOnly = true}) async {
      tester.view.physicalSize = const Size(800, 9000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AttendanceScreen(delegate: tDelegate, viewOnly: viewOnly),
        ),
      );
      await pumpFor(tester);
    }

    Future<void> previousMonth(WidgetTester tester) async {
      await tester.tap(
        find.widgetWithIcon(IconButton, Symbols.chevron_left_rounded),
      );
      await pumpFor(tester);
    }

    Finder day(DateTime d) => find.text(fullDayDate(d, 'en'));

    for (final partial in [false, true]) {
      testWidgets(
        partial
            ? 'a month partly on the first page shows all its days'
            : 'a month outside the first page shows all its days',
        (tester) async {
          final past = [
            for (var d = 1; d <= 25; d++)
              session('p$d', DateTime(lastMonth.year, lastMonth.month, d, 11)),
          ];
          mockAttendanceRepository.mockPaginatedItems = past;
          mockAttendanceRepository.pagedItems = partial
              ? past.sublist(20)
              : const [];
          // More pages exist: the screen must not read them for the month.
          mockAttendanceRepository.pagedReachedMax = false;

          await open(tester);
          final before = mockAttendanceRepository.pagedCalls;
          await previousMonth(tester);

          for (final a in past) {
            expect(day(a.checkInTime), findsOneWidget, reason: a.id);
          }
          expect(find.byKey(const ValueKey(25)), findsWidgets);
          expect(mockAttendanceRepository.pagedCalls, before);
        },
      );
    }

    testWidgets(
      'a session only the pages have shows and counts, without a second row '
      'for the one both have',
      (tester) async {
        final noon = _todayAtNoon();
        mockAttendanceRepository.mockPaginatedItems = [
          session('both', noon, open: true, branch: 'Shared'),
        ];
        mockAttendanceRepository.pagedItems = [
          session('both', noon, branch: 'Shared'),
          session(
            'waiting',
            noon.add(const Duration(hours: 3)),
            synced: false,
            branch: 'Waiting',
          ),
        ];
        await open(tester);

        expect(day(noon), findsOneWidget);
        expect(find.text('Shared'), findsOneWidget);
        expect(find.text('Waiting'), findsOneWidget);
        expect(find.byKey(const ValueKey(1)), findsWidgets);
      },
    );
  });

  // TAS-689: a staff viewer whose read is refused sees an error and a retry,
  // not skeletons that never end.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 3));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpViewer(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AttendanceScreen(delegate: _viewedDelegate(), viewOnly: true),
    ),
  );

  testWidgets('viewOnly: month load failure shows error + retry (TAS-689)', (
    WidgetTester tester,
  ) async {
    mockAttendanceRepository.mockPaginatedItems = const [];
    mockAttendanceRepository.monthFailure = const ServerFailure('رفض الصلاحية');
    await pumpViewer(tester);
    await settle(tester);

    expect(find.byKey(const ValueKey('attendance_load_error')), findsOneWidget);
    expect(find.text('رفض الصلاحية'), findsOneWidget);
    expect(find.byType(SummaryCardSkeleton), findsNothing);
    // Review 1: no month numbers (present / absent) next to the error.
    expect(find.text('أيام الحضور من أيام الشغل'), findsNothing);

    mockAttendanceRepository.monthFailure = null;
    await tester.tap(find.widgetWithText(FilledButton, 'إعادة المحاولة'));
    await settle(tester);
    expect(find.byKey(const ValueKey('attendance_load_error')), findsNothing);
  });

  // TAS-1093: offline, the month load error is the data layer's «server
  // not reached» text, in the app language (Arabic unchanged).
  for (final lang in const ['en', 'ar']) {
    testWidgets('viewOnly: offline month error in $lang (TAS-1093)', (
      WidgetTester tester,
    ) async {
      if (lang == 'en') useAppLanguage('en');
      mockAttendanceRepository.mockPaginatedItems = const [];
      mockAttendanceRepository.monthFailure = firestoreUnreachableFailure();
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(lang),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AttendanceScreen(delegate: _viewedDelegate(), viewOnly: true),
        ),
      );
      await settle(tester);

      expect(
        find.byKey(const ValueKey('attendance_load_error')),
        findsOneWidget,
      );
      const arabic =
          'لا يوجد اتصال بالإنترنت أو الخادم غير متاح مؤقتاً. يرجى التحقق من الشبكة.';
      if (lang == 'en') {
        expect(
          find.text(
            'No internet connection, or the server is temporarily '
            'unavailable. Check your network.',
          ),
          findsOneWidget,
        );
        expect(find.text(arabic), findsNothing);
      } else {
        expect(find.text(arabic), findsOneWidget);
      }
      mockAttendanceRepository.monthFailure = null;
    });
  }

  testWidgets('viewOnly: history load failure shows error + retry (TAS-689)', (
    WidgetTester tester,
  ) async {
    mockAttendanceRepository.mockPaginatedItems = const [];
    mockAttendanceRepository.historyFailure = const ServerFailure(
      'فشل في تحميل سجل الحضور.',
    );
    await pumpViewer(tester);
    await settle(tester);

    expect(find.byKey(const ValueKey('attendance_load_error')), findsOneWidget);
    mockAttendanceRepository.historyFailure = null;
  });

  // TAS-741: the day header and the "today" line follow the app language.
  // English: "Monday, 7 December 2026" (Latin comma); Arabic unchanged.
  //
  // TAS-832: the session sits at noon of today's date, read once, and the
  // expectations use that same day. A session at "now - 30 min" fell in the
  // previous month on the 1st just after midnight, and the screen only lists
  // the current month, so the header was missing.
  Future<DateTime> pumpWithSession(WidgetTester tester, Locale locale) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final day = _todayAtNoon();
    mockAttendanceRepository.mockPaginatedItems = [
      Attendance(
        id: 'att-tas741',
        userId: '1',
        organizationId: 'org1',
        branchName: 'Terminal 2',
        checkInTime: day.subtract(const Duration(minutes: 30)),
        checkOutTime: day.subtract(const Duration(minutes: 10)),
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AttendanceScreen(delegate: tDelegate, viewOnly: false),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    return day;
  }

  testWidgets('English full-day dates use a Latin comma (TAS-741)', (
    WidgetTester tester,
  ) async {
    final day = await pumpWithSession(tester, const Locale('en'));
    final dayName = DateFormat('EEEE', 'en').format(day);
    expect(find.text(fullDayDate(day, 'en')), findsWidgets);
    expect(find.textContaining('$dayName،'), findsNothing);
  });

  testWidgets('Arabic full-day dates stay exactly as before (TAS-741)', (
    WidgetTester tester,
  ) async {
    final day = await pumpWithSession(tester, const Locale('ar'));
    final before = DateFormat('EEEE، d MMMM yyyy', 'ar')
      ..useNativeDigits = false;
    expect(find.text(before.format(day)), findsWidgets);
  });

  // TAS-720: the screen itself never restarts live tracking after a check-out
  // (TAS-710), and a fresh history without an open shift stops it.
  group('live tracking (TAS-720)', () {
    Attendance openShift({bool synced = true}) => Attendance(
      id: 'att-open',
      userId: '1',
      organizationId: 'org1',
      branchName: 'Fake Branch',
      checkInTime: DateTime.now().subtract(const Duration(hours: 1)),
      isSynced: synced,
    );

    Attendance closedShift() => Attendance(
      id: 'att-closed',
      userId: '1',
      organizationId: 'org1',
      branchName: 'Fake Branch',
      checkInTime: DateTime.now().subtract(const Duration(hours: 3)),
      checkOutTime: DateTime.now().subtract(const Duration(hours: 2)),
    );

    Future<void> pumpScreen(
      WidgetTester tester,
      FakeAttendanceTracking tracking, {
      bool viewOnly = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AttendanceScreen(
            delegate: tDelegate,
            viewOnly: viewOnly,
            tracking: tracking,
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }

    testWidgets('check-out never starts the engine again', (tester) async {
      final shift = openShift();
      mockAttendanceRepository.mockPaginatedItems = [shift];
      final tracking = FakeAttendanceTracking();
      await pumpScreen(tester, tracking);
      // The open shift resumes tracking once (TAS-672), with its check-in
      // time so a server check-out stops the engine (TAS-710, TAS-779).
      expect(tracking.startCount, 1);
      expect(tracking.lastShiftCheckInTime, shift.checkInTime);
      final startsBefore = tracking.startCount;

      // Hold the fresh history, so the screen builds the check-out states
      // (checked out, loading) with its cached open shift first.
      final gate = Completer<void>();
      mockAttendanceRepository.historyGate = gate;
      final bloc = BlocProvider.of<AttendanceBloc>(
        tester.element(find.byType(Scaffold).first),
      );
      bloc.add(
        const CheckOutRequested(
          attendanceId: 'att-open',
          userId: '1',
          organizationId: 'org1',
          lat: 30,
          long: 31,
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tracking.stopCount, 1);
      expect(tracking.startCount, startsBefore);

      gate.complete();
      mockAttendanceRepository.historyGate = null;
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(tracking.startCount, startsBefore);
      expect(tracking.isTracking, isFalse);
    });

    testWidgets('a fresh history without an open shift stops the engine', (
      tester,
    ) async {
      mockAttendanceRepository.mockPaginatedItems = [closedShift()];
      final tracking = FakeAttendanceTracking(isTracking: true);
      await pumpScreen(tester, tracking);
      expect(tracking.stopCount, 1);
      expect(tracking.startCount, 0);
    });

    testWidgets('viewOnly never stops the engine on a closed shift', (
      tester,
    ) async {
      mockAttendanceRepository.mockPaginatedItems = [closedShift()];
      final tracking = FakeAttendanceTracking(isTracking: true);
      await pumpScreen(tester, tracking, viewOnly: true);
      expect(tracking.stopCount, 0);
      expect(tracking.startCount, 0);
    });

    // TAS-779: its own test, so the screen state and the bloc cache are new.
    testWidgets('viewOnly never starts the engine on an open shift', (
      tester,
    ) async {
      mockAttendanceRepository.mockPaginatedItems = [openShift()];
      final tracking = FakeAttendanceTracking();
      await pumpScreen(tester, tracking, viewOnly: true);
      expect(tracking.startCount, 0);
    });

    testWidgets('open unsynced shift keeps tracking', (tester) async {
      mockAttendanceRepository.mockPaginatedItems = [openShift(synced: false)];
      final tracking = FakeAttendanceTracking(isTracking: true);
      await pumpScreen(tester, tracking);
      expect(tracking.stopCount, 0);
    });
  });

  // TAS-855: someone viewing a delegate's log (marketing, admin, supervisor)
  // must not see the zone card, «Check again» or the QR hint. Those describe
  // the phone holder's own position, and in viewOnly no location is read, so
  // the card showed the default «outside» state for every geofence chain.
  group('viewOnly hides the delegate-only status (TAS-855)', () {
    Future<void> pumpAs(
      WidgetTester tester, {
      required String chainName,
      required bool viewOnly,
      Locale locale = const Locale('en'),
      ChainBranchesLoader? branchesLoader,
    }) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AttendanceScreen(
            delegate: _viewedDelegate(organizationName: chainName),
            viewOnly: viewOnly,
            tracking: FakeAttendanceTracking(),
            branchesLoader: branchesLoader,
          ),
        ),
      );
      await settle(tester);
    }

    // The names must stay a geofence chain (no «فتح الله/fathalla», no
    // attendanceMode) and a QR chain, or the tests below prove nothing.
    const geofenceChain = 'Org Name';
    const qrChain = 'fathalla market';
    setUp(() {
      expect(isGeofenceAttendanceMode(null, geofenceChain), isTrue);
      expect(isGeofenceAttendanceMode(null, qrChain), isFalse);
    });

    testWidgets('viewOnly + geofence chain + a check-in: no zone card', (
      tester,
    ) async {
      final day = _todayAtNoon();
      mockAttendanceRepository.mockPaginatedItems = [
        Attendance(
          id: 'att-tas855',
          userId: '1',
          organizationId: 'org1',
          branchName: 'Fake Branch Alpha',
          checkInTime: day.subtract(const Duration(hours: 2)),
        ),
      ];
      await pumpAs(tester, chainName: geofenceChain, viewOnly: true);

      expect(find.text('Fake Branch Alpha'), findsWidgets);
      expect(find.text("You're outside the work zone"), findsNothing);
      expect(find.text("You're not at an approved branch"), findsNothing);
      expect(find.byKey(const Key('attendance_recheck_button')), findsNothing);
      expect(find.byKey(const Key('attendance_locating')), findsNothing);
    });

    testWidgets(
      'viewOnly + geofence chain + empty log (Arabic): no zone card',
      (tester) async {
        mockAttendanceRepository.mockPaginatedItems = const [];
        await pumpAs(
          tester,
          chainName: geofenceChain,
          viewOnly: true,
          locale: const Locale('ar'),
        );

        // The empty state was really built, so the checks below mean something.
        expect(find.text('لا توجد سجلات حضور'), findsOneWidget);
        expect(find.text('أنت خارج نطاق العمل'), findsNothing);
        expect(find.text('أنت خارج نطاق الفروع المعتمدة'), findsNothing);
        expect(
          find.byKey(const Key('attendance_recheck_button')),
          findsNothing,
        );
      },
    );

    testWidgets('the delegate himself still sees the zone section', (
      tester,
    ) async {
      mockAttendanceRepository.mockPaginatedItems = const [];
      await pumpAs(
        tester,
        chainName: geofenceChain,
        viewOnly: false,
        locale: const Locale('ar'),
      );

      // Same screen state as the Arabic viewOnly test above: the card and
      // its text are there for the delegate.
      expect(find.text('لا توجد سجلات حضور'), findsOneWidget);
      expect(find.text('أنت خارج نطاق العمل'), findsOneWidget);
      expect(
        find.byKey(const Key('attendance_recheck_button')),
        findsOneWidget,
      );
    });

    // TAS-1082: before GPS consent no position is read, so the card says
    // consent is missing and offers the consent screen, never «outside».
    testWidgets('no GPS consent: consent state, not «outside» (TAS-1082)', (
      tester,
    ) async {
      EmployeeConsentGate.debugAllowTracking = false;
      AttendanceScreen.debugRunZoneCheckInTests = true;
      addTearDown(() {
        EmployeeConsentGate.debugAllowTracking = true;
        AttendanceScreen.debugRunZoneCheckInTests = false;
      });
      mockAttendanceRepository.mockPaginatedItems = const [];
      // One branch with coordinates, so the tab runs its silent zone check.
      final db = FakeFirebaseFirestore();
      await db.doc('branches/b1').set({
        'branchName': 'Fake Branch Alpha',
        'latitude': 30.05,
        'longitude': 31.3,
        'organizationUID': 'org1',
      });
      await pumpAs(
        tester,
        chainName: geofenceChain,
        viewOnly: false,
        locale: const Locale('ar'),
        branchesLoader: ChainBranchesLoader(db),
      );

      final ar = AppLocalizationsAr();
      expect(find.text(ar.employeeConsentLimitedTitle), findsOneWidget);
      expect(find.text(ar.employeeConsentGpsPaused), findsWidgets);
      expect(find.text('أنت خارج نطاق العمل'), findsNothing);
      expect(find.text(ar.attLocationUnknown), findsNothing);
      expect(
        find.byKey(const Key('attendance_consent_button')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('attendance_recheck_button')), findsNothing);
    });

    testWidgets('viewOnly + QR chain + empty log: no «scan the QR» hint', (
      tester,
    ) async {
      mockAttendanceRepository.mockPaginatedItems = const [];
      await pumpAs(tester, chainName: qrChain, viewOnly: true);

      expect(find.text('No attendance records'), findsOneWidget);
      expect(
        find.text('Scan the QR code in the marketing office.'),
        findsNothing,
      );
    });

    testWidgets('the delegate himself still sees the «scan the QR» hint', (
      tester,
    ) async {
      mockAttendanceRepository.mockPaginatedItems = const [];
      await pumpAs(tester, chainName: qrChain, viewOnly: false);

      expect(
        find.text('Scan the QR code in the marketing office.'),
        findsOneWidget,
      );
    });
  });

  // TAS-681: outside the zone, a delegate in several chains can pick
  // another chain from the status card.
  group('change chain next to the zone status (TAS-681)', () {
    Delegate inChain(String org, String name) => Delegate(
      uid: 'd-$org',
      firstName: 'Test',
      middleName: 'User',
      lastName: 'Name',
      fullName: 'Test User Name',
      nationalityID: '1234567890',
      motherName: 'Mother Name',
      city: 'City',
      phoneNumber: '1234567890',
      gender: DelegateGender.female,
      position: DelegatePosition.promoter,
      birthDate: DateTime(1990, 1, 1),
      organizationUID: org,
      organizationName: name,
      companyUID: 'comp1',
      companyName: 'Comp Name',
      status: DelegateStatus.active,
      delegatePublicId: 'DEL-123',
      allReceiptCodes: const [],
      createdAt: DateTime(2020, 1, 1),
      createdBy: 'admin',
      hasPendingUpdate: false,
      isDeductedFromCompany: false,
      isPrinted: false,
      isProfileComplete: true,
      numberOfDocuments: 0,
      paymentAmount: 0,
      version: 1,
      documents: const [],
    );

    Future<void> pumpChains(
      WidgetTester tester, {
      required List<Delegate> memberships,
      VoidCallback? onSwitchChain,
      FakeAttendanceTracking? tracking,
    }) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AttendanceScreen(
            delegate: memberships.first,
            memberships: memberships,
            onSwitchChain: onSwitchChain,
            tracking: tracking ?? FakeAttendanceTracking(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }

    testWidgets('several chains: «غيّر السلسلة» opens the picker', (
      tester,
    ) async {
      var opened = 0;
      await pumpChains(
        tester,
        memberships: [
          inChain('orgB', 'جملة ماركت'),
          inChain('orgA', 'فتح الله ماركت'),
        ],
        onSwitchChain: () => opened++,
      );
      final button = find.byKey(const Key('attendance_switch_chain_button'));
      expect(button, findsOneWidget);
      expect(find.text('غيّر السلسلة'), findsOneWidget);
      await tester.tap(button);
      expect(opened, 1);
    });

    testWidgets('open shift: no button (the shift would stay open)', (
      tester,
    ) async {
      mockAttendanceRepository.mockPaginatedItems = [
        Attendance(
          id: 'open-1',
          userId: 'd-orgB',
          organizationId: 'orgB',
          branchName: 'Fake Branch',
          checkInTime: DateTime.now().subtract(const Duration(hours: 1)),
        ),
      ];
      await pumpChains(
        tester,
        memberships: [
          inChain('orgB', 'جملة ماركت'),
          inChain('orgA', 'فتح الله ماركت'),
        ],
        onSwitchChain: () {},
        tracking: FakeAttendanceTracking(isTracking: true),
      );
      expect(
        find.byKey(const Key('attendance_switch_chain_button')),
        findsNothing,
      );
    });

    testWidgets('one chain: no button', (tester) async {
      await pumpChains(
        tester,
        memberships: [inChain('orgB', 'جملة ماركت')],
        onSwitchChain: () {},
      );
      expect(
        find.byKey(const Key('attendance_switch_chain_button')),
        findsNothing,
      );
    });
  });
}

Delegate _viewedDelegate({String organizationName = 'Org Name'}) => Delegate(
  uid: '1',
  firstName: 'Test',
  middleName: 'User',
  lastName: 'Name',
  fullName: 'Test User Name',
  nationalityID: '1234567890',
  motherName: 'Mother Name',
  city: 'City',
  phoneNumber: '1234567890',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990, 1, 1),
  organizationUID: 'org1',
  organizationName: organizationName,
  companyUID: 'comp1',
  companyName: 'Comp Name',
  status: DelegateStatus.active,
  delegatePublicId: 'DEL-123',
  allReceiptCodes: const [],
  createdAt: DateTime(2020, 1, 1),
  createdBy: 'admin',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
);

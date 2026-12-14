// TAS-957: the HR web header bell follows the notifications side sheet. It
// shows the sheet's count while the sheet is open, and reads the server
// again once it closes; that answer wins, also when it is the same number
// as before. A page gone before the sheet closes gets no event.
import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';
import 'package:delegate_app/features/notifications/domain/usecases/delete_all_notifications_for_user.dart';
import 'package:delegate_app/features/notifications/domain/usecases/delete_notification_for_user.dart';
import 'package:delegate_app/features/notifications/domain/usecases/get_notifications.dart';
import 'package:delegate_app/features/notifications/domain/usecases/get_unread_count.dart';
import 'package:delegate_app/features/notifications/domain/usecases/mark_all_notifications_read.dart';
import 'package:delegate_app/features/notifications/domain/usecases/mark_notification_read.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/web/hr_system/hr_home_overview_web.dart';
import 'package:delegate_app/web/hr_system/hr_notifications_side_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDelete extends Mock implements DeleteNotificationForUser {}

class _MockDeleteAll extends Mock implements DeleteAllNotificationsForUser {}

class _MockGetAll extends Mock implements GetNotifications {}

class _MockUnread extends Mock implements GetUnreadCount {}

class _MockMarkRead extends Mock implements MarkNotificationRead {}

class _MockMarkAll extends Mock implements MarkAllNotificationsRead {}

class _FakeGetParams extends Fake implements GetNotificationsParams {}

class _FakeUnreadParams extends Fake implements GetUnreadCountParams {}

class _FakeMarkAllParams extends Fake
    implements MarkAllNotificationsReadParams {}

class _FakeDeleteParams extends Fake
    implements DeleteNotificationForUserParams {}

final _delegate = Delegate(
  uid: 'seed-fake-hr',
  firstName: 'مشرف',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مشرف تجريبي',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: 'منظمة',
  companyUID: 'co',
  companyName: 'شركة',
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
  role: UserRole.hr,
);

NotificationEntity _n(String id, {required bool read}) => NotificationEntity(
  id: id,
  delegateUid: 'seed-fake-hr',
  organizationId: 'org',
  companyId: 'co',
  title: 'إشعار $id',
  body: 'نص الإشعار',
  type: 'general',
  isRead: read,
  createdAt: DateTime(2026, 11, 30, 10),
);

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeGetParams());
    registerFallbackValue(_FakeUnreadParams());
    registerFallbackValue(_FakeMarkAllParams());
    registerFallbackValue(_FakeDeleteParams());
  });

  late _MockUnread bellUnread;

  /// Server answers for the bell, one per read; the last one repeats.
  late List<Stream<int> Function()> answers;
  late ValueNotifier<bool> showPage;

  setUp(() {
    WebRuntimePolicy.debugIsWebOverride = true;
    hrNotificationsSheetDebugNow = () => DateTime(2026, 11, 30, 12);
    SharedPreferences.setMockInitialValues({});
    bellUnread = _MockUnread();
    showPage = ValueNotifier<bool>(true);
    answers = [() => Stream.value(2)];
    var reads = 0;
    when(() => bellUnread(any())).thenAnswer((_) {
      final i = reads < answers.length ? reads : answers.length - 1;
      reads++;
      return answers[i]();
    });
    di.sl.registerFactory<NotificationBloc>(() {
      return NotificationBloc(
        getNotifications: _MockGetAll(),
        getUnreadCount: bellUnread,
        markNotificationRead: _MockMarkRead(),
        markAllNotificationsRead: _MockMarkAll(),
        deleteNotificationForUser: _MockDelete(),
        deleteAllNotificationsForUser: _MockDeleteAll(),
      );
    });
  });

  tearDown(() async {
    WebRuntimePolicy.debugIsWebOverride = null;
    hrNotificationsSheetDebugNow = null;
    await di.sl.unregister<NotificationBloc>();
    showPage.dispose();
  });

  /// The sheet's own bloc: two unread, and both read after «تعليم الكل».
  NotificationBloc sheetBloc() {
    var allRead = false;
    final getAll = _MockGetAll();
    when(() => getAll(any())).thenAnswer(
      (_) async => Right([_n('n1', read: allRead), _n('n2', read: allRead)]),
    );
    final markAll = _MockMarkAll();
    when(() => markAll(any())).thenAnswer((_) async {
      allRead = true;
      return const Right(null);
    });
    final deleteOne = _MockDelete();
    when(() => deleteOne(any())).thenAnswer((_) async => const Right(null));
    return NotificationBloc(
      getNotifications: getAll,
      getUnreadCount: _MockUnread(),
      markNotificationRead: _MockMarkRead(),
      markAllNotificationsRead: markAll,
      deleteNotificationForUser: deleteOne,
      deleteAllNotificationsForUser: _MockDeleteAll(),
    )..add(
      const LoadNotifications(
        delegateUid: 'seed-fake-hr',
        organizationId: 'org',
      ),
    );
  }

  Future<NotificationBloc> pump(WidgetTester t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final sheet = sheetBloc();
    addTearDown(sheet.close);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: showPage,
            builder: (context, show, _) => !show
                ? const Text('other tab')
                : hrHomeUnreadNotificationsHost(
                    delegate: _delegate,
                    child: Builder(
                      builder: (context) => Column(
                        children: [
                          Text('bell ${hrHomeUnreadCountOf(context)}'),
                          TextButton(
                            onPressed: () => openHrNotificationsKeepingBell(
                              context,
                              _delegate,
                              sheetBloc: sheet,
                            ),
                            child: const Text('open'),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('bell 2'), findsOneWidget);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('hr_notifications_side_sheet')),
      findsOneWidget,
    );
    return sheet;
  }

  Future<void> close(WidgetTester t) async {
    await t.tap(find.byKey(const ValueKey('hr_notifications_close')));
    await t.pumpAndSettle();
    // The sheet's future ends after the route is gone; let it run.
    for (var i = 0; i < 3; i++) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pumpAndSettle();
    }
  }

  testWidgets('«تعليم الكل»: the bell is 0 while the sheet is open, and the '
      'server read after closing confirms it', (t) async {
    answers = [() => Stream.value(2), () => Stream.value(0)];
    await pump(t);
    await t.tap(find.byKey(const ValueKey('hr_notifications_mark_all')));
    await t.pumpAndSettle();
    expect(find.text('bell 0'), findsOneWidget);
    await close(t);
    expect(find.text('bell 0'), findsOneWidget);
    // Initial read + one read after the sheet closed.
    verify(() => bellUnread(any())).called(2);
  });

  testWidgets('the server answer after closing wins, also when it is the old '
      'number (new notifications came in)', (t) async {
    await pump(t);
    await t.tap(find.byKey(const ValueKey('hr_notifications_mark_all')));
    await t.pumpAndSettle();
    expect(find.text('bell 0'), findsOneWidget);
    await close(t);
    expect(find.text('bell 2'), findsOneWidget);
  });

  testWidgets('a real server change after closing wins', (t) async {
    answers = [() => Stream.value(2), () => Stream.value(5)];
    await pump(t);
    await close(t);
    expect(find.text('bell 5'), findsOneWidget);
  });

  testWidgets('close with no change: one extra read, same number', (t) async {
    await pump(t);
    await close(t);
    expect(find.text('bell 2'), findsOneWidget);
    verify(() => bellUnread(any())).called(2);
  });

  testWidgets('deleting an unread one: the bell shows 1 until the server '
      'answers', (t) async {
    // The read after closing has not answered yet.
    final pending = StreamController<int>();
    addTearDown(pending.close);
    answers = [() => Stream.value(2), () => pending.stream];
    await pump(t);
    final row = find.byKey(const ValueKey('hr_notification_row_n1'));
    await t.tap(find.descendant(of: row, matching: find.byTooltip('المزيد')));
    await t.pumpAndSettle();
    await t.tap(find.text('حذف').last);
    await t.pumpAndSettle();
    // Close while the undo snackbar is still up: the delete is sent then.
    await close(t);
    expect(find.text('bell 1'), findsOneWidget);
    pending.add(1);
    await t.pumpAndSettle();
    expect(find.text('bell 1'), findsOneWidget);
  });

  testWidgets('page gone while the sheet is open: no event on a closed bloc', (
    t,
  ) async {
    final errors = <Object>[];
    await runZonedGuarded(() async {
      await pump(t);
      showPage.value = false;
      await t.pumpAndSettle();
      expect(find.text('other tab'), findsOneWidget);
      await close(t);
    }, (e, _) => errors.add(e));
    expect(t.takeException(), isNull);
    expect(errors, isEmpty);
    verify(() => bellUnread(any())).called(1);
  });
}

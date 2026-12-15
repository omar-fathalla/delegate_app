// TAS-1010: the production path of the HR web notifications side sheet.
// The sheet builds its own NotificationBloc from di.sl (ownsBloc) and closes
// it once the route is popped. A delete whose undo snackbar is still up when
// the sheet closes must still reach the server exactly once, lower the
// header bell, and the bloc must close without an error.
import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/error/failures.dart';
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

class _FakeDeleteParams extends Fake
    implements DeleteNotificationForUserParams {}

const _deleted = 'تم حذف الإشعار';
const _failed = 'تعذّر حذف الإشعار. حاول مرة أخرى.';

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

final _unread = NotificationEntity(
  id: 'n1',
  delegateUid: 'seed-fake-hr',
  organizationId: 'org',
  companyId: 'co',
  title: 'إشعار تجريبي',
  body: 'نص الإشعار',
  type: 'general',
  isRead: false,
  createdAt: DateTime(2026, 11, 30, 10),
);

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeGetParams());
    registerFallbackValue(_FakeUnreadParams());
    registerFallbackValue(_FakeDeleteParams());
  });

  // Shared by every bloc the factory builds (the bell's and the sheet's),
  // so `verify` sees the calls of the bloc the sheet built for itself.
  late _MockDelete deleteOne;
  late _MockGetAll getAll;
  late _MockUnread unread;

  /// Every bloc di.sl built, in order (bell, sheet, bell after closing).
  late List<NotificationBloc> built;

  /// Server answers for the bell, one per read; the last one repeats.
  late List<Stream<int> Function()> answers;

  setUp(() {
    WebRuntimePolicy.debugIsWebOverride = true;
    hrNotificationsSheetDebugNow = () => DateTime(2026, 11, 30, 12);
    SharedPreferences.setMockInitialValues({});
    deleteOne = _MockDelete();
    when(() => deleteOne(any())).thenAnswer((_) async => const Right(null));
    getAll = _MockGetAll();
    when(() => getAll(any())).thenAnswer((_) async => Right([_unread]));
    unread = _MockUnread();
    answers = [() => Stream.value(1)];
    var reads = 0;
    when(() => unread(any())).thenAnswer((_) {
      final i = reads < answers.length ? reads : answers.length - 1;
      reads++;
      return answers[i]();
    });
    built = [];
    di.sl.registerFactory<NotificationBloc>(() {
      final bloc = NotificationBloc(
        getNotifications: getAll,
        getUnreadCount: unread,
        markNotificationRead: _MockMarkRead(),
        markAllNotificationsRead: _MockMarkAll(),
        deleteNotificationForUser: deleteOne,
        deleteAllNotificationsForUser: _MockDeleteAll(),
      );
      built.add(bloc);
      return bloc;
    });
  });

  tearDown(() async {
    WebRuntimePolicy.debugIsWebOverride = null;
    hrNotificationsSheetDebugNow = null;
    await di.sl.unregister<NotificationBloc>();
  });

  final sheet = find.byKey(const ValueKey('hr_notifications_side_sheet'));
  final row = find.byKey(const ValueKey('hr_notification_row_n1'));

  Future<void> pumpApp(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Scaffold(body: page),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> openSheet(WidgetTester t) async {
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(sheet, findsOneWidget);
    expect(row, findsOneWidget);
  }

  Future<void> deleteFromMenu(WidgetTester t) async {
    await t.tap(find.descendant(of: row, matching: find.byTooltip('المزيد')));
    await t.pumpAndSettle();
    await t.tap(find.text('حذف').last);
    await t.pumpAndSettle();
    expect(find.text(_deleted), findsOneWidget);
    expect(row, findsNothing);
  }

  /// Closes with × while the undo snackbar is still up, then lets the
  /// sheet's future finish (unreadSub.cancel, then bloc.close).
  Future<void> closeSheet(WidgetTester t) async {
    await t.tap(find.byKey(const ValueKey('hr_notifications_close')));
    await t.pumpAndSettle();
    expect(sheet, findsNothing);
    for (var i = 0; i < 3; i++) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pumpAndSettle();
    }
  }

  // No runZonedGuarded here: an error from a closed bloc (TAS-1016) is an
  // uncaught async error in the test zone, which fails the test by itself,
  // and a failing expect still reports its own message.
  Widget bellPage() => hrHomeUnreadNotificationsHost(
    delegate: _delegate,
    child: Builder(
      builder: (context) => Column(
        children: [
          Text('bell ${hrHomeUnreadCountOf(context)}'),
          TextButton(
            onPressed: () => openHrNotificationsKeepingBell(context, _delegate),
            child: const Text('open'),
          ),
        ],
      ),
    ),
  );

  Widget sheetOnlyPage() => Builder(
    builder: (context) => TextButton(
      onPressed: () =>
          showHrNotificationsSideSheet(context, delegate: _delegate),
      child: const Text('open'),
    ),
  );

  testWidgets('openHrNotificationsKeepingBell without sheetBloc: closing '
      'with the snackbar up sends the delete once, lowers the bell, and '
      'closes the sheet bloc cleanly', (t) async {
    // The bell's read after closing has not answered yet, so the bell
    // still shows what the sheet's bloc reported last.
    final pending = StreamController<int>();
    addTearDown(pending.close);
    answers = [() => Stream.value(1), () => pending.stream];
    await pumpApp(t, bellPage());
    expect(find.text('bell 1'), findsOneWidget);
    await openSheet(t);
    // The sheet built its own bloc from di.sl (ownsBloc = true).
    expect(built, hasLength(2));
    final sheetBloc = built[1];
    await deleteFromMenu(t);
    verifyNever(() => deleteOne(any()));
    await closeSheet(t);
    verify(() => deleteOne(any())).called(1);
    expect(find.text('bell 0'), findsOneWidget);
    expect(sheetBloc.isClosed, isTrue);
    // The sheet's own snackbar went with it.
    expect(find.text(_deleted), findsNothing);
    expect(t.takeException(), isNull);
    verifyNever(() => deleteOne(any()));
  });

  testWidgets('showHrNotificationsSideSheet without bloc and without '
      'onUnreadCount: the delete is sent once and the bloc closes', (t) async {
    await pumpApp(t, sheetOnlyPage());
    expect(built, isEmpty);
    await openSheet(t);
    expect(built, hasLength(1));
    final sheetBloc = built.single;
    await deleteFromMenu(t);
    await closeSheet(t);
    verify(() => deleteOne(any())).called(1);
    expect(sheetBloc.isClosed, isTrue);
    expect(t.takeException(), isNull);
    verifyNever(() => deleteOne(any()));
  });

  testWidgets('a delete sent on close that fails: no error on a closed bloc, '
      'no failure message (known limit, TAS-1010), and the bell follows the '
      'server read', (t) async {
    when(
      () => deleteOne(any()),
    ).thenAnswer((_) async => const Left(ServerFailure('permission-denied')));
    // The notification is still there on the server: the read after
    // closing says 1 again.
    answers = [() => Stream.value(1), () => Stream.value(1)];
    await pumpApp(t, bellPage());
    await openSheet(t);
    final sheetBloc = built[1];
    await deleteFromMenu(t);
    await closeSheet(t);
    verify(() => deleteOne(any())).called(1);
    expect(sheetBloc.isClosed, isTrue);
    expect(find.text(_failed), findsNothing);
    expect(find.text('bell 1'), findsOneWidget);
    expect(t.takeException(), isNull);
    verifyNever(() => deleteOne(any()));
  });

  testWidgets('the same failure without onUnreadCount: no error on a closed '
      'bloc', (t) async {
    when(
      () => deleteOne(any()),
    ).thenAnswer((_) async => const Left(ServerFailure('permission-denied')));
    await pumpApp(t, sheetOnlyPage());
    await openSheet(t);
    final sheetBloc = built.single;
    await deleteFromMenu(t);
    await closeSheet(t);
    verify(() => deleteOne(any())).called(1);
    expect(sheetBloc.isClosed, isTrue);
    expect(find.text(_failed), findsNothing);
    expect(t.takeException(), isNull);
  });

  // TAS-1017: the delete sent on close fails after the sheet has closed,
  // and the bell's server read has not answered yet. The sheet's bloc puts
  // the card back (unread count 1 again), and the bell must follow it
  // instead of staying on the lowered count until the server answers.
  testWidgets('a delete sent on close that fails after the sheet closed: '
      'the bell goes back to 1 before the server read answers', (t) async {
    final reply = Completer<Either<Failure, void>>();
    when(() => deleteOne(any())).thenAnswer((_) => reply.future);
    final pending = StreamController<int>();
    addTearDown(pending.close);
    answers = [() => Stream.value(1), () => pending.stream];
    await pumpApp(t, bellPage());
    await openSheet(t);
    final sheetBloc = built[1];
    await deleteFromMenu(t);
    await t.tap(find.byKey(const ValueKey('hr_notifications_close')));
    await t.pumpAndSettle();
    expect(sheet, findsNothing);
    verify(() => deleteOne(any())).called(1);
    expect(find.text('bell 0'), findsOneWidget);
    reply.complete(const Left(ServerFailure('permission-denied')));
    for (var i = 0; i < 3; i++) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pumpAndSettle();
    }
    expect(find.text('bell 1'), findsOneWidget);
    expect(sheetBloc.isClosed, isTrue);
    expect(find.text(_failed), findsNothing);
    expect(t.takeException(), isNull);
  });
}

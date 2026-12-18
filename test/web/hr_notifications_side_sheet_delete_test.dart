// TAS-661: the HR web side sheet keeps its «تراجع» undo; the delete is sent
// when the snackbar closes, and a failure after that shows an error and puts
// the card back, never «تم حذف الإشعار» a second time.
// TAS-593 review: the snackbar never times out, so closing the sheet while
// it is still up sends the delete too (once), unless it was undone.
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
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/web/hr_system/hr_notifications_side_sheet.dart';
import 'package:flutter/services.dart';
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

class _FakeDeleteParams extends Fake
    implements DeleteNotificationForUserParams {}

class _FakeGetParams extends Fake implements GetNotificationsParams {}

const _deleted = 'تم حذف الإشعار';
const _failed = 'تعذّر حذف الإشعار. حاول مرة أخرى.';

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeDeleteParams());
    registerFallbackValue(_FakeGetParams());
  });

  setUp(() {
    WebRuntimePolicy.debugIsWebOverride = true;
    hrNotificationsSheetDebugNow = () => DateTime(2026, 11, 30, 12);
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    WebRuntimePolicy.debugIsWebOverride = null;
    hrNotificationsSheetDebugNow = null;
  });

  final delegate = Delegate(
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

  final notification = NotificationEntity(
    id: 'n1',
    delegateUid: 'seed-fake-hr',
    organizationId: 'org',
    companyId: 'co',
    title: 'إشعار تجريبي',
    body: 'نص الإشعار',
    type: 'general',
    isRead: true,
    createdAt: DateTime(2026, 11, 30, 10),
  );
  final row = find.byKey(const ValueKey('hr_notification_row_n1'));

  Future<_MockDelete> open(WidgetTester t, Either<Failure, void> result) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final deleteOne = _MockDelete();
    when(() => deleteOne(any())).thenAnswer((_) async => result);
    final getAll = _MockGetAll();
    when(() => getAll(any())).thenAnswer((_) async => Right([notification]));
    final bloc =
        NotificationBloc(
          getNotifications: getAll,
          getUnreadCount: _MockUnread(),
          markNotificationRead: _MockMarkRead(),
          markAllNotificationsRead: _MockMarkAll(),
          deleteNotificationForUser: deleteOne,
          deleteAllNotificationsForUser: _MockDeleteAll(),
        )..add(
          const LoadNotifications(
            delegateUid: 'seed-fake-hr',
            organizationId: 'org',
          ),
        );
    addTearDown(bloc.close);

    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showHrNotificationsSideSheet(
                context,
                delegate: delegate,
                bloc: bloc,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(row, findsOneWidget);
    return deleteOne;
  }

  Future<void> deleteFromMenu(WidgetTester t) async {
    await t.tap(find.descendant(of: row, matching: find.byTooltip('المزيد')));
    await t.pumpAndSettle();
    await t.tap(find.text('حذف').last);
    await t.pumpAndSettle();
  }

  Future<void> closeSnackBar(WidgetTester t) async {
    await t.tap(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('undo keeps the card and sends no delete', (t) async {
    final deleteOne = await open(t, const Right(null));
    await deleteFromMenu(t);
    expect(find.text(_deleted), findsOneWidget);
    expect(row, findsNothing);
    await t.tap(find.text('تراجع'));
    await t.pumpAndSettle();
    expect(row, findsOneWidget);
    verifyNever(() => deleteOne(any()));
  });

  testWidgets('failure after the snackbar closed: error shown, card back', (
    t,
  ) async {
    final deleteOne = await open(
      t,
      const Left(ServerFailure('permission-denied')),
    );
    await deleteFromMenu(t);
    expect(find.text(_deleted), findsOneWidget);
    await closeSnackBar(t);
    verify(() => deleteOne(any())).called(1);
    expect(find.text(_failed), findsOneWidget);
    expect(find.text(_deleted), findsNothing);
    expect(row, findsOneWidget);
  });

  testWidgets('success after the snackbar closed: no second «تم الحذف»', (
    t,
  ) async {
    final deleteOne = await open(t, const Right(null));
    await deleteFromMenu(t);
    await closeSnackBar(t);
    verify(() => deleteOne(any())).called(1);
    expect(find.text(_deleted), findsNothing);
    expect(find.text(_failed), findsNothing);
    expect(row, findsNothing);
  });

  Future<void> closeSheet(WidgetTester t) async {
    final sheet = find.byKey(const ValueKey('hr_notifications_side_sheet'));
    Navigator.of(t.element(sheet)).pop();
    await t.pumpAndSettle();
    expect(sheet, findsNothing);
  }

  testWidgets('closing the sheet with the snackbar up sends the delete once', (
    t,
  ) async {
    final deleteOne = await open(t, const Right(null));
    await deleteFromMenu(t);
    expect(find.text(_deleted), findsOneWidget);
    verifyNever(() => deleteOne(any()));
    await closeSheet(t);
    verify(() => deleteOne(any())).called(1);
    // The sheet's own snackbar went with it; nothing is left on the page.
    expect(find.text(_deleted), findsNothing);
  });

  testWidgets('undo, then closing the sheet: no delete', (t) async {
    final deleteOne = await open(t, const Right(null));
    await deleteFromMenu(t);
    await t.tap(find.text('تراجع'));
    await t.pumpAndSettle();
    await closeSheet(t);
    verifyNever(() => deleteOne(any()));
  });

  // TAS-1008: Esc closes the sheet like the barrier and ×, through the same
  // pop, so the pending delete is sent too.
  testWidgets('Esc closes the sheet', (t) async {
    await open(t, const Right(null));
    final sheet = find.byKey(const ValueKey('hr_notifications_side_sheet'));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(sheet, findsNothing);
  });

  testWidgets('Esc with the snackbar up sends the delete once', (t) async {
    final deleteOne = await open(t, const Right(null));
    await deleteFromMenu(t);
    expect(find.text(_deleted), findsOneWidget);
    verifyNever(() => deleteOne(any()));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('hr_notifications_side_sheet')),
      findsNothing,
    );
    verify(() => deleteOne(any())).called(1);
  });
}

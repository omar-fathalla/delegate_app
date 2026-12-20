// TAS-825: «تعليم الكل كمقروء» in the HR web side sheet sends the unread
// ids on screen (own and shared), the button goes away at once, and a
// failure shows an error once and puts the unread rows back.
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

class _FakeMarkAllParams extends Fake
    implements MarkAllNotificationsReadParams {}

const _failed = 'تعذّر تعليم الإشعارات كمقروءة. حاول مرة أخرى.';

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeGetParams());
    registerFallbackValue(_FakeMarkAllParams());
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

  NotificationEntity n(String id, String delegateUid, {bool read = false}) =>
      NotificationEntity(
        id: id,
        delegateUid: delegateUid,
        organizationId: 'org',
        companyId: 'co',
        title: 'إشعار تجريبي $id',
        body: 'نص الإشعار',
        type: 'general',
        isRead: read,
        createdAt: DateTime(2026, 11, 30, 10),
      );
  final list = [
    n('own', 'seed-fake-hr'),
    n('shared', 'all'),
    n('old', 'seed-fake-hr', read: true),
  ];
  final markAllButton = find.byKey(const ValueKey('hr_notifications_mark_all'));

  Future<_MockMarkAll> open(
    WidgetTester t,
    Either<Failure, void> result,
  ) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final markAll = _MockMarkAll();
    when(() => markAll(any())).thenAnswer((_) async => result);
    final getAll = _MockGetAll();
    when(() => getAll(any())).thenAnswer((_) async => Right(list));
    final bloc =
        NotificationBloc(
          getNotifications: getAll,
          getUnreadCount: _MockUnread(),
          markNotificationRead: _MockMarkRead(),
          markAllNotificationsRead: markAll,
          deleteNotificationForUser: _MockDelete(),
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
    expect(markAllButton, findsOneWidget);
    return markAll;
  }

  testWidgets('sends the unread ids (own and shared); the button goes away', (
    t,
  ) async {
    final markAll = await open(t, const Right(null));
    await t.tap(markAllButton);
    await t.pumpAndSettle();

    final params =
        verify(() => markAll(captureAny())).captured.single
            as MarkAllNotificationsReadParams;
    expect(params.notificationIds, unorderedEquals(['own', 'shared']));
    expect(markAllButton, findsNothing);
    expect(find.text(_failed), findsNothing);
  });

  testWidgets('failure: error shown once, the button comes back', (t) async {
    await open(t, const Left(ServerFailure('permission-denied')));
    await t.tap(markAllButton);
    await t.pumpAndSettle();

    expect(find.text(_failed), findsOneWidget);
    expect(markAllButton, findsOneWidget);
  });
}

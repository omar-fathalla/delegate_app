import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/notifications/domain/usecases/delete_all_notifications_for_user.dart';
import 'package:delegate_app/features/notifications/domain/usecases/delete_notification_for_user.dart';
import 'package:delegate_app/features/notifications/domain/usecases/get_notifications.dart';
import 'package:delegate_app/features/notifications/domain/usecases/get_unread_count.dart';
import 'package:delegate_app/features/notifications/domain/usecases/mark_all_notifications_read.dart';
import 'package:delegate_app/features/notifications/domain/usecases/mark_notification_read.dart';
import 'package:delegate_app/features/notifications/presentation/widgets/notification_delete_result_listener.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/notifications/presentation/widgets/notification_list_item.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-356: the notification card is a Card.filled with the type icon on
/// primary, and deleting goes through the kit dialog (text buttons, the
/// confirm named after its result): cancel keeps it, delete sends the event.
class _MockBloc extends MockBloc<NotificationEvent, NotificationState>
    implements NotificationBloc {}

class _FakeEvent extends Fake implements NotificationEvent {}

class _MockDelete extends Mock implements DeleteNotificationForUser {}

class _MockDeleteAll extends Mock implements DeleteAllNotificationsForUser {}

class _MockGetAll extends Mock implements GetNotifications {}

class _MockUnread extends Mock implements GetUnreadCount {}

class _MockMarkRead extends Mock implements MarkNotificationRead {}

class _MockMarkAll extends Mock implements MarkAllNotificationsRead {}

class _FakeDeleteParams extends Fake
    implements DeleteNotificationForUserParams {}

class _FakeGetParams extends Fake implements GetNotificationsParams {}

Future<void> confirmDialog(WidgetTester t) async {
  final dialog = find.byKey(const Key('deleteNotificationDialog'));
  await t.tap(
    find.descendant(of: dialog, matching: find.byType(TextButton)).last,
  );
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeEvent());
    registerFallbackValue(_FakeDeleteParams());
    registerFallbackValue(_FakeGetParams());
  });

  final delegate = Delegate(
    uid: 'seed-fake-d',
    firstName: 'مندوب',
    middleName: '',
    lastName: 'تجريبي',
    fullName: 'مندوب تجريبي',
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
    role: UserRole.delegate,
  );

  NotificationEntity notificationOf(String type) => NotificationEntity(
    id: 'n1',
    delegateUid: 'seed-fake-d',
    organizationId: 'org',
    companyId: 'co',
    title: 'إشعار تجريبي',
    body: 'نص الإشعار',
    type: type,
    isRead: false,
    createdAt: DateTime(2026, 11, 26, 10),
  );

  late _MockBloc bloc;

  Future<void> pump(WidgetTester t, {String type = 'penalty'}) async {
    bloc = _MockBloc();
    when(() => bloc.state).thenReturn(NotificationInitial());
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Scaffold(
          body: BlocProvider<NotificationBloc>.value(
            value: bloc,
            child: NotificationListItem(
              notification: notificationOf(type),
              delegate: delegate,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('card: Card.filled, type icon on primary, unread dot', (t) async {
    await pump(t);
    expect(find.byType(Card), findsOneWidget);
    final cs = Theme.of(t.element(find.byType(Card))).colorScheme;
    // TAS-387: a penalty is in the «needs attention» family (error pair).
    final icon = t.widget<Icon>(find.byIcon(Icons.gavel_rounded));
    expect(icon.color, cs.onError);
    expect(find.byKey(const Key('notificationUnreadDot')), findsOneWidget);
  });

  // TAS-1168: an English sender name reordered the Arabic date beside it.
  testWidgets('sender and date are isolated from each other', (t) async {
    await pump(t);
    final line = t
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data ?? '')
        .singleWhere((s) => s.contains(' · '));
    expect(
      line,
      matches(RegExp('^\u2068[^\u2069]+\u2069 · \u2068[^\u2069]+\u2069\$')),
    );
  });

  testWidgets('delete opens the kit dialog; cancel keeps it', (t) async {
    await pump(t);
    // TAS-387: delete lives in the item's ⋮ menu (C-24), not on the card.
    await t.tap(find.byKey(const Key('notificationMenuButton')).first);
    await t.pumpAndSettle();
    await t.tap(find.text('حذف الإشعار').last);
    await t.pumpAndSettle();
    final dialog = find.byKey(const Key('deleteNotificationDialog'));
    expect(dialog, findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.byType(FilledButton)),
      findsNothing,
    );
    await t.tap(
      find.descendant(of: dialog, matching: find.byType(TextButton)).first,
    );
    await t.pumpAndSettle();
    expect(dialog, findsNothing);
    verifyNever(() => bloc.add(any(that: isA<DeleteNotificationRequested>())));
  });

  testWidgets('confirm sends DeleteNotificationRequested', (t) async {
    await pump(t);
    // TAS-387: delete lives in the item's ⋮ menu (C-24), not on the card.
    await t.tap(find.byKey(const Key('notificationMenuButton')).first);
    await t.pumpAndSettle();
    await t.tap(find.text('حذف الإشعار').last);
    await t.pumpAndSettle();
    final dialog = find.byKey(const Key('deleteNotificationDialog'));
    await t.tap(
      find.descendant(of: dialog, matching: find.byType(TextButton)).last,
    );
    await t.pumpAndSettle();
    verify(
      () => bloc.add(any(that: isA<DeleteNotificationRequested>())),
    ).called(1);
    // TAS-661: no «تم حذف الإشعار» at the tap; it waits for the result.
    expect(find.text('تم حذف الإشعار'), findsNothing);
  });

  group('TAS-661: the delete result decides the snackbar', () {
    late _MockDelete deleteOne;

    Future<NotificationBloc> pumpReal(
      WidgetTester t,
      Either<Failure, void> result,
    ) async {
      deleteOne = _MockDelete();
      when(() => deleteOne(any())).thenAnswer((_) async => result);
      final getAll = _MockGetAll();
      when(
        () => getAll(any()),
      ).thenAnswer((_) async => Right([notificationOf('penalty')]));
      final real =
          NotificationBloc(
            getNotifications: getAll,
            getUnreadCount: _MockUnread(),
            markNotificationRead: _MockMarkRead(),
            markAllNotificationsRead: _MockMarkAll(),
            deleteNotificationForUser: deleteOne,
            deleteAllNotificationsForUser: _MockDeleteAll(),
          )..add(
            const LoadNotifications(
              delegateUid: 'seed-fake-d',
              organizationId: 'org',
            ),
          );
      addTearDown(real.close);
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: BlocProvider<NotificationBloc>.value(
            value: real,
            child: NotificationDeleteResultListener(
              child: Scaffold(
                body: NotificationListItem(
                  notification: notificationOf('penalty'),
                  delegate: delegate,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      return real;
    }

    Future<void> confirmFromMenu(WidgetTester t) async {
      await t.tap(find.byKey(const Key('notificationMenuButton')).first);
      await t.pumpAndSettle();
      await t.tap(find.text('حذف الإشعار').last);
      await t.pumpAndSettle();
      await confirmDialog(t);
    }

    Future<void> confirmFromSwipe(WidgetTester t) async {
      // endToStart in RTL = drag towards the right edge.
      await t.drag(find.byType(Dismissible), const Offset(600, 0));
      await t.pumpAndSettle();
      await confirmDialog(t);
    }

    for (final (name, confirm) in [
      ('⋮ menu', confirmFromMenu),
      ('swipe', confirmFromSwipe),
    ]) {
      testWidgets('$name: failure shows the error, never «تم حذف الإشعار»', (
        t,
      ) async {
        final real = await pumpReal(
          t,
          const Left(ServerFailure('permission-denied')),
        );
        await confirm(t);
        verify(() => deleteOne(any())).called(1);
        expect(find.text('تم حذف الإشعار'), findsNothing);
        expect(find.text('تعذّر حذف الإشعار. حاول مرة أخرى.'), findsOneWidget);
        // The card is back in the bloc and the result was consumed.
        final state = real.state as NotificationLoaded;
        expect(state.notifications.map((n) => n.id), ['n1']);
        expect(state.deleteResult, isNull);
      });

      testWidgets('$name: success shows «تم حذف الإشعار» once', (t) async {
        await pumpReal(t, const Right(null));
        await confirm(t);
        expect(find.text('تم حذف الإشعار'), findsOneWidget);
        expect(find.text('تعذّر حذف الإشعار. حاول مرة أخرى.'), findsNothing);
      });
    }
  });

  testWidgets('each kind has its own colour family and a label (TAS-387)', (
    t,
  ) async {
    // Penalty = needs attention (error), task = work (primary).
    final cs = AppTheme.lightTheme().colorScheme;
    Future<Color?> fillFor(String type) async {
      await pump(t, type: type);
      await t.pumpAndSettle();
      final box = t.widget<Container>(
        find.byKey(const Key('notificationTypeIcon')),
      );
      return (box.decoration as BoxDecoration).color;
    }

    expect(await fillFor('penalty'), cs.error);
    expect(find.text('محتاج انتباهك'), findsOneWidget);
    expect(await fillFor('task'), cs.primary);
    expect(find.text('مطلوب منك'), findsOneWidget);
    // TAS-1191: what the base chain decided about a delegate request.
    expect(await fillFor('fathalla_request_changes'), cs.error);
    expect(await fillFor('fathalla_request_rejected'), cs.error);
    final sem = AppTheme.lightTheme().extension<TashilSemanticColors>()!;
    expect(await fillFor('fathalla_request_approved'), sem.success);
  });
}

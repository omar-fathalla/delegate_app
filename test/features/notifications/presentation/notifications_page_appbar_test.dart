import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/notifications/presentation/pages/notifications_page.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-621: on a 360dp phone the title «الإشعارات» is shown in full: the
/// «تعليم الكل كمقروء» action is an icon button with that tooltip.
class _MockBloc extends MockBloc<NotificationEvent, NotificationState>
    implements NotificationBloc {}

class _FakeEvent extends Fake implements NotificationEvent {}

void main() {
  setUpAll(() => registerFallbackValue(_FakeEvent()));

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

  NotificationEntity unread(String id) => NotificationEntity(
    id: id,
    delegateUid: 'seed-fake-d',
    organizationId: 'org',
    companyId: 'co',
    title: 'إشعار تجريبي',
    body: 'نص الإشعار',
    type: 'general',
    isRead: false,
    createdAt: DateTime(2026, 11, 26, 10),
  );

  late _MockBloc bloc;

  Future<void> pump(
    WidgetTester t, {
    double textScale = 1,
    int unreadCount = 1,
  }) async {
    bloc = _MockBloc();
    when(() => bloc.state).thenReturn(
      NotificationLoaded(
        notifications: [unread('n1')],
        unreadCount: unreadCount,
      ),
    );
    sl.allowReassignment = true;
    // TAS-626: registered first so it runs last (tear-downs run in reverse):
    // the bloc is unregistered, then reassignment is switched off again.
    addTearDown(() => sl.allowReassignment = false);
    sl.registerFactory<NotificationBloc>(() => bloc);
    addTearDown(() => sl.unregister<NotificationBloc>());
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: NotificationsPage(delegate: delegate),
      ),
    );
    await t.pump();
  }

  for (final scale in [1.0, 1.3]) {
    testWidgets('360dp, text x$scale: the title is not cut', (t) async {
      await pump(t, textScale: scale);
      final l10n = lookupAppLocalizations(const Locale('ar'));
      final title = find.descendant(
        of: find.byType(AppBar),
        matching: find.text(l10n.notifications),
      );
      expect(title, findsOneWidget);
      final p = t.renderObject<RenderParagraph>(title);
      expect(p.didExceedMaxLines, isFalse);
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMaxIntrinsicWidth(800) - 0.5),
      );
    });
  }

  testWidgets('mark all read is an icon with its label as tooltip', (t) async {
    await pump(t);
    final l10n = lookupAppLocalizations(const Locale('ar'));
    final button = find.byKey(const Key('notifications_mark_all_read'));
    expect(t.widget<IconButton>(button).tooltip, l10n.markAllRead);
    expect(find.byTooltip(l10n.markAllRead), findsOneWidget);
    await t.tap(button);
    verify(() => bloc.add(any(that: isA<MarkAllAsRead>()))).called(1);
  });

  testWidgets('no unread: no «mark all read» button', (t) async {
    await pump(t, unreadCount: 0);
    expect(find.byKey(const Key('notifications_mark_all_read')), findsNothing);
  });
}

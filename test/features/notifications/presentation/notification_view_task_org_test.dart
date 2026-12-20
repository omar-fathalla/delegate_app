import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/notifications/presentation/widgets/notification_list_item.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TAS-532: «عرض المهمة» in the in-app list carries the task's chain
/// (`?org=`), so a task of another chain is not read from the current one.
class _MockBloc extends MockBloc<NotificationEvent, NotificationState>
    implements NotificationBloc {}

class _FakeEvent extends Fake implements NotificationEvent {}

Delegate _viewer(UserRole role) => Delegate(
  uid: 'seed-fake-u',
  firstName: 'Fake',
  middleName: '',
  lastName: 'User',
  fullName: 'Fake User',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01500000000',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'org',
  organizationName: 'Org',
  companyUID: 'co',
  companyName: 'Co',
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
  role: role,
);

NotificationEntity _task({String organizationId = 'o2'}) => NotificationEntity(
  id: 'n1',
  delegateUid: 'seed-fake-u',
  organizationId: organizationId,
  companyId: 'co',
  title: 'مهمة جديدة',
  body: 'نص',
  type: 'task',
  taskId: 't1',
  isRead: false,
  createdAt: DateTime(2026, 12, 14, 10),
);

void main() {
  setUpAll(() => registerFallbackValue(_FakeEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> openTask(WidgetTester t, NotificationEntity alert) async {
    final bloc = _MockBloc();
    when(() => bloc.state).thenReturn(NotificationInitial());
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: BlocProvider<NotificationBloc>.value(
              value: bloc,
              child: NotificationListItem(
                notification: alert,
                delegate: _viewer(UserRole.delegate),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/tasks/:taskId',
          builder: (_, state) => Scaffold(
            body: Text(
              'task ${state.pathParameters['taskId']} '
              'org=${state.uri.queryParameters['org'] ?? 'none'} '
              'extra=${state.extra is Delegate ? (state.extra! as Delegate).uid : 'none'}',
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await t.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.lightTheme(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        routerConfig: router,
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('مهمة جديدة'));
    await t.pumpAndSettle();
    await t.tap(find.text('عرض المهمة'));
    await t.pumpAndSettle();
  }

  testWidgets('«عرض المهمة» passes the task chain as ?org=', (t) async {
    await openTask(t, _task());
    expect(find.text('task t1 org=o2 extra=seed-fake-u'), findsOneWidget);
  });

  testWidgets('an old alert without a chain opens /tasks/<id> as before', (
    t,
  ) async {
    await openTask(t, _task(organizationId: ''));
    expect(find.text('task t1 org=none extra=seed-fake-u'), findsOneWidget);
  });
}

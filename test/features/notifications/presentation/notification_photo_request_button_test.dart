import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/notifications/presentation/widgets/notification_list_item.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TAS-584: a photo-permission alert in the in-app list opens its request
/// on the screen the viewer's role reviews it on (same helper as the push).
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

NotificationEntity _alert({String? permissionId = 'pp1'}) => NotificationEntity(
  id: 'n1',
  delegateUid: 'seed-fake-u',
  organizationId: 'org',
  companyId: 'co',
  title: 'تمت الموافقة على إذن التصوير',
  body: 'نص',
  type: 'photo_permission',
  permissionId: permissionId,
  isRead: false,
  createdAt: DateTime(2026, 11, 29, 10),
);

PhotoPermission _rejected() => PhotoPermission(
  uid: 'pp1',
  organizationUID: 'org',
  companyUID: 'co',
  companyName: 'Co',
  branchIds: const [],
  branchNames: const [],
  startDate: DateTime(2026, 11, 29),
  endDate: DateTime(2026, 11, 30),
  status: 'rejected',
  requestedBy: 'seed-fake-u',
  createdAt: DateTime(2026, 11, 28),
  updatedAt: DateTime(2026, 11, 28),
  isSupervisorEnabled: true,
);

void main() {
  setUpAll(() => registerFallbackValue(_FakeEvent()));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<GoRouter> pump(
    WidgetTester t, {
    required Delegate viewer,
    NotificationEntity? alert,
    PhotoPermission? permission,
  }) async {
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
                notification: alert ?? _alert(),
                delegate: viewer,
                loadPhotoPermission: (_) async => permission,
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/photo-permissions/supervisor',
          builder: (_, state) => Scaffold(
            body: Text(
              'supervisor ${state.uri.queryParameters['permissionId']}',
            ),
          ),
        ),
      ],
    );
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
    // The actions show once the card is opened (like «عرض المهمة»).
    await t.tap(find.text('تمت الموافقة على إذن التصوير'));
    await t.pumpAndSettle();
    return router;
  }

  final button = find.byKey(const ValueKey('notification_view_photo_request'));

  testWidgets('company admin: «عرض الطلب» opens the supervisor list on it', (
    t,
  ) async {
    await pump(t, viewer: _viewer(UserRole.admin));
    expect(button, findsOneWidget);
    expect(find.text('عرض الطلب'), findsOneWidget);
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.text('supervisor pp1'), findsOneWidget);
  });

  testWidgets('delegate on a rejected request: a short message, no page', (
    t,
  ) async {
    await pump(t, viewer: _viewer(UserRole.delegate), permission: _rejected());
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.text('لا يمكن فتح هذا الطلب للتصوير الآن.'), findsOneWidget);
    expect(find.textContaining('supervisor'), findsNothing);
  });

  testWidgets('super admin: no screen for the role, so no button', (t) async {
    await pump(t, viewer: _viewer(UserRole.superAdmin));
    expect(button, findsNothing);
  });

  testWidgets('an alert without permissionId has no button', (t) async {
    await pump(
      t,
      viewer: _viewer(UserRole.admin),
      alert: _alert(permissionId: null),
    );
    expect(button, findsNothing);
  });
}

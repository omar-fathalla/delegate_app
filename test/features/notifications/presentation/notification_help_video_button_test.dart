import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/notifications/data/models/notification_model.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/notifications/presentation/widgets/notification_list_item.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-1106: a «new guide video» alert opens «شرح التطبيق» on its video, and
/// a title with «تحديث» does not turn it into a store update.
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

void main() {
  final l10n = AppLocalizationsAr();
  setUpAll(() => registerFallbackValue(_FakeEvent()));

  Future<List<String>> pump(WidgetTester t, UserRole role) async {
    final bloc = _MockBloc();
    when(() => bloc.state).thenReturn(NotificationInitial());
    final opened = <String>[];
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: NotificationListItem(
              // Through the cache format: the video id survives it.
              notification: NotificationModel.fromJson(
                NotificationModel(
                  id: 'n1',
                  delegateUid: 'delegates',
                  organizationId: '',
                  companyId: '',
                  title: 'فيديو جديد: تحديث البيانات',
                  body: 'نص',
                  type: 'help_video',
                  videoId: 'v1',
                  isRead: false,
                  createdAt: DateTime(2026, 12, 22),
                ).toJson(),
              ),
              delegate: _viewer(role),
              isFirst: true,
            ),
          ),
        ),
        GoRoute(
          path: '/help-videos',
          builder: (_, state) {
            opened.add('${state.uri}');
            return const Text('guide');
          },
        ),
      ],
    );
    await t.pumpWidget(
      BlocProvider<NotificationBloc>.value(
        value: bloc,
        child: MaterialApp.router(
          theme: AppTheme.lightTheme(),
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          routerConfig: router,
        ),
      ),
    );
    await t.pumpAndSettle();
    return opened;
  }

  testWidgets('a delegate opens the video', (t) async {
    final opened = await pump(t, UserRole.delegate);
    expect(find.text(l10n.updateAppNow), findsNothing);
    await t.tap(find.text(l10n.helpVideosWatch));
    await t.pumpAndSettle();
    expect(opened, ['/help-videos?video=v1']);
  });

  testWidgets('a role without the page has no button', (t) async {
    await pump(t, UserRole.hr);
    expect(find.text(l10n.helpVideosWatch), findsNothing);
    expect(find.text(l10n.updateAppNow), findsNothing);
  });
}

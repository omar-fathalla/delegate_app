// TAS-904: in English the organization admin and the branches marketing
// manager saw Arabic in the shell: the AppBar title of the photo
// permissions / penalties tabs, those two NavigationBar labels, and the
// main menu semantics label. They now come from AppLocalizations.
//
// The shell is the real AdminMainScreen; every tab is a placeholder
// (AdminMainScreen.debugScreens) so the test needs no Firebase data.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_main_screen.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:firebase_core/firebase_core.dart';
// Transitive test helper of firebase_core (fake Firebase app, no network).
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNotificationBloc
    extends MockBloc<NotificationEvent, NotificationState>
    implements NotificationBloc {}

final _arabic = RegExp(r'[؀-ۿ]');

Delegate _person(UserRole role) => Delegate(
  uid: 'seed-fake-tas904-${role.name}',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Staff',
  fullName: 'Fake Staff TAS-904',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000904',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-hr-org',
  organizationName: 'Fake Test Organization',
  companyUID: role == UserRole.organizationAdmin ? '' : 'seed-fake-co-alpha',
  companyName: 'Fake Company Alpha',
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
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpShell(WidgetTester t, UserRole role, Locale locale) async {
  t.view.physicalSize = const Size(360, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    // The test font draws every glyph as a full square.
    if (details.exceptionAsString().contains('overflowed')) return;
    original?.call(details);
  };
  addTearDown(() => FlutterError.onError = original);
  AdminMainScreen.debugScreens = (_) => [
    for (var i = 0; i < 4; i++) Center(child: Text('tab $i')),
  ];
  addTearDown(() => AdminMainScreen.debugScreens = null);
  await t.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AdminMainScreen(delegate: _person(role)),
    ),
  );
  await _settle(t);
}

List<String> _navLabels(WidgetTester t) => t
    .widgetList<NavigationDestination>(find.byType(NavigationDestination))
    .map((d) => d.label)
    .toList();

String _appBarTitle(WidgetTester t) {
  final texts = t
      .widgetList<Text>(
        find.descendant(of: find.byType(AppBar), matching: find.byType(Text)),
      )
      .map((w) => w.data ?? '')
      .where((s) => s.isNotEmpty)
      .toList();
  return texts.join(' | ');
}

void main() {
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WebRuntimePolicy.debugIsWebOverride = false;
    sl.allowReassignment = true;
    final notifications = _FakeNotificationBloc();
    whenListen(
      notifications,
      const Stream<NotificationState>.empty(),
      initialState: NotificationInitial(),
    );
    sl.registerFactory<NotificationBloc>(() => notifications);
  });

  tearDown(() => WebRuntimePolicy.debugIsWebOverride = null);

  for (final role in [
    UserRole.organizationAdmin,
    UserRole.branchesMarketingManager,
  ]) {
    testWidgets('${role.name}: English shell has no Arabic in tabs or titles', (
      t,
    ) async {
      await _pumpShell(t, role, const Locale('en'));

      final labels = _navLabels(t);
      expect(labels, hasLength(4));
      expect(labels, contains('Photo permissions'));
      expect(labels, contains('Penalties'));
      for (final l in labels) {
        expect(_arabic.hasMatch(l), isFalse, reason: 'tab label "$l"');
      }

      for (var i = 0; i < 4; i++) {
        await t.tap(find.byType(NavigationDestination).at(i));
        await _settle(t);
        final title = _appBarTitle(t);
        expect(
          _arabic.hasMatch(title),
          isFalse,
          reason: 'AppBar on tab $i: "$title"',
        );
      }

      expect(find.bySemanticsLabel(RegExp('القائمة الرئيسية')), findsNothing);
    });

    testWidgets('${role.name}: Arabic shell keeps the Arabic labels', (
      t,
    ) async {
      await _pumpShell(t, role, const Locale('ar'));

      final labels = _navLabels(t);
      expect(labels, contains('أذونات التصوير'));
      expect(labels, contains('الغرامات'));

      await t.tap(find.byType(NavigationDestination).at(3));
      await _settle(t);
      expect(_appBarTitle(t), contains('المخالفات والغرامات'));
    });
  }
}

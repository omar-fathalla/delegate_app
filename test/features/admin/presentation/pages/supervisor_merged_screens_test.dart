// TAS-1129: the company supervisor's merged «الطلبات» and «طلبات فك وربط
// الأجهزة». Fake data only; the list screens inside are the real ones.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_home_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_main_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/supervisor_devices_screen.dart';
import 'package:delegate_app/features/admin/presentation/pages/supervisor_requests_screen.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_merged_tabs.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRepo extends Fake implements DelegateSubscriptionRepository {
  int listens = 0;
  List<DelegateSubscriptionRequest> requests = const [];

  @override
  Stream<List<DelegateSubscriptionRequest>> getSubscriptionRequestsStream({
    SubscriptionRequestStatus? statusFilter,
    String? organizationUID,
    String? companyUID,
    int? limit,
  }) {
    listens++;
    return Stream.value(requests);
  }
}

DelegateSubscriptionRequest _request(String id, String type) =>
    DelegateSubscriptionRequest(
      id: id,
      requestType: type,
      supervisorUid: 'seed-fake-tas1129-sup',
      supervisorName: 'مشرف تجريبي',
      supervisorPhone: '01000001129',
      companyUID: 'co-1129',
      companyName: 'Fake Co 1129',
      organizationUID: 'org-1129',
      organizationName: 'Fake Org',
      firstName: 'مندوب',
      secondName: '',
      thirdName: '',
      fullName: 'مندوب تجريبي',
      phoneNumber: '01000001130',
      nationalId: '00000000001130',
      profileImageUrl: '',
      nationalIdFrontUrl: '',
      nationalIdBackUrl: '',
      paymentMethod: SubscriptionPaymentMethod.paymob,
      subscriptionCycle: '2026',
      cycleStartDate: DateTime(2026),
      cycleEndDate: DateTime(2026, 12, 31),
      status: SubscriptionRequestStatus.pending,
      createdAt: DateTime(2026, 11),
    );

class _FakeNotificationBloc
    extends MockBloc<NotificationEvent, NotificationState>
    implements NotificationBloc {}

final _supervisor = Delegate(
  uid: 'seed-fake-tas1129-sup',
  firstName: 'مشرف',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مشرف تجريبي',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000001129',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'org-1129',
  organizationName: 'Fake Org',
  companyUID: 'co-1129',
  companyName: 'Fake Co 1129',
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
  role: UserRole.admin,
);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(412, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  // The test font is wider than Cairo; overflow is checked on the emulator.
  final original = FlutterError.onError;
  FlutterError.onError = (d) {
    if (!d.exceptionAsString().contains('overflowed')) original?.call(d);
  };
  addTearDown(() => FlutterError.onError = original);
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(),
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: home,
    ),
  );
  await _settle(t);
}

void main() {
  late _FakeRepo repo;
  late FakeFirebaseFirestore db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    WebRuntimePolicy.debugIsWebOverride = false;
    sl.allowReassignment = true;
    repo = _FakeRepo();
    sl.registerSingleton<DelegateSubscriptionRepository>(repo);
    db = FakeFirebaseFirestore();
  });

  tearDown(() {
    WebRuntimePolicy.debugReset();
    sl.unregister<DelegateSubscriptionRepository>();
  });

  group('الطلبات', () {
    Future<(ValueNotifier<int>, ShellFabSlot)> pump(WidgetTester t) async {
      await db.collection('leave_requests').add({
        'companyUID': 'co-1129',
        'delegateName': 'مندوب إجازة',
        'status': 'pending',
        'createdAt': Timestamp.now(),
      });
      final section = ValueNotifier(0);
      final slot = ShellFabSlot();
      await _pump(
        t,
        ShellFabHost(
          slot: slot,
          child: Scaffold(
            body: SupervisorRequestsScreen(
              delegate: _supervisor,
              section: section,
              pendingLeaves: ValueNotifier(1),
              pendingSubscriptions: ValueNotifier(2),
              pendingFathalla: ValueNotifier(3),
              firestore: db,
            ),
          ),
        ),
      );
      return (section, slot);
    }

    testWidgets('each tab has its count; the FAB is on the leaves tab only', (
      t,
    ) async {
      final (section, slot) = await pump(t);
      final tabs = find.byKey(const Key('supervisor_requests_tabs'));
      for (final n in ['1', '2', '3']) {
        expect(
          find.descendant(of: tabs, matching: find.textContaining(n)),
          findsOneWidget,
        );
      }
      expect(find.text('مندوب إجازة'), findsOneWidget);
      expect(find.text('إدارة الأرصدة'), findsOneWidget);
      expect(slot.value, isNotNull);
      expect(repo.listens, 0, reason: 'a tab not opened reads nothing');

      await t.tap(
        find.byKey(const Key('supervisor_requests_tab_subscriptions')),
      );
      await _settle(t);
      expect(section.value, 1);
      expect(slot.value, isNull);
      expect(
        find.byKey(const Key('subscription_requests_status_group')),
        findsOneWidget,
      );

      await t.tap(find.byKey(const Key('supervisor_requests_tab_leaves')));
      await _settle(t);
      expect(slot.value, isNotNull);
      expect(find.text('مندوب إجازة'), findsOneWidget);
    });

    testWidgets('the shell opens the subscriptions tab; searching there keeps '
        'one listener', (t) async {
      final (section, slot) = await pump(t);
      section.value = SupervisorRequestsScreen.subscriptionsSection;
      await _settle(t);
      expect(slot.value, isNull);
      await t.enterText(find.byType(TextField), 'x');
      await _settle(t);
      expect(find.text('x'), findsOneWidget);
      expect(repo.listens, 1);
    });
  });

  // TAS-1191.
  testWidgets('الطلبات: the third tab has the base-chain requests', (t) async {
    await db.doc('config/subscriptions').set({
      'freeChainOrgUids': ['base-1191'],
    });
    await db.doc('organizations/base-1191').set({'name': 'فتح الله'});
    for (final co in ['co-1129', 'co-other']) {
      await db.doc('organizations/base-1191/companies/$co/requests/r').set({
        'actionType': 'suspend',
        'status': 'pending',
        'targetDelegateName': 'مندوب $co',
        'updatedAt': Timestamp.now(),
      });
    }
    await _pump(
      t,
      ShellFabHost(
        slot: ShellFabSlot(),
        child: Scaffold(
          body: SupervisorRequestsScreen(
            delegate: _supervisor,
            section: ValueNotifier(SupervisorRequestsScreen.fathallaSection),
            pendingLeaves: ValueNotifier(0),
            pendingSubscriptions: ValueNotifier(0),
            pendingFathalla: ValueNotifier(0),
            firestore: db,
          ),
        ),
      ),
    );
    expect(find.text('مندوب co-1129'), findsOneWidget);
    expect(find.text('مندوب co-other'), findsNothing);
  });

  group('طلبات فك وربط الأجهزة', () {
    Future<void> pump(WidgetTester t, {int tab = 0}) async {
      await db.collection('device_unbind_requests').add({
        'scopeKeys': ['co:co-1129'],
        'companyUID': 'co-1129',
        'delegateName': 'مندوب الفك',
        'status': 'pending',
        'createdAt': Timestamp.now(),
      });
      final delegates = db.collection(
        'organizations/org-1129/companies/co-1129/delegates',
      );
      await delegates.doc('a').set({
        'uid': 'a',
        'fullName': 'مندوب مربوط',
        'companyUID': 'co-1129',
        'boundDeviceId': 'dev-a',
      });
      await delegates.doc('b').set({
        'uid': 'b',
        'fullName': 'مندوب متاح',
        'companyUID': 'co-1129',
      });
      for (final (co, name) in [
        ('co-1129', 'مندوب التزييف'),
        ('co-other', 'مندوب شركة تانية'),
      ]) {
        await db.collection('security_audit_logs').add({
          'companyUID': co,
          'delegateUid': name,
          'delegateName': name,
          'timestamp': Timestamp.now(),
        });
      }
      await _pump(
        t,
        SupervisorDevicesScreen(
          delegate: _supervisor,
          pendingUnbinds: ValueNotifier(1),
          initialTab: tab,
          firestore: db,
        ),
      );
    }

    final export = find.byKey(const Key('supervisor_devices_export'));

    testWidgets('unbind requests first, with the counts on the filters', (
      t,
    ) async {
      await pump(t);
      expect(find.text('طلبات فك وربط الأجهزة'), findsOneWidget);
      expect(find.text('مندوب الفك'), findsOneWidget);
      expect(find.textContaining('المعتمدة'), findsOneWidget);
      expect(find.text('تحتاج إجراء من الإدارة'), findsNothing);
      expect(export, findsNothing);
    });

    testWidgets('bound devices tab filters by state', (t) async {
      await pump(t, tab: SupervisorDevicesScreen.bindingTab);
      expect(find.text('مندوب مربوط'), findsOneWidget);
      expect(find.text('مندوب متاح'), findsOneWidget);
      await t.tap(find.textContaining('متاح للربط').first);
      await _settle(t);
      expect(find.text('مندوب مربوط'), findsNothing);
      expect(find.text('مندوب متاح'), findsOneWidget);
      expect(export, findsNothing);
    });

    testWidgets('audit tab: own company only, export on, no old switcher', (
      t,
    ) async {
      await pump(t, tab: SupervisorDevicesScreen.auditTab);
      expect(find.textContaining('مندوب التزييف'), findsWidgets);
      expect(find.textContaining('مندوب شركة تانية'), findsNothing);
      expect(t.widget<IconButton>(export).onPressed, isNotNull);
      expect(find.text('ربط أجهزة المناديب'), findsNothing);

      await t.tap(find.byKey(const Key('supervisor_devices_refresh')));
      await _settle(t);
      expect(find.textContaining('مندوب التزييف'), findsWidgets);
      expect(t.widget<IconButton>(export).onPressed, isNotNull);

      await t.enterText(find.byType(TextField), 'لا يوجد');
      await _settle(t);
      expect(t.widget<IconButton>(export).onPressed, isNull);
    });
  });

  testWidgets('home card: the badge leaves out doc_reupload requests, like the '
      'tab it opens', (t) async {
    repo.requests = [
      _request('r1', 'new_delegate'),
      _request('r2', 'new_delegate'),
      _request('r3', kRequestTypeDocReupload),
    ];
    await _pump(
      t,
      Scaffold(
        body: SingleChildScrollView(
          child: AdminHomeQuickActions(adminDelegate: _supervisor),
        ),
      ),
    );
    final badge = t.widget<Badge>(
      find.byKey(const Key('admin_home_requests_badge')),
    );
    expect((badge.label! as Text).data, contains('2'));
  });

  testWidgets('shell: badge is the sum, the scope opens the subscriptions tab, '
      'the menu value opens the devices screen', (t) async {
    final notifications = _FakeNotificationBloc();
    whenListen(
      notifications,
      const Stream<NotificationState>.empty(),
      initialState: NotificationInitial(),
    );
    sl.registerFactory<NotificationBloc>(() => notifications);
    addTearDown(() => sl.unregister<NotificationBloc>());
    AdminMainScreen.debugPendingCounts = (c) => Stream.value(switch (c) {
      'leave_requests' => 1,
      'delegate_requests' => 4,
      _ => 0,
    });
    AdminMainScreen.debugScreens = (_) => [
      Builder(
        builder: (context) => TextButton(
          onPressed: SupervisorRequestsScope.maybeOf(
            context,
          )!.openSubscriptions,
          child: const Text('open'),
        ),
      ),
      const SizedBox(),
      const SizedBox(),
      const Text('requests'),
    ];
    addTearDown(() {
      AdminMainScreen.debugPendingCounts = null;
      AdminMainScreen.debugScreens = null;
    });
    await _pump(t, AdminMainScreen(delegate: _supervisor));
    expect(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('5')),
      findsWidgets,
    );
    await t.tap(find.text('open'));
    await _settle(t);
    expect(
      t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );
  });
}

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

Future<void> _pumpShell(
  WidgetTester t,
  UserRole role,
  Locale locale, {
  Delegate? person,
}) async {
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
      home: AdminMainScreen(delegate: person ?? _person(role)),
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

  // TAS-953: the header menu of the global staff, the chain admin and the
  // branches marketing manager. No organizationUID, so buildBadgeIcon needs
  // no Firestore; the chain admin also with a companyUID (renewal and
  // payment history items).
  final menuCases = <String, Delegate>{
    'superAdmin': _staff(UserRole.superAdmin),
    'technicalSupport': _staff(UserRole.technicalSupport),
    'organizationAdmin': _staff(UserRole.organizationAdmin),
    'organizationAdmin+company': _staff(
      UserRole.organizationAdmin,
      companyUID: 'seed-fake-co-alpha',
    ),
    'branchesMarketingManager': _staff(UserRole.branchesMarketingManager),
  };

  // The Arabic menu before TAS-953, item by item (Maestro taps these texts).
  const arabicMenus = <String, List<(String, String)>>{
    'superAdmin': [
      ('profile', 'الملف الشخصي'),
      ('delegate_subscriptions', 'طلبات اشتراك واعتماد المناديب'),
      ('super_admin_hr_system', 'نظام HR (HR System)'),
      ('device_unbind_requests', 'طلبات فك وربط الأجهزة'),
      ('branch_location_reports', 'بلاغات أماكن الفروع'),
      ('anti_fraud', 'تدقيق الأمان ومكافحة الاحتيال'),
      ('super_admin_photos_and_permissions', 'الصور وأذونات التصوير'),
      ('branches', 'الفروع'),
      ('branch_attendance', 'متابعة حضور الفروع'),
      ('session_control', 'إدارة جلسات المناديب والخروج الإجباري'),
      ('create_admin', 'إنشاء أدمن'),
      ('manage_delegates', 'المناديب — تعديل وإيقاف'),
      ('manage_marketing', 'إدارة موظفي التسويق'),
      ('manage_feedbacks', 'إدارة المقترحات'),
      ('receipts_report', 'تقرير إيصالات الدفع الإلكتروني'),
      ('collections', 'التحصيلات والفواتير'),
      ('wallets_management', 'إدارة المحافظ والمستحقات'),
      ('private_label_hub', 'مركز العلامة الخاصة (Private Label)'),
      ('penalty_rules_catalog', 'لائحة الغرامات والجزاءات'),
      ('settings', 'الإعدادات'),
    ],
    'technicalSupport': [
      ('profile', 'الملف الشخصي'),
      ('delegate_subscriptions', 'طلبات اشتراك واعتماد المناديب'),
      ('hr_attendance', 'سجل الحضور والانصراف'),
      ('delegate_tracking', 'التتبع المباشر'),
      ('leaves_and_excuses', 'طلبات الإجازات والأعذار'),
      ('monthly_payroll', 'مسير الرواتب والعمولات'),
      ('device_unbind_requests', 'طلبات فك وربط الأجهزة'),
      ('branch_location_reports', 'بلاغات أماكن الفروع'),
      ('anti_fraud', 'تدقيق الأمان ومكافحة الاحتيال'),
      ('field_photos', 'الصور والزيارات الميدانية'),
      ('attendance_adjustments', 'سجل تعديلات الحضور والانصراف'),
      ('branches', 'الفروع'),
      ('branch_attendance', 'متابعة حضور الفروع'),
      ('manage_delegates', 'المناديب — تعديل وإيقاف'),
      ('photo_permissions', 'أذونات التصوير'),
      ('manage_marketing', 'إدارة موظفي التسويق'),
      ('manage_feedbacks', 'إدارة المقترحات'),
      ('send_notification', 'إرسال إشعار جديد'),
      ('penalty_rules_catalog', 'لائحة الغرامات والجزاءات'),
      ('penalties_management', 'نظام الغرامات والمخالفات'),
      ('settings', 'الإعدادات'),
    ],
    'organizationAdmin': [
      ('profile', 'الملف الشخصي'),
      ('delegate_subscriptions', 'طلبات اشتراك واعتماد المناديب'),
      ('hr_attendance', 'سجل الحضور والانصراف'),
      ('delegate_tracking', 'التتبع المباشر'),
      ('leaves_and_excuses', 'طلبات الإجازات والأعذار'),
      ('monthly_payroll', 'مسير الرواتب والعمولات'),
      ('device_unbind_requests', 'طلبات فك وربط الأجهزة'),
      ('branch_location_reports', 'بلاغات أماكن الفروع'),
      ('anti_fraud', 'تدقيق الأمان ومكافحة الاحتيال'),
      ('field_photos', 'الصور والزيارات الميدانية'),
      ('attendance_adjustments', 'سجل تعديلات الحضور والانصراف'),
      ('penalty_rules_catalog', 'لائحة الغرامات والجزاءات'),
      ('settings', 'الإعدادات'),
    ],
    'organizationAdmin+company': [
      ('profile', 'الملف الشخصي'),
      ('delegate_subscriptions', 'طلبات اشتراك واعتماد المناديب'),
      ('delegate_renewal', 'تجديد المناديب'),
      ('company_payment_history', 'سجل المدفوعات'),
      ('hr_attendance', 'سجل الحضور والانصراف'),
      ('delegate_tracking', 'التتبع المباشر'),
      ('leaves_and_excuses', 'طلبات الإجازات والأعذار'),
      ('monthly_payroll', 'مسير الرواتب والعمولات'),
      ('device_unbind_requests', 'طلبات فك وربط الأجهزة'),
      ('branch_location_reports', 'بلاغات أماكن الفروع'),
      ('anti_fraud', 'تدقيق الأمان ومكافحة الاحتيال'),
      ('field_photos', 'الصور والزيارات الميدانية'),
      ('attendance_adjustments', 'سجل تعديلات الحضور والانصراف'),
      ('penalty_rules_catalog', 'لائحة الغرامات والجزاءات'),
      ('settings', 'الإعدادات'),
    ],
    'branchesMarketingManager': [
      ('profile', 'الملف الشخصي'),
      ('tasks', 'إدارة المهام'),
      ('search', 'الاستعلامات والبحث'),
      ('permissions_report', 'تقرير أذونات التصوير'),
      ('private_label_hub', 'مركز العلامة الخاصة (Private Label)'),
      ('penalty_rules_catalog', 'لائحة الغرامات والجزاءات'),
      ('logout', 'تسجيل الخروج'),
      ('settings', 'الإعدادات'),
    ],
  };

  for (final MapEntry(key: name, value: person) in menuCases.entries) {
    testWidgets('$name: English header menu has no Arabic, settings last', (
      t,
    ) async {
      await _pumpShell(t, person.role, const Locale('en'), person: person);
      final menu = await _openMenu(t);
      expect(
        menu.map((e) => e.$1).toList(),
        arabicMenus[name]!.map((e) => e.$1).toList(),
        reason: 'same items, same order (routing is on the value)',
      );
      expect(menu.last.$1, 'settings');
      for (final (value, text) in menu) {
        expect(text, isNotEmpty, reason: value);
        expect(_arabic.hasMatch(text), isFalse, reason: '$value: "$text"');
      }
    });

    testWidgets('$name: Arabic header menu is unchanged', (t) async {
      await _pumpShell(t, person.role, const Locale('ar'), person: person);
      expect(await _openMenu(t), arabicMenus[name]);
    });
  }
}

Delegate _staff(UserRole role, {String companyUID = ''}) {
  final d = _person(role);
  return Delegate(
    uid: d.uid,
    firstName: d.firstName,
    middleName: d.middleName,
    lastName: d.lastName,
    fullName: d.fullName,
    nationalityID: d.nationalityID,
    motherName: d.motherName,
    city: d.city,
    phoneNumber: d.phoneNumber,
    gender: d.gender,
    position: d.position,
    birthDate: d.birthDate,
    organizationUID: '',
    organizationName: d.organizationName,
    companyUID: companyUID,
    companyName: d.companyName,
    status: d.status,
    delegatePublicId: d.delegatePublicId,
    allReceiptCodes: d.allReceiptCodes,
    createdAt: d.createdAt,
    createdBy: d.createdBy,
    hasPendingUpdate: d.hasPendingUpdate,
    isDeductedFromCompany: d.isDeductedFromCompany,
    isPrinted: d.isPrinted,
    isProfileComplete: d.isProfileComplete,
    numberOfDocuments: d.numberOfDocuments,
    paymentAmount: d.paymentAmount,
    version: d.version,
    documents: d.documents,
    role: role,
  );
}

/// Opens the header menu; returns (value, visible text) per item, in order.
Future<List<(String, String)>> _openMenu(WidgetTester t) async {
  await t.tap(find.byWidgetPredicate((w) => w is PopupMenuButton<String>));
  await _settle(t);
  final items = find.byWidgetPredicate((w) => w is PopupMenuItem<String>);
  return [
    for (final e in items.evaluate())
      (
        (e.widget as PopupMenuItem<String>).value ?? '',
        t
            .widgetList<Text>(
              find.descendant(
                of: find.byWidget(e.widget),
                matching: find.byType(Text),
              ),
            )
            .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '')
            .where((s) => s.isNotEmpty)
            .join(' '),
      ),
  ];
}

// TAS-925: the add-delegate form follows the app language and direction on
// the three layouts (mobile, desktop web, HR shell). The Arabic texts stay
// exactly as before (Maestro and older tests look for them).
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/cubit/theme_cubit.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_form_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/main.dart' show localeProvider;
import 'package:delegate_app/web/hr_system/hr_shell_link.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Delegate _supervisor() => Delegate(
  uid: 'seed-fake-supervisor',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Supervisor',
  fullName: 'Fake Supervisor',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-org',
  organizationName: 'Fake Org',
  companyUID: 'seed-fake-co',
  companyName: 'Fake Co',
  status: DelegateStatus.approved,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'test',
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

/// Old Arabic literals of this screen that now come from the ARB files.
const _translatedArabic = [
  'إضافة مندوب لمنظمة جديدة',
  'البيانات الشخصية للمندوب',
  'المستندات والصور المرفقة',
  'الصورة الشخصية للمندوب *',
  'صورة واضحة للوجه بخلفية مضيئة',
  'بطاقة الرقم القومي (الوجه) *',
  'بطاقة الرقم القومي (الظهر) *',
  'ملخص الطلب',
  'السلسلة الأساسية',
  'تكلفة الاشتراك',
  'مناديب الشركة',
  'إلغاء',
  'اختيار',
];

enum _Layout { mobile, desktop, shell }

Future<void> _pump(WidgetTester t, Locale locale, _Layout layout) async {
  final desktop = layout != _Layout.mobile;
  t.view.physicalSize = desktop
      ? const Size(1440, 1000)
      : const Size(400, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  WebRuntimePolicy.debugIsWebOverride = desktop;
  final form = AddDelegateFormScreen(
    supervisor: _supervisor(),
    inShell: layout == _Layout.shell,
    debugOrganizationsLoader: () async => [
      {'uid': 'fake-org-0', 'name': 'فتح الله ماركت (تجريبي)'},
    ],
    debugFreeChainOnlyLoader: () async => false,
  );
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(const Color(0xFF6750A4)),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: layout == _Layout.shell ? Scaffold(body: form) : form,
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUp(() async {
    sl.allowReassignment = true;
    SharedPreferences.setMockInitialValues({'app_locale': 'ar'});
    final prefs = await SharedPreferences.getInstance();
    if (!sl.isRegistered<SharedPreferences>()) {
      sl.registerLazySingleton<SharedPreferences>(() => prefs);
    }
    if (!sl.isRegistered<LocaleProvider>()) {
      sl.registerLazySingleton(() => LocaleProvider(sl<SharedPreferences>()));
      localeProvider = sl<LocaleProvider>();
    }
    if (!sl.isRegistered<ThemeCubit>()) {
      sl.registerLazySingleton(() => ThemeCubit(sl<SharedPreferences>()));
    }
  });

  tearDown(() {
    WebRuntimePolicy.debugReset();
    HrShellLink.debugReset();
  });

  for (final layout in _Layout.values) {
    testWidgets('English ${layout.name}: texts translated, left to right', (
      t,
    ) async {
      await _pump(t, const Locale('en'), layout);
      for (final ar in _translatedArabic) {
        expect(find.text(ar), findsNothing, reason: ar);
      }
      expect(find.text("Delegate's personal details"), findsWidgets);
      expect(find.text('Attached documents and photos'), findsWidgets);
      expect(find.text("Delegate's personal photo *"), findsOneWidget);
      // The base chain shows its English name (TAS-881 helper).
      expect(find.textContaining('Fathalla Market'), findsWidgets);
      final dir = Directionality.of(
        t.element(find.text("Delegate's personal photo *")),
      );
      expect(dir, TextDirection.ltr);
      if (layout != _Layout.mobile) {
        expect(find.text('Request summary'), findsOneWidget);
        expect(find.text('Subscription cost'), findsOneWidget);
        expect(find.text('0 of 3'), findsOneWidget);
      }
      if (layout == _Layout.desktop) {
        expect(
          find.text('Add a delegate to a new organization'),
          findsOneWidget,
        );
        expect(find.text('Company delegates'), findsWidgets);
      }
    });

    testWidgets('Arabic ${layout.name}: texts unchanged, right to left', (
      t,
    ) async {
      await _pump(t, const Locale('ar'), layout);
      expect(find.text('البيانات الشخصية للمندوب'), findsWidgets);
      expect(find.text('المستندات والصور المرفقة'), findsWidgets);
      expect(find.text('الصورة الشخصية للمندوب *'), findsOneWidget);
      expect(find.textContaining('فتح الله ماركت'), findsWidgets);
      final dir = Directionality.of(
        t.element(find.text('الصورة الشخصية للمندوب *')),
      );
      expect(dir, TextDirection.rtl);
      if (layout != _Layout.mobile) {
        expect(find.text('ملخص الطلب'), findsOneWidget);
        expect(find.text('0 من 3'), findsOneWidget);
      }
      if (layout == _Layout.mobile) {
        expect(find.text('إضافة مندوب لمنظمة جديدة'), findsOneWidget);
      }
    });
  }

  testWidgets('English validation messages', (t) async {
    await _pump(t, const Locale('en'), _Layout.mobile);
    final form = t.state<FormState>(find.byType(Form));
    form.validate();
    await t.pumpAndSettle();
    expect(find.text('Enter the national ID'), findsOneWidget);
    expect(find.text('Enter the phone number'), findsOneWidget);
    expect(find.text('Required'), findsWidgets);
    expect(find.text('يرجى إدخال الرقم القومي'), findsNothing);
  });
}

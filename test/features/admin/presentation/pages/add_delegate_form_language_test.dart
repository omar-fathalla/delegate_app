// TAS-925: the add-delegate form follows the app language and direction on
// the three layouts (mobile, desktop web, HR shell). The Arabic texts stay
// exactly as before (Maestro and older tests look for them).
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/cubit/theme_cubit.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_subscription_section.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_form_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/main.dart' show localeProvider;
import 'package:delegate_app/web/hr_system/hr_shell_link.dart';
import 'package:flutter/rendering.dart' show SemanticsNode;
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

/// TAS-962: which subscription block the form shows. The screen reads the
/// clock through [SubscriptionCycleHelper.nowOverride].
enum _Plan { free, paid, freeChain }

/// Data from the (fake) organizations loader: chain names are data, not
/// UI text, so they may stay Arabic in English.
const _dataStrings = ['فتح الله ماركت (تجريبي)'];

final _arabic = RegExp('[\u0600-\u06FF]');

/// Every visible text and accessibility label on screen that still has an
/// Arabic letter once the data strings are removed.
List<String> _arabicLeaks(WidgetTester t) {
  final found = <String>[];
  void check(String? v) {
    if (v == null || v.isEmpty) return;
    var rest = v;
    for (final d in _dataStrings) {
      rest = rest.replaceAll(d, '');
    }
    if (_arabic.hasMatch(rest)) found.add(v);
  }

  for (final w in t.widgetList<Text>(find.byType(Text))) {
    check(w.data ?? w.textSpan?.toPlainText());
  }
  for (final w in t.widgetList<RichText>(find.byType(RichText))) {
    check(w.text.toPlainText());
  }
  for (final w in t.widgetList<Icon>(find.byType(Icon))) {
    check(w.semanticLabel);
  }
  for (final w in t.widgetList<Semantics>(find.byType(Semantics))) {
    check(w.properties.label);
    check(w.properties.hint);
    check(w.properties.tooltip);
  }
  void visit(SemanticsNode n) {
    final data = n.getSemanticsData();
    check(data.label);
    check(data.hint);
    check(data.tooltip);
    check(data.value);
    n.visitChildren((c) {
      visit(c);
      return true;
    });
  }

  for (final view in t.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  return found.toSet().toList();
}

Future<void> _pump(
  WidgetTester t,
  Locale locale,
  _Layout layout, {
  _Plan plan = _Plan.free,
}) async {
  // Free promotion: a day in 2026. Paid: a fixed 2027 day (TAS-962).
  SubscriptionCycleHelper.nowOverride = plan == _Plan.free
      ? () => DateTime.utc(2026, 6, 10, 10)
      : () => DateTime.utc(2027, 2, 10, 10);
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
    debugFreeChainOnlyLoader: () async => plan == _Plan.freeChain,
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
    SubscriptionCycleHelper.resetConfigForTest();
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
  // TAS-962: nothing Arabic is left in English (only the chain names that
  // come from data), on every layout and for every subscription block.
  for (final layout in _Layout.values) {
    for (final plan in _Plan.values) {
      testWidgets('English ${layout.name} ${plan.name}: no Arabic text', (
        t,
      ) async {
        final semantics = t.ensureSemantics();
        await _pump(t, const Locale('en'), layout, plan: plan);
        expect(_arabicLeaks(t), isEmpty);
        expect(find.text('First name *'), findsOneWidget);
        expect(find.text('Phone number *'), findsOneWidget);
        expect(find.text('Fields marked * are required'), findsOneWidget);
        switch (plan) {
          case _Plan.free:
            expect(
              find.text('Send the registration request (free)'),
              findsOneWidget,
            );
          case _Plan.paid:
            expect(find.text('Pay online with Paymob'), findsOneWidget);
            expect(find.text('Send the registration request'), findsOneWidget);
            expect(
              find.textContaining('until the end of the first half of 2027.'),
              findsOneWidget,
            );
          case _Plan.freeChain:
            expect(find.text('Free (base chain)'), findsOneWidget);
        }
        semantics.dispose();
      });
    }
  }

  testWidgets('English errors: no Arabic in the field error labels', (t) async {
    final semantics = t.ensureSemantics();
    await _pump(t, const Locale('en'), _Layout.mobile);
    t.state<FormState>(find.byType(Form)).validate();
    await t.pumpAndSettle();
    expect(_arabicLeaks(t), isEmpty);
    expect(find.bySemanticsLabel('Error'), findsWidgets);
    semantics.dispose();
  });

  testWidgets('Arabic paid: the old texts are unchanged', (t) async {
    final semantics = t.ensureSemantics();
    await _pump(t, const Locale('ar'), _Layout.mobile, plan: _Plan.paid);
    // The leak check itself sees Arabic (so its English «isEmpty» means
    // something), including accessibility labels.
    expect(_arabicLeaks(t), contains('الاسم الأول، مطلوب'));
    semantics.dispose();
    for (final ar in [
      'الاسم الأول *',
      'اسم الأب *',
      'اللقب *',
      'رقم الهاتف *',
      'يُستخدم لتسجيل الدخول، مثال: 01xxxxxxxxx',
      'رقم الهوية *',
      'الرقم القومي 14 رقم أو الهوية الإماراتية 15 رقم، ويُعتمد ككلمة مرور افتراضية لتسجيل دخول المندوب',
      'العلامة * معناها إن الحقل مطلوب',
      'دورة الاشتراك النصف سنوية المطبقة',
      'دورة النصف الأول (2027) • 1 يناير حتى 30 يونيو',
      'الدفع إلكترونيًا عبر Paymob',
      'إرسال طلب التسجيل',
    ]) {
      expect(find.text(ar), findsWidgets, reason: ar);
    }
    expect(
      find.text(
        'اشتراك 5 أشهر حتى نهاية النصف الأول 2027. '
        'الاشتراك الواحد يغطي كل السلاسل. '
        'يتم تفعيل المندوب بعد تأكيد الدفع واعتماد المستندات.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Arabic free: the old texts are unchanged', (t) async {
    await _pump(t, const Locale('ar'), _Layout.mobile);
    for (final ar in [
      'عرض ترويجي مجاني ممتد لنهاية العام',
      'الخدمة مجانية بالكامل لجميع السلاسل والمنظمات حتى 31 ديسمبر 2026',
      'إرسال طلب التسجيل (مجاناً)',
    ]) {
      expect(find.text(ar), findsWidgets, reason: ar);
    }
  });

  testWidgets('Arabic free chain: the old texts are unchanged', (t) async {
    await _pump(t, const Locale('ar'), _Layout.mobile, plan: _Plan.freeChain);
    expect(find.text('مجاني (السلسلة الأساسية)'), findsOneWidget);
    expect(
      find.text(
        'الشركة مسجّلة في سلاسل مجانية بس، فالمندوب الجديد مش هيدفع حاجة. '
        'لو الشركة دخلت سلسلة مدفوعة قبل الاعتماد، الطلب هيترفض وتعمل طلب جديد بالدفع.',
      ),
      findsOneWidget,
    );
  });

  group('subscription widgets alone (TAS-962)', () {
    Future<void> pumpAlone(WidgetTester t, Locale locale, Widget child) async {
      t.view.physicalSize = const Size(800, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(const Color(0xFF6750A4)),
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      );
      // The busy button spins forever: no pumpAndSettle.
      await t.pump(const Duration(milliseconds: 500));
    }

    Widget all(SubscriptionPaymentMethod method) => Column(
      children: [
        const AddDelegateCycleBanner(isFree: false),
        const AddDelegateCycleBanner(isFree: true),
        AddDelegatePaymobCard(method: method, onMethodChanged: (_) {}),
        const AddDelegateFreePromotionCard(),
        const AddDelegateFreeChainCard(),
        const AddDelegateSubmitButton(isFree: false, isBusy: false),
        const AddDelegateSubmitButton(isFree: true, isBusy: false),
        const AddDelegateSubmitButton(isFree: false, isBusy: true),
      ],
    );

    for (final method in [
      SubscriptionPaymentMethod.paymob,
      SubscriptionPaymentMethod.companyDeduction,
    ]) {
      testWidgets('English ${method.name}: no Arabic', (t) async {
        SubscriptionCycleHelper.nowOverride = () =>
            DateTime.utc(2027, 7, 10, 10);
        final semantics = t.ensureSemantics();
        await pumpAlone(t, const Locale('en'), all(method));
        expect(_arabicLeaks(t), isEmpty);
        expect(find.text('Online payment'), findsOneWidget);
        expect(find.text('Charged to the company'), findsOneWidget);
        expect(
          find.text('Second-half period (2027) • 1 July to 31 December'),
          findsOneWidget,
        );
        expect(
          find.text('Special offer until 31 December 2026'),
          findsOneWidget,
        );
        expect(find.text('Free, 0 EGP'), findsOneWidget);
        expect(find.text('500 EGP'), findsOneWidget);
        expect(
          find.textContaining(
            'Register your delegates at Zahran Market, Gomla Market, '
            'Carrefour and Beit El Gomla.',
          ),
          findsOneWidget,
        );
        semantics.dispose();
      });
    }

    for (final locale in const [Locale('en'), Locale('ar')]) {
      testWidgets('TAS-962 review: submit label follows the page direction '
          '(${locale.languageCode})', (t) async {
        await pumpAlone(
          t,
          locale,
          const Column(
            children: [
              AddDelegateSubmitButton(isFree: false, isBusy: false),
              AddDelegateSubmitButton(isFree: true, isBusy: false),
              AddDelegateSubmitButton(isFree: false, isBusy: true),
            ],
          ),
        );
        final want = locale.languageCode == 'en'
            ? TextDirection.ltr
            : TextDirection.rtl;
        final labels = find.descendant(
          of: find.byType(AddDelegateSubmitButton),
          matching: find.byType(Text),
        );
        expect(labels, findsNWidgets(3));
        for (final e in labels.evaluate()) {
          final rich =
              find
                      .descendant(
                        of: find.byWidget(e.widget),
                        matching: find.byType(RichText),
                      )
                      .evaluate()
                      .single
                      .widget
                  as RichText;
          expect(rich.textDirection, want, reason: (e.widget as Text).data);
        }
      });
    }

    testWidgets('Arabic company deduction: the old texts are unchanged', (
      t,
    ) async {
      SubscriptionCycleHelper.nowOverride = () => DateTime.utc(2027, 12, 1, 10);
      await pumpAlone(
        t,
        const Locale('ar'),
        all(SubscriptionPaymentMethod.companyDeduction),
      );
      for (final ar in [
        'دفع إلكتروني',
        'يخصم من الشركة',
        'يخصم من حساب الشركة',
        '83.33 ج.م',
        'دورة النصف الثاني (2027) • 1 يوليو حتى 31 ديسمبر',
        'عرض خاص حتى 31 ديسمبر 2026',
        'مجاناً 0 ج.م',
        'اشتراك ومتابعة مجاناً بالكامل حتى 31/12',
        'يمكنك الآن إضافة المناديب للسلاسل والمنظمات الأخرى ومتابعة حضورهم وانصرافهم ورفع التصوير مجاناً بالكامل حتى 31/12 بدون أي رسوم اشتراك.',
        'إضافة غير محدودة لكافة السلاسل الشريكة',
        'سجل مناديبك في زهران ماركت، جملة ماركت، كارفور، وبيت الجملة.',
        'سيتم اعتماد وتفعيل حساب المندوب فور مراجعة المستندات من الدعم الفني.',
        'جاري رفع البيانات وإرسال الطلب...',
      ]) {
        expect(find.text(ar), findsWidgets, reason: ar);
      }
      // One month left: «شهر», not «أشهر».
      expect(
        find.text(
          'اشتراك 1 شهر حتى نهاية النصف الثاني 2027. '
          'الاشتراك الواحد يغطي كل السلاسل. '
          'الطلب يروح للإدارة، ويتفعّل المندوب بعد موافقتها، والمبلغ يتضاف على حساب الشركة.',
        ),
        findsOneWidget,
      );
    });
  });
}

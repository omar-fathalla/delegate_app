// «إضافة مندوب لمنظمة جديدة» on desktop web (MD3 Model 1), fake data only.
// Mobile keeps the original single-column page.
//
// Review screenshots: flutter test test/web/add_delegate_form_web_test.dart \
//   --dart-define=ADD_DELEGATE_SHOTS=/absolute/output/dir
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/auth/domain/delegate_login_validator.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/core/cubit/theme_cubit.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/features/admin/domain/entities/chain_selection.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_form_screen.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_desktop_layout.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_subscription_section.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_desktop_sidebar.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/main.dart';
import 'package:delegate_app/web/hr_system/hr_shell_link.dart';
import 'package:delegate_app/web/hr_system/hr_web_header_bridge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';

const _shotsDir = String.fromEnvironment('ADD_DELEGATE_SHOTS');

Delegate _supervisor() => Delegate(
  uid: 'seed-fake-supervisor',
  firstName: 'مشرف',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مشرف تجريبي',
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
  companyName: 'شركة ألفا التجريبية',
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

const _fakeChains = [
  'زهران ماركت',
  'جملة ماركت',
  'كارفور',
  'خير زمان',
  'بيت الجملة',
  'أولاد رجب',
  'هايبر وان',
  'سعودي ماركت',
  'مترو ماركت',
  'سبينيس',
  'أوسكار',
  'بيم',
];

Future<List<Map<String, dynamic>>> _loader() async => [
  for (var i = 0; i < _fakeChains.length; i++)
    {'uid': 'fake-org-$i', 'name': _fakeChains[i]},
];

Future<void> _fonts() async {
  final cairo = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/fonts/Cairo/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo/Cairo-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo/Cairo-Bold.ttf'));
  await cairo.load();
  final root = Platform.environment['FLUTTER_ROOT'];
  final mi = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (root != null && mi.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(mi.readAsBytesSync())));
    await loader.load();
  }
  final sym =
      FontLoader(
        'packages/material_symbols_icons/MaterialSymbolsRounded',
      )..addFont(
        rootBundle.load(
          'packages/material_symbols_icons/lib/fonts/MaterialSymbolsRounded.ttf',
        ),
      );
  await sym.load();
}

final _shotKey = GlobalKey();

Future<void> _pump(
  WidgetTester t,
  Size size, {
  bool freeChainOnly = false,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final theme = AppTheme.lightTheme(const Color(0xFF6750A4));
  await t.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme.copyWith(
          textTheme: theme.textTheme.apply(fontFamily: 'Cairo'),
        ),
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AddDelegateFormScreen(
          supervisor: _supervisor(),
          debugOrganizationsLoader: _loader,
          debugFreeChainOnlyLoader: () async => freeChainOnly,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _fill(WidgetTester t) async {
  // TAS-640: the personal fields are kit fields (TashilTextFormField).
  Finder field(String key) =>
      find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField));
  await t.enterText(field('add_delegate_first_name_field'), 'أحمد');
  await t.enterText(field('add_delegate_second_name_field'), 'محمود');
  await t.enterText(field('add_delegate_third_name_field'), 'السيد');
  await t.enterText(field('add_delegate_phone_field'), '01012345678');
  await t.pumpAndSettle();
}

Future<void> _shot(WidgetTester t, String name) async {
  if (_shotsDir.isEmpty) return;
  await t.runAsync(() async {
    final boundary =
        _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shotsDir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_fonts);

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
    WebRuntimePolicy.debugReset();
  });

  tearDown(() {
    SubscriptionCycleHelper.nowOverride = null;
    WebRuntimePolicy.debugReset();
    HrShellLink.debugReset();
  });

  /// Stand-in for the mounted HR shell so the header bell shows (2 unread).
  void attachFakeShell(List<int> tabs) {
    final bridge = HrWebHeaderBridge()
      ..attach(unread: 2, reloadHome: () async {}, openNotifications: () {});
    HrShellLink.attach(
      owner: Object(),
      selectTab: tabs.add,
      selectMenu: (_) {},
      bridge: bridge,
    );
  }

  test('desktop layout is web-only and wider than the shell breakpoint', () {
    expect(
      AddDelegateDesktopBreakpoints.useDesktop(isWeb: false, width: 1440),
      isFalse,
    );
    expect(
      AddDelegateDesktopBreakpoints.useDesktop(isWeb: true, width: 768),
      isFalse,
    );
    expect(
      AddDelegateDesktopBreakpoints.useDesktop(isWeb: true, width: 800),
      isTrue,
    );
  });

  group('TAS-727 free chain (after the free promotion)', () {
    setUp(
      () => SubscriptionCycleHelper.nowOverride = () => DateTime(2027, 2, 10),
    );

    testWidgets('mobile: free-chain company sees «مجاني», no Paymob', (
      t,
    ) async {
      WebRuntimePolicy.debugIsWebOverride = false;
      await _pump(t, const Size(1440, 900), freeChainOnly: true);
      expect(find.byType(AddDelegateFreeChainCard), findsOneWidget);
      expect(find.byType(AddDelegatePaymobCard), findsNothing);
      expect(find.text('الاشتراك (مجاني: السلسلة الأساسية)'), findsOneWidget);
      expect(find.text('إرسال طلب التسجيل (مجاناً)'), findsOneWidget);
    });

    testWidgets('send waits for the terms answer (Grok review 2 point 2)', (
      t,
    ) async {
      WebRuntimePolicy.debugIsWebOverride = false;
      final answer = Completer<bool>();
      t.view.physicalSize = const Size(1440, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AddDelegateFormScreen(
            supervisor: _supervisor(),
            debugOrganizationsLoader: _loader,
            debugFreeChainOnlyLoader: () => answer.future,
          ),
        ),
      );
      await t.pump();
      FilledButton send() => t.widget<FilledButton>(
        find.descendant(
          of: find.byType(AddDelegateSubmitButton),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        ),
      );
      expect(send().onPressed, isNull);
      answer.complete(true);
      await t.pumpAndSettle();
      expect(send().onPressed, isNotNull);
      expect(find.byType(AddDelegateFreeChainCard), findsOneWidget);
    });

    testWidgets('mobile: a company in a paid chain still pays', (t) async {
      WebRuntimePolicy.debugIsWebOverride = false;
      await _pump(t, const Size(1440, 900));
      expect(find.byType(AddDelegateFreeChainCard), findsNothing);
      expect(find.byType(AddDelegatePaymobCard), findsOneWidget);
      expect(find.text('إرسال طلب التسجيل'), findsOneWidget);
    });

    testWidgets('desktop 1440: free card instead of the payment section', (
      t,
    ) async {
      WebRuntimePolicy.debugIsWebOverride = true;
      attachFakeShell([]);
      await _pump(t, const Size(1440, 1000), freeChainOnly: true);
      expect(find.byType(AddDelegateFreeChainCard), findsOneWidget);
      expect(
        find.byKey(const ValueKey('add_delegate_payment_section')),
        findsNothing,
      );
      expect(find.text('مجاناً 0 ج.م'), findsOneWidget);
    });
  });

  testWidgets('mobile keeps the original page (no summary, no sidebar)', (
    t,
  ) async {
    WebRuntimePolicy.debugIsWebOverride = false;
    await _pump(t, const Size(1440, 900));
    expect(find.byKey(const ValueKey('add_delegate_summary')), findsNothing);
    expect(find.byType(HRDesktopSidebar), findsNothing);
    expect(find.byType(AppBar), findsOneWidget);
  });

  testWidgets('1440: sidebar, header, two columns, live summary', (t) async {
    WebRuntimePolicy.debugIsWebOverride = true;
    attachFakeShell([]);
    await _pump(t, const Size(1440, 1000));
    expect(
      find.byKey(const ValueKey('hr_web_header_notifications')),
      findsOneWidget,
    );
    expect(find.byType(HRDesktopSidebar), findsOneWidget);
    expect(find.text('إضافة مندوب لمنظمة جديدة'), findsOneWidget);
    expect(find.text('ملخص الطلب'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    await _fill(t);
    expect(find.text('أحمد محمود السيد'), findsOneWidget);
    // TAS-254: no chain picker; the base chain is chosen automatically.
    expect(
      find.byKey(const ValueKey('add_delegate_base_chain_note')),
      findsOneWidget,
    );
    expect(
      find.byKey(AddDelegateChainGrid.optionKey('fake-org-0')),
      findsNothing,
    );
    expect(find.text('السلسلة الأساسية'), findsOneWidget);
    expect(find.text(_fakeChains[0]), findsWidgets);
    await _shot(t, 'add-delegate-1440');
  });

  testWidgets('1024: rail navigation, still two columns', (t) async {
    WebRuntimePolicy.debugIsWebOverride = true;
    attachFakeShell([]);
    await _pump(t, const Size(1024, 900));
    expect(t.getSize(find.byType(HRDesktopSidebar)).width, lessThan(100));
    expect(find.byKey(const ValueKey('add_delegate_summary')), findsOneWidget);
    await _fill(t);
    await _shot(t, 'add-delegate-1024');
  });

  testWidgets('800: one column with a sticky bottom bar', (t) async {
    WebRuntimePolicy.debugIsWebOverride = true;
    attachFakeShell([]);
    await _pump(t, const Size(800, 900));
    expect(find.byKey(const ValueKey('add_delegate_summary')), findsNothing);
    expect(
      find.byKey(const ValueKey('add_delegate_bottom_bar')),
      findsOneWidget,
    );
    await _fill(t);
    expect(
      find.byKey(const ValueKey('add_delegate_base_chain_note')),
      findsOneWidget,
    );
    await _shot(t, 'add-delegate-800');
  });

  testWidgets('side navigation pops the page and switches the shell tab', (
    t,
  ) async {
    WebRuntimePolicy.debugIsWebOverride = true;
    final tabs = <int>[];
    attachFakeShell(tabs);
    await _pump(t, const Size(1440, 1000));
    await t.tap(find.text('الرئيسية').first);
    await t.pumpAndSettle();
    expect(tabs, isNotEmpty);
  });

  testWidgets('duplicate chains are disabled with a neutral note', (t) async {
    WebRuntimePolicy.debugIsWebOverride = true;
    t.view.physicalSize = const Size(900, 520);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final chains = [
      for (var i = 0; i < 9; i++) ChainOption(uid: 'c$i', name: _fakeChains[i]),
    ];
    final theme = AppTheme.lightTheme(const Color(0xFF6750A4));
    await t.pumpWidget(
      RepaintBoundary(
        key: _shotKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: 'Cairo'),
          ),
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              backgroundColor: theme.colorScheme.surfaceContainerLowest,
              body: Padding(
                padding: const EdgeInsets.all(24),
                child: AddDelegateChainGrid(
                  chains: chains,
                  selectedUids: const {'c0', 'c1', 'c3'},
                  duplicateUids: const {'c0'},
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final dup = t.widget<Checkbox>(
      find.descendant(
        of: find.byKey(AddDelegateChainGrid.optionKey('c0')),
        matching: find.byType(Checkbox),
      ),
    );
    expect(dup.onChanged, isNull);
    final note = t.widget<Text>(find.byKey(AddDelegateChainGrid.warningKey));
    final cs = theme.colorScheme;
    expect(note.style?.color, cs.onSurfaceVariant);
    expect(find.text('2 مختارة'), findsOneWidget);
    await _shot(t, 'add-delegate-duplicate');
  });

  // TAS-601 review: the mobile form after the text-style cleanup, on a
  // 360dp phone with a large system font and every validation error shown.
  testWidgets('mobile 360dp, text scale 1.3, errors shown: no overflow', (
    t,
  ) async {
    WebRuntimePolicy.debugIsWebOverride = false;
    t.view.physicalSize = const Size(360, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final theme = AppTheme.lightTheme(const Color(0xFF6750A4));
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 2400),
          textScaler: TextScaler.linear(1.3),
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: 'Cairo'),
          ),
          locale: const Locale('ar'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AddDelegateFormScreen(
            supervisor: _supervisor(),
            debugOrganizationsLoader: _loader,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: 'overflow before validation');
    t.state<FormState>(find.byType(Form).first).validate();
    await t.pumpAndSettle();
    expect(find.text('مطلوب'), findsWidgets);
    expect(t.takeException(), isNull, reason: 'no RenderFlex overflow');
  });

  // TAS-640: the personal fields moved to TashilTextFormField; the form
  // still checks them on send, and the formatters still apply.
  group('TAS-640 kit fields (mobile)', () {
    Finder field(String key) => find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byType(TextField),
    );

    Future<FormState> pumpMobile(WidgetTester t) async {
      WebRuntimePolicy.debugIsWebOverride = false;
      await _pump(t, const Size(400, 2400));
      return t.state<FormState>(find.byType(Form).first);
    }

    testWidgets('empty phone and ID are refused, with the error icon', (
      t,
    ) async {
      final form = await pumpMobile(t);
      expect(find.byType(RequiredFieldsNote), findsOneWidget);
      expect(form.validate(), isFalse);
      await t.pumpAndSettle();
      expect(find.text('يرجى إدخال رقم الهاتف'), findsOneWidget);
      expect(find.text('يرجى إدخال الرقم القومي'), findsOneWidget);
      expect(find.text('مطلوب'), findsNWidgets(3));
      expect(find.byIcon(Icons.error), findsNWidgets(5));
    });

    testWidgets('a non-Egyptian phone and a short ID are refused', (t) async {
      final form = await pumpMobile(t);
      await t.enterText(field('add_delegate_phone_field'), '0501234567');
      await t.enterText(field('add_delegate_national_id_field'), '1234');
      expect(form.validate(), isFalse);
      await t.pumpAndSettle();
      expect(
        find.text('يرجى إدخال رقم هاتف مصري صحيح (11 رقم يبدأ بـ 01)'),
        findsOneWidget,
      );
      expect(
        find.text(
          'الرقم القومي 14 رقماً، أو الهوية الإماراتية 15 رقماً تبدأ بـ 784',
        ),
        findsOneWidget,
      );
    });

    testWidgets('digits only, and the ID stops at delegateIdMaxDigits', (
      t,
    ) async {
      await pumpMobile(t);
      await t.enterText(field('add_delegate_phone_field'), '01a0-12');
      await t.enterText(
        field('add_delegate_national_id_field'),
        '2990101x01234567890',
      );
      await t.pump();
      TextField tf(String k) => t.widget<TextField>(field(k));
      expect(tf('add_delegate_phone_field').controller!.text, '01012');
      final id = tf('add_delegate_national_id_field').controller!.text;
      expect(id, '299010101234567'.substring(0, delegateIdMaxDigits));
    });

    testWidgets('valid personal data passes the field checks', (t) async {
      final form = await pumpMobile(t);
      await _fill(t);
      await t.enterText(
        field('add_delegate_national_id_field'),
        '29901010123456',
      );
      form.validate();
      await t.pumpAndSettle();
      expect(find.text('يرجى إدخال رقم الهاتف'), findsNothing);
      expect(find.text('يرجى إدخال الرقم القومي'), findsNothing);
      expect(find.text('مطلوب'), findsNothing);
    });
  });

  // TAS-924: with a large system font the three names sit one under the
  // other and no field label is cut (the kit label is one line, never cut).
  group('TAS-924 large font', () {
    const nameKeys = [
      'add_delegate_first_name_field',
      'add_delegate_second_name_field',
      'add_delegate_third_name_field',
    ];
    const fieldKeys = [
      ...nameKeys,
      'add_delegate_phone_field',
      'add_delegate_national_id_field',
    ];

    Future<void> pumpScaled(
      WidgetTester t,
      Size size,
      double scale, {
      bool web = false,
    }) async {
      WebRuntimePolicy.debugIsWebOverride = web;
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final theme = AppTheme.lightTheme(const Color(0xFF6750A4));
      await t.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme.copyWith(
              textTheme: theme.textTheme.apply(fontFamily: 'Cairo'),
            ),
            locale: const Locale('ar'),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AddDelegateFormScreen(
              supervisor: _supervisor(),
              debugOrganizationsLoader: _loader,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    double topOf(WidgetTester t, String key) =>
        t.getTopLeft(find.byKey(Key(key))).dy;

    void expectLabelsWhole(WidgetTester t) {
      for (final key in fieldKeys) {
        final label = find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(RequiredLabel),
        );
        expect(label, findsOneWidget, reason: key);
        final paragraph = t.renderObject<RenderParagraph>(
          find.descendant(of: label, matching: find.byType(RichText)),
        );
        expect(paragraph.text.toPlainText(), endsWith('*'), reason: key);
        expect(paragraph.didExceedMaxLines, isFalse, reason: '$key is cut');
      }
    }

    for (final width in const [360.0, 411.0]) {
      for (final scale in const [1.3, 2.0]) {
        testWidgets('${width.toInt()}dp x$scale: names stacked, labels whole', (
          t,
        ) async {
          await pumpScaled(t, Size(width, 3000), scale);
          expect(t.takeException(), isNull);
          expect(topOf(t, nameKeys[1]), greaterThan(topOf(t, nameKeys[0])));
          expect(topOf(t, nameKeys[2]), greaterThan(topOf(t, nameKeys[1])));
          expectLabelsWhole(t);
        });
      }
    }

    testWidgets('411dp x1.0: labels whole', (t) async {
      await pumpScaled(t, const Size(411, 3000), 1.0);
      expect(t.takeException(), isNull);
      expectLabelsWhole(t);
    });

    testWidgets('web form column x1.0: names stay side by side', (t) async {
      await pumpScaled(t, const Size(1440, 3000), 1.0, web: true);
      expect(topOf(t, nameKeys[1]), topOf(t, nameKeys[0]));
      expect(topOf(t, nameKeys[2]), topOf(t, nameKeys[0]));
      expectLabelsWhole(t);
      // The error icon after a failed send still leaves room for the label.
      t.state<FormState>(find.byType(Form).first).validate();
      await t.pumpAndSettle();
      expectLabelsWhole(t);
    });

    testWidgets('web form column x2.0: names stacked, labels whole', (
      t,
    ) async {
      // The desktop header and the HR sidebar have a fixed height and
      // overflow at 200% (TAS-949); that is not what this test checks.
      final original = FlutterError.onError;
      FlutterError.onError = (details) {
        final text = details.toString();
        if (text.contains('overflowed') &&
            (text.contains('hr_desktop_sidebar.dart') ||
                text.contains('add_delegate_form_screen.dart:1173:'))) {
          return;
        }
        original?.call(details);
      };
      addTearDown(() => FlutterError.onError = original);
      await pumpScaled(t, const Size(1440, 3000), 2.0, web: true);
      FlutterError.onError = original;
      expect(t.takeException(), isNull);
      expect(topOf(t, nameKeys[1]), greaterThan(topOf(t, nameKeys[0])));
      expectLabelsWhole(t);
    });
  });
}

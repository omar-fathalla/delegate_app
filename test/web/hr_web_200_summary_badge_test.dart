// TAS-989: HR web at a 200% browser font.
// 1. «ملخص الطلب» on «إضافة مندوب»: the base chain value broke letter by
//    letter in the narrow summary column. The value now goes under its label
//    when the line is too narrow, and always from a 130% font.
// 2. The notifications badge grew with the font and covered the user name
//    next to the bell. The count now stays inside the bell button's box.
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/cubit/theme_cubit.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_form_screen.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_desktop_layout.dart';
import 'package:delegate_app/features/hr/presentation/hr_shell_nav.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_desktop_top_bar.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/main.dart' show localeProvider;
import 'package:delegate_app/web/hr_system/hr_shell_link.dart';
import 'package:delegate_app/web/hr_system/hr_web_account_button.dart';
import 'package:delegate_app/web/hr_system/hr_web_header_bridge.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Delegate _hr() => Delegate(
  uid: 'seed-fake-hr',
  firstName: 'Fake',
  middleName: '',
  lastName: 'HR',
  fullName: 'Fake HR Supervisor',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  paymentAmount: 0,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-org',
  organizationName: 'Fake Org',
  companyUID: 'seed-fake-co',
  companyName: 'شركة ألفا التجريبية',
  status: DelegateStatus.approved,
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
  role: UserRole.admin,
);

Future<List<Map<String, dynamic>>> _loader() async => [
  {'uid': 'fake-org-0', 'name': 'زهران ماركت'},
];

Widget _app(Locale locale, double scale, Widget home) =>
    BlocProvider<ThemeCubit>.value(
      value: sl<ThemeCubit>(),
      child: MaterialApp(
        theme: AppTheme.lightTheme(const Color(0xFF6750A4)),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    );

/// The pill of the bell's count («5», «120» or «99+»), found by its text so
/// the same finder works on the old `Badge(child: IconButton)` tree too.
Rect _badgeRect(WidgetTester t) {
  final count = find.descendant(
    of: find.byType(HrWebHeaderBell),
    matching: find.byWidgetPredicate(
      (w) => w is Text && RegExp(r'^\d+\+?$').hasMatch(w.data ?? ''),
    ),
  );
  expect(count, findsOneWidget);
  final pill = find.ancestor(of: count, matching: find.byType(Container));
  return t.getRect(pill.first);
}

/// The user name when shown, otherwise the account (avatar) button.
Rect _accountRect(WidgetTester t) {
  final name = find.byKey(const ValueKey('hr_web_header_name'));
  if (name.evaluate().isNotEmpty) return t.getRect(name);
  return t.getRect(find.byKey(const ValueKey('hr_web_header_account')));
}

void _expectBadgeInsideBell(WidgetTester t, String tag) {
  final badge = _badgeRect(t);
  final bell = t.getRect(
    find.byKey(const ValueKey('hr_web_header_notifications')),
  );
  const eps = 0.01;
  expect(
    badge.left >= bell.left - eps &&
        badge.right <= bell.right + eps &&
        badge.top >= bell.top - eps &&
        badge.bottom <= bell.bottom + eps,
    isTrue,
    reason: '$tag: badge $badge leaves the bell button $bell',
  );
  final account = _accountRect(t);
  expect(
    badge.overlaps(account),
    isFalse,
    reason: '$tag: badge $badge covers the user name / avatar $account',
  );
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
    WebRuntimePolicy.debugIsWebOverride = true;
  });

  tearDown(() {
    WebRuntimePolicy.debugReset();
    HrShellLink.debugReset();
  });

  group('«ملخص الطلب» line', () {
    const cases = {
      'ar': (
        chainLabel: 'السلسلة الأساسية',
        chain: 'فتح الله ماركت',
        phoneLabel: 'رقم الهاتف',
      ),
      'en': (
        chainLabel: 'Base chain',
        chain: 'Fathalla Market',
        phoneLabel: 'Phone Number',
      ),
    };
    const phone = '01012345678';

    Future<void> pumpLines(
      WidgetTester t,
      String lang,
      double scale,
      double width,
    ) async {
      final c = cases[lang]!;
      t.view.physicalSize = const Size(800, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        _app(
          Locale(lang),
          scale,
          Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: width,
                child: Column(
                  children: [
                    AddDelegateSummaryLine(label: c.chainLabel, value: c.chain),
                    AddDelegateSummaryLine(
                      label: c.phoneLabel,
                      value: phone,
                      ltrValue: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    /// The value's longest word fits the width it was given.
    void expectLongestWordFits(WidgetTester t, String value) {
      final text = t.widget<Text>(find.text(value));
      final rect = t.getRect(find.text(value));
      final element = t.element(find.text(value));
      final style = DefaultTextStyle.of(element).style.merge(text.style);
      final scaler = MediaQuery.textScalerOf(element);
      var longest = 0.0;
      for (final word in value.split(' ')) {
        final p = TextPainter(
          text: TextSpan(text: word, style: style),
          textDirection: text.textDirection ?? Directionality.of(element),
          textScaler: scaler,
        )..layout();
        if (p.width > longest) longest = p.width;
        p.dispose();
      }
      expect(
        longest,
        lessThanOrEqualTo(rect.width + 0.01),
        reason: '«$value»: longest word $longest > value width ${rect.width}',
      );
    }

    for (final lang in cases.keys) {
      for (final width in const [320.0, 360.0]) {
        for (final scale in const [1.0, 1.3, 2.0]) {
          final tag = '$lang ${width.toInt()} x$scale';
          testWidgets('value placement and no broken word ($tag)', (t) async {
            await pumpLines(t, lang, scale, width);
            expect(t.takeException(), isNull);
            final c = cases[lang]!;
            for (final (label, value) in [
              (c.chainLabel, c.chain),
              (c.phoneLabel, phone),
            ]) {
              final l = t.getRect(find.text(label));
              final v = t.getRect(find.text(value));
              if (scale >= 1.3) {
                expect(
                  v.top,
                  greaterThanOrEqualTo(l.bottom - 0.01),
                  reason: '$tag: «$value» should sit under «$label»',
                );
              } else {
                expect(
                  v.top,
                  lessThan(l.bottom),
                  reason: '$tag: short «$value» should sit beside «$label»',
                );
              }
              expectLongestWordFits(t, value);
            }
            if (scale >= 1.3) {
              // Stacked: the LTR phone sits at the end side of the line
              // (left in Arabic, right in English).
              final line = t.getRect(find.byType(AddDelegateSummaryLine).last);
              final v = t.getRect(find.text(phone));
              if (lang == 'ar') {
                expect(v.left, moreOrLessEquals(line.left, epsilon: 0.5));
              } else {
                expect(v.right, moreOrLessEquals(line.right, epsilon: 0.5));
              }
            }
          });
        }
      }

      testWidgets('a line too narrow at 1.0 stacks by measuring ($lang)', (
        t,
      ) async {
        // 120dp cannot hold the label and the chain's longest word side by
        // side, so the value must go under the label even at 100%.
        await pumpLines(t, lang, 1.0, 120);
        expect(t.takeException(), isNull);
        final c = cases[lang]!;
        final l = t.getRect(find.text(c.chainLabel));
        final v = t.getRect(find.text(c.chain));
        expect(v.top, greaterThanOrEqualTo(l.bottom - 0.01));
        expectLongestWordFits(t, c.chain);
      });
    }
  });

  group('bell badge at 200%', () {
    for (final locale in const [Locale('ar'), Locale('en')]) {
      for (final unread in const [5, 120]) {
        final tag = '${locale.languageCode} unread $unread';

        testWidgets('top bar: badge inside the bell, off the name ($tag)', (
          t,
        ) async {
          t.view.physicalSize = const Size(1440, 900);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          await t.pumpWidget(
            _app(
              locale,
              2.0,
              Scaffold(
                body: Column(
                  children: [
                    HRDesktopTopBar(
                      delegate: _hr(),
                      activeIndex: kHrTabDelegates,
                      onRefresh: () {},
                      onMenuSelected: (_) {},
                      menuItems: const [],
                      webBell: HrWebHeaderBell(
                        unread: unread,
                        onPressed: () {},
                      ),
                      webAccount: (showName) => HrWebAccountButton(
                        delegate: _hr(),
                        showName: showName,
                      ),
                    ),
                    const Expanded(child: SizedBox()),
                  ],
                ),
              ),
            ),
          );
          await t.pump(const Duration(milliseconds: 500));
          expect(
            find.byKey(const ValueKey('hr_web_header_name')),
            findsOneWidget,
          );
          _expectBadgeInsideBell(t, 'top bar $tag');
        });

        testWidgets('«إضافة مندوب» header: badge inside the bell ($tag)', (
          t,
        ) async {
          t.view.physicalSize = const Size(1440, 1000);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final bridge = HrWebHeaderBridge()
            ..attach(
              unread: unread,
              reloadHome: () async {},
              openNotifications: () {},
            );
          HrShellLink.attach(
            owner: Object(),
            selectTab: (_) {},
            selectMenu: (_) {},
            bridge: bridge,
          );
          // The form fields at 200% are TAS-924's; only the header is in
          // scope here, so overflow reports from the form are ignored.
          final old = FlutterError.onError;
          FlutterError.onError = (d) {
            if (!d.toString().contains('overflowed')) old?.call(d);
          };
          try {
            await t.pumpWidget(
              _app(
                locale,
                2.0,
                AddDelegateFormScreen(
                  supervisor: _hr(),
                  debugOrganizationsLoader: _loader,
                  debugFreeChainOnlyLoader: () async => false,
                ),
              ),
            );
            await t.pumpAndSettle();
          } finally {
            FlutterError.onError = old;
          }
          expect(
            find.byKey(const ValueKey('hr_web_header_account')),
            findsOneWidget,
          );
          _expectBadgeInsideBell(t, '«إضافة مندوب» $tag');
        });
      }
    }
  });
}

// TAS-949: the HR web headers (page header of «إضافة مندوب», top bar and
// sidebar header) grow with a 200% font instead of overflowing a fixed 64px,
// and keep one shared height so their bottom borders line up.
import 'dart:io';

import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/cubit/theme_cubit.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_form_screen.dart';
import 'package:delegate_app/features/hr/presentation/hr_shell_nav.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_desktop_sidebar.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_desktop_top_bar.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_header_height.dart';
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
  fullName: 'Fake HR',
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

/// Overflow reports raised while [body] runs.
Future<List<String>> _overflows(Future<void> Function() body) async {
  final found = <String>[];
  final old = FlutterError.onError;
  FlutterError.onError = (d) {
    final s = d.toString();
    if (s.contains('overflowed')) {
      found.add(s);
    } else {
      old?.call(d);
    }
  };
  try {
    await body();
  } finally {
    FlutterError.onError = old;
  }
  return found;
}

/// Lines of `_buildDesktopHeader` in the form screen, read from the source
/// so an overflow report (`add_delegate_form_screen.dart:<line>:<col>`) can
/// be matched to the header without a hand-kept line number.
final (int, int) _pageHeaderLines = () {
  final lines = File(
    'lib/features/admin/presentation/pages/add_delegate_form_screen.dart',
  ).readAsLinesSync();
  final start =
      lines.indexWhere((l) => l.contains('Widget _buildDesktopHeader(')) + 1;
  final end =
      lines.indexWhere(
        (l) => l.contains('List<Widget> _buildDesktopFormCards('),
      ) +
      1;
  assert(start > 0 && end > start, 'header bounds not found');
  return (start, end);
}();

bool _inPageHeader(String report) {
  final m = RegExp(r'add_delegate_form_screen\.dart:(\d+):').allMatches(report);
  final (start, end) = _pageHeaderLines;
  return m.any((x) {
    final line = int.parse(x.group(1)!);
    return line >= start && line < end;
  });
}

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

  testWidgets('the shared height is 64 at 1.0 and grows with the font', (
    t,
  ) async {
    late double h1, h2;
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: Builder(
          builder: (c) {
            h1 = hrHeaderHeight(c);
            return const SizedBox();
          },
        ),
      ),
    );
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: Builder(
          builder: (c) {
            h2 = hrHeaderHeight(c);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(h1, kHrHeaderBaseHeight);
    expect(h2, greaterThan(kHrHeaderBaseHeight));
  });

  testWidgets('a non-linear scaler grows each line from its own size', (
    t,
  ) async {
    // Like Android: small text grows a lot, big text less.
    late double h;
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: _SteppedScaler()),
        child: Builder(
          builder: (c) {
            h = hrHeaderHeight(c);
            return const SizedBox();
          },
        ),
      ),
    );
    // bodySmall 12 -> 24 and titleLarge 22 -> 26: at least 12 + 4 more.
    // Scaling one 48px block would give only +4 (48 -> 52).
    expect(h, greaterThanOrEqualTo(kHrHeaderBaseHeight + 16));
  });

  for (final width in const [1440.0, 1024.0]) {
    for (final scale in const [1.0, 1.3, 2.0]) {
      for (final locale in const [Locale('ar'), Locale('en')]) {
        final tag = '${width.toInt()} x$scale ${locale.languageCode}';

        testWidgets('shell top bar + sidebar: no overflow, aligned ($tag)', (
          t,
        ) async {
          t.view.physicalSize = Size(width, 900);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          for (final subtitle in [true, false]) {
            final overflows = await _overflows(() async {
              await t.pumpWidget(
                _app(
                  locale,
                  scale,
                  Scaffold(
                    body: Row(
                      children: [
                        HRDesktopSidebar(
                          delegate: _hr(),
                          selectedIndex: kHrTabDelegates,
                          isExpanded: width >= 1200,
                          onToggleExpanded: () {},
                          onItemSelected: (_) {},
                          onOpenSettings: () {},
                          onOpenProfile: () {},
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              HRDesktopTopBar(
                                delegate: _hr(),
                                // Overview hides the subtitle on web.
                                activeIndex: subtitle
                                    ? kHrTabDelegates
                                    : kHrTabOverview,
                                onRefresh: () {},
                                onMenuSelected: (_) {},
                                menuItems: const [],
                                webBell: HrWebHeaderBell(
                                  unread: 3,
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
                      ],
                    ),
                  ),
                ),
              );
              await t.pump(const Duration(milliseconds: 500));
            });
            expect(overflows, isEmpty, reason: overflows.join('\n'));
            // Top bar and sidebar header use the one shared height, so
            // their bottom borders stay on one line.
            final shared = hrHeaderHeight(
              t.element(find.byType(HRDesktopTopBar)),
            );
            expect(t.getRect(find.byType(HRDesktopTopBar)).height, shared);
            final sidebarHeader = find.descendant(
              of: find.byType(HRDesktopSidebar),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Container &&
                    w.constraints?.maxHeight == shared &&
                    w.constraints?.minHeight == shared,
              ),
            );
            expect(sidebarHeader, findsOneWidget);
          }
        });

        testWidgets('«إضافة مندوب» page header: no overflow ($tag)', (t) async {
          t.view.physicalSize = Size(width, 1000);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final bridge = HrWebHeaderBridge()
            ..attach(
              unread: 2,
              reloadHome: () async {},
              openNotifications: () {},
            );
          HrShellLink.attach(
            owner: Object(),
            selectTab: (_) {},
            selectMenu: (_) {},
            bridge: bridge,
          );
          final overflows = await _overflows(() async {
            await t.pumpWidget(
              _app(
                locale,
                scale,
                AddDelegateFormScreen(
                  supervisor: _hr(),
                  debugOrganizationsLoader: _loader,
                  debugFreeChainOnlyLoader: () async => false,
                ),
              ),
            );
            await t.pumpAndSettle();
          });
          // Only the headers are in scope here; the form fields at 200% are
          // TAS-924 (PR #1018), whose test covers them.
          final headerOverflows = overflows
              .where(
                (s) =>
                    s.contains('hr_desktop_sidebar.dart') ||
                    // The bell and the account button sit in the header.
                    s.contains('hr_web_header_bridge.dart') ||
                    s.contains('hr_web_account_button.dart') ||
                    _inPageHeader(s),
              )
              .toList();
          expect(headerOverflows, isEmpty, reason: headerOverflows.join('\n'));
        });
      }
    }
  }
}

/// Doubles text up to 14px and adds only 4px above it (a non-linear scaler).
class _SteppedScaler extends TextScaler {
  const _SteppedScaler();

  @override
  double scale(double fontSize) => fontSize <= 14 ? fontSize * 2 : fontSize + 4;

  // ignore: deprecated_member_use
  @override
  double get textScaleFactor => 2;
}

// TAS-939: the free-promo badge, card body and add-delegate texts take the
// last free day from config/subscriptions (SubscriptionCycleHelper), not a
// date written in the ARB.
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_subscription_section.dart';
import 'package:delegate_app/features/admin/presentation/widgets/company_exclusive_card_intro.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/web/hr_system/hr_home_side_cards_web.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/promo_screenshot_harness.dart';

final _arabicLetters = RegExp(r'[\u0600-\u06FF]');

/// Every visible text, in tree order.
List<String> _texts(WidgetTester t) => t
    .widgetList<RichText>(find.byType(RichText))
    .map((r) => r.text.toPlainText())
    .toList();

/// Configured last day 31/03/2027, «now» 20/12/2026 (the promo runs into
/// the next year, so the year is shown).
void _extendedConfig() {
  SubscriptionCycleHelper.applyConfig(freePromotionLastDay: '2027-03-31');
  SubscriptionCycleHelper.nowOverride = () => DateTime.utc(2026, 12, 20, 10);
}

Future<void> _pump(WidgetTester t, Widget child, Locale locale) async {
  t.view.physicalSize = const Size(1200, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final theme = await promoTestTheme();
  await t.pumpWidget(
    promoTestApp(
      theme: theme,
      locale: locale,
      child: SingleChildScrollView(child: child),
    ),
  );
  await t.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadPromoTestFonts);
  setUp(() {
    SubscriptionCycleHelper.resetConfigForTest();
    WebRuntimePolicy.debugReset();
  });
  tearDown(() {
    SubscriptionCycleHelper.resetConfigForTest();
    WebRuntimePolicy.debugReset();
  });

  final cards = <String, Widget>{
    'admin home card': const CompanyExclusiveCardIntro(isFreePromotion: true),
    'HR web feature card': HrHomeFeatureCard(
      isFreePromotion: true,
      onAddDelegate: () {},
      onHowToLink: () {},
    ),
  };

  for (final entry in cards.entries) {
    group(entry.key, () {
      testWidgets('Arabic: configured day in badge and body, no 31/12', (
        t,
      ) async {
        _extendedConfig();
        await _pump(t, entry.value, const Locale('ar'));
        expect(find.text('مجاناً حتى 31/03/2027'), findsOneWidget);
        expect(
          find.textContaining('مجاناً بالكامل حتى 31/03/2027 بدون'),
          findsOneWidget,
        );
        expect(_texts(t).where((s) => s.contains('31/12')), isEmpty);
      });

      testWidgets('English: configured day, no 31/12, no Arabic letters', (
        t,
      ) async {
        _extendedConfig();
        await _pump(t, entry.value, const Locale('en'));
        expect(find.text('Free until 31/03/2027'), findsOneWidget);
        expect(
          find.textContaining('completely free until 31/03/2027, with'),
          findsOneWidget,
        );
        final texts = _texts(t);
        expect(texts.where((s) => s.contains('31/12')), isEmpty);
        expect(texts.where(_arabicLetters.hasMatch), isEmpty);
      });

      testWidgets('same year: no year in the badge', (t) async {
        SubscriptionCycleHelper.applyConfig(freePromotionLastDay: '2027-03-31');
        SubscriptionCycleHelper.nowOverride = () =>
            DateTime.utc(2027, 1, 10, 10);
        await _pump(t, entry.value, const Locale('ar'));
        expect(find.text('مجاناً حتى 31/03'), findsOneWidget);
      });

      testWidgets('missing config: the text stays «مجاناً حتى 31/12»', (
        t,
      ) async {
        SubscriptionCycleHelper.applyConfig();
        SubscriptionCycleHelper.nowOverride = () =>
            DateTime.utc(2026, 12, 20, 10);
        await _pump(t, entry.value, const Locale('ar'));
        expect(find.text('مجاناً حتى 31/12'), findsOneWidget);
        expect(
          find.textContaining('مجاناً بالكامل حتى 31/12 بدون'),
          findsOneWidget,
        );
      });

      testWidgets('missing config, English: «Free until 31/12»', (t) async {
        SubscriptionCycleHelper.nowOverride = () =>
            DateTime.utc(2026, 12, 20, 10);
        await _pump(t, entry.value, const Locale('en'));
        expect(find.text('Free until 31/12'), findsOneWidget);
      });
    });
  }

  group('add delegate form', () {
    testWidgets('banner title names the configured day (ar / en)', (t) async {
      _extendedConfig();
      await _pump(
        t,
        const AddDelegateCycleBanner(isFree: true),
        const Locale('ar'),
      );
      expect(find.text('عرض ترويجي مجاني ممتد حتى 31/03/2027'), findsOneWidget);
      expect(find.text('عرض ترويجي مجاني ممتد لنهاية العام'), findsNothing);

      await _pump(
        t,
        const AddDelegateCycleBanner(isFree: true),
        const Locale('en'),
      );
      expect(
        find.text('Free promotional offer extended until 31/03/2027'),
        findsOneWidget,
      );
      expect(_texts(t).where(_arabicLetters.hasMatch), isEmpty);
    });

    testWidgets('banner title keeps «لنهاية العام» with the default config', (
      t,
    ) async {
      SubscriptionCycleHelper.nowOverride = () =>
          DateTime.utc(2026, 12, 20, 10);
      await _pump(
        t,
        const AddDelegateCycleBanner(isFree: true),
        const Locale('ar'),
      );
      expect(find.text('عرض ترويجي مجاني ممتد لنهاية العام'), findsOneWidget);
    });

    testWidgets('free card title and note use the configured day', (t) async {
      _extendedConfig();
      await _pump(
        t,
        const AddDelegateSubscriptionSection(isFree: true, showSubmit: false),
        const Locale('ar'),
      );
      expect(
        find.text('الاشتراك والربط (مجاناً حتى 31/03/2027)'),
        findsOneWidget,
      );
      expect(
        find.text('اشتراك ومتابعة مجاناً بالكامل حتى 31/03/2027'),
        findsOneWidget,
      );
      expect(_texts(t).where((s) => s.contains('31/12')), isEmpty);
    });

    test('ARB placeholders: section title in both languages', () {
      final ar = lookupAppLocalizations(const Locale('ar'));
      final en = lookupAppLocalizations(const Locale('en'));
      expect(
        ar.adfPromoSectionTitle('31/12'),
        'الاشتراك والربط (مجاناً حتى 31/12)',
      );
      expect(
        en.adfPromoSectionTitle('31/12'),
        'Subscription and linking (free until 31/12)',
      );
      expect(ar.hrShellExclusiveFreeUntil('31/12'), 'مجاناً حتى 31/12');
    });
  });
}

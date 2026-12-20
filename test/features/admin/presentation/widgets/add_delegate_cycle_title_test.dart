// TAS-962: the period title of the add-delegate form in the app language.
// Arabic must stay exactly the text of the old Arabic-only helpers.
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_subscription_section.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Locale;

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));

  // Cairo is UTC+3 in summer 2027: 23:59 on 30 June Cairo = 20:59 UTC.
  final lastMinuteH1 = DateTime.utc(2027, 6, 30, 20, 59);
  final firstMinuteH2 = DateTime.utc(2027, 6, 30, 21);

  tearDown(SubscriptionCycleHelper.resetConfigForTest);

  test('30 June 23:59 Cairo is still the first half', () {
    expect(
      localizedCycleTitle(ar, lastMinuteH1),
      'دورة النصف الأول (2027) • 1 يناير حتى 30 يونيو',
    );
    expect(
      localizedCycleTitle(en, lastMinuteH1),
      'First-half period (2027) • 1 January to 30 June',
    );
    expect(localizedCycleShortTitle(ar, lastMinuteH1), 'النصف الأول 2027');
    expect(
      localizedCycleShortTitle(en, lastMinuteH1),
      'the first half of 2027',
    );
  });

  test('1 July 00:00 Cairo is the second half', () {
    expect(
      localizedCycleTitle(ar, firstMinuteH2),
      'دورة النصف الثاني (2027) • 1 يوليو حتى 31 ديسمبر',
    );
    expect(
      localizedCycleTitle(en, firstMinuteH2),
      'Second-half period (2027) • 1 July to 31 December',
    );
    expect(localizedCycleShortTitle(ar, firstMinuteH2), 'النصف الثاني 2027');
    expect(
      localizedCycleShortTitle(en, firstMinuteH2),
      'the second half of 2027',
    );
  });

  test('Arabic equals the old Arabic helpers on both sides of the edge', () {
    for (final d in [
      lastMinuteH1,
      firstMinuteH2,
      DateTime(2027, 6, 30, 23, 59),
      DateTime(2027, 7, 1),
      DateTime.utc(2027, 1, 1, 10),
      DateTime.utc(2027, 12, 31, 10),
    ]) {
      expect(
        localizedCycleTitle(ar, d),
        SubscriptionCycleHelper.getCycleTitleArabic(d),
        reason: '$d',
      );
      expect(
        localizedCycleShortTitle(ar, d),
        SubscriptionCycleHelper.getCycleShortTitleArabic(d),
        reason: '$d',
      );
    }
  });

  test('without a date it follows the app clock', () {
    SubscriptionCycleHelper.nowOverride = () => firstMinuteH2;
    expect(
      localizedCycleTitle(en),
      'Second-half period (2027) • 1 July to 31 December',
    );
    SubscriptionCycleHelper.nowOverride = () => lastMinuteH1;
    expect(localizedCycleShortTitle(ar), 'النصف الأول 2027');
  });

  test('months phrase: «شهر» for one month, «أشهر» otherwise', () {
    expect(
      ar.adfPaidMonthsUntil(1, 'النصف الثاني 2027'),
      'اشتراك 1 شهر حتى نهاية النصف الثاني 2027.',
    );
    for (final m in [2, 3, 5, 6]) {
      expect(
        ar.adfPaidMonthsUntil(m, 'النصف الأول 2027'),
        'اشتراك $m أشهر حتى نهاية النصف الأول 2027.',
      );
    }
    expect(
      en.adfPaidMonthsUntil(6, 'the first half of 2027'),
      'A 6-month subscription until the end of the first half of 2027.',
    );
  });
}

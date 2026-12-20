import 'dart:io';

import 'package:delegate_app/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-1077: the super admin home («Welcome, …», «Quick actions» and its
/// buttons, the stats cards) was fixed Arabic, so it stayed Arabic in
/// English. Every user-facing string now comes from AppLocalizations: no
/// Arabic string literal is left in the screen (comments are fine), and
/// the English texts have no Arabic letter.
void main() {
  final arabic = RegExp('[\\u0600-\\u06FF]');

  test('no Arabic string literal in super_admin_dashboard_screen.dart', () {
    final lines = File(
      'lib/features/admin/presentation/pages/super_admin_dashboard_screen.dart',
    ).readAsLinesSync();
    final offenders = <String>[];
    for (var i = 0; i < lines.length; i++) {
      final code = lines[i].split('//').first;
      final literal = RegExp('\'[^\']*\'|"[^"]*"');
      for (final m in literal.allMatches(code)) {
        if (arabic.hasMatch(m.group(0)!)) offenders.add('${i + 1}: ${m[0]}');
      }
    }
    expect(offenders, isEmpty);
    // A const Arabic title from another page (CompanyBillingPage.title)
    // stayed Arabic in English; labels come from AppLocalizations.
    expect(
      lines.join('\n'),
      isNot(contains('label: CompanyBillingPage.title')),
    );
  });

  test('the English dashboard texts have no Arabic', () {
    final en = AppLocalizationsEn();
    final texts = [
      en.sadWelcome('Fake'),
      en.sadQuickActions,
      en.sadDelegateSubscriptionRequests,
      en.sadReceiptsReport,
      en.sadAddBranch,
      en.sadFinesLog,
      en.sadViewAll,
      en.sadDelegatesCount(1),
      en.sadDelegatesCount(12),
      en.marketingMenuFieldPhotoReports,
      en.logoutConfirmSemantics,
    ];
    expect(texts.where(arabic.hasMatch), isEmpty);
    expect(en.sadDelegatesCount(1), '1 delegate');
    expect(en.sadDelegatesCount(12), '12 delegates');
  });

  test('the HR menu uses the translated renewal and payment titles', () {
    final src = File(
      'lib/features/hr/presentation/pages/hr_main_screen.dart',
    ).readAsStringSync();
    expect(src, isNot(contains('title: SubscriptionRenewalScreen.title')));
    expect(src, isNot(contains('title: CompanyPaymentHistoryPage.title')));
    expect(src, contains('title: l10n.hrShellRenewalTitle'));
    expect(src, contains('title: l10n.supervisorPaymentHistoryTitle'));
  });
}

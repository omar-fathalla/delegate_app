import 'dart:io';

import 'package:delegate_app/core/l10n/full_day_date.dart';
import 'package:delegate_app/core/l10n/locale_code.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

/// TAS-741 (full-day dates) and TAS-766 (photo card time) in English.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });

  final monday = DateTime(2026, 12, 7, 21, 10);

  group('fullDayDate (TAS-741)', () {
    test('English: British order, Latin comma', () {
      expect(fullDayDate(monday, 'en'), 'Monday, 7 December 2026');
      expect(fullDayDate(monday, 'en', withYear: false), 'Monday, 7 December');
    });

    test('Arabic: exactly the label the app always showed', () {
      expect(fullDayDate(monday, 'ar'), 'الاثنين، 7 ديسمبر 2026');
      expect(fullDayDate(monday, 'ar', withYear: false), 'الاثنين، 7 ديسمبر');
      // Same as the old hard-coded pattern with Western digits.
      final old = DateFormat('EEEE، d MMMM yyyy', 'ar')
        ..useNativeDigits = false;
      expect(fullDayDate(monday, 'ar'), old.format(monday));
    });

    test('full tags (ar-EG, en-US) pick the pattern by language', () {
      expect(fullDayDate(monday, 'ar-EG'), 'الاثنين، 7 ديسمبر 2026');
      expect(fullDayDate(monday, 'en-US'), 'Monday, 7 December 2026');
    });

    test('suffix keeps the time part (photo details)', () {
      expect(
        fullDayDateFormat(
          'en',
          withYear: false,
          suffix: ' • h:mm a',
        ).format(monday),
        'Monday, 7 December • 9:10 PM',
      );
      expect(
        fullDayDateFormat(
          'ar',
          withYear: false,
          suffix: ' • h:mm a',
        ).format(monday),
        'الاثنين، 7 ديسمبر • 9:10 م',
      );
    });
  });

  group('localeCodeOf (TAS-766)', () {
    Future<String> timeIn(WidgetTester tester, Locale locale) async {
      late String text;
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              // Same pattern as the HR photo grid card.
              text = DateFormat(
                'MM/dd - hh:mm a',
                localeCodeOf(context),
              ).format(monday);
              return Text(text);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      return text;
    }

    testWidgets('English shows PM, not م', (tester) async {
      final t = await timeIn(tester, const Locale('en'));
      expect(t, '12/07 - 09:10 PM');
      expect(t.contains('م'), isFalse);
    });

    testWidgets('Arabic still shows م', (tester) async {
      final t = await timeIn(tester, const Locale('ar'));
      expect(t.contains('م'), isTrue);
      expect(t.contains('PM'), isFalse);
    });
  });

  group('English strings (TAS-741)', () {
    test('company supervisor, duty photo and offer photo texts', () async {
      final en = await AppLocalizations.delegate.load(const Locale('en'));
      final ar = await AppLocalizations.delegate.load(const Locale('ar'));
      expect(en.roleCompanyAdmin2, 'Company supervisor');
      expect(en.homeDutyPhotos, 'Take proof-of-work photos at your zone');
      expect(
        en.offerPhotosSubtitle.toLowerCase().contains('hypermarket'),
        isFalse,
      );
      // Arabic unchanged.
      expect(ar.roleCompanyAdmin2, 'مشرف الشركة');
      expect(
        ar.homeDutyPhotos,
        'صوّر العروض والعلامات التجارية في الهايبر ماركت والفروع',
      );
      expect(ar.offerPhotosSubtitle, 'صوّر العروض من داخل الهايبر ماركت');
    });
  });

  // Guard: the screens fixed here must not go back to a hard-coded Arabic
  // comma pattern or a hard-coded 'ar' locale.
  test('fixed screens use the helpers, not hard-coded Arabic', () {
    const files = [
      'lib/features/attendance/presentation/pages/attendance_screen.dart',
      'lib/features/hr/presentation/pages/hr_attendance_adjustments_screen.dart',
      'lib/features/tasks/presentation/pages/task_details_screen.dart',
      'lib/features/hr/presentation/pages/delegate_leaves_and_requests_screen.dart',
      'lib/features/photo_permission/presentation/pages/monthly_photo_report_screen.dart',
      'lib/features/photo_permission/presentation/pages/photo_details_page.dart',
      'lib/features/marketing/presentation/pages/branch_home_screen.dart',
      'lib/features/marketing/presentation/pages/branches_marketing_home_screen.dart',
      'lib/features/hr/presentation/pages/tabs/hr_photos_tab.dart',
      'lib/features/photo_permission/presentation/pages/super_admin_photos_and_permissions_screen.dart',
    ];
    for (final f in files) {
      final src = File(f).readAsStringSync();
      expect(src.contains("'EEEE،"), isFalse, reason: f);
    }
    // TAS-766: the photo cards take the app locale.
    final hardAr = RegExp(r"DateFormat\([^)]*,\s*'ar'\)");
    for (final f in files.skip(files.length - 2)) {
      expect(hardAr.hasMatch(File(f).readAsStringSync()), isFalse, reason: f);
    }
    final admin = File(
      'lib/features/admin/presentation/pages/admin_home_screen.dart',
    ).readAsStringSync();
    expect(admin.contains("'Company Supervisor'"), isFalse);
  });
}

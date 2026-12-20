import 'package:delegate_app/features/hr/presentation/pages/hr_leaves_and_excuses_screen.dart';
import 'package:delegate_app/features/hr/presentation/request_duration.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-756: an hourly late-arrival request shows its number in English
/// («2 hours», not «hours»), its hours come from the picked times, and the
/// supervisor approves it as a «request», not a «leave».
void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));

  RequestDuration hours(AppLocalizations l, double h) =>
      RequestDuration.of(l, isHourly: true, hours: h, days: 0);
  RequestDuration days(AppLocalizations l, int d) =>
      RequestDuration.of(l, isHourly: false, hours: 0, days: d);

  group('RequestDuration in English always has the number', () {
    test('hours', () {
      expect(hours(en, 1).text, '1 hour');
      expect(hours(en, 2).text, '2 hours');
      expect(hours(en, 2).amount, '2');
      expect(hours(en, 2).unit, 'hours');
      expect(hours(en, 3).text, '3 hours');
      expect(hours(en, 1.5).text, '1.5 hours');
    });
    test('days', () {
      expect(days(en, 1).text, '1 day');
      expect(days(en, 2).text, '2 days');
      expect(days(en, 5).text, '5 days');
    });
  });

  group('RequestDuration in Arabic is unchanged', () {
    test('one and two are the word alone', () {
      expect(hours(ar, 1).amount, 'ساعة');
      expect(hours(ar, 1).unit, 'المدة');
      expect(hours(ar, 2).text, 'ساعتين');
      expect(days(ar, 1).text, 'يوم');
      expect(days(ar, 2).text, 'يومين');
    });
    test('more is the number + plural, never «2.0»', () {
      expect(hours(ar, 3).text, '3 ساعات');
      expect(days(ar, 5).text, '5 أيام');
      expect(hours(ar, 1.5).amount, '1.5');
    });
  });

  test('formatRequestHours drops «.0»', () {
    expect(formatRequestHours(2.0), '2');
    expect(formatRequestHours(1.5), '1.5');
  });

  group('hourlyRequestHours', () {
    test('09:00–10:00 is 1 hour, 09:00–10:30 is 1.5', () {
      expect(hourlyRequestHours(9 * 60, 10 * 60), 1);
      expect(hourlyRequestHours(9 * 60, 10 * 60 + 30), 1.5);
      expect(hourlyRequestHours(9 * 60, 11 * 60), 2);
    });
    test('To before or equal to From is refused', () {
      expect(hourlyRequestHours(10 * 60, 9 * 60), isNull);
      expect(hourlyRequestHours(9 * 60, 9 * 60), isNull);
    });
  });

  test('isExcuseRequest', () {
    expect(isExcuseRequest({'type': 'delay', 'isHourly': true}), isTrue);
    expect(isExcuseRequest({'type': 'early_leave'}), isTrue);
    expect(isExcuseRequest({'type': 'absence'}), isTrue);
    expect(isExcuseRequest({'type': 'annual'}), isFalse);
    expect(isExcuseRequest({'type': 'sick'}), isFalse);
  });

  group('split view approve button', () {
    Future<void> pump(WidgetTester t, String locale, bool isExcuse) =>
        t.pumpWidget(
          MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale(locale),
            home: Scaffold(
              body: HRLeaveDetailView(
                selection: HRLeaveSelection(
                  key: 'k',
                  delegateName: 'Maria Santos',
                  isPending: true,
                  isExcuse: isExcuse,
                  approve: () async {},
                  reject: () async {},
                  buildDetail: (_) => const SizedBox(),
                ),
              ),
            ),
          ),
        );

    testWidgets('late arrival in English: «Approve request»', (t) async {
      await pump(t, 'en', true);
      expect(find.text('Approve request'), findsOneWidget);
      expect(find.text('Approve leave'), findsNothing);
    });
    testWidgets('annual leave in English keeps «Approve leave»', (t) async {
      await pump(t, 'en', false);
      expect(find.text('Approve leave'), findsOneWidget);
    });
    testWidgets('Arabic: «اعتماد الطلب» for an excuse, leave unchanged', (
      t,
    ) async {
      await pump(t, 'ar', true);
      expect(find.text('اعتماد الطلب'), findsOneWidget);
      await pump(t, 'ar', false);
      expect(find.text('اعتماد الإجازة'), findsOneWidget);
    });
  });

  test('supervisor messages for an excuse say «request»', () {
    expect(
      en.hrExcuseApprovedSnack('Maria Santos'),
      'Request for "Maria Santos" approved',
    );
    expect(
      en.hrExcuseRejectedSnack('Maria Santos'),
      'Request of "Maria Santos" rejected',
    );
    expect(ar.hrLeaveApprovedSnack('س'), 'تم اعتماد طلب الإجازة لـ "س" بنجاح');
  });
}

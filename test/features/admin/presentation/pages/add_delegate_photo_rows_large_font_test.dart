// TAS-977: with a large font the photo rows of the add-delegate form put the
// «Choose» button under the text, so the title keeps the whole row width and
// long English words are not broken in the middle. With a normal font the
// button stays beside the text.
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

Future<void> _pump(
  WidgetTester t, {
  required Locale locale,
  required double width,
  required double scale,
}) async {
  t.view.physicalSize = Size(width, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  WebRuntimePolicy.debugIsWebOverride = false;
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(const Color(0xFF6750A4)),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: AddDelegateFormScreen(
        supervisor: _supervisor(),
        debugOrganizationsLoader: () async => [
          {'uid': 'fake-org-0', 'name': 'فتح الله ماركت (تجريبي)'},
        ],
        debugFreeChainOnlyLoader: () async => false,
      ),
    ),
  );
  await t.pumpAndSettle();
}

const _rows = {
  'add_delegate_pick_profile': (
    en: "Delegate's personal photo *",
    ar: 'الصورة الشخصية للمندوب *',
  ),
  'add_delegate_pick_id_front': (
    en: 'National ID card (front) *',
    ar: 'بطاقة الرقم القومي (الوجه) *',
  ),
  'add_delegate_pick_id_back': (
    en: 'National ID card (back) *',
    ar: 'بطاقة الرقم القومي (الظهر) *',
  ),
};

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

  tearDown(WebRuntimePolicy.debugReset);

  for (final locale in const [Locale('en'), Locale('ar')]) {
    for (final width in const [360.0, 411.0]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        final stacked = scale >= 1.3;
        testWidgets('${locale.languageCode} ${width.toInt()}dp x$scale: '
            'button ${stacked ? 'under' : 'beside'} the text', (t) async {
          await _pump(t, locale: locale, width: width, scale: scale);
          expect(t.takeException(), isNull);
          for (final MapEntry(key: key, value: texts) in _rows.entries) {
            final title = locale.languageCode == 'en' ? texts.en : texts.ar;
            final titleFinder = find.text(title);
            final button = find.byKey(ValueKey(key));
            expect(titleFinder, findsOneWidget, reason: title);
            expect(button, findsOneWidget, reason: key);
            final titleRect = t.getRect(titleFinder);
            final buttonRect = t.getRect(button);
            if (stacked) {
              expect(
                buttonRect.top,
                greaterThanOrEqualTo(titleRect.bottom),
                reason: '$key under «$title»',
              );
            } else {
              expect(
                buttonRect.top,
                lessThan(titleRect.bottom),
                reason: '$key beside «$title»',
              );
            }
          }
          // The longest English title fits on one line of its column when
          // stacked (no word is cut in the middle).
          if (stacked && locale.languageCode == 'en') {
            final title = find.text(_rows.values.first.en);
            final style = DefaultTextStyle.of(
              t.element(title),
            ).style.merge(t.widget<Text>(title).style);
            final painter = TextPainter(
              text: TextSpan(text: "Delegate's", style: style),
              textDirection: TextDirection.ltr,
              textScaler: TextScaler.linear(scale),
            )..layout();
            expect(painter.width, lessThan(t.getSize(title).width));
            painter.dispose();
          }
        });
      }
    }
  }
}

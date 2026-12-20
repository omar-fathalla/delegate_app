// TAS-963: on send, «إضافة مندوب» shows the duplicate-check messages
// (pending request, delegate already in the company, failed check, identity
// conflict) in the app language. Arabic stays the old text verbatim.
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/cubit/theme_cubit.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/providers/locale_provider.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/data/chain_duplicate_lookup.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_form_screen.dart';
import 'package:delegate_app/features/admin/presentation/widgets/add_delegate_subscription_section.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/main.dart' show localeProvider;
import 'package:delegate_app/web/hr_system/hr_shell_link.dart';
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

final _arabic = RegExp('[\u0600-\u06FF]');

/// Opens the mobile form, fills valid personal details and presses send.
/// [lookup] replaces the Firestore duplicate check.
Future<void> _submitWith(
  WidgetTester t,
  Locale locale,
  Future<DuplicateChainLookup> Function() lookup,
) async {
  SubscriptionCycleHelper.nowOverride = () => DateTime.utc(2026, 6, 10, 10);
  t.view.physicalSize = const Size(400, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  WebRuntimePolicy.debugIsWebOverride = false;
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(const Color(0xFF6750A4)),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AddDelegateFormScreen(
        supervisor: _supervisor(),
        debugOrganizationsLoader: () async => [
          {'uid': 'fake-org-0', 'name': 'فتح الله ماركت (تجريبي)'},
        ],
        debugFreeChainOnlyLoader: () async => false,
        debugDuplicateLookup: lookup,
      ),
    ),
  );
  await t.pumpAndSettle();
  const fields = {
    'add_delegate_first_name_field': 'Ahmed',
    'add_delegate_second_name_field': 'Ali',
    'add_delegate_third_name_field': 'Hassan',
    'add_delegate_phone_field': '01012345678',
    'add_delegate_national_id_field': '29901010101772',
  };
  for (final e in fields.entries) {
    await t.enterText(
      find.descendant(
        of: find.byKey(Key(e.key)),
        matching: find.byType(EditableText),
      ),
      e.value,
    );
  }
  final send = find.descendant(
    of: find.byType(AddDelegateSubmitButton),
    matching: find.byType(FilledButton),
  );
  await t.ensureVisible(send.first);
  await t.tap(send.first);
  await t.pumpAndSettle();
}

/// The text of the snack bar on screen.
String _snackText(WidgetTester t) {
  final snack = find.byType(SnackBar);
  expect(snack, findsOneWidget);
  return t
      .widgetList<Text>(find.descendant(of: snack, matching: find.byType(Text)))
      .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '')
      .where((s) => s.trim().isNotEmpty)
      .join(' ');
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

  Future<DuplicateChainLookup> pending() async => const DuplicateChainLookup(
    duplicateOrgUids: {'fake-org-0'},
    pendingOrgUids: {'fake-org-0'},
    delegateOrgUids: {'fake-org-0'},
    existingDelegateUid: 'd1',
  );
  Future<DuplicateChainLookup> existing() async => const DuplicateChainLookup(
    duplicateOrgUids: {'fake-org-0'},
    delegateOrgUids: {'fake-org-0'},
    existingDelegateUid: 'd1',
  );
  Future<DuplicateChainLookup> failed() async =>
      throw const DuplicateChainLookupException();
  Future<DuplicateChainLookup> mismatch() async =>
      throw const DuplicateChainLookupException(
        DuplicateLookupFailure.phoneNationalIdMismatch,
      );

  group('English', () {
    testWidgets('pending request (wins over an existing delegate)', (t) async {
      await _submitWith(t, const Locale('en'), pending);
      final text = _snackText(t);
      expect(text, contains('already has a request under review'));
      expect(_arabic.hasMatch(text), isFalse, reason: text);
    });

    testWidgets('delegate already in the company', (t) async {
      await _submitWith(t, const Locale('en'), existing);
      final text = _snackText(t);
      expect(text, contains('already registered in the company'));
      expect(_arabic.hasMatch(text), isFalse, reason: text);
    });

    testWidgets('failed duplicate check', (t) async {
      await _submitWith(t, const Locale('en'), failed);
      final text = _snackText(t);
      expect(text, contains("Couldn't check the registered delegates"));
      expect(_arabic.hasMatch(text), isFalse, reason: text);
    });

    testWidgets('phone and national ID conflict', (t) async {
      await _submitWith(t, const Locale('en'), mismatch);
      final text = _snackText(t);
      expect(text, contains('different national ID'));
      expect(text, isNot(contains('Try again')));
      expect(_arabic.hasMatch(text), isFalse, reason: text);
    });
  });

  group('Arabic: the old texts verbatim', () {
    testWidgets('pending request', (t) async {
      await _submitWith(t, const Locale('ar'), pending);
      expect(find.text(kDelegateRequestPendingMessage), findsOneWidget);
    });

    testWidgets('delegate already in the company', (t) async {
      await _submitWith(t, const Locale('ar'), existing);
      expect(find.text(kDelegateAlreadyInCompanyMessage), findsOneWidget);
    });

    testWidgets('failed duplicate check', (t) async {
      await _submitWith(t, const Locale('ar'), failed);
      expect(
        find.text('تعذر التحقق من المندوبين المسجلين. أعد المحاولة.'),
        findsOneWidget,
      );
    });

    testWidgets('phone and national ID conflict', (t) async {
      await _submitWith(t, const Locale('ar'), mismatch);
      expect(
        find.text(
          'رقم الهاتف مسجّل لمندوب برقم قومي مختلف. لا يمكن ربط هذا الطلب بتلك الهوية. راجع الرقم القومي ورقم الهاتف.',
        ),
        findsOneWidget,
      );
    });
  });
}

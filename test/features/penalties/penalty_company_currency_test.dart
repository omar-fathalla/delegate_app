import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/features/hr/data/company_currency_cache.dart';
import 'package:delegate_app/features/hr/domain/entities/payroll_currency.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_penalties_list_page.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_money.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/supervisor_penalty_sheet.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-755: penalty amounts are shown in the company's currency
/// (`company_payroll_configs/{id}.currency`), EGP when it is missing or
/// cannot be read, and a list over several companies never adds dirhams to
/// pounds.
PenaltyEntity _penalty({
  String companyId = 'aed-co',
  double fine = 50,
  PenaltyStatus status = PenaltyStatus.issued,
}) => PenaltyEntity(
  penaltyId: 'p-$companyId-$fine',
  companyId: companyId,
  companyName: companyId,
  createdById: 'u',
  createdByName: 'U',
  title: 't',
  category: ViolationCategory.dataMissing,
  incidentDescription: '',
  fineAmount: fine,
  currency: 'EGP',
  status: status,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  evidenceFiles: const [],
);

Delegate _delegate({
  String companyUID = 'aed-co',
  UserRole role = UserRole.delegate,
}) => Delegate(
  uid: 'd-$role',
  firstName: 'Maria',
  middleName: 'b',
  lastName: 'Santos',
  fullName: 'Maria Santos',
  nationalityID: '1',
  motherName: 'm',
  city: 'dubai',
  phoneNumber: '010',
  gender: DelegateGender.female,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: 'o1',
  organizationName: 'O',
  companyUID: companyUID,
  companyName: 'C',
  status: DelegateStatus.active,
  delegatePublicId: 'p',
  allReceiptCodes: const [],
  createdAt: DateTime(2020),
  createdBy: 'x',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
  allOrganizationNames: const [],
);

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));

  group('Money with a currency label', () {
    test('default stays «ج.م» (other screens unchanged)', () {
      expect(Money.formatEgp(1250.5), '1,250.50 ج.م');
      expect(Money.deductionEgp(0), '0.00 ج.م');
    });
    test('AED and EGP labels in English and Arabic', () {
      expect(
        Money.formatEgp(1250.5, currency: PayrollCurrency.aed.label(en)),
        '1,250.50 AED',
      );
      expect(
        Money.formatEgp(0, currency: PayrollCurrency.egp.label(en)),
        '0.00 EGP',
      );
      expect(
        Money.formatEgp(10, currency: PayrollCurrency.aed.label(ar)),
        '10.00 د.إ',
      );
      expect(
        Money.formatEgp(10, currency: PayrollCurrency.egp.label(ar)),
        '10.00 ج.م',
      );
    });
    test('a deduction keeps the minus sign; zero has none', () {
      final aed = PayrollCurrency.aed.label(en);
      expect(
        Money.deductionEgp(185, currency: aed),
        '\u2066\u2212185.00\u2069 AED',
      );
      expect(Money.deductionEgp(0, currency: aed), '0.00 AED');
    });
  });

  group('penaltyAmountLabel', () {
    test('in the company currency', () {
      final aed = PayrollCurrency.aed.label(en);
      expect(
        penaltyAmountLabel(
          _penalty(status: PenaltyStatus.pendingGeneralManager),
          currency: aed,
        ),
        '50.00 AED',
      );
      expect(
        penaltyAmountLabel(
          _penalty(status: PenaltyStatus.deducted),
          currency: aed,
        ),
        '\u2066\u221250.00\u2069 AED',
      );
    });
  });

  group('penaltyTotalLabel', () {
    PayrollCurrency currencyOf(String id) =>
        id == 'aed-co' ? PayrollCurrency.aed : PayrollCurrency.egp;

    test('one company: one total in its currency', () {
      expect(
        penaltyTotalLabel(
          [_penalty(fine: 100), _penalty(fine: 85)],
          currencyOf,
          en,
        ),
        '185.00 AED',
      );
    });
    test('several currencies: a total per currency, never one sum', () {
      expect(
        penaltyTotalLabel(
          [
            _penalty(fine: 100),
            _penalty(companyId: 'egp-co', fine: 1000),
            _penalty(fine: 400),
          ],
          currencyOf,
          en,
        ),
        '1,000.00 EGP · 500.00 AED',
      );
    });
    test('no penalty: zero in the viewer company currency', () {
      expect(
        penaltyTotalLabel(
          const [],
          currencyOf,
          en,
          fallback: PayrollCurrency.aed,
        ),
        '0.00 AED',
      );
      expect(penaltyTotalLabel(const [], currencyOf, ar), '0.00 ج.م');
    });
  });

  group('CompanyCurrencyCache', () {
    test('reads each company once and notifies', () async {
      var reads = 0;
      final cache = CompanyCurrencyCache(
        read: (id) async {
          reads++;
          return id == 'aed-co' ? 'AED' : null;
        },
      );
      var notified = 0;
      cache.addListener(() => notified++);
      expect(cache.of('aed-co'), PayrollCurrency.egp);
      await cache.ensure(['aed-co', 'egp-co', '', 'aed-co']);
      await cache.ensure(['aed-co']);
      expect(cache.of('aed-co'), PayrollCurrency.aed);
      expect(cache.of('egp-co'), PayrollCurrency.egp);
      expect(reads, 2);
      expect(notified, 1);
    });
    test('a refused read (permission-denied) is EGP, not an error', () async {
      final cache = CompanyCurrencyCache(
        read: (_) async => throw Exception('permission-denied'),
      );
      await cache.ensure(['marketing-co']);
      expect(cache.of('marketing-co'), PayrollCurrency.egp);
    });
  });

  group('SupervisorPenaltySheet amount label', () {
    Future<void> pump(
      WidgetTester tester, {
      required String locale,
      required Object? code,
    }) async {
      final cache = CompanyCurrencyCache(read: (_) async => code);
      addTearDown(cache.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale(locale),
          home: Scaffold(
            body: SupervisorPenaltySheet(
              delegate: _delegate(),
              supervisor: _delegate(role: UserRole.admin),
              currencies: cache,
              submitOverride: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('AED company in English: «Penalty amount (AED)»', (
      tester,
    ) async {
      await pump(tester, locale: 'en', code: 'AED');
      expect(find.text('Penalty amount (AED)'), findsOneWidget);
      expect(find.text('Penalty amount (EGP)'), findsNothing);
    });
    testWidgets('company without a config in English: «Penalty amount (EGP)»', (
      tester,
    ) async {
      await pump(tester, locale: 'en', code: null);
      expect(find.text('Penalty amount (EGP)'), findsOneWidget);
    });
    testWidgets('Egyptian company in Arabic keeps «قيمة الجزاء (ج.م)»', (
      tester,
    ) async {
      await pump(tester, locale: 'ar', code: 'EGP');
      expect(find.text('قيمة الجزاء (ج.م)'), findsOneWidget);
    });
  });
}

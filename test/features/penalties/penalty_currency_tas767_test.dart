import 'dart:async';
import 'dart:io';

import 'package:delegate_app/features/hr/data/company_currency_cache.dart';
import 'package:delegate_app/features/hr/domain/entities/payroll_currency.dart';
import 'package:delegate_app/features/penalties/data/models/penalty_rule_model.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/domain/entities/standard_violation.dart';
import 'package:delegate_app/features/penalties/presentation/utils/penalty_money.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/supervisor_penalty_sheet.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-767: penalty texts follow the company's currency
/// (`company_payroll_configs/{id}.currency`), never a fixed «ج.م». Shared
/// rules (catalog, settings, StandardViolation) carry no currency word.
PenaltyRuleModel _rule({double fine = 500, double? repeated = 1000}) =>
    PenaltyRuleModel(
      id: 'rule-12',
      title: 'تأخير',
      defaultFine: fine,
      repeatedFine: repeated,
      category: ViolationCategory.protocolBreach,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

Delegate _delegate({UserRole role = UserRole.delegate}) => Delegate(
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
  companyUID: 'aed-co',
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

  group('PayrollCurrency.labelAr (stored Arabic notification text)', () {
    test('matches the Arabic l10n labels', () {
      expect(PayrollCurrency.egp.labelAr, 'ج.م');
      expect(PayrollCurrency.aed.labelAr, 'د.إ');
      expect(PayrollCurrency.egp.labelAr, PayrollCurrency.egp.label(ar));
      expect(PayrollCurrency.aed.labelAr, PayrollCurrency.aed.label(ar));
    });
    test('fromCode: AED (any case / spaces) else EGP', () {
      expect(PayrollCurrency.fromCode(' aed ').code, 'AED');
      for (final odd in [null, '', 'EGP', 'USD', 7]) {
        expect(PayrollCurrency.fromCode(odd).code, 'EGP', reason: '$odd');
      }
    });
  });

  group('ruleAmountLabel', () {
    test('one company: its currency', () {
      expect(
        ruleAmountLabel(500, en, currency: PayrollCurrency.aed),
        '500.00 AED',
      );
      expect(
        ruleAmountLabel(500, ar, currency: PayrollCurrency.aed),
        '500.00 د.إ',
      );
      expect(
        ruleAmountLabel(1500, ar, currency: PayrollCurrency.egp),
        '1,500.00 ج.م',
      );
    });
    test('no single company: the number alone, no currency word', () {
      expect(ruleAmountLabel(1500, ar), '1,500.00');
      expect(ruleAmountLabel(1500, en), '1,500.00');
    });
  });

  group('StandardViolation.fromRule', () {
    test('shared rule amounts carry no currency word', () {
      final v = StandardViolation.fromRule(_rule(), 1);
      expect(v.action1, '500');
      expect(v.action2, '1000');
      expect(v.action1.contains('ج.م'), isFalse);
      expect(
        StandardViolation.fromRule(_rule(repeated: null), 1).action2,
        isNull,
      );
    });
  });

  group('CompanyCurrencyCache.resolve (value written on a new penalty)', () {
    test('waits for a read already running, reads once', () async {
      var reads = 0;
      final gate = Completer<Object?>();
      final cache = CompanyCurrencyCache(
        read: (_) {
          reads++;
          return gate.future;
        },
      );
      var notified = 0;
      cache.addListener(() => notified++);
      final first = cache.ensure(['aed-co']);
      final resolved = cache.resolve('aed-co');
      gate.complete('AED');
      await first;
      expect(await resolved, PayrollCurrency.aed);
      expect(reads, 1);
      expect(notified, 1);
    });
    test('missing config, failed read, empty id: EGP', () async {
      expect(
        await CompanyCurrencyCache(read: (_) async => null).resolve('x'),
        PayrollCurrency.egp,
      );
      expect(
        await CompanyCurrencyCache(
          read: (_) async => throw Exception('permission-denied'),
        ).resolve('x'),
        PayrollCurrency.egp,
      );
      expect(
        await CompanyCurrencyCache(read: (_) async => 'AED').resolve(''),
        PayrollCurrency.egp,
      );
    });
  });

  group('l10n with a {currency} placeholder', () {
    test('admin create page fine suffix', () {
      expect(
        en.penCurrencyBySchedule(PayrollCurrency.aed.label(en)),
        'AED (set by the schedule)',
      );
      expect(
        ar.penCurrencyBySchedule(PayrollCurrency.aed.label(ar)),
        'د.إ (محدد باللائحة)',
      );
      expect(
        ar.penCurrencyBySchedule(PayrollCurrency.egp.label(ar)),
        'ج.م (محدد باللائحة)',
      );
    });
    test('supervisor sheet max amount', () {
      expect(
        en.penSupAmountMax('10000', PayrollCurrency.aed.label(en)),
        'Maximum amount is 10000 AED',
      );
      expect(
        ar.penSupAmountMax('10000', PayrollCurrency.egp.label(ar)),
        'أقصى قيمة 10000 ج.م',
      );
    });
  });

  testWidgets(
    'supervisor sheet: the max-amount error is in the company currency',
    (tester) async {
      final cache = CompanyCurrencyCache(read: (_) async => 'AED');
      addTearDown(cache.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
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
      await tester.enterText(
        find.byKey(const Key('supervisor_penalty_amount')),
        '20000',
      );
      final submit = find.byKey(const Key('supervisor_penalty_submit'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Maximum amount is 10000 AED'), findsOneWidget);
      expect(find.textContaining('EGP'), findsNothing);
    },
  );

  test('no fixed «ج.م» / EGP left in the penalty screens and notifications', () {
    const files = [
      'lib/features/penalties/data/datasources/penalty_remote_data_source.dart',
      'lib/features/penalties/domain/entities/standard_violation.dart',
      'lib/features/penalties/presentation/pages/admin_create_penalty_page.dart',
      'lib/features/penalties/presentation/pages/penalty_rules_catalog_page.dart',
      'lib/features/penalties/presentation/pages/penalty_rules_settings_page.dart',
    ];
    for (final f in files) {
      final src = File(f).readAsStringSync();
      expect(src.contains('ج.م'), isFalse, reason: f);
      expect(src.contains("currency: 'EGP'"), isFalse, reason: f);
      expect(src.contains('Money.formatEgp(item.'), isFalse, reason: f);
    }
    // The 1000 approval limit is unchanged (user decision). TAS-1138: the
    // notification that names it is written by the server only.
    expect(
      File(
        'functions/src/penalty_notify_logic.ts',
      ).readAsStringSync().contains('fine <= 1000 ?'),
      isTrue,
    );
  });
}

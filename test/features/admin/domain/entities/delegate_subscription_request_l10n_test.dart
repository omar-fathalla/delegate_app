// TAS-838: the app-language labels of a subscription request. In Arabic they
// are the same text as the Arabic getters the web and notifications keep;
// in English they have no Arabic letter.
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _ar = lookupAppLocalizations(const Locale('ar'));
final _arabic = RegExp('[؀-ۿ]');

DelegateSubscriptionRequest _req(Map<String, dynamic> over) =>
    DelegateSubscriptionRequest.fromMap({
      'status': 'pending',
      'requestType': 'renewal',
      'paymentMethod': 'paymob',
      'paymentStatus': 'pending',
      'createdAt': DateTime(2026, 12, 10).toIso8601String(),
      'items': [
        {'uid': 'd1', 'fullName': 'Fake One', 'fee': 250},
        {'uid': 'd2', 'fullName': 'Fake Two', 'fee': 250},
      ],
      ...over,
    }, 'seed-fake-tas838-r');

void main() {
  test('payment methods', () {
    for (final m in SubscriptionPaymentMethod.values) {
      expect(m.localizedName(_ar), m.displayName, reason: m.name);
      expect(m.localizedName(_en), isNot(matches(_arabic)), reason: m.name);
    }
  });

  test('payment states', () {
    for (final s in SubscriptionPaymentStatus.values) {
      expect(s.localizedLabel(_ar), s.arabicLabel, reason: s.name);
      expect(s.localizedLabel(_en), isNot(matches(_arabic)), reason: s.name);
    }
  });

  test('doc_reupload documents', () {
    for (final keys in [
      <String>[],
      ['nationalityId'],
      ['nationalityId', 'personalPhoto', 'paymentReceipt'],
    ]) {
      final r = _req({'requestType': 'doc_reupload', 'docKeys': keys});
      expect(r.localizedDocReuploadLabel(_ar), r.docReuploadLabel);
      expect(r.localizedDocReuploadLabel(_en), isNot(matches(_arabic)));
    }
    expect(
      _req({
        'requestType': 'doc_reupload',
        'docKeys': ['nationalityId', 'personalPhoto'],
      }).localizedDocReuploadLabel(_en),
      'ID card and profile photo',
    );
  });

  test('renewal headline', () {
    final cases = [
      _req({}),
      _req({'status': 'approved', 'paymentStatus': 'paid'}),
      _req({'paymentMethod': 'company_deduction'}),
      _req({
        'paymentMethod': 'free_chain',
        'paymentStatus': 'waived',
        'items': [
          {'uid': 'd1', 'fullName': 'Fake One', 'fee': 0},
        ],
      }),
    ];
    for (final r in cases) {
      expect(r.localizedRenewalHeadline(_ar), r.renewalCardHeadline);
      expect(r.localizedPaymentStatusLabel(_ar), r.paymentStatusLabel);
      expect(r.localizedRenewalHeadline(_en), isNot(matches(_arabic)));
    }
    expect(
      cases.first.localizedRenewalHeadline(_en),
      'Renewal request (2 delegates) • Awaiting payment • '
      'Approved automatically after the payment',
    );
    expect(
      cases.last.localizedRenewalHeadline(_en),
      'Renewal request (1 delegate) • Free (base chain)',
    );
  });
}

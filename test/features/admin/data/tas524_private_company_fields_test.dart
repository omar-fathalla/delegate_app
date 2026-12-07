// TAS-524: the private company fields are never copied to a new chain.
import 'package:delegate_app/features/admin/data/company_chain_registration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('buildChainCompanyRecord drops the private fields, keeps the rest', () {
    final record = buildChainCompanyRecord(
      template: {
        'name': 'Fake Co',
        'type': 'distributor',
        'hasDeferredPayment': true,
        'documentUrls': {'commercialRegister': 'u1', 'taxCard': 'u2'},
        'commercialRegisterNumber': 'CR-1',
        'taxCardNumber': 'TX-1',
        'phone': '01000000099',
        'email': 'fake-co@tashil-dev.test',
      },
      companyUID: 'seed-fake-tas524-co',
      companyName: 'Fake Co',
      orgId: 'o2',
      orgName: 'chain o2',
      orgCode: 'O2',
      companyCode: '9001',
      status: 'Active',
    );
    for (final f in kPrivateCompanyFields) {
      expect(record.containsKey(f), isFalse, reason: f);
    }
    expect(record['type'], 'distributor');
    expect(record['hasDeferredPayment'], isTrue);
    expect(record['organizationUID'], 'o2');
  });

  test('the five private fields', () {
    expect(kPrivateCompanyFields, {
      'documentUrls',
      'commercialRegisterNumber',
      'taxCardNumber',
      'phone',
      'email',
    });
  });
}

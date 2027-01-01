// TAS-1190: the form's rules are the website's (personal-info-step.ts,
// delegate-documents-step.ts, delegate-fee.ts).
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fathalla_test_data.dart';

void main() {
  FathallaPersonalInfo info({
    String middle = 'محمود',
    String mother = 'منى',
    String id = '29901010100000',
    String phone = '01000001190',
    String city = 'القاهرة',
  }) => FathallaPersonalInfo(
    firstName: 'أحمد',
    middleName: middle,
    lastName: 'علي',
    motherName: mother,
    nationalId: id,
    phone: phone,
    city: city,
  );

  test('an Egyptian ID needs the middle name, the mother and the city', () {
    expect(info().isValid, isTrue);
    expect(info(middle: '').isValid, isFalse);
    expect(info(mother: '').isValid, isFalse);
    expect(info(city: '').isValid, isFalse);
  });

  test('an Emirates ID does not, but a typed name still has 2 letters', () {
    const id = '784199012345678';
    expect(info(id: id, middle: '', mother: '', city: '').isValid, isTrue);
    expect(info(id: id, middle: 'أ').isValid, isFalse);
    expect(info(id: id, middle: '').fullName, 'أحمد علي');
  });

  test('impossible IDs and wrong mobiles are refused, UAE mobiles pass', () {
    expect(info(id: '29913010100000').isValid, isFalse);
    expect(info(id: '2990101010').isValid, isFalse);
    expect(info(phone: '0100000119').isValid, isFalse);
    expect(info(phone: '0501234567').isValid, isTrue);
  });

  test('27 cities, no repeats', () {
    expect(kFathallaCities.toSet(), hasLength(27));
  });

  test('prices from 2027', () {
    expect(fathallaDelegatePrice('Advertising'), 600);
    expect(fathallaDelegatePrice('Product'), 1000);
    expect(fathallaDelegatePrice('Recruitment'), 500);
    expect(fathallaDelegatePrice(null), 100);
  });

  test('file type and size per paper', () {
    const mb = 1024 * 1024;
    FathallaFileProblem? check(FathallaPaper p, String n, int b) =>
        fathallaFileProblem(p.maxMb, n, b);
    expect(check(FathallaPaper.personalPhoto, 'a.JPG', 5 * mb), isNull);
    expect(
      check(FathallaPaper.personalPhoto, 'a.jpg', 5 * mb + 1),
      FathallaFileProblem.size,
    );
    expect(check(FathallaPaper.health, 'a.pdf', 15 * mb), isNull);
    expect(check(FathallaPaper.health, 'a.docx', 9), FathallaFileProblem.type);
    expect(check(FathallaPaper.health, 'pdf', 9), FathallaFileProblem.type);
    expect(check(FathallaPaper.health, 'a.pdf', 0), FathallaFileProblem.empty);
  });

  test('required papers: photo, ID and the two receipts with their codes', () {
    expect(const FathallaPapers().missing, [
      FathallaPaper.personalPhoto,
      FathallaPaper.nationalId,
      FathallaPaper.paymentReceipt,
      FathallaPaper.electronicReceipt,
    ]);
    expect(fakePapers().isValid, isTrue);
    expect(fakePapers().codes, ['11901', '11902']);
    expect(
      fakePapers()
          .copyWith(electronicCode: '')
          .codeProblem(FathallaPaper.electronicReceipt),
      FathallaCodeProblem.missing,
    );
    expect(
      fakePapers()
          .copyWith(receiptCode: '12a')
          .codeProblem(FathallaPaper.paymentReceipt),
      FathallaCodeProblem.format,
    );
  });

  test('the two codes must differ, also with Arabic digits', () {
    final same = fakePapers().copyWith(receiptCode: '١١٩٠٢');
    expect(
      same.codeProblem(FathallaPaper.paymentReceipt),
      FathallaCodeProblem.same,
    );
    expect(same.isValid, isFalse);
  });

  test('«يخصم من الشركة»: no payment receipt, and an old one is not sent', () {
    final p = fakePapers().copyWith(
      deductedFromCompany: true,
      receiptCode: '11902',
    );
    expect(p.isValid, isTrue);
    expect(p.codes, ['11902']);
    expect(p.sentFiles.keys, isNot(contains(FathallaPaper.paymentReceipt)));
  });
}

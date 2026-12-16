// TAS-214: «بيت الجملة» contains «جملة» and used to show as «جملة ماركت».
import 'package:delegate_app/core/l10n/display_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Beit El Gomla is matched before Gomla Market', () {
    expect(chainKeyOf('بيت الجملة'), ChainKey.beitElGomla);
    expect(chainKeyOf('سوبر ماركت بيت الجملة'), ChainKey.beitElGomla);
    expect(chainKeyOf('Beit El Gomla'), ChainKey.beitElGomla);
    expect(chainDisplayName('بيت الجملة', isArabic: true), 'بيت الجملة');
    expect(chainDisplayName('بيت الجملة', isArabic: false), 'Beit El Gomla');
  });

  test('other chains keep their names', () {
    expect(chainDisplayName('جملة ماركت', isArabic: true), 'جملة ماركت');
    expect(chainDisplayName('Gomla Market', isArabic: true), 'جملة ماركت');
    expect(
      chainDisplayName('فتح الله (تجريبي)', isArabic: true),
      'فتح الله ماركت',
    );
    expect(chainDisplayName('zahran', isArabic: true), 'زهران ماركت');
    expect(chainDisplayName('كارفور', isArabic: false), 'Carrefour');
    expect(chainDisplayName('  مترو  ', isArabic: true), 'مترو');
  });

  // TAS-881: one identity for a chain in any language, used to compare and
  // dedupe raw names on the delegates screen.
  test('chainCompareKey matches a chain across languages', () {
    expect(chainCompareKey('كارفور'), chainCompareKey('Carrefour'));
    expect(chainCompareKey(' زهران '), chainCompareKey('Zahran Market'));
    expect(chainCompareKey('كارفور'), isNot(chainCompareKey('زهران')));
    expect(chainCompareKey('  مترو  '), 'مترو');
    expect(chainCompareKey('مترو'), isNot(chainCompareKey('Metro')));
    expect(chainCompareKey(''), '');
  });
}

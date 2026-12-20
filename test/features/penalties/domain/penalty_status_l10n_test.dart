// TAS-836: every penalty status has an English and an Arabic label for the
// cards; the Arabic label is the same text as `displayName`, which stays
// Arabic for the notification text and search.
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

final _arabic = RegExp('[؀-ۿ]');

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));

  for (final status in PenaltyStatus.values) {
    test('$status: English label, Arabic label = displayName', () {
      final enLabel = status.localizedName(en);
      expect(enLabel.trim(), isNotEmpty);
      expect(_arabic.hasMatch(enLabel), isFalse, reason: enLabel);
      expect(status.localizedName(ar), status.displayName);
      expect(_arabic.hasMatch(status.displayName), isTrue);
    });
  }

  test('English labels are distinct', () {
    final labels = PenaltyStatus.values.map((s) => s.localizedName(en));
    expect(labels.toSet(), hasLength(PenaltyStatus.values.length));
  });

  test('issued and the «other» category read as in the Serco demo', () {
    expect(PenaltyStatus.issued.localizedName(en), 'Issued and approved');
    expect(PenaltyStatus.issued.localizedName(ar), 'محررة وموافق عليها');
    expect(ViolationCategory.other.localizedName(en), 'Other');
    expect(ViolationCategory.other.localizedName(ar), 'أخرى');
  });
}

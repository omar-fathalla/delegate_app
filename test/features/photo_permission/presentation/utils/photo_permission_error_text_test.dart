// TAS-856 (PR 2): the «already has a permission» refusal is shown in the
// app language on both request screens (supervisor: sppAlreadyActive, HR:
// hrTabsPhotoPermissionExists), never as the raw code.
import 'package:delegate_app/features/photo_permission/domain/photo_permission_failures.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/utils/photo_permission_error_text.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const exists = PhotoPermissionError(
    message: kPhotoPermissionExistsCode,
    alreadyExists: true,
  );

  for (final lang in ['en', 'ar']) {
    final l10n = lookupAppLocalizations(Locale(lang));
    test('$lang: supervisor and HR get their own text, not the code', () {
      final sup = photoPermissionErrorText(
        exists,
        existsText: l10n.sppAlreadyActive,
      );
      final hr = photoPermissionErrorText(
        exists,
        existsText: l10n.hrTabsPhotoPermissionExists,
      );
      expect(sup, l10n.sppAlreadyActive);
      expect(hr, l10n.hrTabsPhotoPermissionExists);
      for (final t in [sup, hr]) {
        expect(t, isNot(contains(kPhotoPermissionExistsCode)));
      }
      if (lang == 'en') {
        expect(sup, isNot(matches(RegExp('[؀-ۿ]'))));
        expect(hr, isNot(matches(RegExp('[؀-ۿ]'))));
      }
    });
  }

  test('other errors keep their message', () {
    expect(
      photoPermissionErrorText(
        const PhotoPermissionError(message: 'boom'),
        existsText: 'exists',
      ),
      'boom',
    );
  });
}

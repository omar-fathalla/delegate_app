import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';

/// TAS-1093: the app language for texts built where there is no
/// [BuildContext], such as the «server not reached» message the data layer
/// puts in a failure (`firestore_error_handler.dart`). `LocaleProvider`
/// keeps it in step with the language the user picked; it stays Arabic,
/// the app default, until then (background isolates, tests).
String appLanguageCode = 'ar';

/// [AppLocalizations] for [appLanguageCode]: `en` is English, anything else
/// Arabic (`lookupAppLocalizations` throws for other codes).
AppLocalizations appLanguageL10n() =>
    lookupAppLocalizations(Locale(appLanguageCode == 'en' ? 'en' : 'ar'));

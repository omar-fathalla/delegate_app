import 'package:flutter/widgets.dart';

/// The app's current language code (`ar` or `en`) for `DateFormat` and
/// friends, so no screen hard-codes `'ar'` (TAS-766).
String localeCodeOf(BuildContext context) =>
    Localizations.localeOf(context).languageCode;

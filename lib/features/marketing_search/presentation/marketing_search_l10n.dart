import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';

/// The app texts for the marketing search. Arabic when the app has no
/// localizations above the page.
AppLocalizations searchL10n(BuildContext context) =>
    AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ar'));

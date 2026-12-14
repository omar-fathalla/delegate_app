import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'locale_code.dart';

/// Clock-time label that follows the app language (TAS-854).
///
/// Arabic keeps what the screens always showed: «09:10 ص» with Western
/// digits. English gets «09:10 AM». [seconds] switches to «9:10:05 AM».
///
/// `useNativeDigits = false` is set here (like `fullDayDateFormat`) so the
/// result does not depend on `main()` calling
/// `DateFormat.useNativeDigitsByDefaultFor('ar', false)`.
DateFormat shortTimeFormat(String locale, {bool seconds = false}) =>
    DateFormat(seconds ? 'h:mm:ss a' : 'hh:mm a', locale)
      ..useNativeDigits = false;

/// [shortTimeFormat] for [time] in the current app language.
String shortTime(BuildContext context, DateTime time, {bool seconds = false}) =>
    shortTimeFormat(localeCodeOf(context), seconds: seconds).format(time);

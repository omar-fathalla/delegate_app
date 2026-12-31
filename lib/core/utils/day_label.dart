import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Day and month in the app language, with the year when any of [days] is not
/// in the current one: a permission of a whole year read "1 January - 1
/// January" (TAS-1180).
DateFormat dayLabelFormat(
  BuildContext context,
  Iterable<DateTime> days, {
  DateTime? now,
}) {
  final year = (now ?? DateTime.now()).year;
  return DateFormat(
    days.every((d) => d.year == year) ? 'd MMMM' : 'd MMMM y',
    Localizations.localeOf(context).toString(),
  );
}

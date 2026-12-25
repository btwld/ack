/// Whether [value] is the local DateTime that Dart constructs for its date.
bool isLocalCalendarDate(DateTime value) =>
    !value.isUtc && value == DateTime(value.year, value.month, value.day);

final _fullDatePattern = RegExp(r'^([0-9]{4})-([0-9]{2})-([0-9]{2})$');

/// The year, month and day of an RFC 3339 `full-date` (`YYYY-MM-DD`), or
/// `null` when [value] is not one or names a day that is not on the calendar.
///
/// The native date rule and the JSON Schema `date` format share this check.
(int, int, int)? parseFullDate(String value) {
  final match = _fullDatePattern.firstMatch(value);
  if (match == null) return null;
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  if (month < 1 || month > 12 || day < 1) return null;
  final leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);
  final days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];

  return day <= days[month - 1] ? (year, month, day) : null;
}

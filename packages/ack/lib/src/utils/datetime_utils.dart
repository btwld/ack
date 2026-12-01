/// Whether [value] is the local DateTime that Dart constructs for its date.
bool isLocalCalendarDate(DateTime value) =>
    !value.isUtc && value == DateTime(value.year, value.month, value.day);

import 'package:ack/ack.dart';

/// Checks a date that the local time zone skipped. Run with `TZ` set.
void main(List<String> args) {
  final [skipped, next] = args;
  final following = DateTime.parse(next);
  if (DateTime.parse(skipped) != following) {
    throw StateError('Expected the local time zone to skip $skipped.');
  }

  final imported = Ack.fromJsonSchema({
    'type': 'string',
    'format': 'date',
  }, assertFormats: true);
  final text = Ack.string().date();
  final codec = Ack.date();

  // The day is on the calendar, which is all the imported format asks.
  if (imported.safeParse(skipped).isFail) {
    throw StateError('The imported format rejected $skipped.');
  }

  // No local DateTime has this date: Dart returns the following day for it.
  for (final result in [
    text.safeParse(skipped),
    text.safeEncode(skipped),
    codec.safeParse(skipped),
  ]) {
    if (result.isOk) {
      throw StateError('Accepted $skipped as ${result.getOrNull()}.');
    }
    final error = result.getError();
    if (error is! SchemaConstraintsError ||
        error.constraints.single.constraintKey != 'string_format_date' ||
        error.constraints.single.message !=
            'Invalid ISO 8601 date format (YYYY-MM-DD).') {
      throw StateError('Unexpected error for $skipped: ${error.toMap()}');
    }
  }

  if (codec.parse(next) != following || codec.encode(following) != next) {
    throw StateError('The following day did not round trip: $next');
  }
}

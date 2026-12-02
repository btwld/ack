import 'package:meta/meta.dart';

import '../helpers.dart';
import 'schema_error.dart';

/// The exception thrown when `parse()` or `parseAs()` rejects a value.
///
/// It wraps the [SchemaError]s that describe the failure. Use `safeParse()`
/// to get a result instead of an exception.
///
/// [toString] adds no input values of its own, although custom messages can
/// contain input. [toMap] and [toJson] include the values, for logs.
@immutable
final class AckException implements Exception {
  /// The validation failures, at least one.
  final List<SchemaError> errors;

  /// Creates an exception for the given [errors].
  const AckException(this.errors);

  /// Converts the [errors] to a map for logs, including input values.
  Map<String, dynamic> toMap() {
    return {'validationError': errors.map((e) => e.toMap()).toList()};
  }

  /// Converts this exception to a pretty-printed JSON string.
  ///
  /// The JSON includes diagnostic input values and cause text. Values that
  /// cannot be encoded as JSON are represented as strings.
  String toJson() => prettyJson(toMap());

  /// Returns the failure lines: the single error's line, or a list with one
  /// line per error.
  ///
  /// Ack adds no input values of its own, but a path or a custom message can
  /// contain input.
  @override
  String toString() {
    if (errors.length == 1) {
      return errors.first.toString();
    }

    return 'AckException: Multiple validation errors occurred:\n${errors.map((e) => '  - ${e.toString()}').join('\n')}';
  }
}

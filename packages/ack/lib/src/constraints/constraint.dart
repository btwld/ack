import 'package:meta/meta.dart';

/// Base class for all validation constraints.
///
/// A [Constraint] is one rule that a value must satisfy, such as a minimum
/// length. Mix in [Validator] to check values and [JsonSchemaSpec] to export
/// the rule to JSON Schema.
@immutable
abstract class Constraint<T> {
  /// A stable snake_case identifier for the rule, such as
  /// `string_min_length`.
  ///
  /// Use it to recognize a failure in code, because [description] and error
  /// messages can change.
  final String constraintKey;

  /// A short human-readable statement of the rule.
  final String description;

  const Constraint({required this.constraintKey, required this.description});

  /// Serializes the basic information of this constraint to a map.
  Map<String, Object?> toMap() {
    return {'constraintKey': constraintKey, 'description': description};
  }

  @override
  String toString() =>
      '$runtimeType(constraintKey: $constraintKey, description: "$description")';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! Constraint<T>) return false;
    if (runtimeType != other.runtimeType) return false;

    return constraintKey == other.constraintKey &&
        description == other.description;
  }

  @override
  int get hashCode => Object.hash(runtimeType, constraintKey, description);
}

/// Represents an error that occurred due to a violated constraint.
///
/// It holds the [constraint] that failed, a descriptive [message],
/// and optional [context] providing more details about the failure.
@immutable
final class ConstraintError {
  /// The constraint that the value violated.
  final Constraint constraint;

  /// The error message for this violation.
  final String message;

  /// Extra details about the violation, such as the input value, or `null`.
  final Map<String, Object?>? context;

  const ConstraintError({
    required this.constraint,
    required this.message,
    this.context,
  });

  /// The [Constraint.constraintKey] of the constraint that failed.
  String get constraintKey => constraint.constraintKey;

  /// Serializes this error to a map for logs; [context] can hold input data.
  Map<String, Object?> toMap() {
    return {
      'message': message,
      'constraintKey': constraint.constraintKey,
      'constraintDescription': constraint.description,
      if (context != null) 'context': context,
    };
  }

  @override
  String toString() =>
      'ConstraintError(key: $constraintKey, message: "$message")';
}

/// Mixin for constraints that can be converted to a JSON Schema representation.
///
/// Mix it into a [Constraint] so that `toJsonSchema()` on the schema can
/// export the rule. The keywords export when the constraint applies to the
/// wire value. A constraint added after a normalizer such as `trim()`, or on
/// a codec's runtime side, checks a converted value and is left out of the
/// export, unless the codec maps it to the wire, as `Ack.duration()` does with
/// millisecond bounds. A constraint without this mixin is enforced at runtime
/// only.
mixin JsonSchemaSpec<T> on Constraint<T> {
  /// Converts this constraint to its JSON Schema representation.
  ///
  /// Returns a map containing JSON Schema keywords that represent this constraint.
  /// Example: `{'minLength': 5}` or `{'pattern': '^[a-z]+$'}`.
  Map<String, Object?> toJsonSchema();
}

/// Adds validation logic to a [Constraint].
///
/// Implement [isValid] and [buildMessage]; [validate] then returns a
/// [ConstraintError] for invalid values. Pass a [Validator] constraint to
/// `constrain` to apply it to a schema.
mixin Validator<T> on Constraint<T> {
  /// Checks if the given [value] is valid according to this constraint.
  @protected
  bool isValid(T value);

  /// Builds a descriptive error message for an invalid [value].
  @protected
  String buildMessage(T value);

  /// Builds an optional context map providing additional details for an invalid [value].
  /// Stores both the raw value and its string representation for debugging.
  @protected
  Map<String, Object?> buildContext(T value) => {
    'inputValue': value,
    'stringValue': value.toString(),
  };

  /// Validates the [value] against this constraint.
  ///
  /// Returns a [ConstraintError] if the value is invalid, otherwise returns `null`.
  ConstraintError? validate(T value) {
    if (isValid(value)) {
      return null;
    }

    return ConstraintError(
      constraint: this,
      message: buildMessage(value),
      context: buildContext(value),
    );
  }
}

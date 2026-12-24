import '../common_types.dart';
import 'constraint.dart';

/// Constraint for validating that a value is not null.
/// Typically used internally by `AckSchema` when `isNullable` is false.
final class NonNullableConstraint extends Constraint<Object?>
    with Validator<Object?> {
  const NonNullableConstraint()
    : super(
        constraintKey: 'core_non_nullable',
        description: 'Value must not be null.',
      );

  @override
  bool isValid(Object? value) => value != null;

  @override
  String buildMessage(Object? value) => 'Value is required and cannot be null.';
}

/// Constraint for validating that a value is of an expected Dart type.
///
/// Used internally by [AckSchema] during parse and encode type checking.
final class InvalidTypeConstraint extends Constraint<Object?>
    with Validator<Object?> {
  final Type expectedType;
  final Type? actualType;

  InvalidTypeConstraint({required this.expectedType, Object? inputValue})
    : actualType = inputValue?.runtimeType,
      super(
        constraintKey: 'core_invalid_type',
        description: 'Value must be of type $expectedType.',
      );

  @override
  bool isValid(Object? value) {
    if (value == null) return false;

    final t = expectedType;
    if (t == Object) return true;
    if (t == String) return value is String;
    if (t == int) return value is int;
    if (t == double) return value is double;
    if (t == bool) return value is bool;
    if (t == JsonMap || t == Map) return value is Map;
    if (t == List) return value is List;

    // Conservative fallback for other types
    return value.runtimeType == t;
  }

  @override
  String buildMessage(Object? value) =>
      'Invalid type. Expected $expectedType, but got ${value?.runtimeType ?? "null"}.';

  @override
  Map<String, Object?> buildContext(Object? value) => {
    'expectedType': expectedType,
    'actualType': actualType,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! InvalidTypeConstraint) return false;
    if (runtimeType != other.runtimeType) return false;

    return constraintKey == other.constraintKey &&
        description == other.description &&
        expectedType == other.expectedType &&
        actualType == other.actualType;
  }

  @override
  int get hashCode => Object.hash(
    runtimeType,
    constraintKey,
    description,
    expectedType,
    actualType,
  );
}

// --- Object Specific Constraints ---
// These classes are used to create typed `ConstraintError` instances inside
// `ObjectSchema`'s validation logic. They do not need a `Validator` mixin.

/// Placeholder: Constraint for when an object has properties not defined in its schema
/// and `allowAdditionalProperties` is false.
final class ObjectNoAdditionalPropertiesConstraint extends Constraint<JsonMap>
    with Validator<JsonMap> {
  final String unexpectedPropertyKey;
  ObjectNoAdditionalPropertiesConstraint({required this.unexpectedPropertyKey})
    : super(
        constraintKey: 'object_additional_properties_disallowed',
        description: 'Object must not contain properties beyond those defined in the schema.',
      );

  @override
  bool isValid(JsonMap value) {
    // This logic is handled in ObjectSchema, so this validation is conceptual.
    // We return false to ensure an error is always generated when this is used.
    return false;
  }

  @override
  String buildMessage(JsonMap value) {
    return 'Unexpected property found: "$unexpectedPropertyKey".';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ObjectNoAdditionalPropertiesConstraint) return false;
    if (runtimeType != other.runtimeType) return false;

    return constraintKey == other.constraintKey &&
        description == other.description &&
        unexpectedPropertyKey == other.unexpectedPropertyKey;
  }

  @override
  int get hashCode => Object.hash(
    runtimeType,
    constraintKey,
    description,
    unexpectedPropertyKey,
  );
}

/// Placeholder: Constraint for when an object is missing a required property.
/// Logic is in ObjectSchema.
final class ObjectRequiredPropertiesConstraint extends Constraint<JsonMap>
    with Validator<JsonMap> {
  final String missingPropertyKey;
  ObjectRequiredPropertiesConstraint({required this.missingPropertyKey})
    : super(
        constraintKey: 'object_required_property_missing',
        description: 'Object must contain all required properties.',
      );

  /// The violation for [missingPropertyKey], with no error context.
  ///
  /// Schemas report a missing key with this instead of [validate], which
  /// copies the checked object and its `toString()` into the error. At that
  /// point the object is caller input that has not been validated, so it can
  /// be nested arbitrarily deep.
  ConstraintError toError() =>
      ConstraintError(constraint: this, message: _message);

  String get _message => 'Required property "$missingPropertyKey" is missing.';

  @override
  bool isValid(JsonMap value) {
    return value.containsKey(missingPropertyKey);
  }

  @override
  String buildMessage(JsonMap value) => _message;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ObjectRequiredPropertiesConstraint) return false;
    if (runtimeType != other.runtimeType) return false;

    return constraintKey == other.constraintKey &&
        description == other.description &&
        missingPropertyKey == other.missingPropertyKey;
  }

  @override
  int get hashCode =>
      Object.hash(runtimeType, constraintKey, description, missingPropertyKey);
}

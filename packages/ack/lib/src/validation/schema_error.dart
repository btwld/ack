import 'package:meta/meta.dart';

import '../constraints/constraint.dart';
import '../context.dart';
import '../schemas/schema.dart';

/// A validation or encoding failure reported at one location in a value.
///
/// A failed [SchemaResult] carries one [SchemaError]; [AckException] carries a
/// list of them. Match on the subclass to react to a specific kind of failure.
///
/// [toString] prints one `path: message` line per failure and starts
/// root-level lines with `#: `. Ack never adds the input value or the text of
/// an exception thrown by a callback. Messages you write, such as a custom
/// `buildMessage` or `message:`, and paths built from input keys can still
/// contain input, so review them before you show errors to users. Use [toMap]
/// when you need the value and the [cause], for example in diagnostic logs
/// that you control.
@immutable
sealed class SchemaError {
  /// A human-readable description of the failure.
  final String message;

  /// The place in the input where the failure happened, including the schema,
  /// the value and the path to it.
  final SchemaContext context;

  /// The exception that triggered this failure, such as one thrown by a
  /// `transform`, codec or encoder callback, or `null` when there is none.
  final Object? cause;

  /// The stack trace of [cause], or `null` when there is none.
  final StackTrace? stackTrace;

  const SchemaError(
    this.message, {
    required this.context,
    this.cause,
    this.stackTrace,
  });

  /// The name of the failing field or element, or the debug name at the root.
  String get name => context.name;

  /// The schema that rejected the value.
  AnyAckSchema get schema => context.schema;

  /// The input value that failed.
  ///
  /// It is omitted from [toString] because it can hold sensitive data.
  Object? get value => context.value;

  /// The location of the failure, such as `#/user/email`.
  String get path => context.path;

  /// Returns the [message] followed by the failing [path], on one line.
  ///
  /// Carriage returns and line feeds are printed as `\r` and `\n`, as in
  /// [toString].
  String toErrorString() {
    return _singleLine('$message at path: $path');
  }

  /// Serializes the error for logs, including the input [value] and the
  /// [cause].
  ///
  /// Do not send the result to users, because it can expose input data.
  Map<String, Object?> toMap() {
    return {
      'message': message,
      'name': name,
      'value': value,
      'cause': cause?.toString(),
      'schemaType': schema.schemaTypeName,
      'path': path,
    };
  }

  /// Returns a single `path: message` line.
  ///
  /// Ack adds no input value of its own; a custom [message] can still contain
  /// input. The line ends with `(callback threw)` when [cause] is set; the
  /// exception text stays out of the output.
  @override
  String toString() {
    final detail = cause == null ? '' : ' (callback threw)';
    return _singleLine('$path: $message$detail');
  }

  static String _singleLine(String text) =>
      text.replaceAll('\r', r'\r').replaceAll('\n', r'\n');
}

/// Reuses a cached failure at a different validation site.
@internal
SchemaError rebaseSchemaError(
  SchemaError error,
  SchemaContext root,
  SchemaContext replacement,
) {
  final contexts = Map<SchemaContext, SchemaContext>.identity()
    ..[root] = replacement;

  SchemaContext rebaseContext(SchemaContext context) {
    final cached = contexts[context];
    if (cached != null) return cached;
    final parent = context.parent;
    if (parent == null) return replacement;
    final rebasedParent = rebaseContext(parent);
    final rebased = context.isTransparent
        ? rebasedParent.createTransparentChild(
            name: context.name,
            schema: context.schema,
            value: context.value,
          )
        : rebasedParent.createChild(
            name: context.name,
            schema: context.schema,
            value: context.value,
            pathSegment: context.pathSegment,
          );
    contexts[context] = rebased;
    return rebased;
  }

  SchemaError rebase(SchemaError error) {
    final context = rebaseContext(error.context);
    return switch (error) {
      TypeMismatchError() => TypeMismatchError(
        expectedType: error._expectedJsonType,
        actualType: error._actualJsonType,
        context: context,
      ),
      SchemaConstraintsError() => SchemaConstraintsError(
        constraints: error.constraints,
        context: context,
      ),
      SchemaNestedError() => SchemaNestedError(
        errors: [for (final child in error.errors) rebase(child)],
        context: context,
      ),
      SchemaTransformError() => SchemaTransformError(
        message: error.message,
        cause: error.cause,
        stackTrace: error.stackTrace,
        context: context,
      ),
      SchemaEncodeError() => SchemaEncodeError._(
        kind: error.kind,
        message: error.message,
        cause: error.cause,
        stackTrace: error.stackTrace,
        propertyKey: error.propertyKey,
        context: context,
      ),
      JsonSchemaValidationError() => error.withContext(context),
      SchemaValidationError() => SchemaValidationError(
        message: error.message,
        cause: error.cause,
        stackTrace: error.stackTrace,
        context: context,
      ),
    };
  }

  return rebase(error);
}

/// The value has the wrong JSON type, such as a number where a string is
/// expected.
@immutable
final class TypeMismatchError extends SchemaError {
  final SchemaType _expectedJsonType;

  final SchemaType _actualJsonType;
  TypeMismatchError({
    required SchemaType expectedType,
    required SchemaType actualType,
    required SchemaContext context,
  }) : _expectedJsonType = expectedType,
       _actualJsonType = actualType,
       super(
         'Expected ${expectedType.typeName}, got ${actualType.typeName}',
         context: context,
       );

  /// The name of the type the schema expects.
  String get expectedType => _expectedJsonType.typeName;

  /// The name of the type the input had.
  String get actualType => _actualJsonType.typeName;

  @override
  String toErrorString() {
    return SchemaError._singleLine(
      'Expected ${_expectedJsonType.typeName}, got ${_actualJsonType.typeName} at path: ${context.path}',
    );
  }

  @override
  Map<String, Object?> toMap() {
    return {
      ...super.toMap(),
      'expectedType': expectedType,
      'actualType': actualType,
    };
  }
}

/// The value has the right type but breaks one or more constraints, such as
/// `minLength`, `min`, an enum's allowed values, or a discriminated union's
/// known labels.
final class SchemaConstraintsError extends SchemaError {
  /// The violated constraints, one entry per failed rule.
  final List<ConstraintError> constraints;

  SchemaConstraintsError({required this.constraints, required super.context})
    : super(
        'Constraints not met: ${constraints.map((c) => c.message).join(', ')}',
      );

  /// Returns the first violation whose constraint is a [S], or `null` when
  /// none matches.
  ConstraintError? getConstraint<S extends Constraint>() {
    for (final constraintError in constraints) {
      if (constraintError.constraint is S) {
        return constraintError;
      }
    }

    return null;
  }

  @override
  Map<String, Object?> toMap() {
    return {
      ...super.toMap(),
      'constraintViolations': constraints.map((e) => e.toMap()).toList(),
    };
  }
}

/// A container schema, such as an object or list, groups the failures of its
/// properties or items.
///
/// [toString] prints the leaf failures only, one line each.
@immutable
final class SchemaNestedError extends SchemaError {
  /// The failures found inside the container.
  final List<SchemaError> errors;

  const SchemaNestedError({required this.errors, required super.context})
    : super('One or more nested schemas failed validation.');

  Iterable<String> _leafLines() sync* {
    for (final error in errors) {
      if (error is SchemaNestedError && error.errors.isNotEmpty) {
        yield* error._leafLines();
      } else {
        yield error.toString();
      }
    }
  }

  @override
  String toString() =>
      errors.isEmpty ? super.toString() : _leafLines().join('\n');

  @override
  Map<String, Object?> toMap() {
    return {
      ...super.toMap(),
      'nestedErrors': errors.map((e) => e.toMap()).toList(),
    };
  }
}

/// A value fails a rule that is not a type or constraint check.
///
/// Examples are a failed `refine` and a schema imported with
/// `Ack.fromJsonSchema` rejecting a keyword.
@immutable
base class SchemaValidationError extends SchemaError {
  SchemaValidationError({
    required String message,
    required super.context,
    super.cause,
    super.stackTrace,
  }) : super(message);
}

/// A `transform`, codec decoder or `parseAs` mapper threw an [Exception]
/// while converting an already validated value.
///
/// The exception is available as [cause]. A Dart [Error] thrown by the
/// callback is a programming failure and propagates instead. An exception from
/// a codec's encoder becomes a [SchemaEncodeError].
final class SchemaTransformError extends SchemaError {
  const SchemaTransformError({
    required String message,
    required super.context,
    super.cause,
    super.stackTrace,
  }) : super(message);
}

/// Categorizes encode-side failures so callers can react programmatically.
enum SchemaEncodeFailureKind {
  /// `null` was encoded with a schema that does not accept `null`.
  nonNullable,

  /// The runtime value does not have the type the schema encodes.
  typeMismatch,

  /// The schema has a `transform` without an inverse, so it cannot encode.
  oneWayTransform,

  /// A codec or encoder callback threw.
  encoderThrew,

  /// An encoded object lacks a required property.
  missingRequiredProperty,

  /// An encoded object has a property the schema does not allow.
  unexpectedProperty,
}

/// Errors raised during the encode path (Runtime → Boundary).
@immutable
final class SchemaEncodeError extends SchemaError {
  /// The category of the encode failure.
  final SchemaEncodeFailureKind kind;

  /// The property involved, set for [SchemaEncodeFailureKind.missingRequiredProperty]
  /// and [SchemaEncodeFailureKind.unexpectedProperty]; otherwise `null`.
  final String? propertyKey;

  const SchemaEncodeError._({
    required this.kind,
    required String message,
    required super.context,
    super.cause,
    super.stackTrace,
    this.propertyKey,
  }) : super(message);

  factory SchemaEncodeError.nonNullable({required SchemaContext context}) {
    return SchemaEncodeError._(
      kind: SchemaEncodeFailureKind.nonNullable,
      message: 'Cannot encode null value for non-nullable schema.',
      context: context,
    );
  }

  factory SchemaEncodeError.typeMismatch({
    required String message,
    required SchemaContext context,
  }) {
    return SchemaEncodeError._(
      kind: SchemaEncodeFailureKind.typeMismatch,
      message: message,
      context: context,
    );
  }

  factory SchemaEncodeError.oneWayTransform({
    required SchemaContext context,
    String message =
        'This schema is a one-way transform and does not support encode.',
  }) {
    return SchemaEncodeError._(
      kind: SchemaEncodeFailureKind.oneWayTransform,
      message: message,
      context: context,
    );
  }

  factory SchemaEncodeError.encoderThrew({
    required String message,
    required SchemaContext context,
    Object? cause,
    StackTrace? stackTrace,
  }) {
    return SchemaEncodeError._(
      kind: SchemaEncodeFailureKind.encoderThrew,
      message: message,
      context: context,
      cause: cause,
      stackTrace: stackTrace,
    );
  }

  factory SchemaEncodeError.missingRequiredProperty({
    required String propertyKey,
    required SchemaContext context,
  }) {
    return SchemaEncodeError._(
      kind: SchemaEncodeFailureKind.missingRequiredProperty,
      message: 'Required property "$propertyKey" missing from encoded value.',
      context: context,
      propertyKey: propertyKey,
    );
  }

  factory SchemaEncodeError.unexpectedProperty({
    required String propertyKey,
    required SchemaContext context,
  }) {
    return SchemaEncodeError._(
      kind: SchemaEncodeFailureKind.unexpectedProperty,
      message: 'Unexpected property "$propertyKey" in encoded value.',
      context: context,
      propertyKey: propertyKey,
    );
  }

  @override
  Map<String, Object?> toMap() {
    return {
      ...super.toMap(),
      'encodeKind': kind.name,
      if (propertyKey != null) 'propertyKey': propertyKey,
    };
  }
}

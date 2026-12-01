import 'package:meta/meta.dart';

import '../constraints/constraint.dart';
import '../context.dart';
import '../schemas/schema.dart';

@immutable
sealed class SchemaError {
  final String message;
  final SchemaContext context;
  final Object? cause;
  final StackTrace? stackTrace;

  const SchemaError(
    this.message, {
    required this.context,
    this.cause,
    this.stackTrace,
  });

  String get name => context.name;
  AnyAckSchema get schema => context.schema;
  Object? get value => context.value;
  String get path => context.path;

  /// Returns a human-readable error string with path information.
  String toErrorString() {
    return '$message at path: $path';
  }

  /// Serializes the error for diagnostics, including the input and cause.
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

  String get expectedType => _expectedJsonType.typeName;
  String get actualType => _actualJsonType.typeName;

  @override
  String toErrorString() {
    return 'Expected ${_expectedJsonType.typeName}, got ${_actualJsonType.typeName} at path: ${context.path}';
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

final class SchemaConstraintsError extends SchemaError {
  final List<ConstraintError> constraints;

  SchemaConstraintsError({required this.constraints, required super.context})
    : super(
        'Constraints not met: ${constraints.map((c) => c.message).join(', ')}',
      );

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

@immutable
final class SchemaNestedError extends SchemaError {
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

@immutable
base class SchemaValidationError extends SchemaError {
  SchemaValidationError({
    required String message,
    required super.context,
    super.cause,
    super.stackTrace,
  }) : super(message);
}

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
  nonNullable,
  typeMismatch,
  oneWayTransform,
  encoderThrew,
  missingRequiredProperty,
  unexpectedProperty,
}

/// Errors raised during the encode path (Runtime → Boundary).
@immutable
final class SchemaEncodeError extends SchemaError {
  final SchemaEncodeFailureKind kind;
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

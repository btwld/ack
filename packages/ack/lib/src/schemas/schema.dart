import 'dart:collection';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../common_types.dart';
import '../constraints/comparison_constraint.dart';
import '../constraints/constraint.dart';
import '../constraints/list_unique_items_constraint.dart';
import '../constraints/number_finite_constraint.dart';
import '../constraints/number_safe_integer_constraint.dart';
import '../constraints/pattern_constraint.dart';
import '../constraints/string_ip_constraint.dart';
import '../constraints/validators.dart';
import '../context.dart';
import '../helpers.dart';
import '../schema_model/ack_schema_model_builder.dart';
import '../utils/datetime_utils.dart';
import '../validation/schema_error.dart';
import '../validation/schema_result.dart';

part '../json_schema/json_schema_compiler.dart';
part '../json_schema/json_schema_resource_traversal.dart';
part '../json_schema/json_schema_formats.dart';
part '../json_schema/json_schema_import_error.dart';
part '../json_schema/punycode.dart';
part '../json_schema/standard_meta_schemas.dart';
part '../json_schema/unicode_bidi.dart';
part '../json_schema/unicode_contextj.dart';
part '../json_schema/unicode_idna.dart';
part '../json_schema/unicode_idna_scripts.dart';
part 'any_of_schema.dart';
part 'any_schema.dart';
part 'boundary_schema.dart';
part 'boolean_schema.dart';
part 'codec_schema.dart';
part 'default_schema.dart';
part 'discriminated_object_schema.dart';
part 'enum_schema.dart';
part 'fluent_schema.dart';
part 'instance_schema.dart';
part 'imported_json_schema.dart';
part 'lazy_schema.dart';
part 'list_schema.dart';
part 'map_schema.dart';
part 'num_schema.dart';
part 'object_schema.dart';
part 'schema_type.dart';
part 'string_schema.dart';
part 'wrapper_schema.dart';

typedef _RuntimeCheck<T> = SchemaError? Function(T value);

typedef Refinement<T> = ({bool Function(T value) validate, String message});

/// Type-erased ACK schema used when traversing heterogeneous schema graphs.
///
/// Use this when both boundary and runtime types are intentionally unknown,
/// such as converter traversal, object properties, or wrapper unwrapping.
/// Keep partially known schemas typed with their specific generic half instead
/// of widening them to [AnyAckSchema].
typedef AnyAckSchema = AckSchema<Object, Object>;

/// Indicates whether a schema operation is parsing inbound data or encoding
/// runtime values back to the boundary representation.
enum SchemaOperation { parse, encode }

/// The bidirectional schema contract.
///
/// Every schema declares two type parameters:
///
/// * [Boundary] is the encoded / wire / JSON-facing value type.
/// * [Runtime] is the parsed Dart application value type.
///
/// All schemas implement three internal operations:
///
/// * [parseWithContext]:  Boundary → Runtime decoding (plus boundary validation).
/// * [validateRuntimeWithContext]: runtime type/invariant validation.
/// * [encodeWithContext]: Runtime → Boundary encoding.
///
/// The public [parse]/[safeParse] and [encode]/[safeEncode] APIs are thin
/// wrappers that build a root [SchemaContext] and delegate to these three
/// methods. Subclasses specialize parsing, validation, and the internal
/// encoding step. They should not override the public wrappers.
@immutable
sealed class AckSchema<Boundary extends Object, Runtime extends Object> {
  final bool isNullable;
  final bool isOptional;
  final String? description;
  final List<Constraint<Runtime>> _constraints;
  final List<Refinement<Runtime>> _refinements;

  bool get _hasRules => _constraints.isNotEmpty || _refinements.isNotEmpty;

  /// An unmodifiable view of the constraints for this schema.
  List<Constraint<Runtime>> get constraints => List.unmodifiable(_constraints);

  List<Constraint<Runtime>> _constraintsForCopy(
    List<Constraint<Runtime>>? replacements,
  ) {
    if (replacements == null) return constraints;
    final snapshot = List<Constraint<Runtime>>.unmodifiable(replacements);
    snapshot.forEach(_requireValidator);
    return snapshot;
  }

  /// An unmodifiable view of the refinements for this schema.
  List<Refinement<Runtime>> get refinements => List.unmodifiable(_refinements);

  Iterable<Object?> get _constraintsForEquality => _constraints;

  Iterable<Object?> get _refinementsForEquality => _refinements;

  /// Creates the shared configuration for a concrete schema.
  ///
  /// Direct concrete-schema constructors retain [constraints] and [refinements]
  /// without copying so they can remain `const`. Prefer the `Ack` factories and
  /// fluent methods, which own the collections they create; callers using a
  /// concrete constructor must not mutate supplied collections afterward.
  const AckSchema({
    this.isNullable = false,
    this.isOptional = false,
    this.description,
    this._constraints = const [],
    this._refinements = const [],
  });

  /// Isolates a generated field's presence policy from its custom schema.
  ///
  /// The field declaration supplies optionality, nullability and defaults.
  /// Non-null values retain the custom schema's validation and encoder.
  /// This entry point is supported for generated model code.
  static AckSchema<B, R> forGeneratedField<B extends Object, R extends Object>(
    AckSchema<B, R> schema,
  ) => CodecSchema._(
    inputSchema: schema,
    outputSchema: schema,
    decoder: (value) => value as R,
    encoder: (R value) => value,
    decoderIdentity: forGeneratedField<B, R>,
    isGeneratedField: true,
    description: schema.description,
  );

  // ---------------------------------------------------------------------------
  // Subclass-facing internal lifecycle
  // ---------------------------------------------------------------------------

  /// Decodes a boundary value into a runtime value.
  ///
  /// The default delegates to [validateRuntimeWithContext], which is correct
  /// for schemas whose parse is just runtime validation. Composite and codec
  /// schemas override this to implement boundary-shape-specific logic.
  @protected
  SchemaResult<Runtime> parseWithContext(
    Object? value,
    SchemaContext context,
  ) => validateRuntimeWithContext(value, context);

  /// The default that can supply this schema's input on parse.
  @internal
  DefaultSchema<Boundary, Object>? get parseDefault => null;

  /// Validates that [value] is a valid runtime value for this schema.
  ///
  /// This is the single source of truth for runtime invariants. Subclasses
  /// MUST implement it; codecs call it on their output to validate decoded /
  /// pre-encode runtime values, and [encodeWithContext] uses it as a
  /// precondition.
  @protected
  SchemaResult<Runtime> validateRuntimeWithContext(
    Object? value,
    SchemaContext context,
  );

  /// Encodes a runtime value into a boundary value.
  ///
  /// The base class strips `null` before calling this. Subclasses validate
  /// and coerce the non-null [value] to their runtime type as needed.
  @protected
  SchemaResult<Boundary> encodeWithContext(
    Object value,
    SchemaContext context,
  ) => _encode(value, context);

  // Wrappers inspect the validated runtime, before conversion to the boundary.
  // The target owns validation. A type check alone cannot establish that
  // nested defaults or numeric coercions have been applied.
  SchemaResult<Boundary> _encode(
    Object value,
    SchemaContext context, {
    _RuntimeCheck<Runtime>? checkRuntime,
  }) => _asBoundary(_validateForEncode(value, context, checkRuntime));

  SchemaResult<Runtime> _validateForEncode(
    Object value,
    SchemaContext context,
    _RuntimeCheck<Runtime>? checkRuntime,
  ) {
    final result = validateRuntimeWithContext(value, context);
    if (checkRuntime == null || result.isFail) return result;
    final runtime = result.getOrNull();
    if (runtime == null) return result;
    final error = checkRuntime(runtime);
    return error == null ? result : SchemaResult.fail(error);
  }

  // ---------------------------------------------------------------------------
  // Shared helpers used by subclasses
  // ---------------------------------------------------------------------------

  /// Applies constraints and refinements to a runtime value.
  @protected
  SchemaResult<Runtime> applyConstraintsAndRefinements(
    Runtime value,
    SchemaContext context, {
    Iterable<Constraint<Runtime>>? constraints,
    Iterable<Refinement<Runtime>>? refinements,
  }) {
    if (constraints == null && refinements == null && !_hasRules) {
      return SchemaResult.ok(value);
    }
    List<ConstraintError>? constraintViolations;
    for (final constraint in constraints ?? _constraints) {
      if (constraint is! Validator<Runtime>) continue;
      try {
        final violation = constraint.validate(value);
        if (violation != null) (constraintViolations ??= []).add(violation);
      } catch (error, stackTrace) {
        return _failFromThrown(
          'Constraint "${constraint.constraintKey}" failed.',
          context,
          error,
          stackTrace,
        );
      }
    }
    if (constraintViolations != null) {
      return SchemaResult.fail(
        SchemaConstraintsError(
          constraints: constraintViolations,
          context: context,
        ),
      );
    }
    return _runRefinements(value, context, refinements: refinements);
  }

  SchemaResult<Runtime> _runRefinements(
    Runtime value,
    SchemaContext context, {
    Iterable<Refinement<Runtime>>? refinements,
  }) {
    for (final refinement in refinements ?? _refinements) {
      final bool isValid;
      try {
        isValid = refinement.validate(value);
      } catch (error, stackTrace) {
        return _failFromThrown(
          'Refinement failed.',
          context,
          error,
          stackTrace,
        );
      }
      if (!isValid) {
        return SchemaResult.fail(
          SchemaValidationError(message: refinement.message, context: context),
        );
      }
    }

    return SchemaResult.ok(value);
  }

  SchemaResult<Runtime> _failFromThrown(
    String message,
    SchemaContext context,
    Object error,
    StackTrace stackTrace,
  ) {
    // Callback failures that are not [Error] values become validation failures.
    // An [Error] (for example, `StateError`, `TypeError`, or a VM error) signals
    // a programmer or runtime defect rather than invalid input. Preserve its
    // identity and original stack trace instead of disguising it as a failed
    // validation result.
    _rethrowIfError(error, stackTrace);
    return SchemaResult.fail(
      SchemaValidationError(
        message: message,
        context: context,
        cause: error,
        stackTrace: stackTrace,
      ),
    );
  }

  /// Validates [value] and returns the validated runtime as the boundary.
  ///
  /// Only safe to call when [Boundary] and [Runtime] are the same type.
  @protected
  SchemaResult<Boundary> encodeAsBoundary(
    Object value,
    SchemaContext context,
  ) => _asBoundary(validateRuntimeWithContext(value, context));

  SchemaResult<Boundary> _asBoundary(SchemaResult<Runtime> validated) {
    if (validated.isFail) return SchemaResult.fail(validated.getError());
    return SchemaResult.ok(validated.getOrNull() as Boundary?);
  }

  /// Returns a runtime-side non-nullable failure.
  @protected
  SchemaResult<Runtime> failNonNullable(SchemaContext context) {
    final constraintError = NonNullableConstraint().validate(null);
    return SchemaResult.fail(
      SchemaConstraintsError(
        constraints: constraintError != null ? [constraintError] : [],
        context: context,
      ),
    );
  }

  /// Returns an encode-side non-nullable failure.
  @protected
  SchemaResult<Boundary> failNonNullableEncode(SchemaContext context) {
    return SchemaResult.fail(SchemaEncodeError.nonNullable(context: context));
  }

  /// Handles `null` input for the parse and runtime-validation paths.
  ///
  /// Returns `null` when [inputValue] is non-null; otherwise returns
  /// `SchemaResult.ok(null)` when [acceptsNull] is `true`, or a non-nullable
  /// failure.
  @protected
  SchemaResult<Runtime>? handleNullInput(
    Object? inputValue,
    SchemaContext context,
  ) {
    if (inputValue != null) return null;

    if (acceptsNull) {
      return SchemaResult.ok(null);
    }

    return failNonNullable(context);
  }

  /// Whether `parse(null)` and `encode(null)` should accept `null` without
  /// raising a non-nullable failure.
  ///
  /// Defaults to [isNullable]; subclasses with branch-level null policies (such
  /// as [AnyOfSchema]) override this hook.
  @protected
  bool get acceptsNull => isNullable;

  /// The schema type category for this schema.
  @protected
  SchemaType get schemaType;

  /// Human-readable type name for error messages and debugging.
  String get schemaTypeName => schemaType.typeName;

  /// Returns a copy of this schema with runtime-side configuration replaced.
  AckSchema<Boundary, Runtime> withRuntimeConfig({
    bool? isNullable,
    bool? isOptional,
    String? description,
    List<Constraint<Runtime>>? constraints,
    List<Refinement<Runtime>>? refinements,
  });

  /// Returns a copy that accepts `null` as a valid value.
  ///
  /// The key must still be present in an object. Use [optional] to allow the
  /// key to be absent.
  AckSchema<Boundary, Runtime> nullable({bool value = true});

  /// Returns a copy whose field may be absent from an object.
  ///
  /// Unlike [nullable], which accepts an explicit `null`, `optional` allows the
  /// key to be missing.
  AckSchema<Boundary, Runtime> optional({bool value = true});

  /// Returns a copy with [description], which is exported to JSON Schema.
  AckSchema<Boundary, Runtime> describe(String description);

  /// Wraps this schema in a [DefaultSchema] that supplies [defaultValue] when
  /// the parse input is `null`.
  ///
  /// As an object property, the default fills a missing key; a present null
  /// requires a nullable property. Object encoding uses the validated default
  /// for both missing and null default-wrapped fields.
  DefaultSchema<Boundary, Runtime> withDefault(Runtime defaultValue) {
    return DefaultSchema<Boundary, Runtime>(
      inner: this,
      defaultValue: defaultValue,
    );
  }

  /// Adds a validation constraint to the schema.
  @internal
  AckSchema<Boundary, Runtime> withConstraint(Constraint<Runtime> constraint);

  /// Adds validation constraints to the schema.
  @internal
  AckSchema<Boundary, Runtime> withConstraints(
    List<Constraint<Runtime>> newConstraints,
  );

  /// Adds a custom validation check that runs after all other validations have
  /// passed for this schema.
  AckSchema<Boundary, Runtime> refine(
    bool Function(Runtime value) validate, {
    String message = 'The value did not pass the custom validation.',
  });

  /// Adds a raw [constraint] to the schema.
  AckSchema<Boundary, Runtime> constrain(
    Constraint<Runtime> constraint, {
    String? message,
  }) {
    _requireValidator(constraint);
    final effectiveConstraint = message == null
        ? constraint
        : _ConstraintMessageOverride<Runtime>(constraint, message);
    return withConstraint(effectiveConstraint);
  }

  void _requireValidator(Constraint<Runtime> constraint) {
    if (constraint is! Validator<Runtime>) {
      throw ArgumentError(
        'Constraint ${constraint.runtimeType} must implement Validator<Runtime>.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Public API (thin wrappers around the internal lifecycle)
  // ---------------------------------------------------------------------------

  /// Parses and validates a value, throwing an [AckException] if it fails.
  Runtime? parse(Object? value, {String? debugName}) {
    final result = safeParse(value, debugName: debugName);
    return result.getOrThrow();
  }

  /// Validates [value] and returns it mapped to [TOut], throwing an
  /// [AckException] if validation fails.
  ///
  /// Use [safeParseAs] to get a [SchemaResult] instead of an exception.
  TOut parseAs<TOut extends Object>(
    Object? value,
    TOut Function(Runtime? validated) map, {
    String? debugName,
  }) {
    final result = safeParseAs(value, map, debugName: debugName);
    return result.getOrThrow()!;
  }

  /// Parses and validates a value, returning a [SchemaResult].
  SchemaResult<Runtime> safeParse(Object? value, {String? debugName}) {
    final context = _createRootContext(
      value,
      debugName: debugName,
      operation: SchemaOperation.parse,
    );
    try {
      return parseWithContext(value, context);
    } catch (error, stackTrace) {
      return _failFromThrown('Validation failed.', context, error, stackTrace);
    }
  }

  /// Validates [value] and returns the mapped [TOut] in a [SchemaResult],
  /// without throwing for invalid input.
  ///
  /// A [map] callback that throws an [Exception] becomes a
  /// [SchemaTransformError]; an [Error] propagates. Use [parseAs] to throw an
  /// [AckException] for invalid input instead.
  SchemaResult<TOut> safeParseAs<TOut extends Object>(
    Object? value,
    TOut? Function(Runtime? validated) map, {
    String? debugName,
  }) {
    final result = safeParse(value, debugName: debugName);
    if (result case Fail(error: final error)) {
      return SchemaResult.fail(error);
    }

    final validated = result.getOrNull();
    try {
      return SchemaResult.ok(map(validated));
    } catch (e, st) {
      _rethrowIfError(e, st);
      return SchemaResult.fail(
        SchemaTransformError(
          message: 'Transformation failed.',
          context: _createRootContext(
            value,
            debugName: debugName,
            operation: SchemaOperation.parse,
          ),
          cause: e,
          stackTrace: st,
        ),
      );
    }
  }

  /// Encodes a runtime value to a boundary value, returning a [SchemaResult].
  ///
  /// Null handling lives here so subclass [encodeWithContext] receives
  /// non-null values. The null gate consults [acceptsNull] so subclasses
  /// with branch-level null policies (e.g. [AnyOfSchema]) can participate
  /// without overriding this public wrapper.
  SchemaResult<Boundary> safeEncode(Runtime? value, {String? debugName}) {
    final context = _createRootContext(
      value,
      debugName: debugName,
      operation: SchemaOperation.encode,
    );
    if (value == null) {
      if (acceptsNull) return SchemaResult.ok(null);
      return failNonNullableEncode(context);
    }
    try {
      return encodeWithContext(value, context);
    } catch (e, st) {
      _rethrowIfError(e, st);
      return SchemaResult.fail(
        SchemaEncodeError.encoderThrew(
          message: 'Encoder failed.',
          context: context,
          cause: e,
          stackTrace: st,
        ),
      );
    }
  }

  void _rethrowIfError(Object error, StackTrace stackTrace) {
    if (error is Error) {
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  /// Encodes a runtime value to a boundary value, throwing on failure.
  Boundary? encode(Runtime? value, {String? debugName}) {
    final result = safeEncode(value, debugName: debugName);
    return result.getOrThrow();
  }

  SchemaContext _createRootContext(
    Object? value, {
    String? debugName,
    required SchemaOperation operation,
  }) {
    return SchemaContext(
      name: debugName ?? schemaTypeName,
      schema: this,
      value: value,
      operation: operation,
    );
  }

  /// Converts this schema to a JSON Schema representation.
  ///
  /// Delegates to the sealed [AckSchemaModel] boundary so all renderers share
  /// the same output. Subclasses should not override this directly; instead
  /// they are dispatched in `ack_schema_model_builder.dart`.
  Map<String, Object?> toJsonSchema() => toSchemaModel().toJsonSchema();

  /// Compares base schema fields for equality.
  @protected
  bool baseFieldsEqual(AckSchema<dynamic, dynamic> other) {
    const iterableEq = IterableEquality<Object?>();
    return runtimeType == other.runtimeType &&
        isNullable == other.isNullable &&
        isOptional == other.isOptional &&
        description == other.description &&
        iterableEq.equals(
          _constraintsForEquality,
          other._constraintsForEquality,
        ) &&
        iterableEq.equals(
          _refinementsForEquality,
          other._refinementsForEquality,
        );
  }

  /// The hash code for the base schema fields.
  @protected
  int get baseFieldsHashCode {
    const iterableEq = IterableEquality<Object?>();
    return Object.hash(
      isNullable,
      isOptional,
      description,
      iterableEq.hash(_constraintsForEquality),
      iterableEq.hash(_refinementsForEquality),
    );
  }
}

/// Builds a type-mismatch error without throwing when [actualValue] is an
/// unsupported Dart runtime object outside ACK's JSON-ish schema categories.
SchemaError _buildTypeMismatch({
  required SchemaType expectedType,
  required Object? actualValue,
  required SchemaContext context,
}) {
  final actualType = SchemaType.tryOf(actualValue);
  if (actualType == null) {
    return SchemaValidationError(
      message:
          'Expected ${expectedType.typeName}, got ${actualValue.runtimeType}.',
      context: context,
    );
  }

  return TypeMismatchError(
    expectedType: expectedType,
    actualType: actualType,
    context: context,
  );
}

final class _ConstraintMessageOverride<T extends Object> extends Constraint<T>
    with Validator<T>, JsonSchemaSpec<T> {
  _ConstraintMessageOverride(this.inner, this.customMessage)
    : super(constraintKey: inner.constraintKey, description: inner.description);

  final Constraint<T> inner;
  final String customMessage;

  Validator<T> get _validator => inner as Validator<T>;

  @override
  bool isValid(T value) => _validator.isValid(value);

  @override
  String buildMessage(T value) => customMessage;

  @override
  Map<String, Object?> buildContext(T value) {
    return _validator.buildContext(value);
  }

  @override
  Map<String, Object?> toJsonSchema() {
    if (inner is JsonSchemaSpec<T>) {
      return (inner as JsonSchemaSpec<T>).toJsonSchema();
    }
    return const {};
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is _ConstraintMessageOverride<T> &&
        inner == other.inner &&
        customMessage == other.customMessage;
  }

  @override
  int get hashCode => Object.hash(runtimeType, inner, customMessage);
}

// Wrapper contexts stay at the same input path. A lazy invocation restarts
// the collection count because its own maxDepth bounds recursive invocations.
int _collectionDepth(SchemaContext context) {
  var depth = 0;
  for (
    var current = context;
    current.parent != null;
    current = current.parent!
  ) {
    if (current.lazyRecursionToken != null) break;
    if (!current.isTransparent) depth++;
  }
  return depth;
}

SchemaResult<T>? _checkCollectionDepth<T extends Object>(
  SchemaContext context,
) => _collectionDepth(context) < maxInputCollectionDepth
    ? null
    : SchemaResult.fail(_collectionDepthError(context));

SchemaError _collectionDepthError(
  SchemaContext context, [
  CollectionDepthException? failure,
]) {
  if (failure != null) {
    if (failure.path.isEmpty && !identical(context.value, failure.value)) {
      context = context.createTransparentChild(
        name: context.name,
        schema: context.schema,
        value: failure.value,
      );
    }
    for (final (segment, value) in failure.path) {
      context = context.createChild(
        name: '$segment',
        schema: context.schema,
        value: value,
      );
    }
  }
  return SchemaConstraintsError(
    constraints: [
      ConstraintError(
        constraint: const _MaxCollectionDepthConstraint(),
        message:
            'Input exceeds the maximum collection depth of '
            '$maxInputCollectionDepth.',
        context: {'maxDepth': maxInputCollectionDepth},
      ),
    ],
    context: context,
  );
}

final class _MaxCollectionDepthConstraint extends Constraint<Object> {
  const _MaxCollectionDepthConstraint()
    : super(
        constraintKey: 'max_collection_depth',
        description: 'Maximum collection nesting depth.',
      );
}

SchemaResult<Object> _checkJsonCollections(
  Object value,
  SchemaContext context, {
  required bool copy,
  required String invalidMessage,
}) {
  // Scalar JSON values cannot contain a cycle or increase collection depth.
  if (value is String || value is bool || (value is num && value.isFinite)) {
    return SchemaResult.ok(value);
  }
  try {
    final result = walkJsonCollections(
      value,
      copy: copy,
      depth: _collectionDepth(context),
    );
    if (!identical(result, nonJsonCollectionValue)) {
      return SchemaResult.ok(result);
    }
    return SchemaResult.fail(
      SchemaValidationError(message: invalidMessage, context: context),
    );
  } on CollectionDepthException catch (error) {
    return SchemaResult.fail(_collectionDepthError(context, error));
  }
}

/// Safely converts a value into a [JsonMap]. Returns `null` if the value is
/// not map-shaped or contains non-string keys. This eager check replaces
/// `cast<String, Object?>()`, whose lazy semantics can throw at access time
/// when a non-string key is hit.
JsonMap? jsonMapOrNull(Object? value) {
  if (value == null) return null;
  if (value is JsonMap) return value;
  if (value is! Map) return null;
  final result = <String, Object?>{};
  for (final entry in value.entries) {
    if (entry.key is! String) return null;
    result[entry.key as String] = entry.value;
  }
  return result;
}

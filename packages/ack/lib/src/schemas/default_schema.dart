part of 'schema.dart';

/// Schema wrapper that supplies [defaultValue] when the parse input is
/// `null`.
///
/// As an object property, the default fills a missing key. A present `null`
/// receives the default only when this schema accepts `null` (for example
/// `.nullable().withDefault(value)`); otherwise the object rejects it. Object
/// encoding injects encoded defaults for missing or null default-wrapped fields.
@immutable
final class DefaultSchema<Boundary extends Object, Runtime extends Object>
    extends AckSchema<Boundary, Runtime>
    with
        FluentSchema<Boundary, Runtime, DefaultSchema<Boundary, Runtime>>,
        WrapperSchema<Boundary, Runtime, DefaultSchema<Boundary, Runtime>> {
  @override
  final AckSchema<Boundary, Runtime> inner;
  final Runtime defaultValue;

  DefaultSchema({
    required this.inner,
    required this.defaultValue,
    super.isNullable,
    super.isOptional,
    super.description,
  });

  @override
  DefaultSchema<Boundary, Runtime> get parseDefault => this;

  /// Resolves and validates this schema's runtime default value.
  ///
  /// Defaults are runtime values rather than boundary values, so callers that
  /// need a default should use this method instead of parsing `null`.
  @internal
  SchemaResult<Runtime> resolveDefaultWithContext(SchemaContext context) {
    // Defaults are runtime values, not boundary values, so validate via the
    // runtime path. Reject collection defaults when neither the snapshot nor
    // the inner schema can detach the value while preserving its runtime type.
    final cloned = deepUnmodifiableCopy(defaultValue);
    final clonedSafely = cloned is Runtime && !identical(cloned, defaultValue);
    final effective = cloned is Runtime ? cloned : defaultValue;
    final result = inner.validateRuntimeWithContext(effective, context);
    if (result.isOk &&
        !clonedSafely &&
        (defaultValue is List || defaultValue is Map || defaultValue is Set) &&
        identical(result.getOrNull(), defaultValue)) {
      return SchemaResult.fail(
        SchemaValidationError(
          message:
              'Default collection value for $runtimeType could not be '
              'cloned safely as $Runtime.',
          context: context,
        ),
      );
    }

    return result;
  }

  @override
  @protected
  SchemaResult<Runtime> parseWithContext(Object? value, SchemaContext context) {
    if (value == null) {
      return resolveDefaultWithContext(context);
    }

    return inner.parseWithContext(value, context);
  }

  @override
  @protected
  SchemaResult<Runtime> validateRuntimeWithContext(
    Object? value,
    SchemaContext context,
  ) {
    return inner.validateRuntimeWithContext(value, context);
  }

  @override
  @protected
  SchemaResult<Boundary> encodeWithContext(
    Runtime value,
    SchemaContext context,
  ) {
    return inner.encodeWithContext(value, context);
  }

  @override
  DefaultSchema<Boundary, Runtime> copyWithInner(AnyAckSchema newInner) {
    return DefaultSchema(
      inner: newInner as AckSchema<Boundary, Runtime>,
      defaultValue: defaultValue,
      isNullable: super.isNullable,
      isOptional: super.isOptional,
      description: description,
    );
  }

  @override
  DefaultSchema<Boundary, Runtime> copyWith({
    bool? isNullable,
    bool? isOptional,
    String? description,
    List<Constraint<Runtime>>? constraints,
    List<Refinement<Runtime>>? refinements,
  }) {
    final updatedInner = constraints == null && refinements == null
        ? inner
        : inner.withRuntimeConfig(
            constraints: constraints,
            refinements: refinements,
          );

    return DefaultSchema(
      inner: updatedInner,
      defaultValue: defaultValue,
      isNullable: isNullable ?? super.isNullable,
      isOptional: isOptional ?? super.isOptional,
      description: description ?? this.description,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DefaultSchema<Boundary, Runtime>) return false;

    return inner == other.inner &&
        defaultValue == other.defaultValue &&
        isNullable == other.isNullable &&
        isOptional == other.isOptional &&
        description == other.description;
  }

  @override
  SchemaType get schemaType => inner.schemaType;

  // DefaultSchema is treated as optional/nullable based on inner so callers
  // can use it as a property without further annotation.
  @override
  bool get isNullable => super.isNullable || inner.isNullable;

  // The wrapped schema's effective null policy can be broader than its
  // `isNullable` flag (e.g. a union with a nullable branch), and encode must
  // honor the same policy parse does.
  @override
  bool get acceptsNull => isNullable || inner.acceptsNull;

  @override
  bool get isOptional => super.isOptional || inner.isOptional;

  // Constraints and refinements live on the wrapped schema.
  @override
  List<Constraint<Runtime>> get constraints => inner.constraints;

  @override
  List<Refinement<Runtime>> get refinements => inner.refinements;

  @override
  int get hashCode =>
      Object.hash(inner, defaultValue, isNullable, isOptional, description);
}

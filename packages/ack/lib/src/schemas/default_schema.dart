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

  /// The validated default captured at construction.
  ///
  /// Collection defaults are snapshotted where their types can be preserved.
  final Runtime defaultValue;

  DefaultSchema({
    required this.inner,
    required Runtime defaultValue,
    super.isNullable,
    super.isOptional,
    super.description,
  }) : defaultValue = _validateDefault(inner, defaultValue);

  DefaultSchema._({
    required this.inner,
    required this.defaultValue,
    super.isNullable,
    super.isOptional,
    super.description,
  });

  // A lazy builder can try to construct a default for its own unresolved
  // schema. Stop the reentrant construction before it can overflow.
  static final _validatingDefaults = HashSet<AnyAckSchema>.identity();

  static R _validateDefault<B extends Object, R extends Object>(
    AckSchema<B, R> inner,
    R value,
  ) {
    final Object? snapshot;
    try {
      snapshot = copyDefaultCollections(value);
    } on CollectionDepthException catch (error) {
      throw ArgumentError(error.toString(), 'defaultValue');
    }

    if (!_validatingDefaults.add(inner)) {
      throw ArgumentError(
        'A default cannot depend on its own schema construction.',
        'defaultValue',
      );
    }
    try {
      final context = inner._createRootContext(
        snapshot,
        operation: SchemaOperation.parse,
      );
      var result = inner.validateRuntimeWithContext(snapshot, context);
      if (result.isFail && !identical(snapshot, value)) {
        // Opaque runtime types may reject a generic immutable collection.
        final fallback = switch (value) {
          final List list => list.toList(),
          final Set set => set.toSet(),
          _ => value,
        };
        final typed = fallback is R ? fallback : value;
        result = inner.validateRuntimeWithContext(
          typed,
          inner._createRootContext(typed, operation: SchemaOperation.parse),
        );
      }
      final validated = result.getOrNull();
      if (validated != null) return validated;
      throw ArgumentError(
        'The default must satisfy the schema. ${result.getError()}',
        'defaultValue',
      );
    } finally {
      _validatingDefaults.remove(inner);
    }
  }

  @override
  DefaultSchema<Boundary, Runtime> get parseDefault => this;

  /// Returns the runtime default without passing it through a decoder.
  @internal
  SchemaResult<Runtime> resolveDefaultWithContext(SchemaContext context) =>
      SchemaResult.ok(defaultValue);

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
    final replacement = newInner as AckSchema<Boundary, Runtime>;
    return DefaultSchema._(
      inner: replacement,
      defaultValue: _defaultForInner(replacement),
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

    return DefaultSchema._(
      inner: updatedInner,
      defaultValue: _defaultForInner(updatedInner),
      isNullable: isNullable ?? super.isNullable,
      isOptional: isOptional ?? super.isOptional,
      description: description ?? this.description,
    );
  }

  Runtime _defaultForInner(AckSchema<Boundary, Runtime> updatedInner) =>
      identical(inner, updatedInner)
      ? defaultValue
      : _validateDefault(updatedInner, defaultValue);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DefaultSchema<Boundary, Runtime>) return false;

    return runtimeType == other.runtimeType &&
        baseFieldsEqual(other) &&
        inner == other.inner &&
        deepEquals(defaultValue, other.defaultValue);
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
      Object.hash(baseFieldsHashCode, inner, deepHashCode(defaultValue));
}

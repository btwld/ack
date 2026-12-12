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

  final _DefaultResolution<Runtime> _default;

  /// The configured default snapshot, before runtime validation or normalization.
  ///
  /// Reading a typed collection can resolve a lazy target. Throws
  /// [UnsupportedError] if an opaque collection's type cannot be restored.
  Runtime get defaultValue => _readSnapshot(inner, _default.snapshot.read()!);

  DefaultSchema({
    required this.inner,
    required Runtime defaultValue,
    super.isNullable,
    super.isOptional,
    super.description,
  }) : _default = _DefaultResolution(
         copyDefaultCollections(defaultValue),
         inner,
       );

  DefaultSchema._({
    required this.inner,
    required _DefaultResolution<Runtime> resolution,
    super.isNullable,
    super.isOptional,
    super.description,
  }) : _default = resolution;

  @override
  DefaultSchema<Boundary, Runtime> get parseDefault => this;

  /// Resolves and caches runtime validation without passing through a decoder.
  @internal
  SchemaResult<Runtime> resolveDefaultWithContext(SchemaContext context) =>
      _default.resolve(context);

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
  SchemaResult<Boundary> _encode(
    Object value,
    SchemaContext context, {
    _RuntimeCheck<Runtime>? checkRuntime,
  }) => inner._encode(value, context, checkRuntime: checkRuntime);

  @override
  DefaultSchema<Boundary, Runtime> copyWithInner(AnyAckSchema newInner) {
    final replacement = newInner as AckSchema<Boundary, Runtime>;
    return DefaultSchema._(
      inner: replacement,
      resolution: _default,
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
      resolution: identical(inner, updatedInner)
          ? _default
          : _DefaultResolution(_default.snapshot, updatedInner),
      isNullable: isNullable ?? super.isNullable,
      isOptional: isOptional ?? super.isOptional,
      description: description ?? this.description,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DefaultSchema<Boundary, Runtime>) return false;

    return baseFieldsEqual(other) &&
        inner == other.inner &&
        deepEquals(_default.snapshot.value, other._default.snapshot.value);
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
  int get hashCode => Object.hash(
    baseFieldsHashCode,
    inner,
    deepHashCode(_default.snapshot.value),
  );
}

// A generic collection copy can widen nested maps to Map<String, Object?>.
// Restore the schema's type without running validators or normalizers.
T _readSnapshot<T extends Object>(AckSchema<dynamic, T> schema, Object value) {
  if (value is T) return value;
  final visited = Set<Object>.identity();
  while (true) {
    switch (schema) {
      case final MapSchema map:
        return map._readMapSnapshot(value as JsonMap) as T;
      case final ListSchema list:
        return list._readListSnapshot(value as List<Object?>) as T;
      case CodecSchema():
        schema = schema.outputSchema;
      case DefaultSchema():
        schema = schema.inner;
      case final LazySchema<dynamic, T> lazy:
        if (!visited.add(lazy._recursionToken)) {
          throw UnsupportedError(
            'Recursive schema alias for a default of type $T.',
          );
        }
        schema = lazy.target;
      default:
        throw UnsupportedError(
          'Cannot restore a default of type $T from its snapshot. '
          'Use a structural Ack.map or Ack.list schema.',
        );
    }
  }
}

/// Keeps validation independent of the property path that first needs a default.
final class _DefaultResolution<Runtime extends Object> {
  _DefaultResolution(this.snapshot, this.schema);

  final DefaultCollectionSnapshot snapshot;
  final AckSchema<dynamic, Runtime> schema;
  late final DefaultCollectionSnapshot _validationInput = snapshot.detached();
  late final SchemaContext _context = schema._createRootContext(
    _validationInput.value,
    operation: SchemaOperation.parse,
  );
  late final SchemaResult<Runtime> _result = schema.validateRuntimeWithContext(
    _context.value,
    _context,
  );

  late final bool _copyResult = _validationInput.sharesMutableCollections(
    _result.getOrNull(),
  );

  SchemaResult<Runtime> resolve(SchemaContext context) => _result.match(
    onOk: (value) => SchemaResult.ok(
      value != null && _copyResult
          ? _readSnapshot(schema, copyDefaultCollections(value).value!)
          : value,
    ),
    onFail: (error) =>
        SchemaResult.fail(rebaseSchemaError(error, _context, context)),
  );
}

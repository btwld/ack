part of 'schema.dart';

/// Schema for JSON objects with arbitrary string keys whose values all
/// conform to [valueSchema].
///
/// `MapSchema` models open records such as `Map<String, int>` or a `JsonMap`.
/// Use `Ack.object(...)` for objects with declared properties.
///
/// ## Null values
///
/// A value may be `null` only when [valueSchema] accepts null, so
/// `Ack.map(Ack.any().nullable())` models `Map<String, Object?>`. Because
/// nullability is a runtime flag in Ack, the static value types are nullable
/// even when [valueSchema] rejects null.
///
/// The `optional` flag of [valueSchema] has no effect: a map has no declared
/// keys that could be missing.
@immutable
final class MapSchema<ValueBoundary extends Object, ValueRuntime extends Object>
    extends AckSchema<Map<String, ValueBoundary?>, Map<String, ValueRuntime?>>
    with
        FluentSchema<
          Map<String, ValueBoundary?>,
          Map<String, ValueRuntime?>,
          MapSchema<ValueBoundary, ValueRuntime>
        > {
  final AckSchema<ValueBoundary, ValueRuntime> valueSchema;

  const MapSchema(
    this.valueSchema, {
    super.isNullable,
    super.isOptional,
    super.description,
    super.constraints,
    super.refinements,
  });

  Map<String, ValueRuntime?> _readMapSnapshot(JsonMap map) =>
      UnmodifiableMapView(<String, ValueRuntime?>{
        for (final MapEntry(:key, :value) in map.entries)
          key: value == null ? null : _readSnapshot(valueSchema, value),
      });

  SchemaResult<Map<String, ValueRuntime?>> _processEntries(
    Object? value,
    SchemaContext context, {
    required bool parse,
  }) {
    final nullResult = handleNullInput(value, context);
    if (nullResult != null) return nullResult;

    final mapValue = jsonMapOrNull(value);
    if (mapValue == null) {
      return SchemaResult.fail(
        _buildTypeMismatch(
          expectedType: schemaType,
          actualValue: value,
          context: context,
        ),
      );
    }

    final depthFailure = _checkCollectionDepth<Map<String, ValueRuntime?>>(
      context,
    );
    if (depthFailure != null) return depthFailure;

    final isEncode = context.operation == SchemaOperation.encode;
    final typed = <String, ValueRuntime?>{};
    final errors = <SchemaError>[];
    for (final MapEntry(:key, value: item) in mapValue.entries) {
      final itemCtx = context.createChild(
        name: key,
        schema: valueSchema,
        value: item,
        pathSegment: key,
      );
      if (item == null && isEncode) {
        if (valueSchema.acceptsNull) {
          typed[key] = null;
        } else {
          errors.add(SchemaEncodeError.nonNullable(context: itemCtx));
        }
        continue;
      }
      final r = parse
          ? valueSchema.parseWithContext(item, itemCtx)
          : valueSchema.validateRuntimeWithContext(item, itemCtx);
      switch (r) {
        case Ok(:final value):
          typed[key] = value;
        case Fail(:final error):
          errors.add(error);
      }
    }

    if (errors.isNotEmpty) {
      return SchemaResult.fail(
        SchemaNestedError(errors: errors, context: context),
      );
    }

    return applyConstraintsAndRefinements(UnmodifiableMapView(typed), context);
  }

  @override
  @protected
  SchemaResult<Map<String, ValueRuntime?>> parseWithContext(
    Object? value,
    SchemaContext context,
  ) => _processEntries(value, context, parse: true);

  @override
  @protected
  SchemaResult<Map<String, ValueRuntime?>> validateRuntimeWithContext(
    Object? value,
    SchemaContext context,
  ) => _processEntries(value, context, parse: false);

  @override
  SchemaResult<Map<String, ValueBoundary?>> _encode(
    Object value,
    SchemaContext context, {
    _RuntimeCheck<Map<String, ValueRuntime?>>? checkRuntime,
  }) {
    final validated = _validateForEncode(value, context, checkRuntime);
    if (validated.isFail) return SchemaResult.fail(validated.getError());

    final encoded = <String, ValueBoundary?>{};
    final errors = <SchemaError>[];
    for (final MapEntry(:key, value: item) in jsonMapOrNull(value)!.entries) {
      if (item == null) {
        encoded[key] = null;
        continue;
      }
      final itemCtx = context.createChild(
        name: key,
        schema: valueSchema,
        value: item,
        pathSegment: key,
        operation: SchemaOperation.encode,
      );
      try {
        final r = valueSchema.encodeWithContext(item, itemCtx);
        if (r.isFail) {
          errors.add(r.getError());
        } else {
          encoded[key] = r.getOrNull();
        }
      } catch (e, st) {
        _rethrowIfError(e, st);
        errors.add(
          SchemaEncodeError.encoderThrew(
            message: 'Map value "$key" encoder failed.',
            context: itemCtx,
            cause: e,
            stackTrace: st,
          ),
        );
      }
    }
    if (errors.isNotEmpty) {
      return SchemaResult.fail(
        SchemaNestedError(errors: errors, context: context),
      );
    }

    return SchemaResult.ok(UnmodifiableMapView(encoded));
  }

  @override
  MapSchema<ValueBoundary, ValueRuntime> copyWith({
    bool? isNullable,
    bool? isOptional,
    String? description,
    List<Constraint<Map<String, ValueRuntime?>>>? constraints,
    List<Refinement<Map<String, ValueRuntime?>>>? refinements,
  }) {
    return MapSchema(
      valueSchema,
      isNullable: isNullable ?? this.isNullable,
      isOptional: isOptional ?? this.isOptional,
      description: description ?? this.description,
      constraints: _constraintsForCopy(constraints),
      refinements: refinements ?? this.refinements,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MapSchema<ValueBoundary, ValueRuntime>) return false;

    return baseFieldsEqual(other) && valueSchema == other.valueSchema;
  }

  @override
  SchemaType get schemaType => SchemaType.object;

  @override
  int get hashCode => Object.hash(baseFieldsHashCode, valueSchema);
}

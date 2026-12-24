part of 'schema.dart';

/// Schema for validating `JsonMap` shaped values.
///
/// `ObjectSchema` has identical boundary and runtime types
/// (`AckSchema<JsonMap, JsonMap>`). Use [AckSchemaExtensions.codec] to map an
/// object shape to a typed Dart model.
///
/// ## Optional / nullable semantics
///
/// The parse and encode paths treat present-null differently from absence:
///
/// * **Parse**: `optional` means the key may be absent. If the key IS
///   present with a null value, the property schema must also be
///   `nullable` or the parse fails with a non-nullable constraint error.
///   This includes a `withDefault` property: its default fills a missing
///   key, and fills a present `null` only when the property is `nullable`.
/// * **Encode**: a key present with `null` whose schema is `optional`
///   (but not `nullable`) is omitted from the encoded output rather than
///   emitted as `null`. This is so a model encoder can simply write
///   `'color': value.color` and let optional nulls disappear.
///
/// A default-wrapped property encodes a missing or null value as its validated
/// default when it has an encoder. An optional one-way transform field can be
/// omitted, and a nullable one-way transform field can encode explicit `null`.
///
/// ## Unknown properties
///
/// A key that is not in [properties] fails unless [additionalProperties] is
/// true. It then accepts any JSON value or `null`, the same as a property
/// declared `Ack.any().nullable()`. Parsing returns a detached, recursively
/// unmodifiable copy of the value. Parse and encode both reject a value that
/// is not JSON, contains a cycle, or exceeds the collection depth limit.
@immutable
final class ObjectSchema extends AckSchema<JsonMap, JsonMap>
    with FluentSchema<JsonMap, JsonMap, ObjectSchema> {
  final Map<String, AnyAckSchema> properties;
  final bool additionalProperties;

  // Validates every unknown property when [additionalProperties] is true.
  static const _additionalProperty = AnySchema(isNullable: true);

  ObjectSchema(
    Map<String, AnyAckSchema>? properties, {
    this.additionalProperties = false,
    super.isNullable,
    super.isOptional,
    super.description,
    super.constraints,
    super.refinements,
  }) : properties = unmodifiableMapCopy<String, AnyAckSchema>(
         properties ?? const {},
       );

  @override
  @internal
  SchemaResult<JsonMap> parseWithContext(
    Object? value,
    SchemaContext context,
  ) => _processProperties(value, context, parse: true);

  @override
  @internal
  SchemaResult<JsonMap> validateRuntimeWithContext(
    Object? value,
    SchemaContext context,
  ) => _processProperties(value, context, parse: false);

  SchemaResult<JsonMap> _processProperties(
    Object? value,
    SchemaContext context, {
    required bool parse,
  }) {
    final nullResult = handleNullInput(value, context);
    if (nullResult != null) return nullResult;

    // Collections and codecs can validate an object before encoding it.
    // Their refinements need the same defaults and omissions as direct encode.
    if (!parse && context.operation == SchemaOperation.encode) {
      return _encode(value!, context, validateOnly: true);
    }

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
    final depthFailure = _checkCollectionDepth<JsonMap>(context);
    if (depthFailure != null) return depthFailure;

    final validatedMap = <String, Object?>{};
    List<SchemaError>? errors;
    var changed = false;

    for (final MapEntry(:key, value: schema) in properties.entries) {
      final propertyValue = mapValue[key];
      final missing = propertyValue == null && !mapValue.containsKey(key);
      // Only parsing supplies missing defaults. A decoded value must already
      // satisfy the declared runtime shape.
      if (missing && (!parse || schema.parseDefault == null)) {
        if (schema.isOptional) continue;
        // The rest of the object is not validated yet, so the error must not
        // carry the object.
        (errors ??= []).add(
          SchemaConstraintsError(
            constraints: [
              ObjectRequiredPropertiesConstraint(missingPropertyKey: key)
                  .toError(),
            ],
            context: context.createChild(
              name: key,
              schema: schema,
              value: null,
              pathSegment: key,
            ),
          ),
        );
        continue;
      }

      final propertyCtx = context.createChild(
        name: key,
        schema: schema,
        value: propertyValue,
        pathSegment: key,
      );
      if (propertyValue == null && !missing) {
        // An explicit null can activate a default only on a nullable field.
        if ((!parse || schema.parseDefault != null) && !schema.acceptsNull) {
          (errors ??= []).add(schema.failNonNullable(propertyCtx).getError());
          continue;
        }
        if (!parse) {
          validatedMap[key] = null;
          continue;
        }
      }

      final result = parse
          ? schema.parseWithContext(propertyValue, propertyCtx)
          : schema.validateRuntimeWithContext(propertyValue, propertyCtx);
      switch (result) {
        case Ok(value: final validated):
          if (!missing || validated != null) validatedMap[key] = validated;
          if (!parse && !identical(validated, propertyValue)) changed = true;
        case Fail(:final error):
          (errors ??= []).add(error);
      }
    }

    final failure = _finishProperties(
      mapValue,
      context,
      errors,
      validatedMap,
      parse: parse,
    );
    if (failure != null) return failure;

    // Keep the decoder's original map when validation left it unchanged.
    if (!parse && !changed && !_hasRules) return SchemaResult.ok(mapValue);
    final validated = applyConstraintsAndRefinements(
      UnmodifiableMapView(validatedMap),
      context,
    );
    if (parse || changed || validated.isFail) return validated;
    return SchemaResult.ok(mapValue);
  }

  // Check unknown keys after declared fields, preserving input order.
  SchemaResult<JsonMap>? _finishProperties(
    JsonMap value,
    SchemaContext context,
    List<SchemaError>? errors,
    JsonMap output, {
    JsonMap? runtime,
    bool isEncode = false,
    bool parse = false,
  }) {
    for (final key in value.keys) {
      if (properties.containsKey(key)) continue;
      if (additionalProperties) {
        final extra = value[key];
        final extraCtx = context.createChild(
          name: key,
          schema: _additionalProperty,
          value: extra,
          pathSegment: key,
        );
        // Only parsing copies the value; the other paths validate it in place.
        final result = parse
            ? _additionalProperty.parseWithContext(extra, extraCtx)
            : _additionalProperty.validateRuntimeWithContext(extra, extraCtx);
        switch (result) {
          case Ok(value: final checked):
            output[key] = checked;
            runtime?[key] = checked;
          case Fail(:final error):
            (errors ??= []).add(error);
        }
        continue;
      }
      final extraCtx = context.createChild(
        name: key,
        schema: this,
        value: value[key],
        pathSegment: key,
      );
      (errors ??= []).add(
        isEncode
            ? SchemaEncodeError.unexpectedProperty(
                propertyKey: key,
                context: extraCtx,
              )
            : SchemaConstraintsError(
                constraints: [
                  ConstraintError(
                    constraint: ObjectNoAdditionalPropertiesConstraint(
                      unexpectedPropertyKey: key,
                    ),
                    message: 'Property "$key" is not allowed.',
                  ),
                ],
                context: extraCtx,
              ),
      );
    }
    if (errors == null) return null;
    return SchemaResult.fail(
      SchemaNestedError(errors: errors, context: context),
    );
  }

  bool _useEncodeDefault(AnyAckSchema schema) {
    if (schema.parseDefault == null) return false;
    var inner = schema;
    while (inner is DefaultSchema) {
      inner = inner.inner;
    }
    // Omitted optional and nullable one-way fields have no value to encode.
    return inner is! CodecSchema ||
        inner.canEncode ||
        (!schema.isOptional && !schema.acceptsNull);
  }

  @override
  SchemaResult<JsonMap> _encode(
    Object value,
    SchemaContext context, {
    _RuntimeCheck<JsonMap>? checkRuntime,
    bool validateOnly = false,
  }) {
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
    final depthFailure = _checkCollectionDepth<JsonMap>(context);
    if (depthFailure != null) return depthFailure;

    // Only object and wrapper rules need a separate map of runtime values
    // alongside the encoded output.
    final output = <String, Object?>{};
    final runtime = !validateOnly && (_hasRules || checkRuntime != null)
        ? <String, Object?>{}
        : null;
    List<SchemaError>? errors;

    for (final MapEntry(:key, value: schema) in properties.entries) {
      var propertyValue = mapValue[key];
      final propertyCtx = context.createChild(
        name: key,
        schema: schema,
        value: propertyValue,
        pathSegment: key,
        operation: SchemaOperation.encode,
      );
      if (propertyValue == null && _useEncodeDefault(schema)) {
        final defaultResult = schema.parseWithContext(null, propertyCtx);
        if (defaultResult.isFail) {
          (errors ??= []).add(defaultResult.getError());
          continue;
        }
        propertyValue = defaultResult.getOrNull();
      } else if (propertyValue == null && !mapValue.containsKey(key)) {
        if (!schema.isOptional) {
          (errors ??= []).add(
            SchemaEncodeError.missingRequiredProperty(
              propertyKey: key,
              context: propertyCtx,
            ),
          );
        }
        continue;
      }
      if (propertyValue == null) {
        if (schema.acceptsNull) {
          output[key] = null;
          runtime?[key] = null;
        } else if (!schema.isOptional) {
          (errors ??= []).add(
            SchemaEncodeError.nonNullable(context: propertyCtx),
          );
        }
        continue;
      }
      if (validateOnly) {
        final result = schema.validateRuntimeWithContext(
          propertyValue,
          propertyCtx,
        );
        if (result.isFail) {
          (errors ??= []).add(result.getError());
        } else {
          output[key] = result.getOrNull();
        }
        continue;
      }
      // Collect each child's validated value as it encodes to preserve sibling
      // callback order without a separate validation pass.
      try {
        final result = schema._encode(
          propertyValue,
          propertyCtx,
          checkRuntime: runtime == null
              ? null
              : (item) {
                  runtime[key] = item;
                  return null;
                },
        );
        if (result.isFail) {
          (errors ??= []).add(result.getError());
        } else {
          output[key] = result.getOrNull();
        }
      } catch (e, st) {
        _rethrowIfError(e, st);
        (errors ??= []).add(
          SchemaEncodeError.encoderThrew(
            message: 'Property "$key" encoder failed.',
            context: propertyCtx,
            cause: e,
            stackTrace: st,
          ),
        );
      }
    }

    final failure = _finishProperties(
      mapValue,
      context,
      errors,
      output,
      runtime: runtime,
      isEncode: true,
    );
    if (failure != null) return failure;
    if (runtime != null) {
      final values = UnmodifiableMapView(runtime);
      final validated = applyConstraintsAndRefinements(values, context);
      if (validated.isFail) return validated;
      final error = checkRuntime?.call(values);
      if (error != null) return SchemaResult.fail(error);
    }

    final result = UnmodifiableMapView(output);
    return validateOnly
        ? applyConstraintsAndRefinements(result, context)
        : SchemaResult.ok(result);
  }

  @override
  ObjectSchema copyWith({
    Map<String, AnyAckSchema>? properties,
    bool? additionalProperties,
    bool? isNullable,
    bool? isOptional,
    String? description,
    List<Constraint<JsonMap>>? constraints,
    List<Refinement<JsonMap>>? refinements,
  }) {
    return ObjectSchema(
      properties ?? this.properties,
      additionalProperties: additionalProperties ?? this.additionalProperties,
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
    if (other is! ObjectSchema) return false;
    const mapEq = MapEquality<String, AnyAckSchema>();

    return baseFieldsEqual(other) &&
        additionalProperties == other.additionalProperties &&
        mapEq.equals(properties, other.properties);
  }

  @override
  SchemaType get schemaType => SchemaType.object;

  @override
  int get hashCode {
    const mapEq = MapEquality<String, AnyAckSchema>();

    return Object.hash(
      baseFieldsHashCode,
      additionalProperties,
      mapEq.hash(properties),
    );
  }
}

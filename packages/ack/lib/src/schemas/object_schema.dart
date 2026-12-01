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
@immutable
final class ObjectSchema extends AckSchema<JsonMap, JsonMap>
    with FluentSchema<JsonMap, JsonMap, ObjectSchema> {
  final Map<String, AnyAckSchema> properties;
  final bool additionalProperties;

  ObjectSchema(
    Map<String, AnyAckSchema>? properties, {
    this.additionalProperties = false,
    super.isNullable,
    super.isOptional,
    super.description,
    super.constraints,
    super.refinements,
  }) : properties = Map.unmodifiable(properties ?? const {});

  @override
  @protected
  SchemaResult<JsonMap> parseWithContext(Object? value, SchemaContext context) {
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

    final depthFailure = _checkCollectionDepth<JsonMap>(context);
    if (depthFailure != null) return depthFailure;

    final validatedMap = <String, Object?>{};
    final errors = <SchemaError>[];

    for (final entry in properties.entries) {
      final key = entry.key;
      final schema = entry.value;
      final hasValue = mapValue.containsKey(key);

      if (!hasValue) {
        if (schema.parseDefault != null) {
          final childCtx = context.createChild(
            name: key,
            schema: schema,
            value: null,
            pathSegment: key,
          );
          schema
              .parseWithContext(null, childCtx)
              .match(
                onOk: (v) {
                  if (v != null) validatedMap[key] = v;
                },
                onFail: errors.add,
              );
        } else if (!schema.isOptional) {
          final ce = ObjectRequiredPropertiesConstraint(missingPropertyKey: key)
              .validate(mapValue);
          if (ce != null) {
            errors.add(
              SchemaConstraintsError(
                constraints: [ce],
                context: context.createChild(
                  name: key,
                  schema: schema,
                  value: null,
                  pathSegment: key,
                ),
              ),
            );
          }
        }
        continue;
      }

      final propertyValue = mapValue[key];
      final propertyCtx = context.createChild(
        name: key,
        schema: schema,
        value: propertyValue,
        pathSegment: key,
      );
      // A default fills a missing key. A present `null` is a value, so a
      // default-wrapped property applies its default to it only when the
      // property also accepts `null`.
      if (propertyValue == null &&
          schema.parseDefault != null &&
          !schema.acceptsNull) {
        errors.add(schema.failNonNullable(propertyCtx).getError());
        continue;
      }
      schema
          .parseWithContext(propertyValue, propertyCtx)
          .match(
            onOk: (v) {
              validatedMap[key] = v;
            },
            onFail: errors.add,
          );
    }

    _checkAdditionalProperties(
      mapValue,
      context,
      errors,
      validated: validatedMap,
    );

    if (errors.isNotEmpty) {
      return SchemaResult.fail(
        SchemaNestedError(errors: errors, context: context),
      );
    }

    return applyConstraintsAndRefinements(
      UnmodifiableMapView(validatedMap),
      context,
    );
  }

  @override
  @protected
  SchemaResult<JsonMap> validateRuntimeWithContext(
    Object? value,
    SchemaContext context,
  ) {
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

    final validatedMap = <String, Object?>{};
    final errors = <SchemaError>[];
    final depthFailure = _checkCollectionDepth<JsonMap>(context);
    if (depthFailure != null) return depthFailure;

    final isEncode = context.operation == SchemaOperation.encode;
    var changed = false;

    for (final entry in properties.entries) {
      final key = entry.key;
      final schema = entry.value;
      final hasValue = mapValue.containsKey(key);

      if (!hasValue) {
        if (schema.isOptional || (isEncode && schema.parseDefault != null)) {
          continue;
        }
        final propertyCtx = context.createChild(
          name: key,
          schema: schema,
          value: null,
          pathSegment: key,
        );
        if (isEncode) {
          errors.add(
            SchemaEncodeError.missingRequiredProperty(
              propertyKey: key,
              context: propertyCtx,
            ),
          );
        } else {
          final ce = ObjectRequiredPropertiesConstraint(missingPropertyKey: key)
              .validate(mapValue);
          if (ce != null) {
            errors.add(
              SchemaConstraintsError(constraints: [ce], context: propertyCtx),
            );
          }
        }
        continue;
      }

      final propertyValue = mapValue[key];
      final propertyCtx = context.createChild(
        name: key,
        schema: schema,
        value: propertyValue,
        pathSegment: key,
      );

      if (propertyValue == null) {
        if (schema.acceptsNull ||
            (isEncode && (schema.isOptional || schema.parseDefault != null))) {
          validatedMap[key] = null;
          continue;
        }
        if (isEncode) {
          errors.add(SchemaEncodeError.nonNullable(context: propertyCtx));
        } else {
          final ce = NonNullableConstraint().validate(null);
          if (ce != null) {
            errors.add(
              SchemaConstraintsError(constraints: [ce], context: propertyCtx),
            );
          }
        }
        continue;
      }

      final r = schema.validateRuntimeWithContext(propertyValue, propertyCtx);
      if (r.isFail) {
        errors.add(r.getError());
      } else {
        final validated = r.getOrNull();
        validatedMap[key] = validated;
        changed = changed || !identical(validated, propertyValue);
      }
    }

    _checkAdditionalProperties(
      mapValue,
      context,
      errors,
      validated: validatedMap,
      isEncode: isEncode,
    );

    if (errors.isNotEmpty) {
      return SchemaResult.fail(
        SchemaNestedError(errors: errors, context: context),
      );
    }

    final validated = applyConstraintsAndRefinements(
      UnmodifiableMapView(validatedMap),
      context,
    );
    // Preserve codec decode results when validation left their values unchanged.
    if (isEncode || changed || validated.isFail) return validated;
    return SchemaResult.ok(mapValue);
  }

  void _checkAdditionalProperties(
    JsonMap value,
    SchemaContext context,
    List<SchemaError> errors, {
    required JsonMap validated,
    JsonMap? encoded,
    bool isEncode = false,
  }) {
    for (final key in value.keys) {
      if (properties.containsKey(key)) continue;
      if (additionalProperties) {
        final extra = value[key];
        validated[key] = extra;
        encoded?[key] = extra;
        continue;
      }
      final extraCtx = context.createChild(
        name: key,
        schema: this,
        value: value[key],
        pathSegment: key,
      );
      errors.add(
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
  }

  @override
  @protected
  SchemaResult<JsonMap> encodeWithContext(
    Object value,
    SchemaContext context,
  ) => _encodeObject(value, context);

  SchemaResult<JsonMap> _encodeObject(
    Object value,
    SchemaContext context, {
    SchemaError? Function(JsonMap)? checkRuntime,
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

    final validatedMap = <String, Object?>{};
    final encoded = <String, Object?>{};
    final errors = <SchemaError>[];

    for (final entry in properties.entries) {
      final key = entry.key;
      final schema = entry.value;
      final hasValue = mapValue.containsKey(key);
      final propertyCtx = context.createChild(
        name: key,
        schema: schema,
        value: hasValue ? mapValue[key] : null,
        pathSegment: key,
        operation: SchemaOperation.encode,
      );
      var valueSchema = schema;
      while (valueSchema is DefaultSchema) {
        valueSchema = valueSchema.inner;
      }
      final skipDefault =
          valueSchema is CodecSchema &&
          !valueSchema.canEncode &&
          (schema.isOptional || schema.acceptsNull);
      final Object? propertyValue;
      if (!skipDefault &&
          schema.parseDefault != null &&
          mapValue[key] == null) {
        final defaultResult = schema.parseWithContext(null, propertyCtx);
        if (defaultResult.isFail) {
          errors.add(defaultResult.getError());
          continue;
        }
        propertyValue = defaultResult.getOrNull();
      } else if (hasValue) {
        propertyValue = mapValue[key];
      } else {
        if (!schema.isOptional) {
          errors.add(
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
          validatedMap[key] = null;
          encoded[key] = null;
        } else if (!schema.isOptional) {
          errors.add(SchemaEncodeError.nonNullable(context: propertyCtx));
        }
        continue;
      }
      // Objects validate their children and refinements as they encode. Do not
      // prevalidate subtrees or reuse checks across sibling encoder callbacks.
      final SchemaResult<Object> r;
      if (valueSchema is ObjectSchema) {
        r = valueSchema._encodeObject(
          propertyValue,
          propertyCtx,
          checkRuntime: (runtime) {
            validatedMap[key] = runtime;
            return null;
          },
        );
      } else {
        final validated = schema.validateRuntimeWithContext(
          propertyValue,
          propertyCtx,
        );
        if (validated.isFail) {
          errors.add(validated.getError());
          continue;
        }
        validatedMap[key] = validated.getOrNull();
        try {
          r = schema.encodeWithContext(propertyValue, propertyCtx);
        } catch (e, st) {
          _rethrowIfError(e, st);
          errors.add(
            SchemaEncodeError.encoderThrew(
              message: 'Property "$key" encoder failed.',
              context: propertyCtx,
              cause: e,
              stackTrace: st,
            ),
          );
          continue;
        }
      }
      if (r.isFail) {
        errors.add(r.getError());
      } else {
        encoded[key] = r.getOrNull();
      }
    }

    _checkAdditionalProperties(
      mapValue,
      context,
      errors,
      validated: validatedMap,
      encoded: encoded,
      isEncode: true,
    );

    if (errors.isNotEmpty) {
      return SchemaResult.fail(
        SchemaNestedError(errors: errors, context: context),
      );
    }

    final runtime = UnmodifiableMapView(validatedMap);
    final validated = applyConstraintsAndRefinements(runtime, context);
    if (validated.isFail) return SchemaResult.fail(validated.getError());
    final error = checkRuntime?.call(runtime);
    if (error != null) return SchemaResult.fail(error);
    return SchemaResult.ok(UnmodifiableMapView(encoded));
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

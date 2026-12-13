part of 'schema.dart';

/// Schema for validating `List<ItemRuntime>` whose items conform to
/// [itemSchema], with boundary type `List<ItemBoundary>`.
@immutable
final class ListSchema<ItemBoundary extends Object, ItemRuntime extends Object>
    extends AckSchema<List<ItemBoundary>, List<ItemRuntime>>
    with
        FluentSchema<
          List<ItemBoundary>,
          List<ItemRuntime>,
          ListSchema<ItemBoundary, ItemRuntime>
        > {
  final AckSchema<ItemBoundary, ItemRuntime> itemSchema;

  ListSchema(
    this.itemSchema, {
    super.isNullable,
    super.isOptional,
    super.description,
    super.constraints,
    super.refinements,
  }) {
    if (itemSchema.acceptsNull) {
      throw ArgumentError.value(
        itemSchema,
        'itemSchema',
        'Ack.list does not support nullable item schemas. Use itemSchema.nullable(value: false) to reject null items.',
      );
    }
  }

  List<ItemRuntime> _readListSnapshot(List<Object?> items) =>
      List<ItemRuntime>.unmodifiable(
        items.map((item) => _readSnapshot(itemSchema, item!)),
      );

  SchemaResult<List<ItemRuntime>> _processItems(
    Object? value,
    SchemaContext context, {
    required bool parse,
  }) {
    final nullResult = handleNullInput(value, context);
    if (nullResult != null) return nullResult;

    if (value is! List) {
      return SchemaResult.fail(
        _buildTypeMismatch(
          expectedType: schemaType,
          actualValue: value,
          context: context,
        ),
      );
    }

    final depthFailure = _checkCollectionDepth<List<ItemRuntime>>(context);
    if (depthFailure != null) return depthFailure;

    final typed = <ItemRuntime>[];
    final errors = <SchemaError>[];
    for (var i = 0; i < value.length; i++) {
      final item = value[i];
      final index = '$i';
      final itemCtx = context.createChild(
        name: index,
        schema: itemSchema,
        value: item,
        pathSegment: index,
      );
      final r = parse
          ? itemSchema.parseWithContext(item, itemCtx)
          : itemSchema.validateRuntimeWithContext(item, itemCtx);
      if (r.isOk) {
        final v = r.getOrNull();
        if (v is ItemRuntime) {
          typed.add(v);
        } else {
          errors.add(
            SchemaValidationError(
              message:
                  'List item $i resolved to null. Use non-nullable item schemas for Ack.list.',
              context: itemCtx,
            ),
          );
        }
      } else {
        errors.add(r.getError());
      }
    }

    if (errors.isNotEmpty) {
      return SchemaResult.fail(
        SchemaNestedError(errors: errors, context: context),
      );
    }

    return applyConstraintsAndRefinements(UnmodifiableListView(typed), context);
  }

  @override
  @protected
  SchemaResult<List<ItemRuntime>> parseWithContext(
    Object? value,
    SchemaContext context,
  ) => _processItems(value, context, parse: true);

  @override
  @protected
  SchemaResult<List<ItemRuntime>> validateRuntimeWithContext(
    Object? value,
    SchemaContext context,
  ) => _processItems(value, context, parse: false);

  @override
  SchemaResult<List<ItemBoundary>> _encode(
    Object value,
    SchemaContext context, {
    _RuntimeCheck<List<ItemRuntime>>? checkRuntime,
  }) {
    final validated = _validateForEncode(value, context, checkRuntime);
    if (validated.isFail) return SchemaResult.fail(validated.getError());

    final items = value as List<Object?>;
    final encoded = <ItemBoundary>[];
    final errors = <SchemaError>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i]!;
      final index = '$i';
      final itemCtx = context.createChild(
        name: index,
        schema: itemSchema,
        value: item,
        pathSegment: index,
        operation: SchemaOperation.encode,
      );
      try {
        final r = itemSchema.encodeWithContext(item, itemCtx);
        if (r.isFail) {
          errors.add(r.getError());
          continue;
        }
        final boundary = r.getOrNull();
        if (boundary is ItemBoundary) {
          encoded.add(boundary);
        } else {
          errors.add(
            SchemaEncodeError.typeMismatch(
              message: 'List item $i encoded to an unexpected type.',
              context: itemCtx,
            ),
          );
        }
      } catch (e, st) {
        _rethrowIfError(e, st);
        errors.add(
          SchemaEncodeError.encoderThrew(
            message: 'List item $i encoder failed.',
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

    return SchemaResult.ok(UnmodifiableListView(encoded));
  }

  @override
  ListSchema<ItemBoundary, ItemRuntime> copyWith({
    bool? isNullable,
    bool? isOptional,
    String? description,
    List<Constraint<List<ItemRuntime>>>? constraints,
    List<Refinement<List<ItemRuntime>>>? refinements,
  }) {
    return ListSchema(
      itemSchema,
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
    if (other is! ListSchema<ItemBoundary, ItemRuntime>) return false;

    return baseFieldsEqual(other) && itemSchema == other.itemSchema;
  }

  @override
  SchemaType get schemaType => SchemaType.array;

  @override
  int get hashCode => Object.hash(baseFieldsHashCode, itemSchema);
}

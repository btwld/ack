part of 'schema.dart';

/// Schema that accepts any non-null JSON-safe value.
///
/// Parsing returns a detached, recursively unmodifiable snapshot of the input,
/// so parsed JSON can't change through the caller's reference. Encoding
/// validates the runtime value and returns it unchanged.
@immutable
final class AnySchema extends AckSchema<Object, Object>
    with FluentSchema<Object, Object, AnySchema> {
  const AnySchema({
    super.isNullable,
    super.isOptional,
    super.description,
    super.constraints,
    super.refinements,
  });

  @override
  @protected
  SchemaResult<Object> parseWithContext(Object? value, SchemaContext context) {
    final result = validateRuntimeWithContext(value, context);
    if (result.isFail) return result;
    final validated = result.getOrNull();
    if (validated == null) return result;

    try {
      return SchemaResult.ok(
        copyInputCollections(validated, _collectionDepth(context)),
      );
    } on CollectionDepthException catch (error) {
      return SchemaResult.fail(_collectionDepthError(context, error));
    }
  }

  @override
  @protected
  SchemaResult<Object> validateRuntimeWithContext(
    Object? value,
    SchemaContext context,
  ) {
    final nullResult = handleNullInput(value, context);
    if (nullResult != null) return nullResult;
    final checked = _checkJsonCollections(
      value!,
      context,
      copy: false,
      invalidMessage: 'Expected a JSON-safe value composed of finite numbers, strings, booleans, lists, and string-keyed maps.',
    );
    if (checked.isFail) return checked;

    return applyConstraintsAndRefinements(value, context);
  }

  @override
  AnySchema copyWith({
    bool? isNullable,
    bool? isOptional,
    String? description,
    List<Constraint<Object>>? constraints,
    List<Refinement<Object>>? refinements,
  }) {
    return AnySchema(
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
    if (other is! AnySchema) return false;

    return baseFieldsEqual(other);
  }

  @override
  SchemaType get schemaType => SchemaType.any;

  @override
  int get hashCode => baseFieldsHashCode;
}

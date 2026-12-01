part of 'schema.dart';

/// Codec schema for translating between a boundary value and a runtime value.
///
/// [Boundary] is the encoded shape and [Runtime] is the Dart application value.
/// The intermediate runtime type produced by [inputSchema] is preserved by
/// [create] and erased inside this concrete wrapper so callers do not have to
/// carry a third public type argument.
@immutable
final class CodecSchema<Boundary extends Object, Runtime extends Object>
    extends AckSchema<Boundary, Runtime>
    with
        FluentSchema<Boundary, Runtime, CodecSchema<Boundary, Runtime>>,
        WrapperSchema<Boundary, Runtime, CodecSchema<Boundary, Runtime>> {
  /// The boundary input schema. Internal codec plumbing; not part of the
  /// public API surface.
  @internal
  final AckSchema<Boundary, Object> inputSchema;

  /// The output schema applied to the runtime value after decoding and before
  /// encoding. Internal codec plumbing; not part of the public API surface.
  @internal
  final AckSchema<dynamic, Runtime> outputSchema;

  /// Whether this codec's runtime constraints describe its boundary values,
  /// and may therefore be projected onto the exported wire schema.
  ///
  /// A constraint is declared in runtime terms, so the projection is only
  /// valid when the codec's mapping preserves the keyword's meaning — e.g.
  /// [Ack.duration], whose boundary is the milliseconds a
  /// `DurationConstraint` already renders. Internal codec plumbing; not part
  /// of the public API surface.
  @internal
  final bool projectsConstraintsToBoundary;

  /// Whether field declarations replace inherited presence and defaults.
  @internal
  final bool isGeneratedField;

  final Runtime Function(Object value) _decoder;
  final Object Function(Runtime value)? _encoder;
  final Object _decoderIdentity;

  /// Whether this codec has its own encoder.
  ///
  /// False for a one-way [AckSchemaExtensions.transform], whose encode always
  /// fails with [SchemaEncodeFailureKind.oneWayTransform]; true for a codec
  /// built with an encoder, such as [Ack.codec].
  ///
  /// Only this codec is checked. Encoding can still fail when the schema it
  /// wraps, or a schema nested inside that one, is a one-way transform.
  bool get canEncode => _encoder != null;

  CodecSchema._({
    required this.inputSchema,
    required this.outputSchema,
    required this._decoder,
    required this._encoder,
    required this._decoderIdentity,
    this.projectsConstraintsToBoundary = false,
    this.isGeneratedField = false,
    super.isNullable,
    super.isOptional,
    super.description,
    super.constraints,
    super.refinements,
  });

  /// Creates a codec while preserving the input schema's runtime type.
  static CodecSchema<Boundary, Runtime> create<
    Boundary extends Object,
    InputRuntime extends Object,
    Runtime extends Object
  >({
    required AckSchema<Boundary, InputRuntime> inputSchema,
    required AckSchema<dynamic, Runtime> outputSchema,
    required Runtime Function(InputRuntime value) decoder,
    required InputRuntime Function(Runtime value)? encoder,
    bool isNullable = false,
    bool isOptional = false,
    String? description,
    List<Constraint<Runtime>> constraints = const [],
    List<Refinement<Runtime>> refinements = const [],
  }) {
    return createCodecSchemaInternal(
      inputSchema: inputSchema,
      outputSchema: outputSchema,
      decoder: decoder,
      encoder: encoder,
      isNullable: isNullable,
      isOptional: isOptional,
      description: description,
      constraints: constraints,
      refinements: refinements,
    );
  }

  @override
  DefaultSchema<Boundary, Object>? get parseDefault =>
      isGeneratedField ? null : inputSchema.parseDefault;

  @override
  @protected
  SchemaResult<Runtime> parseWithContext(Object? value, SchemaContext context) {
    final nullResult = handleNullInput(value, context);
    if (nullResult != null && parseDefault == null) return nullResult;

    final inputResult = inputSchema.parseWithContext(value, context);
    if (inputResult.isFail) {
      return SchemaResult.fail(inputResult.getError());
    }

    final intermediate = inputResult.getOrNull();
    if (intermediate == null) return SchemaResult.ok(null);

    final Runtime runtime;
    try {
      runtime = _decoder(intermediate);
    } catch (e, st) {
      _rethrowIfError(e, st);
      return SchemaResult.fail(
        SchemaTransformError(
          message: 'Codec decode failed.',
          context: context,
          cause: e,
          stackTrace: st,
        ),
      );
    }

    if (value != null || identical(runtime, intermediate)) {
      return validateRuntimeWithContext(runtime, context);
    }

    try {
      final copy = copyDecodedDefaultCollections(runtime);
      // Opaque codec outputs can require a type the generic copier cannot
      // preserve. The declared output schema still governs those values.
      return validateRuntimeWithContext(
        copy is Runtime ? copy : runtime,
        context,
      );
    } on CollectionCopyException catch (error) {
      return SchemaResult.fail(
        SchemaValidationError(message: error.toString(), context: context),
      );
    }
  }

  @override
  @protected
  SchemaResult<Runtime> validateRuntimeWithContext(
    Object? value,
    SchemaContext context,
  ) {
    final nullResult = handleNullInput(value, context);
    if (nullResult != null) return nullResult;

    final outputResult = outputSchema.validateRuntimeWithContext(
      value,
      context,
    );
    if (outputResult.isFail) {
      return SchemaResult.fail(outputResult.getError());
    }

    final validated = outputResult.getOrNull()!;

    return applyConstraintsAndRefinements(validated, context);
  }

  @override
  @protected
  SchemaResult<Boundary> encodeWithContext(
    Object value,
    SchemaContext context,
  ) => _encodeCodec(value, context);

  SchemaResult<Boundary> _encodeCodec(
    Object value,
    SchemaContext context, {
    SchemaError? Function(Runtime)? checkRuntime,
  }) {
    final encode = _encoder;
    if (encode == null) {
      return SchemaResult.fail(
        SchemaEncodeError.oneWayTransform(context: context),
      );
    }

    final validated = validateRuntimeWithContext(value, context);
    if (validated.isFail) return SchemaResult.fail(validated.getError());
    final runtime = validated.getOrNull()!;
    final error = checkRuntime?.call(runtime);
    if (error != null) return SchemaResult.fail(error);

    final Object intermediate;
    try {
      intermediate = encode(runtime);
    } catch (e, st) {
      _rethrowIfError(e, st);
      return SchemaResult.fail(
        SchemaEncodeError.encoderThrew(
          message: 'Codec encode failed.',
          context: context,
          cause: e,
          stackTrace: st,
        ),
      );
    }

    return inputSchema.encodeWithContext(intermediate, context);
  }

  @override
  CodecSchema<Boundary, Runtime> copyWithInner(AnyAckSchema newInner) =>
      _copyWithSchemas(input: newInner as AckSchema<Boundary, Object>);

  CodecSchema<Boundary, Runtime> _copyWithSchemas({
    AckSchema<Boundary, Object>? input,
    AckSchema<dynamic, Runtime>? output,
  }) {
    return CodecSchema._(
      inputSchema: input ?? inputSchema,
      outputSchema: output ?? outputSchema,
      decoder: _decoder,
      encoder: _encoder,
      decoderIdentity: _decoderIdentity,
      projectsConstraintsToBoundary: projectsConstraintsToBoundary,
      isGeneratedField: isGeneratedField,
      isNullable: isNullable,
      isOptional: isOptional,
      description: description,
      constraints: constraints,
      refinements: refinements,
    );
  }

  @override
  CodecSchema<Boundary, Runtime> copyWith({
    bool? isNullable,
    bool? isOptional,
    String? description,
    List<Constraint<Runtime>>? constraints,
    List<Refinement<Runtime>>? refinements,
  }) {
    return CodecSchema._(
      inputSchema: inputSchema,
      outputSchema: outputSchema,
      decoder: _decoder,
      encoder: _encoder,
      decoderIdentity: _decoderIdentity,
      projectsConstraintsToBoundary: projectsConstraintsToBoundary,
      isGeneratedField: isGeneratedField,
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
    if (other is! CodecSchema<Boundary, Runtime>) return false;

    return baseFieldsEqual(other) &&
        inputSchema == other.inputSchema &&
        outputSchema == other.outputSchema &&
        projectsConstraintsToBoundary == other.projectsConstraintsToBoundary &&
        isGeneratedField == other.isGeneratedField &&
        _decoderIdentity == other._decoderIdentity &&
        _encoder == other._encoder;
  }

  @override
  AnyAckSchema get inner => inputSchema as AnyAckSchema;

  @override
  SchemaType get schemaType => inputSchema.schemaType;

  @override
  int get hashCode => Object.hash(
    baseFieldsHashCode,
    inputSchema,
    outputSchema,
    projectsConstraintsToBoundary,
    isGeneratedField,
    _decoderIdentity,
    _encoder,
  );
}

/// Internal codec construction used by ACK factories and fluent extensions.
///
/// This keeps nullability inference and wire-constraint projection out of the
/// public [CodecSchema.create] contract.
@internal
CodecSchema<Boundary, Runtime> createCodecSchemaInternal<
  Boundary extends Object,
  InputRuntime extends Object,
  Runtime extends Object
>({
  required AckSchema<Boundary, InputRuntime> inputSchema,
  required AckSchema<dynamic, Runtime> outputSchema,
  required Runtime Function(InputRuntime value) decoder,
  required InputRuntime Function(Runtime value)? encoder,
  bool projectsConstraintsToBoundary = false,
  bool? isNullable,
  bool isOptional = false,
  String? description,
  List<Constraint<Runtime>> constraints = const [],
  List<Refinement<Runtime>> refinements = const [],
}) {
  return CodecSchema._(
    inputSchema: inputSchema,
    outputSchema: outputSchema,
    decoder: (value) => decoder(value as InputRuntime),
    encoder: encoder,
    decoderIdentity: decoder,
    projectsConstraintsToBoundary: projectsConstraintsToBoundary,
    isNullable: isNullable ?? inputSchema.acceptsNull,
    isOptional: isOptional,
    description: description,
    constraints: constraints,
    refinements: refinements,
  );
}

import 'package:ack/ack.dart'
    show AnyOfSchema, CodecSchema, EnumSchema, InstanceSchema;
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:source_gen/source_gen.dart';

import '../json/helper_names.dart';
import '../models/schema_model_graph.dart';
import '../utils/generation_error.dart';
import 'model_graph_builder_base.dart';
import 'schema_first_names.dart';

final class _Declaration {
  const _Declaration({
    required this.element,
    required this.expression,
    required this.id,
    required this.className,
  });

  final Element element;
  final Expression expression;
  final AckSchemaId id;
  final String className;
}

typedef _SchemaTypes = ({AckInferRef boundary, AckInferRef runtime});

/// The effective flags of a schema expression, including referenced aliases.
///
/// DefaultSchema cannot clear a nullable/optional flag inherited from its inner
/// schema. Other public wrappers copy the flags but have no such inner floor.
final class _SchemaMetadata {
  const _SchemaMetadata({
    this.optional = false,
    this.nullable = false,
    this.defaulted = false,
    this.innerOptional = false,
    this.innerNullable = false,
  });

  final bool optional;
  final bool nullable;
  final bool defaulted;
  final bool innerOptional;
  final bool innerNullable;

  AckSchemaFieldPresence get presence {
    if (defaulted) return AckSchemaFieldPresence.defaulted;
    if (optional) return AckSchemaFieldPresence.optional;
    return AckSchemaFieldPresence.required;
  }

  _SchemaMetadata copyWith({bool? optional, bool? nullable}) => _SchemaMetadata(
    optional: (optional ?? this.optional) || innerOptional,
    nullable: (nullable ?? this.nullable) || innerNullable,
    defaulted: defaulted,
    innerOptional: innerOptional,
    innerNullable: innerNullable,
  );

  _SchemaMetadata get wrapped =>
      _SchemaMetadata(optional: optional, nullable: nullable);
}

/// Builds the single normalized graph consumed by Ack model emission.
final class SchemaModelGraphBuilder extends ModelGraphBuilderBase {
  SchemaModelGraphBuilder(super.library, {super.ackPrefix});

  static const _anyOfSchemaChecker = TypeChecker.typeNamed(
    AnyOfSchema,
    inPackage: 'ack',
  );
  static const _instanceSchemaChecker = TypeChecker.typeNamed(
    InstanceSchema,
    inPackage: 'ack',
  );
  static const _decodingSchemaChecker = TypeChecker.any([
    TypeChecker.typeNamed(CodecSchema, inPackage: 'ack'),
    TypeChecker.typeNamed(EnumSchema, inPackage: 'ack'),
    _instanceSchemaChecker,
  ]);

  final Map<Element, _Declaration> _declarationsByElement = {};
  final Map<AckSchemaId, _Declaration> _declarationsById = {};

  Future<AckModelGraph> build(List<Element> annotatedElements) async {
    final resolved = await initInputLibrary();
    final libraryElement = library.element;

    for (final element in annotatedElements) {
      _rejectClassOnlyOptions(element);
      final expression = declarationExpression(resolved, element);
      final declarationName = element.name;
      if (declarationName == null || expression == null) {
        throw InvalidGenerationSource(
          'Could not resolve the schema expression for ${element.displayName}.',
          element: element,
        );
      }
      final id = AckSchemaId(
        libraryUri: libraryElement.uri,
        declarationName: declarationName,
      );
      final declaration = _Declaration(
        element: element,
        expression: expression,
        id: id,
        className: _className(
          declarationName,
          schemableCustomName(element),
          element,
        ),
      );
      _registerElement(element, declaration);
      _declarationsById[id] = declaration;
    }

    _validateClassNames();
    for (final declaration in _declarationsById.values) {
      await _resolve(
        declaration,
        throughLazy: false,
        path: declaration.id.declarationName,
      );
    }
    _validateGeneratedNames();
    return graph;
  }

  void _rejectClassOnlyOptions(Element element) {
    final annotation = ModelGraphBuilderBase.schemableChecker
        .firstAnnotationOfExact(propertyDeclaration(element));
    if (annotation == null) return;
    final reader = ConstantReader(annotation);
    int? index(String option) => reader.peek(option)?.read('index').intValue;
    final configured = [
      if (!reader.read('schemaName').isNull) 'schemaName',
      if (!reader.read('description').isNull) 'description',
      if (!reader.read('caseStyle').isNull) 'caseStyle',
      if (!reader.read('discriminatorKey').isNull) 'discriminatorKey',
      if (!reader.read('discriminatorValue').isNull) 'discriminatorValue',
      if (index('unknownProperties') != 0) 'unknownProperties',
      if (reader.read('captureField').stringValue != 'additionalProperties')
        'captureField',
      if (!reader.read('schemas').isNull) 'schemas',
    ];
    if (configured.isEmpty) return;
    throw InvalidGenerationSource(
      '${element.name} sets @Schemable options that apply only to classes: '
      '${configured.join(', ')}. Configure a top-level schema in its Ack '
      'expression; describe it with .describe(...).',
      element: element,
    );
  }

  void _registerElement(Element element, _Declaration declaration) {
    _declarationsByElement[element.baseElement] = declaration;
    _declarationsByElement[element] = declaration;
    if (element is TopLevelVariableElement) {
      final getter = element.getter;
      if (getter != null) {
        _declarationsByElement[getter.baseElement] = declaration;
      }
    } else if (element is GetterElement) {
      _declarationsByElement[element.variable.baseElement] = declaration;
    }
  }

  Future<void> _resolve(
    _Declaration declaration, {
    required bool throughLazy,
    required String path,
  }) async {
    switch (graph.stateOf(declaration.id)) {
      case AckResolutionState.resolved:
        return;
      case AckResolutionState.visiting:
        if (throughLazy) return;
        throw InvalidGenerationSource(
          'Ordinary schema alias cycle detected at $path. Recursive model '
          'edges must use named Ack.lazy(...).',
          element: declaration.element,
        );
      case AckResolutionState.unseen:
        break;
    }

    graph.begin(declaration.id);
    final chain = parseSchemaChain(declaration.expression);
    _rejectTransform(chain, path, declaration.element);
    await _rejectObjectShapeChanges(
      declaration.expression,
      path: path,
      context: declaration.element,
    );
    final metadata = await _schemaMetadata(
      declaration.expression,
      path: path,
      context: declaration.element,
    );
    if (metadata.nullable) {
      throw generationError(
        '$path is a nullable root. Generated Ack models are non-nullable.',
        element: declaration.element,
        todo: 'Remove .nullable() from the annotated root schema.',
      );
    }

    final baseName = chain.base?.methodName.name;
    final AckModelNode node;
    if (chain.hasCodec) {
      node = await _valueNode(declaration, path);
    } else if (baseName == 'object') {
      node = await _objectNode(declaration, chain, path);
    } else if (baseName == 'discriminated') {
      node = await _unionNode(declaration, chain, path);
    } else if (chain.reference != null &&
        _localDeclaration(chain.reference!) != null) {
      node = await _aliasNode(declaration, chain.reference!, path);
    } else if (chain.reference != null &&
        _isCrossLibrarySchemable(chain.reference!)) {
      throw InvalidGenerationSource(
        '$path aliases a cross-library '
        '@Schemable schema. '
        'Use the original model directly.',
        element: declaration.element,
      );
    } else {
      const supportedValueRoots = {
        'string',
        'integer',
        'double',
        'number',
        'boolean',
        'list',
        'literal',
        'enumString',
        'enumValues',
        'uri',
        'date',
        'datetime',
        'duration',
        'codec',
        'lazy',
      };
      // Aliased Ack.map() roots are rejected while following the alias.
      if (baseName == 'map') _rejectMapRoot(path, declaration.element);
      if (baseName != null && !supportedValueRoots.contains(baseName)) {
        _rejectUnsupportedRoot(baseName, path, declaration.element);
      }
      node = await _valueNode(declaration, path);
    }
    graph.complete(node);
  }

  Future<AckValueModelNode> _valueNode(
    _Declaration declaration,
    String path,
  ) async {
    final expression = declaration.expression;
    final types = _schemaTypes(expression, path, declaration.element);
    return AckValueModelNode(
      id: declaration.id,
      className: declaration.className,
      boundaryType: types.boundary,
      schemaRuntimeRef: types.runtime,
      runtimeRef: await _runtimeRefForSchema(
        expression,
        path: path,
        context: declaration.element,
        throughLazy: false,
        root: true,
      ),
      description: descriptionFromExpression(expression),
    );
  }

  Future<AckModelNode> _aliasNode(
    _Declaration declaration,
    Expression reference,
    String path,
  ) async {
    final target = _localDeclaration(reference);
    if (target == null) {
      throw InvalidGenerationSource(
        '$path is an unresolvable dynamic schema alias.',
        element: declaration.element,
      );
    }
    await _resolve(
      target,
      throughLazy: false,
      path: '$path -> ${target.id.declarationName}',
    );
    final source = graph.nodeFor(target.id)!;
    if (source is AckObjectModelNode) {
      final additionalProperties = await _additionalProperties(
        declaration.expression,
        path: path,
        context: declaration.element,
      );
      return AckObjectModelNode(
        id: declaration.id,
        className: declaration.className,
        fields: source.fields,
        unknownPropertyPolicy: additionalProperties
            ? AckUnknownPropertyPolicy.capture
            : AckUnknownPropertyPolicy.reject,
        captureFieldName: additionalProperties ? 'additionalProperties' : null,
        constructorParameters: _schemaFirstConstructorParameters(
          source.fields,
          capture: additionalProperties,
        ),
        description: source.description,
      );
    }
    if (source is AckUnionModelNode) {
      throw InvalidGenerationSource(
        '$path aliases a discriminated union. Annotate and use the original '
        'union model directly.',
        element: declaration.element,
      );
    }
    final valueSource = source as AckValueModelNode;
    return AckValueModelNode(
      id: declaration.id,
      className: declaration.className,
      boundaryType: valueSource.boundaryType,
      schemaRuntimeRef: valueSource.schemaRuntimeRef,
      runtimeRef: valueSource.runtimeRef,
      description: valueSource.description,
    );
  }

  Future<AckObjectModelNode> _objectNode(
    _Declaration declaration,
    SchemaChain chain,
    String path,
  ) async {
    _schemaTypes(declaration.expression, path, declaration.element);
    final invocation = chain.base!;
    final arguments = argumentExpressions(invocation.argumentList);
    if (arguments.isEmpty || arguments.first is! SetOrMapLiteral) {
      throw InvalidGenerationSource(
        '$path must use a map literal in Ack.object(...).',
        element: declaration.element,
      );
    }
    final literal = arguments.first as SetOrMapLiteral;
    final additionalProperties = await _additionalProperties(
      declaration.expression,
      path: path,
      context: declaration.element,
    );
    final fields = <AckFieldNode>[];
    final declaredKeys = <String>{};
    final wireKeysByFieldName = <String, String>{};
    for (final entry in literal.elements) {
      if (entry is! MapLiteralEntry || entry.key is! SimpleStringLiteral) {
        throw InvalidGenerationSource(
          '$path object keys must be string literals.',
          element: declaration.element,
        );
      }
      final jsonKey = (entry.key as SimpleStringLiteral).value;
      final fieldPath = '$path.$jsonKey';
      if (ackSchemaFirstWireKeyProblem(jsonKey) case final problem?) {
        throw InvalidGenerationSource(
          '$fieldPath $problem',
          element: declaration.element,
        );
      }
      if (!declaredKeys.add(jsonKey)) {
        throw InvalidGenerationSource(
          '$path.$jsonKey is a duplicate object field. Declare each key once.',
          element: declaration.element,
        );
      }
      final dartName = ackSchemaFirstDartFieldName(jsonKey);
      if (ackSchemaFirstFieldCollision(wireKeysByFieldName, dartName, jsonKey)
          case final collision?) {
        throw InvalidGenerationSource(
          '$path has $collision',
          element: declaration.element,
        );
      }
      final fieldChain = parseSchemaChain(entry.value);
      final fieldMetadata = await _schemaMetadata(
        entry.value,
        path: fieldPath,
        context: declaration.element,
      );
      _rejectTransform(fieldChain, fieldPath, declaration.element);
      if (fieldChain.base?.methodName.name == 'object') {
        throw generationError(
          '$fieldPath uses an anonymous inline Ack.object(...).',
          element: declaration.element,
          todo: 'Extract it to a named @Schemable schema declaration.',
        );
      }
      final runtimeRef = await _runtimeRefForSchema(
        entry.value,
        path: fieldPath,
        context: declaration.element,
        throughLazy: false,
      );
      fields.add(
        AckFieldNode(
          dartName: dartName,
          jsonKey: jsonKey,
          presence: fieldMetadata.presence,
          nullable: fieldMetadata.nullable,
          runtimeRef: runtimeRef,
          description: descriptionFromExpression(entry.value),
        ),
      );
    }
    return AckObjectModelNode(
      id: declaration.id,
      className: declaration.className,
      fields: fields,
      constructorParameters: _schemaFirstConstructorParameters(
        fields,
        capture: additionalProperties,
      ),
      unknownPropertyPolicy: additionalProperties
          ? AckUnknownPropertyPolicy.capture
          : AckUnknownPropertyPolicy.reject,
      captureFieldName: additionalProperties ? 'additionalProperties' : null,
      description: descriptionFromExpression(declaration.expression),
    );
  }

  Future<AckUnionModelNode> _unionNode(
    _Declaration declaration,
    SchemaChain chain,
    String path,
  ) async {
    _schemaTypes(declaration.expression, path, declaration.element);
    String? discriminatorKey;
    SetOrMapLiteral? branchesLiteral;
    for (final argumentNode in chain.base!.argumentList.arguments) {
      final argument = namedArgument(argumentNode);
      if (argument == null) continue;
      switch (argument.name) {
        case 'discriminatorKey':
          final value = argument.expression;
          if (value is SimpleStringLiteral) discriminatorKey = value.value;
        case 'schemas':
          final value = argument.expression;
          if (value is SetOrMapLiteral) branchesLiteral = value;
      }
    }
    if (discriminatorKey == null || branchesLiteral == null) {
      throw InvalidGenerationSource(
        '$path must provide literal discriminatorKey and schemas arguments.',
        element: declaration.element,
      );
    }
    if (ackSchemaFirstWireKeyProblem(discriminatorKey) case final problem?) {
      throw InvalidGenerationSource(
        '$path.$discriminatorKey $problem',
        element: declaration.element,
      );
    }
    final discriminatorName = ackSchemaFirstDiscriminatorName(discriminatorKey);
    final discriminatorProblem = ackSchemaFirstFieldNameProblem(
      discriminatorName,
      capturesExtras: true,
      generatedReferences: {?ackPrefix, declaration.id.declarationName},
    );
    if (discriminatorProblem != null) {
      throw InvalidGenerationSource(
        '$path.$discriminatorKey $discriminatorProblem',
        element: declaration.element,
      );
    }

    final branches = <String, AckSchemaId>{};
    for (final element in branchesLiteral.elements) {
      if (element is! MapLiteralEntry || element.key is! SimpleStringLiteral) {
        throw InvalidGenerationSource(
          '$path discriminated branches must be a string-keyed map literal.',
          element: declaration.element,
        );
      }
      final value = (element.key as SimpleStringLiteral).value;
      if (branches.containsKey(value)) {
        throw InvalidGenerationSource(
          '$path.$value is a duplicate discriminator value. '
          'Declare each value once.',
          element: declaration.element,
        );
      }
      final target = _localDeclaration(element.value);
      if (target == null) {
        throw InvalidGenerationSource(
          '$path.$value is a cross-library or unresolvable discriminated branch. '
          'Reference a same-library object schema annotated with @Schemable().',
          element: declaration.element,
        );
      }
      _validateUnionBranchDiscriminator(target, discriminatorKey, value);
      await _resolve(target, throughLazy: false, path: '$path.$value');
      final branch = graph.nodeFor(target.id);
      if (branch is! AckObjectModelNode) {
        throw InvalidGenerationSource(
          '$path.$value must reference an '
          '@Schemable object schema.',
          element: declaration.element,
        );
      }
      for (final field in branch.fields) {
        if (field.dartName == discriminatorName &&
            field.jsonKey != discriminatorKey) {
          throw InvalidGenerationSource(
            '$path.$value JSON key "${field.jsonKey}" conflicts with the '
            'Dart discriminator getter "$discriminatorName".',
            element: declaration.element,
          );
        }
      }
      if (branch.unionId == declaration.id) {
        throw generationError(
          '$path.$value reuses ${target.id.declarationName} from '
          '$path.${branch.discriminatorValue}. Each generated branch has '
          'one discriminator value.',
          element: declaration.element,
          todo: 'Use a separate @Schemable declaration for each value.',
        );
      }
      if (branch.unionId != null) {
        throw InvalidGenerationSource(
          '${target.id.declarationName} belongs to multiple discriminated unions.',
          element: declaration.element,
        );
      }
      graph.replace(
        AckObjectModelNode(
          id: branch.id,
          className: branch.className,
          fields: branch.fields,
          constructorParameters: branch.constructorParameters,
          unknownPropertyPolicy: branch.unknownPropertyPolicy,
          captureFieldName: branch.captureFieldName,
          unionId: declaration.id,
          discriminatorKey: discriminatorKey,
          discriminatorValue: value,
          description: branch.description,
        ),
      );
      branches[value] = target.id;
    }
    if (branches.isEmpty) {
      throw InvalidGenerationSource(
        '$path must declare at least one discriminated branch.',
        element: declaration.element,
      );
    }
    return AckUnionModelNode(
      id: declaration.id,
      className: declaration.className,
      discriminatorKey: discriminatorKey,
      branches: branches,
      description: descriptionFromExpression(declaration.expression),
    );
  }

  Future<AckInferRef> _runtimeRefForSchema(
    Expression expression, {
    required String path,
    required Element context,
    required bool throughLazy,
    Set<Element> visited = const {},
    int depth = 0,
    String? followedName,
    bool collectionElement = false,
    // A model root, or an unannotated alias that a root follows.
    bool root = false,
  }) async {
    final chain = parseSchemaChain(expression);
    _rejectTransform(chain, path, context);
    await _rejectObjectShapeChanges(expression, path: path, context: context);
    if (collectionElement &&
        (await _schemaMetadata(
          expression,
          path: path,
          context: context,
        )).nullable) {
      throw generationError(
        '$path uses nullable collection elements (${expression.toSource()}). '
        'Ack.list does not support '
        'nullable item schemas.',
        element: context,
        todo:
            'Remove .nullable() from the item schema. Make the list itself '
            'nullable with Ack.list(item).nullable() when needed.',
      );
    }
    if (chain.hasCodec) {
      await _rejectReferencedTransform(
        chain.reference,
        path: path,
        context: context,
      );
      return _schemaTypes(expression, path, context).runtime;
    }
    final baseName = chain.base?.methodName.name;
    switch (baseName) {
      case 'object':
        if (followedName != null) {
          throw InvalidGenerationSource(
            "$path references '$followedName', an Ack.object schema without "
            '@Schemable. Annotate it to generate a model.',
            element: context,
          );
        }
        throw InvalidGenerationSource(
          '$path uses an anonymous inline Ack.object(...).',
          element: context,
        );
      case 'any':
        // A JSON-safe value field, never a model root.
        if (root) _rejectUnsupportedRoot('any', path, context);
        return const AckScalarTypeRef('Object', isJsonValue: true);
      case 'preserveBoundary':
        final arguments = argumentExpressions(chain.base!.argumentList);
        if (arguments.length != 1) {
          _rejectUnsupportedRoot('preserveBoundary', path, context);
        }
        return _jsonBoundaryRef(expression, path: path, context: context);
      case 'anyOf':
        // A JSON value field when every branch is native JSON, like Ack.any(),
        // never a model root.
        if (root) _rejectUnsupportedRoot('anyOf', path, context);
        return _jsonBoundaryRef(
          expression,
          path: path,
          context: context,
          nativeUnionPath: path,
        );
      case 'instance':
        _rejectUnsupportedRoot(baseName, path, context);
      case 'map':
        if (root) _rejectMapRoot(path, context);
        final arguments = argumentExpressions(chain.base!.argumentList);
        if (arguments.isEmpty) {
          throw InvalidGenerationSource(
            '$path has an empty Ack.map().',
            element: context,
          );
        }
        final valueType = await _runtimeRefForSchema(
          arguments.first,
          path: '$path{}',
          context: context,
          throughLazy: throughLazy,
          visited: visited,
          depth: depth,
        );
        // Unlike list items, JSON object values may be null.
        final nullableValue = (await _schemaMetadata(
          arguments.first,
          path: '$path{}',
          context: context,
        )).nullable;
        return AckMapTypeRef(
          nullableValue && valueType is! AckNullableTypeRef
              ? AckNullableTypeRef(valueType)
              : valueType,
        );
      case 'list':
        final arguments = argumentExpressions(chain.base!.argumentList);
        if (arguments.isEmpty) {
          throw InvalidGenerationSource(
            '$path has an empty Ack.list().',
            element: context,
          );
        }
        return AckListTypeRef(
          await _runtimeRefForSchema(
            arguments.first,
            path: '$path[]',
            context: context,
            throughLazy: throughLazy,
            visited: visited,
            depth: depth,
            collectionElement: true,
          ),
        );
      case 'enumValues':
        // A schema can accept Enum while its list contains only one enum
        // type. Keep that concrete type on the generated model.
        final values = argumentExpressions(chain.base!.argumentList)
            .firstOrNull;
        final type = values?.staticType;
        if (type is InterfaceType && type.isDartCoreList) {
          final item = type.typeArguments.single;
          if (item is InterfaceType && item.element is EnumElement) {
            return _typeRef(item, path, context);
          }
        }
        return _schemaTypes(expression, path, context).runtime;
      case 'lazy':
        return _lazyType(chain.base!, path, context);
      case 'discriminated':
        if (followedName != null) {
          throw InvalidGenerationSource(
            "$path references '$followedName', an Ack.discriminated schema "
            'without @Schemable. Annotate it to generate a model.',
            element: context,
          );
        }
        throw InvalidGenerationSource(
          '$path uses an anonymous discriminated union.',
          element: context,
        );
    }

    final reference = chain.reference;
    if (reference != null) {
      final classFirst = resolveClassFirstModelReference(reference, context);
      if (classFirst != null) return classFirst;
      final member = memberElement(reference);
      if (isTypeOwnedSchema(member)) {
        final owner = member!.enclosingElement! as InterfaceElement;
        // A class-first model's own schema may point at a facade generated
        // in this build, so its type is the model rather than the static's.
        if (owner is ClassElement && classFirstFacadeName(owner) != null) {
          return AckExternalTypeRef(
            name: owner.name!,
            importPrefix: visiblePrefixFor(owner, path: path, context: context),
          );
        }
        return _schemaTypes(reference, path, context).runtime;
      }
      final model = await _modelReference(
        reference,
        path: path,
        context: context,
        throughLazy: throughLazy,
      );
      if (model != null) return model;
      if (chain.base == null) {
        final followed = await _followUnannotatedReference(
          reference,
          path: path,
          context: context,
          throughLazy: throughLazy,
          visited: visited,
          depth: depth,
          root: root,
        );
        if (followed != null) {
          if (followed is AckNullableTypeRef &&
              !(await _schemaMetadata(
                expression,
                path: path,
                context: context,
              )).nullable) {
            return followed.inner;
          }
          return followed;
        }
      }
    }

    _rejectUnsupportedSchemaType(expression, path, context);
    if (chain.base == null) {
      _rejectUnsupportedRoot(null, path, context);
    }
    return _schemaTypes(expression, path, context).runtime;
  }

  Future<AckInferRef?> _followUnannotatedReference(
    Expression reference, {
    required String path,
    required Element context,
    required bool throughLazy,
    required Set<Element> visited,
    required int depth,
    required bool root,
  }) async {
    final element = referencedElement(reference);
    if (element == null) return null;
    if (element is! TopLevelVariableElement && element is! GetterElement) {
      return null;
    }
    if (hasSchemable(element)) return null;
    if (depth >= ModelGraphBuilderBase.maxReferenceDepth) {
      throw InvalidGenerationSource(
        '$path exceeds schema reference depth '
        '${ModelGraphBuilderBase.maxReferenceDepth}.',
        element: context,
      );
    }
    final canonical = element.baseElement;
    if (visited.contains(canonical)) {
      throw InvalidGenerationSource(
        "$path follows a cyclic schema reference through '${element.name}'.",
        element: context,
      );
    }
    final declaration = propertyDeclaration(element);
    final owningLibrary = declaration.library;
    if (owningLibrary == null) return null;
    final resolved = await resolvedLibraryFor(owningLibrary);
    final initializer = declarationExpression(resolved, declaration);
    if (initializer == null) {
      throw InvalidGenerationSource(
        "$path references '${element.name}', which has no statically "
        'resolvable initializer.',
        element: context,
      );
    }
    return _runtimeRefForSchema(
      initializer,
      path: '$path(→ ${element.name})',
      context: context,
      throughLazy: throughLazy,
      visited: {...visited, canonical},
      depth: depth + 1,
      followedName: element.name,
      root: root,
    );
  }

  /// Infers a field that holds JSON without inferring opaque codec runtime
  /// values. Reuses the normal source/reference machinery.
  ///
  /// By default this proves an explicit `Ack.preserveBoundary(...)` wire
  /// value, so codecs count by their JSON input side. When [nativeUnionPath]
  /// is set, it instead proves the runtime values of the `Ack.anyOf(...)`
  /// field at that path: codecs, codec factories and model schemas are
  /// rejected, and an explicit `Ack.preserveBoundary(...)` branch is proven as
  /// a wire value again.
  Future<AckInferRef> _jsonBoundaryRef(
    Expression expression, {
    required String path,
    required Element context,
    Set<Element> visited = const {},
    int depth = 0,
    String? nativeUnionPath,
  }) async {
    if (depth >= ModelGraphBuilderBase.maxReferenceDepth) {
      throw InvalidGenerationSource(
        '$path exceeds JSON boundary reference depth.',
        element: context,
      );
    }
    await _rejectObjectShapeChanges(
      expression,
      path: path,
      context: context,
      throughCodecs: true,
    );
    final chain = parseSchemaChain(expression);
    _rejectTransform(chain, path, context);
    if (nativeUnionPath != null && _decodesInChain(expression)) {
      return _unsupportedJsonBoundary(path, context, nativeUnionPath);
    }
    final base = chain.base;
    AckInferRef result;
    switch (base?.methodName.name) {
      case 'string' ||
          'literal' ||
          'enumString' ||
          'integer' ||
          'number' ||
          'double' ||
          'boolean' ||
          'date' ||
          'datetime' ||
          'uri' ||
          'duration' ||
          'enumValues':
        // Native factories own their boundary types; decoded codec types do
        // not belong in a preserved wire field.
        result = _jsonScalarType(base!, path, context);
      case 'any':
        result = const AckScalarTypeRef('Object', isJsonValue: true);
      case 'codec':
        Expression? input;
        for (final node in base!.argumentList.arguments) {
          final argument = namedArgument(node);
          if (argument?.name == 'input') {
            input = argument!.expression;
            break;
          }
        }
        if (input == null) {
          return _unsupportedJsonBoundary(path, context, nativeUnionPath);
        }
        result = await _jsonBoundaryRef(
          input,
          path: '$path.input',
          context: context,
          visited: visited,
          depth: depth + 1,
        );
      case 'lazy':
        final arguments = argumentExpressions(base!.argumentList);
        if (arguments.length < 2 || arguments[1] is! FunctionExpression) {
          return _unsupportedJsonBoundary(path, context, nativeUnionPath);
        }
        final target = functionBodyExpression(
          (arguments[1] as FunctionExpression).body,
        );
        if (target == null) {
          return _unsupportedJsonBoundary(path, context, nativeUnionPath);
        }
        result = await _jsonBoundaryRef(
          target,
          path: '$path.lazy',
          context: context,
          visited: visited,
          depth: depth + 1,
          nativeUnionPath: nativeUnionPath,
        );
      case 'list' || 'map' || 'preserveBoundary':
        final arguments = argumentExpressions(base!.argumentList);
        if (arguments.length != 1) {
          return _unsupportedJsonBoundary(path, context, nativeUnionPath);
        }
        final inner = await _jsonBoundaryRef(
          arguments.single,
          path: '$path[]',
          context: context,
          visited: visited,
          depth: depth + 1,
          // An explicit wire view stores JSON even inside a native union.
          nativeUnionPath: base.methodName.name == 'preserveBoundary'
              ? null
              : nativeUnionPath,
        );
        if (base.methodName.name == 'list') {
          if (inner is AckNullableTypeRef) {
            return _unsupportedJsonBoundary(path, context, nativeUnionPath);
          }
          result = AckListTypeRef(inner);
        } else if (base.methodName.name == 'map') {
          result = AckMapTypeRef(inner);
        } else {
          result = inner;
        }
      case 'object':
        final arguments = argumentExpressions(base!.argumentList);
        if (arguments.firstOrNull case SetOrMapLiteral(:final elements)) {
          for (final entry in elements) {
            if (entry is! MapLiteralEntry) {
              return _unsupportedJsonBoundary(path, context, nativeUnionPath);
            }
            await _jsonBoundaryRef(
              entry.value,
              path: '$path{}',
              context: context,
              visited: visited,
              depth: depth + 1,
              nativeUnionPath: nativeUnionPath,
            );
          }
          result = const AckMapTypeRef(
            AckNullableTypeRef(AckScalarTypeRef('Object', isJsonValue: true)),
          );
        } else {
          return _unsupportedJsonBoundary(path, context, nativeUnionPath);
        }
      case 'anyOf':
        final arguments = argumentExpressions(base!.argumentList);
        if (arguments.firstOrNull case ListLiteral(:final elements)
            when elements.isNotEmpty) {
          for (final (index, branch) in elements.indexed) {
            final branchPath = '$path.anyOf[$index]';
            if (branch is! Expression) {
              return _unsupportedJsonBoundary(
                branchPath,
                context,
                nativeUnionPath,
              );
            }
            final inner = await _jsonBoundaryRef(
              branch,
              path: branchPath,
              context: context,
              visited: visited,
              depth: depth + 1,
              nativeUnionPath: nativeUnionPath,
            );
            // Nullable alternatives require an explicit union .nullable() so
            // the field's storage/constructor nullability remains unambiguous.
            if (inner is AckNullableTypeRef) {
              return _unsupportedJsonBoundary(
                branchPath,
                context,
                nativeUnionPath,
              );
            }
          }
          result = const AckScalarTypeRef('Object', isJsonValue: true);
        } else {
          return _unsupportedJsonBoundary(path, context, nativeUnionPath);
        }
      default:
        final reference = chain.reference;
        final element = reference == null ? null : referencedElement(reference);
        if (element == null ||
            (element is! TopLevelVariableElement &&
                element is! GetterElement) ||
            visited.contains(element.baseElement) ||
            // A model schema's runtime value is its model, not JSON.
            (nativeUnionPath != null && hasSchemable(element))) {
          return _unsupportedJsonBoundary(path, context, nativeUnionPath);
        }
        final target = await resolveReferencedTopLevelExpression(
          element,
          visited: visited,
        );
        if (target == null) {
          return _unsupportedJsonBoundary(path, context, nativeUnionPath);
        }
        result = await _jsonBoundaryRef(
          target.expression,
          path: '$path(→ ${element.name})',
          context: context,
          visited: {...visited, target.declaration.baseElement},
          depth: depth + 1,
          nativeUnionPath: nativeUnionPath,
        );
    }
    // Codec outputs are intentionally ignored here: a wire value stores and
    // validates the original input-side JSON, not decoded runtime objects.
    final metadata = await _schemaMetadata(
      expression,
      path: path,
      context: context,
    );
    // An outer flag can clear an alias's nullable type without changing the
    // nullability of its nested collection values.
    final nonNullable = result is AckNullableTypeRef ? result.inner : result;
    return metadata.nullable ? AckNullableTypeRef(nonNullable) : nonNullable;
  }

  /// Whether a schema in [expression]'s fluent chain decodes JSON into a
  /// runtime object, judged by static type so that extension methods and
  /// wrappers such as `withDefault` cannot hide a codec.
  ///
  /// A node decodes when it is a codec, enum, or instance schema, or when its
  /// `AckSchema<Boundary, Runtime>` view declares a non-JSON runtime type.
  bool _decodesInChain(Expression expression) {
    for (
      Expression? node = expression.unParenthesized;
      node != null;
      node = node is MethodInvocation ? node.target?.unParenthesized : null
    ) {
      final type = node.staticType;
      if (type == null) continue;
      if (_decodingSchemaChecker.isAssignableFromType(type)) return true;
      final runtime = ackSchemaRuntimeType(type);
      if (runtime != null && !_isJsonType(runtime)) return true;
    }
    return false;
  }

  /// Whether [type] holds only JSON: a nullable or non-null `String`, `int`,
  /// `double`, `num`, `bool` or `Object`, `dynamic`, or a `List` or
  /// string-keyed `Map` of JSON.
  bool _isJsonType(DartType type) => switch (type) {
    DynamicType() => true,
    InterfaceType(isDartCoreList: true, :final typeArguments) => _isJsonType(
      typeArguments.single,
    ),
    InterfaceType(isDartCoreMap: true, :final typeArguments) =>
      typeArguments.first.isDartCoreString && _isJsonType(typeArguments.last),
    InterfaceType() =>
      type.isDartCoreString ||
          type.isDartCoreInt ||
          type.isDartCoreDouble ||
          type.isDartCoreNum ||
          type.isDartCoreBool ||
          type.isDartCoreObject,
    _ => false,
  };

  /// The Dart type of a JSON scalar that a wire value keeps as decoded.
  ///
  /// Numeric schemas accept both `1` and `1.0`, and a wire value is never
  /// normalized, so a JSON number stays a `num`.
  AckInferRef _jsonScalarType(
    MethodInvocation base,
    String path,
    Element context,
  ) => switch (_schemaTypes(base, path, context).boundary) {
    AckScalarTypeRef(dartType: 'int' || 'double') => const AckScalarTypeRef(
      'num',
    ),
    final boundary => boundary,
  };

  Never _unsupportedJsonBoundary(
    String path,
    Element context,
    String? nativeUnionPath,
  ) => throw InvalidGenerationSource(
    nativeUnionPath == null
        ? '$path cannot prove a native JSON boundary. Use '
              'Ack.preserveBoundary with statically resolvable JSON schemas; '
              'opaque instance/codec input types and nullable union '
              'alternatives are not inferred.'
        : '$nativeUnionPath Ack.anyOf() branch $path is not native JSON: '
              'it must be a statically resolvable, non-null JSON schema '
              'without codecs or models. Wrap a codec-bearing object branch in '
              'Ack.preserveBoundary(...), use Ack.discriminated(...) for a '
              'model union, and mark the union itself .nullable().',
    element: context,
  );

  Future<AckInferRef> _lazyType(
    MethodInvocation invocation,
    String path,
    Element context,
  ) async {
    final arguments = argumentExpressions(invocation.argumentList);
    if (arguments.length < 2 || arguments.first is! SimpleStringLiteral) {
      throw InvalidGenerationSource(
        '$path must use named Ack.lazy(name, () => schema) recursion.',
        element: context,
      );
    }
    final callback = arguments[1];
    if (callback is! FunctionExpression) {
      throw InvalidGenerationSource(
        '$path Ack.lazy builder must be a closure.',
        element: context,
      );
    }
    final target = functionBodyExpression(callback.body);
    if (target == null) {
      throw InvalidGenerationSource(
        '$path Ack.lazy builder is not statically resolvable.',
        element: context,
      );
    }
    final model = await _modelReference(
      target,
      path: path,
      context: context,
      throughLazy: true,
    );
    if (model == null) {
      throw InvalidGenerationSource(
        '$path Ack.lazy must resolve to a named @Schemable '
        'schema.',
        element: context,
      );
    }
    return model;
  }

  Future<AckModelTypeRef?> _modelReference(
    Expression expression, {
    required String path,
    required Element context,
    required bool throughLazy,
  }) async {
    final element = referencedElement(expression);
    if (element == null) return null;
    final local = _declarationsByElement[element.baseElement];
    if (local != null) {
      await _resolve(local, throughLazy: throughLazy, path: path);
      final runtime = _schemaTypes(
        local.expression,
        path,
        local.element,
      ).runtime;
      return AckModelTypeRef(
        schemaId: local.id,
        className: local.className,
        runtimeRef: runtime,
      );
    }
    if (!hasSchemable(element)) return null;
    final declaration = propertyDeclaration(element);
    final name = declaration.name;
    final owningLibrary = declaration.library;
    if (name == null || owningLibrary == null) return null;
    final className = _className(
      name,
      schemableCustomName(declaration),
      declaration,
    );
    final prefix = expressionPrefix(expression);
    _validateGeneratedModelImport(
      declaration,
      className,
      prefix: prefix,
      path: path,
      context: context,
    );
    return AckModelTypeRef(
      schemaId: AckSchemaId(
        libraryUri: owningLibrary.uri,
        declarationName: name,
      ),
      className: className,
      runtimeRef: _schemaTypes(expression, path, context).runtime,
      importPrefix: prefix,
    );
  }

  void _validateGeneratedModelImport(
    Element declaration,
    String className, {
    required String? prefix,
    required String path,
    required Element context,
  }) {
    final declarationName = declaration.name;
    if (declarationName == null) return;
    final visibility = checkCompanionVisibility(
      declaration,
      className,
      prefix: prefix,
    );
    if (visibility.declarationVisible && visibility.companionVisible) return;
    if (visibility.declarationVisible) {
      throw InvalidGenerationSource(
        '$path resolves to generated model "$className", which is hidden by '
        'an import combinator or an upstream export combinator. Expose both '
        '$declarationName and $className through the full import route.',
        element: context,
      );
    }
  }

  _SchemaTypes _schemaTypes(
    Expression expression,
    String path,
    Element context,
  ) {
    final type = expression.staticType;
    if (type is! InterfaceType) {
      throw InvalidGenerationSource(
        '$path has no resolvable AckSchema<Boundary, Runtime> type.',
        element: context,
      );
    }
    final ackInfer = ackSchemaTypeArguments(type);
    if (ackInfer == null) {
      throw InvalidGenerationSource(
        '$path does not resolve to AckSchema<Boundary, Runtime>.',
        element: context,
      );
    }
    return (
      boundary: _typeRef(ackInfer.boundary, path, context),
      runtime: _typeRef(ackInfer.runtime, path, context),
    );
  }

  AckInferRef _typeRef(DartType type, String path, Element context) =>
      inferTypeRef(type, path: path, context: context);

  _Declaration? _localDeclaration(Expression expression) {
    final element = referencedElement(expression);
    return element == null ? null : _declarationsByElement[element.baseElement];
  }

  bool _isCrossLibrarySchemable(Expression expression) {
    final element = referencedElement(expression);
    if (element == null) return false;
    if (_declarationsByElement[element.baseElement] != null) return false;
    return hasSchemable(element);
  }

  List<AckConstructorParameter> _schemaFirstConstructorParameters(
    List<AckFieldNode> fields, {
    required bool capture,
  }) {
    return [
      for (final field in fields)
        AckConstructorParameter(
          name: field.dartName,
          kind: AckConstructorParameterKind.named,
          fieldName: field.dartName,
          typeRef: field.runtimeRef,
          defaultExpression: field.defaultExpression,
        ),
      if (capture)
        const AckConstructorParameter(
          name: 'additionalProperties',
          kind: AckConstructorParameterKind.named,
          fieldName: 'additionalProperties',
          typeRef: AckMapTypeRef(
            AckNullableTypeRef(AckScalarTypeRef('Object')),
          ),
          defaultExpression: 'const {}',
        ),
    ];
  }

  String _className(
    String declarationName,
    String? customName,
    Element element,
  ) {
    if (customName != null) {
      if (customName.trim() != customName ||
          !RegExp(r'^[A-Z][A-Za-z0-9]*$').hasMatch(customName)) {
        throw InvalidGenerationSource(
          'Invalid @Schemable name "$customName". Names must '
          'be unchanged UpperCamelCase identifiers.',
          element: element,
        );
      }
      return ackInferModelClassName(declarationName, override: customName);
    }
    var stem = declarationName;
    if (stem.endsWith('Schema')) {
      stem = stem.substring(0, stem.length - 'Schema'.length);
    }
    if (stem.isEmpty || !RegExp(r'^[A-Za-z][A-Za-z0-9]*$').hasMatch(stem)) {
      throw InvalidGenerationSource(
        'Cannot derive an UpperCamelCase model name from "$declarationName".',
        element: element,
      );
    }
    return ackInferModelClassName(declarationName);
  }

  void _validateClassNames() {
    final generated = <String>{};
    final localNames = localDeclarationNames();
    for (final declaration in _declarationsById.values) {
      final name = declaration.className;
      if (!generated.add(name)) {
        throw InvalidGenerationSource(
          'Multiple @Schemable declarations '
          'generate "$name".',
          element: declaration.element,
        );
      }
      if (localNames.contains(name)) {
        throw InvalidGenerationSource(
          'Generated class "$name" conflicts with a local declaration.',
          element: declaration.element,
        );
      }
      final visible = library.element.firstFragment.scope.lookup(name).getter;
      if (visible != null) {
        throw InvalidGenerationSource(
          'Generated class "$name" conflicts with a visible unprefixed import.',
          element: declaration.element,
        );
      }
    }
  }

  void _validateGeneratedNames() {
    final localNames = localDeclarationNames();
    for (final node in graph.nodes) {
      final declaration = _declarationsById[node.id];
      if (declaration == null) continue;

      final unionId = node is AckObjectModelNode ? node.unionId : null;
      final references = {
        ?ackPrefix,
        (unionId ?? node.id).declarationName,
        if (node is AckObjectModelNode)
          for (final field in node.fields) ..._typeReferences(field.runtimeRef),
      };

      void checkMember(
        String key,
        String name, {
        required bool capturesExtras,
      }) {
        final problem = ackSchemaFirstFieldNameProblem(
          name,
          capturesExtras: capturesExtras,
          generatedReferences: references,
        );
        if (problem != null) {
          throw InvalidGenerationSource(
            '${node.id.declarationName}.$key $problem',
            element: declaration.element,
          );
        }
        if (name != node.className) return;
        throw InvalidGenerationSource(
          '${node.id.declarationName}.$name conflicts with the generated '
          'class name "${node.className}".',
          element: declaration.element,
        );
      }

      if (node is AckUnionModelNode) {
        checkMember(
          node.discriminatorKey,
          ackSchemaFirstDiscriminatorName(node.discriminatorKey),
          capturesExtras: true,
        );
        continue;
      }
      if (node is AckObjectModelNode) {
        for (final field in node.fields) {
          checkMember(
            field.jsonKey,
            field.dartName,
            capturesExtras: node.additionalProperties,
          );
        }
        if (node.discriminatorKey case final discriminator?) {
          checkMember(
            discriminator,
            ackSchemaFirstDiscriminatorName(discriminator),
            capturesExtras: true,
          );
        }
      }
      validateCopyWithHelperNames(
        className: node.className,
        needsCopyWithSentinel:
            node is AckObjectModelNode &&
            node.fields.any(
              (field) =>
                  field.jsonKey != node.discriminatorKey &&
                  (field.nullable || !field.isRequired),
            ),
        element: declaration.element,
        localNames: localNames,
      );
    }
  }

  Iterable<String> _typeReferences(AckInferRef type) sync* {
    switch (type) {
      case AckExternalTypeRef(
        :final name,
        :final importPrefix,
        :final typeArguments,
      ):
        yield importPrefix ?? name;
        for (final argument in typeArguments) {
          yield* _typeReferences(argument);
        }
      case AckModelTypeRef(
        :final className,
        :final importPrefix,
        :final runtimeRef,
      ):
        yield importPrefix ?? className;
        yield* _typeReferences(runtimeRef);
      case AckListTypeRef(:final elementType) ||
          AckSetTypeRef(:final elementType):
        yield* _typeReferences(elementType);
      case AckMapTypeRef(:final valueType) ||
          AckJsonMaybeTypeRef(:final valueType):
        yield* _typeReferences(valueType);
      case AckNullableTypeRef(:final inner):
        yield* _typeReferences(inner);
      case AckScalarTypeRef():
        break;
    }
  }

  void _validateUnionBranchDiscriminator(
    _Declaration branch,
    String discriminatorKey,
    String discriminatorValue,
  ) {
    final chain = parseSchemaChain(branch.expression);
    final object = chain.base;
    if (object?.methodName.name != 'object') return;
    final arguments = argumentExpressions(object!.argumentList);
    if (arguments.firstOrNull case SetOrMapLiteral(:final elements)) {
      for (final entry in elements.whereType<MapLiteralEntry>()) {
        final key = entry.key;
        if (key is! SimpleStringLiteral || key.value != discriminatorKey) {
          continue;
        }
        if (_matchesDiscriminator(entry.value, discriminatorValue)) return;
        throw InvalidGenerationSource(
          '${branch.id.declarationName}.$discriminatorKey must be an exact '
          'literal or enum containing "$discriminatorValue".',
          element: branch.element,
        );
      }
    }
  }

  bool _matchesDiscriminator(Expression expression, String expected) {
    final chain = parseSchemaChain(expression);
    final base = chain.base;
    if (base == null || !identical(base, expression)) return false;
    final arguments = argumentExpressions(base.argumentList);
    return switch (base.methodName.name) {
      'literal' =>
        arguments.firstOrNull is SimpleStringLiteral &&
            (arguments.first as SimpleStringLiteral).value == expected,
      'enumString' =>
        arguments.firstOrNull is ListLiteral &&
            (arguments.first as ListLiteral).elements.any(
              (element) =>
                  element is SimpleStringLiteral && element.value == expected,
            ),
      _ => false,
    };
  }

  void _rejectUnsupportedSchemaType(
    Expression expression,
    String path,
    Element element,
  ) {
    final type = expression.staticType;
    if (type == null) return;
    if (_anyOfSchemaChecker.isAssignableFromType(type)) {
      _rejectUnsupportedRoot('anyOf', path, element);
    }
    if (_instanceSchemaChecker.isAssignableFromType(type)) {
      _rejectUnsupportedRoot('instance', path, element);
    }
  }

  void _rejectTransform(SchemaChain chain, String path, Element element) {
    if (!chain.hasTransform) return;
    throw InvalidGenerationSource(
      '$path uses one-way .transform(). Migrate this path to .codec() with an encoder.',
      element: element,
    );
  }

  Future<void> _rejectReferencedTransform(
    Expression? reference, {
    required String path,
    required Element context,
    Set<Element> visited = const {},
  }) async {
    if (reference == null) return;
    final directExpression = reference.unParenthesized;
    final directChain = parseSchemaChain(directExpression);
    _rejectTransform(directChain, path, context);

    final referenced = referencedElement(
      directChain.reference ?? directExpression,
    );
    final target = await resolveReferencedTopLevelExpression(
      referenced,
      visited: visited,
    );
    if (target == null) return;

    final referencePath = '$path(→ ${target.declaration.name})';
    final chain = parseSchemaChain(target.expression);
    _rejectTransform(chain, referencePath, context);
    await _rejectReferencedTransform(
      chain.reference,
      path: referencePath,
      context: context,
      visited: {...visited, target.declaration.baseElement},
    );
  }

  Never _rejectUnsupportedRoot(String? name, String path, Element element) {
    if (name == null) {
      throw generationError(
        '$path uses an unresolvable dynamic schema factory. The generator '
        'reads a schema from an Ack.* call chain, from a top-level variable '
        'or getter that holds one, or from a static `schema` member, and not '
        'from another expression such as a function call, a conditional, a '
        'cascade or a cast.',
        element: element,
        todo:
            'Write the Ack.* call chain in its place, or move it to a '
            'top-level variable or getter and refer to that.',
      );
    }
    final label = switch (name) {
      'any' => 'Ack.any()',
      'anyOf' => 'Ack.anyOf()',
      'instance' => 'bare Ack.instance<T>()',
      _ => 'Ack.$name()',
    };
    throw InvalidGenerationSource(
      '$path uses unsupported $label; it cannot provide a static model shape.',
      element: element,
    );
  }

  Never _rejectMapRoot(String path, Element element) => throw generationError(
    '$path uses an Ack.map() root. Generated models need an object or '
    'value root.',
    element: element,
    todo: 'Use Ack.map(...) as a field of an Ack.object(...) model.',
  );

  Future<void> _rejectObjectShapeChanges(
    Expression expression, {
    required String path,
    required Element context,
    Set<Element> visited = const {},
    bool throughCodecs = false,
  }) async {
    Expression? current = expression.unParenthesized;
    while (current is MethodInvocation) {
      final name = current.methodName.name;
      // Runtime models can stop at a value codec. Boundary inference still
      // needs to prove the input shape underneath that codec.
      if (name == 'codec' && !throughCodecs) return;
      if (const {'extend', 'partial', 'merge', 'pick', 'omit'}.contains(name) ||
          (name == 'copyWith' &&
              current.argumentList.arguments.any(
                (argument) => const {
                  'properties',
                  'schemas',
                  'discriminatorKey',
                }.contains(namedArgument(argument)?.name),
              ))) {
        throw InvalidGenerationSource(
          '$path uses .$name(...), which changes the object shape and cannot '
          'be modeled statically. Declare the final shape in literal '
          'Ack.object({...}) or Ack.discriminated(...) arguments instead.',
          element: context,
        );
      }
      if (isAckTarget(current.target)) return;
      if (current.methodName.element is TopLevelFunctionElement ||
          isTypeOwnedSchema(current.methodName.element)) {
        break;
      }
      current = current.target?.unParenthesized;
    }
    if (current == null) return;
    final target = await resolveReferencedTopLevelExpression(
      memberElement(current) ?? referencedElement(current),
      visited: visited,
    );
    if (target == null) return;
    await _rejectObjectShapeChanges(
      target.expression,
      path: '$path(→ ${target.declaration.name})',
      context: context,
      visited: {...visited, target.declaration.baseElement},
      throughCodecs: throughCodecs,
    );
  }

  Future<bool> _additionalProperties(
    Expression expression, {
    required String path,
    required Element context,
    Set<Element> visited = const {},
  }) async {
    Expression? current = expression.unParenthesized;
    while (current is MethodInvocation) {
      final name = current.methodName.name;
      // The outermost policy wins; an earlier dynamic value is irrelevant
      // when strict() or passthrough() replaces it.
      if (name == 'strict') return false;
      if (name == 'passthrough') return true;
      if (name == 'object' || name == 'copyWith') {
        for (final argument in current.argumentList.arguments) {
          final entry = namedArgument(argument);
          if (entry?.name != 'additionalProperties') continue;
          if (entry!.expression.unParenthesized is NullLiteral &&
              name == 'copyWith') {
            continue;
          }
          final value = constantBool(entry.expression);
          if (value != null) return value;
          throw InvalidGenerationSource(
            '$path additionalProperties must be a bool literal or const '
            'variable reference.',
            element: context,
          );
        }
      }
      if (isAckTarget(current.target)) return false;
      current = current.target?.unParenthesized;
    }
    if (current == null) return false;
    final referenced = referencedElement(current);
    final target = await resolveReferencedTopLevelExpression(
      referenced,
      visited: visited,
    );
    if (target == null) return false;
    return _additionalProperties(
      target.expression,
      path: path,
      context: context,
      visited: {...visited, target.declaration.baseElement},
    );
  }

  Future<_SchemaMetadata> _schemaMetadata(
    Expression expression, {
    required String path,
    required Element context,
    Set<Element> visited = const {},
  }) async {
    if (expression is ParenthesizedExpression) {
      return _schemaMetadata(
        expression.expression,
        path: path,
        context: context,
        visited: visited,
      );
    }
    if (expression is MethodInvocation) {
      final name = expression.methodName.name;
      final arguments = expression.argumentList.arguments;
      Expression? named(String key) {
        for (final argument in arguments) {
          final entry = namedArgument(argument);
          if (entry?.name == key) return entry!.expression;
        }
        return null;
      }

      bool flag(Expression value, String option) {
        final resolved = constantBool(value);
        if (resolved != null) return resolved;
        throw InvalidGenerationSource(
          '$path $option must be a bool literal or const variable reference.',
          element: context,
        );
      }

      if (isAckTarget(expression.target)) {
        final input = name == 'codec'
            ? named('input')
            : name == 'preserveBoundary'
            ? argumentExpressions(expression.argumentList).firstOrNull
            : null;
        if (input != null) {
          return (await _schemaMetadata(
            input,
            path: path,
            context: context,
            visited: visited,
          )).wrapped;
        }
        // Factories, including Ack.lazy, start with their own unset flags.
        return const _SchemaMetadata();
      }

      final target = expression.target;
      if (target != null && !isTypeOwnedSchema(expression.methodName.element)) {
        final inner = await _schemaMetadata(
          target,
          path: path,
          context: context,
          visited: visited,
        );
        switch (name) {
          case 'nullable':
            final value = named('value');
            return inner.copyWith(
              nullable: value == null ? true : flag(value, 'nullable value'),
            );
          case 'optional':
            final value = named('value');
            return inner.copyWith(
              optional: value == null ? true : flag(value, 'optional value'),
            );
          case 'withDefault':
            return _SchemaMetadata(
              optional: inner.optional,
              nullable: inner.nullable,
              defaulted: true,
              innerOptional: inner.optional,
              innerNullable: inner.nullable,
            );
          case 'codec' || 'transform':
            return inner.wrapped;
          case 'copyWith' || 'withRuntimeConfig' || 'extend':
            final nullable = named('isNullable');
            final optional = named('isOptional');
            return inner.copyWith(
              nullable:
                  nullable == null || nullable.unParenthesized is NullLiteral
                  ? null
                  : flag(nullable, '$name isNullable'),
              optional:
                  optional == null || optional.unParenthesized is NullLiteral
                  ? null
                  : flag(optional, '$name isOptional'),
            );
          default:
            return inner;
        }
      }
    }

    final element = memberElement(expression) ?? referencedElement(expression);
    final declaration = element == null ? null : propertyDeclaration(element);
    if (declaration == null ||
        visited.contains(declaration.baseElement) ||
        visited.length >= ModelGraphBuilderBase.maxReferenceDepth) {
      // Shape/type resolution owns cycle and depth diagnostics. Do not hide
      // its actionable alias trace while resolving only metadata.
      return const _SchemaMetadata();
    }
    final owningLibrary = declaration.library;
    if (owningLibrary == null) return const _SchemaMetadata();
    final initializer = declarationExpression(
      await resolvedLibraryFor(owningLibrary),
      declaration,
    );
    if (initializer == null) return const _SchemaMetadata();
    return _schemaMetadata(
      initializer,
      path: path,
      context: context,
      visited: {...visited, declaration.baseElement},
    );
  }
}

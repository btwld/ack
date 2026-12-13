part of 'schema.dart';

/// An identity boundary/runtime schema compiled by `Ack.fromJsonSchema`.
///
/// It uses JSON semantics rather than Dart factory defaults: property presence
/// is independent of nullability, integers include integral doubles, and
/// type-specific keywords do not themselves require that type. Parsing returns
/// a detached, recursively unmodifiable JSON value; encoding preserves it.
@immutable
@internal
final class ImportedJsonSchema extends AckSchema<Object, Object>
    with FluentSchema<Object, Object, ImportedJsonSchema> {
  factory ImportedJsonSchema.fromDocument(
    Object document, {
    Uri? baseUri,
    Map<Uri, Object> documents = const {},
    bool assertFormats = false,
    String Function(String value)? unicodeNormalizer,
  }) {
    final compiler = _JsonSchemaCompiler(assertFormats: assertFormats);
    final base = baseUri ?? Uri.parse('ack-import:///root.json');
    final root = compiler.addDocument(document, base);
    final externalRoots = <_ImportedNode>[];
    late final seenRoots = HashSet<_ImportedNode>.identity();
    for (final entry in documents.entries) {
      final node = compiler.addDocument(
        entry.value,
        base.resolveUri(entry.key),
      );
      if (!identical(node, root) && seenRoots.add(node)) {
        externalRoots.add(node);
      }
    }
    compiler._addStandardMetaSchemas();
    compiler.compile(root);
    if (compiler.diagnostics.isNotEmpty) {
      throw JsonSchemaImportException._(compiler.diagnostics);
    }
    final indexedNodes = compiler.locations.values.toList(growable: false);
    if (unicodeNormalizer != null) {
      for (final node in indexedNodes) {
        node.unicodeNormalizer = unicodeNormalizer;
      }
    }
    return ImportedJsonSchema._(
      root,
      externalRoots: externalRoots,
      indexedNodes: indexedNodes,
      assertFormats: assertFormats,
      unicodeNormalizer: unicodeNormalizer,
    );
  }

  ImportedJsonSchema._(
    this._root, {
    required this._externalRoots,
    required this._indexedNodes,
    required this.assertFormats,
    this.unicodeNormalizer,
    bool? isNullable,
    super.isOptional,
    String? description,
    super.constraints,
    super.refinements,
  }) : super(
         isNullable: isNullable ?? _checkImportedNode(_root, null) == null,
         description: description ?? _root.keywords['description'] as String?,
       );

  final _ImportedNode _root;
  final List<_ImportedNode> _externalRoots;
  final List<_ImportedNode> _indexedNodes;
  final bool assertFormats;

  /// The Unicode NFKC normalizer used by IDNA format checks, if any.
  ///
  /// It is runtime configuration: JSON Schema export does not carry it.
  final String Function(String value)? unicodeNormalizer;

  Object get rawSchema => _root.source;

  static final _assertionDialect = Uri.parse(
    'urn:ack:json-schema:2020-12:format-assertion',
  );

  /// Lowers the import to Draft-7 `definitions` / `$ref` for
  /// `toJsonSchemaDraft7()`.
  @internal
  Map<String, Map<String, Object?>> exportDefinitions(String prefix) {
    final names = <_ImportedNode, String>{};
    final refs = <_ImportedNode, String>{};
    void visit(_ImportedNode node) {
      if (names.containsKey(node)) return;
      final name = '$prefix${names.length}';
      names[node] = name;
      refs[node] = '#/definitions/${escapeJsonPointerToken(name)}';
      for (final child in node.dependencies) {
        visit(child);
      }
    }

    visit(_root);
    return {
      for (final entry in names.entries)
        entry.value: entry.key.renderDraft7(
          (node) => refs[node]!,
          rootDocumentUri: _root.documentUri,
        ),
    };
  }

  /// Exports the original resources with 2020-12 identity and reference
  /// semantics intact. Supplied documents are embedded as distinct resources.
  @internal
  Map<String, Object?> export2020Document({
    required int importIndex,
    bool includeFluentNullability = true,
    void Function(Map<String, Object?>)? onSchema,
  }) {
    late final dialectResources = <Uri, _ImportedNode>{
      for (final node in _indexedNodes)
        if (identical(node, node.resourceRoot)) node.baseUri: node,
      for (final node in _indexedNodes)
        if (node._location.parent == null) node.documentUri: node,
    };
    final customAssertionDialects =
        <Uri, ({Uri id, Map<String, Object?> vocabulary})>{};

    Uri? assertionDialectFor(_ImportedNode node) {
      if (!assertFormats) return null;
      if (node.dialectUri == _JsonSchemaCompiler.standardDialect ||
          _JsonSchemaCompiler.draft7Dialects.contains(node.dialectUri)) {
        return _assertionDialect;
      }
      final dialect = dialectResources[node.dialectUri]!;
      final vocabulary =
          (dialect.source as Map<String, Object?>)[r'$vocabulary']!
              as Map<String, Object?>;
      if (vocabulary.containsKey(
        _JsonSchemaCompiler.formatAssertionVocabularyUri,
      )) {
        return null;
      }
      return customAssertionDialects.putIfAbsent(dialect.baseUri, () {
        final token = base64Url
            .encode(utf8.encode(dialect.baseUri.toString()))
            .replaceAll('=', '');
        return (
          id: Uri.parse('$_assertionDialect:$token'),
          vocabulary: {
            ...vocabulary,
            _JsonSchemaCompiler.formatAssertionVocabularyUri: true,
          },
        );
      }).id;
    }

    final aliases = <Uri, Uri>{
      if (_root.documentUri != _root.baseUri) _root.documentUri: _root.baseUri,
      for (final node in _externalRoots)
        if (node.documentUri != node.baseUri) node.documentUri: node.baseUri,
    };
    const referenceKeywords = [r'$ref', r'$dynamicRef', r'$schema'];
    void rewriteAliases(Map<String, Object?> exported, Uri base) {
      for (final keyword in referenceKeywords) {
        final value = exported[keyword];
        if (value is! String) continue;
        final Uri resolved;
        try {
          resolved = base.resolve(value);
        } on FormatException {
          // Unreachable malformed references stay unchanged.
          continue;
        }
        // Preserve the encoded fragment when replacing the retrieval URI.
        if (aliases[resolved.removeFragment()] case final canonical?) {
          exported[keyword] = canonical
              .replace(
                fragment: resolved.hasFragment ? resolved.fragment : null,
              )
              .toString();
        }
      }
    }

    // The importer snapshots each occurrence separately, even for a reused
    // map. Reserve the output maps by identity so each edit reaches its own
    // scope without walking a JSON Pointer back down from the document root.
    final indexedCopies = HashMap<Object, Map<String, Object?>>.identity();
    final edits = <Uri, List<_ImportedNode>>{
      _root.documentUri: [],
      for (final node in _externalRoots) node.documentUri: [],
    };
    for (final node in _indexedNodes) {
      final source = node.source;
      if (source is! Map<String, Object?>) continue;
      final pending = edits[node.documentUri];
      if (pending == null) continue; // Offline meta-schema fallback.
      indexedCopies[source] = <String, Object?>{};
      // Preserve compiler order for generated assertion dialect names.
      if ((assertFormats && source.containsKey(r'$schema')) ||
          (aliases.isNotEmpty && referenceKeywords.any(source.containsKey))) {
        pending.add(node);
      }
    }

    Object? copyJson(Object? value) {
      if (value is List) return value.map(copyJson).toList();
      if (value is! Map<String, Object?>) return value;
      final indexed = indexedCopies[value];
      final copy = indexed ?? <String, Object?>{};
      for (final entry in value.entries) {
        copy[entry.key] = copyJson(entry.value);
      }
      if (indexed != null) onSchema?.call(copy);
      return copy;
    }

    Map<String, Object?> resource(_ImportedNode node, {Uri? syntheticId}) {
      final source = copyJson(node.source);
      for (final indexed in edits[node.documentUri]!) {
        final exported = indexedCopies[indexed.source]!;
        if (assertFormats && exported.containsKey(r'$schema')) {
          if (assertionDialectFor(indexed) case final dialect?) {
            exported[r'$schema'] = dialect.toString();
          }
        }
        if (aliases.isNotEmpty) rewriteAliases(exported, indexed.baseUri);
      }
      final exportedResource = <String, Object?>{
        if (source is Map<String, Object?>) ...source,
        r'$id': (syntheticId ?? node.baseUri).toString(),
        if (assertionDialectFor(node) case final dialect?)
          r'$schema': dialect.toString(),
        if (source is bool) 'allOf': [source],
      };
      onSchema?.call(exportedResource);
      return exportedResource;
    }

    final syntheticId =
        _root.documentUri.toString() == 'ack-import:///root.json' &&
            !(_root.source is Map<String, Object?> &&
                (_root.source as Map<String, Object?>).containsKey(r'$id'))
        ? Uri.parse('ack-import:///root-$importIndex.json')
        : null;
    final root = resource(_root, syntheticId: syntheticId);
    root.putIfAbsent(
      r'$schema',
      () => _JsonSchemaCompiler.standardDialect.toString(),
    );
    if (_externalRoots.isNotEmpty || assertFormats) {
      final definitions = <String, Object?>{
        ...?root[r'$defs'] as Map<String, Object?>?,
      };
      var index = 0;
      for (final external in _externalRoots) {
        while (definitions.containsKey('_ack_document_$index')) {
          index++;
        }
        final name = '_ack_document_${index++}';
        definitions[name] = resource(external);
      }
      if (assertFormats) {
        var name = '_ack_format_assertion_dialect';
        while (definitions.containsKey(name)) {
          name = '${name}_';
        }
        final standardAssertionDialect = <String, Object?>{
          r'$id': _assertionDialect.toString(),
          r'$schema': _JsonSchemaCompiler.standardDialect.toString(),
          r'$vocabulary': {
            for (final uri in _JsonSchemaCompiler.knownVocabularies) uri: true,
          },
          r'$dynamicAnchor': 'meta',
          'allOf': [
            for (final name in [
              'core',
              'applicator',
              'unevaluated',
              'validation',
              'meta-data',
              'format-annotation',
              'format-assertion',
              'content',
            ])
              {r'$ref': 'https://json-schema.org/draft/2020-12/meta/$name'},
          ],
        };
        onSchema?.call(standardAssertionDialect);
        definitions[name] = standardAssertionDialect;
        var customIndex = 0;
        for (final entry in customAssertionDialects.entries) {
          var name = '_ack_format_assertion_custom_${customIndex++}';
          while (definitions.containsKey(name)) {
            name = '${name}_';
          }
          // Dialect vocabularies are not inherited through $ref. Repeat the
          // original map, adding only the requested format assertion, while
          // retaining the original meta-schema's constraints and identity.
          final customAssertionDialect = <String, Object?>{
            r'$id': entry.value.id.toString(),
            r'$schema': _JsonSchemaCompiler.standardDialect.toString(),
            r'$vocabulary': entry.value.vocabulary,
            r'$dynamicAnchor': 'meta',
            'allOf': [
              {r'$ref': entry.key.toString()},
            ],
          };
          onSchema?.call(customAssertionDialect);
          definitions[name] = customAssertionDialect;
        }
      }
      root[r'$defs'] = definitions;
    }
    if (includeFluentNullability && !isNullable && sourceAllowsNull) {
      root['allOf'] = [
        ...?root['allOf'] as List<Object?>?,
        const {
          'not': {'type': 'null'},
        },
      ];
    }
    return root;
  }

  /// Whether the source document itself accepts `null`, before fluent
  /// nullability overrides are applied.
  @internal
  bool get sourceAllowsNull => _checkImportedNode(_root, null) == null;

  /// Whether generated applicator/validation assertions need an outer dialect.
  @internal
  bool get needsStandardAssertionEnvelope =>
      !_root.applicatorVocabulary || !_root.validationVocabulary;

  @override
  @protected
  SchemaResult<Object> validateRuntimeWithContext(
    Object? value,
    SchemaContext context,
  ) => _processInstance(value, context, copy: false);

  @override
  @protected
  SchemaResult<Object> parseWithContext(Object? value, SchemaContext context) =>
      _processInstance(value, context, copy: true);

  SchemaResult<Object> _processInstance(
    Object? value,
    SchemaContext context, {
    required bool copy,
  }) {
    final nullResult = handleNullInput(value, context);
    if (nullResult != null) return nullResult;
    final checked = _checkJsonCollections(
      value!,
      context,
      copy: copy,
      invalidMessage: 'Expected an acyclic JSON value with finite numbers.',
    );
    if (checked.isFail) return checked;
    return _validateImportJson(checked.getOrThrow()!, context);
  }

  SchemaResult<Object> _validateImportJson(
    Object value,
    SchemaContext context,
  ) {
    final violation = _checkImportedNode(_root, value);
    if (violation != null) {
      var errorContext = context;
      for (final (index, segment) in violation.path.indexed) {
        final childValue = switch (errorContext.value) {
          final Map parent => parent[segment],
          final List parent => parent[int.parse(segment)],
          _ => null,
        };
        errorContext = errorContext.createChild(
          name: segment,
          schema: this,
          value: index == violation.path.length - 1
              ? violation.invalidPropertyName ?? childValue
              : childValue,
          pathSegment: segment,
        );
      }
      return SchemaResult.fail(
        JsonSchemaValidationError._(
          message: violation.message,
          context: errorContext,
          keyword: violation.keyword,
          documentUri: violation.node.documentUri,
          pointer: _keywordPointer(violation.node, violation.keyword),
          keywordLocation: [
            ...violation.evaluationPath,
            if (violation.keyword.isNotEmpty) violation.keyword,
          ].map((token) => '/${escapeJsonPointerToken(token)}').join(),
        ),
      );
    }
    return applyConstraintsAndRefinements(value, context);
  }

  @override
  ImportedJsonSchema copyWith({
    bool? isNullable,
    bool? isOptional,
    String? description,
    List<Constraint<Object>>? constraints,
    List<Refinement<Object>>? refinements,
  }) => ImportedJsonSchema._(
    _root,
    externalRoots: _externalRoots,
    indexedNodes: _indexedNodes,
    assertFormats: assertFormats,
    unicodeNormalizer: unicodeNormalizer,
    isNullable: isNullable ?? this.isNullable,
    isOptional: isOptional ?? this.isOptional,
    description: description ?? this.description,
    constraints: _constraintsForCopy(constraints),
    refinements: refinements ?? this.refinements,
  );

  @override
  SchemaType get schemaType => SchemaType.any;

  Map<Uri, Object> get _externalDocuments => {
    for (final node in _externalRoots) node.documentUri: node.source,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ImportedJsonSchema) return false;

    return baseFieldsEqual(other) &&
        assertFormats == other.assertFormats &&
        unicodeNormalizer == other.unicodeNormalizer &&
        _root.documentUri == other._root.documentUri &&
        deepEquals(rawSchema, other.rawSchema) &&
        deepEquals(_externalDocuments, other._externalDocuments);
  }

  @override
  int get hashCode => Object.hash(
    baseFieldsHashCode,
    assertFormats,
    unicodeNormalizer,
    _root.documentUri,
    deepHashCode(rawSchema),
    deepHashCode(_externalDocuments),
  );
}

final class _ImportViolation {
  const _ImportViolation(
    this.node,
    this.keyword, {
    this.path = const [],
    this.evaluationPath = const [],
    this.invalidPropertyName,
  });
  final _ImportedNode node;

  /// Empty when [node] is the boolean schema `false`.
  final String keyword;
  final List<String> path;
  final List<String> evaluationPath;
  final String? invalidPropertyName;

  String get message =>
      'JSON Schema "${keyword.isEmpty ? 'false' : keyword}" failed at '
      '${node.documentUri}${node.pointer}.';

  _ImportViolation at(String segment, [List<String> tokens = const []]) =>
      _ImportViolation(
        node,
        keyword,
        path: [segment, ...path],
        evaluationPath: [...tokens, ...evaluationPath],
        invalidPropertyName: invalidPropertyName,
      );

  _ImportViolation atPropertyName(String name, List<String> tokens) =>
      _ImportViolation(
        node,
        keyword,
        path: [name, ...path],
        evaluationPath: [...tokens, ...evaluationPath],
        invalidPropertyName: name,
      );

  _ImportViolation via(List<String> tokens) => _ImportViolation(
    node,
    keyword,
    path: path,
    evaluationPath: [...tokens, ...evaluationPath],
    invalidPropertyName: invalidPropertyName,
  );
}

final class _ImportEvaluation {
  const _ImportEvaluation([this.error]) : _members = null;
  _ImportEvaluation.tracked() : error = null, _members = <Object>{};

  final _ImportViolation? error;

  // One instance has either property names (String) or item indices (int).
  final Set<Object>? _members;

  void add(Object member) => _members?.add(member);
  bool contains(Object member) => _members!.contains(member);
  void include(_ImportEvaluation other) => _members?.addAll(other._members!);
}

_ImportViolation? _checkImportedNode(_ImportedNode node, Object? value) =>
    _evaluateImportedNode(node, value, const []).error;

_ImportEvaluation _evaluateImportedNode(
  _ImportedNode node,
  Object? value,
  List<_ImportedNode> scope, {
  bool collectAnnotations = false,
}) {
  _ImportEvaluation fail(String keyword) =>
      _ImportEvaluation(_ImportViolation(node, keyword));
  _ImportEvaluation failAt(String keyword, String segment) =>
      _ImportEvaluation(_ImportViolation(node, keyword).at(segment));
  final resource = node.resourceRoot;
  final currentScope = scope.isNotEmpty && identical(scope.last, resource)
      ? scope
      : [...scope, resource];
  if (node.isFalse) return fail('');
  if (node.validationVocabulary) {
    if (node.types case final types?) {
      if (!types.any((t) => _isImportType(t, value))) return fail('type');
    }
    if (node.hasConst && !deepEquals(value, node.constValue)) {
      return fail('const');
    }
    if (node.enumValues case final values?) {
      // Hashing a collection can revisit a shared subtree once per path.
      // Compare those candidates directly so a shape mismatch exits early.
      final matches = value is List || value is Map
          ? values.any((item) => deepEquals(item, value))
          : values.contains(value);
      if (!matches) return fail('enum');
    }
  }
  // Only unevaluated* needs annotations. Each branch on the same instance
  // collects its own until it succeeds. Nested values and "not" start fresh.
  final collect =
      collectAnnotations ||
      (node.unevaluatedVocabulary &&
          (node.unevaluatedProperties != null && value is Map ||
              node.unevaluatedItems != null && value is List));
  final evaluated = collect
      ? _ImportEvaluation.tracked()
      : const _ImportEvaluation();
  _ImportEvaluation evaluateHere(_ImportedNode target) => _evaluateImportedNode(
    target,
    value,
    currentScope,
    collectAnnotations: collect,
  );

  if (node.reference case final target?) {
    final result = evaluateHere(target);
    if (result.error case final error?) {
      return _ImportEvaluation(error.via(const [r'$ref']));
    }
    evaluated.include(result);
  }
  if (node.dynamicReference case final staticTarget?) {
    var target = staticTarget;
    if (node.dynamicReferenceName case final name?) {
      for (final resource in currentScope) {
        if (resource.dynamicAnchors[name] case final override?) {
          target = override;
          break;
        }
      }
    }
    final result = evaluateHere(target);
    if (result.error case final error?) {
      return _ImportEvaluation(error.via(const [r'$dynamicRef']));
    }
    evaluated.include(result);
  }
  if (node.applicatorVocabulary) {
    if (node.allOf case final branches?) {
      for (var i = 0; i < branches.length; i++) {
        final result = evaluateHere(branches[i]);
        if (result.error case final error?) {
          return _ImportEvaluation(error.via(['allOf', '$i']));
        }
        evaluated.include(result);
      }
    }
    if (node.anyOf case final branches?) {
      var success = false;
      for (final branch in branches) {
        final result = evaluateHere(branch);
        if (result.error == null) {
          success = true;
          evaluated.include(result);
        }
      }
      if (!success) return fail('anyOf');
    }
    if (node.oneOf case final branches?) {
      var successes = 0;
      _ImportEvaluation? matched;
      for (final branch in branches) {
        final result = evaluateHere(branch);
        if (result.error == null) {
          successes++;
          matched = result;
        }
      }
      if (successes != 1) return fail('oneOf');
      evaluated.include(matched!);
    }
    if (node.not case final target?) {
      if (_evaluateImportedNode(target, value, currentScope).error == null) {
        return fail('not');
      }
    }
    if (node.ifNode case final condition?) {
      final conditionResult = evaluateHere(condition);
      final passed = conditionResult.error == null;
      if (passed) evaluated.include(conditionResult);
      final branch = passed ? node.thenNode : node.elseNode;
      if (branch != null) {
        final result = evaluateHere(branch);
        if (result.error case final error?) {
          return _ImportEvaluation(error.via([passed ? 'then' : 'else']));
        }
        evaluated.include(result);
      }
    }
  }
  switch (value) {
    case num():
      if (node.validationVocabulary) {
        if (node.multipleOf case final divisor?
            when !isExactDecimalMultipleOf(value, divisor)) {
          return fail('multipleOf');
        }
        if (node.minimum case final limit? when value < limit) {
          return fail('minimum');
        }
        if (node.maximum case final limit? when value > limit) {
          return fail('maximum');
        }
        if (node.exclusiveMinimum case final limit? when value <= limit) {
          return fail('exclusiveMinimum');
        }
        if (node.exclusiveMaximum case final limit? when value >= limit) {
          return fail('exclusiveMaximum');
        }
      }
      if (node.formatAssertion) {
        if (node.format case final format?
            when !_isValidJsonSchemaNumericFormat(format, value)) {
          return fail('format');
        }
      }
    case String():
      if (node.validationVocabulary) {
        // Counting code points allocates, so only do it when a bound exists.
        if (node.minLength != null || node.maxLength != null) {
          final keyword = _sizeViolation(
            value.runes.length,
            node.minLength,
            node.maxLength,
            'minLength',
            'maxLength',
          );
          if (keyword != null) return fail(keyword);
        }
        if (node.pattern case final pattern? when !pattern.hasMatch(value)) {
          return fail('pattern');
        }
      }
      if (node.formatAssertion) {
        if (node.format case final format?
            when !_isValidJsonSchemaFormat(
              format,
              value,
              node.unicodeNormalizer,
            )) {
          return fail('format');
        }
      }
    case Map():
      if (node.validationVocabulary) {
        final keyword = _sizeViolation(
          value.length,
          node.minProperties,
          node.maxProperties,
          'minProperties',
          'maxProperties',
        );
        if (keyword != null) return fail(keyword);
        if (node.required case final required?) {
          for (final key in required) {
            if (!value.containsKey(key)) return failAt('required', key);
          }
        }
        if (node.dependentRequired case final requirements?) {
          for (final entry in requirements.entries) {
            if (!value.containsKey(entry.key)) continue;
            for (final dependent in entry.value) {
              if (!value.containsKey(dependent)) {
                return failAt('dependentRequired', dependent);
              }
            }
          }
        }
      }
      if (node.applicatorVocabulary) {
        final properties = node.properties;
        final patterns = node.patternProperties;
        final additional = node.additionalProperties;
        if (properties != null || patterns != null || additional != null) {
          for (final MapEntry(:key, value: item) in value.entries) {
            final propKey = key as String;
            var matched = false;
            if (properties?[propKey] case final target?) {
              matched = true;
              final result = _evaluateImportedNode(target, item, currentScope);
              if (result.error case final error?) {
                return _ImportEvaluation(
                  error.at(propKey, ['properties', propKey]),
                );
              }
              evaluated.add(propKey);
            }
            if (patterns != null) {
              for (final (rawPattern, regex, target) in patterns) {
                if (!regex.hasMatch(propKey)) continue;
                matched = true;
                final result = _evaluateImportedNode(
                  target,
                  item,
                  currentScope,
                );
                if (result.error case final error?) {
                  return _ImportEvaluation(
                    error.at(propKey, ['patternProperties', rawPattern]),
                  );
                }
                evaluated.add(propKey);
              }
            }
            if (!matched && additional != null) {
              final result = _evaluateImportedNode(
                additional,
                item,
                currentScope,
              );
              if (result.error case final error?) {
                return _ImportEvaluation(
                  error.at(propKey, const ['additionalProperties']),
                );
              }
              evaluated.add(propKey);
            }
          }
        }
        if (node.dependentSchemas case final dependencies?) {
          for (final dependency in dependencies.entries) {
            if (!value.containsKey(dependency.key)) continue;
            final result = evaluateHere(dependency.value);
            if (result.error case final error?) {
              return _ImportEvaluation(
                error.via(['dependentSchemas', dependency.key]),
              );
            }
            evaluated.include(result);
          }
        }
        if (node.propertyNames case final target?) {
          for (final key in value.keys) {
            final result = _evaluateImportedNode(target, key, currentScope);
            if (result.error case final error?) {
              return _ImportEvaluation(
                error.atPropertyName(key as String, const ['propertyNames']),
              );
            }
          }
        }
      }
      if (node.unevaluatedVocabulary) {
        if (node.unevaluatedProperties case final target?) {
          for (final entry in value.entries) {
            final key = entry.key as String;
            if (evaluated.contains(key)) continue;
            final result = _evaluateImportedNode(
              target,
              entry.value,
              currentScope,
            );
            if (result.error case final error?) {
              return _ImportEvaluation(
                error.at(key, const ['unevaluatedProperties']),
              );
            }
            evaluated.add(key);
          }
        }
      }
    case List():
      if (node.validationVocabulary) {
        final keyword = _sizeViolation(
          value.length,
          node.minItems,
          node.maxItems,
          'minItems',
          'maxItems',
        );
        if (keyword != null) return fail(keyword);
        if (node.uniqueItems && !hasUniqueJsonItems(value)) {
          return fail('uniqueItems');
        }
      }
      if (node.applicatorVocabulary) {
        final prefixItems = node.prefixItems ?? const <_ImportedNode>[];
        for (var i = 0; i < prefixItems.length && i < value.length; i++) {
          final result = _evaluateImportedNode(
            prefixItems[i],
            value[i],
            currentScope,
          );
          if (result.error case final error?) {
            return _ImportEvaluation(error.at('$i', ['prefixItems', '$i']));
          }
          evaluated.add(i);
        }
        if (node.items case final target?) {
          for (var i = prefixItems.length; i < value.length; i++) {
            final result = _evaluateImportedNode(
              target,
              value[i],
              currentScope,
            );
            if (result.error case final error?) {
              return _ImportEvaluation(error.at('$i', const ['items']));
            }
            evaluated.add(i);
          }
        }
        if (node.contains case final target?) {
          var matches = 0;
          for (var i = 0; i < value.length; i++) {
            if (_evaluateImportedNode(target, value[i], currentScope).error ==
                null) {
              matches++;
              evaluated.add(i);
            }
          }
          final minimum = node.validationVocabulary
              ? (node.minContains ?? 1)
              : 1;
          final maximum = node.validationVocabulary ? node.maxContains : null;
          if (matches < minimum) {
            return fail(
              node.validationVocabulary && node.minContains != null
                  ? 'minContains'
                  : 'contains',
            );
          }
          if (maximum != null && matches > maximum) return fail('maxContains');
        }
      }
      if (node.unevaluatedVocabulary) {
        if (node.unevaluatedItems case final target?) {
          for (var i = 0; i < value.length; i++) {
            if (evaluated.contains(i)) continue;
            final result = _evaluateImportedNode(
              target,
              value[i],
              currentScope,
            );
            if (result.error case final error?) {
              return _ImportEvaluation(
                error.at('$i', const ['unevaluatedItems']),
              );
            }
            evaluated.add(i);
          }
        }
      }
  }
  return evaluated;
}

/// The failing size keyword, if any.
String? _sizeViolation(
  int size,
  num? min,
  num? max,
  String minKey,
  String maxKey,
) {
  if (min != null && size < min) return minKey;
  if (max != null && size > max) return maxKey;
  return null;
}

bool _isImportType(Object? type, Object? value) => switch (type) {
  'null' => value == null,
  'string' => value is String,
  'boolean' => value is bool,
  'integer' => value is num && value.isFinite && value % 1 == 0,
  'number' => value is num && value.isFinite,
  'array' => value is List,
  'object' => value is Map,
  _ => false,
};

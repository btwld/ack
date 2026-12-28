part of 'json_schema_library.dart';

// Typed lowering assumes the standard assertion vocabularies. Custom dialects
// use validated value models so inactive keywords retain annotation semantics.
const _standardDialect = 'https://json-schema.org/draft/2020-12/schema';

const _typedDialects = {
  _standardDialect,
  'https://json-schema.org/draft/2020-12/schema#',
  'http://json-schema.org/draft-07/schema',
  'http://json-schema.org/draft-07/schema#',
  'https://json-schema.org/draft-07/schema',
  'https://json-schema.org/draft-07/schema#',
};

// Only these root keywords can be represented by named models alone.
const _bundleKeywords = {
  r'$schema',
  r'$defs',
  r'$comment',
  'title',
  'description',
};

const _annotations = {
  'title',
  'description',
  'default',
  'examples',
  r'$comment',
  'deprecated',
  'readOnly',
  'writeOnly',
};

const _typeKeywords = {
  'string': {'type', 'minLength', 'maxLength', 'pattern'},
  'integer': {
    'type',
    'minimum',
    'maximum',
    'exclusiveMinimum',
    'exclusiveMaximum',
  },
  'number': {
    'type',
    'minimum',
    'maximum',
    'exclusiveMinimum',
    'exclusiveMaximum',
  },
  'boolean': {'type'},
  'array': {'type', 'items', 'minItems', 'maxItems', 'uniqueItems'},
  'object': {
    'type',
    'properties',
    'required',
    'additionalProperties',
    'propertyNames',
  },
};

final class _Declaration {
  _Declaration(this.name, this.code);

  final String name;
  final String code;
}

final class _Expr {
  const _Expr(this.code, {this.nullable = false, this.reference});

  final String code;
  final bool nullable;

  /// The model this expression names, when it is a model reference.
  final String? reference;
}

final class _Translator {
  _Translator(
    this.documentUri,
    this.options,
    this.documents, {
    required this.generatesModels,
  });

  final Uri documentUri;
  final AckJsonSchemaLibraryOptions options;
  final Map<Uri, Object> documents;

  /// Whether typed output declares a model class for each schema. A library
  /// of schemas alone declares none, so there only the names that a value
  /// model renames select value models.
  final bool generatesModels;
  final diagnostics = <AckJsonSchemaDiagnostic>[];
  final propertyNameDiagnostics = <AckJsonSchemaDiagnostic>[];
  final declarations = <_Declaration>[];
  final widened = <String>[];

  final _resourceUris = <Uri>{};
  final _referenceUris = <Uri>{};
  late final Uri lookupUri = _chooseLookupUri();

  final _modelNames = <String>{};
  final _edges = <String, Set<String>>{};
  final _edgePointers = <(String, String), String>{};
  late Map<String, Object?> _defs;

  void _fail(
    String pointer,
    String message, {
    bool explainPropertyNameFallback = false,
  }) {
    // Internal locations use JSON Pointer tokens. Only public fragments
    // need URI encoding. Importer diagnostics are already encoded.
    final fragment = Uri.encodeFull(pointer.substring(1))
        .replaceAll('#', '%23');
    final diagnostic = AckJsonSchemaDiagnostic(
      '#$fragment',
      message,
      documentUri: documentUri,
    );
    diagnostics.add(diagnostic);
    if (explainPropertyNameFallback) propertyNameDiagnostics.add(diagnostic);
  }

  /// Check the source before copying it. In particular, compiling only a set
  /// of references to definitions would skip assertions on the root itself.
  Map<String, Object?> prepare(Object? document) {
    if (document == null) {
      throw AckJsonSchemaGenerationException(documentUri, [
        AckJsonSchemaDiagnostic(
          '#',
          'Expected a schema object or boolean.',
          documentUri: documentUri,
          code: 'invalid_schema',
        ),
      ]);
    }
    _validate(document, documentUri, documents);
    _indexDocument(document, documentUri);
    for (final entry in documents.entries) {
      _indexDocument(entry.value, documentUri.resolveUri(entry.key));
    }
    if (document is bool) {
      // Keep effectiveDocument map-shaped. An overridden dialect can disable
      // allOf, but it cannot turn off core references.
      if (_resourceUris.contains(Uri.parse(_standardDialect))) {
        return {
          'definitions': {'value': document},
          r'$ref': '#/definitions/value',
        };
      }
      return {
        'allOf': [document],
      };
    }

    final effective = _deepCopy(document)! as Map<String, Object?>;
    if (options.unknownProperties == AckUnknownPropertiesMode.preserve) {
      _widen(effective, '#');
    }
    if (effective[r'$defs'] case final Map<String, Object?> defs
        when defs.isNotEmpty) {
      _checkDefinitions(effective, defs.keys);
    }
    return effective;
  }

  Map<Uri, Object> fallbackDocuments() {
    if (options.unknownProperties == AckUnknownPropertiesMode.schema) {
      return documents;
    }
    final copies = <Uri, Object>{};
    for (final entry in documents.entries) {
      final copy = _deepCopy(entry.value)!;
      _widen(copy, '${entry.key}#');
      copies[entry.key] = copy;
    }
    return copies;
  }

  void _indexDocument(Object document, Uri uri) {
    final base = uri.removeFragment();
    _resourceUris.add(base);
    _indexSchema(document, base);
  }

  // IDs in examples and defaults are ordinary data. Consider only locations
  // that can contain schemas, leaving vocabulary checks to the importer.
  void _indexSchema(Object? node, Uri base) {
    if (node is! Map<Object?, Object?>) return;
    if (node[r'$id'] case final String id) {
      final parsed = Uri.tryParse(id);
      if (parsed != null) {
        base = base.resolveUri(parsed).removeFragment();
        _resourceUris.add(base);
      }
    }
    for (final key in const [r'$ref', r'$dynamicRef', r'$schema']) {
      if (node[key] case final String reference) {
        final parsed = Uri.tryParse(reference);
        if (parsed != null) {
          _referenceUris.add(base.resolveUri(parsed).removeFragment());
        }
      }
    }
    for (final (child, _) in _schemaChildren(node)) {
      _indexSchema(child, base);
    }
  }

  // The document used to look up a definition must neither shadow a resource
  // nor satisfy a missing reference. Reuse its URI in the emitted validator.
  Uri _chooseLookupUri() {
    var uri = documentUri.resolve('__ack_json_schema_generated__.json');
    while (_resourceUris.contains(uri) || _referenceUris.contains(uri)) {
      uri = uri.replace(path: '${uri.path}_');
    }
    return uri;
  }

  void translate(Map<String, Object?> document) {
    if (document[r'$schema'] case final String dialect
        when !_typedDialects.contains(dialect)) {
      _fail(r'#/$schema', 'Custom dialects require source-schema validation.');
      return;
    }
    final defs = document[r'$defs'];
    if (defs is! Map<String, Object?> || defs.isEmpty) {
      _fail('#', r'Typed models require named definitions under "$defs".');
      return;
    }
    for (final key in document.keys) {
      if (!_bundleKeywords.contains(key)) {
        _fail(
          '#/${_token(key)}',
          'Root keyword "$key" requires source-schema validation.',
        );
      }
    }
    final coreNames = generatesModels ? dartCoreNames : renamedCoreNames;
    for (final name in defs.keys) {
      final pointer = '#/\$defs/${_token(name)}';
      if (!RegExp(r'^[A-Z][A-Za-z0-9]*$').hasMatch(name)) {
        _fail(
          pointer,
          'Model name "$name" must be UpperCamelCase letters and digits.',
        );
      } else if (coreNames.contains(name)) {
        _fail(pointer, 'Model name "$name" shadows a dart:core type.');
      }
    }
    if (diagnostics.isNotEmpty) return;

    final dialect = document[r'$schema'] as String?;
    if (_resourceUris.contains(
      Uri.parse(dialect ?? _standardDialect).removeFragment(),
    )) {
      _fail(
        dialect == null ? '#' : r'#/$schema',
        'Supplied dialects require source-schema validation.',
      );
      return;
    }
    _translateDefinitions(defs);
  }

  /// Sets `additionalProperties: false` and `unevaluatedProperties: false` to
  /// `true` on every schema, walking only keywords whose values are schemas.
  void _widen(Object? node, String pointer) {
    if (node is! Map<String, Object?>) return;
    var didWiden = false;
    if (node['additionalProperties'] == false) {
      node['additionalProperties'] = true;
      didWiden = true;
    }
    if (node['unevaluatedProperties'] == false) {
      node['unevaluatedProperties'] = true;
      didWiden = true;
    }
    if (didWiden) widened.add(pointer);
    for (final (child, suffix) in _schemaChildren(node)) {
      _widen(child, '$pointer/$suffix');
    }
  }

  void _validate(Object schema, Uri base, Map<Uri, Object> resources) {
    try {
      Ack.fromJsonSchema(
        schema,
        baseUri: base,
        documents: resources,
        assertFormats: options.assertFormats,
      );
    } on JsonSchemaImportException catch (error) {
      throw AckJsonSchemaGenerationException(documentUri, [
        for (final diagnostic in error.diagnostics)
          AckJsonSchemaDiagnostic(
            diagnostic.pointer,
            '${diagnostic.message} (${diagnostic.code})',
            documentUri: diagnostic.documentUri,
            code: diagnostic.code,
            keyword: diagnostic.keyword,
          ),
      ]);
    }
  }

  void _checkDefinitions(
    Map<String, Object?> effective,
    Iterable<String> names,
  ) {
    final resources = {...documents, documentUri: effective};
    final references = [
      for (final name in names)
        {r'$ref': _definitionReference(documentUri, name)},
    ];
    // A supplied dialect can make allOf an annotation. In that case resolve
    // each definition through the same core reference as the generated code.
    if (_resourceUris.contains(Uri.parse(_standardDialect))) {
      for (final reference in references) {
        _validate(reference, lookupUri, resources);
      }
    } else {
      _validate({'allOf': references}, lookupUri, resources);
    }
  }

  void _translateDefinitions(Map<String, Object?> definitions) {
    _defs = definitions;
    _modelNames.addAll(_defs.keys);
    for (final MapEntry(key: name, value: node) in _defs.entries) {
      final pointer = '#/\$defs/$name';
      final expr = _expr(
        node,
        pointer,
        owner: name,
        hoistName: name,
        root: true,
      );
      if (expr == null) continue;
      if (expr.nullable) {
        _fail(
          pointer,
          'A "\$defs" model cannot be nullable. Make the properties that '
          'reference it nullable instead.',
        );
      } else if (expr.reference != null) {
        _fail(
          pointer,
          'A model that only references another model is not '
          'supported. Reference "${expr.reference}" directly.',
        );
      } else {
        declarations.add(_Declaration(name, expr.code));
      }
    }
    _rejectCycles();
  }

  _Expr? _expr(
    Object? node,
    String pointer, {
    required String owner,
    required String hoistName,
    bool root = false,
  }) {
    if (node == true) return const _Expr('ack.Ack.any()', nullable: true);
    if (node == false) {
      _fail(pointer, 'The "false" schema accepts no value.');
      return null;
    }
    if (node is! Map<String, Object?>) {
      _fail(pointer, 'Expected a schema object.');
      return null;
    }
    if (node.containsKey(r'$schema')) {
      _fail(
        '$pointer/\$schema',
        'Nested dialects require source-schema validation.',
      );
      return null;
    }
    final keywords = node.keys.where((key) => !_annotations.contains(key));
    final keys = keywords.toSet();
    final description = node['description'];
    String describe(String code) => description is String
        ? '$code.describe(${dartStringLiteral(description)})'
        : code;

    if (keys.isEmpty) {
      return _Expr(describe('ack.Ack.any()'), nullable: true);
    }
    if (keys.contains(r'$ref')) {
      if (keys.length > 1) {
        _fail(pointer, 'Keywords next to "\$ref" are not supported.');
        return null;
      }
      return _ref(node[r'$ref'], '$pointer/\$ref', owner, describe);
    }
    for (final keyword in ['allOf', 'oneOf', 'not', 'if', 'then', 'else']) {
      if (keys.contains(keyword)) {
        _fail('$pointer/$keyword', 'Keyword "$keyword" is not supported.');
        return null;
      }
    }
    if (keys.contains('anyOf')) {
      if (keys.length > 1) {
        _fail(pointer, 'Keywords next to "anyOf" are not supported.');
        return null;
      }
      return _anyOf(
        node['anyOf'],
        pointer,
        owner,
        hoistName,
        describe,
        root: root,
      );
    }
    if (keys.contains('enum')) return _enum(node, pointer, keys, describe);
    if (keys.contains('const')) return _const(node, pointer, keys, describe);

    final type = node['type'];
    if (type == null) {
      _fail(pointer, 'Add a "type"; untyped schemas are not supported.');
      return null;
    }
    final types = type is List<Object?> ? type : [type];
    final nullable = types.contains('null');
    final nonNull = [
      for (final t in types)
        if (t != 'null') t,
    ];
    if (nonNull.isEmpty) {
      _fail(
        '$pointer/type',
        'A schema that only accepts null is not '
            'supported.',
      );
      return null;
    }
    if (nonNull.length > 1) {
      if (keys.length > 1) {
        _fail(pointer, 'A multi-type schema cannot also have constraints.');
        return null;
      }
      final union = _scalarUnion(nonNull, '$pointer/type', root: root);
      return union == null ? null : _Expr(describe(union), nullable: nullable);
    }
    final single = nonNull.single! as String;
    final allowed = _typeKeywords[single];
    if (allowed == null) {
      _fail('$pointer/type', 'Type "$single" is not supported.');
      return null;
    }
    for (final keyword in keys.difference(allowed)) {
      _fail(
        '$pointer/${_token(keyword)}',
        'Keyword "$keyword" cannot be represented in a generated model.',
      );
    }
    if (!allowed.containsAll(keys)) return null;

    if (single == 'object') {
      final object = _object(node, pointer, owner, hoistName, root: root);
      if (object == null) return null;
      return object.reference == null
          ? _Expr(describe(object.code), nullable: nullable)
          : _Expr(object.code, nullable: nullable, reference: object.reference);
    }
    final code = switch (single) {
      'string' => _string(node, pointer),
      'integer' => _integer(node, pointer),
      'number' => _number(node),
      'boolean' => 'ack.Ack.boolean()',
      _ => _array(node, pointer, owner, hoistName),
    };
    if (code == null) return null;
    return _Expr(describe(code), nullable: nullable);
  }

  _Expr? _ref(
    Object? ref,
    String pointer,
    String owner,
    String Function(String) describe,
  ) {
    final match = ref is String
        ? RegExp(r'^#/\$defs/([A-Za-z0-9]+)$').firstMatch(ref)
        : null;
    final name = match?.group(1);
    if (name == null || !_defs.containsKey(name)) {
      _fail(
        pointer,
        'Only "#/\$defs/<Name>" references to a model in this '
        'document are supported.',
      );
      return null;
    }
    _edge(owner, name, pointer);
    return _Expr(describe(_variable(name)), reference: name);
  }

  _Expr? _anyOf(
    Object? branches,
    String pointer,
    String owner,
    String hoistName,
    String Function(String) describe, {
    required bool root,
  }) {
    final flat = <(Object?, String)>[];
    void flatten(Object? list, String at) {
      if (list is! List<Object?>) return;
      for (var i = 0; i < list.length; i++) {
        final branch = list[i];
        final branchPointer = '$at/anyOf/$i';
        if (branch is Map<String, Object?> &&
            branch.keys.every(
              (k) => k == 'anyOf' || _annotations.contains(k),
            ) &&
            branch.containsKey('anyOf')) {
          flatten(branch['anyOf'], branchPointer);
        } else {
          flat.add((branch, branchPointer));
        }
      }
    }

    flatten(branches, pointer);
    bool isNull(Object? branch) =>
        branch is Map<String, Object?> &&
        branch.keys.every((k) => k == 'type' || _annotations.contains(k)) &&
        (branch['type'] == 'null' ||
            (branch['type'] is List && _listEquals(branch['type'], ['null'])));
    final nullable = flat.any((b) => isNull(b.$1));
    final rest = [
      for (final branch in flat)
        if (!isNull(branch.$1)) branch,
    ];
    if (rest.isEmpty) {
      _fail(pointer, 'An "anyOf" that only accepts null is not supported.');
      return null;
    }
    if (rest.length == 1) {
      final (branch, branchPointer) = rest.single;
      final inner = _expr(
        branch,
        branchPointer,
        owner: owner,
        hoistName: hoistName,
        root: root,
      );
      if (inner == null) return null;
      return _Expr(
        describe(inner.code),
        nullable: nullable || inner.nullable,
        reference: inner.reference,
      );
    }
    final types = <Object?>[];
    for (final (branch, branchPointer) in rest) {
      final bare =
          branch is Map<String, Object?> &&
          branch.keys.every((k) => k == 'type' || _annotations.contains(k)) &&
          branch['type'] is String;
      if (!bare) {
        _fail(
          branchPointer,
          'Only unions of bare string, number, and boolean '
          'types are supported.',
        );
        return null;
      }
      types.add(branch['type']);
    }
    final union = _scalarUnion(types, pointer, root: root);
    return union == null ? null : _Expr(describe(union), nullable: nullable);
  }

  String? _scalarUnion(
    List<Object?> types,
    String pointer, {
    required bool root,
  }) {
    if (root) {
      _fail(pointer, 'Named scalar unions require a validated value model.');
      return null;
    }
    const checks = {'string': 'String', 'number': 'num', 'boolean': 'bool'};
    final dartTypes = <String>[];
    for (final type in types) {
      final check = checks[type];
      if (check == null) {
        _fail(
          pointer,
          'Type "$type" cannot be part of a union; only string, '
          'number, and boolean can.',
        );
        return null;
      }
      if (!dartTypes.contains(check)) dartTypes.add(check);
    }
    final test = dartTypes.map((t) => 'value is $t').join(' || ');
    final names = [
      for (final type in types.toSet())
        if (type == 'number') 'a number' else 'a $type',
    ];
    return 'ack.Ack.any().refine((value) => $test, '
        'message: ${dartStringLiteral('Expected ${names.join(' or ')}.')})';
  }

  _Expr? _enum(
    Map<String, Object?> node,
    String pointer,
    Set<String> keys,
    String Function(String) describe,
  ) {
    if (!{'enum', 'type'}.containsAll(keys)) {
      _fail(
        pointer,
        'Keywords next to "enum" other than "type" are not '
        'supported.',
      );
      return null;
    }
    final type = node['type'];
    final types = type == null ? null : (type is List ? type : [type]);
    if (types != null &&
        (types.any((t) => t != 'string' && t != 'null') ||
            !types.contains('string'))) {
      _fail('$pointer/type', 'A string enum needs a string-compatible type.');
      return null;
    }
    final values = node['enum'];
    if (values is! List<Object?>) return null;
    final allowsNull = types == null || types.contains('null');
    final strings = <String>[];
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null) continue;
      if (value is! String) {
        _fail('$pointer/enum/$i', 'Only string enum values are supported.');
        return null;
      }
      if (!strings.contains(value)) strings.add(value);
    }
    if (strings.isEmpty) {
      _fail('$pointer/enum', 'An enum needs at least one string value.');
      return null;
    }
    return _Expr(
      describe(
        'ack.Ack.enumString([${strings.map(dartStringLiteral).join(', ')}])',
      ),
      nullable: allowsNull && values.contains(null),
    );
  }

  _Expr? _const(
    Map<String, Object?> node,
    String pointer,
    Set<String> keys,
    String Function(String) describe,
  ) {
    final value = node['const'];
    final type = node['type'];
    final types = type == null ? null : (type is List ? type : [type]);
    if (value is! String ||
        !{'const', 'type'}.containsAll(keys) ||
        (types != null &&
            (types.any((t) => t != 'string' && t != 'null') ||
                !types.contains('string')))) {
      _fail(
        '$pointer/const',
        'Only a string "const" with an optional string-compatible "type" '
            'is supported.',
      );
      return null;
    }
    return _Expr(describe('ack.Ack.literal(${dartStringLiteral(value)})'));
  }

  static bool _fitsInInt64(num value) =>
      value is int ||
      (value.isFinite &&
          value >= -9223372036854775808.0 &&
          value < 9223372036854775808.0);

  int? _sizeBound(Map<String, Object?> node, String keyword, String pointer) {
    final value = node[keyword];
    if (value == null) return null;
    // The importer gate has already checked that the bound is integral.
    // Guard conversion as toInt() clamps values outside the integer range.
    if (value is num && _fitsInInt64(value) && value.toInt() == value) {
      return value.toInt();
    }
    _fail(
      '$pointer/$keyword',
      'Bound cannot be represented as a Dart integer.',
    );
    return null;
  }

  String? _string(Map<String, Object?> node, String pointer) {
    final buffer = StringBuffer('ack.Ack.string()');
    if (_sizeBound(node, 'minLength', pointer) case final int n) {
      buffer.write('.minLength($n)');
    }
    if (_sizeBound(node, 'maxLength', pointer) case final int n) {
      buffer.write('.maxLength($n)');
    }
    if (node.containsKey('pattern')) {
      // matches() uses non-Unicode RegExp semantics, unlike the importer.
      // Even patterns without Unicode escapes (for example ^.$) can differ.
      _fail('$pointer/pattern', 'Patterns require Unicode-mode validation.');
      return null;
    }
    return buffer.toString();
  }

  String? _integer(Map<String, Object?> node, String pointer) {
    final buffer = StringBuffer('ack.Ack.integer()');
    int? integral(Object? value) =>
        value is num && _fitsInInt64(value) && value == value.truncate()
        ? value.toInt()
        : null;
    if (node['minimum'] case final num n) {
      if (!_fitsInInt64(n)) {
        _fail(
          '$pointer/minimum',
          'Bound cannot be represented as a Dart integer.',
        );
        return null;
      }
      buffer.write('.min(${integral(n) ?? n.ceil()})');
    }
    if (node['exclusiveMinimum'] case final num n) {
      if (!_fitsInInt64(n)) {
        _fail(
          '$pointer/exclusiveMinimum',
          'Bound cannot be represented as a Dart integer.',
        );
        return null;
      }
      final exact = integral(n);
      buffer.write(
        exact == null ? '.min(${n.ceil()})' : '.greaterThan($exact)',
      );
    }
    if (node['maximum'] case final num n) {
      if (!_fitsInInt64(n)) {
        _fail(
          '$pointer/maximum',
          'Bound cannot be represented as a Dart integer.',
        );
        return null;
      }
      buffer.write('.max(${integral(n) ?? n.floor()})');
    }
    if (node['exclusiveMaximum'] case final num n) {
      if (!_fitsInInt64(n)) {
        _fail(
          '$pointer/exclusiveMaximum',
          'Bound cannot be represented as a Dart integer.',
        );
        return null;
      }
      final exact = integral(n);
      buffer.write(exact == null ? '.max(${n.floor()})' : '.lessThan($exact)');
    }
    return buffer.toString();
  }

  String _number(Map<String, Object?> node) {
    final buffer = StringBuffer('ack.Ack.number()');
    for (final (keyword, method) in [
      ('minimum', 'min'),
      ('exclusiveMinimum', 'greaterThan'),
      ('maximum', 'max'),
      ('exclusiveMaximum', 'lessThan'),
    ]) {
      if (node[keyword] case final num n) buffer.write('.$method(${_num(n)})');
    }
    return buffer.toString();
  }

  String? _array(
    Map<String, Object?> node,
    String pointer,
    String owner,
    String hoistName,
  ) {
    if (!node.containsKey('items')) {
      _fail(pointer, 'Arrays need an "items" schema.');
      return null;
    }
    final item = _expr(
      node['items'],
      '$pointer/items',
      owner: owner,
      hoistName: '${hoistName}Item',
    );
    if (item == null) return null;
    if (item.nullable) {
      _fail(
        '$pointer/items',
        'Nullable array items are not supported; Ack '
            'lists cannot contain null.',
      );
      return null;
    }
    final buffer = StringBuffer('ack.Ack.list(${item.code})');
    if (_sizeBound(node, 'minItems', pointer) case final n?) {
      buffer.write('.minItems($n)');
    }
    if (_sizeBound(node, 'maxItems', pointer) case final n?) {
      buffer.write('.maxItems($n)');
    }
    if (node['uniqueItems'] == true) buffer.write('.unique()');
    return buffer.toString();
  }

  _Expr? _object(
    Map<String, Object?> node,
    String pointer,
    String owner,
    String hoistName, {
    required bool root,
  }) {
    final properties = node['properties'];
    final additional = node['additionalProperties'];
    final propertyNames = node['propertyNames'];
    final open =
        additional == null ||
        additional == true ||
        (additional is Map && additional.isEmpty);
    final hasProperties =
        properties is Map<String, Object?> && properties.isNotEmpty;

    final required = <String>{
      for (final key in node['required'] as List<Object?>? ?? const [])
        if (key is String) key,
    };
    final declared = properties is Map<String, Object?>
        ? properties.keys.toSet()
        : <String>{};
    final missingRequired = required.difference(declared);
    for (final missing in missingRequired) {
      _fail(
        '$pointer/required',
        'Required property "$missing" is not declared in "properties".',
      );
    }
    if (missingRequired.isNotEmpty) return null;

    if (propertyNames != null &&
        (hasProperties || !_jsonEquals(propertyNames, {'type': 'string'}))) {
      _fail(
        '$pointer/propertyNames',
        'Only "propertyNames": {"type": '
            '"string"} on a map-shaped object is supported.',
      );
      return null;
    }
    if (!hasProperties && root && additional is Map && additional.isNotEmpty) {
      _fail(
        pointer,
        'A "\$defs" model must be an object with "properties"; '
        'map-shaped models are not supported.',
      );
      return null;
    }
    if (!hasProperties && !root && (open || additional is Map)) {
      // A map-shaped object: string keys to one value schema.
      if (open) return const _Expr('ack.Ack.map(ack.Ack.any().nullable())');
      final value = _expr(
        additional,
        '$pointer/additionalProperties',
        owner: owner,
        hoistName: '${hoistName}Value',
      );
      if (value == null) return null;
      return _Expr(
        'ack.Ack.map(${value.code}${value.nullable ? '.nullable()' : ''})',
      );
    }
    if (additional is Map && additional.isNotEmpty) {
      _fail(
        '$pointer/additionalProperties',
        'An "additionalProperties" '
            'schema next to "properties" is not supported.',
      );
      return null;
    }

    final entries = <String>[];
    if (properties is Map<String, Object?>) {
      final wireKeysByFieldName = <String, String>{};
      final generatedReferences = {'ack', _variable(hoistName)};
      for (final MapEntry(key: key, value: value) in properties.entries) {
        final fieldPointer = '$pointer/properties/${_token(key)}';
        final dartName = ackSchemaFirstDartFieldName(key);
        final problem =
            ackSchemaFirstWireKeyProblem(key) ??
            ackSchemaFirstFieldNameProblem(
              dartName,
              capturesExtras: open,
              generatedReferences: generatedReferences,
            );
        if (problem != null) {
          _fail(
            fieldPointer,
            'Property "$key" $problem',
            explainPropertyNameFallback: true,
          );
          continue;
        }
        if (ackSchemaFirstFieldCollision(wireKeysByFieldName, dartName, key)
            case final collision?) {
          _fail(
            fieldPointer,
            'Object has $collision',
            explainPropertyNameFallback: true,
          );
          continue;
        }
        final field = _expr(
          value,
          fieldPointer,
          owner: owner,
          hoistName: '$hoistName${ackSchemaFirstTypeNameSegment(key)}',
        );
        if (field == null) continue;
        entries.add(
          '${dartStringLiteral(key)}: ${field.code}'
          '${field.nullable ? '.nullable()' : ''}'
          '${required.contains(key) ? '' : '.optional()'}',
        );
      }
    }
    final extras = open ? ', additionalProperties: true' : '';
    final code = 'ack.Ack.object({${entries.join(', ')}}$extras)';
    if (root) return _Expr(code);

    if (_modelNames.contains(hoistName)) {
      _fail(
        pointer,
        'The generated model name "$hoistName" for this inline '
        'object is already used. Move it to "\$defs" under a unique name.',
      );
      return null;
    }
    if (generatesModels && dartCoreNames.contains(hoistName)) {
      _fail(
        pointer,
        'The generated model name "$hoistName" for this inline '
        'object shadows a dart:core type. Move it to "\$defs" under another '
        'name.',
      );
      return null;
    }
    _modelNames.add(hoistName);
    final description = node['description'];
    declarations.add(
      _Declaration(
        hoistName,
        description is String
            ? '$code.describe(${dartStringLiteral(description)})'
            : code,
      ),
    );
    _edge(owner, hoistName, pointer);
    return _Expr(_variable(hoistName), reference: hoistName);
  }

  void _edge(String from, String to, String pointer) {
    (_edges[from] ??= {}).add(to);
    _edgePointers[(from, to)] ??= pointer;
  }

  void _rejectCycles() {
    final state = <String, int>{};
    void visit(String node) {
      state[node] = 1;
      for (final next in _edges[node] ?? const <String>{}) {
        if (state[next] == 1) {
          _fail(
            _edgePointers[(node, next)]!,
            'Recursive references are not '
            'supported yet ("$node" → "$next").',
          );
        } else if (state[next] == null) {
          visit(next);
        }
      }
      state[node] = 2;
    }

    for (final name in _defs.keys) {
      if (state[name] == null) visit(name);
    }
  }
}

String _num(num value) {
  if (value is int) return '$value';
  if (value.isFinite &&
      value.abs() <= 9007199254740992.0 &&
      value == value.truncate()) {
    return '${value.toInt()}';
  }
  return '$value';
}

// Escape JSON Pointer tokens before encoding the fragment (RFC 6901 section 6).
// A literal "%20" in a key must not resolve to the key containing a space.
String _definitionReference(Uri uri, String name) {
  final token = Uri.encodeComponent(_token(name));
  return uri.replace(fragment: '/\$defs/$token').toString();
}

String _token(String key) => key.replaceAll('~', '~0').replaceAll('/', '~1');

Iterable<(Object?, String)> _schemaChildren(Map<Object?, Object?> node) sync* {
  for (final keyword in const [
    r'$defs',
    'definitions',
    'properties',
    'patternProperties',
    'dependentSchemas',
  ]) {
    if (node[keyword] case final Map<Object?, Object?> schemas) {
      for (final MapEntry(:key, :value) in schemas.entries) {
        if (key is String) yield (value, '$keyword/${_token(key)}');
      }
    }
  }
  for (final keyword in const [
    'items',
    'additionalProperties',
    'propertyNames',
    'contains',
    'not',
    'if',
    'then',
    'else',
    'unevaluatedProperties',
    'unevaluatedItems',
  ]) {
    if (node[keyword] case final child?) yield (child, keyword);
  }
  for (final keyword in const ['anyOf', 'allOf', 'oneOf', 'prefixItems']) {
    if (node[keyword] case final List<Object?> schemas) {
      for (var i = 0; i < schemas.length; i++) {
        yield (schemas[i], '$keyword/$i');
      }
    }
  }
}

Object? _deepCopy(Object? value) => switch (value) {
  // The importer accepts string-keyed JSON maps regardless of their declared
  // key type. Normalize them before widening, without mutating the originals.
  final Map<Object?, Object?> map when map.keys.every((key) => key is String) =>
    <String, Object?>{
      for (final MapEntry(:key, :value) in map.entries)
        key as String: _deepCopy(value),
    },
  final List<Object?> list => [for (final item in list) _deepCopy(item)],
  _ => value,
};

bool _jsonEquals(Object? a, Object? b) => deepEquals(a, b);

bool _listEquals(Object? a, List<Object?> b) =>
    a is List<Object?> && deepEquals(a, b);

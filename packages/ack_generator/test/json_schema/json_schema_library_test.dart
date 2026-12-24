import 'package:ack_generator/ack_generator.dart';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:test/test.dart';

final _uri = Uri.parse('package:test_pkg/model.schema.json');

AckJsonSchemaLibrary _generate(
  Object? document, {
  AckUnknownPropertiesMode unknownProperties = AckUnknownPropertiesMode.schema,
  AckJsonSchemaModelMode modelMode = AckJsonSchemaModelMode.auto,
  bool includeParts = false,
}) => generateAckSchemaLibrary(
  document: document,
  documentUri: _uri,
  partStem: 'model.schema',
  includeParts: includeParts,
  options: AckJsonSchemaLibraryOptions(
    unknownProperties: unknownProperties,
    modelMode: modelMode,
  ),
);

Map<String, Object?> _model(
  Map<String, Object?> properties, {
  List<String> required = const [],
}) => {
  r'$defs': {
    'Model': {
      'type': 'object',
      'properties': properties,
      if (required.isNotEmpty) 'required': required,
    },
  },
};

/// The generated source without whitespace or formatter trailing commas, so
/// expectations don't depend on line breaks.
String _squash(String source) => source
    .replaceAll(RegExp(r'\s'), '')
    .replaceAll(',)', ')')
    .replaceAll(',}', '}')
    .replaceAll(',]', ']');

String _field(Object? schema, {bool required = false}) => _squash(
  _generate(_model({'f': schema}, required: [if (required) 'f'])).source,
);

List<AckJsonSchemaDiagnostic> _diagnostics(Object? document) {
  try {
    _generate(document);
  } on AckJsonSchemaGenerationException catch (error) {
    return error.diagnostics;
  }
  fail('Expected generation to fail.');
}

Matcher _diagnostic(String pointer, String message) =>
    isA<AckJsonSchemaDiagnostic>()
        .having((d) => d.pointer, 'pointer', pointer)
        .having((d) => d.message, 'message', contains(message));

void main() {
  group('generation diagnostics', () {
    test('reports the generated form independently of the requested mode', () {
      final document = _model({
        'id': {'type': 'integer'},
      });
      final typed = _generate(document, includeParts: true);
      final schema = _generate(document);
      final validated = _generate(
        document,
        modelMode: AckJsonSchemaModelMode.validated,
      );
      expect(typed.outputKind, AckJsonSchemaOutputKind.typed);
      expect(schema.outputKind, AckJsonSchemaOutputKind.schemaOnly);
      expect(validated.outputKind, AckJsonSchemaOutputKind.validated);
      for (final library in [typed, schema, validated]) {
        expect(library.fallbackDiagnostics, isEmpty);
      }
    });

    test('the sibling that prevents typed output retains its pointer', () {
      final result = _generate({
        r'$defs': {
          'Ticket': {'type': 'integer'},
          'Label': {
            'type': 'object',
            'properties': {
              'a/b~c': {'type': 'string', 'pattern': '^[A-Z]'},
            },
          },
        },
      }, includeParts: true);
      expect(result.outputKind, AckJsonSchemaOutputKind.validated);
      final reason = result.fallbackDiagnostics.single;
      expect(reason.documentUri, _uri);
      expect(reason.pointer, r'#/$defs/Label/properties/a~1b~0c/pattern');
      expect(reason.message, contains('Unicode'));
      expect(result.fallbackDiagnostics.clear, throwsUnsupportedError);
    });

    test('fragment encoding preserves literal percent signs and hashes', () {
      final result = _generate({
        r'$defs': {
          'A%20#': {'type': 'string'},
        },
      });
      expect(result.fallbackDiagnostics.single.pointer, r'#/$defs/A%2520%23');
    });

    test('a root-only schema points at the actual input', () {
      for (final document in <Object>[
        false,
        {'type': 'integer'},
      ]) {
        final reason = _generate(document).fallbackDiagnostics.single;
        expect(reason.pointer, '#');
        expect(reason.message, contains('Typed models'));
      }
    });

    test('import failures identify the originating external resource', () {
      final nested = Uri.parse('https://example.test/nested.json');
      for (final mode in AckJsonSchemaModelMode.values) {
        final reference = {r'$ref': nested.toString()};
        for (final document in [
          reference,
          {
            r'$defs': {'Bad': reference},
          },
        ]) {
          try {
            generateAckSchemaLibrary(
              document: document,
              documentUri: _uri,
              documents: {
                nested: {'type': 'integer', 'minimum': 'x'},
              },
              partStem: 'model',
              options: AckJsonSchemaLibraryOptions(modelMode: mode),
            );
            fail('Expected an invalid external schema.');
          } on AckJsonSchemaGenerationException catch (error) {
            final issue = error.diagnostics.single;
            expect(error.documentUri, _uri);
            expect(issue.documentUri, nested);
            expect(issue.code, 'invalid_schema');
            expect(issue.keyword, 'minimum');
            expect(issue.pointer, '#/minimum');
            expect(error.toString(), contains('$nested#/minimum'));
            expect(error.toString(), isNot(contains('$_uri#/minimum')));
          }
        }
      }
    });

    test(
      'verbose builds explain only automatic fallback, once per file',
      () async {
        for (final mode in AckJsonSchemaModelMode.values) {
          final messages = <String>[];
          await testBuilder(
            ackJsonSchemaBuilder(BuilderOptions({'model_mode': mode.name})),
            {
              'app|lib/typed.schema.json':
                  r'{"$defs":{"Id":{"type":"integer"}}}',
              'app|lib/labels.schema.json': r'''{"$defs":{
              "Label":{"type":"string","pattern":"abc"},
              "Email":{"type":"string","format":"email"}
            }}''',
            },
            onLog: (event) {
              if (event.message.contains('Generating validated value models')) {
                messages.add(event.message);
              }
            },
            verbose: true,
          );
          if (mode == AckJsonSchemaModelMode.auto) {
            expect(
              messages.single,
              contains(r'labels.schema.json#/$defs/Label/pattern'),
            );
          } else {
            expect(messages, isEmpty);
          }
        }
      },
    );
  });

  test(
    'uses validated value models when Dart property names collide or shadow',
    () {
      for (final (keys, diagnostic) in [
        (['@id', 'id'], 'both map to the Dart field "id"'),
        (['user_id', 'userId'], 'both map to the Dart field "userId"'),
        (['ack'], 'shadows the generated reference "ack"'),
        (['modelSchema'], 'shadows the generated reference "modelSchema"'),
        (['café'], 'non-ASCII letters'),
      ]) {
        final result = _generate(
          _model({
            for (final key in keys) key: {'type': 'string'},
          }),
        );
        expect(result.source, contains('Ack.fromJsonSchema'), reason: '$keys');
        expect(result.source, contains(diagnostic), reason: '$keys');
        expect(
          result.source,
          isNot(contains('@ack.Schemable')),
          reason: '$keys',
        );
      }
    },
  );

  test('allows a property whose wire spelling matches its model name', () {
    final result = _generate(
      _model({
        'Model': {'type': 'string'},
      }),
    );
    expect(result.source, contains("@ack.Schemable(name: 'Model')"));
    expect(result.source, contains("'Model': ack.Ack.string().optional()"));
  });

  group('maps', () {
    final rows = <String, (Object?, String)>{
      'a string': ({'type': 'string'}, "'f':ack.Ack.string().optional()"),
      'string length bounds': (
        {'type': 'string', 'minLength': 2, 'maxLength': 8},
        'ack.Ack.string().minLength(2).maxLength(8).optional()',
      ),
      'integral decimal string length bounds': (
        {'type': 'string', 'minLength': 2.0, 'maxLength': 3e0},
        'ack.Ack.string().minLength(2).maxLength(3).optional()',
      ),
      'integer bounds': (
        {'type': 'integer', 'minimum': 1, 'maximum': 9},
        'ack.Ack.integer().min(1).max(9)',
      ),
      'fractional integer bounds inward': (
        {'type': 'integer', 'minimum': 1.5, 'exclusiveMaximum': 4.5},
        'ack.Ack.integer().min(2).max(4)',
      ),
      'integral exclusive integer bounds': (
        {'type': 'integer', 'exclusiveMinimum': 0, 'exclusiveMaximum': 5},
        'ack.Ack.integer().greaterThan(0).lessThan(5)',
      ),
      'a number as num': (
        {'type': 'number', 'minimum': 0, 'exclusiveMaximum': 1.5},
        'ack.Ack.number().min(0).lessThan(1.5)',
      ),
      'a number with a bound beyond 2^53': (
        {'type': 'number', 'maximum': 1e20},
        'ack.Ack.number().max(100000000000000000000.0)',
      ),
      for (final (keyword, method) in [
        ('minimum', 'min'),
        ('maximum', 'max'),
        ('exclusiveMinimum', 'greaterThan'),
        ('exclusiveMaximum', 'lessThan'),
      ])
        for (final bound in [9007199254740993, -9007199254740993])
          'a number with an exact integer $keyword of $bound': (
            {'type': 'number', keyword: bound},
            'ack.Ack.number().$method($bound)',
          ),
      'a boolean': ({'type': 'boolean'}, 'ack.Ack.boolean()'),
      'a deduped enum with null': (
        {
          'enum': ['A', 'B', 'A', null],
        },
        "ack.Ack.enumString(['A','B']).nullable()",
      ),
      'a string-typed enum ignoring a null member': (
        {
          'type': 'string',
          'enum': ['A', null],
        },
        "ack.Ack.enumString(['A']).optional()",
      ),
      'a string const': ({'const': 'x'}, "ack.Ack.literal('x')"),
      'array bounds and uniqueness': (
        {
          'type': 'array',
          'items': {'type': 'string'},
          'minItems': 1,
          'maxItems': 3,
          'uniqueItems': true,
        },
        'ack.Ack.list(ack.Ack.string()).minItems(1).maxItems(3).unique()',
      ),
      'integral decimal array bounds': (
        {
          'type': 'array',
          'items': {'type': 'string'},
          'minItems': 1.0,
          'maxItems': 2e0,
        },
        'ack.Ack.list(ack.Ack.string()).minItems(1).maxItems(2)',
      ),
      'anyOf with null': (
        {
          'anyOf': [
            {'type': 'string'},
            {'type': 'null'},
          ],
        },
        'ack.Ack.string().nullable()',
      ),
      'a nullable type list': (
        {
          'type': ['integer', 'null'],
        },
        'ack.Ack.integer().nullable()',
      ),
      'a nested scalar union': (
        {
          'anyOf': [
            {
              'anyOf': [
                {'type': 'string'},
                {'type': 'number'},
              ],
            },
            {'type': 'null'},
          ],
        },
        'ack.Ack.any().refine((value)=>valueisString||valueisnum,'
            "message:'Expectedastringoranumber.').nullable()",
      ),
      'the empty schema': (<String, Object?>{}, 'ack.Ack.any().nullable()'),
      'a map with typed values': (
        {
          'type': 'object',
          'propertyNames': {'type': 'string'},
          'additionalProperties': {'type': 'integer'},
        },
        'ack.Ack.map(ack.Ack.integer())',
      ),
      'an open map': (
        {'type': 'object'},
        'ack.Ack.map(ack.Ack.any().nullable())',
      ),
      'a description with special characters': (
        {'type': 'string', 'description': "It's \$5\n\\ok"},
        r"ack.Ack.string().describe('It\'s\$5\u000a\\ok')",
      ),
    };
    for (final MapEntry(key: name, value: (schema, expected)) in rows.entries) {
      test(name, () => expect(_field(schema), contains(expected)));
    }

    test('a required property without optional()', () {
      expect(
        _field({'type': 'string'}, required: true),
        contains("'f':ack.Ack.string()}"),
      );
    });

    test('an inline object as a hoisted named model', () {
      final source = _field({
        'type': 'object',
        'properties': {
          'city': {'type': 'string'},
        },
        'additionalProperties': false,
      });
      expect(source, contains("'f':modelFSchema.optional()"));
      expect(
        source,
        contains(
          "@ack.Schemable(name:'ModelF')finalmodelFSchema="
          "ack.Ack.object({'city':ack.Ack.string().optional()})",
        ),
      );
    });

    test('snake_case inline object keys produce UpperCamelCase models', () {
      final source = _squash(
        _generate(
          _model({
            'shipping_address': {
              'type': 'object',
              'properties': {
                'city': {'type': 'string'},
              },
              'additionalProperties': false,
            },
          }),
        ).source,
      );
      expect(source, contains("@ack.Schemable(name:'ModelShippingAddress')"));
      expect(
        source,
        contains("'shipping_address':modelShippingAddressSchema.optional()"),
      );
    });

    test(r'a $ref as the referenced model', () {
      final source = _squash(
        _generate({
          r'$defs': {
            'Model': {
              'type': 'object',
              'properties': {
                'photo': {r'$ref': r'#/$defs/Photo'},
                'describedPhoto': {
                  r'$ref': r'#/$defs/Photo',
                  'description': 'Primary photo',
                },
                'nullableDescribedPhoto': {
                  'description': 'Optional backup photo',
                  'anyOf': [
                    {r'$ref': r'#/$defs/Photo'},
                    {'type': 'null'},
                  ],
                },
              },
            },
            'Photo': {'type': 'object', 'properties': <String, Object?>{}},
          },
        }).source,
      );
      expect(source, contains("'photo':photoSchema.optional()"));
      expect(
        source,
        contains(
          "'describedPhoto':photoSchema.describe('Primaryphoto').optional()",
        ),
      );
      expect(
        source,
        contains(
          "'nullableDescribedPhoto':photoSchema.describe('Optionalbackupphoto').nullable().optional()",
        ),
      );
    });

    test('models in document order with explicit names', () {
      final source = _generate({
        r'$defs': {
          'Beta': {'type': 'object'},
          'Alpha': {'type': 'object'},
        },
      }).source;
      expect(
        source.indexOf("Schemable(name: 'Beta')"),
        lessThan(source.indexOf("Schemable(name: 'Alpha')")),
      );
      expect(source, contains('final betaSchema = ack.Ack.object('));
    });

    test('the source file name on one header comment line', () {
      String header(String fileName) => generateAckSchemaLibrary(
        document: _model({
          'f': {'type': 'string'},
        }),
        documentUri: Uri(
          scheme: 'package',
          pathSegments: ['test_pkg', fileName],
        ),
        partStem: 'model.schema',
        includeParts: false,
      ).source;

      const suffix = 'by ack_generator:ack_json_schema.\n';
      expect(
        header('model.schema.json'),
        contains('// Generated from model.schema.json $suffix'),
      );
      for (final (lineBreak, escaped) in [
        ('\r', r'\r'),
        ('\n', r'\n'),
        ('\r\n', r'\r\n'),
      ]) {
        expect(
          header('a${lineBreak}final injected = true;.schema.json'),
          contains(
            '// Generated from a${escaped}final injected = true;.schema.json '
            '$suffix',
          ),
        );
      }
    });
  });

  group('unknown_properties: preserve', () {
    test('widens strict objects and records them', () {
      final library = _generate({
        r'$defs': {
          'Model': {
            'type': 'object',
            'properties': {
              'address': {
                'type': 'object',
                'properties': {
                  'street': {'type': 'string'},
                },
                'additionalProperties': false,
              },
            },
            'additionalProperties': false,
          },
        },
      }, unknownProperties: AckUnknownPropertiesMode.preserve);

      expect(library.widenedPointers, [
        r'#/$defs/Model',
        r'#/$defs/Model/properties/address',
      ]);
      expect(library.source, contains('@ack.Schemable'));
      expect(
        library.source,
        contains(r'// - #/$defs/Model/properties/address'),
      );
      final model =
          (library.effectiveDocument[r'$defs']! as Map)['Model']! as Map;
      expect(model['additionalProperties'], isTrue);
    });

    test('widens unevaluatedProperties: false in fallback models', () {
      final library = _generate({
        r'$defs': {
          'Model': {
            'type': 'object',
            'properties': {
              'profile': {
                'type': 'object',
                'properties': {
                  'bio': {'type': 'string'},
                },
                'unevaluatedProperties': false,
              },
            },
            'unevaluatedProperties': false,
          },
        },
      }, unknownProperties: AckUnknownPropertiesMode.preserve);

      expect(library.widenedPointers, [
        r'#/$defs/Model',
        r'#/$defs/Model/properties/profile',
      ]);
      expect(
        library.source,
        contains(r'// - #/$defs/Model/properties/profile'),
      );
      final model =
          (library.effectiveDocument[r'$defs']! as Map)['Model']! as Map;
      expect(model['unevaluatedProperties'], isTrue);
      final profile =
          (model['properties']! as Map)['profile']! as Map<String, Object?>;
      expect(profile['unevaluatedProperties'], isTrue);
    });

    test('leaves the input document unchanged', () {
      final document =
          _model({
              'f': {'type': 'string'},
            })
            ..[r'$defs'] = {
              'Model': {
                'type': 'object',
                'properties': {
                  'f': {'type': 'string'},
                },
                'additionalProperties': false,
              },
            };
      _generate(document, unknownProperties: AckUnknownPropertiesMode.preserve);
      expect(
        ((document[r'$defs']! as Map)['Model']! as Map)['additionalProperties'],
        isFalse,
      );
    });

    test('records fallback widenings in supplied resources', () {
      final externalUri = Uri.parse('https://example.test/external.json');
      final external = <String, Object?>{
        'type': 'object',
        'additionalProperties': false,
      };
      final library = generateAckSchemaLibrary(
        document: {r'$ref': externalUri.toString()},
        documentUri: _uri,
        partStem: 'model.schema',
        includeParts: false,
        options: const AckJsonSchemaLibraryOptions(
          unknownProperties: AckUnknownPropertiesMode.preserve,
        ),
        documents: {externalUri: external},
      );
      expect(external['additionalProperties'], isFalse);
      expect(library.widenedPointers, ['$externalUri#']);
      expect(library.source, contains('// - $externalUri#'));
    });

    test('escapes schema keys in generated widening comments', () {
      final library = _generate(
        _model({
          'x\nfinal injected = true;': {
            'type': 'object',
            'additionalProperties': false,
          },
        }),
        unknownProperties: AckUnknownPropertiesMode.preserve,
      );
      expect(library.source, contains(r'x\nfinal injected = true;'));
      expect(library.source, isNot(contains('\nfinal injected = true;')));
    });
  });

  group('Draft 2020-12 validated fallback', () {
    final examples = <String, Object?>{
      'Unicode-sensitive dot pattern': {'type': 'string', 'pattern': r'^.$'},
      'Unicode-sensitive character class': {
        'type': 'string',
        'pattern': r'^[😀]{2}$',
      },
      'unrepresentable size bound': {'type': 'string', 'minLength': 1e30},
      'clamped 2^63 size bound': {
        'type': 'string',
        'minLength': 9223372036854775808.0,
      },
      'unrepresentable integer bound': {'type': 'integer', 'maximum': 1e30},
      'clamped 2^63 integer bound': {
        'type': 'integer',
        'maximum': 9223372036854775808.0,
      },
      'composition': {
        'allOf': [
          {'type': 'string'},
          {'minLength': 2},
        ],
      },
      'format annotation': {'type': 'string', 'format': 'email'},
      'multipleOf': {'type': 'number', 'multipleOf': 0.1},
      'nullable array items': {
        'type': 'array',
        'items': {
          'type': ['string', 'null'],
        },
      },
      'unconstrained array': {'type': 'array'},
      'mixed enum': {
        'enum': ['a', 1, null],
      },
      'conditional': {
        'if': {
          'properties': {
            'kind': {'const': 'a'},
          },
        },
        'then': {
          'required': ['name'],
        },
      },
      'unevaluated properties': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
        },
        'unevaluatedProperties': false,
      },
    };
    for (final MapEntry(:key, :value) in examples.entries) {
      test(key, () {
        final library = _generate(_model({'f': value}));
        expect(library.source, contains('final class Model'));
        expect(library.source, contains('Ack.fromJsonSchema'));
        expect(library.source, isNot(contains('@ack.Schemable')));
        expect(library.source, isNot(contains("part 'model.schema.g.dart'")));
      });
    }

    for (final schema in [
      {
        'type': ['string', 'number'],
      },
      {
        'anyOf': [
          {'type': 'string'},
          {'type': 'number'},
        ],
      },
    ]) {
      test('named scalar union falls back: $schema', () {
        final library = _generate({
          r'$defs': {'Choice': schema},
        });
        expect(library.source, contains('final class Choice'));
        expect(library.source, contains('Ack.fromJsonSchema'));
        expect(library.source, isNot(contains('@ack.Schemable')));
      });
    }

    test(r'generates a root model without $defs', () {
      final library = _generate({
        'type': 'array',
        'prefixItems': [
          {'type': 'string'},
          {'type': 'integer'},
        ],
        'items': false,
      });
      expect(library.source, contains('final class Root'));
      expect(library.source, contains('rootSchema'));
    });

    test('generates boolean root schemas', () {
      final library = _generate(false);
      expect(library.source, contains('final class Root'));
      expect(library.effectiveDocument, {
        'allOf': [false],
      });
    });

    test(
      'validated mode uses the exact importer for a typed-compatible model',
      () {
        final library = _generate(
          _model({
            'count': {'type': 'integer'},
          }),
          modelMode: AckJsonSchemaModelMode.validated,
        );
        expect(library.source, contains('final class Model'));
        expect(library.source, isNot(contains('@ack.Schemable')));
      },
    );

    test('assigns unique stable names to arbitrary definition keys', () {
      final library = _generate({
        r'$defs': {
          'my-model': {'type': 'string'},
          'my model': {'type': 'integer'},
          'String': {'type': 'null'},
        },
      });
      expect(library.source, contains('final class MyModel '));
      expect(library.source, contains('final class MyModel2 '));
      expect(library.source, contains('final class StringModel '));
      expect(_generate(library.effectiveDocument).source, library.source);
    });

    test('escapes pointer tokens before encoding the fragment once', () {
      for (final (key, fragment) in [
        ('A%20B', 'A%2520B'),
        ('A B', 'A%20B'),
        ('A%2FB', 'A%252FB'),
        ('A/B~C#', 'A~1B~0C%23'),
        ('café', 'caf%C3%A9'),
      ]) {
        final result = _generate({
          r'$defs': {
            key: {'type': 'string'},
          },
        });
        expect(result.source, contains('defs/$fragment'), reason: key);
      }
    });

    test('checks metadata on the source root in both model modes', () {
      for (final mode in AckJsonSchemaModelMode.values) {
        for (final key in ['title', 'description', r'$comment']) {
          expect(
            () => _generate({..._model({}), key: 42}, modelMode: mode),
            throwsA(
              isA<AckJsonSchemaGenerationException>().having(
                (error) => error.diagnostics.single.pointer,
                'source pointer',
                '#/$key',
              ),
            ),
          );
        }
      }
    });

    test('reports a bad definition reached from the root only once', () {
      final errors = _diagnostics({
        r'$ref': r'#/$defs/Bad',
        r'$defs': {
          'Bad': {'type': 'integer', 'minimum': 'bad'},
        },
      });
      expect(errors.single.pointer, r'#/$defs/Bad/minimum');
    });

    test('the generated lookup keeps the source URI available', () {
      final uri = _uri.resolve('__ack_json_schema_generated__.json');
      final library = generateAckSchemaLibrary(
        document: {
          r'$defs': {
            'Word': {'type': 'string', 'pattern': 'abc'},
          },
        },
        documentUri: uri,
        partStem: 'word',
      );
      expect(library.source, contains('$uri#'));
      expect(library.source, isNot(contains("baseUri: Uri.parse('$uri')")));
    });

    test('a lookup cannot overwrite a relative resource ID', () {
      const file = '__ack_json_schema_generated__.json';
      final library = _generate({
        r'$id': file,
        r'$defs': {
          'Word': {'type': 'string'},
        },
      });
      expect(library.outputKind, AckJsonSchemaOutputKind.validated);
      expect(
        library.source,
        isNot(contains("baseUri: Uri.parse('${_uri.resolve(file)}')")),
      );
    });

    test('a lookup cannot satisfy an unresolved reference', () {
      final issue = _diagnostics({
        r'$defs': {
          'Word': {r'$ref': '__ack_json_schema_generated__.json'},
        },
      }).single;
      expect(issue.code, 'unresolved_reference');
      expect(issue.pointer, r'#/$defs/Word/$ref');
    });

    test('cyclic input reports an import failure before copying', () {
      final input = _model({});
      input['examples'] = [input];
      expect(_diagnostics(input).single.message, contains('acyclic'));
    });

    test(
      'keeps a named Root definition when the document has a root model',
      () {
        final library = _generate({
          r'$defs': {
            'Root': {'type': 'string', 'format': 'email'},
          },
          r'$ref': r'#/$defs/Root',
        });
        expect(library.source, contains('final class Root '));
        expect(library.source, contains('final class DocumentRoot '));
      },
    );

    test('generates recursive and nullable definition wrappers', () {
      final library = _generate({
        r'$defs': {
          'Node': {
            'anyOf': [
              {
                'type': 'object',
                'properties': {
                  'next': {r'$ref': r'#/$defs/Node'},
                },
              },
              {'type': 'null'},
            ],
          },
        },
      });
      expect(library.source, contains('final class Node'));
      expect(library.source, contains('nodeSchema'));
    });

    test('reports invalid references at their JSON pointer', () {
      expect(
        _diagnostics(
          _model({
            'f': {r'$ref': r'#/$defs/Missing'},
          }),
        ),
        [
          _diagnostic(
            r'#/$defs/Model/properties/f/$ref',
            'Unresolved schema reference',
          ),
        ],
      );
    });

    test('still rejects malformed and unsupported source semantics', () {
      for (final (schema, keyword) in <(Object?, String)>[
        ({'type': 'not-a-type'}, 'type'),
        ({'pattern': '['}, 'pattern'),
        (
          {
            r'$vocabulary': {'https://example.test/required': true},
          },
          r'$vocabulary',
        ),
      ]) {
        expect(_diagnostics(_model({'f': schema})), [
          isA<AckJsonSchemaDiagnostic>().having(
            (diagnostic) => diagnostic.pointer,
            'pointer',
            r'#/$defs/Model/properties/f/' + keyword,
          ),
        ]);
      }
      expect(_diagnostics(null), [_diagnostic('#', 'Expected')]);
    });
  });

  group('options', () {
    test('normalize_unicode opts into NFKC in generated schema imports', () {
      final document = {'type': 'string', 'format': 'idn-hostname'};
      final uri = Uri.parse('package:test_pkg/hostname.schema.json');
      final normal = generateAckSchemaLibrary(
        document: document,
        documentUri: uri,
        partStem: 'hostname.schema',
      );
      expect(normal.source, isNot(contains('unorm_dart')));
      final normalized = generateAckSchemaLibrary(
        document: document,
        documentUri: uri,
        partStem: 'hostname.schema',
        options: AckJsonSchemaLibraryOptions.fromConfig({
          'assert_formats': true,
          'normalize_unicode': true,
        }),
      );
      expect(
        normalized.source,
        contains("import 'package:unorm_dart/unorm_dart.dart' as unorm;"),
      );
      expect(normalized.source, contains('unicodeNormalizer: unorm.nfkc'));
    });

    test('parse unknown_properties', () {
      expect(
        AckJsonSchemaLibraryOptions.fromConfig(const {
          'unknown_properties': 'preserve',
        }).unknownProperties,
        AckUnknownPropertiesMode.preserve,
      );
      expect(
        AckJsonSchemaLibraryOptions.fromConfig(const {}).unknownProperties,
        AckUnknownPropertiesMode.schema,
      );
      final configured = AckJsonSchemaLibraryOptions.fromConfig(const {
        'assert_formats': true,
        'documents': {'https://example.test/schema.json': 'lib/schema.json'},
      });
      expect(configured.assertFormats, isTrue);
      expect(configured.modelMode, AckJsonSchemaModelMode.auto);
      expect(configured.documentPaths, {
        Uri.parse('https://example.test/schema.json'): 'lib/schema.json',
      });
      expect(
        AckJsonSchemaLibraryOptions.fromConfig(const {
          'model_mode': 'validated',
        }).modelMode,
        AckJsonSchemaModelMode.validated,
      );
    });

    test('reject unknown keys and values', () {
      expect(
        () => AckJsonSchemaLibraryOptions.fromConfig(const {'typo': 1}),
        throwsArgumentError,
      );
      expect(
        () => AckJsonSchemaLibraryOptions.fromConfig(const {
          'unknown_properties': 'loose',
        }),
        throwsArgumentError,
      );
      expect(
        () => AckJsonSchemaLibraryOptions.fromConfig(const {
          'assert_formats': 'yes',
        }),
        throwsArgumentError,
      );
      expect(
        () => AckJsonSchemaLibraryOptions.fromConfig(const {
          'documents': ['lib/schema.json'],
        }),
        throwsArgumentError,
      );
      expect(
        () => AckJsonSchemaLibraryOptions.fromConfig(const {
          'model_mode': 'loose',
        }),
        throwsArgumentError,
      );
    });
  });
}

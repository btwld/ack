import 'package:ack/ack.dart';
import 'package:ack_mcp_dart/ack_mcp_dart.dart';
import 'package:mcp_dart/mcp_dart.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

void main() {
  test('Station-shaped search contract is preserved exactly', () {
    final schema = searchSchema();
    final expected = {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'minLength': 1,
          'description': 'Search query',
        },
        'limit': {
          'type': 'integer',
          'minimum': 1,
          'maximum': 100,
          'default': 5,
        },
      },
      'required': ['query'],
      'additionalProperties': false,
    };
    expect(schema.toMcpToolInputSchema().toJson(), expected);
    expect(schema.toMcpToolInputSchema().toJson(), schema.toJsonSchema());
  });

  for (final fixture in schemaFixtures()) {
    group(fixture.name, () {
      test('round trips every keyword and stays within the dialect subset', () {
        final json = fixture.schema.toJsonSchema();
        expect(fixture.schema.toMcpToolInputSchema().toJson(), json);
        checkKeywords(json);
      });
      test('MCP and ACK agree on acceptance', () {
        final mcp = fixture.schema.toMcpToolInputSchema();
        for (final args in fixture.valid) {
          expect(() => mcp.validate(args), returnsNormally, reason: '$args');
          expect(fixture.schema.safeParse(args).isOk, isTrue, reason: '$args');
        }
        for (final args in fixture.invalid) {
          expect(
            () => mcp.validate(args),
            throwsA(isA<JsonSchemaValidationException>()),
            reason: '$args',
          );
          expect(
            fixture.schema.safeParse(args).isFail,
            isTrue,
            reason: '$args',
          );
        }
      });
    });
  }

  for (final (schema, shape) in <(AckSchema<Object, Object>, String)>[
    (Ack.object({}).nullable(), 'anyOf'),
    (discriminatedSchema, 'anyOf'),
    (Ack.string(), 'string'),
    (Ack.list(Ack.string()), 'array'),
  ]) {
    test('rejects $shape root with an actionable message', () {
      expect(
        schema.toMcpToolInputSchema,
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains(shape),
          ),
        ),
      );
    });
  }

  // The adapter asks mcp_dart whether it can evaluate a schema, and tells its
  // two answers apart by the runtime type of the exception: mcp_dart does not
  // export the type it throws for a schema. These two tests fail when a
  // version of mcp_dart changes either type.
  group('mcp_dart', () {
    test('reports arguments that do not match as exactly '
        'JsonSchemaValidationException', () {
      final schema = JsonObject.fromJson(searchSchema().toJsonSchema());
      for (final args in <Object?>[
        <String, Object?>{},
        {'query': 1},
        {'query': 'dart', 'limit': 2.5},
        null,
        'text',
      ]) {
        expect(
          () => schema.validate(args),
          throwsA(
            isA<JsonSchemaValidationException>().having(
              (e) => e.runtimeType,
              'runtimeType',
              JsonSchemaValidationException,
            ),
          ),
          reason: '$args',
        );
      }
    });

    test('reports a schema it cannot evaluate as a '
        'JsonSchemaValidationException of another type', () {
      for (final keywords in <JsonMap>[
        {
          'properties': {
            'a': {'pattern': r'^\d{3}\-\d{4}$'},
          },
        },
        {r'$schema': 'http://json-schema.org/draft-06/schema#'},
        {
          'properties': {
            'a': {r'$schema': 'http://json-schema.org/draft-06/schema#'},
          },
        },
        {
          'properties': {
            'a': {r'$ref': '#/definitions/missing'},
          },
        },
      ]) {
        final schema = JsonObject.fromJson(rendering(keywords).toJsonSchema());
        // Before it looks at the arguments, so whatever they are.
        for (final args in <Object?>[<String, Object?>{}, null]) {
          expect(
            () => schema.validate(args),
            throwsA(
              isA<JsonSchemaValidationException>().having(
                (e) => e.runtimeType,
                'runtimeType',
                isNot(JsonSchemaValidationException),
              ),
            ),
            reason: '$keywords with $args',
          );
        }
      }
    });
  });

  // Valid in Dart's default mode, a syntax error with the `u` flag.
  const escapedHyphen = r'^\d{3}\-\d{4}$';
  for (final (name, schema, pointer, args)
      in <(String, ObjectSchema, String, JsonMap)>[
        (
          'a property',
          Ack.object({'phone': Ack.string().matches(escapedHyphen)}),
          '#/properties/phone/pattern',
          {'phone': '555-1234'},
        ),
        (
          'a nullable property of list items',
          Ack.object({
            'contacts': Ack.list(
              Ack.object({
                'phone': Ack.string().matches(escapedHyphen).nullable(),
              }),
            ),
          }),
          '#/properties/contacts/items/properties/phone/anyOf/0/pattern',
          {
            'contacts': [
              {'phone': '555-1234'},
            ],
          },
        ),
        (
          // mcp_dart reads `definitions` through the reference, and its JSON
          // Pointer starts at the entry.
          'a lazy schema',
          Ack.object({
            'owner': Ack.lazy(
              'contact',
              () => Ack.object({'phone': Ack.string().matches(escapedHyphen)}),
            ),
          }),
          '#/properties/phone/pattern',
          {
            'owner': {'phone': '555-1234'},
          },
        ),
      ]) {
    test('rejects a matches() pattern mcp_dart cannot compile in $name', () {
      expect(schema.safeParse(args).isOk, isTrue);
      expectRefused(
        schema,
        '$pointer: invalid regular expression',
        args: args,
        advice: const [patternAdvice],
      );
    });
  }

  // Patterns that reach mcp_dart without a `matches()` constraint: in places
  // of an imported document that the importer does not compile, and in
  // keywords that a user constraint renders.
  const unusedEntry = {
    'unused': {'type': 'string', 'pattern': escapedHyphen},
  };
  const draft7 = 'http://json-schema.org/draft-07/schema#';
  final withDefs = Ack.fromJsonSchema({
    'type': 'object',
    r'$defs': unusedEntry,
  });
  final withContentSchema = Ack.fromJsonSchema({
    'type': 'object',
    'contentSchema': {'type': 'string', 'pattern': escapedHyphen},
  });
  for (final (name, schema, pointer)
      in <(String, AckSchema<Object, Object>, String)>[
        (r'an unreferenced $defs entry', withDefs, r'#/$defs/unused/pattern'),
        ('contentSchema', withContentSchema, '#/contentSchema/pattern'),
        (
          'additionalItems under a Draft 7 root',
          Ack.fromJsonSchema({
            r'$schema': draft7,
            'type': 'object',
            'additionalItems': {'type': 'string', 'pattern': escapedHyphen},
          }),
          '#/additionalItems/pattern',
        ),
        (
          'an unreferenced definitions entry under a Draft 7 root',
          Ack.fromJsonSchema({
            r'$schema': draft7,
            'type': 'object',
            'definitions': unusedEntry,
          }),
          '#/definitions/unused/pattern',
        ),
        (
          r'an unreferenced $defs entry of a nested import',
          Ack.object({'input': withDefs}),
          r'#/properties/input/allOf/0/$defs/unused/pattern',
        ),
        (
          'contentSchema of a nested import',
          Ack.object({'input': withContentSchema}),
          '#/properties/input/allOf/0/contentSchema/pattern',
        ),
        (
          // Under the native root mcp_dart reads the import as 2020-12.
          r'an unreferenced $defs entry of a nested Draft 7 import',
          Ack.object({
            'input': Ack.fromJsonSchema({
              r'$schema': draft7,
              'type': 'object',
              r'$defs': unusedEntry,
            }),
          }),
          r'#/properties/input/allOf/0/$defs/unused/pattern',
        ),
        (
          'not from a constraint',
          Ack.object({
            'code': Ack.string().constrain(
              Keywords({
                'not': {'pattern': escapedHyphen},
              }),
            ),
          }),
          '#/properties/code/not/pattern',
        ),
        (
          'allOf from a constraint',
          Ack.object({
            'code': Ack.string().constrain(
              Keywords({
                'allOf': [
                  {'pattern': escapedHyphen},
                ],
              }),
            ),
          }),
          '#/properties/code/allOf/0/pattern',
        ),
        (
          'propertyNames from a constraint',
          Ack.object({
            'codes': Ack.map(Ack.integer()).constrain(
              Keywords({
                'propertyNames': {'pattern': escapedHyphen},
              }),
            ),
          }),
          '#/properties/codes/propertyNames/pattern',
        ),
        (
          'a patternProperties key from a constraint',
          Ack.object({
            'codes': Ack.map(Ack.integer()).constrain(
              Keywords({
                'patternProperties': {escapedHyphen: true},
              }),
            ),
          }),
          '#/properties/codes/patternProperties/$escapedHyphen',
        ),
      ]) {
    test('rejects a pattern mcp_dart cannot compile in $name', () {
      expectRefused(
        schema,
        '$pointer: invalid regular expression',
        advice: const [patternAdvice],
      );
    });
  }

  for (final (name, schema) in <(String, AckSchema<Object, Object>)>[
    (
      'an unreferenced definitions entry',
      Ack.fromJsonSchema({'type': 'object', 'definitions': unusedEntry}),
    ),
    (
      'additionalItems',
      Ack.fromJsonSchema({
        'type': 'object',
        'additionalItems': {'type': 'string', 'pattern': escapedHyphen},
      }),
    ),
    (
      r'an unreferenced $defs entry under a Draft 7 root',
      Ack.fromJsonSchema({
        r'$schema': draft7,
        'type': 'object',
        r'$defs': unusedEntry,
      }),
    ),
    (
      'contentSchema under a Draft 7 root',
      Ack.fromJsonSchema({
        r'$schema': draft7,
        'type': 'object',
        'contentSchema': {'type': 'string', 'pattern': escapedHyphen},
      }),
    ),
    (
      'an unreferenced definitions entry of a nested Draft 7 import',
      Ack.object({
        'input': Ack.fromJsonSchema({
          r'$schema': draft7,
          'type': 'object',
          'definitions': unusedEntry,
        }),
      }),
    ),
  ]) {
    test('advertises a pattern mcp_dart never compiles in $name', () {
      final args = schema is ObjectSchema
          ? {'input': <String, Object?>{}}
          : <String, Object?>{};
      expectAdvertised(schema, args);
      expect(schema.safeParse(args).isOk, isTrue);
    });
  }

  test('says what mcp_dart reports and how it compiles a pattern', () {
    final schema = Ack.object({
      'phone': Ack.string().matches(escapedHyphen),
      'code': Ack.string().matches(r'^\d{3}-\d{4}$'),
    });
    final reported = mcpDartFailure(schema, const <String, Object?>{});
    expect(
      reported,
      // The engine's own words follow, and differ between platforms.
      startsWith(
        'Invalid JSON Schema schema: #/properties/phone/pattern: '
        'invalid regular expression: ',
      ),
    );
    expect(
      schema.toMcpToolInputSchema,
      throwsA(
        isA<ArgumentError>().having(
          (e) => e.message,
          'message',
          'mcp_dart cannot evaluate this tool input schema, so every call to '
              'a tool registered with it would fail: $reported. $pointerNote '
              '$patternAdvice',
        ),
      ),
    );
  });

  test('advertises the same pattern written for Unicode mode', () {
    final schema = Ack.object({
      'phone': Ack.string().matches(r'^\d{3}-\d{4}$'),
      'contacts': Ack.list(
        Ack.object({'phone': Ack.string().matches(r'^[\d\s\-\(\)\+]+$')}),
      ),
    });
    final mcp = schema.toMcpToolInputSchema();
    expect(mcp.toJson(), schema.toJsonSchema());
    const valid = {
      'phone': '555-1234',
      'contacts': [
        {'phone': '+1 (555) 123-4567'},
      ],
    };
    expect(() => mcp.validate(valid), returnsNormally);
    expect(schema.safeParse(valid).isOk, isTrue);
    expect(
      () => mcp.validate({'phone': '5551234', 'contacts': <Object?>[]}),
      throwsA(isA<JsonSchemaValidationException>()),
    );
  });

  for (final (kind, subschema, refusal, advice)
      in <(String, JsonMap, String, String)>[
        (
          'a declaration',
          {r'$schema': 'http://json-schema.org/draft-06/schema#'},
          'unsupported JSON Schema dialect',
          dialectAdvice,
        ),
        (
          'a pattern',
          {'pattern': escapedHyphen},
          'invalid regular expression',
          patternAdvice,
        ),
        (
          'a patternProperties key',
          {
            'patternProperties': {escapedHyphen: true},
          },
          'invalid regular expression',
          patternAdvice,
        ),
      ]) {
    for (final (name, keywords, read2020, readDraft7) in places(subschema)) {
      test('refuses $kind in $name where mcp_dart does', () {
        for (final (root, read) in [
          (null, read2020),
          ('https://json-schema.org/draft/2020-12/schema', read2020),
          (draft7, readDraft7),
        ]) {
          if (read == null) continue;
          final schema = rendering({r'$schema': ?root, ...keywords});
          final reason = 'root dialect: $root';
          if (read) {
            expectRefused(schema, refusal, advice: [advice], reason: reason);
          } else {
            expectAdvertised(schema, const <String, Object?>{}, reason: reason);
          }
        }
      });
    }
  }

  group(r'embedded $schema', () {
    // What an import with `assertFormats: true` declares on export.
    const assertionDialect = 'urn:ack:json-schema:2020-12:format-assertion';
    const date = {'type': 'string', 'format': 'date'};
    AckSchema<Object, Object> day(bool assertFormats) =>
        Ack.fromJsonSchema(date, assertFormats: assertFormats);
    const args = {'when': '2026-09-10'};

    for (final (name, build, pointer, valid)
        in <
          (String, AckSchema<Object, Object> Function(bool), String, JsonMap)
        >[
          (
            'the root',
            (assertFormats) => Ack.fromJsonSchema({
              'type': 'object',
              'properties': {'when': date},
            }, assertFormats: assertFormats),
            r'#/$schema',
            args,
          ),
          (
            'a property',
            (assertFormats) => Ack.object({'when': day(assertFormats)}),
            r'#/properties/when/allOf/0/$schema',
            args,
          ),
          (
            'a nullable property',
            (assertFormats) =>
                Ack.object({'when': day(assertFormats).nullable()}),
            r'#/properties/when/anyOf/0/allOf/0/$schema',
            args,
          ),
          (
            'list items',
            (assertFormats) =>
                Ack.object({'days': Ack.list(day(assertFormats))}),
            r'#/properties/days/items/allOf/0/$schema',
            {
              'days': ['2026-09-10'],
            },
          ),
          (
            'map values',
            (assertFormats) =>
                Ack.object({'days': Ack.map(day(assertFormats))}),
            r'#/properties/days/additionalProperties/allOf/0/$schema',
            {
              'days': {'start': '2026-09-10'},
            },
          ),
          (
            'a union branch',
            (assertFormats) => Ack.object({
              'when': Ack.anyOf([Ack.integer(), day(assertFormats)]),
            }),
            r'#/properties/when/anyOf/1/allOf/0/$schema',
            args,
          ),
          (
            'a recursive definition',
            (assertFormats) {
              late final ObjectSchema node;
              node = Ack.object({
                'when': day(assertFormats),
                'next': Ack.lazy('node', () => node).optional(),
              });
              return Ack.object({'first': Ack.lazy('node', () => node)});
            },
            // From the `definitions` entry, which mcp_dart reads through the
            // reference.
            r'#/properties/when/allOf/0/$schema',
            {
              'first': {
                'when': '2026-09-10',
                'next': {'when': '2026-09-11'},
              },
            },
          ),
        ]) {
      test('rejects the format-assertion dialect at $name', () {
        final schema = build(true);
        expect(schema.safeParse(valid).isOk, isTrue);
        expectRefused(
          schema,
          RegExp('unsupported JSON Schema dialect', caseSensitive: false),
          args: valid,
          advice: const [dialectAdvice, formatAssertionAdvice],
        );
        expect(
          schema.toMcpToolInputSchema,
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              allOf(
                contains(pointer),
                contains(assertionDialect),
                endsWith(formatAssertionAdvice),
              ),
            ),
          ),
        );
      });

      test('advertises $name imported without assertFormats', () {
        final schema = build(false);
        expectAdvertised(schema, valid);
        expect(schema.safeParse(valid).isOk, isTrue);
      });
    }

    // Every spelling Ack's importer keeps on export; mcp_dart evaluates each.
    for (final dialect in [
      'https://json-schema.org/draft/2020-12/schema',
      'https://json-schema.org/draft/2020-12/schema#',
      'http://json-schema.org/draft-07/schema#',
      'http://json-schema.org/draft-07/schema',
      'https://json-schema.org/draft-07/schema#',
      'https://json-schema.org/draft-07/schema',
    ]) {
      test('advertises $dialect at the root and nested', () {
        final document = {
          r'$schema': dialect,
          'type': 'object',
          'properties': {'when': date},
        };
        for (final schema in [
          Ack.fromJsonSchema(document),
          Ack.object({'range': Ack.fromJsonSchema(document)}),
        ]) {
          final mcp = schema.toMcpToolInputSchema();
          expect(mcp.toJson(), schema.toJsonSchema());
          final valid = schema is ObjectSchema ? {'range': args} : args;
          expect(() => mcp.validate(valid), returnsNormally);
          expect(
            () => mcp.validate({'when': 1, 'range': 1}),
            throwsA(isA<JsonSchemaValidationException>()),
          );
        }
      });
    }

    const custom = 'https://example.test/meta/custom';
    const vocabulary = 'https://json-schema.org/draft/2020-12/vocab';
    const customDocument = {
      r'$schema': custom,
      'type': 'object',
      'properties': {'when': date},
      r'$defs': {
        'meta': {
          r'$id': custom,
          r'$schema': 'https://json-schema.org/draft/2020-12/schema',
          r'$vocabulary': {
            '$vocabulary/core': true,
            '$vocabulary/applicator': true,
            '$vocabulary/validation': true,
          },
        },
      },
    };

    test('rejects a custom dialect mcp_dart does not evaluate', () {
      final imported = Ack.fromJsonSchema(customDocument);
      for (final (schema, pointer) in [
        (imported, r'#/$schema'),
        (
          Ack.object({'range': imported}),
          r'#/properties/range/allOf/0/$schema',
        ),
      ]) {
        // Removing assertFormats would not help here.
        expectRefused(schema, custom, advice: const [dialectAdvice]);
        expect(
          schema.toMcpToolInputSchema,
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              contains(pointer),
            ),
          ),
        );
      }
    });

    test('names assertFormats for the dialect it exports alone', () {
      String refusal(AckSchema<Object, Object> schema) {
        try {
          schema.toMcpToolInputSchema();
        } on ArgumentError catch (error) {
          return '${error.message}';
        }
        fail('The schema was advertised.');
      }

      expect(
        refusal(
          Ack.fromJsonSchema({
            'type': 'object',
            'properties': {'when': date},
          }, assertFormats: true),
        ),
        'mcp_dart cannot evaluate this tool input schema, so every call to a '
        'tool registered with it would fail: Unsupported JSON Schema dialect: '
        '$assertionDialect at #/\$schema. $pointerNote $dialectAdvice '
        '$formatAssertionAdvice',
      );
      // Asserting formats under a supplied dialect exports a private dialect
      // with a token for that dialect.
      final asserting = refusal(
        Ack.fromJsonSchema(customDocument, assertFormats: true),
      );
      expect(asserting, contains('$assertionDialect:'));
      expect(
        asserting,
        endsWith(' $pointerNote $dialectAdvice $formatAssertionAdvice'),
      );

      expect(
        refusal(
          rendering({
            'properties': {
              'when': {r'$schema': 'http://json-schema.org/draft-06/schema#'},
            },
          }),
        ),
        'mcp_dart cannot evaluate this tool input schema, so every call to a '
        'tool registered with it would fail: Invalid JSON Schema schema: '
        r'#/properties/when/$schema: unsupported JSON Schema dialect: '
        'http://json-schema.org/draft-06/schema#. $pointerNote $dialectAdvice',
      );
    });

    for (final (:name, :document, :valid, :readNested)
        in unreadDeclarationDocuments) {
      final imported = Ack.fromJsonSchema(document);
      final nested = Ack.object({'input': imported});
      test('advertises a declaration mcp_dart never reads: $name', () {
        for (final (schema, args) in <(AckSchema<Object, Object>, JsonMap)>[
          (imported, valid),
          if (!readNested) (nested, {'input': valid}),
        ]) {
          expectAdvertised(schema, args);
          expect(schema.safeParse(args).isOk, isTrue);
        }
      });

      if (!readNested) continue;
      test('rejects the declaration under a native root: $name', () {
        expect(nested.safeParse({'input': valid}).isOk, isTrue);
        // The root is now a 2020-12 one, and mcp_dart reads the keyword.
        expectRefused(
          nested,
          RegExp(
            '#/properties/input/allOf/0/properties/.*: '
            'unsupported JSON Schema dialect',
          ),
          args: {'input': valid},
          advice: const [dialectAdvice],
        );
      });
    }

    test('passes on the JSON Pointer mcp_dart gives in a referenced '
        'schema', () {
      // An import nested in a native object keeps its own `$id`, and its
      // references resolve inside it. mcp_dart reads `definitions` under a
      // 2020-12 root through those references alone.
      final schema = rendering({
        'properties': {
          'input': {
            'allOf': [
              {
                r'$id': 'ack-import:///root-0.json',
                'properties': {
                  'when': {r'$ref': 'ack-import:///root-0.json#/definitions/a'},
                },
                'definitions': {
                  'a': {r'$ref': '#/definitions/b~1c'},
                  'b/c': {
                    'properties': {
                      'day': {
                        r'$schema': 'http://json-schema.org/draft-06/schema#',
                      },
                    },
                  },
                },
              },
            ],
          },
        },
      });
      expectRefused(
        schema,
        r'Invalid JSON Schema schema: #/properties/day/$schema: unsupported '
        'JSON Schema dialect: http://json-schema.org/draft-06/schema#',
        advice: const [dialectAdvice],
      );
    });

    test(r'ignores $schema keys that are names or data', () {
      final native = Ack.object({
        r'$schema': Ack.string(),
        'config': Ack.object({r'$schema': Ack.string()})
            .withDefault({r'$schema': 'urn:example:config'}),
      });
      final imported = Ack.fromJsonSchema({
        'type': 'object',
        'properties': {
          'const': {
            'const': {r'$schema': 'urn:example:data'},
          },
          'enum': {
            'enum': [
              {r'$schema': 'urn:example:data'},
            ],
          },
        },
        'examples': [
          {r'$schema': 'urn:example:data'},
        ],
        'x-source': {r'$schema': 'urn:example:data'},
      });
      for (final (schema, valid) in <(AckSchema<Object, Object>, JsonMap)>[
        (native, {r'$schema': 'urn:example:any'}),
        (
          imported,
          {
            'const': {r'$schema': 'urn:example:data'},
            'enum': {r'$schema': 'urn:example:data'},
          },
        ),
      ]) {
        expectAdvertised(schema, valid);
        expect(schema.safeParse(valid).isOk, isTrue);
      }
    });
  });

  // The adapter gives mcp_dart an empty object to learn whether the schema
  // compiles. A schema that does not accept that value is still evaluated.
  for (final (name, schema, valid) in <(String, ObjectSchema, JsonMap?)>[
    ('a required property', searchSchema(), {'query': 'dart'}),
    (
      'a constraint on the object',
      Ack.object({'a': Ack.string().optional(), 'b': Ack.string().optional()})
          .constrain(Keywords({'minProperties': 1})),
      {'b': 'x'},
    ),
    ('a schema nothing matches', rendering({'not': <String, Object?>{}}), null),
    (
      'a false subschema',
      rendering({
        'allOf': [false],
      }),
      null,
    ),
  ]) {
    test('advertises $name, which an empty object does not match', () {
      final mcp = schema.toMcpToolInputSchema();
      expect(mcp.toJson(), schema.toJsonSchema());
      expect(
        () => mcp.validate(<String, Object?>{}),
        throwsA(isA<JsonSchemaValidationException>()),
      );
      if (valid != null) expect(() => mcp.validate(valid), returnsNormally);
    });
  }

  // Refusals that are about neither a regular expression nor a dialect.
  for (final (name, schema, refusal) in <(String, ObjectSchema, String)>[
    (
      'a reference to a schema that is not in the document',
      rendering({
        'properties': {
          'a': {r'$ref': '#/definitions/missing'},
        },
      }),
      r'Local $ref is unresolved: #/definitions/missing',
    ),
    (
      'a reference to another document',
      rendering({
        'properties': {
          'a': {r'$ref': 'https://example.test/other.json'},
        },
      }),
      r'External $ref is unresolved: https://example.test/other.json',
    ),
    (
      r'two schemas with one $id',
      rendering({
        'properties': {
          'a': {r'$id': 'https://example.test/a'},
          'b': {r'$id': 'https://example.test/a'},
        },
      }),
      'Duplicate schema resource identifier: https://example.test/a',
    ),
    (
      r'a nested $schema that is not a string',
      rendering({
        'properties': {
          'a': {r'$schema': 5},
        },
      }),
      r'#/properties/a/$schema: $schema must be a string',
    ),
    (
      'a pattern that is not a string',
      rendering({
        'properties': {
          'a': {'pattern': 5},
        },
      }),
      '#/properties/a/pattern: pattern must be a string',
    ),
    (
      'an empty enum',
      rendering({
        'properties': {
          'a': {'enum': <Object?>[]},
        },
      }),
      '#/properties/a/enum: enum must be a non-empty array',
    ),
  ]) {
    test('rejects $name, which mcp_dart cannot evaluate', () {
      expectRefused(schema, refusal);
    });
  }

  test(r'rejects a root $schema that is not a string, which mcp_dart reports '
      'as a dialect', () {
    expectRefused(
      rendering({r'$schema': 5}),
      r'Unsupported JSON Schema dialect: 5 at #/$schema',
      advice: const [dialectAdvice],
    );
  });

  test('rejects more subschemas than mcp_dart reads', () {
    ObjectSchema wide(int properties) => Ack.object({
      for (var index = 0; index < properties; index++)
        'p$index': Ack.string().optional(),
    });
    // The root and its `additionalProperties` count as well.
    expectAdvertised(wide(1022), const {'p0': 'x'});
    expectRefused(
      wide(1023),
      '#/properties/p1022: schema exceeds the maximum of 1024 subschemas',
      args: const {'p0': 'x'},
    );
  });

  test('rejects deeper nesting than mcp_dart reads', () {
    ObjectSchema deep(int levels) {
      AckSchema<Object, Object> schema = Ack.string();
      for (var level = 0; level < levels; level++) {
        schema = Ack.object({'n': schema.optional()});
      }
      return schema as ObjectSchema;
    }

    final mcp = deep(64).toMcpToolInputSchema();
    expect(() => mcp.validate(const <String, Object?>{}), returnsNormally);
    expectRefused(deep(65), 'schema exceeds the maximum depth of 64');
  });

  // Advice on patterns or dialects would send the reader the wrong way here.
  for (final (name, schema, text) in <(String, ObjectSchema, String)>[
    (
      'a limit',
      Ack.object({
        for (var index = 0; index < 1023; index++)
          'p$index': Ack.string().optional(),
      }),
      'mcp_dart cannot evaluate this tool input schema, so every call to a '
          'tool registered with it would fail: Invalid JSON Schema schema: '
          '#/properties/p1022: schema exceeds the maximum of 1024 subschemas. '
          'A JSON Pointer in that message starts at the root schema, or at a '
          r'schema that a $ref names, such as a definitions entry.',
    ),
    (
      'an unresolved reference',
      rendering({
        'properties': {
          'a': {r'$ref': '#/definitions/missing'},
        },
      }),
      'mcp_dart cannot evaluate this tool input schema, so every call to a '
          r'tool registered with it would fail: Local $ref is unresolved: '
          '#/definitions/missing. A JSON Pointer in that message starts at '
          r'the root schema, or at a schema that a $ref names, such as a '
          'definitions entry.',
    ),
  ]) {
    test('gives no advice on patterns or dialects for $name', () {
      expect(
        schema.toMcpToolInputSchema,
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            allOf(
              text,
              isNot(contains('Unicode mode')),
              isNot(contains('2020-12')),
              isNot(contains('assertFormats')),
            ),
          ),
        ),
      );
    });
  }

  test('takes the verdict from the type mcp_dart throws, not its words', () {
    // The words that choose the advice, in what mcp_dart says of arguments.
    for (final words in [
      'pattern: invalid regular expression: Invalid escape',
      'Unsupported JSON Schema dialect: '
          r'urn:ack:json-schema:2020-12:format-assertion at #/$schema',
    ]) {
      final schema = Ack.object({words: Ack.string()});
      expect(
        mcpDartFailure(schema, const <String, Object?>{}),
        contains(words),
      );
      expectAdvertised(schema, {words: 'x'});
    }
  });

  test('passes on the error of mcp_dart for a keyword it cannot parse', () {
    // mcp_dart fails while it builds the schema object, before it can be
    // asked to evaluate anything. Nothing is advertised.
    expect(
      rendering({
        'properties': {
          'a': {'type': 'string', 'pattern': 5},
        },
      }).toMcpToolInputSchema,
      throwsA(isA<TypeError>()),
    );
    expect(
      rendering({
        'properties': {
          'a': {'type': 'integer', 'default': 'one'},
        },
      }).toMcpToolInputSchema,
      throwsFormatException,
    );
  });

  test('escapes control characters in what mcp_dart reports', () {
    final schema = rendering({
      'properties': {
        'line\nbreak': {r'$schema': 'urn:example:\x1b[31mred\x7f'},
      },
    });
    expect(
      mcpDartFailure(schema, const <String, Object?>{}),
      allOf(contains('line\nbreak'), contains('\x1b[31mred\x7f')),
    );
    expect(
      schema.toMcpToolInputSchema,
      throwsA(
        isA<ArgumentError>().having(
          (e) => e.message,
          'message',
          allOf(
            contains(
              r'#/properties/line\nbreak/$schema: unsupported JSON Schema '
              r'dialect: urn:example:\u001b[31mred\u007f. ',
            ),
            isNot(contains(RegExp(r'[\x00-\x1f\x7f]'))),
          ),
        ),
      ),
    );
  });

  test('escapes C1 controls and line separators in what mcp_dart reports', () {
    final controls = String.fromCharCodes([
      for (var code = 0x80; code < 0xa0; code++) code,
      0x2028,
      0x2029,
    ]);
    final schema = rendering({
      'properties': {
        'next\u0085line$controls': {
          r'$schema': 'urn:example:\u009b31mred\u2028\u2029',
        },
      },
    });
    expect(
      mcpDartFailure(schema, const <String, Object?>{}),
      allOf(
        contains('next\u0085line$controls'),
        contains('\u009b31mred\u2028\u2029'),
      ),
    );
    expect(
      schema.toMcpToolInputSchema,
      throwsA(
        isA<ArgumentError>().having(
          (e) => e.message,
          'message',
          allOf(
            contains(r'#/properties/next\u0085line\u0080\u0081'),
            contains(r'\u009e\u009f\u2028\u2029/$schema: '),
            contains(
              r'unsupported JSON Schema dialect: '
              r'urn:example:\u009b31mred\u2028\u2029. ',
            ),
            isNot(contains(RegExp(r'[\x80-\x9f\u2028\u2029]'))),
          ),
        ),
      ),
    );
  });
}

/// What the adapter appends to every refusal of `mcp_dart`.
const pointerNote =
    'A JSON Pointer in that message starts at the root schema, or at a schema '
    r'that a $ref names, such as a definitions entry.';

/// What follows it when `mcp_dart` reports a regular expression.
const patternAdvice =
    'mcp_dart compiles each pattern in Unicode mode, '
    'RegExp(source, unicode: true).';

/// What follows it when `mcp_dart` reports a dialect.
const dialectAdvice =
    'mcp_dart evaluates only JSON Schema 2020-12 and Draft 7.';

/// What follows that when the dialect is Ack's format-assertion dialect.
const formatAssertionAdvice =
    'Ack.fromJsonSchema(..., assertFormats: true) exports that private '
    'dialect. To keep asserting formats, advertise the schema imported '
    'without assertFormats with registerTool, and parse the arguments in its '
    'callback with the assertFormats import: parseMcpToolArguments, or '
    'safeParse when the import is the root.';

/// The message of the exception that `mcp_dart` throws when a call with
/// [args] reaches a tool that advertises [schema], or null.
String? mcpDartFailure(AckSchema<Object, Object> schema, Object? args) {
  try {
    JsonObject.fromJson(schema.toJsonSchema()).validate(args);
    return null;
  } on JsonSchemaValidationException catch (error) {
    return error.message;
  }
}

/// Expects that `mcp_dart` cannot evaluate [schema], in words that contain
/// [refusal], and that the adapter throws those words at registration,
/// followed by [advice] and nothing else.
///
/// [refusal] must be text that `mcp_dart` uses for a schema alone, never for
/// arguments, so this does not rest on how the adapter tells the two apart.
void expectRefused(
  AckSchema<Object, Object> schema,
  Pattern refusal, {
  Object? args = const <String, Object?>{},
  List<String> advice = const [],
  String? reason,
}) {
  // What every call would hit if the schema were advertised.
  final reported = mcpDartFailure(schema, args);
  expect(reported, allOf(isNotNull, contains(refusal)), reason: reason);
  expect(
    schema.toMcpToolInputSchema,
    throwsA(
      isA<ArgumentError>().having(
        (e) => e.message,
        'message',
        'mcp_dart cannot evaluate this tool input schema, so every call to a '
            'tool registered with it would fail: $reported. '
            '${[pointerNote, ...advice].join(' ')}',
      ),
    ),
    reason: reason,
  );
}

/// Expects that `mcp_dart` accepts [args] for [schema], and that the adapter
/// advertises the schema as it renders.
void expectAdvertised(
  AckSchema<Object, Object> schema,
  Object? args, {
  String? reason,
}) {
  final mcp = schema.toMcpToolInputSchema();
  expect(mcp.toJson(), schema.toJsonSchema(), reason: reason);
  expect(() => mcp.validate(args), returnsNormally, reason: reason);
}

/// Places for [subschema] in a document, each with whether `mcp_dart` reads
/// it there under a 2020-12 root and under a Draft 7 root.
///
/// `mcp_dart` reads a document in the dialect of its root. It follows the
/// subschema keywords of that dialect, and the target of each reference that
/// it resolves. Null marks a place that is not a schema in that dialect.
List<(String, Map<String, Object?>, bool?, bool)> places(
  Map<String, Object?> subschema,
) => [
  for (final (keyword, value) in <(String, Object?)>[
    ('properties', {'a': subschema}),
    ('patternProperties', {'^a': subschema}),
    ('propertyNames', subschema),
    ('items', subschema),
    ('contains', subschema),
    ('allOf', [subschema]),
    ('anyOf', [subschema, true]),
    ('oneOf', [subschema]),
    ('not', subschema),
    ('if', subschema),
  ])
    (keyword, {keyword: value}, true, true),
  (
    'additionalProperties',
    {
      'properties': {
        'a': {'additionalProperties': subschema},
      },
    },
    true,
    true,
  ),
  ('then', {'if': true, 'then': subschema}, true, true),
  ('else', {'if': false, 'else': subschema}, true, true),
  (
    'a list of items',
    {
      'items': [subschema],
    },
    null,
    true,
  ),
  for (final (keyword, value) in <(String, Object?)>[
    ('prefixItems', [subschema]),
    ('dependentSchemas', {'a': subschema}),
    ('unevaluatedProperties', subschema),
    ('unevaluatedItems', subschema),
    ('contentSchema', subschema),
    (r'$defs', {'a': subschema}),
  ])
    (keyword, {keyword: value}, true, false),
  for (final (keyword, value) in <(String, Object?)>[
    ('additionalItems', subschema),
    ('dependencies', {'a': subschema}),
    ('definitions', {'a': subschema}),
  ])
    (keyword, {keyword: value}, false, true),
  for (final keyword in ['definitions', r'$defs', 'x-shared'])
    (
      'a referenced entry of $keyword',
      {
        'properties': {
          'a': {r'$ref': '#/$keyword/a'},
        },
        keyword: {'a': subschema},
      },
      true,
      true,
    ),
  (
    'the target of a chain of references',
    {
      'properties': {
        'a': {r'$ref': '#/x-shared/a'},
      },
      'x-shared': {
        'a': {r'$ref': '#/x-shared/b'},
        'b': subschema,
      },
    },
    true,
    true,
  ),
  (
    'a target named with escaped tokens',
    {
      'properties': {
        'a': {r'$ref': '#/x-shared/a~1b~0c%25/0'},
      },
      'x-shared': {
        'a/b~c%': [subschema],
      },
    },
    true,
    true,
  ),
  (
    r'the target of a $dynamicRef',
    {
      'properties': {
        'a': {r'$dynamicRef': '#/x-shared/a'},
      },
      'x-shared': {'a': subschema},
    },
    true,
    false,
  ),
  (
    'a target referenced from contentSchema alone',
    {
      'properties': {
        'a': {
          'contentSchema': {r'$ref': '#/x-shared/a'},
        },
      },
      'x-shared': {'a': subschema},
    },
    false,
    false,
  ),
  for (final reference in [
    '#/x-shared/a',
    'ack-import:///root-0.json#/x-shared/a',
  ])
    (
      'a target of $reference inside an embedded resource',
      {
        'properties': {
          'input': {
            r'$id': 'ack-import:///root-0.json',
            'properties': {
              'a': {r'$ref': reference},
            },
            'x-shared': {'a': subschema},
          },
        },
        'x-shared': {'a': true},
      },
      true,
      true,
    ),
  (
    'a target outside the embedded resource that the reference is in',
    {
      'properties': {
        'input': {
          r'$id': 'ack-import:///root-0.json',
          'properties': {
            'a': {r'$ref': '#/x-shared/a'},
          },
          'x-shared': {'a': true},
        },
      },
      'x-shared': {'a': subschema},
    },
    false,
    false,
  ),
  (
    'a place that a pointer into an embedded resource does not lead to',
    {
      'properties': {
        'input': {
          r'$id': 'ack-import:///root-0.json',
          'properties': {
            'a': {
              'properties': {
                'b': {r'$ref': '#/x-shared/a'},
              },
            },
          },
          'x-shared': {'a': true},
        },
        // The schema this names keeps the base URI of the resource it is in.
        'again': {r'$ref': '#/properties/input/properties/a'},
      },
      'x-shared': {'a': subschema},
    },
    false,
    false,
  ),
  // `mcp_dart` reads a schema once, with the base URI it has at that time. A
  // pointer from outside into a resource gives it the base URI of the
  // document, unless the resource was read first.
  for (final (first, second, read) in [
    ('#/x-shared/t', '#/x-shared/t/properties/a', false),
    ('#/x-shared/t/properties/a', '#/x-shared/t', true),
  ])
    (
      'the place that $first and then $second lead to',
      {
        'properties': {
          'first': {r'$ref': first},
          'second': {r'$ref': second},
        },
        'x-shared': {
          't': {
            r'$id': 'ack-import:///root-0.json',
            'properties': {
              'a': {
                'properties': {
                  'b': {r'$ref': '#/x-other/a'},
                },
              },
            },
            'x-other': {'a': true},
          },
        },
        'x-other': {'a': subschema},
      },
      read,
      read,
    ),
  // `mcp_dart` reads `allOf` before `properties`, whatever their order here.
  (
    'the place that a pointer leads to when mcp_dart reads the resource first',
    {
      'properties': {
        'second': {r'$ref': '#/x-shared/t/properties/a'},
      },
      'allOf': [
        {r'$ref': '#/x-shared/t'},
      ],
      'x-shared': {
        't': {
          r'$id': 'ack-import:///root-0.json',
          'properties': {
            'a': {
              'properties': {
                'b': {r'$ref': '#/x-other/a'},
              },
            },
          },
          'x-other': {'a': true},
        },
      },
      'x-other': {'a': subschema},
    },
    false,
    false,
  ),
  ('default', {'default': subschema}, false, false),
  (
    'const',
    {
      'properties': {
        'a': {'const': subschema},
      },
    },
    false,
    false,
  ),
  (
    'enum',
    {
      'properties': {
        'a': {
          'enum': [subschema],
        },
      },
    },
    false,
    false,
  ),
  (
    'examples',
    {
      'examples': [subschema],
    },
    false,
    false,
  ),
  ('an unknown keyword', {'x-note': subschema}, false, false),
];

// Property/definition names and literal defaults are data, not schema keywords.
void checkKeywords(Map<String, Object?> schema) {
  const allowed = {
    'type',
    'properties',
    'required',
    'additionalProperties',
    'minimum',
    'maximum',
    'exclusiveMinimum',
    'exclusiveMaximum',
    'multipleOf',
    'minLength',
    'maxLength',
    'pattern',
    'format',
    'enum',
    'const',
    'items',
    'minItems',
    'maxItems',
    'uniqueItems',
    'anyOf',
    'oneOf',
    'allOf',
    r'$ref',
    'definitions',
    'title',
    'description',
    'default',
  };
  for (final MapEntry(:key, :value) in schema.entries) {
    expect(
      allowed.contains(key) || key.startsWith('x-'),
      isTrue,
      reason: 'New keyword $key: revisit the README dialect guarantee',
    );
    if (key == 'properties' || key == 'definitions') {
      for (final child in (value! as Map<String, Object?>).values) {
        checkKeywords(child! as Map<String, Object?>);
      }
    } else if (key == 'anyOf' || key == 'oneOf' || key == 'allOf') {
      for (final child in value! as List<Object?>) {
        checkKeywords(child! as Map<String, Object?>);
      }
    } else if ((key == 'items' || key == 'additionalProperties') &&
        value is Map<String, Object?>) {
      checkKeywords(value);
    }
  }
}

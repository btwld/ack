import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  test('Draft-7 dependencies cannot be silently ignored', () {
    expect(
      () => Ack.fromJsonSchema({
        r'$schema': 'http://json-schema.org/draft-07/schema#',
        'dependencies': {
          'a': ['b'],
        },
      }),
      throwsA(
        isA<JsonSchemaImportException>().having(
          (error) => error.toString(),
          'diagnostic',
          allOf(contains('unsupported_keyword'), contains('#/dependencies')),
        ),
      ),
    );
  });

  group('Ack.fromJsonSchema', () {
    for (final format in ['email', 'idn-email']) {
      test('$format requires balanced quotes around a quoted local part', () {
        final schema = Ack.fromJsonSchema({
          'type': 'string',
          'format': format,
        }, assertFormats: true);

        for (final value in ['"@example.com', '"a"b"@example.com']) {
          expect(schema.safeParse(value).isFail, isTrue, reason: value);
        }
        for (final value in ['"user@name"@example.com', '""@example.com']) {
          expect(schema.safeParse(value).isOk, isTrue, reason: value);
        }
      });
    }

    test('asserted date and date-time both admit year 0000', () {
      for (final (format, suffix) in [
        ('date', ''),
        ('date-time', 'T00:00:00Z'),
      ]) {
        final schema = Ack.fromJsonSchema({
          'type': 'string',
          'format': format,
        }, assertFormats: true);

        expect(schema.safeParse('0000-01-01$suffix').isOk, isTrue);
        expect(schema.safeParse('0000-02-29$suffix').isOk, isTrue);
        expect(schema.safeParse('0000-02-30$suffix').isFail, isTrue);
      }
    });

    test('rejects conflicting documents with equivalent retrieval URIs', () {
      final base = Uri.parse('https://example.test/root.json');
      final entries = [
        MapEntry(Uri.parse('types.json'), {'type': 'string'}),
        MapEntry(base.resolve('types.json'), {'type': 'number'}),
      ];
      for (final ordered in [entries, entries.reversed]) {
        expect(
          () => Ack.fromJsonSchema(
            {r'$ref': 'types.json'},
            baseUri: base,
            documents: Map.fromEntries(ordered),
          ),
          throwsA(isA<JsonSchemaImportException>()),
        );
      }
      expect(
        () => Ack.fromJsonSchema(
          {'type': 'string'},
          baseUri: base,
          documents: {
            base: {'type': 'number'},
          },
        ),
        throwsA(isA<JsonSchemaImportException>()),
      );
    });

    test('accepts the draft 2020-12 dialect with an empty fragment', () {
      final schema = Ack.fromJsonSchema({
        r'$schema': 'https://json-schema.org/draft/2020-12/schema#',
        'type': 'string',
      });
      expect(schema.safeParse('hello').isOk, isTrue);
      expect(schema.safeParse(1).isFail, isTrue);
    });

    test('rejects non-empty dialect fragments and different drafts', () {
      for (final dialect in [
        'https://json-schema.org/draft/2020-12/schema#other',
        'https://json-schema.org/draft/2019-09/schema#',
      ]) {
        expect(
          () => Ack.fromJsonSchema({r'$schema': dialect}),
          throwsA(isA<JsonSchemaImportException>()),
        );
      }
    });

    test('rejects a supplied boolean dialect with an import diagnostic', () {
      final dialect = Uri.parse('https://example.test/boolean-dialect');
      expect(
        () => Ack.fromJsonSchema(
          {r'$schema': dialect.toString()},
          documents: {dialect: true},
        ),
        throwsA(
          isA<JsonSchemaImportException>().having(
            (error) => error.diagnostics.single.code,
            'diagnostic code',
            'unsupported_dialect',
          ),
        ),
      );
    });

    test(
      'rejects invalid annotation shapes instead of emitting invalid schemas',
      () {
        for (final document in [
          {'title': 1},
          {'description': null},
          {'examples': true},
          {'readOnly': 'yes'},
          {'writeOnly': 1},
          {'deprecated': null},
          {r'$comment': false},
        ]) {
          expect(
            () => Ack.fromJsonSchema(document),
            throwsA(isA<JsonSchemaImportException>()),
          );
        }
      },
    );

    test(
      'added constraints remain effective beside 2020-12 source schemas',
      () {
        final schema = Ack.fromJsonSchema(true).constrain(_OnlyStrings());
        expect(schema.safeParse('ok').isOk, isTrue);
        expect(schema.safeParse(1).isFail, isTrue);
        expect(schema.safeParse(null).isOk, isTrue);
        final exported = schema.toJsonSchema();
        expect(exported.containsKey(r'$ref'), isFalse);
        expect(
          exported[r'$schema'],
          'https://json-schema.org/draft/2020-12/schema',
        );
        final branches = exported['anyOf'] as List<Object?>;
        final constrained = branches
            .whereType<Map<String, Object?>>()
            .singleWhere((branch) => branch['type'] == 'string');
        expect(constrained, isNot(contains(r'$ref')));
        expect(Ack.fromJsonSchema(exported).safeParse(1).isFail, isTrue);
        expect(Ack.fromJsonSchema(exported).safeParse(null).isOk, isTrue);
        expect(schema.toSchemaModel().toJsonSchema(), exported);
      },
    );

    test('source descriptions are available through the Ack schema API', () {
      final schema = Ack.fromJsonSchema({
        'type': 'string',
        'description': 'A protocol field',
      });
      expect(schema.description, 'A protocol field');
      expect(schema.describe('Override').description, 'Override');
    });

    test('nullable export retains local pointers into the source resource', () {
      final schema = Ack.fromJsonSchema({
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
          'alias': {r'$ref': '#/properties/name'},
        },
      }).nullable();
      final restored = Ack.fromJsonSchema(schema.toJsonSchema());
      for (final value in <Object?>[
        null,
        {'name': 'Ada', 'alias': 'Ada'},
        {'name': 'Ada', 'alias': 1},
      ]) {
        expect(restored.safeParse(value).isOk, schema.safeParse(value).isOk);
      }
    });

    test('nullable export keeps recursive references scoped to the source', () {
      final schema = Ack.fromJsonSchema({
        'type': 'object',
        'properties': {
          'child': {r'$ref': '#'},
        },
      }).nullable();
      final restored = Ack.fromJsonSchema(schema.toJsonSchema());
      for (final value in <Object?>[
        null,
        <String, Object?>{},
        {'child': <String, Object?>{}},
        {'child': null},
      ]) {
        expect(restored.safeParse(value).isOk, schema.safeParse(value).isOk);
      }
    });

    test('nullable export keeps root anchors scoped to the source', () {
      for (final (anchor, reference) in [
        (r'$anchor', r'$ref'),
        (r'$dynamicAnchor', r'$dynamicRef'),
      ]) {
        final schema = Ack.fromJsonSchema({
          anchor: 'node',
          'type': 'object',
          'properties': {
            'child': {reference: '#node'},
          },
        }).nullable();
        final restored = Ack.fromJsonSchema(schema.toJsonSchema());
        for (final value in <Object?>[
          null,
          <String, Object?>{},
          {'child': <String, Object?>{}},
          {'child': null},
        ]) {
          expect(
            restored.safeParse(value).isOk,
            schema.safeParse(value).isOk,
            reason: '$anchor: $value',
          );
        }
      }
    });

    test(
      'resolves catalog schemas stored outside standard schema containers',
      () {
        final schema = Ack.fromJsonSchema(
          {r'$ref': r'catalog.json#/$defs/component'},
          baseUri: Uri.parse('https://example.test/message.json'),
          documents: {
            Uri.parse('catalog.json'): {
              r'$id': 'https://example.test/catalog.json',
              'catalogId': 'example',
              'components': {
                'Text': {
                  'type': 'object',
                  'properties': {
                    'text': {'type': 'string'},
                  },
                  'required': ['text'],
                },
              },
              r'$defs': {
                'component': {r'$ref': '#/components/Text'},
              },
            },
          },
        );
        expect(schema.safeParse({'text': 'Hello'}).isOk, isTrue);
        expect(schema.safeParse({'text': 1}).isFail, isTrue);
        expect(
          Ack.fromJsonSchema(schema.toJsonSchema())
              .safeParse({'text': 1})
              .isFail,
          isTrue,
        );
      },
    );

    test('only reachable assertions affect strictness and diagnostics', () {
      final schema = Ack.fromJsonSchema(
        {
          'type': 'string',
          r'$defs': {
            'unused': {'format': 'email', r'$ref': 'missing.json'},
          },
        },
        documents: {
          Uri.parse('unused.json'): {'format': 'date-time'},
        },
      );
      expect(schema.safeParse('hello').isOk, isTrue);
    });

    test('empty and repeated enum values retain 2020-12 semantics', () {
      final never = Ack.fromJsonSchema({'enum': []});
      for (final value in [null, 1, 'x', [], <String, Object?>{}]) {
        expect(never.safeParse(value).isFail, isTrue);
        expect(
          Ack.fromJsonSchema(never.toJsonSchema()).safeParse(value).isFail,
          isTrue,
        );
      }
      final repeated = Ack.fromJsonSchema({
        'enum': [1, 1.0, 'x', 'x'],
      });
      expect(repeated.safeParse(1).isOk, isTrue);
      expect(repeated.toJsonSchema()['enum'], [1, 1.0, 'x', 'x']);
      expect(never.toJsonSchema()['enum'], isEmpty);
    });

    test('pattern and propertyNames validate and export verbatim', () {
      final schema = Ack.fromJsonSchema({
        'properties': {
          'name': {'pattern': r'^a+$'},
        },
        'propertyNames': {'maxLength': 4},
      });
      const accepted = {'name': 'aaa'};
      const badPattern = {'name': 'bbb'};
      const badPropertyName = {'name': 'aaa', 'other': 1};
      expect(schema.safeParse(accepted).isOk, isTrue);
      expect(schema.safeParse(badPattern).isFail, isTrue);
      expect(schema.safeParse(badPropertyName).isFail, isTrue);
      // "pattern" is skipped rather than failed for non-strings.
      expect(schema.safeParse({'name': 42}).isOk, isTrue);

      final export = schema.toJsonSchema();
      expect((export['properties'] as Map)['name'], {'pattern': r'^a+$'});
      expect(export['propertyNames'], {'maxLength': 4});
      final roundTrip = Ack.fromJsonSchema(export);
      expect(roundTrip.safeParse(accepted).isOk, isTrue);
      expect(roundTrip.safeParse(badPattern).isFail, isTrue);
      expect(roundTrip.safeParse(badPropertyName).isFail, isTrue);
    });

    test('Unicode property escapes use ECMA-262 Unicode matching', () {
      final schema = Ack.fromJsonSchema({
        'type': 'string',
        'pattern': r'^\p{Letter}+$',
      });
      expect(schema.safeParse('Éclair').isOk, isTrue);
      expect(schema.safeParse('東京').isOk, isTrue);
      expect(schema.safeParse('123').isFail, isTrue);
      expect(
        Ack.fromJsonSchema(schema.toJsonSchema()).safeParse('東京').isOk,
        isTrue,
      );
    });

    // The official suite's optional/float-overflow.json case.
    test('multipleOf accepts an integer whose quotient overflows', () {
      final schema = Ack.fromJsonSchema({
        r'$schema': 'https://json-schema.org/draft/2020-12/schema',
        'type': 'integer',
        'multipleOf': 0.5,
      });
      final roundTrip = Ack.fromJsonSchema(schema.toJsonSchema());

      expect(schema.safeParse(1e308).isOk, isTrue);
      expect(schema.safeEncode(1e308).isOk, isTrue);
      expect(roundTrip.safeParse(1e308).isOk, isTrue);
    });

    test('multipleOf compares decimal values exactly', () {
      final schema = Ack.fromJsonSchema({'type': 'number', 'multipleOf': 0.1});
      for (final value in [0, 0.3, -0.3, 1.0, 1e2]) {
        expect(schema.safeParse(value).isOk, isTrue, reason: '$value');
      }
      for (final value in [0.31, 1.2000000000000002, 1e-7]) {
        expect(schema.safeParse(value).isFail, isTrue, reason: '$value');
      }
      final restored = Ack.fromJsonSchema(schema.toJsonSchema());
      expect(restored.safeParse(0.3).isOk, isTrue);
      expect(restored.safeParse(0.31).isFail, isTrue);
      for (final invalid in [0, -0.1, '0.1']) {
        expect(
          () => Ack.fromJsonSchema({'multipleOf': invalid}),
          throwsA(isA<JsonSchemaImportException>()),
        );
      }
    });

    test('reference failures include source URI and keyword location', () {
      try {
        Ack.fromJsonSchema({
          'properties': {
            'child': {r'$ref': 'missing.json'},
          },
        }, baseUri: Uri.parse('https://example.test/root.json'));
        fail('Expected an unresolved reference.');
      } on JsonSchemaImportException catch (error) {
        final issue = error.diagnostics.single;
        expect(issue.code, 'unresolved_reference');
        expect(issue.documentUri, Uri.parse('https://example.test/root.json'));
        expect(issue.pointer, r'#/properties/child/$ref');
      }
    });

    test('diagnoses malformed URI fragments and unsupported dialects', () {
      for (final document in [
        {r'$ref': '#/%FF'},
        {r'$schema': null},
        {r'$anchor': null},
        {r'$schema': 'http://json-schema.org/draft-04/schema#'},
      ]) {
        expect(
          () => Ack.fromJsonSchema(document),
          throwsA(isA<JsonSchemaImportException>()),
        );
      }
    });

    test('attributes duplicate anchors to the second anchor keyword', () {
      final documentUri = Uri.parse('https://example.test/anchors.json');
      expect(
        () => Ack.fromJsonSchema({
          r'$defs': {
            'a': {r'$anchor': 'dup'},
            'b': {r'$anchor': 'dup'},
          },
        }, baseUri: documentUri),
        throwsA(
          isA<JsonSchemaImportException>().having(
            (error) => error.diagnostics.last,
            'diagnostic',
            isA<JsonSchemaImportDiagnostic>()
                .having((issue) => issue.keyword, 'keyword', r'$anchor')
                .having(
                  (issue) => issue.pointer,
                  'pointer',
                  r'#/$defs/b/$anchor',
                )
                .having(
                  (issue) => issue.documentUri,
                  'documentUri',
                  documentUri,
                ),
          ),
        ),
      );
    });

    test('attributes duplicate resource IDs to the second id keyword', () {
      final documentUri = Uri.parse('https://example.test/resources.json');
      expect(
        () => Ack.fromJsonSchema({
          r'$defs': {
            'a': {r'$id': 'duplicate.json'},
            'b': {r'$id': 'duplicate.json'},
          },
        }, baseUri: documentUri),
        throwsA(
          isA<JsonSchemaImportException>().having(
            (error) => error.diagnostics.last,
            'diagnostic',
            isA<JsonSchemaImportDiagnostic>()
                .having((issue) => issue.keyword, 'keyword', r'$id')
                .having((issue) => issue.pointer, 'pointer', r'#/$defs/b/$id')
                .having(
                  (issue) => issue.documentUri,
                  'documentUri',
                  documentUri,
                ),
          ),
        ),
      );
    });

    test('runtime errors keep the failing instance path', () {
      final schema = Ack.fromJsonSchema({
        'properties': {
          'a/b': {
            'items': {'type': 'string'},
          },
        },
      });
      expect(
        schema
            .safeParse({
              'a/b': ['ok', 2],
            })
            .getError()
            .context
            .path,
        '#/a~1b/1',
      );
    });

    test('propertyNames errors keep the failing property path', () {
      final schema = Ack.fromJsonSchema({
        'propertyNames': {'maxLength': 3},
      });
      final error = schema.safeParse({'foobar': 1}).getError();
      expect(error.context.path, '#/foobar');
      expect(error.value, 'foobar');
      expect(error.toMap()['value'], 'foobar');
    });

    test('recursive validation accepts 100 levels of input', () {
      final schema = Ack.fromJsonSchema({
        'type': 'object',
        'properties': {
          'child': {r'$ref': '#'},
        },
      });
      var value = <String, Object?>{};
      for (var i = 0; i < 99; i++) {
        value = {'child': value};
      }
      expect(schema.safeParse(value).isOk, isTrue);
    });

    test(
      'URI fragments are decoded once, including percent and tilde tokens',
      () {
        for (final entry in {
          r'#/$defs/a%20b': 'a b',
          r'#/$defs/a%2520b': 'a%20b',
          r'#/$defs/%E2%98%83': '☃',
          r'#/$defs/~01': '~1',
        }.entries) {
          final schema = Ack.fromJsonSchema({
            r'$defs': {
              entry.value: {'const': 'yes'},
            },
            r'$ref': entry.key,
          });
          expect(schema.safeParse('yes').isOk, isTrue, reason: entry.key);
          expect(schema.safeParse('no').isFail, isTrue, reason: entry.key);
        }
      },
    );

    test(
      'nested IDs change ref scope without scanning literal data for IDs',
      () {
        final schema = Ack.fromJsonSchema(
          {
            r'$id': 'https://example.test/root.json',
            r'$defs': {
              'nested': {
                r'$id': 'child/index.json',
                'properties': {
                  'x': {r'$ref': 'value.json'},
                },
                'required': ['x'],
              },
            },
            r'$ref': 'child/index.json',
            'default': {r'$id': 'child/index.json'},
          },
          documents: {
            Uri.parse('https://example.test/child/value.json'): {
              'type': 'boolean',
            },
          },
        );
        expect(schema.safeParse({'x': true}).isOk, isTrue);
        expect(schema.safeParse({'x': 1}).isFail, isTrue);
      },
    );

    test(
      'the supplied bundle may also contain the identical root document',
      () {
        final uri = Uri.parse('https://example.test/root.json');
        final document = {'type': 'string'};
        expect(
          Ack.fromJsonSchema(
            document,
            baseUri: uri,
            documents: {uri: document},
          ).safeParse('ok').isOk,
          isTrue,
        );
      },
    );

    test('schema documents and parsed values are detached snapshots', () {
      final types = ['string'];
      final document = {'type': types};
      final schema = Ack.fromJsonSchema(document);
      types.add('number');
      expect(schema.safeParse(1).isFail, isTrue);
      final input = {
        'a': [1],
      };
      final parsed = Ack.fromJsonSchema(true).parse(input) as Map;
      input['a']!.add(2);
      expect(parsed, {
        'a': [1],
      });
      expect(() => (parsed['a'] as List).add(2), throwsUnsupportedError);
      final cycle = <Object?>[];
      cycle.add(cycle);
      expect(Ack.fromJsonSchema(true).safeParse(cycle).isFail, isTrue);
      expect(Ack.fromJsonSchema(true).safeParse(double.nan).isFail, isTrue);
    });

    test(
      'fluent nullability overrides preserve parse/encode/export parity',
      () {
        for (final schema in [
          Ack.fromJsonSchema({'type': 'string'}).nullable(),
          Ack.fromJsonSchema(true).nullable(value: false),
        ]) {
          final roundTrip = Ack.fromJsonSchema(schema.toJsonSchema());
          expect(schema.safeParse(null).isOk, schema.isNullable);
          expect(schema.safeEncode(null).isOk, schema.isNullable);
          expect(roundTrip.safeParse(null).isOk, schema.isNullable);
        }
      },
    );

    test(
      'resolves cross-file, escaped pointers, anchors, and recursive refs',
      () {
        final schema = Ack.fromJsonSchema(
          {
            r'$id': 'https://example.test/root.json',
            r'$ref': 'types.json#node',
          },
          documents: {
            Uri.parse('https://example.test/types.json'): {
              r'$defs': {
                'a/b~c': {
                  r'$anchor': 'node',
                  'type': 'object',
                  'properties': {
                    'value': {'type': 'integer'},
                    'next': {r'$ref': r'#/$defs/a~1b~0c'},
                  },
                  'required': ['value'],
                  'additionalProperties': false,
                },
              },
            },
          },
        );
        final value = {
          'value': 1,
          'next': {'value': 2},
        };
        expect(schema.parse(value), value);
        expect(schema.safeParse({'value': 1, 'next': {}}).isFail, isTrue);
        final roundTrip = Ack.fromJsonSchema(schema.toJsonSchema());
        expect(roundTrip.safeParse(value).isOk, isTrue);
        expect(roundTrip.safeParse({'value': 1, 'next': {}}).isFail, isTrue);
      },
    );

    test(
      'reports missing refs and nonproductive cycles instead of overflowing',
      () {
        for (final document in [
          {r'$ref': 'missing.json'},
          {r'$ref': '#'},
          {
            r'$defs': {
              'a': {r'$ref': '#'},
            },
            r'$ref': r'#/$defs/a',
          },
        ]) {
          expect(
            () => Ack.fromJsonSchema(document),
            throwsA(isA<JsonSchemaImportException>()),
          );
        }
      },
    );

    test('bundled 2020-12 meta-schema validates offline', () {
      final meta = Ack.fromJsonSchema({
        r'$ref': 'https://json-schema.org/draft/2020-12/schema',
      });
      expect(meta.safeParse({'type': 'string'}).isOk, isTrue);
      expect(meta.safeParse({'type': 'not-a-json-type'}).isFail, isTrue);
      expect(meta.safeParse({'minimum': 'zero'}).isFail, isTrue);
    });

    test('all standard meta-schema resources resolve offline', () {
      for (final name in [
        'schema',
        'meta/core',
        'meta/applicator',
        'meta/unevaluated',
        'meta/validation',
        'meta/meta-data',
        'meta/format-annotation',
        'meta/format-assertion',
        'meta/content',
      ]) {
        final resource = Ack.fromJsonSchema({
          r'$ref': 'https://json-schema.org/draft/2020-12/$name',
        });
        expect(
          resource.safeParse({'type': 'string'}).isOk,
          isTrue,
          reason: name,
        );
      }
    });

    test('unsupported standard keywords report escaped locations', () {
      final document = {
        'properties': {
          'a/b': {
            r'$vocabulary': {'https://example.test/required': true},
          },
        },
      };
      try {
        Ack.fromJsonSchema(document);
        fail('Expected unsupported keyword diagnostics.');
      } on JsonSchemaImportException catch (error) {
        expect(
          error.diagnostics.map((diagnostic) => diagnostic.pointer),
          contains(r'#/properties/a~1b/$vocabulary'),
        );
      }
    });

    test(
      'format, content, and unknown keywords are annotations by default',
      () {
        final document = {
          'type': 'string',
          'format': 'email',
          'contentEncoding': 'base64',
          'contentMediaType': 'application/json',
          'contentSchema': {'type': 'object'},
          'x-custom': {'expected': false},
        };
        final schema = Ack.fromJsonSchema(document);
        expect(schema.safeParse('not an email or base64').isOk, isTrue);
        expect(schema.safeParse(1).isFail, isTrue);
        final imported = schema.toJsonSchema();
        for (final key in [
          'format',
          'contentEncoding',
          'contentMediaType',
          'contentSchema',
          'x-custom',
        ]) {
          expect(imported[key], document[key], reason: key);
        }
        expect(
          Ack.fromJsonSchema(schema.toJsonSchema()).safeParse('invalid').isOk,
          isTrue,
        );
      },
    );

    test('unknown required vocabularies remain unsupported', () {
      expect(
        () => Ack.fromJsonSchema({
          r'$vocabulary': {'https://example.test/required': true},
        }),
        throwsA(isA<JsonSchemaImportException>()),
      );
    });

    test('unknown optional vocabularies are retained but inert', () {
      final schema = Ack.fromJsonSchema({
        r'$vocabulary': {'https://example.test/optional': false},
        'type': 'string',
      });
      expect(schema.safeParse('accepted').isOk, isTrue);
      expect(schema.safeParse(1).isFail, isTrue);
      expect(schema.toJsonSchema()[r'$vocabulary'], {
        'https://example.test/optional': false,
      });
    });

    test('rejects malformed supported keywords', () {
      for (final document in [
        {'type': 'made-up'},
        {'required': 'a'},
        {'minItems': -1},
        {'anyOf': []},
        {'enum': 1},
        {'items': 3},
        {'pattern': 1},
        {'pattern': '('},
      ]) {
        expect(
          () => Ack.fromJsonSchema(document),
          throwsA(isA<JsonSchemaImportException>()),
          reason: '$document',
        );
      }
    });

    test(
      'runtime failures identify the failing keyword and source location',
      () {
        final schema = Ack.fromJsonSchema(
          {
            'properties': {
              'a': {r'$ref': r'defs.json#/$defs/a~1b'},
              'b': {
                'properties': {'c': false},
              },
            },
            'required': ['a'],
          },
          baseUri: Uri.parse('https://example.test/root.json'),
          documents: {
            Uri.parse('https://example.test/defs.json'): {
              r'$defs': {
                'a/b': {'type': 'string'},
              },
            },
          },
        );
        JsonSchemaValidationError failure(Object value) =>
            schema.safeParse(value).getError() as JsonSchemaValidationError;

        final type = failure({'a': 1});
        expect(type.keyword, 'type');
        expect(type.documentUri, Uri.parse('https://example.test/defs.json'));
        expect(type.pointer, r'#/$defs/a~1b/type');
        expect(type.path, '#/a');

        final rejected = failure({
          'a': 'ok',
          'b': {'c': 1},
        });
        expect(rejected.keyword, isEmpty);
        expect(
          rejected.documentUri,
          Uri.parse('https://example.test/root.json'),
        );
        expect(rejected.pointer, '#/properties/b/properties/c');
        expect(rejected.message, contains('"false" failed'));

        final missing = failure(<String, Object?>{});
        expect(missing.keyword, 'required');
        expect(missing.pointer, '#/required');
        expect(missing.path, '#/a');
      },
    );

    group('error locations use URI fragment encoding', () {
      for (final entry in {
        '%': '%25',
        '%2F': '%252F',
        ' ': '%20',
        '#': '%23',
        '☃😀': '%E2%98%83%F0%9F%98%80',
        '/': '~1',
        '~': '~0',
        '~1': '~01',
      }.entries) {
        test('runtime keyword location for "${entry.key}"', () {
          final schema = Ack.fromJsonSchema({
            'properties': {
              entry.key: {'type': 'string'},
            },
          });
          expect(schema.safeParse({entry.key: 'ok'}).isOk, isTrue);
          for (final result in [
            schema.safeParse({entry.key: 42}),
            schema.safeEncode({entry.key: 42}),
          ]) {
            final error = result.getError() as JsonSchemaValidationError;
            final pointer = '#/properties/${entry.value}/type';
            expect(error.keyword, 'type');
            expect(error.pointer, pointer);
            expect(error.toMap(), containsPair('pointer', pointer));
            expect(error.value, 42);
          }
        });

        test('referenced false schema location for "${entry.key}"', () {
          final documentUri = Uri.parse('https://example.test/defs.json');
          final schema = Ack.fromJsonSchema(
            {r'$ref': 'child.json#/properties/${entry.value}'},
            baseUri: Uri.parse('https://example.test/root.json'),
            documents: {
              documentUri: {
                r'$defs': {
                  'resource': {
                    r'$id': 'child.json',
                    'properties': {entry.key: false},
                  },
                },
              },
            },
          );
          final error =
              schema.safeParse(42).getError() as JsonSchemaValidationError;
          expect(error.keyword, isEmpty);
          expect(error.documentUri, documentUri);
          expect(error.pointer, '#/\$defs/resource/properties/${entry.value}');
          expect(error.path, '#');
        });

        test('import diagnostic location for "${entry.key}"', () {
          expect(
            () => Ack.fromJsonSchema({
              'properties': {
                entry.key: {'type': 'invalid'},
              },
            }),
            throwsA(
              isA<JsonSchemaImportException>().having(
                (error) => error.diagnostics.single.pointer,
                'pointer',
                '#/properties/${entry.value}/type',
              ),
            ),
          );
        });
      }

      test('root false schema keeps the empty fragment', () {
        final error =
            Ack.fromJsonSchema(false).safeParse(42).getError()
                as JsonSchemaValidationError;
        expect(error.keyword, isEmpty);
        expect(error.pointer, '#');
      });
    });

    group('keywordLocation follows the evaluation path', () {
      const draft = 'https://json-schema.org/draft/2020-12/schema';
      String keywordLocation(Map<String, Object?> source, Object value) =>
          (Ack.fromJsonSchema(source).safeParse(value).getError()
                  as JsonSchemaValidationError)
              .keywordLocation;

      test('separates propertyNames from additionalProperties', () {
        final schema = Ack.fromJsonSchema({
          r'$schema': draft,
          r'$defs': {
            'short': {'type': 'string', 'maxLength': 3},
          },
          'properties': {
            'names': {
              'propertyNames': {r'$ref': r'#/$defs/short'},
            },
            'values': {
              'additionalProperties': {r'$ref': r'#/$defs/short'},
            },
          },
        });
        JsonSchemaValidationError failure(Object value) =>
            schema.safeParse(value).getError() as JsonSchemaValidationError;

        final name = failure({
          'names': {'abcd': 'x'},
        });
        final value = failure({
          'values': {'abcd': 'abcd'},
        });
        expect(
          name.keywordLocation,
          r'/properties/names/propertyNames/$ref/maxLength',
        );
        expect(
          value.keywordLocation,
          r'/properties/values/additionalProperties/$ref/maxLength',
        );
        expect(name.pointer, value.pointer);
      });

      test('separates properties from additionalProperties', () {
        Map<String, Object?> source(Map<String, Object?> properties) => {
          r'$schema': draft,
          r'$defs': {'never': false},
          'properties': properties,
          'additionalProperties': {r'$ref': r'#/$defs/never'},
        };

        expect(
          keywordLocation(
            source({
              'a': {r'$ref': r'#/$defs/never'},
            }),
            {'a': 1},
          ),
          r'/properties/a/$ref',
        );
        expect(
          keywordLocation(source({'b': true}), {'a': 1}),
          r'/additionalProperties/$ref',
        );
      });

      test('includes the allOf branch index', () {
        expect(
          keywordLocation({
            'allOf': [
              {'type': 'integer'},
              {'minimum': 10},
            ],
          }, 5),
          '/allOf/1/minimum',
        );
      });

      test('names the if branch that ran', () {
        final source = {
          'if': {'type': 'string'},
          'then': {'maxLength': 1},
          'else': {'maximum': 1},
        };
        expect(keywordLocation(source, 'ab'), '/then/maxLength');
        expect(keywordLocation(source, 2), '/else/maximum');
      });

      test('includes items and stops at assertions on the node', () {
        expect(
          keywordLocation(
            {
              'items': {
                'anyOf': [
                  {'type': 'string'},
                  {'type': 'boolean'},
                ],
              },
            },
            ['x', 1],
          ),
          '/items/anyOf',
        );
      });

      test('escapes reference tokens without percent-encoding', () {
        expect(
          keywordLocation(
            {
              'properties': {
                'a/b': {
                  'properties': {
                    '~ %': {'type': 'string'},
                  },
                },
              },
            },
            {
              'a/b': {'~ %': 1},
            },
          ),
          '/properties/a~1b/properties/~0 %/type',
        );
      });

      test('is empty when the root schema is false', () {
        final error =
            Ack.fromJsonSchema(false).safeParse(42).getError()
                as JsonSchemaValidationError;
        expect(error.keywordLocation, isEmpty);
        expect(error.toMap(), containsPair('keywordLocation', ''));
      });

      test('appears in toMap', () {
        final error =
            Ack.fromJsonSchema({
                  'properties': {
                    'a': {r'$ref': r'#/$defs/s'},
                  },
                  r'$defs': {
                    's': {'type': 'string'},
                  },
                }).safeParse({'a': 1}).getError()
                as JsonSchemaValidationError;
        expect(
          error.toMap(),
          allOf(
            containsPair('keywordLocation', r'/properties/a/$ref/type'),
            containsPair('pointer', r'#/$defs/s/type'),
          ),
        );
      });
    });

    test('conditional reference cycles are nonproductive', () {
      for (final keyword in ['if', 'then', 'else']) {
        expect(
          () => Ack.fromJsonSchema({
            r'$defs': {
              'a': {
                'if': true,
                keyword: {r'$ref': r'#/$defs/a'},
              },
            },
            r'$ref': r'#/$defs/a',
          }),
          throwsA(
            isA<JsonSchemaImportException>()
                .having(
                  (e) => e.diagnostics.single.code,
                  'code',
                  'nonproductive_reference_cycle',
                )
                .having(
                  (e) => e.diagnostics.single.pointer,
                  'pointer',
                  '#/\$defs/a/$keyword/\$ref',
                ),
          ),
          reason: keyword,
        );
      }
    });

    test('nonproductive dynamicRef cycle points at the dynamic reference', () {
      expect(
        () => Ack.fromJsonSchema({r'$dynamicRef': '#'}),
        throwsA(
          isA<JsonSchemaImportException>()
              .having(
                (error) => error.diagnostics.single.code,
                'code',
                'nonproductive_reference_cycle',
              )
              .having(
                (error) => error.diagnostics.single.pointer,
                'pointer',
                r'#/$dynamicRef',
              ),
        ),
      );
    });

    test('nonproductive cycle points at the closing reference', () {
      expect(
        () => Ack.fromJsonSchema({
          r'$ref': r'#/$defs/a',
          r'$defs': {
            'a': {
              'anyOf': [
                {r'$ref': r'#/$defs/b'},
              ],
            },
            'b': {r'$ref': r'#/$defs/a'},
          },
        }),
        throwsA(
          isA<JsonSchemaImportException>()
              .having(
                (error) => error.diagnostics.single.code,
                'code',
                'nonproductive_reference_cycle',
              )
              .having(
                (error) => error.diagnostics.single.pointer,
                'pointer',
                r'#/$defs/b/$ref',
              ),
        ),
      );
    });

    test('dynamicRef cycle through an outer dynamic anchor is rejected', () {
      // Unlike its static target, the outer `$dynamicAnchor: a` is in the
      // dynamic scope when the inner `$dynamicRef` runs, and `allOf` leads
      // back to it on the same instance.
      expect(
        () => Ack.fromJsonSchema({
          r'$id': 'https://example.test/root',
          r'$dynamicAnchor': 'a',
          'allOf': [
            {r'$ref': 'inner'},
          ],
          r'$defs': {
            'inner': {
              r'$id': 'inner',
              r'$dynamicRef': '#a',
              r'$defs': {
                't': {r'$dynamicAnchor': 'a'},
              },
            },
          },
        }),
        throwsA(
          isA<JsonSchemaImportException>().having(
            (error) => error.diagnostics.single,
            'diagnostic',
            isA<JsonSchemaImportDiagnostic>()
                .having((d) => d.code, 'code', 'nonproductive_reference_cycle')
                .having((d) => d.keyword, 'keyword', r'$dynamicRef')
                .having(
                  (d) => d.pointer,
                  'pointer',
                  r'#/$defs/inner/$dynamicRef',
                ),
          ),
        ),
      );
    });

    test('dynamicRef that descends into an instance still imports', () {
      final schema = Ack.fromJsonSchema({
        r'$id': 'https://example.test/strict-tree',
        r'$dynamicAnchor': 'node',
        r'$ref': 'tree',
        'unevaluatedProperties': false,
        r'$defs': {
          'tree': {
            r'$id': 'tree',
            r'$dynamicAnchor': 'node',
            'type': 'object',
            'properties': {
              'data': true,
              'children': {
                'type': 'array',
                'items': {r'$dynamicRef': '#node'},
              },
            },
          },
        },
      });

      expect(
        schema.safeParse({
          'data': 1,
          'children': [
            {'data': 2},
          ],
        }).isOk,
        isTrue,
      );
      expect(
        schema.safeParse({
          'children': [
            {'daat': 2},
          ],
        }).isFail,
        isTrue,
      );
    });

    test('contains and then report their failure locations', () {
      final schema = Ack.fromJsonSchema({
        'properties': {
          'tags': {
            'contains': {'const': 'x'},
          },
          'pet': {
            'if': {
              'properties': {
                'kind': {'const': 'dog'},
              },
            },
            'then': {
              'required': ['breed'],
            },
          },
        },
      });
      final noMatch = schema.safeParse({
        'tags': ['y'],
      }).getError();
      expect(noMatch.path, '#/tags');
      expect(
        noMatch,
        isA<JsonSchemaValidationError>()
            .having((e) => e.keyword, 'keyword', 'contains')
            .having((e) => e.pointer, 'pointer', '#/properties/tags/contains'),
      );

      final thenError = schema.safeParse({
        'pet': {'kind': 'dog'},
      }).getError();
      expect(thenError.path, '#/pet/breed');
      expect(
        thenError,
        isA<JsonSchemaValidationError>()
            .having((e) => e.keyword, 'keyword', 'required')
            .having(
              (e) => e.pointer,
              'pointer',
              '#/properties/pet/then/required',
            ),
      );
    });

    test(
      'uniqueItems reports its failure at the array, as native lists do',
      () {
        final schema = Ack.fromJsonSchema({
          'uniqueItems': true,
          'properties': {
            'tags': {'uniqueItems': true},
          },
        });
        final native = Ack.list(Ack.integer()).unique();
        final root = schema.safeParse([1, 2, 1]).getError();
        expect(root.path, native.safeParse([1, 2, 1]).getError().path);
        expect(root.path, '#');
        expect(root.value, [1, 2, 1]);
        expect(
          root,
          isA<JsonSchemaValidationError>()
              .having((e) => e.keyword, 'keyword', 'uniqueItems')
              .having((e) => e.pointer, 'pointer', '#/uniqueItems'),
        );

        final nested = schema.safeParse({
          'tags': ['a', 'b', 'a'],
        }).getError();
        expect(nested.path, '#/tags');
        expect(nested.value, ['a', 'b', 'a']);
      },
    );

    test('supports Draft-07 dialect URIs under the supported subset and round-trips format assertions', () {
      final schema = Ack.fromJsonSchema({
        r'$schema': 'http://json-schema.org/draft-07/schema#',
        'type': 'object',
        'properties': {
          'email': {'type': 'string', 'format': 'email'},
        },
        'unevaluatedProperties': false,
      }, assertFormats: true);

      expect(schema.safeParse({'email': 'alice@example.com'}).isOk, isTrue);
      expect(
        schema.safeParse({'email': 'alice@example.com', 'extra': 123}).isFail,
        isTrue,
      );
      expect(schema.safeParse({'email': 'invalid'}).isFail, isTrue);

      final roundTripped = Ack.fromJsonSchema(schema.toJsonSchema());
      expect(
        roundTripped.safeParse({'email': 'alice@example.com'}).isOk,
        isTrue,
      );
      expect(
        roundTripped.safeParse({
          'email': 'alice@example.com',
          'extra': 123,
        }).isFail,
        isTrue,
      );
      expect(roundTripped.safeParse({'email': 'invalid'}).isFail, isTrue);
    });

    test('ImportedJsonSchema equality and hashCode include baseUri and external documents', () {
      final docA = Ack.fromJsonSchema(
        {r'$ref': 'other.json'},
        baseUri: Uri.parse('https://example.test/a/root.json'),
        documents: {
          Uri.parse('https://example.test/a/other.json'): {'type': 'string'},
        },
      );
      final docB = Ack.fromJsonSchema(
        {r'$ref': 'other.json'},
        baseUri: Uri.parse('https://example.test/a/root.json'),
        documents: {
          Uri.parse('https://example.test/a/other.json'): {'type': 'integer'},
        },
      );
      final docSameAsA = Ack.fromJsonSchema(
        {r'$ref': 'other.json'},
        baseUri: Uri.parse('https://example.test/a/root.json'),
        documents: {
          Uri.parse('https://example.test/a/other.json'): {'type': 'string'},
        },
      );
      final docDifferentBase = Ack.fromJsonSchema(
        {r'$ref': 'other.json'},
        baseUri: Uri.parse('https://example.test/b/root.json'),
        documents: {
          Uri.parse('https://example.test/b/other.json'): {'type': 'string'},
        },
      );

      expect(docA, equals(docSameAsA));
      expect(docA.hashCode, equals(docSameAsA.hashCode));
      expect(docA, isNot(equals(docB)));
      expect(docA, isNot(equals(docDifferentBase)));
    });

    test(
      'custom vocabularies can disable applicator and unevaluated keywords',
      () {
        final withoutUnevaluated = Ack.fromJsonSchema(
          {
            r'$schema': 'https://example.test/meta/no-unevaluated',
            'type': 'object',
            'properties': {
              'a': {'type': 'string'},
            },
            'unevaluatedProperties': false,
            'items': {'type': 'integer'},
            'unevaluatedItems': false,
          },
          documents: {
            Uri.parse('https://example.test/meta/no-unevaluated'): {
              r'$id': 'https://example.test/meta/no-unevaluated',
              r'$schema': 'https://json-schema.org/draft/2020-12/schema',
              r'$vocabulary': {
                'https://json-schema.org/draft/2020-12/vocab/core': true,
                'https://json-schema.org/draft/2020-12/vocab/applicator': true,
                'https://json-schema.org/draft/2020-12/vocab/validation': true,
              },
            },
          },
        );
        expect(
          withoutUnevaluated.safeParse({'a': 'ok', 'extra': 1}).isOk,
          isTrue,
        );
        expect(withoutUnevaluated.safeParse({'a': 1}).isFail, isTrue);

        final withoutApplicator = Ack.fromJsonSchema(
          {
            r'$schema': 'https://example.test/meta/no-applicator',
            'type': 'object',
            'allOf': [
              {r'$ref': '#'},
              false,
            ],
            'not': true,
            'properties': {'a': false},
          },
          documents: {
            Uri.parse('https://example.test/meta/no-applicator'): {
              r'$id': 'https://example.test/meta/no-applicator',
              r'$schema': 'https://json-schema.org/draft/2020-12/schema',
              r'$vocabulary': {
                'https://json-schema.org/draft/2020-12/vocab/core': true,
                'https://json-schema.org/draft/2020-12/vocab/validation': true,
              },
            },
          },
        );
        expect(withoutApplicator.safeParse({'a': 123}).isOk, isTrue);
        expect(withoutApplicator.safeParse('not-an-object').isFail, isTrue);
      },
    );

    test('export rewrites references targeting the root retrieval URI when root declares a different \$id', () {
      final schema = Ack.fromJsonSchema({
        r'$id': 'https://example.test/canonical/schema.json',
        r'$defs': {
          'Value': {'type': 'string'},
        },
        r'$ref': 'https://example.test/retrieval/root.json#/\$defs/Value',
      }, baseUri: Uri.parse('https://example.test/retrieval/root.json'));

      final exported = schema.toJsonSchema();
      expect(
        exported[r'$ref'],
        'https://example.test/canonical/schema.json#/\$defs/Value',
      );
      final reimported = Ack.fromJsonSchema(exported);
      expect(reimported.safeParse('hello').isOk, isTrue);
      expect(reimported.safeParse(42).isFail, isTrue);
    });

    test('assertFormats validates numeric formats on numbers and ignores them on strings', () {
      final int32Schema = Ack.fromJsonSchema({
        'format': 'int32',
      }, assertFormats: true);
      expect(int32Schema.safeParse(2147483647).isOk, isTrue);
      expect(int32Schema.safeParse(-2147483648).isOk, isTrue);
      expect(int32Schema.safeParse(2147483648).isFail, isTrue);
      expect(int32Schema.safeParse(1.5).isFail, isTrue);
      expect(int32Schema.safeParse('not-a-number').isOk, isTrue);

      final uint64Schema = Ack.fromJsonSchema({
        'format': 'uint64',
      }, assertFormats: true);
      expect(uint64Schema.safeParse(0).isOk, isTrue);
      expect(uint64Schema.safeParse(-1).isFail, isTrue);
      expect(uint64Schema.safeParse(18446744073709551616.0).isFail, isTrue);

      final floatSchema = Ack.fromJsonSchema({
        'format': 'float',
      }, assertFormats: true);
      expect(floatSchema.safeParse(1.5).isOk, isTrue);
      expect(floatSchema.safeParse(1e40).isFail, isTrue);
    });

    test(
      'date-time format assertion enforces RFC 3339 leap-second calendar dates',
      () {
        final schema = Ack.fromJsonSchema({
          'type': 'string',
          'format': 'date-time',
        }, assertFormats: true);

        expect(schema.safeParse('1990-12-31T23:59:60Z').isOk, isTrue);
        expect(schema.safeParse('1990-12-31T15:59:60-08:00').isOk, isTrue);
        expect(schema.safeParse('2030-06-30T23:59:60Z').isFail, isTrue);
        expect(schema.safeParse('2024-03-15T23:59:60Z').isFail, isTrue);
      },
    );

    test('nullable imported root relocates root pointers inside referenced extension containers and ignores dormant malformed refs', () {
      final schema = Ack.fromJsonSchema({
        'type': 'object',
        'properties': {
          'value': {'type': 'string'},
          'viaExtension': {r'$ref': '#/x-ext/target'},
        },
        'x-ext': {
          'target': {r'$ref': '#/properties/value'},
        },
        r'$defs': {
          'Dormant': {r'$ref': '#/%FF'},
        },
      }).nullable();

      final exported = schema.toJsonSchema();
      final reimported = Ack.fromJsonSchema(exported);
      expect(reimported.safeParse(null).isOk, isTrue);
      expect(
        reimported.safeParse({'value': 'a', 'viaExtension': 'b'}).isOk,
        isTrue,
      );
      expect(
        reimported.safeParse({'value': 'a', 'viaExtension': 123}).isFail,
        isTrue,
      );
    });
  });
}

final class _OnlyStrings extends Constraint<Object>
    with Validator<Object>, JsonSchemaSpec<Object> {
  const _OnlyStrings()
    : super(
        constraintKey: 'only_strings',
        description: 'Only strings are accepted.',
      );

  @override
  bool isValid(Object value) => value is String;

  @override
  String buildMessage(Object value) => description;

  @override
  Map<String, Object?> toJsonSchema() => {'type': 'string'};
}

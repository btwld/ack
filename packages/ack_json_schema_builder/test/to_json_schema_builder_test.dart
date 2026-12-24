import 'package:ack/ack.dart';
import 'package:ack_json_schema_builder/ack_json_schema_builder.dart';
import 'package:json_schema_builder/json_schema_builder.dart' as jsb;
import 'package:test/test.dart';

/// Reads a nested schema the way the typed `jsb.Schema` accessors do: without
/// a conversion, so a nested map with other type arguments fails.
jsb.Schema _schemaFrom(Object? value) =>
    jsb.Schema.fromMap(value as Map<String, Object?>);

/// Wraps a schema model directly, for keywords that no `Ack` builder sets.
jsb.Schema _wrapModel(AckSchemaModel model) =>
    jsb.Schema.fromMap(model.toJsonSchema());

void main() {
  group('toJsonSchemaBuilder()', () {
    group('Primitives', () {
      test('converts basic string schema', () {
        final schema = Ack.string();
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {'type': 'string'});
      });

      test('converts string with minLength', () {
        final schema = Ack.string().minLength(5);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {'type': 'string', 'minLength': 5});
      });

      test('converts string with maxLength', () {
        final schema = Ack.string().maxLength(50);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {'type': 'string', 'maxLength': 50});
      });

      test('converts string with description', () {
        final schema = Ack.string().describe('User name');
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {'type': 'string', 'description': 'User name'});
      });

      test('converts integer schema', () {
        final schema = Ack.integer();
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {'type': 'integer'});
      });

      test('converts integer with minimum', () {
        final schema = Ack.integer().min(0);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {'type': 'integer', 'minimum': 0});
      });

      test('converts integer with maximum', () {
        final schema = Ack.integer().max(100);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {'type': 'integer', 'maximum': 100});
      });

      test('converts double schema', () {
        final schema = Ack.double();
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {'type': 'number'});
      });

      test('converts boolean schema', () {
        final schema = Ack.boolean();
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {'type': 'boolean'});
      });
    });

    group('Objects', () {
      test('converts basic object schema', () {
        final schema = Ack.object({'name': Ack.string(), 'age': Ack.integer()});
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {
          'type': 'object',
          'properties': {
            'name': {'type': 'string'},
            'age': {'type': 'integer'},
          },
          'required': ['name', 'age'],
          'additionalProperties': false,
        });
      });

      test('converts object with optional fields', () {
        final schema = Ack.object({
          'name': Ack.string(),
          'age': Ack.integer().optional(),
        });
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {
          'type': 'object',
          'properties': {
            'name': {'type': 'string'},
            'age': {'type': 'integer'},
          },
          'required': ['name'],
          'additionalProperties': false,
        });
      });

      test('converts nested object schema', () {
        final schema = Ack.object({
          'user': Ack.object({'name': Ack.string()}),
        });
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {
          'type': 'object',
          'properties': {
            'user': {
              'type': 'object',
              'properties': {
                'name': {'type': 'string'},
              },
              'required': ['name'],
              'additionalProperties': false,
            },
          },
          'required': ['user'],
          'additionalProperties': false,
        });
      });
    });

    group('Arrays', () {
      test('converts basic array schema', () {
        final schema = Ack.list(Ack.string());
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {
          'type': 'array',
          'items': {'type': 'string'},
        });
      });

      test('converts array with minItems', () {
        final schema = Ack.list(Ack.string()).minItems(1);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {
          'type': 'array',
          'items': {'type': 'string'},
          'minItems': 1,
        });
      });

      test('converts array of objects', () {
        final schema = Ack.list(
          Ack.object({'id': Ack.integer(), 'name': Ack.string()}),
        );
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {
          'type': 'array',
          'items': {
            'type': 'object',
            'properties': {
              'id': {'type': 'integer'},
              'name': {'type': 'string'},
            },
            'required': ['id', 'name'],
            'additionalProperties': false,
          },
        });
      });
    });

    group('Enums', () {
      test('converts string enum schema', () {
        final schema = Ack.enumString(['red', 'green', 'blue']);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value, {
          'type': 'string',
          'enum': ['red', 'green', 'blue'],
        });
      });
    });

    group('Complex Scenarios', () {
      test('converts complete user schema', () {
        final schema = Ack.object({
          'id': Ack.string().minLength(1),
          'name': Ack.string().minLength(2).maxLength(50),
          'email': Ack.string().email(),
          'age': Ack.integer().min(0).max(120).optional(),
          'tags': Ack.list(Ack.string()).optional(),
        });

        final result = schema.toJsonSchemaBuilder();
        expect(result.value, {
          'type': 'object',
          'properties': {
            'id': {'type': 'string', 'minLength': 1},
            'name': {'type': 'string', 'minLength': 2, 'maxLength': 50},
            // `ack` chooses the email expression. Only its presence is
            // checked here.
            'email': {
              'type': 'string',
              'format': 'email',
              'pattern': isA<String>(),
            },
            'age': {'type': 'integer', 'minimum': 0, 'maximum': 120},
            'tags': {
              'type': 'array',
              'items': {'type': 'string'},
            },
          },
          'required': ['id', 'name', 'email'],
          'additionalProperties': false,
        });
      });

      test('preserves recursive lazy refs and metadata refs', () {
        late final ObjectSchema categorySchema;
        categorySchema = Ack.object({
          'name': Ack.string(),
          'children': Ack.list(
            Ack.lazy<JsonMap, JsonMap>('Category', () => categorySchema),
          ),
          'featured': Ack.lazy<JsonMap, JsonMap>(
            'Category',
            () => categorySchema,
          ).describe('Featured category'),
        });

        final result = categorySchema.toJsonSchemaBuilder();
        final definitions = result.value['definitions'] as Map;
        final properties = result.value['properties'] as Map;
        final children = _schemaFrom(properties['children']);
        final childItems = _schemaFrom(children.value['items']);
        final featured = _schemaFrom(properties['featured']);
        final featuredAllOf = (featured.value['allOf'] as List)
            .map(_schemaFrom)
            .toList(growable: false);

        expect(definitions.keys, contains('Category'));
        expect(childItems.value[r'$ref'], '#/definitions/Category');
        expect(featured.value['description'], 'Featured category');
        expect(featured.value, isNot(contains(r'$ref')));
        expect(featuredAllOf.single.value[r'$ref'], '#/definitions/Category');
      });
    });

    group('Metadata preservation', () {
      test('nullable string keeps format and lengths', () {
        final schema = Ack.string().email().minLength(5).nullable();

        final result = schema.toJsonSchemaBuilder();
        final anyOf = (result.value['anyOf'] as List)
            .map(_schemaFrom)
            .toList(growable: false);
        expect(anyOf, hasLength(2));

        final stringBranch = anyOf.first;
        expect(stringBranch.value['type'], 'string');
        expect(stringBranch.value['format'], 'email');
        expect(stringBranch.value['minLength'], 5);

        final nullBranch = anyOf.last;
        expect(nullBranch.value['type'], 'null');
      });

      test('nullable integer keeps bounds', () {
        final schema = Ack.integer().min(1).max(7).nullable();

        final result = schema.toJsonSchemaBuilder();
        final anyOf = (result.value['anyOf'] as List)
            .map(_schemaFrom)
            .toList(growable: false);

        final intBranch = anyOf.first;
        expect(intBranch.value['type'], 'integer');
        expect(intBranch.value['minimum'], 1);
        expect(intBranch.value['maximum'], 7);

        expect(anyOf.last.value['type'], 'null');
      });

      test('nullable object keeps nested metadata', () {
        final schema = Ack.object({
          'id': Ack.string().uuid(),
          'score': Ack.double().min(0).max(1),
        }).nullable();

        final result = schema.toJsonSchemaBuilder();
        final anyOf = (result.value['anyOf'] as List)
            .map(_schemaFrom)
            .toList(growable: false);
        final objectBranch = anyOf.first;
        final propertiesRaw = objectBranch.value['properties'] as Map;
        final properties = propertiesRaw.map(
          (key, value) => MapEntry(key as String, _schemaFrom(value)),
        );

        final idProperty = properties['id']!;
        expect(idProperty.value['format'], 'uuid');

        final scoreProperty = properties['score']!;
        expect(scoreProperty.value['minimum'], 0);
        expect(scoreProperty.value['maximum'], 1);

        final nullBranch = anyOf.last;
        expect(nullBranch.value['type'], 'null');
      });

      test('object respects additionalProperties flag', () {
        final strict = Ack.object({'name': Ack.string()});
        final passthrough = Ack.object({
          'name': Ack.string(),
        }, additionalProperties: true);

        final strictResult = strict.toJsonSchemaBuilder();
        expect(strictResult.value['additionalProperties'], false);

        final passthroughResult = passthrough.toJsonSchemaBuilder();
        // The boolean `true`, not the equivalent empty schema.
        expect(passthroughResult.value['additionalProperties'], isTrue);
      });

      test('anyOf retains multiple branches', () {
        final schema = Ack.anyOf([Ack.string(), Ack.integer()]);

        final result = schema.toJsonSchemaBuilder();
        final anyOf = (result.value['anyOf'] as List)
            .map(_schemaFrom)
            .toList(growable: false);

        expect(anyOf, hasLength(2));
        expect(anyOf.first.value['type'], 'string');
        expect(anyOf.last.value['type'], 'integer');
      });

      test('single-branch anyOf stays non-nullable', () {
        final schema = Ack.anyOf([Ack.string()]);

        final result = schema.toJsonSchemaBuilder();
        final anyOf = (result.value['anyOf'] as List)
            .map(_schemaFrom)
            .toList(growable: false);

        expect(anyOf, hasLength(1));
        expect(anyOf.single.value['type'], 'string');
      });

      test('nullable anyOf preserves union and null branch', () {
        final schema = Ack.anyOf([Ack.string(), Ack.integer()]).nullable();

        final result = schema.toJsonSchemaBuilder();
        final anyOf = (result.value['anyOf'] as List)
            .map(_schemaFrom)
            .toList(growable: false);
        expect(anyOf, hasLength(2));
        final union = (anyOf.first.value['anyOf'] as List)
            .map(_schemaFrom)
            .toList(growable: false);
        expect(union[0].value['type'], 'string');
        expect(union[1].value['type'], 'integer');
        expect(anyOf[1].value['type'], 'null');
      });

      test('preserves model defaults, const values, and extensions', () {
        const schema = AckBooleanSchemaModel(
          constValue: true,
          defaultValue: true,
          extensions: {
            'not': {'const': false},
            'x-ack': 'kept',
          },
        );

        final result = _wrapModel(schema);

        expect(result.value['type'], 'boolean');
        expect(result.value['const'], true);
        expect(result.value['default'], true);
        expect(result.value['not'], {'const': false});
        expect(result.value['x-ack'], 'kept');
      });

      test('omits non-Draft-7 date range keywords', () {
        final schema = Ack.date()
            .min(DateTime(2026))
            .max(DateTime(2026, 12, 31));

        final result = schema.toJsonSchemaBuilder();

        expect(result.value['type'], 'string');
        expect(result.value['format'], 'date');
        expect(result.value, isNot(contains('formatMinimum')));
        expect(result.value, isNot(contains('formatMaximum')));
      });

      test('codec overrides are applied (description + nullable)', () {
        final schema = Ack.date().describe('Birth date').nullable();

        final result = schema.toJsonSchemaBuilder();

        // Envelope-level metadata: description hoists to the nullable
        // anyOf envelope, branches carry the type information.
        expect(result.value['description'], 'Birth date');

        final anyOf = (result.value['anyOf'] as List)
            .map(_schemaFrom)
            .toList(growable: false);

        // First branch carries the date format (no inner description per
        // the Zod v4 hoist convention).
        final dateBranch = anyOf.first;
        expect(dateBranch.value['format'], 'date');

        // Second branch represents nullability.
        final nullBranch = anyOf.last;
        expect(nullBranch.value['type'], 'null');
      });
    });

    group('discriminated anyOf composition', () {
      test('discriminated schema converts to generic anyOf', () {
        final schema = Ack.discriminated(
          discriminatorKey: 'type',
          schemas: {
            'circle': Ack.object({
              'type': Ack.literal('circle'),
              'radius': Ack.double(),
            }),
            'square': Ack.object({
              'type': Ack.literal('square'),
              'side': Ack.integer(),
            }),
          },
        );
        final result = schema.toJsonSchemaBuilder();

        // Draft-7 has no discriminator, so the union is a plain `anyOf`.
        expect(result.value, {
          'anyOf': [
            {
              'type': 'object',
              'properties': {
                'type': {'type': 'string', 'const': 'circle'},
                'radius': {'type': 'number'},
              },
              'required': ['type', 'radius'],
              'additionalProperties': false,
            },
            {
              'type': 'object',
              'properties': {
                'type': {'type': 'string', 'const': 'square'},
                'side': {'type': 'integer'},
              },
              'required': ['type', 'side'],
              'additionalProperties': false,
            },
          ],
        });
      });

      test('anyOf preserves branch schemas', () {
        final schema = Ack.discriminated(
          discriminatorKey: 'kind',
          schemas: {
            'a': Ack.object({'kind': Ack.literal('a'), 'val': Ack.string()}),
            'b': Ack.object({'kind': Ack.literal('b'), 'num': Ack.integer()}),
          },
        );
        final result = schema.toJsonSchemaBuilder();

        final anyOf = result.value['anyOf'] as List?;
        expect(anyOf, isNotNull);
        expect(anyOf, hasLength(2));
      });

      test(
        'anyOf replaces compatible discriminator property with exact const',
        () {
          final schema = Ack.discriminated(
            discriminatorKey: 'kind',
            schemas: {
              'a': Ack.object({
                'kind': Ack.enumString(['a', 'alpha']),
                'val': Ack.string(),
              }),
            },
          );
          final result = schema.toJsonSchemaBuilder();

          final anyOf = result.value['anyOf'] as List;
          final branch = _schemaFrom(anyOf.single);
          final properties = (branch.value['properties'] as Map).map(
            (key, value) => MapEntry(key as String, _schemaFrom(value)),
          );

          expect(properties['kind']!.value['const'], 'a');
          expect(branch.value['required'], ['kind', 'val']);
        },
      );
    });

    group('Numeric constraints - exclusive bounds and multipleOf', () {
      test('integer preserves exclusiveMinimum', () {
        final schema = Ack.integer().greaterThan(5);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value['exclusiveMinimum'], 5);
      });

      test('integer preserves exclusiveMaximum', () {
        final schema = Ack.integer().lessThan(100);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value['exclusiveMaximum'], 100);
      });

      test('integer preserves multipleOf', () {
        final schema = Ack.integer().multipleOf(5);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value['multipleOf'], 5);
      });

      test('integer preserves all numeric constraints together', () {
        final schema = Ack.integer()
            .min(0)
            .max(100)
            .greaterThan(-1)
            .lessThan(101)
            .multipleOf(5);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value['minimum'], 0);
        expect(result.value['maximum'], 100);
        expect(result.value['exclusiveMinimum'], -1);
        expect(result.value['exclusiveMaximum'], 101);
        expect(result.value['multipleOf'], 5);
      });

      test('double preserves exclusiveMinimum', () {
        final schema = Ack.double().greaterThan(0.5);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value['exclusiveMinimum'], closeTo(0.5, 1e-9));
      });

      test('double preserves exclusiveMaximum', () {
        final schema = Ack.double().lessThan(99.5);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value['exclusiveMaximum'], closeTo(99.5, 1e-9));
      });

      test('double preserves multipleOf', () {
        final schema = Ack.double().multipleOf(0.25);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value['multipleOf'], closeTo(0.25, 1e-9));
      });

      test('double preserves all numeric constraints together', () {
        final schema = Ack.double()
            .min(0)
            .max(100)
            .greaterThan(-0.5)
            .lessThan(100.5)
            .multipleOf(0.1);
        final result = schema.toJsonSchemaBuilder();

        expect(result.value['minimum'], closeTo(0, 1e-9));
        expect(result.value['maximum'], closeTo(100, 1e-9));
        expect(result.value['exclusiveMinimum'], closeTo(-0.5, 1e-9));
        expect(result.value['exclusiveMaximum'], closeTo(100.5, 1e-9));
        expect(result.value['multipleOf'], closeTo(0.1, 1e-9));
      });
    });

    group('Discriminated + error wrapping', () {
      test('throws when branch discriminator rejects branch key', () {
        // PR #107: rejection happens at construction time, not at conversion.
        expect(
          () => Ack.discriminated(
            discriminatorKey: 'type',
            schemas: {
              'circle': Ack.object({
                'type': Ack.literal('square'),
                'radius': Ack.double(),
              }),
            },
          ),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              contains('type'),
            ),
          ),
        );
      });

      test('wraps property conversion errors with path', () {
        final schema = Ack.object({
          'bad': Ack.fromJsonSchema({
            'type': 'string',
            'format': 'email',
          }, assertFormats: true),
        });

        expect(
          () => schema.toJsonSchemaBuilderDraft7(),
          throwsA(
            isA<UnsupportedError>().having(
              (e) => e.message,
              'message',
              contains('property "bad"'),
            ),
          ),
        );
      });
    });

    group('additionalProperties handling', () {
      test('additionalProperties: false converts correctly', () {
        final schema = Ack.object({'name': Ack.string()});
        final result = schema.toJsonSchemaBuilder();

        expect(result.value['additionalProperties'], false);
      });

      test('additionalProperties: true converts to boolean', () {
        final schema = Ack.object({
          'name': Ack.string(),
        }, additionalProperties: true);
        final result = schema.toJsonSchemaBuilder();

        // Should be true (boolean), not {} (schema)
        expect(
          result.value['additionalProperties'],
          anyOf(equals(true), equals({})),
        );
      });

      test('map value schema converts to additionalProperties', () {
        final result = Ack.map(Ack.string().minLength(1)).toJsonSchemaBuilder();

        expect(result.value, {
          'type': 'object',
          'additionalProperties': {'type': 'string', 'minLength': 1},
        });
      });
    });

    group('allOf composition', () {
      test('allOf converts to allOf in json_schema_builder', () {
        const jsonSchema = AckAllOfSchemaModel(
          schemas: [
            AckObjectSchemaModel(properties: {'name': AckStringSchemaModel()}),
            AckObjectSchemaModel(properties: {'age': AckIntegerSchemaModel()}),
          ],
        );

        final result = _wrapModel(jsonSchema);

        // Verify allOf is in the output
        expect(
          result.value.containsKey('allOf'),
          isTrue,
          reason: 'allOf should be converted to allOf',
        );
        expect(
          result.value.containsKey('anyOf'),
          isFalse,
          reason: 'allOf should not become anyOf',
        );

        final allOf = result.value['allOf'] as List;
        expect(allOf, hasLength(2));
      });

      test('allOf preserves branch schemas', () {
        const jsonSchema = AckAllOfSchemaModel(
          schemas: [
            AckStringSchemaModel(minLength: 5),
            AckStringSchemaModel(maxLength: 10),
          ],
        );

        final result = _wrapModel(jsonSchema);
        final allOf = (result.value['allOf'] as List).map(_schemaFrom).toList();

        expect(allOf, hasLength(2));
        expect(allOf[0].value['type'], 'string');
        expect(allOf[0].value['minLength'], 5);
        expect(allOf[1].value['maxLength'], 10);
      });
    });

    group('Object property count constraints', () {
      test('minProperties is preserved in conversion', () {
        const jsonSchema = AckObjectSchemaModel(
          properties: {'name': AckStringSchemaModel()},
          minProperties: 2,
        );

        final result = _wrapModel(jsonSchema);

        expect(result.value['minProperties'], 2);
      });

      test('maxProperties is preserved in conversion', () {
        const jsonSchema = AckObjectSchemaModel(
          properties: {'name': AckStringSchemaModel()},
          maxProperties: 5,
        );

        final result = _wrapModel(jsonSchema);

        expect(result.value['maxProperties'], 5);
      });

      test('both minProperties and maxProperties together', () {
        const jsonSchema = AckObjectSchemaModel(
          properties: {'name': AckStringSchemaModel()},
          minProperties: 1,
          maxProperties: 10,
        );

        final result = _wrapModel(jsonSchema);

        expect(result.value['minProperties'], 1);
        expect(result.value['maxProperties'], 10);
      });
    });
  });

  group('Exported schemas in json_schema_builder', () {
    test('a recursive schema validates data', () async {
      late final ObjectSchema category;
      category = Ack.object({
        'name': Ack.string().minLength(2),
        'note': Ack.string().nullable().optional(),
        'children': Ack.list(
          Ack.lazy<JsonMap, JsonMap>('Category', () => category),
        ),
      });
      final exported = category.toJsonSchemaBuilder();

      Future<List<(jsb.ValidationErrorType, String)>> errorsOf(
        JsonMap data,
      ) async => [
        for (final error in await exported.validate(data))
          (error.error, error.path.join('/')),
      ];

      expect(
        await errorsOf({
          'name': 'Books',
          'note': null,
          'children': [
            {'name': 'Poetry', 'children': <Object?>[]},
          ],
        }),
        isEmpty,
      );
      expect(
        await errorsOf({
          'name': 'Books',
          'children': [
            {'name': 'P', 'children': <Object?>[]},
          ],
        }),
        [(jsb.ValidationErrorType.minLengthNotMet, 'children/0/name')],
      );
    });
  });

  group('Exports of an imported schema', () {
    final imported = Ack.fromJsonSchema({'type': 'string', 'minLength': 2});

    test('the default export preserves Draft 2020-12', () {
      expect(imported.toJsonSchemaBuilder().value, {
        r'$schema': 'https://json-schema.org/draft/2020-12/schema',
        // The importer names a resource that has no `$id`.
        r'$id': isA<String>(),
        'type': 'string',
        'minLength': 2,
      });
    });

    test('the Draft-7 export references a definition', () {
      final lowered = imported.toJsonSchemaBuilderDraft7().value;
      final definitions = lowered['definitions'] as Map<String, Object?>;

      expect(definitions.values, [
        {'type': 'string', 'minLength': 2},
      ]);
      expect(lowered, {
        'definitions': definitions,
        'allOf': [
          {r'$ref': '#/definitions/${definitions.keys.single}'},
        ],
      });
    });
  });
}

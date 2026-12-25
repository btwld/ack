import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  test('reused models render independent maps with all metadata', () {
    const field = AckStringSchemaModel(
      title: 'Name',
      description: 'Display name',
      defaultValue: 'Anonymous',
      minLength: 1,
      extensions: {'x-tag': 42},
    );
    const model = AckObjectSchemaModel(properties: {'a': field, 'b': field});
    final properties = model.toJsonSchema()['properties']! as Map;
    (properties['a'] as Map)['title'] = 'Changed';
    expect(properties['b'], {
      'type': 'string',
      'minLength': 1,
      'title': 'Name',
      'description': 'Display name',
      'default': 'Anonymous',
      'x-tag': 42,
    });
    expect(field.toJsonSchema(), properties['b']);
  });

  test('nullable raw schemas do not require a resource ID', () {
    const model = AckRawSchemaModel(schema: {'type': 'string'}, nullable: true);
    expect(model.toJsonSchema(), {
      'anyOf': [
        {'type': 'string'},
        {'type': 'null'},
      ],
    });
  });

  for (final keyword in [r'$ref', r'$dynamicRef']) {
    test('nullable public raw schema relocates nested $keyword pointers', () {
      final model = AckRawSchemaModel(
        nullable: true,
        schema: {
          'type': 'object',
          'properties': {
            'a': {'type': 'string'},
            'b': {keyword: '#/properties/a'},
            'default': {keyword: '#/properties/a'},
          },
        },
      );
      final restored = Ack.fromJsonSchema(model.toJsonSchema());
      expect(restored.safeParse(null).isOk, isTrue);
      expect(restored.safeParse({'b': 'ok', 'default': 'ok'}).isOk, isTrue);
      expect(restored.safeParse({'b': 1}).isFail, isTrue);
      expect(restored.safeParse({'default': 1}).isFail, isTrue);
    });
  }

  test('nullable public raw schema keeps recursive refs on the source', () {
    const model = AckRawSchemaModel(
      nullable: true,
      schema: {
        'type': 'object',
        'properties': {
          'child': {r'$ref': '#'},
        },
      },
    );
    final restored = Ack.fromJsonSchema(model.toJsonSchema());
    expect(restored.safeParse(null).isOk, isTrue);
    expect(restored.safeParse({'child': <String, Object?>{}}).isOk, isTrue);
    expect(restored.safeParse({'child': null}).isFail, isTrue);
  });

  for (final id in ['https://example.test/root#', 'nested/root#']) {
    test('nullable public raw schema relocates refs at $id', () {
      final model = AckRawSchemaModel(
        nullable: true,
        schema: {
          r'$id': id,
          r'$ref': '#/allOf/0',
          'allOf': [
            {'type': 'string'},
          ],
        },
      );
      final restored = Ack.fromJsonSchema(model.toJsonSchema());
      expect(restored.safeParse(null).isOk, isTrue);
      expect(restored.safeParse('ok').isOk, isTrue);
      expect(restored.safeParse(1).isFail, isTrue);
    });
  }

  test('nullable public raw schema preserves instance keyword values', () {
    const literal = {r'$ref': '#', r'$dynamicRef': '#/properties/a'};
    const property = {
      'const': literal,
      'enum': [literal],
      'examples': [literal],
      'default': literal,
    };
    const model = AckRawSchemaModel(
      nullable: true,
      schema: {
        'type': 'object',
        'properties': {'a': property},
      },
    );
    final exported = model.toJsonSchema();
    expect(_resolvePointer(exported, '#/anyOf/0/properties/a'), property);
    final restored = Ack.fromJsonSchema(exported);
    expect(restored.safeParse({'a': literal}).isOk, isTrue);
  });

  test('nested schema model warnings report their JSON Pointer', () {
    final model = Ack.object({
      'a/b~c': Ack.object({'x': Ack.any()}),
    }).toSchemaModel();
    expect(model.allWarnings.single.path, '#/properties/a~1b~0c/properties/x');
    expect(model.allWarnings.single.message, contains('JSON-safe values'));
  });

  test(
    'allWarnings rebases paths and reports definitions before descendants',
    () {
      final built =
          Ack.object({
                'a/b~ c': Ack.any(),
                'lazy': Ack.lazy(
                  'Node',
                  () => Ack.object({'payload': Ack.any()}),
                ),
              }).toSchemaModel()
              as AckObjectSchemaModel;
      expect(built.warnings, isEmpty);
      expect(built.properties!['a/b~ c']!.warnings.single.path, isNull);

      final model = AckObjectSchemaModel(
        properties: {
          'scope': built.withWarnings([
            const AckSchemaModelWarning(
              code: 'local',
              message: 'Local warning',
            ),
            const AckSchemaModelWarning(
              code: 'relative',
              message: 'Relative warning',
              path: '#/properties/a~1b~0 c',
            ),
            const AckSchemaModelWarning(
              code: 'custom',
              message: 'Custom warning',
              path: 'custom:warning',
            ),
          ]),
        },
      );
      expect(model.allWarnings.map((warning) => (warning.code, warning.path)), [
        ('local', '#/properties/scope'),
        ('relative', '#/properties/scope/properties/a~1b~0 c'),
        ('custom', 'custom:warning'),
        (
          'ack_any_json_boundary',
          '#/properties/scope/definitions/Node/properties/payload',
        ),
        ('ack_any_json_boundary', '#/properties/scope/properties/a~1b~0 c'),
        (
          'lazy_runtime_checks_not_export_safe',
          '#/properties/scope/properties/lazy',
        ),
      ]);
    },
  );

  final any = Ack.any();
  final warningPaths = {
    'nullable object': (
      Ack.object({'x': any}).nullable().toSchemaModel(),
      '#/anyOf/0/properties/x',
    ),
    'nullable list': (
      Ack.list(any).nullable().toSchemaModel(),
      '#/anyOf/0/items',
    ),
    'nullable map': (
      Ack.map(any).nullable().toSchemaModel(),
      '#/anyOf/0/additionalProperties',
    ),
    'nullable anyOf': (
      Ack.anyOf([Ack.string(), any]).nullable().toSchemaModel(),
      '#/anyOf/0/anyOf/1',
    ),
    'nullable discriminated union': (
      Ack.discriminated(
        discriminatorKey: 'kind',
        schemas: {
          'a': Ack.object({'x': any}),
        },
      ).nullable().toSchemaModel(),
      '#/anyOf/0/anyOf/0/properties/x',
    ),
    'nested nullable list': (
      Ack.object({'x': Ack.list(any).nullable()}).toSchemaModel(),
      '#/properties/x/anyOf/0/items',
    ),
    'nullable composition with explicit null': (
      AckOneOfSchemaModel(
        nullable: true,
        schemas: [any.toSchemaModel(), const AckNullSchemaModel()],
      ),
      '#/oneOf/0',
    ),
    'nullable lazy target': (
      Ack.lazy(
        'Node/~',
        () => Ack.object({'x': any}).nullable(),
      ).nullable().toSchemaModel(),
      '#/definitions/Node~1~0/anyOf/0/properties/x',
    ),
  };
  for (final MapEntry(key: shape, value: (model, expectedPath))
      in warningPaths.entries) {
    test('$shape warning paths resolve against the rendered schema', () {
      final json = model.toJsonSchema();
      expect(
        model.allWarnings
            .where((warning) => warning.code == 'ack_any_json_boundary')
            .map((warning) => warning.path),
        [expectedPath],
      );
      for (final warning in model.allWarnings) {
        expect(_resolvePointer(json, warning.path!), isA<Map>());
      }
      expect(
        model.warnings.map((warning) => warning.code),
        isNot(contains('ack_any_json_boundary')),
      );
    });
  }

  group('AckSchemaModel sealed variants', () {
    test('renders string constraints and const literals', () {
      const model = AckStringSchemaModel(
        constValue: 'cat',
        minLength: 3,
        maxLength: 12,
        pattern: r'^[a-z]+$',
      );

      expect(model.toJsonSchema(), {
        'type': 'string',
        'const': 'cat',
        'minLength': 3,
        'maxLength': 12,
        'pattern': r'^[a-z]+$',
      });
    });

    test('renders a boolean const literal', () {
      for (final value in [true, false]) {
        expect(AckBooleanSchemaModel(constValue: value).toJsonSchema(), {
          'type': 'boolean',
          'const': value,
        });
      }
    });

    test('renders object property counts', () {
      const model = AckObjectSchemaModel(minProperties: 1, maxProperties: 10);

      expect(model.toJsonSchema(), {
        'type': 'object',
        'minProperties': 1,
        'maxProperties': 10,
      });
    });

    test('keeps number and integer as distinct variants', () {
      const integer = AckIntegerSchemaModel(minimum: 1);
      const number = AckNumberSchemaModel(minimum: 1.5);

      expect(integer.toJsonSchema(), {'type': 'integer', 'minimum': 1});
      expect(number.toJsonSchema(), {'type': 'number', 'minimum': 1.5});
    });

    test('renders the format of integers and numbers', () {
      const integer = AckIntegerSchemaModel(format: 'int32');
      const number = AckNumberSchemaModel(format: 'double');

      expect(integer.toJsonSchema(), {'type': 'integer', 'format': 'int32'});
      expect(number.toJsonSchema(), {'type': 'number', 'format': 'double'});
    });

    test('renders the title of a null model', () {
      const model = AckNullSchemaModel(title: 'Nothing');

      expect(model.toJsonSchema(), {'type': 'null', 'title': 'Nothing'});
    });

    test('wraps nullable primitive schemas without nullable keyword', () {
      const model = AckStringSchemaModel(
        description: 'nickname',
        nullable: true,
      );

      // Description is hoisted to the top level so generic JSON Schema
      // consumers can discover it without descending into anyOf branches.
      expect(model.toJsonSchema(), {
        'description': 'nickname',
        'anyOf': [
          {'type': 'string'},
          {'type': 'null'},
        ],
      });
    });

    test('composition nullable adds one null branch', () {
      const model = AckAnyOfSchemaModel(
        nullable: true,
        schemas: [AckStringSchemaModel(), AckNullSchemaModel()],
      );

      expect(model.toJsonSchema(), {
        'anyOf': [
          {'type': 'string'},
          {'type': 'null'},
        ],
      });
    });

    test('renders object additional properties as one typed policy', () {
      const model = AckObjectSchemaModel(
        properties: {'name': AckStringSchemaModel()},
        required: ['name'],
        additionalProperties: AckAdditionalPropertiesDisallowed(),
      );

      expect(model.toJsonSchema(), {
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
        },
        'required': ['name'],
        'additionalProperties': false,
      });
    });

    test(
      'renders explicit object required fields even with property default',
      () {
        const model = AckObjectSchemaModel(
          properties: {'name': AckStringSchemaModel(defaultValue: 'guest')},
          required: ['name'],
        );

        expect(model.toJsonSchema(), {
          'type': 'object',
          'properties': {
            'name': {'type': 'string', 'default': 'guest'},
          },
          'required': ['name'],
        });
      },
    );

    test('renders allOf directly for adapter tests', () {
      const model = AckAllOfSchemaModel(
        schemas: [
          AckStringSchemaModel(minLength: 2),
          AckStringSchemaModel(maxLength: 8),
        ],
      );

      expect(model.toJsonSchema(), {
        'allOf': [
          {'type': 'string', 'minLength': 2},
          {'type': 'string', 'maxLength': 8},
        ],
      });
    });

    test('uses structural warnings in equality and hashCode', () {
      const left = AckStringSchemaModel(
        warnings: [
          AckSchemaModelWarning(
            code: 'test_warning',
            message: 'A test warning.',
            context: {'path': 'left'},
          ),
        ],
      );
      const right = AckStringSchemaModel(
        warnings: [
          AckSchemaModelWarning(
            code: 'test_warning',
            message: 'A test warning.',
            context: {'path': 'left'},
          ),
        ],
      );

      expect(left, right);
      expect(left.hashCode, right.hashCode);
    });

    test('uses non-rendered metadata in equality and hashCode', () {
      const left = AckAnyOfSchemaModel(
        schemas: [AckStringSchemaModel()],
        discriminator: AckSchemaDiscriminatorModel(propertyName: 'type'),
      );
      const same = AckAnyOfSchemaModel(
        schemas: [AckStringSchemaModel()],
        discriminator: AckSchemaDiscriminatorModel(propertyName: 'type'),
      );
      const different = AckAnyOfSchemaModel(
        schemas: [AckStringSchemaModel()],
        discriminator: AckSchemaDiscriminatorModel(propertyName: 'kind'),
      );

      expect(left.toJsonSchema(), same.toJsonSchema());
      expect(left.toJsonSchema(), different.toJsonSchema());
      expect(left, same);
      expect(left.hashCode, same.hashCode);
      expect(left, isNot(different));

      const ordered = AckObjectSchemaModel(
        properties: {'name': AckStringSchemaModel()},
        propertyOrdering: ['name'],
      );
      const unordered = AckObjectSchemaModel(
        properties: {'name': AckStringSchemaModel()},
      );

      expect(ordered.toJsonSchema(), unordered.toJsonSchema());
      expect(ordered, isNot(unordered));
    });
  });
}

Object? _resolvePointer(Map<String, Object?> schema, String path) {
  final segments = path.split('/');
  expect(segments.first, '#');
  Object? node = schema;
  for (final segment in segments.skip(1)) {
    final token = segment.replaceAll('~1', '/').replaceAll('~0', '~');
    node = switch (node) {
      final Map map => map[token],
      final List list => list[int.parse(token)],
      _ => fail('Cannot resolve $path at $segment'),
    };
  }
  return node;
}

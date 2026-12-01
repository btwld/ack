import 'package:ack/ack.dart';
import 'package:test/test.dart';

enum TestColor { red, green, blue }

void main() {
  test('equality is symmetric across generic runtime types', () {
    final AckSchema<Object, Object> erased = Ack.string();
    for (final (wide, narrow) in <(Object, Object)>[
      (Ack.list(erased), Ack.list(Ack.string())),
      (Ack.map(erased), Ack.map(Ack.string())),
      (Ack.instance<Object>(), Ack.instance<String>()),
      (
        DefaultSchema<Object, Object>(inner: erased, defaultValue: 'a'),
        Ack.string().withDefault('a'),
      ),
      (
        Ack.enumValues<Enum>(TestColor.values),
        Ack.enumValues(TestColor.values),
      ),
    ]) {
      expect(
        wide == narrow,
        isFalse,
        reason: '${wide.runtimeType} versus ${narrow.runtimeType}',
      );
      expect(
        narrow == wide,
        isFalse,
        reason: '${narrow.runtimeType} versus ${wide.runtimeType}',
      );
    }
  });

  test('list defaults snapshot inputs and compare deeply', () {
    final schema = Ack.list(Ack.list(Ack.string()));
    final source = [
      ['a'],
    ];
    final saved = schema.withDefault(source);
    final equivalent = schema.withDefault([
      ['a'],
    ]);

    source.single.add('changed');
    source.add(['another']);
    expect(saved.safeParse(null).getOrThrow(), [
      ['a'],
    ]);
    expect(saved, equals(equivalent));
    expect(saved.hashCode, equivalent.hashCode);
    expect(() => saved.defaultValue.single.add('late'), throwsUnsupportedError);
  });

  test('map defaults snapshot inputs and compare deeply', () {
    final schema = Ack.map(Ack.list(Ack.string()));
    final source = {
      'a': ['one'],
    };
    final saved = schema.withDefault(source);
    source['a']!.add('changed');
    final equivalent = schema.withDefault({
      'a': ['one'],
    });

    expect(saved.safeParse(null).getOrThrow(), {
      'a': ['one'],
    });
    expect(saved, equals(equivalent));
    expect(saved.hashCode, equivalent.hashCode);
  });

  group('Schema Equality', () {
    group('StringSchema', () {
      test('different constraints are not equal', () {
        final a = Ack.string().minLength(5);
        final b = Ack.string().minLength(10);
        expect(a, isNot(equals(b)));
      });

      test('different nullable are not equal', () {
        final a = Ack.string().nullable();
        final b = Ack.string();
        expect(a, isNot(equals(b)));
      });
    });

    group('IntegerSchema', () {
      test('different constraints are not equal', () {
        final a = Ack.integer().min(0);
        final b = Ack.integer().min(10);
        expect(a, isNot(equals(b)));
      });
    });

    group('DefaultSchema', () {
      test('equal effective nullable schemas are equal', () {
        final a = Ack.string().nullable().withDefault('x');
        final b = Ack.string().nullable().withDefault('x');

        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      });
    });

    group('ListSchema', () {
      test('equal schemas are equal', () {
        final a = Ack.list(Ack.string());
        final b = Ack.list(Ack.string());
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      });

      test('different item schemas are not equal', () {
        final a = Ack.list(Ack.string());
        final b = Ack.list(Ack.integer());
        expect(a, isNot(equals(b)));
      });

      test('nested lists are equal', () {
        final a = Ack.list(Ack.list(Ack.string()));
        final b = Ack.list(Ack.list(Ack.string()));
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      });
    });

    group('ObjectSchema', () {
      test('equal schemas are equal', () {
        final a = Ack.object({'name': Ack.string(), 'age': Ack.integer()});
        final b = Ack.object({'name': Ack.string(), 'age': Ack.integer()});
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      });

      test('different properties are not equal', () {
        final a = Ack.object({'name': Ack.string()});
        final b = Ack.object({'title': Ack.string()});
        expect(a, isNot(equals(b)));
      });

      test('different additionalProperties are not equal', () {
        final a = Ack.object({
          'name': Ack.string(),
        }, additionalProperties: true);
        final b = Ack.object({
          'name': Ack.string(),
        }, additionalProperties: false);
        expect(a, isNot(equals(b)));
      });

      test('nested objects are equal', () {
        final a = Ack.object({
          'user': Ack.object({
            'name': Ack.string(),
            'address': Ack.object({'city': Ack.string()}),
          }),
        });
        final b = Ack.object({
          'user': Ack.object({
            'name': Ack.string(),
            'address': Ack.object({'city': Ack.string()}),
          }),
        });
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      });
    });

    group('AnyOfSchema', () {
      test('equal schemas are equal', () {
        final a = Ack.anyOf([Ack.string(), Ack.integer()]);
        final b = Ack.anyOf([Ack.string(), Ack.integer()]);
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      });

      test('different order is not equal', () {
        final a = Ack.anyOf([Ack.string(), Ack.integer()]);
        final b = Ack.anyOf([Ack.integer(), Ack.string()]);
        expect(a, isNot(equals(b)));
      });
    });

    group('DiscriminatedObjectSchema', () {
      test('equal schemas are equal', () {
        final a = Ack.discriminated(
          discriminatorKey: 'type',
          schemas: {
            'user': Ack.object({
              'type': Ack.literal('user'),
              'name': Ack.string(),
            }),
            'admin': Ack.object({
              'type': Ack.literal('admin'),
              'role': Ack.string(),
            }),
          },
        );
        final b = Ack.discriminated(
          discriminatorKey: 'type',
          schemas: {
            'user': Ack.object({
              'type': Ack.literal('user'),
              'name': Ack.string(),
            }),
            'admin': Ack.object({
              'type': Ack.literal('admin'),
              'role': Ack.string(),
            }),
          },
        );
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      });

      test('different discriminator keys are not equal', () {
        final a = Ack.discriminated(
          discriminatorKey: 'type',
          schemas: {
            'user': Ack.object({
              'type': Ack.literal('user'),
              'name': Ack.string(),
            }),
          },
        );
        final b = Ack.discriminated(
          discriminatorKey: 'kind',
          schemas: {
            'user': Ack.object({
              'kind': Ack.literal('user'),
              'name': Ack.string(),
            }),
          },
        );
        expect(a, isNot(equals(b)));
      });
    });

    group('EnumSchema', () {
      test('equal schemas are equal', () {
        final a = Ack.enumValues(TestColor.values);
        final b = Ack.enumValues(TestColor.values);
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      });
    });

    group('AnySchema', () {
      test('equal schemas are equal', () {
        final a = Ack.any().describe('anything');
        final b = Ack.any().describe('anything');
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      });
    });

    group('One-way CodecSchema', () {
      test('same transformer are equal', () {
        String transform(String? s) => s?.toUpperCase() ?? '';
        final a = Ack.string().transform(transform);
        final b = Ack.string().transform(transform);
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      });

      test('equivalent built-in normalizers are equal and order-sensitive', () {
        expect(Ack.string().trim(), equals(Ack.string().trim()));
        expect(Ack.string().toLowerCase(), equals(Ack.string().toLowerCase()));
        expect(Ack.string().toUpperCase(), equals(Ack.string().toUpperCase()));
        expect(
          Ack.string().trim().minLength(2),
          equals(Ack.string().trim().minLength(2)),
        );
        expect(
          Ack.string().trim().minLength(2),
          isNot(equals(Ack.string().minLength(2).trim())),
        );
        expect(
          Ack.string().trim().toLowerCase(),
          isNot(equals(Ack.string().toLowerCase().trim())),
        );
      });
    });

    group('Built-in CodecSchema', () {
      test('equivalent factory schemas are equal', () {
        expect(Ack.date(), equals(Ack.date()));
        expect(Ack.datetime(), equals(Ack.datetime()));
        expect(Ack.uri(), equals(Ack.uri()));
        expect(Ack.duration(), equals(Ack.duration()));
      });
    });

    group('ImportedJsonSchema', () {
      test('equal raw schemas and options are equal', () {
        final a = Ack.fromJsonSchema({
          'type': 'object',
          'properties': {
            'name': {'type': 'string'},
            'age': {'type': 'integer', 'minimum': 0},
          },
          'required': ['name'],
        });
        final b = Ack.fromJsonSchema({
          'type': 'object',
          'properties': {
            'name': {'type': 'string'},
            'age': {'type': 'integer', 'minimum': 0},
          },
          'required': ['name'],
        });

        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
      });

      test('different raw schemas are not equal', () {
        final a = Ack.fromJsonSchema({'type': 'string', 'minLength': 1});
        final b = Ack.fromJsonSchema({'type': 'string', 'minLength': 2});

        expect(a, isNot(equals(b)));
      });

      test('different assertFormats flags are not equal', () {
        final a = Ack.fromJsonSchema({
          'type': 'string',
          'format': 'email',
        }, assertFormats: false);
        final b = Ack.fromJsonSchema({
          'type': 'string',
          'format': 'email',
        }, assertFormats: true);

        expect(a, isNot(equals(b)));
      });

      test('different base schema fields are not equal', () {
        final a = Ack.fromJsonSchema({'type': 'string'}).nullable();
        final b = Ack.fromJsonSchema({'type': 'string'});

        expect(a, isNot(equals(b)));
      });
    });

    group('Cross-type inequality', () {
      test('different schema types are not equal', () {
        final stringSchema = Ack.string();
        final intSchema = Ack.integer();
        final boolSchema = Ack.boolean();

        expect(stringSchema, isNot(equals(intSchema)));
        expect(stringSchema, isNot(equals(boolSchema)));
        expect(intSchema, isNot(equals(boolSchema)));
      });
    });

    group('Default values', () {
      test('same defaults are equal', () {
        final a = Ack.string().withDefault('hello');
        final b = Ack.string().withDefault('hello');
        expect(a, equals(b));
      });

      test('different defaults are not equal', () {
        final a = Ack.string().withDefault('hello');
        final b = Ack.string().withDefault('world');
        expect(a, isNot(equals(b)));
      });
    });
  });
}

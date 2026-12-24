import 'package:ack/ack.dart';
import 'package:test/test.dart';

Matcher _failsOnceAt(String path) =>
    isA<SchemaConstraintsError>().having((error) => error.path, 'path', path);

/// The single failure in [result], under any number of nested errors.
SchemaError _onlyLeaf(SchemaResult<Object> result) {
  var error = result.getError();
  while (error is SchemaNestedError) {
    error = error.errors.single;
  }
  return error;
}

void main() {
  group('Path Preservation in Nested Validations', () {
    group('ListSchema', () {
      test('should preserve path for invalid list items', () {
        final schema = Ack.list(Ack.string().minLength(5));

        final result = schema.safeParse(['valid', 'bad', 'another']);

        expect(_onlyLeaf(result), _failsOnceAt('#/1'));
      });

      test('should show JSON pointer path for nested list items', () {
        final schema = Ack.object({'items': Ack.list(Ack.integer().min(10))});

        final result = schema.safeParse({
          'items': [15, 5, 20], // 5 is invalid
        });

        expect(_onlyLeaf(result), _failsOnceAt('#/items/1'));
      });
    });

    group('DiscriminatedObjectSchema', () {
      test('should preserve path for invalid discriminator value', () {
        final schema = DiscriminatedObjectSchema(
          discriminatorKey: 'type',
          schemas: {
            'cat': Ack.object({
              'type': Ack.literal('cat'),
              'meow': Ack.boolean(),
            }),
            'dog': Ack.object({
              'type': Ack.literal('dog'),
              'bark': Ack.boolean(),
            }),
          },
        );

        final result = schema.safeParse({
          'type': 'bird', // Invalid discriminator
        });

        expect(result.isFail, isTrue);
        final error = result.getError();
        expect(
          error.toString(),
          contains('type'),
          reason: 'Error should mention discriminator field',
        );
        expect(
          error.toString(),
          contains(RegExp(r'cat.*dog')),
          reason: 'Error should list valid options',
        );
      });

      test('should preserve path for nested validation in selected branch', () {
        final schema = DiscriminatedObjectSchema(
          discriminatorKey: 'kind',
          schemas: {
            'user': Ack.object({
              'kind': Ack.literal('user'),
              'email': Ack.string().email(),
            }),
          },
        );

        final result = schema.safeParse({
          'kind': 'user',
          'email': 'invalid-email', // Bad email
        });

        expect(result.isFail, isTrue);
        expect(_onlyLeaf(result), _failsOnceAt('#/email'));
      });
    });

    group('AnyOfSchema', () {
      test('should preserve context through anyOf branches', () {
        final schema = Ack.object({
          'value': Ack.anyOf([
            Ack.integer().min(10),
            Ack.string().minLength(5),
          ]),
        });

        final result = schema.safeParse({
          'value': 3, // Too small for integer, not a string
        });

        expect(result.isFail, isTrue);
        final union =
            (result.getError() as SchemaNestedError).errors.single
                as SchemaNestedError;
        expect(union.errors.map((error) => error.path), ['#/value', '#/value']);
      });
    });
  });

  group('One-way codec default values', () {
    test('nullable one-way codec with null input and no default', () {
      final schema = Ack.string().nullable().transform(
        (value) => value.toUpperCase(),
      );

      final result = schema.safeParse(null);

      expect(result.isOk, isTrue);
      expect(
        result.getOrNull(),
        isNull,
        reason: 'Null passes through without calling transformer',
      );
    });
  });

  group('InvalidTypeConstraint Map/List Handling', () {
    test('should accept any Map implementation', () {
      final schema = Ack.object({'name': Ack.string()});

      // Different Map implementations
      final testCases = [
        <String, Object?>{'name': 'test'},
        Map<String, dynamic>.from({'name': 'test'}),
        {'name': 'test'} as Map<String, Object?>,
      ];

      for (final testMap in testCases) {
        final result = schema.safeParse(testMap);
        expect(
          result.isOk,
          isTrue,
          reason: 'Should accept ${testMap.runtimeType}',
        );
      }
    });

    test('should accept any List implementation', () {
      final schema = Ack.list(Ack.string());

      // Different List implementations
      final testCases = [
        <String>['test'],
        List<dynamic>.from(['test']),
        ['test'] as List<Object?>,
      ];

      for (final testList in testCases) {
        final result = schema.safeParse(testList);
        expect(
          result.isOk,
          isTrue,
          reason: 'Should accept ${testList.runtimeType}',
        );
      }
    });
  });

  group('RFC 6901 JSON Pointer Escaping', () {
    test('should escape ~ and / in property names', () {
      final schema = Ack.object({
        'user/name': Ack.string().minLength(5),
        'config~value': Ack.integer().min(10),
      });

      // Test ~ escaping
      final result1 = schema.safeParse({
        'user/name': 'valid',
        'config~value': 5, // Invalid: too small
      });

      expect(_onlyLeaf(result1), _failsOnceAt('#/config~0value'));

      // Test / escaping
      final result2 = schema.safeParse({
        'user/name': 'bad', // Invalid: too short
        'config~value': 15,
      });

      expect(_onlyLeaf(result2), _failsOnceAt('#/user~1name'));
    });

    test('should escape both ~ and / when present together', () {
      final schema = Ack.object({'path~/to/file': Ack.string().minLength(5)});

      final result = schema.safeParse({
        'path~/to/file': 'bad', // Invalid: too short
      });

      // ~ becomes ~0 first, then / becomes ~1.
      expect(_onlyLeaf(result), _failsOnceAt('#/path~0~1to~1file'));
    });

    test('should escape in nested paths', () {
      final schema = Ack.object({
        'level1': Ack.object({'level~/2': Ack.string().minLength(5)}),
      });

      final result = schema.safeParse({
        'level1': {
          'level~/2': 'bad', // Invalid: too short
        },
      });

      expect(_onlyLeaf(result), _failsOnceAt('#/level1/level~0~12'));
    });
  });

  group('JSON Schema Nullability', () {
    test('AnySchema should handle nullable in JSON Schema', () {
      final nullableSchema = Ack.any().nullable();
      final nonNullableSchema = Ack.any();

      final nullableJson = nullableSchema.toJsonSchema();
      final nonNullableJson = nonNullableSchema.toJsonSchema();

      // Both nullable and non-nullable AnySchema use anyOf with explicit
      // type branches so the emitted JSON Schema matches ACK's runtime
      // semantics (non-null unless explicitly marked nullable). The
      // nullable variant additionally includes a {"type": "null"} branch.
      expect(nullableJson.containsKey('anyOf'), isTrue);
      expect(nonNullableJson.containsKey('anyOf'), isTrue);
      expect(nonNullableJson.containsKey('type'), isFalse);

      final nullableBranches = nullableJson['anyOf'] as List;
      expect(
        nullableBranches.any((b) => b is Map && b['type'] == 'null'),
        isTrue,
      );

      final nonNullBranches = nonNullableJson['anyOf'] as List;
      expect(
        nonNullBranches.any((b) => b is Map && b['type'] == 'null'),
        isFalse,
      );
    });

    test('AnyOfSchema should include null type when nullable', () {
      final schema = Ack.anyOf([Ack.integer(), Ack.string()]).nullable();

      final jsonSchema = schema.toJsonSchema();

      // When nullable, AnyOfSchema wraps in another anyOf with null
      // Structure: anyOf: [ { anyOf: [integer, string] }, { type: 'null' } ]
      expect(jsonSchema['anyOf'], isA<List>());
      final anyOf = jsonSchema['anyOf'] as List;

      expect(anyOf.length, equals(2)); // base anyOf + null
      expect(
        anyOf[1],
        equals({'type': 'null'}),
        reason: 'Last element should be null type',
      );
      expect(anyOf[0], isA<Map>());
      expect((anyOf[0] as Map).containsKey('anyOf'), isTrue);
    });
  });
}

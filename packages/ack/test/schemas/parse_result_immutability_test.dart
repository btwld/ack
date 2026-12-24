import 'package:ack/ack.dart';
import 'package:test/test.dart';

enum _Color { red, green }

void main() {
  group('Parse Result Immutability', () {
    group('ObjectSchema', () {
      test('flat map is unmodifiable', () {
        final schema = Ack.object({'name': Ack.string(), 'age': Ack.integer()});
        final result = schema.parse({'name': 'Leo', 'age': 30})!;

        expect(() => result['name'] = 'Other', throwsUnsupportedError);
        expect(() => result['new'] = 'field', throwsUnsupportedError);
        expect(() => result.remove('name'), throwsUnsupportedError);
        expect(() => result.clear(), throwsUnsupportedError);
      });

      test('nested object maps are deeply unmodifiable', () {
        final schema = Ack.object({
          'user': Ack.object({
            'name': Ack.string(),
            'settings': Ack.object({'theme': Ack.string()}),
          }),
        });

        final result = schema.parse({
          'user': {
            'name': 'Leo',
            'settings': {'theme': 'dark'},
          },
        })!;

        final user = result['user'] as Map<String, Object?>;
        final settings = user['settings'] as Map<String, Object?>;

        expect(() => result['user'] = {}, throwsUnsupportedError);
        expect(() => user['name'] = 'Other', throwsUnsupportedError);
        expect(() => settings['theme'] = 'light', throwsUnsupportedError);
      });

      test('object with list property — both unmodifiable', () {
        final schema = Ack.object({'tags': Ack.list(Ack.string())});

        final result = schema.parse({
          'tags': ['a', 'b'],
        })!;

        final tags = result['tags'] as List;

        expect(() => result['tags'] = [], throwsUnsupportedError);
        expect(() => tags.add('c'), throwsUnsupportedError);
        expect(() => tags[0] = 'x', throwsUnsupportedError);
      });

      test('safeParse returns unmodifiable on success', () {
        final schema = Ack.object({'name': Ack.string()});
        final result = schema.safeParse({'name': 'Leo'});

        expect(result.isOk, isTrue);
        final value = result.getOrThrow()!;

        expect(() => value['name'] = 'Other', throwsUnsupportedError);
      });
    });

    group('ListSchema', () {
      test('flat list is unmodifiable', () {
        final schema = Ack.list(Ack.string());
        final result = schema.parse(['a', 'b', 'c'])!;

        expect(() => result.add('d'), throwsUnsupportedError);
        expect(() => result[0] = 'x', throwsUnsupportedError);
        expect(() => result.removeAt(0), throwsUnsupportedError);
        expect(() => result.clear(), throwsUnsupportedError);
      });

      test('nested lists are unmodifiable', () {
        final schema = Ack.list(Ack.list(Ack.string()));
        final result = schema.parse([
          ['a', 'b'],
          ['c'],
        ])!;

        final inner = result[0];

        expect(() => result.add(['d']), throwsUnsupportedError);
        expect(() => inner.add('x'), throwsUnsupportedError);
        expect(() => inner[0] = 'y', throwsUnsupportedError);
      });

      test('list of objects — list and each map element unmodifiable', () {
        final schema = Ack.list(Ack.object({'name': Ack.string()}));
        final result = schema.parse([
          {'name': 'Alice'},
          {'name': 'Bob'},
        ])!;

        final first = result[0];

        expect(() => result.add({}), throwsUnsupportedError);
        expect(() => first['name'] = 'Other', throwsUnsupportedError);
      });
    });

    group('Defaults', () {
      final nestedList = Ack.list(Ack.list(Ack.integer())).withDefault([
        [1, 2],
      ]);

      void expectImmutableNestedList(Object? value) {
        expect(value, isA<List<List<int>>>());
        final list = value as List<List<int>>;
        expect(list, [
          [1, 2],
        ]);
        expect(() => list.add([3]), throwsUnsupportedError);
        expect(() => list.single.add(3), throwsUnsupportedError);
        expect(() => list.single[0] = 3, throwsUnsupportedError);
      }

      test('root defaults preserve immutable nested list types', () {
        expectImmutableNestedList(nestedList.parse(null));
      });

      test('enum list defaults preserve their element type', () {
        final schema = Ack.list(Ack.enumValues(_Color.values))
            .withDefault([_Color.red]);
        final result = schema.parse(null)!;

        expect(result, isA<List<_Color>>());
        expect(() => result.add(_Color.green), throwsUnsupportedError);
      });

      test('omitted object fields receive deeply immutable defaults', () {
        final result = Ack.object({'field': nestedList}).parse({})!;
        expectImmutableNestedList(result['field']);
      });

      test('map values receive deeply immutable defaults', () {
        final result = Ack.map(nestedList).parse({'field': null})!;
        expectImmutableNestedList(result['field']);
      });

      test('list items receive deeply immutable defaults', () {
        final result = Ack.list(nestedList).parse([null])!;
        expectImmutableNestedList(result.single);
      });

      test('typed map defaults keep immutable nested values', () {
        final schema = Ack.map(Ack.list(Ack.list(Ack.integer()))).withDefault({
          'field': [
            [1, 2],
          ],
        });
        final result = schema.parse(null)!;

        expect(result, isA<Map<String, List<List<int>>?>>());
        expect(() => result.clear(), throwsUnsupportedError);
        expectImmutableNestedList(result['field']);
      });

      test('codec defaults preserve the immutable output schema result', () {
        final schema = Ack.string()
            .codec<List<List<int>>>(
              decode: (_) => [
                [1, 2],
              ],
              encode: (_) => 'value',
              output: Ack.list(Ack.list(Ack.integer())),
            )
            .withDefault([
              [1, 2],
            ]);

        expectImmutableNestedList(schema.parse(null));
      });

      test('identity codecs keep the typed immutable input default', () {
        final schema = nestedList.codec<List<List<int>>>(
          decode: (value) => value,
          encode: (value) => value,
        );

        expectImmutableNestedList(schema.parse(null));
      });

      test('collections decoded from input defaults are unmodifiable', () {
        final decoded = <int>[1];
        final schema = Ack.list(Ack.integer())
            .withDefault([1])
            .codec<List<int>>(decode: (_) => decoded, encode: (value) => value);
        final result = schema.parse(null)!;

        expect(result, isA<List<int>>());
        expect(() => result.add(2), throwsUnsupportedError);
        expect(() => result[0] = 2, throwsUnsupportedError);
        decoded[0] = 3;
        expect(result, [1]);
      });
    });

    group('DiscriminatedObjectSchema', () {
      test('result map is unmodifiable', () {
        final schema = Ack.discriminated(
          discriminatorKey: 'type',
          schemas: {
            'cat': Ack.object({
              'type': Ack.literal('cat'),
              'name': Ack.string(),
            }),
          },
        );

        final result = schema.parse({'type': 'cat', 'name': 'Whiskers'})!;

        expect(() => result['type'] = 'dog', throwsUnsupportedError);
        expect(() => result['name'] = 'Other', throwsUnsupportedError);
        expect(() => result.clear(), throwsUnsupportedError);
      });
    });

    group('Additional properties', () {
      test('top-level map is unmodifiable with additional properties', () {
        final schema = Ack.object({
          'name': Ack.string(),
        }, additionalProperties: true);

        final result = schema.parse({'name': 'Leo', 'extra': 'value'})!;

        expect(result['extra'], equals('value'));
        expect(() => result['name'] = 'Other', throwsUnsupportedError);
        expect(() => result['extra'] = 'modified', throwsUnsupportedError);
        expect(() => result['new'] = 'field', throwsUnsupportedError);
      });

      test(
        'additional-property nested structure is detached and unmodifiable',
        () {
          final schema = Ack.object({
            'name': Ack.string(),
          }, additionalProperties: true);
          final input = {
            'name': 'Leo',
            'meta': {'key': 'value'},
          };

          // Unknown properties are validated as arbitrary JSON values, so the
          // result holds a copy of the nested map, like any other parsed value.
          final result = schema.parse(input)!;

          // Top-level is unmodifiable
          expect(() => result['meta'] = {}, throwsUnsupportedError);

          final meta = result['meta'] as Map<String, Object?>;
          expect(meta, isNot(same(input['meta'])));
          expect(() => meta['key'] = 'modified', throwsUnsupportedError);
          expect(input['meta'], {'key': 'value'});
        },
      );
    });

    group('Encode results', () {
      test('object encode result is detached and unmodifiable', () {
        final schema = Ack.object({
          'name': Ack.string(),
          'tags': Ack.list(Ack.string()),
        });
        final input = {
          'name': 'Leo',
          'tags': ['a'],
        };
        final encoded = schema.encode(input)!;

        expect(() => encoded['name'] = 'Other', throwsUnsupportedError);
        expect(() => encoded.remove('name'), throwsUnsupportedError);
        expect(
          () => (encoded['tags'] as List).add('b'),
          throwsUnsupportedError,
        );

        input['name'] = 'Changed';
        (input['tags'] as List).add('c');
        expect(encoded['name'], 'Leo');
        expect(encoded['tags'], ['a']);
      });

      test('list encode result is detached and unmodifiable', () {
        final schema = Ack.list(Ack.object({'id': Ack.integer()}));
        final input = [
          {'id': 1},
        ];
        final encoded = schema.encode(input)!;

        expect(() => encoded.add({'id': 2}), throwsUnsupportedError);
        expect(() => encoded[0] = {'id': 3}, throwsUnsupportedError);
        expect(() => (encoded[0] as Map)['id'] = 4, throwsUnsupportedError);

        input.add({'id': 5});
        input[0]['id'] = 6;
        expect(encoded, [
          {'id': 1},
        ]);
      });
    });

    group('Constraints work with unmodifiable collections', () {
      test('object refinement works on unmodifiable map', () {
        final schema = Ack.object({'name': Ack.string()}).refine(
          (map) => map['name'] != null,
          message: 'name must not be null',
        );

        final result = schema.safeParse({'name': 'Leo'});
        expect(result.isOk, isTrue);

        final value = result.getOrThrow()!;
        expect(() => value['name'] = 'Other', throwsUnsupportedError);
      });

      test('list refinement works on unmodifiable list', () {
        final schema = Ack.list(Ack.string())
            .refine((list) => list.isNotEmpty, message: 'must not be empty');
        final result = schema.safeParse(['a', 'b', 'c']);

        expect(result.isOk, isTrue);

        final value = result.getOrThrow()!;
        expect(() => value.add('d'), throwsUnsupportedError);
      });

      test(
        'constraint failure produces proper error, not UnsupportedError',
        () {
          final schema = Ack.list(Ack.string()).refine(
            (list) => list.length > 5,
            message: 'need more than 5 items',
          );
          final result = schema.safeParse(['a', 'b']);

          expect(result.isFail, isTrue);
        },
      );
    });
  });
}

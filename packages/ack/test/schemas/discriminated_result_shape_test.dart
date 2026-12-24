import 'package:ack/ack.dart';
import 'package:test/test.dart';

/// Pins what a discriminated union hands back on success: the key order of
/// parsed and encoded maps, that they cannot be modified, and that they share
/// nothing with the caller's input.
void main() {
  // Plain object branches that declare the discriminator first, last, in the
  // middle and not at all, with and without unknown properties.
  final union = Ack.discriminated<JsonMap>(
    discriminatorKey: 'kind',
    schemas: {
      'first': Ack.object({
        'kind': Ack.literal('first'),
        'b': Ack.string(),
        'a': Ack.integer(),
      }),
      'last': Ack.object({
        'b': Ack.string(),
        'a': Ack.integer(),
        'kind': Ack.literal('last'),
      }),
      'middle': Ack.object({
        'b': Ack.string(),
        'kind': Ack.enumString(['middle', 'other']),
        'a': Ack.integer(),
      }),
      'absent': Ack.object({'b': Ack.string(), 'a': Ack.integer()}),
      'open': Ack.object({
        'b': Ack.string(),
        'a': Ack.integer(),
      }, additionalProperties: true),
      'openLast': Ack.object({
        'b': Ack.string(),
        'a': Ack.integer(),
        'kind': Ack.literal('openLast'),
      }, additionalProperties: true),
      // Integer-like keys keep their declared position on every platform.
      'numeric': Ack.object({
        '10': Ack.integer(),
        '2': Ack.integer(),
        'b': Ack.string(),
      }),
      'optional': Ack.object({
        'b': Ack.string().optional(),
        'c': Ack.string().optional(),
        'a': Ack.integer(),
      }),
      'refined': Ack.object({'b': Ack.string(), 'a': Ack.integer()})
          .refine((value) => value['a'] != 0, message: 'a must not be zero'),
    },
  );

  // Inputs list their keys in an order no branch declares.
  JsonMap inputFor(String label) => switch (label) {
    'open' => {
      'z': true,
      'a': 1,
      'kind': 'open',
      'y': [1],
      'b': 'x',
    },
    'openLast' => {'z': true, 'a': 1, 'y': null, 'b': 'x', 'kind': 'openLast'},
    'numeric' => {'b': 'x', '2': 2, 'kind': 'numeric', '10': 10},
    'optional' => {'a': 1, 'kind': 'optional', 'c': 'x'},
    _ => {'a': 1, 'b': 'x', 'kind': label},
  };

  const expectedKeys = {
    'first': ['kind', 'b', 'a'],
    'last': ['kind', 'b', 'a'],
    'middle': ['kind', 'b', 'a'],
    'absent': ['kind', 'b', 'a'],
    'open': ['kind', 'b', 'a', 'z', 'y'],
    'openLast': ['kind', 'b', 'a', 'z', 'y'],
    'numeric': ['kind', '10', '2', 'b'],
    'optional': ['kind', 'c', 'a'],
    'refined': ['kind', 'b', 'a'],
  };

  void expectUnmodifiable(Map<String, Object?> map, String reason) {
    expect(() => map['kind'] = 'other', throwsUnsupportedError, reason: reason);
    expect(() => map['added'] = 1, throwsUnsupportedError, reason: reason);
    expect(() => map.remove('kind'), throwsUnsupportedError, reason: reason);
    expect(() => map.addAll({'a': 2}), throwsUnsupportedError, reason: reason);
    expect(map.clear, throwsUnsupportedError, reason: reason);
  }

  group('plain object branches', () {
    for (final label in expectedKeys.keys) {
      test('"$label": parse puts the discriminator first, then the declared '
          'properties, then unknown ones', () {
        final input = inputFor(label);
        final snapshot = Map<String, Object?>.of(input);

        final parsed = union.parse(input)!;

        expect(parsed.keys.toList(), expectedKeys[label]);
        expect(parsed.entries.first.value, label);
        expect(parsed, snapshot);
        expect(parsed, isNot(same(input)));
        expectUnmodifiable(parsed, label);
        // The input is left as it was.
        expect(input.keys.toList(), snapshot.keys.toList());
        expect(input, snapshot);
      });

      test('"$label": encode puts the discriminator first, then the declared '
          'properties, then unknown ones', () {
        final input = inputFor(label);
        final snapshot = Map<String, Object?>.of(input);

        final encoded = union.safeEncode(input).getOrThrow()!;

        expect(encoded.keys.toList(), expectedKeys[label]);
        expect(encoded.entries.first.value, label);
        expect(encoded, snapshot);
        expect(encoded, isNot(same(input)));
        expectUnmodifiable(encoded, label);
        expect(input.keys.toList(), snapshot.keys.toList());
        expect(input, snapshot);
      });

      test('"$label": a parsed value encodes to an equal, separate map', () {
        final parsed = union.parse(inputFor(label))!;

        final encoded = union.safeEncode(parsed).getOrThrow()!;

        expect(encoded.keys.toList(), expectedKeys[label]);
        expect(encoded, parsed);
        expect(encoded, isNot(same(parsed)));
        expectUnmodifiable(encoded, label);
      });
    }

    test('each parse and each encode returns a new map', () {
      final input = inputFor('first');

      expect(union.parse(input), isNot(same(union.parse(input))));
      expect(
        union.safeEncode(input).getOrThrow(),
        isNot(same(union.safeEncode(input).getOrThrow())),
      );
    });

    test('later changes to the input do not reach a parsed or encoded map', () {
      final input = inputFor('open');
      final parsed = union.parse(input)!;
      final encoded = union.safeEncode(input).getOrThrow()!;

      input['kind'] = 'first';
      input['b'] = 'changed';
      input['added'] = true;
      input.remove('z');
      (input['y']! as List<Object?>).add(2);

      const unchanged = {
        'kind': 'open',
        'b': 'x',
        'a': 1,
        'z': true,
        'y': [1],
      };
      expect(parsed, unchanged);
      expect(parsed.keys.toList(), expectedKeys['open']);
      expect(encoded.keys.toList(), expectedKeys['open']);
      expect(
        {
          for (final key in ['kind', 'b', 'a', 'z']) key: encoded[key],
        },
        {'kind': 'open', 'b': 'x', 'a': 1, 'z': true},
      );
    });

    test('nested values of a parsed map are separate and unmodifiable', () {
      final nested = Ack.discriminated<JsonMap>(
        discriminatorKey: 'kind',
        schemas: {
          'box': Ack.object({
            'size': Ack.object({'w': Ack.integer()}),
            'tags': Ack.list(Ack.string()),
          }, additionalProperties: true),
        },
      );
      final input = <String, Object?>{
        'tags': ['a'],
        'extra': {
          'k': [1],
        },
        'kind': 'box',
        'size': {'w': 1},
      };

      final parsed = nested.parse(input)!;

      expect(parsed.keys.toList(), ['kind', 'size', 'tags', 'extra']);
      final size = parsed['size']! as Map<String, Object?>;
      final tags = parsed['tags']! as List<Object?>;
      final extra = parsed['extra']! as Map<String, Object?>;
      expect(size, isNot(same(input['size'])));
      expect(tags, isNot(same(input['tags'])));
      expect(extra, isNot(same(input['extra'])));
      expect(() => size['w'] = 2, throwsUnsupportedError);
      expect(() => tags.add('b'), throwsUnsupportedError);
      expect(() => extra['k'] = 1, throwsUnsupportedError);
      expect(
        () => (extra['k']! as List<Object?>).add(2),
        throwsUnsupportedError,
      );

      (input['size']! as Map<String, Object?>)['w'] = 2;
      (input['tags']! as List<Object?>).add('b');
      expect(parsed, {
        'kind': 'box',
        'size': {'w': 1},
        'tags': ['a'],
        'extra': {
          'k': [1],
        },
      });
    });

    test('nested values of an encoded map are separate and unmodifiable', () {
      final nested = Ack.discriminated<JsonMap>(
        discriminatorKey: 'kind',
        schemas: {
          'box': Ack.object({
            'size': Ack.object({'w': Ack.integer()}),
            'tags': Ack.list(Ack.string()),
          }),
        },
      );
      final input = <String, Object?>{
        'tags': ['a'],
        'kind': 'box',
        'size': {'w': 1},
      };

      final encoded = nested.safeEncode(input).getOrThrow()!;

      expect(encoded.keys.toList(), ['kind', 'size', 'tags']);
      final size = encoded['size']! as Map<String, Object?>;
      final tags = encoded['tags']! as List<Object?>;
      expect(size, isNot(same(input['size'])));
      expect(tags, isNot(same(input['tags'])));
      expect(() => size['w'] = 2, throwsUnsupportedError);
      expect(() => tags.add('b'), throwsUnsupportedError);
    });

    test('a refinement on a plain branch sees the map that parse returns', () {
      // The union used to hand the branch's map to the refinement and return
      // an equal copy of it.
      final seen = <Map<String, Object?>>[];
      final refinedBranch = Ack.discriminated<JsonMap>(
        discriminatorKey: 'kind',
        schemas: {
          'a': Ack.object({'n': Ack.integer()}).refine((value) {
            seen.add(value);
            return true;
          }),
        },
      );

      final parsed = refinedBranch.parse({'n': 1, 'kind': 'a'});

      expect(seen, hasLength(1));
      expect(seen.single, same(parsed));
      expect(seen.single.keys.toList(), ['kind', 'n']);
    });

    test('a refinement on the union still sees the map that parse '
        'returns', () {
      final seen = <Map<String, Object?>>[];
      final refined = union.refine((value) {
        seen.add(value);
        return true;
      });

      final parsed = refined.parse(inputFor('last'));

      expect(seen, hasLength(1));
      expect(seen.single, same(parsed));
      expect(seen.single.keys.toList(), ['kind', 'b', 'a']);
    });

    test('a failing branch refinement still fails the union', () {
      final result = union.safeParse({'kind': 'refined', 'b': 'x', 'a': 0});

      expect(result.getError().toMap(), {
        'message': 'a must not be zero',
        'name': 'when kind="refined"',
        'value': {'kind': 'refined', 'b': 'x', 'a': 0},
        'cause': null,
        'schemaType': 'object',
        'path': '#',
      });
    });

    test(
      'a nullable union returns null and a nullable branch still parses',
      () {
        final nullable = Ack.discriminated<JsonMap>(
          discriminatorKey: 'kind',
          schemas: {
            'a': Ack.object({'v': Ack.integer()}).nullable(),
          },
        ).nullable();

        expect(nullable.parse(null), isNull);
        final parsed = nullable.parse({'v': 1, 'kind': 'a'})!;
        expect(parsed.keys.toList(), ['kind', 'v']);
        expectUnmodifiable(parsed, 'nullable branch');
        final encoded = nullable.safeEncode({
          'v': 1,
          'kind': 'a',
        }).getOrThrow()!;
        expect(encoded.keys.toList(), ['kind', 'v']);
        expectUnmodifiable(encoded, 'nullable branch');
      },
    );

    test('a union typed as Object returns the same maps', () {
      final loose = Ack.discriminated<Object>(
        discriminatorKey: 'kind',
        schemas: {
          'a': Ack.object({'v': Ack.integer()}),
        },
      );

      final parsed =
          loose.parse({'v': 1, 'kind': 'a'})! as Map<String, Object?>;
      expect(parsed.keys.toList(), ['kind', 'v']);
      expectUnmodifiable(parsed, 'object-typed union');
      final encoded = loose.safeEncode({'v': 1, 'kind': 'a'}).getOrThrow()!;
      expect(encoded.keys.toList(), ['kind', 'v']);
      expectUnmodifiable(encoded, 'object-typed union');
    });
  });

  group('other branch kinds', () {
    test('a codec branch that writes the discriminator last still gets it '
        'first', () {
      final codec = Ack.discriminated<JsonMap>(
        discriminatorKey: 'kind',
        schemas: {
          'cat': Ack.object({'name': Ack.string()}).codec<JsonMap>(
            decode: (data) => {'name': data['name'], 'kind': 'cat'},
            encode: (cat) => {'name': cat['name'], 'kind': 'cat'},
          ),
        },
      );
      final input = <String, Object?>{'name': 'Mittens', 'kind': 'cat'};

      final parsed = codec.parse(input)!;
      final encoded = codec.safeEncode(input).getOrThrow()!;

      expect(parsed.keys.toList(), ['kind', 'name']);
      expect(parsed, isNot(same(input)));
      expectUnmodifiable(parsed, 'codec parse');
      expect(encoded.keys.toList(), ['kind', 'name']);
      expect(encoded, isNot(same(input)));
      expectUnmodifiable(encoded, 'codec encode');
    });

    test('a codec branch that omits the discriminator gets it first', () {
      final codec = Ack.discriminated<JsonMap>(
        discriminatorKey: 'kind',
        schemas: {
          'cat': Ack.object({'name': Ack.string(), 'age': Ack.integer()})
              .codec<JsonMap>(
                decode: (data) => {'age': data['age'], 'name': data['name']},
                encode: (cat) => {'age': cat['age'], 'name': cat['name']},
              ),
        },
      );
      final input = <String, Object?>{
        'age': 3,
        'name': 'Mittens',
        'kind': 'cat',
      };

      final parsed = codec.parse(input)!;
      final encoded = codec.safeEncode(parsed).getOrThrow()!;

      // Parse keeps the order the decoder produced after the discriminator.
      expect(parsed.keys.toList(), ['kind', 'age', 'name']);
      expectUnmodifiable(parsed, 'codec parse');
      // Encode follows the declared properties of the wire object.
      expect(encoded.keys.toList(), ['kind', 'name', 'age']);
      expectUnmodifiable(encoded, 'codec encode');
    });

    test('a branch with a default keeps the discriminator first', () {
      final withDefault = Ack.discriminated<JsonMap>(
        discriminatorKey: 'kind',
        schemas: {
          'cat': Ack.object({'name': Ack.string()})
              .withDefault({'name': 'Default'}),
        },
      );
      final input = <String, Object?>{'name': 'Mittens', 'kind': 'cat'};

      final parsed = withDefault.parse(input)!;
      final encoded = withDefault.safeEncode(input).getOrThrow()!;

      expect(parsed.keys.toList(), ['kind', 'name']);
      expect(parsed, isNot(same(input)));
      expectUnmodifiable(parsed, 'default parse');
      expect(encoded.keys.toList(), ['kind', 'name']);
      expect(encoded, isNot(same(input)));
      expectUnmodifiable(encoded, 'default encode');
    });

    test('a branch that keeps the boundary map gets the discriminator '
        'first', () {
      // A wire view returns the keys in the order the caller wrote them, so
      // the union has to move the discriminator to the front.
      final wire = Ack.discriminated<JsonMap>(
        discriminatorKey: 'kind',
        schemas: {
          'a': Ack.preserveBoundary(Ack.object({'n': Ack.integer()})),
        },
      );
      final input = <String, Object?>{'n': 1, 'kind': 'a'};

      final parsed = wire.parse(input)!;
      final encoded = wire.safeEncode(input).getOrThrow()!;

      expect(parsed, {'kind': 'a', 'n': 1});
      expect(parsed.keys.toList(), ['kind', 'n']);
      expect(parsed, isNot(same(input)));
      expectUnmodifiable(parsed, 'wire parse');
      expect(encoded, {'kind': 'a', 'n': 1});
      expect(encoded.keys.toList(), ['kind', 'n']);
      expect(encoded, isNot(same(input)));
      expectUnmodifiable(encoded, 'wire encode');
    });
  });
}

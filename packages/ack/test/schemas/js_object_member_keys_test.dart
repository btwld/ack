import 'package:ack/ack.dart';
import 'package:test/test.dart';

/// Names that every JavaScript object already answers to.
///
/// Each one goes wrong in its own way on a map that stores its keys on a plain
/// JavaScript object: `hasOwnProperty` replaces the method that lookups call,
/// which breaks the SDK's constant map; `__proto__` is a setter; `constructor`
/// identifies the object's type; and `toString` converts it to text. Any other
/// inherited name behaves like the last two.
const memberNames = ['hasOwnProperty', '__proto__', 'constructor', 'toString'];

const absent = 'a key that no case uses';

/// Checks [actual] against [expected] entry by entry and in order, then that
/// lookups answer for present and absent keys and that the map, and every map
/// inside it, refuses changes.
void expectFrozenMap(
  Object? actual,
  Map<Object?, Object?> expected, {
  String? reason,
}) {
  expect(actual, isA<Map<Object?, Object?>>(), reason: reason);
  final map = actual as Map<Object?, Object?>;

  expect(map.keys.toList(), expected.keys.toList(), reason: reason);
  expect(map, expected, reason: reason);
  for (final MapEntry(:key, :value) in expected.entries) {
    expect(map.containsKey(key), isTrue, reason: reason);
    expectFrozenValue(map[key], value, reason: reason);
  }
  expect(map.containsKey(absent), isFalse, reason: reason);
  expect(map[absent], isNull, reason: reason);

  expect(map.clear, throwsUnsupportedError, reason: reason);
  expect(() => map.remove(absent), throwsUnsupportedError, reason: reason);
  if (expected.isNotEmpty) {
    // Writing back the value that is already there keeps a typed map's own
    // type check out of the way.
    final key = expected.keys.first;
    expect(() => map[key] = map[key], throwsUnsupportedError, reason: reason);
  }
}

void expectFrozenValue(Object? actual, Object? expected, {String? reason}) {
  switch (expected) {
    case final Map<Object?, Object?> map:
      expectFrozenMap(actual, map, reason: reason);
    case final List<Object?> list:
      expect(actual, isA<List<Object?>>(), reason: reason);
      final items = actual as List<Object?>;
      expect(items, hasLength(list.length), reason: reason);
      for (var i = 0; i < list.length; i++) {
        expectFrozenValue(items[i], list[i], reason: reason);
      }
    default:
      expect(actual, expected, reason: reason);
  }
}

List<Object?> nestedErrorPaths(SchemaResult<Object> result) => [
  for (final nested
      in result.getError().toMap()['nestedErrors'] as List<Object?>)
    (nested as Map<Object?, Object?>)['path'],
];

/// Checks one typed map default. [T] is the exact map type the stored copy
/// must keep, which can be narrower than the type the schema declares.
void expectTypedDefault<R extends Object, T extends R>(
  String label,
  AckSchema<Object, R> schema,
  T value,
) {
  final entries = value as Map<Object?, Object?>;
  final withDefault = schema.withDefault(value);

  final stored = withDefault.defaultValue;
  expect(stored, isA<T>(), reason: label);
  expect(stored, isNot(same(value)), reason: label);
  expectFrozenMap(stored, entries, reason: label);

  expectFrozenMap(
    withDefault.safeParse(null).getOrThrow(),
    entries,
    reason: label,
  );
  expectFrozenMap(
    Ack.object({'d': withDefault}).safeParse(<String, Object?>{}).getOrThrow(),
    {'d': entries},
    reason: label,
  );
}

/// Pins that the maps Ack keeps and returns work when one of their keys is
/// one of the [memberNames].
///
/// Compiled to JavaScript, the SDK's `Map.unmodifiable` stores string keys on
/// a plain JavaScript object and asks that object `hasOwnProperty(key)`. A key
/// named `hasOwnProperty` takes the place of that method, so every later
/// lookup on the map throws.
void main() {
  for (final name in memberNames) {
    group('a key named $name', () => memberNameTests(name));
  }
}

void memberNameTests(String name) {
  ObjectSchema declared() =>
      Ack.object({name: Ack.integer(), 'other': Ack.string()});

  // Lets an unknown key through, which is how [name] reaches a result without
  // being declared.
  ObjectSchema open() =>
      Ack.object({'n': Ack.integer()}, additionalProperties: true);

  group('declared by an object', () {
    test('is listed and found in properties', () {
      final count = Ack.integer();
      final label = Ack.string();
      final source = <String, AckSchema<Object, Object>>{
        name: count,
        'other': label,
      };
      final schema = Ack.object(source);
      final properties = schema.properties;

      expect(properties.keys.toList(), [name, 'other']);
      expect(properties, hasLength(2));
      expect(properties.containsKey(name), isTrue);
      expect(properties.containsKey('other'), isTrue);
      expect(properties.containsKey(absent), isFalse);
      expect(properties[name], same(count));
      expect(properties['other'], same(label));
      expect(properties[absent], isNull);
      expect(properties.clear, throwsUnsupportedError);
      expect(() => properties.remove(name), throwsUnsupportedError);
      expect(() => properties[name] = label, throwsUnsupportedError);

      // The schema keeps its own copy of the caller's map.
      source.remove(name);
      source['later'] = label;
      expect(schema.properties.keys.toList(), [name, 'other']);
    });

    test('parses and encodes in declared order', () {
      final input = <String, Object?>{'other': 'x', name: 1};

      expectFrozenMap(declared().safeParse(input).getOrThrow(), {
        name: 1,
        'other': 'x',
      });
      expectFrozenMap(declared().safeEncode(input).getOrThrow(), {
        name: 1,
        'other': 'x',
      });
    });

    test('is named when it is missing, mistyped or beside an unknown key', () {
      final missing = declared().safeParse({'other': 'x'});
      expect(missing.isFail, isTrue);
      expect(nestedErrorPaths(missing), ['#/$name']);

      final mistyped = declared().safeParse({name: 'no', 'other': 'x'});
      expect(mistyped.isFail, isTrue);
      expect(nestedErrorPaths(mistyped), ['#/$name']);

      final unknown = declared().safeParse({name: 1, 'other': 'x', 'more': 2});
      expect(unknown.isFail, isTrue);
      expect(nestedErrorPaths(unknown), ['#/more']);
    });

    test('is exported to JSON Schema', () {
      expect(declared().toJsonSchema(), {
        'type': 'object',
        'properties': {
          name: {'type': 'integer'},
          'other': {'type': 'string'},
        },
        'required': [name, 'other'],
        'additionalProperties': false,
      });
    });

    test('is carried into the schemas derived from this one', () {
      expect(declared().pick([name]).properties.keys.toList(), [name]);
      expect(declared().omit([name]).properties.keys.toList(), ['other']);
      expect(declared().partial().properties.keys.toList(), [name, 'other']);

      final extended = declared().extend({'more': Ack.boolean()});
      expect(extended.properties.keys.toList(), [name, 'other', 'more']);
      expectFrozenMap(
        extended.safeParse({'more': true, 'other': 'x', name: 1}).getOrThrow(),
        {name: 1, 'other': 'x', 'more': true},
      );
    });

    test('works inside another object', () {
      final outer = Ack.object({'in': declared()});

      expectFrozenMap(
        outer.safeParse({
          'in': {'other': 'x', name: 1},
        }).getOrThrow(),
        {
          'in': {name: 1, 'other': 'x'},
        },
      );
    });
  });

  group('as a discriminator value', () {
    test('is listed and found in schemas', () {
      final first = Ack.object({'n': Ack.integer()});
      final second = Ack.object({'m': Ack.integer()});
      final source = <String, AckSchema<JsonMap, JsonMap>>{
        name: first,
        'other': second,
      };
      final union = Ack.discriminated<JsonMap>(
        discriminatorKey: 'kind',
        schemas: source,
      );
      final schemas = union.schemas;

      expect(schemas.keys.toList(), [name, 'other']);
      expect(schemas, hasLength(2));
      expect(schemas.containsKey(name), isTrue);
      expect(schemas.containsKey('other'), isTrue);
      expect(schemas.containsKey(absent), isFalse);
      expect(schemas[name], same(first));
      expect(schemas['other'], same(second));
      expect(schemas[absent], isNull);
      expect(schemas.clear, throwsUnsupportedError);
      expect(() => schemas.remove(name), throwsUnsupportedError);
      expect(() => schemas[name] = second, throwsUnsupportedError);

      // The union keeps its own copy of the caller's map.
      source.remove(name);
      source['later'] = second;
      expect(union.schemas.keys.toList(), [name, 'other']);
    });

    DiscriminatedObjectSchema<JsonMap> union() => Ack.discriminated<JsonMap>(
      discriminatorKey: 'kind',
      schemas: {
        name: Ack.object({'n': Ack.integer()}),
        'other': Ack.object({'m': Ack.integer()}),
      },
    );

    test('selects its branch', () {
      expectFrozenMap(union().safeParse({'n': 1, 'kind': name}).getOrThrow(), {
        'kind': name,
        'n': 1,
      });
      expectFrozenMap(union().safeEncode({'n': 1, 'kind': name}).getOrThrow(), {
        'kind': name,
        'n': 1,
      });
    });

    test('leaves the branch beside it reachable', () {
      expectFrozenMap(
        union().safeParse({'m': 2, 'kind': 'other'}).getOrThrow(),
        {'kind': 'other', 'm': 2},
      );
      expectFrozenMap(
        union().safeEncode({'m': 2, 'kind': 'other'}).getOrThrow(),
        {'kind': 'other', 'm': 2},
      );
    });

    test('is offered when no branch matches', () {
      final result = union().safeParse({'kind': absent});

      expect(result.isFail, isTrue);
      final error = result.getError().toMap();
      expect(error['path'], '#/kind');
      expect(error['message'], contains('"$name", "other"'));
    });

    test('is exported to JSON Schema', () {
      expect(union().toJsonSchema(), {
        'anyOf': [
          {
            'type': 'object',
            'properties': {
              'kind': {'type': 'string', 'const': name},
              'n': {'type': 'integer'},
            },
            'required': ['kind', 'n'],
            'additionalProperties': false,
          },
          {
            'type': 'object',
            'properties': {
              'kind': {'type': 'string', 'const': 'other'},
              'm': {'type': 'integer'},
            },
            'required': ['kind', 'm'],
            'additionalProperties': false,
          },
        ],
      });
    });
  });

  test('as a discriminator key', () {
    final union = Ack.discriminated<JsonMap>(
      discriminatorKey: name,
      schemas: {
        'a': Ack.object({'n': Ack.integer()}),
      },
    );

    expectFrozenMap(union.safeParse({'n': 1, name: 'a'}).getOrThrow(), {
      name: 'a',
      'n': 1,
    });
    expectFrozenMap(union.safeEncode({'n': 1, name: 'a'}).getOrThrow(), {
      name: 'a',
      'n': 1,
    });
  });

  group('let through by a union branch that is', () {
    // A plain object branch returns its own map. Every other kind has its
    // result rebuilt by the union.
    final branches = <String, AckSchema<JsonMap, JsonMap> Function()>{
      'a plain object': open,
      'a codec': () =>
          open().codec<JsonMap>(decode: (m) => {...m}, encode: (m) => {...m}),
      'an object with a default': () => open().withDefault({'n': 0}),
      'a wire view': () => Ack.preserveBoundary(open()),
      'a generated field': () => AckSchema.forGeneratedField(open()),
    };

    for (final MapEntry(key: kind, value: branch) in branches.entries) {
      test(kind, () {
        final union = Ack.discriminated<JsonMap>(
          discriminatorKey: 'kind',
          schemas: {'a': branch()},
        );

        expectFrozenMap(
          union.safeParse({'n': 1, name: 2, 'kind': 'a'}).getOrThrow(),
          {'kind': 'a', 'n': 1, name: 2},
        );
        expectFrozenMap(
          union.safeEncode({'n': 1, name: 2, 'kind': 'a'}).getOrThrow(),
          {'kind': 'a', 'n': 1, name: 2},
        );

        // The same key one level down, with the union inside an object.
        expectFrozenMap(
          Ack.object({'u': union}).safeParse({
            'u': {
              'n': 1,
              name: {'deep': 1, name: 2},
              'kind': 'a',
            },
          }).getOrThrow(),
          {
            'u': {
              'kind': 'a',
              'n': 1,
              name: {'deep': 1, name: 2},
            },
          },
        );
      });
    }

    test('a codec that returns a map of non-null values', () {
      final union = Ack.discriminated<Map<String, Object>>(
        discriminatorKey: 'kind',
        schemas: {
          'a': open().codec<Map<String, Object>>(
            decode: (m) => {
              for (final MapEntry(:key, :value) in m.entries) key: value!,
            },
            encode: (m) => {...m},
          ),
        },
      );

      final parsed = union.safeParse({
        'n': 1,
        name: 2,
        'kind': 'a',
      }).getOrThrow();
      expect(parsed, isA<Map<String, Object>>());
      expectFrozenMap(parsed, {'kind': 'a', 'n': 1, name: 2});
      expectFrozenMap(
        union.safeEncode({'n': 1, name: 2, 'kind': 'a'}).getOrThrow(),
        {'kind': 'a', 'n': 1, name: 2},
      );
    });

    test('a codec that returns a map of strings', () {
      final union = Ack.discriminated<Map<String, String>>(
        discriminatorKey: 'kind',
        schemas: {
          'a': Ack.object({'s': Ack.string()}, additionalProperties: true)
              .codec<Map<String, String>>(
                decode: (m) => {
                  for (final MapEntry(:key, :value) in m.entries) key: '$value',
                },
                encode: (m) => {...m},
              ),
        },
      );

      final parsed = union.safeParse({
        's': 'x',
        name: 'y',
        'kind': 'a',
      }).getOrThrow();
      expect(parsed, isA<Map<String, String>>());
      expectFrozenMap(parsed, {'kind': 'a', 's': 'x', name: 'y'});
      expectFrozenMap(
        union.safeEncode({'s': 'x', name: 'y', 'kind': 'a'}).getOrThrow(),
        {'kind': 'a', 's': 'x', name: 'y'},
      );
    });
  });

  group('in a value that Ack copies', () {
    Map<String, Object?> nested() => {
      'n': 1,
      name: {name: 2, 'x': 3},
    };

    test('a wire view of an open object', () {
      final view = Ack.preserveBoundary(open());
      final input = nested();

      final parsed = view.safeParse(input).getOrThrow();
      expect(parsed, isNot(same(input)));
      expectFrozenMap(parsed, nested());
      expectFrozenMap(view.safeEncode(input).getOrThrow(), nested());
    });

    test('an open object', () {
      final input = nested();

      final parsed = open().safeParse(input).getOrThrow();
      expect(parsed, isNot(same(input)));
      expectFrozenMap(parsed, nested());
    });

    test('Ack.any() with a rule', () {
      final input = <String, Object?>{
        name: 1,
        'x': {name: 2, 'y': 3},
      };

      final parsed = Ack.any().refine((_) => true).safeParse(input);
      expect(parsed.getOrThrow(), isNot(same(input)));
      expectFrozenMap(parsed.getOrThrow(), {
        name: 1,
        'x': {name: 2, 'y': 3},
      });
    });

    test('a map of integers', () {
      final schema = Ack.map(Ack.integer());

      expectFrozenMap(schema.safeParse({name: 1, 'x': 2}).getOrThrow(), {
        name: 1,
        'x': 2,
      });
      expectFrozenMap(schema.safeEncode({name: 1, 'x': 2}).getOrThrow(), {
        name: 1,
        'x': 2,
      });
    });
  });

  group('in a default', () {
    test('for a map property', () {
      final schema = Ack.object({
        'm': Ack.map(Ack.integer()).withDefault({name: 1, 'x': 2}),
      });

      expectFrozenMap(schema.safeParse(<String, Object?>{}).getOrThrow(), {
        'm': {name: 1, 'x': 2},
      });
    });

    test('for an object', () {
      final source = <String, Object?>{name: 1, 'other': 'x'};
      final schema = declared().withDefault(source);

      expect(schema.defaultValue, isNot(same(source)));
      expectFrozenMap(schema.defaultValue, {name: 1, 'other': 'x'});
      expectFrozenMap(schema.safeParse(null).getOrThrow(), {
        name: 1,
        'other': 'x',
      });

      // Changing the caller's map afterwards does not change the default.
      source[name] = 2;
      expectFrozenMap(schema.defaultValue, {name: 1, 'other': 'x'});
    });

    test('for an object property, when parsing and when encoding', () {
      final schema = Ack.object({
        'o': declared().withDefault({name: 1, 'other': 'x'}),
      });

      expectFrozenMap(schema.safeParse(<String, Object?>{}).getOrThrow(), {
        'o': {name: 1, 'other': 'x'},
      });
      expectFrozenMap(schema.safeEncode(<String, Object?>{}).getOrThrow(), {
        'o': {name: 1, 'other': 'x'},
      });
    });

    test('for Ack.any()', () {
      final schema = Ack.any().withDefault(<String, Object?>{
        name: 1,
        'x': {name: 2, 'y': 3},
      });

      expectFrozenMap(schema.defaultValue, {
        name: 1,
        'x': {name: 2, 'y': 3},
      });
      expectFrozenMap(schema.safeParse(null).getOrThrow(), {
        name: 1,
        'x': {name: 2, 'y': 3},
      });
    });

    test('for a map of each value type that keeps its own type', () {
      final day = DateTime.utc(2024, 1, 2);
      final site = Uri.parse('https://a.example');
      const second = Duration(seconds: 1);

      expectTypedDefault('int', Ack.map(Ack.integer()), {name: 1, 'x': 2});
      expectTypedDefault('double', Ack.map(Ack.double()), {
        name: 1.5,
        'x': 2.5,
      });
      expectTypedDefault('num', Ack.map(Ack.number()), <String, num>{
        name: 1,
        'x': 2.5,
      });
      expectTypedDefault('bool', Ack.map(Ack.boolean()), {
        name: true,
        'x': false,
      });
      expectTypedDefault('String', Ack.map(Ack.string()), {
        name: 'a',
        'x': 'b',
      });
      expectTypedDefault('DateTime', Ack.map(Ack.datetime()), {
        name: day,
        'x': day,
      });
      expectTypedDefault('Uri', Ack.map(Ack.uri()), {name: site, 'x': site});
      expectTypedDefault('Duration', Ack.map(Ack.duration()), {
        name: second,
        'x': second,
      });

      expectTypedDefault('int?', Ack.map(Ack.integer().nullable()), {
        name: null,
        'x': 2,
      });
      expectTypedDefault('double?', Ack.map(Ack.double().nullable()), {
        name: null,
        'x': 2.5,
      });
      expectTypedDefault(
        'num?',
        Ack.map(Ack.number().nullable()),
        <String, num?>{name: null, 'x': 2.5},
      );
      expectTypedDefault('bool?', Ack.map(Ack.boolean().nullable()), {
        name: null,
        'x': false,
      });
      expectTypedDefault('String?', Ack.map(Ack.string().nullable()), {
        name: null,
        'x': 'b',
      });
      expectTypedDefault('DateTime?', Ack.map(Ack.datetime().nullable()), {
        name: null,
        'x': day,
      });
      expectTypedDefault('Uri?', Ack.map(Ack.uri().nullable()), {
        name: null,
        'x': site,
      });
      expectTypedDefault('Duration?', Ack.map(Ack.duration().nullable()), {
        name: null,
        'x': second,
      });

      expectTypedDefault(
        'Object?',
        Ack.map(Ack.any().nullable()),
        <String, Object?>{
          name: [1],
          'x': {name: 1, 'y': 2},
        },
      );
      expectTypedDefault('an opaque map', Ack.instance<Map<String, int>>(), {
        name: 1,
        'x': 2,
      });
      expectTypedDefault(
        'an opaque map with integer keys',
        Ack.instance<Map<int, String>>(),
        {1: name, 2: 'x'},
      );

      // When the stored copy does not have the schema's type, `Ack.map`
      // rebuilds it as a map of nullable values, so the nullable rows above
      // pass whatever type the copy has. An opaque schema cannot rebuild the
      // copy: these rows fail unless the copy has the type itself.
      expectTypedDefault(
        'an opaque map of int?',
        Ack.instance<Map<String, int?>>(),
        {name: null, 'x': 2},
      );
      expectTypedDefault(
        'an opaque map of double?',
        Ack.instance<Map<String, double?>>(),
        {name: null, 'x': 2.5},
      );
      expectTypedDefault(
        'an opaque map of num?',
        Ack.instance<Map<String, num?>>(),
        <String, num?>{name: null, 'x': 2.5},
      );
      expectTypedDefault(
        'an opaque map of bool?',
        Ack.instance<Map<String, bool?>>(),
        {name: null, 'x': false},
      );
      expectTypedDefault(
        'an opaque map of String?',
        Ack.instance<Map<String, String?>>(),
        {name: null, 'x': 'b'},
      );
      expectTypedDefault(
        'an opaque map of DateTime?',
        Ack.instance<Map<String, DateTime?>>(),
        {name: null, 'x': day},
      );
      expectTypedDefault(
        'an opaque map of Uri?',
        Ack.instance<Map<String, Uri?>>(),
        {name: null, 'x': site},
      );
      expectTypedDefault(
        'an opaque map of Duration?',
        Ack.instance<Map<String, Duration?>>(),
        {name: null, 'x': second},
      );
    });

    test('returned by a decoder that was handed a default', () {
      final schema = Ack.codec<String, String, Map<String, int>>(
        input: Ack.string().withDefault('unused'),
        decode: (_) => {name: 1, 'x': 2},
        encode: (_) => 'unused',
      );

      final parsed = schema.safeParse(null).getOrThrow();
      expect(parsed, isA<Map<String, int>>());
      expectFrozenMap(parsed, {name: 1, 'x': 2});
    });
  });

  group('in a copy made by', () {
    test('deepUnmodifiableCopy', () {
      final source = <String, Object?>{name: 1, 'x': 2};

      final copy = deepUnmodifiableCopy(source);
      expect(copy, isA<Map<String, Object?>>());
      expectFrozenMap(copy, {name: 1, 'x': 2});

      // The copy does not follow the source.
      source[name] = 3;
      source['later'] = 4;
      expectFrozenMap(copy, {name: 1, 'x': 2});
    });

    test('deepUnmodifiableCopy, at every level', () {
      final copy = deepUnmodifiableCopy({
        'x': {
          name: [
            {name: 1, 'y': 2},
          ],
          'y': 2,
        },
        name: 3,
      });

      expectFrozenMap(copy, {
        'x': {
          name: [
            {name: 1, 'y': 2},
          ],
          'y': 2,
        },
        name: 3,
      });
    });

    test('deepUnmodifiableCopy, from a typed map', () {
      final copy = deepUnmodifiableCopy(<String, int>{name: 1, 'x': 2});

      expect(copy, isA<Map<String, Object?>>());
      expectFrozenMap(copy, {name: 1, 'x': 2});
    });

    test('deepUnmodifiableCopy, beside keys that are not strings', () {
      final copy = deepUnmodifiableCopy(<Object?, Object?>{
        name: 1,
        2: 'two',
        null: 3,
      });

      expect(copy, isNot(isA<Map<String, Object?>>()));
      expectFrozenMap(copy, {name: 1, 2: 'two', null: 3});
    });

    test('deepUnmodifiableJsonMap', () {
      final source = <String, Object?>{
        name: 1,
        'x': {name: 2, 'y': 3},
      };

      final copy = deepUnmodifiableJsonMap(source);
      expectFrozenMap(copy, {
        name: 1,
        'x': {name: 2, 'y': 3},
      });

      source[name] = 4;
      expect(copy[name], 1);
    });
  });
}

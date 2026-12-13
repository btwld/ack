import 'dart:convert';

import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  group('nested collection round trips', () {
    final row = Ack.object({
      'price': Ack.double(),
      'units': Ack.string()
          .withDefault('05')
          .codec<int>(decode: int.parse, encode: (count) => count.toString()),
    }).refine((map) => map['price'] is double && map['units'] is int);
    _nestedCases(row, (value) => value, 'row', levels: 3);
  });

  test('nested encode refinements see the same fields as direct encode', () {
    final row =
        Ack.object({
          'count': Ack.integer().withDefault(1),
          'label': Ack.string().optional(),
          'note': Ack.string().optional().nullable(),
        }).refine(
          (map) =>
              (map['count'] as int) > 0 &&
              !map.containsKey('label') &&
              map.containsKey('note'),
        );
    final input = <JsonMap>[
      {'note': null},
      {'count': null, 'label': null, 'note': null},
    ];
    final expected = <String, Object?>{'count': 1, 'note': null};

    expect(row.encode(input.first), expected);
    expect(Ack.list(row).encode(input), [expected, expected]);
    expect(Ack.map(row).encode({'row': input.last}), {'row': expected});
    expect(Ack.list(row).safeParse(input).isFail, isTrue);
  });

  test('collection refinements see decoded defaults before encoding', () {
    var encodes = 0;
    final count = Ack.string()
        .withDefault('05')
        .codec<int>(
          decode: int.parse,
          encode: (n) {
            encodes++;
            return n.toString();
          },
        );
    final rows = Ack.list(Ack.object({'count': count}))
        .refine((items) => items.single['count'] == 5);

    expect(rows.encode([{}]), [
      {'count': '5'},
    ]);
    expect(encodes, 1);
  });

  test('nested encode skips defaults for absent or null transforms', () {
    final field = Ack.string().withDefault('x').transform<String>((value) {
      fail('Encoding an omitted or null transform must skip its decoder.');
    });
    final row = Ack.object({
      'label': field.optional(),
      'note': field.nullable(),
    }).refine((map) => !map.containsKey('label') && map['note'] == null);

    expect(
      Ack.list(row).encode([
        {'label': null, 'note': null},
        {'note': null},
      ]),
      [
        {'note': null},
        {'note': null},
      ],
    );
  });

  test('object encode refinements see validated JSON-decoded values', () {
    final schema =
        Ack.object({'price': Ack.double(), 'tags': Ack.list(Ack.string())})
            .refine(
              (map) =>
                  (map['price'] as double) > 0 &&
                  (map['tags'] as List<String>).isNotEmpty,
            );
    final input = jsonDecode('{"price":10,"tags":["a"]}') as JsonMap;

    expect(schema.safeParse(input).isOk, isTrue);
    expect(schema.safeEncode(input).getOrThrow(), {
      'price': 10.0,
      'tags': ['a'],
    });
  });

  test('lazy object encode checks the validated runtime in one pass', () {
    var builds = 0;
    var encodes = 0;
    var checks = 0;
    final schema =
        Ack.lazy<JsonMap, JsonMap>('Price', () {
          builds++;
          return Ack.object({
            'price': Ack.double(),
            'quantity': Ack.string().codec<int>(
              decode: int.parse,
              encode: (n) {
                encodes++;
                return n.toString();
              },
            ),
          });
        }).refine((map) {
          checks++;
          return (map['price'] as double) > 0 && map['quantity'] == 2;
        });

    expect(schema.safeEncode({'price': 10, 'quantity': 2}).getOrThrow(), {
      'price': 10.0,
      'quantity': '2',
    });
    expect(schema.safeEncode({'price': 'bad'}).isFail, isTrue);
    expect(builds, 1);
    expect(encodes, 1);
    expect(checks, 1);
  });

  test('a child validation supplies its parent without another pass', () {
    var calls = 0;
    final field = Ack.string().minLength(2).trim().refine((text) {
      calls++;
      return text == 'x';
    });
    final schema = Ack.object({'field': field})
        .refine((map) => map['field'] == 'x');
    expect(schema.encode({'field': ' x '}), {'field': 'x'});
    expect(calls, 1);
    expect(schema.safeEncode({'field': 'x'}).isFail, isTrue);
    expect(calls, 1);
  });

  test('a codec keeps its original map unless validation changes a field', () {
    final shape = Ack.object({'name': Ack.string().trim()});
    for (final output in [shape, shape.refine((m) => m['name'] == 'Ada')]) {
      final source = <String, Object?>{'name': 'Ada'};
      final codec = Ack.string().codec<JsonMap>(
        decode: (_) => source,
        encode: (m) => m['name'] as String,
        output: output,
      );

      expect(codec.parse('record'), same(source));
      source['name'] = ' Ada ';
      final normalized = codec.parse('record')!;
      expect(normalized, {'name': 'Ada'});
      expect(normalized.clear, throwsUnsupportedError);
      expect(source['name'], ' Ada ');
    }
  });

  test('a parent check sees the child runtime values and extras', () {
    var checks = 0;
    var encodes = 0;
    final count = Ack.string().codec<int>(
      decode: int.parse,
      encode: (n) {
        encodes++;
        return n.toString();
      },
    );
    final child = Ack.object({
      'count': count,
      'note': Ack.string().nullable(),
      'label': Ack.string().optional(),
    }, additionalProperties: true);
    final plain = Ack.object({'child': child});
    final checked = plain.refine((map) {
      checks++;
      final row = map['child'] as JsonMap;
      expect(row.keys, ['count', 'note', 'extra']);
      expect(row.clear, throwsUnsupportedError);
      return row['count'] == 2 && row['extra'] == true;
    });
    for (final schema in [plain, checked]) {
      final encoded = schema.encode({
        'child': {'extra': true, 'label': null, 'count': 2, 'note': null},
      })!;
      final row = encoded['child'] as JsonMap;
      expect(row, {'count': '2', 'note': null, 'extra': true});
      expect(row.keys, ['count', 'note', 'extra']);
      expect(row.clear, throwsUnsupportedError);
    }
    expect(encodes, 2);
    expect(checks, 1);
  });

  test('lazy collection rules receive defaults and skip invalid rows', () {
    final row = Ack.object({'count': Ack.integer().withDefault(1)});
    var checks = 0;
    bool positive(JsonMap value) {
      checks++;
      return (value['count'] as int) > 0;
    }

    final rows = Ack.lazy(
      'Rows',
      () => Ack.list(row),
    ).refine((items) => positive(items.single));
    final byId = Ack.lazy(
      'Index',
      () => Ack.map(row),
    ).refine((items) => positive(items['a']!));
    final single = Ack.lazy(
      'Row',
      () => row.withDefault({'count': 1}),
    ).refine(positive);

    expect(rows.safeEncode([{}]).getOrThrow(), [
      {'count': 1},
    ]);
    expect(byId.safeEncode({'a': {}}).getOrThrow(), {
      'a': {'count': 1},
    });
    expect(single.safeEncode({}).getOrThrow(), {'count': 1});
    expect(
      rows.safeEncode([
        {'count': 'bad'},
      ]).isFail,
      isTrue,
    );
    expect(
      byId.safeEncode({
        'a': {'count': 'bad'},
      }).isFail,
      isTrue,
    );
    expect(checks, 3);
    expect(
      rows.safeEncode([
        {'count': 0},
      ]).isFail,
      isTrue,
    );
    expect(checks, 4);
  });

  test('lazy wrappers see codec runtime values once before encoding', () {
    final calls = <String>[];
    final schema =
        Ack.lazy(
          'Outer',
          () =>
              Ack.lazy(
                'Inner',
                () => Ack.string().codec<JsonMap>(
                  decode: (text) => {'price': double.parse(text)},
                  encode: (map) {
                    calls.add('encode');
                    return (map['price'] as double).toStringAsFixed(1);
                  },
                  output: Ack.object({'price': Ack.double()}),
                ),
              ).refine((map) {
                calls.add('inner');
                return (map['price'] as double) > 0;
              }),
        ).refine((map) {
          calls.add('outer');
          return (map['price'] as double) < 10;
        });

    expect(schema.safeEncode({'price': 2}).getOrThrow(), '2.0');
    expect(calls, ['inner', 'outer', 'encode']);
    calls.clear();
    expect(schema.safeEncode({'price': 10}).isFail, isTrue);
    expect(calls, ['inner', 'outer']);
  });

  test('lazy union rules see the selected branch after coercion', () {
    final schema = Ack.lazy(
      'Price',
      () => Ack.discriminated<JsonMap>(
        discriminatorKey: 'kind',
        schemas: {
          'price': Ack.object({'amount': Ack.double()}),
        },
      ),
    ).refine((map) => (map['amount'] as double) > 0);
    expect(schema.safeEncode({'kind': 'price', 'amount': 3}).getOrThrow(), {
      'kind': 'price',
      'amount': 3.0,
    });
    expect(schema.safeEncode({'kind': 'price', 'amount': -1}).isFail, isTrue);
  });

  test('object encode refinements see validated values in nested objects', () {
    final schema =
        Ack.object({
          'items': Ack.list(Ack.object({'price': Ack.double()})),
          'total': Ack.double(),
        }).refine((order) {
          final items = order['items'] as List<JsonMap>;
          return items.fold(
                0.0,
                (sum, item) => sum + (item['price'] as double),
              ) ==
              order['total'];
        });
    final input = jsonDecode('{"items":[{"price":10}],"total":10}') as JsonMap;

    expect(schema.safeParse(input).isOk, isTrue);
    expect(schema.safeEncode(input).getOrThrow(), {
      'items': [
        {'price': 10.0},
      ],
      'total': 10.0,
    });
  });

  test('typed unions pass normalized branch values to parent checks', () {
    var encodes = 0;
    final branch = Ack.object({'name': Ack.string()}).codec<String>(
      decode: (map) => map['name']! as String,
      encode: (value) {
        encodes++;
        return {'name': value};
      },
      output: Ack.string().minLength(2).trim(),
    );
    final other = Ack.object({'number': Ack.integer()}).codec<String>(
      decode: (map) => map['number'].toString(),
      encode: (value) => {'number': int.parse(value)},
    );
    final union = Ack.discriminated<String>(
      discriminatorKey: 'kind',
      schemas: {'name': branch, 'number': other},
    );
    final parent = Ack.object({'value': union})
        .refine((map) => map['value'] == 'x');
    expect(parent.safeEncode({'value': ' x '}).getOrThrow(), {
      'value': {'kind': 'name', 'name': 'x'},
    });
    expect(encodes, 1);
    final guarded = union.refine((value) => value == 'x');
    expect(guarded.safeEncode(' x ').isOk, isTrue);
    expect(guarded.safeEncode(' y ').isFail, isTrue);
    expect(encodes, 2);
    expect(union.safeEncode('42').isFail, isTrue); // Ambiguous.
  });

  test('a union refinement cannot select between ambiguous branches', () {
    final shape = Ack.object({'name': Ack.string()});
    final plain = shape.codec<String>(
      decode: (map) => map['name']! as String,
      encode: (value) => {'name': value},
    );
    final trimmed = shape.codec<String>(
      decode: (map) => map['name']! as String,
      encode: (value) => {'name': value},
      output: Ack.string().trim(),
    );
    for (final branches in [
      {'plain': plain, 'trimmed': trimmed},
      {'trimmed': trimmed, 'plain': plain},
    ]) {
      final union = Ack.discriminated<String>(
        discriminatorKey: 'kind',
        schemas: branches,
      ).refine((value) => value == 'x');
      expect(union.safeEncode(' x ').isFail, isTrue);
    }
  });

  test('discriminated encode refinements see validated branch values', () {
    final schema = Ack.discriminated<JsonMap>(
      discriminatorKey: 'type',
      schemas: {
        'a': Ack.object({'n': Ack.double()}),
      },
    ).refine((map) => (map['n'] as double) > 0);

    expect(schema.safeParse({'type': 'a', 'n': 1}).isOk, isTrue);
    expect(schema.safeEncode({'type': 'a', 'n': 1}).getOrThrow(), {
      'type': 'a',
      'n': 1.0,
    });
  });

  test(
    'discriminated codec refinements see runtime values before encoding',
    () {
      final branch = Ack.object({'n': Ack.string()}).codec<JsonMap>(
        decode: (map) => {'n': double.parse(map['n'] as String)},
        encode: (map) => {'n': (map['n'] as double).toStringAsFixed(1)},
        output: Ack.object({'n': Ack.double()}),
      );
      var visits = 0;
      JsonMap? refined;
      final schema =
          Ack.discriminated<JsonMap>(
            discriminatorKey: 'type',
            schemas: {'a': branch},
          ).refine((map) {
            visits++;
            refined = map;
            return map['type'] == 'a' && (map['n'] as double) > 0;
          });

      for (final n in <num>[1, 1.0]) {
        final input = <String, Object?>{'type': 'a', 'n': n};
        expect(schema.safeEncode(input).getOrThrow(), {
          'type': 'a',
          'n': '1.0',
        });
        expect(refined, isNot(same(input)));
      }
      expect(visits, 2);
    },
  );
}

// Four choices at each level yield 4 + 16 + 64 distinct shapes. The same
// data goes through every shape so only the container policy varies.
void _nestedCases(
  AckSchema<Object, Object> child,
  Object Function(JsonMap) wrap,
  String name, {
  required int levels,
}) {
  if (levels == 0) return;
  for (final list in [true, false]) {
    final AckSchema<Object, Object> container = list
        ? Ack.list(child)
        : Ack.map(child);
    Object nest(JsonMap row) => list ? [wrap(row)] : {'a': wrap(row)};
    final runtime = nest({'price': 2.0, 'units': 5});
    final wire = nest({'price': 2.0, 'units': '5'});
    final shape = list ? 'list($name)' : 'map($name)';
    for (final lazy in [false, true]) {
      final label = lazy ? 'lazy($shape)' : shape;
      final AckSchema<Object, Object> schema = lazy
          ? Ack.lazy<Object, Object>(
              label,
              () => container,
            ).refine((value) => deepEquals(value, runtime))
          : container;

      test(label, () {
        final missing = nest({'price': 2});
        final explicitNull = nest({'price': 2, 'units': null});
        final invalid = nest({'price': 'bad'});
        final parsed = schema.safeParse(missing).getOrThrow();
        expect(parsed, runtime);
        expect(schema.safeEncode(parsed).getOrThrow(), wire);
        expect(schema.safeEncode(missing).getOrThrow(), wire);
        expect(schema.safeEncode(explicitNull).getOrThrow(), wire);
        expect(schema.safeParse(explicitNull).isFail, isTrue);
        expect(schema.safeParse(invalid).isFail, isTrue);
        expect(schema.safeEncode(invalid).isFail, isTrue);
      });
      _nestedCases(schema, nest, label, levels: levels - 1);
    }
  }
}

import 'dart:convert';

import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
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

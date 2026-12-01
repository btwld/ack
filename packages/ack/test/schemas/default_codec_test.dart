import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  final d = Ack.string().withDefault('x');
  final object = Ack.object({'field': d});
  final map = Ack.map(d);

  test('a root default fills null on parse', () {
    expect(d.safeParse(null).getOrThrow(), 'x');
  });

  test('a root non-nullable default rejects null on encode', () {
    expect(d.safeEncode(null).isFail, isTrue);
  });

  test('an object default fills an omitted key but rejects explicit null', () {
    expect(object.safeParse({}).getOrThrow(), {'field': 'x'});
    expect(object.safeParse({'field': null}).isFail, isTrue);
  });

  test('an object default fills null on encode', () {
    expect(object.safeEncode({'field': null}).getOrThrow(), {'field': 'x'});
  });

  test('a map value default fills null on parse', () {
    expect(map.safeParse({'field': null}).getOrThrow(), {'field': 'x'});
  });

  test('a map value default rejects null on encode', () {
    expect(map.safeEncode({'field': null}).isFail, isTrue);
  });

  for (final (name, wrap)
      in <
        (
          String,
          CodecSchema<String, int> Function(DefaultSchema<String, String>),
        )
      >[
        ('transform', (input) => input.transform(int.parse)),
        (
          'codec',
          (input) =>
              input.codec(decode: int.parse, encode: (n) => n.toString()),
        ),
      ]) {
    test(
      '$name decodes the default at the root and on omitted object fields',
      () {
        final schema = wrap(Ack.string().withDefault('5'));
        final object = Ack.object({'n': schema});
        expect(schema.safeParse(null).getOrThrow(), 5);
        expect(object.safeParse({}).getOrThrow(), {'n': 5});
        expect(object.safeParse({'n': null}).isFail, isTrue);
        expect(object.toJsonSchema()['required'], isNot(contains('n')));
      },
    );

    test('$name decodes an explicit null for a nullable defaulted field', () {
      final schema = wrap(Ack.string().nullable().withDefault('5'));
      final object = Ack.object({'n': schema});
      expect(object.safeParse({'n': null}).getOrThrow(), {'n': 5});
    });
  }

  test('an object codec decodes and encodes a missing or null default', () {
    final schema = Ack.string()
        .withDefault('05')
        .codec(decode: int.parse, encode: (n) => n.toString());
    final object = Ack.object({'n': schema});
    expect(object.safeEncode({}).getOrThrow(), {'n': '5'});
    expect(object.safeEncode({'n': null}).getOrThrow(), {'n': '5'});
    expect(schema.safeEncode(null).isFail, isTrue);
  });
}

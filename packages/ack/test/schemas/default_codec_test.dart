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

  test(
    'typed nested lists survive default snapshots and JSON Schema export',
    () {
      final item = <int>[1];
      final source = <List<int>>[item];
      final schema = Ack.list(Ack.instance<List<int>>()).withDefault(source);

      item[0] = 2;
      source.clear();

      expect(schema.safeParse(null).getOrThrow(), [
        [1],
      ]);
      expect(schema.defaultValue, [
        [1],
      ]);
      expect(() => schema.defaultValue.single[0] = 2, throwsUnsupportedError);

      final json = Ack.object({'field': schema}).toJsonSchema();
      expect(json['required'], isNot(contains('field')));
      final property = (json['properties'] as Map)['field'] as Map;
      expect(property['default'], [
        [1],
      ]);
    },
  );

  final tagsCodec = Ack.list(Ack.string()).codec<Set<String>>(
    decode: (list) => list.toSet(),
    encode: (set) => set.toList(),
  );

  test('lists of codec defaults keep their decoded collection types', () {
    final set = <String>{'a'};
    final source = <Set<String>>[set];
    final schema = Ack.list(tagsCodec).withDefault(source);

    source.clear();
    set.add('b');

    expect(schema.safeParse(null).getOrThrow(), [
      {'a'},
    ]);
    expect(schema.defaultValue, [
      {'a'},
    ]);
    expect(() => schema.defaultValue.single.add('b'), throwsUnsupportedError);
    expect(schema.toJsonSchema()['default'], [
      ['a'],
    ]);
  });

  test('a generated field accepts a typed Set default', () {
    final field = AckSchema.forGeneratedField(tagsCodec)
        .withDefault(const {'a'});
    final schema = Ack.object({'tags': field});

    expect(schema.parse({}), {
      'tags': {'a'},
    });
    expect(schema.encode({}), {
      'tags': ['a'],
    });
    expect(field.defaultValue, {'a'});
    expect(() => field.defaultValue.add('b'), throwsUnsupportedError);
  });

  test('the validated default is cached at construction', () {
    var validations = 0;
    final schema = Ack.list(Ack.string())
        .refine((_) {
          validations++;
          return true;
        }, message: 'count validation')
        .withDefault(['a']);

    expect(validations, 1);
    expect(schema.safeParse(null).getOrThrow(), same(schema.defaultValue));
    expect(schema.safeParse(null).getOrThrow(), same(schema.defaultValue));
    expect(validations, 1);
  });

  test('an invalid default throws at construction', () {
    expect(
      () => Ack.string().minLength(2).withDefault('x'),
      throwsArgumentError,
    );
  });

  test('a default cannot validate against its own unresolved lazy builder', () {
    late final LazySchema<String, String> schema;
    schema = Ack.lazy('recursive default', () => schema.withDefault('x'));

    expect(() => schema.parse('value'), throwsArgumentError);
  });

  test(
    'omitted optional transform fields skip their input defaults on encode',
    () {
      var decodes = 0;
      final field = Ack.string().minLength(2).withDefault('12').transform((
        value,
      ) {
        decodes++;
        return int.parse(value);
      }).optional();
      final schema = Ack.object({'f': field});

      expect(schema.safeEncode({}).getOrThrow(), isEmpty);
      expect(decodes, 0);
      expect(schema.safeEncode({'f': 12}).isFail, isTrue);
      expect(schema.parse({}), {'f': 12});
    },
  );

  test(
    'nullable transform fields encode explicit null with an input default',
    () {
      final field = Ack.string()
          .minLength(2)
          .withDefault('12')
          .transform(int.parse)
          .nullable();
      expect(Ack.object({'f': field}).safeEncode({'f': null}).getOrThrow(), {
        'f': null,
      });
    },
  );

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

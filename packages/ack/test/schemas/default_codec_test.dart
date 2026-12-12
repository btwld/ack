import 'package:ack/ack.dart';
import 'package:test/test.dart';

enum _Role { member }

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

  test(
    'a default does not resolve a late recursive schema at construction',
    () {
      late final ObjectSchema node;
      node = Ack.object({
        'v': Ack.integer(),
        'kids': Ack.list(Ack.lazy('node', () => node)).withDefault([
          {'v': 1, 'kids': []},
        ]),
      });
      expect(node.safeParse({'v': 0}).getOrThrow(), {
        'v': 0,
        'kids': [
          {'v': 1, 'kids': []},
        ],
      });
    },
  );

  test('invalid defaults validate once and report each property path', () {
    var validations = 0;
    final field = Ack.string()
        .refine((_) {
          validations++;
          return false;
        }, message: 'Invalid default.')
        .withDefault('x');

    expect(validations, 0);
    expect(field.defaultValue, 'x');
    final schema = Ack.object({'a': field, 'b': field});
    final error = schema.safeParse({}).getError() as SchemaNestedError;
    expect(error.errors.map((error) => error.path), ['#/a', '#/b']);
    expect(field.safeParse(null).getError().path, '#');
    expect(validations, 1);
  });

  test('cached default errors keep nested constraints and their paths', () {
    final field = Ack.list(Ack.string().minLength(2)).withDefault(['x']);
    expect(field.safeParse(null).isFail, isTrue);

    final parent = Ack.object({'items': field}).safeParse({}).getError();
    final listError = (parent as SchemaNestedError).errors.single;
    final itemError = (listError as SchemaNestedError).errors.single;
    expect(itemError.path, '#/items/0');
    expect(itemError, isA<SchemaConstraintsError>());
  });

  test('discriminator injection preserves branch defaults', () {
    final branch = Ack.object({'v': Ack.integer()}).withDefault({'v': 1});
    final schema = Ack.discriminated<JsonMap>(
      discriminatorKey: 'k',
      schemas: {'a': branch},
    );

    expect(schema.safeParse({'k': 'a', 'v': 2}).getOrThrow(), {
      'k': 'a',
      'v': 2,
    });
    expect(schema.toJsonSchema(), contains('anyOf'));
  });

  test('reading nested map defaults preserves types without validating', () {
    var checks = 0;
    final field = Ack.string().refine((_) {
      checks++;
      return true;
    }, message: 'count');
    final items = ['a'];
    final map = Ack.map(Ack.list(field).nullable());
    final schema = Ack.list(map).withDefault([
      {'letters': items, 'other': null},
    ]);
    items.clear();

    final snapshot = schema.defaultValue.single;
    expect(snapshot['letters']!.single, 'a');
    expect(snapshot, containsPair('other', null));
    expect(snapshot.clear, throwsUnsupportedError);
    expect(snapshot['letters']!.clear, throwsUnsupportedError);
    expect(checks, 0);
    expect(schema.parse(null)!.single, snapshot);
    expect(checks, 1);
  });

  test('a lazy map can restore typed defaults without eager resolution', () {
    var builds = 0;
    final schema = Ack.lazy('roles', () {
      builds++;
      return Ack.map(Ack.enumValues(_Role.values));
    }).withDefault({'user': _Role.member});

    expect(builds, 0);
    expect(schema.defaultValue['user'], _Role.member);
    expect(schema.parse(null), schema.defaultValue);
    expect(builds, 1);
  });

  test('an opaque map default reports an unsupported snapshot type', () {
    final schema = Ack.instance<Map<String, _Role>>().withDefault({
      'user': _Role.member,
    });
    expect(() => schema.defaultValue, throwsUnsupportedError);
    expect(schema.safeParse(null).isFail, isTrue);
  });

  test('opaque maps of URI and duration defaults retain their types', () {
    final home = Uri.parse('https://example.org');
    final links = Ack.instance<Map<String, Uri>>().withDefault({'home': home});
    final times = Ack.instance<Map<int, Duration?>>().withDefault({
      0: Duration.zero,
      1: null,
    });
    expect(links.defaultValue['home'], home);
    expect(links.parse(null)!.clear, throwsUnsupportedError);
    expect(times.defaultValue[0], Duration.zero);
    expect(times.parse(null), containsPair(1, null));
  });

  test('typed map defaults detach the source and later results', () {
    final date = DateTime.utc(2026);
    final source = <String, DateTime>{'a': date};
    final schema = Ack.instance<Map<String, DateTime>>().withDefault(source);
    final first = schema.parse(null)!;

    expect(first, isNot(same(source)));
    source.clear();
    expect(() => first.clear(), throwsUnsupportedError);
    expect(schema.parse(null), {'a': date});
  });

  test('typed list defaults detach the source and later results', () {
    final date = DateTime.utc(2026);
    final source = <DateTime>[date];
    final schema = Ack.instance<List<DateTime>>().withDefault(source);
    final first = schema.parse(null)!;

    source.clear();
    try {
      first.add(DateTime.utc(2027));
    } on UnsupportedError {
      // An immutable result is also detached from subsequent resolutions.
    }
    expect(schema.parse(null), [date]);
  });

  test('opaque nested list defaults detach the source and prior results', () {
    final child = <int>[1];
    final source = <List<int>>[child];
    final schema = Ack.instance<List<List<int>>>().withDefault(source);
    final first = schema.parse(null)!;

    child.add(2);
    source.clear();
    try {
      first.single.add(3);
    } on UnsupportedError {
      // An immutable result is also detached from subsequent resolutions.
    }
    expect(schema.parse(null), [
      [1],
    ]);
  });

  test('opaque list snapshots return a fresh typed copy on every resolve', () {
    final uri = Uri.parse('https://example.org');
    final source = <Uri>[uri];
    final schema = Ack.instance<List<Uri>>().withDefault(source);
    source.clear();

    schema.defaultValue.clear();
    schema.parse(null)!.clear();
    expect(schema.parse(null), [uri]);
  });

  test('detaching opaque items retains the types of enclosing collections', () {
    final uri = Uri.parse('https://example.org');
    final source = [uri];
    final row = Ack.map(Ack.instance<List<Uri>>());
    final map = row.withDefault({'links': source});
    final nested = Ack.list(row).withDefault([
      {'links': source},
    ]);
    source.clear();

    final first = map.safeParse(null).getOrThrow()!;
    final rows = nested.safeParse(null).getOrThrow()!;
    expect(first['links'], [uri]);
    expect(rows.single['links'], [uri]);
    first['links']!.clear();
    rows.single['links']!.clear();
    expect(map.parse(null)!['links'], [uri]);
    expect(nested.parse(null)!.single['links'], [uri]);
    expect(() => first.clear(), throwsUnsupportedError);
    expect(() => rows.clear(), throwsUnsupportedError);
  });

  test('reading a typed default detects a cycle through fluent copies', () {
    var builds = 0;
    late final LazySchema<Map<String, String?>, Map<String, _Role?>> lazy;
    lazy = Ack.lazy('roles', () {
      if (++builds > 2) fail('Repeated the same lazy alias.');
      return lazy.optional();
    });
    final schema = lazy.withDefault({'user': _Role.member});

    expect(() => schema.defaultValue, throwsUnsupportedError);
    expect(builds, 1);
  });

  test('the validated default is cached on first resolution', () {
    var validations = 0;
    final schema = Ack.list(Ack.string())
        .refine((_) {
          validations++;
          return true;
        }, message: 'count validation')
        .withDefault(['a']);

    expect(validations, 0);
    expect(schema.defaultValue, ['a']);
    expect(validations, 0);
    final parsed = schema.safeParse(null).getOrThrow();
    expect(schema.safeParse(null).getOrThrow(), same(parsed));
    expect(validations, 1);
  });

  test('a default-wrapped lazy alias respects maxDepth', () {
    late final LazySchema<String, String> schema;
    schema = Ack.lazy(
      'recursive default',
      () => schema.withDefault('x'),
      maxDepth: 1,
    );

    expect(schema.safeParse('value').getError(), isA<SchemaConstraintsError>());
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

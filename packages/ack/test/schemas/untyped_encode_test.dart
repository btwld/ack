import 'dart:convert';

import 'package:ack/ack.dart';
import 'package:ack/src/schemas/schema.dart' show SchemaOperation;
import 'package:test/test.dart';

void main() {
  final tags = Ack.list(Ack.string());
  final object = Ack.object({'tags': tags});
  final AckSchema<Object, Object> erased = tags;

  final cases = <(String, AckSchema<Object, Object>, Object, Object)>[
    ('object list', object, {'tags': []}, {'tags': <String>[]}),
    (
      'object double',
      Ack.object({'price': Ack.double()}),
      {'price': 10},
      {'price': 10.0},
    ),
    (
      'object integer',
      Ack.object({'count': Ack.integer()}),
      {'count': 2.0},
      {'count': 2},
    ),
    (
      'object map',
      Ack.object({'values': Ack.map(Ack.string())}),
      {'values': {}},
      {'values': <String, String>{}},
    ),
    ('map', Ack.map(erased), {'a': []}, {'a': <String>[]}),
    ('anyOf list branch', Ack.anyOf([erased, Ack.string()]), [], <String>[]),
    (
      'anyOf object branch',
      Ack.anyOf([object, Ack.string()]),
      {'tags': []},
      {'tags': <String>[]},
    ),
    (
      'discriminated object branch',
      Ack.discriminated<JsonMap>(
        discriminatorKey: 'type',
        schemas: {'a': object},
      ),
      {'type': 'a', 'tags': []},
      {'type': 'a', 'tags': <String>[]},
    ),
  ];
  for (final (name, schema, literal, expected) in cases) {
    test('$name encodes an untyped literal', () {
      expect(schema.safeEncode(literal).getOrThrow(), expected);
    });

    test('$name encodes a JSON-decoded value', () {
      final decoded = jsonDecode(jsonEncode(literal)) as Object;
      expect(schema.safeEncode(decoded).getOrThrow(), expected);
    });
  }

  test('list encodes an untyped literal item', () {
    expect(Ack.list(erased).safeEncode([[]]).getOrThrow(), [<String>[]]);
  });

  test('list encodes a JSON-decoded item', () {
    final decoded = (jsonDecode('[[]]') as List).cast<Object>();
    expect(Ack.list(erased).safeEncode(decoded).getOrThrow(), [<String>[]]);
  });

  test('an invalid nested runtime value remains a failure', () {
    final result = object.safeEncode({
      'tags': [1],
    });
    expect(result.isFail, isTrue);
  });

  group('discriminated encode with an untyped map', () {
    final union = Ack.discriminated<JsonMap>(
      discriminatorKey: 'type',
      schemas: {
        'b': Ack.object({'n': Ack.double()}),
      },
    );
    final input = <dynamic, dynamic>{'type': 'b', 'n': 1};
    final expected = {'type': 'b', 'n': 1.0};

    test('accepts an untyped root value when called internally', () {
      expect(union.safeParse(input).getOrThrow(), expected);
      final context = SchemaContext(
        name: 'union',
        schema: union,
        value: input,
        operation: SchemaOperation.encode,
      );
      // The public entry point requires a JsonMap at the root.
      // ignore: invalid_use_of_protected_member
      expect(union.encodeWithContext(input, context).getOrThrow(), expected);
    });

    test('accepts an untyped map nested in an object', () {
      final schema = Ack.object({'union': union});
      expect(schema.safeEncode({'union': input}).getOrThrow(), {
        'union': expected,
      });
    });
  });

  test('nested encoding checks a constraint before applying a normalizer', () {
    final string = Ack.string().minLength(2).trim();
    final schema = Ack.object({
      'scalar': string,
      'list': Ack.list(string),
      'map': Ack.map(string),
    });

    expect(
      schema.safeEncode({
        'scalar': ' x ',
        'list': [' x '],
        'map': {'a': ' x '},
      }).getOrThrow(),
      {
        'scalar': 'x',
        'list': ['x'],
        'map': {'a': 'x'},
      },
    );
  });

  test('anyOf preserves constraint and normalizer order when encoding', () {
    final schema = Ack.anyOf([Ack.string().minLength(2).trim(), Ack.integer()]);

    expect(schema.safeEncode(' x ').getOrThrow(), 'x');
  });
}

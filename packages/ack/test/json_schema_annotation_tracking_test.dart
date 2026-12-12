import 'package:ack/ack.dart';
import 'package:test/test.dart';

void _check(AckSchema<Object, Object> schema, Object value, {String? failsAt}) {
  for (final result in [schema.safeParse(value), schema.safeEncode(value)]) {
    if (failsAt == null) {
      expect(result.isOk, isTrue, reason: '$value');
    } else {
      expect(
        result.getError(),
        isA<JsonSchemaValidationError>().having(
          (error) => error.path,
          'instance path',
          failsAt,
        ),
      );
    }
  }
}

void main() {
  test('parsed collections are detached and recursively read-only', () {
    final schema = Ack.fromJsonSchema(true);
    final items = <Object?>['a'];
    final record = <String, Object?>{'tags': items};
    final input = [record, record];
    final parsed = schema.parse(input)! as List;
    items.add('b');
    record.clear();
    input.clear();
    expect(parsed, hasLength(2));
    expect(parsed.first, same(parsed.last));
    final copy = parsed.first as Map;
    expect(copy['tags'], ['a']);
    expect(parsed.clear, throwsUnsupportedError);
    expect(copy.clear, throwsUnsupportedError);
    expect((copy['tags'] as List).clear, throwsUnsupportedError);
  });

  test('only successful branches contribute annotations through refs', () {
    final schema = Ack.fromJsonSchema({
      r'$defs': {
        'Base': {
          'properties': {'id': true},
          'dependentSchemas': {
            'id': {
              'properties': {'tag': true},
            },
          },
        },
      },
      'allOf': [
        {r'$ref': r'#/$defs/Base'},
        {
          'anyOf': [
            {
              'properties': {'first': true},
            },
            {
              'properties': {'second': true},
            },
            {
              'properties': {'partial': true, 'id': false},
            },
          ],
        },
      ],
      'unevaluatedProperties': false,
    });
    final valid = {'id': 1, 'tag': 2, 'first': 3, 'second': 4};
    _check(schema, valid);
    _check(schema, {'partial': 0, ...valid}, failsAt: '#/partial');
  });

  test('a sibling cannot consume annotations from an earlier branch', () {
    final schema = Ack.fromJsonSchema({
      'allOf': [
        {
          'properties': {'id': true},
        },
        {'unevaluatedProperties': false},
      ],
      'unevaluatedProperties': true,
    });
    _check(schema, {'id': 1}, failsAt: '#/id');
  });

  test('if contributes annotations only when the condition passes', () {
    final schema = Ack.fromJsonSchema({
      'if': {
        'properties': {
          'mark': true,
          'kind': {'const': 'x'},
        },
      },
      'then': {
        'properties': {'x': true},
      },
      'else': {
        'properties': {'kind': true, 'y': true},
      },
      'unevaluatedProperties': false,
    });
    _check(schema, {'mark': 0, 'kind': 'x', 'x': 1});
    _check(schema, {'kind': 'y', 'y': 1});
    _check(schema, {'mark': 0, 'kind': 'y', 'y': 1}, failsAt: '#/mark');
  });

  test('nested arrays collect all contains matches independently', () {
    final schema = Ack.fromJsonSchema({
      r'$defs': {
        'Row': {
          'prefixItems': [
            {'type': 'string'},
          ],
          'contains': {'type': 'integer'},
        },
      },
      'items': {r'$ref': r'#/$defs/Row', 'unevaluatedItems': false},
    });
    _check(schema, [
      ['a', 1, 2],
      ['b', 3],
    ]);
    _check(schema, [
      ['a', 1, 2],
      ['b', 3, 'extra'],
    ], failsAt: '#/1/2');
  });

  test('unused annotations do not change format callback order', () {
    final calls = <String>[];
    const host = {'format': 'idn-hostname'};
    Map<String, Object> field(String name) => {
      'properties': {name: host},
    };
    final schema = Ack.fromJsonSchema(
      {
        'anyOf': [field('a'), field('b')],
        'oneOf': [field('c'), field('d'), field('e')],
        'if': field('condition'),
        'then': field('selected'),
        'else': field('other'),
        'properties': {
          'hosts': {'contains': host},
        },
      },
      assertFormats: true,
      unicodeNormalizer: (value) {
        calls.add(value);
        return value;
      },
    );
    final input = {
      'a': 'a',
      'b': 'b',
      'c': 'c',
      'd': 'd-',
      'e': 'e-',
      'condition': 'f',
      'selected': 'g',
      'other': 'unused',
      'hosts': ['h', 'i'],
    };
    for (final check in [schema.safeParse, schema.safeEncode]) {
      calls.clear();
      expect(check(input).isOk, isTrue);
      expect(calls, ['a', 'b', 'c', 'd-', 'e-', 'f', 'g', 'h', 'i']);
      calls.clear();
      expect(check({...input, 'd': 'd'}).isFail, isTrue);
      expect(calls, ['a', 'b', 'c', 'd', 'e-']);
    }
  });
}

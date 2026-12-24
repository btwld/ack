import 'package:ack/ack.dart';
import 'package:test/test.dart';

List<Object?> _nestedList(int depth) {
  var value = <Object?>[];
  for (var i = 1; i < depth; i++) {
    value = [value];
  }
  return value;
}

Matcher _depthError(String path) => isA<SchemaConstraintsError>()
    .having((error) => error.path, 'path', path)
    .having(
      (error) => error.constraints.single.constraint.constraintKey,
      'constraint key',
      'max_collection_depth',
    );

Matcher _notJsonError(String path) => isA<SchemaValidationError>()
    .having((error) => error.path, 'path', path)
    .having(
      (error) => error.message,
      'message',
      startsWith('Expected a JSON-safe value'),
    );

SchemaError _propertyError(SchemaResult<Object> result) =>
    (result.getError() as SchemaNestedError).errors.single;

final class _RejectEveryObject extends Constraint<JsonMap>
    with Validator<JsonMap> {
  const _RejectEveryObject()
    : super(constraintKey: 'reject_every_object', description: 'Always fails.');

  @override
  bool isValid(JsonMap value) => false;

  @override
  String buildMessage(JsonMap value) => 'Rejected.';
}

void main() {
  // An unknown property of an object that allows additional properties is
  // validated as an arbitrary JSON value, the same as a property declared
  // `Ack.any().nullable()`.
  final passthrough = Ack.object({
    'id': Ack.integer(),
  }, additionalProperties: true);
  final declared = Ack.object({
    'id': Ack.integer(),
    'extra': Ack.any().nullable(),
  });

  group('depth limit of an unknown property', () {
    // The object is the first of the 100 collections allowed on a path.
    final depthPath = '#/extra${'/0' * 99}';

    for (final (name, schema) in [
      ('unknown property', passthrough),
      ('declared Ack.any().nullable() property', declared),
    ]) {
      test('$name: parse accepts 99 nested lists and rejects 100', () {
        final within = {'id': 1, 'extra': _nestedList(99)};
        final beyond = {'id': 1, 'extra': _nestedList(100)};

        expect(schema.safeParse(within).isOk, isTrue);
        expect(
          _propertyError(schema.safeParse(beyond)),
          _depthError(depthPath),
        );
      });

      test('$name: encode accepts 99 nested lists and rejects 100', () {
        final within = {'id': 1, 'extra': _nestedList(99)};
        final beyond = {'id': 1, 'extra': _nestedList(100)};

        expect(schema.safeEncode(within).isOk, isTrue);
        expect(
          _propertyError(schema.safeEncode(beyond)),
          _depthError(depthPath),
        );
      });
    }

    test('a nested passthrough object counts toward the limit', () {
      final schema = Ack.object({'child': passthrough});
      final within = {
        'child': {'id': 1, 'extra': _nestedList(98)},
      };
      final beyond = {
        'child': {'id': 1, 'extra': _nestedList(99)},
      };
      final nestedPath = '#/child/extra${'/0' * 98}';

      expect(schema.safeParse(within).isOk, isTrue);
      expect(schema.safeEncode(within).isOk, isTrue);
      for (final result in [
        schema.safeParse(beyond),
        schema.safeEncode(beyond),
      ]) {
        final child = _propertyError(result) as SchemaNestedError;
        expect(child.path, '#/child');
        expect(child.errors.single, _depthError(nestedPath));
      }
    });

    test('a wire view rejects what its passthrough object rejects', () {
      // Generated class-first models expose this view as `wireSchema`. It
      // copies the input without a depth limit of its own, so it relies on
      // the object having bounded every value first.
      final wire = Ack.preserveBoundary(passthrough);
      final within = {'id': 1, 'extra': _nestedList(99)};

      for (final result in [wire.safeParse(within), wire.safeEncode(within)]) {
        final copy = result.getOrThrow()!;
        expect(deepEquals(copy, within), isTrue);
        expect(copy['extra'], isNot(same(within['extra'])));
      }
      for (final depth in [100, 20000]) {
        final beyond = {'id': 1, 'extra': _nestedList(depth)};
        for (final result in [
          wire.safeParse(beyond),
          wire.safeEncode(beyond),
        ]) {
          expect(
            _propertyError(result),
            _depthError(depthPath),
            reason: '$depth nested lists',
          );
        }
      }
    });

    test('a failing object constraint never sees an unbounded value', () {
      // The default error context of a constraint calls toString() on the
      // object. That is only safe once every unknown property is bounded.
      final schema = passthrough.constrain(const _RejectEveryObject());
      final beyond = {'id': 1, 'extra': _nestedList(5000)};
      final within = {'id': 1, 'extra': _nestedList(99)};

      for (final result in [
        schema.safeParse(beyond),
        schema.safeEncode(beyond),
      ]) {
        expect(_propertyError(result), _depthError(depthPath));
      }
      for (final result in [
        schema.safeParse(within),
        schema.safeEncode(within),
      ]) {
        final error = result.getError() as SchemaConstraintsError;
        expect(error.constraints.single.constraintKey, 'reject_every_object');
      }
    });
  });

  group('value of an unknown property', () {
    test('a cyclic value fails on parse and encode', () {
      final list = <Object?>[];
      list.add(list);
      final map = <String, Object?>{};
      map['self'] = map;

      for (final extra in <Object>[list, map]) {
        final input = {'id': 1, 'extra': extra};
        for (final schema in [passthrough, Ack.preserveBoundary(passthrough)]) {
          expect(
            _propertyError(schema.safeParse(input)),
            _notJsonError('#/extra'),
          );
          expect(
            _propertyError(schema.safeEncode(input)),
            _notJsonError('#/extra'),
          );
        }
      }
    });

    test('a value that is not JSON fails on parse and encode', () {
      final values = <String, Object>{
        'DateTime': DateTime.utc(2024),
        'NaN': double.nan,
        'infinity': double.infinity,
        'Set': {1, 2},
        'map with a non-string key': {3: 'three'},
        'DateTime inside a list': [
          'ok',
          [DateTime.utc(2024)],
        ],
        'NaN inside a map': {
          'ok': 1,
          'bad': {'value': double.nan},
        },
      };

      for (final MapEntry(key: name, value: extra) in values.entries) {
        final input = {'id': 1, 'extra': extra};
        for (final schema in [passthrough, Ack.preserveBoundary(passthrough)]) {
          expect(
            _propertyError(schema.safeParse(input)),
            _notJsonError('#/extra'),
            reason: 'parse: $name',
          );
          expect(
            _propertyError(schema.safeEncode(input)),
            _notJsonError('#/extra'),
            reason: 'encode: $name',
          );
        }
      }
    });

    test('every failing unknown property is reported at its own key', () {
      final result = passthrough.safeParse({
        'id': 1,
        'fine': {
          'a': [1, 'two', true, null, 2.5],
        },
        'a/b': DateTime.utc(2024),
        'deep': _nestedList(100),
      });

      final errors = (result.getError() as SchemaNestedError).errors;
      expect(errors, hasLength(2));
      expect(errors.first, _notJsonError('#/a~1b'));
      expect(errors.last, _depthError('#/deep${'/0' * 99}'));
    });

    test('an explicit null and JSON scalars are accepted unchanged', () {
      final input = <String, Object?>{
        'id': 1,
        'nothing': null,
        'text': 'value',
        'count': 3,
        'ratio': 0.5,
        'flag': false,
      };

      final parsed = passthrough.parse(input)!;
      expect(parsed, input);
      expect(parsed.containsKey('nothing'), isTrue);

      final encoded = passthrough.encode(input)!;
      expect(encoded, input);
      expect(encoded.containsKey('nothing'), isTrue);
    });

    test('a parsed value is detached from the input and unmodifiable', () {
      final items = <Object?>[1, 2];
      final meta = <String, Object?>{'key': 'value', 'items': items};
      final input = <String, Object?>{'id': 1, 'meta': meta, 'tags': items};

      final result = passthrough.parse(input)!;
      final parsedMeta = result['meta'] as Map<String, Object?>;
      final parsedItems = parsedMeta['items'] as List<Object?>;

      expect(parsedMeta, isNot(same(meta)));
      expect(parsedItems, isNot(same(items)));
      expect(result['tags'], isNot(same(items)));
      expect(() => parsedMeta['key'] = 'modified', throwsUnsupportedError);
      expect(() => parsedMeta.remove('key'), throwsUnsupportedError);
      expect(() => parsedItems.add(3), throwsUnsupportedError);
      expect(() => (result['tags'] as List).clear(), throwsUnsupportedError);

      // The failed writes did not reach the caller's collections, and later
      // changes to the input do not reach the result.
      expect(meta, {
        'key': 'value',
        'items': [1, 2],
      });
      items.add(3);
      meta['key'] = 'changed by the caller';
      expect(result, {
        'id': 1,
        'meta': {
          'key': 'value',
          'items': [1, 2],
        },
        'tags': [1, 2],
      });
    });

    test('encode accepts nested JSON collections', () {
      final input = <String, Object?>{
        'id': 1,
        'meta': {
          'tags': ['a', 'b'],
          'nothing': null,
        },
      };

      expect(passthrough.encode(input), input);
    });
  });
}

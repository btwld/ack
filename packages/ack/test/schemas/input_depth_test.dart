import 'dart:collection';
import 'dart:typed_data';

import 'package:ack/ack.dart';
import 'package:test/test.dart';

List<Object?> _nestedList(int depth) {
  var value = <Object?>[];
  for (var i = 1; i < depth; i++) {
    value = [value];
  }
  return value;
}

Map<String, Object?> _nestedMap(int depth) {
  var value = <String, Object?>{};
  for (var i = 1; i < depth; i++) {
    value = {'k': value};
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

/// [depth] nested collection schemas: [innermost] and the schemas that [wrap]
/// puts around it.
AckSchema<Object, Object> _nestedSchema(
  int depth, {
  required AckSchema<Object, Object> innermost,
  required AckSchema<Object, Object> Function(AckSchema<Object, Object>) wrap,
}) {
  var schema = innermost;
  for (var i = 1; i < depth; i++) {
    schema = wrap(schema);
  }
  return schema;
}

/// Like [_nestedList], with the element type that a list schema encodes.
List<Object> _nestedRuntimeList(int depth) {
  var value = <Object>[];
  for (var i = 1; i < depth; i++) {
    value = [value];
  }
  return value;
}

/// [depth] nested maps, each inside the value of [key] in the map around it.
Map<String, Object?> _nestedMap(int depth, String key) {
  var value = <String, Object?>{};
  for (var i = 1; i < depth; i++) {
    value = {key: value};
  }
  return value;
}

/// The single failure below [error], under any number of nested errors.
SchemaError _onlyLeaf(SchemaError error) {
  var leaf = error;
  while (leaf is SchemaNestedError) {
    leaf = leaf.errors.single;
  }
  return leaf;
}

Matcher _depthErrorWithMessage(String path) => allOf(
  _depthError(path),
  isA<SchemaConstraintsError>().having(
    (error) => error.constraints.single.message,
    'constraint message',
    'Input exceeds the maximum collection depth of 100.',
  ),
);

class _ObservedList extends ListBase<Object?> {
  _ObservedList(this.items);

  final List<Object?> items;
  int reads = 0;

  @override
  int get length => items.length;

  @override
  Object? operator [](int index) {
    reads++;
    return items[index];
  }

  @override
  set length(int value) => throw UnsupportedError('read only');

  @override
  void operator []=(int index, Object? value) =>
      throw UnsupportedError('read only');
}

void main() {
  final path = '#${'/0' * 100}';

  test('any bounds both parse and encode of deeply nested lists', () {
    final schema = Ack.any();
    final value = _nestedList(10000);
    expect(schema.safeParse(value).getError(), _depthError(path));
    expect(schema.safeEncode(value).getError(), _depthError(path));
  });

  test('imported schemas bound traversal even without assertions', () {
    final schema = Ack.fromJsonSchema({});
    final value = _nestedList(20000);
    expect(schema.safeParse(value).getError(), _depthError(path));
    expect(schema.safeEncode(value).getError(), _depthError(path));
  });

  test('depth diagnostics use the collection produced by a codec', () {
    final value = _nestedList(101);
    final schema = Ack.list(Ack.integer()).codec<Object>(
      decode: (_) => value,
      encode: (_) => <int>[],
      output: Ack.any(),
    );

    final error = schema.safeParse(<int>[]).getError();
    expect(error, _depthError(path));
    expect(error.value, isEmpty);
  });

  test('the outer object counts toward the collection depth limit', () {
    final schema = Ack.object({'nested': Ack.any()});
    final withinLimit = {'nested': _nestedList(99)};
    final beyondLimit = {'nested': _nestedList(100)};
    final nestedPath = '#/nested${'/0' * 99}';

    expect(schema.safeParse(withinLimit).isOk, isTrue);
    expect(schema.safeEncode(withinLimit).isOk, isTrue);
    for (final result in [
      schema.safeParse(beyondLimit),
      schema.safeEncode(beyondLimit),
    ]) {
      final parent = result.getError() as SchemaNestedError;
      expect(parent.errors.single, _depthError(nestedPath));
    }
  });

  // Typed collection schemas count their own nesting. They do not use the
  // walk that bounds `Ack.any()` and imported schemas.
  group('typed schemas allow 100 nested collections and reject 101', () {
    void expectLimit({
      required AckSchema<Object, Object> Function(int depth) schema,
      required Object Function(int depth) value,
      required String rejectedPath,
    }) {
      final allowed = schema(100);
      expect(allowed.safeParse(value(100)).getOrThrow(), value(100));
      expect(allowed.safeEncode(value(100)).getOrThrow(), value(100));

      final rejected = schema(101);
      for (final result in [
        rejected.safeParse(value(101)),
        rejected.safeEncode(value(101)),
      ]) {
        expect(
          _onlyLeaf(result.getError()),
          _depthErrorWithMessage(rejectedPath),
        );
      }
    }

    test('lists', () {
      expectLimit(
        schema: (depth) => _nestedSchema(
          depth,
          innermost: Ack.list(Ack.integer()),
          wrap: Ack.list,
        ),
        value: _nestedRuntimeList,
        rejectedPath: path,
      );
    });

    test('maps', () {
      expectLimit(
        schema: (depth) => _nestedSchema(
          depth,
          innermost: Ack.map(Ack.integer()),
          wrap: Ack.map,
        ),
        value: (depth) => _nestedMap(depth, 'key'),
        rejectedPath: '#${'/key' * 100}',
      );
    });

    test('objects', () {
      expectLimit(
        schema: (depth) => _nestedSchema(
          depth,
          innermost: Ack.object({}),
          wrap: (child) => Ack.object({'child': child}),
        ),
        value: (depth) => _nestedMap(depth, 'child'),
        rejectedPath: '#${'/child' * 100}',
      );
    });
  });

  test('a typed depth failure prints its path and the limit', () {
    final rejected = _nestedSchema(
      101,
      innermost: Ack.list(Ack.integer()),
      wrap: Ack.list,
    );

    expect(
      rejected.safeParse(_nestedList(101)).getError().toString(),
      '$path: Constraints not met: '
      'Input exceeds the maximum collection depth of 100.',
    );
  });

  test('recursive trees use the lazy schema maxDepth', () {
    late final LazySchema<JsonMap, JsonMap> tree;
    tree = Ack.lazy(
      'tree',
      () => Ack.object({'v': Ack.integer(), 'children': Ack.list(tree)}),
      maxDepth: 1000,
    );

    JsonMap value = {'v': 1, 'children': []};
    for (var level = 1; level <= 300; level++) {
      if (level == 50 || level == 300) {
        expect(tree.safeParse(value).isOk, isTrue, reason: 'level $level');
      }
      value = {
        'v': 1,
        'children': [value],
      };
    }
  });

  test('a wire view copies a tree already bounded by lazy validation', () {
    late final LazySchema<JsonMap, JsonMap> tree;
    tree = Ack.lazy(
      'tree',
      () => Ack.object({'children': Ack.list(tree)}),
      maxDepth: 300,
    );
    JsonMap input = {'children': []};
    for (var i = 1; i < 150; i++) {
      input = {
        'children': [input],
      };
    }
    expect(tree.safeParse(input).isOk, isTrue);
    final wire = Ack.preserveBoundary(tree);
    for (final result in [wire.safeParse(input), wire.safeEncode(input)]) {
      final copy = result.getOrThrow();
      expect(deepEquals(copy, input), isTrue);
      expect(copy, isNot(same(input)));
    }
  });

  test('type mismatch and instance schemas do not walk collections', () {
    final value = _ObservedList([1]);
    expect(Ack.string().safeParse(value).isFail, isTrue);
    expect(Ack.instance<List>().safeParse(value).getOrThrow(), same(value));
    expect(value.reads, 0);

    final bytes = Uint8List(20 * 1024 * 1024);
    expect(
      Ack.instance<Uint8List>().safeParse(bytes).getOrThrow(),
      same(bytes),
    );
  });

  group('a missing required key is reported without reading the input', () {
    // The object that lacks the key has not been validated yet, so the error
    // must not copy it or call toString() on it. The values below are far
    // deeper than a recursive walk can follow.
    Matcher missing(String key) => isA<SchemaConstraintsError>()
        .having((error) => error.path, 'path', '#/$key')
        .having(
          (error) => error.constraints.single,
          'violation',
          isA<ConstraintError>()
              .having(
                (violation) => violation.constraintKey,
                'constraint key',
                'object_required_property_missing',
              )
              .having(
                (violation) => violation.message,
                'message',
                'Required property "$key" is missing.',
              )
              .having((violation) => violation.context, 'context', isNull),
        );

    for (final (label, segment, build) in <(String, String, Object Function())>[
      ('5,000 nested lists', '0', () => _nestedList(5000)),
      ('200,000 nested lists', '0', () => _nestedList(200000)),
      ('5,000 nested maps', 'k', () => _nestedMap(5000)),
      ('200,000 nested maps', 'k', () => _nestedMap(200000)),
    ]) {
      test('strict object, $label under an unknown key', () {
        final schema = Ack.object({'name': Ack.string()});
        final input = {'x': build()};

        final error = schema.safeParse(input).getError() as SchemaNestedError;
        expect(error.errors, hasLength(2));
        expect(error.errors.first, missing('name'));
        expect(error.errors.last.path, '#/x');
        expect(() => schema.parse(input), throwsA(isA<AckException>()));
      });

      test('object with $label in a declared Ack.any() sibling', () {
        final schema = Ack.object({'name': Ack.string(), 'data': Ack.any()});
        final input = {'data': build()};

        final error = schema.safeParse(input).getError() as SchemaNestedError;
        expect(error.errors, hasLength(2));
        expect(error.errors.first, missing('name'));
        expect(error.errors.last, _depthError('#/data${'/$segment' * 99}'));
        expect(() => schema.parse(input), throwsA(isA<AckException>()));
      });

      test('discriminated union without its discriminator, $label', () {
        final schema = Ack.discriminated(
          discriminatorKey: 'type',
          schemas: {
            'a': Ack.object({'x': Ack.any()}),
          },
        );
        final input = {'x': build()};

        expect(schema.safeParse(input).getError(), missing('type'));
        expect(schema.safeEncode(input).getError(), missing('type'));
        expect(() => schema.parse(input), throwsA(isA<AckException>()));
      });
    }
  });

  test('JSON walks visit shared subtrees without expanding every path', () {
    final branches = <_ObservedList>[_ObservedList([])];
    for (var i = 0; i < 30; i++) {
      final child = branches.last;
      branches.add(_ObservedList([child, child]));
    }
    for (final schema in <AckSchema<Object, Object>>[
      Ack.string(),
      Ack.any(),
      Ack.fromJsonSchema({}),
    ]) {
      expect(schema.safeParse(branches.last).isOk, schema is! StringSchema);
      expect(
        branches.map((branch) => branch.reads),
        everyElement(lessThan(10)),
      );
    }
  });

  test('a shared subtree is still checked on a deeper path', () {
    final child = _nestedList(2);
    Object deeper = child;
    for (var i = 0; i < 98; i++) {
      deeper = [deeper];
    }
    final value = [child, deeper];
    final deepPath = '#/1${'/0' * 99}';
    for (final schema in [Ack.any(), Ack.fromJsonSchema({})]) {
      expect(schema.safeParse(value).getError(), _depthError(deepPath));
    }
  });
}

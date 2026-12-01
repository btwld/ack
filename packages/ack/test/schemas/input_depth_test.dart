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

Matcher _depthError(String path) => isA<SchemaConstraintsError>()
    .having((error) => error.path, 'path', path)
    .having(
      (error) => error.constraints.single.constraint.constraintKey,
      'constraint key',
      'max_collection_depth',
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

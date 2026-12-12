import 'dart:collection';

import 'package:ack/ack.dart';
import 'package:test/test.dart';

import 'support/measure.dart';

final class _CountingLeaf extends ListBase<int> {
  int reads = 0;

  @override
  int get length => 1;

  @override
  set length(int value) => throw UnsupportedError('fixed length');

  @override
  int operator [](int index) {
    reads++;
    return 1;
  }

  @override
  void operator []=(int index, int value) =>
      throw UnsupportedError('read only');
}

void main() {
  test('a scalar enum does not rewalk a shared subtree for every path', () {
    final leaf = _CountingLeaf();
    Object input = leaf;
    for (var i = 0; i < 12; i++) {
      input = [input, input];
    }
    final schema = Ack.fromJsonSchema({
      'enum': ['label'],
    });
    expect(schema.safeEncode(input).isFail, isTrue);
    expect(leaf.reads, lessThan(10));
  });

  test('large enum membership respects JSON equality in both directions', () {
    final schema = Ack.fromJsonSchema({
      'enum': [
        for (var i = 0; i < 2000; i++) 'label$i',
        {
          'a': [1, 2],
          'b': false,
        },
        null,
      ],
    });
    final equivalent = {
      'b': false,
      'a': [1.0, 2.0],
    };
    expect(schema.safeParse(equivalent).isOk, isTrue);
    expect(schema.safeEncode(equivalent).isOk, isTrue);
    expect(schema.safeParse(null).isOk, isTrue);
    expect(schema.safeParse('label1999').isOk, isTrue);
    expect(schema.safeEncode('label2000').isFail, isTrue);
    expect(schema.safeParse({...equivalent, 'b': 0}).isFail, isTrue);
  });

  test('enum compilation grows linearly with distinct values', () {
    double elapsed(int size) {
      final document = {'enum': List<int>.generate(size, (i) => i)};
      return measure(() => Ack.fromJsonSchema(document));
    }

    final small = elapsed(2000);
    final large = elapsed(20000);
    expect(
      large / small,
      lessThan(40),
      reason: '10x input must stay below 40x',
    );
  });

  test('enum dedupe preserves first values and JSON numeric equality', () {
    final schema = Ack.fromJsonSchema({
      'enum': [
        1,
        1.0,
        [1],
        [1.0],
        {'a': 1, 'b': 2},
        {'b': 2.0, 'a': 1.0},
        null,
        null,
        true,
        true,
      ],
    });
    final definitions = schema.toJsonSchemaDraft7()['definitions']! as Map;
    expect(
      definitions.values,
      contains(
        containsPair('enum', [
          1,
          [1],
          {'a': 1, 'b': 2},
          null,
          true,
        ]),
      ),
    );
    expect(schema.safeParse([1.0]).isOk, isTrue);
    expect(schema.safeEncode({'b': 2.0, 'a': 1.0}).isOk, isTrue);
    expect(schema.safeParse(false).isFail, isTrue);
  });
}

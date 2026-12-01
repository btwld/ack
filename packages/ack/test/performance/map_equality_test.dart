import 'package:ack/ack.dart';
import 'package:test/test.dart';

import '../support/measure.dart';

void main() {
  test('uniqueness checks on equal maps scale by key count', () {
    final schema = Ack.list(Ack.any()).unique();

    double elapsed(int size) {
      final a = {for (var i = 0; i < size; i++) 'key$i': i};
      final b = {for (var i = size - 1; i >= 0; i--) 'key$i': i};
      final inputs = [a, b];
      expect(schema.safeParse(inputs).isFail, isTrue);
      return measure(() => schema.safeParse(inputs));
    }

    final small = elapsed(2000);
    final large = elapsed(20000);
    expect(
      large / small,
      lessThan(30),
      reason: '10x the keys must stay below 30x ($small us -> $large us)',
    );
  });

  test('imported const and uniqueItems compare maps by key and value', () {
    final a = {'a': 1, 'b': null};
    final b = {'b': null, 'a': 1.0};
    final wrongKey = {'a': 1.0, 'c': null};

    final constant = Ack.fromJsonSchema({'const': a});
    final unique = Ack.fromJsonSchema({'uniqueItems': true});
    expect(constant.safeParse(b).isOk, isTrue);
    expect(constant.safeParse(wrongKey).isFail, isTrue);
    expect(unique.safeParse([a, b]).isFail, isTrue);
    expect(unique.safeParse([a, wrongKey]).isOk, isTrue);
  });
}

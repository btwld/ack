import 'package:ack/ack.dart';
import 'package:test/test.dart';

import '../support/measure.dart';

void main() {
  test('uniqueness checks equal 20,000-key maps in under 100 ms', () {
    final schema = Ack.list(Ack.any()).unique();
    final a = {for (var i = 0; i < 20000; i++) 'key$i': i};
    final b = {for (var i = 19999; i >= 0; i--) 'key$i': i};
    final inputs = [a, b];
    expect(schema.safeParse(inputs).isFail, isTrue);
    expect(measure(() => schema.safeParse(inputs)), lessThan(100000));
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

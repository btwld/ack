import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  test('uniqueness checks equal 20,000-key maps in under 100 ms', () {
    final schema = Ack.list(Ack.any()).unique();
    schema.safeParse([
      {'warmup': 1},
      {'warmup': 1},
    ]);

    final a = {for (var i = 0; i < 20000; i++) 'key$i': i};
    final b = {for (var i = 19999; i >= 0; i--) 'key$i': i};
    final stopwatch = Stopwatch()..start();
    final duplicate = schema.safeParse([a, b]);
    stopwatch.stop();

    expect(duplicate.isFail, isTrue);
    expect(stopwatch.elapsedMilliseconds, lessThan(100));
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

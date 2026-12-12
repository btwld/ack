import 'package:ack/ack.dart';
import 'package:test/test.dart';

import 'support/measure.dart';

void main() {
  test('ContextO rejection scales linearly with contextual characters', () {
    final schema = Ack.fromJsonSchema({
      'format': 'idn-hostname',
    }, assertFormats: true);
    double elapsed(int size) {
      final input = '${'・' * size}カ.example';
      expect(schema.safeParse(input).isFail, isTrue);
      return measure(() => schema.safeParse(input));
    }

    final small = elapsed(1000);
    final large = elapsed(10000);
    expect(
      large / small,
      lessThan(40),
      reason: '10x input must stay below 40x ($small us -> $large us)',
    );
  });
}

import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  test(
    'leaf error text omits the input and retains its validation message',
    () {
      final error = Ack.string().minLength(8).safeParse('hunter2').getError();
      expect(
        error.toString(),
        '#: '
        'Constraints not met: Too short. Minimum 8 characters, got 7.',
      );
    },
  );

  test('a root type mismatch uses the root JSON Pointer', () {
    expect(
      Ack.string().safeParse(1).getError().toString(),
      '#: Expected string, got integer',
    );
  });

  test('nested error text prints one path and message for each leaf', () {
    final schema = Ack.object({
      'name': Ack.string().minLength(4),
      'profile': Ack.object({'age': Ack.integer()}),
    });
    final error = schema.safeParse({
      'name': 'abc',
      'profile': {'age': 'wrong'},
    }).getError();

    expect(
      error.toString(),
      '#/name: Constraints not met: Too short. Minimum 4 characters, got 3.\n'
      '#/profile/age: Expected integer, got string',
    );
  });

  test('format messages and exception text do not echo input', () {
    const value = 'private input';
    final format = Ack.string().email().safeParse(value).getError();
    final transform = Ack.string()
        .transform<String>((input) => throw FormatException('bad', input))
        .safeParse(value)
        .getError();

    expect(format.toString(), isNot(contains(value)));
    expect(transform.toString(), isNot(contains(value)));
    expect(transform.toString(), '#: Codec decode failed. (callback threw)');

    final nested = Ack.object({
      'field': Ack.string().transform<String>(
        (_) => throw const FormatException('private'),
      ),
    }).safeParse({'field': value}).getError();
    expect(nested.toString(), '#/field: Codec decode failed. (callback threw)');
  });
}

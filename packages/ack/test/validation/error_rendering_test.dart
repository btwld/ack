import 'package:ack/ack.dart';
import 'package:test/test.dart';

/// The failure of the value under [key] in a map of integers. The key comes
/// from the input, so it reaches the error path as written.
SchemaError _leafAt(String key) {
  final error = Ack.map(Ack.integer()).safeParse({key: 'x'}).getError();
  return (error as SchemaNestedError).errors.single;
}

void main() {
  // An input key or a custom message can contain a line break. Each failure
  // must still render as one line, or input could add a line to a log that
  // looks like a separate entry.
  const lineBreaks = {
    'a carriage return': ('\r', r'\r'),
    'a line feed': ('\n', r'\n'),
    'a carriage return and line feed': ('\r\n', r'\r\n'),
  };

  group('SchemaError.toString()', () {
    for (final MapEntry(key: name, value: (lineBreak, escaped))
        in lineBreaks.entries) {
      test('escapes $name in a property key', () {
        expect(
          _leafAt('a${lineBreak}b').toString(),
          '#/a${escaped}b: Expected integer, got string',
        );
      });

      test('escapes $name in a custom message', () {
        final error = Ack.string()
            .refine((_) => false, message: 'Invalid${lineBreak}label')
            .safeParse('x')
            .getError();

        expect(error.toString(), '#: Invalid${escaped}label');
      });
    }

    test('separates the failures of a nested error with line feeds only', () {
      final error = Ack.map(Ack.integer())
          .safeParse({'a\nb': 'x', 'c\r\nd': 'y', 'e\rf': 'z'})
          .getError();

      expect(error, isA<SchemaNestedError>());
      expect(
        error.toString(),
        '#/a\\nb: Expected integer, got string\n'
        '#/c\\r\\nd: Expected integer, got string\n'
        '#/e\\rf: Expected integer, got string',
      );
    });

    test('escapes line breaks in a key above a nested failure', () {
      final error = Ack.map(Ack.object({'age': Ack.integer()})).safeParse({
        'u\r\ns': {'age': 'x'},
      }).getError();

      expect(error.toString(), r'#/u\r\ns/age: Expected integer, got string');
    });
  });

  group('SchemaError.toErrorString()', () {
    test('prints the message and then the path', () {
      expect(
        Ack.string().safeParse(1).getError().toErrorString(),
        'Expected string, got integer at path: #',
      );
      expect(
        Ack.string()
            .minLength(8)
            .safeParse('hunter2')
            .getError()
            .toErrorString(),
        'Constraints not met: Too short. Minimum 8 characters, got 7. '
        'at path: #',
      );
      expect(
        _leafAt('count').toErrorString(),
        'Expected integer, got string at path: #/count',
      );
    });

    for (final MapEntry(key: name, value: (lineBreak, escaped))
        in lineBreaks.entries) {
      test('escapes $name in a property key', () {
        expect(
          _leafAt('a${lineBreak}b').toErrorString(),
          'Expected integer, got string at path: #/a${escaped}b',
        );
      });

      test('escapes $name in a custom message', () {
        final error = Ack.string()
            .refine((_) => false, message: 'Invalid${lineBreak}label')
            .safeParse('x')
            .getError();

        expect(error.toErrorString(), 'Invalid${escaped}label at path: #');
      });

      test('escapes $name in the path of a nested error', () {
        final error = Ack.map(Ack.object({'age': Ack.integer()})).safeParse({
          'a${lineBreak}b': {'age': 'x'},
        }).getError();
        final nested = (error as SchemaNestedError).errors.single;

        expect(nested, isA<SchemaNestedError>());
        expect(
          nested.toErrorString(),
          'One or more nested schemas failed validation. '
          'at path: #/a${escaped}b',
        );
      });
    }

    test('escapes a custom message and a property key together', () {
      final error = Ack.map(
        Ack.string().refine((_) => false, message: 'Invalid\r\nlabel'),
      ).safeParse({'a\nb': 'x'}).getError();
      final leaf = (error as SchemaNestedError).errors.single;

      expect(leaf.toErrorString(), r'Invalid\r\nlabel at path: #/a\nb');
    });
  });

  group('AckException.toString()', () {
    final wrongType = Ack.string().safeParse(1).getError();

    test('prints the line of a single error', () {
      expect(
        AckException([wrongType]).toString(),
        '#: Expected string, got integer',
      );
    });

    test('prints the exception that parse() throws', () {
      expect(
        () => Ack.string().parse(1),
        throwsA(
          isA<AckException>().having(
            (exception) => exception.toString(),
            'toString()',
            '#: Expected string, got integer',
          ),
        ),
      );
    });

    test('prints every leaf line of a single nested error', () {
      final error = Ack.object({
        'name': Ack.string().minLength(4),
        'age': Ack.integer(),
      }).safeParse({'name': 'abc', 'age': 'x'}).getError();

      expect(
        AckException([error]).toString(),
        '#/name: Constraints not met: Too short. Minimum 4 characters, '
        'got 3.\n'
        '#/age: Expected integer, got string',
      );
    });

    test('lists several errors under a heading', () {
      expect(
        AckException([wrongType, _leafAt('count')]).toString(),
        'AckException: Multiple validation errors occurred:\n'
        '  - #: Expected string, got integer\n'
        '  - #/count: Expected integer, got string',
      );
    });

    test('keeps a key with a line break on the line of its error', () {
      expect(
        AckException([_leafAt('a\nb')]).toString(),
        r'#/a\nb: Expected integer, got string',
      );
      expect(
        AckException([_leafAt('a\nb'), _leafAt('c\r\nd')]).toString(),
        'AckException: Multiple validation errors occurred:\n'
        '  - #/a\\nb: Expected integer, got string\n'
        '  - #/c\\r\\nd: Expected integer, got string',
      );
    });
  });
}

import 'package:ack/ack.dart';
import 'package:ack_mcp_dart/ack_mcp_dart.dart';
import 'package:mcp_dart/mcp_dart.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

void main() {
  test('applies defaults and normalizes integral doubles', () {
    final schema = searchSchema();
    expect(parseMcpToolArguments(schema, {'query': 'dart'}).getOrThrow(), {
      'query': 'dart',
      'limit': 5,
    });
    final parsed = parseMcpToolArguments(schema, {
      'query': 'dart',
      'limit': 2.0,
    }).getOrThrow()!;
    expect(parsed['limit'], isA<int>().having((v) => v, 'value', 2));
    expect(
      parseMcpToolArguments(schema, {'query': 'dart', 'limit': 2.5}).isFail,
      isTrue,
    );
  });

  test('decodes a datetime without changing its wire schema', () {
    final schema = Ack.object({'at': Ack.datetime()});
    final wire = schema.toJsonSchema();
    final parsed = parseMcpToolArguments(schema, {
      'at': '2026-09-10T12:00:00Z',
    }).getOrThrow()!;
    expect(parsed['at'], DateTime.utc(2026, 9, 10, 12));
    expect(schema.toJsonSchema(), wire);
  });

  test('model adapter receives the validated runtime defaults', () {
    final result = searchModel.safeParse({'query': 'dart'}).getOrThrow()!;
    expect(result.query, 'dart');
    expect(result.limit, 5);
  });

  test('flattens nested refinement and list failures to leaf paths', () {
    final schema = Ack.object({
      'items': Ack.list(
        Ack.object({
          'value': Ack.string().refine((v) => v == 'ok', message: 'Must be ok'),
        }),
      ),
    });
    final error = parseMcpToolArguments(schema, {
      'items': [
        {'value': 'secret-value'},
      ],
    }, debugName: 'search').getError();
    expect(error.name, 'search');
    final lines = describeAckValidationError(error);
    expect(lines, hasLength(1));
    expect(lines.single, contains('#/items/0/value: '));
    expect(lines.single, contains('Must be ok'));
    final result = ackValidationErrorToCallToolResult(
      error,
      toolName: 'search',
    );
    expect(result.isError, isTrue);
    final text = (result.content.single as TextContent).text;
    expect(text, startsWith("Invalid arguments for tool 'search':"));
    expect(text, contains(lines.single));
    expect(text, isNot(contains('secret-value')));
    expect(text, isNot(contains('StackTrace')));
  });

  test('keeps each failure on one line for map keys and custom messages', () {
    final schema = Ack.object({
      'labels': Ack.map(
        Ack.string().refine((_) => false, message: 'Invalid\r\nlabel'),
      ),
      'codes': Ack.map(Ack.string().transform(int.parse)),
    });
    final error = parseMcpToolArguments(schema, {
      'labels': {'a/~\r\nb': 'x'},
      'codes': {'c\nd': 'not a number'},
    }).getError();
    const expected = [
      r'#/labels/a~1~0\r\nb: Invalid\r\nlabel',
      r'#/codes/c\nd: Argument validation failed.',
    ];
    expect(describeAckValidationError(error), expected);
    final result = ackValidationErrorToCallToolResult(error, toolName: 'save');
    expect((result.content.single as TextContent).text.split('\n'), [
      "Invalid arguments for tool 'save':",
      ...expected,
    ]);
  });

  test('escapes tab, NUL, ESC and DEL in map keys and custom messages', () {
    final schema = Ack.object({
      'labels': Ack.map(
        Ack.string().refine(
          (_) => false,
          message: 'Bad\t\x00\x1b[31m\x7flabel',
        ),
      ),
    });
    final error = parseMcpToolArguments(schema, {
      'labels': {'a\t\x00\x1b[31m\x7fb': 'x'},
    }).getError();
    const expected =
        r'#/labels/a\u0009\u0000\u001b[31m\u007fb: '
        r'Bad\u0009\u0000\u001b[31m\u007flabel';
    expect(describeAckValidationError(error), [expected]);
    final result = ackValidationErrorToCallToolResult(error, toolName: 'save');
    expect(
      (result.content.single as TextContent).text,
      "Invalid arguments for tool 'save':\n$expected",
    );
  });

  test('no C0 control character or DEL reaches the error text', () {
    final controls = [for (var code = 0; code < 0x20; code++) code, 0x7f];
    final raw = String.fromCharCodes(controls);
    final escaped = [
      for (final code in controls)
        switch (code) {
          0x0a => r'\n',
          0x0d => r'\r',
          _ => '\\u${code.toRadixString(16).padLeft(4, '0')}',
        },
    ].join();
    final schema = Ack.object({
      'labels': Ack.map(
        Ack.string().refine((_) => false, message: 'Bad${raw}label'),
      ),
    });
    final error = parseMcpToolArguments(schema, {
      'labels': {'a${raw}b': 'x'},
    }).getError();
    final line = describeAckValidationError(error).single;
    expect(line, '#/labels/a${escaped}b: Bad${escaped}label');
    expect(
      line.codeUnits.where((unit) => unit < 0x20 || unit == 0x7f),
      isEmpty,
    );
  });

  test('escapes CSI, NEL and the line and paragraph separators in map keys '
      'and custom messages', () {
    final schema = Ack.object({
      'labels': Ack.map(
        Ack.string().refine(
          (_) => false,
          message: 'Bad\u009b31m\u0085\u2028\u2029label',
        ),
      ),
    });
    final error = parseMcpToolArguments(schema, {
      'labels': {'a\u009b31m\u0085\u2028\u2029b': 'x'},
    }).getError();
    const expected =
        r'#/labels/a\u009b31m\u0085\u2028\u2029b: '
        r'Bad\u009b31m\u0085\u2028\u2029label';
    expect(describeAckValidationError(error), [expected]);
    final result = ackValidationErrorToCallToolResult(error, toolName: 'save');
    expect(
      (result.content.single as TextContent).text,
      "Invalid arguments for tool 'save':\n$expected",
    );
  });

  test('no C1 control character or line separator reaches the error text', () {
    final controls = [
      for (var code = 0x80; code < 0xa0; code++) code,
      0x2028,
      0x2029,
    ];
    final raw = String.fromCharCodes(controls);
    final escaped = [
      for (final code in controls)
        '\\u${code.toRadixString(16).padLeft(4, '0')}',
    ].join();
    final schema = Ack.object({
      'labels': Ack.map(
        Ack.string().refine((_) => false, message: 'Bad${raw}label'),
      ),
    });
    final error = parseMcpToolArguments(schema, {
      'labels': {'a${raw}b': 'x'},
    }).getError();
    final line = describeAckValidationError(error).single;
    expect(line, '#/labels/a${escaped}b: Bad${escaped}label');
    expect(line.codeUnits.where(controls.contains), isEmpty);
  });

  test('leaves the characters next to the escaped ranges as they are', () {
    // U+0020, U+00A0, U+2027 and U+202A border the ranges, as U+007E does.
    const text = ' \u00a0\u2027\u202a\u00e9\u4e16\u{1f600}';
    final schema = Ack.object({
      'labels': Ack.map(
        Ack.string().refine((_) => false, message: 'Bad~${text}label'),
      ),
    });
    final error = parseMcpToolArguments(schema, {
      'labels': {'a${text}b': 'x'},
    }).getError();
    expect(describeAckValidationError(error), [
      '#/labels/a${text}b: Bad~${text}label',
    ]);
  });

  test('never includes cause, stack trace or context value', () {
    final error = SchemaValidationError(
      message: 'Invalid input',
      context: SchemaContext(
        name: 'input',
        schema: Ack.object({}),
        value: 'secret-value',
      ),
      cause: 'secret-cause',
      stackTrace: StackTrace.fromString('secret-stack'),
    );
    expect(describeAckValidationError(error), [
      '#: Argument validation failed.',
    ]);
    expect(
      (ackValidationErrorToCallToolResult(error, toolName: 'x').content.single
              as TextContent)
          .text,
      "Invalid arguments for tool 'x':\n#: Argument validation failed.",
    );
  });

  for (final input in [
    Ack.object({
      'token': Ack.string().refine(
        (value) => int.parse(value) > 0,
        message: 'Must be positive',
      ),
    }),
    Ack.object({'token': Ack.string().transform(int.parse)}),
  ]) {
    test('exception-backed failures do not expose exception text or input', () {
      final error = parseMcpToolArguments(input, {
        'token': 'PRIVATE-TOKEN-123',
      }).getError();
      final lines = describeAckValidationError(error);
      expect(lines, ['#/token: Argument validation failed.']);
      final result = ackValidationErrorToCallToolResult(
        error,
        toolName: 'search',
      );
      final text = (result.content.single as TextContent).text;
      expect(text, isNot(contains('PRIVATE-TOKEN-123')));
      expect(text, isNot(contains('FormatException')));
    });
  }

  test('empty nested error falls back to its own message', () {
    final error = SchemaNestedError(
      errors: [],
      context: SchemaContext(name: 'input', schema: Ack.object({}), value: {}),
    );
    expect(describeAckValidationError(error), ['#: ${error.message}']);
  });

  test('collects nested leaves in order without sharing output lists', () {
    final schema = Ack.object({
      'rows': Ack.list(
        Ack.object({
          'count': Ack.string().transform(int.parse),
          'key': Ack.string().refine((_) => false, message: 'Invalid\nkey'),
        }),
      ),
    });
    final error = parseMcpToolArguments(schema, {
      'rows': [
        for (var i = 0; i < 100; i++) {'count': 'bad', 'key': 'secret'},
      ],
    }).getError();
    describeAckValidationError(error).clear();
    expect(describeAckValidationError(error), [
      for (var i = 0; i < 100; i++) ...[
        '#/rows/$i/count: Argument validation failed.',
        '#/rows/$i/key: Invalid\\nkey',
      ],
    ]);
  });
}

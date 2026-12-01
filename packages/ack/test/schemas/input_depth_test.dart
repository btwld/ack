import 'dart:convert';

import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  final cases = <(String, AckSchema<Object, Object>, Object Function(Object))>[
    ('any', Ack.any(), (value) => value),
    (
      'object field',
      Ack.object({'nested': Ack.any()}),
      (value) => {'nested': value},
    ),
    ('imported JSON Schema', Ack.fromJsonSchema({}), (value) => value),
  ];

  for (final (name, schema, wrap) in cases) {
    test('$name fails safely on 100,000 nested collections', () {
      final value = jsonDecode('[' * 100000 + ']' * 100000) as Object;
      final error = schema.safeParse(wrap(value)).getError();
      expect(error, isA<SchemaValidationError>());
      expect(
        error.message,
        'Input exceeds the maximum collection depth of 100.',
      );
    });
  }

  test('the outer object counts toward the collection depth limit', () {
    final schema = Ack.object({'nested': Ack.any()});
    final withinLimit = jsonDecode('[' * 99 + ']' * 99);
    final beyondLimit = jsonDecode('[' * 100 + ']' * 100);

    expect(schema.safeParse({'nested': withinLimit}).isOk, isTrue);
    expect(schema.safeParse({'nested': beyondLimit}).isFail, isTrue);
  });
}

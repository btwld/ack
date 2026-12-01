import 'dart:convert';

import 'package:ack/ack.dart';
import 'package:test/test.dart';

class _FailureWithContext extends Constraint<String> with Validator<String> {
  const _FailureWithContext()
    : super(constraintKey: 'example', description: 'Example');

  @override
  bool isValid(String value) => false;

  @override
  String buildMessage(String value) => 'Invalid input.';

  @override
  Map<String, Object?> buildContext(String value) {
    final cycle = <Object?>[];
    cycle.add(cycle);
    return {
      'date': DateTime.utc(2024),
      'number': double.infinity,
      'cycle': cycle,
    };
  }
}

void main() {
  test('toMap and toJson retain the cause only in diagnostics', () {
    const cause = FormatException('log details');
    const input = 'raw input';
    final schema = Ack.object({
      'field': Ack.string().transform<String>((_) => throw cause),
    });
    final error = schema.safeParse({'field': input}).getError();
    final map = error.toMap();
    final exception = AckException([error]);
    final json = jsonDecode(exception.toJson()) as Map;

    expect(map, containsPair('cause', null));
    expect(error.toString(), isNot(contains(cause.message)));
    final entry = ((json['validationError'] as List).single as Map);
    for (final serialized in [map, entry]) {
      final child = (serialized['nestedErrors'] as List).single as Map;
      expect(child, containsPair('value', input));
      expect(child, containsPair('cause', cause.toString()));
      expect(child, containsPair('path', '#/field'));
    }
    expect(
      Ack.string().safeParse(1).getError().toMap(),
      containsPair('cause', null),
    );
  });

  test('toJson encodes a non-JSON runtime value in an encode error', () {
    try {
      Ack.datetime().encode(DateTime(2024));
      fail('Expected Ack.datetime to reject a local DateTime.');
    } on AckException catch (error) {
      final decoded = jsonDecode(error.toJson()) as Map;
      final failure = (decoded['validationError'] as List).single as Map;
      expect(failure['value'], DateTime(2024).toString());
      expect(failure['path'], '#');
    }
  });

  test(
    'toJson preserves structured errors with non-JSON constraint context',
    () {
      final result = Ack.string()
          .withConstraint(const _FailureWithContext())
          .safeParse('a');
      final exception = AckException([result.getError()]);

      final decoded = jsonDecode(exception.toJson()) as Map;
      final failure = (decoded['validationError'] as List).single as Map;
      final violation = (failure['constraintViolations'] as List).single as Map;
      final context = violation['context'] as Map;
      expect(context['date'], DateTime.utc(2024).toString());
      expect(context['number'], 'Infinity');
      expect(context['cycle'], isA<List>());
    },
  );
}

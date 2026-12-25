import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  group('SchemaResult.ifOk and ifFail', () {
    test('a success calls only ifOk, once, with the value', () {
      final result = Ack.string().safeParse('hello');
      final values = <String?>[];
      final errors = <SchemaError>[];

      result
        ..ifOk(values.add)
        ..ifFail(errors.add);

      expect(values, ['hello']);
      expect(errors, isEmpty);
    });

    test('a success with a null value calls ifOk with null', () {
      final result = Ack.string().nullable().safeParse(null);
      final values = <String?>[];
      final errors = <SchemaError>[];

      result
        ..ifOk(values.add)
        ..ifFail(errors.add);

      expect(values, [null]);
      expect(errors, isEmpty);
    });

    test('a failure calls only ifFail, once, with the error', () {
      final result = Ack.string().safeParse(42);
      final values = <String?>[];
      final errors = <SchemaError>[];

      result
        ..ifOk(values.add)
        ..ifFail(errors.add);

      expect(values, isEmpty);
      expect(errors, [same(result.getError())]);
    });
  });
}

import 'package:ack/ack.dart';
import 'package:ack_example/schema_types_simple.dart';
import 'package:test/test.dart';

void main() {
  group('Schema variable models', () {
    test('User parses valid data and omits an absent optional field', () {
      final wire = {'name': 'Alice', 'age': 30, 'active': true};

      final user = User.parse(wire);

      expect(user.name, 'Alice');
      expect(user.age, 30);
      expect(user.active, true);
      expect(user.accountId, isNull);
      expect(user.toJson(), wire);
      expect(User.safeParse(wire).getOrThrow(), user);
    });

    test('User exposes a lowerCamelCase field for a snake_case wire key', () {
      final wire = {
        'name': 'Alice',
        'age': 30,
        'active': true,
        'account_id': 'acct-1',
      };
      final user = User.parse(wire);
      expect(user.accountId, 'acct-1');
      expect(user.toJson(), wire);
    });

    test('User rejects a field of the wrong type', () {
      final invalid = {'name': 'Alice', 'age': 'not a number', 'active': true};

      expect(() => User.parse(invalid), throwsA(isA<AckException>()));
      expect(User.safeParse(invalid).isFail, isTrue);
    });
  });
}

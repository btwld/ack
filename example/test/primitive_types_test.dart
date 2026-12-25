import 'package:ack/ack.dart';
import 'package:ack_example/schema_types_primitives.dart';
import 'package:test/test.dart' hide Tags;

/// One annotated schema with the value model generated from it.
///
/// [open] parses a wire value with the model and returns the wrapped value and
/// the encoded model.
typedef _ValueModel = ({
  String name,
  AckSchema<Object, Object> schema,
  (Object, Object) Function(Object? wire) open,
  SchemaResult<Object> Function(Object? wire) safeParse,
  Map<Object, Object> accepted,
  List<Object> rejected,
});

final _valueModels = <_ValueModel>[
  (
    name: 'Password',
    schema: passwordSchema,
    open: (wire) {
      final model = Password.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: Password.safeParse,
    accepted: {'12345678': '12345678'},
    rejected: ['1234567', 12345678],
  ),
  (
    name: 'Age',
    schema: ageSchema,
    open: (wire) {
      final model = Age.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: Age.safeParse,
    accepted: {0: 0, 150: 150},
    rejected: [-1, 151, '25'],
  ),
  (
    name: 'RefinedAge',
    schema: refinedAgeSchema,
    open: (wire) {
      final model = RefinedAge.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: RefinedAge.safeParse,
    accepted: {0: 0, 149: 149},
    rejected: [-1, 150],
  ),
  (
    name: 'Price',
    schema: priceSchema,
    open: (wire) {
      final model = Price.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: Price.safeParse,
    accepted: {19.99: 19.99},
    rejected: [-0.5, '19.99'],
  ),
  (
    name: 'Active',
    schema: activeSchema,
    open: (wire) {
      final model = Active.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: Active.safeParse,
    accepted: {true: true, false: false},
    rejected: ['true'],
  ),
  (
    name: 'Tags',
    schema: tagsSchema,
    open: (wire) {
      final model = Tags.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: Tags.safeParse,
    accepted: {
      ['dart', 'flutter']: ['dart', 'flutter'],
    },
    rejected: [
      ['dart', 1],
    ],
  ),
  (
    name: 'Scores',
    schema: scoresSchema,
    open: (wire) {
      final model = Scores.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: Scores.safeParse,
    accepted: {
      [10, 20]: [10, 20],
    },
    rejected: [
      [10, 'twenty'],
    ],
  ),
  (
    name: 'StatusLiteral',
    schema: statusSchema,
    open: (wire) {
      final model = StatusLiteral.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: StatusLiteral.safeParse,
    accepted: {'active': 'active'},
    rejected: ['inactive'],
  ),
  (
    name: 'OptionalStatus',
    schema: optionalStatusSchema,
    open: (wire) {
      final model = OptionalStatus.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: OptionalStatus.safeParse,
    accepted: {'active': 'active'},
    rejected: ['inactive'],
  ),
  (
    name: 'Role',
    schema: roleSchema,
    open: (wire) {
      final model = Role.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: Role.safeParse,
    accepted: {'admin': 'admin', 'user': 'user', 'guest': 'guest'},
    rejected: ['superadmin'],
  ),
  (
    name: 'UserRoleModel',
    schema: userRoleSchema,
    open: (wire) {
      final model = UserRoleModel.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: UserRoleModel.safeParse,
    accepted: {
      'admin': UserRole.admin,
      'user': UserRole.user,
      'guest': UserRole.guest,
    },
    // An enum is written by name, never by index.
    rejected: ['superadmin', 0],
  ),
  (
    name: 'StatusEnum',
    schema: statusEnumSchema,
    open: (wire) {
      final model = StatusEnum.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: StatusEnum.safeParse,
    accepted: {
      'active': Status.active,
      'inactive': Status.inactive,
      'pending': Status.pending,
    },
    rejected: ['archived'],
  ),
  (
    name: 'DefaultedEnum',
    schema: defaultedEnumSchema,
    open: (wire) {
      final model = DefaultedEnum.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: DefaultedEnum.safeParse,
    accepted: {'admin': UserRole.admin},
    rejected: ['superadmin'],
  ),
  (
    name: 'ChainedEnumString',
    schema: chainedEnumStringSchema,
    open: (wire) {
      final model = ChainedEnumString.parse(wire);
      return (model.value, model.toJson());
    },
    safeParse: ChainedEnumString.safeParse,
    accepted: {'read': 'read', 'write': 'write', 'execute': 'execute'},
    rejected: ['delete'],
  ),
];

void main() {
  for (final (:name, :schema, :open, :safeParse, :accepted, :rejected)
      in _valueModels) {
    group(name, () {
      test('the schema and the model decode and encode the same values', () {
        expect(accepted, isNotEmpty);
        for (final MapEntry(key: wire, value: runtime) in accepted.entries) {
          expect(schema.parse(wire), runtime, reason: '$wire');
          expect(schema.encode(runtime), wire, reason: '$wire');

          final (value, json) = open(wire);
          expect(value, runtime, reason: '$wire');
          expect(json, wire, reason: '$wire');
          expect(safeParse(wire).isOk, isTrue, reason: '$wire');
        }
      });

      test('the schema and the model reject the same values', () {
        expect(rejected, isNotEmpty);
        for (final wire in rejected) {
          expect(schema.safeParse(wire).isFail, isTrue, reason: '$wire');
          expect(safeParse(wire).isFail, isTrue, reason: '$wire');
          expect(safeParse(wire).getOrNull(), isNull, reason: '$wire');
          expect(
            () => schema.parse(wire),
            throwsA(isA<AckException>()),
            reason: '$wire',
          );
          expect(
            () => open(wire),
            throwsA(isA<AckException>()),
            reason: '$wire',
          );
        }
      });
    });
  }

  test('a default replaces null in the schema and the model', () {
    expect(defaultedEnumSchema.parse(null), UserRole.guest);
    expect(DefaultedEnum.parse(null).value, UserRole.guest);

    expect(chainedEnumStringSchema.parse(null), 'read');
    expect(ChainedEnumString.parse(null).value, 'read');
  });

  test('nullable schemas accept null and their own values', () {
    expect(nullableRoleSchema.safeParse('admin').getOrThrow(), 'admin');
    expect(nullableRoleSchema.safeParse(null).getOrThrow(), isNull);
    expect(nullableRoleSchema.safeParse('guest').isFail, isTrue);

    expect(
      optionalNullableLiteralSchema.safeParse('pending').getOrThrow(),
      'pending',
    );
    expect(optionalNullableLiteralSchema.safeParse(null).getOrThrow(), isNull);
    expect(optionalNullableLiteralSchema.safeParse('active').isFail, isTrue);
  });

  test('list elements are strongly typed at runtime', () {
    expect(tagsSchema.parse(['dart']), isA<List<String>>());
    expect(scoresSchema.parse([10]), isA<List<int>>());
  });

  test('Tags.toJson returns a mutable top-level list', () {
    final json = Tags.parse(['dart', 'flutter']).toJson();
    json.add('ack');
    expect(json, ['dart', 'flutter', 'ack']);
  });

  test('an exception message names the failed constraint', () {
    expect(
      () => ageSchema.parse(-5),
      throwsA(
        isA<AckException>().having(
          (error) => error.toString(),
          'toString()',
          '#: Constraints not met: Must be at least 0.',
        ),
      ),
    );
  });
}

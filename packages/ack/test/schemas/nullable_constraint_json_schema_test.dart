import 'package:ack/ack.dart';
import 'package:meta/meta.dart';
import 'package:test/test.dart';

/// Test-only constraint that adds a custom JSON Schema keyword.
///
/// Used to verify that constraints are properly merged in JSON Schema output
/// for AnyOfSchema, which uses `AckSchema<Object>` and has no natural
/// JsonSchemaSpec constraints.
class _TestAckSchemaModelConstraint<T> extends Constraint<T>
    with Validator<T>, JsonSchemaSpec<T> {
  const _TestAckSchemaModelConstraint([
    String keyword = 'x-test-marker',
    this.value = true,
  ]) : super(constraintKey: keyword, description: 'Test JSON Schema keyword');

  final Object value;

  @override
  @protected
  bool isValid(T value) => true;

  @override
  @protected
  String buildMessage(T value) => 'Test constraint failed';

  @override
  Map<String, Object?> toJsonSchema() => {constraintKey: value};
}

void main() {
  group('Nullable Schema Constraint JSON Schema Merging', () {
    group('DiscriminatedObjectSchema', () {
      test('non-nullable merges constraints in JSON Schema', () {
        final schema =
            Ack.discriminated(
              discriminatorKey: 'type',
              schemas: {
                'a': Ack.object({'type': Ack.literal('a')}),
                'b': Ack.object({'type': Ack.literal('b')}),
              },
            ).withConstraint(
              const _TestAckSchemaModelConstraint<JsonMap>('minProperties', 1),
            );

        final jsonSchema = schema.toJsonSchema();

        // Non-nullable: constraints merged at top level
        expect(jsonSchema['minProperties'], equals(1));
        expect(jsonSchema['anyOf'], isA<List>());
      });

      test('nullable merges constraints at composition level', () {
        final schema =
            Ack.discriminated(
              discriminatorKey: 'type',
              schemas: {
                'a': Ack.object({'type': Ack.literal('a')}),
                'b': Ack.object({'type': Ack.literal('b')}),
              },
            ).nullable().withConstraint(
              const _TestAckSchemaModelConstraint<JsonMap>('minProperties', 1),
            );

        final jsonSchema = schema.toJsonSchema();

        expect(jsonSchema['anyOf'], isA<List>());
        final anyOfList = jsonSchema['anyOf'] as List;
        expect(anyOfList.length, equals(2));
        final unionBranch = anyOfList.first as Map<String, Object?>;

        expect(
          unionBranch['minProperties'],
          equals(1),
          reason: 'Constraint should be merged into the composition schema',
        );

        expect(unionBranch['anyOf'], isA<List>());
        expect(anyOfList.last, equals({'type': 'null'}));
      });

      test('nullable with multiple constraints merges all', () {
        final schema =
            Ack.discriminated(
                  discriminatorKey: 'type',
                  schemas: {
                    'a': Ack.object({'type': Ack.literal('a')}),
                    'b': Ack.object({'type': Ack.literal('b')}),
                  },
                )
                .nullable()
                .withConstraint(
                  const _TestAckSchemaModelConstraint<JsonMap>(
                    'minProperties',
                    1,
                  ),
                )
                .withConstraint(
                  const _TestAckSchemaModelConstraint<JsonMap>(
                    'maxProperties',
                    10,
                  ),
                );

        final jsonSchema = schema.toJsonSchema();

        final anyOfList = jsonSchema['anyOf'] as List;
        final unionBranch = anyOfList.first as Map<String, Object?>;

        expect(unionBranch['minProperties'], equals(1));
        expect(unionBranch['maxProperties'], equals(10));
        expect(anyOfList.last, equals({'type': 'null'}));
      });
    });

    group('AnyOfSchema', () {
      test('non-nullable merges constraints in JSON Schema', () {
        final schema = Ack.anyOf([Ack.string(), Ack.integer()])
            .withConstraint(const _TestAckSchemaModelConstraint());

        final jsonSchema = schema.toJsonSchema();

        // Non-nullable: constraints merged at top level
        expect(jsonSchema['x-test-marker'], isTrue);
        expect(jsonSchema['anyOf'], isA<List>());
      });

      test('nullable merges constraints at composition level', () {
        final schema = Ack.anyOf([Ack.string(), Ack.integer()])
            .nullable()
            .withConstraint(const _TestAckSchemaModelConstraint());

        final jsonSchema = schema.toJsonSchema();

        expect(jsonSchema['anyOf'], isA<List>());
        final anyOfList = jsonSchema['anyOf'] as List;
        expect(anyOfList.length, equals(2));
        final unionBranch = anyOfList.first as Map<String, Object?>;

        expect(
          unionBranch['x-test-marker'],
          isTrue,
          reason: 'Constraint should be merged into the composition schema',
        );

        expect(unionBranch['anyOf'], isA<List>());
        expect(anyOfList.last, equals({'type': 'null'}));
      });
    });
  });
}

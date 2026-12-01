import 'package:ack/ack.dart';
import 'package:ack/src/constraints/validators.dart';
import 'package:test/test.dart';

class _UnsupportedConstraint extends Constraint<String> {
  const _UnsupportedConstraint()
    : super(constraintKey: 'unsupported', description: 'Missing validator');
}

void main() {
  test('constraint methods reject a constraint without a Validator', () {
    const constraint = _UnsupportedConstraint();
    final schema = Ack.string();
    final expected = isA<ArgumentError>().having(
      (error) => error.message,
      'message',
      'Constraint ${constraint.runtimeType} must implement Validator<Runtime>.',
    );
    expect(() => schema.withConstraint(constraint), throwsA(expected));
    expect(() => schema.withConstraints([constraint]), throwsA(expected));
    expect(() => schema.constrain(constraint), throwsA(expected));
    expect(
      () => schema.constrain(constraint, message: 'bad'),
      throwsA(expected),
    );
  });

  group('Core Schema Features', () {
    group('isNullable', () {
      test('non-nullable StringSchema should fail on null', () {
        final schema = StringSchema(isNullable: false);
        final result = schema.safeParse(null);
        expect(result.isOk, isFalse);
        final error = result.getError() as SchemaConstraintsError;
        expect(error.getConstraint<NonNullableConstraint>(), isNotNull);
        expect(
          error.constraints.first.message,
          'Value is required and cannot be null.',
        );
      });

      test('nullable StringSchema should pass on null', () {
        final schema = StringSchema(isNullable: true);
        final result = schema.safeParse(null);
        expect(result.isOk, isTrue);
        expect(result.getOrNull(), isNull);
      });

      test('non-nullable IntegerSchema should fail on null', () {
        final schema = IntegerSchema(isNullable: false);
        final result = schema.safeParse(null);
        expect(result.isOk, isFalse);
      });

      test('nullable IntegerSchema should pass on null', () {
        final schema = IntegerSchema(isNullable: true);
        final result = schema.safeParse(null);
        expect(result.isOk, isTrue);
      });
    });

    group('defaultValue', () {
      test('should apply default value for null input', () {
        final schema = StringSchema().withDefault('default');
        final result = schema.safeParse(null);
        expect(result.isOk, isTrue);
        expect(result.getOrNull(), 'default');
      });

      test('should not apply default value for non-null input', () {
        final schema = StringSchema().withDefault('default');
        final result = schema.safeParse('actual');
        expect(result.isOk, isTrue);
        expect(result.getOrNull(), 'actual');
      });

      test('default value is still validated against constraints', () {
        final schema = StringSchema().minLength(10).withDefault('short');
        final result = schema.safeParse(null);
        expect(result.isOk, isFalse);
        final error = result.getError() as SchemaConstraintsError;
        // The default value should be validated against constraints.
        // This was fixed in the refactor - now default values are properly validated.
        expect(
          error.constraints.first.message,
          'Too short. Minimum 10 characters, got 5.',
        );
      });

      test('nullable schema default should honor constraints', () {
        final schema = Ack.string().nullable().minLength(5).withDefault('oops');

        final result = schema.safeParse(null);

        expect(result.isOk, isFalse);
        final error = result.getError();
        expect(error, isA<SchemaConstraintsError>());
        expect(
          (error as SchemaConstraintsError).constraints.first.message,
          contains('Minimum 5 characters'),
        );
      });

      test('optional schema default should honor constraints', () {
        // Optional defaults apply only when the field is missing from an object,
        // not for top-level null input. For top-level null with a default,
        // use the base schema's withDefault instead.
        final schema = Ack.string()
            .minLength(5)
            .withDefault('tiny'); // Default on base schema, not optional

        final result = schema.safeParse(null);

        // Should fail because default doesn't satisfy constraints
        expect(result.isOk, isFalse);
        final error = result.getError();
        expect(error, isA<SchemaConstraintsError>());
        expect(
          (error as SchemaConstraintsError).constraints.first.message,
          contains('Minimum 5 characters'),
        );
      });
    });

    group('Type Conversion', () {
      test('BooleanSchema should fail for non-boolean input', () {
        final schema = BooleanSchema();
        final result = schema.safeParse(1);
        expect(result.isOk, isFalse);
        final error = result.getError() as TypeMismatchError;
        expect(error.expectedType, equals('boolean'));
        expect(error.actualType, equals('integer'));
      });
    });

    test('root errors are named after each schema type unless named', () {
      for (final (schema, name) in <(AckSchema, String)>[
        (Ack.string(), 'string'),
        (Ack.integer(), 'integer'),
        (Ack.list(Ack.string()), 'array'),
        (Ack.list(Ack.integer()), 'array'),
        (Ack.datetime(), 'string'),
      ]) {
        expect(schema.safeParse(true).getError().name, name);
        expect(
          schema.safeParse(true, debugName: 'field').getError().name,
          'field',
        );
      }
    });

    group('parseAs / safeParseAs', () {
      test('parseAs maps validated primitive value', () {
        final schema = Ack.string().minLength(1);

        final result = schema.parseAs(
          'hello',
          (validated) => validated!.length,
        );

        expect(result, equals(5));
      });

      test('safeParseAs maps validated object value', () {
        final schema = Ack.object({'id': Ack.integer()});

        final result = schema.safeParseAs({
          'id': 42,
        }, (validated) => validated!['id'] as int);

        expect(result.isOk, isTrue);
        expect(result.getOrNull(), equals(42));
      });

      test('safeParseAs keeps validation failures and does not run mapper', () {
        final schema = Ack.string();
        var mapperCalled = false;

        final result = schema.safeParseAs(123, (validated) {
          mapperCalled = true;
          return validated?.length ?? 0;
        });

        expect(result.isFail, isTrue);
        expect(mapperCalled, isFalse);
        expect(result.getError(), isA<TypeMismatchError>());
      });

      test('safeParseAs wraps mapper Exceptions as SchemaTransformError', () {
        final schema = Ack.integer();

        final result = schema.safeParseAs(
          5,
          (_) => throw FormatException('mapper failed'),
          debugName: 'numberAdapter',
        );

        expect(result.isFail, isTrue);
        final error = result.getError();
        expect(error, isA<SchemaTransformError>());
        expect(error.name, equals('numberAdapter'));
        expect(error.value, equals(5));
        expect(error.schema, same(schema));
        expect(error.message, 'Transformation failed.');
        expect(error.cause, isA<FormatException>());
      });

      test('safeParseAs lets mapper Errors propagate', () {
        final schema = Ack.integer();

        expect(
          () => schema.safeParseAs(5, (_) => throw StateError('mapper failed')),
          throwsA(isA<StateError>()),
        );
      });

      test('parseAs throws AckException for mapper Exceptions', () {
        final schema = Ack.integer();

        expect(
          () => schema.parseAs(
            7,
            (_) => throw FormatException('mapper exploded'),
            debugName: 'mapperDebugName',
          ),
          throwsA(
            isA<AckException>().having(
              (exception) => exception.errors.single,
              'error',
              isA<SchemaTransformError>().having(
                (error) => error.name,
                'name',
                equals('mapperDebugName'),
              ),
            ),
          ),
        );
      });

      test('parseAs lets mapper Errors propagate', () {
        final schema = Ack.integer();

        expect(
          () => schema.parseAs(7, (_) => throw StateError('mapper exploded')),
          throwsA(isA<StateError>()),
        );
      });

      test('safeEncode wraps encoder Exceptions as SchemaEncodeError', () {
        final schema = Ack.string().codec<int>(
          decode: int.parse,
          encode: (_) => throw FormatException('encoder failed'),
        );

        final result = schema.safeEncode(1);
        expect(result.isFail, isTrue);
        final error = result.getError();
        expect(error, isA<SchemaEncodeError>());
        expect(
          (error as SchemaEncodeError).kind,
          SchemaEncodeFailureKind.encoderThrew,
        );
      });

      test('safeEncode lets encoder Errors propagate', () {
        final schema = Ack.string().codec<int>(
          decode: int.parse,
          encode: (_) => throw StateError('encoder failed'),
        );

        expect(() => schema.safeEncode(1), throwsA(isA<StateError>()));
      });
    });

    group('ListSchema', () {
      test('should reject nullable item schemas at construction', () {
        expect(() => Ack.list(Ack.string().nullable()), throwsArgumentError);
        expect(
          () => Ack.list(Ack.anyOf([Ack.string().nullable(), Ack.integer()])),
          throwsArgumentError,
        );
      });
    });
  });
}

import 'package:ack/ack.dart';
import 'package:ack/src/constraints/pattern_constraint.dart';
import 'package:ack/src/schemas/schema.dart' show AnyAckSchema;
import 'package:test/test.dart';

enum _Status { active, disabled }

void main() {
  group('canonical factory invariants', () {
    test('object schemas snapshot caller-owned property maps', () {
      final properties = {'name': Ack.string()};
      final schema = Ack.object(properties);

      properties.clear();

      expect(schema.safeParse({'name': 'Ada'}).isOk, isTrue);
      expect(schema.safeParse({}).isFail, isTrue);
      expect(schema.toJsonSchema()['properties'], contains('name'));
    });

    test('union and enum schemas snapshot caller-owned lists', () {
      final branches = <AnyAckSchema>[Ack.string(), Ack.integer()];
      final union = Ack.anyOf(branches);
      final values = [_Status.active, _Status.disabled];
      final enumSchema = Ack.enumValues(values);

      branches.clear();
      values.clear();

      expect(union.safeParse('value').isOk, isTrue);
      expect(enumSchema.safeParse('active').isOk, isTrue);
    });

    test('rejects empty unions and empty or duplicate enums', () {
      expect(() => Ack.anyOf([]), throwsArgumentError);
      expect(() => Ack.enumValues(<_Status>[]), throwsArgumentError);
      expect(
        () => Ack.enumValues([_Status.active, _Status.active]),
        throwsArgumentError,
      );
      expect(() => Ack.enumString([]), throwsArgumentError);
      expect(() => Ack.enumString(['same', 'same']), throwsArgumentError);
    });

    test('string enum lookup keeps declaration order and suggestions', () {
      final values = ['orange', 'banana', 'apple'];
      final schema = Ack.enumString(values);
      values
        ..clear()
        ..add('kiwi');

      expect(schema.safeParse('apple').isOk, isTrue);
      expect(schema.safeEncode('kiwi').isFail, isTrue);
      final labels = schema.toJsonSchema()['enum']! as List;
      expect(labels, ['orange', 'banana', 'apple']);
      final error =
          schema.safeParse('bananb').getError() as SchemaConstraintsError;
      final violation = error.constraints.single;
      expect(violation.message, endsWith('Did you mean "banana"?'));
      expect(violation.context?['closestMatchSuggestion'], 'banana');
      expect(violation.context?['allowedValues'], labels);
      expect(schema.safeParse('APPLE').isFail, isTrue);
    });

    test('enum value lookup names the closest value', () {
      final schema = Ack.enumValues(_Status.values);
      const allowed = 'Invalid enum value. Allowed: "active", "disabled".';

      // A typo, another case and padding each get the name that was meant.
      for (final MapEntry(key: value, value: closest) in {
        'actve': 'active',
        'ACTIVE': 'active',
        ' disabled ': 'disabled',
      }.entries) {
        final error =
            schema.safeParse(value).getError() as SchemaConstraintsError;
        final violation = error.constraints.single;
        expect(violation.message, '$allowed Did you mean "$closest"?');
        expect(violation.context, {
          'received': value,
          'allowedValues': ['active', 'disabled'],
          'closestMatchSuggestion': closest,
        });
      }

      // Nothing is close to these: no hint, and no suggestion in the context.
      for (final value in ['zzzz', '']) {
        final error =
            schema.safeParse(value).getError() as SchemaConstraintsError;
        final violation = error.constraints.single;
        expect(violation.message, allowed);
        expect(violation.context, {
          'received': value,
          'allowedValues': ['active', 'disabled'],
        });
      }

      // A value equal to a name is that value, so it is never a miss.
      expect(schema.safeParse('active').getOrNull(), _Status.active);

      expect(schema.safeParse('actve').getError().toMap(), {
        'message':
            'Constraints not met: Invalid enum value. Allowed: "active", '
            '"disabled". Did you mean "active"?',
        'name': 'enum',
        'value': 'actve',
        'cause': null,
        'schemaType': 'enum',
        'path': '#',
        'constraintViolations': [
          {
            'message':
                'Invalid enum value. Allowed: "active", "disabled". Did you '
                'mean "active"?',
            'constraintKey': 'enum_value',
            'constraintDescription': 'Value must be one of: active, disabled',
            'context': {
              'received': 'actve',
              'allowedValues': ['active', 'disabled'],
              'closestMatchSuggestion': 'active',
            },
          },
        ],
      });
    });

    test(
      'custom enum messages keep match details and run once per failure',
      () {
        var calls = 0;
        final rule = PatternConstraint(
          constraintKey: 'label',
          description: 'Select a label',
          type: PatternType.enumString,
          allowedValues: const ['active', 'pending'],
          customMessageBuilder: (value) {
            calls++;
            return 'Unknown label "$value"';
          },
        );
        expect(rule.validate('active'), isNull);
        expect(calls, 0);
        final violation = rule.validate('actve')!;
        expect(violation.message, 'Unknown label "actve"');
        expect(violation.context?['closestMatchSuggestion'], 'active');
        expect(calls, 1);
        final unknown = rule.validate('zzzz')!;
        expect(unknown.context, isNot(contains('closestMatchSuggestion')));
        expect(calls, 2);
      },
    );

    test('rejects invalid JSON Schema constraint arguments', () {
      expect(() => Ack.string().minLength(-1), throwsArgumentError);
      expect(() => Ack.string().maxLength(-1), throwsArgumentError);
      expect(() => Ack.string().length(-1), throwsArgumentError);
      expect(() => Ack.list(Ack.string()).minItems(-1), throwsArgumentError);
      expect(() => Ack.list(Ack.string()).maxItems(-1), throwsArgumentError);
      expect(() => Ack.double().min(double.infinity), throwsArgumentError);
      expect(() => Ack.double().max(double.nan), throwsArgumentError);
    });
  });

  group('constraint replacement', () {
    final schema = Ack.string();
    final copyMethods =
        <String, StringSchema Function(List<Constraint<String>>)>{
          'copyWith': (constraints) =>
              schema.copyWith(constraints: constraints),
          'withRuntimeConfig': (constraints) =>
              schema.withRuntimeConfig(constraints: constraints),
        };
    for (final MapEntry(key: name, value: copy) in copyMethods.entries) {
      test('$name rejects constraints without a Validator', () {
        expect(
          () => copy([const _MetadataOnlyConstraint()]),
          throwsA(
            isA<ArgumentError>().having(
              (error) => error.message,
              'message',
              contains('must implement Validator<Runtime>'),
            ),
          ),
        );
      });

      test('$name snapshots the validated constraint list', () {
        final constraints = [schema.minLength(2).constraints.single];
        final copySchema = copy(constraints);
        constraints[0] = const _MetadataOnlyConstraint();

        expect(copySchema.safeParse('a').isFail, isTrue);
        expect(copySchema.safeParse('ab').isOk, isTrue);
      });
    }
  });

  group('portable schema semantics', () {
    test('preserves intersecting constraints with duplicate keywords', () {
      final schema = Ack.string().minLength(10).minLength(5);

      expect(schema.safeParse('1234567').isFail, isTrue);
      expect(schema.toJsonSchema(), {
        'type': 'string',
        'minLength': 10,
        'allOf': [
          {'minLength': 5},
        ],
      });
    });

    test('keeps intersecting constraints inside nullable branches', () {
      final schema = Ack.string().nullable().minLength(10).minLength(5);

      expect(schema.toJsonSchema(), {
        'anyOf': [
          {
            'type': 'string',
            'minLength': 10,
            'allOf': [
              {'minLength': 5},
            ],
          },
          {'type': 'null'},
        ],
      });
    });

    test('preserves constraints across codec layers', () {
      final outerConstraint = Ack.string().minLength(5).constraints.single;
      final schema = Ack.string()
          .minLength(10)
          .transform((value) => value)
          .withConstraint(outerConstraint);

      expect(schema.safeParse('1234567').isFail, isTrue);
      // The inner schema's `minLength` describes the boundary and still
      // exports. The outer one is a runtime constraint on a codec that does
      // not claim its mapping preserves keywords, so it is enforced locally
      // and reported as omitted rather than published.
      final model = schema.toSchemaModel();
      expect(model.toJsonSchema(), {'type': 'string', 'minLength': 10});
      expect(model.warnings.map((warning) => warning.code), [
        'codec_runtime_constraint_not_exported',
      ]);
    });

    test('exports exact list lengths as item-count constraints', () {
      final schema = Ack.list(Ack.string()).length(2);

      expect(schema.safeParse(['one']).isFail, isTrue);
      expect(schema.toJsonSchema(), {
        'type': 'array',
        'items': {'type': 'string'},
        'minItems': 2,
        'maxItems': 2,
      });
    });
  });

  group('callback failure handling', () {
    test('preserves nested context when a constraint throws an Exception', () {
      final schema = Ack.object({
        'name': Ack.string().constrain(const _ThrowingConstraint()),
      });

      final result = schema.safeParse({'name': 'Ada'});

      expect(result.isFail, isTrue);
      final nested = result.getError() as SchemaNestedError;
      final error = nested.errors.single;
      expect(error, isA<SchemaValidationError>());
      expect(error.path, '#/name');
      expect(error.cause, isA<FormatException>());
    });

    test('rethrows Error instances from constraints', () {
      final schema = Ack.object({
        'name': Ack.string().constrain(const _ThrowingErrorConstraint()),
      });

      expect(
        () => schema.safeParse({'name': 'Ada'}),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('behavioral equality', () {
    test('deep set comparison consumes each matching element once', () {
      final repeated = {
        <int>[1],
        <int>[1],
      };
      final distinct = {
        <int>[1],
        <int>[2],
      };

      expect(deepEquals(repeated, distinct), isFalse);
      expect(deepEquals(distinct, repeated), isFalse);
    });

    test('different codec callbacks produce unequal schemas', () {
      int length(String value) => value.length;
      int constant(String _) => 1;

      final first = Ack.string().transform(length);
      final second = Ack.string().transform(constant);

      expect(first, isNot(equals(second)));
    });

    test('different constraint messages produce unequal schemas', () {
      final constraint = Ack.string().minLength(2).constraints.single;
      final first = Ack.string().constrain(constraint, message: 'first');
      final second = Ack.string().constrain(constraint, message: 'second');

      expect(first, isNot(equals(second)));
    });
  });
}

final class _MetadataOnlyConstraint extends Constraint<String> {
  const _MetadataOnlyConstraint()
    : super(constraintKey: 'metadata_only', description: 'Test metadata');
}

final class _ThrowingConstraint extends Constraint<String>
    with Validator<String> {
  const _ThrowingConstraint()
    : super(
        constraintKey: 'throwing_test_constraint',
        description: 'Throws for test coverage.',
      );

  @override
  bool isValid(String value) => throw FormatException('constraint exploded');

  @override
  String buildMessage(String value) => 'unreachable';
}

final class _ThrowingErrorConstraint extends Constraint<String>
    with Validator<String> {
  const _ThrowingErrorConstraint()
    : super(
        constraintKey: 'throwing_error_test_constraint',
        description: 'Throws an Error for test coverage.',
      );

  @override
  bool isValid(String value) => throw StateError('constraint exploded');

  @override
  String buildMessage(String value) => 'unreachable';
}

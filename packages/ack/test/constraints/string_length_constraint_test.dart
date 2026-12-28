import 'package:ack/ack.dart';
import 'package:ack/src/constraints/comparison_constraint.dart';
import 'package:test/test.dart';

// One code point each. `pair` takes two UTF-16 code units; a surrogate that
// has no partner next to it takes one unit and still counts as one code point.
const _pair = '\u{1F600}';
const _high = '\uD83D';
const _low = '\uDE00';

/// Inputs with their UTF-16 length and their code-point count written out,
/// so the expectations below do not depend on how the library counts.
const _inputs = <(String, String, int, int)>[
  ('empty', '', 0, 0),
  ('one letter', 'a', 1, 1),
  ('one pair', _pair, 2, 1),
  ('lone high surrogate', _high, 1, 1),
  ('lone low surrogate', _low, 1, 1),
  ('two letters', 'ab', 2, 2),
  ('low then high surrogate', '$_low$_high', 2, 2),
  ('letter then lone high surrogate', 'a$_high', 2, 2),
  ('pair then letter', '${_pair}a', 3, 2),
  ('letter then pair', 'a$_pair', 3, 2),
  ('lone high surrogate then pair', '$_high$_pair', 3, 2),
  ('pair then lone low surrogate', '$_pair$_low', 3, 2),
  ('two pairs', '$_pair$_pair', 4, 2),
  ('three letters', 'abc', 3, 3),
  ('pair then two letters', '${_pair}ab', 4, 3),
  ('two pairs then letter', '$_pair${_pair}a', 5, 3),
  ('three pairs', '$_pair$_pair$_pair', 6, 3),
  ('four letters', 'abcd', 4, 4),
  ('four pairs', '$_pair$_pair$_pair$_pair', 8, 4),
  ('eight letters', 'abcdefgh', 8, 8),
];

const _bounds = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];

typedef _Rule = ({
  String name,
  String key,
  ComparisonConstraint<String> Function(int bound) constraint,
  StringSchema Function(int bound) schema,
  bool Function(int codePoints, int bound) holds,
  String Function(int bound) description,
  String Function(int bound, int codePoints) message,
});

final _rules = <_Rule>[
  (
    name: 'minLength',
    key: 'string_min_length',
    constraint: ComparisonConstraint.stringMinLength,
    schema: (bound) => Ack.string().minLength(bound),
    holds: (codePoints, bound) => codePoints >= bound,
    description: (bound) => 'String must be at least $bound characters.',
    message: (bound, codePoints) =>
        'Too short. Minimum $bound characters, got $codePoints.',
  ),
  (
    name: 'maxLength',
    key: 'string_max_length',
    constraint: ComparisonConstraint.stringMaxLength,
    schema: (bound) => Ack.string().maxLength(bound),
    holds: (codePoints, bound) => codePoints <= bound,
    description: (bound) => 'String must be at most $bound characters.',
    message: (bound, codePoints) =>
        'Too long. Maximum $bound characters, got $codePoints.',
  ),
  (
    name: 'length',
    key: 'string_exact_length',
    constraint: ComparisonConstraint.stringExactLength,
    schema: (bound) => Ack.string().length(bound),
    holds: (codePoints, bound) => codePoints == bound,
    description: (bound) => 'String must be exactly $bound characters.',
    message: (bound, codePoints) =>
        'Must be exactly $bound characters, got $codePoints.',
  ),
];

/// Every string of up to [maxTokens] tokens over a letter, a pair and the two
/// lone surrogates.
List<String> _everyString(int maxTokens) {
  const tokens = ['a', _pair, _high, _low];
  var level = [''];
  final all = [''];
  for (var length = 1; length <= maxTokens; length++) {
    level = [
      for (final prefix in level)
        for (final token in tokens) '$prefix$token',
    ];
    all.addAll(level);
  }
  return all;
}

void main() {
  test('the inputs have the stated UTF-16 lengths', () {
    for (final (label, input, units, _) in _inputs) {
      expect(input.length, units, reason: label);
    }
  });

  for (final rule in _rules) {
    group('${rule.name} counts code points', () {
      test('constraint verdict, message and context', () {
        for (final bound in _bounds) {
          final constraint = rule.constraint(bound);
          for (final (label, input, _, codePoints) in _inputs) {
            final reason = '${rule.name}($bound) on $label';
            final violation = constraint.validate(input);
            if (rule.holds(codePoints, bound)) {
              expect(violation, isNull, reason: reason);
              continue;
            }
            expect(violation, isNotNull, reason: reason);
            expect(violation!.constraint, same(constraint), reason: reason);
            expect(violation.toMap(), {
              'message': rule.message(bound, codePoints),
              'constraintKey': rule.key,
              'constraintDescription': rule.description(bound),
              'context': {'inputValue': input, 'stringValue': input},
            }, reason: reason);
          }
        }
      });

      test('schema result and serialized error', () {
        for (final bound in _bounds) {
          final schema = rule.schema(bound);
          for (final (label, input, _, codePoints) in _inputs) {
            final reason = '${rule.name}($bound) on $label';
            final result = schema.safeParse(input);
            if (rule.holds(codePoints, bound)) {
              expect(result.isOk, isTrue, reason: reason);
              expect(result.getOrNull(), same(input), reason: reason);
              expect(schema.safeEncode(input).isOk, isTrue, reason: reason);
              continue;
            }
            final message = rule.message(bound, codePoints);
            final error = result.getError();
            expect(error, isA<SchemaConstraintsError>(), reason: reason);
            expect(error.toMap(), {
              'message': 'Constraints not met: $message',
              'name': 'string',
              'value': input,
              'cause': null,
              'schemaType': 'string',
              'path': '#',
              'constraintViolations': [
                {
                  'message': message,
                  'constraintKey': rule.key,
                  'constraintDescription': rule.description(bound),
                  'context': {'inputValue': input, 'stringValue': input},
                },
              ],
            }, reason: reason);
            expect(
              error.toString(),
              '#: Constraints not met: $message',
              reason: reason,
            );
            expect(
              schema.safeEncode(input).getError().toMap(),
              error.toMap(),
              reason: reason,
            );
          }
        }
      });

      test('a custom message keeps the verdict and replaces the text', () {
        for (final bound in _bounds) {
          final schema = Ack.string().constrain(
            rule.constraint(bound),
            message: 'custom',
          );
          for (final (label, input, _, codePoints) in _inputs) {
            final reason = '${rule.name}($bound) on $label';
            final result = schema.safeParse(input);
            expect(result.isOk, rule.holds(codePoints, bound), reason: reason);
            if (result.isOk) continue;
            final error = result.getError() as SchemaConstraintsError;
            expect(error.constraints.single.message, 'custom', reason: reason);
            expect(error.constraints.single.context, {
              'inputValue': input,
              'stringValue': input,
            }, reason: reason);
          }
        }
      });

      test('agrees with String.runes for every short string', () {
        final strings = _everyString(4);
        expect(strings, hasLength(341));
        for (final bound in [0, 1, 2, 3, 4, 5]) {
          final constraint = rule.constraint(bound);
          for (final input in strings) {
            final codePoints = input.runes.length;
            final reason =
                '${rule.name}($bound) on code units ${input.codeUnits}';
            expect(
              constraint.validate(input)?.message,
              rule.holds(codePoints, bound)
                  ? isNull
                  : rule.message(bound, codePoints),
              reason: reason,
            );
          }
        }
      });

      test('long strings on both sides of the bound', () {
        for (final (input, codePoints) in [
          ('a' * 49, 49),
          ('a' * 50, 50),
          ('a' * 51, 51),
          ('a' * 99, 99),
          ('a' * 100, 100),
          ('a' * 101, 101),
          (_pair * 25, 25),
          (_pair * 49, 49),
          (_pair * 50, 50),
          (_pair * 51, 51),
          ('${_pair * 49}a', 50),
          ('${_pair * 49}ab', 51),
          ('${_pair * 50}a', 51),
          ('a' * 4096, 4096),
          (_pair * 4096, 4096),
        ]) {
          for (final bound in [25, 49, 50, 51, 99, 100, 101, 4096]) {
            final reason =
                '${rule.name}($bound) on ${input.length} units, '
                '$codePoints code points';
            expect(
              rule.constraint(bound).validate(input)?.message,
              rule.holds(codePoints, bound)
                  ? isNull
                  : rule.message(bound, codePoints),
              reason: reason,
            );
          }
        }
      });
    });
  }

  test('chained bounds report each failing rule with its own count', () {
    final schema = Ack.string().minLength(3).maxLength(1).length(4);
    final error =
        schema.safeParse('${_pair}a').getError() as SchemaConstraintsError;
    expect(
      [for (final violation in error.constraints) violation.message],
      [
        'Too short. Minimum 3 characters, got 2.',
        'Too long. Maximum 1 characters, got 2.',
        'Must be exactly 4 characters, got 2.',
      ],
    );
    expect(
      error.message,
      'Constraints not met: Too short. Minimum 3 characters, got 2., '
      'Too long. Maximum 1 characters, got 2., '
      'Must be exactly 4 characters, got 2.',
    );
  });

  test('the public shape of the length constraints stays the same', () {
    final min = ComparisonConstraint.stringMinLength(2);
    final max = ComparisonConstraint.stringMaxLength(2);
    final exact = ComparisonConstraint.stringExactLength(2);

    for (final constraint in [min, max, exact]) {
      expect(constraint.runtimeType, ComparisonConstraint<String>);
      expect(constraint.threshold, 2);
      expect(constraint.multipleValue, isNull);
      // The extractor is a public field: it reports code points.
      expect(constraint.valueExtractor('${_pair}a'), 2);
      expect(constraint.valueExtractor(_high), 1);
    }
    expect(
      [min.type, max.type, exact.type],
      [ComparisonType.gte, ComparisonType.lte, ComparisonType.eq],
    );
    expect(min.customMessageBuilder!('ignored', 7), contains('got 7.'));

    // Equality ignores how the value is extracted.
    final handBuilt = ComparisonConstraint<String>(
      type: ComparisonType.gte,
      threshold: 2,
      valueExtractor: (value) => value.length,
      constraintKey: 'string_min_length',
      description: 'String must be at least 2 characters.',
    );
    expect(min, handBuilt);
    expect(min.hashCode, handBuilt.hashCode);
    // A hand-built constraint keeps using its own extractor (UTF-16 units).
    expect(handBuilt.validate(_pair), isNull);
    expect(handBuilt.validate('a')?.message, 'Must be at least 2.');

    expect(min.toJsonSchema(), {'minLength': 2});
    expect(max.toJsonSchema(), {'maxLength': 2});
    expect(exact.toJsonSchema(), {'minLength': 2, 'maxLength': 2});
    expect(Ack.string().minLength(1).maxLength(50).toJsonSchema(), {
      'type': 'string',
      'minLength': 1,
      'maxLength': 50,
    });
  });
}

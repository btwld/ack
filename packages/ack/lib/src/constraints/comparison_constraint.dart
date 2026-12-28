import 'constraint.dart';
import 'number_safe_integer_constraint.dart';

/// Type of comparison operation to perform.
enum ComparisonType { gt, gte, lt, lte, eq }

/// Categories of comparison constraints for JSON Schema mapping.
enum _ConstraintCategory { stringLength, listItems, numeric }

/// Determines the category of a constraint based on its key.
_ConstraintCategory _categorize(String constraintKey) {
  if (constraintKey.startsWith('string_') &&
      (constraintKey.contains('length') || constraintKey.contains('exact'))) {
    return _ConstraintCategory.stringLength;
  }
  if (constraintKey.startsWith('list_')) {
    return _ConstraintCategory.listItems;
  }

  return _ConstraintCategory.numeric;
}

int _requireNonNegative(int value, String name) {
  if (value < 0) {
    throw ArgumentError.value(value, name, 'Must not be negative.');
  }
  return value;
}

N _requireFinite<N extends num>(N value, String name) {
  if (!value.isFinite) {
    throw ArgumentError.value(value, name, 'Must be finite.');
  }
  return value;
}

/// A generic constraint for various comparison-based validations.
///
/// This versatile constraint handles comparisons like minimum/maximum length for strings/lists,
/// min/max value for numbers, property counts for objects, etc., by using a
/// [valueExtractor] function to get a numeric value from the input type [T].
final class ComparisonConstraint<T extends Object> extends Constraint<T>
    with Validator<T>, JsonSchemaSpec<T> {
  final ComparisonType type;
  final num threshold;
  final num? multipleValue; // For 'multipleOf' style checks

  final num Function(T) valueExtractor;

  /// Optional custom message builder. If provided, overrides default messages.
  final String Function(T value, num extractedValue)? customMessageBuilder;

  /// Whether [valueExtractor] counts the code points of a string.
  ///
  /// Counting walks the whole string, but its UTF-16 length is known and
  /// bounds the count: `n` code units hold between `ceil(n / 2)` and `n` code
  /// points. [isValid] and [validate] use that to count only when the length
  /// leaves the comparison open.
  final bool _countsCodePoints;

  const ComparisonConstraint({
    required super.constraintKey,
    required super.description,
    required this.type,
    required this.threshold,
    this.multipleValue,
    required this.valueExtractor,
    this.customMessageBuilder,
  }) : _countsCodePoints = false;

  const ComparisonConstraint._codePointLength({
    required super.constraintKey,
    required super.description,
    required this.type,
    required this.threshold,
    required this.valueExtractor,
    required this.customMessageBuilder,
  }) : multipleValue = null,
       _countsCodePoints = true;

  // --- Factory methods for specific use cases ---

  // String length
  static ComparisonConstraint<String> stringMinLength(int min) =>
      ComparisonConstraint<String>._codePointLength(
        type: ComparisonType.gte,
        threshold: _requireNonNegative(min, 'min'),
        valueExtractor: (s) => s.runes.length,
        constraintKey: 'string_min_length',
        description: 'String must be at least $min characters.',
        customMessageBuilder: (value, extracted) =>
            'Too short. Minimum $min characters, got ${extracted.toInt()}.',
      );
  static ComparisonConstraint<String> stringMaxLength(int max) =>
      ComparisonConstraint<String>._codePointLength(
        type: ComparisonType.lte,
        threshold: _requireNonNegative(max, 'max'),
        valueExtractor: (s) => s.runes.length,
        constraintKey: 'string_max_length',
        description: 'String must be at most $max characters.',
        customMessageBuilder: (value, extracted) =>
            'Too long. Maximum $max characters, got ${extracted.toInt()}.',
      );
  static ComparisonConstraint<String> stringExactLength(int length) =>
      ComparisonConstraint<String>._codePointLength(
        type: ComparisonType.eq,
        threshold: _requireNonNegative(length, 'length'),
        valueExtractor: (s) => s.runes.length,
        constraintKey: 'string_exact_length',
        description: 'String must be exactly $length characters.',
        customMessageBuilder: (value, extracted) =>
            'Must be exactly $length characters, got ${extracted.toInt()}.',
      );

  // Number value
  static ComparisonConstraint<N> numberMin<N extends num>(N min) =>
      ComparisonConstraint<N>(
        type: ComparisonType.gte,
        threshold: _requireFinite(min, 'min'),
        valueExtractor: (n) => n,
        constraintKey: 'number_min',
        description: 'Number must be at least $min.',
      );
  static ComparisonConstraint<N> numberMax<N extends num>(N max) =>
      ComparisonConstraint<N>(
        type: ComparisonType.lte,
        threshold: _requireFinite(max, 'max'),
        valueExtractor: (n) => n,
        constraintKey: 'number_max',
        description: 'Number must be at most $max.',
      );
  static ComparisonConstraint<N> numberExclusiveMin<N extends num>(N min) =>
      ComparisonConstraint<N>(
        type: ComparisonType.gt,
        threshold: _requireFinite(min, 'min'),
        valueExtractor: (n) => n,
        constraintKey: 'number_exclusive_min',
        description: 'Number must be greater than $min.',
      );
  static ComparisonConstraint<N> numberExclusiveMax<N extends num>(N max) =>
      ComparisonConstraint<N>(
        type: ComparisonType.lt,
        threshold: _requireFinite(max, 'max'),
        valueExtractor: (n) => n,
        constraintKey: 'number_exclusive_max',
        description: 'Number must be less than $max.',
      );
  static ComparisonConstraint<N> numberMultipleOf<N extends num>(N multiple) {
    if (multiple == 0) {
      throw ArgumentError.value(
        multiple,
        'multiple',
        'multipleOf value cannot be zero',
      );
    }
    if (!multiple.isFinite || multiple < 0) {
      throw ArgumentError.value(
        multiple,
        'multiple',
        'multipleOf value must be finite and greater than zero',
      );
    }

    return ComparisonConstraint<N>(
      type: ComparisonType.eq,
      threshold: 0,
      multipleValue: multiple,
      valueExtractor: (n) => n,
      constraintKey: 'number_multiple_of',
      description: 'Number must be a multiple of $multiple.',
      customMessageBuilder: (_, _) => 'Must be a multiple of $multiple.',
    );
  }

  static ComparisonConstraint<N> numberPositive<N extends num>() =>
      ComparisonConstraint<N>(
        type: ComparisonType.gt,
        threshold: 0,
        valueExtractor: (n) => n,
        constraintKey: 'number_positive',
        description: 'Number must be positive.',
        customMessageBuilder: (_, _) => 'Must be positive.',
      );

  static ComparisonConstraint<N> numberNegative<N extends num>() =>
      ComparisonConstraint<N>(
        type: ComparisonType.lt,
        threshold: 0,
        valueExtractor: (n) => n,
        constraintKey: 'number_negative',
        description: 'Number must be negative.',
        customMessageBuilder: (_, _) => 'Must be negative.',
      );

  // List items count
  static ComparisonConstraint<List<E>> listMinItems<E>(int min) =>
      ComparisonConstraint<List<E>>(
        type: ComparisonType.gte,
        threshold: _requireNonNegative(min, 'min'),
        valueExtractor: (l) => l.length,
        constraintKey: 'list_min_items',
        description: 'List must have at least $min items.',
        customMessageBuilder: (value, extracted) =>
            'Too few items. Minimum $min, got ${extracted.toInt()}.',
      );
  static ComparisonConstraint<List<E>> listMaxItems<E>(int max) =>
      ComparisonConstraint<List<E>>(
        type: ComparisonType.lte,
        threshold: _requireNonNegative(max, 'max'),
        valueExtractor: (l) => l.length,
        constraintKey: 'list_max_items',
        description: 'List must have at most $max items.',
        customMessageBuilder: (value, extracted) =>
            'Too many items. Maximum $max, got ${extracted.toInt()}.',
      );
  static ComparisonConstraint<List<E>> listExactItems<E>(int length) =>
      ComparisonConstraint<List<E>>(
        type: ComparisonType.eq,
        threshold: _requireNonNegative(length, 'length'),
        valueExtractor: (l) => l.length,
        constraintKey: 'list_exact_items',
        description: 'List must have exactly $length items.',
        customMessageBuilder: (value, extracted) =>
            'Must have exactly $length items, got ${extracted.toInt()}.',
      );

  @override
  bool isValid(T value) {
    if (_countsCodePoints && value is String) {
      final decided = _decideFromCodeUnits(value.length);
      if (decided != null) return decided;
    }

    return _holds(valueExtractor(value));
  }

  /// Validates [value], counting the code points of a string at most once.
  @override
  ConstraintError? validate(T value) {
    if (!_countsCodePoints || value is! String) return super.validate(value);
    final decided = _decideFromCodeUnits(value.length);
    if (decided ?? false) return null;
    // One count serves the comparison, if it is still open, and the message.
    final num codePoints = valueExtractor(value);
    if (decided == null && _holds(codePoints)) return null;

    return ConstraintError(
      constraint: this,
      message: _messageFor(value, codePoints),
      context: buildContext(value),
    );
  }

  /// Whether a string of [codeUnits] UTF-16 code units satisfies this
  /// constraint on its code-point count, or `null` when only a count can tell.
  bool? _decideFromCodeUnits(int codeUnits) {
    // Every code point takes one or two code units.
    final fewest = (codeUnits + 1) ~/ 2;

    return switch (type) {
      ComparisonType.gte =>
        fewest >= threshold
            ? true
            : codeUnits < threshold
            ? false
            : null,
      ComparisonType.lte =>
        codeUnits <= threshold
            ? true
            : fewest > threshold
            ? false
            : null,
      ComparisonType.eq =>
        codeUnits < threshold || fewest > threshold ? false : null,
      ComparisonType.gt || ComparisonType.lt => null,
    };
  }

  bool _holds(num extracted) {
    return switch (type) {
      ComparisonType.gt => extracted > threshold,
      ComparisonType.gte => extracted >= threshold,
      ComparisonType.lt => extracted < threshold,
      ComparisonType.lte => extracted <= threshold,
      ComparisonType.eq => () {
        if (multipleValue != null && constraintKey == 'number_multiple_of') {
          if (!extracted.isFinite) return false;
          return isExactDecimalMultipleOf(extracted, multipleValue!);
        }

        return extracted == threshold;
      }(),
    };
  }

  @override
  String buildMessage(T value) => _messageFor(value, valueExtractor(value));

  String _messageFor(T value, num extracted) {
    if (customMessageBuilder != null) {
      return customMessageBuilder!(value, extracted);
    }

    // Default messages
    return switch (type) {
      ComparisonType.gt => 'Must be greater than $threshold.',
      ComparisonType.gte => 'Must be at least $threshold.',
      ComparisonType.lt => 'Must be less than $threshold.',
      ComparisonType.lte => 'Must be at most $threshold.',
      ComparisonType.eq => () {
        if (multipleValue != null && constraintKey == 'number_multiple_of') {
          return 'Must be a multiple of $multipleValue.';
        }

        return 'Must be equal to $threshold.';
      }(),
    };
  }

  @override
  Map<String, Object?> toJsonSchema() {
    final category = _categorize(constraintKey);

    return switch (type) {
      ComparisonType.gt => {'exclusiveMinimum': threshold},
      ComparisonType.gte => switch (category) {
        _ConstraintCategory.stringLength => {'minLength': threshold.toInt()},
        _ConstraintCategory.listItems => {'minItems': threshold.toInt()},
        _ConstraintCategory.numeric => {'minimum': threshold},
      },
      ComparisonType.lt => {'exclusiveMaximum': threshold},
      ComparisonType.lte => switch (category) {
        _ConstraintCategory.stringLength => {'maxLength': threshold.toInt()},
        _ConstraintCategory.listItems => {'maxItems': threshold.toInt()},
        _ConstraintCategory.numeric => {'maximum': threshold},
      },
      ComparisonType.eq => () {
        if (constraintKey == 'number_multiple_of' && multipleValue != null) {
          return {'multipleOf': multipleValue};
        }
        return switch (category) {
          _ConstraintCategory.stringLength => {
            'minLength': threshold.toInt(),
            'maxLength': threshold.toInt(),
          },
          _ConstraintCategory.listItems => {
            'minItems': threshold.toInt(),
            'maxItems': threshold.toInt(),
          },
          _ConstraintCategory.numeric => {'const': threshold},
        };
      }(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ComparisonConstraint<T>) return false;
    if (runtimeType != other.runtimeType) return false;

    return constraintKey == other.constraintKey &&
        description == other.description &&
        type == other.type &&
        threshold == other.threshold &&
        multipleValue == other.multipleValue;
  }

  @override
  int get hashCode => Object.hash(
    runtimeType,
    constraintKey,
    description,
    type,
    threshold,
    multipleValue,
  );
}

/// Exact decimal division shared by native `multipleOf` constraints and
/// imported JSON Schemas. Both numbers must be finite and [divisor] positive.
bool isExactDecimalMultipleOf(num value, num divisor) {
  if (_isSafeInt(value) && _isSafeInt(divisor)) return value % divisor == 0;
  final (coefficient: v, scale: vScale) = decimalParts(value);
  final (coefficient: d, scale: dScale) = decimalParts(divisor);
  final shift = vScale - dScale;
  final scaledValue = shift < 0 ? v * BigInt.from(10).pow(-shift) : v;
  final scaledDivisor = shift > 0 ? d * BigInt.from(10).pow(shift) : d;
  return scaledValue % scaledDivisor == BigInt.zero;
}

// dart2js treats large integral doubles as int. Outside the safe integer
// range their decimal representation is more portable than binary modulo.
bool _isSafeInt(num value) =>
    value is int && value >= -maxSafeInteger && value <= maxSafeInteger;

/// Splits a finite number into `coefficient * 10^-scale` with `scale >= 0`.
({BigInt coefficient, int scale}) decimalParts(num number) {
  if (_isSafeInt(number)) return (coefficient: BigInt.from(number), scale: 0);
  var raw = number.toString().toLowerCase();
  var exponent = 0;
  final expIndex = raw.indexOf('e');
  if (expIndex != -1) {
    exponent = int.parse(raw.substring(expIndex + 1));
    raw = raw.substring(0, expIndex);
  }
  final dotIndex = raw.indexOf('.');
  var digits = raw;
  var fracDigits = 0;
  if (dotIndex != -1) {
    fracDigits = raw.length - dotIndex - 1;
    digits = raw.substring(0, dotIndex) + raw.substring(dotIndex + 1);
  }
  final unscaled = BigInt.parse(digits);
  final scale = fracDigits - exponent;
  if (scale >= 0) return (coefficient: unscaled, scale: scale);
  return (coefficient: unscaled * BigInt.from(10).pow(-scale), scale: 0);
}

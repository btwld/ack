import 'package:meta/meta_meta.dart';

/// Base type of the Ack rule annotations, such as [HasMinLength] and
/// [IsEmail].
///
/// `ack_generator` reads rules by their type. Write the concrete rule
/// annotations; do not use this type directly.
///
/// ```dart
/// @Schemable()
/// final class User({
///   @IsEmail() required final String email,
///   @HasMinLength(2) required final String name,
/// }) with _$UserAck {
///   static final schema = UserSchema.schema;
/// }
/// ```
abstract final class AckRule {
  const AckRule._();
}

/// Marks a class-first field as optional on the JSON wire.
///
/// The JSON key may be omitted. This does not change whether a present JSON
/// value may be `null`: a nullable Dart type still accepts JSON `null`, and
/// [IsNotNull] rejects it. Valid only when the constructor can accept a
/// missing value, with a discriminator-specific exception for union branches.
///
/// On a parameter with a default value, this replaces the inferred
/// `.withDefault(...)` with `.optional()`: a missing key still receives the
/// constructor default, but JSON `null` is rejected for a non-nullable type
/// and the exported JSON Schema has no `default`.
@Target({TargetKind.field, TargetKind.parameter})
final class IsOptional extends AckRule {
  const IsOptional() : super._();
}

/// Marks a class-first field as required on the JSON wire.
///
/// The JSON key must be present. This does not change Dart nullability.
@Target({TargetKind.field, TargetKind.parameter})
final class IsRequired extends AckRule {
  const IsRequired() : super._();
}

/// Rejects an explicit JSON `null` without requiring the key to exist.
///
/// Needed only when the Dart type is nullable (`T?`) or `JsonMaybe<T>` but a
/// present JSON value must not be `null`. Non-nullable Dart fields already
/// reject JSON `null`. Dart nullability is unchanged: an omitted optional key
/// still becomes `null` on a nullable field, and encoding omits a null Dart
/// value.
@Target({TargetKind.field, TargetKind.parameter})
final class IsNotNull extends AckRule {
  const IsNotNull() : super._();
}

/// Adds `.min(min)` to an inferred numeric schema.
@Target({TargetKind.field, TargetKind.parameter})
final class HasMin extends AckRule {
  /// The inclusive lower bound.
  final num min;

  const HasMin(this.min) : super._();
}

/// Adds `.max(max)` to an inferred numeric schema.
@Target({TargetKind.field, TargetKind.parameter})
final class HasMax extends AckRule {
  /// The inclusive upper bound.
  final num max;

  const HasMax(this.max) : super._();
}

/// Adds `.multipleOf(divisor)` to an inferred numeric schema.
@Target({TargetKind.field, TargetKind.parameter})
final class IsMultipleOf extends AckRule {
  /// The number that must divide the value.
  final num divisor;

  const IsMultipleOf(this.divisor) : super._();
}

/// Adds `.positive()` to an inferred numeric schema.
@Target({TargetKind.field, TargetKind.parameter})
final class IsPositive extends AckRule {
  const IsPositive() : super._();
}

/// Adds `.negative()` to an inferred numeric schema.
@Target({TargetKind.field, TargetKind.parameter})
final class IsNegative extends AckRule {
  const IsNegative() : super._();
}

/// Adds `.minLength(length)` to an inferred string schema.
@Target({TargetKind.field, TargetKind.parameter})
final class HasMinLength extends AckRule {
  /// The minimum number of characters.
  final int length;

  const HasMinLength(this.length) : super._();
}

/// Adds `.maxLength(length)` to an inferred string schema.
@Target({TargetKind.field, TargetKind.parameter})
final class HasMaxLength extends AckRule {
  /// The maximum number of characters.
  final int length;

  const HasMaxLength(this.length) : super._();
}

/// Adds `.matches(pattern)` to an inferred string schema.
///
/// Like `.matches()`, the pattern may match anywhere in the value. Anchor it
/// with `^` and `$` to match the whole value.
@Target({TargetKind.field, TargetKind.parameter})
final class HasMatch extends AckRule {
  /// The regular expression source.
  final String pattern;

  const HasMatch(this.pattern) : super._();
}

/// Adds `.notEmpty()` to an inferred string or collection (`List` / `Set`)
/// schema.
@Target({TargetKind.field, TargetKind.parameter})
final class IsNotEmpty extends AckRule {
  const IsNotEmpty() : super._();
}

/// Adds `.email()` to an inferred string schema.
@Target({TargetKind.field, TargetKind.parameter})
final class IsEmail extends AckRule {
  const IsEmail() : super._();
}

/// Adds `.url()` to an inferred string schema.
@Target({TargetKind.field, TargetKind.parameter})
final class IsUrl extends AckRule {
  const IsUrl() : super._();
}

/// Adds `.uri()` to an inferred string schema.
@Target({TargetKind.field, TargetKind.parameter})
final class IsUri extends AckRule {
  const IsUri() : super._();
}

/// Adds `.uuid()` to an inferred string schema.
@Target({TargetKind.field, TargetKind.parameter})
final class IsUuid extends AckRule {
  const IsUuid() : super._();
}

/// Adds `.date()` to an inferred string schema.
@Target({TargetKind.field, TargetKind.parameter})
final class IsDate extends AckRule {
  const IsDate() : super._();
}

/// Adds `.datetime()` to an inferred string schema.
@Target({TargetKind.field, TargetKind.parameter})
final class IsDateTime extends AckRule {
  const IsDateTime() : super._();
}

/// Adds `.ip()` to an inferred string schema, or `.ip(version: version)`
/// when [version] is set.
@Target({TargetKind.field, TargetKind.parameter})
final class IsIp extends AckRule {
  /// The IP version, `4` or `6`; `null` accepts either.
  final int? version;

  const IsIp({this.version}) : super._();
}

/// Adds `.minItems(count)` to an inferred collection schema.
@Target({TargetKind.field, TargetKind.parameter})
final class HasMinItems extends AckRule {
  /// The minimum number of items.
  final int count;

  const HasMinItems(this.count) : super._();
}

/// Adds `.maxItems(count)` to an inferred collection schema.
@Target({TargetKind.field, TargetKind.parameter})
final class HasMaxItems extends AckRule {
  /// The maximum number of items.
  final int count;

  const HasMaxItems(this.count) : super._();
}

/// Adds `.unique()` to an inferred collection schema.
@Target({TargetKind.field, TargetKind.parameter})
final class HasUniqueItems extends AckRule {
  const HasUniqueItems() : super._();
}

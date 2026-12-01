// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'schema_types_simple.dart';

// **************************************************************************
// AckModelGenerator
// **************************************************************************

// ignore_for_file: type=lint
// ignore_for_file: invalid_use_of_internal_member
// coverage:ignore-file

/// Immutable model generated from `userSchema`.
final class User {
  /// Creates a model without validating it.
  ///
  /// Use `parse` or `fromJson` for untrusted input. `toJson` validates
  /// the model while encoding it.
  User({
    required this.name,
    required this.age,
    required this.active,
    this.accountId,
  });

  /// Validates [input] and creates the model.
  ///
  /// Throws an `AckException` when validation fails.
  factory User.parse(Object? input) {
    return $ack.parse(input);
  }

  /// Validates decoded [json] and creates the model.
  ///
  /// Throws an `AckException` when validation fails.
  factory User.fromJson(Map<String, dynamic> json) {
    return $ack.parse(json);
  }

  final String name;

  final int age;

  final bool active;

  final String? accountId;

  /// The Ack adapter that parses and encodes this model.
  static final $ack = AckModelAdapter(
    schema: () => userSchema,
    fromRuntime: User._fromAckRuntime,
    toRuntime: (model) => model._toAckRuntime(),
  );

  /// The Ack schema that parses input into [User] and encodes it back.
  ///
  /// A shorthand for `$ack.modelSchema`, created once.
  static final schema = $ack.modelSchema;

  /// Validates [input] and returns the model or the validation failure.
  static SchemaResult<User> safeParse(Object? input) => $ack.safeParse(input);

  /// Validates this model and encodes it for JSON.
  ///
  /// Throws an `AckException` when validation fails.
  Map<String, dynamic> toJson() => Map<String, dynamic>.from($ack.encode(this));

  /// Validates this model and encodes it for JSON, returning the validation
  /// failure instead of throwing.
  SchemaResult<Map<String, Object?>> safeToJson() => $ack.safeEncode(this);

  /// Creates a copy of this model with selected fields replaced.
  $UserCopyWith<User> get copyWith => _$UserCopyWith(this);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is User &&
          runtimeType == other.runtimeType &&
          deepEquals(this.name, other.name) &&
          deepEquals(this.age, other.age) &&
          deepEquals(this.active, other.active) &&
          deepEquals(this.accountId, other.accountId));

  @override
  int get hashCode => Object.hashAll([
    runtimeType,
    deepHashCode(name),
    deepHashCode(age),
    deepHashCode(active),
    deepHashCode(accountId),
  ]);

  @override
  String toString() =>
      'User(name: ${name}, age: ${age}, active: ${active}, accountId: ${accountId})';

  static User _fromAckRuntime(Map<String, Object?> value) => User(
    name: value['name'] as String,
    age: value['age'] as int,
    active: value['active'] as bool,
    accountId: value['account_id'] as String?,
  );

  Map<String, Object?> _toAckRuntime() => <String, Object?>{
    'name': this.name,
    'age': this.age,
    'active': this.active,
    'account_id': ?this.accountId,
  };
}

final class _UserCopyWithUnset {
  const _UserCopyWithUnset();
}

/// Creates copies of [User] with selected fields replaced.
abstract interface class $UserCopyWith<$Result> {
  /// Returns a copy with the given fields replaced.
  ///
  /// An omitted argument keeps the current value. An explicit `null` clears a
  /// nullable field.
  $Result call({String? name, int? age, bool? active, String? accountId});
}

final class _$UserCopyWith implements $UserCopyWith<User> {
  const _$UserCopyWith(this._source);

  static const _UserCopyWithUnset _ackCopyWithUnset = _UserCopyWithUnset();

  final User _source;

  @override
  User call({
    String? name,
    int? age,
    bool? active,
    Object? accountId = _ackCopyWithUnset,
  }) => User(
    name: name ?? _source.name,
    age: age ?? _source.age,
    active: active ?? _source.active,
    accountId: identical(accountId, _ackCopyWithUnset)
        ? _source.accountId
        : accountId as String?,
  );
}

import '../schema.dart';

/// Adds fluent validation methods to [ObjectSchema].
///
/// Shape operations require unrefined operands. Attach object refinements
/// after the final shape is defined.
extension ObjectSchemaExtensions on ObjectSchema {
  /// Makes the object schema strict, disallowing any properties not
  /// explicitly defined in the `properties` map.
  ObjectSchema strict() {
    return copyWith(additionalProperties: false);
  }

  /// Allows the object schema to have properties that are not
  /// explicitly defined in the `properties` map.
  ///
  /// Each of them accepts any JSON value or `null`, like a property declared
  /// `Ack.any().nullable()`.
  ///
  /// ```dart
  /// final schema = Ack.object({'id': Ack.string()}).passthrough();
  /// ```
  ObjectSchema passthrough() {
    return copyWith(additionalProperties: true);
  }

  /// Merges properties from [other], retaining this schema's configuration.
  ObjectSchema merge(ObjectSchema other) {
    _checkUnrefined();
    other._checkUnrefined();
    final newProperties = {...properties, ...other.properties};

    return copyWith(properties: newProperties);
  }

  /// Makes all properties on the schema optional.
  ///
  /// ```dart
  /// final patch = userSchema.partial();
  /// ```
  ObjectSchema partial() {
    _checkUnrefined();
    final optionalProperties = properties.map(
      (key, schema) => MapEntry(key, schema.optional()),
    );

    return copyWith(properties: optionalProperties);
  }

  /// Extends this schema with additional or overridden properties.
  ObjectSchema extend(
    Map<String, AnyAckSchema> newProperties, {
    bool? additionalProperties,
    bool? isNullable,
    String? description,
  }) {
    _checkUnrefined();
    final mergedProperties = {...properties, ...newProperties};

    return copyWith(
      properties: mergedProperties,
      additionalProperties: additionalProperties,
      isNullable: isNullable,
      description: description,
    );
  }

  /// Creates a new schema that keeps only the properties named in [keysToPick].
  ///
  /// ```dart
  /// final credentials = userSchema.pick(['email', 'password']);
  /// ```
  ObjectSchema pick(List<String> keysToPick) {
    _checkUnrefined();
    final pickSet = keysToPick.toSet();
    final newProperties = Map.fromEntries(
      properties.entries.where((entry) => pickSet.contains(entry.key)),
    );

    return copyWith(properties: newProperties);
  }

  /// Creates a new schema without the properties named in [keysToOmit].
  ///
  /// ```dart
  /// final publicUser = userSchema.omit(['password']);
  /// ```
  ObjectSchema omit(List<String> keysToOmit) {
    _checkUnrefined();
    final omitSet = keysToOmit.toSet();
    final newProperties = Map.fromEntries(
      properties.entries.where((entry) => !omitSet.contains(entry.key)),
    );

    return copyWith(properties: newProperties);
  }

  void _checkUnrefined() {
    if (refinements.isNotEmpty) {
      throw ArgumentError('Refine after shaping the object schema.');
    }
  }
}

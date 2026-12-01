import '../utils/string_literal.dart';

/// Names that conflict with generated APIs.
const ackSchemaFirstReservedMembers = {
  r'$ack',
  'parse',
  'safeParse',
  'fromJson',
  'toJson',
  'safeToJson',
  'copyWith',
  '_fromAckRuntime',
  '_toAckRuntime',
  'hashCode',
  'noSuchMethod',
  'toString',
  'runtimeType',
};

const _generatedReferences = {
  'bool',
  'double',
  'int',
  'num',
  'override',
  'identical',
  'deepEquals',
  'deepHashCode',
  'deepUnmodifiableCopy',
  'deepUnmodifiableJsonMap',
};

/// Why [key] cannot be a schema-first field name, or `null` when it can.
///
/// [capturesExtras] is whether the model stores unknown properties in its
/// generated `additionalProperties` field.
String? ackSchemaFirstFieldNameProblem(
  String key, {
  required bool capturesExtras,
  Set<String> generatedReferences = const {},
}) {
  if (key.startsWith('_')) {
    return "cannot start with '_' (private Dart member).";
  }
  if (!RegExp(r'^[A-Za-z$][A-Za-z0-9_$]*$').hasMatch(key)) {
    return 'cannot be represented as a Dart field name.';
  }
  if (isDartReservedWord(key)) {
    return 'maps to the reserved Dart word "$key".';
  }
  if (key == 'dynamic') {
    return 'shadows the dynamic type used by generated JSON methods.';
  }
  if (_generatedReferences.contains(key) || generatedReferences.contains(key)) {
    return 'shadows the generated reference "$key".';
  }
  if (ackSchemaFirstReservedMembers.contains(key)) {
    return 'conflicts with generated/Object member "$key".';
  }
  if (capturesExtras && key == 'additionalProperties') {
    return 'conflicts with the generated additional-properties member.';
  }
  return null;
}

/// UpperCamelCase segment for a generated model name derived from a key.
String ackSchemaFirstTypeNameSegment(String key) => key
    .split(RegExp(r'[^A-Za-z0-9]+'))
    .where((segment) => segment.isNotEmpty)
    .map((segment) => '${segment[0].toUpperCase()}${segment.substring(1)}')
    .join();

/// Dart field name for a schema-first wire key.
String ackSchemaFirstDartFieldName(String key) {
  final words = key.split(RegExp(r'[_-]+')).where((word) => word.isNotEmpty);
  if (words.isEmpty) return '';

  String lowerInitial(String word) => word.replaceFirstMapped(
    RegExp(r'^[A-Z]+(?=[A-Z][a-z]|[^A-Za-z]|$)|^[A-Z]'),
    (match) => match[0]!.toLowerCase(),
  );

  final first = lowerInitial(words.first);
  final rest = words.skip(1).map((word) {
    final normalized = lowerInitial(word);
    return '${normalized[0].toUpperCase()}${normalized.substring(1)}';
  });
  return first + rest.join();
}

/// Dart getter name corresponding to a schema-first union's wire discriminator.
String ackSchemaFirstDiscriminatorName(String key) =>
    ackSchemaFirstDartFieldName(key.replaceFirst(RegExp(r'^@+'), ''));

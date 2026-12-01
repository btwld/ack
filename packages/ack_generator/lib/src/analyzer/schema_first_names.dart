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

final _wordBoundary = RegExp(
  r'[^A-Za-z0-9]+|(?<=[a-z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])(?![A-Z]s(?![a-z]))',
);

// The last alternative splits HTTPServer before Server while keeping a plural
// acronym such as URLs together.
Iterable<String> _words(String key) =>
    key.split(_wordBoundary).where((word) => word.isNotEmpty);

String _upperInitial(String word) =>
    '${word[0].toUpperCase()}${word.substring(1)}';

/// UpperCamelCase segment for a generated model name derived from a key.
String ackSchemaFirstTypeNameSegment(String key) =>
    _words(key).map(_upperInitial).join();

/// Dart field name for a schema-first wire key.
String ackSchemaFirstDartFieldName(String key) {
  final words = _words(key).map((word) => word.toLowerCase());
  if (words.isEmpty) return '';
  return words.first + words.skip(1).map(_upperInitial).join();
}

/// Dart getter name corresponding to a schema-first union's wire discriminator.
String ackSchemaFirstDiscriminatorName(String key) =>
    ackSchemaFirstDartFieldName(key);

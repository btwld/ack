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

final _nonAsciiLetter = RegExp(r'(?![A-Za-z])\p{L}', unicode: true);

/// Why a wire key cannot be converted to a schema-first Dart name.
String? ackSchemaFirstWireKeyProblem(String key) =>
    _nonAsciiLetter.hasMatch(key)
    ? 'contains non-ASCII letters. Use a class-first model with @AckKey to '
          'keep the wire key and choose its Dart name.'
    : null;

/// Records a wire key and reports when another key already maps to its name.
String? ackSchemaFirstFieldCollision(
  Map<String, String> wireKeysByFieldName,
  String dartName,
  String wireKey,
) {
  final previous = wireKeysByFieldName.putIfAbsent(dartName, () => wireKey);
  if (previous == wireKey) return null;
  return 'JSON keys "$previous" and "$wireKey" that both map to '
      'the Dart field "$dartName".';
}

final _wordBoundary = RegExp(
  r'[^A-Za-z0-9]+|(?<=[a-z0-9])(?=[A-Z])|'
  // Split HTTPServer and URLIsValid while keeping the plural s in URLs.
  r'(?<=[A-Z])(?=[A-Z][a-z])(?![A-HJ-Z]s(?![a-z]))',
);

Iterable<String> _words(String key) => key
    .split(_wordBoundary)
    .where((word) => word.isNotEmpty)
    .map((word) => word.toLowerCase());

String _upperInitial(String word) =>
    '${word[0].toUpperCase()}${word.substring(1)}';

/// UpperCamelCase segment for a generated model name derived from a key.
String ackSchemaFirstTypeNameSegment(String key) =>
    _words(key).map(_upperInitial).join();

/// Dart field name for a schema-first wire key.
String ackSchemaFirstDartFieldName(String key) {
  final words = _words(key);
  if (words.isEmpty) return '';
  return words.first + words.skip(1).map(_upperInitial).join();
}

/// Dart getter name corresponding to a schema-first union's wire discriminator.
String ackSchemaFirstDiscriminatorName(String key) =>
    ackSchemaFirstDartFieldName(key);

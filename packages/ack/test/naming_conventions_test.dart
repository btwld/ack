@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

/// Pins the naming rule in ARCHITECTURE.md: identifier values are
/// snake_case; field names in serialized maps are camelCase.
void main() {
  final sources = {
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File && file.path.endsWith('.dart'))
        file.path: file.readAsStringSync(),
  };

  test('built-in constraint keys are snake_case', () {
    final keys = <String, String>{};
    for (final MapEntry(key: path, value: source) in sources.entries) {
      for (final match in RegExp('constraintKey:').allMatches(source)) {
        // The value ends at the next named argument; a ternary may hold
        // several literals.
        final rest = source.substring(match.end);
        final end = rest.indexOf(RegExp(r'\b\w+:\s'));
        final expression = end < 0 ? rest : rest.substring(0, end);
        for (final literal in _literals(expression)) {
          keys[literal] = path;
        }
      }
    }

    expect(keys.length, greaterThan(35), reason: 'the scan found too few keys');
    for (final MapEntry(key: key, value: path) in keys.entries) {
      expect(_isSnakeCase(key), isTrue, reason: '$key in $path');
    }
  });

  test('diagnostic codes are snake_case', () {
    final codes = <String, String>{};
    for (final MapEntry(key: path, value: source) in sources.entries) {
      for (final match in RegExp(
        r"\b(?:code|warningCode):\s*'([^']+)'",
      ).allMatches(source)) {
        codes[match.group(1)!] = path;
      }
    }

    expect(
      codes.length,
      greaterThan(10),
      reason: 'the scan found too few codes',
    );
    for (final MapEntry(key: code, value: path) in codes.entries) {
      expect(_isSnakeCase(code), isTrue, reason: '$code in $path');
    }
  });

  test('serialized error fields are camelCase', () {
    const errorFiles = [
      'lib/src/constraints/constraint.dart',
      'lib/src/validation/schema_error.dart',
      'lib/src/json_schema/json_schema_import_error.dart',
      'lib/src/schema_model/ack_schema_model_warning.dart',
    ];
    final fields = <String>{};
    for (final path in errorFiles) {
      final source = sources[path];
      expect(source, isNotNull, reason: '$path moved; update this test');
      for (final match in RegExp(
        r"^\s*'(\w+)':",
        multiLine: true,
      ).allMatches(source!)) {
        fields.add(match.group(1)!);
      }
    }

    expect(fields, contains('constraintKey'));
    for (final field in fields) {
      expect(
        RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(field),
        isTrue,
        reason: field,
      );
    }
  });
}

/// The string literals in [expression], with interpolations removed.
Iterable<String> _literals(String expression) sync* {
  for (final match in RegExp("'([^']*)'").allMatches(expression)) {
    yield match.group(1)!;
  }
}

/// Whether [value] is lowercase snake_case once interpolations are removed.
///
/// An interpolated suffix such as `string_pattern_$name` leaves a trailing
/// underscore, which is allowed.
bool _isSnakeCase(String value) {
  final interpolation = RegExp(r'\$\{[^}]*\}|\$[A-Za-z_]\w*');
  final interpolated = interpolation.hasMatch(value);
  final stable = value.replaceAll(interpolation, '');
  final pattern = interpolated
      ? RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*_?$')
      : RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*$');
  return pattern.hasMatch(stable);
}

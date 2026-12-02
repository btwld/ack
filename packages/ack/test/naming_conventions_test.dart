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
        file.path: _withoutComments(file.readAsStringSync()),
  };

  test('built-in constraint keys are snake_case', () {
    final keys = _identifierValues(
      sources,
      argument: 'constraintKey',
      // Forwards another constraint's key, which this test checks at its source.
      forwards: {'inner.constraintKey'},
    );

    expect(keys.length, greaterThan(35), reason: 'the scan found too few keys');
    for (final MapEntry(key: key, value: path) in keys.entries) {
      expect(_isSnakeCase(key), isTrue, reason: '$key in $path');
    }
  });

  test('diagnostic codes are snake_case', () {
    final codes = {
      ..._identifierValues(
        sources,
        argument: 'code',
        forwards: {'code', 'warning.code', 'warningCode'},
      ),
      ..._identifierValues(
        sources,
        argument: 'warningCode',
        forwards: {'warningCode'},
      ),
    };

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
      'lib/src/validation/ack_exception.dart',
      'lib/src/validation/schema_error.dart',
      'lib/src/json_schema/json_schema_import_error.dart',
      'lib/src/schema_model/ack_schema_model_warning.dart',
    ];
    final fields = <String>{};
    for (final path in errorFiles) {
      final source = sources[path];
      expect(source, isNotNull, reason: '$path moved; update this test');
      // A map key opens an entry: after `{`, `,` or a collection `if (...)`.
      for (final match in RegExp(
        r'''(?:[{,]|\bif \([^)]*\))\s*(['"])([^'"]+)\1\s*:''',
      ).allMatches(source!)) {
        fields.add(match.group(2)!);
      }
    }

    expect(
      fields,
      containsAll(['constraintKey', 'propertyKey', 'validationError']),
    );
    for (final field in fields) {
      expect(
        RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(field),
        isTrue,
        reason: field,
      );
    }
  });
}

/// The identifier values passed as [argument] in [sources], keyed to a path.
///
/// Every occurrence must hold string literals or one of the [forwards]
/// expressions. Anything else fails, so a computed value cannot slip past.
Map<String, String> _identifierValues(
  Map<String, String> sources, {
  required String argument,
  required Set<String> forwards,
}) {
  final values = <String, String>{};
  for (final MapEntry(key: path, value: source) in sources.entries) {
    for (final match in RegExp('\\b$argument:\\s').allMatches(source)) {
      if (_insideString(source, match.start)) continue;
      // The value ends at the next named argument or closing parenthesis;
      // a ternary may hold several literals.
      final rest = source.substring(match.end);
      final end = rest.indexOf(RegExp(r'\b\w+:\s|\)\s*[;,]'));
      final expression = (end < 0 ? rest : rest.substring(0, end)).trim();
      final literals = [
        for (final literal in RegExp(
          r'''(['"])((?:(?!\1).)*)\1''',
        ).allMatches(expression))
          literal.group(2)!,
      ];
      final bare = expression.replaceAll(RegExp(r',$'), '').trim();
      if (literals.isEmpty) {
        expect(
          forwards,
          contains(bare),
          reason: 'unrecognized $argument value `$bare` in $path',
        );
      }
      for (final literal in literals) {
        values[literal] = path;
      }
    }
  }
  return values;
}

/// [source] with `//` comments removed, keeping string contents intact.
String _withoutComments(String source) => source
    .split('\n')
    .map((line) => line.trimLeft().startsWith('//') ? '' : line)
    .join('\n');

/// Whether [offset] in [source] falls inside a string literal on its line.
bool _insideString(String source, int offset) {
  final lineStart = source.lastIndexOf('\n', offset) + 1;
  final before = source.substring(lineStart, offset);
  var single = false;
  var double = false;
  for (final char in before.split('')) {
    if (char == "'" && !double) single = !single;
    if (char == '"' && !single) double = !double;
  }
  return single || double;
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

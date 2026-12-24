@TestOn('vm')
library;

import 'dart:io';

import 'package:ack/ack.dart';
import 'package:test/test.dart';

/// Pins the naming rule in ARCHITECTURE.md: identifier values are
/// snake_case; field names in serialized maps are camelCase. The same scan of
/// the library sources keeps one SDK constructor out of them.
void main() {
  final sources = {
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File && file.path.endsWith('.dart'))
        file.path: _withoutComments(file.readAsStringSync()),
  };

  test('built-in constraint keys are snake_case', () {
    final keys = _identifierValues(
      sources,
      name: 'constraintKey',
      // Forwards another constraint's key, which this test checks at its source.
      forwards: {'inner.constraintKey'},
    );

    expect(keys.length, greaterThan(35), reason: 'the scan found too few keys');
    for (final MapEntry(key: key, value: path) in keys.entries) {
      expect(_isSnakeCase(key), isTrue, reason: '$key in $path');
      if (key.contains(r'$')) {
        expect(
          _interpolatedKeys,
          contains(key),
          reason: 'unexpected interpolated key $key in $path',
        );
      }
    }
  });

  test('diagnostic codes are snake_case', () {
    final codes = {
      for (final name in ['code', 'warningCode'])
        ..._identifierValues(
          sources,
          name: name,
          forwards: {'code', 'warning.code', 'warningCode'},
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

  test('emitted errors use camelCase fields and snake_case identifiers', () {
    final maps = <Map<String, Object?>>[
      Ack.string().safeParse(1).getError().toMap(),
      Ack.string().minLength(5).safeParse('a').getError().toMap(),
      Ack.enumString(['open']).safeParse('opne').getError().toMap(),
      // A snake_case wire key stays in the payload, which the walk skips.
      Ack.object({'user_id': Ack.string()})
          .safeParse({'user_id': 1})
          .getError()
          .toMap(),
      Ack.string().refine((_) => false).safeParse('a').getError().toMap(),
      Ack.string()
          .transform<int>((_) => throw const FormatException('bad'))
          .safeParse('a')
          .getError()
          .toMap(),
      Ack.object({'a': Ack.string()})
          .safeEncode({'a': 'x', 'b': 1})
          .getError()
          .toMap(),
      Ack.fromJsonSchema({
        'enum': ['x'],
      }).safeParse('y').getError().toMap(),
      for (final warning in Ack.object({
        'x': Ack.any(),
      }).toSchemaModel().allWarnings)
        warning.toJson(),
    ];
    try {
      Ack.string().parse(1);
    } on AckException catch (exception) {
      maps.add(exception.toMap());
    }

    final trimWarnings = Ack.string()
        .trim()
        .minLength(4)
        .toSchemaModel()
        .allWarnings
        .map((warning) => warning.toJson())
        .toList();
    expect(
      trimWarnings,
      everyElement(contains('context')),
      reason: 'a schema-model warning with context serializes `context`',
    );
    maps.addAll(trimWarnings);

    final fields = <String>{};
    final identifiers = <String>{};
    void walk(Object? value) {
      if (value is Map) {
        for (final MapEntry(:key, value: child) in value.entries) {
          fields.add('$key');
          if ((key == 'constraintKey' || key == 'code') && child is String) {
            identifiers.add(child);
          }
          // User input keeps its own spelling.
          if (!_payloadFields.contains(key)) walk(child);
        }
      } else if (value is Iterable) {
        value.forEach(walk);
      }
    }

    maps.forEach(walk);

    expect(
      fields,
      containsAll([
        'constraintKey',
        'propertyKey',
        'validationError',
        'keywordLocation',
        'context',
      ]),
      reason: 'a sample error stopped producing an expected field',
    );
    for (final field in fields) {
      expect(
        RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(field),
        isTrue,
        reason: field,
      );
    }
    expect(
      identifiers,
      containsAll(['string_min_length', 'ack_any_json_boundary']),
    );
    for (final identifier in identifiers) {
      expect(_isSnakeCase(identifier), isTrue, reason: identifier);
    }

    try {
      Ack.fromJsonSchema({
        r'$schema': 'http://json-schema.org/draft-07/schema#',
        'dependencies': {
          'a': ['b'],
        },
      });
      fail('expected the Draft-7 dependencies import to fail');
    } on JsonSchemaImportException catch (exception) {
      for (final diagnostic in exception.diagnostics) {
        expect(_isSnakeCase(diagnostic.code), isTrue, reason: diagnostic.code);
      }
    }
  });

  // Compiled to JavaScript, the SDK's `Map.unmodifiable` builds a constant
  // map whose lookups all throw once a key is named `hasOwnProperty`.
  // `unmodifiableMapCopy` does what that constructor does on the VM.
  test('library sources never use Map.unmodifiable', () {
    expect(
      _mapUnmodifiableUses(
        _withoutComments('''
      final a = Map.unmodifiable(b);
      final c = Map<String, List<int>>.unmodifiable(d);
      final e = Map<
        String,
        int
      >.unmodifiable(f);
      final g = Map<String, int>.unmodifiableOf(h);
      final i = j.map(Map<String, int>.unmodifiable);
      final k = List<Map<String, int>>.unmodifiable(l);
      final m = Set<String>.unmodifiable(n);
      final o = UnmodifiableMapView<String, int>(p);
      final q = 'Map.unmodifiable(r)';
      // Map.unmodifiable(s)
      final t = u; // not Map.unmodifiable(v)
      final w = 'https://a.example'; final x = Map.unmodifiable(y);
    '''),
      ),
      [
        'final a = Map.unmodifiable(b);',
        'final c = Map<String, List<int>>.unmodifiable(d);',
        '>.unmodifiable(f);',
        'final g = Map<String, int>.unmodifiableOf(h);',
        'final i = j.map(Map<String, int>.unmodifiable);',
        "final w = 'https://a.example'; final x = Map.unmodifiable(y);",
      ],
    );
    expect(
      sources.values.where((source) => source.contains('unmodifiableMapCopy<')),
      isNotEmpty,
      reason: 'the scan did not see the sources that copy a map',
    );

    expect([
      for (final MapEntry(key: path, value: source) in sources.entries)
        for (final line in _mapUnmodifiableUses(source)) '$path: $line',
    ], isEmpty);
  });
}

/// The only constraint key built from a value: a user-named pattern.
const _interpolatedKeys = {r'string_pattern_$patternName'};

/// Serialized fields whose contents are user input, not Ack field names.
const _payloadFields = {'value', 'inputValue', 'stringValue'};

/// The identifier values given to [name] in [sources], keyed to a path.
///
/// Checks named arguments (`name: value`) and parameter defaults
/// (`name = value`). A value must be one string literal, one of the
/// [forwards], or a ternary whose results are each one of those. Anything
/// else fails, so a computed or transformed value cannot slip past.
Map<String, String> _identifierValues(
  Map<String, String> sources, {
  required String name,
  required Set<String> forwards,
}) {
  final values = <String, String>{};
  final literal = RegExp(r'''(['"])((?:(?!\1).)*)\1''');
  for (final MapEntry(key: path, value: source) in sources.entries) {
    for (final match in RegExp(
      '\\b$name(?::\\s|\\s*=(?![=>])\\s*)',
    ).allMatches(source)) {
      if (_insideString(source, match.start)) continue;
      // The value ends at the next named argument, the end of the argument
      // list or statement, or the end of a parameter default.
      final rest = source.substring(match.end);
      final end = rest.indexOf(RegExp(r'\b\w+:\s|\)\s*[;,{]|;|,\s*\n|\}'));
      var expression = (end < 0 ? rest : rest.substring(0, end))
          .trim()
          .replaceAll(RegExp(r',$'), '')
          .trim();
      // Drop closing parentheses that belong to the enclosing call.
      while (expression.endsWith(')') &&
          ')'.allMatches(expression).length >
              '('.allMatches(expression).length) {
        expression = expression.substring(0, expression.length - 1).trim();
      }
      // Mask literals, then check the expression, or each result of a
      // ternary: every one must be a single literal or a listed forward.
      final found = <String>[];
      final masked = expression.replaceAllMapped(literal, (match) {
        found.add(match.group(2)!);
        return '\u0000${found.length - 1}\u0000';
      });
      final question = masked.indexOf('?');
      final results = question < 0
          ? [masked]
          : masked.substring(question + 1).split(':');
      for (final result in results.map((result) => result.trim())) {
        final placeholder = RegExp(r'^\u0000(\d+)\u0000$').firstMatch(result);
        if (placeholder != null) {
          values[found[int.parse(placeholder.group(1)!)]] = path;
        } else {
          expect(
            forwards,
            contains(result),
            reason: 'unrecognized $name value `$expression` in $path',
          );
        }
      }
    }
  }
  return values;
}

/// The lines of [source] that name `Map.unmodifiable` or
/// `Map.unmodifiableOf`, with or without type arguments, called or torn off.
List<String> _mapUnmodifiableUses(String source) {
  final lines = <String>[];
  for (final match in RegExp(
    r'\.\s*unmodifiable(?:Of)?\b',
  ).allMatches(source)) {
    if (_insideString(source, match.start)) continue;
    // Step back over the type arguments, if any, to the name they follow.
    var end = match.start;
    while (end > 0 && source[end - 1].trim().isEmpty) {
      end--;
    }
    if (end > 0 && source[end - 1] == '>') {
      var depth = 0;
      do {
        end--;
        if (source[end] == '>') depth++;
        if (source[end] == '<') depth--;
      } while (depth > 0 && end > 0);
      while (end > 0 && source[end - 1].trim().isEmpty) {
        end--;
      }
    }
    if (end == 0) continue;
    final start = source.lastIndexOf(RegExp(r'[^\w$]'), end - 1) + 1;
    if (source.substring(start, end) != 'Map') continue;

    final lineStart = source.lastIndexOf('\n', match.start) + 1;
    final lineEnd = source.indexOf('\n', match.start);
    lines.add(
      source.substring(lineStart, lineEnd < 0 ? source.length : lineEnd).trim(),
    );
  }
  return lines;
}

/// [source] without its `//` comments, whether one takes a whole line or
/// follows code. A `//` inside a string literal, as in a URL, is not a comment
/// and stays.
String _withoutComments(String source) =>
    source.split('\n').map(_withoutComment).join('\n');

String _withoutComment(String line) {
  for (var at = line.indexOf('//'); at >= 0; at = line.indexOf('//', at + 1)) {
    if (!_insideString(line, at)) return line.substring(0, at);
  }
  return line;
}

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

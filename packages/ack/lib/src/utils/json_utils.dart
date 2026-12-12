import 'dart:convert';

import 'collection_utils.dart';

String prettyJson(Object? json) {
  const encoder = JsonEncoder.withIndent('  ');
  try {
    return encoder.convert(json);
  } catch (error) {
    if (error is! JsonUnsupportedObjectError && error is! StackOverflowError) {
      rethrow;
    }
    return encoder.convert(
      _jsonDiagnosticValue(json, Set<Object>.identity(), 0),
    );
  }
}

Object? _jsonDiagnosticValue(Object? value, Set<Object> active, int depth) {
  if (value == null || value is String || value is bool) return value;
  if (value is num && value.isFinite) return value;

  if (value is! List && value is! Map) return _diagnosticString(value);
  if (depth == maxInputCollectionDepth) return '[depth limit]';
  if (!active.add(value)) return '[cycle]';

  try {
    if (value is List) {
      return [
        for (final item in value) _jsonDiagnosticValue(item, active, depth + 1),
      ];
    }
    final map = value as Map;
    if (map.keys.any((key) => key is! String)) return _diagnosticString(map);
    return <String, Object?>{
      for (final entry in map.entries)
        entry.key as String: _jsonDiagnosticValue(
          entry.value,
          active,
          depth + 1,
        ),
    };
  } finally {
    active.remove(value);
  }
}

String _diagnosticString(Object value) {
  try {
    return value.toString();
  } catch (_) {
    return '[${value.runtimeType}]';
  }
}

/// Escapes a single RFC 6901 JSON Pointer reference token.
String escapeJsonPointerToken(String token) {
  if (!token.contains('~') && !token.contains('/')) return token;
  return token.replaceAll('~', '~0').replaceAll('/', '~1');
}

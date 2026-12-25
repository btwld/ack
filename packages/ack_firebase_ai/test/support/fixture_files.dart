import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// A committed fixture directory with a `manifest.json` and one JSON file per
/// generated case.
final class FixtureDirectory {
  FixtureDirectory(String name)
    : _directory = Directory('${_findPackageRoot().path}/test/fixtures/$name');

  final Directory _directory;

  late final Map<String, Object?> manifest = _readJsonObject('manifest.json');

  Set<String> get fileNames => {
    for (final file in _directory.listSync()) file.uri.pathSegments.last,
  };

  Map<String, Object?> jsonSchemaFor(String id) => _readJsonObject('$id.json');

  Map<String, Object?> _readJsonObject(String fileName) {
    final file = File('${_directory.path}/$fileName');
    if (!file.existsSync()) {
      fail(
        'Missing fixture file ${file.path}. Run '
        'dart run tool/generate_firebase_ai_response_json_schema_fixtures.dart '
        'from packages/ack_firebase_ai.',
      );
    }
    return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  }
}

/// Expects [actual] to equal the [fixture] both in memory and after encoding.
///
/// The encoded comparison rejects values that compare equal to JSON values but
/// cannot be sent, such as a lazy iterable in place of a list.
void expectMatchesFixture(
  Map<String, Object?> actual,
  Map<String, Object?> fixture,
) {
  expect(actual, fixture);
  expect(jsonDecode(jsonEncode(actual)), fixture);
}

/// Maps each feature to the sorted IDs of the cases that declare it.
Map<String, List<String>> featureCoverage(
  Iterable<({String id, List<String> features})> cases,
) {
  final coverage = <String, List<String>>{};
  for (final (:id, :features) in cases) {
    for (final feature in features) {
      coverage.putIfAbsent(feature, () => []).add(id);
    }
  }
  for (final ids in coverage.values) {
    ids.sort();
  }
  return coverage;
}

Directory _findPackageRoot() {
  var current = Directory.current.absolute;
  while (true) {
    for (final candidate in [
      current,
      Directory('${current.path}/packages/ack_firebase_ai'),
    ]) {
      final pubspec = File('${candidate.path}/pubspec.yaml');
      if (pubspec.existsSync() &&
          pubspec.readAsStringSync().contains('name: ack_firebase_ai')) {
        return candidate;
      }
    }

    final parent = current.parent;
    if (parent.path == current.path) {
      fail(
        'Could not find packages/ack_firebase_ai from ${Directory.current}.',
      );
    }
    current = parent;
  }
}

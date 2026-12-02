@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

final _packageConfig = File('../../.dart_tool/package_config.json').absolute;

File _copyFixture(String name) {
  final temporary = Directory.systemTemp.createTempSync('ack-import-api-');
  addTearDown(() => temporary.deleteSync(recursive: true));
  return File('test/fixtures/public_api/$name.dart.txt')
      .copySync('${temporary.path}/consumer.dart');
}

Future<ProcessResult> _compileFixture(String name) {
  final source = _copyFixture(name);
  return Process.run(Platform.resolvedExecutable, [
    'compile',
    'kernel',
    '--packages=${_packageConfig.path}',
    '-o',
    '${source.parent.path}/consumer.dill',
    source.path,
  ]);
}

Future<ProcessResult> _analyzeFixture(String name) {
  final source = _copyFixture(name);
  // Analyze outside Ack and keep workspace package URIs valid in the fixture.
  final config =
      jsonDecode(_packageConfig.readAsStringSync()) as Map<String, Object?>;
  final packages = (config['packages'] as List<Object?>)
      .cast<Map<String, Object?>>();
  for (final package in packages) {
    package['rootUri'] = _packageConfig.uri
        .resolve(package['rootUri'] as String)
        .toString();
  }
  File('${source.parent.path}/.dart_tool/package_config.json')
    ..createSync(recursive: true)
    ..writeAsStringSync(jsonEncode(config));

  return Process.run(Platform.resolvedExecutable, [
    'analyze',
    '--format=machine',
    source.path,
  ], workingDirectory: source.parent.path);
}

void main() {
  test('safeEncode requires the schema runtime type', () async {
    final result = await _compileFixture('safe_encode_runtime_type');
    expect(result.exitCode, isNot(0));
    expect(
      result.stderr,
      contains("can't be assigned to the parameter type 'String?'"),
    );
  });

  test('the legacy validation namespace and metadata are removed', () async {
    final result = await _compileFixture('validation_namespace_removed');
    expect(result.exitCode, isNot(0));
    expect(
      result.stderr,
      contains("Couldn't find constructor 'Validate.minLength'"),
    );
    expect(result.stderr, contains("Couldn't find constructor 'Validate'"));
    for (final name in ['kind', 'value']) {
      expect(result.stderr, contains("The getter '$name' isn't defined"));
    }
  });

  test(
    'schema switches need a fallback for the hidden imported schema',
    () async {
      final result = await _compileFixture('schema_switch_requires_fallback');
      expect(result.exitCode, isNot(0));
      expect(result.stderr, contains('not exhaustively matched'));
    },
  );

  test('both annotation entry points hide the rule base type', () async {
    final result = await _compileFixture('rule_base_hidden');
    expect(result.exitCode, isNot(0));
    expect(
      RegExp("'AckRule' isn't a type").allMatches(result.stderr as String),
      hasLength(2),
      reason: result.stderr as String,
    );
  });

  test('consumers cannot implement SchemaContext', () async {
    final result = await _compileFixture('context_implementation_rejected');
    expect(result.exitCode, isNot(0));
    expect(result.stderr, contains("can't be implemented outside"));
  });

  test('context path plumbing is hidden from clients', () async {
    final result = await _compileFixture('transparent_context_hidden');
    expect(result.exitCode, isNot(0));
    expect(
      RegExp("No named parameter with the name 'omitPathSegment'")
          .allMatches(result.stderr as String),
      hasLength(2),
    );
    expect(
      result.stderr,
      contains("The getter 'omitPathSegment' isn't defined"),
    );
    expect(result.stderr, contains("The getter 'isTransparent' isn't defined"));
    expect(
      result.stderr,
      contains("Member not found: 'SchemaContext.transparent'"),
    );
  });

  test('schema model rendering helpers are private', () async {
    final result = await _compileFixture('schema_model_rendering_hidden');
    expect(result.exitCode, isNot(0));
    for (final name in ['finishTypeJson', 'finishCompositionJson']) {
      expect(result.stderr, contains("The method '$name' isn't defined"));
    }
  });

  test('consumer code gets diagnostics for internal helpers', () async {
    final result = await _analyzeFixture('internal_helpers');
    final diagnostics = const LineSplitter().convert(result.stdout as String);
    expect(result.exitCode, isNot(0), reason: result.stderr as String);
    expect(
      diagnostics,
      unorderedEquals([
        for (final name in [
          'withJsonSchemaKeywords',
          'createChild',
          // Calls through StringSchema reach the mixin declarations.
          'withConstraint',
          'withConstraints',
          // Calls through AckSchema reach the base declarations.
          'withConstraint',
          'withConstraints',
        ])
          allOf(
            contains('|INVALID_USE_OF_INTERNAL_MEMBER|'),
            contains("'$name'"),
          ),
      ]),
    );
  });

  test('the URI rule is the only public name for URI validation', () async {
    final result = await _compileFixture('uri_aliases_removed');
    expect(result.exitCode, isNot(0));
    expect(result.stderr, contains("The method 'url' isn't defined"));
    final diagnostics = result.stderr as String;
    expect(
      RegExp("Couldn't find constructor 'IsUrl'").allMatches(diagnostics),
      hasLength(2),
    );
  });

  test('list schemas expose a single name for each length rule', () async {
    final result = await _compileFixture('list_rule_aliases_removed');
    expect(result.exitCode, isNot(0));
    for (final name in ['minLength', 'maxLength', 'exactLength', 'nonEmpty']) {
      expect(result.stderr, contains("The method '$name' isn't defined"));
    }
  });

  test(
    'public barrel does not expose the removed top-level importer',
    () async {
      final result = await _compileFixture(
        'json_schema_import_function_hidden',
      );
      expect(result.exitCode, isNot(0));
      expect(result.stderr, contains('importJsonSchema'));
    },
  );

  test('public barrel does not expose the imported runtime type', () async {
    final result = await _compileFixture('imported_runtime_hidden');
    expect(result.exitCode, isNot(0));
    expect(result.stderr, contains("'ImportedJsonSchema' isn't a type"));
  });

  test(
    'public barrel does not add a redundant JSON Schema value type',
    () async {
      final result = await _compileFixture('json_schema_value_type_absent');
      expect(result.exitCode, isNot(0));
      expect(result.stderr, contains("'JsonSchema' isn't a type"));
    },
  );
}

// A `dart:core` name never becomes a typed model. A validated value model
// keeps it, unless it is one of the names that get the `Model` suffix.
import 'dart:convert';

import 'package:ack_generator/ack_generator.dart';
import 'package:ack_generator/src/builder.dart';
import 'package:ack_generator/src/json_schema/dart_core_names.dart';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:test/test.dart';

import '../test_utils/isolate_sources.dart';

final _uri = Uri.parse('package:test_pkg/model.schema.json');

const _object = {
  'type': 'object',
  'properties': {
    'code': {'type': 'integer'},
  },
};

/// Models named `Exception` and `Error`, as API schemas often have them.
const _coreNamed = {
  r'$defs': {'Exception': _object, 'Error': _object},
};

/// [model] with an inline object under [property], which typed output would
/// hoist to a model named after both.
Map<String, Object?> _hoisting(String model, String property) => {
  r'$defs': {
    model: {
      'type': 'object',
      'properties': {property: _object},
    },
  },
};

AckJsonSchemaLibrary _generate(
  Object? document, {
  AckJsonSchemaModelMode modelMode = AckJsonSchemaModelMode.auto,
}) => generateAckSchemaLibrary(
  document: document,
  documentUri: _uri,
  partStem: 'model.schema',
  options: AckJsonSchemaLibraryOptions(modelMode: modelMode),
);

/// The schema variable of the value model [name].
String _variable(String name) =>
    '${name[0].toLowerCase()}${name.substring(1)}Schema';

Matcher _diagnostic(String pointer, String message) =>
    isA<AckJsonSchemaDiagnostic>()
        .having((d) => d.pointer, 'pointer', pointer)
        .having((d) => d.message, 'message', contains(message));

void main() {
  test('the shared name sets match the dart:core exports', () async {
    final exported = await resolveSource('library names;', (resolver) async {
      final core = await resolver.findLibraryByName('dart.core');
      return core!.exportNamespace.definedNames2.keys.toSet();
    });
    expect(exported, containsAll(['Error', 'Exception', 'StateError']));
    expect(exported, containsAll(renamedCoreNames));
    // A name from another SDK version may stay listed. One that this SDK
    // exports and the set lacks would fail a build in auto mode.
    final missing = exported.difference(dartCoreNames).toList()..sort();
    expect(missing, isEmpty, reason: 'Add them to dartCoreNames.');
  });

  // A name that moves into or out of this set renames a class and a schema
  // variable that callers refer to, or leaves a class that changes what the
  // generated library means.
  test('the renamed names are the ones that were always renamed', () {
    expect(renamedCoreNames, {
      'Comparable',
      'DateTime',
      'Duration',
      'Enum',
      'Function',
      'Future',
      'Iterable',
      'Iterator',
      'List',
      'Map',
      'MapEntry',
      'Never',
      'Null',
      'Object',
      'Record',
      'RegExp',
      'Set',
      'String',
      'Symbol',
      'Type',
      'Uri',
    });
  });

  group('a definition named after a dart:core type', () {
    test('uses validated value models in auto mode', () {
      final library = _generate(_coreNamed);
      expect(library.outputKind, AckJsonSchemaOutputKind.validated);
      expect(library.fallbackDiagnostics, [
        _diagnostic(
          r'#/$defs/Exception',
          'Model name "Exception" shadows a dart:core type.',
        ),
        _diagnostic(
          r'#/$defs/Error',
          'Model name "Error" shadows a dart:core type.',
        ),
      ]);
    });

    // Callers refer to the class and to the schema variable.
    for (final mode in AckJsonSchemaModelMode.values) {
      for (final (description, root) in [
        ('without a root schema', const <String, Object?>{}),
        ('with a root schema', const {'type': 'object'}),
      ]) {
        test('keeps its name in ${mode.name} mode $description', () {
          final names = dartCoreNames
              .difference(renamedCoreNames)
              .where((name) => name.startsWith(RegExp('[A-Z]')));
          expect(names, containsAll(['Error', 'Exception', 'Stream']));
          final library = _generate({
            ...root,
            r'$defs': {for (final name in names) name: _object},
          }, modelMode: mode);
          expect(library.outputKind, AckJsonSchemaOutputKind.validated);
          for (final name in names) {
            expect(library.source, contains('final class $name {'));
            expect(library.source, contains('final ${_variable(name)} = '));
            expect(library.source, isNot(contains('${name}Model')));
          }
        });
      }

      test('gets the Model suffix in ${mode.name} mode if it is listed', () {
        final library = _generate({
          r'$defs': {for (final name in renamedCoreNames) name: _object},
        }, modelMode: mode);
        expect(library.outputKind, AckJsonSchemaOutputKind.validated);
        for (final name in renamedCoreNames) {
          expect(library.source, contains('final class ${name}Model {'));
          expect(
            library.source,
            contains('final ${_variable('${name}Model')} = '),
          );
          expect(library.source, isNot(contains('final class $name {')));
        }
      });
    }

    test('reports a listed name as the reason for value models', () {
      final library = _generate({
        r'$defs': {'Duration': _object},
      });
      expect(library.fallbackDiagnostics, [
        _diagnostic(
          r'#/$defs/Duration',
          'Model name "Duration" shadows a dart:core type.',
        ),
      ]);
    });

    test('keeps the name that a lower-case or hyphenated key produces', () {
      final library = _generate({
        r'$defs': {'error': _object, 'stack-trace': _object},
      });
      for (final name in ['Error', 'StackTrace']) {
        expect(library.source, contains('final class $name {'));
        expect(library.source, contains('final ${_variable(name)} = '));
      }
    });
  });

  group('an inline object hoisted to a dart:core name', () {
    for (final (model, property, hoisted) in [
      ('State', 'error', 'StateError'),
      ('Stack', 'trace', 'StackTrace'),
      ('Format', 'exception', 'FormatException'),
    ]) {
      test('$hoisted uses validated value models in auto mode', () {
        final library = _generate(_hoisting(model, property));
        expect(library.outputKind, AckJsonSchemaOutputKind.validated);
        expect(library.fallbackDiagnostics, [
          _diagnostic(
            '#/\$defs/$model/properties/$property',
            'The generated model name "$hoisted" for this inline object '
                'shadows a dart:core type.',
          ),
        ]);
        expect(library.source, contains('final class $model {'));
        expect(library.source, isNot(contains(hoisted)));
      });
    }

    test('keeps its typed model under any other name', () {
      final library = _generate(_hoisting('State', 'detail'));
      expect(library.outputKind, AckJsonSchemaOutputKind.typed);
      expect(library.source, contains("@ack.Schemable(name: 'StateDetail')"));
    });
  });

  // A library of schemas alone declares no class, so a name conflicts with
  // nothing. Only the names that a value model renames select value models.
  group('a library without model parts', () {
    AckJsonSchemaLibrary schemaOnly(Object? document) =>
        generateAckSchemaLibrary(
          document: document,
          documentUri: _uri,
          partStem: 'model.schema',
          includeParts: false,
        );

    test('keeps the typed schemas of a dart:core name', () {
      final named = schemaOnly(_coreNamed);
      expect(named.outputKind, AckJsonSchemaOutputKind.schemaOnly);
      expect(named.fallbackDiagnostics, isEmpty);
      expect(named.source, contains('final errorSchema = ack.Ack.object('));

      final hoisted = schemaOnly(_hoisting('State', 'error'));
      expect(hoisted.outputKind, AckJsonSchemaOutputKind.schemaOnly);
      expect(
        hoisted.source,
        contains('final stateErrorSchema = ack.Ack.object('),
      );
    });

    test('uses value models for a name that a value model renames', () {
      final library = schemaOnly({
        r'$defs': {'Duration': _object},
      });
      expect(library.outputKind, AckJsonSchemaOutputKind.validated);
      expect(library.fallbackDiagnostics, [
        _diagnostic(
          r'#/$defs/Duration',
          'Model name "Duration" shadows a dart:core type.',
        ),
      ]);
      expect(library.source, contains('final class DurationModel {'));
    });
  });

  group('the JSON Schema and model builders together', () {
    for (final (name, document, classes) in [
      (
        'definitions named Exception and Error',
        _coreNamed,
        ['Exception', 'Error'],
      ),
      (
        'an inline object hoisted to StateError',
        _hoisting('State', 'error'),
        ['State'],
      ),
    ]) {
      for (final mode in AckJsonSchemaModelMode.values) {
        test('build $name in ${mode.name} mode', () async {
          final errors = <String>[];
          final readerWriter = await createTestReaderWriter();
          final result = await testBuilders(
            [
              ackJsonSchemaBuilder(BuilderOptions({'model_mode': mode.name})),
              ackModelBuilder(BuilderOptions.empty),
            ],
            {'test_pkg|lib/model.schema.json': jsonEncode(document)},
            readerWriter: readerWriter,
            flattenOutput: true,
            onLog: (log) {
              if (log.level.name == 'SEVERE') errors.add(log.message);
            },
          );
          expect(errors, isEmpty);
          expect(result.succeeded, isTrue);

          final source = readerWriter.testing.readString(
            AssetId('test_pkg', 'lib/model.schema.dart'),
          );
          // Validated value models need no generated part.
          expect(source, isNot(contains("part '")));
          expect(
            RegExp(
              r'^final class (\w+) ',
              multiLine: true,
            ).allMatches(source).map((match) => match[1]),
            classes,
          );
        });
      }
    }
  });
}

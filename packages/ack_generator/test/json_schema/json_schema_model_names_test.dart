// Generated models never take the name of a `dart:core` declaration.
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

Matcher _diagnostic(String pointer, String message) =>
    isA<AckJsonSchemaDiagnostic>()
        .having((d) => d.pointer, 'pointer', pointer)
        .having((d) => d.message, 'message', contains(message));

void main() {
  test('the shared name set covers every dart:core export', () async {
    final exported = await resolveSource('library names;', (resolver) async {
      final core = await resolver.findLibraryByName('dart.core');
      return core!.exportNamespace.definedNames2.keys.toSet();
    });
    expect(exported, containsAll(['Error', 'Exception', 'StateError']));
    // A name from another SDK version may stay listed. One that this SDK
    // exports and the set lacks would fail a build or shadow the SDK type.
    final missing = exported.difference(dartCoreNames).toList()..sort();
    expect(missing, isEmpty, reason: 'Add them to dartCoreNames.');
  });

  group('a definition named after a dart:core type', () {
    test('uses renamed validated value models in auto mode', () {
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
      expect(library.source, contains('final class ExceptionModel {'));
      expect(library.source, contains('final class ErrorModel {'));
      expect(library.source, isNot(contains('final class Exception {')));
      expect(library.source, isNot(contains('final class Error {')));
    });

    test('is renamed in validated mode', () {
      final library = _generate(
        _coreNamed,
        modelMode: AckJsonSchemaModelMode.validated,
      );
      expect(library.fallbackDiagnostics, isEmpty);
      expect(library.source, contains('final class ExceptionModel {'));
      expect(library.source, contains('final class ErrorModel {'));
      expect(library.source, isNot(contains('final class Exception {')));
      expect(library.source, isNot(contains('final class Error {')));
    });

    test('keeps the rename of a long-reserved name', () {
      for (final mode in AckJsonSchemaModelMode.values) {
        final library = _generate({
          r'$defs': {'Duration': _object},
        }, modelMode: mode);
        expect(library.outputKind, AckJsonSchemaOutputKind.validated);
        expect(library.source, contains('final class DurationModel {'));
        expect(library.source, isNot(contains('final class Duration {')));
      }
      expect(
        _generate({
          r'$defs': {'Duration': _object},
        }).fallbackDiagnostics,
        [
          _diagnostic(
            r'#/$defs/Duration',
            'Model name "Duration" shadows a dart:core type.',
          ),
        ],
      );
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

  group('the JSON Schema and model builders together', () {
    for (final MapEntry(key: name, value: document) in {
      'definitions named Exception and Error': _coreNamed,
      'an inline object hoisted to StateError': _hoisting('State', 'error'),
    }.entries) {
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
          for (final coreName in ['Exception', 'Error', 'StateError']) {
            expect(source, isNot(contains('final class $coreName {')));
          }
        });
      }
    }
  });
}

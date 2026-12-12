import 'dart:convert';
import 'dart:io';

import 'package:ack/ack.dart';
import 'package:ack_generator/ack_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  final standard = Uri.parse('https://json-schema.org/draft/2020-12/schema');
  final draft7 = Uri.parse('http://json-schema.org/draft-07/schema');
  final alias = Uri.parse('https://example.test/meta.json');
  Map<String, Object?> meta(Uri id) => {
    r'$id': id.toString(),
    r'$schema': standard.toString(),
    r'$vocabulary': {'https://json-schema.org/draft/2020-12/vocab/core': true},
  };

  for (final mode in AckJsonSchemaModelMode.values) {
    test('$mode preserves false and checks definitions without allOf', () {
      final uri = Uri.parse('https://example.test/input.json');
      for (final key in [standard, alias]) {
        final documents = {key: meta(standard)};
        AckJsonSchemaLibrary generate(Object input) => generateAckSchemaLibrary(
          document: input,
          documentUri: uri,
          partStem: 'input',
          documents: documents,
          options: AckJsonSchemaLibraryOptions(modelMode: mode),
        );
        for (final boolean in [false, true]) {
          final result = generate(boolean);
          final schema = Ack.fromJsonSchema(
            result.effectiveDocument,
            baseUri: uri,
            documents: documents,
          );
          expect(schema.safeParse(42).isOk, boolean);
        }
        expect(
          () => generate({
            r'$defs': {
              'Valid': true,
              'Broken': {r'$ref': 'missing.json'},
            },
          }),
          throwsA(
            isA<AckJsonSchemaGenerationException>().having(
              (error) => error.diagnostics.single.pointer,
              'source pointer',
              r'#/$defs/Broken/$ref',
            ),
          ),
        );
      }
    });
  }

  for (final (name, dialect, retrievalUri, resource, declared) in [
    ('standard retrieval URI', standard, standard, meta(standard), true),
    ('aliased standard resource', standard, alias, meta(standard), true),
    (
      'aliased dynamic-key resource',
      standard,
      alias,
      <dynamic, dynamic>{...meta(standard)},
      true,
    ),
    (
      'aliased object-key resource',
      standard,
      alias,
      <Object?, Object?>{...meta(standard)},
      true,
    ),
    (
      'bundled dynamic-key resource',
      standard,
      alias,
      {
        r'$defs': {
          'Meta': <dynamic, dynamic>{...meta(standard)},
        },
      },
      true,
    ),
    (
      'dynamic-key bundle',
      standard,
      alias,
      <dynamic, dynamic>{
        r'$defs': <dynamic, dynamic>{'Meta': meta(standard)},
      },
      true,
    ),
    ('implicit standard dialect', standard, standard, meta(standard), false),
    ('Draft-7 resource ID', draft7, alias, meta(draft7), true),
    (
      'bundled standard resource',
      standard,
      alias,
      {
        r'$defs': {'Meta': meta(standard)},
      },
      true,
    ),
    (
      'relative standard resource ID',
      standard,
      Uri.parse('https://json-schema.org/draft/2020-12/bundle'),
      {
        r'$defs': {
          'Meta': {...meta(standard), r'$id': 'schema'},
        },
      },
      true,
    ),
  ]) {
    test('supplied vocabularies override $name', () {
      final documentUri = Uri.parse('https://example.test/model.schema.json');
      final document = <String, Object?>{
        if (declared) r'$schema': dialect.toString(),
        r'$defs': {
          'Model': {
            'type': 'object',
            'properties': {
              'name': {'type': 'string'},
            },
            'required': ['name'],
          },
        },
      };
      final documents = <Uri, Object>{retrievalUri: resource};
      final oracle = Ack.fromJsonSchema(
        {r'$ref': documentUri.replace(fragment: r'/$defs/Model').toString()},
        documents: {...documents, documentUri: document},
      );
      for (final value in [
        42,
        null,
        {'name': 42},
      ]) {
        expect(oracle.safeParse(value).isOk, isTrue);
      }
      final library = generateAckSchemaLibrary(
        document: document,
        documentUri: documentUri,
        partStem: 'model.schema',
        documents: documents,
        includeParts: false,
      );
      expect(library.source, contains('Ack.fromJsonSchema'));
      expect(library.source, contains('final class Model'));
    });
  }

  test('generated validator agrees with an aliased dynamic-key dialect', () async {
    final documentUri = Uri.parse('https://example.test/model.schema.json');
    final document = <String, Object?>{
      r'$schema': standard.toString(),
      r'$defs': {
        'Model': {
          'type': 'object',
          'properties': {
            'name': {'type': 'string'},
          },
          'required': ['name'],
        },
      },
    };
    final documents = <Uri, Object>{
      alias: <dynamic, dynamic>{...meta(standard)},
    };
    final oracle = Ack.fromJsonSchema(
      {r'$ref': documentUri.replace(fragment: r'/$defs/Model').toString()},
      documents: {...documents, documentUri: document},
    );
    final values = <Object?>[
      null,
      42,
      {'name': 42},
      <String, Object?>{},
      {'name': 'ok'},
    ];
    final expected = [for (final value in values) oracle.safeParse(value).isOk];
    expect(expected, everyElement(isTrue));
    final library = generateAckSchemaLibrary(
      document: document,
      documentUri: documentUri,
      partStem: 'model.schema',
      documents: documents,
      includeParts: false,
    );
    final temporary = await Directory.systemTemp.createTemp('ack_dialect_');
    addTearDown(() => temporary.delete(recursive: true));
    final generated = File(p.join(temporary.path, 'model.dart'));
    await generated.writeAsString(library.source);
    final probe = File(p.join(temporary.path, 'probe.dart'));
    await probe.writeAsString('''
import 'dart:convert';
import 'model.dart';

void main() {
  final values = jsonDecode('${jsonEncode(values)}') as List;
  print(jsonEncode([
    for (final value in values) modelSchema.safeParse(value).isOk,
  ]));
}
''');
    var repository = Directory.current;
    while (!File(p.join(repository.path, '.dart_tool', 'package_config.json'))
        .existsSync()) {
      repository = repository.parent;
    }
    final result = await Process.run(Platform.resolvedExecutable, [
      '--packages=${p.join(repository.path, '.dart_tool', 'package_config.json')}',
      probe.path,
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    expect(jsonDecode(result.stdout as String), expected);
  });

  for (final bundled in [true, false]) {
    final location = bundled ? 'bundled' : 'nested';
    test('ignores inactive type assertions in a $location dialect', () {
      final uri = Uri.parse('https://example.test/input.json');
      final document = {
        r'$defs': {
          if (bundled) 'Meta': meta(standard),
          'Value': {if (!bundled) r'$schema': alias.toString(), 'type': 42},
        },
      };
      final documents = <Uri, Object>{if (!bundled) alias: meta(alias)};
      final oracle = Ack.fromJsonSchema(
        {r'$ref': uri.replace(fragment: r'/$defs/Value').toString()},
        documents: {...documents, uri: document},
      );
      expect(oracle.safeParse('ok').isOk, isTrue);
      for (final mode in AckJsonSchemaModelMode.values) {
        final library = generateAckSchemaLibrary(
          document: document,
          documentUri: uri,
          documents: documents,
          partStem: 'input',
          options: AckJsonSchemaLibraryOptions(modelMode: mode),
        );
        expect(library.outputKind, AckJsonSchemaOutputKind.validated);
        if (mode == AckJsonSchemaModelMode.auto) {
          expect(
            library.fallbackDiagnostics.single.pointer,
            bundled ? '#' : r'#/$defs/Value/$schema',
          );
        } else {
          expect(library.fallbackDiagnostics, isEmpty);
        }
      }
    });
  }

  test('IDs in examples are data, even in supplied documents', () {
    final example = {r'$id': standard.toString()};
    final library = generateAckSchemaLibrary(
      document: {
        r'$defs': {
          'Model': {
            'type': 'string',
            'examples': [example],
          },
        },
      },
      documentUri: Uri.parse('https://example.test/model.schema.json'),
      partStem: 'model.schema',
      documents: {
        alias: {'default': example},
      },
    );
    expect(library.outputKind, AckJsonSchemaOutputKind.typed);
  });

  test('unrelated custom vocabularies retain standard typed models', () {
    final document = <String, Object?>{
      r'$schema': standard.toString(),
      r'$defs': {
        'Model': {'type': 'string'},
      },
    };
    final library = generateAckSchemaLibrary(
      document: document,
      documentUri: Uri.parse('https://example.test/model.schema.json'),
      partStem: 'model.schema',
      documents: {alias: meta(alias)},
      includeParts: false,
    );
    expect(library.source, contains('Ack.string()'));
    expect(library.source, isNot(contains('Ack.fromJsonSchema')));
  });
}

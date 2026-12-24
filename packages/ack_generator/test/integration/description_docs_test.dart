// Descriptions copied into the doc comments of generated models.
import 'dart:convert';

import 'package:ack_generator/src/builder.dart';
import 'package:ack_generator/src/utils/string_literal.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:test/test.dart';

import '../test_utils/isolate_sources.dart';

/// Dart code that a description must never turn into a declaration.
const _payload = 'final Object? injected = (() => 1)();';

/// Builds a schema-first model whose root and field carry [description].
Future<String> _schemaFirstPart(String description) async {
  final literal = dartStringLiteral(description);
  final readerWriter = await createTestReaderWriter();
  final result = await testBuilder(
    ackModelBuilder(BuilderOptions.empty),
    {
      'test_pkg|lib/memo.dart':
          '''
import 'package:ack/ack.dart';

part 'memo.g.dart';

@Schemable()
final memoSchema = Ack.object({
  'body': Ack.string().describe($literal),
}).describe($literal);
''',
    },
    generateFor: const {'test_pkg|lib/memo.dart'},
    readerWriter: readerWriter,
    flattenOutput: true,
  );
  expect(result.succeeded, isTrue);
  return readerWriter.testing.readString(
    AssetId('test_pkg', 'lib/memo.g.dart'),
  );
}

/// Builds a JSON Schema document whose model and property carry
/// [description], through both builders, as a real build does.
Future<String> _jsonSchemaPart(String description) async {
  final readerWriter = await createTestReaderWriter();
  final result = await testBuilders(
    [
      ackJsonSchemaBuilder(BuilderOptions.empty),
      ackModelBuilder(BuilderOptions.empty),
    ],
    {
      'test_pkg|lib/memo.schema.json': jsonEncode({
        r'$defs': {
          'Memo': {
            'type': 'object',
            'description': description,
            'properties': {
              'body': {'type': 'string', 'description': description},
            },
            'required': ['body'],
          },
        },
      }),
    },
    readerWriter: readerWriter,
    flattenOutput: true,
  );
  expect(result.succeeded, isTrue);
  return readerWriter.testing.readString(
    AssetId('test_pkg', 'lib/memo.schema.g.dart'),
  );
}

final class _DeclaredNames extends RecursiveAstVisitor<void> {
  final values = <String>{};

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    values.add(node.name.lexeme);
    super.visitVariableDeclaration(node);
  }
}

/// The doc-comment lines of [source] that mention the description.
List<String> _descriptionDocs(String source) {
  final parsed = parseString(content: source, throwIfDiagnostics: false);
  expect(parsed.errors, isEmpty, reason: source);

  final declared = _DeclaredNames();
  parsed.unit.accept(declared);
  expect(declared.values, isNot(contains('injected')), reason: source);

  // Line feeds are the generator's own. Of the control characters a
  // description can hold, only a tab may reach the generated file.
  expect(source, isNot(contains(RegExp(r'[\x00-\x08\x0b-\x1f\x7f]'))));

  final lines = [
    for (final line in source.split('\n'))
      if (line.contains('Body text.') || line.contains('injected')) line.trim(),
  ];
  expect(lines, everyElement(startsWith('///')), reason: source);
  return lines;
}

void main() {
  const lineBreaks = {'a lone CR': '\r', 'CR LF': '\r\n', 'LF': '\n'};
  const controls = {
    'NUL': '\x00',
    'VT': '\x0b',
    'FF': '\x0c',
    'ESC': '\x1b',
    'DEL': '\x7f',
  };
  // None of these ends a Dart comment, and none is a control byte.
  const kept = {'a tab': '\t', 'U+2028': '\u2028', 'U+2029': '\u2029'};

  for (final MapEntry(key: entryPoint, value: build) in {
    'a schema-first describe': _schemaFirstPart,
    'a JSON Schema description': _jsonSchemaPart,
  }.entries) {
    group('$entryPoint stays inside the doc comment', () {
      for (final MapEntry(key: name, value: lineBreak) in lineBreaks.entries) {
        test('across $name', () async {
          final source = await build('Body text.$lineBreak$_payload');
          // Once on the model and once on the field, one doc line per line.
          expect(_descriptionDocs(source), [
            '/// Body text.',
            '/// $_payload',
            '/// Body text.',
            '/// $_payload',
          ]);
        });
      }

      for (final MapEntry(key: name, value: control) in controls.entries) {
        test('with $name written as a space', () async {
          final source = await build('Body text.$control$_payload');
          expect(_descriptionDocs(source), [
            '/// Body text. $_payload',
            '/// Body text. $_payload',
          ]);
        });
      }

      for (final MapEntry(key: name, value: character) in kept.entries) {
        test('with $name kept as text', () async {
          final source = await build('Body text.$character$_payload');
          expect(_descriptionDocs(source), [
            '/// Body text.$character$_payload',
            '/// Body text.$character$_payload',
          ]);
        });
      }
    });
  }
}

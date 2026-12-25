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

/// Characters that a description holds between its text and the Dart code, with
/// what the doc comment writes for them.
const _characters = {
  // Each line break starts another doc line.
  'a lone CR': ('\r', '\n/// '),
  'CR LF': ('\r\n', '\n/// '),
  'LF': ('\n', '\n/// '),
  // Control characters become a space.
  'NUL': ('\x00', ' '),
  'VT': ('\x0b', ' '),
  'FF': ('\x0c', ' '),
  'ESC': ('\x1b', ' '),
  'DEL': ('\x7f', ' '),
  // None of these ends a Dart comment, and none is a control byte.
  'a tab': ('\t', '\t'),
  'U+2028': ('\u2028', '\u2028'),
  'U+2029': ('\u2029', '\u2029'),
};

/// Dart code that a description must never turn into a declaration.
String _payload(int index) => 'final Object? injected$index = (() => 1)();';

/// One description for each of [_characters].
final _descriptions = [
  for (final (index, (character, _)) in _characters.values.indexed)
    'Body text $index.$character${_payload(index)}',
];

/// Builds one schema-first model for each description, which its root and its
/// field carry.
Future<String> _schemaFirstPart() async {
  final models = [
    for (final (index, description) in _descriptions.indexed)
      '''
@Schemable()
final memo${index}Schema = Ack.object({
  'body': Ack.string().describe(${dartStringLiteral(description)}),
}).describe(${dartStringLiteral(description)});
''',
  ];
  final readerWriter = await createTestReaderWriter();
  final result = await testBuilder(
    ackModelBuilder(BuilderOptions.empty),
    {
      'test_pkg|lib/memo.dart':
          '''
import 'package:ack/ack.dart';

part 'memo.g.dart';

${models.join('\n')}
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

/// Builds a JSON Schema document with one model for each description, which the
/// model and its property carry, through both builders, as a real build does.
Future<String> _jsonSchemaPart() async {
  final readerWriter = await createTestReaderWriter();
  final result = await testBuilders(
    [
      ackJsonSchemaBuilder(BuilderOptions.empty),
      ackModelBuilder(BuilderOptions.empty),
    ],
    {
      'test_pkg|lib/memo.schema.json': jsonEncode({
        r'$defs': {
          for (final (index, description) in _descriptions.indexed)
            'Memo$index': {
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

void main() {
  for (final MapEntry(key: entryPoint, value: build) in {
    'a schema-first describe': _schemaFirstPart,
    'a JSON Schema description': _jsonSchemaPart,
  }.entries) {
    group('$entryPoint stays inside the doc comment', () {
      late String source;
      setUpAll(() async => source = await build());

      for (final (index, MapEntry(key: name, value: (_, written)))
          in _characters.entries.indexed) {
        test('with $name', () {
          final docs = '/// Body text $index.$written${_payload(index)}'.split(
            '\n',
          );
          final lines = [
            for (final line in source.split('\n'))
              if (line.contains('Body text $index.') ||
                  line.contains('injected$index '))
                line.trim(),
          ];
          // Once on the model and once on the field.
          expect(lines, [...docs, ...docs]);
        });
      }

      test('and declares nothing in the generated part', () {
        final parsed = parseString(content: source, throwIfDiagnostics: false);
        expect(parsed.errors, isEmpty, reason: source);

        final declared = _DeclaredNames();
        parsed.unit.accept(declared);
        expect(
          declared.values,
          isNot(contains(startsWith('injected'))),
          reason: source,
        );

        // Line feeds are the generator's own. Of the control characters a
        // description can hold, only a tab may reach the generated file.
        expect(source, isNot(contains(RegExp(r'[\x00-\x08\x0b-\x1f\x7f]'))));
      });
    });
  }
}

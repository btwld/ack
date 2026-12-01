import 'dart:io';

import 'package:test/test.dart';

final _dartBlock = RegExp(r'```dart[^\n]*\n([\s\S]*?)\n```');
const _ackImport = "import 'package:ack/ack.dart';";

Iterable<String> _snippets(String path) sync* {
  final content = File(path).readAsStringSync();
  for (final match in _dartBlock.allMatches(content)) {
    yield match[1]!;
  }
}

String _snippet(String path, String marker) =>
    _snippets(path).singleWhere((source) => source.contains(marker));

String _wrap(String source, {String declarations = ''}) {
  final lines = source.split('\n');
  final imports = lines.where((line) => line.startsWith('import ')).toSet();
  final body = lines.where((line) => !line.startsWith('import ')).join('\n');
  return '''
${{_ackImport, ...imports}.join('\n')}
$declarations
Future<void> main() async {
$body
}
''';
}

Future<void> _compile(String source) async {
  final temporary = await Directory.systemTemp.createTemp('ack-public-docs-');
  addTearDown(() => temporary.delete(recursive: true));
  final entry = File('${temporary.path}/snippet.dart')
    ..writeAsStringSync(source);
  final result = await Process.run(Platform.resolvedExecutable, [
    'compile',
    'kernel',
    '--packages=${File('.dart_tool/package_config.json').absolute.path}',
    '-o',
    '${temporary.path}/snippet.dill',
    entry.path,
  ]);
  expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
}

void main() {
  const schemas = 'docs/core-concepts/schemas.mdx';
  const serialization = 'docs/core-concepts/json-serialization.mdx';
  const adapter = 'packages/ack_json_schema_builder/README.md';

  final sources = [
    ...Directory('docs')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.mdx')),
    ...Directory('packages')
        .listSync()
        .whereType<Directory>()
        .map((package) => File('${package.path}/README.md'))
        .where((file) => file.existsSync()),
  ];

  for (final file in sources) {
    final standalone = _snippets(file.path).where(
      (snippet) =>
          snippet.contains(_ackImport) &&
          RegExp(r'\b(?:void|Future<void>) main\(').hasMatch(snippet) &&
          !snippet.contains('package:ack_firebase_ai/') &&
          !snippet.contains("// Import the adapter library") &&
          !RegExp(
            r"^import '(?!dart:|package:)",
            multiLine: true,
          ).hasMatch(snippet),
    );
    for (final (index, source) in standalone.indexed) {
      test(
        '${file.path} standalone Dart program ${index + 1}',
        () => _compile(source),
      );
    }
  }

  test('adapter authoring guide compiles its implementation and test', () {
    const guide = 'docs/guides/creating-schema-converter-packages.mdx';
    final example = _snippet(guide, 'void main()');
    final extension = _snippet(
      guide,
      'extension TargetJsonSchemaExtension',
    ).replaceFirst(_ackImport, '');
    return _compile('$example\n$extension');
  });

  test('codecs guide places string length on the wire schema', () {
    const path = 'docs/core-concepts/codecs.mdx';
    return _compile(_wrap(_snippet(path, 'final wireMinimumLength')));
  });

  test('schemas guide validates and reads the first object', () {
    return _compile(_wrap(_snippet(schemas, "// Define schema")));
  });

  test('schemas guide reads nested values after parsing', () {
    final setup = _snippet(schemas, "'zipCode': Ack.string()");
    final read = _snippet(schemas, "// Type cast when accessing");
    return _compile(
      _wrap('''
$setup
final data = {
  'name': 'Ada',
  'address': {'street': 'Main', 'city': 'A', 'zipCode': '01010'},
};
$read
'''),
    );
  });

  test('serialization guide reads validated map fields', () {
    final source = _snippet(serialization, '// Option 1: Work directly');
    return _compile(
      _wrap('''
final userSchema = Ack.object({'name': Ack.string(), 'age': Ack.integer()});
const jsonData = {'name': 'Ada', 'age': 20};
$source
'''),
    );
  });

  test('serialization guide reads a generated model after parsing', () {
    final source = _snippet(serialization, 'final result = User.safeParse(');
    return _compile(
      _wrap(
        source,
        declarations: '''
final class User {
  const User(this.name, this.email);
  final String name;
  final String? email;
  static SchemaResult<User> safeParse(Object? value) =>
      SchemaResult.ok(const User('Ada', null));
}
''',
      ),
    );
  });

  test('JSON Schema Builder README validates with the target library', () {
    final source = _snippet(
      adapter,
      'final errors = await jsonSchema.validate',
    );
    return _compile(
      _wrap(
        source,
        declarations: '''
const data = {'name': 'Ada', 'email': 'ada@example.com', 'age': 20};
''',
      ),
    );
  });
}

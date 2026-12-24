@Tags(['integration'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'public_snippet_wrappers.dart';

final _fence = RegExp(r'^([ \t]*)(`{3,}|~{3,})[ \t]*(.*)$');
final _main = RegExp(r'^(?:void|Future<void>) main\s*\(', multiLine: true);
final _skip = RegExp(r'^\*\*Compile check skipped:\*\*\s+(\S.*)$');
final _wrapperInfo = RegExp(r'(?:^|\s)compile=([\w-]+)(?=\s|$)');

void main() {
  test(
    'every public Dart example has a compile check or visible skip reason',
    () {
      final snippets = _readSnippets().toList();
      expect(snippets, isNotEmpty);
      expect(
        snippets
            .where((snippet) => snippet.mode == null)
            .map((s) => s.location),
        isEmpty,
        reason: 'Declare compile=<wrapper> or a visible skip reason.',
      );
    },
  );

  test('compile the public Dart examples together', () async {
    final snippets = _readSnippets().where((s) => s.mode != 'skip').toList();
    if (snippets.any((s) => s.mode == null)) return;
    final project = await Directory.systemTemp.createTemp(
      'ack_public_examples',
    );
    addTearDown(() => project.delete(recursive: true));
    final files = <String, String>{...projectFiles(_lockedVersions())};
    final imports = <String>[];
    final examples = <String>[];
    final models = ['lib/**/address.dart', 'lib/**/*.schema.dart'];

    for (final (index, snippet) in snippets.indexed) {
      final wrapper = publicSnippetWrappers[snippet.mode]!;
      final base = p.withoutExtension(snippet.path);
      final partOnly = snippet.mode == 'part-directive';
      final folder = partOnly ? '$base/line_${snippet.line}' : base;
      final source = wrapper.render(snippet.source, snippet.location);
      final name =
          wrapper.fileName(snippet.source) ?? 'line_${snippet.line}.dart';
      final asset = p.posix.join(folder, name);
      expect(files, isNot(contains('lib/$asset')), reason: snippet.location);
      files['lib/$asset'] = source;
      if (wrapper.generated) models.add('lib/$asset');
      if (partOnly) {
        final partName = snippet.source.split("'")[1];
        files['lib/$folder/$partName'] = "part of '$name';";
      }
      imports.add("import 'package:ack_public_examples/$asset' as s$index;");
      if (wrapper.run) {
        examples.add('test(${jsonEncode(snippet.location)}, s$index.main);');
      }
      if (snippet.mode == 'target-test') examples.add('s$index.main();');
    }

    files['build.yaml'] =
        '''
targets:
  \$default:
    builders:
      ack_generator:ack_json_schema:
        enabled: true
      ack_generator:ack_generator:
        generate_for:
${models.map((asset) => '          - ${jsonEncode(asset)}').join('\n')}
''';
    files['test/docs_test.dart'] =
        '''
import 'package:flutter_test/flutter_test.dart';
${imports.join('\n')}

void main() {
  test('load compiled public examples', () {});
  ${examples.join('\n  ')}
}
''';
    for (final entry in files.entries) {
      final file = File(p.join(project.path, entry.key));
      await file.create(recursive: true);
      await file.writeAsString(entry.value);
    }
    await _run(project, 'flutter', ['pub', 'get', '--offline']);
    await _run(project, Platform.resolvedExecutable, [
      'run',
      'build_runner',
      'build',
    ]);
    await _run(project, 'flutter', ['test', '--no-pub', 'test/docs_test.dart']);
  }, timeout: const Timeout(Duration(minutes: 5)));
}

Iterable<_Snippet> _readSnippets() sync* {
  final files = [
    // Not example/README.md: its example imports `package:ack_example`.
    File('README.md'),
    ...Directory('docs')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.mdx')),
    ...Directory('packages')
        .listSync()
        .whereType<Directory>()
        .map((directory) => File(p.join(directory.path, 'README.md')))
        .where((file) => file.existsSync()),
  ]..sort((a, b) => a.path.compareTo(b.path));

  for (final file in files) {
    final lines = file.readAsLinesSync();
    var preceding = '';
    for (var index = 0; index < lines.length; index++) {
      final start = _fence.firstMatch(lines[index]);
      if (start == null) {
        if (lines[index].trim().isNotEmpty) preceding = lines[index].trim();
        continue;
      }
      final startLine = index + 1;
      final info = start[3]!.trim();
      final closing = RegExp(
        '^[ \\t]*${start[2]![0]}{${start[2]!.length},}[ \\t]*\$',
      );
      final indent = start[1]!;
      final body = <String>[];
      while (++index < lines.length && !closing.hasMatch(lines[index])) {
        final line = lines[index];
        body.add(
          line.startsWith(indent) ? line.substring(indent.length) : line,
        );
      }
      final path = p.posix.joinAll(p.split(file.path));
      final location = '$path:$startLine';
      expect(
        index,
        lessThan(lines.length),
        reason: 'Unclosed fence at $location',
      );
      if (RegExp(r'^dart(?:\s|$)').hasMatch(info)) {
        final source = body.join('\n');
        final wrapper = _wrapperInfo.firstMatch(info)?[1];
        final skipped = _skip.hasMatch(preceding);
        if (wrapper != null) {
          expect(
            skipped,
            isFalse,
            reason: '$location has a wrapper and a skip reason',
          );
          expect(publicSnippetWrappers, contains(wrapper), reason: location);
        }
        final mode = skipped
            ? 'skip'
            : wrapper ?? (_main.hasMatch(source) ? 'program' : null);
        yield _Snippet(path, startLine, source, mode);
      }
      preceding = '';
    }
  }
}

class _Snippet {
  const _Snippet(this.path, this.line, this.source, this.mode);

  final String path;
  final int line;
  final String source;
  final String? mode;

  String get location => '$path:$line';
}

Map<String, String> _lockedVersions() {
  final lock = loadYaml(File('pubspec.lock').readAsStringSync()) as YamlMap;
  final packages = lock['packages'] as YamlMap;
  return {
    for (final entry in packages.entries)
      entry.key as String: (entry.value as YamlMap)['version'] as String,
  };
}

Future<void> _run(Directory project, String command, List<String> args) async {
  final result = await Process.run(
    command,
    args,
    workingDirectory: project.path,
  );
  expect(
    result.exitCode,
    0,
    reason: '$command ${args.join(' ')}\n${result.stdout}\n${result.stderr}',
  );
}

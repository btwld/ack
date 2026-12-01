@Tags(['integration'])
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'offline_build_versions.dart';

Future<ProcessResult> _run(Directory directory, List<String> arguments) =>
    Process.run('dart', arguments, workingDirectory: directory.path);

void _expectSuccess(ProcessResult result, String command) {
  expect(
    result.exitCode,
    0,
    reason:
        '$command failed\nSTDOUT:\n${result.stdout}\nSTDERR:\n${result.stderr}',
  );
}

void main() {
  test(
    'the model-generation guide sample builds and runs in both directions',
    () async {
      var projectRoot = Directory.current;
      while (!Directory(p.join(projectRoot.path, 'packages', 'ack_generator'))
          .existsSync()) {
        projectRoot = projectRoot.parent;
      }

      final guide = File(
        p.join(
          projectRoot.path,
          'docs',
          'core-concepts',
          'typesafe-schemas.mdx',
        ),
      ).readAsStringSync();
      // Select the titled Dart fence even when its info string has other metadata.
      final samples = RegExp(
        r'^ *```dart(?:[ \t]+[^\r\n]*)?[ \t]+title="lib/models\.dart"'
        r'(?:[ \t]+[^\r\n]*)?\r?\n([\s\S]*?)\r?\n *```[ \t]*\r?$',
        multiLine: true,
      ).allMatches(guide);
      expect(
        samples,
        hasLength(1),
        reason: 'The guide must contain one canonical lib/models.dart sample.',
      );
      final sample = samples.single[1]!;

      final temporary = await Directory.systemTemp.createTemp(
        'ack_model_generation_guide_',
      );
      try {
        Directory(p.join(temporary.path, 'lib')).createSync();
        Directory(p.join(temporary.path, 'test')).createSync();
        File(p.join(temporary.path, 'pubspec.yaml')).writeAsStringSync('''
name: ack_model_generation_guide
publish_to: none
environment:
  sdk: '>=3.13.0 <4.0.0'
dependencies:
  ack:
    path: ${p.join(projectRoot.path, 'packages', 'ack')}
dev_dependencies:
  ack_generator:
    path: ${p.join(projectRoot.path, 'packages', 'ack_generator')}
$offlineBuildVersions
  test: ^1.29.0
dependency_overrides:
  ack:
    path: ${p.join(projectRoot.path, 'packages', 'ack')}
''');
        File(p.join(temporary.path, 'lib', 'models.dart'))
            .writeAsStringSync(sample);
        File(p.join(temporary.path, 'test', 'models_test.dart'))
            .writeAsStringSync(r'''
import 'package:ack_model_generation_guide/models.dart';
import 'package:test/test.dart';

void main() {
  test('schema-first generates a model from a schema', () {
    final order = Order.parse({'id': 'o1', 'total': 12.5});
    expect(order.id, 'o1');
    expect(order.toJson(), {'id': 'o1', 'total': 12.5});
  });

  test('class-first generates a schema from a model', () {
    final json = {
      'display_name': 'Ada',
      'email': 'ada@example.com',
      'middle_name': null,
    };
    final account = Account.fromJson(json);
    expect(account.role, 'member');
    expect(account.website, isNull);
    final encoded = {
      'display_name': 'Ada',
      'email': 'ada@example.com',
      'middle_name': null,
      'role': 'member',
    };
    expect(account.toJson(), encoded);
    expect(Account.schema.parse(json)!.displayName, 'Ada');
    expect(AccountSchema.parse(json).displayName, 'Ada');
    expect(AccountSchema.safeParse({...json, 'email': 'invalid'}).isFail, isTrue);
    expect(AccountSchema.encode(account), encoded);
    expect(AccountSchema.safeEncode(account).isOk, isTrue);
    expect(AccountSchema.toJsonSchema()['type'], 'object');
    expect(AccountSchema.toSchemaModel(), isNotNull);
    expect(AccountSchema.wireSchema, isNotNull);
    expect(account.copyWith(role: 'admin').role, 'admin');
    expect(account.copyWith().role, 'member');
  });
}
''');

        _expectSuccess(
          await _run(temporary, ['pub', 'get', '--offline']),
          'dart pub get --offline',
        );
        _expectSuccess(
          await _run(temporary, ['run', 'build_runner', 'build']),
          'build_runner build',
        );
        _expectSuccess(
          await _run(temporary, ['analyze', '--fatal-infos']),
          'dart analyze --fatal-infos',
        );
        _expectSuccess(await _run(temporary, ['test']), 'dart test');
      } finally {
        temporary.deleteSync(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

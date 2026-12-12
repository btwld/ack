import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../../scripts/src/staging.dart';

void main() {
  test('staging refuses to replace existing files', () {
    final output = Directory.systemTemp.createTempSync('ack-staging-');
    addTearDown(() => output.deleteSync(recursive: true));
    final previous = File('${output.path}/pubspec.yaml')
      ..writeAsStringSync('keep me');

    expect(
      () => stageTrackedFiles(output.path, paths: const ['pubspec.yaml']),
      throwsA(isA<FileSystemException>()),
    );
    expect(previous.readAsStringSync(), 'keep me');
  });

  test('a Git failure preserves the previous staging output', () {
    final output = Directory.systemTemp.createTempSync('ack-staging-');
    addTearDown(() => output.deleteSync(recursive: true));
    final previous = File('${output.path}/previous.txt')
      ..writeAsStringSync('previous staging output');

    expect(
      () =>
          stageTrackedFiles(output.path, paths: const [':(ack-invalid-magic)']),
      throwsA(isA<ProcessException>()),
    );
    expect(previous.readAsStringSync(), 'previous staging output');
  });

  group('detachFromWorkspace', () {
    test('removes workspace resolution so pub resolves hosted versions', () {
      const pubspec = '''
name: ack_firebase_ai
version: 1.2.0
resolution: workspace

dependencies:
  ack: ^1.2.0
''';

      final detached = loadYaml(detachFromWorkspace(pubspec)) as Map;

      expect(detached.containsKey('resolution'), isFalse);
      expect((detached['dependencies'] as Map)['ack'], '^1.2.0');
    });

    test('leaves a package that already resolves on its own', () {
      const pubspec = 'name: ack\nversion: 1.2.0\n';

      expect(detachFromWorkspace(pubspec), pubspec);
    });
  });

  group('overrideWithStagedPackages', () {
    test('points a dependency at the staged sibling', () {
      const pubspec = 'name: ack_generator\ndependencies:\n  ack: ^1.2.0\n';

      final overridden = loadYaml(
        overrideWithStagedPackages(pubspec, {'ack': '../ack'}),
      ) as Map;

      expect((overridden['dependency_overrides'] as Map)['ack'], {
        'path': '../ack',
      });
    });

    test('keeps the pubspec unchanged when there is nothing to override', () {
      const pubspec = 'name: ack\n';

      expect(overrideWithStagedPackages(pubspec, const {}), pubspec);
    });
  });

  group('withRootLintDependency', () {
    const root = '''
name: ack_workspace
dev_dependencies:
  bitwild_analysis:
    git:
      url: https://github.com/btwld/lints.git
      path: packages/bitwild_analysis
      ref: v0.3.0
''';

    test('copies the root lint dev dependency', () {
      const pubspec = 'name: ack\ndev_dependencies:\n  test: ^1.25.0\n';

      final staged = loadYaml(withRootLintDependency(pubspec, root)) as Map;
      final devDependencies = staged['dev_dependencies'] as Map;

      expect(devDependencies['test'], '^1.25.0');
      expect((devDependencies['bitwild_analysis'] as Map)['git'], {
        'url': 'https://github.com/btwld/lints.git',
        'path': 'packages/bitwild_analysis',
        'ref': 'v0.3.0',
      });
    });

    test('adds a dev_dependencies section when the package has none', () {
      const pubspec = 'name: ack\n';

      final staged = loadYaml(withRootLintDependency(pubspec, root)) as Map;

      expect(
        (staged['dev_dependencies'] as Map).containsKey('bitwild_analysis'),
        isTrue,
      );
    });

    test('keeps the pubspec unchanged when the root has no lint package', () {
      const pubspec = 'name: ack\n';

      expect(withRootLintDependency(pubspec, 'name: root\n'), pubspec);
    });
  });

  group('toPureDartWorkspace', () {
    test('drops the Flutter members and the Flutter SDK constraint', () {
      const pubspec = '''
name: ack_workspace

environment:
  sdk: '>=3.9.0 <4.0.0'
  flutter: '>=3.35.0'

workspace:
  - packages/ack
  - packages/ack_firebase_ai
  - example
''';

      final pure = loadYaml(
        toPureDartWorkspace(
          pubspec,
          flutterMembers: const {'packages/ack_firebase_ai'},
        ),
      ) as Map;

      expect(pure['workspace'], ['packages/ack', 'example']);
      expect((pure['environment'] as Map).containsKey('flutter'), isFalse);
      expect((pure['environment'] as Map)['sdk'], '>=3.9.0 <4.0.0');
    });
  });

  group('requiresFlutter', () {
    test('reports a Flutter SDK constraint', () {
      expect(requiresFlutter("environment:\n  flutter: '>=3.35.0'\n"), isTrue);
    });

    test('reports a Flutter SDK dependency', () {
      expect(
        requiresFlutter('dev_dependencies:\n  flutter_test:\n    sdk: flutter'),
        isTrue,
      );
    });

    test('reports a pure-Dart package', () {
      expect(
        requiresFlutter("environment:\n  sdk: '>=3.9.0 <4.0.0'\n"),
        isFalse,
      );
    });
  });

  test('workspaceMembers lists the declared members', () {
    expect(workspaceMembers('workspace:\n  - packages/ack\n  - example\n'), [
      'packages/ack',
      'example',
    ]);
  });

  test('directDependenciesAmong finds the Ack dependencies', () {
    const pubspec = '''
name: ack_generator
dependencies:
  ack: ^1.2.0
  analyzer: ^10.0.0
dev_dependencies:
  ack_json_schema_builder: ^1.2.0
''';

    expect(
      directDependenciesAmong(pubspec, const [
        'ack',
        'ack_json_schema_builder',
        'ack_firebase_ai',
      ]),
      ['ack', 'ack_json_schema_builder'],
    );
  });

  test('readPubspecVersion reads the declared version', () {
    expect(readPubspecVersion('name: ack\nversion: 1.2.0\n'), '1.2.0');
    expect(readPubspecVersion('name: ack_workspace\n'), isNull);
  });
}

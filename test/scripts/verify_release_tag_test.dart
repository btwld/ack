import 'dart:io';

import 'package:test/test.dart';

import '../../scripts/src/workspace_packages.dart';
import '../support/process.dart';

void main() {
  test('the repository version is releasable under its own tag', () async {
    final tag = 'v${_declaredAckVersion()}';

    final result = await _verify([tag, '--skip-ancestry']);

    expect(result.exitCode, 0, reason: processOutput(result));
    expect(result.stdout, contains('$tag is releasable.'));
  });

  test('a tag that no package declares is rejected', () async {
    final result = await _verify(['v9.9.9', '--skip-ancestry']);

    expect(result.exitCode, 1, reason: processOutput(result));
    expect(result.stderr, contains('packages/ack/pubspec.yaml declares'));
    expect(result.stderr, contains('has no "## 9.9.9" heading'));
  });

  test('a tag without the release prefix is rejected', () async {
    final result = await _verify(['1.2.0', '--skip-ancestry']);

    expect(result.exitCode, 1, reason: processOutput(result));
    expect(result.stderr, contains('is not a'));
  });

  group('in a repository with a tagged release', () {
    late Directory repository;

    setUpAll(() {
      repository = Directory.systemTemp.createTempSync('ack-release-tag-');
      addTearDown(() => repository.deleteSync(recursive: true));
      _createRelease(repository);
    });

    test('a tag that the release branch contains is releasable', () async {
      final result = await _verify([
        'v1.2.3',
        '--main-ref=main',
      ], repository: repository);

      expect(result.exitCode, 0, reason: processOutput(result));
      expect(result.stdout, contains('v1.2.3 is releasable.'));
    });

    test('a commit outside the release branch is rejected', () async {
      final result = await _verify([
        'v1.2.3',
        '--commit=unreviewed',
        '--main-ref=main',
      ], repository: repository);

      expect(result.exitCode, 1, reason: processOutput(result));
      expect(
        result.stderr,
        contains('commit unreviewed is not reachable from main'),
      );
    });
  });

  test('a commit that the checkout does not have is rejected', () async {
    final result = await _verify([
      'v${_declaredAckVersion()}',
      '--commit=${'0' * 40}',
      '--main-ref=HEAD',
    ]);

    expect(result.exitCode, 1, reason: processOutput(result));
    expect(result.stderr, contains('is not reachable from HEAD'));
  });

  test('a missing release branch is rejected', () async {
    final result = await _verify([
      'v${_declaredAckVersion()}',
      '--commit=HEAD',
      '--main-ref=refs/heads/ack-release-branch-that-does-not-exist',
    ]);

    expect(result.exitCode, 1, reason: processOutput(result));
    expect(result.stderr, contains('is not available'));
  });

  test('an unknown option reports the usage', () async {
    final result = await _verify(['v${_declaredAckVersion()}', '--unknown']);

    expect(result.exitCode, 64, reason: processOutput(result));
    expect(result.stderr, contains('Usage:'));
  });
}

/// Runs the script in [repository], or in this checkout when it is `null`.
Future<ProcessResult> _verify(List<String> args, {Directory? repository}) =>
    Process.run(
      Platform.resolvedExecutable,
      [File('scripts/verify_release_tag.dart').absolute.path, ...args],
      workingDirectory: repository?.path,
      environment: repository == null ? null : environmentWithoutGit(),
      includeParentEnvironment: repository == null,
    );

/// Fills [repository] with a `main` that has moved on since the tag `v1.2.3`,
/// and a branch `unreviewed` that is one commit ahead of `main`.
void _createRelease(Directory repository) {
  for (final package in publishableAckPackages) {
    final directory = '${repository.path}/packages/$package';
    File('$directory/pubspec.yaml')
      ..createSync(recursive: true)
      ..writeAsStringSync('name: $package\nversion: 1.2.3\n');
    File('$directory/CHANGELOG.md').writeAsStringSync('## 1.2.3\n');
  }

  runGit(repository, ['init', '--initial-branch=main']);
  runGit(repository, ['add', '.']);
  runGit(repository, ['commit', '--message=Release']);
  runGit(repository, ['tag', '--annotate', 'v1.2.3', '--message=Release']);
  runGit(repository, ['commit', '--allow-empty', '--message=Later']);
  runGit(repository, ['switch', '--create', 'unreviewed']);
  runGit(repository, ['commit', '--allow-empty', '--message=Unreviewed']);
}

/// Reads the version that the core package currently declares.
String _declaredAckVersion() =>
    File('packages/ack/pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((line) => line.startsWith('version:'))
        .split(':')
        .last
        .trim();

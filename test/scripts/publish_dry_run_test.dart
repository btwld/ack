import 'dart:io';

import 'package:test/test.dart';

import '../../scripts/publish_dry_run.dart';
import '../../scripts/src/workspace_packages.dart';
import '../support/process.dart';

void main() {
  group('publishValidationCounts', () {
    test('reads a clean validation', () {
      const output =
          'Validating package...\n'
          'The server may enforce additional checks.\n'
          '\n'
          'Package has 0 warnings.\n';

      expect(publishValidationCounts(output), (warnings: 0, hints: 0));
    });

    test('a version-skip hint is not a warning', () {
      // The exact summary `pub` prints when a package jumps a version, which
      // is what an incompletely published coordinated release produces.
      const output =
          'Validating package...\n'
          'Package validation found the following hint:\n'
          '* The previous version is 1.5.0.\n'
          '\n'
          '  It seems you are not publishing an incremental update.\n'
          '\n'
          '  Consider one of:\n'
          '  * 2.0.0 for a breaking release.\n'
          '  * 1.6.0 for a minor release.\n'
          '  * 1.5.1 for a patch release.\n'
          'The server may enforce additional checks.\n'
          '\n'
          'Package has 0 warnings and 1 hint.\n';

      expect(publishValidationCounts(output), (warnings: 0, hints: 1));
    });

    test('a single warning is still reported', () {
      expect(publishValidationCounts('Package has 1 warning.\n'), (
        warnings: 1,
        hints: 0,
      ));
    });

    test('warnings alongside hints are still reported', () {
      expect(publishValidationCounts('Package has 2 warnings and 3 hints.\n'), (
        warnings: 2,
        hints: 3,
      ));
    });

    test('a summary naming only hints reports no warnings', () {
      expect(publishValidationCounts('Package has 1 hint.\n'), (
        warnings: 0,
        hints: 1,
      ));
    });

    test('output without a summary is not mistaken for a clean run', () {
      expect(
        publishValidationCounts('Validating package...\nUploading...\n'),
        isNull,
      );
    });

    test('the final summary describes the validated package', () {
      const output = 'Package has 0 warnings.\nPackage has 4 warnings.\n';

      expect(publishValidationCounts(output), (warnings: 4, hints: 0));
    });
  });

  group('publishedFiles', () {
    test('reads every file path from the upload tree', () {
      expect(publishedFiles(_dryRunOutput), [
        'CHANGELOG.md',
        'bin/ack_tool.dart',
        'lib/ack_tool.dart',
        'lib/src/tool/marker.dart',
        'lib/src/zeta.dart',
        'pubspec.yaml',
        'test/support/fixtures.dart',
        'test/tool_test.dart',
      ]);
    });

    test('reads the tree that pub draws without Unicode', () {
      const output =
          'Publishing ack_tool 1.0.0 to https://pub.dev:\n'
          '|-- lib\n'
          "|   '-- ack_tool.dart (2 KB)\n"
          "'-- pubspec.yaml (<1 KB)\n"
          '\n'
          'Total compressed archive size: 12 KB.\n'
          'Package has 0 warnings.\n';

      expect(publishedFiles(output), ['lib/ack_tool.dart', 'pubspec.yaml']);
    });

    test('a directory without files adds no path', () {
      const output =
          'Publishing ack_tool 1.0.0 to https://pub.dev:\n'
          '├── lib\n'
          '└── pubspec.yaml (12 MB)\n'
          '\n'
          'Total compressed archive size: 12 MB.\n';

      expect(publishedFiles(output), ['pubspec.yaml']);
    });

    test(
      'a tree that the output cuts short is not mistaken for a whole one',
      () {
        const output =
            'Publishing ack_tool 1.0.0 to https://pub.dev:\n'
            '├── pubspec.yaml (<1 KB)\n';

        expect(publishedFiles(output), isNull);
      },
    );

    test('output without an upload tree is not mistaken for an empty one', () {
      expect(publishedFiles('Package has 0 warnings.\n'), isNull);
    });

    // pub prints a line feed in a name as it is, so a name can hold a line
    // that reads like the heading or the end of the tree.
    test('a name that holds a heading does not start a new tree', () {
      const output =
          'Publishing ack_tool 1.0.0 to https://pub.dev:\n'
          '├── secret.env (<1 KB)\n'
          '├── a\n'
          'Publishing x 1 to y:\n'
          '└── pubspec.yaml (<1 KB)\n'
          '\n'
          'Total compressed archive size: 1 KB.\n';

      expect(publishedFiles(output), isNull);
    });

    test('a name that holds the archive size line does not end the tree', () {
      const output =
          'Publishing ack_tool 1.0.0 to https://pub.dev:\n'
          '├── a\n'
          '\n'
          'Total compressed archive size: 1 KB. (<1 KB)\n'
          '├── pubspec.yaml (<1 KB)\n'
          '└── secret.env (<1 KB)\n'
          '\n'
          'Total compressed archive size: 1 KB.\n';

      expect(publishedFiles(output), isNull);
    });

    test('a tree without the empty line before the archive size is not '
        'read', () {
      const output =
          'Publishing ack_tool 1.0.0 to https://pub.dev:\n'
          '├── pubspec.yaml (<1 KB)\n'
          '└── secret.env (<1 KB)\n'
          'Total compressed archive size: 1 KB.\n';

      expect(publishedFiles(output), isNull);
    });
  });

  group('uploadFileSetFailure', () {
    final uploaded = publishedFiles(_dryRunOutput)!;

    String? failure(Iterable<String> tracked) =>
        uploadFileSetFailure('ack_tool', _dryRunOutput, tracked: tracked);

    test('passes a tree whose tracked library is all in the upload', () {
      // `.pubignore` may keep files outside `lib/` and `bin/` out.
      expect(failure([...uploaded, '.pubignore', 'tool/release.dart']), isNull);
    });

    test('names a tracked library file that the upload leaves out', () {
      // What an unanchored `tool/` rule in `.pubignore` does to `lib/src/tool/`.
      expect(
        failure([...uploaded, 'lib/src/tool/generated.dart']),
        'ack_tool: tracked file lib/src/tool/generated.dart is not in the '
        'upload',
      );
    });

    test('names a tracked executable that the upload leaves out', () {
      expect(
        failure([...uploaded, 'bin/other_tool.dart']),
        'ack_tool: tracked file bin/other_tool.dart is not in the upload',
      );
    });

    test('names every uploaded file that git does not track', () {
      expect(
        failure(
          uploaded.where(
            (path) => path != 'lib/src/zeta.dart' && !path.startsWith('test/'),
          ),
        ),
        'ack_tool: the upload contains lib/src/zeta.dart, which git does not '
        'track; the upload contains test/support/fixtures.dart, which git '
        'does not track; the upload contains test/tool_test.dart, which git '
        'does not track',
      );
    });

    test('reports both kinds of difference together', () {
      expect(
        failure([
          ...uploaded.where((path) => path != 'pubspec.yaml'),
          'lib/generated.dart',
        ]),
        'ack_tool: tracked file lib/generated.dart is not in the upload; '
        'the upload contains pubspec.yaml, which git does not track',
      );
    });

    // The untracked `tool/secret.env` comes after the line that cannot be read.
    for (final (description, unreadable) in const [
      // How `pub` prints a file name that holds one or two line feeds.
      ('an unreadable line', '    ├── a\nb.txt (<1 KB)\n'),
      ('an empty line', '    ├── a\n\nb.txt (<1 KB)\n'),
      ('an entry two levels below its parent', '        ├── a.txt (<1 KB)\n'),
    ]) {
      test('fails an upload tree with $description', () {
        expect(
          uploadFileSetFailure(
            'ack_tool',
            'Publishing ack_tool 1.0.0 to https://pub.dev:\n'
                '├── pubspec.yaml (<1 KB)\n'
                '└── tool\n'
                '$unreadable'
                '    └── secret.env (<1 KB)\n'
                '\n'
                'Total compressed archive size: <1 KB.\n'
                'Package has 0 warnings.\n',
            tracked: ['pubspec.yaml'],
          ),
          'ack_tool: publish validation printed no file list to verify',
        );
      });
    }

    test('fails output without an upload tree', () {
      expect(
        uploadFileSetFailure(
          'ack_tool',
          'Package has 0 warnings.\n',
          tracked: uploaded,
        ),
        'ack_tool: publish validation printed no file list to verify',
      );
    });
  });

  test('the dry run fails when the upload lacks a tracked library file', () {
    final repository = Directory.systemTemp.createTempSync('ack-dry-run-');
    addTearDown(() => repository.deleteSync(recursive: true));
    File file(String path) =>
        File('${repository.path}/$path')..createSync(recursive: true);

    file('packages/ack/pubspec.yaml').writeAsStringSync('name: ack\n');
    file('packages/ack/lib/src/tool/marker.dart');
    runGit(repository, ['init']);
    runGit(repository, ['add', '.']);
    // A `pub` that validates cleanly and leaves the library file out.
    file('bin/dart').writeAsStringSync(
      '#!/bin/sh\n'
      'cat <<END\n'
      'Publishing ack 1.0.0 to https://pub.dev:\n'
      '└── pubspec.yaml (<1 KB)\n'
      '\n'
      'Total compressed archive size: <1 KB.\n'
      'Package has 0 warnings.\n'
      'END\n',
    );
    final chmod = Process.runSync('chmod', ['+x', file('bin/dart').path]);
    expect(chmod.exitCode, 0, reason: processOutput(chmod));

    final result = Process.runSync(
      Platform.resolvedExecutable,
      [File('scripts/publish_dry_run.dart').absolute.path, 'ack'],
      workingDirectory: repository.path,
      environment: {
        ...environmentWithoutGit(),
        'PATH': '${repository.path}/bin:/usr/bin:/bin',
      },
      includeParentEnvironment: false,
    );

    expect(result.exitCode, 1, reason: processOutput(result));
    expect(
      result.stderr,
      contains(
        'ack: tracked file lib/src/tool/marker.dart is not in the upload',
      ),
    );
  }, skip: Platform.isWindows ? 'Uses POSIX test executables.' : false);

  test('every .pubignore directory rule is anchored to the package root', () {
    // A rule such as `tool/` also matches `lib/src/tool/`, so `pub` would
    // leave a library file out of the upload. `/tool/` matches only the
    // directory next to the `.pubignore` file.
    for (final package in publishableAckPackages) {
      final path = 'packages/$package/.pubignore';
      final directoryRules = File(path)
          .readAsLinesSync()
          .map((line) => line.trim())
          .where((line) => !line.startsWith('#') && line.endsWith('/'));

      expect(
        directoryRules,
        everyElement(startsWith('/')),
        reason: '$path must anchor every directory rule with a leading slash',
      );
    }
  });
}

/// The file tree of a dry run, as `pub publish --dry-run` prints it.
const _dryRunOutput =
    'Resolving dependencies...\n'
    'Got dependencies!\n'
    'Publishing ack_tool 1.0.0 to https://pub.dev:\n'
    '├── CHANGELOG.md (38 KB)\n'
    '├── bin\n'
    '│   └── ack_tool.dart (1 KB)\n'
    '├── lib\n'
    '│   ├── ack_tool.dart (<1 KB)\n'
    '│   └── src\n'
    '│       ├── tool\n'
    '│       │   └── marker.dart (2 KB)\n'
    '│       └── zeta.dart (15 KB)\n'
    '├── pubspec.yaml (<1 KB)\n'
    '└── test\n'
    '    ├── support\n'
    '    │   └── fixtures.dart (3 KB)\n'
    '    └── tool_test.dart (5 KB)\n'
    '\n'
    'Total compressed archive size: 12 KB.\n'
    'Validating package...\n'
    'The server may enforce additional checks.\n'
    '\n'
    'Package has 0 warnings.\n';

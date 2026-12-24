import 'dart:io';

import 'package:test/test.dart';

import '../../scripts/publish_dry_run.dart';
import '../../scripts/src/workspace_packages.dart';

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
          'Package has 0 warnings.\n';

      expect(publishedFiles(output), ['lib/ack_tool.dart', 'pubspec.yaml']);
    });

    test('a directory without files adds no path', () {
      const output =
          'Publishing ack_tool 1.0.0 to https://pub.dev:\n'
          '├── lib\n'
          '└── pubspec.yaml (12 MB)\n';

      expect(publishedFiles(output), ['pubspec.yaml']);
    });

    test('output without an upload tree is not mistaken for an empty one', () {
      expect(publishedFiles('Package has 0 warnings.\n'), isNull);
    });
  });

  group('uploadFileSetProblems', () {
    const tracked = [
      '.pubignore',
      'CHANGELOG.md',
      'analysis_options.yaml',
      'bin/ack_tool.dart',
      'lib/ack_tool.dart',
      'lib/src/tool/marker.dart',
      'lib/src/zeta.dart',
      'pubspec.yaml',
      'test/support/fixtures.dart',
      'test/tool_test.dart',
      'tool/release.dart',
    ];

    test('accepts an upload that holds the tracked library', () {
      expect(
        uploadFileSetProblems(
          published: publishedFiles(_dryRunOutput)!,
          tracked: tracked,
        ),
        isEmpty,
      );
    });

    test('names a tracked library file that the upload leaves out', () {
      // What an unanchored `tool/` rule in `.pubignore` does to `lib/src/tool/`.
      final published = publishedFiles(_dryRunOutput)!
        ..remove('lib/src/tool/marker.dart');

      expect(uploadFileSetProblems(published: published, tracked: tracked), [
        'tracked file lib/src/tool/marker.dart is not in the upload',
      ]);
    });

    test('names a tracked executable that the upload leaves out', () {
      final published = publishedFiles(_dryRunOutput)!
        ..remove('bin/ack_tool.dart');

      expect(uploadFileSetProblems(published: published, tracked: tracked), [
        'tracked file bin/ack_tool.dart is not in the upload',
      ]);
    });

    test('names an uploaded file that git does not track', () {
      final published = publishedFiles(_dryRunOutput)!
        ..addAll(['hook/build.dart', 'lib/untracked_extra.dart']);

      expect(uploadFileSetProblems(published: published, tracked: tracked), [
        'the upload contains hook/build.dart, which git does not track',
        'the upload contains lib/untracked_extra.dart, which git does not '
            'track',
      ]);
    });

    test('reports both kinds of difference together', () {
      expect(
        uploadFileSetProblems(
          published: const ['lib/extra.dart', 'pubspec.yaml'],
          tracked: const ['lib/ack_tool.dart', 'pubspec.yaml'],
        ),
        [
          'tracked file lib/ack_tool.dart is not in the upload',
          'the upload contains lib/extra.dart, which git does not track',
        ],
      );
    });
  });

  group('uploadFileSetFailure', () {
    final uploaded = publishedFiles(_dryRunOutput)!;

    test('passes a tree whose tracked library is all in the upload', () {
      expect(
        uploadFileSetFailure(
          'ack_tool',
          _dryRunOutput,
          tracked: [...uploaded, '.pubignore', 'tool/release.dart'],
        ),
        isNull,
      );
    });

    test('fails a tree with a tracked library file that the upload lacks', () {
      expect(
        uploadFileSetFailure(
          'ack_tool',
          _dryRunOutput,
          tracked: [...uploaded, 'lib/src/tool/generated.dart'],
        ),
        'ack_tool: tracked file lib/src/tool/generated.dart is not in the '
        'upload',
      );
    });

    test('fails an upload with files that the tree does not track', () {
      expect(
        uploadFileSetFailure(
          'ack_tool',
          _dryRunOutput,
          tracked: uploaded.where((path) => !path.startsWith('test/')),
        ),
        'ack_tool: the upload contains test/support/fixtures.dart, which git '
        'does not track; the upload contains test/tool_test.dart, which git '
        'does not track',
      );
    });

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

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:test/test.dart';

import '../../scripts/src/staging.dart';
import '../../scripts/src/workspace_packages.dart';

void main() {
  // The step from the last prerelease to the stable version is the one where
  // an installation pin, a link or a label can keep the old version without
  // any other check failing: `^2.0.0-beta.5` still resolves `2.0.0`.
  test('a stable version leaves no prerelease of itself in the repository', () {
    final versions = {
      for (final package in publishableAckPackages)
        Version.parse(
          readPubspecVersion(
            File('packages/$package/pubspec.yaml').readAsStringSync(),
          )!,
        ),
    };

    final stale = <String>[];
    for (final version in versions.where((version) => !version.isPreRelease)) {
      for (final path in trackedFiles(const ['.'])) {
        final file = File(path);
        // `git ls-files` also lists files that the working tree has deleted.
        if (_recordsHistory(path) || !file.existsSync()) continue;

        final text = utf8.decode(file.readAsBytesSync(), allowMalformed: true);
        for (final mention in _prereleaseMentions(text, of: version)) {
          stale.add('$path:$mention');
        }
      }
    }

    if (stale.isNotEmpty) {
      fail(
        'The packages declare a stable version, but these lines still name '
        'one of its prereleases. Update them to the stable version:\n'
        '${stale.map((line) => '  $line').join('\n')}',
      );
    }
  });

  test('docs.json flags a prerelease only when it documents one', () {
    final config = jsonDecode(File('docs.json').readAsStringSync()) as Map;
    final versions = (config['variables'] as Map)['versions'] as Map;

    expect(
      versions['isPrerelease'],
      Version.parse('${versions['default']}').isPreRelease,
      reason: 'variables.versions.default is ${versions['default']}',
    );
  });

  group('prerelease mentions', () {
    final stable = Version.parse('9.4.0');

    test('are found in pins, links and prose with their line number', () {
      const text =
          'Install the documented version:\n'
          '\n'
          'dart pub add ack:^9.4.0-beta.5 dev:ack_generator:^9.4.0-beta.5\n'
          'See https://github.com/btwld/ack/blob/v9.4.0-rc.1/README.md.\n'
          'These guides use the 9.4.0-beta.5 prerelease.\n';

      expect(_prereleaseMentions(text, of: stable), [
        '3: 9.4.0-beta.5',
        '4: 9.4.0-rc.1',
        '5: 9.4.0-beta.5',
      ]);
    });

    test('do not include the stable version or another version', () {
      const text =
          'dart pub add ack:^9.4.0\n'
          'ack: ">=9.4.0 <10.0.0"\n'
          'Since 9.3.0-beta.2 and 9.4.1-beta.1.\n'
          'Unrelated: 19.4.0-beta.1 and 1.9.4.0-beta.1.\n';

      expect(_prereleaseMentions(text, of: stable), isEmpty);
    });

    test('are not searched for in files that record history', () {
      expect(_recordsHistory('CHANGELOG.md'), isTrue);
      expect(_recordsHistory('packages/ack/CHANGELOG.md'), isTrue);
      expect(_recordsHistory('ARCHITECTURE.md'), isTrue);
      expect(
        _recordsHistory('docs/getting-started/migration-guide.mdx'),
        isTrue,
      );

      expect(_recordsHistory('README.md'), isFalse);
      expect(_recordsHistory('docs.json'), isFalse);
      expect(_recordsHistory('packages/ack/README.md'), isFalse);
      expect(_recordsHistory('docs/getting-started/installation.mdx'), isFalse);
    });
  });
}

/// Whether [path] may keep naming prereleases after the stable release.
///
/// The changelogs, the architecture record and the migration guide say which
/// prerelease changed what. The root tests name versions as examples.
bool _recordsHistory(String path) =>
    p.basename(path) == 'CHANGELOG.md' ||
    path == 'ARCHITECTURE.md' ||
    path == 'docs/getting-started/migration-guide.mdx' ||
    p.isWithin('test', path);

/// The `line: version` of every prerelease of the stable version [of] that
/// [text] names.
List<String> _prereleaseMentions(String text, {required Version of}) {
  final prerelease = RegExp(
    '(?<![0-9.])${RegExp.escape('$of')}-[0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*',
  );
  final lines = text.split('\n');

  return [
    for (final (index, line) in lines.indexed)
      for (final version in {
        for (final match in prerelease.allMatches(line)) match[0],
      })
        '${index + 1}: $version',
  ];
}

import 'dart:io';

import 'package:pub_semver/pub_semver.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../../scripts/src/staging.dart';
import '../../scripts/src/workspace_packages.dart';

const _preflight = '.github/workflows/preflight.yml';

void main() {
  // `dart_apitool` checks that the version bump is large enough for the API
  // changes it finds. A new major version permits every breaking change, so a
  // baseline from the previous major version cannot fail the check. That is
  // correct while `X.0.0` is being prepared and wrong for every later version
  // of the `X` line.
  group('the API baseline', () {
    test('can reject a breaking change in every package version', () {
      final baseline = _apiBaseline();

      for (final package in publishableAckPackages) {
        final pubspec = 'packages/$package/pubspec.yaml';
        final version = Version.parse(
          readPubspecVersion(File(pubspec).readAsStringSync())!,
        );

        expect(
          _guardsBreakingChanges(
            baseline: baseline,
            version: version,
            incomplete: incompleteAckReleases,
          ),
          isTrue,
          reason:
              'API_BASELINE_VERSION in $_preflight is $baseline, but $pubspec '
              'declares $version. Across a major version the API check '
              'accepts every breaking change. Raise API_BASELINE_VERSION to '
              'the latest stable ${version.major}.x release. PUBLISHING.md '
              'covers the release that replaces an incomplete '
              '${version.major}.0.0.',
        );
      }
    });

    test('is a stable version', () {
      expect(
        _apiBaseline().isPreRelease,
        isFalse,
        reason:
            'dart_apitool skips the version check when the old version is a '
            'prerelease',
      );
    });
  });

  group('the baseline rule', () {
    bool guards(
      String baseline,
      String version, {
      Set<String> incomplete = const {},
    }) => _guardsBreakingChanges(
      baseline: Version.parse(baseline),
      version: Version.parse(version),
      incomplete: incomplete,
    );

    test('accepts the previous major while a new major is prepared', () {
      expect(guards('1.7.0', '2.0.0-beta.5'), isTrue);
      expect(guards('1.7.0', '2.0.0-rc.1'), isTrue);
    });

    test('accepts the previous major for the stable major release', () {
      expect(guards('1.7.0', '2.0.0'), isTrue);
    });

    test('rejects the previous major after the stable major release', () {
      expect(guards('1.7.0', '2.0.1'), isFalse);
      expect(guards('1.7.0', '2.1.0'), isFalse);
      expect(guards('1.7.0', '2.1.0-beta.1'), isFalse);
      expect(guards('1.7.0', '2.0.1-dev.1'), isFalse);
    });

    test('accepts a baseline from the same major version', () {
      expect(guards('2.0.0', '2.0.1'), isTrue);
      expect(guards('2.0.0', '2.1.0-beta.1'), isTrue);
      expect(guards('2.3.0', '2.4.0'), isTrue);
      expect(guards('2.4.0', '3.0.0-beta.1'), isTrue);
    });

    test('accepts the previous major for the patch that replaces an '
        'incomplete major release', () {
      // Some packages never published 2.0.0, so the API check has no 2.x
      // baseline to compare them against until 2.0.1 is complete.
      expect(guards('1.7.0', '2.0.1', incomplete: {'2.0.0'}), isTrue);
      expect(guards('1.7.0', '2.0.2', incomplete: {'2.0.0', '2.0.1'}), isTrue);

      expect(guards('1.7.0', '2.0.2', incomplete: {'2.0.0'}), isFalse);
      expect(guards('1.7.0', '2.1.0', incomplete: {'2.0.0'}), isFalse);
      expect(guards('1.7.0', '2.0.1', incomplete: {'1.7.1'}), isFalse);
    });
  });
}

/// Whether the API check against [baseline] can fail for a package at
/// [version].
///
/// `X.0.0` and its prereleases are the versions that may break the previous
/// major API, so they pass with any baseline. So does the patch version that
/// replaces an [incomplete] `X.0.0`.
bool _guardsBreakingChanges({
  required Version baseline,
  required Version version,
  required Set<String> incomplete,
}) {
  final opensMajorVersion =
      version.minor == 0 &&
      [
        for (var patch = 0; patch < version.patch; patch++)
          '${version.major}.0.$patch',
      ].every(incomplete.contains);

  return opensMajorVersion || baseline.major == version.major;
}

Version _apiBaseline() {
  final workflow = loadYaml(File(_preflight).readAsStringSync()) as Map;

  return Version.parse('${(workflow['env'] as Map)['API_BASELINE_VERSION']}');
}

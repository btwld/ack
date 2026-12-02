import 'dart:io';
import 'dart:isolate';

/// Keeps offline build fixtures on the same compatible toolchain as the tests.
///
/// The pub cache may contain Analyzer releases installed by other tools.
/// Letting each fixture resolve across the whole cache can pair an old
/// build_runner with an Analyzer release it cannot use.
final offlineBuildVersions = [
  for (final name in ['analyzer', 'build_runner'])
    '  $name: ${_resolvedVersion(name)}',
].join('\n');

String _resolvedVersion(String name) {
  final library = Isolate.resolvePackageUriSync(
    Uri.parse('package:$name/$name.dart'),
  )!;
  final pubspec = File.fromUri(library.resolve('../pubspec.yaml'));
  return RegExp(
    r'^version: (\S+)$',
    multiLine: true,
  ).firstMatch(pubspec.readAsStringSync())!.group(1)!;
}

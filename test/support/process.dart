import 'dart:io';

import 'package:test/test.dart';

/// The output of a child process, for the `reason` of an expectation on its
/// exit code. Without it, a child that fails for an unexpected reason leaves
/// only the exit code in the test log.
String processOutput(ProcessResult result) =>
    'stdout:\n${result.stdout}\nstderr:\n${result.stderr}';

/// The environment of this process without its `GIT_*` variables, for a child
/// process that works in a temporary repository.
///
/// Git exports `GIT_DIR` to hooks and to `rebase --exec`, and that variable
/// overrides the working directory. A git command that inherits it acts on the
/// checkout that runs the tests. Pass this map together with
/// `includeParentEnvironment: false`.
Map<String, String> environmentWithoutGit() => {
  for (final entry in Platform.environment.entries)
    if (!entry.key.startsWith('GIT_')) entry.key: entry.value,
};

/// Runs git in the temporary [repository], returns its standard output, and
/// fails the test unless it exits with 0.
///
/// The result does not depend on the identity, the signing, the hooks or the
/// ignore rules that the user configured.
String runGit(Directory repository, List<String> args) {
  final result = Process.runSync(
    'git',
    [
      ...['-c', 'user.name=Test', '-c', 'user.email=test@example.com'],
      ...['-c', 'commit.gpgSign=false', '-c', 'tag.gpgSign=false'],
      ...['-c', 'core.hooksPath=/dev/null'],
      ...['-c', 'core.excludesFile=/dev/null'],
      ...args,
    ],
    workingDirectory: repository.path,
    environment: environmentWithoutGit(),
    includeParentEnvironment: false,
  );
  expect(
    result.exitCode,
    0,
    reason: 'git ${args.join(' ')}\n${processOutput(result)}',
  );

  return result.stdout as String;
}

/// Runs [command] in [directory] and fails the test unless it exits with 0.
///
/// The command gets no `GIT_*` variable, because the Flutter launcher runs
/// git in its own checkout and rebuilds its cache when the answer changes.
Future<void> runSuccessfully(
  Directory directory,
  String command,
  List<String> args,
) async {
  final result = await Process.run(
    command,
    args,
    workingDirectory: directory.path,
    environment: environmentWithoutGit(),
    includeParentEnvironment: false,
  );
  expect(
    result.exitCode,
    0,
    reason: '$command ${args.join(' ')}\n${processOutput(result)}',
  );
}

import 'dart:io';

import 'package:test/test.dart';

/// The output of a child process, for the `reason` of an expectation on its
/// exit code. Without it, a child that fails for an unexpected reason leaves
/// only the exit code in the test log.
String processOutput(ProcessResult result) =>
    'stdout:\n${result.stdout}\nstderr:\n${result.stderr}';

/// Runs [command] in [directory] and fails the test unless it exits with 0.
Future<void> runSuccessfully(
  Directory directory,
  String command,
  List<String> args,
) async {
  final result = await Process.run(
    command,
    args,
    workingDirectory: directory.path,
  );
  expect(
    result.exitCode,
    0,
    reason: '$command ${args.join(' ')}\n${processOutput(result)}',
  );
}

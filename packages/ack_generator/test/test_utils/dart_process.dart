import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// Runs `dart` with [arguments] in [directory], on the SDK that runs the tests.
///
/// A test that times out stops waiting for its futures, but an external process
/// keeps running. The process and its descendants are therefore stopped when
/// the test ends. `dart run build_runner` needs the descendants: it compiles
/// and runs the build script in processes of their own.
Future<ProcessResult> runDart(
  Directory directory,
  List<String> arguments,
) async {
  final process = await Process.start(
    Platform.resolvedExecutable,
    arguments,
    workingDirectory: directory.path,
  );
  // As Process.run does, so that no command waits for input.
  unawaited(process.stdin.close());
  var exited = false;
  var rootExited = false;
  unawaited(process.exitCode.then((_) => rootExited = true));
  addTearDown(() async {
    if (exited) return;
    // The ID of an exited process may already belong to another process.
    if (!rootExited) await _killTree(process.pid);
    await process.exitCode;
  });
  final (stdout, stderr, exitCode) = await (
    process.stdout.transform(systemEncoding.decoder).join(),
    process.stderr.transform(systemEncoding.decoder).join(),
    process.exitCode,
  ).wait;
  exited = true;
  return ProcessResult(process.pid, exitCode, stdout, stderr);
}

/// Expects that [command] exited with code 0, and prints its output if not.
void expectSuccess(ProcessResult result, String command) {
  expect(
    result.exitCode,
    0,
    reason:
        '$command failed\nSTDOUT:\n${result.stdout}\nSTDERR:\n${result.stderr}',
  );
}

/// Kills the process [root] and every process below it.
Future<void> _killTree(int root) async {
  if (Platform.isWindows) {
    await Process.run('taskkill', ['/PID', '$root', '/T', '/F']);
    return;
  }
  // Read the whole tree first: a child of a killed process loses its parent ID.
  final table = await Process.run('ps', ['-A', '-o', 'pid=', '-o', 'ppid=']);
  final children = <int, List<int>>{};
  for (final line in const LineSplitter().convert(table.stdout as String)) {
    final [pid, parent] = line.trim().split(RegExp(r'\s+'));
    children.putIfAbsent(int.parse(parent), () => []).add(int.parse(pid));
  }
  final tree = [root];
  for (var index = 0; index < tree.length; index++) {
    tree.addAll(children[tree[index]] ?? const []);
  }
  for (final pid in tree) {
    Process.killPid(pid, ProcessSignal.sigkill);
  }
}

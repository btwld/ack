import 'dart:io';

import 'package:test/test.dart';

import '../support/process.dart';

void main() {
  // Git exports these variables to a commit hook, so running the tests from
  // one must not write into the repository that they name.
  for (final path in const [
    'test/scripts/publish_dry_run_test.dart',
    'test/scripts/verify_release_tag_test.dart',
  ]) {
    test('$path leaves the repository of the caller unchanged', () async {
      final caller = Directory.systemTemp.createTempSync('ack-git-caller-');
      addTearDown(() => caller.deleteSync(recursive: true));
      File('${caller.path}/tracked.txt').writeAsStringSync('tracked\n');
      runGit(caller, ['init', '--initial-branch=caller']);
      runGit(caller, ['add', '.']);
      runGit(caller, ['commit', '--message=Caller']);
      final before = _state(caller);

      final result = await Process.run(
        Platform.resolvedExecutable,
        [path],
        environment: {
          'GIT_DIR': '${caller.path}/.git',
          'GIT_INDEX_FILE': '${caller.path}/.git/index',
        },
      );

      expect(_state(caller), before, reason: processOutput(result));
      expect(result.exitCode, 0, reason: processOutput(result));
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}

/// The branch, the refs and the staged files of [repository].
String _state(Directory repository) => [
  for (final args in const [
    ['symbolic-ref', 'HEAD'],
    ['for-each-ref'],
    ['ls-files', '--stage'],
  ])
    runGit(repository, args),
].join();

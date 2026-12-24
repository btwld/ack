@TestOn('!windows')
library;

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'dart_process.dart';

/// Whether [pid] still runs. An exited process that nobody collected is gone.
Future<bool> _isRunning(String pid) async {
  final result = await Process.run('ps', ['-o', 'stat=', '-p', pid]);
  final state = '${result.stdout}'.trim();
  return state.isNotEmpty && !state.startsWith('Z');
}

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ack_dart_process_');
    addTearDown(() => directory.delete(recursive: true));
  });

  test('returns the exit code and both output streams', () async {
    File(p.join(directory.path, 'main.dart')).writeAsStringSync('''
import 'dart:io';

void main(List<String> arguments) {
  stdout.write('out \${arguments.single} \${Directory.current.path}');
  stderr.write('err');
  exitCode = 3;
}
''');
    final result = await runDart(directory, ['main.dart', 'first']);
    expect(result.exitCode, 3);
    expect(result.stdout, 'out first ${directory.resolveSymbolicLinksSync()}');
    expect(result.stderr, 'err');
  });

  test(
    'gives the command no input, so one that reads it returns',
    () async {
      File(p.join(directory.path, 'main.dart')).writeAsStringSync('''
import 'dart:io';

void main() {
  stdout.write('read \${stdin.readLineSync()}');
}
''');
      final result = await runDart(directory, ['main.dart']);
      expect(result.stdout, 'read null');
    },
    // A command that waits for input fails here, not at the default limit.
    timeout: const Timeout(Duration(seconds: 20)),
  );

  test('stops a process that outlives its test, with its children', () async {
    File(p.join(directory.path, 'main.dart')).writeAsStringSync('''
import 'dart:io';

Future<void> main() async {
  final child = await Process.start('sleep', ['120']);
  File('pids.tmp').writeAsStringSync('\$pid \${child.pid}');
  File('pids.tmp').renameSync('pids');
  sleep(const Duration(minutes: 2));
}
''');
    final pids = File(p.join(directory.path, 'pids'));

    // Tear-downs run in reverse order, so this one checks after `runDart`
    // cleaned up.
    addTearDown(() async {
      for (final pid in pids.readAsStringSync().split(' ')) {
        expect(await _isRunning(pid), isFalse, reason: 'process $pid');
      }
    });
    unawaited(runDart(directory, ['main.dart']));
    while (!pids.existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    for (final pid in pids.readAsStringSync().split(' ')) {
      expect(await _isRunning(pid), isTrue, reason: 'process $pid');
    }
  });
}

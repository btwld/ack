import 'dart:io';

import 'package:test/test.dart';

import '../support/process.dart';

void main() {
  test('additive mode changes only the API version check mode', () async {
    final fakeBin = Directory.systemTemp.createTempSync('ack-api-mode-');
    final workingDirectory = Directory.systemTemp.createTempSync(
      'ack-api-mode-report-',
    );
    addTearDown(() => fakeBin.deleteSync(recursive: true));
    addTearDown(() => workingDirectory.deleteSync(recursive: true));
    final arguments = File('${workingDirectory.path}/arguments.txt');
    _writeExecutable(fakeBin, 'dart', '''#!/bin/sh
if [ "\$3" = "activate" ]; then exit 0; fi
printf '%s\\n' "\$@" > '${arguments.path}'
exit 23
''');
    final scriptPath = File('scripts/api_check.dart').absolute.path;
    final environment = {
      ...Platform.environment,
      'PATH': '${fakeBin.path}:/usr/bin:/bin',
    };

    final additive = await Process.run(
      Platform.resolvedExecutable,
      [scriptPath, 'ack', '1.6.2', '--allow-additive'],
      workingDirectory: workingDirectory.path,
      environment: environment,
    );
    expect(additive.exitCode, 1, reason: processOutput(additive));
    expect(arguments.readAsStringSync(), contains('onlyBreakingChanges'));

    final strict = await Process.run(
      Platform.resolvedExecutable,
      [scriptPath, 'ack', '1.6.2'],
      workingDirectory: workingDirectory.path,
      environment: environment,
    );
    expect(strict.exitCode, 1, reason: processOutput(strict));
    expect(
      arguments.readAsStringSync(),
      isNot(contains('onlyBreakingChanges')),
    );
  }, skip: Platform.isWindows ? 'Uses POSIX test executables.' : false);

  test('a baseline before the first release of a package is skipped', () async {
    final result = await _checkWithFailingActivation('ack_mcp_dart', '1.2.0');

    expect(result.exitCode, 0, reason: processOutput(result));
    expect(result.stdout, contains('ack_mcp_dart first releases in 1.3.0'));
    expect(result.stderr, isEmpty);
  }, skip: Platform.isWindows ? 'Uses POSIX test executables.' : false);

  // The first release itself is a baseline, so the check must reach the
  // activation instead of skipping the package.
  test('an activation failure stops the check at the first release', () async {
    final result = await _checkWithFailingActivation('ack_mcp_dart', '1.3.0');

    expect(result.exitCode, 1, reason: processOutput(result));
    expect(result.stderr, contains('Unable to activate dart_apitool'));
    expect(result.stdout, isNot(contains('Checking ack_mcp_dart package')));
  }, skip: Platform.isWindows ? 'Uses POSIX test executables.' : false);

  test('stale reports do not satisfy the current API check', () async {
    final fakeBin = Directory.systemTemp.createTempSync('ack-api-check-');
    final workingDirectory = Directory.systemTemp.createTempSync(
      'ack-api-report-',
    );
    addTearDown(() => fakeBin.deleteSync(recursive: true));
    addTearDown(() => workingDirectory.deleteSync(recursive: true));

    _writeExecutable(fakeBin, 'dart', '#!/bin/sh\nexit 0\n');
    final staleReport = File(
      '${workingDirectory.path}/api-compat-ack-vs-1.0.0.md',
    )..writeAsStringSync('stale report');
    final scriptPath = File('scripts/api_check.dart').absolute.path;

    final result = await Process.run(
      Platform.resolvedExecutable,
      [scriptPath, 'ack', '1.0.0'],
      workingDirectory: workingDirectory.path,
      environment: {
        ...Platform.environment,
        'PATH': '${fakeBin.path}:/usr/bin:/bin',
      },
    );

    expect(result.exitCode, 1, reason: processOutput(result));
    expect(result.stderr, contains('did not create'));
    expect(staleReport.existsSync(), isFalse);
  }, skip: Platform.isWindows ? 'Uses POSIX test executables.' : false);
}

/// Runs the API check with a `dart` executable that always fails, so the check
/// cannot activate `dart_apitool`.
Future<ProcessResult> _checkWithFailingActivation(
  String package,
  String baseline,
) {
  final fakeBin = Directory.systemTemp.createTempSync('ack-api-check-');
  addTearDown(() => fakeBin.deleteSync(recursive: true));
  _writeExecutable(fakeBin, 'dart', '#!/bin/sh\nexit 23\n');

  return Process.run(
    Platform.resolvedExecutable,
    ['scripts/api_check.dart', package, baseline],
    environment: {
      ...Platform.environment,
      'PATH': '${fakeBin.path}:/usr/bin:/bin',
    },
  );
}

void _writeExecutable(Directory directory, String name, String contents) {
  final file = File('${directory.path}/$name')..writeAsStringSync(contents);
  final chmod = Process.runSync('chmod', ['+x', file.path]);
  expect(chmod.exitCode, 0);
}

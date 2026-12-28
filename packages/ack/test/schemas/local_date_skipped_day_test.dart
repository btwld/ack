@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  // Each zone moved across the International Date Line and has no such day.
  for (final (zone, skipped, next) in [
    ('Pacific/Apia', '2011-12-30', '2011-12-31'),
    ('Pacific/Kiritimati', '1994-12-31', '1995-01-01'),
  ]) {
    test('rejects $skipped, which $zone skipped', () async {
      final result = await Process.run(
        Platform.resolvedExecutable,
        ['run', 'test/fixtures/skipped_local_date.dart', skipped, next],
        environment: {'TZ': zone},
      );
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    });
  }
}

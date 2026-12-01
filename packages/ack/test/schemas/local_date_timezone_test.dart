@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  for (final (zone, date) in [
    ('Africa/Cairo', '2024-04-26'),
    ('America/Santiago', '2024-09-08'),
  ]) {
    test('round trips $date in $zone when midnight is skipped', () async {
      final result = await Process.run(
        Platform.resolvedExecutable,
        ['run', 'test/fixtures/local_date_codec.dart', date],
        environment: {'TZ': zone},
      );
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    });
  }
}

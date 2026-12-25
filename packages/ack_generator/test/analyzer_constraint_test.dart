import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('ack_generator supports Analyzer 13.3 through 14 and build 4 and 5', () {
    final pubspec = File(
      p.join(
        Directory.current.path.endsWith('ack_generator')
            ? Directory.current.path
            : p.join(Directory.current.path, 'packages', 'ack_generator'),
        'pubspec.yaml',
      ),
    ).readAsStringSync();

    expect(pubspec, contains("analyzer: '>=13.3.0 <15.0.0'"));
    expect(pubspec, contains("build: '>=4.0.0 <6.0.0'"));
  });
}

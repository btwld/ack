import 'package:test/test.dart';

import '../../scripts/src/release_changelog.dart';

void main() {
  group('hasVersionHeading', () {
    test('matches a plain version heading', () {
      expect(hasVersionHeading('## 1.0.0', version: '1.0.0'), isTrue);
    });

    test('matches a bracketed version heading with a date', () {
      expect(
        hasVersionHeading('## [2.0.0] - 2026-01-01', version: '2.0.0'),
        isTrue,
      );
    });

    test('rejects a prerelease heading for a stable version', () {
      expect(hasVersionHeading('## 1.0.0-beta.1', version: '1.0.0'), isFalse);
    });

    test('rejects a changelog without the requested version', () {
      expect(hasVersionHeading('## 1.0.1', version: '1.0.0'), isFalse);
    });
  });
}

import 'package:ack/ack.dart';
import 'package:test/test.dart';

import 'support/draft_2020_12_fixtures.dart';

Future<void> main() async {
  final documents = await readDraft2020Remotes();
  final required = await readDraft2020Cases('required');

  group('official draft 2020-12 complete required suite', () {
    for (final MapEntry(key: filename, value: groups) in required.entries) {
      for (final group in groups) {
        test('$filename: ${group['description']}', () {
          final schema = Ack.fromJsonSchema(
            group['schema']!,
            baseUri: Uri.parse(
              'http://localhost:1234/draft2020-12/__case__.json',
            ),
            documents: documents,
          );
          final roundTrip = Ack.fromJsonSchema(schema.toJsonSchema());
          for (final example in group['tests']! as List) {
            final testCase = example as Map<String, Object?>;
            final expected = testCase['valid'] as bool;
            expect(
              schema.safeParse(testCase['data']).isOk,
              expected,
              reason: testCase['description'] as String,
            );
            expect(
              schema.safeEncode(testCase['data']).isOk,
              expected,
              reason: 'encode: ${testCase['description']}',
            );
            expect(
              roundTrip.safeParse(testCase['data']).isOk,
              expected,
              reason: 'export: ${testCase['description']}',
            );
          }
        });
      }
    }
  });
}

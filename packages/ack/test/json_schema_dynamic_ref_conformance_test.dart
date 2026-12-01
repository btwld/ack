import 'package:ack/ack.dart';
import 'package:test/test.dart';

import 'support/draft_2020_12_fixtures.dart';

Future<void> main() async {
  final required = await readDraft2020Cases('required');
  final groups = <Map<String, Object?>>[
    for (final filename in [
      'dynamicRef.json',
      'unevaluatedProperties.json',
      'unevaluatedItems.json',
    ])
      for (final group in required[filename]!)
        if (filename == 'dynamicRef.json' ||
            (group['description'] as String).contains(r'$dynamicRef'))
          {...group, 'description': '$filename: ${group['description']}'},
  ];
  final documents = await readDraft2020Remotes();

  group('official 2020-12 dynamicRef validation', () {
    for (final group in groups) {
      test(group['description']! as String, () {
        final schema = Ack.fromJsonSchema(
          group['schema']!,
          baseUri: Uri.parse(
            'http://localhost:1234/draft2020-12/__dynamic_ref_test__.json',
          ),
          documents: documents,
        );
        final exported = Ack.fromJsonSchema(schema.toJsonSchema());
        for (final example
            in (group['tests']! as List).cast<Map<String, Object?>>()) {
          final value = example['data'];
          final expected = example['valid'] as bool;
          final reason = example['description'] as String;
          expect(schema.safeParse(value).isOk, expected, reason: reason);
          expect(schema.safeEncode(value).isOk, expected, reason: reason);
          expect(exported.safeParse(value).isOk, expected, reason: reason);
        }
      });
    }
  });
}

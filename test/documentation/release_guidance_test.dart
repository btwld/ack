import 'dart:io';

import 'package:test/test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  test(
    'reference and skills describe the stable schema names and semantics',
    () {
      final reference = _read('docs/api-reference/index.mdx');
      final skill = _read('plugins/ack/skills/using-ack/SKILL.md');
      for (final text in [reference, skill]) {
        expect(text, isNot(contains('`url')), reason: 'Use the URI rule.');
        expect(text, contains('DateTime(year, month, day)'));
      }
      expect(skill, isNot(contains('echoes the whole input')));
      expect(skill, isNot(contains('got "2026-13-45"')));
      expect(
        _read(
          'plugins/ack/skills/ack-provider-schemas/references/gemini-api.md',
        ),
        contains('DateTime(year, month, day)'),
      );

      final integration = _read('docs/guides/json-schema-integration.mdx');
      expect(
        integration,
        contains(r'^(?:[01][0-9]\|2[0-3]):[0-5][0-9]:[0-5][0-9]$'),
      );
      expect(integration, isNot(contains('`format: time`')));
      for (final name in ['minItems', 'maxItems']) {
        expect(integration, contains('| [`$name(n)`]'));
      }
      final builder = _read('packages/ack_json_schema_builder/README.md');
      expect(builder, contains('`.minItems()` / `.maxItems()`'));
      expect(builder, isNot(contains('String and array support')));

      final generator = _read('packages/ack_generator/README.md');
      final schemaSkill = _read(
        'plugins/ack/skills/using-ack/references/json-schema.md',
      );
      for (final text in [generator, schemaSkill]) {
        expect(text, contains('code points'));
        expect(text, isNot(contains('UTF-16')));
      }
      expect(schemaSkill, contains('schema.toSchemaModel().allWarnings'));
      expect(schemaSkill, isNot(contains('#262')));
      expect(
        _read(
          'plugins/ack/skills/build-data-classes-with-ack/references/schema-first.md',
        ),
        contains('toSchemaModel().allWarnings'),
      );
      expect(
        _read('docs/guides/custom-validation.mdx'),
        contains('Constraints not met: Price must be greater than zero.'),
      );
      expect(
        _read('docs/guides/flutter-form-validation.mdx'),
        contains('Constraints not met: Invalid email format'),
      );
    },
  );

  test('migration guide gives the NFKC opt-in for international formats', () {
    final guide = _read('docs/getting-started/migration-guide.mdx');
    final row = guide.split('\n').singleWhere((line) => line.contains('NFKC'));
    expect(row, startsWith('|'));
    expect(row, contains('`unicodeNormalizer: nfkc`'));
    expect(row, contains('`package:unorm_dart`'));
  });

  test('builder import guidance lists the Unicode normalizer parameter', () {
    final guide = _read('docs/guides/json-schema-integration.mdx');
    expect(
      guide,
      contains(
        '`toAckSchema({baseUri, documents, assertFormats, unicodeNormalizer})`',
      ),
    );
  });
}

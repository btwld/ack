import 'package:ack/ack.dart';
import 'package:ack_json_schema_builder/ack_json_schema_builder.dart';
import 'package:json_schema_builder/json_schema_builder.dart' as jsb;
import 'package:test/test.dart';

void main() {
  test('builder bridge forwards the Unicode normalizer', () {
    final model = jsb.Schema.fromMap({
      'type': 'string',
      'format': 'idn-hostname',
    });
    const fullWidth = 'ｅｘａｍｐｌｅ.com';
    expect(
      model.toAckSchema(assertFormats: true).safeParse(fullWidth).isFail,
      isTrue,
    );

    final normalized = model.toAckSchema(
      assertFormats: true,
      unicodeNormalizer: (value) => value.replaceAll('ｅｘａｍｐｌｅ', 'example'),
    );
    expect(normalized.safeParse(fullWidth).isOk, isTrue);
  });

  test('imports builder models, including referenced documents', () {
    final AckSchema<Object, Object> strict =
        jsb.Schema.fromMap({r'$ref': 'types.json'}).toAckSchema(
          baseUri: Uri.parse('https://example.test/root.json'),
          documents: {
            Uri.parse('types.json'): jsb.Schema.object(
              properties: {'name': jsb.Schema.string()},
              required: ['name'],
            ),
          },
        );
    expect(strict.safeParse({'name': 'Ada'}).isOk, isTrue);
    expect(strict.safeParse({}).isFail, isTrue);
  });

  test('builder bridge resolves a relative reference against baseUri', () {
    final model = jsb.Schema.fromMap({r'$ref': 'types.json'});
    final documents = {
      Uri.parse('https://example.test/types.json'): jsb.Schema.object(
        properties: {'name': jsb.Schema.string()},
        required: ['name'],
      ),
    };

    final schema = model.toAckSchema(
      baseUri: Uri.parse('https://example.test/root.json'),
      documents: documents,
    );
    expect(schema.safeParse({'name': 'Ada'}).isOk, isTrue);
    expect(schema.safeParse({}).isFail, isTrue);

    // The reference only reaches the document through the base URI.
    expect(
      () => model.toAckSchema(documents: documents),
      throwsA(isA<JsonSchemaImportException>()),
    );
  });

  test('builder bridge forwards the format assertion policy', () {
    final model = jsb.Schema.fromMap({'type': 'string', 'format': 'email'});
    expect(model.toAckSchema().safeParse('not an email').isOk, isTrue);

    final asserted = model.toAckSchema(assertFormats: true);
    expect(asserted.safeParse('ada@example.com').isOk, isTrue);
    expect(asserted.safeParse('not an email').isFail, isTrue);
  });

  test(
    'builder exports preserve 2020-12 by default and expose Draft-7 lowering',
    () {
      final imported = Ack.fromJsonSchema({'type': 'string', 'minLength': 2});
      final exported = imported.toJsonSchemaBuilder().value as Map;
      final legacy = imported.toJsonSchemaBuilderDraft7().value as Map;

      expect(exported['type'], 'string');
      expect(
        exported[r'$schema'],
        'https://json-schema.org/draft/2020-12/schema',
      );
      expect(legacy['definitions'], isA<Map<String, Object?>>());
      expect(legacy[r'$schema'], isNull);
    },
  );
}

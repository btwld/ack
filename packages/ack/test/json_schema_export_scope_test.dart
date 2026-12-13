import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  test('a reused map keeps each schema scope and its annotation data', () {
    const shared = {r'$ref': 'download.json'};
    const text = {r'$id': 'https://example.test/text', 'type': 'string'};
    const number = {r'$id': 'https://example.test/number', 'type': 'integer'};
    final schema = Ack.fromJsonSchema(
      {
        'type': 'object',
        'properties': {
          for (final key in ['a', 'b'])
            key: {
              r'$id': 'https://example.test/$key/',
              'allOf': [shared],
            },
        },
        'default': shared,
        'examples': [shared],
      },
      baseUri: Uri.parse('https://example.test/root'),
      documents: {
        Uri.parse('a/download.json'): text,
        Uri.parse('https://example.test/a/download.json'): text,
        Uri.parse('b/download.json'): number,
      },
    );

    final exported = schema.toJsonSchema();
    expect(exported[r'$defs'], {
      '_ack_document_0': text,
      '_ack_document_1': number,
    });
    final restored = Ack.fromJsonSchema(exported);
    expect(restored.safeParse({'a': 'ok', 'b': 1}).isOk, isTrue);
    expect(restored.safeParse({'a': 1, 'b': 'ok'}).isFail, isTrue);
    expect(exported['default'], shared);

    // Changing one exported occurrence must leave the other occurrences and
    // subsequent exports untouched.
    (exported['default']! as Map<String, Object?>)[r'$ref'] = 'changed';
    expect(exported['examples'], [shared]);
    expect(schema.toJsonSchema()['default'], shared);
  });
}

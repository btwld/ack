import 'package:ack/ack.dart';
import 'package:ack_firebase_ai/ack_firebase_ai.dart';
import 'package:firebase_ai/firebase_ai.dart' as firebase_ai;
import 'package:test/test.dart';

import 'support/firebase_ai_response_json_schema_cases.dart';
import 'support/fixture_files.dart';

void main() {
  final fixtures = FixtureDirectory('firebase_ai_response_json_schema');
  final cases = firebaseAiResponseJsonSchemaCases();

  group('Firebase AI responseJsonSchema fixtures', () {
    test('manifest tracks every generated case and feature', () {
      expect(fixtures.manifest['fixtureCount'], cases.length);
      expect(fixtures.manifest['fixtures'], [
        for (final schemaCase in cases)
          {
            'id': schemaCase.id,
            'name': schemaCase.name,
            'source': schemaCase.source,
            'features': schemaCase.features,
            'fixture': '${schemaCase.id}.json',
          },
      ]);
      expect(
        fixtures.manifest['featureCoverage'],
        featureCoverage([
          for (final schemaCase in cases)
            (id: schemaCase.id, features: schemaCase.features),
        ]),
      );
      expect(fixtures.fileNames, {
        'manifest.json',
        for (final schemaCase in cases) '${schemaCase.id}.json',
      });
    });

    for (final schemaCase in cases) {
      test('${schemaCase.source} ${schemaCase.name}', () {
        final jsonSchema = schemaCase.buildJsonSchema();

        expectMatchesFixture(jsonSchema, fixtures.jsonSchemaFor(schemaCase.id));
        if (schemaCase is AckSchemaResponseJsonSchemaCase) {
          expect(jsonSchema, schemaCase.schema.toJsonSchema());
        }
        _expectGenerationConfigKeeps(jsonSchema);
      });
    }
  });

  test('imported Draft 2020-12 schema keeps its resources and dialect', () {
    const document = {
      r'$schema': 'https://json-schema.org/draft/2020-12/schema',
      r'$id': 'https://example.test/point',
      'type': 'array',
      'prefixItems': [
        {r'$ref': r'#/$defs/coordinate'},
        {r'$ref': r'#/$defs/coordinate'},
      ],
      'items': false,
      r'$defs': {
        'coordinate': {'type': 'number'},
      },
    };

    final jsonSchema = Ack.fromJsonSchema(document)
        .toFirebaseAiResponseJsonSchema();

    expectMatchesFixture(jsonSchema, document);
    _expectGenerationConfigKeeps(jsonSchema);
  });
}

void _expectGenerationConfigKeeps(Map<String, Object?> jsonSchema) {
  final configJson = firebase_ai.GenerationConfig(
    responseMimeType: 'application/json',
    responseJsonSchema: jsonSchema,
  ).toJson();

  expect(configJson['responseMimeType'], 'application/json');
  expect(configJson['responseJsonSchema'], jsonSchema);
}

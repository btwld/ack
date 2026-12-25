import 'package:test/test.dart';

import 'support/firebase_ai_native_schema_cases.dart';
import 'support/firebase_ai_response_json_schema_cases.dart';
import 'support/fixture_files.dart';

void main() {
  group('Firebase AI native schema fixtures', () {
    for (final family in FirebaseAiNativeSchemaFixtureFamily.values) {
      group(family.fixtureDirectoryName, () {
        final fixtures = FixtureDirectory(family.fixtureDirectoryName);
        final cases = firebaseAiNativeSchemaCases(family);

        // The manifest is generated from `cases`, so it cannot show that a
        // family skips an adapter case.
        test('covers every Ack adapter case', () {
          expect(cases.map((schemaCase) => schemaCase.id), [
            for (final ackCase in firebaseAiResponseJsonSchemaCases())
              ackCase.id,
          ]);
        });

        test('manifest tracks every case and feature', () {
          final manifest = fixtures.manifest;
          expect(manifest['sourcePackage'], 'firebase_ai');
          expect(manifest['sourceVersion'], firebaseAiPackageVersion());
          expect(manifest['sourceClass'], family.sourceClass);
          expect(manifest['fixtureCount'], cases.length);
          expect(manifest['fixtures'], [
            for (final schemaCase in cases)
              {
                'id': schemaCase.id,
                'name': schemaCase.name,
                'source': schemaCase.source,
                'features': schemaCase.features,
                'status': schemaCase.status,
                'comparison': schemaCase.comparison,
                if (schemaCase.isGenerated)
                  'fixture': '${schemaCase.id}.json'
                else
                  'unsupportedReason': schemaCase.unsupportedReason,
              },
          ]);
          expect(
            manifest['featureCoverage'],
            featureCoverage([
              for (final schemaCase in cases)
                (id: schemaCase.id, features: schemaCase.features),
            ]),
          );
          expect(fixtures.fileNames, {
            'manifest.json',
            for (final schemaCase in cases)
              if (schemaCase.isGenerated) '${schemaCase.id}.json',
          });
        });

        for (final schemaCase in cases.where((c) => c.isGenerated)) {
          test('${schemaCase.source} ${schemaCase.name}', () {
            expectMatchesFixture(
              schemaCase.buildJsonSchema(),
              fixtures.jsonSchemaFor(schemaCase.id),
            );
          });
        }
      });
    }
  });
}

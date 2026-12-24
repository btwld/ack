import 'package:test/test.dart';

import 'support/firebase_ai_native_schema_cases.dart';
import 'support/fixture_files.dart';

void main() {
  test('native schemas match Ack output only where classified as exact', () {
    final ackFixtures = FixtureDirectory('firebase_ai_response_json_schema');

    for (final family in FirebaseAiNativeSchemaFixtureFamily.values) {
      for (final nativeCase in firebaseAiNativeSchemaCases(family)) {
        final reason = '${family.sourceClass} ${nativeCase.id}';
        if (!nativeCase.isGenerated) {
          expect(
            nativeCase.comparisonEnum,
            FirebaseAiSchemaComparison.unsupportedByFirebaseSchema,
            reason: reason,
          );
          continue;
        }

        final ackJson = ackFixtures.jsonSchemaFor(nativeCase.id);
        expect(
          nativeCase.buildJsonSchema(),
          switch (nativeCase.comparisonEnum) {
            FirebaseAiSchemaComparison.exact => ackJson,
            FirebaseAiSchemaComparison.equivalent ||
            FirebaseAiSchemaComparison.adapterTransformNeeded ||
            FirebaseAiSchemaComparison.backendLimited => isNot(ackJson),
            FirebaseAiSchemaComparison.unsupportedByFirebaseSchema => fail(
              '$reason has a native schema but is classified as unsupported.',
            ),
          },
          reason: reason,
        );
      }
    }
  });
}

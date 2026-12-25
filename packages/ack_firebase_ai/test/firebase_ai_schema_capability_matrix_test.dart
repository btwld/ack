import 'package:test/test.dart';

import 'support/firebase_ai_native_schema_cases.dart';
import 'support/fixture_files.dart';

void main() {
  // The manifests are generated from the case tables, so regenerating them
  // hides a changed classification. These are the ones a reader relies on.
  test('records known provider-specific classifications', () {
    FirebaseAiSchemaComparison comparison(
      FirebaseAiNativeSchemaFixtureFamily family,
      String id,
    ) =>
        firebaseAiNativeSchemaCases(family)
            .singleWhere((schemaCase) => schemaCase.id == id)
            .comparisonEnum;

    const schema = FirebaseAiNativeSchemaFixtureFamily.schema;
    const jsonSchema = FirebaseAiNativeSchemaFixtureFamily.jsonSchema;

    expect(
      comparison(schema, 'ack_schema_string_literal'),
      FirebaseAiSchemaComparison.adapterTransformNeeded,
    );
    expect(
      comparison(schema, 'ack_schema_recursive_lazy_ref'),
      FirebaseAiSchemaComparison.unsupportedByFirebaseSchema,
    );
    expect(
      comparison(jsonSchema, 'ack_schema_recursive_lazy_ref'),
      FirebaseAiSchemaComparison.backendLimited,
    );
    expect(
      comparison(jsonSchema, 'schema_model_allof'),
      FirebaseAiSchemaComparison.unsupportedByFirebaseSchema,
    );
    expect(
      comparison(jsonSchema, 'schema_model_boolean_const'),
      FirebaseAiSchemaComparison.unsupportedByFirebaseSchema,
    );
  });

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

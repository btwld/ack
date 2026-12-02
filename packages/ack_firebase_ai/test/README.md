# ack_firebase_ai tests

Contributor instructions for the `ack_firebase_ai` test suite. For usage, see the [package README](../README.md).

## Live Contract Test

The normal test suite does not call Firebase. To verify the adapter against a real Firebase AI project, run the opt-in live test with Firebase app credentials:

```bash
firebase projects:list
firebase apps:list --project <project-id>
gcloud services enable firebasevertexai.googleapis.com --project <project-id>
```

Use a Firebase Web app's SDK config for the environment values below. The project also needs Firebase AI Logic configured for the selected backend.

```bash
ACK_FIREBASE_AI_LIVE=1 \
ACK_FIREBASE_AI_BACKEND=google_ai \
ACK_FIREBASE_AI_MODEL=gemini-3.5-flash \
FIREBASE_API_KEY=... \
FIREBASE_PROJECT_ID=... \
FIREBASE_APP_ID=... \
FIREBASE_MESSAGING_SENDER_ID=... \
flutter test test/live_firebase_ai_response_json_schema_test.dart
```

The test uses `GenerationConfig.responseJsonSchema`, sends real Gemini requests,
decodes each response, and validates it with the same Ack schema. It covers
nested objects/lists, `anyOf`, nullable fields, transformed date output,
union-owned discriminators, and `Ack.any()` payloads. By default it uses
Firebase AI's Gemini Developer API backend with `gemini-3.5-flash`. Set
`ACK_FIREBASE_AI_MODEL` to test a different 3.x model, for example
`gemini-3-flash-preview` when the default model is temporarily high-demand.

The same values can also be passed with `flutter test --dart-define=...`. Use the Firebase app values from your FlutterFire-generated `DefaultFirebaseOptions.currentPlatform` or Firebase console app settings. To run the live test against the Vertex AI backend, set:

```bash
ACK_FIREBASE_AI_BACKEND=vertex_ai \
FIREBASE_AI_LOCATION=global
```

## Fixture Golden Tests

The committed fixture tests are the normal adapter contract and do not require
Firebase credentials. They compare Ack conversion output against JSON fixtures
under `test/fixtures/firebase_ai_response_json_schema/`, capture Firebase SDK
`Schema.toJson()` and `JSONSchema.toJson()` native fixture output, and verify
the same maps serialize through Firebase AI's
`GenerationConfig.responseJsonSchema`.

Regenerate the fixtures after an intentional schema-output change:

```bash
dart run tool/generate_firebase_ai_response_json_schema_fixtures.dart
```

From the workspace root, the same generator is available through Melos:

```bash
dart run melos run firebase-ai-fixtures
```

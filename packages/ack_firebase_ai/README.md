# ack_firebase_ai

Firebase AI (Gemini) structured-output adapter for [Ack](https://pub.dev/packages/ack): it renders an Ack schema as the map that `GenerationConfig.responseJsonSchema` accepts.

[![pub package](https://img.shields.io/pub/v/ack_firebase_ai.svg)](https://pub.dev/packages/ack_firebase_ai)

## Installation

```yaml
dependencies:
  ack: ^2.0.0-beta.2
  ack_firebase_ai: ^2.0.0-beta.3
  firebase_ai: ^3.12.2
```

This package targets Firebase AI's map-based `responseJsonSchema` API for models that support JSON Schema structured output.

## Usage

Pass `toFirebaseAiResponseJsonSchema()` to `GenerationConfig`, then validate the response with the same schema. In a Flutter app that has initialized Firebase:

```dart
import 'dart:convert';

import 'package:ack/ack.dart';
import 'package:ack_firebase_ai/ack_firebase_ai.dart';
import 'package:firebase_ai/firebase_ai.dart';

Future<void> main() async {
  final userSchema = Ack.object({
    'name': Ack.string().minLength(2).maxLength(50),
    'email': Ack.string().email(),
    'age': Ack.integer().min(0).max(120).optional(),
  });

  // Assumes Firebase.initializeApp() has already run in your app startup.
  final model = FirebaseAI.googleAI().generativeModel(
    model: 'gemini-3.5-flash',
    generationConfig: GenerationConfig(
      responseMimeType: 'application/json',
      responseJsonSchema: userSchema.toFirebaseAiResponseJsonSchema(),
    ),
  );

  final response = await model.generateContent([
    Content.text(
      'Generate a JSON user profile with name, email, and optional age.',
    ),
  ]);

  final decoded = jsonDecode(response.text ?? 'null');
  final result = userSchema.safeParse(decoded);

  if (result.isOk) {
    final user = result.getOrThrow();
    print('Valid user: $user');
    return;
  }

  throw StateError(
    'Generated response did not match schema: ${result.getError()}',
  );
}
```

## Schema mapping

The adapter returns `AckSchema.toJsonSchema()` unchanged. Native Ack schemas use the Draft-7 representation. Imported Draft 2020-12 schemas keep their resources and dialect. The adapter does not lower or filter provider-specific keywords.

For how each Ack type and constraint maps to JSON Schema, see [JSON Schema Integration](https://concepta.dev/documentation/ack/guides/json-schema-integration#how-constraints-map-to-json-schema). These two cases need a note:

| Ack schema | JSON Schema output |
| --- | --- |
| `Ack.discriminated(...)` | `anyOf` with exact discriminator `const` branches |
| `Ack.any()` | JSON-compatible primitive, object and array branches |

`Ack.discriminated(...)` owns the discriminator. Branch schemas may omit the discriminator property. The schema model adds an exact `const` discriminator to each branch export.

```dart compile=firebase-shape
final shapeSchema = Ack.discriminated<Map<String, Object?>>(
  discriminatorKey: 'type',
  schemas: {
    'circle': Ack.object({'radius': Ack.double().positive()}),
    'square': Ack.object({'side': Ack.double().positive()}),
  },
);

final jsonSchema = shapeSchema.toFirebaseAiResponseJsonSchema();
```

The generated map contains `anyOf` branches with exact `type` literals. It does not emit OpenAPI-style `discriminator` metadata.

## Limitations

- Firebase serializes `responseJsonSchema` as a map, but Gemini supports a subset of JSON Schema and may ignore unsupported keywords.
- A response schema guides generation. It does not replace validation. Always validate generated JSON with the same Ack schema before you use it.
- Firebase cannot enforce custom refinements and transforms that JSON Schema cannot represent. Ack enforces them when you parse.
- Schema size counts toward the model input token budget. Keep response schemas focused on the shape you need back.

## Learn more

- [Ecosystem Integrations](https://concepta.dev/documentation/ack/guides/ecosystem-integrations)
- [JSON Schema Integration](https://concepta.dev/documentation/ack/guides/json-schema-integration)
- Run the adapter tests: see [test/README.md](test/README.md).

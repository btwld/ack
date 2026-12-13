# Ack

[![pub package](https://img.shields.io/pub/v/ack.svg)](https://pub.dev/packages/ack)
[![CI](https://github.com/btwld/ack/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/btwld/ack/actions/workflows/ci.yml?query=branch%3Amain)
[![Documentation](https://img.shields.io/badge/docs-documentation-blue)](https://docs.page/btwld/ack)

Ack is a schema validation library for Dart and Flutter. Ack is short for "acknowledge".

## Install

```bash
dart pub add ack:^2.0.0-beta.5
```

## Example

```dart compile=body
import 'package:ack/ack.dart';

final userSchema = Ack.object({
  'name': Ack.string().minLength(2).maxLength(50),
  'age': Ack.integer().min(0).max(120),
  'email': Ack.string().email().nullable(),
});

final result = userSchema.safeParse({
  'name': 'Ada',
  'age': 36,
  'email': 'ada@example.com',
});

if (result.isOk) {
  print('Welcome, ${result.getOrThrow()!['name']}');
} else {
  print(result.getError()); // one path: message line per failure
}
```

## Learn more

- [Quickstart](https://docs.page/btwld/ack/getting-started/quickstart-tutorial)
- [Model code generation](https://docs.page/btwld/ack/core-concepts/typesafe-schemas)
- [JSON Schema import and export](https://docs.page/btwld/ack/guides/json-schema-integration)
- [Migration guide](https://docs.page/btwld/ack/getting-started/migration-guide)
- [Full documentation](https://docs.page/btwld/ack)
- [AI agent index (llms.txt)](https://docs.page/btwld/ack/llms.txt)

## Related Packages

- [ack_generator](https://pub.dev/packages/ack_generator) — Generates models from `@Schemable()` schemas and schemas from `@Schemable()` classes
- [ack_firebase_ai](https://pub.dev/packages/ack_firebase_ai) — Firebase AI (Gemini) adapter
- [ack_json_schema_builder](https://pub.dev/packages/ack_json_schema_builder) — bidirectional JSON Schema bridge
- [ack_mcp_dart](https://pub.dev/packages/ack_mcp_dart) — MCP tool schemas and typed argument validation

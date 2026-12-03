# Ack

[![CI](https://github.com/btwld/ack/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/btwld/ack/actions/workflows/ci.yml?query=branch%3Amain)
[![pub package](https://img.shields.io/pub/v/ack.svg)](https://pub.dev/packages/ack)
[![License](https://img.shields.io/github/license/btwld/ack)](https://github.com/btwld/ack/blob/main/LICENSE)
[![Documentation](https://img.shields.io/badge/docs-documentation-blue)](https://concepta.dev/ack)
[![llms.txt](https://img.shields.io/badge/llms.txt-available-8A2BE2)](https://concepta.dev/documentation/ack/reference/llms-txt)

Ack validates data in Dart and Flutter. This branch documents **2.0.0-beta.4**;
see the [migration guide](docs/getting-started/migration-guide.mdx) for 1.x changes.

## Start here

Install the version documented on this branch:

```bash
dart pub add ack:^2.0.0-beta.4
```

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

See [installation](docs/getting-started/installation.mdx) for SDK requirements,
[model generation](docs/core-concepts/typesafe-schemas.mdx) for `@Schemable`, and
[codecs](docs/core-concepts/codecs.mdx) for encoding and callback failure semantics.

## Packages

| Package | Purpose |
|---|---|
| [ack](packages/ack) | Runtime schemas, codecs, JSON Schema import/export, annotations |
| [ack_generator](packages/ack_generator) | Models from schemas and schemas from classes |
| [ack_firebase_ai](packages/ack_firebase_ai) | Firebase AI response JSON Schema maps |
| [ack_json_schema_builder](packages/ack_json_schema_builder) | Bidirectional `json_schema_builder` bridge |
| [ack_mcp_dart](packages/ack_mcp_dart) | MCP input schemas and typed argument validation |

[Examples](example) demonstrate the packages together.

## Documentation and contributing

- [Guides](docs/index.mdx) and the branch-local [agent API index](llms.txt)
- [Ack agent skills plugin](plugins/ack) for Claude Code, Codex, and Cursor
- [Architecture decisions](ARCHITECTURE.md): rationale and superseded choices
- [CONTRIBUTING.md](CONTRIBUTING.md): setup, checks, and generator resource limits
- [PUBLISHING.md](PUBLISHING.md): coordinated releases and tag-only publication
- [SUPPORT.md](SUPPORT.md), [SECURITY.md](SECURITY.md), and
  [Code of Conduct](CODE_OF_CONDUCT.md)

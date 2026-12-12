# ack_mcp_dart

Define an MCP tool's input contract once with Ack. Use it to advertise a
`mcp_dart` tool schema and parse incoming arguments into validated Dart values.

```text
AckSchema → AckSchemaModel → JSON Schema → ToolInputSchema
    │
    └─ safeParse(arguments) → defaults, codecs, refinements → tool callback
```

Transport, negotiation, cancellation, and lifecycle remain in `mcp_dart`.

## Install

```yaml
dependencies:
  ack: ^2.0.0-beta.4
  ack_mcp_dart: ^2.0.0-beta.4
  mcp_dart: ^2.4.2
```

## Register a tool

```dart compile=search-tool
import 'package:ack/ack.dart';
import 'package:ack_mcp_dart/ack_mcp_dart.dart';
import 'package:mcp_dart/mcp_dart.dart';

final searchInput = Ack.object({
  'query': Ack.string().minLength(1).refine(
    (query) => query.trim().isNotEmpty,
    message: 'Query must contain non-whitespace characters.',
  ),
  'limit': Ack.integer().min(1).max(100).optional().withDefault(5),
});

final server = McpServer(
  const Implementation(name: 'search-server', version: '1.0.0'),
);

void registerTools() {
  server.registerAckTool(
    'search',
    input: searchInput,
    description: 'Search documents',
    callback: (args, extra) {
      final query = args['query'] as String;
      final limit = args['limit'] as int; // 5 when omitted; 2.0 parses to int 2.
      return CallToolResult(
        content: [TextContent(text: 'Searching for $query (limit $limit)')],
      );
    },
  );
}
```

`registerAckTool` returns `RegisteredTool` and forwards `title`,
`description`, `annotations`, and `meta`. Callbacks may be synchronous or
asynchronous and receive the original `RequestHandlerExtra`.

To receive a typed `Search` in the callback, pass a model-valued schema as
`input`. For a schema-first model, use `Search.schema` (or
`Search.$ack.modelSchema` if the name is taken). For a class annotated with
`@Schemable()`, use `SearchSchema.schema` or the class's own `Search.schema`
if you declared it. Ack applies defaults and codecs before building the model.

## Bare conversion and parsing

Apps that own registration can use the helpers independently:

```dart compile=raw-search-tool
server.registerTool(
  'search',
  inputSchema: searchInput.toMcpToolInputSchema(),
  callback: (args, extra) {
    final parsed = parseMcpToolArguments(searchInput, args, debugName: 'search');
    if (parsed case Fail(:final error)) {
      return ackValidationErrorToCallToolResult(error, toolName: 'search');
    }
    return CallToolResult(
      content: [TextContent(text: '${parsed.getOrThrow()}')],
    );
  },
);
```

`describeAckValidationError(error)` returns leaf JSON Pointer paths and messages.
The default tool error looks like:

```text
Invalid arguments for tool 'search':
#/query: Query must contain non-whitespace characters.
```

## Error messages and sensitive input

The helpers do not append input values, error causes, or stack traces.
For errors with a cause, such as a codec throwing `FormatException`, the
helpers use the generic message `Argument validation failed.`

Map keys in paths and custom messages can still contain sensitive data
or line breaks. Check them before you display or log an error.
Pass `onInvalidArguments` to `registerAckTool` to customize Ack failures.
The handler receives the full `SchemaError` and can inspect its `cause` for
the original exception. Its returned `CallToolResult` is used unchanged.

## Advertised schema vs runtime validation

`mcp_dart` validates the advertised schema **before** invoking the Ack wrapper.
Ack then applies defaults, codecs, and refinements. An Ack failure returns
`isError: true`, skips the application callback, and leaves the session usable.
It does not throw `McpError`. A parsed null is also rejected by the wrapper.

| Behavior | Advertised schema | Runtime |
| --- | --- | --- |
| Optional default | `default` annotation; field may be omitted | Ack fills the value during parse |
| Refinement | Predicate is not exported | Ack runs the predicate |
| Codec / transform | Boundary shape | Ack produces typed values, e.g. `DateTime` |
| Integer | JSON Schema integer semantics | `2.0` becomes `int 2`; `2.5` fails |
| Structural failure | Rejected by `mcp_dart` | Ack and custom invalid handler are not reached |

Structural failures produce an error tool result on MCP 2025-11-25 and
2026-07-28. MCP 2025-06-18 reports JSON-RPC `invalidParams` instead. This is
`mcp_dart` behavior; Ack-only failures produce tool results in all tested modes.

### JSON Schema dialect

Native Ack schemas render Draft-7 keywords without a `$schema` declaration.
`mcp_dart` uses 2020-12 when that declaration is absent. The tested Ack keyword
subset works in both dialects. Imported schemas can carry their own dialects,
which must be supported by `mcp_dart`.
Recursive `definitions` and local `$ref` are retained, and annotated references
are wrapped by Ack in `allOf`. Schema maps round-trip exactly; JSON object key
order may change when `mcp_dart` serializes them.

Tests pin the supported keyword set: the core type, object, array, string and numeric keywords, `anyOf`/`oneOf`/`allOf`, `$ref`, `definitions`, annotations and `x-*`. New emitted keywords require revisiting this dialect assumption.
For the keyword mapping, see [JSON Schema Integration](https://concepta.dev/documentation/ack/guides/json-schema-integration).

## Supported versions

| Component | Supported / exercised |
| --- | --- |
| Dart | `>=3.13.0 <4.0.0` |
| Ack | `^2.0.0-beta.4` |
| mcp_dart | `^2.4.2` |
| MCP stable discovery | `2026-07-28` |
| MCP initialization | `2025-11-25`, `2025-06-18` |

## Limitations

| Input / feature | Support |
| --- | --- |
| Plain object root (`type: object`) | Supported, including empty objects |
| Nullable or discriminated root | Rejected at registration; renders as composition (`anyOf` in Ack) |
| Primitive, list, or other composition root | Rejected at registration |
| Nullable, union, discriminated, recursive, or codec **fields** | Supported inside an object |
| Output schemas | Declare them directly with `mcp_dart` |
| Transport and session controls | Use `mcp_dart` directly |

## Runnable example

From the repository root:

```sh
dart run packages/ack_mcp_dart/example/example.dart
```

The stdio server provides `search` and an empty-object `validate` tool. Calling
`search` with `{"query":"dart"}` returns a limit of `5`. Calling it with
`{"query":" "}` returns an Ack refinement error; a limit of `0` is rejected by
MCP's structural validator. `validate` accepts `{}` or omitted arguments.

## Learn more

- [Ecosystem Integrations](https://concepta.dev/documentation/ack/guides/ecosystem-integrations)
- [JSON Schema Integration](https://concepta.dev/documentation/ack/guides/json-schema-integration)

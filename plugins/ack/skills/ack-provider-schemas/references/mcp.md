# MCP tools with ack_mcp_dart

Source: [MCP adapter README](https://github.com/btwld/ack/blob/v2.0.0-beta.5/packages/ack_mcp_dart/README.md) (examples use `mcp_dart` 2.4.x).

Replace `<constraint>` with the matching 2.x constraint from [the Ack version check](../../using-ack/SKILL.md#1-check-the-installed-version-first).

```bash
dart pub add 'ack:<constraint>' 'ack_mcp_dart:<constraint>' mcp_dart
```

## Input-only tool: `registerAckTool`

```dart
import 'package:ack/ack.dart';
import 'package:ack_mcp_dart/ack_mcp_dart.dart';
import 'package:mcp_dart/mcp_dart.dart';

final searchInput = Ack.object({
  'query': Ack.string().minLength(1).refine(
    (q) => q.trim().isNotEmpty,
    message: 'Query must contain non-whitespace characters.',
  ),
  'limit': Ack.integer().min(1).max(100).optional().withDefault(5),
});

void registerSearch(McpServer server) {
  server.registerAckTool(
    'search',
    description: 'Search documents',
    input: searchInput,
    callback: (args, extra) => CallToolResult(
      content: [TextContent(text: 'limit ${args['limit']}')],
    ),
  );
}
```

- It advertises `input.toMcpToolInputSchema()` and runs `safeParse` before your callback. The callback receives parsed values with defaults filled and codecs decoded. Pass a [model schema](../SKILL.md#choosing-a-model-schema) as `input` to receive a typed model.
- What comes back in each case:
  - **Ack failure:** `CallToolResult(isError: true)` with text `Invalid arguments for tool 'search':` followed by one `#/path: message` line per error. The callback is skipped and the session stays usable.
  - **Errors with a cause** such as a codec throwing `FormatException` use the message `Argument validation failed.` Map keys and custom messages can reveal sensitive input, so check both before logging them. Line breaks and other control characters in them are escaped (`\n`, `\u001b`), so each error stays on one line.
  - **Custom error result:** `onInvalidArguments: (SchemaError e) => CallToolResult(...)` replaces the default.
- `mcp_dart` checks the advertised schema **first**. A structural failure (say `limit: 0` against `minimum: 1`) never reaches Ack or `onInvalidArguments`. Test Ack-only rules (refines, codecs, defaults) through Ack, and structural rules through the client.
- The root has to render `type: object`. A discriminated, nullable, primitive, or list root throws `ArgumentError` at registration. Unions, nullables, and codecs work as **fields**.
- Registration also throws `ArgumentError` when `mcp_dart` cannot evaluate the schema, because every call to the tool would fail. The usual causes are a `matches()` pattern that is not valid in Unicode mode (write `^\d{3}-\d{4}$`, not `^\d{3}\-\d{4}$`) and an import made with `assertFormats: true` (see the [dialect note](#dialect-note)). `mcp_dart` also refuses more than 1,024 subschemas and more than 64 levels of nesting.
- `registerAckTool` has no output-schema parameter.

## Tool with an output schema: `registerTool` and the helpers

```dart
// needs: import 'dart:convert';
final reportInput = Ack.object({'city': Ack.string().minLength(2)});
final reportOutput = Ack.object({'city': Ack.string(), 'tempC': Ack.double()});

server.registerTool(
  'report',
  description: 'Current weather',
  inputSchema: reportInput.toMcpToolInputSchema(),
  outputSchema: JsonObject.fromJson(reportOutput.toJsonSchema()),
  callback: (args, extra) {
    final parsed = parseMcpToolArguments(reportInput, args, debugName: 'report');
    if (parsed case Fail(:final error)) {
      return ackValidationErrorToCallToolResult(error, toolName: 'report');
    }
    final input = parsed.getOrThrow()!; // the parsed value, not the raw args
    // encode validates the output and returns Map<String, Object?>, which structuredContent accepts as is.
    final json = reportOutput.encode({'city': input['city'], 'tempC': 21.5})!;
    return CallToolResult(
      content: [TextContent(text: jsonEncode(json))],
      structuredContent: json,
    );
  },
);
```

`mcp_dart` requires `structuredContent` once a tool declares `outputSchema`, and checks it structurally. Ack's `encode` is what enforces the rest.

## Client side

Check `result.isError` first. Validate successful results with the same output schema using `reportOutput.safeParse(result.structuredContent)`.

## Testing without a network

Wire a server and a client in memory with two crossed streams. Use `McpServer` and `McpClient`; the `Client` / `ClientOptions` typedefs are deprecated.

```dart
// needs: import 'dart:async';
final server = McpServer(const Implementation(name: 'weather', version: '1.0.0'));
registerSearch(server);
final client = McpClient(const Implementation(name: 'test', version: '1.0.0'));

final toServer = StreamController<List<int>>.broadcast();
final toClient = StreamController<List<int>>.broadcast();
await server.connect(IOStreamTransport(stream: toServer.stream, sink: toClient.sink));
await client.connect(IOStreamTransport(stream: toClient.stream, sink: toServer.sink));

final result = await client.callTool(
  CallToolRequest(name: 'search', arguments: {'query': 'dart'}),
);
// ... assertions ...
await client.close();
await server.close();
```

Assert:

- `{"query":"dart"}` comes back with the default limit 5;
- `{"query":" "}` has `isError == true` with the refine message;
- registering a discriminated root throws `ArgumentError`;
- `client.listTools()` shows the output schema;
- `structuredContent` parses with the output schema.

## Dialect note

Native Ack schemas emit Draft-7 keywords without `$schema`, and `mcp_dart` assumes 2020-12 when it is absent. The adapter tests cover the shared keyword subset. An imported schema exports a `$schema`: the one it declared, or 2020-12 when it declared none. `mcp_dart` evaluates JSON Schema 2020-12 and Draft 7, and registration throws `ArgumentError` for any other, including the private dialect that `Ack.fromJsonSchema(..., assertFormats: true)` exports. To keep asserting formats, advertise the schema imported without `assertFormats` with `registerTool`, and parse the arguments in the callback with the `assertFormats` import: `parseMcpToolArguments`, or `safeParse` when the import is the root. If a particular MCP host rejects a shape, transform a **copy** of the exported map for that host and keep validating with the Ack schema.

/// MCP tool schemas and argument validation powered by ACK.
library;

import 'dart:async';

import 'package:ack/ack.dart';
import 'package:mcp_dart/mcp_dart.dart';

/// Exports ACK object contracts as MCP tool input schemas.
extension AckMcpToolInputSchema on AckSchema<Object, Object> {
  /// Renders with [toJsonSchema] and preserves its keywords in a [JsonObject].
  ///
  /// Throws [ArgumentError] unless the rendered root has `type: object`.
  /// Composition roots (`anyOf` or `oneOf`), including nullable and
  /// discriminated roots, cannot be advertised. Primitive and list roots
  /// are also rejected.
  ToolInputSchema toMcpToolInputSchema() {
    final json = toJsonSchema();
    if (json['type'] != 'object') {
      final shape = json.containsKey('anyOf')
          ? 'anyOf (nullable or union root, including discriminated schemas)'
          : json.containsKey('oneOf')
          ? 'oneOf (composition root)'
          : json['type'] ?? json.keys.join(', ');
      throw ArgumentError(
        'MCP tool input must render as type: object; root renders as $shape.',
      );
    }
    return JsonObject.fromJson(json);
  }
}

/// Parses MCP wire arguments, applying ACK defaults, codecs and refinements.
SchemaResult<R> parseMcpToolArguments<R extends Object>(
  AckSchema<JsonMap, R> schema,
  Map<String, dynamic> args, {
  String? debugName,
}) => schema.safeParse(args, debugName: debugName);

/// Describes validation leaves as JSON Pointer `path: message` lines.
///
/// Nested errors are unwrapped recursively. Empty nested errors retain their
/// own message. Cause-backed messages are replaced with a generic message.
/// C0 control characters and DEL (U+0000 to U+001F, U+007F) in paths and
/// messages are escaped, so each failure stays on one line and carries no
/// terminal control sequence. A carriage return becomes `\r`, a newline `\n`,
/// and any other one `\u` with four hex digits, such as `\u001b`. Keys and
/// custom messages can contain input data.
List<String> describeAckValidationError(SchemaError error) {
  final lines = <String>[];
  _appendValidationError(error, lines);
  return lines;
}

void _appendValidationError(SchemaError error, List<String> lines) {
  if (error is SchemaNestedError && error.errors.isNotEmpty) {
    for (final child in error.errors) {
      _appendValidationError(child, lines);
    }
    return;
  }
  final message = error.cause == null
      ? error.message
      : 'Argument validation failed.';
  final line = '${error.path}: $message';
  lines.add(
    line.replaceAllMapped(
      _controlCharacters,
      (match) => switch (match[0]!) {
        '\r' => r'\r',
        '\n' => r'\n',
        final character =>
          '\\u${character.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}',
      },
    ),
  );
}

final _controlCharacters = RegExp(r'[\x00-\x1f\x7f]');

/// Returns a tool error containing only leaf validation paths and messages.
CallToolResult ackValidationErrorToCallToolResult(
  SchemaError error, {
  required String toolName,
}) => CallToolResult(
  isError: true,
  content: [
    TextContent(
      text:
          "Invalid arguments for tool '$toolName':\n"
          '${describeAckValidationError(error).join('\n')}',
    ),
  ],
);

/// A tool callback receiving validated ACK runtime arguments and MCP context.
typedef AckToolFunction<R> = FutureOr<CallToolResult> Function(
  R args,
  RequestHandlerExtra extra,
);

/// Registers MCP tools whose input contracts and parsing are owned by ACK.
extension AckMcpServer on McpServer {
  /// Advertises [input] and parses arguments before invoking [callback].
  ///
  /// Invalid ACK arguments return a tool error, or [onInvalidArguments]' result,
  /// without invoking [callback]. MCP's own schema validation runs first and
  /// its failures do not reach [onInvalidArguments]. A non-object rendered root
  /// throws [ArgumentError] synchronously at registration.
  RegisteredTool registerAckTool<R extends Object>(
    String name, {
    required AckSchema<JsonMap, R> input,
    required AckToolFunction<R> callback,
    String? title,
    String? description,
    ToolAnnotations? annotations,
    Map<String, dynamic>? meta,
    CallToolResult Function(SchemaError error)? onInvalidArguments,
  }) {
    final inputSchema = input.toMcpToolInputSchema();
    return registerTool(
      name,
      inputSchema: inputSchema,
      title: title,
      description: description,
      annotations: annotations,
      meta: meta,
      callback: (args, extra) {
        final result = parseMcpToolArguments(input, args, debugName: name);
        if (result case Ok<R>(value: final value?)) {
          return callback(value, extra);
        }
        final error = switch (result) {
          Fail<R>(:final error) => error,
          Ok<R>() => SchemaValidationError(
            message: 'Tool arguments must parse to a non-null object.',
            context: SchemaContext(name: name, schema: input, value: args),
          ),
        };
        return onInvalidArguments != null
            ? onInvalidArguments(error)
            : ackValidationErrorToCallToolResult(error, toolName: name);
      },
    );
  }
}

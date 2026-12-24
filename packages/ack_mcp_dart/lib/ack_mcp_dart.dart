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
  ///
  /// Also throws [ArgumentError] when `mcp_dart` cannot evaluate the rendered
  /// schema. `mcp_dart` compiles a tool's input schema on every call, so each
  /// call to a tool that advertised such a schema would fail. The error
  /// carries the message of `mcp_dart`, followed by the same advice for every
  /// refusal. The usual causes are a `pattern` that is not valid in Unicode
  /// mode (`RegExp(source, unicode: true)`) and a `$schema` other than JSON
  /// Schema 2020-12 or Draft 7, such as the private dialect that
  /// `Ack.fromJsonSchema(..., assertFormats: true)` exports.
  ///
  /// Any other error of `mcp_dart` is thrown unchanged, such as the
  /// [FormatException] for a keyword value that it cannot parse.
  ToolInputSchema toMcpToolInputSchema() => _toolInputSchema(this);
}

/// Renders [schema] for the tool named [toolName], when it is known.
ToolInputSchema _toolInputSchema(
  AckSchema<Object, Object> schema, [
  String? toolName,
]) {
  final json = schema.toJsonSchema();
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
  final inputSchema = JsonObject.fromJson(json);
  try {
    // What `mcp_dart` does with the arguments of every call. It compiles the
    // schema before it looks at the value, so any value gives its verdict.
    inputSchema.validate(const <String, Object?>{});
  } on JsonSchemaValidationException catch (error) {
    // `mcp_dart` throws exactly this type for a value that does not match,
    // and a subtype that it does not export for a schema it cannot evaluate.
    if (error.runtimeType != JsonSchemaValidationException) {
      throw ArgumentError(_cannotEvaluate(error.message, toolName));
    }
  }
  return inputSchema;
}

/// Says that `mcp_dart` gave [reason] for not evaluating an input schema.
///
/// The advice is the same for every refusal. [reason] is the only thing that
/// tells the causes apart, and it quotes names and values of the schema, which
/// can contain any words.
String _cannotEvaluate(String reason, String? toolName) {
  final refusal = toolName == null
      ? 'mcp_dart cannot evaluate this tool input schema, so every call to a '
            'tool registered with it would fail'
      : "mcp_dart cannot evaluate the input schema of tool '$toolName', so "
            'every call to it would fail';
  return _escapeControlCharacters(
    '$refusal: $reason. A JSON Pointer in that message starts at the root '
    'schema, or at a schema that a \$ref names, such as a definitions entry. '
    'What to do for the usual causes: '
    '(1) A pattern or patternProperties key that is not valid in Unicode '
    'mode: rewrite it so that RegExp(source, unicode: true) accepts it. '
    '(2) A \$schema other than JSON Schema 2020-12 or Draft 7: declare one of '
    'those. Ack.fromJsonSchema(..., assertFormats: true) exports a private '
    'dialect. To keep asserting formats, advertise the schema imported '
    'without assertFormats with registerTool, and parse the arguments in its '
    'callback with the assertFormats import: parseMcpToolArguments, or '
    'safeParse when the import is the root. '
    '(3) A \$ref to a schema that is not in the document: add that schema. '
    '(4) Too many subschemas or levels of nesting: simplify the schema.',
  );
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
/// The control characters U+0000 to U+001F and U+007F to U+009F, and the line
/// and paragraph separators U+2028 and U+2029, are escaped in paths and
/// messages, so each failure stays on one line and carries no terminal
/// control sequence. A carriage return becomes `\r`, a newline `\n`, and any
/// other one `\u` with four hex digits, such as `\u001b`. Every other
/// character stays as it is, a backslash included. Keys and custom messages
/// can contain input data.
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
  lines.add(_escapeControlCharacters('${error.path}: $message'));
}

/// Keeps [text] on one line and free of terminal control sequences.
String _escapeControlCharacters(String text) => text.replaceAllMapped(
  _controlCharacters,
  (match) => switch (match[0]!) {
    '\r' => r'\r',
    '\n' => r'\n',
    final character =>
      '\\u${character.codeUnitAt(0).toRadixString(16).padLeft(4, '0')}',
  },
);

/// C0 controls, DEL, C1 controls, and the line and paragraph separators.
final _controlCharacters = RegExp(r'[\x00-\x1f\x7f-\x9f\u2028\u2029]');

/// Returns a tool error containing only leaf validation paths and messages.
///
/// Control characters in [toolName] are escaped as in
/// [describeAckValidationError].
CallToolResult ackValidationErrorToCallToolResult(
  SchemaError error, {
  required String toolName,
}) => CallToolResult(
  isError: true,
  content: [
    TextContent(
      text:
          "Invalid arguments for tool '${_escapeControlCharacters(toolName)}':\n"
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
  /// throws [ArgumentError] synchronously at registration, and so does a
  /// schema that `mcp_dart` cannot evaluate: see
  /// [AckMcpToolInputSchema.toMcpToolInputSchema].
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
    final inputSchema = _toolInputSchema(input, name);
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

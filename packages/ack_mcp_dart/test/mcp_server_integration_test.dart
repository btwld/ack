import 'dart:async';

import 'package:ack/ack.dart';
import 'package:ack_mcp_dart/ack_mcp_dart.dart';
import 'package:mcp_dart/mcp_dart.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

CallToolResult textResult(String text) =>
    CallToolResult(content: [TextContent(text: text)]);
String resultText(CallToolResult result) =>
    (result.content.single as TextContent).text;

void main() {
  setUpAll(silenceMcpLogs);
  tearDownAll(resetMcpLogHandler);
  for (final version in [null, '2025-11-25', '2025-06-18']) {
    group(version ?? 'stable discovery (2026-07-28)', () {
      late McpServer server;
      late McpClient client;
      late _TransportPair transports;
      setUp(() {
        server = McpServer(
          const Implementation(name: 'ack-test', version: '1.0.0'),
        );
        client = McpClient(
          const Implementation(name: 'test-client', version: '1.0.0'),
          options: McpClientOptions(protocolVersion: version),
        );
        transports = _TransportPair();
      });
      tearDown(() async {
        await client.close();
        await server.close();
        await transports.close();
      });
      Future<void> connect() async {
        await server.connect(transports.server);
        await client.connect(transports.client);
      }

      test('lists schemas and metadata for schema and model tools', () async {
        server.registerAckTool(
          'search',
          input: searchSchema(),
          title: 'Search',
          description: 'Search documents',
          annotations: const ToolAnnotations(readOnlyHint: true),
          meta: {'app': 'ack'},
          callback: (args, extra) => textResult('ok'),
        );
        server.registerAckTool(
          'model',
          input: SearchInput.schema,
          title: 'Model',
          description: 'Typed search',
          annotations: const ToolAnnotations(readOnlyHint: true),
          meta: {'app': 'model'},
          callback: (args, extra) => textResult(args.query),
        );
        await connect();
        final tools = (await client.listTools()).tools;
        expect(tools, hasLength(2));
        for (final tool in tools) {
          expect(tool.inputSchema.toJson(), searchSchema().toJsonSchema());
          expect(tool.annotations?.readOnlyHint, isTrue);
        }
        final search = tools.singleWhere((tool) => tool.name == 'search');
        final model = tools.singleWhere((tool) => tool.name == 'model');
        expect(search.title, 'Search');
        expect(search.description, 'Search documents');
        expect(search.meta, {'app': 'ack'});
        expect(model.title, 'Model');
        expect(model.description, 'Typed search');
        expect(model.meta, {'app': 'model'});
      });

      test(
        'passes defaults, normalized integers and request context',
        () async {
          final received = <JsonMap>[];
          server.registerAckTool(
            'search',
            input: searchSchema(),
            callback: (args, extra) async {
              received.add(args);
              expect(extra, isA<RequestHandlerExtra>());
              return textResult('${args['limit']}');
            },
          );
          await connect();
          expect(
            resultText(
              await client.callTool(
                const CallToolRequest(
                  name: 'search',
                  arguments: {'query': 'dart'},
                ),
              ),
            ),
            '5',
          );
          expect(
            resultText(
              await client.callTool(
                const CallToolRequest(
                  name: 'search',
                  arguments: {'query': 'dart', 'limit': 2.0},
                ),
              ),
            ),
            '2',
          );
          expect(received.last['limit'], isA<int>());
          expect(received, hasLength(2));
        },
      );

      test('model callback receives a typed model and defaults', () async {
        SearchInput? received;
        server.registerAckTool(
          'search',
          input: SearchInput.schema,
          callback: (args, extra) {
            received = args;
            return textResult(args.query);
          },
        );
        await connect();
        expect(
          resultText(
            await client.callTool(
              const CallToolRequest(
                name: 'search',
                arguments: {'query': 'dart'},
              ),
            ),
          ),
          'dart',
        );
        expect(received?.limit, 5);
      });

      test('empty-object tools accept empty and omitted arguments', () async {
        var calls = 0;
        server.registerAckTool(
          'validate',
          input: Ack.object({}),
          callback: (args, extra) {
            expect(args, isEmpty);
            calls++;
            return textResult('valid');
          },
        );
        await connect();
        await client.callTool(
          const CallToolRequest(name: 'validate', arguments: {}),
        );
        await client.callTool(const CallToolRequest(name: 'validate'));
        expect(calls, 2);
      });

      test(
        'model conversion exceptions are redacted and session recovers',
        () async {
          var calls = 0;
          server.registerAckTool(
            'number',
            input: AckModelAdapter<JsonMap, JsonMap, int>(
              schema: () => Ack.object({'value': Ack.string()}),
              fromRuntime: (args) => int.parse(args['value'] as String),
              toRuntime: (value) => {'value': '$value'},
            ).modelSchema,
            callback: (args, extra) {
              calls++;
              return textResult('$args');
            },
          );
          await connect();
          final failure = await client.callTool(
            const CallToolRequest(
              name: 'number',
              arguments: {'value': 'PRIVATE-TOKEN-123'},
            ),
          );
          expect(failure.isError, isTrue);
          expect(resultText(failure), contains('Argument validation failed.'));
          expect(resultText(failure), isNot(contains('PRIVATE-TOKEN-123')));
          expect(calls, 0);
          final success = await client.callTool(
            const CallToolRequest(name: 'number', arguments: {'value': '7'}),
          );
          expect(resultText(success), '7');
          expect(calls, 1);
        },
      );

      test(
        'custom invalid handler receives the original exception details',
        () async {
          SchemaError? received;
          server.registerAckTool(
            'number',
            input: AckModelAdapter<JsonMap, JsonMap, int>(
              schema: () => Ack.object({'value': Ack.string()}),
              fromRuntime: (args) =>
                  throw FormatException('Invalid integer', args['value']),
              toRuntime: (value) => {'value': '$value'},
            ).modelSchema,
            onInvalidArguments: (error) {
              received = error;
              return textResult('Use digits only.');
            },
            callback: (args, extra) =>
                fail('Invalid arguments reached callback'),
          );
          await connect();
          final result = await client.callTool(
            const CallToolRequest(
              name: 'number',
              arguments: {'value': 'PRIVATE-TOKEN-123'},
            ),
          );
          expect(resultText(result), 'Use digits only.');
          expect(
            received?.cause,
            isA<FormatException>().having(
              (error) => error.source,
              'source',
              'PRIVATE-TOKEN-123',
            ),
          );
          expect(received?.message, 'Codec decode failed.');
          expect(received?.stackTrace, isNotNull);
        },
      );

      for (final useModel in [false, true]) {
        test(
          'refinement failure skips ${useModel ? 'model' : 'schema'} callback and session recovers',
          () async {
            var calls = 0;
            final input = searchSchema().refine(
              (args) => args['query'] != 'blocked',
              message: 'Query is unavailable',
            );
            if (useModel) {
              server.registerAckTool(
                'search',
                input: AckModelAdapter<JsonMap, JsonMap, SearchInput>(
                  schema: () => input,
                  fromRuntime: searchModel.fromRuntime,
                  toRuntime: searchModel.toRuntime,
                ).modelSchema,
                callback: (args, extra) {
                  calls++;
                  return textResult(args.query);
                },
              );
            } else {
              server.registerAckTool(
                'search',
                input: input,
                callback: (args, extra) {
                  calls++;
                  return textResult(args['query'] as String);
                },
              );
            }
            await connect();
            final invalid = await client.callTool(
              const CallToolRequest(
                name: 'search',
                arguments: {'query': 'blocked'},
              ),
            );
            expect(invalid.isError, isTrue);
            expect(resultText(invalid), contains('Query is unavailable'));
            expect(calls, 0);
            expect(
              resultText(
                await client.callTool(
                  const CallToolRequest(
                    name: 'search',
                    arguments: {'query': 'ok'},
                  ),
                ),
              ),
              'ok',
            );
            expect(calls, 1);
          },
        );

        test(
          'custom invalid handler for ${useModel ? 'model' : 'schema'} tool',
          () async {
            var calls = 0;
            SchemaError? received;
            final input = searchSchema().refine(
              (args) => false,
              message: 'Unavailable',
            );
            CallToolResult invalid(SchemaError error) {
              received = error;
              return CallToolResult(
                isError: true,
                content: [TextContent(text: 'custom')],
              );
            }

            if (useModel) {
              server.registerAckTool(
                'search',
                input: AckModelAdapter<JsonMap, JsonMap, SearchInput>(
                  schema: () => input,
                  fromRuntime: searchModel.fromRuntime,
                  toRuntime: searchModel.toRuntime,
                ).modelSchema,
                onInvalidArguments: invalid,
                callback: (args, extra) {
                  calls++;
                  return textResult('wrong');
                },
              );
            } else {
              server.registerAckTool(
                'search',
                input: input,
                onInvalidArguments: invalid,
                callback: (args, extra) {
                  calls++;
                  return textResult('wrong');
                },
              );
            }
            await connect();
            final result = await client.callTool(
              const CallToolRequest(
                name: 'search',
                arguments: {'query': 'dart'},
              ),
            );
            expect(resultText(result), 'custom');
            expect(received, isA<SchemaError>());
            expect(calls, 0);
          },
        );
      }

      test(
        'MCP structural validation skips ACK and the app callback',
        () async {
          var calls = 0;
          var invalidCalls = 0;
          server.registerAckTool(
            'search',
            input: searchSchema(),
            onInvalidArguments: (error) {
              invalidCalls++;
              return textResult('wrong');
            },
            callback: (args, extra) {
              calls++;
              return textResult('ok');
            },
          );
          await connect();
          final result = client.callTool(
            const CallToolRequest(
              name: 'search',
              arguments: {'query': 'dart', 'limit': 2.5},
            ),
          );
          if (version == '2025-06-18') {
            await expectLater(
              result,
              throwsA(
                isA<McpError>().having(
                  (e) => e.code,
                  'code',
                  ErrorCode.invalidParams.value,
                ),
              ),
            );
          } else {
            expect((await result).isError, isTrue);
          }
          expect(calls, 0);
          expect(invalidCalls, 0);
          await client.callTool(
            const CallToolRequest(name: 'search', arguments: {'query': 'ok'}),
          );
          expect(calls, 1);
        },
      );

      test(
        'nullable schema and model roots fail synchronously at registration',
        () {
          final input = Ack.object({}).nullable();
          expect(
            () => server.registerAckTool(
              'bad',
              input: input,
              callback: (args, extra) => textResult('wrong'),
            ),
            throwsArgumentError,
          );
          expect(
            () => server.registerAckTool(
              'badModel',
              input: AckModelAdapter<JsonMap, JsonMap, JsonMap>(
                schema: () => input,
                fromRuntime: (args) => args,
                toRuntime: (args) => args,
              ).modelSchema,
              callback: (args, extra) => textResult('wrong'),
            ),
            throwsArgumentError,
          );
        },
      );

      test(
        'a pattern invalid in Unicode mode fails at registration, not per call',
        () async {
          // Dart's default mode accepts `\-`; the `u` flag does not.
          const escapedHyphen = r'^\d{3}\-\d{4}$';
          for (final input in [
            Ack.object({'phone': Ack.string().matches(escapedHyphen)}),
            Ack.object({
              'contact': Ack.object({
                'phone': Ack.string().matches(escapedHyphen),
              }),
            }),
            // The importer compiles no pattern in an entry nothing references.
            Ack.object({
              'contact': Ack.fromJsonSchema({
                'type': 'object',
                r'$defs': {
                  'phone': {'type': 'string', 'pattern': escapedHyphen},
                },
              }),
            }),
          ]) {
            expect(
              () => server.registerAckTool(
                'phone',
                input: input,
                callback: (args, extra) => textResult('wrong'),
              ),
              throwsA(
                isA<ArgumentError>().having(
                  (e) => e.message,
                  'message',
                  allOf(
                    startsWith(
                      'mcp_dart cannot evaluate the input schema of tool '
                      "'phone', so every call to it would fail: ",
                    ),
                    contains('pattern: invalid regular expression: '),
                    endsWith(
                      'mcp_dart compiles each pattern in Unicode mode, '
                      'RegExp(source, unicode: true).',
                    ),
                    isNot(contains('Draft 7')),
                  ),
                ),
              ),
            );
          }

          var calls = 0;
          server.registerAckTool(
            'phone',
            input: Ack.object({
              'phone': Ack.string().matches(r'^\d{3}-\d{4}$'),
              'contact': Ack.object({
                'phone': Ack.string().matches(r'^\d{3}-\d{4}$'),
              }),
            }),
            callback: (args, extra) {
              calls++;
              return textResult(
                (args['contact'] as JsonMap)['phone'] as String,
              );
            },
          );
          await connect();
          expect((await client.listTools()).tools.single.name, 'phone');
          expect(
            resultText(
              await client.callTool(
                const CallToolRequest(
                  name: 'phone',
                  arguments: {
                    'phone': '555-1234',
                    'contact': {'phone': '555-9876'},
                  },
                ),
              ),
            ),
            '555-9876',
          );
          expect(calls, 1);
        },
      );

      test('a registration error escapes the name of the tool', () {
        expect(
          () => server.registerAckTool(
            'bo\nok\x1b[31m\x7f\u009b31m\u0085\u2028\u2029',
            input: Ack.object({
              'phone': Ack.string().matches(r'^\d{3}\-\d{4}$'),
            }),
            callback: (args, extra) => textResult('wrong'),
          ),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              allOf(
                startsWith(
                  'mcp_dart cannot evaluate the input schema of tool '
                  r"'bo\nok\u001b[31m\u007f\u009b31m\u0085\u2028\u2029', so "
                  'every call to it would fail: ',
                ),
                isNot(contains(RegExp(r'[\x00-\x1f\x7f-\x9f\u2028\u2029]'))),
              ),
            ),
          ),
        );
      });

      test(
        'an assertFormats import fails at registration, not per call',
        () async {
          const date = {'type': 'string', 'format': 'date'};
          const document = {
            'type': 'object',
            'properties': {'when': date},
            'required': ['when'],
          };
          // The export declares a dialect only Ack reads.
          final asserting = Ack.fromJsonSchema(document, assertFormats: true);
          expect(
            asserting.toMcpToolInputSchema,
            throwsA(
              isA<ArgumentError>().having(
                (e) => e.message,
                'message',
                contains(r'#/$schema'),
              ),
            ),
          );
          expect(
            () => server.registerAckTool(
              'day',
              input: Ack.object({
                'when': Ack.fromJsonSchema(date, assertFormats: true),
              }),
              callback: (args, extra) => textResult('wrong'),
            ),
            throwsA(
              isA<ArgumentError>().having(
                (e) => e.message,
                'message',
                allOf(
                  contains("the input schema of tool 'day'"),
                  contains(r'#/properties/when/allOf/0/$schema'),
                  contains('registerTool'),
                  contains('parseMcpToolArguments'),
                  contains('JSON Schema 2020-12 and Draft 7'),
                  isNot(contains('Unicode mode')),
                ),
              ),
            ),
          );

          var rootCalls = 0;
          server.registerTool(
            'root',
            inputSchema: Ack.fromJsonSchema(document).toMcpToolInputSchema(),
            callback: (args, extra) {
              // The asserting import still enforces formats at runtime.
              if (asserting.safeParse(args) case Fail(:final error)) {
                return ackValidationErrorToCallToolResult(
                  error,
                  toolName: 'root',
                );
              }
              rootCalls++;
              return textResult('${args['when']}');
            },
          );
          // The same for an import nested in a native object.
          final assertingDay = Ack.object({
            'when': Ack.fromJsonSchema(date, assertFormats: true),
          });
          var assertedCalls = 0;
          server.registerTool(
            'asserted',
            inputSchema: Ack.object({'when': Ack.fromJsonSchema(date)})
                .toMcpToolInputSchema(),
            callback: (args, extra) {
              final parsed = parseMcpToolArguments(assertingDay, args);
              if (parsed case Fail(:final error)) {
                return ackValidationErrorToCallToolResult(
                  error,
                  toolName: 'asserted',
                );
              }
              assertedCalls++;
              return textResult('${args['when']}');
            },
          );
          var calls = 0;
          server.registerAckTool(
            'day',
            input: Ack.object({'when': Ack.fromJsonSchema(date)}),
            callback: (args, extra) {
              calls++;
              return textResult('${args['when']}');
            },
          );
          await connect();
          expect((await client.listTools()).tools.map((tool) => tool.name), {
            'root',
            'asserted',
            'day',
          });
          for (final name in ['root', 'asserted', 'day']) {
            expect(
              resultText(
                await client.callTool(
                  CallToolRequest(
                    name: name,
                    arguments: const {'when': '2026-09-10'},
                  ),
                ),
              ),
              '2026-09-10',
            );
          }
          for (final name in ['root', 'asserted']) {
            final invalid = await client.callTool(
              CallToolRequest(
                name: name,
                arguments: const {'when': 'not a date'},
              ),
            );
            expect(invalid.isError, isTrue);
            expect(resultText(invalid), contains('#/when: '));
          }
          expect(rootCalls, 1);
          expect(assertedCalls, 1);
          expect(calls, 1);
        },
      );

      test(
        'a declaration mcp_dart never reads registers and is callable',
        () async {
          final called = <String>[];
          CallToolResult record(String name) {
            called.add(name);
            return textResult(name);
          }

          final calls = <(String, JsonMap)>[];
          for (final (index, (:document, :valid, :readNested, name: _))
              in unreadDeclarationDocuments.indexed) {
            final imported = Ack.fromJsonSchema(document);
            server.registerTool(
              'root$index',
              inputSchema: imported.toMcpToolInputSchema(),
              callback: (args, extra) => record('root$index'),
            );
            calls.add(('root$index', valid));
            RegisteredTool registerNested() => server.registerAckTool(
              'nested$index',
              input: Ack.object({'input': imported}),
              callback: (args, extra) => record('nested$index'),
            );
            if (readNested) {
              // Under the native 2020-12 root, mcp_dart reads the keyword.
              expect(registerNested, throwsArgumentError);
            } else {
              registerNested();
              calls.add(('nested$index', {'input': valid}));
            }
          }
          await connect();
          expect((await client.listTools()).tools, hasLength(calls.length));
          for (final (name, arguments) in calls) {
            expect(
              resultText(
                await client.callTool(
                  CallToolRequest(name: name, arguments: arguments),
                ),
              ),
              name,
            );
          }
          expect(called, [for (final (name, _) in calls) name]);
        },
      );

      test(
        'a schema an empty object does not match registers and is callable',
        () async {
          var calls = 0;
          CallToolResult count(JsonMap args, RequestHandlerExtra extra) {
            calls++;
            return textResult('ok');
          }

          // mcp_dart is given an empty object at registration, and each of
          // these refuses it as arguments: the schema itself is evaluated.
          server.registerAckTool(
            'required',
            input: Ack.object({'query': Ack.string()}),
            callback: count,
          );
          server.registerAckTool(
            'constrained',
            input: Ack.object({
              'a': Ack.string().optional(),
              'b': Ack.string().optional(),
            }).constrain(Keywords({'minProperties': 1})),
            callback: count,
          );
          server.registerAckTool(
            'never',
            input: rendering({'not': <String, Object?>{}}),
            callback: count,
          );
          await connect();
          expect((await client.listTools()).tools.map((tool) => tool.name), {
            'required',
            'constrained',
            'never',
          });
          for (final (name, arguments) in <(String, JsonMap)>[
            ('required', {'query': 'dart'}),
            ('constrained', {'b': 'x'}),
          ]) {
            expect(
              resultText(
                await client.callTool(
                  CallToolRequest(name: name, arguments: arguments),
                ),
              ),
              'ok',
            );
          }
          expect(calls, 2);
          // Arguments that do not match are reported as such, and not as a
          // schema that cannot be evaluated.
          for (final name in ['required', 'constrained', 'never']) {
            final result = client.callTool(CallToolRequest(name: name));
            if (version == '2025-06-18') {
              await expectLater(
                result,
                throwsA(
                  isA<McpError>().having(
                    (e) => e.code,
                    'code',
                    ErrorCode.invalidParams.value,
                  ),
                ),
              );
            } else {
              final invalid = await result;
              expect(invalid.isError, isTrue);
              expect(
                resultText(invalid),
                startsWith("Invalid arguments for tool '$name': "),
              );
            }
          }
          expect(calls, 2);
        },
      );

      test(
        'a schema over a limit of mcp_dart fails at registration, not per call',
        () async {
          ObjectSchema wide(int properties) => Ack.object({
            for (var index = 0; index < properties; index++)
              'p$index': Ack.string().optional(),
          });
          ObjectSchema deep(int levels) {
            AckSchema<Object, Object> schema = Ack.string();
            for (var level = 0; level < levels; level++) {
              schema = Ack.object({'n': schema.optional()});
            }
            return schema as ObjectSchema;
          }

          for (final (name, input, limit) in [
            (
              'wide',
              wide(1023),
              'schema exceeds the maximum of 1024 subschemas',
            ),
            ('deep', deep(65), 'schema exceeds the maximum depth of 64'),
          ]) {
            expect(
              () => server.registerAckTool(
                name,
                input: input,
                callback: (args, extra) => textResult('wrong'),
              ),
              throwsA(
                isA<ArgumentError>().having(
                  (e) => e.message,
                  'message',
                  allOf(
                    contains("the input schema of tool '$name'"),
                    contains(limit),
                    // No advice on patterns or dialects, which are not the
                    // cause.
                    endsWith('such as a definitions entry.'),
                  ),
                ),
              ),
            );
          }

          var calls = 0;
          for (final (name, input) in [
            ('wide', wide(1022)),
            ('deep', deep(64)),
          ]) {
            server.registerAckTool(
              name,
              input: input,
              callback: (args, extra) {
                calls++;
                return textResult(name);
              },
            );
          }
          await connect();
          expect((await client.listTools()).tools.map((tool) => tool.name), {
            'wide',
            'deep',
          });
          for (final (name, arguments) in <(String, JsonMap)>[
            ('wide', {'p0': 'x', 'p1021': 'y'}),
            (
              'deep',
              {
                'n': {'n': <String, Object?>{}},
              },
            ),
          ]) {
            expect(
              resultText(
                await client.callTool(
                  CallToolRequest(name: name, arguments: arguments),
                ),
              ),
              name,
            );
          }
          expect(calls, 2);
        },
      );
    });
  }
}

/// Linked byte streams exercising MCP serialization and protocol negotiation.
class _TransportPair {
  final _toServer = StreamController<List<int>>.broadcast();
  final _toClient = StreamController<List<int>>.broadcast();

  late final client = IOStreamTransport(
    stream: _toClient.stream,
    sink: _toServer.sink,
  );
  late final server = IOStreamTransport(
    stream: _toServer.stream,
    sink: _toClient.sink,
  );

  Future<void> close() async {
    await client.close();
    await server.close();
    await _toServer.close();
    await _toClient.close();
  }
}

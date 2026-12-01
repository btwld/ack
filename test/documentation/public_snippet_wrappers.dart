import 'dart:convert';

import 'package:path/path.dart' as p;

const _ack = "import 'package:ack/ack.dart';";
const _builder =
    "import 'package:ack_json_schema_builder/ack_json_schema_builder.dart';";
const _convert = "import 'dart:convert';";
final _constraintMessage = RegExp(r'// (Constraints not met: .+)');
final _part = RegExp(r"^part '([\w.]+)\.g\.dart';$", multiLine: true);

const publicSnippetWrappers = <String, SnippetWrapper>{
  'program': SnippetWrapper.library(addAck: false),
  'body': SnippetWrapper.body(),
  'library': SnippetWrapper.library(),
  'expressions': SnippetWrapper.body(expressions: true),
  'model': SnippetWrapper.library(generated: true),
  'part-directive': SnippetWrapper.library(),
  'reference-user': SnippetWrapper.body(generated: true, splitAt: '// Usage:'),
  'reference-account': SnippetWrapper.body(
    generated: true,
    splitAt: 'final account =',
  ),
  'generator-signature': SnippetWrapper.library(
    imports: '''
import 'package:ack_generator/ack_generator.dart' as ack;
import 'package:ack_generator/ack_generator.dart' show AckJsonSchemaLibrary, AckJsonSchemaLibraryOptions;
import 'package:pub_semver/pub_semver.dart';''',
    after: '''
=> ack.generateAckSchemaLibrary(document: document, documentUri: documentUri,
  partStem: partStem, options: options, documents: documents,
  includeParts: includeParts, languageVersion: languageVersion);''',
  ),
  'settings': SnippetWrapper.library(stem: 'settings'),
  'use-settings': SnippetWrapper.body(imports: "import 'settings.dart';"),
  'error-data': SnippetWrapper.body(
    before: 'final schema = Ack.string();\nfinal data = 42;',
  ),
  'field-validator': SnippetWrapper.body(
    imports: "import 'package:flutter/material.dart';",
    before: 'final someSchema = Ack.string();\nTextFormField(',
    after: ',);',
  ),
  'serialization': SnippetWrapper.body(
    stem: 'serialization',
    splitAt: '// Example Usage',
  ),
  'serialized-map': SnippetWrapper.body(
    imports: "import 'serialization.dart';",
    before: "const jsonData = {'name': 'Ada', 'age': 20};",
  ),
  'serialized-model': SnippetWrapper.body(
    imports: "import 'package:ack_public_examples/docs/api-reference/index/user.dart';",
  ),
  'nested-object': SnippetWrapper.library(stem: 'nested_object'),
  'read-nested-object': SnippetWrapper.body(
    imports: "import 'nested_object.dart';",
    before: "const data = {'name': 'Ada', 'address': {'street': 'Main', 'city': 'A', 'zipCode': '01010'}};",
  ),
  'model-usage': SnippetWrapper.body(imports: "import 'models.dart';"),
  'schema-first-user': SnippetWrapper.library(generated: true, stem: 'user'),
  'schema-first-pet': SnippetWrapper.library(
    generated: true,
    stem: 'schema_first_pet',
  ),
  'profile': SnippetWrapper.library(generated: true, stem: 'profile'),
  'profile-static-members': SnippetWrapper.library(
    generated: true,
    stem: 'profile_static_members',
    before: '@Schemable()\nfinal class const Profile({required final String displayName}) with _\$ProfileAck {',
    after: '}',
  ),
  'profile-factory': SnippetWrapper.library(
    generated: true,
    stem: 'profile_factory',
    before: '@Schemable()\nfinal class const Profile({required final String displayName}) with _\$ProfileAck {',
    after: '}',
  ),
  'profile-typed-member': SnippetWrapper.library(
    generated: true,
    stem: 'profile_typed_member',
    before: '@Schemable()\nfinal class const Profile({required final String displayName}) with _\$ProfileAck {',
    after: '}',
  ),
  'task': SnippetWrapper.body(
    generated: true,
    stem: 'task',
    splitAt: 'TaskSchema.toJsonSchema()',
  ),
  'classic-profile': SnippetWrapper.library(
    generated: true,
    stem: 'classic_profile',
  ),
  'optional-example': SnippetWrapper.library(
    generated: true,
    stem: 'optional_example',
  ),
  'profile-patch': SnippetWrapper.library(
    generated: true,
    stem: 'profile_patch',
  ),
  'section': SnippetWrapper.library(generated: true, stem: 'section'),
  'class-first-pet': SnippetWrapper.library(
    generated: true,
    stem: 'class_first_pet',
  ),
  'other-file-order': SnippetWrapper.library(generated: true, stem: 'order'),
  'envelope': SnippetWrapper.library(generated: true, stem: 'envelope'),
  'json-key-field': SnippetWrapper.library(
    imports: "import 'package:json_annotation/json_annotation.dart';\nimport 'models.dart';",
    before: 'class Container {\n  Container(this.account);',
    after: '}',
  ),
  'migration-account': SnippetWrapper.library(
    generated: true,
    stem: 'account_summary',
  ),
  'quickstart-schema': SnippetWrapper.library(stem: 'user_schema'),
  'quickstart-parse': SnippetWrapper.body(
    imports: "import 'user_schema.dart';",
  ),
  'target-extension': SnippetWrapper.library(stem: 'adapter'),
  'target-test': SnippetWrapper.library(imports: "import 'adapter.dart';"),
  'positive-constraint': SnippetWrapper.body(
    stem: 'validation/constraints',
    splitAt: 'print(priceSchema',
  ),
  'custom-constraint-library': SnippetWrapper.library(
    stem: 'schemas/user_schema',
  ),
  'price-message': SnippetWrapper.body(
    imports: "import 'validation/constraints.dart';\nimport 'package:test/test.dart';",
    after: 'expect(result.getError().message, documentedMessage);',
    checkMessage: true,
    run: true,
  ),
  'sign-up': SnippetWrapper.library(stem: 'sign_up'),
  'form-submission': SnippetWrapper.library(
    imports: "import 'package:flutter/material.dart';",
    before: '''
class SignUpFormState extends State<SignUpForm> {
  final _usernameSchema = Ack.string();
  final _emailSchema = Ack.string().email();
  final _passwordSchema = Ack.string();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
''',
    after: '}',
    extraImports: "import 'sign_up.dart';",
  ),
  'schema-export': SnippetWrapper.library(stem: 'export'),
  'person-schema': SnippetWrapper.body(),
  'exported-model': SnippetWrapper.body(imports: "import 'export.dart';"),
  'api-specification': SnippetWrapper.body(
    imports: "$_convert\nimport 'export.dart';",
  ),
  'complex-schema': SnippetWrapper.library(imports: "import 'export.dart';"),
  'firebase-shape': SnippetWrapper.library(
    imports: "import 'package:ack_firebase_ai/ack_firebase_ai.dart';",
  ),
  'readme-user-parse': SnippetWrapper.library(
    imports: "import 'user_schema.dart';",
  ),
  'readme-user-list': SnippetWrapper.body(
    imports: "import 'user_schema.dart';",
    before: "const json = [{'name': 'Ada', 'email': 'ada@example.com'}];",
  ),
  'readme-account': SnippetWrapper.library(imports: "import 'account.dart';"),
  'readme-answer': SnippetWrapper.library(generated: true, stem: 'answer'),
  'builder-data': SnippetWrapper.body(
    imports: _builder,
    before: "const data = 'ACK_1';",
  ),
  'builder-library': SnippetWrapper.library(imports: _builder),
  'builder-validate': SnippetWrapper.body(
    before:
        "const data = {'name': 'Ada', 'email': 'ada@example.com', 'age': 20};",
  ),
  'search-tool': SnippetWrapper.library(stem: 'search_tool'),
  'raw-search-tool': SnippetWrapper.body(
    imports: """
import 'search_tool.dart';
import 'package:ack_mcp_dart/ack_mcp_dart.dart';
import 'package:mcp_dart/mcp_dart.dart';""",
  ),
};

// The preceding PRs replace two fences and add one to the model guide.
String? pendingSiblingWrapper(String path, String source) {
  return switch (path) {
    'docs/core-concepts/validation.mdx'
        when source.trim() == 'Ack.string().url()' =>
      'expressions',
    'docs/core-concepts/validation.mdx'
        when source.startsWith(
              '// Password must contain at least one uppercase letter\nAck.string().contains(',
            ) ||
            source.startsWith("Ack.string().contains('.') // Matches") =>
      'expressions',
    'docs/core-concepts/typesafe-schemas.mdx'
        when source.trim() ==
            '@JsonKey(fromJson: AccountSchema.fromJson, toJson: AccountSchema.encode)\nfinal Account account;' =>
      'json-key-field',
    _ => null,
  };
}

class SnippetWrapper {
  const SnippetWrapper.library({
    this.addAck = true,
    this.generated = false,
    this.stem,
    this.imports = '',
    this.extraImports = '',
    this.before = '',
    this.after = '',
    this.run = false,
  }) : body = false,
       expressions = false,
       splitAt = null,
       checkMessage = false;

  const SnippetWrapper.body({
    this.generated = false,
    this.stem,
    this.imports = '',
    this.before = '',
    this.after = '',
    this.expressions = false,
    this.splitAt,
    this.checkMessage = false,
    this.run = false,
  }) : addAck = true,
       body = true,
       extraImports = '';

  final bool addAck;
  final bool generated;
  final bool body;
  final bool expressions;
  final bool checkMessage;
  final bool run;
  final String? stem;
  final String? splitAt;
  final String imports;
  final String extraImports;
  final String before;
  final String after;

  String? fileName(String source) {
    final name = stem ?? (generated ? (_part.firstMatch(source)?[1]) : null);
    return name == null ? null : '$name.dart';
  }

  String render(String source, String location) {
    final importLines = [imports, extraImports];
    if (addAck && !source.contains(_ack)) importLines.add(_ack);
    final part = generated && !_part.hasMatch(source)
        ? "part '$stem.g.dart';"
        : '';
    final marker = '// Dart example from $location';
    if (!body) {
      if (before.isEmpty && part.isEmpty) {
        return '$marker\n${importLines.join('\n')}\n$source\n$after';
      }
      final lines = source.split('\n');
      return '''
$marker
${importLines.join('\n')}
${lines.where((line) => line.startsWith('import ')).join('\n')}
$part
$before
${lines.where((line) => !line.startsWith('import ')).join('\n')}
$after
''';
    }
    final lines = source.split('\n');
    importLines.addAll(lines.where((line) => line.startsWith('import ')));
    var code = lines.where((line) => !line.startsWith('import ')).join('\n');
    var declarations = '';
    if (splitAt case final delimiter?) {
      final offset = code.indexOf(delimiter);
      if (offset < 0) throw StateError('$location is missing $delimiter');
      declarations = code.substring(0, offset);
      code = code.substring(offset);
    }
    if (expressions) code = _expressionStatements(code);
    final message = checkMessage
        ? 'const documentedMessage = ${jsonEncode(_constraintMessage.firstMatch(code)![1])};'
        : '';
    return '''
$marker
${importLines.join('\n')}
$part
$declarations
Future<void> main() async {
$before
$code
$message
$after
}
''';
  }
}

// These reference blocks show one call per line, with optional chained calls
// indented on the next line and optional trailing comments.
String _expressionStatements(String source) {
  final lines = source.split('\n');
  final inlineComment = RegExp(r'\s+//');
  return [
    for (final (index, line) in lines.indexed)
      if (line.trim().isEmpty ||
          line.trimLeft().startsWith('//') ||
          (index + 1 < lines.length &&
              lines[index + 1].trimLeft().startsWith('.')))
        line
      else if (inlineComment.firstMatch(line) case final comment?)
        '${line.substring(0, comment.start)};${line.substring(comment.start)}'
      else
        '$line;',
  ].join('\n');
}

Map<String, String> projectFiles(Map<String, String> versions) {
  String locked(String name) => '  $name: ${jsonEncode(versions[name]!)}';
  String local(String name) =>
      '  $name: {path: ${jsonEncode(p.absolute('packages', name))}}';
  return {
    'pubspec.yaml':
        '''
name: ack_public_examples
publish_to: none
environment:
  sdk: '>=3.13.0 <4.0.0'
dependencies:
  flutter: {sdk: flutter}
${['ack', 'ack_firebase_ai', 'ack_json_schema_builder', 'ack_mcp_dart'].map(local).join('\n')}
${['firebase_ai', 'firebase_core', 'http', 'json_annotation', 'json_schema_builder', 'mcp_dart', 'pub_semver', 'test', 'unorm_dart'].map(locked).join('\n')}
dev_dependencies:
  flutter_test: {sdk: flutter}
${local('ack_generator')}
${locked('build_runner')}
dependency_overrides:
${local('ack')}
''',
    'lib/docs/core-concepts/typesafe-schemas/address.dart':
        '''
$_ack
part 'address.g.dart';
@Schemable()
final class const Address({required final String street}) with _\$AddressAck;
''',
    'lib/docs/guides/json-schema-integration/person.schema.json': r'''
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "$defs": {
    "Person": {
      "type": "object",
      "properties": {"name": {"type": "string"}, "age": {"type": "integer"}},
      "required": ["name", "age"]
    }
  }
}
''',
  };
}

@Tags(['integration'])
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'offline_build_versions.dart';

Directory _projectRoot() {
  var projectRoot = Directory.current;
  while (!Directory(p.join(projectRoot.path, 'packages', 'ack_generator'))
      .existsSync()) {
    projectRoot = projectRoot.parent;
  }
  return projectRoot;
}

Future<ProcessResult> _run(Directory directory, List<String> arguments) {
  return Process.run('dart', arguments, workingDirectory: directory.path);
}

void _expectSuccess(ProcessResult result, String command) {
  expect(
    result.exitCode,
    0,
    reason:
        '$command failed\nSTDOUT:\n${result.stdout}\nSTDERR:\n${result.stderr}',
  );
}

int _helperDefinitionCount(String source, String className, String suffix) {
  return RegExp(
    '^[^\\n]*_\\\$$className$suffix\\(',
    multiLine: true,
  ).allMatches(source).length;
}

void main() {
  test('ack_generator alone generates direct runtime helpers in .g.dart without json_serializable', () async {
    final projectRoot = _projectRoot();
    final temporary = await Directory.systemTemp.createTemp(
      'ack_json_ack_only_',
    );
    try {
      Directory(p.join(temporary.path, 'lib')).createSync();
      File(p.join(temporary.path, 'pubspec.yaml')).writeAsStringSync('''
name: ack_json_ack_only
publish_to: none
environment:
  sdk: '>=3.9.0 <4.0.0'
dependencies:
  ack:
    path: ${p.join(projectRoot.path, 'packages', 'ack')}
dev_dependencies:
  ack_generator:
    path: ${p.join(projectRoot.path, 'packages', 'ack_generator')}
$offlineBuildVersions
dependency_overrides:
  ack:
    path: ${p.join(projectRoot.path, 'packages', 'ack')}
''');
      File(p.join(temporary.path, 'lib', 'user.dart')).writeAsStringSync(r'''
import 'package:ack/ack.dart';

part 'user.g.dart';

@Schemable()
final userSchema = Ack.object({
  'name': Ack.string(),
  'createdAt': Ack.datetime(),
});
''');

      _expectSuccess(
        await _run(temporary, ['pub', 'get', '--offline']),
        'dart pub get --offline',
      );
      _expectSuccess(
        await _run(temporary, ['run', 'build_runner', 'build']),
        'clean build_runner build',
      );

      final generatedPart = File(p.join(temporary.path, 'lib', 'user.g.dart'))
          .readAsStringSync();

      expect(generatedPart, contains('AckModelGenerator'));
      expect(generatedPart, contains('User._fromAckRuntime'));
      expect(generatedPart, contains('model._toAckRuntime()'));
      expect(generatedPart, isNot(contains('generatedJson')));
      expect(generatedPart, isNot(contains('JsonSerializableGenerator')));
    } finally {
      temporary.deleteSync(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('ordinary json_serializable coexists in the same .g.dart part via combining_builder', () async {
    final projectRoot = _projectRoot();
    final temporary = await Directory.systemTemp.createTemp(
      'ack_json_coexist_',
    );
    try {
      Directory(p.join(temporary.path, 'lib')).createSync();
      Directory(p.join(temporary.path, 'test')).createSync();
      File(p.join(temporary.path, 'pubspec.yaml')).writeAsStringSync('''
name: ack_json_coexist
publish_to: none
environment:
  sdk: '>=3.9.0 <4.0.0'
dependencies:
  ack:
    path: ${p.join(projectRoot.path, 'packages', 'ack')}
  json_annotation: ^4.12.0
dev_dependencies:
  ack_generator:
    path: ${p.join(projectRoot.path, 'packages', 'ack_generator')}
$offlineBuildVersions
  json_serializable: ^6.14.1
  # json_serializable 6.14.1 does not compile against source_helper 1.4.0.
  # 6.15.1 fixes that and requires Dart 3.12.
  source_helper: '>=1.3.10 <1.4.0'
  test: ^1.29.0
dependency_overrides:
  ack:
    path: ${p.join(projectRoot.path, 'packages', 'ack')}
''');
      File(p.join(temporary.path, 'build.yaml')).writeAsStringSync('''
targets:
  \$default:
    builders:
      json_serializable:
        options:
          include_if_null: true
''');
      File(p.join(temporary.path, 'lib', 'same.dart')).writeAsStringSync(r'''
import 'package:ack/ack.dart';
import 'package:json_annotation/json_annotation.dart';

part 'same.g.dart';

@Schemable()
final userSchema = Ack.object({
  'name': Ack.string(),
  'nickname': Ack.string().optional(),
});

@JsonSerializable()
final class SameEnvelope {
  const SameEnvelope({required this.count, this.label});
  factory SameEnvelope.fromJson(Map<String, dynamic> json) =>
      _$SameEnvelopeFromJson(json);
  final int count;
  final String? label;
  Map<String, dynamic> toJson() => _$SameEnvelopeToJson(this);
}
''');
      File(p.join(temporary.path, 'test', 'runtime_test.dart'))
          .writeAsStringSync(r'''
import 'package:ack_json_coexist/same.dart';
import 'package:test/test.dart';

void main() {
  test('Ack optional null stays omitted when consumer include_if_null is true', () {
    expect(User(name: 'Ada').toJson(), {'name': 'Ada'});
    expect(const SameEnvelope(count: 1).toJson(), {
      'count': 1,
      'label': null,
    });
  });
}
''');

      _expectSuccess(
        await _run(temporary, ['pub', 'get', '--offline']),
        'dart pub get --offline',
      );
      _expectSuccess(
        await _run(temporary, ['run', 'build_runner', 'build']),
        'build_runner build',
      );
      _expectSuccess(
        await _run(temporary, ['analyze', '--fatal-infos']),
        'dart analyze --fatal-infos',
      );

      final combinedJson = File(p.join(temporary.path, 'lib', 'same.g.dart'))
          .readAsStringSync();
      expect(_helperDefinitionCount(combinedJson, 'User', 'FromJson'), 0);
      expect(_helperDefinitionCount(combinedJson, 'User', 'ToJson'), 0);
      expect(
        _helperDefinitionCount(combinedJson, 'SameEnvelope', 'FromJson'),
        1,
      );
      expect(_helperDefinitionCount(combinedJson, 'SameEnvelope', 'ToJson'), 1);
      expect(combinedJson, contains('User._fromAckRuntime'));
      expect(combinedJson, contains('JsonSerializableGenerator'));
      _expectSuccess(await _run(temporary, ['test']), 'dart test');
    } finally {
      temporary.deleteSync(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test(
    'prefixed barrel Schemable imports compile cleanly into .g.dart',
    () async {
      final projectRoot = _projectRoot();
      final temporary = await Directory.systemTemp.createTemp(
        'ack_json_barrel_',
      );
      try {
        Directory(p.join(temporary.path, 'lib')).createSync();
        Directory(p.join(temporary.path, 'test')).createSync();
        File(p.join(temporary.path, 'pubspec.yaml')).writeAsStringSync('''
name: ack_json_barrel
publish_to: none
environment:
  sdk: '>=3.9.0 <4.0.0'
dependencies:
  ack:
    path: ${p.join(projectRoot.path, 'packages', 'ack')}
dev_dependencies:
  ack_generator:
    path: ${p.join(projectRoot.path, 'packages', 'ack_generator')}
$offlineBuildVersions
  test: ^1.29.0
dependency_overrides:
  ack:
    path: ${p.join(projectRoot.path, 'packages', 'ack')}
''');
        File(p.join(temporary.path, 'lib', 'role.dart'))
            .writeAsStringSync('enum Role { admin, member }\n');
        File(p.join(temporary.path, 'lib', 'support.dart')).writeAsStringSync(
          "export 'package:ack/ack.dart';\n"
          "export 'package:ack/annotations.dart';\n"
          "export 'role.dart';\n",
        );
        File(p.join(temporary.path, 'lib', 'user.dart')).writeAsStringSync(r'''
import 'support.dart' as support;

part 'user.g.dart';

@support.Schemable()
final userSchema = support.Ack.object({
  'name': support.Ack.string(),
  'role': support.Ack.enumValues(support.Role.values),
});
''');
        File(p.join(temporary.path, 'test', 'runtime_test.dart'))
            .writeAsStringSync(r'''
import 'package:ack_json_barrel/user.dart';
import 'package:test/test.dart';

void main() {
  test('prefixed barrel models compile and round-trip', () {
    expect(User.parse({'name': 'Ada', 'role': 'admin'}).toJson(), {
      'name': 'Ada',
      'role': 'admin',
    });
  });
}
''');

        _expectSuccess(
          await _run(temporary, ['pub', 'get', '--offline']),
          'dart pub get --offline',
        );
        _expectSuccess(
          await _run(temporary, ['run', 'build_runner', 'build']),
          'clean build_runner build',
        );
        _expectSuccess(
          await _run(temporary, ['analyze', '--fatal-infos']),
          'dart analyze --fatal-infos',
        );

        final generatedPart = File(p.join(temporary.path, 'lib', 'user.g.dart'))
            .readAsStringSync();
        expect(generatedPart, contains('support.AckModelAdapter'));
        expect(generatedPart, contains('final support.Role role;'));
        _expectSuccess(await _run(temporary, ['test']), 'dart test');
      } finally {
        temporary.deleteSync(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  // The recipes of the `json_serializable` section in
  // docs/core-concepts/typesafe-schemas.mdx.
  test(
    'a json_serializable class holds an Ack model from its own package',
    () async {
      final projectRoot = _projectRoot();
      final temporary = await Directory.systemTemp.createTemp(
        'ack_json_model_field_',
      );
      try {
        Directory(p.join(temporary.path, 'lib')).createSync();
        Directory(p.join(temporary.path, 'test')).createSync();
        File(p.join(temporary.path, 'pubspec.yaml')).writeAsStringSync('''
name: ack_json_model_field
publish_to: none
environment:
  sdk: '>=3.9.0 <4.0.0'
dependencies:
  ack:
    path: ${p.join(projectRoot.path, 'packages', 'ack')}
  json_annotation: ^4.12.0
dev_dependencies:
  ack_generator:
    path: ${p.join(projectRoot.path, 'packages', 'ack_generator')}
$offlineBuildVersions
  json_serializable: ^6.14.1
  # The same bound as the coexisting fixture above.
  source_helper: '>=1.3.10 <1.4.0'
  test: ^1.29.0
dependency_overrides:
  ack:
    path: ${p.join(projectRoot.path, 'packages', 'ack')}
''');
        File(p.join(temporary.path, 'lib', 'customer.dart'))
            .writeAsStringSync(r'''
import 'package:ack/ack.dart';
import 'package:json_annotation/json_annotation.dart';

part 'customer.g.dart';

@Schemable()
final class Account with _$AccountAck {
  const Account({required this.id, required this.balance});

  final String id;

  @HasMin(0)
  final int balance;
}

final class AccountConverter
    implements JsonConverter<Account, Map<String, dynamic>> {
  const AccountConverter();

  @override
  Account fromJson(Map<String, dynamic> json) => AccountSchema.fromJson(json);

  @override
  Map<String, dynamic> toJson(Account object) => object.toJson();
}

@JsonSerializable()
final class Customer {
  const Customer({required this.account, this.savings, this.others = const []});

  factory Customer.fromJson(Map<String, dynamic> json) =>
      _$CustomerFromJson(json);

  @AccountConverter()
  final Account account;

  @AccountConverter()
  final Account? savings;

  @AccountConverter()
  final List<Account> others;

  Map<String, dynamic> toJson() => _$CustomerToJson(this);
}

Account _accountFromJson(Map<String, dynamic> json) =>
    AccountSchema.fromJson(json);

Map<String, dynamic> _accountToJson(Account account) => account.toJson();

@JsonSerializable()
final class Transfer {
  const Transfer({required this.payee});

  factory Transfer.fromJson(Map<String, dynamic> json) =>
      _$TransferFromJson(json);

  @JsonKey(fromJson: _accountFromJson, toJson: _accountToJson)
  final Account payee;

  Map<String, dynamic> toJson() => _$TransferToJson(this);
}
''');
        File(p.join(temporary.path, 'test', 'runtime_test.dart'))
            .writeAsStringSync(r'''
import 'dart:convert';

import 'package:ack/ack.dart';
import 'package:ack_json_model_field/customer.dart';
import 'package:test/test.dart';

Map<String, dynamic> _json(String text) =>
    jsonDecode(text) as Map<String, dynamic>;

/// The Ack error for the `balance` of an account, not a cast error.
final _invalidBalance = throwsA(
  isA<AckException>().having((e) => '$e', 'text', contains('#/balance')),
);

void main() {
  group('a JsonConverter', () {
    test('round-trips the Ack model', () {
      final json = _json(
        '{"account": {"id": "a1", "balance": 10}, '
        '"savings": {"id": "a2", "balance": 0}, '
        '"others": [{"id": "a3", "balance": 5}]}',
      );
      final customer = Customer.fromJson(json);
      expect(customer.account, const Account(id: 'a1', balance: 10));
      expect(customer.savings, const Account(id: 'a2', balance: 0));
      expect(customer.others, const [Account(id: 'a3', balance: 5)]);
      expect(jsonDecode(jsonEncode(customer)), json);
    });

    test('runs the Ack validation', () {
      for (final balance in ['-1', '"ten"']) {
        expect(
          () => Customer.fromJson(
            _json('{"account": {"id": "a1", "balance": $balance}}'),
          ),
          _invalidBalance,
          reason: balance,
        );
      }
    });

    test('covers a nullable field', () {
      for (final savings in ['', ', "savings": null']) {
        final customer = Customer.fromJson(
          _json('{"account": {"id": "a1", "balance": 10}$savings}'),
        );
        expect(customer.savings, isNull, reason: savings);
        expect(customer.toJson()['savings'], isNull, reason: savings);
      }
      expect(
        () => Customer.fromJson(
          _json(
            '{"account": {"id": "a1", "balance": 10}, '
            '"savings": {"id": "a2", "balance": -1}}',
          ),
        ),
        _invalidBalance,
      );
    });
  });

  test('top-level functions round-trip and validate the Ack model', () {
    final json = _json('{"payee": {"id": "a1", "balance": 10}}');
    final transfer = Transfer.fromJson(json);
    expect(transfer.payee, const Account(id: 'a1', balance: 10));
    expect(jsonDecode(jsonEncode(transfer)), json);
    expect(
      () => Transfer.fromJson(_json('{"payee": {"id": "a1", "balance": -1}}')),
      _invalidBalance,
    );
  });
}
''');

        _expectSuccess(
          await _run(temporary, ['pub', 'get', '--offline']),
          'dart pub get --offline',
        );
        _expectSuccess(
          await _run(temporary, ['run', 'build_runner', 'build']),
          'build_runner build',
        );
        _expectSuccess(
          await _run(temporary, ['analyze', '--fatal-infos']),
          'dart analyze --fatal-infos',
        );

        final combinedPart = File(
          p.join(temporary.path, 'lib', 'customer.g.dart'),
        ).readAsStringSync();
        expect(combinedPart, contains('AckModelGenerator'));
        expect(combinedPart, contains('JsonSerializableGenerator'));
        _expectSuccess(await _run(temporary, ['test']), 'dart test');

        // json_serializable cannot see the generated facade of its own
        // package, so naming it in the annotation fails the build.
        File(p.join(temporary.path, 'lib', 'receipt.dart'))
            .writeAsStringSync(r'''
import 'package:json_annotation/json_annotation.dart';

import 'customer.dart';

part 'receipt.g.dart';

@JsonSerializable()
final class Receipt {
  const Receipt({required this.account});

  factory Receipt.fromJson(Map<String, dynamic> json) =>
      _$ReceiptFromJson(json);

  @JsonKey(fromJson: AccountSchema.fromJson, toJson: AccountSchema.encode)
  final Account account;

  Map<String, dynamic> toJson() => _$ReceiptToJson(this);
}
''');
        final facadeInAnnotation = await _run(temporary, [
          'run',
          'build_runner',
          'build',
        ]);
        final output =
            '${facadeInAnnotation.stdout}\n${facadeInAnnotation.stderr}';
        expect(facadeInAnnotation.exitCode, isNot(0), reason: output);
        expect(output, contains('json_serializable on lib/receipt.dart'));
        expect(
          output,
          contains('Could not generate `fromJson` code for `account`.'),
        );
      } finally {
        temporary.deleteSync(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

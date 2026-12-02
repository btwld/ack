import 'package:ack_generator/src/analyzer/schema_first_names.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:test/test.dart';

void main() {
  const names = [
    ('ID', 'id', 'Id'),
    ('UserID', 'userId', 'UserId'),
    ('userID', 'userId', 'UserId'),
    ('user_id', 'userId', 'UserId'),
    ('HTTPServer', 'httpServer', 'HttpServer'),
    ('URLIsValid', 'urlIsValid', 'UrlIsValid'),
    ('URLs', 'urls', 'Urls'),
    ('URLsParser', 'urlsParser', 'UrlsParser'),
    ('api_URL', 'apiUrl', 'ApiUrl'),
    ('ipv4Address', 'ipv4Address', 'Ipv4Address'),
    ('sha256Hash', 'sha256Hash', 'Sha256Hash'),
    ('OAuth2Token', 'oAuth2Token', 'OAuth2Token'),
    ('address_2', 'address2', 'Address2'),
    ('user.id', 'userId', 'UserId'),
    ('x_1_2', 'x12', 'X12'),
    ('x_12', 'x12', 'X12'),
    ('Name', 'name', 'Name'),
    ('name', 'name', 'Name'),
    ('_id', 'id', 'Id'),
    ('id', 'id', 'Id'),
    (r'$id', 'id', 'Id'),
    (r'cost$usd', 'costUsd', 'CostUsd'),
    ('@type', 'type', 'Type'),
    ('@HTTPStatus', 'httpStatus', 'HttpStatus'),
    ('1st_place', '1stPlace', '1stPlace'),
    ('123', '123', '123'),
    ('Default', 'default', 'Default'),
    ('_class', 'class', 'Class'),
  ];
  for (final (key, field, type) in names) {
    test('uses one naming rule for wire key "$key"', () {
      expect(ackSchemaFirstDartFieldName(key), field);
      expect(ackSchemaFirstDiscriminatorName(key), field);
      expect(ackSchemaFirstTypeNameSegment(key), type);
    });
  }

  test('rejects non-ASCII letters before splitting words', () {
    for (final key in ['café', 'já_ok', 'naïve_name', '東京']) {
      expect(
        ackSchemaFirstWireKeyProblem(key),
        allOf(contains('non-ASCII letters'), contains('@AckKey')),
        reason: key,
      );
    }
    expect(ackSchemaFirstWireKeyProblem('😀_hello'), isNull);
  });

  test(
    'rejects empty, digit-led, and reserved field names after conversion',
    () {
      for (final key in ['123', '1st_place', 'Default', '_class']) {
        expect(
          ackSchemaFirstFieldNameProblem(
            ackSchemaFirstDartFieldName(key),
            capturesExtras: false,
          ),
          isNotNull,
          reason: key,
        );
      }
    },
  );

  test('member checks distinguish keywords from generated type collisions', () {
    for (final entry in Keyword.keywords.entries) {
      if (entry.value.isReservedWord) continue;
      final name = entry.key;
      expect(
        ackSchemaFirstFieldNameProblem(name, capturesExtras: false),
        name == 'dynamic'
            ? 'shadows the dynamic type used by generated JSON methods.'
            : isNull,
        reason: name,
      );
      final parsed = parseString(
        content:
            '''class Fields {
  const Fields({required this.$name});
  final bool $name;
  Fields copyWith({bool? $name}) => Fields($name: $name ?? this.$name);
}
''',
        throwIfDiagnostics: false,
      );
      expect(parsed.errors, isEmpty, reason: name);
    }
  });

  test('reserved words remain invalid field names', () {
    for (final entry in Keyword.keywords.entries) {
      if (!entry.value.isReservedWord) continue;
      expect(
        ackSchemaFirstFieldNameProblem(entry.key, capturesExtras: false),
        startsWith('maps to the reserved Dart word'),
        reason: entry.key,
      );
    }
  });
}

import 'package:ack/ack.dart';
import 'package:ack_example/additional_properties_example.dart';
import 'package:test/test.dart';

List<Object?> _nestedList(int depth) {
  var value = <Object?>[];
  for (var i = 1; i < depth; i++) {
    value = [value];
  }
  return value;
}

Map<String, Object?> _userConfig(Object? extra) => {
  'username': 'leo',
  'email': 'leo@example.com',
  'extra': extra,
};

SchemaError _propertyError(SchemaResult<Object> result) =>
    (result.getError() as SchemaNestedError).errors.single;

Matcher _depthError(String path) => isA<SchemaConstraintsError>()
    .having((error) => error.path, 'path', path)
    .having(
      (error) => error.constraints.single.constraintKey,
      'constraint key',
      'max_collection_depth',
    );

void main() {
  group('Additional properties examples', () {
    test('additionalProperties excludes declared fields', () {
      final config = UserConfig.parse({
        'username': 'leo',
        'email': 'leo@example.com',
        'theme': 'dark',
        'retries': 3,
      });

      expect(config.username, 'leo');
      expect(config.email, 'leo@example.com');
      expect(config.additionalProperties, {'theme': 'dark', 'retries': 3});
    });

    test('encode writes extras first and declared fields win', () {
      final config = UserConfig(
        username: 'leo',
        email: 'leo@example.com',
        additionalProperties: {'theme': 'dark', 'username': 'intruder'},
      );
      final json = config.toJson();

      expect(json['username'], 'leo');
      expect(json['email'], 'leo@example.com');
      expect(json['theme'], 'dark');
      expect(json.containsKey('additionalProperties'), isFalse);
    });

    test('passthrough additional properties are preserved', () {
      final request = ApiRequest.parse({
        'method': 'POST',
        'url': 'https://api.example.com/users',
        'headers': {'x-trace': '123'},
        'timeoutMs': 5000,
      });

      expect(request.method, 'POST');
      expect(request.url, 'https://api.example.com/users');
      expect(request.additionalProperties, {
        'headers': {'x-trace': '123'},
        'timeoutMs': 5000,
      });
    });

    test('empty-schema passthrough keeps all additional properties', () {
      final data = {'enabled': true, 'rollout': 25, 'label': 'beta'};
      final dynamicData = DynamicData.parse(data);

      expect(dynamicData.additionalProperties, data);
    });
  });

  // The schema validates an unknown property as an arbitrary JSON value
  // before the model stores it, so the model constructor never receives a
  // value it would reject with an ArgumentError.
  group('Additional properties are validated before the model is built', () {
    final depthPath = '#/extra${'/0' * 99}';

    test('the model accepts 99 nested lists and round-trips them', () {
      final input = _userConfig(_nestedList(99));

      final config = UserConfig.safeParse(input).getOrThrow()!;
      expect(config.additionalProperties.keys, ['extra']);
      expect(deepEquals(config.toJson(), input), isTrue);
    });

    test('the model reports 100 nested lists as a validation failure', () {
      final input = _userConfig(_nestedList(100));

      expect(
        _propertyError(UserConfig.safeParse(input)),
        _depthError(depthPath),
      );
      expect(() => UserConfig.parse(input), throwsA(isA<AckException>()));
      expect(() => UserConfig.fromJson(input), throwsA(isA<AckException>()));
    });

    test('the model reports cyclic and non-JSON values', () {
      final cycle = <Object?>[];
      cycle.add(cycle);

      for (final extra in <Object>[
        cycle,
        DateTime.utc(2024),
        double.nan,
        {1, 2},
        {3: 'three'},
      ]) {
        final error = _propertyError(UserConfig.safeParse(_userConfig(extra)));
        expect(error, isA<SchemaValidationError>());
        expect(error.path, '#/extra');
      }
    });

    test('toJson reports a non-JSON value given to the constructor', () {
      final config = UserConfig(
        username: 'leo',
        email: 'leo@example.com',
        additionalProperties: {'when': DateTime.utc(2024)},
      );

      expect(_propertyError(config.safeToJson()).path, '#/when');
      expect(config.toJson, throwsA(isA<AckException>()));
    });

    test('a wire view of the schema applies the same limit', () {
      // Class-first models expose this view of their object as `wireSchema`.
      final wire = Ack.preserveBoundary(userConfigSchema);
      final within = _userConfig(_nestedList(99));

      for (final result in [wire.safeParse(within), wire.safeEncode(within)]) {
        expect(deepEquals(result.getOrThrow(), within), isTrue);
      }
      for (final depth in [100, 20000]) {
        final beyond = _userConfig(_nestedList(depth));
        for (final result in [
          wire.safeParse(beyond),
          wire.safeEncode(beyond),
        ]) {
          expect(
            _propertyError(result),
            _depthError(depthPath),
            reason: '$depth nested lists',
          );
        }
      }
    });
  });
}

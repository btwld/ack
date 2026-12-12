@Tags(['integration'])
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'offline_build_versions.dart';

Future<ProcessResult> _run(Directory directory, List<String> arguments) =>
    Process.run('dart', arguments, workingDirectory: directory.path);

void _expectSuccess(ProcessResult result, String command) {
  expect(
    result.exitCode,
    0,
    reason:
        '$command failed\nSTDOUT:\n${result.stdout}\nSTDERR:\n${result.stderr}',
  );
}

Map<String, String> _generatedFiles(Directory directory) => {
  for (final file
      in directory
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.g.dart')))
    p.relative(file.path, from: directory.path): file.readAsStringSync(),
};

void main() {
  test(
    'class-first facades compose across libraries from a clean build',
    () async {
      var projectRoot = Directory.current;
      while (!Directory(p.join(projectRoot.path, 'packages', 'ack_generator'))
          .existsSync()) {
        projectRoot = projectRoot.parent;
      }
      final temporary = await Directory.systemTemp.createTemp(
        'ack_class_first_nested_',
      );
      try {
        Directory(p.join(temporary.path, 'lib')).createSync();
        Directory(p.join(temporary.path, 'test')).createSync();
        File(p.join(temporary.path, 'pubspec.yaml')).writeAsStringSync('''
name: ack_class_first_nested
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
        File(p.join(temporary.path, 'lib', 'address.dart'))
            .writeAsStringSync(r'''
import 'package:ack/ack.dart';

part 'address.g.dart';

@Schemable(schemaName: 'PostalAddressSchema')
final class Address with _$AddressAck {
  const Address({required this.city});

  final String city;

  static final fromJson = PostalAddressSchema.fromJson;
}

@Schemable()
final class AddressBook with _$AddressBookAck {
  const AddressBook({required this.primary, this.secondary});

  final Address primary;
  final Address? secondary;
}

@Schemable(caseStyle: AckCaseStyle.kebab)
final class Label with _$LabelAck {
  const Label({required this.postCode, this.lineCount = 1});

  final String postCode;
  final int lineCount;
}
''');
        File(p.join(temporary.path, 'lib', 'customer.dart'))
            .writeAsStringSync(r'''
import 'package:ack/ack.dart';

import 'address.dart' show Address, PostalAddressSchema;

part 'customer.g.dart';

@Schemable()
final class Customer with _$CustomerAck {
  const Customer({
    this.primary = const Address(city: 'Default City'),
    this.secondary,
  });

  final Address primary;
  final Address? secondary;
}
''');
        File(p.join(temporary.path, 'lib', 'models.dart'))
            .writeAsStringSync("export 'address.dart';\n");
        File(p.join(temporary.path, 'lib', 'parcel.dart'))
            .writeAsStringSync(r'''
import 'package:ack/ack.dart';

import 'models.dart' as models;

part 'parcel.g.dart';

@Schemable()
final class Parcel with _$ParcelAck {
  const Parcel({required this.destination});

  final models.Address destination;
}
''');
        File(p.join(temporary.path, 'lib', 'north.dart')).writeAsStringSync(r'''
import 'package:ack/ack.dart';

part 'north.g.dart';

@Schemable()
final class Place with _$PlaceAck {
  const Place({required this.name});

  final String name;
}
''');
        File(p.join(temporary.path, 'lib', 'south.dart')).writeAsStringSync(r'''
import 'package:ack/ack.dart';

part 'south.g.dart';

@Schemable()
final class Place with _$PlaceAck {
  const Place({required this.name});

  final String name;
}
''');
        File(p.join(temporary.path, 'lib', 'itinerary.dart'))
            .writeAsStringSync(r'''
import 'package:ack/ack.dart';

import 'north.dart' as north;
import 'south.dart' as south;

part 'itinerary.g.dart';

@Schemable()
final class Itinerary with _$ItineraryAck {
  const Itinerary({required this.start, required this.finish});

  final north.Place start;
  final south.Place finish;
}
''');
        File(p.join(temporary.path, 'lib', 'pet.dart')).writeAsStringSync(r'''
import 'package:ack/ack.dart';

part 'pet.g.dart';

@Schemable(discriminatorKey: 'type')
sealed class Pet with _$PetAck {
  const Pet({required this.id});

  final String id;
}

final class Cat extends Pet with _$CatAck {
  const Cat({required super.id, required this.lives});

  final int lives;
}
''');
        File(p.join(temporary.path, 'lib', 'order.dart')).writeAsStringSync(r'''
import 'package:ack/ack.dart';

import 'address.dart' as address;
import 'pet.dart' as pets;

part 'order.g.dart';

@Schemable()
final class Order with _$OrderAck {
  const Order({
    required this.shipping,
    required this.history,
    required this.uniqueAddresses,
    required this.pet,
    required this.cat,
  });

  final address.Address shipping;
  final List<List<address.Address>> history;
  final Set<address.Address> uniqueAddresses;
  final pets.Pet pet;
  final pets.Cat cat;
}
''');
        File(p.join(temporary.path, 'lib', 'legacy.dart'))
            .writeAsStringSync(r'''
import 'package:ack/ack.dart';

part 'legacy.g.dart';

@Schemable(name: 'LegacyAddress')
final legacyAddressContract = Ack.object({'city': Ack.string()});
''');
        File(p.join(temporary.path, 'lib', 'holder.dart'))
            .writeAsStringSync(r'''
import 'package:ack/ack.dart';

import 'legacy.dart' as legacy;

part 'holder.g.dart';

@Schemable()
final class Holder with _$HolderAck {
  const Holder({
    required this.primary,
    this.optional,
    @HasMinItems(1) required this.history,
    required this.matrix,
    required this.unique,
  });

  final legacy.LegacyAddress primary;
  final legacy.LegacyAddress? optional;
  final List<legacy.LegacyAddress> history;
  final List<List<legacy.LegacyAddress>> matrix;
  final Set<legacy.LegacyAddress> unique;
}
''');
        File(p.join(temporary.path, 'lib', 'value_models.dart'))
            .writeAsStringSync(r'''
import 'package:ack/ack.dart';

part 'value_models.g.dart';

final class Token {
  const Token(this.value);
  final String value;
  static int decodes = 0;
  static int encodes = 0;

  static Token decode(String value) {
    decodes++;
    return Token(value);
  }

  static String encode(Token token) {
    encodes++;
    return token.value;
  }

  @override
  bool operator ==(Object other) => other is Token && other.value == value;
  @override
  int get hashCode => value.hashCode;
}

@Schemable()
final scalarSchema = Ack.integer();
@Schemable()
final stringsSchema = Ack.list(Ack.string());
@Schemable()
StringSchema get getterLabelSchema => Ack.string();
@Schemable()
final encodedSchema = Ack.string().codec<Token>(
  decode: Token.decode,
  encode: Token.encode,
);
''');
        File(p.join(temporary.path, 'lib', 'value_holder.dart'))
            .writeAsStringSync(r'''
import 'package:ack/ack.dart';
import 'value_models.dart' as values;

part 'value_holder.g.dart';

@Schemable()
final class ValueHolder with _$ValueHolderAck {
  const ValueHolder({
    required this.scalar,
    required this.strings,
    required this.encoded,
    required this.getterLabel,
    required this.history,
    required this.unique,
    this.patch = const JsonMaybe.absent(),
    required this.sets,
    required this.nestedSets,
  });

  final values.Scalar scalar;
  final values.Strings strings;
  final values.Encoded encoded;
  final values.GetterLabel getterLabel;
  final List<values.Scalar> history;
  final Set<values.Scalar> unique;
  final JsonMaybe<values.Encoded> patch;
  final Map<String, Set<int>?> sets;
  final Map<String, Map<String, Set<String>?>?> nestedSets;
}
''');
        File(p.join(temporary.path, 'lib', 'address_envelope.dart'))
            .writeAsStringSync(r'''
import 'package:ack/ack.dart';

import 'address.dart' as address;

part 'address_envelope.g.dart';

@Schemable()
final addressEnvelopeSchema = Ack.object({
  'primary': address.PostalAddressSchema.schema,
  'optional': address.PostalAddressSchema.schema.optional(),
  'nullable': address.PostalAddressSchema.schema.nullable(),
  'history': Ack.list(address.PostalAddressSchema.schema),
  'unique': Ack.list(address.PostalAddressSchema.schema).codec<Set<address.Address>>(
    decode: (items) => items.toSet(),
    encode: (items) => items.toList(growable: false),
  ),
});
''');
        File(p.join(temporary.path, 'test', 'nested_test.dart'))
            .writeAsStringSync(r'''
import 'package:ack_class_first_nested/address.dart';
import 'package:ack_class_first_nested/address_envelope.dart';
import 'package:ack_class_first_nested/customer.dart';
import 'package:ack_class_first_nested/holder.dart';
import 'package:ack_class_first_nested/itinerary.dart';
import 'package:ack_class_first_nested/order.dart';
import 'package:ack_class_first_nested/parcel.dart';
import 'package:ack_class_first_nested/pet.dart';
import 'package:ack_class_first_nested/value_holder.dart';
import 'package:ack_class_first_nested/value_models.dart' as values;
import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  test('same-build value models and nullable nested Sets round-trip', () {
    values.Token.decodes = 0;
    values.Token.encodes = 0;
    final json = <String, Object?>{
      'scalar': 7,
      'strings': ['one', 'two'],
      'encoded': 'token',
      'getterLabel': 'from-getter',
      'history': [1, 2],
      'unique': [3, 4],
      'sets': {'present': [1, 2], 'none': null},
      'nestedSets': {
        'present': {'items': ['a', 'b'], 'none': null},
        'none': null,
      },
    };
    final holder = ValueHolderSchema.parse(json);
    expect(holder.scalar.value, 7);
    expect(holder.strings.value, ['one', 'two']);
    expect(holder.encoded.value.value, 'token');
    expect(holder.getterLabel.value, 'from-getter');
    expect(holder.history.map((model) => model.value), [1, 2]);
    expect(holder.unique.map((model) => model.value), [3, 4]);
    expect(holder.patch, const JsonMaybe<values.Encoded>.absent());
    expect(holder.sets['present'], {1, 2});
    expect(holder.sets['none'], isNull);
    expect(holder.nestedSets['present']!['items'], {'a', 'b'});
    expect(holder.nestedSets['present']!['none'], isNull);
    expect(holder.nestedSets['none'], isNull);
    expect(values.Token.decodes, 1);
    expect(holder.toJson(), json);
    expect(values.Token.encodes, 1);
    expect(ValueHolderSchema.parse(holder.toJson()), holder);
    expect(() => holder.strings.value.add('three'), throwsUnsupportedError);
    expect(() => holder.sets['present']!.add(3), throwsUnsupportedError);
    expect(
      () => holder.nestedSets['present']!['items']!.add('c'),
      throwsUnsupportedError,
    );

    final patched = ValueHolderSchema.parse({...json, 'patch': 'changed'});
    expect(patched.patch.valueOrNull!.value.value, 'changed');
    expect(patched.toJson()['patch'], 'changed');
  });

  test('nested models parse, encode, and export through facades', () {
    final order = OrderSchema.parse({
      'shipping': {'city': 'Amsterdam'},
      'history': [
        [
          {'city': 'Lisbon'},
        ],
      ],
      'uniqueAddresses': [
        {'city': 'Paris'},
      ],
      'pet': {'type': 'Cat', 'id': 'p1', 'lives': 9},
      'cat': {'type': 'Cat', 'id': 'c1', 'lives': 8},
    });

    expect(order.shipping.city, 'Amsterdam');
    expect(order.history.single.single.city, 'Lisbon');
    expect(order.uniqueAddresses.single.city, 'Paris');
    expect(order.pet, isA<Cat>());
    expect(order.cat.lives, 8);
    expect(order.toJson(), {
      'shipping': {'city': 'Amsterdam'},
      'history': [
        [
          {'city': 'Lisbon'},
        ],
      ],
      'uniqueAddresses': [
        {'city': 'Paris'},
      ],
      'pet': {'type': 'Cat', 'id': 'p1', 'lives': 9},
      'cat': {'type': 'Cat', 'id': 'c1', 'lives': 8},
    });
    expect(PostalAddressSchema.schema, isNotNull);
    expect(PetSchema.toJsonSchema().containsKey('x-transformed'), isFalse);
    expect(CatSchema.toJsonSchema().containsKey('x-transformed'), isFalse);

    final book = AddressBookSchema.parse({
      'primary': {'city': 'Delft'},
    });
    expect(book.primary.city, 'Delft');
    expect(book.secondary, isNull);

    final customer = CustomerSchema.parse({});
    expect(customer.primary.city, 'Default City');
    expect(customer.secondary, isNull);
    expect(CustomerSchema.safeParse({'primary': null}).isFail, isTrue);
    expect(CustomerSchema.encode(customer), {
      'primary': {'city': 'Default City'},
    });
    final primary =
        (CustomerSchema.toJsonSchema()['properties'] as Map)['primary'] as Map;
    expect(primary['default'], {'city': 'Default City'});

    final parcel = ParcelSchema.parse({
      'destination': {'city': 'Utrecht'},
    });
    expect(parcel.destination.city, 'Utrecht');

    final itinerary = ItinerarySchema.parse({
      'start': {'name': 'North'},
      'finish': {'name': 'South'},
    });
    expect(itinerary.start.name, 'North');
    expect(itinerary.finish.name, 'South');
  });

  test('a case style renames keys without json_annotation', () {
    final label = LabelSchema.parse({'post-code': '1012'});

    expect(label.postCode, '1012');
    expect(label.toJson(), {'post-code': '1012', 'line-count': 1});
  });

  test('schema-first and class-first models reuse each other', () {
    final holder = HolderSchema.parse({
      'primary': {'city': 'Rome'},
      'history': [
        {'city': 'Oslo'},
      ],
      'matrix': [
        [
          {'city': 'Tokyo'},
        ],
      ],
      'unique': [
        {'city': 'Lima'},
      ],
    });
    expect(holder.primary.city, 'Rome');
    expect(holder.optional, isNull);
    expect(holder.history.single.city, 'Oslo');
    expect(HolderSchema.safeParse({...holder.toJson(), 'history': []}).isFail, isTrue);
    expect(holder.matrix.single.single.city, 'Tokyo');
    expect(holder.unique.single.city, 'Lima');

    final envelope = AddressEnvelope.parse({
      'primary': {'city': 'Berlin'},
      'nullable': null,
      'history': [
        {'city': 'Prague'},
      ],
      'unique': [
        {'city': 'Vienna'},
      ],
    });
    expect(envelope.primary.city, 'Berlin');
    expect(envelope.optional, isNull);
    expect(envelope.nullable, isNull);
    expect(envelope.history.single.city, 'Prague');
    expect(envelope.unique.single.city, 'Vienna');
    expect(envelope.toJson(), {
      'primary': {'city': 'Berlin'},
      'nullable': null,
      'history': [
        {'city': 'Prague'},
      ],
      'unique': [
        {'city': 'Vienna'},
      ],
    });
  });

  test('wire schemas preserve nested boundary values', () {
    final input = {
      'shipping': {'city': 'Amsterdam'},
      'history': [
        [
          {'city': 'Lisbon'},
        ],
      ],
      'uniqueAddresses': [
        {'city': 'Paris'},
      ],
      'pet': {'type': 'Cat', 'id': 'p1', 'lives': 9},
      'cat': {'type': 'Cat', 'id': 'c1', 'lives': 8},
    };

    final wire = OrderSchema.wireSchema.parse(input)!;

    expect(wire, input);
    expect(wire['shipping'], isA<Map<String, Object?>>());
    expect(wire['uniqueAddresses'], isA<List<Object?>>());
    expect(wire['pet'], isA<Map<String, Object?>>());
    expect(
      OrderSchema.wireSchema.safeParse({
        ...input,
        'shipping': {'city': 1},
      }).isFail,
      isTrue,
    );
  });
}
''');

        _expectSuccess(
          await _run(temporary, ['pub', 'get', '--offline']),
          'dart pub get --offline',
        );
        final runtimeDependencies = await _run(temporary, [
          'pub',
          'deps',
          '--no-dev',
          '--style=list',
        ]);
        _expectSuccess(runtimeDependencies, 'dart pub deps --no-dev');
        expect(runtimeDependencies.stdout, isNot(contains('json_annotation')));
        _expectSuccess(
          await _run(temporary, ['run', 'build_runner', 'build']),
          'clean build_runner build',
        );
        final generated = _generatedFiles(temporary);
        final orderOutput = generated['lib/order.g.dart'];
        expect(orderOutput, contains('address.PostalAddressSchema.schema'));
        expect(orderOutput, contains('pets.PetSchema.schema'));
        expect(orderOutput, contains('pets.CatSchema.schema'));
        expect(orderOutput, isNot(contains('address.addressSchema')));
        expect(
          generated['lib/address.g.dart'],
          contains("'primary': PostalAddressSchema.schema"),
        );
        expect(
          generated['lib/parcel.g.dart'],
          contains('models.PostalAddressSchema.schema'),
        );
        expect(
          generated['lib/itinerary.g.dart'],
          allOf(
            contains('north.PlaceSchema.schema'),
            contains('south.PlaceSchema.schema'),
          ),
        );
        expect(
          generated['lib/holder.g.dart'],
          contains(r'legacy.LegacyAddress.$ack.schema'),
        );
        expect(
          generated['lib/address_envelope.g.dart'],
          contains('address.Address'),
        );
        _expectSuccess(
          await _run(temporary, ['analyze', '--fatal-infos']),
          'dart analyze --fatal-infos',
        );
        _expectSuccess(await _run(temporary, ['test']), 'dart test');
        _expectSuccess(
          await _run(temporary, ['run', 'build_runner', 'build']),
          'outputs-present build_runner build',
        );
        expect(_generatedFiles(temporary), generated);
      } finally {
        temporary.deleteSync(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

import 'package:ack_generator/src/builder.dart';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

import '../test_utils/isolate_sources.dart';

Future<void> _expectFailure(
  String body,
  List<String> messages, {
  String head = _head,
  Map<String, String> extraSources = const {},
  Map<String, Object> allowedOutputs = const {},
}) async {
  final readerWriter = await createTestReaderWriter();
  final seen = <String>{};
  await testBuilder(
    ackModelBuilder(BuilderOptions.empty),
    {
      'test_pkg|lib/model.dart': '$head\n$body',
      for (final entry in extraSources.entries)
        'test_pkg|lib/${entry.key}': entry.value,
    },
    generateFor: const {'test_pkg|lib/model.dart'},
    readerWriter: readerWriter,
    outputs: allowedOutputs,
    onLog: (LogRecord log) {
      if (log.level.name != 'SEVERE') return;
      for (final message in messages) {
        if (log.message.contains(message)) seen.add(message);
      }
    },
  );
  expect(seen, containsAll(messages));
}

const _head = '''
import 'package:ack/ack.dart';
import 'package:ack/annotations.dart';
import 'package:json_annotation/json_annotation.dart';

part 'model.g.dart';
''';

const _aliasHead = '''
import 'package:ack/ack.dart';
import 'aliases.dart';

part 'model.g.dart';
''';

void main() {
  test('rejects explicit caseStyle none on a library annotation', () async {
    await _expectFailure(
      r'''
AckSchema<String, String> textSchema() => Ack.string();

@Schemable()
final class Model with _$ModelAck {
  const Model({required this.id});
  final int id;
}
''',
      ['@Schemable on a library directive only supports schemas', 'caseStyle'],
      head: '''
@Schemable(caseStyle: AckCaseStyle.none, schemas: [textSchema])
library;

import 'package:ack/ack.dart';
part 'model.g.dart';
''',
    );
  });

  test('reports a hidden constant used by a super-parameter default', () async {
    await _expectFailure(
      r'''
const kRole = 'wrong';

@Schemable()
final class Model extends Base with _$ModelAck {
  const Model({super.role});
}
''',
      ['Model.role', 'kRole', 'explicit default'],
      head: '''
import 'package:ack/ack.dart';
import 'base.dart' show Base;
part 'model.g.dart';
''',
      extraSources: {
        'base.dart': '''
const kRole = 'right';

class Base {
  const Base({this.role = kRole});
  final String role;
}
''',
      },
    );
  });

  test('rejects class-owned schemas with an incompatible shape', () async {
    for (final declaration in [
      'static final AckSchema<Object, Box> schema = BoxSchema.schema;',
      'static AckSchema<Map<String, Object?>, Box>? get schema => BoxSchema.schema;',
    ]) {
      await _expectFailure(
        '''
@Schemable()
final class Box with _\$BoxAck {
  const Box({required this.id});
  final int id;
  $declaration
}
''',
        ['Box.schema', 'non-nullable', 'AckSchema<Map<String, Object?>, Box>'],
      );
    }
  });

  for (final (owner, baseSchema, branchSchema) in [
    (
      'Shape',
      'static final schema = ShapeSchema.schema.refine((_) => false);',
      '',
    ),
    (
      'Range',
      '',
      'static final schema = RangeSchema.schema.refine((r) => r.lo <= r.hi);',
    ),
  ]) {
    test('rejects a custom schema on union member $owner', () async {
      await _expectFailure(
        '''
@Schemable(discriminatorKey: 'kind')
sealed class Shape with _\$ShapeAck {
  const Shape();
  $baseSchema
}

final class Range extends Shape with _\$RangeAck {
  const Range({required this.lo, required this.hi});
  final int lo;
  final int hi;
  $branchSchema
}
''',
        [
          '$owner.schema must directly expose ${owner}Schema.schema',
          'Validate at the union level or use a non-union model.',
        ],
      );
    });
  }

  test('rejects a JsonConverter on a field or class', () async {
    const converter = '''
final class UriText implements JsonConverter<Uri, String> {
  const UriText();
  @override
  Uri fromJson(String json) => Uri.parse(json);
  @override
  String toJson(Uri object) => object.toString();
}
''';
    await _expectFailure(
      '''
$converter
@Schemable()
final class Link with _\$LinkAck {
  const Link({required this.target});

  @UriText()
  final Uri target;
}
''',
      [
        'Link.target uses the JsonConverter UriText, which would bypass Ack '
            'validation in the JSON part. Give the type a static schema or '
            'register one in @Schemable(schemas: [...]) instead.',
      ],
    );
    await _expectFailure(
      '''
$converter
@Schemable()
@UriText()
final class Link with _\$LinkAck {
  const Link({required this.target});

  final Uri target;
}
''',
      [
        'Link uses the JsonConverter UriText, which would bypass Ack '
            'validation in the JSON part. Give the type a static schema or '
            'register one in @Schemable(schemas: [...]) instead.',
      ],
    );
  });

  test('rejects non-finite numeric constraint values', () async {
    await _expectFailure(
      '''
@Schemable()
final class Range with _\$RangeAck {
  const Range({required this.limit});

  @HasMax(double.infinity)
  final double limit;
}
''',
      ['Range.limit has @HasMax(Infinity); the value must be a finite number.'],
    );
    await _expectFailure(
      '''
@Schemable()
final class Range with _\$RangeAck {
  const Range({required this.step});

  @IsMultipleOf(double.nan)
  final double step;
}
''',
      ['Range.step has @IsMultipleOf(NaN); the value must be a finite number.'],
    );
  });

  test('rejects nonpositive divisors before schema initialization', () async {
    for (final (type, divisor) in [('int', 0), ('double', -0.5)]) {
      await _expectFailure(
        '''
@Schemable()
final class Range with _\$RangeAck {
  const Range({required this.step});

  @IsMultipleOf($divisor)
  final $type step;
}
''',
        [
          'Range.step has @IsMultipleOf($divisor). '
              'The divisor must be greater than zero.',
        ],
      );
    }
  });

  test('rejects a field type that is visible only through a typedef', () async {
    await _expectFailure(
      '''
@Schemable()
final class Person with _\$PersonAck {
  const Person({required this.home, required this.shade});
  final Addr home;
  final Shade shade;
}
''',
      [
        'Person.home uses Address, which is not visible in this library. '
            'Import package:test_pkg/address.dart.',
      ],
      head: _aliasHead,
      allowedOutputs: {'test_pkg|lib/address.g.dart': decodedMatches(anything)},
      extraSources: {
        'aliases.dart': '''
import 'address.dart';
import 'shade.dart';

typedef Addr = Address;
typedef Shade = Color;
''',
        'address.dart': '''
import 'package:ack/ack.dart';

part 'address.g.dart';

@Schemable()
final class Address with _\$AddressAck {
  const Address({required this.city});
  final String city;
}
''',
        'shade.dart': 'enum Color { red, blue }',
      },
    );
    await _expectFailure(
      '''
@Schemable()
final class Swatch with _\$SwatchAck {
  const Swatch({required this.shade});
  final Shade shade;
}
''',
      [
        'Swatch.shade uses Color, which is not visible in this library. '
            'Import package:test_pkg/shade.dart.',
      ],
      head: _aliasHead,
      extraSources: {
        'aliases.dart': '''
import 'shade.dart';

typedef Shade = Color;
''',
        'shade.dart': 'enum Color { red, blue }',
      },
    );
  });

  test('rejects @Schemable(name:) on a class', () async {
    await _expectFailure(
      '''
@Schemable(name: 'IgnoredName')
final class Account with _\$AccountAck {
  const Account({required this.id});
  final String id;
}
''',
      [
        'Account sets @Schemable(name: ...), which applies only to top-level '
            'schemas. Use schemaName to name the generated schema facade.',
      ],
    );
  });

  test(
    'rejects a local declaration named like the copyWith implementation',
    () async {
      await _expectFailure(
        '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.name});

  final String name;
}

final class _\$UserCopyWith {}
''',
        [r'Generated helper "_$UserCopyWith" conflicts'],
      );
    },
  );

  test('rejects blank annotation descriptions', () async {
    await _expectFailure(
      '''
@Schemable(description: ' ')
final class Item with _\$ItemAck {
  const Item({required this.value});
  final String value;
}
''',
      ['Item @Schemable.description must not be blank.'],
    );
  });

  test('rejects duplicate class description tags at the class', () async {
    await _expectFailure(
      '''
/// @description First.
/// @description Second.
@Schemable()
final class Item with _\$ItemAck {
  const Item({required this.value});
  final String value;
}
''',
      ['Item', 'Duplicate @description tags.'],
    );
  });

  test('rejects a blank field description tag at the field', () async {
    await _expectFailure(
      '''
@Schemable()
final class Item with _\$ItemAck {
  const Item({required this.value});
  /// @description
  final String value;
}
''',
      ['value', '@description requires text'],
    );
  });

  test('rejects numeric sugar on a String field', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.name});

  @HasMin(1)
  final String name;
}
''',
      ['@HasMin', 'String', '@HasMinLength'],
    );
  });

  test('rejects string sugar on a numeric field', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.age});

  @HasMinLength(1)
  final int age;
}
''',
      ['@HasMinLength', 'int', '@HasMin'],
    );
  });

  test('rejects collection sugar on a scalar field', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.name});

  @HasUniqueItems()
  final String name;
}
''',
      ['@HasUniqueItems', 'String', 'List or Set'],
    );
  });

  test(
    'rejects nullable List elements instead of narrowing the field',
    () async {
      await _expectFailure(
        '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.tags});

  final List<String?> tags;
}
''',
        ['User.tags', 'nullable collection elements', 'Ack.list'],
      );
    },
  );

  test(
    'rejects nullable Set elements instead of narrowing the field',
    () async {
      await _expectFailure(
        '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.tags});

  final Set<String?> tags;
}
''',
        ['User.tags', 'nullable collection elements', 'Ack.list'],
      );
    },
  );

  test('rejects dynamic map values and points to Object?', () async {
    await _expectFailure(
      '''
@Schemable()
final class Stats with _\$StatsAck {
  const Stats({required this.values});

  final Map<String, dynamic> values;
}
''',
      ['Stats.values', 'dynamic', 'Object?'],
    );
  });

  test('explains a same-build schema-first map value at the field', () async {
    await _expectFailure(
      r'''
@Schemable()
final tagSchema = Ack.object({'label': Ack.string()});

@Schemable()
final class Board with _$BoardAck {
  const Board({required this.tags});
  final Map<String, Tag> tags;
}
''',
      ['Board.tags uses Map<String, Tag>', 'List or Set item', 'Map value'],
    );
  });

  test('rejects nullable Object list elements', () async {
    await _expectFailure(
      '''
@Schemable()
final class Envelope with _\$EnvelopeAck {
  const Envelope({required this.items});

  final List<Object?> items;
}
''',
      ['Envelope.items', 'nullable collection elements', 'Ack.list'],
    );
  });

  test('rejects nested non-String map keys', () async {
    await _expectFailure(
      '''
@Schemable()
final class Stats with _\$StatsAck {
  const Stats({required this.scores});

  final List<Map<int, String>> scores;
}
''',
      ['Stats.scores', 'Map<String, V>', 'Map<int, String>'],
    );
  });

  test('rejects non-String map keys', () async {
    await _expectFailure(
      '''
@Schemable()
final class Stats with _\$StatsAck {
  const Stats({required this.scores});

  final Map<int, String> scores;
}
''',
      ['Stats.scores', 'Map<String, V>', 'Map<int, String>'],
    );
  });

  test('rejects dynamic fields and points to Object?', () async {
    await _expectFailure(
      '''
@Schemable()
final class Payload with _\$PayloadAck {
  const Payload({required this.value});

  final dynamic value;
}
''',
      ['Payload.value', 'dynamic', 'concrete type', 'Object?'],
    );
  });

  test('rejects private annotated classes', () async {
    await _expectFailure(
      '''
@Schemable()
final class _User {
  const _User({required this.name});

  final String name;
}
''',
      ['_User', 'public class'],
    );
  });

  test('requires final concrete Schemable classes', () async {
    await _expectFailure(
      '''
@Schemable()
class User with _\$UserAck {
  const User({required this.name});

  final String name;
}
''',
      ['User', 'final class', 'value semantics'],
    );
  });

  test('rejects a redirecting private-factory model', () async {
    await _expectFailure(
      '''
@Schemable()
abstract class HabitDto with _\$HabitDtoAck {
  const HabitDto._();
  const factory HabitDto({required String name}) = _HabitDto;
}
''',
      [
        '@Schemable HabitDto redirects its unnamed constructor to _HabitDto. '
            'Redirecting factory models are not supported; declare a final '
            'class whose unnamed generative constructor initializes its '
            'fields.',
      ],
    );
  });

  test('requires final concrete union branches', () async {
    await _expectFailure(
      '''
@Schemable(discriminatorKey: 'type')
sealed class Pet with _\$PetAck {
  const Pet();
}

class Cat extends Pet with _\$CatAck {
  const Cat();
}
''',
      ['Cat', 'final class', 'value semantics'],
    );
  });

  test('rejects mutable stored fields', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  User({required this.name});

  String name;
}
''',
      ['User.name', 'final', 'value semantics'],
    );
  });

  test('rejects private constructor-backed fields', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User({required this._secret});

  final String _secret;
}
''',
      ['User._secret', 'private'],
    );
  });

  test('requires the default capture field when capture is enabled', () async {
    await _expectFailure(
      '''
@Schemable(unknownProperties: AckUnknownPropertyPolicy.capture)
final class Config with _\$ConfigAck {
  const Config({required this.name});

  final String name;
}
''',
      ['Config.additionalProperties', 'Map<String, Object?>'],
    );
  });

  test('requires the exact capture field type', () async {
    await _expectFailure(
      '''
@Schemable(unknownProperties: AckUnknownPropertyPolicy.capture)
final class Config with _\$ConfigAck {
  const Config({required this.additionalProperties});

  final Map<String, Object> additionalProperties;
}
''',
      ['Config.additionalProperties', 'Map<String, Object?>'],
    );
  });

  test('names invalid unknown-property capture fields correctly', () async {
    await _expectFailure(
      '''
@Schemable(
  unknownProperties: AckUnknownPropertyPolicy.capture,
  captureField: '_extras',
)
final class Config with _\$ConfigAck {
  const Config({required this.name});

  final String name;
}
''',
      ['Config._extras', 'unknown-property capture field'],
    );
  });

  test(
    'rejects a capture field that shadows the generated dynamic type',
    () async {
      await _expectFailure(
        '''
@Schemable(
  unknownProperties: AckUnknownPropertyPolicy.capture,
  captureField: 'dynamic',
)
final class Config with _\$ConfigAck {
  const Config({required this.dynamic});

  final Map<String, Object?> dynamic;
}
''',
        ['Config.dynamic', 'shadows the dynamic type'],
      );
    },
  );

  test('rejects captureField without the capture policy', () async {
    await _expectFailure(
      '''
@Schemable(captureField: 'args')
final class Config with _\$ConfigAck {
  const Config({required this.name});

  final String name;
}
''',
      ['Config.captureField', 'AckUnknownPropertyPolicy.capture'],
    );
  });

  test('requires discriminatorKey on annotated sealed classes', () async {
    await _expectFailure(
      '''
@Schemable()
sealed class Pet with _\$PetAck {
  const Pet();
}

final class Cat extends Pet with _\$CatAck {
  const Cat();
}
''',
      ['Pet', 'discriminatorKey'],
    );
  });

  test('rejects duplicate branch discriminator values', () async {
    await _expectFailure(
      '''
@Schemable(discriminatorKey: 'type')
sealed class Pet with _\$PetAck {
  const Pet();
}

@Schemable(discriminatorValue: 'pet')
final class Cat extends Pet with _\$CatAck {
  const Cat();
}

@Schemable(discriminatorValue: 'pet')
final class Dog extends Pet with _\$DogAck {
  const Dog();
}
''',
      ['Pet', 'duplicate discriminatorValue', 'pet'],
    );
  });

  test('rejects abstract intermediate union branches', () async {
    await _expectFailure(
      '''
@Schemable(discriminatorKey: 'type')
sealed class Pet with _\$PetAck {
  const Pet();
}

abstract base class Mammal extends Pet {
  const Mammal();
}

final class Cat extends Mammal {
  const Cat();
}
''',
      ['Mammal', 'abstract intermediate'],
    );
  });

  test('rejects wrong-typed declared discriminator members', () async {
    await _expectFailure(
      '''
@Schemable(discriminatorKey: 'type')
sealed class Pet with _\$PetAck {
  const Pet();
}

final class Cat extends Pet with _\$CatAck {
  const Cat();

  int get type => 1;
}
''',
      ['Cat.type', 'String'],
    );
  });

  test('rejects mismatched literal discriminator members', () async {
    await _expectFailure(
      '''
@Schemable(discriminatorKey: 'type')
sealed class Pet with _\$PetAck {
  const Pet();
}

@Schemable(discriminatorValue: 'cat')
final class Cat extends Pet with _\$CatAck {
  const Cat();

  String get type => 'dog';
}
''',
      ['Cat.type', 'cat', 'literal'],
    );
  });

  test('rejects Schemable and JsonSerializable on the same class', () async {
    await _expectFailure(
      '''
@Schemable()
@JsonSerializable()
final class User with _\$UserAck {
  const User({required this.name});

  final String name;
}
''',
      ['User', '@Schemable', '@JsonSerializable'],
    );
  });

  test('rejects @JsonKey on fields', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.name});

  @JsonKey(name: 'wire_name')
  final String name;
}
''',
      [
        'User.name',
        'uses @JsonKey, which is not supported on @Schemable classes in Ack 2.0. Use @AckKey(...) instead.',
      ],
    );
  });

  test('rejects @JsonKey on constructor parameters', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User({@JsonKey(name: 'wire_name') required this.name});

  final String name;
}
''',
      [
        'User.name',
        'uses @JsonKey, which is not supported on @Schemable classes in Ack 2.0. Use @AckKey(...) instead.',
      ],
    );
  });

  test('requires the schema-model extension to be visible', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User();
}
''',
      ['AckSchemaModelExtension', 'visible'],
      head: '''
import 'package:ack/ack.dart'
    show Ack, AckSchema, AckSchemaModel, SchemaResult;
import 'package:ack/annotations.dart';

part 'model.g.dart';
''',
    );
  });

  test('rejects duplicate generated schema names', () async {
    await _expectFailure(
      '''
@Schemable(schemaName: 'PersonSchema')
final class User with _\$UserAck {
  const User();
}

@Schemable(schemaName: 'PersonSchema')
final class Admin with _\$AdminAck {
  const Admin();
}
''',
      ['PersonSchema', 'conflicts'],
    );
  });

  test('rejects a lower-camel schema facade override', () async {
    await _expectFailure(
      '''
@Schemable(schemaName: 'personSchema')
final class User with _\$UserAck {
  const User();
}
''',
      ['personSchema', 'UpperCamel', 'facade'],
    );
  });

  test('rejects a local schema facade collision', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User();
}

abstract final class UserSchema {}
''',
      ['UserSchema', 'conflicts'],
    );
  });

  test('rejects a local private backing schema collision', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User();
}

final _userSchema = Ack.string();
''',
      ['_userSchema', 'conflicts'],
    );
  });

  test('rejects an implicit union branch facade collision', () async {
    await _expectFailure(
      '''
@Schemable(discriminatorKey: 'type')
sealed class Pet with _\$PetAck {
  const Pet();
}

final class Cat extends Pet with _\$CatAck {
  const Cat();
}

abstract final class CatSchema {}
''',
      ['CatSchema', 'conflicts'],
    );
  });

  for (final collision in <({String name, String declaration})>[
    (name: r'_$UserAck', declaration: r'mixin _$UserAck {}'),
    (name: r'_userObject', declaration: r'final _userObject = Ack.object({});'),
    (
      name: r'_userWireSchema',
      declaration: r'final _userWireSchema = Ack.string();',
    ),
    (name: r'_$UserFromRuntime', declaration: r'void _$UserFromRuntime() {}'),
    (name: r'_$UserToRuntime', declaration: r'void _$UserToRuntime() {}'),
  ]) {
    test('rejects local ${collision.name} helper collisions', () async {
      await _expectFailure(
        '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.name});

  final String name;
}

${collision.declaration}
''',
        [collision.name, 'conflicts'],
      );
    });
  }

  test('rejects a local raw union object helper collision', () async {
    await _expectFailure(
      '''
@Schemable(discriminatorKey: 'type')
sealed class Pet with _\$PetAck {
  const Pet();
}

final class Cat extends Pet with _\$CatAck {
  const Cat();
}

final _catObject = Ack.object({});
''',
      ['_catObject', 'conflicts'],
    );
  });

  test('rejects case-only branch backing schema collisions', () async {
    await _expectFailure(
      '''
@Schemable(discriminatorKey: 'type')
sealed class Pet with _\$PetAck {
  const Pet();
}

@Schemable(schemaName: 'UpperCatSchema')
final class Cat extends Pet with _\$CatAck {
  const Cat();
}

@Schemable(schemaName: 'LowerCatSchema')
final class cat extends Pet with _\$catAck {
  const cat();
}
''',
      ['_catSchema', 'conflicts'],
    );
  });

  test('rejects a directly recursive class-first model', () async {
    await _expectFailure(
      '''
@Schemable()
final class Node with _\$NodeAck {
  const Node({this.child});

  final Node? child;
}
''',
      ['Node.child', 'recursive class-first', 'Ack.lazy', 'schema-first'],
    );
  });

  test('rejects recursion through a sealed union branch', () async {
    await _expectFailure(
      r'''
@Schemable(discriminatorKey: 'kind')
sealed class Expr with _$ExprAck {
  const Expr();
}

final class Group extends Expr with _$GroupAck {
  const Group(this.children);
  final List<Expr> children;
}
''',
      ['Group.children', 'recursive class-first', 'Ack.lazy', 'schema-first'],
    );
  });

  test('rejects mutually recursive class-first models', () async {
    await _expectFailure(
      '''
@Schemable()
final class Parent with _\$ParentAck {
  const Parent({required this.child});

  final Child child;
}

@Schemable()
final class Child with _\$ChildAck {
  const Child({required this.parent});

  final Parent parent;
}
''',
      ['Child.parent', 'recursive class-first', 'Ack.lazy', 'schema-first'],
    );
  });

  test('rejects class-first cycles across libraries', () async {
    await _expectFailure(
      '''
@Schemable()
final class Parent with _\$ParentAck {
  const Parent({required this.child});

  final Child child;
}
''',
      ['Child.parent', 'recursive class-first', 'Ack.lazy', 'schema-first'],
      head: '''
import 'package:ack/ack.dart';
import 'package:ack/annotations.dart';
import 'child.dart';

part 'model.g.dart';
''',
      extraSources: {
        'child.dart': '''
import 'package:ack/annotations.dart';
import 'model.dart';

part 'child.g.dart';

@Schemable()
final class Child with _\$ChildAck {
  const Child({required this.parent});

  final Parent parent;
}
''',
      },
    );
  });

  test(
    'rejects an imported class-first model whose facade is hidden',
    () async {
      await _expectFailure(
        '''
@Schemable()
final class Order with _\$OrderAck {
  const Order({required this.address});

  final Address address;
}
''',
        ['AddressSchema', 'hidden', 'show Address, AddressSchema'],
        head: '''
import 'package:ack/ack.dart';
import 'package:ack/annotations.dart';
import 'address.dart' show Address;

part 'model.g.dart';
''',
        extraSources: {
          'address.dart': '''
import 'package:ack/ack.dart';
import 'package:ack/annotations.dart';

part 'address.g.dart';

@Schemable()
final class Address with _\$AddressAck {
  const Address({required this.city});

  final String city;
}
''',
        },
        allowedOutputs: {
          'test_pkg|lib/address.g.dart': decodedMatches(anything),
        },
      );
    },
  );

  test('allows split imports for a class-first model and its facade', () async {
    final readerWriter = await createTestReaderWriter();
    await testBuilder(
      ackModelBuilder(BuilderOptions.empty),
      {
        'test_pkg|lib/model.dart': '''
import 'package:ack/ack.dart';
import 'package:ack/annotations.dart';
import 'address.dart' show Address;
import 'address.dart' show AddressSchema;

part 'model.g.dart';

@Schemable()
final class Order with _\$OrderAck {
  const Order({required this.address});

  final Address address;
}
''',
        'test_pkg|lib/address.dart': '''
import 'package:ack/ack.dart';
import 'package:ack/annotations.dart';

part 'address.g.dart';

@Schemable()
final class Address with _\$AddressAck {
  const Address({required this.city});

  final String city;
}
''',
      },
      generateFor: const {
        'test_pkg|lib/model.dart',
        'test_pkg|lib/address.dart',
      },
      readerWriter: readerWriter,
      outputs: {
        'test_pkg|lib/address.g.dart': decodedMatches(anything),
        'test_pkg|lib/model.g.dart': decodedMatches(
          contains('AddressSchema.schema'),
        ),
      },
    );
  });

  test('rejects a class-first facade hidden by a barrel export', () async {
    await _expectFailure(
      '''
@Schemable()
final class Order with _\$OrderAck {
  const Order({required this.address});

  final Address address;
}
''',
      ['AddressSchema', 'export combinator'],
      head: '''
import 'package:ack/ack.dart';
import 'package:ack/annotations.dart';
import 'exports.dart';

part 'model.g.dart';
''',
      extraSources: {
        'exports.dart': "export 'address.dart' show Address;",
        'address.dart': '''
import 'package:ack/ack.dart';
import 'package:ack/annotations.dart';

part 'address.g.dart';

@Schemable()
final class Address with _\$AddressAck {
  const Address({required this.city});

  final String city;
}
''',
      },
      allowedOutputs: {'test_pkg|lib/address.g.dart': decodedMatches(anything)},
    );
  });

  test('rejects case-style key collisions', () async {
    await _expectFailure(
      '''
@Schemable(caseStyle: AckCaseStyle.snake)
final class Collision with _\$CollisionAck {
  const Collision({required this.fooBar, required this.foo_bar});

  final String fooBar;
  final String foo_bar;
}
''',
      ['Collision.foo_bar', 'foo_bar', 'JSON key'],
    );
  });

  test('rejects a missing generated mixin', () async {
    await _expectFailure(
      '''
@Schemable()
final class User {
  const User({required this.name});

  final String name;
}
''',
      ['User', r'_$UserAck'],
    );
  });

  test('rejects blank @AckKey(...)', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.name});

  @AckKey('   ')
  final String name;
}
''',
      ['User.name', '@AckKey.name must not be blank.'],
    );
  });

  test('rejects combining @AckKey(...) and @JsonKey(name: ...)', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.name});

  @AckKey('a')
  @JsonKey(name: 'b')
  final String name;
}
''',
      [
        'User.name',
        'uses @JsonKey, which is not supported on @Schemable classes in Ack 2.0. Use @AckKey(...) instead.',
      ],
    );
  });

  test('rejects @IsOptional() on a required constructor parameter', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.name});

  @IsOptional()
  final String name;
}
''',
      ['User.name', 'optional', 'constructor'],
    );
  });

  test('rejects combining @IsOptional() and @IsRequired()', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User({this.name});

  @IsOptional()
  @IsRequired()
  final String? name;
}
''',
      ['User.name', '@IsOptional()', '@IsRequired()'],
    );
  });

  test('rejects an unmapped constructor parameter', () async {
    await _expectFailure(
      '''
@Schemable()
final class User with _\$UserAck {
  const User(this.name, String extra) : label = extra;

  final String name;
  final String label;
}
''',
      ['User', 'extra', 'mapped'],
    );
  });

  test('allows an imported class-first model with hidden facade when it exposes static schema', () async {
    final readerWriter = await createTestReaderWriter();
    await testBuilder(
      ackModelBuilder(BuilderOptions.empty),
      {
        'test_pkg|lib/model.dart': '''
import 'package:ack/ack.dart';
import 'address.dart' show Address;

part 'model.g.dart';

@Schemable()
final class Order with _\$OrderAck {
  const Order({required this.address});

  final Address address;
}
''',
        'test_pkg|lib/address.dart': '''
import 'package:ack/ack.dart';

part 'address.g.dart';

@Schemable()
final class Address with _\$AddressAck {
  const Address({required this.city});

  final String city;

  static final schema = _addressSchema;
}
''',
      },
      generateFor: const {
        'test_pkg|lib/model.dart',
        'test_pkg|lib/address.dart',
      },
      readerWriter: readerWriter,
      outputs: {
        'test_pkg|lib/address.g.dart': decodedMatches(anything),
        'test_pkg|lib/model.g.dart': decodedMatches(contains('Address.schema')),
      },
    );
  });

  test('reports invalid rule arguments on the annotated field', () async {
    for (final (type, annotation, diagnostic) in [
      ('int', '@HasMin(0.5)', 'Use an integer argument on an int field.'),
      ('String', '@HasMinLength(-1)', 'The length must be nonnegative.'),
      ('List<String>', '@HasMaxItems(-1)', 'The count must be nonnegative.'),
      ('String', "@HasMatch('(')", 'invalid @HasMatch regular expression'),
    ]) {
      await _expectFailure(
        '''
@Schemable()
final class User with _\$UserAck {
  const User({$annotation required this.value});
  final $type value;
}
''',
        ['User.value', diagnostic],
      );
    }
  });

  test(
    'rejects invalid rule annotations on mismatched field types or values',
    () async {
      await _expectFailure(
        '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.name});

  @HasMin(1)
  final String name;
}
''',
        ['User.name', '@HasMin', 'String', '@HasMinLength'],
      );
      await _expectFailure(
        '''
@Schemable()
final class User with _\$UserAck {
  const User({required this.ip});

  @IsIp(version: 5)
  final String ip;
}
''',
        ['User.ip', '@IsIp(version: 5)', 'version must be 4 or 6.'],
      );
      await _expectFailure(
        '''
@Schemable()
final class User with _\$UserAck {
  const User({@HasMinLength(1) required this.age});

  final int age;
}
''',
        ['User.age', '@HasMinLength', 'int', '@HasMin'],
      );
    },
  );

  test('resolves constructor parameter annotations alongside same-build schema-first generated model', () async {
    final readerWriter = await createTestReaderWriter();
    await testBuilder(
      ackModelBuilder(BuilderOptions.empty),
      {
        'test_pkg|lib/model.dart': '''
import 'package:ack/ack.dart';

part 'model.g.dart';

@Schemable()
final addressSchema = Ack.object({'city': Ack.string()});

@Schemable()
final class Order with _\$OrderAck {
  const Order({
    @AckKey('shipping_address') required this.shipping,
    @HasMinItems(1) this.history = const [],
  });

  final Address shipping;
  final List<Address> history;

  static final schema = _orderSchema;
}
''',
      },
      generateFor: const {'test_pkg|lib/model.dart'},
      readerWriter: readerWriter,
      outputs: {
        'test_pkg|lib/model.g.dart': decodedMatches(
          allOf([
            contains("'shipping_address':"),
            contains(r'AckSchema.forGeneratedField(Address.$ack.schema)'),
            contains('.minItems(1)'),
          ]),
        ),
      },
    );
  });
}

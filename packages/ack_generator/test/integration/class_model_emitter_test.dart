import 'package:ack_generator/src/builder.dart';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:test/test.dart';

import '../test_utils/isolate_sources.dart';

Future<void> _build(
  Map<String, String> sources, {
  required Map<String, Object> outputs,
}) async {
  final readerWriter = await createTestReaderWriter();
  await testBuilder(
    ackModelBuilder(BuilderOptions.empty),
    {
      for (final entry in sources.entries)
        'test_pkg|lib/${entry.key}': entry.value,
    },
    generateFor: {for (final path in sources.keys) 'test_pkg|lib/$path'},
    readerWriter: readerWriter,
    outputs: outputs,
  );
}

/// Matches generated [code] regardless of formatter line breaks.
///
/// Whitespace and trailing commas are ignored on both sides.
Matcher _containsCode(String code) => predicate<String>(
  (output) => _compact(output).contains(_compact(code)),
  'contains code `$code`',
);

String _compact(String code) => code
    .replaceAll(RegExp(r'\s+'), '')
    .replaceAll(',)', ')')
    .replaceAll(',}', '}');

const _imports = '''
import 'package:ack/ack.dart';
import 'package:ack/annotations.dart';
''';

void main() {
  test('qualifies inherited defaults through the consumer imports', () async {
    await _build(
      {
        'base.dart': r'''
import 'values.dart' as source;

const kRole = 'original';
class Base {
  const Base({this.role = kRole, this.title = source.kTitle, this.ids = const <int>[]});
  final String role;
  final String title;
  final List<int> ids;
}
''',
        'values.dart': "const kTitle = 'title';",
        'model.dart': r'''
import 'package:ack/ack.dart';
import 'base.dart' as origin show Base, kRole;
import 'values.dart' as values;
part 'model.g.dart';

const kRole = 'wrong';

@Schemable()
final class Model extends origin.Base with _$ModelAck {
  const Model({super.role, super.title, super.ids});
}
''',
      },
      outputs: {
        'test_pkg|lib/model.g.dart': decodedMatches(
          allOf([
            _containsCode('.withDefault(origin.kRole)'),
            _containsCode('.withDefault(values.kTitle)'),
            _containsCode('.withDefault(const <int>[])'),
          ]),
        ),
      },
    );
  });

  test(
    'braces qualified class statics in constructor default interpolation',
    () async {
      await _build(
        {
          'tag.dart': r'''
import 'package:ack/ack.dart';
part 'tag.g.dart';

@Schemable()
final class Tag with _$TagAck {
  static const prefix = 'p';
  const Tag({this.label = '$prefix-x'});
  final String label;
}
''',
        },
        outputs: {
          'test_pkg|lib/tag.g.dart': decodedMatches(
            allOf([
              _containsCode(r""".withDefault('${Tag.prefix}-x')"""),
              _containsCode(r"""?? '${Tag.prefix}-x'"""),
            ]),
          ),
        },
      );
    },
  );

  test('parenthesizes only a conditional constructor default', () async {
    await _build(
      {
        'prefs.dart': r'''
import 'package:ack/ack.dart';
part 'prefs.g.dart';

const kNarrow = bool.fromEnvironment('NARROW');
const String? kMaybeTitle = null;

enum Tone { calm, loud }

@Schemable()
final class Prefs with _$PrefsAck {
  const Prefs({
    this.wrap = kNarrow ? false : true,
    this.columns = kNarrow ? 2 : 4,
    this.caption = kNarrow ? 'narrow' : 'wide',
    this.tone = kNarrow ? Tone.calm : Tone.loud,
    this.parenWrap = (kNarrow ? false : true),
    this.title = kMaybeTitle ?? 'untitled',
    this.either = kNarrow || true,
    this.role = 'member',
  });

  final bool wrap;
  final int columns;
  final String caption;
  final Tone tone;
  final bool parenWrap;
  final String title;
  final bool either;
  final String role;
}
''',
      },
      outputs: {
        'test_pkg|lib/prefs.g.dart': decodedMatches(
          allOf([
            // `??` binds tighter than `?:`, so a bare conditional default
            // would take the decoded value as its condition.
            _containsCode("['wrap'] as bool? ?? (kNarrow ? false : true)"),
            _containsCode("['columns'] as int? ?? (kNarrow ? 2 : 4)"),
            _containsCode(
              "['caption'] as String? ?? (kNarrow ? 'narrow' : 'wide')",
            ),
            _containsCode(
              "['tone'] as Tone? ?? (kNarrow ? Tone.calm : Tone.loud)",
            ),
            _containsCode("['parenWrap'] as bool? ?? (kNarrow ? false : true)"),
            isNot(_containsCode('?? ((kNarrow')),
            _containsCode("['title'] as String? ?? kMaybeTitle ?? 'untitled'"),
            _containsCode("['either'] as bool? ?? kNarrow || true"),
            _containsCode("['role'] as String? ?? 'member'"),
            _containsCode('.withDefault(kNarrow ? false : true)'),
          ]),
        ),
      },
    );
  });

  test(
    'prefixed constraint annotations sit beside same-named app types',
    () async {
      await _build(
        {
          'contact.dart': '''
import 'package:ack/ack.dart';
import 'package:ack/annotations.dart' as ack;

part 'contact.g.dart';

final class Email {
  const Email(this.address);
  final String address;
}

@Schemable()
final class Contact with _\$ContactAck {
  const Contact({required this.address, required this.id});

  @ack.IsEmail()
  final String address;

  @ack.IsUuid()
  final String id;
}
''',
        },
        outputs: {
          'test_pkg|lib/contact.g.dart': decodedMatches(
            _containsCode(
              "Ack.object({'address': Ack.string().email(), "
              "'id': Ack.string().uuid()})",
            ),
          ),
        },
      );
    },
  );

  test(
    'collection constraints on a nested Set land on the outer set',
    () async {
      await _build(
        {
          'grid.dart':
              '''
$_imports
part 'grid.g.dart';

@Schemable()
final class Grid with _\$GridAck {
  const Grid({required this.cells});

  @HasMinItems(2)
  final Set<Set<int>> cells;
}
''',
        },
        outputs: {
          'test_pkg|lib/grid.g.dart': decodedMatches(
            allOf(
              _containsCode(
                'Ack.list(Ack.list(Ack.integer()).unique().codec<Set<int>>('
                'decode: (list) => list.toSet(), '
                'encode: (set) => set.toList(growable: false),'
                ')).minItems(2).unique().codec<Set<Set<int>>>(',
              ),
              isNot(_containsCode('Ack.list(Ack.integer()).minItems(2)')),
            ),
          ),
        },
      );
    },
  );

  test('a field description tag describes the inferred schema', () async {
    await _build(
      {
        'documented.dart':
            '''
$_imports
part 'documented.g.dart';

@Schemable()
final class Documented with _\$DocumentedAck {
  const Documented({required this.title});

  /// The item title.
  /// @description The item title.
  final String title;
}
''',
      },
      outputs: {
        'test_pkg|lib/documented.g.dart': decodedMatches(
          contains("'title': Ack.string().describe('The item title.')"),
        ),
      },
    );
  });

  test('primary constructor declaring parameters support @description and rule annotations', () async {
    await _build(
      {
        'primary_doc.dart':
            '''
// @dart=3.13
$_imports
part 'primary_doc.g.dart';

/// @description A task item.
@Schemable()
final class const PrimaryTask({
  /// @description The item title.
  @HasMinLength(1)
  required final String title,

  /// @description The category id.
  @HasMinLength(1)
  final String category = 'general',
}) with _\$PrimaryTaskAck {
  static final schema = _primaryTaskSchema;
}
''',
      },
      outputs: {
        'test_pkg|lib/primary_doc.g.dart': decodedMatches(
          allOf(
            _containsCode(
              "'title': Ack.string().minLength(1).describe('The item title.')",
            ),
            _containsCode(".withDefault('general')"),
          ),
        ),
      },
    );
  });

  test('description tags describe the object and its codec', () async {
    const task = r"'A task the person\'s \$team can complete.'";
    await _build(
      {
        'documented.dart':
            '''
$_imports
part 'documented.g.dart';

/// A task the person's \$team can complete.
/// @description A task the person's \$team can complete.
///
/// Shown in the task list.
@Schemable()
final class Task with _\$TaskAck {
  const Task({required this.title});

  /// What to do.
  /// @description What to do.
  final String title;
}

/**
 * A note
 * without fields.
 * @description A note without fields.
 */
@Schemable()
final class Note with _\$NoteAck {
  const Note();
}
''',
      },
      outputs: {
        'test_pkg|lib/documented.g.dart': decodedMatches(
          allOf(
            _containsCode(
              'final _taskObject = Ack.object({'
              "'title': Ack.string().describe('What to do.'),"
              '}).describe($task);',
            ),
            _containsCode(
              'final _taskSchema = _taskObject.codec<Task>('
              r'decode: _$TaskFromRuntime, encode: _$TaskToRuntime,'
              ').describe($task);',
            ),
            _containsCode(
              "final _noteObject = Ack.object({}).describe('A note without "
              "fields.');",
            ),
            _containsCode(
              r'encode: _$NoteToRuntime,'
              ").describe('A note without fields.');",
            ),
          ),
        ),
      },
    );
  });

  test('untagged prose and line comments emit no description', () async {
    await _build(
      {
        'plain.dart':
            '''
$_imports
part 'plain.g.dart';

/// Ordinary class prose is not schema data.
@Schemable()
final class Plain with _\$PlainAck {
  const Plain({required this.title, this.note});

  /// Ordinary field prose is not schema data.
  final String title;

  // @description Line comments are not documentation.
  final String? note;
}
''',
      },
      outputs: {
        'test_pkg|lib/plain.g.dart': decodedMatches(
          isNot(contains('.describe(')),
        ),
      },
    );
  });

  test('explicit descriptions escape control characters', () async {
    await _build(
      {
        'escaped.dart':
            '''
$_imports
part 'escaped.g.dart';

@Schemable(description: 'First\\nsecond')
final class Escaped with _\$EscapedAck {
  const Escaped({required this.value});

  /// @description A\tB
  final String value;
}
''',
      },
      outputs: {
        'test_pkg|lib/escaped.g.dart': decodedMatches(
          allOf([
            contains(r".describe('First\u000asecond')"),
            contains(r".describe('A\u0009B')"),
          ]),
        ),
      },
    );
  });

  test('union bases and branches carry their own description tags', () async {
    await _build(
      {
        'shapes.dart':
            '''
$_imports
part 'shapes.g.dart';

/// A shape to draw.
/// @description A shape to draw.
@Schemable(discriminatorKey: 'kind')
sealed class Shape with _\$ShapeAck {
  const Shape();
}

/// A circle.
/// @description A circle.
@Schemable(discriminatorValue: 'circle')
final class Circle extends Shape with _\$CircleAck {
  const Circle({required this.radius});

  final double radius;
}

final class Square extends Shape with _\$SquareAck {
  const Square({required this.side});

  final double side;
}
''',
      },
      outputs: {
        'test_pkg|lib/shapes.g.dart': decodedMatches(
          allOf(
            _containsCode("'radius': Ack.double(),}).describe('A circle.');"),
            _containsCode(
              r'encode: _$CircleToRuntime,'
              ").describe('A circle.');",
            ),
            _containsCode("'side': Ack.double(),});"),
            _containsCode(r'encode: _$SquareToRuntime,);'),
            _containsCode(
              "schemas: {'circle': _circleObject, 'Square': _squareObject},"
              ").describe('A shape to draw.');",
            ),
            _containsCode(
              r'Square() => _$SquareToRuntime(model),},'
              ").describe('A shape to draw.');",
            ),
          ),
        ),
      },
    );
  });

  test('class-first format annotations constrain string fields', () async {
    await _build(
      {
        'formats.dart':
            '''
$_imports
part 'formats.g.dart';

@Schemable()
final class Formats with _\$FormatsAck {
  const Formats({
    required this.url,
    required this.uri,
    required this.uuid,
    required this.date,
    required this.timestamp,
  });

  @IsUri()
  final String url;
  @IsUri()
  final String uri;
  @IsUuid()
  final String uuid;
  @IsDate()
  final String date;
  @IsDateTime()
  final String timestamp;
}
''',
      },
      outputs: {
        'test_pkg|lib/formats.g.dart': decodedMatches(
          allOf([
            contains("'url': Ack.string().uri()"),
            contains("'uri': Ack.string().uri()"),
            contains("'uuid': Ack.string().uuid()"),
            contains("'date': Ack.string().date()"),
            contains("'timestamp': Ack.string().datetime()"),
          ]),
        ),
      },
    );
  });

  test('infers Ack.any and Ack.map for open JSON field types', () async {
    await _build(
      {
        'envelope.dart':
            '''
$_imports
part 'envelope.g.dart';

@Schemable()
final class Envelope with _\$EnvelopeAck {
  const Envelope({
    required this.kind,
    this.payload,
    required this.items,
    required this.tags,
    required this.values,
    required this.metadata,
    required this.labels,
    required this.groups,
  });

  final Object kind;
  @IsOptional()
  final Object? payload;

  final List<Object> items;
  final Set<Object> tags;
  final Map<String, Object> values;
  final Map<String, Object?> metadata;
  final Map<String, String?> labels;
  final Map<String, List<Object>> groups;
}
''',
      },
      outputs: {
        'test_pkg|lib/envelope.g.dart': decodedMatches(
          allOf([
            contains("'kind': Ack.any()"),
            contains("'payload': Ack.any().optional().nullable()"),
            contains("'items': Ack.list(Ack.any())"),
            contains("'tags': Ack.list(Ack.any()).unique().codec<Set<Object>>"),
            contains("'values': Ack.map(Ack.any())"),
            contains("'metadata': Ack.map(Ack.any().nullable())"),
            contains("'labels': Ack.map(Ack.string().nullable())"),
            contains("'groups': Ack.map(Ack.list(Ack.any()))"),
            isNot(contains('value as Object?')),
          ]),
        ),
      },
    );
  });

  test(
    'emits a codec schema, presence semantics, mixin, and direct decode/encode',
    () async {
      await _build(
        {
          'profile.dart':
              '''
$_imports
part 'profile.g.dart';

@Schemable()
final class Profile with _\$ProfileAck {
  const Profile({
    required this.bio,
    this.website,
    required this.nickname,
    this.role = 'member',
    required this.tags,
  });

  @HasMinLength(1)
  @HasMaxLength(500)
  final String bio;
  final Uri? website;
  final String? nickname;
  final String role;
  @HasMinItems(1)
  final Set<String> tags;
}
''',
        },
        outputs: {
          'test_pkg|lib/profile.g.dart': decodedMatches(
            allOf([
              contains('final _profileObject = Ack.object'),
              contains(
                'final _profileWireSchema = '
                'Ack.preserveBoundary(_profileObject)',
              ),
              contains('final _profileSchema = _profileObject.codec<Profile>'),
              contains('get wireSchema'),
              contains('_profileWireSchema;'),
              isNot(contains('final profileSchema =')),
              contains("'bio': Ack.string().minLength(1).maxLength(500)"),
              contains("'website': Ack.uri().optional().nullable()"),
              contains("'nickname': Ack.string().nullable()"),
              _containsCode(".withDefault('member')"),
              contains('Ack.list(Ack.string())'),
              contains(
                RegExp(
                  r'\.minItems\(1\)[\s\S]*\.unique\(\)[\s\S]*\.codec<Set<String>>',
                ),
              ),
              contains('.codec<Profile>('),
              contains(r'decode: _$ProfileFromRuntime'),
              contains(r'encode: _$ProfileToRuntime'),
              contains('abstract final class ProfileSchema'),
              contains(
                'static AckSchema<Map<String, Object?>, Profile> get schema',
              ),
              contains('static Profile parse('),
              contains('static SchemaResult<Profile> safeParse('),
              contains(
                'static Profile fromJson(Map<String, dynamic> json) => parse(json)',
              ),
              contains('static Map<String, Object?> encode('),
              contains('static SchemaResult<Map<String, Object?>> safeEncode('),
              contains('static Map<String, Object?> toJsonSchema()'),
              contains('static AckSchemaModel toSchemaModel()'),
              contains('_profileSchema.parse(value, debugName: debugName)!'),
              contains('_profileSchema.encode(value, debugName: debugName)!'),
              contains(r'Profile _$ProfileFromRuntime'),
              contains(r'Map<String, Object?> _$ProfileToRuntime'),
              contains("'nickname': model.nickname"),
              contains(r'mixin _$ProfileAck'),
              contains(r'$ProfileCopyWith<Profile> get copyWith'),
              contains('final class _ProfileCopyWithUnset'),
              contains('const _ProfileCopyWithUnset()'),
              contains(
                'static const _ProfileCopyWithUnset _ackCopyWithUnset =',
              ),
              contains('Object? website = _ackCopyWithUnset'),
              contains('website: identical(website, _ackCopyWithUnset)'),
              contains(': website as Uri?'),
              isNot(contains('_ackCopyWithOmitted')),
              contains('deepEquals('),
              contains('deepHashCode('),
              contains('Map<String, dynamic> toJson()'),
              contains('SchemaResult<Map<String, Object?>> safeToJson()'),
              contains('ProfileSchema.encode(this as Profile)'),
              contains('ProfileSchema.safeEncode(this as Profile)'),
            ]),
          ),
        },
      );
    },
  );

  test('emits custom schemas and built-in recursive type coverage', () async {
    await _build(
      {
        'types.dart':
            '''
$_imports
part 'types.g.dart';

final class Color {
  const Color(this.value);
  final String value;
}

AckSchema<String, Color> colorSchema() => Ack.string().codec<Color>(
  decode: Color.new,
  encode: (color) => color.value,
).describe('Authored color.');

enum Role { admin, member }

@Schemable(schemas: [colorSchema])
final class Record with _\$RecordAck {
  const Record({
    required this.color,
    required this.scores,
    required this.role,
    required this.createdAt,
    required this.website,
    required this.timeout,
    required this.names,
  });

  /// Untagged field prose does not replace the authored description.
  final Color color;
  final Map<String, int> scores;
  final Role role;
  final DateTime createdAt;
  final Uri website;
  final Duration timeout;
  final List<List<String>> names;
}
''',
      },
      outputs: {
        'test_pkg|lib/types.g.dart': decodedMatches(
          allOf([
            _containsCode('colorSchema()'),
            isNot(contains("'color': colorSchema().describe(")),
            contains("'scores': Ack.map(Ack.integer())"),
            contains("'role': Ack.enumValues(Role.values)"),
            contains("'createdAt': Ack.datetime()"),
            contains("'website': Ack.uri()"),
            contains("'timeout': Ack.duration()"),
            contains("'names': Ack.list(Ack.list(Ack.string()))"),
            contains('Map<String, int>.unmodifiable('),
            contains('List<List<String>>.unmodifiable('),
            contains('List<String>.unmodifiable('),
          ]),
        ),
      },
    );
  });

  test('computes case-style and AckKey schema keys once', () async {
    await _build(
      {
        'account.dart':
            '''
$_imports
part 'account.g.dart';

@Schemable(caseStyle: AckCaseStyle.snake)
final class Account with _\$AccountAck {
  const Account({
    required this.firstName,
    @AckKey('avatar') required this.imageUrl,
    required this.handleName,
  });

  final String firstName;
  final String imageUrl;
  @AckKey('handle')
  final String handleName;
}
''',
      },
      outputs: {
        'test_pkg|lib/account.g.dart': decodedMatches(
          allOf([
            contains("'first_name': Ack.string()"),
            contains("'avatar': Ack.string()"),
            contains("'handle': Ack.string()"),
            isNot(contains("'firstName':")),
            isNot(contains("'image_url':")),
            isNot(contains("'handle_name':")),
          ]),
        ),
      },
    );
  });

  test(
    'preserves prefixed field types and same-named import identity',
    () async {
      await _build(
        {
          'a.dart':
              '''
$_imports
part 'a.g.dart';

@Schemable()
final class Address with _\$AddressAck {
  const Address({required this.city});
  final String city;
}
''',
          'b.dart': '''
final class Address {
  const Address();
}
''',
          'order.dart':
              '''
$_imports
import 'a.dart' as a;
import 'b.dart' as b;
part 'order.g.dart';

@Schemable()
final class Order with _\$OrderAck {
  const Order({required this.shipping});
  final a.Address shipping;
}

// Keep the second same-named import semantically used.
const Type otherAddressType = b.Address;
''',
        },
        outputs: {
          'test_pkg|lib/a.g.dart': decodedMatches(
            allOf([
              contains('final _addressSchema'),
              contains('abstract final class AddressSchema'),
            ]),
          ),
          'test_pkg|lib/order.g.dart': decodedMatches(
            allOf([
              contains("'shipping': a.AddressSchema.schema"),
              contains("shipping: \$ackValue['shipping'] as a.Address"),
              isNot(contains('b.AddressSchema')),
            ]),
          ),
        },
      );
    },
  );

  test(
    'emits raw union branches, public codecs, and exhaustive dispatch',
    () async {
      await _build(
        {
          'pet.dart':
              '''
$_imports
part 'pet.g.dart';

@Schemable(discriminatorKey: 'type')
sealed class Pet with _\$PetAck {
  const Pet({required this.id});
  final String id;
}

@Schemable(discriminatorValue: 'cat')
final class Cat extends Pet with _\$CatAck {
  const Cat({required super.id, required this.lives});
  @HasMin(1)
  @HasMax(9)
  final int lives;
}

final class Dog extends Pet with _\$DogAck {
  const Dog({required super.id, required this.breed});
  final String breed;
}
''',
        },
        outputs: {
          'test_pkg|lib/pet.g.dart': decodedMatches(
            allOf([
              contains('final _catObject = Ack.object'),
              contains("'id': Ack.string()"),
              contains("'lives': Ack.integer().min(1).max(9)"),
              contains('final _catSchema = _catObject.codec<Cat>'),
              contains('final _dogSchema = _dogObject.codec<Dog>'),
              contains('final _petSchema ='),
              contains('/// Parses, validates, and encodes [Cat] values.'),
              contains('abstract final class CatSchema'),
              contains('abstract final class DogSchema'),
              contains('abstract final class PetSchema'),
              isNot(contains('final catSchema =')),
              isNot(contains('final dogSchema =')),
              isNot(contains('final petSchema =')),
              contains('Ack.discriminated('),
              contains("discriminatorKey: 'type'"),
              contains("schemas: {'cat': _catObject, 'Dog': _dogObject}"),
              contains('.codec<Pet>('),
              contains(r"'cat' => _$CatFromRuntime(value)"),
              contains(r"'Dog' => _$DogFromRuntime(value)"),
              contains('encode: (model) => switch (model)'),
              contains(r'Cat() => _$CatToRuntime(model)'),
              contains(r'Dog() => _$DogToRuntime(model)'),
              contains(r'mixin _$PetAck'),
              contains(r'mixin _$CatAck'),
              contains('Cat call({'),
              contains('id: id ?? _source.id'),
              contains('get wireSchema'),
              contains('_petObject'),
              contains('.optional()'),
            ]),
          ),
        },
      );
    },
  );

  test(
    'uses an exact custom facade name with a derived private backing',
    () async {
      await _build(
        {
          'account.dart':
              '''
$_imports
part 'account.g.dart';

@Schemable(schemaName: 'WireAccountSchema')
final class Account with _\$AccountAck {
  const Account({required this.id});
  final String id;
}
''',
        },
        outputs: {
          'test_pkg|lib/account.g.dart': decodedMatches(
            allOf([
              contains('final _accountObject = Ack.object'),
              contains('final _accountSchema = _accountObject.codec<Account>'),
              contains('abstract final class WireAccountSchema'),
              contains('WireAccountSchema.encode(this as Account)'),
              isNot(contains('abstract final class AccountSchema')),
            ]),
          ),
        },
      );
    },
  );

  test('qualifies facade APIs through a prefixed Ack import', () async {
    await _build(
      {
        'account.dart': '''
import 'package:ack/ack.dart' as ack
    show Ack, AckSchema, AckSchemaModel, AckSchemaModelExtension, SchemaResult,
        deepEquals, deepHashCode;
import 'package:ack/annotations.dart' as annotations
    show Schemable;

part 'account.g.dart';

@annotations.Schemable()
final class Account with _\$AccountAck {
  const Account();
}
''',
      },
      outputs: {
        'test_pkg|lib/account.g.dart': decodedMatches(
          allOf([
            contains('ack.Ack.object'),
            contains('ack.AckSchema<Map<String, Object?>, Account>'),
            contains('ack.SchemaResult<Account>'),
            contains('ack.AckSchemaModel toSchemaModel()'),
            contains('ack.AckSchemaModelExtension(_accountSchema)'),
          ]),
        ),
      },
    );
  });

  test('rule annotations work with single package:ack/ack.dart import alongside same-named types and constructor parameters', () async {
    await _build(
      {
        'check_models.dart': '''
import 'package:ack/ack.dart';

part 'check_models.g.dart';

final class Email {
  const Email(this.address);
  final String address;
}

final class Uuid {
  const Uuid(this.value);
  final String value;
}

@Schemable()
final class CheckedRecord with _\$CheckedRecordAck {
  const CheckedRecord({
    required this.email,
    required this.id,
    required this.website,
    required this.resourceUri,
    required this.birthDate,
    required this.createdAt,
    required this.clientIp,
    required this.anyIp,
    required this.v6,
    required this.code,
    required this.score,
    required this.debt,
    required this.tags,
    @HasMinLength(2) @HasMaxLength(20) required this.handle,
  });

  @IsEmail()
  final String email;

  @IsUuid()
  final String id;

  @IsUri()
  final String website;

  @IsUri()
  final String resourceUri;

  @IsDate()
  final String birthDate;

  @IsDateTime()
  final String createdAt;

  @IsIp(version: 4)
  final String clientIp;

  @IsIp()
  final String anyIp;

  @IsIp(version: 6)
  final String v6;

  @IsNotEmpty()
  @HasMatch(r'^[A-Z]+\$')
  final String code;

  @HasMin(0)
  @HasMax(100)
  @IsMultipleOf(5)
  @IsPositive()
  final int score;

  @IsNegative()
  final double debt;

  @IsNotEmpty()
  @HasMinItems(1)
  @HasMaxItems(5)
  @HasUniqueItems()
  final List<String> tags;

  final String handle;
}
''',
      },
      outputs: {
        'test_pkg|lib/check_models.g.dart': decodedMatches(
          allOf([
            _containsCode("'email': Ack.string().email()"),
            _containsCode("'id': Ack.string().uuid()"),
            _containsCode("'website': Ack.string().uri()"),
            _containsCode("'resourceUri': Ack.string().uri()"),
            _containsCode("'birthDate': Ack.string().date()"),
            _containsCode("'createdAt': Ack.string().datetime()"),
            _containsCode("'clientIp': Ack.string().ip(version: 4)"),
            _containsCode("'anyIp': Ack.string().ip()"),
            _containsCode("'v6': Ack.string().ip(version: 6)"),
            _containsCode(
              r"'code': Ack.string().notEmpty().matches('^[A-Z]+\$')",
            ),
            _containsCode(
              "'score': Ack.integer().min(0).max(100).multipleOf(5).positive()",
            ),
            _containsCode("'debt': Ack.double().negative()"),
            _containsCode(
              "'tags': Ack.list(Ack.string()).notEmpty().minItems(1).maxItems(5).unique()",
            ),
            _containsCode("'handle': Ack.string().minLength(2).maxLength(20)"),
          ]),
        ),
      },
    );
  });

  test(
    'emits JsonMaybe<T> decode and encode presence checks for PATCH models',
    () async {
      await _build(
        {
          'patch_models.dart': r'''
import 'package:ack/ack.dart';

part 'patch_models.g.dart';

@Schemable()
final class UserPatch with _$UserPatchAck {
  const UserPatch({
    required this.nickname,
    this.title = const JsonMaybe.absent(),
    this.tags = const JsonMaybe.absent(),
  });

  final JsonMaybe<String> nickname;

  @IsNotNull()
  @IsNotEmpty()
  final JsonMaybe<String> title;


  final JsonMaybe<List<String>> tags;
}
''',
        },
        outputs: {
          'test_pkg|lib/patch_models.g.dart': decodedMatches(
            allOf([
              _containsCode("'nickname': Ack.string().optional().nullable()"),
              _containsCode(
                "'title': Ack.string().notEmpty().optional().nullable(value: false)",
              ),
              _containsCode(
                "'tags': Ack.list(Ack.string()).optional().nullable()",
              ),
              _containsCode("\$ackValue.containsKey('nickname')"),
              _containsCode(
                "JsonMaybe<String>.value(\$ackValue['nickname'] as String?)",
              ),
              _containsCode('const JsonMaybe<String>.absent()'),
              _containsCode('const JsonMaybe.absent()'),
              _containsCode(
                "if (model.nickname case JsonValue(:final value)) 'nickname': value",
              ),
              _containsCode(
                "if (model.title case JsonValue(:final value)) 'title': value",
              ),
              contains('JsonMaybe<String>? nickname'),
            ]),
          ),
        },
      );
    },
  );
}

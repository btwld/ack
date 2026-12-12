// Modern schema-first runtime integration tests.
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

/// Asserts generated parts suppress consumer lints and coverage, then
/// analyzes them without the lint suppression so the harness rules still
/// guard the generated code itself.
Future<void> _expectConsumerSafeParts(
  Directory project,
  Map<String, String> generated,
) async {
  const lintSuppression = '// ignore_for_file: type=lint\n';
  for (final MapEntry(key: path, value: source) in generated.entries) {
    expect(source, contains(lintSuppression), reason: path);
    expect(source, contains('// coverage:ignore-file\n'), reason: path);
    File(p.join(project.path, path))
        .writeAsStringSync(source.replaceFirst(lintSuppression, ''));
  }
  try {
    _expectSuccess(
      await _run(project, ['analyze', '--fatal-infos']),
      'dart analyze --fatal-infos without the generated lint suppression',
    );
  } finally {
    for (final MapEntry(key: path, value: source) in generated.entries) {
      File(p.join(project.path, path)).writeAsStringSync(source);
    }
  }
}

/// Asserts that a wrongly typed `copyWith` argument fails analysis.
Future<void> _expectCopyWithRejects(Directory project, String misuse) async {
  final file = File(p.join(project.path, 'lib', 'copy_with_misuse.dart'))
    ..writeAsStringSync(misuse);
  try {
    final result = await _run(project, [
      'analyze',
      p.join('lib', 'copy_with_misuse.dart'),
    ]);
    expect(result.exitCode, isNot(0), reason: '${result.stdout}');
    expect('${result.stdout}', contains('argument_type_not_assignable'));
  } finally {
    file.deleteSync();
  }
}

void main() {
  test('clean generated models compile and preserve the Schemable runtime contract', () async {
    var projectRoot = Directory.current;
    while (!Directory(p.join(projectRoot.path, 'packages', 'ack_generator'))
        .existsSync()) {
      projectRoot = projectRoot.parent;
    }
    final temporary = await Directory.systemTemp.createTemp(
      'ack_ack_infer_runtime_',
    );
    try {
      Directory(p.join(temporary.path, 'lib')).createSync();
      Directory(p.join(temporary.path, 'test')).createSync();
      File(p.join(temporary.path, 'pubspec.yaml')).writeAsStringSync('''
name: ack_ack_infer_runtime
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
      File(p.join(temporary.path, 'analysis_options.yaml'))
          .writeAsStringSync('''
linter:
  rules:
    - avoid_redundant_argument_values
    - prefer_null_aware_operators
''');
      File(p.join(temporary.path, 'lib', 'models.dart')).writeAsStringSync(r'''
import 'package:ack/ack.dart';

part 'models.g.dart';

final class Box {
  const Box(this.values);
  final List<String> values;
}

final class RuntimeUser {
  const RuntimeUser(this.name);
  final String name;
}

@Schemable(name: 'UserRecord')
final userRecordSchema = Ack.object({
  'name': Ack.string(),
}).codec<RuntimeUser>(
  decode: (value) => RuntimeUser(value['name'] as String),
  encode: (user) => {'name': user.name},
);

@Schemable()
final AckSchema<JsonMap, JsonMap> nodeSchema = Ack.object({
  'label': Ack.string(),
  'children': Ack.list(
    Ack.lazy('node', () => nodeSchema),
  ).optional(),
});

@Schemable()
final AckSchema<JsonMap, JsonMap> authorSchema = Ack.object({
  'books': Ack.list(Ack.lazy('book', () => bookSchema)),
});

@Schemable()
final AckSchema<JsonMap, JsonMap> bookSchema = Ack.object({
  'title': Ack.string(),
  'author': Ack.lazy('author', () => authorSchema).optional(),
});

const allowExtras = true;

@Schemable()
final extrasSchema = Ack.object({
  'name': Ack.string(),
  'maybe': Ack.string().nullable(),
  'nickname': Ack.string().optional(),
  'role': Ack.string().withDefault('member'),
  'numbers': Ack.list(Ack.list(Ack.integer())),
  'box': Ack.list(Ack.string()).codec<Box>(
    decode: Box.new,
    encode: (box) => box.values,
  ),
}, additionalProperties: allowExtras);

@Schemable()
final catSchema = Ack.object({'lives': Ack.integer()});

@Schemable()
final kittenSchema = catSchema;

@Schemable()
final dogSchema = Ack.object({'friendly': Ack.boolean()}).passthrough();

@Schemable()
final petSchema = Ack.discriminated(
  discriminatorKey: 'kind',
  schemas: {'cat': catSchema, 'kitten': kittenSchema, 'dog': dogSchema},
);

@Schemable(name: 'MemberType')
final memberSchema = Ack.string();

@Schemable()
final emptySchema = Ack.object({});

@Schemable()
final scoresSchema = Ack.list(Ack.integer());

@Schemable()
final groupedLabelsSchema = Ack.list(Ack.map(Ack.string()));

@Schemable()
final wireLabelsSchema = Ack.list(Ack.preserveBoundary(Ack.map(Ack.string())));

@Schemable()
final groupedMembersSchema = Ack.list(Ack.map(memberSchema));

@Schemable()
final bucketsSchema = Ack.list(Ack.map(Ack.list(memberSchema).nullable()));

final AckSchema<Object, Object> broadList = Ack.list(Ack.map(Ack.string()));
final AckSchema<Object, Object> broadScalar = Ack.string();

@Schemable()
final wideTagsSchema = broadList;

@Schemable()
final wideLabelSchema = broadScalar;

@Schemable()
final statusValueSchema = Ack.enumValues<Enum>(WireStatus.values);

@Schemable()
final statusGroupSchema = Ack.object({
  'status': Ack.enumValues(WireStatus.values),
  'explicit': Ack.enumValues<Enum>(WireStatus.values),
  'byKey': Ack.map(Ack.enumValues<Enum>(WireStatus.values)),
  'mixed': Ack.enumValues<Enum>([WireStatus.active, OtherStatus.pending]),
});

final looseAny = Ack.any();

@Schemable()
final envelopeSchema = Ack.object({
  'kind': Ack.any(),
  'payload': Ack.any().nullable().optional(),
  'items': Ack.list(Ack.any()),
  'values': Ack.map(Ack.any()),
  'metadata': Ack.map(Ack.any().nullable()),
  'labels': Ack.map(Ack.string()),
  'loose': looseAny.optional(),
});

final nullableLabel = Ack.string().nullable();

@Schemable()
final labelsSchema = Ack.object({
  'byKey': Ack.map(nullableLabel),
  'groups': Ack.map(Ack.list(Ack.string()).nullable()),
});

final optionalLabel = Ack.string().optional();
final optionalLabelAlias = optionalLabel;
StringSchema get nullableLabelAlias => nullableLabel;
final defaultLabel = Ack.string().withDefault('member');
final optionalDefaultLabel = optionalLabel.withDefault('member');
final nullableDefaultLabel = nullableLabel.withDefault('member');

@Schemable()
final flagAliasesSchema = Ack.object({
  'name': optionalLabelAlias,
  'nickname': nullableLabelAlias,
  'role': defaultLabel,
  'forced': optionalLabel.optional(value: false),
  'notNull': nullableLabel.nullable(value: false),
  'codec': optionalDefaultLabel.codec<String>(
    decode: (value) => value,
    encode: (value) => value,
  ),
  'wrapped': nullableDefaultLabel.nullable(value: false),
  'labels': Ack.map(nullableLabel.nullable(value: false)),
});

@Schemable()
final strictPolicySchema = Ack.object(
  {'name': Ack.string()},
  additionalProperties: true,
).passthrough().strict();

@Schemable()
final openPolicySchema = strictPolicySchema.passthrough();

@Schemable()
final resetNullableSchema = Ack.string().nullable().nullable(value: false);

@Schemable()
final keywordFieldsSchema = Ack.object({
  'required': Ack.boolean().withDefault(false),
  'abstract': Ack.string(),
  'as': Ack.string(),
  'late': Ack.string(),
  'operator': Ack.string(),
  'async': Ack.string(),
  'await': Ack.string(),
  'yield': Ack.string(),
});

@Schemable()
final class RefinedWindow with _$RefinedWindowAck {
  const RefinedWindow({required this.start, required this.end});
  final int start;
  final int end;
  static final schema = RefinedWindowSchema.schema.refine(
    (window) => window.start <= window.end,
    message: 'start must be before end',
  );
}

@Schemable()
final class DescribedWindow with _$DescribedWindowAck {
  const DescribedWindow({required this.start, required this.end});
  final int start;
  final int end;
  static final schema = DescribedWindowSchema.schema
      .refine((window) => window.start <= window.end)
      .describe('A time window');
}

@Schemable()
final class RefinedBooking with _$RefinedBookingAck {
  const RefinedBooking({required this.window});
  final RefinedWindow window;
}

@Schemable(discriminatorKey: 'kind', caseStyle: AckCaseStyle.snake)
sealed class StyleAnimal with _$StyleAnimalAck {
  const StyleAnimal();
}

@Schemable(discriminatorValue: 'cat')
final class StyleCat extends StyleAnimal with _$StyleCatAck {
  const StyleCat({required this.livesLeft});
  final int livesLeft;
}

final class StyleDog extends StyleAnimal with _$StyleDogAck {
  const StyleDog({required this.furColor});
  final String furColor;
}

@Schemable(discriminatorValue: 'bird', caseStyle: AckCaseStyle.none)
final class StyleBird extends StyleAnimal with _$StyleBirdAck {
  const StyleBird({required this.wingCount});
  final int wingCount;
}

@Schemable(discriminatorValue: 'fish', caseStyle: AckCaseStyle.pascal)
final class StyleFish extends StyleAnimal with _$StyleFishAck {
  const StyleFish({required this.finCount});
  final int finCount;
}

@Schemable()
final class StaticDefaults with _$StaticDefaultsAck {
  const StaticDefaults({
    this.count = defaultCount,
    @IsOptional() this.retries = defaultCount + 1,
    this.limit = StaticDefaults.defaultCount,
  });

  static const defaultCount = 20;
  final int count;
  final int retries;
  final int limit;
}

const value = 20;
const declared = 21;
const $ackValue = 22;

@Schemable(unknownProperties: AckUnknownPropertyPolicy.capture)
final class UnshadowedDefaults with _$UnshadowedDefaultsAck {
  const UnshadowedDefaults({
    this.count = value,
    this.retries = declared,
    this.limit = $ackValue,
    this.additionalProperties = const {},
  });

  final int count;
  final int retries;
  final int limit;
  final Map<String, Object?> additionalProperties;
}

@Schemable(discriminatorKey: r'$type')
sealed class SpecialPet with _$SpecialPetAck {
  const SpecialPet();
}

@Schemable(discriminatorValue: 'cat')
final class SpecialCat extends SpecialPet with _$SpecialCatAck {
  const SpecialCat({required this.name});
  final String name;
}

@Schemable()
final specialWireBranchSchema = Ack.object({
  r'$type': Ack.literal('a'),
  'id': Ack.string(),
});

@Schemable()
final specialWireChoiceSchema = Ack.discriminated(
  discriminatorKey: r'$type',
  schemas: {'a': specialWireBranchSchema},
);

@Schemable(discriminatorKey: 'type', caseStyle: AckCaseStyle.pascal)
sealed class StoredAnimal with _$StoredAnimalAck {
  const StoredAnimal();
}

@Schemable(discriminatorValue: 'cat')
final class StoredCat extends StoredAnimal with _$StoredCatAck {
  const StoredCat();
  final String type = 'cat';
}

@Schemable(discriminatorKey: '@type')
sealed class AliasAnimal with _$AliasAnimalAck {
  const AliasAnimal();
}

@Schemable(discriminatorValue: 'cat')
final class AliasCat extends AliasAnimal with _$AliasCatAck {
  const AliasCat();
  @AckKey('@type')
  final String kind = 'cat';
}

@Schemable()
final typenameBranchSchema = Ack.object({'id': Ack.string()});
@Schemable()
final typenameChoiceSchema = Ack.discriminated(
  discriminatorKey: '__typename',
  schemas: {'Branch': typenameBranchSchema},
);

@Schemable()
final class UniqueTags with _$UniqueTagsAck {
  const UniqueTags({required this.tags});
  final Set<String> tags;
}

@Schemable()
final wireNamesSchema = Ack.object({
  'first_name': Ack.string(),
  'user-id': Ack.integer(),
  '_nickname': Ack.string(),
}).passthrough();

@Schemable()
final scopedNamesSchema = Ack.object({
  'other': Ack.string(),
  'declared': Ack.string(),
  'value': Ack.string(),
  'entry': Ack.string(),
  'model': Ack.string(),
  'self': Ack.string(),
  'item': Ack.string(),
  'fieldValue': Ack.string(),
  'key': Ack.string(),
}).passthrough();

@Schemable()
final dollarNamesSchema = Ack.object({
  r'$id': Ack.string(),
  r'cost$usd': Ack.integer(),
});

final nonEmptyText = Ack.string().minLength(1);
final choiceOptionSchema = Ack.anyOf([
  nonEmptyText,
  Ack.object({'label': Ack.string(), 'value': nonEmptyText}),
]);

@Schemable()
final choiceFieldSchema = Ack.object({
  'options': Ack.list(choiceOptionSchema).minItems(1).optional(),
});

final opaqueValueSchema = Ack.string().codec<Object>(
  decode: DateTime.parse,
  encode: (value) => (value as DateTime).toIso8601String(),
);

@Schemable()
final opaqueRecordSchema = Ack.object({'value': opaqueValueSchema});
final typedListValueSchema = Ack.string().codec<Object>(
  decode: (_) => <int>[1, 2],
  encode: (value) => (value as List<int>).join(','),
);
final typedMapValueSchema = Ack.string().codec<Object>(
  decode: (_) => <String, List<int>>{'values': <int>[3, 4]},
  encode: (value) => (value as Map<String, List<int>>)['values']!.join(','),
);

@Schemable()
final opaqueCollectionsSchema = Ack.object({
  'value': typedListValueSchema,
  'items': Ack.list(typedListValueSchema),
  'byKey': Ack.map(typedListValueSchema),
  'map': typedMapValueSchema,
  'nullable': typedListValueSchema.nullable(),
});

final answerValueSchema = Ack.anyOf([
  Ack.string(), Ack.number(), Ack.list(Ack.string()),
]);

@Schemable()
final answerRecordSchema = Ack.object({
  'values': Ack.map(answerValueSchema).optional(),
});

@Schemable()
final answerSheetSchema = Ack.object({'values': Ack.map(answerValueSchema)});

final nullableBoundaryValue = Ack.string().nullable();
final nullableBoundaryAlias = nullableBoundaryValue;

@Schemable()
final boundaryFlagsSchema = Ack.object({
  'copiedValues': Ack.preserveBoundary(Ack.map(Ack.string().copyWith(isNullable: true))),
  'configuredValues': Ack.preserveBoundary(Ack.map(Ack.string().withRuntimeConfig(isNullable: true))),
  'clearedValues': Ack.preserveBoundary(Ack.map(nullableBoundaryAlias.nullable(value: false))),
  'items': Ack.preserveBoundary(Ack.map(Ack.list(nullableBoundaryAlias.nullable(value: false)))),
  'outer': Ack.preserveBoundary(Ack.object({'text': nullableBoundaryValue}).nullable()).nullable(value: false),
  'outerMap': Ack.preserveBoundary(Ack.map(nullableBoundaryValue).nullable()).nullable(value: false),
});

final nullableBoundaryProfile = Ack.preserveBoundary(Ack.object({'name': Ack.string()}).nullable());
final boundaryProfileAlias = nullableBoundaryProfile;
final nullableBoundaryMap = Ack.preserveBoundary(Ack.map(Ack.string().nullable()).nullable());
final boundaryMapAlias = nullableBoundaryMap;

@Schemable()
final boundaryAliasesSchema = Ack.object({
  'profile': boundaryProfileAlias.nullable(value: false),
  'values': boundaryMapAlias.nullable(value: false),
  'groups': Ack.list(boundaryMapAlias.nullable(value: false)),
  'byName': Ack.map(boundaryMapAlias.nullable(value: false)),
});

enum WireStatus { active, archived }

enum OtherStatus { pending }

@Schemable()
final nativeBoundarySchema = Ack.object({
  'day': Ack.preserveBoundary(Ack.map(Ack.date())),
  'instant': Ack.preserveBoundary(Ack.map(Ack.datetime())),
  'url': Ack.preserveBoundary(Ack.map(Ack.uri())),
  'milliseconds': Ack.preserveBoundary(Ack.map(Ack.duration())),
  'status': Ack.preserveBoundary(Ack.map(Ack.enumValues(WireStatus.values))),
  'boxed': Ack.preserveBoundary(Ack.map(Ack.codec(
    input: Ack.string(),
    decode: DateTime.parse,
    encode: (DateTime value) => value.toIso8601String(),
  ))),
  'later': Ack.preserveBoundary(Ack.map(Ack.lazy('later', () => Ack.integer(), maxDepth: 4))),
  'ratio': Ack.preserveBoundary(Ack.map(Ack.double())),
  'payload': Ack.preserveBoundary(Ack.object({
    'createdAt': Ack.datetime(),
    'statuses': Ack.list(Ack.enumValues(WireStatus.values)),
  })),
});


@Schemable()
final keywordBranchSchema = Ack.object({'answer': Ack.string()});

@Schemable()
final keywordUnionSchema = Ack.discriminated(
  discriminatorKey: 'required',
  schemas: {'yes': keywordBranchSchema},
);

@Schemable(
  unknownProperties: AckUnknownPropertyPolicy.capture,
  captureField: 'required',
)
final class KeywordCapture with _$KeywordCaptureAck {
  KeywordCapture({Map<String, Object?> required = const {}})
      : required = Map.unmodifiable(required);

  final Map<String, Object?> required;
}

final class Counted {
  Counted(this.value);
  final String value;
  static var decodes = 0;
  static var encodes = 0;
  static Counted decode(String value) {
    decodes += 1;
    return Counted(value);
  }
  static String encode(Counted value) {
    encodes += 1;
    return value.value;
  }
}

@Schemable()
final documentSchema = Ack.object({'schema': Ack.string()});

@Schemable(name: 'Settings')
final schema = Ack.object({'theme': Ack.string()});

@Schemable()
final draftSchema = Ack.object({'body': Ack.string()});

@Schemable()
final revisionSchema = Ack.discriminated(
  discriminatorKey: 'schema',
  schemas: {'draft': draftSchema},
);

@Schemable()
final circleSchema = Ack.object({'radius': Ack.integer()});

@Schemable()
final ruleSchema = Ack.object({'schema': Ack.string()});

@Schemable()
final shapeSchema = Ack.discriminated(
  discriminatorKey: 'type',
  schemas: {'circle': circleSchema, 'rule': ruleSchema},
);

@Schemable(name: 'CountedModel')
final countedSchema = Ack.object({
  'item': Ack.string().codec<Counted>(
    decode: Counted.decode,
    encode: Counted.encode,
  ),
  'items': Ack.list(
    Ack.string().codec<Counted>(
      decode: Counted.decode,
      encode: Counted.encode,
    ),
  ),
});
''');
      File(p.join(temporary.path, 'lib', 'address.dart')).writeAsStringSync(r'''
import 'package:ack/ack.dart';

part 'address.g.dart';

@Schemable()
final addressSchema = Ack.object({'city': Ack.string()});

final optionalLabel = Ack.string().optional();
StringSchema get nullableLabel => Ack.string().nullable();
''');
      File(p.join(temporary.path, 'lib', 'exports.dart'))
          .writeAsStringSync("export 'address.dart';\n");
      File(p.join(temporary.path, 'lib', 'person.dart')).writeAsStringSync(r'''
import 'package:ack/ack.dart';

import 'address.dart' as direct;
import 'exports.dart' as exported;

part 'person.g.dart';

@Schemable()
final personSchema = Ack.object({
  'home': direct.addressSchema,
  'history': Ack.list(exported.addressSchema),
  'note': direct.optionalLabel,
  'label': exported.nullableLabel,
});
''');
      File(p.join(temporary.path, 'test', 'runtime_test.dart'))
          .writeAsStringSync(r'''
import 'dart:convert';

import 'package:ack/ack.dart';
import 'package:ack_ack_infer_runtime/models.dart';
import 'package:ack_ack_infer_runtime/person.dart';
import 'package:test/test.dart';

void main() {
  test('contextual and built-in field names retain their JSON keys', () {
    final json = <String, Object?>{
      'required': true,
      'abstract': 'a',
      'as': 'b',
      'late': 'c',
      'operator': 'd',
      'async': 'e',
      'await': 'f',
      'yield': 'g',
    };
    final fields = KeywordFields.parse(json);
    expect(fields.required, isTrue);
    expect(fields.abstract, 'a');
    expect(fields.as, 'b');
    expect(fields.late, 'c');
    expect(fields.operator, 'd');
    expect(fields.async, 'e');
    expect(fields.await, 'f');
    expect(fields.yield, 'g');
    expect(fields.toJson(), json);
    expect(fields.copyWith(required: false).toJson(), {...json, 'required': false});
    expect(KeywordFields.parse({...json}..remove('required')).required, isFalse);
  });

  test('class-owned refinements apply at every generated boundary', () {
    const window = RefinedWindow(start: 2, end: 1);
    const json = {'start': 2, 'end': 1};
    expect(RefinedWindowSchema.schema.safeEncode(window).isOk, isTrue);
    expect(RefinedWindow.schema.safeEncode(window).isFail, isTrue);
    expect(window.toJson, throwsA(isA<AckException>()));
    expect(window.safeToJson().isFail, isTrue);
    expect(RefinedWindowSchema.safeEncode(window).isFail, isTrue);
    expect(RefinedWindowSchema.safeParse(json).isFail, isTrue);
    expect(RefinedBookingSchema.safeParse({'window': json}).isFail, isTrue);
  });

  test('facade exports describe the class-owned schema', () {
    expect(DescribedWindowSchema.toJsonSchema()['description'], 'A time window');
    expect(DescribedWindowSchema.toSchemaModel().description, 'A time window');
    expect(DescribedWindowSchema.schema.description, isNull);
  });

  test('union branches inherit the base style and honor explicit overrides', () {
    expect(const StyleCat(livesLeft: 9).toJson(), {'kind': 'cat', 'lives_left': 9});
    expect(
      const StyleDog(furColor: 'black').toJson(),
      {'kind': 'StyleDog', 'fur_color': 'black'},
    );
    expect(const StyleBird(wingCount: 2).toJson(), {'kind': 'bird', 'wingCount': 2});
    expect(const StyleFish(finCount: 2).toJson(), {'kind': 'fish', 'FinCount': 2});
  });

  test('constructor defaults can use unqualified class statics', () {
    final model = StaticDefaultsSchema.parse({});
    expect(model.count, 20);
    expect(model.retries, 21);
    expect(model.limit, 20);
    expect(model.toJson(), {'count': 20, 'retries': 21, 'limit': 20});
  });

  test('generated runtime locals do not capture constructor defaults', () {
    final model = UnshadowedDefaultsSchema.parse({'extra': true});
    expect(model.additionalProperties, {'extra': true});
    expect(model.toJson(), {
      'extra': true,
      'count': 20,
      'retries': 21,
      'limit': 22,
    });
  });

  test('discriminator keys can contain literal dollar signs', () {
    const pet = {r'$type': 'cat', 'name': 'Milo'};
    expect(SpecialPetSchema.parse(pet).toJson(), pet);
    const wire = {r'$type': 'a', 'id': 'a1'};
    expect(SpecialWireChoice.parse(wire).toJson(), wire);
  });

  test('stored and nonidentifier discriminators use their wire key', () {
    expect(const StoredCat().toJson(), {'type': 'cat'});
    expect(const AliasCat().toJson(), {'@type': 'cat'});
    const json = {'__typename': 'Branch', 'id': 'x'};
    final model = TypenameChoice.parse(json);
    expect(model.typename, 'Branch');
    expect(model.toJson(), json);
  });

  test('an unconstrained Set rejects duplicate wire values', () {
    expect(UniqueTagsSchema.safeParse({'tags': ['x', 'x']}).isFail, isTrue);
    expect(UniqueTagsSchema.safeParse({'tags': ['x', 'y']}).isOk, isTrue);
    final properties =
        UniqueTagsSchema.toJsonSchema()['properties'] as Map<String, Object?>;
    expect(properties['tags'], containsPair('uniqueItems', true));
  });

  test('passthrough excludes declared wire keys from additional properties', () {
    const json = {
      'first_name': 'Ada',
      'user-id': 7,
      '_nickname': 'A',
      'firstName': 'an extra key',
    };
    final model = WireNames.parse(json);
    expect(model.firstName, 'Ada');
    expect(model.userId, 7);
    expect(model.nickname, 'A');
    expect(model.additionalProperties, {'firstName': 'an extra key'});
    expect(model.toJson(), json);
  });

  test('generated local and parameter names can also be model fields', () {
    const fields = ['other', 'declared', 'value', 'entry', 'model', 'self',
      'item', 'fieldValue', 'key'];
    final json = {
      for (final field in fields) field: field,
      'extra': 'captured',
    };
    final first = ScopedNames.parse(json);
    final second = ScopedNames.parse(json);
    expect(first, second);
    expect(first.hashCode, second.hashCode);
    expect(first.toJson(), json);
    expect(first.copyWith().toJson(), json);
    expect(first.copyWith(declared: 'updated').toJson(), {
      ...json, 'declared': 'updated',
    });
    for (final field in fields) {
      expect(first.toString(), contains('$field: $field'));
    }
  });

  test('dollar signs separate Dart words and round-trip on the wire', () {
    const json = {r'$id': 'a', r'cost$usd': 2};
    final names = DollarNames.parse(json);
    expect(names.id, 'a');
    expect(names.costUsd, 2);
    expect(names.toString(), 'DollarNames(id: a, costUsd: 2)');
    expect(names.toJson(), json);
  });

  test('constructor snapshots Object-valued option maps without validating them', () {
    final option = <String, Object?>{'label': 'Keep', 'value': 'keep'};
    final options = <Object>['skip', option];
    final field = ChoiceField(options: options);
    option['value'] = 'changed';
    options.clear();
    final expected = ChoiceField.parse({
      'options': ['skip', {'label': 'Keep', 'value': 'keep'}],
    });
    expect(field, expected);
    expect(field.hashCode, expected.hashCode);
    expect(field.toJson(), expected.toJson());
    expect(() => field.options!.clear(), throwsUnsupportedError);
    expect(() => (field.options!.last as Map)['value'] = 'changed',
        throwsUnsupportedError);
    expect(ChoiceField(options: [false]).safeToJson().isFail, isTrue);
    expect(ChoiceField(options: [Object()]).safeToJson().isFail, isTrue);
    expect(ChoiceField(options: [<Object?, Object?>{1: 'invalid'}])
        .safeToJson().isFail, isTrue);
  });

  test('direct Object fields and typed collections snapshot nested aliases', () {
    final items = <Object?>['original'];
    final nested = <String, Object?>{'items': items};
    final optional = <Object?>[nested];
    final record = Envelope(
      kind: nested,
      payload: optional,
      items: [nested],
      values: {'key': nested},
      metadata: {'key': nested, 'absent': null},
      labels: const {},
    );
    items.add('changed');
    nested.clear();
    optional.clear();
    const expected = {'items': ['original']};
    expect(record.kind, expected);
    expect(record.payload, [expected]);
    expect(record.items, [expected]);
    expect(record.values, {'key': expected});
    expect(record.metadata, {'key': expected, 'absent': null});
    expect(() => (record.kind as Map).clear(), throwsUnsupportedError);
    expect(() => ((record.kind as Map)['items'] as List).clear(), throwsUnsupportedError);
    expect(() => (record.payload as List).clear(), throwsUnsupportedError);
    expect(() => (record.values['key']! as Map).clear(), throwsUnsupportedError);
    expect(() => (record.metadata['key']! as Map).clear(), throwsUnsupportedError);
  });

  test('Object-valued codecs preserve opaque constructor values', () {
    final value = DateTime.utc(2026, 10, 26);
    final record = OpaqueRecord(value: value);
    expect(record.value, same(value));
    expect(record.toJson(), {'value': value.toIso8601String()});
  });


  test('opaque codec Object collections retain their reified runtime types', () {
    final list = <int>[1, 2];
    final nested = <String, List<int>>{'values': <int>[3, 4]};
    final record = OpaqueCollections(value: list, items: [list], byKey: {'key': list},
        map: nested, nullable: list);
    expect(record.value, same(list));
    expect(record.items.single, same(list));
    expect(record.byKey['key'], same(list));
    expect(record.map, same(nested));
    expect(record.nullable, same(list));
    expect(record.toJson(), {'value': '1,2', 'items': ['1,2'], 'byKey': {'key': '1,2'},
        'map': '3,4', 'nullable': '1,2'});
    final parsed = OpaqueCollections.parse({'value': 'x', 'items': ['x'], 'byKey': {'key': 'x'},
        'map': 'x', 'nullable': 'x'});
    expect(parsed.value, isA<List<int>>());
    expect(parsed.items.single, isA<List<int>>());
    expect(parsed.byKey['key'], isA<List<int>>());
    expect(parsed.map, isA<Map<String, List<int>>>());
    expect(parsed.nullable, isA<List<int>>());
    expect(parsed.copyWith(nullable: null).toJson()['nullable'], isNull);
    expect(parsed.toJson(), record.toJson());
  });

  test('native JSON union maps encode snapshotted nested string lists', () {
    final tags = <String>['a', 'b'];
    final values = <String, Object>{'tags': tags, 'title': 'Review', 'count': 2};
    final record = AnswerRecord(values: values);
    tags.add('changed');
    values.clear();
    final expected = <String, Object>{'tags': ['a', 'b'], 'title': 'Review', 'count': 2};
    expect(record.values, expected);
    expect(record.toJson(), {'values': expected});
    expect(AnswerRecord.parse({'values': expected}).toJson(), {'values': expected});
    expect(() => (record.values!['tags'] as List).clear(), throwsUnsupportedError);
    expect(AnswerRecord(values: {'invalid': false}).safeToJson().isFail, isTrue);
  });

  test('a required native JSON union map field round-trips JSON', () {
    final json = jsonDecode(
      '{"values": {"tags": ["a"], "count": 2, "title": "Review"}}',
    ) as Map<String, Object?>;
    final sheet = AnswerSheet.parse(json);
    final Map<String, Object> values = sheet.values;
    expect(values, json['values']);
    expect(sheet.toJson(), json);
    expect(AnswerSheet.parse(sheet.toJson()), sheet);
    expect(() => (values['tags'] as List).add('b'), throwsUnsupportedError);
    expect(AnswerSheet.safeParse(<String, Object?>{}).isFail, isTrue);
    expect(AnswerSheet.safeParse({'values': null}).isFail, isTrue);
    expect(AnswerSheet.safeParse({'values': {'flag': true}}).isFail, isTrue);
  });

  test('native JSON union fields round-trip JSON like their former wrappers', () {
    final optionsJson = jsonDecode(
      '{"options": ["skip", {"label": "Keep", "value": "keep"}]}',
    ) as Map<String, Object?>;
    final field = ChoiceField.parse(optionsJson);
    final List<Object>? options = field.options;
    expect(options, optionsJson['options']);
    expect(field.toJson(), optionsJson);
    expect(ChoiceField.parse(field.toJson()), field);
    expect(() => (options!.last as Map)['value'] = 'changed', throwsUnsupportedError);
    expect(ChoiceField.parse(<String, Object?>{}).options, isNull);
    expect(ChoiceField.safeParse({'options': <Object>[]}).isFail, isTrue);
    expect(ChoiceField.safeParse({'options': ['']}).isFail, isTrue);
    expect(ChoiceField.safeParse({
      'options': [{'label': 'Keep', 'value': ''}],
    }).isFail, isTrue);

    final answersJson = jsonDecode(
      '{"values": {"tags": ["a"], "count": 2.5, "title": "Review"}}',
    ) as Map<String, Object?>;
    final record = AnswerRecord.parse(answersJson);
    final Map<String, Object>? values = record.values;
    expect(values, answersJson['values']);
    expect(record.toJson(), answersJson);
    expect(() => (values!['tags'] as List).add('b'), throwsUnsupportedError);
    expect(AnswerRecord.parse(<String, Object?>{}).values, isNull);
    expect(AnswerRecord.safeParse({
      ...answersJson,
      'values': {'flag': true},
    }).isFail, isTrue);
    expect(
      (AnswerRecord.schema.toJsonSchema()['properties'] as Map)['values'],
      Ack.preserveBoundary(Ack.map(answerValueSchema)).toJsonSchema(),
    );
  });

  test('preserved boundary metadata agrees with generated runtime fields', () {
    final json = <String, Object?>{
      'copiedValues': {'a': null},
      'configuredValues': {'b': null},
      'clearedValues': {'c': 'present'},
      'items': {'e': ['present']},
      'outer': {'text': null},
      'outerMap': {'d': null},
    };
    final record = BoundaryFlags.parse(json);
    final Map<String, String?> copied = record.copiedValues;
    final Map<String, String?> configured = record.configuredValues;
    final Map<String, String> cleared = record.clearedValues;
    final Map<String, List<String>> items = record.items;
    final Map<String, Object?> outer = record.outer;
    final Map<String, String?> outerMap = record.outerMap;
    expect(copied['a'], isNull);
    expect(configured['b'], isNull);
    expect(cleared['c'], 'present');
    expect(items, {'e': ['present']});
    expect(outer, {'text': null});
    expect(outerMap['d'], isNull);
    expect(record.toJson(), json);
    expect(BoundaryFlags.parse(record.toJson()), record);
    expect(BoundaryFlags.safeParse({...json, 'outer': null}).isFail, isTrue);
    expect(BoundaryFlags.safeParse({...json, 'outerMap': null}).isFail, isTrue);
    expect(BoundaryFlags.safeParse({...json, 'clearedValues': {'c': null}}).isFail, isTrue);
    expect(() => record.copiedValues['a'] = 'changed', throwsUnsupportedError);
  });

  test('preserved boundary aliases clear only their outer nullable type', () {
    final json = <String, Object?>{
      'profile': {'name': 'present'},
      'values': {'a': null},
      'groups': [{'b': null}],
      'byName': {'first': {'c': null}},
    };
    final record = BoundaryAliases.parse(json);
    final Map<String, Object?> profile = record.profile;
    final Map<String, String?> values = record.values;
    final List<Map<String, String?>> groups = record.groups;
    final Map<String, Map<String, String?>> byName = record.byName;
    expect(profile, {'name': 'present'});
    expect(values['a'], isNull);
    expect(groups.single['b'], isNull);
    expect(byName['first']!['c'], isNull);
    expect(record.toJson(), json);
    expect(BoundaryAliases.parse(record.toJson()), record);
    expect(BoundaryAliases.safeParse({...json, 'profile': null}).isFail, isTrue);
    expect(BoundaryAliases.safeParse({...json, 'values': null}).isFail, isTrue);
    expect(BoundaryAliases.safeParse({...json, 'groups': [null]}).isFail, isTrue);
    expect(BoundaryAliases.safeParse({...json, 'byName': {'first': null}}).isFail, isTrue);
  });

  test('preserved native codecs keep JSON boundary types and validation', () {
    final json = <String, Object?>{
      'day': {'a': '2026-10-26'},
      'instant': {'a': '2026-10-26T12:00:00Z'},
      'url': {'a': 'https://example.invalid/review'},
      'milliseconds': {'a': 1500},
      'status': {'a': 'active'},
      'boxed': {'a': '2026-10-26T12:00:00Z'},
      'later': {'a': 7},
      'ratio': {'a': 0.5},
      'payload': {
        'createdAt': '2026-10-26T12:00:00Z',
        'statuses': ['active'],
      },
    };
    final record = NativeBoundary.parse(json);
    final Map<String, String> instant = record.instant;
    final Map<String, String> status = record.status;
    final Map<String, num> milliseconds = record.milliseconds;
    final Map<String, num> later = record.later;
    final Map<String, num> ratio = record.ratio;
    expect(instant, json['instant']);
    expect(status, {'a': 'active'});
    expect(milliseconds, {'a': 1500});
    expect(later, {'a': 7});
    expect(ratio, {'a': 0.5});
    expect(record.toJson(), json);
    expect(record.copyWith(milliseconds: {'a': 2500}).toJson(), {
      ...json,
      'milliseconds': {'a': 2500},
    });
    expect(NativeBoundary.safeParse({...json, 'instant': {'a': 'bad'}}).isFail, isTrue);
    expect(NativeBoundary.safeParse({...json, 'status': {'a': 'unknown'}}).isFail, isTrue);
    expect(NativeBoundary.safeParse({...json, 'milliseconds': {'a': 1.5}}).isFail, isTrue);
    expect(NativeBoundary.safeParse({...json, 'boxed': {'a': 'bad'}}).isFail, isTrue);
    final otherNumbers = <String, Object?>{
      ...json,
      'milliseconds': {'a': 1500.0},
      'later': {'a': 7.0},
      'ratio': {'a': 1},
    };
    expect(NativeBoundary.parse(otherNumbers).toJson(), otherNumbers);
  });

  test('contextual discriminator and capture members retain their wire shape', () {
    final unionJson = <String, Object?>{'required': 'yes', 'answer': 'done'};
    final union = KeywordUnion.parse(unionJson);
    expect(union.required, 'yes');
    expect(union.toJson(), unionJson);

    final capture = KeywordCaptureSchema.parse({'extra': 1});
    expect(capture.required, {'extra': 1});
    expect(capture.toJson(), {'extra': 1});
  });

  test('models expose their model schema as a static shorthand', () {
    final AckSchema<Map<String, Object?>, Node> schema = Node.schema;
    expect(identical(Node.schema, schema), isTrue);
    expect(Node.schema, Node.$ack.modelSchema);
    expect(Node.schema.hashCode, Node.$ack.modelSchema.hashCode);

    final nodes = Ack.list(Node.schema).parse([
      {'label': 'a'},
      {'label': 'b'},
    ])!;
    expect(nodes, [Node(label: 'a'), Node(label: 'b')]);
    expect(Ack.list(Node.schema).encode(nodes), [
      {'label': 'a'},
      {'label': 'b'},
    ]);

    final AckSchema<String, MemberType> member = MemberType.schema;
    expect(member, MemberType.$ack.modelSchema);
    expect(member.parse('admin'), MemberType('admin'));

    expect(Pet.schema, Pet.$ack.modelSchema);
    expect(Pet.schema.parse({'kind': 'cat', 'lives': 9}), isA<Cat>());
    expect(Cat.schema, Cat.$ack.modelSchema);
    expect(Shape.schema.parse({'type': 'circle', 'radius': 1}), isA<Circle>());
    expect(Circle.schema, Circle.$ack.modelSchema);
  });

  test('colliding models keep their members and the adapter schema', () {
    final document = Document.$ack.modelSchema.parse({'schema': 'v1'})!;
    expect(document.schema, 'v1');

    final rule = Shape.schema.parse({'type': 'rule', 'schema': 'v2'});
    expect(rule, isA<Rule>());
    expect((rule as Rule).schema, 'v2');
    expect(Rule.$ack.modelSchema.encode(rule), {'type': 'rule', 'schema': 'v2'});

    final settings = Settings.$ack.modelSchema.parse({'theme': 'dark'})!;
    expect(settings.theme, 'dark');
    // The adapter still reads the top-level `schema` declaration.
    expect(Settings.$ack.schema, same(schema));

    final revision = Revision.$ack.modelSchema.parse({
      'schema': 'draft',
      'body': 'text',
    })!;
    expect(revision, isA<Draft>());
    expect(revision.schema, 'draft');
    expect(Draft.$ack.modelSchema.encode(revision as Draft), {
      'schema': 'draft',
      'body': 'text',
    });
  });

  test('schema-first adapter exposes a model-valued schema', () {
    final schema = Node.$ack.modelSchema;
    final node = schema.parse({'label': 'root'})!;

    expect(node, isA<Node>());
    expect(schema.encode(node), {'label': 'root'});
    expect(schema.safeParse({'label': 42}).isFail, isTrue);
  });

  test('recursion and imported model references round-trip', () {
    final node = Node.parse({
      'label': 'root',
      'children': [
        {'label': 'leaf'},
      ],
    });
    expect(node.children!.single, isA<Node>());
    expect(node.toJson(), {
      'label': 'root',
      'children': [
        {'label': 'leaf'},
      ],
    });
    expect(() => node.children!.add(Node(label: 'other')), throwsUnsupportedError);

    final author = Author.parse({
      'books': [
        {'title': 'Ack'},
      ],
    });
    expect(author.books.single, isA<Book>());
    expect(author.books.single.author, isNull);

    final person = Person.parse({
      'home': {'city': 'New York'},
      'label': null,
      'history': [
        {'city': 'Amsterdam'},
      ],
    });
    expect(person.home.city, 'New York');
    expect(person.history.single.city, 'Amsterdam');
    expect(person.note, isNull);
    expect(person.label, isNull);
    expect(person.toJson()['label'], isNull);
    expect(person.toJson().containsKey('note'), isFalse);
  });

  test('generated list fields use deep equality, hashing, and copyWith', () {
    final left = Node.parse({
      'label': 'root',
      'children': [
        {'label': 'leaf'},
      ],
    });
    final right = Node.parse({
      'label': 'root',
      'children': [
        {'label': 'leaf'},
      ],
    });

    expect(left, right);
    expect(left.hashCode, right.hashCode);
    expect(left.copyWith(), left);
    expect(left.copyWith(label: 'changed'), isNot(left));
  });

  test('field semantics, codecs, and recursive immutability hold', () {
    final extras = Extras.parse({
      'name': 'Ada',
      'maybe': null,
      'nickname': 'Countess',
      'numbers': [
        [1, 2],
      ],
      'box': ['a', 'b'],
      'dynamic': {
        'items': [1, 2],
      },
    });
    expect(extras.role, 'member');
    expect(extras.copyWith().nickname, 'Countess');
    expect(extras.copyWith(nickname: null).nickname, isNull);
    expect(extras.box.values, ['a', 'b']);
    expect(() => extras.numbers.single.add(3), throwsUnsupportedError);
    final dynamic = extras.additionalProperties['dynamic']! as Map;
    expect(() => (dynamic['items']! as List).add(3), throwsUnsupportedError);

    final constructed = Extras(
      name: 'declared',
      maybe: null,
      role: 'member',
      numbers: const [
        [1],
      ],
      box: const Box(['x']),
      additionalProperties: const {
        'name': 'extra',
        'nickname': 'injected',
        'maybe': 'spoofed',
      },
    );
    expect(constructed.additionalProperties, {
      'name': 'extra',
      'nickname': 'injected',
      'maybe': 'spoofed',
    });
    expect(constructed.toJson()['name'], 'declared');
    expect(constructed.toJson().containsKey('nickname'), isFalse);
    expect(constructed.toJson()['maybe'], isNull);
    expect(constructed.toJson().containsKey('maybe'), isTrue);
  });

  final envelopeJson = <String, Object?>{
    'kind': 'event',
    'payload': {
      'nested': [null, 1],
    },
    'items': [
      1,
      {'a': true},
    ],
    'values': {'a': 1},
    'metadata': {'trace': null},
    'labels': {'env': 'prod'},
  };

  for (final invalid in <Map<String, Object?>>[
    {'payload': DateTime(2026)},
    {'kind': null},
    {
      'values': {'a': null},
    },
    {
      'labels': {'env': 1},
    },
  ]) {
    test('Envelope rejects invalid field values: $invalid', () {
      expect(Envelope.safeParse({...envelopeJson, ...invalid}).isFail, isTrue);
    });
  }

  test('Ack.any and Ack.map fields hold immutable JSON values', () {
    final envelope = Envelope.parse(envelopeJson);
    expect(envelope.payload, {
      'nested': [null, 1],
    });
    expect(envelope.metadata, {'trace': null});
    expect(envelope.loose, isNull);
    expect(envelope.toJson(), envelopeJson);
    expect(Envelope.parse(envelopeJson), envelope);
    expect(Envelope.parse(envelopeJson).hashCode, envelope.hashCode);
    expect(
      Envelope.parse({...envelopeJson, 'payload': null}).payload,
      isNull,
    );

    expect(() => (envelope.payload! as Map)['x'] = 1, throwsUnsupportedError);
    expect(() => envelope.metadata['x'] = 1, throwsUnsupportedError);
    expect(() => (envelope.items.last as Map)['x'] = 1, throwsUnsupportedError);

    final constructed = Envelope(
      kind: {
        'a': [1],
      },
      items: const [],
      values: const {},
      metadata: const {},
      labels: const {},
    );
    expect(Envelope.parse(constructed.toJson()), constructed);
    expect(constructed.copyWith(payload: 'x').payload, 'x');
    expect(constructed.copyWith(payload: 'x').copyWith(payload: null).payload,
        isNull);
  });

  test('map values follow nullable variables and nullable collections', () {
    final json = <String, Object?>{
      'byKey': {'a': 'x', 'b': null},
      'groups': {
        'g': ['x'],
        'none': null,
      },
    };

    final labels = Labels.parse(json);

    expect(labels.byKey, {'a': 'x', 'b': null});
    expect(labels.groups['none'], isNull);
    expect(labels.toJson(), json);
  });

  test('aliases and wrapper boundaries preserve field flags', () {
    final json = <String, Object?>{
      'nickname': null,
      'forced': 'present',
      'notNull': 'present',
      'wrapped': null,
      'labels': {'a': 'x'},
    };
    final value = FlagAliases.parse(json);
    expect(value.name, isNull);
    expect(value.nickname, isNull);
    expect(value.role, 'member');
    expect(value.codec, 'member');
    expect(value.wrapped, 'member');
    expect(value.toJson(), {
      ...json,
      'role': 'member',
      'codec': 'member',
      'wrapped': 'member',
    });
    expect(FlagAliases.parse(value.toJson()), value);
    expect(FlagAliases.safeParse({...json, 'role': null}).isFail, isTrue);
    expect(value.copyWith(wrapped: null).toJson()['wrapped'], 'member');
    expect(FlagAliases.safeParse({...json, 'notNull': null}).isFail, isTrue);
    expect(FlagAliases.safeParse({...json, 'labels': {'a': null}}).isFail, isTrue);
    expect(ResetNullable.parse('value').value, 'value');
    expect(ResetNullable.safeParse(null).isFail, isTrue);
  });

  test('strict and passthrough override object policy through aliases', () {
    expect(StrictPolicy.safeParse({'name': 'Ada', 'extra': 1}).isFail, isTrue);
    final open = OpenPolicy.parse({'name': 'Ada', 'extra': 1});
    expect(open.additionalProperties, {'extra': 1});
    expect(open.toJson(), {'name': 'Ada', 'extra': 1});
  });

  test('union discriminators cannot be spoofed through extras', () {
    final dog = Dog(
      friendly: true,
      additionalProperties: const {'kind': 'cat', 'lives': 9},
    );
    expect(dog.additionalProperties['kind'], 'cat');
    expect(dog.toJson(), {'lives': 9, 'kind': 'dog', 'friendly': true});
  });

  test('list roots narrow validated map entries and wrap nested models', () {
    final json = [{'role': 'admin'}];
    final labels = GroupedLabels.parse(json);
    final List<Map<String, String>> values = labels.value;
    expect(values, json);
    expect(labels.toJson(), json);
    expect(() => values.single['role'] = 'guest', throwsUnsupportedError);
    expect(GroupedLabels.safeParse([{'role': null}]).isFail, isTrue);

    final wire = WireLabels.parse(json);
    final List<Map<String, String>> wireValues = wire.value;
    expect(wireValues, json);
    expect(wire.toJson(), json);

    final members = GroupedMembers.parse(json);
    final List<Map<String, MemberType>> groups = members.value;
    expect(groups.single['role']!.value, 'admin');
    expect(members.toJson(), json);
  });

  test('list/map/list models keep nullable entries and reject null items', () {
    final json = [{'team': ['admin'], 'vacant': null}];
    final model = Buckets.parse(json);
    final List<Map<String, List<MemberType>?>> buckets = model.value;
    expect(buckets.single['team']!.single.value, 'admin');
    expect(buckets.single['vacant'], isNull);
    expect(model.toJson(), json);
    expect(() => buckets.single['team']!.clear(), throwsUnsupportedError);
    expect(Buckets.safeParse([{'team': [null]}]).isFail, isTrue);
  });

  test('broad schema aliases retain precise model fields', () {
    final json = [{'role': 'admin'}];
    final model = WideTags.parse(json);
    final List<Map<String, String>> tags = model.value;
    expect(tags, json);
    expect(model.toJson(), json);
    expect(WideTags.safeParse([{'role': 1}]).isFail, isTrue);
    final String label = WideLabel.parse('admin').value;
    expect(label, 'admin');
  });

  test('enum models preserve concrete values even with a broad schema', () {
    final explicit = StatusValue.parse('active');
    final WireStatus value = explicit.value;
    expect(value, WireStatus.active);
    expect(explicit.toJson(), 'active');
    final wire = {
      'status': 'active',
      'explicit': 'archived',
      'byKey': {'a': 'archived'},
      'mixed': 'pending',
    };
    final group = StatusGroup.parse(wire);
    final WireStatus status = group.status;
    expect(status, WireStatus.active);
    final WireStatus archived = group.explicit;
    expect(archived, WireStatus.archived);
    final Map<String, WireStatus> statuses = group.byKey;
    expect(statuses['a'], WireStatus.archived);
    expect(group.mixed, OtherStatus.pending);
    expect(group.copyWith(mixed: WireStatus.active).mixed, WireStatus.active);
    expect(group.toJson(), wire);
  });

  test('unions and exact value-root names round-trip', () {
    final pet = Pet.parse({'kind': 'cat', 'lives': 9});
    expect(pet, isA<Cat>());
    expect(pet.toJson(), {'kind': 'cat', 'lives': 9});

    final kitten = Pet.parse({'kind': 'kitten', 'lives': 9});
    expect(kitten, isA<Kitten>());
    expect(kitten.toJson(), {'kind': 'kitten', 'lives': 9});

    final member = MemberType.parse('admin');
    expect(member.value, 'admin');
    expect(member.toJson(), 'admin');

    final user = UserRecord.parse({'name': 'Ada'});
    expect(user.value.name, 'Ada');
    expect(user.toJson(), {'name': 'Ada'});

    expect(Empty.parse({}).toJson(), isEmpty);
    final scores = Scores.parse([1, 2]);
    expect(scores.value, [1, 2]);
    expect(scores.toJson(), [1, 2]);
    expect(() => scores.value.add(3), throwsUnsupportedError);

    Counted.decodes = 0;
    Counted.encodes = 0;
    final counted = CountedModel.parse({
      'item': 'a',
      'items': ['b', 'c'],
    });
    expect(Counted.decodes, 3);
    expect(counted.item.value, 'a');
    expect(counted.items.map((item) => item.value), ['b', 'c']);
    expect(counted.toJson(), {
      'item': 'a',
      'items': ['b', 'c'],
    });
    expect(Counted.encodes, 3);
    expect(Counted.decodes, 3);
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

      final generated = {
        for (final file
            in temporary
                .listSync(recursive: true)
                .whereType<File>()
                .where((file) => file.path.endsWith('.g.dart')))
          p.relative(file.path, from: temporary.path): file.readAsStringSync(),
      };
      expect(generated.keys, contains('lib/models.g.dart'));
      expect(
        generated['lib/models.g.dart'],
        contains('static Extras _fromAckRuntime'),
      );
      expect(
        generated['lib/models.g.dart'],
        contains('Map<String, Object?> _toAckRuntime()'),
      );

      _expectSuccess(
        await _run(temporary, ['analyze', '--fatal-infos']),
        'dart analyze --fatal-infos',
      );
      await _expectConsumerSafeParts(temporary, generated);
      await _expectCopyWithRejects(temporary, '''
import 'models.dart';

Extras misuse(Extras extras) => extras.copyWith(nickname: const Object());
''');
      _expectSuccess(await _run(temporary, ['test']), 'dart test');
      _expectSuccess(
        await _run(temporary, ['run', 'build_runner', 'build']),
        'second build_runner build',
      );
      final rebuilt = {
        for (final file
            in temporary
                .listSync(recursive: true)
                .whereType<File>()
                .where((file) => file.path.endsWith('.g.dart')))
          p.relative(file.path, from: temporary.path): file.readAsStringSync(),
      };
      expect(rebuilt, generated);

      File(p.join(temporary.path, 'lib', 'missing_annotation.dart'))
          .writeAsStringSync('''
import 'package:ack/ack.dart';

part 'missing_annotation.g.dart';

final branchSchema = Ack.object({'name': Ack.string()});

@Schemable()
final unionSchema = Ack.discriminated(
  discriminatorKey: 'kind',
  schemas: {'branch': branchSchema},
);
''');
      final rejected = await _run(temporary, ['run', 'build_runner', 'build']);
      final diagnostics = '${rejected.stdout}\n${rejected.stderr}';
      expect(rejected.exitCode, isNot(0), reason: diagnostics);
      expect(diagnostics, contains('unionSchema.branch'));
      expect(diagnostics, contains('annotated with @Schemable()'));
    } finally {
      temporary.deleteSync(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}

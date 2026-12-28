// A generation error states its remedy in the text that the build prints.
import 'package:ack_generator/src/builder.dart';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:test/test.dart';

import '../test_utils/isolate_sources.dart';

/// The error that building [source] logs, as the build prints it.
Future<String> _error(String source) async {
  final readerWriter = await createTestReaderWriter();
  final errors = <String>[];
  await testBuilder(
    ackModelBuilder(BuilderOptions.empty),
    {'test_pkg|lib/model.dart': source},
    generateFor: const {'test_pkg|lib/model.dart'},
    readerWriter: readerWriter,
    outputs: const {},
    onLog: (log) {
      if (log.level.name == 'SEVERE') errors.add(log.message);
    },
  );
  return errors.single;
}

const _imports = '''
import 'package:ack/ack.dart';
import 'package:ack/annotations.dart';
import 'package:json_annotation/json_annotation.dart';
''';

const _head =
    '''
$_imports
part 'model.g.dart';
''';

/// Sources that fail to generate, with the message and remedy they print.
const _failures = <String, (String, String)>{
  'a nullable root': (
    '''
$_head
@Schemable()
final draftSchema = Ack.object({'title': Ack.string()}).nullable();
''',
    'draftSchema is a nullable root. Generated Ack models are non-nullable. '
        'Remove .nullable() from the annotated root schema.',
  ),
  'an inline object field': (
    '''
$_head
@Schemable()
final customerSchema = Ack.object({
  'address': Ack.object({'city': Ack.string()}),
});
''',
    'customerSchema.address uses an anonymous inline Ack.object(...). '
        'Extract it to a named @Schemable schema declaration.',
  ),
  'a branch with two discriminator values': (
    '''
$_head
@Schemable()
final catSchema = Ack.object({});
@Schemable()
final petSchema = Ack.discriminated(
  discriminatorKey: 'kind', schemas: {'cat': catSchema, 'kitten': catSchema},
);
''',
    'petSchema.kitten reuses catSchema from petSchema.cat. '
        'Each generated branch has one discriminator value. '
        'Use a separate @Schemable declaration for each value.',
  ),
  'a nullable list item': (
    '''
$_head
@Schemable()
final tagsSchema = Ack.list(Ack.string().nullable());
''',
    'tagsSchema[] uses nullable collection elements '
        '(Ack.string().nullable()). '
        'Ack.list does not support nullable item schemas. '
        'Remove .nullable() from the item schema. Make the list itself '
        'nullable with Ack.list(item).nullable() when needed.',
  ),
  'an Ack.map() root': (
    '''
$_head
@Schemable()
final scoresSchema = Ack.map(Ack.integer());
''',
    'scoresSchema uses an Ack.map() root. Generated models need an object or '
        'value root. Use Ack.map(...) as a field of an Ack.object(...) model.',
  ),
  'a map with a non-string key': (
    '''
$_head
@Schemable()
final valuesSchema = Ack.string().codec<Map<int, String>>(
  decode: (value) => {1: value},
  encode: (value) => value.values.single,
);
''',
    'Generated Ack models support only Map<String, T> runtime types; '
        'received Map<int, String>. Use a string-keyed map or codec the value to '
        'a supported runtime type before generating the model.',
  ),
  'a schema without the part directive': (
    '''
$_imports
@Schemable()
final userSchema = Ack.string();
''',
    "Ack model generation requires `part 'model.g.dart';` in this library. "
        "Add `part 'model.g.dart';` next to the library's directives.",
  ),
  'a schema without the Ack model imports': (
    '''
import 'package:ack/ack.dart' show Ack;
import 'package:ack/annotations.dart';

part 'model.g.dart';

@Schemable()
final userSchema = Ack.object({'name': Ack.string()});
''',
    'deepEquals, and deepHashCode imports in this library. '
        'Import package:ack/ack.dart, directly or through a barrel, and '
        'ensure AckModelAdapter, SchemaResult, deepEquals, and deepHashCode '
        'are exposed.',
  ),
  'a class without the Ack imports': (
    r'''
import 'package:ack/annotations.dart';

part 'model.g.dart';

@Schemable()
final class User with _$UserAck {
  const User({required this.name});

  final String name;
}
''',
    'and deepHashCode imports in this library. '
        'Import package:ack/ack.dart, directly or through a barrel.',
  ),
  'a private class': (
    '''
$_head
@Schemable()
final class _User {
  const _User({required this.name});

  final String name;
}
''',
    '@Schemable requires a public class; received "_User". '
        'Annotate a public class.',
  ),
  'a class that is also @JsonSerializable': (
    '''
$_head
@Schemable()
@JsonSerializable()
final class User with _\$UserAck {
  const User({required this.name});

  final String name;
}
''',
    r'User cannot use @Schemable and @JsonSerializable together because '
        r'both generate the same _$User JSON helpers. '
        'Remove @JsonSerializable; @Schemable owns JSON generation.',
  ),
  'a class with a mutable field': (
    '''
$_head
@Schemable()
final class User with _\$UserAck {
  User({required this.name});

  String name;
}
''',
    'User.name must be final because @Schemable generates immutable value '
        'semantics. Declare the stored field as final.',
  ),
  'a class that is not final': (
    '''
$_head
@Schemable()
class User with _\$UserAck {
  const User({required this.name});

  final String name;
}
''',
    'User must be declared as a final class because @Schemable generates '
        'immutable value semantics. Add the final class modifier.',
  ),
  'a class without its generated mixin': (
    '''
$_head
@Schemable()
final class User {
  const User({required this.name});

  final String name;
}
''',
    r'User must apply mixin _$UserAck. Add `with _$UserAck` to User.',
  ),
};

/// Field expressions that the generator cannot read a schema from.
const _unreadableFields = <String, (String, String)>{
  'a function call': ('make()', 'noteSchema.title'),
  'a conditional': (
    'narrow ? Ack.string().nullable() : Ack.string()',
    'noteSchema.title',
  ),
  'a cascade': ('Ack.string()..toString()', 'noteSchema.title'),
  'an as cast': ('(Ack.string() as StringSchema)', 'noteSchema.title'),
  'a static member not named schema': ('Shared.text', 'noteSchema.title'),
  'an alias initialised by a call': ('alias', 'noteSchema.title(→ alias)'),
};

void main() {
  group('prints the remedy after the message for', () {
    for (final MapEntry(key: name, value: (source, text))
        in _failures.entries) {
      test(name, () async {
        expect(await _error(source), contains(text));
      });
    }
  });

  group('explains an unresolvable dynamic schema factory for', () {
    for (final MapEntry(key: name, value: (field, path))
        in _unreadableFields.entries) {
      test(name, () async {
        final error = await _error('''
$_head
const narrow = bool.fromEnvironment('NARROW');
StringSchema make() => Ack.string();
final alias = make();

abstract final class Shared {
  static final text = Ack.string();
}

@Schemable()
final noteSchema = Ack.object({'title': $field});
''');
        expect(
          error,
          contains(
            '$path uses an unresolvable dynamic schema factory. The generator '
            'reads a schema from an Ack.* call chain, from a top-level '
            'variable or getter that holds one, or from a static `schema` '
            'member, and not from another expression such as a function call, '
            'a conditional, a cascade or a cast. Write the Ack.* call chain '
            'in its place, or move it to a top-level variable or getter and '
            'refer to that.',
          ),
        );
      });
    }
  });

  test('keeps the message for an unsupported Ack factory root', () async {
    final error = await _error('''
$_head
@Schemable()
final payloadSchema = Ack.any();
''');
    expect(
      error,
      contains(
        'payloadSchema uses unsupported Ack.any(); it cannot provide a static '
        'model shape.',
      ),
    );
  });
}

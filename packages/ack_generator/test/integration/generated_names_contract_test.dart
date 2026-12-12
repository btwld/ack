import 'package:ack_generator/src/builder.dart';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:test/test.dart';

import '../test_utils/isolate_sources.dart';

Future<void> _expectFailure(String source, List<String> messages) async {
  final readerWriter = await createTestReaderWriter();
  final errors = <String>[];
  await testBuilder(
    ackModelBuilder(BuilderOptions.empty),
    {'test_pkg|lib/models.dart': source},
    generateFor: const {'test_pkg|lib/models.dart'},
    readerWriter: readerWriter,
    outputs: const {},
    onLog: (log) {
      if (log.level.name == 'SEVERE') errors.add(log.message);
    },
  );
  for (final message in messages) {
    expect(errors, contains(contains(message)));
  }
}

Future<void> _expectOutput(String source, List<String> snippets) async {
  await testBuilder(
    ackModelBuilder(BuilderOptions.empty),
    {'test_pkg|lib/models.dart': source},
    readerWriter: await createTestReaderWriter(),
    outputs: {
      'test_pkg|lib/models.g.dart': decodedMatches(
        allOf(snippets.map(contains).toList()),
      ),
    },
  );
}

const _head = '''
import 'package:ack/ack.dart';
part 'models.g.dart';
''';

void main() {
  for (final name in [
    'override',
    'identical',
    'bool',
    'int',
    'double',
    'num',
    'deepEquals',
    'deepHashCode',
    'deepUnmodifiableCopy',
    'deepUnmodifiableJsonMap',
  ]) {
    test('rejects keys that shadow the generated reference $name', () async {
      await _expectFailure(
        '''
$_head
@Schemable()
final userSchema = Ack.object({'$name': Ack.integer()});
''',
        ['userSchema.$name', 'shadows', '"$name"'],
      );
    });
  }

  test('rejects a field that shadows the adapter schema', () async {
    await _expectFailure(
      '''
$_head
@Schemable()
final userSchema = Ack.object({'userSchema': Ack.string()});
''',
      ['userSchema.userSchema', 'shadows', '"userSchema"'],
    );
  });

  test('rejects a discriminator that shadows a generated reference', () async {
    await _expectFailure(
      '''
$_head
@Schemable()
final catSchema = Ack.object({});
@Schemable()
final petSchema = Ack.discriminated(
  discriminatorKey: 'identical', schemas: {'cat': catSchema},
);
''',
      ['petSchema.identical', 'shadows', '"identical"'],
    );
  });

  for (final name in [r'$TitleCopyWith', r'_$TitleCopyWith']) {
    test('rejects value-model helper collision $name', () async {
      await _expectFailure(
        '''
$_head
@Schemable()
final titleSchema = Ack.string();
final class $name {}
''',
        ['Generated helper "$name"', 'conflicts'],
      );
    });
  }

  for (final model in ['User', 'Renamed']) {
    test('normalizes wire keys spelled like generated class $model', () async {
      await _expectOutput(
        '''
$_head
@Schemable(name: '$model')
final userSchema = Ack.object({'$model': Ack.string()});
''',
        [
          'final String ${model.toLowerCase()};',
          "'$model': this.${model.toLowerCase()}",
        ],
      );
    });
  }

  test('keeps a normalized field when its schema is aliased', () async {
    await _expectOutput(
      '''
$_head
@Schemable()
final originalSchema = Ack.object({'Alias': Ack.string()});
@Schemable()
final aliasSchema = originalSchema;
''',
      ['final class Alias', 'final String alias;', "'Alias': this.alias"],
    );
  });

  for (final alias in [
    'final openSchema = baseSchema.passthrough();',
    'final openSchema = baseSchema.copyWith(additionalProperties: true);',
    'ObjectSchema get openSchema => baseSchema.passthrough();',
    '''final middleSchema = baseSchema;
@Schemable()
final openSchema = middleSchema.passthrough();''',
  ]) {
    test('rejects inherited capture-member collisions: $alias', () async {
      await _expectFailure(
        '''
$_head
@Schemable()
final baseSchema = Ack.object({'additionalProperties': Ack.string()});
@Schemable()
$alias
''',
        ['openSchema.additionalProperties', 'additional-properties member'],
      );
    });
  }

  for (final overrides in [
    '.passthrough().strict()',
    '.copyWith(additionalProperties: true).copyWith(additionalProperties: false)',
  ]) {
    test('permits inherited additionalProperties after $overrides', () async {
      final readerWriter = await createTestReaderWriter();
      await testBuilder(
        ackModelBuilder(BuilderOptions.empty),
        {
          'test_pkg|lib/models.dart':
              '''
$_head
@Schemable()
final baseSchema = Ack.object({'additionalProperties': Ack.string()});
@Schemable()
final aliasSchema = baseSchema$overrides;
''',
        },
        readerWriter: readerWriter,
        outputs: {
          'test_pkg|lib/models.g.dart': decodedMatches(
            allOf(
              contains('class Alias'),
              contains('final String additionalProperties;'),
              isNot(contains('Map<String, Object?> additionalProperties')),
            ),
          ),
        },
      );
    });
  }

  for (final discriminator in ['Pet', 'Cat']) {
    test(
      'normalizes wire discriminator spelled like class $discriminator',
      () async {
        await _expectOutput(
          '''
$_head
@Schemable()
final catSchema = Ack.object({});
@Schemable()
final petSchema = Ack.discriminated(
  discriminatorKey: '$discriminator', schemas: {'cat': catSchema},
);
''',
          [
            'String get ${discriminator.toLowerCase()}',
            "value['$discriminator']",
          ],
        );
      },
    );
  }

  test(
    'rejects duplicate discriminator values before replacing a branch',
    () async {
      await _expectFailure(
        '''
$_head
@Schemable()
final catSchema = Ack.object({});
@Schemable()
final dogSchema = Ack.object({});
@Schemable()
final petSchema = Ack.discriminated(
  discriminatorKey: 'kind', schemas: {'cat': catSchema, 'cat': dogSchema},
);
''',
        ['petSchema.cat', 'duplicate discriminator value'],
      );
    },
  );

  test(
    'rejects two discriminator values for the same generated branch',
    () async {
      await _expectFailure(
        '''
$_head
@Schemable()
final catSchema = Ack.object({});
@Schemable()
final petSchema = Ack.discriminated(
  discriminatorKey: 'kind', schemas: {'cat': catSchema, 'kitten': catSchema},
);
''',
        ['petSchema.kitten', 'reuses catSchema', 'petSchema.cat'],
      );
    },
  );

  test(
    'rejects duplicate fields before generating duplicate members',
    () async {
      await _expectFailure(
        '''
$_head
@Schemable()
final userSchema = Ack.object({'name': Ack.string(), 'name': Ack.integer()});
''',
        ['userSchema.name', 'duplicate'],
      );
    },
  );
}

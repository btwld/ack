import 'package:test/test.dart';

import 'schema_resolution_support.dart';

void main() {
  test('a field resolves to the static schema of its type', () async {
    await expectOutput(
      r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({
    required this.header,
    this.footer,
    required this.token,
    required this.widget,
  });

  final Slot header;
  final Slot? footer;
  final Token token;
  final WidgetId widget;
}
''',
      allOf(
        containsCode('Slot.schema'),
        containsCode('Token.schema'),
        containsCode('WidgetId.schema'),
      ),
    );
  });

  test('a type-owned schema resolves per collection item', () async {
    await expectOutput(
      r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({
    required this.children,
    required this.unique,
    required this.byName,
  });

  final List<Slot> children;
  final Set<WidgetId> unique;
  final Map<String, Slot> byName;
}
''',
      allOf(
        containsCode(
          "'children': Ack.list(AckSchema.forGeneratedField(Slot.schema)),",
        ),
        containsCode(
          "'unique': Ack.list(AckSchema.forGeneratedField(WidgetId.schema)).unique().codec<Set<WidgetId>>(",
        ),
        containsCode(
          "'byName': Ack.map(AckSchema.forGeneratedField(Slot.schema)),",
        ),
      ),
    );
  });

  test(
    'a generic type resolves through a static generic schema method',
    () async {
      await expectOutput(
        r'''
@Schemable()
final class Menu with _$MenuAck {
  const Menu({required this.open, required this.history});

  final Command<CompletionAction> open;
  final List<Command<CompletionAction>> history;
}
''',
        allOf(
          containsCode('Command.schema<CompletionAction>()'),
          containsCode(
            "'history': Ack.list(AckSchema.forGeneratedField(Command.schema<CompletionAction>())),",
          ),
        ),
      );
    },
  );

  test('void, Object? and Null pass through as type arguments', () async {
    await expectOutput(
      r'''
@Schemable()
final class Panel with _$PanelAck {
  const Panel({
    required this.openAll,
    required this.anything,
    required this.nothing,
    required this.complete,
  });

  final Trigger<void> openAll;
  final Trigger<Object?> anything;
  final Trigger<Null> nothing;
  final Trigger<CompletionAction> complete;
}
''',
      allOf(
        containsCode('Trigger.schema<void>()'),
        containsCode('Trigger.schema<Object?>()'),
        containsCode('Trigger.schema<Null>()'),
        containsCode('Trigger.schema<CompletionAction>()'),
        contains('Trigger<void>? openAll'),
      ),
    );
  });

  test('a prefixed type keeps its prefix', () async {
    await expectOutput(
      r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({required this.header});

  final types.Slot header;
}
''',
      containsCode('types.Slot.schema'),
      head: '''
import 'package:ack/ack.dart';
import 'types.dart' as types;

part 'model.g.dart';
''',
    );
  });

  test('a static schema with another runtime type is rejected', () async {
    final errors = await generationErrors(
      r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({required this.header});

  final Label header;
}
''',
      types: '''
import 'package:ack/ack.dart';

final class Label {
  const Label(this.text);
  final String text;

  static final schema = Ack.string();
}
''',
    );

    expect(
      errors,
      contains(
        contains(
          'Section.header resolves to Label.schema, which produces String, '
          'but the field type is Label.',
        ),
      ),
    );
  });

  test('a generic type with a static schema field is rejected', () async {
    final errors = await generationErrors(
      r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({required this.box});

  final Box<String> box;
}
''',
      types: '''
import 'package:ack/ack.dart';

final class Box<T extends Object> {
  const Box(this.value);
  final T value;

  static final schema = Ack.any().codec<Box<Object>>(
    decode: Box.new,
    encode: (box) => box.value,
  );
}
''',
    );

    expect(
      errors,
      contains(
        contains(
          'Section.box resolves to Box.schema, which produces Box<Object>, '
          'but the field type is Box<String>. A generic type declares '
          'static AckSchema<..., Box<T>> schema<T>() instead.',
        ),
      ),
    );
  });

  test('a generic schema method receives the type argument schemas', () async {
    await expectOutput(
      r'''
@Schemable()
final class Row with _$RowAck {
  const Row({required this.name});

  final String name;
}

@Schemable()
final class Screen with _$ScreenAck {
  const Screen({
    required this.row,
    required this.title,
    required this.rows,
    required this.boxes,
    required this.nested,
  });

  final Box<Row> row;
  final Box<String> title;
  final Box<List<Row>> rows;
  final List<Box<Row>> boxes;
  final Box<Box<String>> nested;
}
''',
      allOf(
        containsCode('Box.schema<Row>(RowSchema.schema)'),
        containsCode('Box.schema<String>(Ack.string())'),
        containsCode('Box.schema<List<Row>>(Ack.list(RowSchema.schema))'),
        containsCode(
          "'boxes': Ack.list(AckSchema.forGeneratedField(Box.schema<Row>(RowSchema.schema))),",
        ),
        containsCode(
          'Box.schema<Box<String>>(AckSchema.forGeneratedField(Box.schema<String>(Ack.string())))',
        ),
      ),
    );
  });

  test('a schema method with too few schema parameters is rejected', () async {
    final errors = await generationErrors(r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({required this.pair});

  final Pair<String, int> pair;
}
''');

    expect(
      errors,
      contains(
        contains(
          'Section.pair resolves to Pair.schema, which must take no parameters '
          'or one positional AckSchema parameter per type parameter; it takes '
          '1 for 2 type parameters.',
        ),
      ),
    );
  });

  test('a wrongly typed schema parameter is rejected', () async {
    final errors = await generationErrors(r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({required this.run});

  final Invoke<CompletionAction> run;
}
''');

    expect(
      errors,
      contains(
        contains(
          'Section.run resolves to Invoke.schema, whose parameter actions must '
          'be an AckSchema of CompletionAction; it is List<CompletionAction>.',
        ),
      ),
    );
  });

  test('a type argument without a schema is reported by name', () async {
    final errors = await generationErrors(
      r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({required this.color});

  final Box<Color> color;
}
''',
      types: '''
import 'package:ack/ack.dart';

final class Color {
  const Color(this.value);
  final int value;
}

final class Box<A extends Object> {
  const Box(this.value);
  final A value;

  static AckSchema<Object, Box<A>> schema<A extends Object>(
    AckSchema<Object, A> value,
  ) => value.codec<Box<A>>(decode: Box<A>.new, encode: (box) => box.value);
}
''',
    );

    expect(errors, contains(contains('Section.color uses unsupported Color.')));
  });

  test('a type without a schema explains how to provide one', () async {
    final errors = await generationErrors(
      r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({required this.color});

  final Color color;
}
''',
      types: '''
final class Color {
  const Color(this.value);
  final int value;
}
''',
    );

    expect(
      errors,
      contains(
        contains(
          'Section.color uses unsupported Color. Declare a static schema on '
          'Color, or register one in @Schemable(schemas: [...]).',
        ),
      ),
    );
  });

  test('a Schemable class may expose its backing schema or facade as a static schema', () async {
    await expectOutput(
      r'''
@Schemable()
final class Habit with _$HabitAck {
  const Habit({required this.name});

  final String name;

  static final schema = _habitSchema;
}

@Schemable()
final class Routine with _$RoutineAck {
  const Routine({required this.habits});

  final List<Habit> habits;
}
''',
      containsCode(
        "Ack.object({'habits': Ack.list(AckSchema.forGeneratedField(Habit.schema)),})",
      ),
    );
  });

  test('a Schemable class rejects a static schema of another type', () async {
    final errors = await generationErrors(r'''
@Schemable()
final class Habit with _$HabitAck {
  const Habit({required this.name});

  final String name;

  static final schema = Ack.string();
}
''');

    expect(
      errors,
      contains(
        contains(
          'Habit.schema must be a non-nullable '
          'AckSchema<Map<String, Object?>, Habit>. '
          'Its declared type is StringSchema.',
        ),
      ),
    );
  });

  test('a Schemable class accepts a JSON factory as its fromJson', () {
    return expectOutput(
      r'''
@Schemable()
final class Habit with _$HabitAck {
  const Habit({required this.name});

  final String name;

  static final fromJson = HabitSchema.fromJson;
}

@Schemable()
final class Goal with _$GoalAck {
  const Goal({required this.title});

  final String title;

  static Goal fromJson(Map<String, dynamic> json) => GoalSchema.fromJson(json);
}
''',
      allOf(
        contains('final class HabitSchema'),
        contains('final class GoalSchema'),
      ),
    );
  });

  test('a Schemable class rejects a parse tear-off as its fromJson', () async {
    final errors = await generationErrors(r'''
@Schemable()
final class Habit with _$HabitAck {
  const Habit({required this.name});

  final String name;

  static final Habit? Function(Object?, {String? debugName}) fromJson =
      HabitSchema.schema.parse;
}
''');

    expect(
      errors,
      contains(
        contains(
          'Habit.fromJson must be a Habit Function(Map<String, dynamic>); '
          'it is Habit? Function(Object?, {String? debugName}).',
        ),
      ),
    );
  });

  test('a Schemable class rejects a fromJson that accepts Object?', () async {
    final errors = await generationErrors(r'''
@Schemable()
final class Habit with _$HabitAck {
  const Habit({required this.name});

  final String name;

  static Habit fromJson(Object? json) =>
      HabitSchema.fromJson(json as Map<String, dynamic>);
}
''');

    expect(
      errors,
      contains(
        contains(
          'Habit.fromJson must be a Habit Function(Map<String, dynamic>); '
          'it is Habit Function(Object?).',
        ),
      ),
    );
  });

  test("a Schemable class rejects another model's fromJson", () async {
    final errors = await generationErrors(
      r'''
@Schemable()
final class Habit with _$HabitAck {
  const Habit({required this.name});

  final String name;

  static final fromJson = Note.fromJson;
}
''',
      types: r'''
final class Note {
  const Note({required this.text});

  final String text;

  static Note fromJson(Map<String, dynamic> json) =>
      Note(text: json['text'] as String);
}
''',
    );

    expect(
      errors,
      contains(
        contains(
          'Habit.fromJson must be a Habit Function(Map<String, dynamic>); '
          'it is Note Function(Map<String, dynamic>).',
        ),
      ),
    );
  });

  test('a schema-first model references a type-owned schema', () async {
    await expectOutput(
      '''
@Schemable()
final class Habit with _\$HabitAck {
  const Habit({required this.name});

  final String name;

  static final schema = _habitSchema;
}

@Schemable()
final sectionSchema = Ack.object({
  'header': Slot.schema,
  'children': Ack.list(Slot.schema),
  'open': Command.schema<CompletionAction>().optional(),
  'openAll': Trigger.schema<void>(),
  'habit': Habit.schema,
  'title': Box.schema<String>(Ack.string()),
});
''',
      allOf(
        contains('final Slot header;'),
        contains('final List<Slot> children;'),
        contains('final Command<CompletionAction>? open;'),
        contains('final Trigger<void> openAll;'),
        contains('final Habit habit;'),
        contains('final Box<String> title;'),
      ),
    );
  });

  test('a generic type-owned schema enforces type parameter bounds', () async {
    final errors = await generationErrors(
      r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({required this.metric});

  final Metric<Object?> metric;
}
''',
      types: '''
import 'package:ack/ack.dart';

final class Metric<A> {
  const Metric(this.value);
  final A value;

  static AckSchema<Object, Metric<A>> schema<A extends num>() =>
      throw UnimplementedError();
}
''',
    );

    expect(
      errors,
      contains(
        contains(
          'Section.metric resolves to Metric.schema, whose type parameter A '
          'requires a subtype of num; received Object?.',
        ),
      ),
    );
  });

  test('a generic type-owned schema enforces parameter boundary types', () async {
    final errors = await generationErrors(
      r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({required this.record});

  final RecordBox<int> record;
}
''',
      types: '''
import 'package:ack/ack.dart';

final class RecordBox<A extends Object> {
  const RecordBox(this.value);
  final A value;

  static AckSchema<Map<String, Object?>, RecordBox<A>> schema<A extends Object>(
    AckSchema<Map<String, Object?>, A> value,
  ) => throw UnimplementedError();
}
''',
    );

    expect(
      errors,
      contains(
        contains(
          'Section.record resolves to RecordBox.schema, whose parameter value '
          'expects boundary type Map<String, Object?>, but the schema '
          'inferred for int has boundary type num.',
        ),
      ),
    );
  });

  test('an enum with a static schema resolves to it', () async {
    await expectOutput(
      r'''
@Schemable()
final class Task with _$TaskAck {
  const Task({required this.status, required this.plain});

  final Status status;
  final Plain plain;
}
''',
      allOf(
        containsCode('Status.schema'),
        containsCode("'plain': Ack.enumValues(Plain.values)"),
      ),
      types: '''
import 'package:ack/ack.dart';

enum Status {
  active('A'),
  paused('P');

  const Status(this.wire);
  final String wire;

  static final schema = Ack.string().codec<Status>(
    decode: (wire) => values.firstWhere((status) => status.wire == wire),
    encode: (status) => status.wire,
  );
}

enum Plain { one, two }
''',
    );
  });

  test('a static schema whose type does not resolve asks for a type', () async {
    final errors = await generationErrors(
      r'''
@Schemable()
final class Section with _$SectionAck {
  const Section({required this.routine});

  final Routine routine;
}
''',
      types: '''
final class Routine {
  const Routine();

  static final schema = RoutineSchema.schema;
}
''',
    );

    expect(
      errors,
      contains(
        contains(
          'Section.routine resolves to Routine.schema, whose type does not '
          'resolve yet. Declare the type of Routine.schema explicitly.',
        ),
      ),
    );
  });
}

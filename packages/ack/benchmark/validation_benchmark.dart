/// AOT workloads for conversion, string rules, unions, nested validation,
/// errors and schema reuse.
/// See harness.dart for the sampling method and build command.
library;

import 'package:ack/ack.dart';

import 'harness.dart';

void main() {
  _collections();
  _strings();
  _union();
  _failures();
  _imported();
  _export();
}

void _collections() {
  final integers = List.generate(1000, (i) => i);
  final doubles = integers.map((i) => i.toDouble()).toList();
  final strings = integers.map((i) => '$i').toList();
  final asInteger = Ack.list(Ack.integer());
  final asDouble = Ack.list(Ack.double());
  final stringList = Ack.list(Ack.string());
  final codec = Ack.list(
    Ack.string().codec<int>(decode: int.parse, encode: (i) => '$i'),
  );
  final fields = Ack.map(Ack.integer());
  final map = {for (final i in integers) 'k$i': i};
  check('normalize integers', asInteger.parse(doubles)!.last == 999);
  check('normalize doubles', asDouble.parse(integers)!.last == 999.0);
  check('strings', stringList.parse(strings)!.last == '999');
  check('decode', codec.parse(strings)!.last == 999);
  check('encode', codec.encode(integers)!.last == '999');
  check('map', fields.parse(map)!['k999'] == 999);
  report('1000 strings', () => stringList.safeParse(strings));
  report('1000 integers', () => asInteger.safeParse(integers));
  report('1000 integral doubles to int', () => asInteger.safeParse(doubles));
  report('1000 integers to double', () => asDouble.safeParse(integers));
  report('1000 codec parses', () => codec.safeParse(strings));
  report('1000 codec encodes', () => codec.safeEncode(integers));
  report('1000 map entries', () => fields.safeParse(map));

  final row = Ack.object({
    'id': Ack.integer(),
    'name': Ack.string().trim().minLength(1),
    'active': Ack.boolean(),
    'tags': Ack.list(Ack.string()),
  });
  final records = Ack.list(row);
  final input = [
    for (var i = 0; i < 100; i++)
      {
        'id': i,
        'name': ' record $i ',
        'active': true,
        'tags': ['one', 'two', 'three'],
      },
  ];
  final output = records.parse(input)!;
  check('trim', output.first['name'] == 'record 0');
  check('encode rows', records.encode(output)!.last['id'] == 99);
  report('100 nested rows (parse)', () => records.safeParse(input));
  report('100 nested rows (encode)', () => records.safeEncode(output));
  report('single row (encode)', () => row.safeEncode(output.first));
  final any = Ack.any();
  check('snapshot rows', any.safeParse(input).isOk);
  report('100 nested rows (any)', () => any.safeParse(input));
}

void _strings() {
  final limited = Ack.string().minLength(1).maxLength(50);
  final ascii = 'a' * 40;
  // 80 UTF-16 code units, so only the count of code points settles maxLength.
  final emoji = '😀' * 40;
  final long = 'a' * 1000;
  check('ASCII length', limited.parse(ascii) == ascii);
  check('emoji length', limited.parse(emoji) == emoji);
  check('too long', limited.safeParse(long).isFail);
  report('length rules, 40 ASCII', () => limited.safeParse(ascii));
  report('length rules, 40 emoji', () => limited.safeParse(emoji));
  report('length rules, reject 1000 ASCII', () => limited.safeParse(long));

  final date = Ack.date();
  final uri = Ack.uri();
  const day = '2024-02-29';
  const link = 'https://example.com/items/42?page=2#top';
  check('date', date.parse(day) == DateTime(2024, 2, 29));
  check('uri', uri.parse(link) == Uri.parse(link));
  report('Ack.date()', () => date.safeParse(day));
  report('Ack.uri()', () => uri.safeParse(link));
}

void _union() {
  final union = Ack.discriminated<JsonMap>(
    discriminatorKey: 'kind',
    schemas: {
      for (final kind in ['created', 'updated', 'deleted'])
        kind: Ack.object({
          for (var i = 0; i < 5; i++) ...{
            'text$i': Ack.string(),
            'count$i': Ack.integer(),
          },
        }),
    },
  );
  final event = {
    'kind': 'updated',
    for (var i = 0; i < 5; i++) ...{'text$i': 'value $i', 'count$i': i},
  };
  final output = union.parse(event)!;
  check('parse union', output['kind'] == 'updated' && output['count4'] == 4);
  check('encode union', union.encode(output)!['count4'] == 4);
  report('union, 10 fields (parse)', () => union.safeParse(event));
  report('union, 10 fields (encode)', () => union.safeEncode(output));
}

void _failures() {
  AckSchema<Object, Object> schema = Ack.list(Ack.integer());
  Object value = List.filled(100, 'invalid');
  for (var i = 0; i < 40; i++) {
    schema = Ack.object({'child': schema});
    value = {'child': value};
  }
  final error = schema.safeParse(value).getError();
  check('100 errors', error.toString().split('\n').length == 100);
  report('reject 100 items, depth 40', () => schema.safeParse(value));
  report('render 100 errors, depth 40', error.toString);
  report('serialize 100 errors, depth 40', error.toMap);
}

void _imported() {
  for (final count in [3, 2000]) {
    final values = List.generate(count, (i) => 'label$i');
    final schema = Ack.fromJsonSchema({'enum': values});
    check('enum', schema.safeParse(values.last).isOk);
    check('invalid enum', schema.safeParse('missing').isFail);
    report('enum $count last', () => schema.safeParse(values.last));
    report('enum $count miss', () => schema.safeParse('missing'));
    final native = Ack.enumString(values);
    check('native enum', native.safeParse(values.last).isOk);
    check('native enum typo', native.safeParse('labal42').isFail);
    report('native enum $count last', () => native.safeParse(values.last));
    report('native enum $count typo', () => native.safeParse('labal42'));
  }

  final items = List.generate(1000, (i) => i);
  final list = Ack.fromJsonSchema({
    'type': 'array',
    'contains': {'type': 'integer'},
    'unevaluatedItems': false,
  });
  check('contains', list.safeParse(items).isOk);
  check('unevaluated', list.safeParse([...items, 'extra']).isFail);
  report('1000 items, track evaluated', () => list.safeParse(items));
}

void _export() {
  for (final depth in [32, 128]) {
    Map<String, Object?> document = {'type': 'integer'};
    AckSchema<Object, Object> native = Ack.integer();
    for (var i = 0; i < depth; i++) {
      document = {'type': 'array', 'items': document, 'minItems': 1};
      native = Ack.list(native).minItems(1);
    }
    final imported = Ack.fromJsonSchema(document);
    check('imported array', imported.toJsonSchema()['type'] == 'array');
    check('native array', native.toJsonSchema()['type'] == 'array');
    report('imported export, depth $depth', imported.toJsonSchema);
    report('native export, depth $depth', native.toJsonSchema);
  }
}

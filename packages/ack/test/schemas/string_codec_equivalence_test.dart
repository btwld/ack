import 'package:ack/ack.dart';
import 'package:test/test.dart';

/// The serialized failure of a string format rule.
Map<String, Object?> formatError({
  required String value,
  required String message,
  required String constraintKey,
  required String description,
  String name = 'string',
  String path = '#',
}) => {
  'message': 'Constraints not met: $message',
  'name': name,
  'value': value,
  'cause': null,
  'schemaType': 'string',
  'path': path,
  'constraintViolations': [
    {
      'message': message,
      'constraintKey': constraintKey,
      'constraintDescription': description,
      'context': {'inputValue': value, 'stringValue': value},
    },
  ],
};

Map<String, Object?> dateError(String value) => formatError(
  value: value,
  message: 'Invalid ISO 8601 date format (YYYY-MM-DD).',
  constraintKey: 'string_format_date',
  description: 'Must be a valid ISO 8601 date string (YYYY-MM-DD).',
);

Map<String, Object?> dateTimeError(String value) => formatError(
  value: value,
  message: 'Invalid ISO 8601 date-time format.',
  constraintKey: 'string_format_datetime',
  description: 'Must be a valid ISO 8601 date-time string.',
);

Map<String, Object?> uriError(String value) => formatError(
  value: value,
  message: 'Invalid URI format.',
  constraintKey: 'string_format_uri',
  description: 'Must be a valid absolute URI with a scheme and host.',
);

/// The rule `Ack.string().date()` applies: Dart parses the text and prints
/// the same date back. It depends on the local time zone, which can skip a
/// whole day.
bool printsBackAsDate(String text) {
  if (text.length != 10) return false;
  final parsed = DateTime.tryParse(text);

  return parsed != null && parsed.toIso8601String().startsWith(text);
}

String twoDigits(int value) => value.toString().padLeft(2, '0');

/// Expects [codec] to parse each of [texts] as its input schema and decoder
/// do on their own.
///
/// A codec may validate and decode a string in one step. A copy with a
/// replaced input schema never does, so it shows what the two steps return.
void expectTwoStepResults<T extends Object>(
  CodecSchema<String, T> codec,
  Iterable<String> texts,
) {
  final twoStep = codec.copyWithInner(codec.inner);
  for (final text in texts) {
    final result = codec.safeParse(text);
    final expected = twoStep.safeParse(text);

    expect(result.isOk, expected.isOk, reason: text);
    if (expected.isOk) {
      expect(result.getOrNull(), expected.getOrNull(), reason: text);
    } else {
      expect(
        result.getError().toMap(),
        expected.getError().toMap(),
        reason: text,
      );
    }
  }
}

void main() {
  group('dates', () {
    final native = Ack.string().date();
    final codec = Ack.date();
    final imported = Ack.fromJsonSchema({
      'type': 'string',
      'format': 'date',
    }, assertFormats: true);

    const valid = <String, (int, int, int)>{
      '2024-02-29': (2024, 2, 29),
      '2000-02-29': (2000, 2, 29),
      '2023-02-28': (2023, 2, 28),
      '1900-02-28': (1900, 2, 28),
      '2024-01-01': (2024, 1, 1),
      '2024-01-31': (2024, 1, 31),
      '2024-03-31': (2024, 3, 31),
      '2024-04-30': (2024, 4, 30),
      '2024-05-31': (2024, 5, 31),
      '2024-06-30': (2024, 6, 30),
      '2024-07-31': (2024, 7, 31),
      '2024-08-31': (2024, 8, 31),
      '2024-09-30': (2024, 9, 30),
      '2024-10-31': (2024, 10, 31),
      '2024-11-30': (2024, 11, 30),
      '2024-12-31': (2024, 12, 31),
      '1970-01-01': (1970, 1, 1),
      '0000-01-01': (0, 1, 1),
      '0000-02-29': (0, 2, 29),
      '0000-12-31': (0, 12, 31),
      '0001-01-01': (1, 1, 1),
      '0099-12-31': (99, 12, 31),
      '0100-01-01': (100, 1, 1),
      '9999-01-01': (9999, 1, 1),
      '9999-12-31': (9999, 12, 31),
    };

    const invalid = [
      // Not on the calendar.
      '2023-02-29',
      '1900-02-29',
      '2100-02-29',
      '2024-02-30',
      '2024-02-31',
      '2024-04-31',
      '2024-06-31',
      '2024-09-31',
      '2024-11-31',
      '2024-01-32',
      '2024-12-32',
      '2024-00-10',
      '2024-13-01',
      '2024-01-00',
      '0000-00-00',
      '9999-99-99',
      // Wrong length.
      '',
      '2024',
      '2024-01',
      '2024-1-1',
      '2024-01-1',
      '2024-1-01',
      '24-01-01',
      '02024-01-01',
      '2024-01-011',
      '20240101',
      '2024-0101',
      '202401-01',
      '2024-01-01T00:00:00Z',
      '2024-01-01T',
      // Ten characters that Dart parses as another date.
      '2024010112',
      '20240-0112',
      '-000101-01',
      '+000101-01',
      // Signs.
      '+2024-01-01',
      '-2024-01-01',
      '+024-01-01',
      '-024-01-01',
      '2024-+1-01',
      '2024-01-+1',
      '2024--1-01',
      '2024-01--1',
      // Separators and whitespace.
      '2024/01/01',
      '2024.01.01',
      '2024 01 01',
      '2024-01-01 ',
      ' 2024-01-01',
      '2024-01-0 ',
      ' 024-01-01',
      '2024-01-01\n',
      '2024-01-0\n',
      '\t024-01-01',
      // Letters and digits outside ASCII.
      'YYYY-MM-DD',
      '2024-Ja-01',
      '2024-01-0x',
      '\uFF12\uFF10\uFF12\uFF14-01-01',
      '2024-\uFF10\uFF11-01',
      '\u0662\u0660\u0662\u0664-\u0660\u0661-\u0660\u0661',
      '2024-0\u0661-01',
      '2024-01-0\u0967',
    ];

    test('a valid date passes the native rule and the imported format', () {
      for (final MapEntry(key: text, value: (year, month, day))
          in valid.entries) {
        expect(native.safeParse(text).getOrNull(), text, reason: text);
        expect(native.safeEncode(text).getOrNull(), text, reason: text);
        expect(imported.safeParse(text).isOk, isTrue, reason: text);
        expect(printsBackAsDate(text), isTrue, reason: text);

        final parsed = codec.safeParse(text).getOrNull();
        expect(parsed, DateTime(year, month, day), reason: text);
        expect(parsed, DateTime.parse(text), reason: text);
        expect(parsed!.isUtc, isFalse, reason: text);
        expect(
          (parsed.year, parsed.month, parsed.day),
          (year, month, day),
          reason: text,
        );
        expect(codec.safeEncode(parsed).getOrNull(), text, reason: text);
      }
    });

    test('an invalid date fails both with the same error as before', () {
      for (final text in invalid) {
        final nativeResult = native.safeParse(text);
        final codecResult = codec.safeParse(text);

        expect(printsBackAsDate(text), isFalse, reason: text);
        expect(imported.safeParse(text).isFail, isTrue, reason: text);
        expect(nativeResult.isFail, isTrue, reason: text);
        expect(codecResult.isFail, isTrue, reason: text);
        for (final error in [nativeResult.getError(), codecResult.getError()]) {
          expect(error, isA<SchemaConstraintsError>(), reason: text);
          expect(error.toMap(), dateError(text), reason: text);
          expect(
            error.toString(),
            '#: Constraints not met: '
            'Invalid ISO 8601 date format (YYYY-MM-DD).',
            reason: text,
          );
        }
        expect(native.safeEncode(text).isFail, isTrue, reason: text);
      }
    });

    // Every month from 00 to 13 and day from 00 to 32, in years on each side
    // of the leap rules. No time zone skips a day in these years.
    const years = [
      '0000',
      '0001',
      '0004',
      '0099',
      '0100',
      '0400',
      '1600',
      '1900',
      '1999',
      '2000',
      '2023',
      '2024',
      '2100',
      '9999',
    ];

    test('every month and day agrees with Dart and with the imported '
        'format', () {
      var accepted = 0;
      for (final year in years) {
        for (var month = 0; month <= 13; month++) {
          for (var day = 0; day <= 32; day++) {
            final text = '$year-${twoDigits(month)}-${twoDigits(day)}';
            final expected = printsBackAsDate(text);
            final parsed = codec.safeParse(text);

            expect(native.safeParse(text).isOk, expected, reason: text);
            expect(imported.safeParse(text).isOk, expected, reason: text);
            expect(parsed.isOk, expected, reason: text);
            if (expected) {
              accepted++;
              expect(parsed.getOrNull(), DateTime.parse(text), reason: text);
            }
          }
        }
      }

      // 365 days in ten of the years and 366 in 0000, 0004, 0400, 1600, 2000
      // and 2024... of which 0100, 1900 and 2100 are not leap years.
      expect(accepted, 8 * 365 + 6 * 366);
    });

    test('every row decodes as the input schema and the decoder do', () {
      expectTwoStepResults(codec, [
        ...valid.keys,
        ...invalid,
        for (final year in years)
          for (var month = 0; month <= 13; month++)
            for (var day = 0; day <= 32; day++)
              '$year-${twoDigits(month)}-${twoDigits(day)}',
      ]);
    });

    test('a date with one character changed, added or removed agrees with '
        'Dart', () {
      const replacements = [
        '0',
        '1',
        '2',
        '3',
        '9',
        '-',
        '+',
        ' ',
        'T',
        ':',
        '/',
        '.',
        'a',
        '\n',
        '\u0663',
        '\uFF13',
      ];
      final candidates = <String>{};
      for (final seed in ['2024-02-29', '1999-12-31', '0000-01-01']) {
        for (var i = 0; i <= seed.length; i++) {
          for (final replacement in replacements) {
            candidates.add(
              seed.substring(0, i) + replacement + seed.substring(i),
            );
            if (i < seed.length) {
              candidates.add(
                seed.substring(0, i) + replacement + seed.substring(i + 1),
              );
            }
          }
          if (i < seed.length) {
            candidates.add(seed.substring(0, i) + seed.substring(i + 1));
          }
        }
      }

      var accepted = 0;
      for (final text in candidates) {
        final expected = printsBackAsDate(text);
        final parsed = codec.safeParse(text);

        expect(native.safeParse(text).isOk, expected, reason: text);
        expect(imported.safeParse(text).isOk, expected, reason: text);
        expect(parsed.isOk, expected, reason: text);
        if (expected) {
          accepted++;
          expect(parsed.getOrNull(), DateTime.parse(text), reason: text);
        } else {
          expect(parsed.getError().toMap(), dateError(text), reason: text);
        }
      }

      expect(candidates.length, greaterThan(900));
      expect(accepted, greaterThan(40));
    });

    test('other inputs keep their errors', () {
      expect(codec.safeParse(5).getError().toMap(), {
        'message': 'Expected string, got integer',
        'name': 'string',
        'value': 5,
        'cause': null,
        'schemaType': 'string',
        'path': '#',
        'expectedType': 'string',
        'actualType': 'integer',
      });
      expect(codec.safeParse(null).getError().toMap(), {
        'message': 'Constraints not met: Value is required and cannot be null.',
        'name': 'string',
        'value': null,
        'cause': null,
        'schemaType': 'string',
        'path': '#',
        'constraintViolations': [
          {
            'message': 'Value is required and cannot be null.',
            'constraintKey': 'core_non_nullable',
            'constraintDescription': 'Value must not be null.',
            'context': {'inputValue': null, 'stringValue': 'null'},
          },
        ],
      });
      expect(codec.nullable().safeParse(null).getOrNull(), isNull);
      expect(codec.nullable().safeParse(null).isOk, isTrue);
      expect(
        codec.nullable().safeParse('2024-02-30').getError().toMap(),
        dateError('2024-02-30'),
      );
      expect(
        codec.nullable().safeParse('2024-02-29').getOrNull(),
        DateTime(2024, 2, 29),
      );
    });

    test('a nested date reports its own path', () {
      final object = Ack.object({'day': Ack.date()});
      final list = Ack.list(Ack.date());

      expect(object.safeParse({'day': '2024-02-29'}).getOrNull(), {
        'day': DateTime(2024, 2, 29),
      });
      expect(object.safeParse({'day': '2024-02-30'}).getError().toMap(), {
        'message': 'One or more nested schemas failed validation.',
        'name': 'object',
        'value': {'day': '2024-02-30'},
        'cause': null,
        'schemaType': 'object',
        'path': '#',
        'nestedErrors': [
          {...dateError('2024-02-30'), 'name': 'day', 'path': '#/day'},
        ],
      });
      expect(list.safeParse(['2024-02-29', '2023-02-28']).getOrNull(), [
        DateTime(2024, 2, 29),
        DateTime(2023, 2, 28),
      ]);
      expect(list.safeParse(['2024-02-29', 'x']).getError().toMap(), {
        'message': 'One or more nested schemas failed validation.',
        'name': 'array',
        'value': ['2024-02-29', 'x'],
        'cause': null,
        'schemaType': 'array',
        'path': '#',
        'nestedErrors': [
          {...dateError('x'), 'name': '1', 'path': '#/1'},
        ],
      });
    });

    test('rules on the codec still see the decoded date', () {
      final bounded = Ack.date()
          .min(DateTime(2025))
          .max(DateTime(2025, 12, 31));
      final seen = <DateTime>[];
      final refined = Ack.date().refine((value) {
        seen.add(value);

        return value.day != 13;
      }, message: 'Not the 13th.');

      expect(
        bounded.safeParse('2025-06-15').getOrNull(),
        DateTime(2025, 6, 15),
      );
      expect(bounded.safeParse('2025-01-01').getOrNull(), DateTime(2025));
      expect(bounded.safeParse('2024-12-31').getError().toMap(), {
        'message': 'Constraints not met: Date must be on or after 2025-01-01.',
        'name': 'string',
        'value': '2024-12-31',
        'cause': null,
        'schemaType': 'string',
        'path': '#',
        'constraintViolations': [
          {
            'message': 'Date must be on or after 2025-01-01.',
            'constraintKey': 'datetime_min',
            'constraintDescription': 'Must be on or after 2025-01-01',
            'context': {
              'value': '2024-12-31',
              'reference': '2025-01-01',
              'comparisonType': 'min',
            },
          },
        ],
      });
      expect(bounded.safeParse('2025-02-30').getError().toMap(), {
        ...dateError('2025-02-30'),
      });

      expect(
        refined.safeParse('2024-02-12').getOrNull(),
        DateTime(2024, 2, 12),
      );
      expect(refined.safeParse('2024-02-13').getError().toMap(), {
        'message': 'Not the 13th.',
        'name': 'string',
        'value': '2024-02-13',
        'cause': null,
        'schemaType': 'string',
        'path': '#',
      });
      expect(refined.safeParse('2024-02-30').isFail, isTrue);
      expect(seen, [DateTime(2024, 2, 12), DateTime(2024, 2, 13)]);
    });

    test('a default supplies the date when the input is absent', () {
      final schema = Ack.object({
        'day': Ack.date().withDefault(DateTime(2020, 5, 17)),
      });

      expect(schema.safeParse(<String, Object?>{}).getOrNull(), {
        'day': DateTime(2020, 5, 17),
      });
      expect(schema.safeParse({'day': '2024-02-29'}).getOrNull(), {
        'day': DateTime(2024, 2, 29),
      });
      expect(schema.safeParse({'day': '2024-02-30'}).isFail, isTrue);
    });
  });

  group('date-times', () {
    final native = Ack.string().datetime();
    final codec = Ack.datetime();
    final imported = Ack.fromJsonSchema({
      'type': 'string',
      'format': 'date-time',
    }, assertFormats: true);

    final valid = <String, DateTime>{
      '2024-02-29T12:34:56Z': DateTime.utc(2024, 2, 29, 12, 34, 56),
      '2024-02-29t12:34:56z': DateTime.utc(2024, 2, 29, 12, 34, 56),
      '2024-02-29T12:34:56z': DateTime.utc(2024, 2, 29, 12, 34, 56),
      '2024-02-29t12:34:56Z': DateTime.utc(2024, 2, 29, 12, 34, 56),
      '2024-02-29T12:34:56+00:00': DateTime.utc(2024, 2, 29, 12, 34, 56),
      '2024-02-29T12:34:56-00:00': DateTime.utc(2024, 2, 29, 12, 34, 56),
      '2024-02-29T12:34:56+05:30': DateTime.utc(2024, 2, 29, 7, 4, 56),
      '2024-02-29t12:34:56-08:00': DateTime.utc(2024, 2, 29, 20, 34, 56),
      '2024-02-29T23:59:59+23:59': DateTime.utc(2024, 2, 29, 0, 0, 59),
      '2024-02-29T00:00:00-23:59': DateTime.utc(2024, 2, 29, 23, 59),
      '2024-03-01T00:30:00+01:00': DateTime.utc(2024, 2, 29, 23, 30),
      '2024-12-31T23:30:00-01:00': DateTime.utc(2025, 1, 1, 0, 30),
      '2024-02-29T00:00:00Z': DateTime.utc(2024, 2, 29),
      '2024-02-29T23:59:59Z': DateTime.utc(2024, 2, 29, 23, 59, 59),
      '1970-01-01T00:00:00Z': DateTime.utc(1970),
      '0000-01-01T00:00:00Z': DateTime.utc(0),
      '0000-01-01T00:00:00+23:59': DateTime.utc(-1, 12, 31, 0, 1),
      '9999-12-31T23:59:59Z': DateTime.utc(9999, 12, 31, 23, 59, 59),
      '9999-12-31T23:59:59-23:59': DateTime.utc(10000, 1, 1, 23, 58, 59),
      // The seconds field is 06, 16 or 59, never 60.
      '2024-02-29T12:34:06Z': DateTime.utc(2024, 2, 29, 12, 34, 6),
      '2024-02-29T12:34:16Z': DateTime.utc(2024, 2, 29, 12, 34, 16),
      '2024-02-29T12:34:56.1Z': DateTime.utc(2024, 2, 29, 12, 34, 56, 100),
      '2024-02-29T12:34:56.12Z': DateTime.utc(2024, 2, 29, 12, 34, 56, 120),
      '2024-02-29T12:34:56.123Z': DateTime.utc(2024, 2, 29, 12, 34, 56, 123),
      '2024-02-29T12:34:56.000Z': DateTime.utc(2024, 2, 29, 12, 34, 56),
      '2024-02-29T12:34:56.600Z': DateTime.utc(2024, 2, 29, 12, 34, 56, 600),
      '2024-02-29T12:34:56.123+05:30': DateTime.utc(2024, 2, 29, 7, 4, 56, 123),
    };

    // More digits than a millisecond holds. The platform decides how many
    // survive, so these are checked against Dart's own parser only.
    const fine = [
      '2024-02-29T12:34:56.1234Z',
      '2024-02-29T12:34:56.123456Z',
      '2024-02-29T12:34:56.1234567Z',
      '2024-02-29T12:34:56.123456789Z',
      '2024-02-29T12:34:56.999999999Z',
      '2024-02-29T12:34:56.000001z',
      '2024-02-29t12:34:56.123456-08:00',
    ];

    // Announced leap seconds are valid text that DateTime cannot hold.
    const leapSeconds = [
      '1990-12-31T23:59:60Z',
      '1990-12-31T15:59:60-08:00',
      '1998-12-31t23:59:60z',
      '2016-12-31T23:59:60Z',
      '2016-12-31T23:59:60.5Z',
      '2016-12-31T23:59:60.123456Z',
      '2017-01-01T09:29:60+09:30',
    ];

    const invalid = [
      '',
      'nope',
      '2024-02-29',
      '2024-02-29T12:34:56',
      '2024-02-29T12:34Z',
      '2024-02-29T12Z',
      '2024-02-29 12:34:56Z',
      '2024-02-29_12:34:56Z',
      '2024-02-29X12:34:56Z',
      '2024-02-29T12:34:56,5Z',
      '2024-02-29T12:34:56.Z',
      '2024-02-29T12:34:56.1.2Z',
      '2024-02-29T12:34:56.-1Z',
      '2024-02-29T12:34:56+0530',
      '2024-02-29T12:34:56+05',
      '2024-02-29T12:34:56+5:30',
      '2024-02-29T12:34:56+05:3',
      '2024-02-29T12:34:56ZZ',
      '2024-02-29T12:34:56Z ',
      ' 2024-02-29T12:34:56Z',
      '2024-02-29T12:34:56Z\n',
      '2024-02-29T12:34:56 Z',
      '2024-02-29T12:34:56 +00:00',
      '2024-02-29T12:34:56z+00:00',
      '20240229T123456Z',
      '2024-02-29T123456Z',
      // Fields out of range.
      '2024-02-29T24:00:00Z',
      '2024-02-29T23:60:00Z',
      '2024-02-29T12:60:00+00:01',
      '2024-02-29T23:59:61Z',
      '2024-02-29T23:59:99Z',
      '2024-13-01T00:00:00Z',
      '2024-00-10T00:00:00Z',
      '2024-01-00T00:00:00Z',
      '2024-01-32T00:00:00Z',
      '2023-02-29T00:00:00Z',
      '2024-02-30T00:00:00Z',
      '2024-04-31T00:00:00Z',
      '2024-02-29T12:34:56+24:00',
      '2024-02-29T12:34:56-24:00',
      '2024-02-29T12:34:56+00:60',
      // Leap seconds that were never announced.
      '2025-06-30T23:59:60Z',
      '2030-06-30t23:59:60z',
      '2016-12-31T12:00:60Z',
      '2016-12-30T23:59:60Z',
      '2016-12-31T23:59:60+01:00',
      // Signs, lengths and digits outside ASCII.
      '+2024-02-29T12:34:56Z',
      '-2024-02-29T12:34:56Z',
      '02024-02-29T12:34:56Z',
      '24-02-29T12:34:56Z',
      '2024-2-29T12:34:56Z',
      '2024-02-29T1:34:56Z',
      '\uFF12\uFF10\uFF12\uFF14-02-29T12:34:56Z',
      '2024-02-29T12:34:5\u0666Z',
      '2024-02-29T12:34:56.\u0661Z',
    ];

    test('a valid date-time decodes to the same instant as before', () {
      for (final MapEntry(key: text, value: instant) in valid.entries) {
        expect(native.safeParse(text).getOrNull(), text, reason: text);
        expect(imported.safeParse(text).isOk, isTrue, reason: text);

        final parsed = codec.safeParse(text).getOrNull();
        expect(parsed, instant, reason: text);
        expect(parsed, DateTime.parse(text.toUpperCase()), reason: text);
        expect(parsed!.isUtc, isTrue, reason: text);
        // An offset can move the instant out of the years a date-time string
        // can name. The codec does not encode those.
        expect(
          codec.safeEncode(parsed).getOrNull(),
          instant.year >= 0 && instant.year <= 9999
              ? instant.toIso8601String()
              : null,
          reason: text,
        );
      }
    });

    test('digits past the millisecond survive as Dart keeps them', () {
      for (final text in fine) {
        final parsed = codec.safeParse(text).getOrNull();

        expect(native.safeParse(text).getOrNull(), text, reason: text);
        expect(imported.safeParse(text).isOk, isTrue, reason: text);
        expect(parsed, DateTime.parse(text.toUpperCase()), reason: text);
        expect(
          parsed!.microsecondsSinceEpoch,
          DateTime.parse(text.toUpperCase()).microsecondsSinceEpoch,
          reason: text,
        );
        expect(parsed.isUtc, isTrue, reason: text);
      }
    });

    test('a leap second is valid text that the codec refuses', () {
      for (final text in leapSeconds) {
        final error = codec.safeParse(text).getError();

        expect(native.safeParse(text).getOrNull(), text, reason: text);
        expect(imported.safeParse(text).isOk, isTrue, reason: text);
        expect(error, isA<SchemaValidationError>(), reason: text);
        expect(error.toMap(), {
          'message': 'Dart DateTime cannot represent leap seconds.',
          'name': 'string',
          'value': text,
          'cause': null,
          'schemaType': 'string',
          'path': '#',
        }, reason: text);
        expect(
          error.toString(),
          '#: Dart DateTime cannot represent leap seconds.',
          reason: text,
        );
      }
    });

    test('an invalid date-time fails with the same error as before', () {
      for (final text in invalid) {
        final nativeResult = native.safeParse(text);
        final codecResult = codec.safeParse(text);

        expect(imported.safeParse(text).isFail, isTrue, reason: text);
        expect(nativeResult.isFail, isTrue, reason: text);
        expect(codecResult.isFail, isTrue, reason: text);
        for (final error in [nativeResult.getError(), codecResult.getError()]) {
          expect(error, isA<SchemaConstraintsError>(), reason: text);
          expect(error.toMap(), dateTimeError(text), reason: text);
          expect(
            error.toString(),
            '#: Constraints not met: Invalid ISO 8601 date-time format.',
            reason: text,
          );
        }
      }
    });

    test('every row decodes as the input schema and the decoder do', () {
      expectTwoStepResults(codec, [
        ...valid.keys,
        ...fine,
        ...leapSeconds,
        ...invalid,
      ]);
    });

    test('other inputs and wrappers keep their results', () {
      final list = Ack.list(Ack.datetime());

      expect(codec.safeParse(5).getError(), isA<TypeMismatchError>());
      expect(codec.safeParse(null).getError(), isA<SchemaConstraintsError>());
      expect(codec.nullable().safeParse(null).isOk, isTrue);
      expect(
        list.safeParse([
          '2024-02-29T12:34:56Z',
          '2024-02-29t00:00:00+01:00',
        ]).getOrNull(),
        [DateTime.utc(2024, 2, 29, 12, 34, 56), DateTime.utc(2024, 2, 28, 23)],
      );
      expect(
        list
            .safeParse(['2024-02-29T12:34:56Z', '1990-12-31T23:59:60Z'])
            .getError()
            .toMap(),
        {
          'message': 'One or more nested schemas failed validation.',
          'name': 'array',
          'value': ['2024-02-29T12:34:56Z', '1990-12-31T23:59:60Z'],
          'cause': null,
          'schemaType': 'array',
          'path': '#',
          'nestedErrors': [
            {
              'message': 'Dart DateTime cannot represent leap seconds.',
              'name': '1',
              'value': '1990-12-31T23:59:60Z',
              'cause': null,
              'schemaType': 'string',
              'path': '#/1',
            },
          ],
        },
      );
    });
  });

  group('URIs', () {
    final native = Ack.string().uri();
    final codec = Ack.uri();

    const valid = [
      'https://example.com/path?x=1#section',
      'http://example.com',
      'ftp://files.example.com/resource.txt',
      // Lenient on purpose. uri() is Dart's Uri parsing plus a scheme and a
      // host. It is not an RFC 3986 check. Browsers, frameworks and other
      // tools produce the values below, and a stricter format would be a
      // breaking change for callers that validate them today.
      'https://example.com/my file.pdf',
      'https://example.com/search?q=hello world',
      'https://exa mple.com',
      'https://example.com ',
      'https://example.com/caf\u00e9',
      'https://de.wikipedia.org/wiki/Z\u00fcrich',
      'https://m\u00fcnchen.de/',
      'https://\u4f8b\u3048.jp/\u30d1\u30b9',
      'https://example.com/?q=\u{1F600}',
      'https://api.example.com/items?ids[]=1&ids[]=2',
      'https://api.example.com/items?filter[status]=open',
      'https://fonts.googleapis.com/css?family=Roboto|Open+Sans',
      'https://example.com/users/{id}',
      'http://[fe80::1%25eth0]/',
      'postgres://user:pw@db.internal:5432/app',
      's3://bucket/key',
      'myapp://open/item/42',
      'file://server/share/doc.txt',
      // Only ASCII control characters are rejected. Other control and
      // separator characters are not.
      'https://example.com/a\u0080b',
      'https://example.com/a\u0085b',
      'https://example.com/a\u00a0b',
      'https://example.com/a\u2028b',
      'HTTPS://EXAMPLE.COM/A',
      'https://example.com/%zz',
      'https://example.com/%',
      'https://example.com:99999/',
      'http://[::1]/',
      'a://b',
    ];

    const invalid = [
      'not a uri',
      '',
      // ASCII control characters.
      'https://example.com\n',
      'https://example.com/\r\nSet-Cookie: a=b',
      'https://exa\tmple.com/',
      'https://example.com/\u0000',
      'https://example.com/\u001f',
      'https://example.com/\u007f',
      '\u0000https://example.com/',
      'https://example.com/?q=\u0001',
      'https://example.com/#\u007f',
      // A control character and no host either.
      'not\na uri',
      '\n',
      // No scheme or no host.
      'example.com',
      '/relative/path',
      '//example.com/path',
      'mailto:user@example.com',
      'urn:isbn:0451450523',
      'file:///etc/hosts',
      'https://',
      'https:///path',
      'https:example.com',
      'https:/example.com',
      'https://#frag',
      'https://?q',
      'https://user@:80',
      'x:',
      ':',
      '://host',
      // Text that Dart does not parse.
      'http://[::1',
      'https://[zz]/',
      'https://example.com:abc/',
      '1http://host',
      'ht tp://example.com',
    ];

    test('a valid URI decodes to what Uri.parse returns', () {
      for (final text in valid) {
        final expected = Uri.parse(text);
        final parsed = codec.safeParse(text).getOrNull();

        expect(native.safeParse(text).getOrNull(), text, reason: text);
        expect(native.safeEncode(text).getOrNull(), text, reason: text);
        expect(parsed, expected, reason: text);
        expect(parsed.toString(), expected.toString(), reason: text);
        expect(parsed!.hasScheme && parsed.host.isNotEmpty, isTrue);
        expect(
          codec.safeEncode(parsed).getOrNull(),
          expected.toString(),
          reason: text,
        );
      }

      final first = codec.parse('https://example.com/my file.pdf?x=1#top')!;
      expect(first.scheme, 'https');
      expect(first.host, 'example.com');
      expect(first.path, '/my%20file.pdf');
      expect(first.query, 'x=1');
      expect(first.fragment, 'top');
    });

    test('an invalid URI fails with the same error as before', () {
      for (final text in invalid) {
        final nativeResult = native.safeParse(text);
        final codecResult = codec.safeParse(text);

        expect(nativeResult.isFail, isTrue, reason: text);
        expect(codecResult.isFail, isTrue, reason: text);
        for (final error in [nativeResult.getError(), codecResult.getError()]) {
          expect(error, isA<SchemaConstraintsError>(), reason: text);
          expect(error.toMap(), uriError(text), reason: text);
          expect(
            error.toString(),
            '#: Constraints not met: Invalid URI format.',
            reason: text,
          );
        }
        expect(native.safeEncode(text).isFail, isTrue, reason: text);
      }
    });

    // Every UTF-16 code unit, lone surrogates included, in three places.
    // Only the ASCII control characters are rejected for what they are; the
    // host also refuses the three characters that delimit it.
    for (final (place, build, alsoRejected) in [
      ('the path', (String unit) => 'https://example.com/a${unit}b', <int>{}),
      ('the end', (String unit) => 'https://example.com/$unit', <int>{}),
      (
        'the host',
        (String unit) => 'https://exa${unit}mple.com/',
        {0x3a, 0x5b, 0x5d},
      ),
    ]) {
      test('exactly the ASCII control characters are rejected in $place', () {
        final nativeRejected = <int>[];
        final codecRejected = <int>[];
        for (var unit = 0; unit <= 0xffff; unit++) {
          final text = build(String.fromCharCode(unit));
          final parsed = codec.safeParse(text);
          if (native.safeParse(text).isFail) nativeRejected.add(unit);
          if (parsed.isFail) {
            codecRejected.add(unit);
          } else if (parsed.getOrNull() != Uri.parse(text)) {
            fail('Decoded U+${unit.toRadixString(16)} differently in $place.');
          }
        }

        final expected = [
          for (var unit = 0; unit <= 0xffff; unit++)
            if (unit < 0x20 || unit == 0x7f || alsoRejected.contains(unit))
              unit,
        ];
        expect(nativeRejected, expected);
        expect(codecRejected, expected);
      });
    }

    test('every row decodes as the input schema and the decoder do', () {
      expectTwoStepResults(codec, [...valid, ...invalid]);
    });

    test('other inputs and wrappers keep their results', () {
      final object = Ack.object({'site': Ack.uri().optional()});
      final https = Ack.uri().refine(
        (value) => value.scheme == 'https',
        message: 'Expected https.',
      );

      expect(codec.safeParse(5).getError(), isA<TypeMismatchError>());
      expect(codec.safeParse(null).getError(), isA<SchemaConstraintsError>());
      expect(codec.nullable().safeParse(null).isOk, isTrue);
      expect(object.safeParse(<String, Object?>{}).getOrNull(), isEmpty);
      expect(object.safeParse({'site': 'https://example.com'}).getOrNull(), {
        'site': Uri.parse('https://example.com'),
      });
      expect(object.safeParse({'site': 'nope'}).getError().toMap(), {
        'message': 'One or more nested schemas failed validation.',
        'name': 'object',
        'value': {'site': 'nope'},
        'cause': null,
        'schemaType': 'object',
        'path': '#',
        'nestedErrors': [
          {...uriError('nope'), 'name': 'site', 'path': '#/site'},
        ],
      });
      expect(
        https.safeParse('https://example.com').getOrNull(),
        Uri.parse('https://example.com'),
      );
      expect(https.safeParse('http://example.com').getError().toMap(), {
        'message': 'Expected https.',
        'name': 'string',
        'value': 'http://example.com',
        'cause': null,
        'schemaType': 'string',
        'path': '#',
      });
    });
  });

  group('the codecs keep their shape', () {
    test('two calls build equal schemas', () {
      expect(Ack.date(), Ack.date());
      expect(Ack.date().hashCode, Ack.date().hashCode);
      expect(Ack.datetime(), Ack.datetime());
      expect(Ack.datetime().hashCode, Ack.datetime().hashCode);
      expect(Ack.uri(), Ack.uri());
      expect(Ack.uri().hashCode, Ack.uri().hashCode);
      expect(Ack.date(), isNot(Ack.datetime()));
    });

    test('the exported JSON Schema is unchanged', () {
      expect(Ack.date().toJsonSchema(), {'type': 'string', 'format': 'date'});
      expect(Ack.datetime().toJsonSchema(), {
        'type': 'string',
        'format': 'date-time',
      });
      expect(Ack.uri().toJsonSchema(), {'type': 'string', 'format': 'uri'});
      expect(Ack.string().date().toJsonSchema(), {
        'type': 'string',
        'format': 'date',
      });
      expect(Ack.string().datetime().toJsonSchema(), {
        'type': 'string',
        'format': 'date-time',
      });
      expect(Ack.string().uri().toJsonSchema(), {
        'type': 'string',
        'format': 'uri',
      });
    });

    test('a replaced input schema decides what the codec accepts', () {
      // The rewritten codec must apply the rules of its new input, not those
      // of the input it was built with.
      final longUri = Ack.uri().copyWithInner(Ack.string().uri().minLength(40));
      final lateDate = Ack.date().copyWithInner(
        Ack.string().date().matches(r'^20'),
      );
      final plainDateTime = Ack.datetime().copyWithInner(
        Ack.string().datetime().endsWith('Z'),
      );

      expect(longUri.safeParse('https://example.com').isFail, isTrue);
      expect(
        longUri
            .safeParse('https://example.com/a/long/path/for/this')
            .getOrNull(),
        Uri.parse('https://example.com/a/long/path/for/this'),
      );
      expect(lateDate.safeParse('1999-12-31').isFail, isTrue);
      expect(
        lateDate.safeParse('2024-02-29').getOrNull(),
        DateTime(2024, 2, 29),
      );
      expect(
        plainDateTime.safeParse('2024-02-29T12:34:56+00:00').isFail,
        isTrue,
      );
      expect(
        plainDateTime.safeParse('2024-02-29T12:34:56Z').getOrNull(),
        DateTime.utc(2024, 2, 29, 12, 34, 56),
      );
    });
  });
}

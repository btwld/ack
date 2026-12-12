import 'package:ack/ack.dart';
import 'package:test/test.dart';

final _usesJavaScriptNumberRepresentation = <num>[1e20].single is int;

void main() {
  group('numeric schema platform parity', () {
    test(
      'normalizes signed safe boundaries and exactly representable neighbors',
      () {
        const limit = 9007199254740991;
        for (final value in [-limit - 1, -limit, -1, 0, 1, limit, limit + 1]) {
          expect(Ack.double().parse(value), value.toDouble());
          expect(Ack.integer().parse(value.toDouble()), value);
        }
      },
    );

    test('multipleOf uses exact decimal arithmetic across platforms', () {
      final schema = Ack.number().multipleOf(10);
      final imported = Ack.fromJsonSchema(schema.toJsonSchema());
      for (final number in [1e23, -1e23]) {
        expect(schema.safeParse(number).isOk, isTrue);
        expect(imported.safeParse(number).isOk, isTrue);
      }
      expect(Ack.double().multipleOf(0.1).safeParse(0.1 + 0.2).isFail, isTrue);
    });

    group('integer', () {
      test('accepts integer and integral-double inputs as int values', () {
        final schema = Ack.integer();

        for (final input in <num>[1, 1.0]) {
          final result = schema.safeParse(input);

          expect(result.isOk, isTrue, reason: 'input: $input');
          expect(result.getOrNull(), equals(1), reason: 'input: $input');
          expect(result.getOrNull(), isA<int>(), reason: 'input: $input');
        }
      });

      test('normalizes negative zero to integer zero', () {
        final result = Ack.integer().safeParse(-0.0);

        expect(result.isOk, isTrue);
        expect(result.getOrNull(), equals(0));
        expect(result.getOrNull(), isA<int>());
        expect(result.getOrNull()!.isNegative, isFalse);
      });

      test('rejects positive and negative non-integral doubles', () {
        final schema = Ack.integer();

        expect(schema.safeParse(1.5).isFail, isTrue);
        expect(schema.safeParse(-1.5).isFail, isTrue);
      });

      test('runs refinements with the normalized integer', () {
        int? refinedValue;
        final schema = Ack.integer().refine((value) {
          refinedValue = value;
          return true;
        });

        expect(schema.safeParse(1.0).isOk, isTrue);
        expect(refinedValue, equals(1));
        expect(refinedValue, isA<int>());
      });
    });

    group('double', () {
      test('accepts integer and double inputs as double values', () {
        final schema = Ack.double();

        for (final input in <num>[1, 1.0]) {
          final result = schema.safeParse(input);

          expect(result.isOk, isTrue, reason: 'input: $input');
          expect(result.getOrNull(), equals(1.0), reason: 'input: $input');
          expect(result.getOrNull(), isA<double>(), reason: 'input: $input');
        }
      });

      test('runs refinements with the normalized double', () {
        double? refinedValue;
        final schema = Ack.double().refine((value) {
          refinedValue = value;
          return true;
        });

        expect(schema.safeParse(1).isOk, isTrue);
        expect(refinedValue, equals(1.0));
        expect(refinedValue, isA<double>());
      });
    });

    test('integer and double schemas reject non-finite inputs', () {
      for (final input in <double>[
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        expect(
          Ack.integer().safeParse(input).isFail,
          isTrue,
          reason: 'IntegerSchema input: $input',
        );
        expect(
          Ack.double().safeParse(input).isFail,
          isTrue,
          reason: 'DoubleSchema input: $input',
        );
      }
    });

    test('infers JSON Schema numeric types independently of Dart shape', () {
      expect(SchemaType.tryOf(1), SchemaType.integer);
      expect(SchemaType.tryOf(1.0), SchemaType.integer);
      expect(SchemaType.tryOf(-0.0), SchemaType.integer);
      expect(SchemaType.tryOf(1.5), SchemaType.number);
      expect(SchemaType.tryOf(double.infinity), SchemaType.number);
    });

    test(
      'numeric anyOf branches normalize through the first matching schema',
      () {
        final integerFirst = Ack.anyOf([Ack.integer(), Ack.double()]);
        final doubleFirst = Ack.anyOf([Ack.double(), Ack.integer()]);

        expect(integerFirst.parse(1.0), isA<int>());
        expect(doubleFirst.parse(1), isA<double>());
      },
    );

    test('preserves exactly representable integers beyond the safe range', () {
      const maxSafeInteger = 9007199254740991;
      const exactBeyondSafeInteger = maxSafeInteger + 3;

      final integerResult = Ack.integer().safeParse(exactBeyondSafeInteger);
      final doubleResult = Ack.double().safeParse(exactBeyondSafeInteger);

      expect(integerResult.getOrNull(), exactBeyondSafeInteger);
      expect(doubleResult.getOrNull(), exactBeyondSafeInteger.toDouble());
      expect(Ack.integer().safe().safeParse(1e20).isFail, isTrue);
    });

    test(
      'rejects lossy native numeric conversions',
      () {
        const maxSafeInteger = 9007199254740991;
        const nonRepresentableAsDouble = maxSafeInteger + 2;

        expect(Ack.integer().safeParse(1e20).isFail, isTrue);
        expect(Ack.integer().safeParse(-1e20).isFail, isTrue);
        expect(Ack.double().safeParse(nonRepresentableAsDouble).isFail, isTrue);
        expect(
          Ack.double().safeParse(-nonRepresentableAsDouble).isFail,
          isTrue,
        );
      },
      skip: _usesJavaScriptNumberRepresentation
          ? 'JavaScript has already represented these values as doubles.'
          : false,
    );
  });
}

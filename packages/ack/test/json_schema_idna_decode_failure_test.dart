import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  for (final format in ['hostname', 'email', 'idn-hostname', 'idn-email']) {
    test('$format preserves a PVALID Cherokee letter', () {
      final schema = Ack.fromJsonSchema({
        'format': format,
      }, assertFormats: true);
      final prefix = format.endsWith('email') ? 'user@' : '';
      final labels = ['xn--l9d', if (format.startsWith('idn-')) '\u13af'];
      for (final label in labels) {
        final input = '$prefix$label.example';
        expect(schema.safeParse(input).isOk, isTrue, reason: input);
        expect(schema.safeEncode(input).isOk, isTrue, reason: input);
      }
      expect(schema.safeParse('${prefix}xn--j4f.example').isFail, isTrue);
      if (format.startsWith('idn-')) {
        expect(schema.safeParse('$prefix\u1c90.example').isOk, isTrue);
      }
    });
  }

  for (final format in ['idn-hostname', 'idn-email']) {
    test('$format rejects oversized Unicode labels', () {
      final schema = Ack.fromJsonSchema({
        'format': format,
      }, assertFormats: true);
      final prefix = format.endsWith('email') ? 'user@' : '';
      final oversizedLabel = String.fromCharCodes(
        List.generate(40000, (index) => 0x4e00 + index % 20000),
      );
      expect(schema.safeParse('$prefix$oversizedLabel').isFail, isTrue);

      final supplementaryLabel = '\u{20000}' * 50;
      expect(supplementaryLabel.length, greaterThan(63));
      expect(schema.safeParse('$prefix$supplementaryLabel').isOk, isTrue);
    });

    for (final encode in [false, true]) {
      test('$format ${encode ? 'encode' : 'parse'} rejects malformed ACE', () {
        final schema = Ack.fromJsonSchema({
          'type': 'string',
          'format': format,
        }, assertFormats: true);
        final input = '${format == 'idn-email' ? 'user@' : ''}xn--😀.example';
        final result = encode
            ? schema.safeEncode(input)
            : schema.safeParse(input);
        expect(result.isFail, isTrue);
        expect(result.getError().toString(), contains('format'));
      });
    }
  }
}

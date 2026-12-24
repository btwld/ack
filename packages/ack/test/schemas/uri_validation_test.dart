import 'package:ack/ack.dart';
import 'package:test/test.dart';

void main() {
  group('Uri Validation', () {
    group('Format validation', () {
      test('accepts valid https URI with path, query, and fragment', () {
        final schema = Ack.uri();
        final result = schema.safeParse('https://example.com/path?x=1#section');

        expect(result.isOk, isTrue);
      });

      test('accepts valid http URI', () {
        final schema = Ack.uri();
        final result = schema.safeParse('http://example.com');

        expect(result.isOk, isTrue);
      });

      test('accepts valid ftp URI', () {
        final schema = Ack.uri();
        final result = schema.safeParse('ftp://files.example.com/resource.txt');

        expect(result.isOk, isTrue);
      });

      test('rejects non-URI string', () {
        final schema = Ack.uri();
        final result = schema.safeParse('not a uri');

        expect(result.isFail, isTrue);
        final error = result.getError() as SchemaConstraintsError;
        expect(error.constraints.first.message, contains('Invalid URI format'));
      });

      test('rejects empty string', () {
        final schema = Ack.uri();
        final result = schema.safeParse('');

        expect(result.isFail, isTrue);
      });
    });

    // Ack.string().uri() returns the string unchanged and Ack.uri() decodes
    // it, and both use one format check.
    final schemas = <String, AckSchema<String, Object>>{
      'Ack.string().uri()': Ack.string().uri(),
      'Ack.uri()': Ack.uri(),
    };

    group('Control characters', () {
      const rejected = {
        'a trailing newline': 'https://example.com\n',
        'a header after CR LF': 'https://example.com/\r\nSet-Cookie: a=b',
        'a tab in the host': 'https://exa\tmple.com/',
        'U+0000': 'https://example.com/\u0000',
        'U+001F': 'https://example.com/\u001f',
        'U+007F': 'https://example.com/\u007f',
      };

      for (final MapEntry(key: name, value: schema) in schemas.entries) {
        for (final MapEntry(key: label, :value) in rejected.entries) {
          test('$name rejects $label', () {
            final error = schema.safeParse(value).getError();

            expect(error, isA<SchemaConstraintsError>());
            final violation = (error as SchemaConstraintsError).constraints;
            expect(violation.single.constraintKey, 'string_format_uri');
            expect(violation.single.message, 'Invalid URI format.');
          });
        }
      }

      test('Ack.string().uri() does not encode one either', () {
        final schema = Ack.string().uri();

        expect(schema.safeEncode('https://example.com\n').isFail, isTrue);
        expect(
          schema.safeEncode('https://example.com/').getOrNull(),
          'https://example.com/',
        );
      });
    });

    group('Lenient on purpose', () {
      // uri() is Dart's Uri parsing plus a scheme and a host. It is not an
      // RFC 3986 check. The values below are not strict URIs, but they are
      // what browsers, frameworks and other tools produce, so they are
      // accepted on purpose. A stricter format would be a breaking change
      // for callers that validate such input today.
      const accepted = {
        'a space in the path': 'https://example.com/my file.pdf',
        'a space in the query': 'https://example.com/search?q=hello world',
        'a space in the host': 'https://exa mple.com',
        'a trailing space': 'https://example.com ',
        'a non-ASCII path': 'https://example.com/café',
        'a non-ASCII wiki title': 'https://de.wikipedia.org/wiki/Zürich',
        'an internationalized host': 'https://münchen.de/',
        'a non-Latin host and path': 'https://例え.jp/パス',
        'an emoji in the query': 'https://example.com/?q=😀',
        'a bracketed query array':
            'https://api.example.com/items?ids[]=1&ids[]=2',
        'a bracketed query filter':
            'https://api.example.com/items?filter[status]=open',
        'a pipe in the query':
            'https://fonts.googleapis.com/css?family=Roboto|Open+Sans',
        'braces in the path': 'https://example.com/users/{id}',
        'an IPv6 zone identifier': 'http://[fe80::1%25eth0]/',
        'a database URI': 'postgres://user:pw@db.internal:5432/app',
        'an object storage URI': 's3://bucket/key',
        'an app link': 'myapp://open/item/42',
        'a file URI with a host': 'file://server/share/doc.txt',
        // Only ASCII control characters are rejected. Other control and
        // separator characters are not.
        'U+0080 in the path': 'https://example.com/a\u0080b',
        'U+0085 in the path': 'https://example.com/a\u0085b',
        'U+00A0 in the path': 'https://example.com/a\u00a0b',
        'U+2028 in the path': 'https://example.com/a\u2028b',
      };

      for (final MapEntry(key: name, value: schema) in schemas.entries) {
        for (final MapEntry(key: label, :value) in accepted.entries) {
          test('$name accepts $label', () {
            expect(schema.safeParse(value).isOk, isTrue);
          });
        }
      }

      test('Ack.string().uri() returns the accepted string unchanged', () {
        final schema = Ack.string().uri();

        for (final value in accepted.values) {
          expect(schema.parse(value), value);
        }
      });
    });

    group('Type output', () {
      test('returns Uri type with accessible properties', () {
        final schema = Ack.uri();
        final result = schema.parse('https://example.com/path?x=1#section')!;

        expect(result, isA<Uri>());
        expect(result.scheme, 'https');
        expect(result.host, 'example.com');
        expect(result.path, '/path');
        expect(result.query, 'x=1');
        expect(result.fragment, 'section');
      });
    });

    group('Composition', () {
      test('works with optional() in object schema', () {
        final objSchema = Ack.object({'website': Ack.uri().optional()});

        expect(objSchema.safeParse({}).isOk, isTrue);
        expect(
          objSchema.safeParse({'website': 'https://example.com'}).isOk,
          isTrue,
        );
      });

      test('works with nullable()', () {
        final nullOnly = Ack.any().nullable().refine(
          (_) => false,
          message: 'Expected null',
        );
        final schema = Ack.anyOf([Ack.uri(), nullOnly]);

        expect(schema.safeParse(null).isOk, isTrue);
        expect(schema.safeParse('https://example.com').isOk, isTrue);
        expect(schema.safeParse('not a uri').isFail, isTrue);
      });
    });

    group('JSON Schema', () {
      test('emits type string and format uri without x-transformed', () {
        final schema = Ack.uri();
        final jsonSchema = schema.toJsonSchema();

        expect(jsonSchema['type'], 'string');
        expect(jsonSchema['format'], 'uri');
        expect(jsonSchema.containsKey('x-transformed'), isFalse);
      });
    });
  });
}

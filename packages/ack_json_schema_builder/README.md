# ack_json_schema_builder

JSON Schema Builder converter for the [ACK](https://pub.dev/packages/ack) validation library.

[![pub package](https://img.shields.io/pub/v/ack_json_schema_builder.svg)](https://pub.dev/packages/ack_json_schema_builder)

## Overview

Converts ACK schemas to json_schema_builder format via `.toJsonSchemaBuilder()`
and imports builder models via `.toAckSchema()`.

## Importing a schema

```dart compile=library
import 'package:ack/ack.dart';
import 'package:ack_json_schema_builder/ack_json_schema_builder.dart';
import 'package:json_schema_builder/json_schema_builder.dart' as jsb;

final AckSchema<Object, Object> schema = jsb.Schema.object(
  properties: {'name': jsb.Schema.string()},
  required: ['name'],
).toAckSchema();

final value = schema.parse({'name': 'Ada'});
final exported = schema.toJsonSchemaBuilder();
```

Imports use ACK's Draft 2020-12 and Draft-07 importer. Supply
cross-document references through `documents: <Uri, jsb.Schema>{...}` and an
optional `baseUri`; no network requests are made. Imports reject
unsupported features with `JsonSchemaImportException`; its diagnostics identify
the source keyword and location. Pass `unicodeNormalizer: nfkc` from
`package:unorm_dart` to `toAckSchema` to normalize international hostname
labels in format assertions. This applies to hostnames and email domains. Exports preserve imported Draft 2020-12
resources by default (or lower compatible schemas to Draft-07 via
`toJsonSchemaBuilderDraft7()`).

Supported keywords include objects (`properties`, `required`,
`additionalProperties`, `patternProperties`, `propertyNames`, `minProperties`,
`maxProperties`, `dependentRequired`, `dependentSchemas`,
`unevaluatedProperties`), arrays (`items`, `prefixItems`, `contains`,
`minContains`, `maxContains`, `minItems`, `maxItems`, `uniqueItems`,
`unevaluatedItems`), primitives, `enum`/`const`, numeric bounds and `multipleOf`,
length constraints, ECMA-262 Unicode `pattern`, `anyOf`/`allOf`/exclusive
`oneOf`/`not`, `if`/`then`/`else`, `$ref`/`$defs`/`definitions`,
`$dynamicRef`/`$dynamicAnchor`, offline 2020-12 meta-schemas, `x-*` vendor
extensions, and opt-in `assertFormats: true` for built-in string and numeric
formats.
See the [import guide](https://concepta.dev/documentation/ack/guides/json-schema-integration)
for the complete support matrix and reference/diagnostic behavior.

## Installation

```yaml
dependencies:
  ack: ^2.0.0-beta.2
  ack_json_schema_builder: ^2.0.0-beta.3
  json_schema_builder: ^0.1.3
```

### Compatibility

Requires `ack: ^2.0.0-beta.2` and
`json_schema_builder: ^0.1.3` as peer dependencies. Report
[compatibility issues](https://github.com/btwld/ack/issues).

## Conversion Model

`ack_json_schema_builder` uses ACK's canonical adapter boundary:

```text
AckSchema
  -> AckSchemaModel
  -> JSON Schema map
  -> json_schema_builder Schema.fromMap()
```

That means defaults, const values, extension keywords, transformed-schema
metadata, composition, and discriminated-union branches follow
`AckSchema.toSchemaModel().toJsonSchema()`.

## Limitations ⚠️

**Read this first** - json_schema_builder schema conversion has important
constraints:

### Custom refinements

Conversion succeeds and omits custom refinements from the generated JSON
Schema. Validate data with the original Ack schema when those rules matter.

```dart compile=builder-data
final schema = Ack.string().refine((s) => s.startsWith('ACK_'));
final jsonSchema = schema.toJsonSchemaBuilder();
final result = schema.safeParse(data);
```

### Target Schema Support

The converter uses `AckSchema.toJsonSchema()` before constructing the
`json_schema_builder` schema, preserving imported Draft 2020-12 resources by
default and emitting Draft-7 for native ACK schemas. To lower an imported
schema into legacy Draft-7 `definitions`, call
`schema.toJsonSchemaBuilderDraft7()`. If a downstream validator or consumer
ignores a JSON Schema keyword, validate with ACK after parsing.

```dart compile=builder-library
final schema = Ack.date().min(DateTime(2026));
final jsonSchema = schema.toJsonSchemaBuilder(); // Includes format: date.
```

`Ack.date()` uses the local value returned by `DateTime(year, month, day)`.
That value can be later than midnight on a day with a time zone transition.
Use `DateTime.utc(...)` with `Ack.datetime()`, which requires UTC.

## Usage

```dart compile=builder-validate
import 'package:ack/ack.dart';
import 'package:ack_json_schema_builder/ack_json_schema_builder.dart';
import 'package:json_schema_builder/json_schema_builder.dart';

// 1. Define schema
final userSchema = Ack.object({
  'name': Ack.string().minLength(2).maxLength(50),
  'email': Ack.string().email(),
  'age': Ack.integer().min(0).max(120).optional(),
});

// 2. Convert to json_schema_builder
final jsonSchema = userSchema.toJsonSchemaBuilder();

// 3. Use with json_schema_builder for validation
final errors = await jsonSchema.validate(data);
if (errors.isEmpty) {
  print('Data is valid!');
} else {
  print('Validation errors: $errors');
}
```

## Schema Mapping

### Supported Types

| ACK Type | json_schema_builder Type | Conversion details |
|----------|--------------------------|-------------------|
| `Ack.string()` | `Schema.string()` | Full support with minLength/maxLength |
| `Ack.integer()` | `Schema.integer()` | Full support |
| `Ack.double()` | `Schema.number()` | Full support |
| `Ack.boolean()` | `Schema.boolean()` | Full support |
| `Ack.object({...})` | `Schema.object()` | Full support |
| `Ack.list(...)` | `Schema.list()` | Full support |
| `Ack.enumString([...])` | `Schema.string()` with `enumValues` | Full support |
| `Ack.anyOf([...])` | `Schema.combined(anyOf: ...)` | Full support |
| `Ack.any()` | `Schema.combined(anyOf: ...)` | Expands to union of all types |

### Supported Constraints

| ACK Constraint | json_schema_builder | Notes |
|----------------|---------------------|-------|
| `.minLength()` / `.maxLength()` | `minLength` / `maxLength` | Strings |
| `.minItems()` / `.maxItems()` | `minItems` / `maxItems` | Arrays |
| `.min()` / `.max()` | `minimum` / `maximum` | Numeric bounds |
| `.email()` / `.uuid()` / `.uri()` | `format` | Format hints |
| `.optional()` | Excluded from `required` | Optional fields |
| `.describe()` | `description` | Descriptions |
| `.withDefault()` | `default` | JSON-compatible defaults |
| `Ack.literal(...)` | `const` | Literal values |
| `.unique()` | `uniqueItems` | Array uniqueness |

## Testing

```bash
cd packages/ack_json_schema_builder
dart test
```

## Contributing

For contribution guidelines, see the repository's
[CONTRIBUTING.md](https://github.com/btwld/ack/blob/main/CONTRIBUTING.md).

## License

This package is part of the [ACK](https://github.com/btwld/ack) monorepo.

## Related Packages

- [ack](https://pub.dev/packages/ack) - Core validation library
- [ack_firebase_ai](https://pub.dev/packages/ack_firebase_ai) - Firebase AI converter
- [json_schema_builder](https://pub.dev/packages/json_schema_builder) - JSON Schema builder

# Ack Generator

`ack_generator` supports two directions through `@Schemable()`: it turns a
top-level Ack schema into an immutable model, and it derives an Ack codec schema
from a hand-written class. It also compiles `.schema.json` files into models.
`@Schemable()`, `@AckKey()`, and the `Is…`/`Has…` rule annotations (such as
`@IsEmail()` and `@HasMinLength(2)`) come from `package:ack/ack.dart`.

The generator supports Analyzer 13.3.0 through 14.x and build 4.x through 5.x.
When keeping build_runner 2.16, use a compatible Analyzer 13.x release from
13.3.0 onward. Use build_runner 2.17 or later with Analyzer 14.x.

## Installation

```sh
dart pub add ack:^2.0.0-beta.6 dev:ack_generator:^2.0.0-beta.6 dev:build_runner
```

## Schema-first

In `lib/user_schema.dart`, annotate a top-level schema. The generator
removes the trailing `Schema` from `userSchema` to name the class `User`.

```dart compile=model
import 'package:ack/ack.dart';

part 'user_schema.g.dart';

@Schemable()
final userSchema = Ack.object({
  'name': Ack.string(),
  'email': Ack.string().email(),
});
```

Run `dart run build_runner build`. Add this function to the same file to try the generated model.

```dart compile=readme-user-parse
void main() {
  final user = User.parse({
    'name': 'Ada',
    'email': 'ada@example.com',
  });

  print(user.name);     // String
  print(user.toJson()); // {'name': 'Ada', 'email': 'ada@example.com'}
}
```

Constructors do not validate. Use `parse` for untrusted input.

## Class-first

Keep the model in source and apply the generated mixin. The class may use a
standard or a Dart 3.13+ primary constructor.

```dart compile=model
import 'package:ack/ack.dart';

part 'account.g.dart';

@Schemable()
final class const Account({@HasMinLength(2) required final String name})
    with _$AccountAck {
  static final schema = AccountSchema.schema;
  static final fromJson = AccountSchema.fromJson;
}
```

Run `dart run build_runner build`. Call `AccountSchema.parse(input)` to
validate input and construct an `Account`. The static aliases in this example
are optional.

If you add a custom rule, build `Account.schema` from
`AccountSchema.schema.refine(...)`. Use `Ack.list(Account.schema)` to apply
the rule to each item. `AccountSchema.schema` is the generated base and
skips the class’s custom rule.

## Naming and unions

- Schema-first field names are lowerCamelCase: `UserID` becomes `userId`, `URLs`
  becomes `urls`, and `address_2` becomes `address2`. Wire keys keep their
  original spelling.
- Generation rejects keys that contain non-ASCII letters (punctuation such as
  `—` only separates words) and keys that collide after naming. Use a
  class-first model with `@AckKey` for those keys.
- Union branches inherit the base `caseStyle`.
- A sealed-union base or branch may declare `static schema` only as a direct
  alias of its generated facade's schema.
- Generated `Set<T>` fields reject duplicate JSON values and export
  `uniqueItems: true`.

## `.schema.json` builder options

The JSON Schema builder is opt-in. To generate Dart from files such as
`lib/person.schema.json`, enable the builder in `build.yaml`.

```yaml
targets:
  $default:
    builders:
      ack_generator:ack_json_schema:
        enabled: true
        options:
          model_mode: auto
```

Run `dart run build_runner build`. Import `person.schema.dart` from a
neighboring Dart file. The generated library manages any `.g.dart` part.

Set these values under `options`.

| Option | Purpose |
| --- | --- |
| `unknown_properties` | `schema` (default) follows each object's `additionalProperties`; `preserve` widens it to `true` and captures unknown fields. |
| `assert_formats` | Asserts `format` under the standard dialect. |
| `normalize_unicode` | Applies NFKC to international hostnames and emails. Needs `unorm_dart`. |
| `model_mode` | `auto` or `validated`. Use `validated` for exact source-schema parity. |
| `documents` | Maps retrieval URIs to package asset paths for offline resources. |

In `auto` mode, a rule in one definition can make every model in that file
expose `value` instead of typed fields. To see the first reason, run
`dart run build_runner build --verbose` on a new or changed file. If your tool
calls `generateAckSchemaLibrary`, check `outputKind` before saving `source`.
The [JSON Schema guide](https://docs.page/btwld/ack/guides/json-schema-integration#find-out-why-a-model-has-no-typed-fields)
shows how to read `fallbackDiagnostics`.

A typed model cannot have the name of a `dart:core` declaration. In `auto`
mode, a definition named `Error`, or an inline object whose generated name is
`StateError`, makes the file use validated value models. The model of
`$defs.Error` keeps the name `Error`. In a library that imports the generated
file, that name refers to the model and not to the SDK class; import the file
with a prefix or `hide Error` to use the SDK class.

String length bounds count Unicode code points in both typed output and
imported schemas. One numeric edge case remains: `Ack.fromJsonSchema` can
accept an integral JSON number beyond Dart's `int` range as an integral
`double`, but a typed `Ack.integer()` model cannot store it as an `int`. Set
`model_mode: validated` when that case matters.

## Inference API for other generators

`package:ack_generator/inference.dart` shares the generator's type and
constraint inference. A second generator can call
`AckSchemaInference.inferType`, `applyConstraints`, and `applyDescription`.
The caller resolves application model types and import prefixes. For a
function parameter, read the documentation comment from the source AST and
pass it as `sourceComment` to `applyDescription`; only a `@description` tag
becomes schema data.

## Learn more

- [Model Code Generation](https://docs.page/btwld/ack/core-concepts/typesafe-schemas): both directions, field inference, sealed unions, custom schema resolution, and build configuration.
- [JSON Schema Integration](https://docs.page/btwld/ack/guides/json-schema-integration): generating models from `.schema.json` files.
- [Migration guide](https://docs.page/btwld/ack/getting-started/migration-guide)

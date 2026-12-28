# Migrating Ack 1.x and earlier 2.0 prereleases

Upgrade only after the user confirms the target in [the version check](../SKILL.md#1-check-the-installed-version-first). “Latest” alone does not confirm a prerelease; leave dependencies and source unchanged while you wait for the answer. See the [migration guide](https://github.com/btwld/ack/blob/v2.0.0-beta.7/docs/getting-started/migration-guide.mdx) for every substitution.

## Steps

1. Set `ack` and its companion packages to the agreed 2.x constraint. Remove `ack_annotations`. Remove `json_serializable` / `json_annotation` unless non-Ack classes still use them. Check the target release's SDK requirements and tell the user if an SDK upgrade is needed.
2. Replace the imports `package:ack_annotations/...` and `package:ack/format_annotations.dart` with `import 'package:ack/ack.dart';`.
3. Replace every Ack part in a library (`part 'x.ack.dart';`, `part 'x.ack.g.dart';`, `part 'role.ack.dart';`, however many) with the single `part 'x.g.dart';` named after the library file. In `build.yaml`, change `ack_generator|ack_models` / `ack_model_json` to `ack_generator:ack_generator`.
4. Add `with _$<Class>Ack` to every class you annotate with `@Schemable` (`final class User with _$UserAck`); the generated `toJson`, `copyWith`, and `==` come from that mixin.
5. Rename symbols with the tables below, then run `dart run build_runner build` and `dart analyze`.

Done when `dart pub deps` shows the agreed 2.x release, the build writes one `.g.dart` per model library, `dart analyze` shows no Ack deprecations, and the existing tests pass.

## Model and field annotations

| 1.x | 2.x |
|---|---|
| `@AckModel(...)` on a class | `@Schemable(...)` |
| `@AckInfer(...)` / `@AckType()` on a schema | `@Schemable(...)` |
| `@JsonKey(name: 'w')` | `@AckKey('w')` |
| `@AckField(schema: ...)` / `@JsonConverter` | `static final schema = ...` on the type, or `@Schemable(schemas: [fn])` |
| `@AckField(description: ...)` | `/// @description ...` doc tag |

## Rule annotations (1.x to 2.0)

For the 2.0 beta namespace, use the [validation annotation table](https://docs.page/btwld/ack/getting-started/migration-guide#removed-1x-and-beta-annotations).

| Old | New |
|---|---|
| `@Optional()` | `@IsOptional()` |
| `@Required()` | `@IsRequired()` |
| `@NotNull()` | `@IsNotNull()` |
| `@Min(n)` / `@Max(n)` | `@HasMin(n)` / `@HasMax(n)` |
| `@MultipleOf(n)` | `@IsMultipleOf(n)` |
| `@Positive()` / `@Negative()` | `@IsPositive()` / `@IsNegative()` |
| `@MinLength(n)` / `@MaxLength(n)` | `@HasMinLength(n)` / `@HasMaxLength(n)` |
| `@Pattern(r)` / `@Matches(r)` | `@HasMatch(r)` (unanchored) |
| `@NotEmpty()` | `@IsNotEmpty()` |
| `@Email()` | `@IsEmail()` |
| `@Url()` / `@Uri()` | `@IsUri()` |
| `@Uuid()` | `@IsUuid()` |
| `@Date()` / `@DateTime()` | `@IsDate()` / `@IsDateTime()` |
| `@Ip()` / `@Ipv4()` / `@Ipv6()` | `@IsIp()` / `@IsIp(version: 4)` / `@IsIp(version: 6)` |
| `@MinItems(n)` / `@MaxItems(n)` / `@UniqueItems()` | `@HasMinItems(n)` / `@HasMaxItems(n)` / `@HasUniqueItems()` |

## Runtime APIs

| Removed | Use |
|---|---|
| `Ack.enumCodec(E.values)` | `Ack.enumValues(E.values)` |
| `schema.toMap()` | `schema.toJsonSchema()` / `schema.toSchemaModel()` |
| `*Type` extension types, `.args`, `UserType.parse` | generated `User` class: `User.parse`, `User.fromJson`, `user.toJson()` |
| `server.registerAckModelTool(...)` | `server.registerAckTool(name, input: Model.schema, callback: ...)` |
| `convertAckSchemaModelToBuilder(m)` | `schema.toJsonSchemaBuilder()` with `import 'package:ack_json_schema_builder/ack_json_schema_builder.dart';` |
| `.trim()` as a one-way transform | `Ack.string().trim()` is now a two-way normalizer |
| `ListSchema.minLength` / `maxLength` / `exactLength` / `nonEmpty` | `minItems` / `maxItems` / `length` / `notEmpty` |
| `StringSchema.url()` | `uri()` (same export; same validation, except that ASCII control characters are rejected) |
| `StringSchema.contains(regex)` | `matches(regex)`; `contains(substring)` now takes a literal substring |
| Code matching a built-in constraint key `list.unique`, `number.isFinite`, `integer.isSafe`, `string_format_time` | `list_unique_items`, `number_finite`, `number_safe_integer`, `string_time` (also `string.startsWith` / `string.endsWith` / `string.ip` -> `string_starts_with` / `string_ends_with` / `string_ip`) |
| `withConstraint(c)` / `withConstraints([a, b])` | `constrain(c)`; chain `constrain(a).constrain(b)`. Each constraint must mix in `Validator<T>`. |

## Behavior changes to check in tests

- `copyWith(field: null)` now **clears** a nullable field. Omitting the argument keeps the value. Code that relied on "null means keep" needs rewriting.
- `withDefault` fills only an omitted key. A present `null` fails unless the field is `.nullable().withDefault(v)`.
- `SchemaError.toString()` prints one `path: message` line per failure (root lines start with `#: `). Ack no longer adds input values or callback exception text, but custom messages can still contain input. Read `value`, `cause` or `toMap()` for those details; tests that match old message text need updating.
- `Ack.fromJsonSchema` no longer asserts `format` by default; pass `assertFormats: true`.
- An object with `additionalProperties: true` validates each unknown value like `Ack.any().nullable()`: a value that is not JSON-safe now fails, and the parsed value is an unmodifiable copy. A generated model that captures these values reports the failure from `parse` as an `AckException`, not an `ArgumentError`.
- The `ConstraintError` of a missing required property or discriminator has no `context`. Read its path, constraint key and message.
- `SchemaError.toErrorString()` prints a line break as `\r` or `\n`, so do not split its text into lines.
- `Ack.fromJsonSchema` throws `JsonSchemaImportException` for a `$dynamicRef` that can lead back to itself on the same value, also when only some values would reach the cycle.
- `toJsonSchema()` keeps imported 2020-12 documents; call `toJsonSchemaDraft7()` when a consumer needs Draft-7.

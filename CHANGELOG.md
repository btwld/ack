# Change Log

All notable changes to this project will be documented in this file.
See [Conventional Commits](https://conventionalcommits.org) for commit guidelines.

## 2.0.0-beta.7

* Fail the import of a JSON Schema with a `JsonSchemaImportException`, not a
  `StackOverflowError`, when a `$dynamicRef` cycle never descends into an
  instance.
* **Breaking:** Reject such a cycle also when only some values, or none, would
  reach it. These schemas imported before.
* Upgrade the Ack packages you use together.

## 2.0.0-beta.6

* **Breaking:** Validate the unknown values of an object that allows
  additional properties. A value that is not JSON-safe, contains itself or is
  nested too deeply fails, and a parsed unknown value is an unmodifiable copy.
* **Breaking:** A generated model that captures unknown properties reports a
  cyclic or too deeply nested value as an `AckException` from `parse`, where
  it threw `ArgumentError`. A value that is not JSON-safe now fails too; it
  was accepted before.
* **Breaking:** `Ack.string().uri()` and `Ack.uri()` reject a string that
  contains an ASCII control character, such as a trailing newline.
* **Breaking:** The `ConstraintError` of a missing required property or
  discriminator has no `context`, so a deeply nested body with a missing key
  no longer overflows the stack.
* **Breaking:** `SchemaError.toErrorString()` prints a line break as `\r` or
  `\n`, so the text stays on one line.
* **Breaking:** `registerAckTool` and `toMcpToolInputSchema()` throw
  `ArgumentError` for an input schema that `mcp_dart` cannot evaluate, such
  as a pattern that is invalid in Unicode mode or an import made with
  `assertFormats: true`. Before, every call to the tool failed.
* **Breaking:** Escape control characters and line separators in the error
  text of `ack_mcp_dart`, so a tab prints as `\u0009`. This affects code that
  matches the text of these errors.
* Keep a schema description inside its generated doc comment, where a lone
  carriage return could turn the text into code. Decode a class-first
  default written as a conditional expression correctly.
* Build a `.schema.json` file in `auto` mode when a definition is named after
  a `dart:core` declaration such as `Error`, or an inline object would get
  such a name, such as `StateError`. The build failed. The file now generates
  validated value models, and the definition keeps its name.
* Handle a map key named `hasOwnProperty` in JavaScript compiled by dart2js,
  where the SDK's constant map made `safeParse` and `safeEncode` throw, or
  return a map that threw on every lookup, for a schema, a default or an
  input that used that name.
* Speed up parsing and encoding nested values and discriminated unions,
  checking string length rules, parsing dates and URIs, looking up enum
  labels, rendering validation errors and exporting deeply nested schemas.
* Resolve repeated model references faster during code generation.
* Upgrade the Ack packages you use together. Regenerate models with
  `dart run build_runner build` after updating `ack` and `ack_generator`.
* Read each package's changelog for the details of its changes.

## 2.0.0-beta.5

* Keep nested defaults, collection rules and generated model types consistent
  through parsing and encoding.
* Generate the correct validator for escaped JSON Schema definition names and
  custom dialects. Use `outputKind` and `fallbackDiagnostics` to see when a
  schema requires validated value models and why.
* Report invalid schemas and unresolved references during generation. Escape
  newlines in MCP validation errors so each failure stays on one line.
* Upgrade the Ack packages you use together. Regenerate models with
  `dart run build_runner build` after updating `ack` and `ack_generator`.

## 2.0.0-beta.4

* **Breaking:** Remove the deprecated beta validation annotation aliases and
  their generic `kind` and `value` getters. Use the Is/Has rule annotations.
* **Breaking:** Finalize the 2.0 public API. Built-in constraint keys are
  snake_case, `constrain` replaces `withConstraint`, `SchemaError.toString()`
  prints `path: message` lines, string lengths count code points, and
  schema-first fields are lowerCamelCase. The migration guide lists every
  change.
* Regenerate model parts with `ack` and `ack_generator` at 2.0.0-beta.4.
  Upgrade the five packages together.
* Add the Ack skills plugin for Claude, Codex, and Cursor (#264).
* Include the notes in each package's beta.4 changelog.

## 2.0.0-beta.3

* **Breaking:** Require Dart `>=3.13.0` and Flutter `>=3.47.0`.
* **Breaking:** `Is…`/`Has…` rule annotations replace the `Validate` namespace.
  `Validate` remains as deprecated redirects and is removed before Ack 2.0.0.
* Regenerate model parts with `ack` and `ack_generator` at 2.0.0-beta.3.
  Upgrade the five packages together.
* Include the notes in each package's beta.3 changelog.

## 2.0.0-beta.2

* **Breaking:** Object defaults fill omitted keys; explicit JSON null requires
  a nullable property. Missing or null defaulted fields encode as the default.
* **Breaking:** Generated models follow the same null/default rules. Keep
  `@Validate.*`, regenerate model parts, and upgrade all five packages together.
* Include the fixes documented in each package's beta.2 changelog.

### Fixed

* Validate internationalized hostnames and email domains against the IDNA2008
  repertoire pinned to Unicode 12.0.0, with RFC 5892 ContextJ and ContextO and
  RFC 5893 Bidi rules, and validate plain ASCII hostnames under RFC 1123.
* Tighten URI, IRI, and relative JSON pointer formats: reject a second fragment
  delimiter, accept colons where relative references allow them, enforce
  RFC 3987 code point ranges, and accept line terminators in relative JSON
  pointer tokens.
* Preserve nested resource dialects for JSON pointers into extension
  containers.
* Interpolate field values in generated schema-first `toString()` output.
* Generate runtime-validated value models for custom or caller-supplied
  dialects, honor dialect resources under alias URIs, keep unknown properties
  through preserve-mode widening for any JSON map key type, and preserve exact
  integer bounds beyond 2^53.

## 2.0.0-beta.1

### Breaking

* Restrict `Ack.preserveBoundary` to JSON-object schemas and return detached,
  unmodifiable copies of the input map. Generated preserved map fields infer
  JSON numbers as `num`.

### Fixed

* Reject generator aliases whose final passthrough policy makes an inherited
  field collide with the generated additional-properties member.
* Preserve round trips for discriminated map codecs with strict output schemas,
  including values used as another codec's output, without narrowing permissive
  intermediate output policies. Lazy outputs retain deferred resolution and
  recursion limits.
* Accept contextual Dart member names and deeply snapshot JSON-owned generated
  fields without changing opaque codec values. Preserve effective nullable
  overrides when inferring explicit JSON boundaries.
* Align wrapper and lazy nullability across parsing, encoding, and JSON Schema
  export; validate discriminated codec outputs against their runtime branches.
* Reject duration inputs that cannot preserve their original milliseconds.
* Preserve custom JSON Schema vocabulary semantics, inert annotation payloads,
  explicit format assertions, and fluent null policies through export.
* Resolve custom dialects bundled under active schema keywords while leaving
  unrelated annotation data untouched.
* Preserve schema-first alias metadata and strict/passthrough precedence;
  diagnose unsupported shape transformations instead of emitting wrong fields.
* Accept parenthesized no-op `null` overrides in generated schema metadata.
* Resolve same-build value-model and getter references, nullable nested Sets,
  generated-name collisions, and application-generic nullability correctly.
* Substitute nested and recursive type bounds when resolving type-owned schemas.
* Infer native JSON `Ack.anyOf(...)` fields without a wire-view wrapper, and
  validate wire views with parse semantics and no encoders.

### Documentation and release preparation

* Correct integration examples, converter templates, migration guidance, and
  SDK floors; include new cross-platform contract regressions in CI.
* Coordinate all five packages at 2.0.0-beta.1 and require that version of
  the core in dependent packages. Published alpha.1 release notes remain unchanged.

## 2.0.0-alpha.1

### Breaking & Substitutions

* **Single `.g.dart` part & direct JSON emitter (`#189`)**: `ack_generator:ack_generator`
  now emits a single `<file>.g.dart` part via `SharedPartBuilder` with direct
  `toJson()` / `fromJson()` helpers (no `json_serializable` or `json_annotation`
  dependency).
  * **Substitute:** Replace `part '<file>.ack.dart';` + `part '<file>.ack.g.dart';`
    with `part '<file>.g.dart';`.
  * **Substitute:** Replace `ack_generator|ack_models` and
    `ack_generator|ack_model_json` in `build.yaml` with
    `ack_generator|ack_generator`.
* **Unified `@Validate.*` presence & constraint namespace (`#191`)**: Removed the
  top-level presence classes (`@Optional`, `@Required`, `@NotNull`), the 18
  `@Deprecated` 1.x top-level constraint classes (`@Min`, `@Max`, `@Email`, etc.),
  and `package:ack/format_annotations.dart`.
  * **Substitute:** Use `@Validate.<name>(...)` from `package:ack/ack.dart`
    (`@Validate.optional()`, `@Validate.required()`, `@Validate.notNull()`,
    `@Validate.min(...)`, `@Validate.max(...)`, `@Validate.multipleOf(...)`,
    `@Validate.positive()`, `@Validate.negative()`, `@Validate.minLength(...)`,
    `@Validate.maxLength(...)`, `@Validate.matches(...)`, `@Validate.notEmpty()`,
    `@Validate.email()`, `@Validate.url()`, `@Validate.uuid()`, `@Validate.date()`,
    `@Validate.dateTime()`, `@Validate.uri()`, `@Validate.ip()`, `@Validate.ipv4()`,
    `@Validate.ipv6()`, `@Validate.minItems(...)`, `@Validate.maxItems(...)`,
    `@Validate.uniqueItems()`).
* **Removed legacy 1.x generator annotations & shims (`#188`, `#189`)**:
  Removed `@AckType`, `@AckInfer`, `@AckModel`, `@AckField`, `JsonKeyCaseStyle`,
  `AckTypeDef`, `AckFieldPresence`, `*Type` extension-type models, and the
  `@JsonKey(name: ...)` fallback.
  * **Substitute:** Use `@Schemable()` on schemas and classes,
    `@Validate.optional()` / `@Validate.required()` / `@Validate.notNull()` for
    field presence, `/// @description ...` for field descriptions, and
    `@AckKey('...')` for wire-name overrides.
* **Removed redundant helpers & `StandardSchemaV1` (`#129`)**:
  * **Substitute:** `Ack.enumCodec(E.values)` $\rightarrow$ `Ack.enumValues(E.values)`.
  * **Substitute:** `registerAckModelTool(...)` $\rightarrow$
    `registerAckTool(..., input: Model.schema)`.
  * **Substitute:** `convertAckSchemaModelToBuilder(m)` $\rightarrow$
    `schema.toJsonSchemaBuilder()`.
  * **Substitute:** `StandardSchemaV1` $\rightarrow$ `AckSchema<Boundary, Runtime>`
    + `SchemaResult<T>`.
* **Sealed `SchemaError` & `AckSchema` hierarchies + decoder `Error` propagation (`#163`)**:
  `SchemaError` and `AckSchema` are now `sealed class`es for exhaustive pattern
  matching. `CodecSchema` rethrows programmer `Error`s during `parse` /
  `safeParse` (matching `encode` / `safeEncode`) and catches only `Exception`s
  as `SchemaTransformError`.
* **JSON Schema Draft 2020-12 default export & `format` annotation mode (`#171`, `#186`)**:
  `Ack.fromJsonSchema()` defaults to `assertFormats: false` (pass
  `assertFormats: true` or declare the `format-assertion` vocabulary to enforce
  format assertions). `toJsonSchema()`, `toSchemaModel()`, and
  `toJsonSchemaBuilder()` preserve imported Draft 2020-12 resources by default;
  use `toJsonSchemaDraft7()`, `toSchemaModelDraft7()`, or
  `toJsonSchemaBuilderDraft7()` when legacy Draft-07 lowering is needed.

### Added

* **`JsonMaybe<T>` tri-state presence (`#148`)**: `sealed class JsonMaybe<T>`
  (`JsonAbsent<T>`, `JsonValue<T>`) distinguishes omitted keys (`JsonAbsent`),
  explicit `null` (`JsonValue(null)`), and present values (`JsonValue(v)`) in
  `@Schemable()` class-first models for `PATCH` payloads.
* **Layered custom schema resolution (`#185`)**: Class-first `@Schemable()`
  fields resolve custom types via `@Schemable(schemas: [...])` (on classes,
  unions, or `library;` directives), type-owned `T.schema` / `T.schema<...>()`
  factories, or automatic detection of a unique top-level
  `AckSchema<Boundary, T>` in the current library.
* **Two-way `StringSchema` normalizers**: `.trim()`, `.toLowerCase()`, and
  `.toUpperCase()` execute in declaration order during both `parse` and `encode`,
  preserve `StringSchema` chaining, work in `@Schemable()` models, and export as
  `type: 'string'` without `'x-transformed': true`.
* **Full JSON Schema Draft 2020-12 runtime & `.schema.json` generator (`#167`, `#171`, `#186`)**:
  Supports `$dynamicRef`, `$dynamicAnchor`, `unevaluatedProperties`,
  `unevaluatedItems`, `prefixItems`, `dependentRequired`, `dependentSchemas`,
  `patternProperties`, `minContains`, `maxContains`, bundled offline 2020-12
  meta-schemas, and all 19 Draft 2020-12 formats. Opt-in
  `ack_generator:ack_json_schema` compiles `lib/**/*.schema.json` into
  `<name>.schema.dart` + `<name>.schema.g.dart`.

### Fixed

* Explicit Draft-7 export rejects unsupported Draft 2020-12 assertions rather
  than emitting keywords that Draft-7 validators ignore.
* Imported schema exports preserve JSON Pointer targets through retrieval URI
  aliases, share identical identified resources across composed imports, and
  preserve occurrence-level nullability and constraints (including source
  `allOf` when layering conflicting constraints).
* Preserve integral decimal length and item bounds in `.schema.json` generation,
  and use validated value models for Unicode regex patterns and named scalar
  unions.

## 1.7.1

* Keep the generator's JSON dependencies compatible with the supported Dart 3.9
  SDK, including clean builds in consumer packages.
* Align all five publishable packages at 1.7.1 without changing the public Dart
  API. Existing hosted dependency minimums remain compatible.

## 1.7.0

* Remove `ack_annotations`; annotations now ship in `ack` (`package:ack/ack.dart`,
  `package:ack/annotations.dart`, and `package:ack/format_annotations.dart`).
* Add `@Schemable()` as the unified annotation for schema-first and class-first
  generation; deprecate `@AckInfer()` and `@AckModel()` for removal in 2.0.0.
* Rename `@Pattern` to `@Matches` (keeping a deprecated `Pattern` alias in
  `package:ack/annotations.dart`) and remove the `json_annotation` re-export
  from `ack`.
* Auto-resolve class-first fields whose types declare a static `schema` (including
  extension types, enums, and generic `schema<A>()` factories), and generate a
  `static final schema` shorthand on schema-first models.
* Emit a typed `$ClassCopyWith<Class>` getter for `copyWith` on generated models,
  support explicit `description` options and `@description` doc tags (#175),
  require unique boundary items on constrained `Set` fields, and escape control
  characters in generated string literals (#164).
* Expand `Ack.fromJsonSchema()` with `multipleOf` (exact decimal division),
  `contains`, `if`/`then`/`else`, built-in string and numeric `format`
  assertions, `x-*` vendor extensions, Draft-07 `$schema` URIs, and
  `JsonSchemaValidationError` location diagnostics (`keyword`, `keywordLocation`,
  `documentUri`, `pointer`).
* **Breaking:** imported JSON Schema `pattern` expressions now compile in
  ECMA-262 Unicode mode (`u`); native `Ack.string().matches()` is unchanged.
* Speed up `safeParse`, `safeEncode`, `toJsonSchema()`, imported JSON Schema
  validation, and collection parse/encode results.
* Align all five publishable packages at 1.7.0 (`ack_generator` requires
  `ack: ^1.7.0`; adapter dependency minimums are unchanged).

## 1.6.2

* Restore import of Ack-exported JSON Schemas containing `pattern` and accept
  standard `propertyNames` constraints.
* Align all six publishable packages at 1.6.2 without changing the public Dart
  API. Existing hosted dependency minimums remain compatible.

See the core package changelog for supported keyword details and regex limits.

## 1.6.1

* Honor effective nullability consistently across unions, defaults, boundaries,
  codecs, object properties, and list-item validation.
* Propagate encoder `Error` objects through composite schemas without losing
  their original stack traces or trying another union branch.
* Keep runtime codec constraints out of exported wire schemas and report the
  omitted constraints as export warnings.
* Preserve inferred nullability through `.codec()`, `.transform()`, and the
  built-in codec factories without changing the public codec factory API.
* Align all six packages at 1.6.1.

These fixes include observable behavior changes. See the core package
changelog for compatibility details and migration guidance.

## 1.6.0

* Add strict draft 2020-12 import through `Ack.fromJsonSchema()`, including
  offline reference bundles, recursion, and immutable diagnostics.
* Verify the importer against 600 pinned upstream JSON Schema cases and
  selected A2UI v0.9 protocol schemas.
* Add bidirectional `json_schema_builder` integration with
  `Schema.toAckSchema()` and `AckSchema.toJsonSchemaBuilder()`.
* Align all six publishable packages at 1.6.0 and compare public APIs against
  1.5.0.

## 1.5.0

* Add `Ack.map(valueSchema)` and `MapSchema` for string-keyed JSON objects
  whose values share one schema; JSON Schema export emits
  `additionalProperties: <value schema>`.
* Infer class-first `Object`, `Object?`, `List<Object>`, and `Map<String, T>`
  fields, and accept `Ack.any()` and `Ack.map()` schema-first fields.
* `Ack.any()` parsing now returns a detached, recursively unmodifiable
  snapshot. `ack_generator` requires `ack: ^1.5.0`.
* Align all six publishable packages at 1.5.0; compare public APIs against 1.4.0.

## 1.4.0

* Add `@Optional()`, `@Required()`, and `@NotNull()` class-first field
  annotations so JSON key presence stays independent of null acceptance.
* Deprecate `AckField.presence` and `AckFieldPresence` for removal in 2.0.0.
* Fix class-first `copyWith` so optional non-nullable codec fields follow the
  constructor type and do not receive `null`.
* Align all six publishable packages at 1.4.0; compare public APIs against 1.3.0.

## 1.3.0

* Add `ack_mcp_dart` for MCP tool input schemas, defaults, codecs, refinements,
  typed model callbacks, and validation error results with exception redaction.
* Align all six publishable packages at 1.3.0; existing package APIs are unchanged.
* Use Melos 8.7 fixed versioning and a single workspace release tag, preserve
  compatible dependency minimums, and compare public APIs against 1.2.0.
* Support resumed publication by skipping versions already present on pub.dev;
  document manual first publication and OIDC setup for the new MCP adapter.

## 1.2.0

* **Deprecated:** `@AckType()` remains available with its Ack 1.1
  extension-type behavior frozen through 1.x, but it will be removed in
  Ack 2.0.0. Use `@AckInfer()` for schema-first models or `@AckModel()` for
  class-first models. Existing `*Type`, Map, `.args`, `parse`, `safeParse`,
  naming, and `.g.dart` contracts remain unchanged until removal.
* Add `@AckInfer()` for immutable schema-first models and retain
  `@AckModel()` for class-first schemas with private codecs and public
  UpperCamelCase schema facades.
* Isolate modern output in `.ack.dart` and `.ack.g.dart`, including
  cross-library model reuse and explicit rejection of mixed nested
  legacy/modern graphs.
* Generate copy/value APIs with collection-wrapper-independent equality,
  explicit-null clearing for nullable `copyWith` fields, and propagated
  `Error` objects that are not converted into validation failures.
* Align `uniqueItems` with Draft 7 numeric equality and fail generation on
  unsupported `JsonKey` behavior, mixed legacy fields, one-way transforms,
  and recursive class-first graphs across libraries.
* Normalize losslessly representable numeric inputs consistently across native
  and web runtimes, align deep numeric equality and hashing, and reject the
  native minimum integer from `.safe()`.
* Preserve original boundary values from generated class-first `wireSchema`
  facades while still validating nested codecs and models.
* Rename the pre-release class-first unknown-key API to
  `AckUnknownPropertyPolicy`, `unknownProperties`, and `captureField`; add
  `deepUnmodifiableJsonMap` and use it for generated captured-property maps.
* Enforce final class-first value types and fields, recursively freeze parsed
  class-first collections and captured extras, and use collision-safe private
  `copyWith` sentinels.
* Raise the Dart floor to 3.9 and pin `ack_generator` to Analyzer
  `>=10.0.0 <11.0.0`. Flutter packages now require Flutter 3.35.
* Align all published Ack packages on the coordinated 1.2.0 release line.

## 1.1.0 - 2026-07-12

* Fix validation edge cases, schema export consistency, schema immutability,
  generator diagnostics, and workspace/release tooling reliability.
* Bound lazy recursion through wrappers and fluent copies, align RFC date-time
  and IPv6 behavior, run root tooling tests in CI, prevent stale API reports,
  and avoid partial changelog updates when validation fails.
* **Behavior changes** (no API break): fail-fast schema construction, stricter
  `multipleOf`/IPv6/date-time validation, `toJsonSchema()` keyword merging, and
  generator rejection of nullable list elements. See the `ack` and
  `ack_generator` changelogs for per-package details and migration notes.

## 1.0.0 - 2026-06-26

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0) for details.

## 2026-03-02

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack` - `v1.0.0-beta.8`](#ack---v100-beta8)
 - [`ack_annotations` - `v1.0.0-beta.8`](#ack_annotations---v100-beta8)
 - [`ack_firebase_ai` - `v1.0.0-beta.8`](#ack_firebase_ai---v100-beta8)
 - [`ack_generator` - `v1.0.0-beta.8`](#ack_generator---v100-beta8)
 - [`ack_json_schema_builder` - `v1.0.0-beta.8`](#ack_json_schema_builder---v100-beta8)

---

#### `ack` - `v1.0.0-beta.8`

 - **REFACTOR**(schemas): centralize null/default handling and extract ObjectSchema helpers (#65).
 - **REFACTOR**: apply DRY improvements to schema classes (#53).
 - **REFACTOR**: deprecate withDescription in favor of describe (#46).
 - **REFACTOR**: consolidate JSON schema utilities and reduce duplication (#40).
 - **REFACTOR**: flatten constraints folder structure and add type prefixes (#28).
 - **REFACTOR**: modernize constraint switch statements to expressions (#27).
 - **REFACTOR**: simplify validation workflow by eliminating duplicate nullable handling (#17).
 - **REFACTOR**: Improved json-schema support (#9).
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline (#8).
 - **FIX**(generator): comprehensive fixes for primitives and correctness (#50).
 - **FIX**: critical error handling, documentation, and immutability improvements for 1.0.0 (#29).
 - **FEAT**(schemas): enforce Map-returning child schemas in discriminated unions (#67).
 - **FEAT**(schemas): implement value-based equality for schemas and constraints (#63).
 - **FEAT**: Firebase AI schema converter package and ACK improvements (#32).
 - **FEAT**: add date/datetime validation with min/max constraints (#26).
 - **FEAT**: add args getter for extension types with additionalProperties (#24).
 - **FEAT**: simplify API compatibility checking with Dart script (#14).
 - **FEAT**: prepare for 0.3.0-beta.1 release (#11).
 - **FEAT**: Add discriminated union schema support with pattern matching (#6).
 - **DOCS**: enhance documentation with detailed examples and error handling (#20).
 - **DOCS**: Fix API inconsistencies across all documentation (#12).

#### `ack_annotations` - `v1.0.0-beta.8`

 - **FIX**(generator): comprehensive fixes for primitives and correctness (#50).
 - **FEAT**: add custom name parameter to @AckType annotation (#22).
 - **DOCS**: Fix broken links and add missing API documentation (#57).

#### `ack_firebase_ai` - `v1.0.0-beta.8`

 - **REFACTOR**: consolidate JSON schema utilities and reduce duplication (#40).
 - **FIX**: preserve nullable metadata in firebase ai converter (#36).
 - **FEAT**: Firebase AI schema converter package and ACK improvements (#32).
 - **DOCS**(firebase_ai): remove package-level docs in favor of docs.page.

#### `ack_generator` - `v1.0.0-beta.8`

 - **REFACTOR**(schemas): centralize null/default handling and extract ObjectSchema helpers (#65).
 - **REFACTOR**: deprecate withDescription in favor of describe (#46).
 - **REFACTOR**: Update for analyzer >=7.x <9  API changes (#41).
 - **REFACTOR**: simplify validation workflow by eliminating duplicate nullable handling (#17).
 - **REFACTOR**: Improved json-schema support (#9).
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline (#8).
 - **FIX**(generator): comprehensive fixes for primitives and correctness (#50).
 - **FIX**(generator): resolve list element types with method chain modifiers (#60).
 - **FIX**(generator): support Ack.list(schemaRef) for typed list getters (#47).
 - **FIX**: Add field descriptions to generated schema output (#44).
 - **FEAT**(generator): support doc comments for schema descriptions (#61).
 - **FEAT**: add args getter for extension types with additionalProperties (#24).
 - **FEAT**: add custom name parameter to @AckType annotation (#22).
 - **FEAT**: Add dart_mappable integration for seamless field name synchronization (#10).
 - **FEAT**: Add discriminated union schema support with pattern matching (#6).
 - **DOCS**: Fix broken links and add missing API documentation (#57).
 - **DOCS**: Fix API inconsistencies across all documentation (#12).

#### `ack_json_schema_builder` - `v1.0.0-beta.8`

 - **REFACTOR**: consolidate JSON schema utilities and reduce duplication (#40).
 - **FIX**(generator): comprehensive fixes for primitives and correctness (#50).
 - **FIX**(ack_json_schema_builder): complete JSON schema conversion coverage (#45).
 - **FEAT**: add ack_json_schema_builder converter package (#37).


## 2025-10-09

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack` - `v1.0.0-beta.2`](#ack---v100-beta2)
 - [`ack_annotations` - `v1.0.0-beta.2`](#ack_annotations---v100-beta2)
 - [`ack_example` - `v1.0.0-beta.2`](#ack_example---v100-beta2)
 - [`ack_generator` - `v1.0.0-beta.2`](#ack_generator---v100-beta2)

---

#### `ack` - `v1.0.0-beta.2`

 - **REFACTOR**: simplify validation workflow by eliminating duplicate nullable handling ([#17](https://github.com/btwld/ack/issues/17)). ([71d694ab](https://github.com/btwld/ack/commit/71d694ab67286924de02c1a2fe9076e005775513))
 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: add args getter for extension types with additionalProperties ([#24](https://github.com/btwld/ack/issues/24)). ([3bf284ef](https://github.com/btwld/ack/commit/3bf284ef539c50150e52dbf0bf48061746abd739))
 - **FEAT**: simplify API compatibility checking with Dart script ([#14](https://github.com/btwld/ack/issues/14)). ([d309f2c2](https://github.com/btwld/ack/commit/d309f2c2b83cd3414bee9462f514fba3a5467aee))
 - **FEAT**: prepare for 0.3.0-beta.1 release ([#11](https://github.com/btwld/ack/issues/11)). ([af70b357](https://github.com/btwld/ack/commit/af70b35774f762a32b9c74a50262c101f92e4795))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))
 - **DOCS**: Fix API inconsistencies across all documentation ([#12](https://github.com/btwld/ack/issues/12)). ([2c57298b](https://github.com/btwld/ack/commit/2c57298b84436b5446fe5e532396e11841d31187))

#### `ack_annotations` - `v1.0.0-beta.2`

 - **FEAT**: add custom name parameter to @AckType annotation ([#22](https://github.com/btwld/ack/issues/22)). ([1f06e6c3](https://github.com/btwld/ack/commit/1f06e6c3ad71e6c7584b92c8398055b67f7680f0))

#### `ack_example` - `v1.0.0-beta.2`

 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: add args getter for extension types with additionalProperties ([#24](https://github.com/btwld/ack/issues/24)). ([3bf284ef](https://github.com/btwld/ack/commit/3bf284ef539c50150e52dbf0bf48061746abd739))
 - **FEAT**: Add dart_mappable integration for seamless field name synchronization ([#10](https://github.com/btwld/ack/issues/10)). ([66adc71c](https://github.com/btwld/ack/commit/66adc71c8a5fcdacd99aabc7dfa4458fd1501e91))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))

#### `ack_generator` - `v1.0.0-beta.2`

 - **REFACTOR**: simplify validation workflow by eliminating duplicate nullable handling ([#17](https://github.com/btwld/ack/issues/17)). ([71d694ab](https://github.com/btwld/ack/commit/71d694ab67286924de02c1a2fe9076e005775513))
 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: add args getter for extension types with additionalProperties ([#24](https://github.com/btwld/ack/issues/24)). ([3bf284ef](https://github.com/btwld/ack/commit/3bf284ef539c50150e52dbf0bf48061746abd739))
 - **FEAT**: add custom name parameter to @AckType annotation ([#22](https://github.com/btwld/ack/issues/22)). ([1f06e6c3](https://github.com/btwld/ack/commit/1f06e6c3ad71e6c7584b92c8398055b67f7680f0))
 - **FEAT**: Add dart_mappable integration for seamless field name synchronization ([#10](https://github.com/btwld/ack/issues/10)). ([66adc71c](https://github.com/btwld/ack/commit/66adc71c8a5fcdacd99aabc7dfa4458fd1501e91))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))
 - **DOCS**: Fix API inconsistencies across all documentation ([#12](https://github.com/btwld/ack/issues/12)). ([2c57298b](https://github.com/btwld/ack/commit/2c57298b84436b5446fe5e532396e11841d31187))


## 2025-10-02

### BREAKING CHANGES

**SchemaModel generation removed**

The `model: bool` parameter has been removed from `@AckModel` annotation. ACK now focuses exclusively on schema generation and validation. SchemaModel classes are no longer generated.

**Migration Guide:**

Before (with SchemaModel):
```dart
@AckModel(model: true)
class User {
  final String id;
  final String name;
}

// Usage
final userModel = UserSchemaModel();
final result = userModel.parse(data);
if (result.isOk) {
  final user = userModel.value!;
  print(user.name); // Type-safe access
}
```

After (schema-only):
```dart
@AckModel()
class User {
  final String id;
  final String name;
}

// Usage
final result = userSchema.parse(data) as Map<String, dynamic>;
print(result['name']); // Map access
```

**Removed:**
- `model` parameter from `@AckModel` annotation
- `SchemaModel` base class
- SchemaModel class generation (e.g., `ProductSchemaModel`)
- Part file generation (`.g.dart` files now standalone)

**Kept:**
- `@AckModel` annotation (required for schema generation)
- All validation features
- Discriminated types support
- Additional properties support
- All constraint annotations

---

Packages with breaking changes:

 - `ack` - Breaking changes to code generation
 - `ack_annotations` - Removed `model` parameter
 - `ack_generator` - Simplified to schema-only generation

---

## 2025-06-25

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack` - `v0.3.0-alpha.0`](#ack---v030-alpha0)
 - [`ack_example` - `v0.3.0-alpha.0`](#ack_example---v030-alpha0)

---

#### `ack` - `v0.3.0-alpha.0`

 - **REFACTOR**: simplify error handling and context management in validation classes. ([416bba23](https://github.com/btwld/ack/commit/416bba23b5f58cdc840be656e6c0f94769586d6f))
 - **REFACTOR**: update schema classes to use Constraint type for validation. ([00c1ebf6](https://github.com/btwld/ack/commit/00c1ebf683fae631984c9f72fa7b1952197f81fe))
 - **REFACTOR**: update schema classes for improved type handling and default value validation. ([8a3d1665](https://github.com/btwld/ack/commit/8a3d166549abaeb22a2ea3fd507d144d534ee164))
 - **REFACTOR**: enhance string constraints with JSON schema support. ([2c0f9755](https://github.com/btwld/ack/commit/2c0f9755b6b004ed8ab3182d55fff3d1028c6f70))
 - **REFACTOR**: enhance schema classes with refinements and improved validation handling. ([e4a82c83](https://github.com/btwld/ack/commit/e4a82c83d50a0bea2d6913c526d3cede60b77d82))
 - **REFACTOR**: enhance schema classes with improved type safety and nullability handling. ([190e4b6b](https://github.com/btwld/ack/commit/190e4b6b788866b1ecbba6f64cca259ec3e34aa7))
 - **REFACTOR**: enhance schema context and comparison constraints for improved clarity and functionality. ([7c315825](https://github.com/btwld/ack/commit/7c315825482e6ad7e1e10bbe494590b670f641ab))
 - **REFACTOR**: enhance schema classes with copy methods and improved validation handling. ([b99ae936](https://github.com/btwld/ack/commit/b99ae936f3db88208aa33400e8fea38136275d98))
 - **REFACTOR**: update validateValue methods to include SchemaContext for improved validation context. ([7842b384](https://github.com/btwld/ack/commit/7842b38431a5b6375896da9d2bc2dac1e9b58fd1))
 - **REFACTOR**: rename enumValues to enumString for consistency in pattern constraints. ([c6add4e9](https://github.com/btwld/ack/commit/c6add4e98d5fe74da1608fcbfbf4485d06d43e02))
 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: add comprehensive API documentation and extend schema capabilities. ([eaa77fc2](https://github.com/btwld/ack/commit/eaa77fc2b9338bf791ebc692926969af270e821e))
 - **FEAT**: introduce transformation capabilities in schema classes. ([0ec7e823](https://github.com/btwld/ack/commit/0ec7e82377f8c96b8a9e6660d23731eec5799b52))
 - **FEAT**: add PatternConstraint for custom pattern validation and refactor schemas for improved clarity. ([a1a88f84](https://github.com/btwld/ack/commit/a1a88f84130dd445dfee9c7c5d14e7307c916548))
 - **FEAT**: introduce comprehensive validation library with schemas and constraints. ([6fd97c4f](https://github.com/btwld/ack/commit/6fd97c4f8831c97ced097c4ff9bd9ce7d129ab3e))
 - **FEAT**: add enumValues method for consistent enum validation in StringSchema. ([bc682ba3](https://github.com/btwld/ack/commit/bc682ba3dd8ebb306e516e046d7385677caa2e02))
 - **FEAT**: add anyObject method to create ObjectSchema with additional properties. ([4fef6217](https://github.com/btwld/ack/commit/4fef62173deeb9ea302fb1d872cd850eda7d4df8))
 - **FEAT**: simplify API compatibility checking with Dart script ([#14](https://github.com/btwld/ack/issues/14)). ([d309f2c2](https://github.com/btwld/ack/commit/d309f2c2b83cd3414bee9462f514fba3a5467aee))
 - **FEAT**: prepare for 0.3.0-beta.1 release ([#11](https://github.com/btwld/ack/issues/11)). ([af70b357](https://github.com/btwld/ack/commit/af70b35774f762a32b9c74a50262c101f92e4795))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))
 - **DOCS**: Fix API inconsistencies across all documentation ([#12](https://github.com/btwld/ack/issues/12)). ([2c57298b](https://github.com/btwld/ack/commit/2c57298b84436b5446fe5e532396e11841d31187))

#### `ack_example` - `v0.3.0-alpha.0`

 - **REFACTOR**: rename AckFileGenerator to AckSchemaGenerator and update related references. ([d05360a9](https://github.com/btwld/ack/commit/d05360a9077efbe3e8bc589ef87939faf100ce44))
 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: Add dart_mappable integration for seamless field name synchronization ([#10](https://github.com/btwld/ack/issues/10)). ([66adc71c](https://github.com/btwld/ack/commit/66adc71c8a5fcdacd99aabc7dfa4458fd1501e91))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))

## 0.3.0-beta.1 (2025-06-19)

* See [release notes](https://github.com/btwld/ack/releases/tag/0.3.0-beta.1) for details.



## 2025-06-19

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack_example` - `v0.3.0-beta.1`](#ack_example---v030-beta1)

---

#### `ack_example` - `v0.3.0-beta.1`

 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: Add dart_mappable integration for seamless field name synchronization ([#10](https://github.com/btwld/ack/issues/10)). ([66adc71c](https://github.com/btwld/ack/commit/66adc71c8a5fcdacd99aabc7dfa4458fd1501e91))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))


## 2025-06-19

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack` - `v0.3.0-beta.1`](#ack---v030-beta1)
 - [`ack_example` - `v0.3.0-beta.2`](#ack_example---v030-beta2)

Packages with dependency updates only:

> Packages listed below depend on other packages in this workspace that have had changes. Their versions have been incremented to bump the minimum dependency versions of the packages they depend upon in this project.

 - `ack_example` - `v0.3.0-beta.2`

---

#### `ack` - `v0.3.0-beta.1`

 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: simplify API compatibility checking with Dart script ([#14](https://github.com/btwld/ack/issues/14)). ([d309f2c2](https://github.com/btwld/ack/commit/d309f2c2b83cd3414bee9462f514fba3a5467aee))
 - **FEAT**: prepare for 0.3.0-beta.1 release ([#11](https://github.com/btwld/ack/issues/11)). ([af70b357](https://github.com/btwld/ack/commit/af70b35774f762a32b9c74a50262c101f92e4795))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))
 - **DOCS**: Fix API inconsistencies across all documentation ([#12](https://github.com/btwld/ack/issues/12)). ([2c57298b](https://github.com/btwld/ack/commit/2c57298b84436b5446fe5e532396e11841d31187))

## 0.3.0-beta.1 (2025-06-19)

* See [release notes](https://github.com/btwld/ack/releases/tag/0.3.0-beta.1) for details.



## 2025-06-19

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack_example` - `v0.3.0-beta.1`](#ack_example---v030-beta1)

---

#### `ack_example` - `v0.3.0-beta.1`

 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: Add dart_mappable integration for seamless field name synchronization ([#10](https://github.com/btwld/ack/issues/10)). ([66adc71c](https://github.com/btwld/ack/commit/66adc71c8a5fcdacd99aabc7dfa4458fd1501e91))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))


## 2025-06-19

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack` - `v0.3.0-beta.1`](#ack---v030-beta1)
 - [`ack_example` - `v0.3.0-beta.2`](#ack_example---v030-beta2)

Packages with dependency updates only:

> Packages listed below depend on other packages in this workspace that have had changes. Their versions have been incremented to bump the minimum dependency versions of the packages they depend upon in this project.

 - `ack_example` - `v0.3.0-beta.2`

---

#### `ack` - `v0.3.0-beta.1`

 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: simplify API compatibility checking with Dart script ([#14](https://github.com/btwld/ack/issues/14)). ([d309f2c2](https://github.com/btwld/ack/commit/d309f2c2b83cd3414bee9462f514fba3a5467aee))
 - **FEAT**: prepare for 0.3.0-beta.1 release ([#11](https://github.com/btwld/ack/issues/11)). ([af70b357](https://github.com/btwld/ack/commit/af70b35774f762a32b9c74a50262c101f92e4795))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))
 - **DOCS**: Fix API inconsistencies across all documentation ([#12](https://github.com/btwld/ack/issues/12)). ([2c57298b](https://github.com/btwld/ack/commit/2c57298b84436b5446fe5e532396e11841d31187))

## 0.3.0-beta.1 (2025-06-19)

* See [release notes](https://github.com/btwld/ack/releases/tag/v0.3.0-beta.1) for details.



## 2025-06-19

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack_example` - `v0.3.0-beta.1`](#ack_example---v030-beta1)

---

#### `ack_example` - `v0.3.0-beta.1`

 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: Add dart_mappable integration for seamless field name synchronization ([#10](https://github.com/btwld/ack/issues/10)). ([66adc71c](https://github.com/btwld/ack/commit/66adc71c8a5fcdacd99aabc7dfa4458fd1501e91))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))


## 2025-06-19

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack` - `v0.3.0-beta.1`](#ack---v030-beta1)
 - [`ack_example` - `v0.3.0-beta.2`](#ack_example---v030-beta2)

Packages with dependency updates only:

> Packages listed below depend on other packages in this workspace that have had changes. Their versions have been incremented to bump the minimum dependency versions of the packages they depend upon in this project.

 - `ack_example` - `v0.3.0-beta.2`

---

#### `ack` - `v0.3.0-beta.1`

 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: simplify API compatibility checking with Dart script ([#14](https://github.com/btwld/ack/issues/14)). ([d309f2c2](https://github.com/btwld/ack/commit/d309f2c2b83cd3414bee9462f514fba3a5467aee))
 - **FEAT**: prepare for 0.3.0-beta.1 release ([#11](https://github.com/btwld/ack/issues/11)). ([af70b357](https://github.com/btwld/ack/commit/af70b35774f762a32b9c74a50262c101f92e4795))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))
 - **DOCS**: Fix API inconsistencies across all documentation ([#12](https://github.com/btwld/ack/issues/12)). ([2c57298b](https://github.com/btwld/ack/commit/2c57298b84436b5446fe5e532396e11841d31187))

## 0.3.0-beta.1 (2025-06-18)

* See [release notes](https://github.com/btwld/ack/releases/tag/v0.3.0-beta.1) for details.



## 2025-06-18

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack_example` - `v0.3.0-beta.1`](#ack_example---v030-beta1)

---

#### `ack_example` - `v0.3.0-beta.1`

 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: Add dart_mappable integration for seamless field name synchronization ([#10](https://github.com/btwld/ack/issues/10)). ([66adc71c](https://github.com/btwld/ack/commit/66adc71c8a5fcdacd99aabc7dfa4458fd1501e91))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))


## 2025-06-18

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack` - `v0.3.0-beta.1`](#ack---v030-beta1)
 - [`ack_example` - `v1.0.1`](#ack_example---v101)

Packages with dependency updates only:

> Packages listed below depend on other packages in this workspace that have had changes. Their versions have been incremented to bump the minimum dependency versions of the packages they depend upon in this project.

 - `ack_example` - `v1.0.1`

---

#### `ack` - `v0.3.0-beta.1`

 - **REFACTOR**: Improved json-schema support ([#9](https://github.com/btwld/ack/issues/9)). ([d4da5d94](https://github.com/btwld/ack/commit/d4da5d949a82a1ad5ab8000e97e897724aae5b60))
 - **REFACTOR**: consolidate constraint system and enhance validation pipeline ([#8](https://github.com/btwld/ack/issues/8)). ([e6161a39](https://github.com/btwld/ack/commit/e6161a390d21b15bd741d250c8c04def7ec60d5e))
 - **FEAT**: prepare for 0.3.0-beta.1 release ([#11](https://github.com/btwld/ack/issues/11)). ([af70b357](https://github.com/btwld/ack/commit/af70b35774f762a32b9c74a50262c101f92e4795))
 - **FEAT**: Add discriminated union schema support with pattern matching ([#6](https://github.com/btwld/ack/issues/6)). ([9c9aff3c](https://github.com/btwld/ack/commit/9c9aff3c7b0301b695e0bd768a7f07b5583bd2fe))

## 0.2.0-beta.1 (2025-05-03)

* See [release notes](https://github.com/btwld/ack/releases/tag/v0.2.0-beta.1) for details.



## 2025-05-03

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack` - `v0.2.0-beta.1`](#ack---v020-beta1)

---

#### `ack` - `v0.2.0-beta.1`

 - Bump "ack" to `0.2.0-beta.1`.


## 2025-05-02

### Changes

---

Packages with breaking changes:

 - There are no breaking changes in this release.

Packages with other changes:

 - [`ack` - `v0.2.0`](#ack---v020)

---

#### `ack` - `v0.2.0`

 - Bump "ack" to 0.2.0 with improved SchemaModel API and enhanced string validation

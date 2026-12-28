## 2.0.0-beta.7

* **Breaking:** Require `ack: ^2.0.0-beta.7`. A `.schema.json` file with a
  `$dynamicRef` cycle that never descends into an instance fails the build with
  an import error, also when it built before. The `ack` changelog describes
  which cycles it rejects.

## 2.0.0-beta.6

* Build a `.schema.json` file in `auto` mode when a definition is named after
  a `dart:core` declaration, such as `Error` or `Exception`, or when an inline
  object gets such a generated name, such as `StateError`. The build failed
  unless another rule already selected validated value models. The file now
  generates them, and `fallbackDiagnostics` gives the reason. The value model
  of a definition named `Error` keeps that name, as it does with
  `model_mode: validated`. A file with such a name that built before, because
  another rule selected value models, generates the same code. Its
  `fallbackDiagnostics` now give the name as the only reason, and a
  `Property name fallback` line in the header of its generated file is gone.
* Keep a description inside its generated doc comment. Text from a schema
  document could become code in the generated file: a description from a
  `.schema.json` file or a schema-first `.describe(...)` that contained a
  lone carriage return ended the `///` comment. A description now starts a
  new `///` line at each carriage return, line feed or pair of the two.
  Every other control character below U+0020 except the tab, and U+007F, is
  written as a space. The tab, U+0085, U+2028 and U+2029 do not end a Dart
  comment and are not replaced.
* Decode a class-first constructor default written as a conditional
  expression. A default such as `flag ? false : true` made a `bool` field
  decode to the wrong value, and a field of another type generated code that
  did not compile.
* End a generation error with its remedy. The error for an expression that
  the generator cannot read a schema from now says where it reads schemas
  from and how to rewrite the expression.
* Resolve repeated references to generated models faster by indexing
  declarations once per model graph. Import prefixes and visibility still
  apply to each reference.

## 2.0.0-beta.5

* Inspect `AckJsonSchemaLibrary.outputKind` and `fallbackDiagnostics` to
  see when automatic generation selects validated value models. Verbose
  builds report the first reason for each affected file.
* Report the file, keyword and error code for JSON Schema import failures.
* Resolve escaped definition names without confusing literal percent signs
  with spaces or slashes. Avoid collisions with user-defined resource IDs.
* Validate the root and every generated definition during generation.
  Preserve boolean schemas and inactive keywords when using supplied or
  nested dialects. IDs inside examples and defaults remain ordinary data.
* Generate list-root adapters using the schema's runtime type, including
  maps with non-nullable model values. Regenerate models after upgrading.
* Keep generated fields typed as `Role` for `Ack.enumValues<Enum>(Role.values)`.
  Lists that mix enum types still produce `Enum` fields. Convert broad aliases
  to typed model fields and avoid identity mappings when copying lists and sets.
* Apply collection rules such as `@HasMinItems(1)` to lists of models
  generated from schemas in the same build.
* Support sets of maps inside lists and `JsonMaybe` fields. Enforce Dart
  item nullability when a custom schema has its own defaults or null policy.
* Omit a missing `@IsNotNull()` field with an explicit null constructor
  default when encoding the model. Keep explicit nulls on nullable
  `@IsRequired()` fields with a non-null constructor default.
* Report nonpositive `@IsMultipleOf` divisors, recursive class-first union
  branches, duplicate discriminator values and reused schema-first branches
  during generation. Use a separate annotated alias for each discriminator.

## 2.0.0-beta.4

### Breaking

* **Breaking:** Explicit `caseStyle: AckCaseStyle.none` is rejected on
  top-level schema and library annotations. Omit the class-only option there.

* **Breaking:** A class-owned model `schema` must be a non-nullable
  `AckSchema` with the model as its runtime type and a boundary assignable
  to `Map<String, Object?>`. The generator reports incompatible declarations
  before emitting code.

* **Breaking:** A JSON Schema property whose wire spelling matches its model
  name can now generate a typed field when its Dart field name is distinct.
  Regenerate and update callers that used the previous value model.

* **Breaking:** Inherited constructor defaults from another library must use
  declarations visible to the generated part. Import the referenced names or
  give the super parameter an explicit default.

* **Breaking:** Reject schema-first field and discriminator names that shadow
  generated references such as `override` and `identical`.

* **Breaking:** Class-first sealed union bases and branches may declare a
  static `schema` only as a direct alias of their generated facade's schema.
  Apply custom validation at the union level or use a non-union model.

* **Breaking:** Use the configured shared part builder instead of the
  generator's old direct `ackModelBuilder` export.

* **Breaking:** Generated `Set<T>` fields reject duplicate JSON values.
  Their exported JSON Schemas include `uniqueItems: true`.
* **Breaking:** A stored discriminator uses its configured JSON key once.
  Schema-first discriminator getters use lowerCamelCase.

* **Breaking:** Generate lowerCamelCase Dart fields from schema-first JSON
  keys. One naming rule handles field names, discriminator getters, and inline
  JSON Schema type names. For example, `UserID` maps to `userId`, `URLs` maps
  to `urls`, and `ipv4Address` retains its case boundary. Inline type segments
  normalize acronyms too, such as `UserID` to `UserId`. Generation rejects keys
  containing non-ASCII letters and invalid or colliding Dart names. Wire keys
  keep their original spelling.

* **Breaking:** Generated helpers and nested fields enforce class-owned
  schema refinements (#263).

* **Breaking:** Annotated union branches inherit the base case style when
  their own style is omitted. Use `AckCaseStyle.none` to keep Dart names.
  The generator reads this distinction from the public nullable
  `Schemable.caseStyle` option.

* **Breaking:** Replace `@IsUrl()` with `@IsUri()` and regenerate model parts.
* **Breaking:** Remove the deprecated beta validation annotation aliases and
  their generic `kind` and `value` getters. Use the Is/Has rule annotations.
* **Breaking:** Raise the minimum supported Analyzer version to 13.3.0.

### Changed

* Clarify that generated string length rules count Unicode code points.
* Correct the import prefix in the nested schema-first model example.
* Document the generator installation command for Ack projects.

* Use the canonical Ack list constraint names in generator fixtures.
* Expand support to Analyzer 14.x and build 5.x. The generator can resolve
  with Freezed 4.0.3 and build_runner 2.17.1.

### Added

* Support `normalize_unicode: true` for international hostname and email
  format assertions in generated JSON Schema models.

### Fixed

* Generated `toJsonSchema()` and `toSchemaModel()` on a class-first facade
  export the class-owned `schema`, the same schema `parse` and `encode` use.
  A `.describe(...)` or an exportable constraint on that schema now appears in
  the export. A class-owned `schema` initializer that reads the facade's
  `toJsonSchema()` or `toSchemaModel()` now recurses; read
  `XSchema.schema.toJsonSchema()` or `XSchema.schema.toSchemaModel()` there
  instead. Keep a class-owned `schema` non-nullable: the facade's typed `parse`
  never returns `null`.

* Report a build error when `normalize_unicode: true` is enabled and
  `unorm_dart` is missing from the package resolution.

* Keep generated class-first runtime locals from capturing identifiers used
  by constructor defaults.

* Suggest `@Schemable()` in the build error when a union branch cannot resolve
  to a model.
* Document JSON converters for Ack model fields in json_serializable classes.

* Report invalid rule arguments on the annotated field, including non-integer
  arguments on integer fields, negative lengths, and invalid regular expressions.

* Derive UpperCamelCase model names for inline objects under snake_case keys.

* Qualify references to class statics in generated constructor defaults.
* Preserve short string interpolations when qualifying constructor defaults.
* Fall back to validated value models when JSON Schema property names collide
  in Dart, shadow generated references, or contain non-ASCII letters.
  Generated comments identify the properties that led to the fallback.
* Preserve constructor defaults inherited through super parameters, including
  defaults that refer to statics on the declaring class.

* Escape literal dollar signs and quotes in generated discriminator messages.

* Generated models compare declared fields and encode passthrough JSON
  correctly when field names overlap with generator parameters or locals.

## 2.0.0-beta.3

### Breaking

* **Breaking:** Require Dart `>=3.13.0` (Flutter `>=3.47.0`, which bundles
  Dart 3.13.0). Dart 3.13 adds the primary constructors that the class-first
  examples use. Apps on Flutter 3.41 to 3.46 cannot use Ack 2.0.
* Require `ack: ^2.0.0-beta.3`. Generation reads the `AckRule` types.

### Changed

* Read field and parameter rules by their `Is…`/`Has…` annotation type.
  Deprecated `Validate` constructors evaluate to the same annotations and
  generate identical code. `Validate.ipv4()` and `Validate.ipv6()` now
  generate `.ip(version: 4)` and `.ip(version: 6)`, the same constraints that
  `.ipv4()` and `.ipv6()` build. `Validate` is removed before Ack 2.0.0.
* Name the rule annotations, such as `@HasMinLength`, in diagnostics.
* Reject a static `fromJson` field or method that is not a
  `Model Function(Map<String, dynamic>)`, such as a `.parse` tear-off or
  another model's `fromJson`.
* Show `static final schema = <Name>Schema.schema;` in class-first examples
  instead of the private codec variable. Both forms generate the same code.
* Write the class-first examples with primary constructors and annotated
  declaring parameters. Classic constructors generate identical code.

## 2.0.0-beta.2

### Breaking

* **Breaking:** Non-nullable generated fields reject explicit JSON null even
  when they have constructor defaults. Nullable `T?` fields accept null unless
  marked `@Validate.notNull()`; omitted keys still use their defaults.
* **Breaking:** Null defaulted model fields now encode as the default through
  the property encoder. Regenerate model parts after upgrading both packages.
* Keep `@Validate.*`, including `@Validate.required()`, as the public annotation
  API. No new annotations are required.

### Changed

* Require `ack: ^2.0.0-beta.2` for the matching default/null contract.

### Fixed

* Apply generated field presence and nullability rules to custom schemas, even
  when their wrappers already supply defaults or optional/nullable flags.
  Export only defaults supplied by the field's own default policy.
* Emit one internal Ack field-policy helper instead of inline generic codecs.

* Interpolate field values in generated schema-first `toString()` output
  instead of printing the field references as literal text.
* Use runtime-validated value models for custom dialects so inactive vocabulary
  keywords retain annotation semantics instead of adding generated constraints.
* Use runtime-validated value models when supplied `documents` provide the
  source schema's own dialect, so the supplied vocabularies decide validation.
* Honor supplied dialect resources under alias URIs even when their JSON maps
  use dynamic or object key types, including bundled resources.
* Normalize and copy string-keyed JSON maps before preserve-mode widening so
  external and bundled resources retain unknown properties for parse and encode
  regardless of their declared map key types.
* Preserve exact integer bounds on generated number schemas beyond 2^53.

## 2.0.0-beta.1

### Breaking

* Infer JSON numbers in `Ack.preserveBoundary(Ack.map(...))` field values,
  including duration milliseconds, as `num`. A wire value keeps each number as
  decoded, and numeric schemas accept both `1` and `1.0`.

### Changed

* Require `ack: ^2.0.0-beta.1` so consumers receive the corrected runtime
  nullability, discriminated validation, and imported JSON Schema contracts.

### Fixed

* Validate inherited field names against an alias's final capture policy before
  generation, rejecting collisions with the additional-properties member.
* Reject unproven object-shape changes inside preserved boundaries, including
  aliases and fluent codecs, rather than copying opaque values as JSON.
* Preserve native codec boundary types when inferring the values of
  `Ack.preserveBoundary(Ack.map(...))` fields, including dates, datetimes,
  URIs, enums, explicit codec inputs and statically resolvable nonrecursive
  lazy schemas.
* Resolve preserved JSON boundary nullability through the same effective
  metadata as ordinary fields, including aliases and explicit flag overrides.
* Snapshot nested JSON collections held as `Object` or `Object?` in
  schema-first model constructors and `copyWith`. Reuse Ack's shared deep
  copier; constructors still do not validate data. Opaque codec runtime values
  retain their identity and container types.
* Allow built-in and contextual Dart keywords such as `required` as generated
  field, discriminator, and capture-member names without changing their JSON
  keys. Reserved words such as `class` remain rejected. Member validation now
  follows the analyzer's keyword classification rather than a fixed word list.
  `dynamic` remains rejected because it shadows the type in generated JSON
  methods, not because it is a reserved Dart word.
* Preserve schema flags and object policies when `copyWith` no-op `null`
  arguments are parenthesized.
* Infer `Ack.anyOf(...)` fields whose branches are all native JSON as JSON
  `Object` values, including list items and map values, without an
  `Ack.preserveBoundary(...)` wrapper. A branch may itself be an explicit
  `Ack.preserveBoundary(...)` wire view.
* Reject an `Ack.anyOf(...)` field with a codec, `Ack.instance<T>()`, model
  schema, or nullable branch, naming the field and the offending branch.
  `Ack.any()` and `Ack.anyOf(...)` model roots remain unsupported, including
  through type-erased aliases. Branches are proven from their static schema
  types and statically resolvable initializers. A custom method whose declared
  runtime type is `Object` or a JSON collection but that returns a codec cannot
  be detected.
* Preserve schema-first presence, nullability, and default-wrapper behavior
  through aliases and explicit constant flag overrides. Apply the outermost
  strict/passthrough policy to object models and aliases.
* Reject object shape-changing methods that cannot be modeled statically,
  instead of generating fields that disagree with the authored schema.
* Resolve same-build scalar, list, and codec model references using their
  actual runtime types, and generate valid codecs for nullable nested Sets.
* Diagnose value-model helper collisions, class/member name conflicts, and
  duplicate schema-first keys before emission. Resolve same-build models
  declared with annotated getters.
* Preserve application-generic argument nullability when selecting custom
  schemas, and substitute nested generic bounds before validating type-owned
  schema methods.

## 2.0.0-alpha.1

### Breaking

* Requires `ack: ^2.0.0-alpha.1`.
* **Single-pass `.g.dart` builder (`#189`)**: `ack_generator:ack_generator` is
  now a `SharedPartBuilder` that emits `<file>.g.dart` directly with generated
  `toJson()` / `fromJson()` helpers. The two-part `.ack.dart` and `.ack.g.dart`
  builders and runtime `json_serializable` delegation are removed. Replace
  `part '<file>.ack.dart';` and `part '<file>.ack.g.dart';` with a single
  `part '<file>.g.dart';`.
* Remove legacy `@AckType`, `@AckInfer`, `@AckModel`, `@AckField`, `*Type`
  extension-type model generation, top-level `@Optional` / `@Required` /
  `@NotNull` / constraint classes, and the legacy `@JsonKey(name: ...)` fallback
  in favor of `@Schemable()`, `@Validate.*`, and `@AckKey('...')` (`#188`, `#189`, `#191`).

### Added

* Support `@Validate.*` presence and constraint annotations (`@Validate.optional()`,
  `@Validate.required()`, `@Validate.notNull()`, `@Validate.notEmpty()` on
  `String`/`List`/`Set`, etc.) from `package:ack/ack.dart` across field
  declarations and primary/generative constructor parameters, as well as
  `static final schema = _<name>Schema;` on class-first models (`#191`).
* Support `JsonMaybe<T>` fields in `@Schemable()` class-first models for PATCH
  tri-state presence (`#148`).
* Support `@AckKey('...')` directly without `package:json_annotation` (`#189`).
* Support custom schema resolution on `@Schemable()` class fields via:
  1. `@Schemable(schemas: [...])` on the class, enclosing sealed union, current
     `library;` directive, or an imported `library;` directive
  2. Type-owned `T.schema` / `T.schema<...>()`
  3. Automatic detection of a unique top-level `AckSchema<Boundary, T>`
     variable, getter, or zero-argument function in the current library (`#185`).
* Support two-way `StringSchema` normalizers (`.trim()`, `.toLowerCase()`,
  `.toUpperCase()`) in schema-first `@Schemable()` models.
* Add `ack_generator:ack_json_schema` builder and `generateAckSchemaLibrary()`
  API: `ack_generator:ack_json_schema` emits `<name>.schema.dart` from
  `lib/**/*.schema.json` Draft 2020-12 documents, which
  `ack_generator:ack_generator` compiles into `<name>.schema.g.dart` typed
  models or validated value-model libraries (`#167`).
* Apply scalar `@Validate.*` constraints on `List` and `Set` fields and
  parameters to the items, alongside the collection's own constraints:
  `@Validate.min(1) @Validate.minItems(1) List<int>` infers
  `Ack.list(Ack.integer().min(1)).minItems(1)`.
* Resolve non-nullable `Object` fields through a class-level or union-level
  `@Schemable(schemas: [...])` entry whose schema targets `Object`; `Object?`
  fields still infer `Ack.any()`.

### Fixed

* Preserve integral decimal length and item bounds in JSON Schema generation.
  Use validated value models for Unicode regex patterns and named scalar unions
  that the typed model generator cannot represent faithfully.

## 1.7.1

### Fixed

* Bound `source_helper` below 1.4 so `json_serializable` 6.14 compiles on Dart 3.9
  through 3.11. Newer SDKs can still select `json_serializable` 6.15.

## 1.7.0

### Breaking

* Require `ack: ^1.7.0` and read annotations from `package:ack` (`ack_annotations`
  is removed). Regenerate models after upgrading (`@Schemable.generatedJson`
  replaces `@AckInfer.jsonSerializable`).
* Reject `JsonConverter` annotations on class-first models and fields so
  `json_serializable` cannot bypass Ack's runtime validation bridge.
* Change generated `copyWith` to a getter returning a typed
  `$ClassCopyWith<Class>` interface, turning mistyped arguments into
  compile-time errors while preserving `model.copyWith(field: value)` call sites
  and explicit `null` clearing.

### Added

* Support `@Schemable()` for both schema-first and class-first generation, and
  emit a `static final schema` shorthand on schema-first models.
* Auto-resolve fields whose types declare a static `schema` getter or generic
  `schema<A>()` factory (including extension types, enums, and per-type-argument
  schema parameters).
* Support explicit `description` options on `@Schemable` and `@AckField`,
  single-line `@description` doc tags, and string format annotations.
* Export shared type and constraint inference from
  `package:ack_generator/inference.dart`.

### Changed

* Require unique JSON boundary items (`uniqueItems: true`) on class-first `Set`
  fields with `@MinItems`, `@MaxItems`, or `@UniqueItems`.
* Emit `// ignore_for_file: type=lint` and `// coverage:ignore-file` headers and
  member doc comments in generated `.ack.dart` and `.ack.g.dart` parts.

### Fixed

* Fail generation with clear diagnostics when field/codec types are not visible
  in the annotated library, when numeric constraints are non-finite, when
  `@Schemable` options target the wrong declaration kind, or when
  `@AckField(schema:)` is generic or returns an incompatible schema type.
* Apply collection constraints on `Set<Set<T>>` to the outer set and escape
  control characters in all generated string literals (#164).

## 1.6.2

### Changed

* Align with the coordinated Ack 1.6.2 release. This package has no source or
  public API changes from 1.6.1; compatible dependency minimums are preserved.

## 1.6.1

### Changed

* Align with the coordinated Ack 1.6.1 release. This package has no source or
  public API changes from 1.6.0; compatible dependency minimums are preserved.

## 1.6.0

### Changed

* Align with the coordinated Ack 1.6 release; this package has no runtime or
  public API changes from 1.5.0.

## 1.5.0

### Added

* Infer open JSON class-first fields from their Dart types: `Object` →
  `Ack.any()`, `Object?` → `Ack.any().nullable()` (with the same presence
  annotations as `String?`), `List<Object>` → `Ack.list(Ack.any())`, and
  `Map<String, T>` → `Ack.map(<schema for T>)`, including
  `Map<String, Object?>`. `Map` fields no longer require `@AckField`, which
  still overrides an inferred schema. `dynamic`, `List<Object?>`, and
  non-`String` map keys stay rejected; the `dynamic` error now suggests
  `Object?`.
* Accept `Ack.any()` and `Ack.map(...)` schema-first fields, inferring
  `Object`/`Object?` and `Map<String, T>`. `Ack.any()` and `Ack.map()` model
  roots stay rejected, including when reached through a variable.

### Changed

* Require `ack: ^1.5.0`, because generated code now uses `Ack.map`.

### Fixed

* Omit the redundant `as Object?` cast in generated `copyWith` bodies for
  `Object?` fields.
* Infer nullable `Ack.map` values when the value schema is a variable declared
  with `.nullable()`, such as `Ack.map(nullableLabel)`.
* Keep generated code clean under `--fatal-infos`: fieldless class-first
  models no longer declare an unused `self` local, and nullable collection
  bridges use null-aware access.
* Generate compiling code for nullable class-first `Set<T>?` fields; the set
  codec now uses the non-null set type and presence adds nullability.

## 1.4.0

### Added

* Add `@Optional()`, `@Required()`, and `@NotNull()` class-first field
  annotations. Key presence stays separate from JSON null acceptance.

### Fixed

* Derive class-first `copyWith` nullability from the constructor parameter type
  so optional non-nullable codec fields compile and do not receive `null`.

### Deprecated

* Accept `@AckField(presence: ...)` during migration with a deprecation warning;
  reject conflicts with `@Optional()` / `@Required()`.

## 1.3.0

### Changed

* Align with the coordinated Ack 1.3 release introducing `ack_mcp_dart`;
  this package has no runtime or public API changes from 1.2.0.

## 1.2.0

### Added

* Add `@AckInfer()` schema-first immutable models with parse/JSON/copy/value
  APIs, named recursion, unions, codecs, defaults, nullability, additional
  properties, immutable collections, and cross-library composition.
* Add `@AckModel()` class-first generation with private backing codecs, public
  schema facades, constructor and field inference, unknown-property policies,
  sealed unions, generated mixins, and inferred static `fromJson` aliases.
* Add dedicated `.ack.dart` and `.ack.g.dart` builders so modern Ack output
  remains separate from legacy and ordinary `.g.dart` generators.

### Deprecated

* Deprecate the `@AckType()` generator path for removal in Ack 2.0.0. Use
  `@AckInfer()` for schema-first models or `@AckModel()` for class-first
  models. Existing Ack 1.1 output remains frozen and supported through 1.x.

### Compatibility

* Restore the Ack 1.1 `@AckType()` analyzer, emitter, tests, and
  `ack_generator` LibraryBuilder. Legacy `*Type`, Map, `.args`,
  `parse`, `safeParse`, naming, getter, union, transform, and additional
  property behavior is frozen until Ack 2.
* Allow unrelated legacy and modern declarations in one library. Reject nested
  graphs that cross the generator boundary with a located migration diagnostic.

### Fixed

* Decode constructor-normalized fields through the constructor parameter type.
* Emit strict-lint-compatible equality guards.
* Keep model equality independent of collection wrapper implementations and
  preserve propagated `Error` objects through runtime validation.
* Keep generated class-first `wireSchema` results in their original boundary
  representation when nested models, collections, enums, or codecs decode.
* Distinguish omitted `copyWith` arguments from explicit `null`, so nullable
  fields can be cleared in both schema-first and class-first models.
* Use a dedicated private sentinel type for nullable `copyWith` arguments so a
  consumer's `const Object()` cannot be mistaken for omission.
* Require concrete class-first models and branches plus all stored fields to be
  final, and recursively freeze parsed collections and captured extras.
* Generate `AckUnknownPropertyPolicy` / `unknownProperties` / `captureField`
  contracts and delegate captured-map snapshots to
  `deepUnmodifiableJsonMap` instead of emitting duplicate recursive helpers.
* Reject unsupported `JsonKey` options and parameter placement, cross-library
  class-first cycles, direct one-way transforms beneath codecs, and legacy
  object fields whose schema expressions cannot be analyzed.
* Reject nullable collection elements consistently for modern schema-first,
  resolved class-first, and same-build future-generated model paths while
  preserving direct nullable fields and explicit `@AckField` codecs.
* Validate generated model/facade visibility through import and barrel export
  combinators, allow valid split imports, and reject cross-direction generated
  class/facade name collisions before emission.
* Use Analyzer 10's typed argument AST APIs instead of dynamic compatibility
  fallbacks outside the declared Analyzer support range.

### Changed

* Raise the Dart floor to 3.9 and constrain Analyzer to
  `>=10.0.0 <11.0.0`.

### Migration

* To opt in a connected legacy graph, rename `@AckType()` to `@AckInfer()`,
  add `.ack.dart` and `.ack.g.dart`, replace `*Type`/Map access with the
  immutable class API, then use `fromJson`/`toJson` at the JSON boundary.
* Keep `@AckType()` and `.g.dart` unchanged when migration is not desired.

## 1.1.0

### Changed

* Use the current source_gen generation error type and keep diagnostic output in
  the build pipeline instead of writing undeclared debug files.
* Remove obsolete exploratory and golden-test utilities.

### Behavior changes

* Reject direct and referenced nullable list element schemas during generation,
  matching the runtime schema contract. *(migration: a previously-succeeding
  `Ack.list(x.nullable())` build now fails; put nullability on the list with
  `Ack.list(x).nullable()`.)*

## 1.0.1

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.1) for details.

## 1.0.0

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0) for details.

## 1.0.0-beta.12

### Breaking

* Remove class-based schema generation. `ack_generator` now supports only
  top-level `@AckType()` schema variables and getters.

## 1.0.0-beta.11

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.11) for details.

## 1.0.0-beta.10

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.10) for details.

## 1.0.0-beta.9

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.9) for details.

## 1.0.0-beta.8

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.8) for details.

## 1.0.0-beta.7

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.7) for details.

## 1.0.0-beta.6

### Bug Fixes

* **Primitives**: Comprehensive fixes for primitives and correctness (#50).

### Improvements

* **Analyzer**: Refactored field analyzer, model analyzer, and schema AST analyzer for correctness (#50).
* **Builders**: Improved type builder, field builder, and schema builder (#50).
* **Generator**: Centralized null/default handling in generator output (#65).
* **AckType factories**: Generate direct `schema.parseAs(...)` / `schema.safeParseAs(...)` calls and stop emitting `_$ackParse` / `_$ackSafeParse` helpers.

## 1.0.0-beta.5 (2026-01-14)

### Features

* **Doc comments**: Support doc comments for schema descriptions (#61). Field and class doc comments are now used to populate schema descriptions.

### Bug Fixes

* **List types**: Resolve list element types with method chain modifiers (#60). Fixed type resolution for complex list schemas with chained method calls.
* **AckType casts**: Fix @AckType schema ref casts and improve nested schema handling (#59).

### Improvements

* **Dependencies**: Updated `ack`, `ack_annotations`, `meta` and `test` dependencies to latest versions (#56).

## 1.0.0-beta.4 (2025-12-29)

### Bug Fixes

* **Primitives**: Comprehensive fixes for primitive schema generation and correctness.
* **Typed list getters**: Support `Ack.list(schemaRef)` for typed list getters (#47).
* **Field descriptions**: Add field descriptions to generated schema output (#44).
* **Extension types**: Generate extension types for all AckType schemas; skip for nullable AckType schemas.

### Improvements

* **Circular dependency handling**: Improved circular dependency handling and reduced duplication.
* **Analyzer compatibility**: Updated for analyzer >=7.x <9 API changes (#41).
* **Consolidated naming utilities**: Removed duplicate naming utility functions.
* **Documentation**: Fixed stale documentation for extension type generation.

## 1.0.0-beta.3 (2025-10-27)

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.3) for details.

## 1.0.0-beta.2 (2025-10-09)

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.2) for details.

## 1.0.0-beta.1 (2025-10-06)

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.1) for details.

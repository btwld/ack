## 2.0.0-beta.7

* `Ack.fromJsonSchema` throws `JsonSchemaImportException` with the code
  `nonproductive_reference_cycle` for a `$dynamicRef` cycle that closes through
  a `$dynamicAnchor` of the same name in another schema resource. It used to
  throw `StackOverflowError`, which `on Exception` and
  `on JsonSchemaImportException` handlers do not catch.
* **Breaking:** The check follows every anchor of that name in the schema and
  does not evaluate conditions, so it also rejects schemas that imported
  before. In some, only certain values reached the cycle, for example behind
  `if`/`then` or under an optional property, and those values threw
  `StackOverflowError`. In others no value reached it, for example because an
  outer anchor of the same name replaces the one that closes the cycle.

## 2.0.0-beta.6

* **Breaking:** An object that allows additional properties validates each
  unknown value like a property declared `Ack.any().nullable()`. Parse and
  encode now fail for a value that is not JSON-safe, that contains itself, or
  that exceeds the collection depth limit, and report the failure under the
  property's path. Parsing returns a detached, unmodifiable copy of each
  unknown value, so changing a nested unknown value of a parse result throws
  `UnsupportedError`.
* **Breaking:** A generated model that captures unknown properties reports a
  cyclic or too deeply nested value as a validation failure, an
  `AckException` from `parse`, where it threw `ArgumentError` before. A
  value that is not JSON-safe fails the same way, and `toJson()` throws
  `AckException` for one given to the constructor.
* **Breaking:** `Ack.string().uri()` and `Ack.uri()` reject a string that
  contains an ASCII control character (U+0000 to U+001F, or U+007F), such as
  a URI that ends with a newline. Nothing else is stricter, and the JSON
  Schema output is unchanged.
* **Breaking:** Report a missing required property or a missing discriminator
  without reading the input. A deeply nested body with a missing key no longer
  makes `safeParse` throw `StackOverflowError`. The `ConstraintError` of these
  failures has no `context`, so `toMap()` and `AckException.toJson()` no
  longer include `context.inputValue` and `context.stringValue` for them.
  The message, the constraint key and the path are unchanged.
* **Breaking:** `SchemaError.toErrorString()` prints a carriage return or line
  feed as `\r` or `\n`, like `toString()`, so the text stays on one line.
* Handle a map key named `hasOwnProperty` in JavaScript compiled by dart2js.
  `safeParse` and `safeEncode` threw `NoSuchMethodError` there for an object
  schema that declares a property of that name, for a discriminated union
  with a branch or a discriminator key of that name, and for a default that
  holds such a key. When an input carried the key, a discriminated union,
  `Ack.preserveBoundary`, `Ack.any()`, `deepUnmodifiableCopy` and
  `deepUnmodifiableJsonMap` threw or returned a map that threw on every
  lookup. The cause is the constant map that the SDK's `Map.unmodifiable`
  builds on that platform, which Ack no longer uses. These maps are now an
  `UnmodifiableMapView` there, as on the VM, which is unaffected. A map
  field of a generated model is still built with `Map.unmodifiable`, in the
  generated code, and keeps the defect: a lookup in it throws when it holds
  that key.
* Reduce allocations when parsing and encoding collections, objects and
  codecs. Convert common numeric values without allocating large integers.
* Look up enum labels faster and build deeply nested error paths in one pass.
* Settle `minLength`, `maxLength` and `length` from a string's UTF-16 length
  when it decides the rule. A rule counts code points at most once, when the
  length does not decide it or when the string fails and the message reports
  the count.
* Return the map of a plain object branch from a discriminated union without
  rebuilding it, which speeds up parsing and encoding such a union. A
  refinement on that branch receives the map that parse returns, and on
  JavaScript that map is an `UnmodifiableMapView`.
* Decode `Ack.date()` and `Ack.uri()` with the parse that validated the
  string, where each parsed it twice.
* Track evaluated JSON Schema properties and items only when a rule needs
  them. Avoid repeated walks of nested schemas during export.

### Internal

* 43 members of the schema classes are `@internal` where they were
  `@protected`: the lifecycle members and shared helpers of `AckSchema`
  (`parseWithContext`, `validateRuntimeWithContext`, `encodeWithContext`,
  `applyConstraintsAndRefinements`, `encodeAsBoundary`, `failNonNullable`,
  `failNonNullableEncode`, `handleNullInput`, `acceptsNull`, `schemaType`,
  `baseFieldsEqual` and `baseFieldsHashCode`) and the 31 overrides that
  carried the annotation. Where a call from outside the package got the
  analyzer warning `invalid_use_of_protected_member`, it now gets
  `invalid_use_of_internal_member`. No member is renamed or removed.

## 2.0.0-beta.5

* Apply the same defaults and optional field omissions when validating nested
  objects for encoding as when encoding them directly. Lazy refinements now
  see validated values through collections, defaults, unions and codecs.
  Parent checks see the selected union branch’s normalized value. Object
  fields share the child's encoding pass, reducing repeated validation.
* Preserve nested map and list types when reading structural defaults,
  including through lazy schemas and fresh copies of mutable defaults.
  Detect recursive lazy aliases when reading defaults. Retain URI and duration
  value types in map snapshots. Reading an unsupported opaque default reports
  `UnsupportedError` with guidance to use a structural schema.
* Escape lazy definition names in JSON Schema URI fragments and keep the
  dialect declaration at the root of nullable wrappers.

## 2.0.0-beta.4

* Document the stable URI, list, string length, date codec, constraint error,
  and JSON Schema export behavior in the guides and agent skills.
* List the MCP adapter among the related packages.

### Breaking

* **Breaking:** The public `AckRawSchemaModel` constructor no longer accepts
  the importer’s internal schema index.

* **Breaking:** Imported `email` and `idn-email` format assertions now
  reject malformed quoting in the local part.

* **Breaking:** Draft-7 import rejects `dependencies` with
  `unsupported_keyword` instead of silently ignoring the assertion.
  Draft-7 lowering also rejects `dependencies` in imported 2020-12 schemas
  and reports the keyword's JSON Pointer.

* **Breaking:** `Schemable.caseStyle` is now an `AckCaseStyle?`. An omitted
  style is null. Use `AckCaseStyle.none` for an explicit override.

* **Breaking:** Annotated union branches inherit the base case style when
  their own style is omitted. Use `AckCaseStyle.none` to keep Dart names.

* **Breaking:** `SchemaContext` is a `base` class and `createChild` is internal.
  Read the context from `SchemaError.context` when handling validation errors.

* **Breaking:** `SchemaContext.transparent` is private. Ack creates transparent
  contexts when validating wrapper schemas.

* **Breaking:** Use `constrain(constraint)` to attach a custom constraint.
  `withConstraint` and `withConstraints` are now marked `@internal`.
  Chain `constrain` calls to attach multiple constraints.

* **Breaking:** `copyWith` and `withRuntimeConfig` reject replacement
  constraints that lack a `Validator` and snapshot the supplied list.

* **Breaking:** Replace `StringSchema.url()` with `uri()`, and `@IsUrl()` with
  `@IsUri()`. URI validation and JSON Schema output are unchanged.

* **Breaking:** `AckSchemaModel.finishTypeJson` and `finishCompositionJson`
  are private. `withJsonSchemaKeywords` remains callable and is marked
  `@internal`. Render public models with `toJsonSchema()`.

* **Breaking:** Both public annotation entry points export the same concrete
  rules. The base `AckRule` type is internal.

* **Breaking:** Update code to match the renamed built-in constraint keys.
  `string.startsWith` → `string_starts_with`,
  `string.endsWith` → `string_ends_with`,
  `string.ip` → `string_ip`,
  `list.unique` → `list_unique_items`,
  `number.isFinite` → `number_finite`,
  `integer.isSafe` → `number_safe_integer`, and
  `string_format_time` → `string_time`.

* **Breaking:** Use `minItems`, `maxItems`, `length`, and `notEmpty` for
  lists. The duplicate list method names are removed.

* **Breaking:** Schema equality requires identical generic type arguments,
  including for discriminated object schemas. Default collections are
  snapshotted at construction and compared deeply.

* **Breaking:** `withConstraint` and `withConstraints` reject constraints
  that lack a matching validator, consistent with `constrain`.

* **Breaking:** Object shape operations reject refined operands. Use
  `pick`, `omit`, `partial`, `merge`, or `extend` before calling `refine`.

* **Breaking:** `SchemaError.toString()` prints one `path: message` line
  per failure, including `#:` for root errors. It identifies callbacks that
  threw while omitting raw input, exception text, and stack traces.

* **Breaking:** String `contains` checks for a literal substring and exports
  an escaped JSON Schema pattern. Use `matches` for regular expressions.

* **Breaking:** Root errors use the schema type name on every platform.
  `anyof` becomes `anyOf`, `double` becomes `number`, and `boundary` becomes
  `object`. Lists use `array` and the date-time codec uses `string`.
  The `debugName` override still applies.

* **Breaking:** Parse and encode allow up to 100 nested collections along
  the paths they traverse. A depth violation reports `max_collection_depth`
  at the offending path. Each `Ack.lazy` invocation restarts the limit, so
  a single recursive reference can traverse up to `maxDepth * 100` nested
  collections through its invocations. The Dart call stack can overflow
  before those limits. `deepUnmodifiableCopy` and `deepUnmodifiableJsonMap`
  throw `ArgumentError` for cycles or excessive depth.

* **Breaking:** `Ack.string().time()` exports a pattern for its
  `HH:MM:SS` rule. Re-imported schemas now accept the same times as
  the native rule, including when format assertions are enabled.

* **Breaking:** String `minLength`, `maxLength`, and `length` count Unicode
  code points, which matches JSON Schema. A supplementary character such as
  `😀` counts as one.

* **Breaking:** Remove the deprecated beta validation annotation aliases and
  their generic `kind` and `value` getters. Use the Is/Has rule annotations.

* **Breaking:** International hostname and email format checks no longer
  apply NFKC normalization by default. Pass `unicodeNormalizer: nfkc` from
  `package:unorm_dart` to `Ack.fromJsonSchema()` to keep the earlier
  behavior. Without it, Unicode labels are checked as given: full-width forms
  that need mapping fail, and labels that are not in normalized form can
  pass. This includes `xn--` A-labels in plain `hostname` and `email` values.
  Other ASCII hostnames and email addresses are not affected.

* **Breaking:** International hostname and email domain assertions lowercase
  ASCII letters only. After optional NFKC normalization, non-ASCII uppercase
  letters disallowed by IDNA2008 are rejected on every platform. IDNA-valid
  Cherokee letters remain valid.

* **Breaking:** An object field with `withDefault` before a transform or
  codec is omitted from the exported JSON Schema `required` list.

### Changed

* Document trusted sources and validator reuse for JSON Schema imports, the
  default Draft 2020-12 dialect, and when imports can overflow the stack.

* Document the ordering, escaping, and rebasing of schema-model warning paths.

* Clarify that NFKC maps compatibility forms and IDNA case mapping only
  lowercases ASCII letters.

* Support `AckSchema.forGeneratedField<B, R>` as a generated-code entry point
  returning `AckSchema<B, R>`.

* Keep wrapper context path handling internal. Empty JSON member keys
  still appear as empty tokens in validation paths.

* `safeParseAs` accepts a mapper that returns `null` and returns a successful
  result with that value.

* Remove the `punycoder` and `unorm_dart` dependencies. Ack now has only
  `meta` and `collection` as runtime dependencies. Punycode conversion for
  `xn--` labels is built in.

### Fixed

* Document the 1.x migration for boundary schemas, final types, defaults,
  and the new Dart and Flutter SDK floors.

* Show the root schema error name and JSON Pointer in the error-handling guide.

* Compile public Dart examples and correct nullable result access.
* Check every public Dart fence and correct examples for optional fields, JSON
  encoding, custom constraints, nested models, and Flutter form submission.

* Show the actual JSON Schema export and explain unknown keyword handling.

* Use a validation error’s message as Flutter form error text.

* Show field-level validation output in the quickstart and package example.

* Document that a non-UTC datetime fails with `SchemaValidationError`.

* Collect nested JSON Schema export warnings with JSON Pointers through
  `AckSchemaModel.allWarnings`, including warnings from nullable branches and
  lazy definitions.
* Export nullable raw schema models without a resource ID, and clarify why
  an imported nullable item schema cannot be passed to `Ack.list`.
* Rewrite local references in nullable raw schema models created with the public
  constructor, including recursive references and resource IDs ending in `#`.

* Accept year `0000` in imported `date` assertions, matching `date-time`.

* Preserve format annotations when lowering an imported schema to Draft-7.
  An asserted format reports its keyword and JSON Pointer.
* Include the retrieval URI in Draft-7 lowering errors for external documents
  and report unsupported property conversions with a single error prefix.

* Export `Ack.string().ip()` with `anyOf` so valid IPv4 and IPv6 addresses
  pass when `format` is an annotation.

* Reject hostname labels over 63 Unicode code points before Punycode
  conversion in hostname and email format assertions.

* Clarify that exhaustive switches are supported for `SchemaError`. A switch
  over the public `AckSchema` types needs a fallback branch.

* Export `SchemaOperation` so callers can read and set `SchemaContext.operation`.

* Snapshot collection defaults at construction and cache validation on
  first resolution. Invalid defaults return validation failures when used.
  `DefaultSchema.defaultValue` exposes the detached snapshot. Collection
  results preserve typed, unmodifiable collections returned by runtime
  validation. Opaque collections that require a mutable copy remain
  detached across resolutions.

* Preserve branch defaults when injecting discriminators into union schemas.

* Preserve wire values that were successfully validated by a deeper
  `Ack.lazy` schema.

* Reuse the effective discriminator branches across parse and encode calls.

* `AckModelAdapter.safeParse` preserves successful null results from a
  nullable source schema. The non-nullable `parse` helper reports an
  `AckException` when a null result cannot construct a model.

* Compare JSON objects by key lookup for unique items and imported constants,
  avoiding quadratic scans of large maps with different key orders.

* Use exact decimal `multipleOf` arithmetic for large numbers on the web,
  matching the VM. Document the exact comparison for doubles.

* `SchemaError.toMap()` and `AckException.toJson()` include a `cause` field
  containing the cause's text or `null`. `toJson()` returns structured JSON
  even when a value or constraint context has no JSON representation.

* Apply input defaults through codecs and transforms, including omitted
  object fields. Object encoding resolves a codec's default through both
  its decoder and its encoder. An omitted optional one-way transform field
  stays absent on encode, and a nullable one-way transform field preserves
  explicit `null`.

* Allow dates that begin after midnight because of a time zone transition.
  The `Ack.date()` codec and its bounds use the value returned by the local
  `DateTime(year, month, day)` constructor.

* Object and discriminated object constraints and refinements receive
  validated runtime values during encoding, including coerced numbers and
  typed nested collections.
* `encode` and `safeEncode` validate untyped nested lists and maps, including
  collections from `jsonDecode`, and apply numeric coercions in nested schemas
  on both the VM and the web.
* Discriminated object encoding accepts untyped nested maps with string keys.
* Encoding through an `anyOf` branch applies its constraints and normalizers
  in declaration order. For example, `Ack.string().minLength(2).trim()`
  encodes `' x '` as `'x'`.

* Report a nonproductive JSON Schema reference cycle at the `$ref` that
  closes it. The diagnostic pointer no longer names a `$ref` on the schema
  the reference points to when that schema does not contain one.
* Keep an empty-string member key in error paths as the JSON Pointer `#/`.
  Wrapper contexts such as anyOf, lazy, boundary, and discriminated objects
  still add no path segment.

### Internal

* Add the `@internal` constructor `AckRawSchemaModel.indexed` for resources
  already indexed by the JSON Schema importer.

## 2.0.0-beta.3

### Breaking

* **Breaking:** Require Dart `>=3.13.0` (Flutter `>=3.47.0`, which bundles
  Dart 3.13.0). Dart 3.13 adds the primary constructors that the class-first
  examples use. Apps on Flutter 3.41 to 3.46 cannot use Ack 2.0.

### Added

* Add top-level rule annotations: `Is…` says what a value is and `Has…` says
  a bound or property it has. `@IsOptional`, `@IsRequired`, `@IsNotNull`,
  `@HasMin`, `@HasMax`, `@IsMultipleOf`, `@IsPositive`, `@IsNegative`,
  `@HasMinLength`, `@HasMaxLength`, `@HasMatch`, `@IsNotEmpty`, `@IsEmail`,
  `@IsUrl`, `@IsUri`, `@IsUuid`, `@IsDate`, `@IsDateTime`, `@IsIp`,
  `@HasMinItems`, `@HasMaxItems`, and `@HasUniqueItems` keep the semantics of
  the matching `Validate` constructors. `ipv4()` and `ipv6()` become
  `@IsIp(version: 4)` and `@IsIp(version: 6)`.

### Deprecated

* Deprecate `Validate`, including the class. Each constructor redirects to
  its rule annotation and names that replacement. `kind` and `value` stay
  visible on those rules until `Validate` is removed before Ack 2.0.0.

## 2.0.0-beta.2

### Breaking

* **Breaking:** Object property defaults now fill omitted keys. A present JSON
  `null` is rejected unless the property accepts null; use
  `.nullable().withDefault(value)` to parse a present null as the default.
  Direct parsing with a defaulted schema still resolves `parse(null)`.
* **Breaking:** Object encoding substitutes the validated, encoded default for
  missing or null defaulted fields. Nullable fields without defaults retain
  their existing null behavior.
* **Breaking:** `ConstraintError`, `DurationConstraint`, `AckException`, `Ok`,
  and `Fail` are now `final`, so code outside Ack can no longer implement or
  extend them.

### Fixed

* Validate nested objects as they encode, avoiding repeated subtree checks
  between directly nested objects while observing nested changes made by
  earlier sibling encoders.
* Build imported schema locations from shared pointer segments, avoiding
  repeated ancestor-string copies during deeply nested compilation.
* Reuse the standard meta-schema index across imports while keeping compiled
  references and format assertions isolated to each schema.
* Deduplicate imported enum values with JSON equality and hashing, preserving
  first occurrences while keeping compilation linear in enum size.
* Check IDNA label-wide contextual rules in one pass, avoiding repeated scans
  for Japanese-script presence and mixed Arabic digit families.
  Encoded label length is still checked after punycode conversion.
* Reject malformed supplementary punycode input as a format failure during
  parsing and encoding instead of allowing decoder range errors to escape.
* Keep generated field defaults separate from defaults inside custom schemas;
  exported properties reflect the field's own presence and default policy.
* Apply IDNA ContextO rules using Unicode Script properties, including
  supplementary Han and Katakana extensions while excluding Common and
  Inherited characters from the Japanese-script condition.
* Validate internationalized hostname and email labels against the complete
  IANA IDNA2008 repertoire pinned to Unicode 12.0.0, rejecting disallowed and
  unassigned code points with matching Unicode contextual and Bidi data.
* Enforce RFC 5892 ContextJ using Unicode joining types and Virama data,
  including transparent marks in internationalized hostname and email labels.
* Enforce RFC 5893 Bidi rules using Unicode classes for internationalized
  hostnames and email domains, including decoded punycode labels.
* Preserve nested resource dialects for JSON pointers targeting schemas in
  extension containers, matching resource URI references during parse and encode.
* Reject a second unescaped fragment delimiter in URI and IRI formats.
* Accept colons in relative URI and IRI queries, fragments, and later path
  segments while rejecting them in a relative first path segment.
* Enforce RFC 3987 Unicode ranges for IRI format assertions, allowing private-use
  code points only in queries and rejecting forbidden code points.
* Accept line terminators in relative JSON pointer reference tokens.
* Validate plain ASCII hostname labels under RFC 1123, allowing internal
  double hyphens while retaining IDNA checks for internationalized labels.

## 2.0.0-beta.1

### Breaking

* Restrict `Ack.preserveBoundary` to JSON-object schemas
  (`AckSchema<JsonMap, R>`), such as objects, maps, discriminated unions, and
  lazy, default, or codec wrappers over them. `BoundarySchema` no longer takes
  a type argument. Compose list wire views as `Ack.list(X.wireSchema)`, and use
  a codec's input schema, such as `Ack.string().datetime()`, for a scalar.
* Return a detached, recursively unmodifiable copy of the input map from
  `BoundarySchema` parse, runtime validation, and encode instead of the
  caller's map instance.

### Fixed

* Accept union-owned discriminators in strict map-backed codec outputs while
  preserving declared discriminator rules and rejecting unrelated extra keys.
  Already-permissive intermediate outputs retain their policies and values.
  Lazy outputs preserve round trips, deferred resolution and recursion limits.
* Expose the shared `deepUnmodifiableCopy` helper for generated immutable
  constructors. It snapshots nested collections without validating data or
  changing opaque noncollection objects.
* Honor explicit boundary-wrapper nullability consistently during parse and
  encode. Preserve non-null restrictions on wrappers and lazy references when
  exporting nullable primitives, unions, and imported JSON Schema resources.
* Validate discriminated codec output against its selected map branch or a
  matching typed runtime branch, including required fields and refinements,
  without decoding runtime values again or adding encode callback passes.
* Reject duration millisecond inputs that overflow the platform's `Duration`
  representation instead of silently decoding to a different duration.
* Respect custom JSON Schema vocabularies during import and export: keep
  inactive keywords inert, preserve annotation payloads and explicit format
  assertions, and apply fluent nullability under an active assertion dialect.
  Identical caller-supplied standard meta-schemas can replace offline fallbacks
  without relaxing duplicate-ID checks between caller resources.
* Discover selected custom dialects bundled beneath their own active schema
  keywords, without interpreting inactive keyword payloads or annotation data
  as schemas.
* Return the same JSON from `BoundarySchema` for every string-keyed map
  container, including `jsonDecode` output, without running an encoder. Nested
  codec values keep their wire form, one-way transforms no longer reject valid
  input, and wrapped defaults are not injected.
* Validate `BoundarySchema` values with parse semantics during encode and
  runtime validation, so encode no longer accepts a value that parse rejects.
* Return a schema that is already a wire view from `Ack.preserveBoundary`
  unchanged instead of validating its values twice.
* Export a wrapper's non-null restriction as `allOf: [{not: {type: null}}]`
  only when the narrowed schema can still accept `null`.

## 2.0.0-alpha.1

### Breaking

* Remove legacy 1.x generator annotations (`@AckType`, `@AckInfer`, `@AckModel`,
  `@AckField`, `JsonKeyCaseStyle`, `AckFieldPresence`, and
  `@Schemable.generatedJson`). Use `@Schemable()` on both top-level schemas and
  hand-written classes/unions (`#188`, `#189`).
* Remove top-level presence annotations (`@Optional`, `@Required`, `@NotNull`),
  the 18 `@Deprecated` 1.x top-level constraint classes (`@Min`, `@Max`,
  `@MultipleOf`, `@Positive`, `@Negative`, `@MinLength`, `@MaxLength`,
  `@Matches`, `@NotEmpty`, `@Email`, `@Url`, `@Uuid`, `@Date`, `@DateTime`,
  `@Uri`, `@Ip`, `@Ipv4`, `@Ipv6`, `@MinItems`, `@MaxItems`, `@UniqueItems`), and
  `package:ack/format_annotations.dart` in favor of `@Validate.*` (`#191`).
* Remove `Ack.enumCodec` in favor of `Ack.enumValues` and remove unused
  `StandardSchemaV1` (`#129`).
* Seal `SchemaError` and `AckSchema` so pattern matching across all error and
  schema subtypes is exhaustive without a wildcard branch.
* Rethrow programmer `Error`s (`TypeError`, `StateError`, etc.) with their
  original stack trace during `CodecSchema` decode (`parse` / `safeParse`),
  matching `encode` / `safeEncode` (`#163`).
* `Ack.fromJsonSchema()` now defaults to `assertFormats: false` to match JSON
  Schema Draft 2020-12's default Core/Applicator/Validation vocabularies; pass
  `assertFormats: true` (or declare the `format-assertion` vocabulary in
  `$vocabulary`) to enforce format assertions (`#171`, `#186`).
* `schema.toJsonSchema()` and `schema.toSchemaModel()` now preserve imported
  Draft 2020-12 resources by default (`$defs`, `$dynamicRef`,
  `unevaluatedProperties`, `prefixItems`, etc.). Use `toJsonSchemaDraft7()` or
  `toSchemaModelDraft7()` for legacy Draft-07 `definitions` lowering (`#171`).

### Added

* Add unified `@Validate.*` presence and constraint annotation namespace
  (`final class Validate`, including `@Validate.optional()`,
  `@Validate.required()`, and `@Validate.notNull()`) exported from both
  `package:ack/ack.dart` and `package:ack/annotations.dart` (`#191`).
* Add `sealed class JsonMaybe<T>` (`JsonAbsent<T>`, `JsonValue<T>`) with
  `JsonMaybe.absent()`, `JsonMaybe.value(T? value)`, and `JsonMaybe.nullValue()`
  for PATCH tri-state presence (`#148`).
* Add `@Schemable(schemas: [...])` (supported on classes, sealed unions, and
  `library;` directives) and `@AckKey('...')` for custom schema registration and
  field wire-name overrides (`#185`, `#189`).
* Make `.trim()`, `.toLowerCase()`, and `.toUpperCase()` two-way normalizers
  directly on `StringSchema` that execute in declaration order alongside
  constraints during both `parse` and `encode`, preserve `StringSchema`
  chaining, and export as `type: 'string'` without `'x-transformed': true`.
* Support the complete JSON Schema Draft 2020-12 validation runtime in
  `Ack.fromJsonSchema()`, including `$dynamicRef`, `$dynamicAnchor`,
  `unevaluatedProperties`, `unevaluatedItems`, `prefixItems`,
  `dependentRequired`, `dependentSchemas`, `patternProperties`, `minContains`,
  `maxContains`, bundled offline 2020-12 meta-schemas, and the full Draft
  2020-12 format suite (`#171`, `#186`).

### Fixed

* Explicit Draft-7 export (`toJsonSchemaDraft7()` / `toSchemaModelDraft7()`)
  rejects unsupported Draft 2020-12 assertions rather than emitting keywords
  that Draft-7 validators ignore.
* Imported schema exports preserve JSON Pointer targets through retrieval URI
  aliases and opt-in format assertions in nested resources.
* Composed imports share identical identified resources, retain occurrence-level
  nullability and constraints (including source `allOf` when layering
  conflicting constraints), and reject conflicting resource definitions.

## 1.7.1

### Changed

* Align with the coordinated Ack 1.7.1 release. This package has no source or
  public API changes from 1.7.0; compatible dependency minimums are preserved.

## 1.7.0

### Breaking

* Remove `ack_annotations`; annotations now ship in `ack`:
  * `package:ack/ack.dart` exports `@Schemable()` and core model annotations
    (`AckField`, `Optional`, `Required`, `NotNull`, `AckCaseStyle`,
    `AckUnknownPropertyPolicy`).
  * `package:ack/annotations.dart` exports model and constraint annotations
    (plus deprecated aliases).
  * `package:ack/format_annotations.dart` exports string format annotations.
* Rename `@Pattern` to `@Matches` (`Pattern` remains a deprecated alias in
  `package:ack/annotations.dart`).
* Remove the `json_annotation` dependency and `JsonKey` re-export from `ack`.
* Compile imported JSON Schema `pattern` expressions in ECMA-262 Unicode mode
  (`u`). Invalid Unicode-mode patterns (such as `\-` outside a character class)
  now fail import with `invalid_schema`. Native `Ack.string().matches()` retains
  Dart regex semantics.

### Added

* Add `@Schemable()` as the unified annotation for schema-first and class-first
  code generation, `AckModelAdapter.modelSchema`, and `CodecSchema.canEncode`.
* Expand `Ack.fromJsonSchema()` with:
  * `contains`, `if`/`then`/`else`, and `multipleOf` (sharing exact decimal
    division with native `.multipleOf()`).
  * Built-in string formats (`date-time`, `date`, `email`, `uuid`, `uri`,
    `ipv4`, `ipv6`) and numeric formats (`int32`, `int64`, `uint32`, `uint64`,
    `float`, `double`).
  * `x-*` vendor extension annotations (including `x-transformed`) and Draft-07
    `$schema` URIs.
* Add `JsonSchemaValidationError` (`keyword`, `keywordLocation`, `documentUri`,
  `pointer`) for imported JSON Schema validation failures.

### Changed

* Speed up `safeParse`, `safeEncode`, `toJsonSchema()`, imported JSON Schema
  compilation/validation, and `Ack.object()` / `Ack.list()` / `Ack.map()`
  unmodifiable result views.

### Fixed

* Accept lowercase `t` and `z` on announced leap seconds in RFC 3339 date-time
  validation.
* Percent-encode URI fragments in imported JSON Schema error locations and
  report the array path on imported `uniqueItems` failures.

### Deprecated

* Deprecate `@AckInfer()` and `@AckModel()` in favor of `@Schemable()`.

## 1.6.2

### Fixed

* `Ack.fromJsonSchema()` now compiles the `pattern` keyword, restoring import
  of schemas exported from Ack. It uses an unanchored ECMA-262 search on
  strings and rejects invalid regular expressions at import time.

### Added

* `Ack.fromJsonSchema()` now accepts the standard `propertyNames` keyword to
  validate every key of an object instance against its subschema. Both
  keywords round-trip through the Draft-7 export unchanged, raising the pinned
  upstream conformance selection to 631 cases.

## 1.6.1

### Fixed

* Correct the `safeParseAs` documentation: mapper `Exception`s become
  `SchemaTransformError` failures, while mapper `Error`s are rethrown with
  their original stack trace (the documented behavior never matched the code).
* Encode now honors *effective* nullability instead of a schema's own
  `isNullable` flag. A union with a nullable branch, and any `DefaultSchema`,
  `BoundarySchema`, or codec wrapping one, now encodes `null` wherever it
  already parsed `null`: at the root, as an object property, and when nested
  in another union. `.transform()`, `.codec()`, and `Ack.codec()` no longer
  reject `null` on parse or encode when their input schema accepts it, which
  matches the `type: null` branch their export already advertised.

### Changed

* An optional object property whose schema effectively accepts `null` now
  encodes a present `null` as `{"key": null}` instead of omitting the key. A
  missing key is still omitted.
* `Ack.list(...)` now throws its existing "nullable item schemas"
  `ArgumentError` for item schemas whose null acceptance was previously hidden
  behind a wrapper — a nested nullable union, or a codec, `withDefault(...)`,
  or `Ack.preserveBoundary(...)` over a nullable union.
* A codec or `Ack.preserveBoundary(...)` over a nullable union now exports an
  outer `{"type": "null"}` branch, matching the `null` it accepts. The branch
  is redundant with the union's own nullable branch but remains valid Draft-7.
* An `Error` thrown by an encoder now propagates out of `safeEncode` with its
  original stack trace at every nesting level. Previously only a root codec
  rethrew: nested in `Ack.object`, `Ack.list`, `Ack.map`, or
  `Ack.discriminated` the `Error` became a `SchemaEncodeError` failure, and in
  `Ack.anyOf` it was swallowed entirely so a later branch could return `ok`. A
  union no longer tries later branches once a branch encoder raises an
  `Error`. To signal a value a codec cannot encode, throw an `Exception` or
  express the rule with an `output:` schema; do not catch `Error`.
* Constraints added to a codec are no longer projected onto its exported wire
  schema, because they validate runtime values the encoder may map to a
  different shape — a seconds codec's `.min(Duration(seconds: 5))` used to
  export `minimum: 5000` while encoding `5`. They are still enforced at
  runtime, and the export now carries a
  `codec_runtime_constraint_not_exported` warning naming the omitted
  constraint keys. Move rules the wire should advertise onto the input schema
  (`Ack.string().minLength(5).codec(...)`). `Ack.duration().min()`/`.max()`
  still export `minimum`/`maximum` in milliseconds.

## 1.6.0

### Added

* Add strict `Ack.fromJsonSchema()` returning `AckSchema<Object, Object>` for a
  documented draft 2020-12 subset. The runtime implementation is internal;
  failures expose immutable diagnostics through `JsonSchemaImportException`.
  Supports supplied reference bundles, recursion, JSON-specific null/presence
  semantics, and exact `allOf`, `oneOf`, and `not` composition. Exports are
  self-contained and reflect only enforced assertions.
* Verify imports against 600 pinned upstream JSON Schema cases and selected
  A2UI v0.9 protocol schemas. Support catalog JSON Pointer targets outside
  `$defs`, normalize enums for valid Draft-7 output, and report unsupported
  assertions only when they are reachable from the imported root.

### Fixed

* Reject conflicting bundle documents with the same resolved retrieval URI,
  including conflicting copies of the root document.
* Accept the draft 2020-12 meta-schema URI with an empty fragment (`#`).
* Reject generated-definition name collisions between imported schemas and
  `Ack.lazy()` targets instead of exporting a reference to the wrong schema.
* Report duplicate anchors at the conflicting `$anchor` keyword rather than at
  the enclosing resource identifier.
* Correct the executable reference-bundle example in the JSON Schema guide.
* Preserve imported JSON Schema definitions without adding an import-specific
  variant to the sealed `AckSchemaModel` hierarchy. Imported roots use the
  existing composition and reference models.

## 1.5.0

### Added

* Add `Ack.map(valueSchema)` and `MapSchema` for JSON objects with arbitrary
  string keys whose values all match one schema. Values may be `null` only
  when the value schema is nullable, so `Ack.map(Ack.any().nullable())` models
  a `JsonMap`. JSON Schema export emits `additionalProperties: <value schema>`.

### Changed

* `Ack.any()` parsing now returns a detached, recursively unmodifiable
  snapshot of the input instead of the caller's own object, matching the
  unmodifiable results of `Ack.object()` and `Ack.list()`. Encoding still
  returns the validated runtime value unchanged.

## 1.4.0

### Changed

* Align with the coordinated Ack 1.4 release adding class-first field
  annotations; this package has no runtime or public API changes from 1.3.0.

## 1.3.0

### Changed

* Align with the coordinated Ack 1.3 release introducing `ack_mcp_dart`;
  this package has no runtime or public API changes from 1.2.0.

## 1.2.0

### Added

* Add `AckModelAdapter` as the non-nullable runtime bridge used by generated
  immutable Ack models. The adapter keeps schema parse/encode around model
  mapping so public JSON methods remain schema-backed.
* Add `Ack.preserveBoundary`, which validates through a schema while returning
  the original wire value instead of values decoded by nested codecs.
* Add `deepUnmodifiableJsonMap`, which creates detached, recursively
  unmodifiable snapshots of nested maps, lists, and sets without validation.

### Fixed

* Preserve propagated `Error` objects during validation instead of converting
  programming defects into recoverable schema failures.
* Compare collection contents independently of growable or unmodifiable wrapper
  implementations. Numerically equal `int` and `double` values now compare and
  hash equally on native and web runtimes; other scalar types remain distinct.
* Keep deep map-key equality consistent with `deepHashCode`, and apply JSON
  Schema Draft 7 numeric equality to `uniqueItems` (including nested values).
* Reject the native minimum integer from `.safe()` without overflowing `abs()`.

### Changed

* Export `deepEquals`, `deepHashCode`, and `deepUnmodifiableJsonMap` for
  generated Ack data classes and class-first constructors.
* `Ack.integer()` accepts losslessly representable numbers with no fractional
  part and normalizes them to `int`. `Ack.double()` accepts exactly
  representable numeric inputs and normalizes them to `double`. Numeric
  `anyOf` branches can therefore overlap; the first matching branch determines
  the runtime representation. Use `Ack.number()` to preserve the input's
  numeric representation and `.safe()` to require JavaScript's portable
  integer range.
* Raise the minimum Dart SDK to 3.9.

## 1.1.0

### Fixed

* Keep `safeParse` non-throwing when refinements or constraints throw
  recoverable `Exception`s, while preserving `Error` values such as
  `StateError` so programming defects are not masked as validation failures.
* Decode RFC 3339 lowercase `t`/`z` separators in `Ack.datetime()`, which its
  own string validation already accepts (previously they failed at the decode
  step with a misleading "Codec decode failed" message).
* Bound direct, indirect, wrapper-mediated, and fluent-copy lazy-schema alias
  recursion (previously unbounded and prone to stack overflow).
* Snapshot factory collections so a caller mutating the passed list or map can no
  longer corrupt a constructed schema.
* Correct behavior-based schema and deep-collection equality.

### Behavior changes

No public API changed (verified with `dart_apitool` against 1.0.1); the following
now reject inputs that previously passed or misbehaved silently.

* Validate numeric `multipleOf`, IPv6, and RFC 3339 date-time values strictly.
  Announced leap seconds are preserved by `Ack.string().datetime()` but rejected
  by `Ack.datetime()`, where Dart cannot represent them. *(migration: some
  previously-accepted strings and numbers now fail validation.)*
* Reject invalid constraint configuration at construction — negative
  lengths/item counts, non-finite numeric bounds, `min > max` ranges,
  `multipleOf <= 0`, empty unions, empty or duplicate enum inputs, and unions
  that can yield nullable list items — all throw `ArgumentError`. *(migration:
  fix the schema definition; put nullability on the list via
  `Ack.list(item).nullable()`.)*
* `toJsonSchema()` merges conflicting duplicate keywords into `allOf` and emits
  `min/maxItems` and `min/maxProperties` for exact counts. *(migration: refresh
  snapshot or golden tests of exported schemas.)*
* `parse()` throws `AckException` — instead of the raw callback error — when a
  constraint or refinement throws.

## 1.0.1

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.1) for details.

## 1.0.0

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0) for details.

## 1.0.0-beta.12

### Breaking Changes

* `DoubleSchema` and `NumberSchema` now reject non-finite values (`NaN`,
  `Infinity`, `-Infinity`) during runtime validation by default, aligning
  numeric schemas with JSON-safe values.
* Remove the retired JSON Schema DTO converter APIs.
* Replace the interim JSON Schema model kind API with sealed
  `AckSchemaModel` variants and canonical `AckSchema.toSchemaModel()`
  adapter conversion.

### Added

* `Ack.enumCodec<T extends Enum>(List<T> values)` returns a
  `CodecSchema<String, T>` wrapping `EnumSchema<T>`. Use this when downstream
  code expects every value-shape to be a `CodecSchema` (e.g. a registry of
  codecs). Decode/encode are identity since `EnumSchema` already maps between
  `T` and the enum's `.name`.
* `NumberSchemaExtensions` adds fluent numeric constraints to `Ack.number()`:
  `.min`, `.max`, `.greaterThan`, `.lessThan`, `.positive`, `.negative`, and
  `.multipleOf`.

### Changed

* Project discriminated schemas through union-owned discriminator branches.
* Preserve defaults, const values, extension keywords, transformed metadata,
  composition, and JSON Schema constraints through the schema model boundary.

### Migration

* Re-run tests for code paths that parse or encode `double`/`num` values. If a
  boundary must accept `NaN` or infinities, model that value outside the JSON
  numeric schema path before validation.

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

### Features

* **Discriminated unions**: Enforce Map-returning child schemas in discriminated unions (#67).
* **Schema mapping API**: Add `AckSchema.parseAs` and `AckSchema.safeParseAs` for validated-value mapping with consistent `SchemaTransformError` handling.

### Improvements

* **Schemas**: Centralize null/default handling and extract ObjectSchema helpers (#65).

### Bug Fixes

* **Schemas**: Fixes to schema correctness including transformed schema defaults and list unique items constraint (#50).

## 1.0.0-beta.5 (2026-01-14)

### Features

* **Equality**: Implement value-based equality for schemas and constraints (#63). All schema and constraint classes now properly implement `==` and `hashCode` for structural comparison.

### Improvements

* **Dependencies**: Updated `meta` and `test` dependencies to latest versions (#56).

## 1.0.0-beta.4 (2025-12-29)

### Breaking Changes

* **Format metadata**: Reduced built-in format guidance to 7 core formats (`email`, `uri`, `uuid`, `date`, `dateTime`, `ipv4`, `ipv6`). Custom format strings are still supported via the `format` property.
* **`withDescription` deprecated**: Use `describe()` instead for setting schema descriptions.

### Bug Fixes

* **JSON Schema output**: Now correctly adds null branch to `anyOf`/`oneOf` compositions when `nullable: true`, producing valid JSON Schema Draft-07 format.

### Improvements

* **DRY refactoring**: Consolidated duplicate primitive schema parsers into one.
* **Hardened schema type handling**: Improved map validation and schema type handling.
* **Consolidated JSON schema utilities**: Reduced duplication across JSON schema utilities.

## 1.0.0-beta.3 (2025-10-27)

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.3) for details.

## 1.0.0-beta.2 (2025-10-09)

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.2) for details.

## 1.0.0-beta.1 (2025-10-06)

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.1) for details.

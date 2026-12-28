## 2.0.0-beta.7

* Require `ack: ^2.0.0-beta.7`, which rejects at import a JSON Schema with a
  `$dynamicRef` cycle that never descends into an instance. Its changelog
  describes the change.

## 2.0.0-beta.6

* Require `ack: ^2.0.0-beta.6`, which validates the unknown values of an object
  and rejects a URI that contains an ASCII control character. Its changelog
  lists the breaking changes.

## 2.0.0-beta.5

* Require `ack: ^2.0.0-beta.5` to pick up the fixes for nested validation,
  defaults and JSON Schema references.

## 2.0.0-beta.4

### Breaking

* **Breaking:** Replace `Ack.string().url()` with `Ack.string().uri()` to
  export the URI format.

### Changed

* Document the optional NFKC normalizer for builder model imports.
* Document `minItems` and `maxItems` for list length rules in the bridge README.
* Document the target dependency range and how converter exports handle
  custom refinements.

* Import the target validation extension in the README example.

* Use `minItems` and `maxItems` in the list conversion example.

* Forward `unicodeNormalizer` from `toAckSchema` to Ack’s JSON Schema
  importer.

## 2.0.0-beta.3

### Breaking

* **Breaking:** Require Dart `>=3.13.0`. Dart 3.13 adds the primary
  constructors that the class-first examples use. Apps on Flutter 3.41 to 3.46
  cannot use Ack 2.0.

## 2.0.0-beta.2

### Breaking

* **Breaking:** Require `ack: ^2.0.0-beta.2`. Object property defaults fill
  omitted keys; explicit JSON null requires a nullable property. Missing or
  null defaulted fields encode as their validated default. Review callers
  against these core parsing and encoding changes.

## 2.0.0-beta.1

### Changed

* Require `ack: ^2.0.0-beta.1` so consumers receive the corrected runtime
  nullability, discriminated validation, and imported JSON Schema contracts.
* Align with the coordinated 2.0.0-beta.1 release; the bridge public API is unchanged.

## 2.0.0-alpha.1

### Breaking

* Requires `ack: ^2.0.0-alpha.1`.
* `toAckSchema()` now defaults to `assertFormats: false` (matching
  `Ack.fromJsonSchema()` and JSON Schema Draft 2020-12 default annotation
  semantics); pass `assertFormats: true` to enforce format assertions (`#171`).
* `toJsonSchemaBuilder()` now preserves imported Draft 2020-12 resources by
  default; use `toJsonSchemaBuilderDraft7()` when legacy Draft-07 `definitions`
  lowering is required (`#171`).
* Remove `convertAckSchemaModelToBuilder` in favor of `schema.toJsonSchemaBuilder()`.

### Added

* Add `assertFormats` parameter to `toAckSchema()` and add
  `toJsonSchemaBuilderDraft7()` on `AckSchema` (`#171`).

## 1.7.1

### Changed

* Align with the coordinated Ack 1.7.1 release. This package has no source or
  public API changes from 1.7.0; compatible dependency minimums are preserved.

## 1.7.0

### Changed

* Align with the coordinated Ack 1.7.0 release (`ack: ^1.6.0` minimum
  preserved; no source or public API changes from 1.6.2).
* When paired with `ack` 1.7.0, imported builder schemas inherit `contains`,
  `if`/`then`/`else`, `multipleOf`, built-in `format` assertions, `x-*`
  extensions, Draft-07 `$schema` URIs, `JsonSchemaValidationError` diagnostics,
  and ECMA-262 Unicode `pattern` semantics.

## 1.6.2

### Changed

* Align with the coordinated Ack 1.6.2 release. This package has no source or
  public API changes from 1.6.1; compatible dependency minimums are preserved.

## 1.6.1

### Changed

* Align with the coordinated Ack 1.6.1 release. This package has no source or
  public API changes from 1.6.0; compatible dependency minimums are preserved.

## 1.6.0

### Added

* Add strict `Schema.toAckSchema()` returning `AckSchema<Object, Object>`, with
  supplied reference bundles. It complements the existing
  `AckSchema.toJsonSchemaBuilder()` export bridge.

### Changed

* Require `ack: ^1.6.0`, because imports use `Ack.fromJsonSchema()`.

## 1.5.0

### Changed

* Align with the coordinated Ack 1.5 release; this package has no runtime or
  public API changes from 1.4.0.

## 1.4.0

### Changed

* Align with the coordinated Ack 1.4 release; this package has no runtime or
  public API changes from 1.3.0.

## 1.3.0

### Changed

* Align with the coordinated Ack 1.3 release introducing `ack_mcp_dart`;
  this package has no runtime or public API changes from 1.2.0.

## 1.2.0

### Changed

* Align the converter with Ack 1.2 and raise the minimum Dart SDK to 3.9.

## 1.1.0

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.1.0) for details.

## 1.0.1

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.1) for details.

## 1.0.0

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0) for details.

## 1.0.0-beta.12

### Changed

* Route conversion through ACK's sealed `AckSchemaModel` boundary and generic
  Draft-7 JSON Schema renderer.
* Preserve model defaults, const values, extension keywords, transformed
  metadata, and composition.
* Require `ack` `^1.0.0-beta.12` for the sealed `AckSchemaModel`
  adapter boundary.

### Removed

* Remove the retired JSON Schema DTO converter path.

## 1.0.0-beta.11

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.11) for details.

## 1.0.0-beta.10

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.10) for details.

## 1.0.0-beta.9

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.9) for details.

## 1.0.0-beta.8

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.8) for details.

## [1.0.0-beta.7]

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0-beta.7) for details.

## [1.0.0-beta.6]

### Changed
- Updated dependency on ack to v1.0.0-beta.6

## [1.0.0-beta.5] - 2026-01-14

### Changed
- Updated dependency on ack to v1.0.0-beta.5
- Compatibility with new schema equality implementation

## [1.0.0-beta.4] - 2025-12-29

### Fixed
- Complete JSON schema conversion coverage (#45)

### Improved
- Consolidated JSON schema utilities and reduced duplication (#40)

## [1.0.0-beta.1] - 2025-11-01

* See [release notes](https://github.com/btwld/ack/releases/tag/ack_json_schema_builder-v1.0.0-beta.1) for details.

[1.0.0-beta.5]: https://github.com/btwld/ack/releases/tag/ack_json_schema_builder-v1.0.0-beta.5
[1.0.0-beta.1]: https://github.com/btwld/ack/releases/tag/ack_json_schema_builder-v1.0.0-beta.1

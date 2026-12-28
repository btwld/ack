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

### Changed

* Use the canonical Ack list constraint names in adapter fixtures.

## 2.0.0-beta.3

### Breaking

* **Breaking:** Require Dart `>=3.13.0` and Flutter `>=3.47.0`, which bundles
  Dart 3.13.0. Dart 3.13 adds the primary constructors that the class-first
  examples use. Apps on Flutter 3.41 to 3.46 cannot use Ack 2.0.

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

### Documentation

* Clarify that the adapter forwards `toJsonSchema()` unchanged to the map-based
  `responseJsonSchema` field, preserving imported resource dialects.

## 2.0.0-alpha.1

### Breaking

* Requires `ack: ^2.0.0-alpha.1` and aligns with the coordinated Ack 2.0.0-alpha.1
  release.

### Changed

* Regenerate Firebase AI response JSON Schema fixtures for two-way `StringSchema`
  normalizer exports (`Ack.string().trim()`, `.toLowerCase()`, `.toUpperCase()`).

## 1.7.1

### Changed

* Align with the coordinated Ack 1.7.1 release. This package has no source or
  public API changes from 1.7.0; compatible dependency minimums are preserved.

## 1.7.0

### Changed

* Align with the coordinated Ack 1.7.0 release. This package has no source or
  public API changes from 1.6.2; compatible dependency minimums are preserved.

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

* Align the adapter with Ack 1.2, raise the minimum Dart SDK to 3.9, and require
  Flutter 3.35 or newer.

## 1.1.0

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.1.0) for details.

## 1.0.1

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.1) for details.

## 1.0.0

* See [release notes](https://github.com/btwld/ack/releases/tag/v1.0.0) for details.

## 1.0.0-beta.12

### Added
- Added `toFirebaseAiResponseJsonSchema()` for Firebase AI's
  `GenerationConfig.responseJsonSchema` path.
- Added an opt-in live Firebase AI contract test for real
  `responseJsonSchema` generation and ACK validation.
- Added live-test configuration for Gemini Developer API vs Vertex AI
  backends, Firebase app credentials, location, and model override.
- Added committed Firebase AI `responseJsonSchema` golden fixtures and a
  fixture generator so converter coverage runs without Firebase credentials.
- Added Firebase SDK `Schema.toJson()` and `JSONSchema.toJson()` native
  fixture corpora with adapter capability classifications.

### Changed
- Target Firebase AI `^3.12.1` and models that support JSON Schema
  structured output.
- Default Firebase AI examples and live tests to `gemini-3.5-flash`.
- Require `ack` `^1.0.0-beta.12` for the sealed `AckSchemaModel`
  adapter boundary.
- Keep `firebase_ai` and Flutter as explicit package dependencies so package
  tests and workspace orchestration use the Firebase AI SDK runtime.

### Removed
- Removed typed Firebase AI `Schema` conversion APIs. Use
  `toFirebaseAiResponseJsonSchema()` with
  `GenerationConfig.responseJsonSchema`.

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
- Updated `meta` and `test` dependencies to latest versions (#56)

## [1.0.0-beta.4] - 2025-12-29

### Fixed
- Preserve nullable metadata in firebase ai converter (#36)

## [1.0.0-beta.3] - 2025-10-24

### Changed
- **Major refactoring**: Consolidated package structure from 3 files to 1 file (`ack_firebase_ai.dart`)
- Removed `src/` directory - all implementation now in single library file
- Removed `ConversionContext` class - cyclic detection unnecessary for immutable schemas
- Removed `FirebaseAiSchemaConverter` class wrapper - now uses top-level functions
- Improved `TransformedSchema` handling with direct override application
- Better JSON Schema integration - convert once and reuse metadata
- Package complexity reduced by 26% (379 lines to 280 lines to 352 lines final)
- Inlined nullable checks for clarity

### Fixed
- `TransformedSchema` conversion now works correctly with proper override handling
- Union types (`anyOf`) now fully supported via updated JSON Schema implementation
- Discriminated unions (`DiscriminatedObjectSchema`) now properly supported
- Typeless schemas now handled correctly
- `additionalProperties` parsing fixed to accept `{}` as `true`

### Removed
- `schema_from_json.dart` and related tests (unused functionality)
- `ConversionContext` class (86 lines)
- Complex `overrideJson` parameter pattern
- Separate extension and converter files

### Improved
- **Performance**: Fewer JSON Schema conversions, more direct conversion path
- **Maintainability**: Simpler structure (3 files to 1), easier to navigate
- **Code quality**: Removed unnecessary abstractions and indirection
- **Test coverage**: All 82 tests passing (was 45+)
- **Documentation**: Single source of truth with comprehensive inline docs

## [1.0.0-beta.2] - 2025-10-16

### Changed
- Updated Firebase AI converter output to match the SDK integration style at the time.
- Added direct dependency on `firebase_ai` and aligned converter/tests with that SDK API.
- Updated test suite and documentation to reflect Firebase AI schema limitations at the time.

### Fixed
- Preserve enum and optional property metadata.

## [1.0.0-beta.1] - 2025-01-16

* See [release notes](https://github.com/btwld/ack/releases/tag/ack_firebase_ai-v1.0.0-beta.1) for details.

[1.0.0-beta.5]: https://github.com/btwld/ack/releases/tag/ack_firebase_ai-v1.0.0-beta.5
[1.0.0-beta.1]: https://github.com/btwld/ack/releases/tag/ack_firebase_ai-v1.0.0-beta.1

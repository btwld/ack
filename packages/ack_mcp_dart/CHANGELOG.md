## 2.0.0-beta.7

* Require `ack: ^2.0.0-beta.7`, which rejects at import a JSON Schema with a
  `$dynamicRef` cycle that never descends into an instance. Its changelog
  describes the change.

## 2.0.0-beta.6

* **Breaking:** `registerAckTool` and `toMcpToolInputSchema()` throw
  `ArgumentError` when `mcp_dart` cannot evaluate the input schema. Before,
  the tool registered and every call failed with JSON-RPC error -32603
  (-32602 on MCP 2025-06-18). A server that registered such a tool and never
  called it now throws at registration. The usual causes are a `pattern`
  that is not valid in Unicode mode (write `^\d{3}-\d{4}$`, not
  `^\d{3}\-\d{4}$`) and a `$schema` other than JSON Schema 2020-12 or
  Draft 7, including the private dialect that
  `Ack.fromJsonSchema(..., assertFormats: true)` exports. To keep asserting
  formats, advertise the schema imported without `assertFormats` with
  `registerTool` and parse with the `assertFormats` import in the callback.
  The check is `mcp_dart`'s own compile of the schema, so it also rejects
  whatever else `mcp_dart` refuses, such as an unresolved `$ref`, more than
  1,024 subschemas (an object with 1,023 properties) or more than 64 levels
  of nesting. The error carries the message of `mcp_dart` and the same advice
  on the usual causes for every refusal.
* **Breaking:** Escape control characters and line separators in error text:
  validation paths and messages, the tool name in the error of a call, and
  the registration error for a schema that `mcp_dart` cannot evaluate. They
  are U+0000 to U+001F, U+007F to U+009F, U+2028 and U+2029. `\r` and `\n`
  keep their forms; the others become `\u` plus four hex digits, so a tab
  prints as `\u0009`. This affects code that matches the text of these
  errors.
* Format nested argument errors in one pass while preserving their order,
  escaped line breaks and redaction of exceptions.

## 2.0.0-beta.5

* Escape carriage returns and newlines in validation paths and messages so
  each failure occupies one line in tool results.

## 2.0.0-beta.4

### Breaking

* **Breaking:** Read the original parsing exception through
  `SchemaError.cause` in custom invalid-argument handlers. The built-in
  codec message no longer includes exception details.

### Changed

* Add the MCP topic to the pub.dev package metadata.

* Identify discriminated tool roots as `anyOf` and document output schemas
  registered directly with `mcp_dart`.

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

### Documentation

* Correct the Dart SDK floor and document the current typed-input registration
  API and callback-owned output validation in the ecosystem guide.

## 2.0.0-alpha.1

### Breaking

* Requires `ack: ^2.0.0-alpha.1` and aligns with the coordinated Ack 2.0.0-alpha.1
  release.
* Remove `registerAckModelTool` from `AckMcpServer`; pass `Model.schema` (or
  `model.modelSchema`) directly to `registerAckTool(name, input: Model.schema, ...)`.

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

### Added

* Initial release: convert ACK object schemas into `mcp_dart` tool input schemas.
* Parse tool arguments with defaults, codecs, refinements, and typed models.
* Register schema and model tools with validation error results and optional
  custom error handling.
* Cover MCP 2026-07-28 discovery and 2025-11-25 / 2025-06-18 initialization.

* Redact exception-backed validation messages in default tool error responses.

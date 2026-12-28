import 'dart:collection';

import 'common_types.dart';
import 'constraints/pattern_constraint.dart';
import 'constraints/string_literal_constraint.dart';
import 'schemas/extensions/string_schema_extensions.dart';
import 'schemas/schema.dart';
import 'utils/datetime_utils.dart';

/// The main entry point for creating schemas with the Ack validation library.
final class Ack {
  /// Compiles a decoded draft 2020-12 JSON Schema into an ACK validator.
  ///
  /// [document] must be a map or boolean, not a JSON string. Referenced
  /// [documents] are supplied by retrieval URI; no files or URLs are fetched.
  /// [assertFormats] opts into format assertions under the standard dialect;
  /// a supplied dialect requiring the format-assertion vocabulary also enables
  /// them. Unknown asserted formats are rejected when compiling.
  /// Unsupported semantics throw [JsonSchemaImportException].
  /// A document without `$schema` is read as Draft 2020-12, which ignores
  /// `dependencies`.
  ///
  /// Import schema documents from sources you trust. Compilation and
  /// validation costs depend on the shape of the schema. A `$dynamicRef`
  /// cycle that never descends into an instance throws
  /// [JsonSchemaImportException]. A schema nested several thousand levels deep
  /// can throw [StackOverflowError] during import or validation
  /// ([tracked for 2.0.x in #279](https://github.com/btwld/ack/issues/279)).
  ///
  /// [unicodeNormalizer] supplies Unicode NFKC normalization for the
  /// international hostname checks used by `hostname`, `idn-hostname`,
  /// `email` and `idn-email`. Ack has no built-in normalizer, so that its
  /// core has no Unicode-table dependency. Without one, Unicode labels are
  /// checked as given: IDNA2008 code point, context and Bidi rules still
  /// apply, but compatibility forms (such as full-width letters) are
  /// rejected instead of mapped, and labels that are not in normalized form
  /// can pass. Without one, an `xn--` A-label whose decoded label is not
  /// normalized can also pass; other ASCII hostnames and email addresses do
  /// not need it. Pass a function such as `nfkc` from `package:unorm_dart`
  /// to map compatibility forms such as full-width letters. Ack lowercases
  /// ASCII letters only. After normalization, non-ASCII uppercase letters
  /// disallowed by IDNA2008 are rejected. Exported JSON Schema omits the
  /// normalizer.
  static AckSchema<Object, Object> fromJsonSchema(
    Object document, {
    Uri? baseUri,
    Map<Uri, Object> documents = const {},
    bool assertFormats = false,
    String Function(String value)? unicodeNormalizer,
  }) => ImportedJsonSchema.fromDocument(
    document,
    baseUri: baseUri,
    documents: documents,
    assertFormats: assertFormats,
    unicodeNormalizer: unicodeNormalizer,
  );

  /// Creates a string schema where both boundary and runtime types are `String`.
  static StringSchema string() => const StringSchema();

  /// Creates a literal string schema that only accepts the exact [value].
  static StringSchema literal(String value) =>
      string().withConstraint(StringLiteralConstraint(value));

  /// Creates an integer schema where both boundary and runtime types are `int`.
  static IntegerSchema integer() => const IntegerSchema();

  /// Creates a double schema where both boundary and runtime types are `double`.
  static DoubleSchema double() => const DoubleSchema();

  /// Creates a number schema where both boundary and runtime types are `num`.
  static NumberSchema number() => const NumberSchema();

  /// Creates a boolean schema where both boundary and runtime types are `bool`.
  static BooleanSchema boolean() => const BooleanSchema();

  /// Creates an object schema with the given properties.
  static ObjectSchema object(
    Map<String, AnyAckSchema> properties, {
    bool additionalProperties = false,
  }) => ObjectSchema(properties, additionalProperties: additionalProperties);

  /// Creates a union of object [schemas] selected by the value at
  /// [discriminatorKey].
  ///
  /// The union owns the discriminator key: branch schemas omit it, and the
  /// union adds the literal for each branch label. A branch may declare the
  /// key only if it accepts its own label.
  ///
  /// ```dart
  /// Ack.discriminated<Shape>(
  ///   discriminatorKey: 'type',
  ///   schemas: {'circle': circleSchema, 'square': squareSchema},
  /// );
  /// ```
  static DiscriminatedObjectSchema<T> discriminated<T extends Object>({
    required String discriminatorKey,
    required Map<String, AckSchema<JsonMap, T>> schemas,
  }) => DiscriminatedObjectSchema<T>(
    discriminatorKey: discriminatorKey,
    schemas: schemas,
  );

  /// Creates a list schema with the given non-nullable item schema.
  ///
  /// `Ack.list(...)` models JSON arrays whose items are present values. Use
  /// `Ack.any()` for mixed JSON values. Nullable list items are intentionally
  /// rejected.
  static ListSchema<B, R> list<B extends Object, R extends Object>(
    AckSchema<B, R> itemSchema,
  ) => ListSchema<B, R>(itemSchema);

  /// Creates a schema for a JSON object with arbitrary string keys whose
  /// values all match [valueSchema].
  ///
  /// Use `Ack.map(Ack.any())` for a JSON object of non-null JSON-safe values
  /// and `Ack.map(Ack.any().nullable())` for a `JsonMap` whose values may be
  /// `null`. Use [object] when the object has declared properties.
  static MapSchema<B, R> map<B extends Object, R extends Object>(
    AckSchema<B, R> valueSchema,
  ) => MapSchema<B, R>(valueSchema);

  /// Creates an enum schema for validating enum values.
  static EnumSchema<T> enumValues<T extends Enum>(List<T> values) {
    _requireNonEmpty(values, 'values');
    _requireUniqueBy(values, 'values', (value) => value.name);
    return EnumSchema(values: List.unmodifiable(values));
  }

  /// Creates a string schema that only accepts one of the given [values].
  static StringSchema enumString(List<String> values) {
    _requireNonEmpty(values, 'values');
    final labels = _requireUniqueBy(values, 'values', (value) => value);
    return string().withConstraint(
      PatternConstraint.enumString(_EnumLabels(labels)),
    );
  }

  /// Creates a schema that can be one of many types.
  static AnyOfSchema anyOf(List<AnyAckSchema> schemas) {
    _requireNonEmpty(schemas, 'schemas');
    return AnyOfSchema(List.unmodifiable(schemas));
  }

  /// Creates a schema that accepts any non-null JSON-safe value.
  ///
  /// Accepted values are finite numbers, strings, booleans, string-keyed maps,
  /// and lists recursively composed from those values. Mark the schema nullable
  /// to accept `null`. Parsing returns a detached, recursively unmodifiable
  /// snapshot of the input.
  static AnySchema any() => const AnySchema();

  /// Creates a wire view of a JSON object [schema]: it validates like
  /// [schema] and returns the JSON map instead of the runtime value.
  ///
  /// Nested models, codecs, defaults, and refinements still run for
  /// validation, but their decoded runtime values are discarded and no encoder
  /// runs. Parse and encode return a detached, recursively unmodifiable copy
  /// of the input map. This keeps wire data composable with a later typed
  /// parse. Put `withDefault` outside the wire view; a default inside it does
  /// not apply. A [schema] that is already a wire view is returned unchanged.
  static BoundarySchema preserveBoundary<Runtime extends Object>(
    AckSchema<JsonMap, Runtime> schema,
  ) => switch (schema) {
    final BoundarySchema wire => wire,
    _ => BoundarySchema(schema),
  };

  /// Creates a schema reference that is resolved lazily on first use.
  ///
  /// The [builder] is called once and memoized. [maxDepth] bounds how many
  /// times this lazy schema may recur in its active context chain before
  /// parsing, runtime validation, or encoding fails; it defaults to
  /// [LazySchema.defaultMaxDepth] and must be at least `1`. Each invocation
  /// restarts the 100-collection traversal limit. A single recursive reference
  /// can therefore traverse up to `maxDepth * 100` nested collections through
  /// its invocations. The Dart call stack can overflow before those limits.
  ///
  /// Two `Ack.lazy` instances are equal only when their `builder` closure is
  /// the same reference. Reuse a closure in a `final` variable to make two
  /// calls compare equal.
  ///
  /// `toJsonSchema()` and `toSchemaModel()` export lazy references through
  /// recursive `definitions`/`$ref` JSON Schema definitions. Bare or wrapped
  /// `Ack.lazy` schemas cannot be used as discriminated union branches. The
  /// `maxDepth` check is a runtime-only constraint that cannot be expressed
  /// through a `$ref`, so exported schema models warn that it was omitted.
  static LazySchema<Boundary, Runtime>
  lazy<Boundary extends Object, Runtime extends Object>(
    String name,
    AckSchema<Boundary, Runtime> Function() builder, {
    int maxDepth = LazySchema.defaultMaxDepth,
  }) {
    return LazySchema<Boundary, Runtime>(name, builder, maxDepth: maxDepth);
  }

  /// Creates a schema for a specific Dart instance type [T], with [T] as
  /// both boundary and runtime type.
  static InstanceSchema<T> instance<T extends Object>() => InstanceSchema<T>();

  /// Creates a universal codec from an [input] schema, with a [decode]
  /// function and an [encode] function.
  ///
  /// The optional [output] schema applies runtime-side invariants.
  static CodecSchema<Boundary, Runtime> codec<
    Boundary extends Object,
    InputRuntime extends Object,
    Runtime extends Object
  >({
    required AckSchema<Boundary, InputRuntime> input,
    required Runtime Function(InputRuntime value) decode,
    required InputRuntime Function(Runtime value) encode,
    AckSchema<dynamic, Runtime>? output,
  }) {
    return createCodecSchemaInternal<Boundary, InputRuntime, Runtime>(
      inputSchema: input,
      outputSchema: output ?? InstanceSchema<Runtime>(),
      decoder: decode,
      encoder: encode,
      isOptional: input.isOptional,
    );
  }

  /// Creates a bidirectional date codec between ISO 8601 `YYYY-MM-DD` strings
  /// and local `DateTime(year, month, day)` runtime values.
  ///
  /// The runtime value must equal the local date constructor for its calendar
  /// day, even when a time zone transition skips midnight.
  static CodecSchema<String, DateTime> date() {
    return createCodecSchemaInternal<String, String, DateTime>(
      inputSchema: string().date(),
      outputSchema: InstanceSchema<DateTime>().refine(
        isLocalCalendarDate,
        message: 'Expected the local DateTime constructed from the year, month, and day.',
      ),
      decoder: DateTime.parse,
      encoder: _encodeIsoDate,
      decodeValidString: tryParseLocalDate,
    );
  }

  /// Creates a bidirectional datetime codec between ISO 8601 datetime strings
  /// and UTC `DateTime` runtime values.
  ///
  /// Announced RFC 3339 leap seconds are valid for `Ack.string().datetime()`,
  /// but this codec rejects them because Dart normalizes `:60` to the following
  /// minute instead of preserving the instant's textual representation.
  ///
  /// Runtime invariant: the encoded `DateTime` must be UTC. Local-time
  /// values fail validation; convert with `.toUtc()` before encoding.
  static CodecSchema<String, DateTime> datetime() {
    return createCodecSchemaInternal<String, String, DateTime>(
      inputSchema: string().datetime().refine(
        isDateTimeSecondRepresentableByDart,
        message: 'Dart DateTime cannot represent leap seconds.',
      ),
      outputSchema: InstanceSchema<DateTime>().refine(
        _isUtcDateTime,
        message: 'Expected a UTC DateTime.',
      ),
      decoder: _decodeIso8601DateTime,
      encoder: _encodeIsoDateTime,
    );
  }

  /// Creates a bidirectional URI codec between strings and `Uri` values.
  ///
  /// Runtime invariant: the `Uri` must have both a scheme and a host
  /// (matching the parse-side predicate).
  static CodecSchema<String, Uri> uri() {
    return createCodecSchemaInternal<String, String, Uri>(
      inputSchema: string().uri(),
      outputSchema: InstanceSchema<Uri>().refine(
        _isAbsoluteUri,
        message: 'Expected an absolute URI with scheme and host.',
      ),
      decoder: Uri.parse,
      encoder: _encodeUri,
      decodeValidString: tryParseUriFormat,
    );
  }

  /// Creates a bidirectional duration codec between integer milliseconds and
  /// `Duration` values.
  ///
  /// Inputs that cannot be represented by `Duration` on the current platform
  /// without changing their millisecond value are rejected.
  ///
  /// Runtime invariant: the `Duration` must be a whole number of
  /// milliseconds (sub-millisecond precision is rejected to avoid silent
  /// truncation on encode).
  static CodecSchema<int, Duration> duration() {
    return createCodecSchemaInternal<int, int, Duration>(
      inputSchema: integer(),
      outputSchema: InstanceSchema<Duration>().refine(
        _isWholeMillisecondDuration,
        message: 'Expected a whole-millisecond Duration.',
      ),
      decoder: _decodeDuration,
      encoder: _encodeDuration,
      // `DurationConstraint` renders milliseconds, which is exactly this
      // codec's boundary, so `.min()`/`.max()` stay true on the wire.
      projectsConstraintsToBoundary: true,
    );
  }
}

bool _isUtcDateTime(DateTime value) => value.isUtc;

bool _isAbsoluteUri(Uri value) => value.hasScheme && value.host.isNotEmpty;

String _encodeUri(Uri value) => value.toString();

bool _isWholeMillisecondDuration(Duration value) {
  return value.inMicroseconds % Duration.microsecondsPerMillisecond == 0;
}

Duration _decodeDuration(int milliseconds) {
  final duration = Duration(milliseconds: milliseconds);
  if (duration.inMilliseconds != milliseconds) {
    throw const FormatException(
      'Milliseconds cannot be represented by Duration without loss.',
    );
  }
  return duration;
}

int _encodeDuration(Duration value) => value.inMilliseconds;

String _encodeIsoDate(DateTime value) {
  final y = value.year.toString().padLeft(4, '0');
  final m = value.month.toString().padLeft(2, '0');
  final d = value.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String _encodeIsoDateTime(DateTime value) {
  return value.toIso8601String();
}

DateTime _decodeIso8601DateTime(String value) {
  // The input schema accepts RFC 3339's lowercase `t`/`z` separators, but
  // `DateTime.parse` only accepts the uppercase forms. Normalize so the codec
  // decodes every string its own format validation admitted. The value is
  // already known to match the ISO 8601 pattern, whose only letters are these
  // separators, so upper-casing cannot corrupt any other field.
  return DateTime.parse(value.toUpperCase());
}

List<T> _requireNonEmpty<T>(List<T> values, String name) {
  if (values.isEmpty) {
    throw ArgumentError.value(values, name, 'Must not be empty.');
  }
  return values;
}

Set<K> _requireUniqueBy<T, K>(
  List<T> values,
  String name,
  K Function(T) keyOf,
) {
  final keys = {for (final value in values) keyOf(value)};
  if (keys.length != values.length) {
    throw ArgumentError.value(values, name, 'Must be unique.');
  }
  return keys;
}

// Keep the declaration order for export and suggestions. Reuse the index
// built for duplicate detection when validating a string.
final class _EnumLabels extends UnmodifiableListView<String> {
  _EnumLabels(this._index) : super(_index.toList(growable: false));

  final Set<String> _index;

  @override
  bool contains(Object? element) => _index.contains(element);
}

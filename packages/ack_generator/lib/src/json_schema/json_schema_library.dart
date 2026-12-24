import 'dart:convert';

import 'package:ack/ack.dart';
import 'package:dart_style/dart_style.dart';
import 'package:pub_semver/pub_semver.dart';

import '../analyzer/schema_first_names.dart';
import '../utils/string_literal.dart';
import 'dart_core_names.dart';
import 'json_schema_generation_exception.dart';

part 'json_schema_emitter.dart';
part 'json_schema_translator.dart';

/// How generated models treat properties a JSON Schema object doesn't declare.
enum AckUnknownPropertiesMode {
  /// Follows the schema, where `additionalProperties: false` rejects unknown
  /// keys.
  schema,

  /// Accepts and keeps unknown keys on every object, for clients that must
  /// tolerate additive server changes to strict schemas.
  preserve,
}

/// Whether to prefer typed fields or exact source-schema value wrappers.
enum AckJsonSchemaModelMode { auto, validated }

/// The actual output of [generateAckSchemaLibrary] for the whole document.
enum AckJsonSchemaOutputKind {
  /// Annotated schemas with a part for the typed model generator.
  typed,

  /// Annotated schemas without a model part (`includeParts: false`).
  schemaOnly,

  /// Value models that use the source schema for parsing and encoding.
  validated,
}

/// Options for [generateAckSchemaLibrary].
final class AckJsonSchemaLibraryOptions {
  /// Creates generation options.
  const AckJsonSchemaLibraryOptions({
    this.unknownProperties = AckUnknownPropertiesMode.schema,
    this.documentPaths = const {},
    this.assertFormats = false,
    this.normalizeUnicode = false,
    this.modelMode = AckJsonSchemaModelMode.auto,
  });

  /// Parses builder options from `build.yaml`.
  ///
  /// Throws an [ArgumentError] for an unknown key or value.
  factory AckJsonSchemaLibraryOptions.fromConfig(Map<String, Object?> config) {
    final unknown = config.keys.toSet().difference({
      'unknown_properties',
      'documents',
      'assert_formats',
      'normalize_unicode',
      'model_mode',
    });
    if (unknown.isNotEmpty) {
      throw ArgumentError(
        'Unknown ack_json_schema options: ${unknown.join(', ')}. '
        'Supported: unknown_properties, documents, assert_formats, '
        'normalize_unicode, model_mode.',
      );
    }
    final mode = config['unknown_properties'] ?? 'schema';
    final paths = config['documents'] ?? const <String, String>{};
    if (paths is! Map ||
        paths.keys.any((key) => key is! String) ||
        paths.values.any((value) => value is! String)) {
      throw ArgumentError.value(
        paths,
        'documents',
        'Must map retrieval URI strings to package asset paths.',
      );
    }
    final assertFormats = config['assert_formats'] ?? false;
    if (assertFormats is! bool) {
      throw ArgumentError.value(
        assertFormats,
        'assert_formats',
        'Must be a boolean.',
      );
    }
    final normalizeUnicode = config['normalize_unicode'] ?? false;
    if (normalizeUnicode is! bool) {
      throw ArgumentError.value(
        normalizeUnicode,
        'normalize_unicode',
        'Must be a boolean.',
      );
    }
    return AckJsonSchemaLibraryOptions(
      assertFormats: assertFormats,
      normalizeUnicode: normalizeUnicode,
      modelMode: switch (config['model_mode'] ?? 'auto') {
        'auto' => AckJsonSchemaModelMode.auto,
        'validated' => AckJsonSchemaModelMode.validated,
        final value => throw ArgumentError.value(
          value,
          'model_mode',
          'Must be "auto" or "validated".',
        ),
      },
      documentPaths: {
        for (final entry in paths.entries)
          Uri.parse(entry.key as String): entry.value as String,
      },
      unknownProperties: switch (mode) {
        'schema' => AckUnknownPropertiesMode.schema,
        'preserve' => AckUnknownPropertiesMode.preserve,
        _ => throw ArgumentError.value(
          mode,
          'unknown_properties',
          'Must be "schema" or "preserve".',
        ),
      },
    );
  }

  /// How objects treat undeclared properties.
  final AckUnknownPropertiesMode unknownProperties;

  /// External schema resources declared in `build.yaml`, keyed by retrieval
  /// URI and stored at package-local asset paths.
  final Map<Uri, String> documentPaths;

  /// Whether to assert known formats even under the standard 2020-12 dialect.
  final bool assertFormats;

  /// Whether generated value models use NFKC for international hostname labels.
  final bool normalizeUnicode;

  /// Mode for generated models (`auto` retains typed models where possible;
  /// `validated` uses exact source-schema value wrappers for every model).
  final AckJsonSchemaModelMode modelMode;
}

/// A generated Dart library and the document it was checked against.
final class AckJsonSchemaLibrary {
  const AckJsonSchemaLibrary._({
    required this.source,
    required this.effectiveDocument,
    required this.widenedPointers,
    required this.outputKind,
    this.fallbackDiagnostics = const [],
  });

  /// The generated form, which can differ from the requested model mode.
  final AckJsonSchemaOutputKind outputKind;

  /// Why automatic generation used validated value models for the whole file.
  ///
  /// This read-only list is empty for typed schemas and explicitly requested
  /// [AckJsonSchemaModelMode.validated] output. Invalid schemas still throw.
  final List<AckJsonSchemaDiagnostic> fallbackDiagnostics;

  /// The formatted Dart source.
  final String source;

  /// The input document with the option widenings applied.
  ///
  /// Validated value models use `Ack.fromJsonSchema` directly. Typed integer
  /// fields require values that fit in a Dart `int`.
  final Map<String, Object?> effectiveDocument;

  /// Pointers of objects whose unknown-property rule an option widened.
  final List<String> widenedPointers;
}

/// Generates typed Ack models or validated value models from a draft 2020-12
/// [document].
///
/// [documentUri] identifies the document in diagnostics and resolves its
/// references. [documents] supplies offline external resources. [partStem]
/// names typed model parts (`<stem>.g.dart`); value-model fallback needs no
/// parts. Set [includeParts] to `false` for a plain typed schema library.
///
/// Throws an [AckJsonSchemaGenerationException] for invalid or unresolvable
/// schema resources, with source pointers where available.
AckJsonSchemaLibrary generateAckSchemaLibrary({
  required Object? document,
  required Uri documentUri,
  required String partStem,
  AckJsonSchemaLibraryOptions options = const AckJsonSchemaLibraryOptions(),
  Map<Uri, Object> documents = const {},
  bool includeParts = true,
  Version? languageVersion,
}) {
  final translator = _Translator(
    documentUri,
    options,
    documents,
    generatesModels: includeParts,
  );
  final effective = translator.prepare(document);
  final formatter = DartFormatter(
    languageVersion: languageVersion ?? DartFormatter.latestLanguageVersion,
  );
  if (options.modelMode == AckJsonSchemaModelMode.auto) {
    translator.translate(effective);
    if (translator.diagnostics.isEmpty) {
      return AckJsonSchemaLibrary._(
        outputKind: includeParts
            ? AckJsonSchemaOutputKind.typed
            : AckJsonSchemaOutputKind.schemaOnly,
        source: formatter.format(
          _emit(
            translator,
            documentUri: documentUri,
            partStem: partStem,
            includeParts: includeParts,
          ),
        ),
        effectiveDocument: effective,
        widenedPointers: List.unmodifiable(translator.widened),
      );
    }
  }

  // A valid schema can require source validation for the entire library.
  final resources = translator.fallbackDocuments();
  return AckJsonSchemaLibrary._(
    outputKind: AckJsonSchemaOutputKind.validated,
    fallbackDiagnostics: List.unmodifiable(translator.diagnostics),
    source: formatter.format(
      _emitFallback(
        effective,
        documentUri: documentUri,
        definitionBase: translator.lookupUri,
        documents: resources,
        assertFormats: options.assertFormats,
        normalizeUnicode: options.normalizeUnicode,
        widened: translator.widened,
        propertyNameDiagnostics: translator.propertyNameDiagnostics,
      ),
    ),
    effectiveDocument: effective,
    widenedPointers: List.unmodifiable(translator.widened),
  );
}
